// PILean explorers: one frame at a time, a slider, steps, pan, zoom.
// No network, no eval, no innerHTML: text is set with textContent and attributes.
(function () {
  "use strict";
  var reduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var ZOOM_GESTURE_MS = 400;
  function parseBox(s) {
    var v = (s || "0 0 1 1").split(/[\s,]+/).map(Number);
    if (v.length !== 4 || v.some(function (n) { return !isFinite(n); }) || v[2] <= 0 || v[3] <= 0)
      return { x: 0, y: 0, w: 1, h: 1 };
    return { x: v[0], y: v[1], w: v[2], h: v[3] };
  }
  function setup(root) {
    if (root.classList.contains("pilean-explorer-live")) return;
    var frames = Array.prototype.slice.call(root.querySelectorAll(".pilean-explorer-frame"));
    if (frames.length === 0) return;
    var steps = Number(root.getAttribute("data-steps")) || 1;
    var poster = Number(root.getAttribute("data-poster")) || 0;
    var view = root.querySelector(".pilean-explorer-view");
    var controls = root.querySelector(".pilean-explorer-controls");
    var slider = root.querySelector("input[data-axis=value]");
    var valueOut = root.querySelector(".pilean-explorer-value");
    var stepSlider = root.querySelector("input[data-axis=step]");
    var stepOut = root.querySelector(".pilean-explorer-step-value");
    var counter = root.querySelector(".pilean-explorer-counter");
    var caption = root.querySelector(".pilean-explorer-caption");
    var status = root.querySelector(".pilean-explorer-status");
    var help = root.querySelector(".pilean-explorer-help");
    var play = root.querySelector("[data-action=play]");
    var svgs = frames.map(function (f) { return f.querySelector("svg"); });
    var homes = svgs.map(function (s) { return parseBox(s && s.getAttribute("data-view")); });
    // The view as fractions of each frame's own box.
    var rel = { x: 0, y: 0, w: 1, h: 1 };
    var vi = Math.floor(poster / steps), sj = poster % steps, timer = null, zoomUntil = 0;
    root.classList.add("pilean-explorer-live");
    if (controls) controls.hidden = false;
    if (play && reduced) play.hidden = true;
    view.tabIndex = 0;
    view.setAttribute("role", "group");
    view.setAttribute("aria-label", root.getAttribute("data-label") || "");
    if (help && help.id) view.setAttribute("aria-describedby", help.id);
    function data(k, name) { return frames[k] ? frames[k].getAttribute(name) || "" : ""; }
    function say(text) { if (status) status.textContent = text; }
    function show() {
      var k = vi * steps + sj;
      frames.forEach(function (f, i) { f.classList.toggle("pilean-explorer-current", i === k); });
      if (slider) {
        slider.value = String(vi);
        slider.setAttribute("aria-valuetext", data(k, "data-value-text"));
        if (valueOut) valueOut.textContent = data(k, "data-value-text");
      }
      if (stepSlider) {
        stepSlider.value = String(sj);
        stepSlider.setAttribute("aria-valuetext", data(k, "data-step-text"));
        if (stepOut) stepOut.textContent = data(k, "data-step-text");
      }
      if (counter) counter.textContent = data(k, "data-counter");
      if (caption && !stepSlider) caption.textContent = data(k, "data-step-text");
    }
    function stepText() { return data(vi * steps + sj, "data-step-say"); }
    function apply() {
      svgs.forEach(function (svg, i) {
        if (!svg) return;
        var h = homes[i];
        svg.setAttribute("viewBox", (h.x + rel.x * h.w) + " " + (h.y + rel.y * h.h) + " " +
          (rel.w * h.w) + " " + (rel.h * h.h));
      });
    }
    function clamp() {
      rel.x = Math.min(1 - rel.w / 2, Math.max(-rel.w / 2, rel.x));
      rel.y = Math.min(1 - rel.h / 2, Math.max(-rel.h / 2, rel.y));
    }
    function zoomAbout(fx, fy, factor) {
      var w = Math.min(1, Math.max(1 / 8, rel.w / factor));
      var k = w / rel.w;
      rel.x = fx - (fx - rel.x) * k; rel.y = fy - (fy - rel.y) * k;
      rel.w = w; rel.h = rel.h * k;
      clamp(); apply();
    }
    function centre() { return { x: rel.x + rel.w / 2, y: rel.y + rel.h / 2 }; }
    function currentRect() { return svgs[vi * steps + sj].getBoundingClientRect(); }
    function toRel(clientX, clientY) {
      var r = currentRect();
      if (!(r.width > 0 && r.height > 0)) return centre();
      return { x: rel.x + (clientX - r.left) / r.width * rel.w,
               y: rel.y + (clientY - r.top) / r.height * rel.h };
    }
    function panBy(dx, dy) {
      var r = currentRect();
      if (!(r.width > 0 && r.height > 0)) return;
      rel.x -= dx / r.width * rel.w; rel.y -= dy / r.height * rel.h;
      clamp(); apply();
    }
    function reset() { rel = { x: 0, y: 0, w: 1, h: 1 }; apply(); }
    function stop() {
      if (timer) { clearInterval(timer); timer = null; }
      if (status) status.setAttribute("aria-live", "polite");
      if (play) play.setAttribute("aria-pressed", "false");
    }
    if (slider) {
      slider.addEventListener("input", function () { vi = Number(slider.value); show(); });
    }
    if (stepSlider) {
      stepSlider.addEventListener("input", function () {
        stop(); sj = Number(stepSlider.value); show();
      });
    }
    root.addEventListener("click", function (ev) {
      var b = ev.target.closest ? ev.target.closest("[data-action]") : null;
      if (!b || !root.contains(b)) return;
      var a = b.getAttribute("data-action");
      if (a === "prev") { stop(); sj = (sj + steps - 1) % steps; show(); say(stepText()); }
      else if (a === "next") { stop(); sj = (sj + 1) % steps; show(); say(stepText()); }
      else if (a === "play") {
        if (timer) stop();
        else {
          if (status) status.setAttribute("aria-live", "off");
          play.setAttribute("aria-pressed", "true");
          timer = setInterval(function () { sj = (sj + 1) % steps; show(); }, 1400);
        }
      }
      else if (a === "zoom-in") { var c = centre(); zoomAbout(c.x, c.y, 1.25); }
      else if (a === "zoom-out") { var d = centre(); zoomAbout(d.x, d.y, 0.8); }
      else if (a === "reset") reset();
    });
    view.addEventListener("wheel", function (ev) {
      var now = Date.now();
      if (!(ev.ctrlKey || ev.metaKey) && now > zoomUntil) return;
      ev.preventDefault();
      zoomUntil = now + ZOOM_GESTURE_MS;
      var p = toRel(ev.clientX, ev.clientY);
      zoomAbout(p.x, p.y, Math.exp(-ev.deltaY * (ev.ctrlKey ? 0.01 : 0.0015)));
    }, { passive: false });
    // Two fingers zoom and pan the picture; one finger is left to the page.
    view.addEventListener("touchmove", function (ev) {
      if (ev.touches && ev.touches.length >= 2 && ev.cancelable) ev.preventDefault();
    }, { passive: false });
    var mouse = null, touches = {}, pinch = null;
    view.addEventListener("pointerdown", function (ev) {
      if (ev.target.closest && ev.target.closest("a")) return;
      if (ev.pointerType === "touch") {
        touches[ev.pointerId] = { x: ev.clientX, y: ev.clientY };
        pinch = null;
        return;
      }
      if (ev.button !== 0) return;
      mouse = { id: ev.pointerId, x: ev.clientX, y: ev.clientY };
      if (view.setPointerCapture) view.setPointerCapture(ev.pointerId);
    });
    view.addEventListener("pointermove", function (ev) {
      if (ev.pointerType === "touch") {
        if (!touches[ev.pointerId]) return;
        touches[ev.pointerId] = { x: ev.clientX, y: ev.clientY };
        var ids = Object.keys(touches);
        if (ids.length !== 2) return;
        var a = touches[ids[0]], b = touches[ids[1]];
        var mid = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
        var dist = Math.hypot(a.x - b.x, a.y - b.y);
        if (pinch && pinch.dist > 0 && dist > 0) {
          panBy(mid.x - pinch.x, mid.y - pinch.y);
          var p = toRel(mid.x, mid.y);
          zoomAbout(p.x, p.y, dist / pinch.dist);
        }
        pinch = { x: mid.x, y: mid.y, dist: dist };
        return;
      }
      if (!mouse || mouse.id !== ev.pointerId) return;
      panBy(ev.clientX - mouse.x, ev.clientY - mouse.y);
      mouse.x = ev.clientX; mouse.y = ev.clientY;
    });
    function up(ev) {
      if (ev.pointerType === "touch") { delete touches[ev.pointerId]; pinch = null; }
      else if (mouse && mouse.id === ev.pointerId) mouse = null;
    }
    view.addEventListener("pointerup", up);
    view.addEventListener("pointercancel", up);
    view.addEventListener("keydown", function (ev) {
      if (ev.ctrlKey || ev.metaKey || ev.altKey) return;
      var c = centre(), step = rel.w / 10, done = true;
      switch (ev.key) {
        case "+": case "=": zoomAbout(c.x, c.y, 1.25); break;
        case "-": case "_": zoomAbout(c.x, c.y, 0.8); break;
        case "0": reset(); break;
        case "ArrowLeft": rel.x -= step; clamp(); apply(); break;
        case "ArrowRight": rel.x += step; clamp(); apply(); break;
        case "ArrowUp": rel.y -= step; clamp(); apply(); break;
        case "ArrowDown": rel.y += step; clamp(); apply(); break;
        default: done = false;
      }
      if (done) ev.preventDefault();
    });
    show();
  }
  function start() {
    Array.prototype.forEach.call(document.querySelectorAll("[data-pilean-explorer]"), setup);
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
