import MiniCollectives.Ring

namespace MiniCollectives.Capture

abbrev Row := Vector Int 4
structure Record where
  inputs : Row
  tokens : Vector Row 4
  totals : Vector Row 4
  reference : Row

def Matches (r : Record) :=
  (∀ (k : Fin 4) (i : Rank 3),
    (r.tokens.get k).get i = (run 1 r.inputs.get k.val).token i ∧
    (r.totals.get k).get i = (run 1 r.inputs.get k.val).total i) ∧
  ∀ i, r.reference.get i = (r.totals.get 3).get i

instance (r : Record) : Decidable (Matches r) := by unfold Matches; infer_instance

def Spec (r : Record) :=
  (∀ (k : Fin 4) (i : Rank 3),
    (r.tokens.get k).get i = atRank r.inputs.get (i.val + k.val)) ∧
  ∀ i, (r.totals.get 3).get i = (List.ofFn r.inputs.get).sum ∧
    r.reference.get i = (List.ofFn r.inputs.get).sum

/-- Both the separate all-reduce and the ring agree with a sum over inputs.
Intermediate messages must also carry values from the correct input ranks. -/
theorem sound {r : Record} (h : Matches r) : Spec r := by
  constructor
  · intro k i
    rw [(h.1 k i).1, token_origin, Nat.mul_one]
  · intro i
    have e := (h.1 3 i).2.trans (all_reduce r.inputs.get i)
    exact ⟨e, (h.2 i).trans e⟩

end MiniCollectives.Capture
