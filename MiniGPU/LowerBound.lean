import MiniGPU.Tile

/-! A counting proof. The inputs here are fixed in advance. Each physical
slot returns one bit in each test. The tester may pick any binary patterns. -/
namespace MiniGPU

variable {n : Nat}

/-- Pack the first k observations into a natural number. -/
def tag (tests : Nat → Fin n → Bool) (slot : Fin n) : Nat → Nat
  | 0 => 0
  | k+1 => 2 * tag tests slot k + (if tests k slot then 1 else 0)

theorem tag_lt (tests : Nat → Fin n → Bool) (s : Fin n) (k : Nat) :
    tag tests s k < 2^k := by
  induction k with
  | zero => simp [tag]
  | succ k ih => rw [tag, Nat.pow_succ]; split <;> omega

theorem agreement (tests : Nat → Fin n → Bool) (s t : Fin n) (k : Nat)
    (h : tag tests s k = tag tests t k) :
    ∀ i, i < k → tests i s = tests i t := by
  induction k with
  | zero => intro i hi; omega
  | succ k ih =>
    rw [tag, tag] at h
    intro i hi
    by_cases e : i = k
    · subst i
      cases a : tests k s <;> cases b : tests k t <;> simp [a, b] at h ⊢ <;> omega
    · apply ih _ i (by omega)
      split at h <;> split at h <;> omega

/-- An injective encoding of n slots needs at least n bit strings. -/
theorem capacity (tests : Nat → Fin n → Bool) (k : Nat)
    (separates : ∀ s t, (∀ i, i < k → tests i s = tests i t) → s = t) :
    n ≤ 2^k := by
  let encode := fun s => tag tests s k
  have uniq : ((List.finRange n).map encode).Nodup := by
    apply List.pairwise_map.mpr
    exact List.Pairwise.imp (fun {a b} hab eq =>
      hab (separates a b (agreement tests a b k eq))) (List.nodup_finRange n)
  have sub : (List.finRange n).map encode ⊆ List.range (2^k) := by
    intro t ht
    obtain ⟨s, _, rfl⟩ := List.mem_map.mp ht
    exact List.mem_range.mpr (tag_lt tests s k)
  simpa using uniq.length_le_of_subset sub

/-- A tester distinguishing every pair of routes also distinguishes the
constant routes. This reduction connects the counting bound to `nine_iff`. -/
theorem need_nine (tests : Nat → Slot → Bool) (k : Nat)
    (complete : ∀ f g : Route,
      (∀ i, i < k → observe f (tests i) = observe g (tests i)) → f = g) :
    9 ≤ k := by
  have enough : 512 ≤ 2^k := by
    apply capacity tests k
    intro s t h
    have eq := complete (fun _ => s) (fun _ => t) (fun i hi => funext fun _ => h i hi)
    exact congrFun eq (0, 0)
  apply Nat.le_of_not_lt
  intro small
  exact (Nat.not_lt.mpr enough) (Nat.pow_lt_pow_right (by decide : 1 < 2) small)

end MiniGPU
