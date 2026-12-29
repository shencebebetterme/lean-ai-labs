import MiniKVCache.Pages

namespace MiniKVCache

/-- The guard is also necessary if every possible integer value must work.
It can be possible to get away with an alias for one particular value. -/
theorem available_iff {n m w : Nat} (c : Cache n m w Int)
    (owner : Fin n) (lane : Fin w) (dst : Fin m) :
    Available c owner dst ↔ ∀ z : Int,
      let x : Write n m w Int := ⟨owner, lane, z, dst⟩
      (store c x dst).view = logical c.view x := by
  constructor
  · intro h z
    exact store_correct c _ dst h
  · intro h i different collision
    have bad := congrFun (congrFun (h (c.view i lane + 1)) i) lane
    simp [logical, Cache.view, store, different, collision] at bad
    omega

end MiniKVCache
