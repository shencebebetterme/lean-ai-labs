import MiniGPU.Tile

namespace MiniGPU

/-- Store the source's row-major payload in the tiled buffer. -/
def pack {α : Type} (src : Slot → α) (dst : Slot) : α :=
  src (rowMajor (unpack dst))

theorem pack_correct {α : Type} (src : Slot → α) :
    observe tiled (pack src) = observe rowMajor src := by
  funext p
  simp [observe, pack, read_write]

end MiniGPU
