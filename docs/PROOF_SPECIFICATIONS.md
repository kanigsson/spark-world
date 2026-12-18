# 1. Specifying functional correctness

Suppose a vector contains `"ab"`. We push `'c'`, then pop it. Can we
prove that the vector again contains `"ab"`?

If Push promises only that the length increases by one and that the
last element is the character supplied, `"aac"` meets both requirements.
Popping the last character would leave `"aa"`.

This is a useful test for a postcondition. Take a client that ought to
work and try to invent a result that satisfies the contract but breaks
the client. Here the client needs a fact about *every old position*.
We can give it that fact in several ways. In each case we want to
settle two questions. Does the implementation always satisfy the
contract? Does every result the contract allows meet the client's needs?

## 1.1 A function for the result

Our [bounded vector](../experiments/proof_patterns/api/vectors.ads)
stores up to 100 characters. Its ghost function `Model` returns a
one-based string containing the active characters. An empty vector
has the empty string as its model. We can now describe Push using
ordinary string concatenation.

```ada
function Append (Before : String; X : Character) return String
is (Before & X)
with Ghost, Pre => Before'First = 1 and Before'Length < Capacity;

procedure Push (V : in out Vector; X : Character)
with
  Pre  => Length (V) < Capacity,
  Post => Model (V) = Append (Model (V)'Old, X);
```

`Model (V)'Old` is the string at entry to Push. Concatenation preserves
the entire string and puts one character after it. The equation rules
out `"aac"` immediately. The precondition matters too. When the vector
is full, no vector of this type could hold the promised string.

Now consider [Cancel](../experiments/proof_patterns/api/clients.adb),
the client we started with. If the entry model is `S`, the model after
Push is `S & X`. Pop promises to keep the prefix ending one position
before the last character. That prefix is precisely `S`, even if
`S` was empty. Our client can promise `Model (V) = Model (V)'Old`.

The choice of equality matters. In the [implementation](../experiments/proof_patterns/api/vectors.adb),
Pop decrements the length. The slot just beyond the active prefix
still contains `X`. The contents have been restored even though an
unused slot may have changed.

