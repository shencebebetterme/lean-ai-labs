import MiniCompiler.Half

namespace MiniCompiler

/-- Two spellings of 2x. A cheap analysis notices evenness in only one. -/
def doubled := Term.half (.twice (.arg 0))
def repeated := Term.half (.add (.arg 0) (.arg 0))

theorem removes_bias : lower unknown doubled = .shr (.twice (.arg 0)) := rfl

theorem retains_bias :
    lower unknown repeated = .shr (.biasNeg (.add (.arg 0) (.arg 0))) := rfl

theorem same_value (env : Env) :
    execute env (lower unknown doubled) = env 0 ∧
    execute env (lower unknown repeated) = env 0 := by
  have h : ∀ i, (unknown i).Holds (env i) := by simp [unknown, Facts.Holds]
  rw [lower_correct h, lower_correct h]
  simp only [doubled, repeated, eval, Int.tdiv_eq_ediv, Int.dvd_iff_emod_eq_zero,
    show (2 : Int).sign = 1 by decide]
  repeat' split
  all_goals omega

end MiniCompiler
