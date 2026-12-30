(* consistenthash.sml

   Consistent-hashing ring with virtual nodes, on top of the vendored
   `sml-codec` (CRC-32). Pure, deterministic, and byte-identical under MLton
   and Poly/ML. *)

structure ConsistentHash :> CONSISTENT_HASH =
struct
  (* A ring point: a 32-bit position and the physical node that owns it. The
     ring is kept sorted by position (ascending) so lookups are a single
     clockwise scan. Node names are kept sorted and distinct. *)
  type t =
    { replicas : int
    , hash     : string -> Word32.word       (* ring position of a string *)
    , nodes    : string list                 (* sorted ascending, distinct *)
    , ring     : (Word32.word * string) list  (* sorted ascending by position *)
    }

  (* MurmurHash3's 32-bit finaliser (fmix32), a bijection on Word32. *)
  fun fmix32 (h : Word32.word) : Word32.word =
    let
      fun xorShift (x, k) = Word32.xorb (x, Word32.>> (x, k))
      val h = xorShift (h, 0w16) * 0wx85EBCA6B
      val h = xorShift (h, 0w13) * 0wxC2B2AE35
    in
      xorShift (h, 0w16)
    end

  (* `make` places strings by the vendored CRC-32 alone. CRC-32 is linear, so the
     points of two equal-length node names mostly differ by one constant XOR and
     extra replicas do not even out the shares; `makeMixed` breaks that up. *)
  fun crcPos (s : string) : Word32.word = Crc32.crc s
  fun mixedPos (s : string) : Word32.word = fmix32 (Crc32.crc s)

  (* The virtual-node key for replica `i` of physical node `name`. ASCII '#'
     and '-' only; deterministic across compilers. *)
  fun vkey (name, i) = name ^ "#" ^ Int.toString i

  (* Insertion sort by Word32 position then by node name -- Basis-only (no
     ListMergeSort), stable enough since (position, name) pairs are made
     distinct by construction. Lists are small (replicas * nodes). *)
  fun lePoint ((p1, n1), (p2, n2)) =
    if p1 = p2 then String.<= (n1, n2) else Word32.< (p1, p2)

  fun insert (x, []) = [x]
    | insert (x, y :: ys) =
        if lePoint (x, y) then x :: y :: ys else y :: insert (x, ys)

  fun sortRing xs = List.foldl insert [] xs

  fun leStr (a, b) = String.<= (a, b)
  fun insertStr (x, []) = [x]
    | insertStr (x, y :: ys) =
        if leStr (x, y) then x :: y :: ys else y :: insertStr (x, ys)
  fun sortStr xs = List.foldl insertStr [] xs

  (* Rebuild the ring point list from the (sorted, distinct) node roster. *)
  fun buildRing (hash, replicas, nodeList) =
    let
      val pts =
        List.concat
          (List.map
             (fn name =>
                List.tabulate (replicas, fn i => (hash (vkey (name, i)), name)))
             nodeList)
    in
      sortRing pts
    end

  fun emptyRing hash replicas : t =
    { replicas = if replicas < 1 then 1 else replicas
    , hash = hash
    , nodes = []
    , ring = [] }

  fun make { replicas } = emptyRing crcPos replicas
  fun makeMixed { replicas } = emptyRing mixedPos replicas

  fun nodes ({ nodes = ns, ... } : t) = ns

  fun member (x, xs) = List.exists (fn y => y = x) xs

  fun addNode (ch as { replicas, hash, nodes = ns, ... } : t) name =
    if member (name, ns) then ch
    else
      let val ns' = sortStr (name :: ns)
      in { replicas = replicas, hash = hash, nodes = ns', ring = buildRing (hash, replicas, ns') } end

  fun removeNode (ch as { replicas, hash, nodes = ns, ... } : t) name =
    if not (member (name, ns)) then ch
    else
      let val ns' = List.filter (fn n => n <> name) ns
      in { replicas = replicas, hash = hash, nodes = ns', ring = buildRing (hash, replicas, ns') } end

  (* First ring point clockwise from `pos`: the first point with position >=
     pos, or (wrapping) the very first point. Returns the owning node. *)
  fun clockwise (ring, pos) =
    let
      fun firstGE [] = NONE
        | firstGE ((p, n) :: rest) =
            if Word32.>= (p, pos) then SOME n else firstGE rest
    in
      case firstGE ring of
        SOME n => SOME n
      | NONE => (case ring of (_, n) :: _ => SOME n | [] => NONE)
    end

  fun getNode ({ ring, hash, ... } : t) key =
    case ring of
      [] => NONE
    | _  => clockwise (ring, hash key)

  (* Walk the ring clockwise starting at `key`'s position, collecting distinct
     physical nodes until we have `n` of them or have seen the whole ring. *)
  fun getN ({ nodes = ns, ring, hash, ... } : t) key n =
    if n <= 0 then []
    else
      case ring of
        [] => []
      | _ =>
          let
            val pos = hash key
            val target = Int.min (n, List.length ns)
            (* Rotate the ring so it starts at the first point clockwise from
               pos: points with position >= pos, then the wrap-around prefix. *)
            val (geq, lt) =
              List.partition (fn (p, _) => Word32.>= (p, pos)) ring
            val ordered = geq @ lt
            fun collect ([], acc) = List.rev acc
              | collect ((_, name) :: rest, acc) =
                  if List.length acc >= target then List.rev acc
                  else if member (name, acc) then collect (rest, acc)
                  else collect (rest, name :: acc)
          in
            collect (ordered, [])
          end
end
