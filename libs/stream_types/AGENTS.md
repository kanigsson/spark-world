# stream_types

Bounded caller-owned type arenas, row/presence constraints and scheme encoding.
The core is SPARK. Silver covers runtime safety, initialization, flow and
termination; it is not a proof of inference soundness. Never suppress a check.
Keep directional input compatibility separate from equality/unification.
Row tails must preserve label-absence constraints, including through aliases.
No OS access or heap allocation. Resource exhaustion is an explicit status.
