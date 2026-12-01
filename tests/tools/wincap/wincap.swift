// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// wincap: a test-only recorder of one application's window as the window server shows it, frame by
// frame at the display's refresh rate (ScreenCaptureKit), for the resize-flicker measurement
// (tests/gui/flicker_measure.py, tests/gui/flicker_run.sh). Never linked into IDEiL: built by
// tests/tools/wincap/build.sh with the installed swiftc, outside `lake build`.
//
//   wincap --pid <pid> [--window <id>] --out <dir> [--duration <s>] [--fps <n, default the display's>]
//          [--mode display|window] [--margin <l,t,r,b>] [--ready <file>] [--stop <file>]
//   wincap --pid <pid> --list          the pid's on-screen windows: `id x y w h layer title`
//
// Mode `display` (the default) records the region of the display around the window (the window's
// frame when recording starts, widened by --margin points, default 8,8,8,8) with only the pid's
// windows drawn and every other pixel pure magenta: what the user sees of the app, including a
// surface the window server stretches to a new window size. Mode `window` records the window alone
// (ScreenCaptureKit's single-window filter; the frame's content rectangle per frame).
// Frames are kept in memory while recording (at most 3000 and 16 GiB, the duration at most 15 s) and written
// afterwards as <dir>/f00001.png ... with <dir>/frames.json: per frame its display time (seconds
// from the first frame), the window's bounds from the window list at that moment (screen points,
// top-left origin), the pointer's location and ScreenCaptureKit's content rectangle and scales.
// --ready <file> is written once the stream runs; --stop <file> ends the recording early when it
// appears. frames.json also keeps the display's configuration read when recording starts (pixel and
// point size, backing scale, refresh rate); when it changes during the recording (another monitor, a
// new mode) the recording stops, is written, and marked `display_changed`. Exit status: 0; 2 on a
// usage error; 3 when the pid has no on-screen window; 4 when macOS refuses screen capture (the Screen
// Recording permission of the app this runs under); 5 when the display changed.
// Swift, not Lean: ScreenCaptureKit is a Swift / Objective-C framework with no C interface.

import AppKit
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

// fail(code, message): print `wincap: <message>` on stderr and exit with the code.
func fail(_ code: Int32, _ message: String) -> Never {
  FileHandle.standardError.write("wincap: \(message)\n".data(using: .utf8)!)
  exit(code)
}

// Options: the parsed command line (see the header).
struct Options {
  var pid: pid_t = 0
  var window: CGWindowID = 0
  var out = ""
  var duration = 3.0
  var fps = 0  // 0: the display's refresh rate (120 when the mode does not say: no frame of a slower one is missed)
  var mode = "display"
  var margin: [CGFloat] = [8, 8, 8, 8]
  var ready = ""
  var stop = ""
  var list = false
}

// parseOptions(args): the options from the arguments; exits with status 2 on a bad one.
func parseOptions(_ args: [String]) -> Options {
  var o = Options()
  var i = 0
  // value(): the argument after the current flag.
  func value() -> String {
    i += 1
    if i >= args.count { fail(2, "\(args[i - 1]) needs a value") }
    return args[i]
  }
  while i < args.count {
    switch args[i] {
    case "--pid": o.pid = pid_t(value()) ?? 0
    case "--window": o.window = CGWindowID(value()) ?? 0
    case "--out": o.out = value()
    case "--duration": o.duration = min(15, max(0.1, Double(value()) ?? 3))
    case "--fps": o.fps = min(240, max(1, Int(value()) ?? 120))
    case "--mode": o.mode = value()
    case "--margin":
      let m = value().split(separator: ",").compactMap { Double($0) }.map { CGFloat($0) }
      if m.count != 4 || m.contains(where: { $0 < 0 || $0 > 4000 }) { fail(2, "--margin is l,t,r,b") }
      o.margin = m
    case "--ready": o.ready = value()
    case "--stop": o.stop = value()
    case "--list": o.list = true
    default: fail(2, "unknown argument \(args[i])")
    }
    i += 1
  }
  if o.pid <= 0 { fail(2, "--pid is required") }
  if !o.list && o.out.isEmpty { fail(2, "--out is required") }
  if o.mode != "display" && o.mode != "window" { fail(2, "--mode is display or window") }
  return o
}

