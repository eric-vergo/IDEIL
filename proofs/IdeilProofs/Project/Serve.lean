/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve

/-!
# The static site server

These are properties of `Ideil.Project.Serve`, the in-process server of the manual and of the
blueprint sites:

* The path resolution of a request target gives only plain segments.
* Take any file system that stands in for the disk. The server reads a file, and sends a file in
  its answer, only at a real path in the real path of a root that it serves. This is its root, or
  the root of a mounted site.
* The server reads nothing for a request that it does not admit.
* The path segments of a redirect are percent-encoded to unreserved characters and `%XX`.

The file system is a parameter of `respond` (`FS`). The theorems are true for each model of it,
with links at any location. They do not cover two items. The first is that `FS.disk.realPath` is
`realpath(3)` (the C library). The second is a link that is put into the real path between the
check and the read. The server answers the second with a check that is outside these theorems: it
opens the file of an answer one time, checks the path of the open file against the served roots,
and reads only from that descriptor (`Ideil.Project.Serve.openInside`, `FS.answer`; tested in
`LeanTests/ServeHardening.lean`).

## Main statements

* `IdeilProofs.Project.Serve.resolvePath_no_dotdot`: a resolved file or directory has no `..`
  segment.
* `IdeilProofs.Project.Serve.resolvePath_segments`: no resolved segment is `..`, `.` or empty, and
  no resolved segment holds a backslash.
* `IdeilProofs.Project.Serve.resolvePath_nul`: the server refuses a target whose decoded path holds
  a NUL.
* `IdeilProofs.Project.Serve.respond_reads_inside`: each file that `respond` reads, and the file
  whose bytes its answer sends, is at a real path in a root that the site serves.
* `IdeilProofs.Project.Serve.respond_unadmitted`: a request with a foreign `Host` or `Origin`, or a
  request sent cross-site, reads nothing.
* `IdeilProofs.Project.Serve.stripToken_empty`: without a token, the server serves no target.
* `IdeilProofs.Project.Serve.encodeSegment_wellEncoded`: `encodeSegment` writes only unreserved
  characters and `%XX` escapes.
-/

namespace IdeilProofs.Project.Serve

open Ideil.Project.Serve
open System (FilePath)

/-- The path resolution of the server never gives a `..` segment. For each request target, a
resolved file or directory has no `..` segment. This statement does not say that the file that the
server opens is in its root. That is a property of `respond` over its file system
(`respond_reads_inside`), not a property of the path alone. -/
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

/-- No segment of a resolved file or directory is `..`, `.` or empty, and no segment holds a
backslash. Thus the segments that `respond` joins under the root are plain names. -/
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

/-- The server refuses (`.forbidden`) a target whose path is absolute and whose percent-decoded
form holds a NUL. The position of the NUL has no effect. -/
theorem resolvePath_nul (t p : String)
    (hs : (((t.splitOn "?").headD "").splitOn "#" |>.headD "").startsWith "/")
    (hd : Ideil.Core.Url.percentDecode (((t.splitOn "?").headD "").splitOn "#" |>.headD "") =
      some p)
    (hn : p.contains '\x00') : resolvePath t = .forbidden := by
  simp only [resolvePath, hs, hd, hn]
  simp

/-- A file system for the proofs. It resolves links with any function `real`, and gives kinds with
any function `kind` and contents with `bytes`. It writes every read of a file, of its size or of
its bytes, to a log (the state). -/
def traceFS (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray) :
    FS (StateM (List System.FilePath)) where
  realPath p := pure (real p)
  stat p := pure (kind p)
  size p := do modify (p :: ·); pure (bytes p).size
  readRange p off len := do modify (p :: ·); pure ((bytes p).extract off (off + len))
  pageHead p len f := do modify (p :: ·); pure (f ((bytes p).extract 0 len))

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
  obtain ⟨l₁, l₂, rfl, -⟩ := List.lookup_eq_some_iff.mp h
  simp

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

/-- The answer `fileReply` sends bytes only from its file. -/
private theorem fileReply_file (rp p : FilePath) (x : ByteArray × Nat × Nat)
    (h : (fileReply rp x).file? = some p) : p = rp := by
  unfold fileReply Reply.file? at h
  by_cases hl : x.2.2 == 0 <;> simp [hl] at h
  exact h.symm

/-- `fileAnswer` over `traceFS` reads only the file `rp`, and its answer sends bytes only from `rp`.
-/
private theorem fileAnswer_trace (real : FilePath → Option FilePath)
    (kind : FilePath → Option Ideil.Rt.IO.Kind) (bytes : FilePath → ByteArray) (req : Request)
    (name : String) (rp : FilePath) (pol : Option String) (log : List FilePath) :
    ∃ reads, ((fileAnswer (traceFS real kind bytes) req name rp pol).run log).2 = reads ++ log ∧
      (∀ p ∈ reads, p = rp) ∧
      ∀ p, ((fileAnswer (traceFS real kind bytes) req name rp pol).run log).1.file? = some p →
        p = rp := by
  cases pol with
  | some q =>
    exact ⟨[rp], rfl, by simp, fun p hp => fileReply_file rp p _ hp⟩
  | none =>
    by_cases hh : (contentType name).startsWith "text/html" = true
    · refine ⟨[rp, rp], ?_, by simp, fun p hp => ?_⟩
      · simp [fileAnswer, traceFS, hh, StateT.run, bind, StateT.bind, modify, modifyGet,
          MonadStateOf.modifyGet, StateT.modifyGet, pure, StateT.pure]
      · simp [fileAnswer, traceFS, hh, StateT.run, bind, StateT.bind, modify, modifyGet,
          MonadStateOf.modifyGet, StateT.modifyGet, pure, StateT.pure] at hp
        exact fileReply_file rp p _ hp
    · refine ⟨[rp], ?_, by simp, fun p hp => ?_⟩
      · simp [fileAnswer, traceFS, hh, StateT.run, bind, StateT.bind, modify, modifyGet,
          MonadStateOf.modifyGet, StateT.modifyGet, pure, StateT.pure]
      · simp [fileAnswer, traceFS, hh, StateT.run, bind, StateT.bind, modify, modifyGet,
          MonadStateOf.modifyGet, StateT.modifyGet, pure, StateT.pure] at hp
        exact fileReply_file rp p _ hp

