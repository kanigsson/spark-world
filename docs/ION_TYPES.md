# Typed Ion streams

The shell tools use binary Amazon Ion 1.0 for values and Ion for command
introspection. This document specifies the implemented type-system foundation, command
syntax, wire contracts and assurance boundaries. Per-project READMEs describe
individual programs. The starting clients are `ion-files` and `ion-display`; manipulation
adds `ion-require`, `ion-where`, `ion-project`, `ion-map`, `ion-fold`, and a pipeline checker.

## Typed data profile

A typed record is an Ion struct whose field names have known symbol text and are
unique within that struct. Uniqueness compares text, including when two symbol
IDs denote the same text. The rule applies recursively, including records in
lists. Missing fields and fields containing null are different observations.
The general Ion codec continues to represent the full Ion data model.

Integers, decimals and floats are distinct types. No implicit numeric or
symbol/string conversions occur. The `null` type represents the untyped null
literal; other primitive types exclude null. `Nullable<T>` adds null; its wire mapping admits `null` and the typed null matching T's outer
Ion kind. Other typed nulls are rejected when that nullable type is required.
Opaque values retain their original numeric precision and annotations.
Arithmetic may have an explicit bounded working range; exceeding it is a
resource error, never a silently narrowed result.

Annotations do not establish structural types by themselves. Filtering and
field extraction preserve existing values and their annotations. Constructing
records, including projection, creates new unannotated records. In particular,
a projected record does not retain an annotation claiming the old filesystem
record shape. Concrete schema constraints can additionally restrict annotations.

## Types and presence

Illustrative notation:

```
{x: Int | r}              required, non-null field
{x?: Int | r}             optional, non-null field
{x: Nullable<Int> | r}    required, nullable field
{x?: Nullable<Int> | r}   optional, nullable field
```

A row describes fields plus either a closed tail or a row variable. Each label
occurs at most once. The tail of `{x: T | r}` lacks x, whether x is required,
optional, or explicitly absent. An explicitly absent field is useful when
solving constraints, and is omitted from constructed values. Its value type is
unobservable and imposes no constraint; requiring a statically absent field
produces an empty stream, whose element constraints hold vacuously.

Field presence has three concrete states: required, optional, absent. Presence
variables quantify over these states independently of value-type variables.
For example, requiring a field can preserve its value type and the rest of the
record while changing its presence:

```
ion-require x : forall a p r.
  Stream {x: p(a) | r} -> Stream {x: required(a) | r}
```

Missing inputs are discarded. Null inputs count as present. The command does
not claim that a nullable value became non-null.

Plain field access requires a required field. Optionality is not implemented
by implicitly treating an absent field as a null. General mapping and folding
use the same expression typing rules as predicates.

## Inference and composition

The foundation is rank-one polymorphism with type variables, row variables,
presence variables, lists, nullable types, and named recursive aliases.
Unification checks occurs constraints and row-label absence constraints. Each
command's quantified variables are fresh when composing a pipeline.

Required input cannot be satisfied by optional output. A consumer explicitly
accepting optional input can accept required or absent input. Nullable input
can accept its non-null value type; the reverse requires an explicit operation
that establishes non-nullness. The implementation must distinguish directional
input compatibility from equality used to type expression operators.

`Any` is an explicit unrestricted type, not permission to invent a guaranteed
field or primitive type. In particular, a stream of Any cannot statically satisfy
a consumer requiring `{size: Int | r}`. `ion-display` accepts Any.

Recursive aliases describe data such as nested filesystem trees. They are
explicitly declared; the expression language does not infer arbitrary recursive
types. Solver arenas, work queues, expression depth and value buffers have
explicit limits. Exhaustion produces a resource diagnostic.

A checker queries argument-dependent `--type` signatures, instantiates them,
and checks adjacent stream types before executing a pipeline. It checks the
advertised contracts, not whether arbitrary external programs tell the truth.
Runtime consumers validate the typed profile and their operational requirements.
Proof of type-system soundness is distinct from SPARK Silver verification of
runtime safety, initialization, data flow and termination.

## Protocol and schemas

Quantified signatures use `command_type_v2`, extending the original concrete
`command_type_v1` protocol.
The scheme vocabulary is encoded in Ion and names type, row and presence
variables explicitly. Input and output share variable identities within one
scheme. A source has unused stdin; a terminal renderer has text stdout rather
than an Ion element type. Explicit recursive definitions avoid cyclic wire data.

