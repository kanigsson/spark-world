Require Import ZArith Bool Reals Lra Lia Psatz CacheRow FormatterGrid FormatterProjection ParserCell.
Open Scope R_scope.

Lemma real_power b e : (0<=e)%Z -> IZR (b^e) = powerRZ (IZR b) e.
Proof. destruct e as [|p|p]; intro E; [reflexivity|apply Zpower_pos_powerRZ|lia]. Qed.

Lemma pow_monotone b e f : 1<=b -> (e<=f)%Z -> powerRZ b e <= powerRZ b f.
Proof.
  intros B E. assert (P : 1<= powerRZ b (f-e)).
  { replace (f-e)%Z with (Z.of_nat (Z.to_nat (f-e))) by (rewrite Z2Nat.id; lia).
    rewrite <- pow_powerRZ. induction (Z.to_nat (f-e)); simpl; nra. }
  replace f with (e+(f-e))%Z at 1 by ring. rewrite powerRZ_add by lra.
  pose proof (powerRZ_lt b e ltac:(lra)). nra.
Qed.

Lemma power_difference b u v : 0<b ->
  powerRZ b (u-v) = powerRZ b u / powerRZ b v.
Proof.
  intro B. replace (u-v)%Z with (u+-v)%Z by ring.
  rewrite powerRZ_add, powerRZ_neg, powerRZ_inv by lra. reflexivity.
Qed.

Lemma split_power b e : (0<b)%Z ->
  IZR (b^(Z.max e 0))/IZR (b^(Z.max (-e) 0)) = powerRZ (IZR b) e.
Proof.
  intro B. rewrite !real_power by lia. rewrite <- power_difference by (apply IZR_lt; lia).
  f_equal. lia.
Qed.

Lemma normalized_ratio q : IZR (num q) / IZR (den q) =
  powerRZ 10 q * powerRZ 2 (127-log2_10 q).
Proof.
  unfold num,den. rewrite !mult_IZR.
  replace (IZR (5^Z.max q 0)*IZR (2^Z.max (bin_exponent q) 0) /
    (IZR (5^Z.max (-q) 0)*IZR (2^Z.max (-bin_exponent q) 0))) with
    ((IZR (5^Z.max q 0)/IZR (5^Z.max (-q) 0))*
     (IZR (2^Z.max (bin_exponent q) 0)/IZR (2^Z.max (-bin_exponent q) 0)))
    by (field; split; apply Rgt_not_eq; apply IZR_lt; apply Z.pow_pos_nonneg; lia).
  rewrite !split_power by lia. unfold bin_exponent.
  replace (q+127-log2_10 q)%Z with (q+(127-log2_10 q))%Z by ring.
  rewrite powerRZ_add by lra.
  replace 10 with (5*2) by lra. rewrite powerRZ_mult_distr by (right; lra). ring.
Qed.

Definition decimal c k := IZR c * powerRZ 10 k.
Definition source_units c k e := decimal c k / powerRZ 2 e.

Lemma source_projection m e q sk c r :
  (0<=126-e-log2_10 q)%Z -> (0<=r)%Z ->
  inside_grid m e q sk (c*10^r) -> source_cell m sk (source_units c (r-q) e).
Proof.
  intros E Rg Inside. unfold inside_grid,grid_den in Inside. unfold source_cell,source_units,decimal.
  assert (D : 0<IZR (den q)) by (apply IZR_lt; apply positive_num).
  assert (Num : IZR (num q)=IZR (den q)*(powerRZ 10 q*powerRZ 2 (127-log2_10 q))).
  { rewrite <- normalized_ratio. field. lra. }
  assert (Link : powerRZ 2 (126-e-log2_10 q)=powerRZ 2 (127-log2_10 q)/(2*powerRZ 2 e)).
  { replace (126-e-log2_10 q)%Z with ((127-log2_10 q)-(1+e))%Z by ring.
    rewrite power_difference, powerRZ_add by lra. rewrite powerRZ_1. reflexivity. }
  assert (Pos : 0 < powerRZ 10 q * powerRZ 2 (127-log2_10 q) * IZR (den q))
    by (repeat apply Rmult_lt_0_compat; auto; apply powerRZ_lt; lra).
  rewrite power_difference by lra.
  set (y := IZR c*(powerRZ 10 r/powerRZ 10 q)/powerRZ 2 e).
  set (factor := powerRZ 10 q*powerRZ 2 (127-log2_10 q)*IZR (den q)) in *.
  assert (Cancel : IZR (c*10^r*8*(2^(126-e-log2_10 q)*den q))=4*y*factor).
  { rewrite !mult_IZR. rewrite !real_power by lia. rewrite Link.
    unfold y,factor. field. split; apply powerRZ_NOR; lra. }
  cbn zeta in Inside.
  destruct (m mod 2 =? 0); destruct Inside as [L H].
  all: first [apply IZR_le in L; apply IZR_le in H|apply IZR_lt in L; apply IZR_lt in H].
  all: rewrite Cancel in L,H.
  all: rewrite !mult_IZR,?minus_IZR,?plus_IZR,?mult_IZR,Num in L,H.
  all: destruct sk; cbn [delta] in L,H.
  all: rewrite minus_IZR,mult_IZR in L; rewrite plus_IZR,mult_IZR in H.
  all: replace (IZR (den q)*(powerRZ 10 q*powerRZ 2 (127-log2_10 q))) with factor in L,H by (unfold factor; ring).
  all: split; nra.
Qed.

Lemma parser_units c k z ep s :
  (0<=z)%Z -> (0<=s)%Z -> (s=z-ep-log2_10 k-3)%Z ->
  IZR (c*2^z*num k)/IZR (base s*den k) = 2*decimal c k*powerRZ 2 ep.
