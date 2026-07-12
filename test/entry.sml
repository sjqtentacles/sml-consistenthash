(* entry.sml -- runs every suite and exits with a status code. *)

fun runAllSuites () =
  ( Harness.reset ()
  ; MembershipTests.run ()
  ; DeterminismTests.run ()
  ; ConsistencyTests.run ()
  ; BalanceTests.run ()
  ; PropertyTests.run ()
  ; Harness.run () )

fun main () =
  OS.Process.exit
    (if runAllSuites () then OS.Process.success else OS.Process.failure)
