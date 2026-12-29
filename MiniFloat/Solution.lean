import MiniFloat.E2M1

namespace MiniFloat

/-- Starting at 2, can any number of half-unit updates change the sum? -/
def repeatHalf : Nat → Mag
  | 0 => .m4
  | n+1 => add (repeatHalf n) .m1

theorem stuck (n : Nat) : repeatHalf n = .m4 := by
  induction n with
  | zero => rfl
  | succ n ih => rw [repeatHalf, ih]; decide

/-- Keep the sum in the exact eighth-unit grid and round only once. -/
def once (n : Nat) : Mag := quantize (16 + 4 * n)

theorem delayed_rounding (n : Nat) : once n = repeatHalf n ↔ n ≤ 1 := by
  rw [stuck]
  unfold once quantize
  repeat' split
  all_goals simp <;> omega

end MiniFloat