// Frame: one recorded frame: its pixels (BGRA rows), its timing and what was on screen with it.
struct Frame {
  var data: Data
  var width: Int
  var height: Int
  var rowBytes: Int
  var time: UInt64
  var win: CGRect
  var mouse: CGPoint
  var contentRect: CGRect
  var contentScale: Double
  var scaleFactor: Double
}

// windowBounds(id): the window's bounds from the window list now (screen points, top-left origin),
// or a null rectangle when it is not on screen.
func windowBounds(_ id: CGWindowID) -> CGRect {
  guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
    let b = info.first?[kCGWindowBounds as String] as? NSDictionary,
    let r = CGRect(dictionaryRepresentation: b as CFDictionary)
  else { return .null }
  return r
}

// Recorder: the stream's output: copies each complete frame into memory with its window bounds,
// pointer location and frame information, until the frame or memory cap.
final class Recorder: NSObject, SCStreamOutput, SCStreamDelegate {
  let windowID: CGWindowID
  let lock = NSLock()
  var frames: [Frame] = []
  var dropped = 0
  var idle = 0
  var stopped: Error?
  var bytes = 0
  static let cap = 3000
  static let byteCap = 16 << 30  // 16 GiB of frames in memory at most

  // init(windowID): a recorder for the window whose bounds are looked up per frame.
  init(windowID: CGWindowID) { self.windowID = windowID }

  // isStopped(): whether the stream ended on its own.
  func isStopped() -> Bool { lock.withLock { stopped != nil } }

  // taken(): the frames kept, and the counts of frames over the cap and of idle frames.
  func taken() -> ([Frame], Int, Int) { lock.withLock { (frames, dropped, idle) } }

  // stream(_:didStopWithError:): the stream ended on its own (the window closed, permission
  // withdrawn); the main loop sees `stopped` and ends the recording.
  func stream(_ stream: SCStream, didStopWithError error: Error) {
    lock.lock(); stopped = error; lock.unlock()
  }

  // stream(_:didOutputSampleBuffer:of:): keep a complete frame (an idle one repeats the last and
  // is only counted); a frame past the cap is counted as dropped.
  func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen,
      let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
      let a = atts.first, let raw = a[.status] as? Int, let status = SCFrameStatus(rawValue: raw)
    else { return }
    if status != .complete { lock.lock(); idle += 1; lock.unlock(); return }
    guard let px = CMSampleBufferGetImageBuffer(sb) else { return }
    let win = windowBounds(windowID)
    let mouse = CGEvent(source: nil)?.location ?? .zero
    CVPixelBufferLockBaseAddress(px, .readOnly)
    let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px), rb = CVPixelBufferGetBytesPerRow(px)
    let data = Data(bytes: CVPixelBufferGetBaseAddress(px)!, count: rb * h)
    CVPixelBufferUnlockBaseAddress(px, .readOnly)
    var cr = CGRect.zero
    if let d = a[.contentRect] { cr = CGRect(dictionaryRepresentation: d as! CFDictionary) ?? .zero }
    let f = Frame(data: data, width: w, height: h, rowBytes: rb, time: a[.displayTime] as? UInt64 ?? 0,
      win: win, mouse: mouse, contentRect: cr, contentScale: a[.contentScale] as? Double ?? 0,
      scaleFactor: a[.scaleFactor] as? Double ?? 0)
    lock.lock()
    if frames.count < Recorder.cap && bytes + f.data.count <= Recorder.byteCap {
      frames.append(f); bytes += f.data.count
    } else { dropped += 1 }
    lock.unlock()
  }
}