ISL 2.0 remains the concrete validation language. It can express required,
optional and nullable fields and unique field names. It does not provide the
quantification and input/output relationships needed for command schemes.
Schemas and schemes therefore serve complementary roles.

## Implementation sequence

1. Shared bounded type representation, unification, presence and row constraints;
   scheme serialization and argument-dependent signatures for existing tools.
2. Shared expression engine and `ion-require`/`ion-where`, tested as a complete pipeline.
3. A checker that queries executable contracts and diagnoses incompatible stages.
4. Projection and general mapping, with accurate output types.
5. Folding with an explicit initializer, invariant accumulator type and limits.

All five steps are implemented. Executable tests and Silver checks accompany
the shared libraries and expression core.

## References

- [Ion specification](https://amazon-ion.github.io/ion-docs/docs/spec.html)
- [Ion Schema 2.0](https://amazon-ion.github.io/ion-schema/docs/isl-2-0/spec.html)
- [Rémy: publications on record type inference](https://gallium.inria.fr/~remy/publications.html)

## Implemented vocabulary and command syntax

`libs/stream_types` implements the bounded arena and solver. It keeps equality
(`Unify`) distinct from directional consumer/producer compatibility
(`Unify (..., Directional => True)`). Records have unordered unique labels.
A record tail is closed or a row variable; solved tails can contain row
fragments. A presence variable binds to required, optional or absent.

The solver performs an occurs check before binding a variable. Adding a label
to a row records a lacks constraint on its tail, and binding a constrained tail
propagates that constraint. Explicit named aliases support recursive structures
such as filesystem trees. A primitive operator can additionally constrain a type
variable to a finite domain: equality currently supports Int, Bool, String,
Symbol and their nullable forms; ordering supports non-null Int, String, Symbol.
Those constraints travel with quantified variables in the wire signature.
Comparison with `null` tests nullness, including typed nulls, and is available
for every value type.

The implementation has explicit finite budgets. It does not claim unrestricted
HM completeness or a proof of principal types. Tests exercise substitution,
row capture, presence, occurs and lacks rules; Silver covers executable safety
and termination, rather than logical soundness of the calculus.

### Version 2 contracts

`command_type_v2` keeps the command, transport descriptions and optional concrete
`schemas` list, and adds a `type_scheme_v1` value under `scheme`. `stdin.scheme`
and `stdout.scheme` refer to the input/output sides of that scheme. A named
file's `file_input.type` still refers to a concrete ISL definition. Schemes are
authoritative for composition; ISL definitions are additional validation data.
A polymorphic command can therefore supply a scheme without a concrete ISL
output definition. The v1 encoder remains available for existing callers.

```
type_scheme_v1::{
  forall: [
    {id: 2, kind: type},
    {id: 3, kind: row, lacks: ["x"]},
    {id: 4, kind: presence}
  ],
  aliases: [],
  stdin: stream::{element: record::{
    fields: [{name:"x", value:type_var::{id:2},
              presence:presence_var::{id:4}}],
    rest: row_var::{id:3}
  }},
  stdout: stream::{element: record::{
    fields: [{name:"x", value:type_var::{id:2}, presence:required}],
    rest: row_var::{id:3}
  }}
}
```

The ID namespaces for type/row variables and presence variables are separate.
IDs are local to a scheme; importing a scheme allocates fresh variables. Type
variables may carry `allows:[...]` operator-domain constraints. Primitive types
are symbols (`int`, `string`, `any`, etc.; the null-type symbol is quoted as
`'null'` in Ion text). `list::{element:T}` and
`nullable::{element:T}` are constructors. A closed row is `closed`. Recursive
aliases are declared as `{id:N,name:"Tree",body:T}` in `aliases` and referenced
with `ref::{id:N}`. References and quantified variables must be declared.
Unused stdin is `unused`; non-Ion stdout is `text_utf8`. Unknown constraints,
undeclared references, malformed declarations and unguarded alias cycles are
rejected. Changing the type vocabulary requires an explicit version change.

### Manipulation commands

All five commands consume binary Ion and emit binary Ion. `--help` emits
structured help, and `--type` compiles the arguments and emits a scheme without
reading stdin. `ion-display` remains the plain-text help exception.

- `ion-require x,y`: retain records containing every path; null is present.
  Requested paths become required in the output signature.
- `ion-where EXPR`: retain values whose expression is true. `--not` inverts it.
  The output preserves the input row and value types.
- `ion-project x,y`: construct records containing those top-level fields when
  present, preserving their presence and value types. Use `ion-map` for nested paths.
- `ion-map EXPR`: construct a value for every input value. `input` denotes the whole
  value; `input.x` explicitly accesses a field named x.
- `ion-fold --init INIT EXPR`: evaluate a constant initializer, then evaluate EXPR
  once per input with `acc` denoting the accumulator. The step's output must
  unify with the initializer's type. Empty input emits the initializer once.

Expressions provide dotted field paths, signed integer literals, UTF-8 strings
in double quotes, symbols in single quotes, `true`, `false`, `null`, records,
homogeneous lists, parentheses, arithmetic `+ - * / %`, comparisons
`== != < <= > >=`, and short-circuit boolean `and/or/not` or `&&/||/!`.
Paths begin with an ASCII letter or underscore and contain ASCII letters,
digits, underscores and dots. Quoted strings can name fields in constructed
records. Division truncates toward zero; `%` is signed remainder. String escapes include
newline, carriage return, tab, backslash and quotes. `has(path)` tests presence
and returns true for a present null. General boolean guards do not refine
output field presence: use `ion-require` to establish a guarantee across stages.

Comparisons of integers preserve arbitrary precision. Arithmetic works within
signed 64-bit bounds and reports overflow/resource errors. Other Ion kinds
remain available as opaque values for copying and construction. A copied value
preserves its annotations and numeric payload; symbol IDs are translated when
combining input and accumulator contexts. Unknown symbol values can be copied,
but comparisons requiring unavailable symbol text report an error.

### Checked execution

```
ion-check ion-files --metadata . :: ion-require size :: ion-where 'size > 1048576' :: ion-display
ion-check --run ion-files --metadata . :: ion-require size :: ion-project path,size :: ion-display
```

The checker runs each executable with `--type`, imports its scheme, and checks
adjacent Ion streams in order. Normal checking emits `pipeline_check_v1` with the
composed scheme. `--run` executes the original argument vectors only after all
stages pass, using Bash `pipefail`. Arguments are shell-quoted individually.
Type discovery is limited to five seconds and 1 MiB per stage. Contracts are
captured anonymously and can be queried from a read-only working directory.
A signature mismatch prevents all normal stage execution. The checker trusts
that external programs honor their advertised schemas and schemes.

### Resource limits

- Types: 512 arena nodes, 2,048 fields, 512 presence slots, 4,096 lacks
  constraints, 4,096 solver work items, 128 bytes per label, 24 wire nesting levels.
- Expressions: 8 KiB source, 256 nodes, 32 expression levels, 128 bytes per token.
- Runtime: 16 MiB per binary value/output/accumulator buffer and 8,192 indexed
  value nodes. Typed profile checks apply recursively before evaluating a value.
- Checking: 32 stages sharing the bounded inference arena.

A failed transformation does not emit a fragment of its current output value.
Previously emitted values remain valid Ion. Folding emits its final accumulator
only after successful EOF. Process I/O, allocation and execution are ordinary
Ada adapters outside the Silver boundary.

### Environment and process sources

[apps/system_info](../apps/system_info/README.md) adds two sources with unused
stdin and complete concrete ISL schemas alongside their structural schemes:

- `ion-env [NAME ...]` emits `{name:String,value:String}` records. `--raw`
  changes both value types to Blob for byte-preserving Unix environments.
- `ion-proc [PID ...]` emits Linux process records with required numeric fields
  such as `pid`, `ppid` and `resident_bytes`, plus optional UTF-8 `name` and real
  `uid`. `--args` adds optional argument records with required raw blobs and
  optional UTF-8 text. Neither flag depends on reading input during discovery.

```sh
ion-check --run ion-env PATH :: ion-project name,value :: ion-display
ion-check --run ion-proc :: ion-where 'resident_bytes > 104857600' :: ion-display
ion-check ion-proc --args :: ion-require args :: ion-project pid,args :: ion-display
```

Process snapshots are observational and subject to exits, permission limits and
PID reuse. `ion-require` establishes optional-field presence; it does not make
an unavailable process attribute measurable. These sources preserve numeric
counters and raw byte values rather than guessing types from presentation text.
