import MiniKVCache.Pages

namespace MiniKVCache.Capture

structure Snapshot where
  table : Vector (Fin 2) 2
  pool : Vector (Vector Int 2) 2

def Snapshot.cache (s : Snapshot) : Cache 2 2 2 Int :=
  ⟨s.table.get, fun i => (s.pool.get i).get⟩

structure Record where
  before : Snapshot
  write : Write 2 2 2 Int
  after : Snapshot

def dst (r : Record) :=
  let now := r.before.cache.table r.write.owner
  if Available r.before.cache r.write.owner now then now else r.write.spare

def expected (r : Record) := store r.before.cache r.write (dst r)

def Matches (r : Record) :=
  Available r.before.cache r.write.owner (dst r) ∧
  (∀ i, r.after.cache.table i = (expected r).table i) ∧
  ∀ i j, r.after.cache.pool i j = (expected r).pool i j

instance (r : Record) : Decidable (Matches r) := by unfold Matches; infer_instance

def Spec (r : Record) :=
  r.after.cache.view = logical r.before.cache.view r.write ∧
  ∀ i, i ≠ r.write.owner → r.after.cache.view i = r.before.cache.view i

theorem sound {r : Record} (h : Matches r) : Spec r := by
  have eq : r.after.cache.view = logical r.before.cache.view r.write := by
    rw [← store_correct _ _ _ h.1]
    funext i j
    unfold Cache.view
    rw [h.2.1, h.2.2]
    rfl
  refine ⟨eq, ?_⟩
  intro i other
  funext j
  rw [eq]
  simp [logical, other]

end MiniKVCache.Capture
