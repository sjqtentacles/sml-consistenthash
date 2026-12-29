(* test_balance.sml -- virtual nodes improve load balance.

   With only one virtual node per physical node, ring placement is lumpy and
   one node can own a wildly disproportionate share of the keyspace. Raising
   the replica count smooths the distribution. We measure the spread (max owned
   minus min owned over the nodes) at a low and a high replica count and assert
   the high-replica ring is at least no worse, plus a generous absolute bound on
   imbalance at high replica counts. All counts are exact integers. *)

structure BalanceTests =
struct
  structure CH = ConsistentHash

  val nodeNames = ["alpha", "bravo", "charlie", "delta", "echo"]

  fun ringOf replicas =
    List.foldl (fn (n, ch) => CH.addNode ch n)
      (CH.make { replicas = replicas }) nodeNames

  (* (min, max) of how many of `ks` each node owns. *)
  fun spread ch ks =
    let
      val counts = List.map (fn n => Support.ownedBy ch n ks) nodeNames
      val mx = List.foldl Int.max 0 counts
      val mn = List.foldl Int.min (hd counts) counts
    in
      (mn, mx)
    end

  fun run () =
    let
      val ks = Support.keys 5000
      val nKeys = List.length ks
      val nNodes = List.length nodeNames
      val ideal = nKeys div nNodes   (* 1000 per node ideally *)

      val () = Harness.section "balance: every key is always owned"
      val chHi = ringOf 200
      val totalOwned =
        List.foldl (fn (n, acc) => acc + Support.ownedBy chHi n ks) 0 nodeNames
      val () = Harness.checkInt "all keys accounted for across nodes" (nKeys, totalOwned)

      val () = Harness.section "balance: more virtual nodes => tighter spread"
      val chLo = ringOf 1
      val (loMin, loMax) = spread chLo ks
      val (hiMin, hiMax) = spread chHi ks
      val loSpread = loMax - loMin
      val hiSpread = hiMax - hiMin
      val () = Harness.checkBool "high-replica spread <= low-replica spread"
                 (true, hiSpread <= loSpread)
      (* At 200 virtual nodes per node, no node should own more than ~2x ideal
         (generous). ideal = 1000, bound = 2000. *)
      val () = Harness.checkBool "no node hogs more than 2x its fair share (high replicas)"
                 (true, hiMax < ideal * 2)
      val () = Harness.checkBool "every node owns at least some keys (high replicas)"
                 (true, hiMin > 0)

      (* Four names of equal length: under the bare CRC-32 of `make` their points
         are XOR translates of each other and the shares never even out. *)
      val () = Harness.section "balance: equal-length names even out with makeMixed"
      val names = ["cache-a", "cache-b", "cache-c", "cache-d"]
      val ch = List.foldl (fn (n, c) => CH.addNode c n)
                 (CH.makeMixed { replicas = 1000 }) names
      val users = List.tabulate (10000, fn i => "user-" ^ Int.toString i)
      val counts = List.map (fn n => Support.ownedBy ch n users) names
      val mx = List.foldl Int.max 0 counts
      val mn = List.foldl Int.min (hd counts) counts
      val () = Harness.checkBool "1000 replicas: max/min share below 1.15"
                 (true, mx * 100 < mn * 115)
    in
      ()
    end
end
