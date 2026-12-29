import MiniAttention.Online

namespace MiniAttention

theorem mask_ignored (ts : List Token) : raw (ts.filter Token.live) = raw ts := by
  induction ts with
  | nil => rfl
  | cons t ts ih =>
    cases h : t.live <;> simp [h, ih, raw, single, empty, join]

theorem mass_nonneg (ts : List Token) : 0 ≤ (raw ts).mass := by
  induction ts with
  | nil => exact Int.le_refl _
  | cons t ts ih =>
    have hp := positive t.score
    cases h : t.live <;> simp [raw, single, join, h, empty] <;> omega

theorem mass_iff (ts : List Token) : 0 < (raw ts).mass ↔ ∃ t ∈ ts, t.live = true := by
  induction ts with
  | nil => simp [raw, empty]
  | cons t ts ih =>
    have hp := positive t.score
    have hm := mass_nonneg ts
    cases h : t.live <;> simp [raw, single, join, h, empty, ih] <;> omega

theorem defined_iff (p : Plan) (cap : Nat) (h : Allowed cap p.tokens) :
    0 < (p.run cap).mass ↔ ∃ t ∈ p.tokens, t.live = true := by
  rw [run_correct _ _ h, ← mass_iff]
  simp only [scale]
  have hp := positive (cap - (raw p.tokens).peak)
  constructor
  · intro hm
    have h₀ := mass_nonneg p.tokens
    have hn : (raw p.tokens).mass ≠ 0 := by
      intro hzero
      simp [hzero] at hm
    omega
  · exact Int.mul_pos hp

end MiniAttention
