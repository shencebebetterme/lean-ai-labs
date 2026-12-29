import MiniCompiler.Half

namespace MiniCompiler.Capture

structure Record where
  observed : Vector Int 256

def input (i : Fin 256) : Int := i.val - (128 : Int)

def Matches (r : Record) := ∀ i, r.observed.get i = biased (input i)

instance (r : Record) : Decidable (Matches r) := by unfold Matches; infer_instance

def Spec (r : Record) := ∀ x : Int, -128 ≤ x → x < 128 →
  ∃ i, input i = x ∧ r.observed.get i = x.tdiv 2 ∧
    (shift x = r.observed.get i ↔ 0 ≤ x ∨ x % 2 = 0)

/-- The table contains a test for every signed byte. It characterizes
exactly when the uncorrected arithmetic shift agrees on that input. -/
theorem sound {r : Record} (h : Matches r) : Spec r := by
  intro x lo hi
  let i : Fin 256 := ⟨(x + 128).toNat, by omega⟩
  have eq : input i = x := by simp [input, i]; omega
  refine ⟨i, eq, ?_⟩
  rw [h, eq, biased_exact]
  exact ⟨rfl, shift_exact x⟩

end MiniCompiler.Capture