A function is particularly convenient when a client constructs its
answer in stages. The [next client](../experiments/proof_patterns/api/clients.ads#L17)
calls Push twice.

```ada
procedure Push_Two (V : in out Vector; X, Y : Character)
with
  Pre  => Length (V) <= Capacity - 2,
  Post => Model (V) = Append (Append (Model (V)'Old, X), Y);
```

The precondition leaves room for both calls. The inner Append gives
the model after the first call. Substituting that expression into
the second call's postcondition gives the promised result. We never
have to name the intermediate vector.

> **Experimental evidence 1.1**
> The [five straight-line clients](../experiments/proof_patterns/API.md#what-callers-have-to-prove)
> proved without assertions or lemma calls. They include Cancel and
> `Push_Two` as well as clients that read the last character or check
> that an arbitrary earlier character survives.

## 1.2 A predicate for the same operation

A client that reads an old position needs to know that the position
is still valid and its value has survived. We can make those facts
explicit in a predicate on the two states.

```ada
function Is_Append
  (Before : String; X : Character; After : String) return Boolean
is (After'Length = Before'Length + 1
    and then (for all I in Before'Range => Before (I) = After (I))
    and then After (After'Last) = X)
with
  Ghost,
  Pre => Before'First = 1 and Before'Length < Capacity
         and After'First = 1;
```

The postcondition of Push becomes
`Is_Append (Model (V)'Old, X, Model (V))`. The three clauses specify
the length, the preserved prefix and the new element. If the length
is wrong, `and then` stops evaluation before either read of `After`.

How do we know the two contracts give clients the same information?
Take an arbitrary candidate `After`. If it equals `Before & X`, it
satisfies all three clauses. Conversely, the length clause fixes the
number of positions, the preservation clause fixes all but the last,
and the final clause fixes that one. There is only one possible answer.

This argument relies on the lower bounds. Ada compares strings by
position. A string indexed from 41 through 43 can equal `"abc"`, yet
reading its first character at index 1 would fail. Both models start
at 1, so we can reuse the same index in the two reads. The
[equivalence proof](../experiments/proof_patterns/api/clients.ads#L7)
states the result for every candidate in this domain.

We could publish the equation and the predicate together. That would
give a maintainer two descriptions to keep consistent. For this API,
keep the equation. It composes directly, and callers that read individual
positions already have the facts they need.

> **Experimental evidence 1.2**
> All seven [Push clients](../experiments/proof_patterns/API.md#results-on-2026-12-17)
> proved with the equation, the predicate and their conjunction using
> Z3 and cvc5 on five GNATprove installations. With Z3 alone at 5,000
> steps, the predicate left Filter's postcondition open on both Pro
> builds where the equation proved. Adding the predicate to the equation
> gained no complete proofs. No client called the equivalence lemma.

## 1.3 A change at one position

Replace the second character of `"abc"` with `'x'`. A client expects
`"axc"`. A promise about position 2 alone would also admit `"xxx"`.
We need a *frame condition*, a statement of what stays unchanged.

An Ada 2022 delta aggregate expresses the result by starting from a
value and specifying its changes. Here the starting value is the
model of the entry vector.

```ada
procedure Replace (V : in out Vector; I : Positive; X : Character)
with
  Pre  => I <= Length (V),
  Post => Model (V) = (Model (V'Old) with delta I => X);
```

The aggregate has the old bounds. Every position other than `I` keeps
its old character. In particular, two writes at the same position
have the effect of the second write alone. The
[Overwrite client](../experiments/proof_patterns/api/update_clients.ads)
makes that consequence its own postcondition.

We can also specify the update one position at a time.

```ada
Post => Model (V)'Length = Model (V'Old)'Length
  and then (for all K in Model (V'Old)'Range =>
              Model (V) (K) =
                (if K = I then X else Model (V'Old) (K)))
```

Try dropping the length equality. The quantifier checks the three
old positions, so `"axc!"` passes. Moreover, the quantifier could
index past the end of a shorter candidate. The length equality
both excludes extra characters and makes the reads safe.

> **Experimental evidence 1.3**
> Both [Replace contracts](../experiments/proof_patterns/REPLACE.md#results-on-2026-12-17)
> proved with all five clients using Z3 and cvc5. With Z3 alone, the
> four straight-line clients still proved. The Fill loop reached the
> step limit on three installations with the delta contract and
> `Element` in its invariant. Either the pointwise contract or direct
> model reads in the invariant closed the proof.

If only Fill has trouble, try changing its invariant first. That leaves
the short contract in place for every caller. The
[proof notes](PROOF_NOTES.md#the-update-proves-why-does-the-caller-still-fail)
show the limits of this advice.

## 1.4 Equality of two results

One reversal swaps symmetric positions in place. Another starts with
an empty vector and pushes the input characters in reverse order.
Here is the entire [comparison](../experiments/proof_patterns/api/reverse_clients.adb).

```ada
procedure Compare (Input : Vector; A, B : out Vector) is
begin
   A := Input;
   In_Place (A);
   B := Rebuilt (Input);
end Compare;
```

What should Compare promise? The implementations may leave different
characters in unused storage. The natural claim is

```ada
Post => Model (A) = Model (B)
```

Each [reversal contract](../experiments/proof_patterns/api/reversals.ads)
preserves the length `N` and maps output position `K` to input position
`N + 1 - K`. The two answers therefore have the same length, and at
each position both contain the same input character. When `N = 0`,
the length alone determines the answer.

The argument gives us a second way to write the goal.

```ada
Post => Model (A)'Length = Model (B)'Length
  and then (for all K in Model (A)'Range =>
              Model (A) (K) = Model (B) (K))
```

Going from agreement at every position of two equal-length strings
to equality of the strings is an instance of *extensionality*. The
one-based model lets us compare the same indices again. Here we can
leave that step to GNATprove and keep the shorter postcondition.

> **Experimental evidence 1.4**
> Both [comparison goals](../experiments/proof_patterns/REVERSE.md#results-on-2026-12-17)
> proved on all five installations without an intermediate assertion
> or lemma call. The pointwise goal added two index checks. In a
> [control on FSF 16.1.0](../experiments/proof_patterns/REVERSE.md#two-implementations-one-client),
> weakening either provider's contract to length alone left the
> comparison open with either goal.

## 1.5 A specification that determines a result

Reversal tells us where to find each output character. Sorting poses
a different problem. Which occurrence of `'a'` in `"baca"` supplies
the first `'a'` of `"aabc"`? For characters we have no reason to
choose. We can specify the result through two properties.

```ada
procedure Selection (S : in out String)
with
  Pre  => S'First = 1 and S'Length <= Capacity,
  Post => Ordered (S) and then Same_Values (S'Old, S);
```

`Ordered` requires nondecreasing order. `Same_Values` requires equal
lengths and equal multiplicities, meaning that each character occurs
equally often in the input and output. An unchanged `"baca"`
would satisfy the second property alone. The ordered string `"abbc"`
has the right length and even the right set of characters, yet it
loses an `'a'` and gains a `'b'`.

Do the two properties together determine a unique string? Consider
two nonempty candidates. If one ends in a larger character, that
character is absent from the other candidate, contradicting equal
counts. Their last characters must therefore agree. Remove one from
each. The remaining prefixes are ordered and still have equal counts.
Repeating this step proves equality all the way to the empty string.

The [Unique lemma](../experiments/proof_patterns/src/permutations.ads)
captures this argument. It lets us prove two client properties using
only the sorting contracts.

- **Agreement.** Selection sort and bubble sort each preserve the
  counts of a common input. Their ordered results must be equal.
- **Idempotence.** An ordered input already satisfies the requirements
  on the output. Sorting it must leave it unchanged.

> **Experimental evidence 1.5**
> In the [sorting experiment](../experiments/proof_patterns/PERMUTATIONS.md#results-on-2026-12-17)
> both algorithms proved their contracts. Without the calls to Unique,
> both client equalities reached the 5,000-step Z3 limit on all five
> installations. With the calls, both proved.

There is a precise limit to the argument. Suppose two records have
the same key and different payloads. A sort by key may return them in
either order while preserving every record. At the induction step,
equality of the last keys no longer implies equality of the last
records. If the client relies on a particular order within ties, it
needs an additional guarantee. A stable sort preserves the input
order of records with equal keys.

The [worked proof of agreement](PROOF_SORTING.md) develops the
induction in SPARK and shows where those two client proofs use it.
The proof covers characters. Extending it to stable record sorting
is an [open experiment](../experiments/proof_patterns/PLAN.md#stable-sorting).