// writePNG(frame, path): write the frame's pixels as an sRGB PNG; false when it fails.
func writePNG(_ f: Frame, _ path: String) -> Bool {
  let cs = CGColorSpace(name: CGColorSpace.sRGB)!
  let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
  guard let prov = CGDataProvider(data: f.data as CFData),
    let img = CGImage(width: f.width, height: f.height, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: f.rowBytes, space: cs, bitmapInfo: CGBitmapInfo(rawValue: info), provider: prov,
      decode: nil, shouldInterpolate: false, intent: .defaultIntent),
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
      UTType.png.identifier as CFString, 1, nil)
  else { return false }
  CGImageDestinationAddImage(dest, img, nil)
  return CGImageDestinationFinalize(dest)
}

// rectJSON(r): `[x, y, w, h]` of a rectangle (null for a null one).
func rectJSON(_ r: CGRect) -> Any {
  r.isNull ? NSNull() : [r.origin.x, r.origin.y, r.size.width, r.size.height]
}

// displayConfig(id): the display's configuration now: pixel and point size of its mode, backing scale
// and refresh rate (Hz; 0 when the mode does not say), or nil when the display is gone.
func displayConfig(_ id: CGDirectDisplayID) -> [String: Any]? {
  guard let m = CGDisplayCopyDisplayMode(id) else { return nil }
  return ["id": Int(id), "pixels": [m.pixelWidth, m.pixelHeight], "points": [m.width, m.height],
          "scale": m.width > 0 ? Double(m.pixelWidth) / Double(m.width) : 0, "refresh_hz": m.refreshRate]
}

// sameConfig(a, b): whether two display configurations are the same.
func sameConfig(_ a: [String: Any]?, _ b: [String: Any]?) -> Bool {
  guard let a = a, let b = b else { return false }
  return NSDictionary(dictionary: a).isEqual(to: b)
}

// machSeconds(t): a mach absolute time in seconds.
func machSeconds(_ t: UInt64) -> Double {
  var tb = mach_timebase_info_data_t()
  mach_timebase_info(&tb)
  return Double(t) * Double(tb.numer) / Double(tb.denom) / 1e9
}

// The background of display mode: every pixel that is not one of the app's windows.
let magenta = CGColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)

