import Std

/-!
# A 128 × 4 scale tile

Coordinates index scales, not individual weights. One row has four scale
slots. Rows 0, 32, 64 and 96 precede row 1 in the target buffer.
https://nvidia.github.io/cudnn-frontend/mxfp8-scale-factor-128x4-layout/
-/
namespace MiniGPU

abbrev Cell := Fin 128 × Fin 4
abbrev Slot := Fin 512
abbrev Route := Cell → Slot

def tiled (p : Cell) : Slot :=
  ⟨p.1.val % 32 * 16 + p.1.val / 32 * 4 + p.2.val, by omega⟩

def unpack (k : Slot) : Cell :=
  (⟨k.val % 16 / 4 * 32 + k.val / 16, by omega⟩, ⟨k.val % 4, by omega⟩)

theorem read_write (p : Cell) : unpack (tiled p) = p := by
  apply Prod.ext <;> apply Fin.ext <;> simp [unpack, tiled] <;> omega

theorem write_read (k : Slot) : tiled (unpack k) = k := by
  apply Fin.ext
  simp only [unpack, tiled]
  omega

def rowMajor (p : Cell) : Slot := ⟨4 * p.1.val + p.2.val, by omega⟩

theorem same_slot_iff (p : Cell) :
    rowMajor p = tiled p ↔ p.1.val = 0 ∨ p.1.val = 127 := by
  simp only [Fin.ext_iff, rowMajor, tiled]
  omega

/-- A fixed read address per cell. Two cells may share a slot. -/
def observe {α : Type} (route : Route) (buf : Slot → α) : Cell → α :=
  fun p => buf (route p)

theorem constant_blind {α : Type} (f g : Route) (v : α) :
    observe f (fun _ => v) = observe g (fun _ => v) := rfl

/-- The two unsigned E8M0 codes represent 1 and 2. -/
def probe (b : Fin 9) (k : Slot) : UInt8 :=
  if k.val.testBit b.val then 128 else 127

/-- Read out every cell on each probe. Observing the total is insufficient. -/
theorem nine_iff (f g : Route) :
    (∀ b, observe f (probe b) = observe g (probe b)) ↔ f = g := by
  constructor
  · intro h
    funext p
    apply Fin.ext
    apply Nat.eq_of_testBit_eq
    intro i
    by_cases hi : i < 9
    · have e := congrFun (h ⟨i, hi⟩) p
      simp only [observe, probe] at e
      cases a : (f p).val.testBit i <;> cases b : (g p).val.testBit i <;>
        simp [a, b] at e ⊢
    · have big : 512 ≤ 2^i := Nat.pow_le_pow_right (by decide : 0 < 2) (by omega : 9 ≤ i)
      rw [Nat.testBit_lt_two_pow (by omega), Nat.testBit_lt_two_pow (by omega)]
  · intro h b
    rw [h]

theorem missing_bit (b i : Fin 9) :
    probe i 0 = probe i ⟨2^b.val, Nat.pow_lt_pow_right (by decide : 1 < 2) b.isLt⟩
      ↔ b ≠ i := by
  simp [probe, Nat.testBit_two_pow, Fin.ext_iff]

/-- Compare a scaled value of 1 with 1.5 using twice the exact scores. -/
def wins (r : Route) : Bool :=
  let twice := if observe r (probe 2) (1, 0) == 128 then 4 else 2
  decide (twice > 3)

theorem decision_changes : wins rowMajor = true ∧ wins tiled = false := by decide

end MiniGPU
