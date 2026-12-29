import Std

/-!
# A signed four-bit grid in eighths

The sign, two exponent bits and one trailing significand bit give
sixteen encodings. A zero keeps its input sign. A finite magnitude
of x ticks represents x/8. The largest supported magnitude is 48 ticks.
-/
namespace MiniFloat

inductive Mag
  | m0 | m1 | m2 | m3 | m4 | m5 | m6 | m7
  deriving DecidableEq

def Mag.code : Mag → Nat
  | .m0 => 0 | .m1 => 1 | .m2 => 2 | .m3 => 3
  | .m4 => 4 | .m5 => 5 | .m6 => 6 | .m7 => 7

def Mag.ticks : Mag → Nat
  | .m0 => 0 | .m1 => 4 | .m2 => 8 | .m3 => 12
  | .m4 => 16 | .m5 => 24 | .m6 => 32 | .m7 => 48

/-- Derive the table from the exponent field e and trailing bit b.
Subnormals have 4b ticks. Normal values have (2+b)·2^(e+1). -/
def decodeFields (e b : Nat) : Nat :=
  if e = 0 then 4 * b else (2 + b) * 2^(e+1)

theorem table_correct (m : Mag) :
    m.ticks = decodeFields (m.code / 2) (m.code % 2) := by
  cases m <;> decide

/-- Seven midpoint comparisons. Tie inclusion alternates with the low bit. -/
def quantize (x : Nat) : Mag :=
  if x ≤ 2 then .m0 else if x < 6 then .m1 else
  if x ≤ 10 then .m2 else if x < 14 then .m3 else
  if x ≤ 20 then .m4 else if x < 28 then .m5 else
  if x ≤ 40 then .m6 else .m7

def distance (x : Nat) (m : Mag) : Nat := (x - m.ticks) + (m.ticks - x)

theorem nearest_even (x : Nat) (y : Mag) :
    distance x (quantize x) ≤ distance x y ∧
    (distance x (quantize x) = distance x y → y = quantize x ∨ (quantize x).code % 2 = 0) := by
  unfold quantize
  repeat' split
  all_goals cases y <;> simp [distance, Mag.ticks, Mag.code] <;> omega

theorem on_grid (x : Mag) : quantize x.ticks = x := by cases x <;> decide

theorem error_le (x : Nat) (h : x ≤ 48) : distance x (quantize x) ≤ 8 := by
  unfold quantize
  repeat' split
  all_goals simp [distance, Mag.ticks] <;> omega

theorem tight : distance 40 (quantize 40) = 8 := by decide

structure Code where
  negative : Bool
  magnitude : Mag
  deriving DecidableEq

def Code.encode (x : Code) : Nat := (if x.negative then 8 else 0) + x.magnitude.code

def convert (negative : Bool) (ticks : Nat) : Code := ⟨negative, quantize ticks⟩

theorem signed_roundtrip (c : Code) : convert c.negative c.magnitude.ticks = c := by
  simp [convert, on_grid]

theorem sign_of_zero (s : Bool) : (convert s 0).negative = s := rfl

theorem fits_nibble (c : Code) : c.encode < 16 := by
  rcases c with ⟨s, m⟩
  cases s <;> cases m <;> decide

/-- Nonnegative addition rounded to the grid after this single operation. -/
def add (x y : Mag) : Mag := quantize (x.ticks + y.ticks)

theorem non_associative :
    (add (add .m4 .m1) .m1).ticks = 16 ∧
    (add .m4 (add .m1 .m1)).ticks = 24 := by decide

end MiniFloat
