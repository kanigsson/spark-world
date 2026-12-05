# Reed–Solomon recovery in SPARK

Four data shards and two parity shards protect equal-length byte sequences.
`Recover` reconstructs the original six shards given any four intact shards
and their indices. `Correct` takes all six, finds an unknown corrupt shard,
and restores it even when every byte in that shard has changed. The index
of the damaged shard must be the same across the block.

```ada
with Reed_Solomon; use Reed_Solomon;
procedure Example is
   B : Block := [1 => [1, 2, 3, 4, 0, 0]];
   Status : Decode_Status;
   Location : Shard_Id;
begin
   Encode (B);                  --  [1, 2, 3, 4, 4, 0]
   B (1) (D2) := 99;
   Correct (B, Status, Location);
   pragma Assert (Status = Repaired and Location = D2);
   pragma Assert (B (1) = [1, 2, 3, 4, 4, 0]);
end Example;
```

`B (Offset) (Shard)` holds one byte. A block can have any positive lower
bound or be empty. A fresh block initializes all slots to zero. Encoding and erasure
recovery also accept arbitrary placeholders in the slots they replace.
For two erasures pass both indices, in either order. For one erasure pass
its index twice. This requires the other five shards to be consistent with
some codeword, which `Can_Repair` can check.

## Decoder results

| Input to `Correct` | Result | Effect |
| --- | --- | --- |
| Valid codeword | `Clean` | Preserves the block |
| Exactly one shard away from a valid codeword | `Repaired` | Restores that unique codeword and reports the shard |
| No codeword within one shard | `Uncorrectable` | Preserves the entire input |

Read `Location` when the result is `Repaired`. Beyond one unknown corrupt
shard, the received data can be closer to a different codeword. For example,
changing the parity bytes of an all-zero column to `3, 2` produces
`[0, 0, 0, 0, 3, 2]`. Its nearest valid column is `[0, 0, 0, 1, 3, 2]`,
so the decoder reports a repair to `D3`.

## Format and proof

Each column is a shortened systematic RS(6,4) code over GF(256), using
the primitive polynomial `0x11D` and primitive element `α = 2`. Bytes
`D0, D1, D2, D3, P, Q` are polynomial coefficients from highest degree
to lowest. A codeword evaluates to zero at both 1 and α. These two field
values are the syndromes used in recovery. For a candidate single error,
the first syndrome gives its magnitude. The candidate must cancel both
syndromes at every offset before the decoder writes to the block.

[The end-to-end theorems](src/reed_solomon-guarantees.ads) quantify over
an arbitrary valid sent block, arbitrary received bytes at the damaged
positions, and all supported array bounds. Their bodies call the public
decoders. For erasures the postcondition is equality with the entire
sent block. For an unknown corruption it also establishes the reported
status and exact location. The encoder produces a valid codeword while
preserving all four data shards. The uniqueness lemma therefore fixes its
parity bytes as well. The field division table is checked by proof for every
distinct pair of shard indices and every possible byte.

## Build and check

Run `make build`, `make test`, `make test-contracts`, `make flow`, and
`make prove` in this directory. The library has no external runtime
dependencies. The tests include independent parity vectors from Python
`reedsolo` 1.7.0 (`RSCodec(2).encode`), all erasure-index pairs, and all
255 nonzero byte changes at each possible unknown location.

GNATprove FSF 16.1.0 discharged all 98 checks across the codec, field
arithmetic and recovery theorems, with zero justified or unproved checks.
The normal and contract-enabled test builds each passed 1,572 checks.
