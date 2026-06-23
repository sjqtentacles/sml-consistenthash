(* support.sml -- shared helpers for the sml-consistenthash tests.

   The ring itself is fully integer/string deterministic (positions are CRC-32
   words from the vendored sml-codec), so the assertions compare ints and
   strings exactly. The only place a tolerance appears is the *balance* suite,
   where we measure how evenly keys spread across nodes and across membership
   changes -- those are counts compared against generous fractional bounds, so
   the checks are still exact integer comparisons against a computed threshold.

   `keys n` generates n deterministic, distinct string keys; `owners ch ks`
   maps a key list to its owner list; `remapCount` counts how many keys changed
   owner between two rings. *)

structure Support =
struct
  (* Deterministic key generator: "key-0", "key-1", ... (ASCII '-', not '~'). *)
  fun keys n = List.tabulate (n, fn i => "key-" ^ Int.toString i)

  (* The owner string for each key under a given ring (NONE folded to ""). *)
  fun owners ch ks =
    List.map (fn k => case ConsistentHash.getNode ch k of
                        SOME node => node
                      | NONE => "")
             ks

  (* Number of keys whose owner differs between the `before` and `after`
     owner lists (the lists are positionally aligned to the same key list). *)
  fun remapCount (was, now) =
    let
      fun go ([], []) acc = acc
        | go (b :: bs, a :: as_) acc =
            go (bs, as_) (if b = a then acc else acc + 1)
        | go _ acc = acc
    in
      go (was, now) 0
    end

  (* How many keys (out of `ks`) are owned by `node` under ring `ch`. *)
  fun ownedBy ch node ks =
    List.foldl (fn (k, acc) =>
                  case ConsistentHash.getNode ch k of
                    SOME owner => if owner = node then acc + 1 else acc
                  | NONE => acc)
               0 ks
end
