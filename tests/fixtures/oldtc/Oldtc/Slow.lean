/-! WP5-O1: the syntactic outline shows while the engine is busy (the `#eval` sleeps); the engine's
answer then replaces it, keeping `even`/`odd` that the server omits inside `mutual` (WP5-O1b). -/
namespace Slow

mutual
  def even : Nat → Bool
    | 0 => true
    | n+1 => odd n
  def odd : Nat → Bool
    | 0 => false
    | n+1 => even n
end

#eval IO.sleep 6000

theorem after : even 2 = true := rfl

end Slow
