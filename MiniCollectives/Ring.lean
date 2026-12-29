import Std

/-!
# Scalar ring all-reduce

Rank i receives one token from rank i + stride each synchronous round.
Its old total stays local. Each packet contains just the latest token.
-/
namespace MiniCollectives

abbrev Inputs (n : Nat) := Fin n → Int

structure State (n : Nat) where
  token : Inputs n
  total : Inputs n

variable {n : Nat}
abbrev Rank (n : Nat) := Fin (n+1)

def atRank (x : Inputs (n+1)) (r : Nat) : Int := x ⟨r % (n+1), Nat.mod_lt _ (by omega)⟩

def step (stride : Nat) (s : State (n+1)) : State (n+1) :=
  let incoming := fun i : Rank n => atRank s.token (i.val + stride)
  ⟨incoming, fun i => s.total i + incoming i⟩

def run (stride : Nat) (x : Inputs (n+1)) : Nat → State (n+1)
  | 0 => ⟨x, x⟩
  | k+1 => step stride (run stride x k)

/-- A specification written as a walk over original inputs. -/
def span (stride : Nat) (x : Inputs (n+1)) (r : Nat) : Nat → Int
  | 0 => 0
  | k+1 => span stride x r k + atRank x (r + k * stride)

theorem token_origin (stride : Nat) (x : Inputs (n+1)) (k : Nat) (i : Rank n) :
    (run stride x k).token i = atRank x (i.val + k * stride) := by
  induction k generalizing i with
  | zero => simp [run, atRank, Nat.mod_eq_of_lt i.isLt]
  | succ k ih =>
    simp only [run, step, atRank, ih, Nat.succ_mul]
    apply congrArg x
    apply Fin.ext
    simp only [Nat.mod_add_mod]
    congr 1
    omega

theorem running_sum (stride : Nat) (x : Inputs (n+1)) (k : Nat) (i : Rank n) :
    (run stride x k).total i = span stride x i.val (k+1) := by
  induction k with
  | zero => simp [run, span, atRank, Nat.mod_eq_of_lt i.isLt]
  | succ k ih =>
    change (run stride x k).total i + (run stride x (k+1)).token i = _
    rw [ih, token_origin]
    conv => rhs; rw [span]

/-- Remove the first term instead of the last. This gives a telescoping identity. -/
theorem head_add (x : Inputs (n+1)) (r k : Nat) :
    span 1 x r (k+1) = atRank x r + span 1 x (r+1) k := by
  induction k with
  | zero => simp [span]
  | succ k ih =>
    rw [span, ih]
    conv => rhs; rw [span]
    rw [show r + (k+1)*1 = r+1 + k*1 by omega]
    omega

theorem next_total (x : Inputs (n+1)) (r : Nat) :
    span 1 x (r+1) (n+1) = span 1 x r (n+1) := by
  rw [head_add x r n, span]
  have h : atRank x (r+1 + n*1) = atRank x r := by
    rw [show r+1 + n*1 = r + (n+1) by omega]
    simp [atRank]
  rw [h, Int.add_comm]

theorem origin_sum (x : Inputs (n+1)) (k : Nat) :
    span 1 x 0 k = ((List.range k).map (atRank x)).sum := by
  induction k with
  | zero => simp [span]
  | succ k ih => simp [span, ih, List.range_succ, List.sum_append]

/-- n rounds suffice for all n+1 ranks, including the one-rank system. -/
theorem all_reduce (x : Inputs (n+1)) (i : Rank n) :
    (run 1 x n).total i = (List.ofFn x).sum := by
  have periodic (r : Nat) : span 1 x r (n+1) = span 1 x 0 (n+1) := by
    induction r with
    | zero => rfl
    | succ r ih => rw [next_total, ih]
  have entries : (List.range (n+1)).map (atRank x) = List.ofFn x := by
    apply List.ext_getElem
    · simp
    · intro j hj _
      have h : j < n+1 := by simpa using hj
      simp [-List.ofFn_succ, atRank, Nat.mod_eq_of_lt h]
  rw [running_sum, periodic, origin_sum, entries]

def flags : Inputs 4 := fun i => 2 ^ i.val

/-- Stride two loops over the same parity class on four ranks. -/
theorem split_ring :
    List.ofFn (run 2 flags 3).total = [10, 20, 10, 20] ∧
      List.ofFn (run 1 flags 3).total = [15, 15, 15, 15] := by decide

end MiniCollectives
