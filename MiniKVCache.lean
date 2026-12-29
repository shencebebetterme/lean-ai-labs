import MiniKVCache.Capture
import Gallery
import MiniKVCache.Solution

namespace MiniKVCache

def testCache (a b c : Fin 3) : Cache 3 3 2 Int :=
  ⟨fun i => if i = 0 then a else if i = 1 then b else c,
   fun page lane => 10 + 2 * (page.val : Int) + (lane.val : Int)⟩

def table (a b c owner spare : Fin 3) (lane : Fin 2) : List Int :=
  let state := testCache a b c
  let req : Write 3 3 2 Int := ⟨owner, lane, 77, spare⟩
  let result := applyWrite state req
  let view := (result.getD state).view
  [a.val, b.val, c.val, owner.val, lane.val, spare.val, result.isSome.toNat,
    view 0 0, view 0 1, view 1 0, view 1 1, view 2 0, view 2 1]

def lesson : Gallery.Lesson where
  name := "MiniKVCache"
  question := "Will one request edit another request's prefix?"
  questionZh := "写入一条请求，会改掉另一条请求的前缀吗？"
  explanation := "Copy the shared page before writing. Reject an occupied spare."
  explanationZh := "共享页面先复制再写入。候选备用页仍被其他请求占用时应拒绝该次复制。"
  metrics := [
    ("other_before", shared.view 1 1),
    ("other_blind", (store shared patch 0).view 1 1),
    ("other_after", ((applyWrite shared patch).getD shared).view 1 1),
    ("writer_after", ((applyWrite shared patch).getD shared).view 0 1)]
  columns := ["p0", "p1", "p2", "owner", "lane", "spare", "accepted",
    "r0a", "r0b", "r1a", "r1b", "r2a", "r2b"]
  rows := fun _ => (List.finRange 3).flatMap fun a =>
    (List.finRange 3).flatMap fun b =>
    (List.finRange 3).flatMap fun c =>
    (List.finRange 3).flatMap fun owner =>
    (List.finRange 3).flatMap fun spare =>
    (List.finRange 2).map (table a b c owner spare)

end MiniKVCache
