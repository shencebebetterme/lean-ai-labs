import MiniCompiler.Capture
import Gallery
import MiniCompiler.Solution

namespace MiniCompiler

def nested := Term.half (.add divide (.lit (-2)))

def lesson : Gallery.Lesson where
  name := "MiniCompiler"
  question := "When can signed division by two become a right shift?"
  questionZh := "何时能把有符号除以二改写成算术右移？"
  explanation := "The fast path requires nonnegativity or evenness. Biasing negative inputs restores truncation."
  explanationZh := "输入非负或为偶数即可直接右移。否则要先给负输入加一，才能保持朝零截断。"
  metrics := [
    ("input", -3), ("source", eval (fun _ => -3) divide),
    ("unchecked", execute (fun _ => -3) (lower optimistic divide)),
    ("checked", execute (fun _ => -3) (lower unknown divide))]
  columns := ["x", "source", "shift", "safe", "nested", "twice", "repeated"]
  rows := fun _ => (List.range 257).map fun i =>
    let x := Int.ofNat i - 128
    let env := fun _ => x
    [x, eval env divide, shift x, execute env (lower unknown divide),
      execute env (lower unknown nested), execute env (lower unknown doubled),
      execute env (lower unknown repeated)]

end MiniCompiler