@main
// WinCap: the program: find the window, record it, write the frames and the index.
struct WinCap {
  // main(): the program (see the header).
  static func main() async {
    let o = parseOptions(Array(CommandLine.arguments.dropFirst()))
    _ = NSApplication.shared  // the window server connection, which the single-window filter needs
    let content: SCShareableContent
    do {
      content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
    } catch {
      fail(4, "screen capture refused (\(error.localizedDescription)); grant Screen Recording to the app this runs under: System Settings > Privacy & Security > Screen & System Audio Recording")
    }
    let mine = content.windows.filter { $0.owningApplication?.processID == o.pid && $0.isOnScreen }
    if o.list {
      for w in mine {
        let f = w.frame
        print("\(w.windowID) \(Int(f.minX)) \(Int(f.minY)) \(Int(f.width)) \(Int(f.height)) \(w.windowLayer) \(w.title ?? "")")
      }
      exit(0)
    }
    let normal = mine.filter { $0.windowLayer == 0 }
    guard let win = o.window != 0 ? mine.first(where: { $0.windowID == o.window })
      : normal.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
      let app = win.owningApplication
    else { fail(3, "pid \(o.pid) has no on-screen window") }
    let mid = CGPoint(x: win.frame.midX, y: win.frame.midY)
    guard let display = content.displays.first(where: { $0.frame.contains(mid) }) ?? content.displays.first
    else { fail(3, "no display") }
    let filter: SCContentFilter
    let cfg = SCStreamConfiguration()
    var region = CGRect.null
    if o.mode == "display" {
      filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
      let d = display.frame
      region = CGRect(x: win.frame.minX - o.margin[0], y: win.frame.minY - o.margin[1],
        width: win.frame.width + o.margin[0] + o.margin[2], height: win.frame.height + o.margin[1] + o.margin[3])
        .intersection(d).integral
      cfg.sourceRect = region.offsetBy(dx: -d.minX, dy: -d.minY)
      let k = CGFloat(filter.pointPixelScale)
      cfg.width = Int(region.width * k); cfg.height = Int(region.height * k)
      cfg.backgroundColor = magenta
      cfg.ignoreShadowsDisplay = true
    } else {
      filter = SCContentFilter(desktopIndependentWindow: win)
      let k = CGFloat(filter.pointPixelScale)
      cfg.width = Int(display.frame.width * k); cfg.height = Int(display.frame.height * k)
      cfg.scalesToFit = false
      cfg.ignoreShadowsSingleWindow = true
    }
    let hz = (displayConfig(display.displayID)?["refresh_hz"] as? Double) ?? 0
    let fps = o.fps > 0 ? o.fps : (hz > 1 ? Int(hz.rounded()) : 120)
    cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
    cfg.pixelFormat = kCVPixelFormatType_32BGRA
    cfg.colorSpaceName = CGColorSpace.sRGB
    cfg.showsCursor = false
    cfg.queueDepth = 8
    let rec = Recorder(windowID: win.windowID)
    let stream = SCStream(filter: filter, configuration: cfg, delegate: rec)
    do {
      try stream.addStreamOutput(rec, type: .screen, sampleHandlerQueue: DispatchQueue(label: "wincap"))
      try await stream.startCapture()
    } catch {
      fail(4, "capture did not start (\(error.localizedDescription)); grant Screen Recording to the app this runs under: System Settings > Privacy & Security > Screen & System Audio Recording")
    }
    let config0 = displayConfig(display.displayID)
    var displayChanged = false
    var lastCheck = Date()
    if !o.ready.isEmpty { FileManager.default.createFile(atPath: o.ready, contents: Data("ready\n".utf8)) }
    let end = Date().addingTimeInterval(o.duration)
    while Date() < end {
      if !o.stop.isEmpty && FileManager.default.fileExists(atPath: o.stop) { break }
      if rec.isStopped() { break }
      if Date().timeIntervalSince(lastCheck) > 0.05 {  // the display reconfigured or gone: stop
        lastCheck = Date()
        if !sameConfig(config0, displayConfig(display.displayID)) { displayChanged = true; break }
      }
      try? await Task.sleep(nanoseconds: 2_000_000)
    }
    try? await stream.stopCapture()
    let (frames, dropped, idle) = rec.taken()
    try? FileManager.default.createDirectory(atPath: o.out, withIntermediateDirectories: true)
    let out = o.out
    DispatchQueue.concurrentPerform(iterations: frames.count) { i in
      _ = writePNG(frames[i], "\(out)/f\(String(format: "%05d", i + 1)).png")
    }
    let ok = (0..<frames.count).map {
      FileManager.default.fileExists(atPath: "\(out)/f\(String(format: "%05d", $0 + 1)).png")
    }
    let t0 = machSeconds(frames.first?.time ?? 0)
    let rows: [[String: Any]] = frames.enumerated().map { i, f in
      ["i": i + 1, "file": String(format: "f%05d.png", i + 1), "t": machSeconds(f.time) - t0,
       "win": rectJSON(f.win), "mouse": [f.mouse.x, f.mouse.y], "content_rect": rectJSON(f.contentRect),
       "content_scale": f.contentScale, "scale_factor": f.scaleFactor, "written": ok[i]]
    }
    let index: [String: Any] = [
      "version": 1, "mode": o.mode, "pid": Int(o.pid), "window_id": Int(win.windowID), "fps": fps,
      "scale": Double(filter.pointPixelScale), "region": rectJSON(region), "window_at_start": rectJSON(win.frame),
      "display": rectJSON(display.frame), "display_config": config0 ?? NSNull(),
      "display_changed": displayChanged, "dropped": dropped, "idle": idle, "t0": t0, "frames": rows,
    ]
    let json = try! JSONSerialization.data(withJSONObject: index, options: [.prettyPrinted, .sortedKeys])
    FileManager.default.createFile(atPath: "\(o.out)/frames.json", contents: json)
    print("wincap: \(frames.count) frames (\(idle) idle, \(dropped) over the cap) in \(o.out)")
    if displayChanged { fail(5, "the display's configuration changed during the recording (stopped)") }
  }
}
