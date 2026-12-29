import Std

/-!
# Batch statistics and normalized outputs

The replay merges counts, sums and sums of squares. Its specification uses
all unordered pairs in the original batch. With exact arithmetic, both
compute n times the sum of squared deviations from the batch mean.
-/
namespace MiniAutodiff.BatchNorm

structure Moments where
  n : Int
  total : Int
  squares : Int

def moments (xs : List Int) : Moments :=
  ⟨xs.length, xs.sum, (xs.map fun x => x * x).sum⟩

def join (p q : Moments) : Moments :=
  ⟨p.n + q.n, p.total + q.total, p.squares + q.squares⟩

def merge (chunks : List (List Int)) : Moments :=
  (chunks.map moments).foldr join ⟨0, 0, 0⟩

theorem merge_flatten (chunks : List (List Int)) :
    merge chunks = moments chunks.flatten := by
  induction chunks with
  | nil => rfl
  | cons part parts ih =>
    change join (moments part) (merge parts) = moments (part ++ parts.flatten)
    rw [ih]
    simp [moments, join, List.sum_append]

def Moments.energy (p : Moments) := p.n * p.squares - p.total * p.total

def pairSum : List Int → Int
  | [] => 0
  | x :: xs => (xs.map fun y => (x - y) * (x - y)).sum + pairSum xs

private theorem deviations (x b : Int) (xs : List Int) :
    (xs.map fun y => (x - b * y) * (x - b * y)).sum =
      (xs.length : Int) * x * x - 2 * x * b * xs.sum + b * b * (moments xs).squares := by
  induction xs with
  | nil => simp [moments]
  | cons y ys ih =>
    rw [List.map_cons, List.sum_cons, ih]
    simp only [moments, List.length_cons, List.sum_cons, List.map_cons, Int.natCast_add,
      Int.natCast_one]
    grind

/-- Pairwise distances include cross-chunk terms, even for singleton chunks. -/
theorem pair_identity (xs : List Int) : pairSum xs = (moments xs).energy := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    have d := deviations x 1 xs
    simp only [Int.one_mul, Int.mul_one] at d
    rw [pairSum, d, ih]
    simp only [moments, Moments.energy, List.length_cons, List.sum_cons, List.map_cons,
      Int.natCast_add, Int.natCast_one]
    grind

/-- With numerator S - n*x for each centered input, dividing the left
side by n² yields the usual sum of squares around the sample mean. -/
theorem centered_identity (xs : List Int) :
    let n : Int := xs.length
    (xs.map fun x => (xs.sum - n * x) * (xs.sum - n * x)).sum = n * pairSum xs := by
  dsimp only
  rw [deviations, pair_identity]
  simp only [moments, Moments.energy]
  grind

/-- Buffer means, buffer variances and emitted normalized outputs use Q16.
The modeled epsilon is 1/100000. No square-root implementation is trusted. -/
def ticks : Int := 65536
def epsilonDen : Int := 100000

private def twiceSquared (u : Int) : Int :=
  4 * ticks * ticks * epsilonDen * u * u

/-- The signed output tick y lies strictly inside half a tick of
    ticks * u * sqrt(epsilonDen / d).
The inequalities square both nonnegative endpoints. Exact ties fail closed. -/
def InCell (u d y : Int) : Prop :=
  let z : Int := 2 * (y.natAbs : Int)
  0 < d ∧ (0 < y → 0 < u) ∧ (y < 0 → u < 0) ∧
  (y = 0 ∨ (z - 1) * (z - 1) * d < twiceSquared u) ∧
  twiceSquared u < (z + 1) * (z + 1) * d

instance (u d y : Int) : Decidable (InCell u d y) := by
  unfold InCell
  infer_instance

private theorem InCell.abs_le {u d y z : Int} (hy : InCell u d y) (hz : InCell u d z) :
    y.natAbs ≤ z.natAbs := by
  obtain ⟨hd, _, _, lo, _⟩ := hy
  obtain ⟨_, _, _, _, hi⟩ := hz
  rcases lo with he | lo
  · simp [he]
  apply Nat.le_of_not_gt
  intro bad
  have edge : 2 * (z.natAbs : Int) + 1 ≤ 2 * (y.natAbs : Int) - 1 := by omega
  have sep := Int.mul_le_mul_of_nonneg_right
    (Int.mul_self_le_mul_self (by omega) edge) (Int.le_of_lt hd)
  exact Int.not_lt_of_ge sep (Int.lt_trans lo hi)

theorem InCell.unique {u d y z : Int} (hy : InCell u d y) (hz : InCell u d z) :
    y = z := by
  have eq := Nat.le_antisymm (hy.abs_le hz) (hz.abs_le hy)
  obtain ⟨_, a, b, _⟩ := hy
  obtain ⟨_, c, d, _⟩ := hz
  rcases Int.natAbs_eq_natAbs_iff.mp eq with e | e <;> omega

/-- Clearing a positive common denominator preserves the rounding cell. -/
theorem InCell.scale_iff {u d y w : Int} (hw : 0 < w) :
    InCell (u * w) (d * (w * w)) y ↔ InCell u d y := by
  have ww := Int.mul_pos hw hw
  have pos {x k : Int} (hk : 0 < k) : 0 < x * k ↔ 0 < x :=
    ⟨fun h => Int.pos_of_mul_pos_left h hk, fun h => Int.mul_pos h hk⟩
  have neg : u * w < 0 ↔ u < 0 :=
    ⟨fun h => Int.neg_of_mul_neg_left h hw, fun h => Int.mul_neg_of_neg_of_pos h hw⟩
  have square : twiceSquared (u * w) = twiceSquared u * (w * w) := by
    unfold twiceSquared
    grind
  simp only [InCell, pos ww, pos hw, neg, square, ← Int.mul_assoc _ d (w * w),
    Int.mul_lt_mul_right ww]

def Fits (numerator : Int → Int) (d : Int) (xs ys : List Int) :=
  xs.length = ys.length ∧ ∀ p ∈ xs.zip ys, InCell (numerator p.1) d p.2

instance (u : Int → Int) (d : Int) (xs ys : List Int) : Decidable (Fits u d xs ys) := by
  unfold Fits
  infer_instance

def UniqueOutputs (u : Int → Int) (d : Int) (xs ys : List Int) : Prop :=
  Fits u d xs ys ∧ ∀ zs, Fits u d xs zs → zs = ys

theorem Fits.unique {u : Int → Int} {d : Int} {xs ys : List Int}
    (h : Fits u d xs ys) : UniqueOutputs u d xs ys := by
  refine ⟨h, ?_⟩
  intro zs hz
  induction xs generalizing ys zs with
  | nil =>
    simp [Fits] at h hz
    rw [List.length_eq_zero_iff.mp hz.symm, List.length_eq_zero_iff.mp h.symm]
  | cons x xs ih =>
    cases ys with
    | nil => simp [Fits] at h
    | cons y ys =>
      cases zs with
      | nil => simp [Fits] at hz
      | cons z zs =>
        simp only [Fits, List.length_cons, Nat.succ.injEq, List.zip_cons_cons,
          List.forall_mem_cons] at h hz
        exact congr (congrArg List.cons (hz.2.1.unique h.2.1))
          (ih ⟨h.1, h.2.2⟩ zs ⟨hz.1, hz.2.2⟩)

end MiniAutodiff.BatchNorm
