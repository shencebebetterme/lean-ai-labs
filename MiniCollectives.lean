import MiniCollectives.Capture
import Gallery
import MiniCollectives.Solution

namespace MiniCollectives

def lesson : Gallery.Lesson where
  name := "MiniCollectives"
  question := "What if every rank skips its neighbor?"
  questionZh := "如果每个节点都跳过自己的邻居，会发生什么？"
  explanation := "Stride two splits four ranks into two cycles. Each rank counts two tokens twice."
  explanationZh := "步长二把四个节点分成两个环。每个节点把同样两份数据各算了两次。"
  metrics := [
    ("correct", (run 1 flags 3).total 0),
    ("bad_rank_0", (run 2 flags 3).total 0),
    ("bad_rank_1", (run 2 flags 3).total 1)]
  columns := ["ranks", "stride", "round", "rank", "token", "total"]
  rows := fun _ => (List.range 8).flatMap fun (n : Nat) =>
    let values : Inputs (n+1) := fun i => 2 ^ i.val
    (List.range 4).flatMap fun (s : Nat) =>
      (List.range (n+1)).flatMap fun (k : Nat) =>
        let st := run s values k
        (List.finRange (n+1)).map fun i => [n+1, s, k, i.val, st.token i, st.total i]

end MiniCollectives
