import MiniFloat.E2M1

namespace MiniFloat.Capture

/-- One row per sign, including its own zero. Column i represents i/8. -/
structure Record where
  positive : Vector Nat 49
  negative : Vector Nat 49

def word (r : Record) (neg : Bool) (i : Fin 49) :=
  (if neg then r.negative else r.positive).get i

def Matches (r : Record) : Prop :=
  ∀ neg i, word r neg i = (convert neg i.val).encode

instance (r : Record) : Decidable (Matches r) := by unfold Matches; infer_instance

def Spec (r : Record) : Prop :=
  ∀ neg i, ∃ m : Mag, word r neg i = (Code.mk neg m).encode ∧
    ∀ other : Mag, distance i.val m ≤ distance i.val other ∧
      (distance i.val m = distance i.val other → other = m ∨ m.code % 2 = 0)

theorem sound {r : Record} (h : Matches r) : Spec r :=
  fun neg i => ⟨quantize i.val, h neg i, nearest_even i.val⟩

end MiniFloat.Capture
