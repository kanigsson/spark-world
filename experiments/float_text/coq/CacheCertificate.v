(* The range is the Decimal_Power subtype in Float_Text.Powers. *)
Require Import ZArith Lia List Bool CacheRow.
Open Scope Z_scope.

Definition certified q := row_check q 512 0 && row_check q 16 8.

Lemma all_rows : forallb (fun i => certified (Z.of_nat i-341)) (seq 0 667) = true.
Proof. vm_compute. reflexivity. Qed.

Local Strategy opaque [row_check search check].

Theorem certificates q : -341 <= q <= 325 ->
  row_check q 512 0 = true /\ row_check q 16 8 = true.
Proof.
  intro Q. pose proof all_rows as C. rewrite forallb_forall in C.
  specialize (C (Z.to_nat (q+341)) ltac:(apply in_seq; lia)).
  rewrite Z2Nat.id in C by lia. replace (q+341-341) with q in C by ring.
  now apply andb_true_iff in C.
Qed.
