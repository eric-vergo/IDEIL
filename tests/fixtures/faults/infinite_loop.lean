-- Fault fixture: an evaluation that never terminates.
-- It is NOT evaluated on open: the `#eval` is commented out. To exercise a hang, a test
-- copies this file and uncomments the last line (or types it), then checks that the UI
-- stays responsive and that cancelling or killing the `lean` child works
-- (`signal SIGKILL child:lean` in tests/harness, `App.kill_child("lean")` in Python).
partial def loop : Nat → Nat
  | n => loop (n + 1)

-- #eval loop 0
