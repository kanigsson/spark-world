Require Import ZArith Lia CacheRow CacheScaling CacheCertificate.
Open Scope Z_scope.

Theorem all_scales q x s high correction :
  -341 <= q <= 325 -> 0 <= x < B -> 0 <= s <= 63 ->
  (x mod 512 = 0 \/ (x mod 16 = 0 /\ 8 <= s)) ->
  B*high-correction = cached_num q ->
  let t := 2^(65+s) in let k := x*high-x*correction/B in
  let w := k/t in let r := k-w*t in
  2*w + (if 1 <? r then 1 else 0) =
  (x*num q)/(base s*den q) + ceiling (x*num q) (base s*den q).
Proof.
  intros Q X S [A|[A S8]] P.
  - apply (scaled_code q 512 0 s x high correction); try assumption; try reflexivity; try lia.
    exact (proj1 (certificates q Q)).
  - apply (scaled_code q 16 8 s x high correction); try assumption; try reflexivity; try lia.
    exact (proj2 (certificates q Q)).
Qed.
