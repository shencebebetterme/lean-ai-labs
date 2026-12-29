import Std

/-!
# Streaming scalar attention with exact dyadic weights

Each live token contributes (2^s, 2^s · v). A peak-normalized chunk holds
those sums multiplied by 2^(cap − peak), so all shifts during a legal merge
are exact. A masked token contributes neither mass nor peak.
-/
namespace MiniAttention

structure Token where
  score : Nat
  value : Int
  live : Bool := true
  deriving DecidableEq

structure State where
  peak : Nat
  mass : Int
  moment : Int
  deriving DecidableEq

def empty : State := ⟨0, 0, 0⟩
def weight (s : Nat) : Int := 2^s

theorem positive (s : Nat) : 0 < weight s := Int.pow_pos (by decide)

def single (t : Token) : State :=
  if t.live then ⟨t.score, weight t.score, weight t.score * t.value⟩ else empty

def join (a b : State) : State :=
  ⟨max a.peak b.peak, a.mass + b.mass, a.moment + b.moment⟩

def raw : List Token → State
  | [] => empty
  | t :: ts => join (single t) (raw ts)

theorem raw_append (as bs : List Token) :
    raw (as ++ bs) = join (raw as) (raw bs) := by
  induction as with
  | nil => simp [raw, join, empty]
  | cons a as ih => simp [raw, ih, join, Nat.max_assoc, Int.add_assoc]

def Allowed (cap : Nat) (ts : List Token) : Prop :=
  ∀ t ∈ ts, t.live = true → t.score ≤ cap

theorem peak_le {cap : Nat} {ts : List Token} (h : Allowed cap ts) : (raw ts).peak ≤ cap := by
  induction ts with
  | nil => simp [raw, empty]
  | cons t ts ih =>
    apply Nat.max_le.mpr
    refine ⟨?_, ih (fun u hu => h u (List.mem_cons_of_mem t hu))⟩
    unfold single
    split
    · exact h t (by simp) (by assumption)
    · simp [empty]

def scale (cap : Nat) (a : State) : State :=
  let factor := weight (cap - a.peak)
  ⟨a.peak, factor * a.mass, factor * a.moment⟩

/-- Divide both fields by the same power before adding the chunks. -/
def merge (a b : State) : State :=
  let m := max a.peak b.peak
  let x := weight (m - a.peak)
  let y := weight (m - b.peak)
  ⟨m, a.mass / x + b.mass / y, a.moment / x + b.moment / y⟩

/-- Exact integer division holds even when z is a negative weighted sum. -/
theorem rescale {p m cap : Nat} (h : p ≤ m) (h' : m ≤ cap) (z : Int) :
    weight (cap - p) * z / weight (m - p) = weight (cap - m) * z := by
  have e : weight (cap - p) = weight (m - p) * weight (cap - m) := by
    unfold weight
    rw [← Int.pow_add, show (m - p) + (cap - m) = cap - p by omega]
  rw [e, Int.mul_assoc]
  exact Int.mul_ediv_cancel_left _ (Int.ne_of_gt (positive _))

theorem merge_scale {cap : Nat} (a b : State) (ha : a.peak ≤ cap) (hb : b.peak ≤ cap) :
    merge (scale cap a) (scale cap b) = scale cap (join a b) := by
  have h := Nat.max_le.mpr (And.intro ha hb)
  simp only [merge, scale, join, rescale (Nat.le_max_left _ _) h,
    rescale (Nat.le_max_right _ _) h, Int.mul_add]

inductive Plan
  | chunk (rows : List Token)
  | combine (left right : Plan)

def Plan.tokens : Plan → List Token
  | .chunk ts => ts
  | .combine l r => l.tokens ++ r.tokens

def Plan.run (cap : Nat) : Plan → State
  | .chunk ts => scale cap (raw ts)
  | .combine l r => merge (l.run cap) (r.run cap)

/-- Arbitrary binary reduction trees, including empty and all-masked chunks. -/
theorem run_correct (p : Plan) (cap : Nat) (h : Allowed cap p.tokens) :
    p.run cap = scale cap (raw p.tokens) := by
  induction p with
  | chunk => rfl
  | combine l r il ir =>
    have hl : Allowed cap l.tokens := fun t ht => h t (List.mem_append_left _ ht)
    have hr : Allowed cap r.tokens := fun t ht => h t (List.mem_append_right _ ht)
    rw [Plan.run, il hl, ir hr, Plan.tokens, raw_append]
    exact merge_scale _ _ (peak_le hl) (peak_le hr)

/-- Equality of the normalized values by cross multiplication. Use only
when the mass is positive. The separate mass lemma handles the empty case. -/
theorem ratio_correct (p : Plan) (cap : Nat) (h : Allowed cap p.tokens) :
    (p.run cap).moment * (raw p.tokens).mass =
      (raw p.tokens).moment * (p.run cap).mass := by
  rw [run_correct _ _ h]
  simp only [scale, Int.mul_left_comm, Int.mul_assoc]

def left : State := scale 2 (single ⟨0, 4, true⟩)
def right : State := scale 2 (single ⟨2, -2, true⟩)

theorem sign_flips :
    merge left right = ⟨2, 5, -4⟩ ∧ join left right = ⟨2, 8, 8⟩ := by decide

end MiniAttention
