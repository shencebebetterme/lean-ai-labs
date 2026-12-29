import MiniGPU.Tile

/-! The observed bytes are 127 or 128. A plane stores one bit per observed
slot in row-major logical order, least significant bit first. -/
namespace MiniGPU.Capture

structure Record where
  planes : Vector Nat 9

def read (r : Record) (b : Fin 9) (p : Cell) : UInt8 :=
  if (r.planes.get b).testBit (rowMajor p).val then 128 else 127

def Models (r : Record) (f : Route) : Prop :=
  ∀ b : Fin 9, ∀ i : Fin 128, ∀ j : Fin 4, read r b (i, j) = observe f (probe b) (i, j)

def Matches (r : Record) := Models r tiled

instance (r : Record) : Decidable (Matches r) := by
  unfold Matches Models
  infer_instance

/-- Any fixed address function consistent with these probes must use tiled
reads. No injectivity or surjectivity of the producer is assumed. -/
def Spec (r : Record) := ∀ f, Models r f ↔ f = tiled

theorem sound {r : Record} (h : Matches r) : Spec r := by
  intro f
  constructor
  · intro observed
    apply (nine_iff _ _).mp
    intro b
    funext p
    exact (observed b p.1 p.2).symm.trans (h b p.1 p.2)
  · rintro rfl
    exact h

end MiniGPU.Capture
