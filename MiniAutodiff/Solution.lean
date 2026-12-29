import MiniAutodiff.Reverse

namespace MiniAutodiff

theorem reused_gradient (x : Vec) : gradient x reused 0 = 2 * x 0 + 1 := by
  rw [coefficient]
  simp [reused, forward, eval, unit]
  omega

/-- Why does the expansion really determine the linear coefficient?
Two candidates would differ by a multiple of every nonzero step. -/
theorem unique_coefficient (e : Expr) (x : Vec) (i : Nat) (c : Int)
    (candidate : ∀ t : Int, ∃ r : Int,
      eval (perturb x (unit i) t) e = eval x e + t * c + t^2 * r) :
    c = gradient x e i := by
  let step : Int := (c - gradient x e i).natAbs + 1
  obtain ⟨r, hr⟩ := candidate step
  obtain ⟨s, hs⟩ := gradient_expansion e x i step
  have hn : step ≠ 0 := by unfold step; omega
  have divides : step ∣ c - gradient x e i := by
    apply Int.dvd_of_mul_dvd_mul_left hn
    refine ⟨s - r, ?_⟩
    grind
  by_cases e : c = gradient x e i
  · exact e
  · have large := Nat.le_of_dvd (by omega) (Int.natAbs_dvd_natAbs.mpr divides)
    unfold step at large
    omega

end MiniAutodiff
