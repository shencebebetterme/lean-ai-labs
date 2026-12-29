import MiniGPU.Capture
import Gallery
import MiniGPU.LowerBound
import MiniGPU.Solution

namespace MiniGPU

def cells : List Cell := (List.finRange 512).map unpack

def lesson : Gallery.Lesson where
  name := "MiniGPU"
  question := "How many two-value tests identify every fixed read address?"
  questionZh := "只用两种缩放值，几次测试可以识别全部固定读址？"
  explanation := "Nine tests recover the nine address bits. A constant tile conceals every swap."
  explanationZh := "九组输入恢复九位地址。填满相同数值的测试会漏掉所有错排。"
  metrics := [
    ("different_addresses", (cells.filter fun p => rowMajor p != tiled p).length),
    ("row_major_slot", (rowMajor (1, 0)).val), ("tiled_slot", (tiled (1, 0)).val),
    ("row_major_wins", (wins rowMajor).toNat), ("tiled_wins", (wins tiled).toNat)]
  columns := ["row", "column", "row_major", "tiled"] ++
    (List.range 9).map fun i => s!"tiled_probe_{i}"
  rows := fun _ => cells.map fun p =>
    ([p.1.val, p.2.val, (rowMajor p).val, (tiled p).val] ++
      (List.finRange 9).map fun b => (observe tiled (probe b) p).toNat).map Int.ofNat

end MiniGPU
