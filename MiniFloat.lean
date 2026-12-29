import MiniFloat.Capture
import Gallery
import MiniFloat.Solution

namespace MiniFloat

def lesson : Gallery.Lesson where
  name := "MiniFloat"
  question := "When does adding 0.5 twice leave 2 unchanged?"
  questionZh := "什么时候 2 连加两次 0.5 仍然是 2？"
  explanation := "One tick is 1/8. The tie at 2.5 rounds to 2 twice. Adding the halves first gives 3."
  explanationZh := "每格为 1/8。两次遇到中点 2.5 都舍入到 2，先合并两个 0.5 则得 3。"
  metrics := [
    ("left_ticks", (add (add .m4 .m1) .m1).ticks),
    ("right_ticks", (add .m4 (add .m1 .m1)).ticks),
    ("max_grid_error_ticks", distance 40 (quantize 40))]
  columns := ["sign", "input_ticks", "code", "rounded_magnitude_ticks", "error_ticks"]
  rows := fun _ => [false, true].flatMap fun s => (List.range 65).map fun x =>
    let c := convert s x
    [s.toNat, x, c.encode, c.magnitude.ticks, distance x c.magnitude].map Int.ofNat

end MiniFloat
