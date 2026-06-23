(* test_consistency.sml -- the core consistent-hashing property: a membership
   change remaps only a small fraction of keys.

   With V virtual nodes per physical node and M physical nodes, adding one node
   should steal roughly 1/(M+1) of the keys and leave the rest untouched; the
   ideal is well under that, but we assert a *generous* bound so the test is
   robust to hash quirks. Removing a node must reassign *only* that node's keys
   and leave every other key exactly where it was. All measurements are exact
   integer counts over a large key sample. *)

structure ConsistencyTests =
struct
  structure CH = ConsistentHash

  val baseNodes = ["alpha", "bravo", "charlie", "delta"]

  fun ringOf names =
    List.foldl (fn (n, ch) => CH.addNode ch n) (CH.make { replicas = 100 }) names

  fun run () =
    let
      val ks = Support.keys 2000
      val nKeys = List.length ks

      val () = Harness.section "consistency: adding a node remaps a small fraction"
      val ringBefore = ringOf baseNodes
      val ringAfter  = CH.addNode ringBefore "echo"
      val ownersBefore = Support.owners ringBefore ks
      val ownersAfter  = Support.owners ringAfter ks
      val remapped = Support.remapCount (ownersBefore, ownersAfter)
      (* With 4 -> 5 nodes the ideal remap is ~1/5 = 20% of keys. Allow a
         generous 2x headroom: assert under 40%. *)
      val bound = (nKeys * 2) div 5   (* 40% of 2000 = 800 *)
      val () = Harness.checkBool "fewer than 40% of keys move when adding a node"
                 (true, remapped < bound)
      val () = Harness.checkBool "at least some keys move to the new node"
                 (true, remapped > 0)
      (* Every key that moved must now be owned by the newly added node. *)
      val movedToNew =
        ListPair.foldl (fn (b, a, acc) =>
                          if b <> a then (if a = "echo" then acc else acc + 1) else acc)
                       0 (ownersBefore, ownersAfter)
      val () = Harness.checkInt "every moved key landed on the new node" (0, movedToNew)

      val () = Harness.section "consistency: removing a node only reassigns its keys"
      val full = ringOf ["alpha", "bravo", "charlie", "delta", "echo"]
      val dropped = CH.removeNode full "charlie"
      val ownersFull = Support.owners full ks
      val ownersDropped = Support.owners dropped ks
      (* For every key NOT previously owned by "charlie", the owner is
         unchanged; keys owned by "charlie" are reassigned elsewhere. *)
      val wronglyMoved =
        ListPair.foldl (fn (f, d, acc) =>
                          if f = "charlie" then acc
                          else (if f = d then acc else acc + 1))
                       0 (ownersFull, ownersDropped)
      val () = Harness.checkInt "keys not on the removed node never move" (0, wronglyMoved)
      val charlieKeys =
        List.foldl (fn (own, acc) => if own = "charlie" then acc + 1 else acc) 0 ownersFull
      val reassigned =
        ListPair.foldl (fn (f, d, acc) =>
                          if f = "charlie" andalso d <> "charlie" then acc + 1 else acc)
                       0 (ownersFull, ownersDropped)
      val () = Harness.checkInt "all of the removed node's keys are reassigned"
                 (charlieKeys, reassigned)
      val () = Harness.checkBool "the removed node owned some keys to begin with"
                 (true, charlieKeys > 0)
      val () = Harness.checkBool "no key is owned by the removed node afterwards"
                 (true, not (List.exists (fn own => own = "charlie") ownersDropped))
    in
      ()
    end
end
