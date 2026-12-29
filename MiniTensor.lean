import MiniTensor.Capture
import Gallery
import MiniTensor.Solution

namespace MiniTensor

def lesson : Gallery.Lesson where
  name := "MiniTensor"
  question := "Can a legal 2 × 2 multiply attend to the wrong key?"
  questionZh := "形状合法的 2 × 2 乘法，会选错键吗？"
  explanation := "The query selects column zero of K. Forgetting the transpose selects row zero."
  explanationZh := "原式选中 K 的第 0 列。漏掉转置就会选中第 0 行。"
  metrics := [
    ("correct_0", scores (basis 0) keys 0), ("correct_1", scores (basis 0) keys 1),
    ("swapped_0", mul (basis 0) keys 0), ("swapped_1", mul (basis 0) keys 1)]
  columns := ["q0", "q1", "score_0", "score_1", "view_0", "view_1", "wrong_0", "wrong_1"]
  rows := fun _ => (List.range 9).flatMap fun x => (List.range 9).map fun y =>
    let q : Vector 2 := fun i => if i = 0 then Int.ofNat x - 4 else Int.ofNat y - 4
    [q 0, q 1, scores q keys 0, scores q keys 1,
      mul q (keyView.swap.matrix raw) 0, mul q (keyView.swap.matrix raw) 1,
      mul q keys 0, mul q keys 1]

end MiniTensor
