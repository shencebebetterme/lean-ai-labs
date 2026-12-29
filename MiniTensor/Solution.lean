import MiniTensor.AttentionScore

namespace MiniTensor

/-- A finite complete test for any two exact matrix products of this shape. -/
theorem one_hot_complete {m n : Nat} (a b : Matrix n m) :
    (∀ i, mul (basis i) a = mul (basis i) b) ↔ ∀ q, mul q a = mul q b := by
  constructor
  · intro h q
    have keys_eq : a = b := by
      funext i j
      simpa only [mul, select] using congrFun (h i) j
    rw [keys_eq]
  · exact fun h i => h (basis i)

end MiniTensor
