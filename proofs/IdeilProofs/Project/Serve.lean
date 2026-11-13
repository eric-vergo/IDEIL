/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve

/-!
# The static site server

Properties of `Ideil.Project.Serve`, the in-process server of the manual and the blueprint sites:
the path resolution of a request target yields only plain segments; over any file system that
stands in for the disk, the server reads a file only at a real path inside the real path of a root
it serves (its root, or a mounted site's), and reads nothing for a request it does not admit; a
redirect's path segments are percent-encoded to unreserved characters and `%XX`.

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
  inside a root the site serves.
* `IdeilProofs.Project.Serve.respond_unadmitted`: a request with a foreign `Host` or `Origin`, or
  sent cross-site, reads nothing.
* `IdeilProofs.Project.Serve.stripToken_empty`: without a token no target is served.
* `IdeilProofs.Project.Serve.encodeSegment_wellEncoded`: `encodeSegment` writes only unreserved
  characters and `%XX` escapes.
-/

namespace IdeilProofs.Project.Serve

open Ideil.Project.Serve
open System (FilePath)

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
        have hdd := hno.1.1
        have hbs := hno.2
        simp only [List.any_eq_true, beq_iff_eq, not_exists, not_and] at hdd
        simp only [List.any_eq_true, not_exists, not_and, Bool.not_eq_true] at hbs
        have key : ∀ x ∈ (p.splitOn "/").filter (fun x => !x.isEmpty && x != "."),
            x ≠ ".." ∧ x ≠ "." ∧ x ≠ "" ∧ '\\' ∉ x.toList := by
          intro x hx
          have hx' := hx
          simp only [List.mem_filter, Bool.and_eq_true, Bool.not_eq_true', bne_iff_ne] at hx'
          refine ⟨fun e => hdd x hx e, hx'.2.2, fun e => by simp [e] at hx', ?_⟩
          have := hbs x hx
          simpa [String.contains_eq_contains_toSlice, String.Slice.contains_char_eq] using this
        split at h <;> rcases h with h | h <;> simp at h <;>
          (first | (obtain ⟨rfl, -⟩ := h) | subst h) <;> exact key

/-- A target whose path is absolute and whose percent-decoding holds a NUL is refused, wherever
the NUL is. -/
theorem resolvePath_nul (t p : String)
    (hs : (((t.splitOn "?").headD "").splitOn "#" |>.headD "").startsWith "/")
    (hd : Ideil.Core.Url.percentDecode (((t.splitOn "?").headD "").splitOn "#" |>.headD "") =
      some p)
    (hn : p.contains '\x00') : resolvePath t = .forbidden := by
  simp only [resolvePath, hs, hd, hn]
  simp

/-- A file system for the proofs: links resolved by any function `real`, kinds by any function
`kind`, contents by `bytes`, and every read written to a log (the state). -/
def traceFS (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray) :
    FS (StateM (List System.FilePath)) where
  realPath p := pure (real p)
  stat p := pure (kind p)
  read p := do modify (p :: ·); pure (bytes p)

/-- What `locate` returns over `traceFS`, as a value. -/
private def locPure (real : FilePath → Option FilePath) (kind : FilePath → Option Ideil.Rt.IO.Kind)
    (root p : FilePath) : Located :=
  match real p with
  | none => .missing
  | some rp =>
    if !inside root rp then .outside else
    match kind rp with
    | some .file => .file rp
    | some .dir => .dir
    | _ => .missing

/-- `locate` over `traceFS` reads nothing and returns `locPure`. -/
private theorem locate_trace (real : FilePath → Option FilePath)
    (kind : FilePath → Option Ideil.Rt.IO.Kind) (bytes : FilePath → ByteArray) (root p : FilePath) :
    locate (traceFS real kind bytes) root p = pure (locPure real kind root p) := by
  simp only [locate, traceFS, locPure, pure_bind]
  rcases real p with _ | rp
  · rfl
  · simp only
    by_cases hi : inside root rp <;> simp only [hi, Bool.not_true, Bool.not_false]
    · simp only [Bool.false_eq_true, ite_false]
      rcases kind rp with _ | k
      · rfl
      · cases k <;> rfl
    · rfl

/-- A file `locate` finds is inside the root. -/
private theorem locPure_file (real : FilePath → Option FilePath)
    (kind : FilePath → Option Ideil.Rt.IO.Kind) (root p rp : FilePath)
    (h : locPure real kind root p = .file rp) :
    inside root rp = true := by
  unfold locPure at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · rename_i hi
      split at h <;> simp_all

/-- The real paths a site serves files from: its root, or, for a site of several mounted sites,
the root of each mount. -/
def servedRoots (site : Site) : List System.FilePath :=
  if site.mounts.isEmpty then [site.root] else site.mounts.map Prod.snd

/-- A key's value found by `lookup` is a pair of the list. -/
private theorem mem_of_lookup {β : Type} (l : List (String × β)) (a : String) (b : β)
    (h : l.lookup a = some b) : (a, b) ∈ l := by
  induction l with
  | nil => simp at h
  | cons x l ih =>
    obtain ⟨k, v⟩ := x
    simp only [List.lookup] at h
    split at h
    · rename_i hk
      simp only [Option.some.injEq] at h
      simp only [beq_iff_eq] at hk
      subst hk; subst h; exact List.mem_cons_self
    · exact List.mem_cons_of_mem _ (ih h)

/-- The directory `mountOf` picks is one of `servedRoots`. -/
private theorem mountOf_root (site : Site) (segs : List String) (r : FilePath)
    (pre rest : List String) (h : mountOf site segs = some (r, pre, rest)) :
    r ∈ servedRoots site := by
  unfold mountOf at h
  unfold servedRoots
  split at h
  · rename_i he
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    simp [he, h.1]
  · rename_i he
    simp only [he, Bool.false_eq_true, ite_false, List.mem_map]
    split at h
    · rename_i name rest'
      simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
      obtain ⟨r', hl, rfl, -, -⟩ := h
      exact ⟨(name, r'), mem_of_lookup _ _ _ hl, rfl⟩
    · simp at h

/-- Whatever the file system (its links may point anywhere, so `real` is any function) and
whatever the request, every file `respond` reads is at a real path inside one of the roots the site
serves (`servedRoots`: its root, or the mounted sites' roots): the read happens only after
`locate` resolved the path and `inside` accepted it against the root `mountOf` picked. Which mount
a path below `/<token>/<name>/` reads from is not stated here. -/
theorem respond_reads_inside (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray)
    (site : Site) (req : Request) (log : List System.FilePath) :
    ∃ reads, ((respond (traceFS real kind bytes) site req).run log).2 = reads ++ log ∧
      ∀ p ∈ reads, ∃ r ∈ servedRoots site, inside r p = true := by
  simp only [respond, locate_trace, pure_bind]
  repeat' split
  all_goals first
    | exact ⟨[], rfl, by simp⟩
    | exact ⟨[_], rfl, by
        simp only [List.mem_singleton, forall_eq]
        exact ⟨_, mountOf_root _ _ _ _ _ ‹mountOf _ _ = some _›,
          locPure_file _ _ _ _ _ ‹locPure _ _ _ _ = .file _›⟩⟩

/-- A request the server does not admit (a `Host` other than its own, a foreign `Origin`, or
`Sec-Fetch-Site: cross-site`) reads nothing. -/
theorem respond_unadmitted (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray)
    (site : Site) (req : Request) (log : List System.FilePath) (h : admitted site req = false) :
    ((respond (traceFS real kind bytes) site req).run log).2 = log := by
  simp [respond, h]
  rfl

/-- A server without a token serves no target: every path must start with the token. -/
theorem stripToken_empty (target : String) : stripToken "" target = none := by
  simp [stripToken]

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

/-- `wellEncoded` of a character other than `%` and the rest. -/
private theorem wellEncoded_cons (c : Char) (x : List Char) (hc : c ≠ '%') :
    wellEncoded (c :: x) = (unreserved c && wellEncoded x) := by
  rw [wellEncoded.eq_def]
  split
  · simp at *
  · rename_i h; simp at h; exact absurd h.1 hc
  · rename_i h; simp only [List.cons.injEq] at h; obtain ⟨rfl, rfl⟩ := h; rfl

/-- A well-encoded text followed by another is well-encoded as the other is. -/
private theorem wellEncoded_append (l m : List Char) (h : wellEncoded l = true) :
    wellEncoded (l ++ m) = wellEncoded m := by
  induction l using wellEncoded.induct with
  | case1 => simp
  | case2 a b r ih =>
    simp only [wellEncoded, Bool.and_eq_true] at h
    simp only [List.cons_append, wellEncoded, h.1.1, h.1.2, Bool.true_and]
    exact ih h.2
  | case3 c r hc ih =>
    by_cases hp : c = '%'
    · subst hp
      rcases r with _ | ⟨a, _ | ⟨b, r⟩⟩
      · simp [wellEncoded, unreserved] at h
      · simp [wellEncoded, unreserved] at h
      · exact (hc a b r rfl rfl).elim
    · rw [wellEncoded_cons _ _ hp, Bool.and_eq_true] at h
      rw [List.cons_append, wellEncoded_cons _ _ hp, h.1, Bool.true_and]
      exact ih h.2

/-- An invariant of every step of `ByteArray.foldl` holds of its result. -/
private theorem foldl_inv {β : Type} (P : β → Prop) (f : β → UInt8 → β) (init : β) (as : ByteArray)
    (h0 : P init) (hs : ∀ b x, P b → P (f b x)) : P (as.foldl f init) := by
  unfold ByteArray.foldl ByteArray.foldlM
  simp only [Nat.le_refl, dite_true]
  suffices ∀ i j b, P b → P (Id.run (ByteArray.foldlM.loop (m := Id) (fun b x => pure (f b x)) as
      as.size (Nat.le_refl _) i j b)) from this _ _ _ h0
  intro i
  induction i with
  | zero => intro j b hb; unfold ByteArray.foldlM.loop; split <;> exact hb
  | succ i ih =>
    intro j b hb
    unfold ByteArray.foldlM.loop
    split
    · exact ih _ _ (hs _ _ hb)
    · exact hb

set_option maxRecDepth 100000 in
/-- A byte `encodeSegment` keeps is an unreserved character. -/
private theorem ok_unreserved : ∀ n, n < 256 →
    ((n ≥ 0x30 && n ≤ 0x39) || (n ≥ 0x41 && n ≤ 0x5A) || (n ≥ 0x61 && n ≤ 0x7A) ||
      n == 0x2D || n == 0x2E || n == 0x5F || n == 0x7E) = true →
    unreserved (Char.ofNat n) = true := by
  decide

/-- Every digit `hexByteUpper` writes is an upper-case hex digit. -/
private theorem digit_hex : ∀ n, n < 16 → upperHex (Ideil.Core.Hex.digitUpper n) = true := by
  decide

/-- `encodeSegment` writes only unreserved characters and `%XX` escapes, so a redirect's segment
holds no `/`, `?`, `#`, space or control character, whatever the name. -/
theorem encodeSegment_wellEncoded (s : String) : wellEncoded (encodeSegment s).toList = true := by
  unfold encodeSegment
  apply foldl_inv (fun acc : String => wellEncoded acc.toList = true)
  · rfl
  · intro acc b hacc
    simp only
    split
    · rename_i hok
      rw [String.toList_push, wellEncoded_append _ _ hacc]
      have := ok_unreserved b.toNat b.toNat_lt (by
        simp only [ge_iff_le, UInt8.le_iff_toNat_le, Bool.or_eq_true, Bool.and_eq_true,
          decide_eq_true_eq, beq_iff_eq] at hok
        have e : ∀ k : UInt8, b = k ↔ b.toNat = k.toNat := fun k => UInt8.toNat_inj.symm
        simp only [e] at hok
        simpa using hok)
      simp [wellEncoded, this]
    · rw [String.toList_append, String.toList_append, List.append_assoc,
        wellEncoded_append _ _ hacc]
      simp only [Ideil.Core.Hex.hexByteUpper, String.toList_ofList]
      have h1 := digit_hex (b.toNat / 16 % 16) (Nat.mod_lt _ (by decide))
      have h2 := digit_hex (b.toNat % 16) (Nat.mod_lt _ (by decide))
      have e1 : Ideil.Core.Hex.digitUpper (b.toNat / 16) =
          Ideil.Core.Hex.digitUpper (b.toNat / 16 % 16) := by
        simp [Ideil.Core.Hex.digitUpper]
      have e2 : Ideil.Core.Hex.digitUpper b.toNat = Ideil.Core.Hex.digitUpper (b.toNat % 16) := by
        simp [Ideil.Core.Hex.digitUpper]
      rw [e1, e2]
      simp [wellEncoded, h1, h2]

/-- A site for the evaluated checks below. -/
private def site0 : Site := { root := "/site", port := 41000, token := "tk" }

/-- A request of that site's page `a.html`. -/
private def req0 : Request :=
  { method := "GET", target := "/tk/a.html", host? := some "127.0.0.1:41000" }

-- The hypotheses can be met (evaluated: `resolvePath` decodes with a `while` loop): on a disk
-- whose every path is a file at itself the page is read; a link out of the site and a foreign
-- `Host` read nothing; a name with a space and a slash is encoded.
#guard ((respond (traceFS some (fun _ => some .file) (fun _ => .empty)) site0 req0).run []).2 ==
  [("/site/a.html" : System.FilePath)]
#guard ((respond (traceFS (fun p => if p == "/site/a.html" then some "/etc/x" else some p)
  (fun _ => some .file) (fun _ => .empty)) site0 req0).run []).2 == []
#guard ((respond (traceFS some (fun _ => some .file) (fun _ => .empty)) site0
  { req0 with host? := some "evil.example:41000" }).run []).2 == []
#guard encodeSegment "a b/é" == "a%20b%2F%C3%A9"
-- With mounts, a page of a mounted site is read under that mount's root.
#guard ((respond (traceFS some (fun _ => some .file) (fun _ => .empty))
  { site0 with mounts := [("ref", "/books/ref")] } { req0 with target := "/tk/ref/a.html" }).run
  []).2 == [("/books/ref/a.html" : System.FilePath)]

end IdeilProofs.Project.Serve