/-- Take any file system and any request. The links of the file system can go to any location,
thus `real` is any function. Then each file that `respond` reads (its size or its bytes) is at a
real path in one of the roots that the site serves (`servedRoots`), and so is the file whose bytes
the answer sends (`Reply.file?`). These are its root and the roots of the mounted sites. The read
occurs only after `locate` resolved the path and `inside` accepted it against the root that
`mountOf` selected. This statement does not say from which mount a path below
`/<token>/<name>/` reads. -/
theorem respond_reads_inside (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray)
    (site : Site) (req : Request) (log : List System.FilePath) :
    ∃ reads, ((respond (traceFS real kind bytes) site req).run log).2 = reads ++ log ∧
      (∀ p ∈ reads, ∃ r ∈ servedRoots site, inside r p = true) ∧
      ∀ p, ((respond (traceFS real kind bytes) site req).run log).1.file? = some p →
        ∃ r ∈ servedRoots site, inside r p = true := by
  simp only [respond, locate_trace, pure_bind]
  repeat' split
  all_goals first
    | exact ⟨[], rfl, by simp, fun p hp => by simp [Reply.ofBytes, Reply.file?] at hp⟩
    | (obtain ⟨reads, hrun, hin, hout⟩ := fileAnswer_trace real kind bytes req _ _ _ log
       have hr : ∃ r ∈ servedRoots site, inside r _ = true :=
         ⟨_, mountOf_root _ _ _ _ _ ‹mountOf _ _ = some _›,
           locPure_file _ _ _ _ _ ‹locPure _ _ _ _ = .file _›⟩
       exact ⟨reads, hrun, fun p hp => (hin p hp) ▸ hr, fun p hp => (hout p hp) ▸ hr⟩)

/-- A request that the server does not admit reads nothing. Such a request has a `Host` other than
the host of the server, a foreign `Origin`, or `Sec-Fetch-Site: cross-site`. -/
theorem respond_unadmitted (real : System.FilePath → Option System.FilePath)
    (kind : System.FilePath → Option Ideil.Rt.IO.Kind) (bytes : System.FilePath → ByteArray)
    (site : Site) (req : Request) (log : List System.FilePath) (h : admitted site req = false) :
    ((respond (traceFS real kind bytes) site req).run log).2 = log := by
  simp only [respond, h, Bool.not_false, ↓reduceIte, StateT.run_pure]
  rfl

/-- A server without a token serves no target, because each path must start with the token. -/
theorem stripToken_empty (target : String) : stripToken "" target = none := by
  simp [stripToken]

/-- True if `c` is a character that `encodeSegment` keeps as it is: an ASCII letter or digit, `-`,
`.`, `_`, `~` (RFC 3986's unreserved set). -/
def unreserved (c : Char) : Bool :=
  ('0' ≤ c && c ≤ '9') || ('A' ≤ c && c ≤ 'Z') || ('a' ≤ c && c ≤ 'z') ||
    c == '-' || c == '.' || c == '_' || c == '~'

/-- An upper-case hex digit. -/
def upperHex (c : Char) : Bool := ('0' ≤ c && c ≤ '9') || ('A' ≤ c && c ≤ 'F')

/-- True if the text is percent-encoded: unreserved characters and `%XX` escapes with upper-case
digits, nothing else. -/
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

-- `decide` checks this for each of the 256 byte values, which unfolds deeper than the default
-- recursion limit.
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

/-- `encodeSegment` writes only unreserved characters and `%XX` escapes. Thus, for each name, a
segment of a redirect holds no `/`, `?`, `#`, space or control character. -/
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
-- whose every path is a file at itself the page is read (its size, then its head for the policy); a
-- link out of the site and a foreign `Host` read nothing; a name with a space and a slash is
-- encoded.
#guard ((respond (traceFS some (fun _ => some .file) (fun _ => .empty)) site0 req0).run []).2 ==
  [("/site/a.html" : System.FilePath), "/site/a.html"]
#guard ((respond (traceFS (fun p => if p == "/site/a.html" then some "/etc/x" else some p)
  (fun _ => some .file) (fun _ => .empty)) site0 req0).run []).2 == []
#guard ((respond (traceFS some (fun _ => some .file) (fun _ => .empty)) site0
  { req0 with host? := some "evil.example:41000" }).run []).2 == []
#guard encodeSegment "a b/é" == "a%20b%2F%C3%A9"
-- With mounts, a page of a mounted site is read under that mount's root.
#guard ((respond (traceFS some (fun _ => some .file) (fun _ => .empty))
  { site0 with mounts := [("ref", "/books/ref")] } { req0 with target := "/tk/ref/a.html" }).run
  []).2 == [("/books/ref/a.html" : System.FilePath), "/books/ref/a.html"]

end IdeilProofs.Project.Serve
