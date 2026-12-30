(* test_determinism.sml -- the same key always maps to the same node, and the
   ring is independent of node insertion order.

   Determinism is the whole point: positions come from CRC-32 (vendored
   sml-codec) of "node#replica" strings, so a key's owner is a pure function of
   the node set and the replica count -- never of insertion order, run, or
   compiler. *)

structure DeterminismTests =
struct
  structure CH = ConsistentHash

  val nodeNames = ["alpha", "bravo", "charlie", "delta", "echo"]

  fun ringOf names =
    List.foldl (fn (n, ch) => CH.addNode ch n) (CH.make { replicas = 50 }) names

  fun run () =
    let
      val ch = ringOf nodeNames
      val ks = Support.keys 200

      val () = Harness.section "determinism: repeated lookups agree"
      val once  = Support.owners ch ks
      val twice = Support.owners ch ks
      val () = Harness.checkStringList "the same key maps to the same node twice"
                 (once, twice)

      val () = Harness.section "determinism: independent of insertion order"
      val chRev = ringOf (List.rev nodeNames)
      val () = Harness.checkStringList "nodes roster ignores insertion order"
                 (CH.nodes ch, CH.nodes chRev)
      val () = Harness.checkStringList "ownership ignores insertion order"
                 (Support.owners ch ks, Support.owners chRev ks)

      val () = Harness.section "determinism: stable specific assignments"
      (* Every key is owned by one of the five nodes (sanity on the mapping). *)
      val allKnown =
        List.all (fn k => case CH.getNode ch k of
                            SOME node => List.exists (fn n => n = node) nodeNames
                          | NONE => false) ks
      val () = Harness.checkBool "every key maps to a known node" (true, allKnown)
      val () = Harness.checkBool "getNode is total over the key sample"
                 (true, List.all (fn k => isSome (CH.getNode ch k)) ks)

      (* Owners under `make` are part of its contract: stored placements depend
         on them, so these must never change. *)
      val () = Harness.section "determinism: make's placement is pinned"
      fun caches mk = List.foldl (fn (n, c) => CH.addNode c n) (mk { replicas = 150 })
                        ["cache-a", "cache-b", "cache-c", "cache-d"]
      val pinned = caches CH.make
      val users = List.tabulate (10000, fn i => "user-" ^ Int.toString i)
      val () = Harness.checkStringList "sample owners"
                 (["cache-a", "cache-a", "cache-d"],
                  Support.owners pinned ["user-1", "user-42", "user-999"])
      val () = Harness.checkStringList "getN user-42 2"
                 (["cache-a", "cache-c"], CH.getN pinned "user-42" 2)
      val () = List.app
                 (fn (n, want) => Harness.checkInt (n ^ " owns") (want, Support.ownedBy pinned n users))
                 [("cache-a", 2904), ("cache-b", 2378), ("cache-c", 2088), ("cache-d", 2630)]

      val () = Harness.section "determinism: makeMixed"
      val mixed = caches CH.makeMixed
      val () = Harness.checkStringList "sample owners"
                 (["cache-d", "cache-c", "cache-c"],
                  Support.owners mixed ["user-1", "user-42", "user-999"])
      (* removing then re-adding a node keeps the ring's own hash *)
      val () = Harness.checkStringList "remove then add restores every owner"
                 (Support.owners mixed users,
                  Support.owners (CH.addNode (CH.removeNode mixed "cache-b") "cache-b") users)
    in
      ()
    end
end
