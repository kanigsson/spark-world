# stream_types

Bounded row-polymorphic command types for the structured shell tools. The
[cross-project specification](../../docs/ION_TYPES.md) defines presence,
nullability, row constraints, quantified schemes and the Ion wire vocabulary.
This library is designed for external clients: command discovery emits its
schemes and the manipulation tools infer and compose them.

`Arena` owns all storage. `New_Type`, `New_Presence` and `Add_Field` construct
types; `Unify` solves equality or directional input compatibility. `Resolve`
follows substitutions, `Base` additionally unfolds explicit aliases, and
`Find_Field` traverses solved row fragments. Failure leaves valid partial
substitutions; discard a failed inference rather than reusing it.
`Stream_Types.Wire` serializes schemes and imports fresh variable identities.

No heap or OS access occurs in src/. Resource limits are explicit statuses.
Silver covers runtime safety, initialization, flow and termination; it is not
a proof of type-system soundness or unrestricted inference completeness.

```
make build
make test
make prove
make flow
make format-check
```

Use the repository's matching toolchain. Local overrides belong in ignored
local.mk. The proof target analyzes this library alone against installed
SPARKlib contracts; dependencies have separate targets.
