(* consistenthash.sig

   A consistent-hashing ring with virtual nodes, in pure Standard ML, layered
   on top of the vendored `sml-codec` library: physical nodes are placed at
   many points around a fixed-size ring of 32-bit positions (CRC-32 of
   "node#replica" strings, via `Crc32.crc`), and a key is owned by the first
   ring point clockwise from the key's own hash.

   The whole structure is deterministic and behaves identically under MLton and
   Poly/ML: positions are `Word32.word` values from `sml-codec`, the node
   roster is kept sorted, and ownership is a pure function of the node set and
   the replica count -- never of insertion order, run, machine, or compiler.
   There is no FFI, no IO, no wall-clock, no ambient randomness, and no threads.

   Consistent hashing's defining property is that adding or removing a node
   remaps only a small fraction of keys (~1/N of the keyspace), rather than the
   wholesale reshuffle that a plain `hash mod N` scheme would cause. Virtual
   nodes (the `replicas` count) spread each physical node across many ring
   points so the keyspace is shared evenly. *)

signature CONSISTENT_HASH =
sig
  (* A ring: a set of node names plus their virtual-node placements. Build it
     with `make` and grow/shrink it with `addNode`/`removeNode`. *)
  type t

  (* `make { replicas }` is an empty ring whose every physical node will be
     placed at `replicas` points around the ring. A nonpositive `replicas` is
     clamped up to 1. Positions are the bare CRC-32, whose linearity makes the
     points of similar node names move together: more replicas help only up to a
     point, and shares can stay tens of percent apart however many there are. *)
  val make : { replicas : int } -> t

  (* `makeMixed { replicas }` is `make` with every position (points and keys)
     passed through MurmurHash3's `fmix32` finaliser: more replicas => more even
     balance. Prefer it for a new ring. It gives keys different owners from
     `make`, so everyone sharing a ring must build it the same way. *)
  val makeMixed : { replicas : int } -> t

  (* `addNode ring name` returns a ring with `name` added (idempotent: adding a
     name already present returns an equivalent ring). *)
  val addNode : t -> string -> t

  (* `removeNode ring name` returns a ring with `name` removed (a no-op if
     `name` is absent). *)
  val removeNode : t -> string -> t

  (* `getNode ring key` is the node that owns `key` -- the first node clockwise
     from the key's hash on the ring -- or NONE if the ring has no nodes. *)
  val getNode : t -> string -> string option

  (* The node roster, sorted ascending for a deterministic, total order. *)
  val nodes : t -> string list

  (* `getN ring key n` returns up to `n` *distinct* nodes that own `key`,
     walking clockwise from the key's hash (the primary owner first, then the
     next distinct physical nodes) -- for replication. Capped at the number of
     nodes in the ring; `[]` when the ring is empty or `n <= 0`. *)
  val getN : t -> string -> int -> string list
end
