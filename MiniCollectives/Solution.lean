import MiniCollectives.Ring

namespace MiniCollectives

theorem flat_span {n : Nat} (s r k : Nat) (v : Int) :
    span s (fun _ : Rank n => v) r k = k * v := by
  induction k with
  | zero => simp [span]
  | succ k ih => simp [span, ih, atRank, Int.add_mul]

/-- Constant payloads fail to diagnose any incorrect stride. -/
theorem uniform_blind {n : Nat} (s : Nat) (v : Int) (i : Rank n) :
    (run s (fun _ => v) n).total i = (run 1 (fun _ => v) n).total i := by
  simp only [running_sum, flat_span]

end MiniCollectives
