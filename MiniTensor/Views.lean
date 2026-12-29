import Std

/-!
# Zero-copy matrix views

All sizes and addresses count elements. Store the range proof next to
the index calculation, so reading a view needs no fallback element.
-/
namespace MiniTensor

abbrev Vector (n : Nat) := Fin n → Int
abbrev Matrix (m n : Nat) := Fin m → Vector n
variable {size m n : Nat}

structure View (size m n : Nat) where
  offset : Nat
  rowStep : Nat
  colStep : Nat
  fits : ∀ (i : Fin m) (j : Fin n), offset + i.val * rowStep + j.val * colStep < size

def View.addr (v : View size m n) (i : Fin m) (j : Fin n) : Fin size :=
  ⟨v.offset + i.val * v.rowStep + j.val * v.colStep, v.fits i j⟩

def View.matrix (v : View size m n) (buf : Vector size) : Matrix m n :=
  fun i j => buf (v.addr i j)

def View.swap (v : View size m n) : View size n m where
  offset := v.offset
  rowStep := v.colStep
  colStep := v.rowStep
  fits i j := by have := v.fits j i; omega

def transpose (a : Matrix m n) : Matrix n m := fun i j => a j i

theorem addr_swap (v : View size m n) (i : Fin n) (j : Fin m) :
    v.swap.addr i j = v.addr j i := by
  apply Fin.ext
  simp only [View.addr, View.swap]
  omega

theorem transpose_view (v : View size m n) (buf : Vector size) :
    v.swap.matrix buf = transpose (v.matrix buf) := by
  funext i j
  simp [View.matrix, addr_swap, transpose]

end MiniTensor
