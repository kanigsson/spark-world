# reed_solomon

Keep the six coefficient positions, field polynomial, and two roots stable.
They determine the encoded bytes. Unknown-error correction applies to a
whole shard. Validate the candidate across every column before modifying
the block so that failed correction preserves the input.

The ghost child `Reed_Solomon.Guarantees` exercises the actual public
decoder calls. Keep it in the normal proof project. Its sent block and
damage index are proof witnesses. Runtime correction receives neither.
Run both test modes and `make prove` after changes to the codec.
