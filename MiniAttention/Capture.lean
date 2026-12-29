import MiniAttention.Online

namespace MiniAttention.Capture

structure Record where
  cap : Nat
  first : List Token
  second : List Token
  a : State
  b : State
  joined : State

def plan (r : Record) := Plan.combine (.chunk r.first) (.chunk r.second)

def Matches (r : Record) :=
  Allowed r.cap (plan r).tokens ∧
  r.a = scale r.cap (raw r.first) ∧ r.b = scale r.cap (raw r.second) ∧
  r.joined = merge r.a r.b

instance (r : Record) : Decidable (Matches r) := by
  unfold Matches Allowed
  infer_instance

/-- Chunked execution preserves the unchunked ratio by cross multiplication.
The scaled state is checked even if every token is masked. -/
def Spec (r : Record) :=
  r.joined = scale r.cap (raw (r.first ++ r.second)) ∧
  r.joined.moment * (raw (r.first ++ r.second)).mass =
    (raw (r.first ++ r.second)).moment * r.joined.mass

theorem sound {r : Record} (h : Matches r) : Spec r := by
  have eq : r.joined = (plan r).run r.cap := by
    rw [h.2.2.2, h.2.1, h.2.2.1]
    rfl
  unfold Spec
  rw [eq]
  exact ⟨run_correct _ _ h.1, ratio_correct _ _ h.1⟩

end MiniAttention.Capture
