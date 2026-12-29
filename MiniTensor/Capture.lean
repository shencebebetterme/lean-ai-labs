import MiniTensor.AttentionScore

namespace MiniTensor.Capture

/-- Seven storage words with offset 1 and strides (3, 1). The two rows of
outputs were measured with one-hot queries in row order. -/
structure Record where
  storage : _root_.Vector Int 7
  output : _root_.Vector (_root_.Vector Int 2) 2

def input (r : Record) : Matrix 2 2 := keyView.matrix r.storage.get
def observed (r : Record) : Matrix 2 2 := fun i => (r.output.get i).get

def Matches (r : Record) : Prop :=
  ∀ i j, observed r i j = scores (basis i) (input r) j

instance (r : Record) : Decidable (Matches r) := by unfold Matches; infer_instance

/-- Extending the measured rows linearly gives the right scores for all
integer queries, even those absent from the run. -/
def Spec (r : Record) := ∀ q, mul q (observed r) = scores q (input r)

theorem sound {r : Record} (h : Matches r) : Spec r := by
  intro q
  funext j
  have e : (fun i => observed r i j) = input r j := by
    funext i
    exact (h i j).trans (select i (input r j))
  exact congrArg (dot q) e

end MiniTensor.Capture
