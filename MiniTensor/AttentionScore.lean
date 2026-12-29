import MiniTensor.Views

namespace MiniTensor

variable {m n : Nat}

def dot (x y : Vector n) : Int := (List.ofFn fun i => x i * y i).sum

def mul (q : Vector n) (a : Matrix n m) : Vector m :=
  fun j => dot q (fun i => a i j)

def scores (q : Vector n) (k : Matrix m n) : Vector m :=
  fun j => dot q (k j)

/-- Fold the transpose into index arithmetic, for any strides and offset. -/
theorem fold_transpose (q : Vector n) {size : Nat} (v : View size m n)
    (buf : Vector size) : mul q (v.swap.matrix buf) = scores q (v.matrix buf) := by
  rw [transpose_view]
  rfl

def basis (i : Fin n) : Vector n := fun j => if i = j then 1 else 0

private theorem zero_sum (n : Nat) : (List.ofFn fun _ : Fin n => (0 : Int)).sum = 0 := by
  induction n with
  | zero => simp
  | succ n ih => simp [List.ofFn_succ, ih]

/-- One-hot queries expose individual entries. -/
theorem select (i : Fin n) (x : Vector n) : dot (basis i) x = x i := by
  induction n with
  | zero => exact Fin.elim0 i
  | succ n ih =>
    rw [dot, List.ofFn_succ, List.sum_cons]
    cases i using Fin.cases with
    | zero => simp [basis, Ne.symm (Fin.succ_ne_zero _), zero_sum]
    | succ j =>
      have h := ih j (fun k => x k.succ)
      simpa [basis, dot, Fin.succ_ne_zero] using h

def Symmetric (a : Matrix n n) : Prop := ∀ i j, a i j = a j i

/-- A wrong axis choice passes every query exactly for symmetric keys. -/
theorem silent_iff (a : Matrix n n) :
    (∀ q, mul q a = scores q a) ↔ Symmetric a := by
  constructor
  · intro agree i j
    have h := congrFun (agree (basis i)) j
    simpa only [mul, scores, select] using h
  · intro symmetric q
    funext j
    exact congrArg (dot q) (funext fun i => symmetric i j)

theorem detects (a : Matrix n n) (i j : Fin n) (h : a i j ≠ a j i) :
    mul (basis i) a j ≠ scores (basis i) a j := by
  simpa only [mul, scores, select] using h

/-- A strided two by two window inside a seven-element buffer. -/
def keyView : View 7 2 2 := ⟨1, 3, 1, by intro i j; omega⟩

def raw : Vector 7 := fun i => [99, 2, 5, 99, -3, 4, 99][i.val]'(by simp)
def keys := keyView.matrix raw

theorem opposite_winners :
    scores (basis 0) keys 0 > scores (basis 0) keys 1 ∧
    mul (basis 0) keys 0 < mul (basis 0) keys 1 := by decide

end MiniTensor
