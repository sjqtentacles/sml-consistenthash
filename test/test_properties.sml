(* test_properties.sml -- property-based checks (sml-check, seed 0wx1) of
   the structural invariants that make consistent hashing consistent:
   determinism, roster membership, and -- most importantly -- that adding or
   removing a node only ever remaps keys to/from that specific node, never
   reshuffling ownership among the other, unaffected nodes. *)

structure PropertyTests =
struct
  structure CH = ConsistentHash

  val seed : Check.seed = 0wx1

  (* A small, fixed pool of node names so rings built across cases actually
     collide/overlap (the interesting case), plus a couple of names outside
     the pool for genNewNode below. *)
  val nodePool = List.tabulate (8, fn i => "node" ^ Int.toString i)
  val extraPool = List.tabulate (10, fn i => "node" ^ Int.toString i)

  val genReplicas = Check.choose (1, 20)
  val genNodeNames = Check.nonEmptyListOf (Check.elements nodePool)
  val genNewNode = Check.elements extraPool
  val genKeys =
    Check.nonEmptyListOf (Check.map (fn i => "qkey-" ^ Int.toString i) (Check.choose (0, 999)))

  fun buildRing (reps, names) =
    List.foldl (fn (n, r) => CH.addNode r n) (CH.make { replicas = reps }) names

  fun showStrList xs = "[" ^ String.concatWith "," xs ^ "]"

  val genRingSpec = Check.tuple2 (genReplicas, genNodeNames)
  fun showRingSpec (reps, names) =
    "replicas=" ^ Int.toString reps ^ " nodes=" ^ showStrList names

  fun run () =
    let
      val () = Harness.section "properties: determinism"
      val () =
        Harness.check "prop: getNode is deterministic for repeated queries"
          (case Check.quickCheck
                  (Check.forAll (Check.tuple2 (genRingSpec, genKeys))
                     (fn (rs, ks) => showRingSpec rs ^ " keys=" ^ showStrList ks)
                     (fn ((reps, names), keys) =>
                        let val ring = buildRing (reps, names)
                        in List.all (fn k => CH.getNode ring k = CH.getNode ring k) keys end)) of
               Check.Passed _ => true
             | Check.Failed _ => false)

      val () = Harness.section "properties: roster membership"
      val () =
        Harness.check "prop: getNode always returns a node in the roster"
          (case Check.quickCheck
                  (Check.forAll (Check.tuple2 (genRingSpec, genKeys))
                     (fn (rs, ks) => showRingSpec rs ^ " keys=" ^ showStrList ks)
                     (fn ((reps, names), keys) =>
                        let val ring = buildRing (reps, names)
                        in
                          List.all
                            (fn k =>
                               case CH.getNode ring k of
                                   SOME n => List.exists (fn x => x = n) (CH.nodes ring)
                                 | NONE => false)
                            keys
                        end)) of
               Check.Passed _ => true
             | Check.Failed _ => false)

      val () =
        Harness.check "prop: getN returns distinct nodes, all in the roster"
          (case Check.quickCheck
                  (Check.forAll
                     (Check.tuple3 (genRingSpec, genKeys, Check.choose (1, 8)))
                     (fn (rs, ks, n) =>
                        showRingSpec rs ^ " keys=" ^ showStrList ks ^ " n=" ^ Int.toString n)
                     (fn ((reps, names), keys, n) =>
                        let
                          val ring = buildRing (reps, names)
                          fun distinct [] = true
                            | distinct (x :: xs) =
                                not (List.exists (fn y => y = x) xs) andalso distinct xs
                        in
                          List.all
                            (fn k =>
                               let val got = CH.getN ring k n
                               in
                                 distinct got
                                 andalso List.all (fn x => List.exists (fn y => y = x) (CH.nodes ring)) got
                                 andalso List.length got <= n
                                 andalso List.length got <= List.length (CH.nodes ring)
                               end)
                            keys
                        end)) of
               Check.Passed _ => true
             | Check.Failed _ => false)

      val () = Harness.section "properties: minimal disruption on membership changes"
      (* Adding a node can only ever move a key's ownership TO that new node
         -- never to any other pre-existing node. *)
      val () =
        Harness.check "prop: adding a node only steals keys for itself"
          (case Check.quickCheck
                  (Check.forAll
                     (Check.tuple3 (genRingSpec, genNewNode, genKeys))
                     (fn (rs, nn, ks) => showRingSpec rs ^ " new=" ^ nn ^ " keys=" ^ showStrList ks)
                     (fn ((reps, names), newNode, keys) =>
                        let
                          val ring  = buildRing (reps, names)
                          val ring2 = CH.addNode ring newNode
                        in
                          List.all
                            (fn k =>
                               let val o1 = CH.getNode ring k
                                   val o2 = CH.getNode ring2 k
                               in o1 = o2 orelse o2 = SOME newNode end)
                            keys
                        end)) of
               Check.Passed _ => true
             | Check.Failed _ => false)

      (* Removing a node can only ever change ownership for keys that node
         itself owned -- every other key's owner is untouched. *)
      val () =
        Harness.check "prop: removing a node only reassigns keys it owned"
          (case Check.quickCheck
                  (Check.forAll
                     (Check.tuple2 (genRingSpec, genKeys))
                     (fn (rs, ks) => showRingSpec rs ^ " keys=" ^ showStrList ks)
                     (fn ((reps, names), keys) =>
                        let
                          val ring   = buildRing (reps, names)
                          val target = hd names  (* guaranteed present in ring *)
                          val ring2  = CH.removeNode ring target
                        in
                          List.all
                            (fn k =>
                               let val o1 = CH.getNode ring k
                                   val o2 = CH.getNode ring2 k
                               in o1 = o2 orelse o1 = SOME target end)
                            keys
                        end)) of
               Check.Passed _ => true
             | Check.Failed _ => false)
    in
      ()
    end
end
