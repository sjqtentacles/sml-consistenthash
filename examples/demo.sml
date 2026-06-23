(* demo.sml

   A tour of `sml-consistenthash`: build a ring of cache nodes on top of the
   vendored `sml-codec` (CRC-32 ring positions), see where keys land, then add
   and remove a node and watch how few keys move -- the consistent-hashing
   property. The output is byte-identical across MLton and Poly/ML
   (deterministic ordering, fixed formatting).

   Build and run with `make example`. *)

structure CH = ConsistentHash

fun line s = print (s ^ "\n")

val nodeNames = ["cache-a", "cache-b", "cache-c", "cache-d"]

(* A deterministic batch of keys: "user-0" .. "user-(n-1)". *)
fun keys n = List.tabulate (n, fn i => "user-" ^ Int.toString i)

fun ringOf names =
  List.foldl (fn (n, ch) => CH.addNode ch n) (CH.make { replicas = 150 }) names

(* How many of `ks` each node in `ns` owns, under ring `ch`. *)
fun load ch ns ks =
  List.map
    (fn node =>
       (node, List.foldl (fn (k, acc) =>
                            case CH.getNode ch k of
                              SOME owner => if owner = node then acc + 1 else acc
                            | NONE => acc) 0 ks))
    ns

fun owners ch ks =
  List.map (fn k => case CH.getNode ch k of SOME n => n | NONE => "?") ks

fun remapCount (was, now) =
  ListPair.foldl (fn (b, a, acc) => if b = a then acc else acc + 1) 0 (was, now)

val ring = ringOf nodeNames
val ks = keys 10000

val () = line "=== sml-consistenthash demo ==================================="
val () = line ""
val () = line ("Ring of " ^ Int.toString (List.length (CH.nodes ring))
               ^ " nodes, 150 virtual nodes each, on top of sml-codec CRC-32.")
val () = line ("Distributing " ^ Int.toString (List.length ks) ^ " keys.")
val () = line ""

val () = line "Load per node (keys owned):"
val () =
  List.app (fn (node, c) =>
              line ("  " ^ node ^ "  " ^ Int.toString c ^ " keys"))
    (load ring nodeNames ks)
val () = line ""

(* A few specific lookups. *)
val () = line "Sample lookups:"
val () =
  List.app (fn k =>
              line ("  " ^ k ^ " -> " ^ (case CH.getNode ring k of
                                           SOME n => n | NONE => "(none)")))
    ["user-1", "user-42", "user-999"]
val () = line ""

(* Replication: the 2 distinct nodes that back a key. *)
val () = line "Replication (getN k 2):"
val () =
  List.app (fn k =>
              line ("  " ^ k ^ " -> [" ^ String.concatWith ", " (CH.getN ring k 2) ^ "]"))
    ["user-1", "user-42"]
val () = line ""

(* Add a node and measure churn. *)
val ownersBefore = owners ring ks
val grown = CH.addNode ring "cache-e"
val ownersAfterAdd = owners grown ks
val moved = remapCount (ownersBefore, ownersAfterAdd)
val pct = (moved * 1000) div List.length ks   (* tenths of a percent *)
val () = line ("Add cache-e: " ^ Int.toString moved ^ " of "
               ^ Int.toString (List.length ks) ^ " keys moved ("
               ^ Int.toString (pct div 10) ^ "." ^ Int.toString (pct mod 10) ^ "%).")

(* Remove a node and measure churn. *)
val shrunk = CH.removeNode grown "cache-b"
val ownersAfterRem = owners shrunk ks
val moved2 = remapCount (ownersAfterAdd, ownersAfterRem)
val pct2 = (moved2 * 1000) div List.length ks
val () = line ("Remove cache-b: " ^ Int.toString moved2 ^ " of "
               ^ Int.toString (List.length ks) ^ " keys moved ("
               ^ Int.toString (pct2 div 10) ^ "." ^ Int.toString (pct2 mod 10) ^ "%).")
val () = line ""

val () = line "==============================================================="