Proof.
  intros Zp Sp S. unfold base,B,decimal. rewrite !mult_IZR.
  rewrite !real_power by lia.
  assert (D : 0<IZR (den k)) by (apply IZR_lt; apply positive_num).
  assert (T : IZR (num k)=IZR (den k)*(powerRZ 10 k*powerRZ 2 (127-log2_10 k)))
    by (rewrite <- normalized_ratio; field; lra).
  assert (E : (z+(127-log2_10 k))%Z = (64+(65+s)+(1+ep))%Z) by lia.
  apply (f_equal (powerRZ 2)) in E. rewrite !powerRZ_add in E by lra.
  change (powerRZ 2 1) with (2*1) in E. rewrite T.
  field_simplify; try (repeat split; first [apply powerRZ_NOR; lra|lra]).
  replace (IZR c*powerRZ 2 z*powerRZ 10 k*powerRZ 2 (127-log2_10 k)) with
    (IZR c*powerRZ 10 k*(powerRZ 2 z*powerRZ 2 (127-log2_10 k))) by ring.
  rewrite E,powerRZ_add by lra. field; repeat split; apply powerRZ_NOR; lra.
Qed.

Lemma relative_units c k e ep : decimal c k * powerRZ 2 ep =
  powerRZ 2 (ep+e) * source_units c k e.
Proof.
  unfold source_units. rewrite powerRZ_add by lra. field. apply powerRZ_NOR; lra.
Qed.

Lemma finite_fields h m sf pf (x y:R) :
  (2<=h)%Z -> (1<=m<2*h)%Z -> (1<=sf)%Z -> (1<=pf)%Z -> (1<sf -> h<=m)%Z ->
  source_cell m ((1 <? sf) && (m =? h)) y ->
  (0<=x<4*IZR h) -> ((1<pf)%Z -> IZR h<=x) ->
  x = powerRZ 2 (sf-pf)*y -> (-1<=sf-pf<=2)%Z.
Proof.
  intros H [M Max] SF PF Normal Cell [X Upper] Lower Scale.
  assert (R : IZR m-/2 <= y <= IZR m+/2).
  { unfold source_cell in Cell. destruct (m mod 2 =? 0), ((1 <? sf) && (m =? h)); lra. }
  apply IZR_le in H. apply IZR_le in M.
  assert (Top : IZR m+1<=2*IZR h).
  { change 1 with (IZR 1). rewrite <- plus_IZR, <- mult_IZR. apply IZR_le. lia. }
  destruct (Z_lt_ge_dec (sf-pf) (-1)) as [Small|S].
  - assert (PN : (1<pf)%Z) by lia. specialize (Lower PN).
    pose proof (pow_monotone 2 (sf-pf) (-2) ltac:(lra) ltac:(lia)).
    change (powerRZ 2 (-2)) with (/(2*(2*1))) in *. exfalso. nra.
  - destruct (Z_lt_ge_dec 2 (sf-pf)) as [Large|L]; [|lia].
    assert (SN : (1<sf)%Z) by lia. specialize (Normal SN). apply IZR_le in Normal.
    pose proof (pow_monotone 2 3 (sf-pf) ltac:(lra) ltac:(lia)).
    change (powerRZ 2 3) with (2*(2*(2*1))) in *. exfalso. nra.
Qed.

Lemma adjusted_order m e q sk c r k len :
  (m<2^53)%Z -> (e<=971)%Z -> (0<=126-e-log2_10 q)%Z ->
  (0<=r)%Z -> k=(r-q)%Z -> (-324<=k)%Z -> (1<=len)%Z -> (10^(len-1)<=c)%Z ->
  inside_grid m e q sk (c*10^r) -> (-324<=k+len-1<=308)%Z.
Proof.
  intros M E Cut Rg K Kmin L Digits In. split; [lia|].
  pose proof (source_projection m e q sk c r Cut Rg In) as Y. rewrite <- K in Y.
  unfold source_cell in Y. assert (Upper : source_units c k e<=IZR m+/2).
  { destruct (m mod 2 =? 0); lra. }
  assert (Top : IZR m+1<=powerRZ 2 53).
  { rewrite <- (real_power 2 53) by lia. change 1 with (IZR 1).
    rewrite <- plus_IZR. apply IZR_le. lia. }
  assert (V : decimal c k=source_units c k e *powerRZ 2 e).
  { unfold source_units. field. apply powerRZ_NOR. lra. }
  pose proof (pow_monotone 2 e 971 ltac:(lra) E) as Scale.
  pose proof (powerRZ_lt 2 e ltac:(lra)). pose proof (powerRZ_lt 10 k ltac:(lra)).
  assert (Bound : powerRZ 2 53*powerRZ 2 971 < powerRZ 10 309).
  { rewrite <- powerRZ_add by lra. rewrite <- (real_power 2), <- (real_power 10) by lia.
    apply IZR_lt. vm_compute. reflexivity. }
  assert (High : decimal c k < powerRZ 10 309).
  { rewrite V. assert (powerRZ 2 53>0) by (apply powerRZ_lt; lra).
    assert (source_units c k e *powerRZ 2 e < powerRZ 2 53*powerRZ 2 e) by nra.
    nra. }
  assert (Low : powerRZ 10 (k+len-1)<=decimal c k).
  { replace (k+len-1)%Z with ((len-1)+k)%Z by ring. rewrite powerRZ_add by lra.
    unfold decimal. apply IZR_le in Digits. rewrite real_power in Digits by lia. nra. }
  destruct (Z_le_gt_dec (k+len-1) 308); auto. exfalso.
  pose proof (pow_monotone 10 309 (k+len-1) ltac:(lra) ltac:(lia)). lra.
Qed.
