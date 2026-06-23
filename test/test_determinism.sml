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
    in
      ()
    end
end
