Require Import ZArith Lia Bool List CacheRow.
Open Scope Z_scope.

Definition in_word_range (p : Z) := (2^127 <=? p) && (p <=? B*(B-1)).

Lemma checked_range : forallb (fun n => in_word_range (cached_num (Z.of_nat n-341)))
                              (seq 0 667) = true.
Proof. vm_compute. reflexivity. Qed.

Local Strategy opaque [cached_num].
Lemma cached_range q : -341 <= q <= 325 -> 2^127 <= cached_num q <= B*(B-1).
Proof.
  intro Q. pose proof checked_range as H. rewrite forallb_forall in H.
  specialize (H (Z.to_nat (q+341)) ltac:(apply in_seq; lia)).
  rewrite Z2Nat.id in H by lia. replace (q+341-341) with q in H by ring.
  apply andb_true_iff in H. destruct H as [L R]. apply Z.leb_le in L. apply Z.leb_le in R. auto.
Qed.
