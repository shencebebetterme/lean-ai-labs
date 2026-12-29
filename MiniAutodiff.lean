import Gallery
import MiniAutodiff.Solution
import MiniAutodiff.Capture
import MiniAutodiff.BatchNorm

namespace MiniAutodiff

def polynomial := Expr.plus (.prod (.leaf 0) (.leaf 1))
  (.prod (.leaf 0) (.prod (.leaf 0) (.leaf 1)))

def lesson : Gallery.Lesson where
  name := "MiniAutodiff"
  question := "Which contribution survives an overwritten gradient?"
  questionZh := "反向传播时写入覆盖旧值，最后会留下哪一项梯度？"
  explanation := "For x² + x at x = 3 the three contributions are 3, 3 and 1. Accumulate all three."
  explanationZh := "x = 3 时，x² + x 的三份贡献是 3、3 和 1。梯度需要累加三项。"
  metrics := [
    ("function_value", eval (fun _ => 3) reused),
    ("accumulated", gradient (fun _ => 3) reused 0),
    ("overwritten", back overwrite (fun _ => 3) reused 1 (fun _ => 0) 0)]
  columns := ["x", "y", "g_reused", "bad_reused", "x_y_plus_xx_y", "dx", "dy", "seeded_dx"]
  rows := fun _ => (List.range 13).flatMap fun u => (List.range 13).map fun v =>
    let x := Int.ofNat u - 6
    let y := Int.ofNat v - 6
    let env := fun i : Nat => if i = 0 then x else y
    [x, y, gradient env reused 0, back overwrite env reused 1 (fun _ => 0) 0,
      eval env polynomial, gradient env polynomial 0, gradient env polynomial 1,
      back addAt env polynomial (-3) (fun _ => 5) 0]

end MiniAutodiff
