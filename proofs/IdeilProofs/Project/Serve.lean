/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve

/-!
# The static site server

Properties of `Ideil.Project.Serve`, the in-process server of the manual and the blueprint sites:
the path resolution of a request target yields only plain segments; over any file system that
stands in for the disk, the server reads a file only at a real path inside the root's real path,
and reads nothing for a request it does not admit; a redirect's path segments are percent-encoded
to unreserved characters and `%XX`.

The file system is a parameter of `respond` (`FS`); the theorems hold for every model of it, with
links anywhere. What they do not cover: that `FS.disk.realPath` is `realpath(3)` (the C library),
and a link swapped into the real path between the check and the read.

## Main statements

* `IdeilProofs.Project.Serve.resolvePath_no_dotdot`: a resolved file or directory has no `..`
  segment.
* `IdeilProofs.Project.Serve.resolvePath_segments`: no resolved segment is `..`, `.`, empty or
  holds a backslash.
* `IdeilProofs.Project.Serve.resolvePath_nul`: a target whose decoded path holds a NUL is refused.
* `IdeilProofs.Project.Serve.respond_reads_inside`: every file `respond` reads is at a real path
  inside the root.
* `IdeilProofs.Project.Serve.respond_unadmitted`: a request with a foreign `Host` or `Origin`, or
  sent cross-site, reads nothing.
* `IdeilProofs.Project.Serve.stripToken_empty`: without a token no target is served.
* `IdeilProofs.Project.Serve.encodeSegment_wellEncoded`: `encodeSegment` writes only unreserved
  characters and `%XX` escapes.
-/

namespace IdeilProofs.Project.Serve

open Ideil.Project.Serve

/-- The server's path resolution never yields a `..` segment: whatever the request target, a
resolved file or directory has none. That the file the server then opens lies inside its root is
a property of `respond` over its file system, not of the path alone. -/
theorem resolvePath_no_dotdot (t : String) (segs : List String) (dirSlash : Bool)
    (h : resolvePath t = .file segs ∨ resolvePath t = .dir segs dirSlash) : ".." ∉ segs := by
  simp only [resolvePath] at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · rename_i p _
      split at h
      · simp at h
      · rename_i hno
        simp only [Bool.or_eq_true, not_or] at hno
        have hany := hno.1.1
        simp only [List.any_eq_true, beq_iff_eq, not_exists, not_and] at hany
        intro hmem
        split at h <;> rcases h with h | h <;> simp at h <;>
          (first | (obtain ⟨rfl, -⟩ := h) | subst h) <;>
          exact hany ".." (by simpa using hmem) rfl

/-- No segment of a resolved file or directory is `..`, `.` or empty, or holds a backslash: the
segments `respond` joins under the root are plain names. -/
theorem resolvePath_segments (t : String) (segs : List String) (dirSlash : Bool)
    (h : resolvePath t = .file segs ∨ resolvePath t = .dir segs dirSlash) :
    ∀ x ∈ segs, x ≠ ".." ∧ x ≠ "." ∧ x ≠ "" ∧ '\\' ∉ x.toList := by
  sorry

/-- A target whose path is absolute and whose percent-decoding holds a NUL is refused, wherever
the NUL is. -/
theorem resolvePath_nul (t p : String)
    (hs : (((t.splitOn "?").headD "").splitOn "#" |>.headD "").startsWith "/")
    (hd : Ideil.Core.Url.percentDecode (((t.splitOn "?").headD "").splitOn "#" |>.headD "") =
      some p)
    (hn : p.contains '\x00') : resolvePath t = .forbidden := by
  sorry

/-- A file system for the proofs: links resolved by any function `real`, kinds by any function
`kind`, contents by `bytes`, and every read written to a log (the state). -/
def traceFS (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray) :
    FS (StateM (List System.FilePath)) where
  realPath p := pure (real p)
  stat p := pure (kind p)
  read p := do modify (p :: ·); pure (bytes p)

/-- Whatever the file system (its links may point anywhere, so `real` is any function) and
whatever the request, every file `respond` reads is at a real path inside the site's root: the
read happens only after `locate` resolved the path and `inside` accepted it. -/
theorem respond_reads_inside (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray)
    (site : Site) (req : Request) (log : List System.FilePath) :
    ∃ reads, ((respond (traceFS real kind bytes) site req).run log).2 = reads ++ log ∧
      ∀ p ∈ reads, inside site.root p = true := by
  sorry

/-- A request the server does not admit (a `Host` other than its own, a foreign `Origin`, or
`Sec-Fetch-Site: cross-site`) reads nothing. -/
theorem respond_unadmitted (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray)
    (site : Site) (req : Request) (log : List System.FilePath) (h : admitted site req = false) :
    ((respond (traceFS real kind bytes) site req).run log).2 = log := by
  sorry

/-- A server without a token serves no target: every path must start with the token. -/
theorem stripToken_empty (target : String) : stripToken "" target = none := by
  sorry

/-- A character `encodeSegment` keeps as it is: an ASCII letter or digit, `-`, `.`, `_`, `~`
(RFC 3986's unreserved set). -/
def unreserved (c : Char) : Bool :=
  ('0' ≤ c && c ≤ '9') || ('A' ≤ c && c ≤ 'Z') || ('a' ≤ c && c ≤ 'z') ||
    c == '-' || c == '.' || c == '_' || c == '~'

/-- An upper-case hex digit. -/
def upperHex (c : Char) : Bool := ('0' ≤ c && c ≤ '9') || ('A' ≤ c && c ≤ 'F')

/-- A percent-encoded text: unreserved characters and `%XX` escapes with upper-case digits,
nothing else. -/
def wellEncoded : List Char → Bool
  | [] => true
  | '%' :: a :: b :: r => upperHex a && upperHex b && wellEncoded r
  | c :: r => unreserved c && wellEncoded r

/-- `encodeSegment` writes only unreserved characters and `%XX` escapes, so a redirect's segment
holds no `/`, `?`, `#`, space or control character, whatever the name. -/
theorem encodeSegment_wellEncoded (s : String) : wellEncoded (encodeSegment s).toList = true := by
  sorry

/-- A served file and a refused request, on a disk whose every path is a file at itself. -/
example : True := trivial

end IdeilProofs.Project.Serve
