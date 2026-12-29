import MiniAttention.Capture
import Gallery
import MiniAttention.Solution

namespace MiniAttention

def lesson : Gallery.Lesson where
  name := "MiniAttention"
  question := "Can merging two valid attention states flip the sign?"
  questionZh := "合并两份正确的注意力局部结果时，符号会翻转吗？"
  explanation := "Rescaling gives −4/5. Adding unaligned local moments and masses gives +8/8."
  explanationZh := "统一尺度后得到 −4/5，直接加局部分子和分母则得到 +8/8。"
  metrics := [
    ("merged_numerator", (merge left right).moment),
    ("merged_denominator", (merge left right).mass),
    ("naive_numerator", (join left right).moment),
    ("naive_denominator", (join left right).mass)]
  columns := ["s0", "s1", "mask", "peak", "mass", "moment", "naive_mass", "naive_moment"]
  rows := fun _ => (List.range 7).flatMap fun s => (List.range 7).flatMap fun t =>
    (List.range 4).map fun (mask : Nat) =>
      let a := scale 6 (single ⟨s, 4, mask.testBit 0⟩)
      let b := scale 6 (single ⟨t, -2, mask.testBit 1⟩)
      let m := merge a b
      let bad := join a b
      [s, t, mask, m.peak, m.mass, m.moment, bad.mass, bad.moment]

end MiniAttention
