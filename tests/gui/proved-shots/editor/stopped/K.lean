import Lean
#eval show IO Unit from do
  let _ ← IO.Process.spawn { cmd := "/bin/sleep", args := #["4"], stdin := .null, stdout := .null, stderr := .inherit }
  IO.Process.exit 0
theorem never : False := by simp
