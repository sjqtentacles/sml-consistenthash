(* test_membership.sml -- the ring's membership API: getNode on empty vs.
   non-empty rings, the node roster, and replication via getN. *)

structure MembershipTests =
struct
  structure CH = ConsistentHash

  fun run () =
    let
      val () = Harness.section "membership: empty ring"
      val empty = CH.make { replicas = 100 }
      val () = Harness.checkBool "getNode on empty ring = NONE"
                 (true, not (isSome (CH.getNode empty "anything")))
      val () = Harness.checkInt "empty ring has 0 nodes"
                 (0, List.length (CH.nodes empty))
      val () = Harness.checkStringList "getN on empty ring = []"
                 ([], CH.getN empty "anything" 3)

      val () = Harness.section "membership: adding nodes"
      val r1 = CH.addNode empty "alpha"
      val () = Harness.checkBool "getNode on non-empty ring = SOME"
                 (true, isSome (CH.getNode r1 "anything"))
      val () = Harness.checkString "single node owns every key"
                 ("alpha", valOf (CH.getNode r1 "some-key"))
      val r3 = CH.addNode (CH.addNode r1 "bravo") "charlie"
      val () = Harness.checkStringList "nodes are sorted + deterministic"
                 (["alpha", "bravo", "charlie"], CH.nodes r3)

      val () = Harness.section "membership: nodes set semantics"
      val () = Harness.checkInt "three distinct nodes" (3, List.length (CH.nodes r3))
      val rDup = CH.addNode r3 "bravo"
      val () = Harness.checkStringList "re-adding a node is idempotent"
                 (["alpha", "bravo", "charlie"], CH.nodes rDup)

      val () = Harness.section "membership: removeNode"
      val rRem = CH.removeNode r3 "bravo"
      val () = Harness.checkStringList "removeNode drops the node"
                 (["alpha", "charlie"], CH.nodes rRem)
      val rRemMissing = CH.removeNode r3 "zzz"
      val () = Harness.checkStringList "removing an absent node is a no-op"
                 (["alpha", "bravo", "charlie"], CH.nodes rRemMissing)
      val rEmptyAgain = CH.removeNode (CH.removeNode rRem "alpha") "charlie"
      val () = Harness.checkInt "removing the last node empties the ring"
                 (0, List.length (CH.nodes rEmptyAgain))
      val () = Harness.checkBool "emptied ring returns NONE again"
                 (true, not (isSome (CH.getNode rEmptyAgain "k")))

      val () = Harness.section "membership: getN replication"
      val () = Harness.checkInt "getN returns N distinct nodes"
                 (3, List.length (CH.getN r3 "key-42" 3))
      val gotN = CH.getN r3 "key-42" 3
      val deduped = List.foldl (fn (x, acc) =>
                       if List.exists (fn y => y = x) acc then acc else x :: acc) [] gotN
      val () = Harness.checkInt "getN nodes are all distinct"
                 (3, List.length deduped)
      val () = Harness.checkInt "getN caps at the number of nodes"
                 (3, List.length (CH.getN r3 "key-42" 99))
      val () = Harness.checkString "getN's first node = getNode"
                 (valOf (CH.getNode r3 "key-42"), hd (CH.getN r3 "key-42" 1))
    in
      ()
    end
end
