# gen-prelude — vendored, nixpkgs-lib-free utilities for the gen ecosystem

[![CI](https://github.com/sini/gen-prelude/actions/workflows/ci.yml/badge.svg)](https://github.com/sini/gen-prelude/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT) [![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-pink?logo=github)](https://github.com/sponsors/sini)

The small pure-utility dependency that lets the pure gen substrate drop `nixpkgs.lib`.
It is `builtins` re-exports plus the handful of pure utilities (`genAttrs`, `unique`,
`filterAttrs`, `fix`, `optional`, `sort`, …) the substrate uses, vendored
behavior-identically from nixpkgs `lib`.

**Not** a type system, **not** a module-system shim — only general pure utilities. The
`lib.types` / `mkOption` / `evalModules` tier is a separate concern (a Korora-class
replacement) and out of scope here.

Dependency class: **A (pure)** — the lib takes no flake inputs and imports nothing from
`nixpkgs.lib`; it is the nixpkgs-lib-free base every other pure gen lib depends on. The
lib flake carries zero inputs, so a consumer's lock gains no transitive nixpkgs
dependency from pulling gen-prelude in. Purity is enforced structurally (the flake has
no inputs to draw a `lib` from) and that structure is itself asserted, by the `purity`
suite, rather than left as an argument; every utility vendored from nixpkgs is held
byte-behavior-identical to its counterpart by the `prelude-fidelity` test suite. (The
few gen-prelude-originals with no nixpkgs counterpart — `indexOf`, `dedupByKey` — are
covered by the literal-expectation `prelude` suite instead; see [Provenance](#provenance).)

## Table of Contents

- [Overview](#overview)
- [Gen Ecosystem](#gen-ecosystem)
- [Usage](#usage)
- [API Reference](#api-reference)
- [Testing](#testing)
- [Performance](#performance)
- [Provenance](#provenance)

## Overview

gen-prelude is a single attrset of pure functions — no inputs, no functor. Two kinds of
member:

- **`builtins` re-exports** — direct aliases of Nix `builtins` (`map`, `filter`,
  `foldl'`, `genList`, `partition`, …), grouped under one name so consumers need not
  reach into `builtins` themselves.
- **Vendored pure utilities** — the small set of `nixpkgs.lib` helpers the gen substrate
  actually uses (`genAttrs`, `filterAttrs`, `unique`, `fix`, …), copied here
  so the pure gen libraries can depend on gen-prelude instead of `nixpkgs.lib`. Each is
  behavior-identical to its `lib.*` original on valid inputs covered by `prelude-fidelity`.
  `setAttrByPath` and `getAttrByPath` (nixpkgs' `getAttrFromPath`) also refuse a malformed or
  missing path with a named `throw` that `tryEval` catches, where the original's error cannot be
  caught.

The mental model: wherever a pure gen lib would have written `lib.X`, it writes
`prelude.X` instead and gets matching valid-input semantics with no `nixpkgs.lib` in its closure.
Downstream libraries — gen-graph (`phaseOrder` over condensation), gen-vars, gen-scope,
gen-dispatch, and others — build on exactly this surface.

## Gen Ecosystem

| Library                                              | Role                                                                                                                   |
| ---------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| [gen-prelude](https://github.com/sini/gen-prelude)   | **This lib** — Pure nixpkgs-lib-free utility base (builtins re-exports + vendored lib utils)                           |
| [gen-algebra](https://github.com/sini/gen-algebra)   | Pure primitives (record, either, intensional identity)                                                                 |
| [gen-types](https://github.com/sini/gen-types)       | Clean-room MIT structural type checker (leaf/poly checkers; `verify: v → null\|err`)                                   |
| [gen-merge](https://github.com/sini/gen-merge)       | Byte-mode module merge engine (`evalModuleTree`, byte-identical to nixpkgs `lib.evalModules` over the priority subset) |
| [gen-schema](https://github.com/sini/gen-schema)     | Typed registries (kinds, instances, collections, refs); re-hosted on gen-merge                                         |
| [gen-aspects](https://github.com/sini/gen-aspects)   | Aspect type system (traits, classification, dispatch); re-hosted on gen-merge                                          |
| [gen-scope](https://github.com/sini/gen-scope)       | HOAG scope-graph evaluator (demand-driven, \_eval memoization, circular attributes)                                    |
| [gen-graph](https://github.com/sini/gen-graph)       | Accessor-based graph query combinators (traversal, condensation, phaseOrder)                                           |
| [gen-select](https://github.com/sini/gen-select)     | Selector algebra (pattern matching over graph positions)                                                               |
| [gen-bind](https://github.com/sini/gen-bind)         | Module binding (inject external args into NixOS modules)                                                               |
| [gen-dispatch](https://github.com/sini/gen-dispatch) | Relational rule dispatch STEP (stratified phases, conflict resolution)                                                 |
| [gen-memo](https://github.com/sini/gen-memo)         | The incremental plane — decides reuse, never evaluates (change propagation, AFFECTED set)                              |

## Usage

### As a flake input

```nix
{
  inputs.gen-prelude.url = "github:sini/gen-prelude";

  outputs = { gen-prelude, ... }:
    let
      prelude = gen-prelude.lib;
    in
    {
      example = prelude.genAttrs [ "a" "b" ] (n: n + "!");
      # => { a = "a!"; b = "b!"; }
    };
}
```

gen-prelude has **no inputs**, so nothing transitive (no nixpkgs) enters your lock. The
`.lib` output is a plain value — there is no `gen-prelude { inherit lib; }` functor call.

### Without flakes

```nix
let
  prelude = import "${builtins.fetchGit { url = "https://github.com/sini/gen-prelude"; }}/lib";
  # or, against a local checkout:  prelude = import ./path/to/gen-prelude/lib;
in
prelude.unique [ 3 1 1 2 3 ]  # => [ 3 1 2 ]
```

`import ./lib` evaluates directly to the lib attrset. The root entry is a nullary function
over it — `import ./default.nix { }` — so the empty call, not the bare import, is the
non-flake entry text.

## API Reference

Every name below is a top-level member of the lib attrset (verified against
`nix eval .#lib --apply builtins.attrNames`). 69 members total.

### builtins re-exports

Direct aliases of Nix `builtins`, re-exported so consumers depend only on gen-prelude:

```
all  any  attrNames  attrValues  concatLists  concatMap  concatStringsSep  elem
elemAt  filter  foldl'  genList  groupBy  head  isAttrs  isList  length  listToAttrs
map  mapAttrs  match  partition  sort  stringLength  substring  tail
```

Semantics are exactly those of the corresponding `builtins.*`.

### Readers

- `isFunction f` / `functionArgs f` — nixpkgs' `lib.isFunction` / `lib.functionArgs`:
  **functor-aware**, through a `__functor` that is itself a functor or returns one. A functor
  carrying `__functionArgs` (nixpkgs `setFunctionArgs`, and every `door` below) is a function, and
  its published map is its arguments, at whatever returned level it is published; on a lambda they
  answer exactly what the builtins answer. They are NOT the `builtins` of the same names, which
  read a functor as a non-function and abort uncatchably on one. They give nixpkgs' answer on every
  functor chain within `applicableLevels` (32) `__functor` steps. Beyond it, where nixpkgs recurses
  until the stack overflows, each refuses catchably, naming the bound
  (`` "gen-prelude.isFunction: a functor that reaches no function within 32 `__functor` steps" ``).
  `isFunction` is `applicability`'s verdict; `functionArgs` is nixpkgs' recursion on the same fuel.

- `patternOf f` — the shape of a function's pattern, `{ kind; formals; ellipsis; wholeArgumentBound; }`,
  every field always present. `kind` is `"named"` for `x:`, `"set"` for `{ … }:` (with or without `@`), and
  `"primop"` for a builtin or a primop application. `formals` is `functionArgs f`, and `ellipsis` is
  true exactly when a set pattern carries `...`. It answers what `functionArgs` cannot: that is
  `{ }` for `x:`, `{ }:` and `{ ... }:` alike. Functor-aware by the same rule: `kind`,
  `ellipsis` and `wholeArgumentBound` describe the lambda the call applies, the head `applicability` reaches, while for a functor publishing
  `__functionArgs`, `formals` is that published claim, so the two may describe different things
  (a `door` reads `"named"` with its derived formals). Its domain is `isFunction` values: a
  non-function is refused at the record itself. The two sources are independent, so every other
  refusal fires only where its field is read: `kind`, `ellipsis` and `wholeArgumentBound` refuse a rendering the parse
  does not read, and `formals` refuses a functor whose `__functionArgs` is not an attrset of
  booleans. A reader of `kind` is never refused on `formals`, nor a reader of `formals` on the
  rendering. Each refusal is a catchable `throw "gen-prelude.patternOf: …"`. **Cost**, per
  application over applying nothing, the same on upstream Nix, Determinate and Lix: reading `kind`
  or `wholeArgumentBound` costs 13 thunks (14 on a set pattern), `formals` alone 8, since it never
  renders the lambda, and the whole record 14 (15). Reading `wholeArgumentBound` renders the pattern,
  as `kind` does, so its allocation grows with the length of the pattern; unread, the field costs one
  thunk and no function call. A `door` call costs +3 thunks and +4.5 µs. A consumer pays it where it
  reads a pattern.

  `wholeArgumentBound` says whether the pattern gives the whole argument a name. It is `true` for
  `x:` and for a set pattern with `@`, on either side, with or without `...`; it is `false` for a set
  pattern without `@` and for a primop. A caller asks because `formals` does not say what a function
  can see:

  ```nix
  a = { host, ... }: host;
  b = args@{ host, ... }: args ? user;

  (patternOf a).formals == (patternOf b).formals                 # true: both ask for `host`
  (patternOf a).wholeArgumentBound                               # false
  (patternOf b).wholeArgumentBound                               # true: `b` holds the whole set
  ```

  A caller that hands `b` only `{ host = …; }` gets `args ? user == false` and no error. It does not
  say which name was chosen (`_:`, `x:` and `args:` read the same), nor whether the body reads it. A
  closed pattern such as `args@{ host }:` reads `true` too, and Nix still refuses it any attribute but
  `host`, so read `ellipsis` before passing more than the formals.

  **It depends on `builtins.toXML`**, the one call in the library (`lib/pattern-shape.nix`):
  no builtin exposes a function's `...`, so the pattern is read from the
  evaluator's XML rendering of the lambda, which carries the pattern and never the body or
  defaults. The parse is anchored on that rendering's head element (`<varpat name="…" />`,
  `<attrspat>` with ` ellipsis="1"` then ` name="…"`, or `<unevaluated />`), and the regex never
  runs over a long name: it reads the rendering's first 1024 characters, and where a long name
  pushes the head's close past them, the rendering's token skeleton (split on `"`, which the
  evaluator escapes inside every attribute value, with long values elided). No length of name is
  refused. **Failure mode:** if an evaluator changes the rendering, every read of `kind`,
  `ellipsis` or `wholeArgumentBound` refuses by name and never misreads (`formals` still serves), and the `pattern-shape`
  rendering-pin cell reds in CI first.
  **Option (c), not taken:** read no XML and treat every `functionArgs == { }`
  shape alike. It needs no rendering, but it cannot tell `x:` and `{ ... }:` (which accept any set)
  from `{ }:` (which accepts only the empty one), so a consumer has to hand all three the same
  argument; and no builtin exposes an ellipsis, so `{ a }` and `{ a, ... }` cannot be told apart
  under (c).

- `applicability f` — what Nix can apply, and the function it applies (`lib/applicable.nix`):
  `{ verdict; head; }`. Nix applies a set carrying `__functor` as
  `(f.__functor f) x`, and `__functor` may itself be such a set, so the reader runs that call rule
  for one unknown argument. `verdict` is `true` when it reaches a function (`head` is that function,
  the one the argument meets), `false` when Nix would call a non-function or a `__functor` whose set
  pattern cannot bind the pushed set (a missing required formal, or an extra attribute without
  `...`), and `null` when no answer comes within `applicableLevels` (32) `__functor` steps; `head`
  is `null` unless the verdict is `true`. Applicability is only semi-decidable (a `__functor` may
  return its own set forever), so the walk is fuelled, and an exhausted walk answers rather than
  overflowing. It runs the caller's `__functor` code, and what that code throws, it throws. A
  `{ }:` `__functor` reads as binding (`functionArgs` cannot tell it from `x:`).

- `isApplicable f` — the bool a door asks: `builtins.isFunction f || (applicability f).verdict == true`, so a lambda costs no walk and an exhausted walk is `false`, never `null`. It
  differs from `isFunction` only there: `isFunction` refuses an exhausted walk by name.

- `applicablePatternOf f` — the pattern where the argument meets it: `patternOf f` where
  `isFunction f` holds (so a published `__functionArgs` is honoured), else `patternOf` of the
  reached head. Its domain is `isApplicable` values; an unapplicable value is refused by
  `patternOf`'s name, and an exhausted walk by `isFunction`'s.

- `applicableKindOf v` — a refused value's kind as a door names it: `` "a functor that reaches no function within 32 `__functor` steps" `` where the walk exhausted the bound, else
  `"a ${builtins.typeOf v}"`.

### Vendored pure utilities

Behavior-identical copies of `nixpkgs.lib` helpers:

- `genAttrs names f` — attrset with each name in `names` mapped to `f name`.
- `nameValuePair name value` — `{ inherit name value; }` (pairs for `listToAttrs`).
- `optional cond x` — `[ x ]` if `cond` else `[ ]`.
- `optionalAttrs cond attrs` — `attrs` if `cond` else `{ }`.
- `optionalString cond s` — `s` if `cond` else `""`.
- `last xs` — final element (throws on `[ ]`).
- `init xs` — all but the final element (throws on `[ ]`).
- `setAttrByPath path value` — the nested attrset holding `value` at `path`; `[ ]` returns
  `value` unchanged. Throws `gen-prelude.setAttrByPath: path must be a list of strings` when
  `path` is not one.
- `getAttrByPath path attrs` — the value at `path`; `[ ]` returns `attrs` unchanged. Throws
  `gen-prelude.getAttrByPath: attribute path '<dotted>' not found` on a missing key or a
  non-attrset encountered mid-path, naming the whole requested path rather than the segment
  that failed. nixpkgs spells this one `getAttrFromPath` since its rename; the older name is
  kept for symmetry with the writer. Both refusals are **named and catchable**, where nixpkgs'
  is an uncatchable `abort` — fidelity for this pair is asserted on the happy path only.
- `unique xs` — order-preserving deduplication under structural `==`, first occurrence
  kept. Total on every value: ints, lists, attrsets and functions all work. Internally a
  guarded two-path — a list of strings routes to a linear key→first-index table, anything
  else to the original quadratic fold, retained deliberately because Nix has no total
  injective pure value→string key. See [Performance](#performance) for what each path
  costs and where the trade lies.
- `findFirst pred default list` — the first element satisfying `pred`, else `default`
  (nixpkgs `lib.findFirst`; `foldl'`-based, stack-safe, no early cutoff).
- `filterAttrs pred attrs` — attrset keeping entries where `pred name value`.
- `mapAttrsToList f attrs` — list of `f name value` over the attrset.
- `groupBy keyOf xs` — attrset grouping each element of `xs` under the string key
  `keyOf x`; each value is the list of elements sharing that key, in input order. A
  `builtins` re-export, not a vendored copy: the primop is linear where an accumulating
  fold rebuilds each group at every step.
- `concatMapStringsSep sep f xs` — `map f xs` joined by `sep`.
- `concatMapStrings f xs` — `map f xs` concatenated (`concatMapStringsSep ""`).
- `hasPrefix pre s` — whether `s` starts with `pre`. A path `pre` is refused (thrown), as in nixpkgs.
- `hasSuffix suf s` — whether `s` ends with `suf`. A path `suf` is refused (thrown), as in nixpkgs.
- `isStringLike x` — whether `toString` coerces `x`: a string, a path, or a set with `outPath` or
  `__toString` (every derivation).
- `imap0 f xs` — `map` with a 0-based index: `f index element`.
- `fix f` — least fixed point `let x = f x; in x`.
- `max a b` — the larger of two comparables.
- `range from to` — inclusive integer range (`[ ]` when `from > to`).
- `removePrefix pre s` — `s` with a leading `pre` stripped (unchanged if absent). A path `pre` is
  refused (thrown), as in nixpkgs.
- `removeSuffix suf s` — `s` with a trailing `suf` stripped (unchanged if absent). A path `suf` is
  refused (thrown), as in nixpkgs.
- `splitString sep s` — `s` split on the literal `sep` (regex metacharacters are escaped); a
  separator at either end yields an empty piece there, and every piece keeps `s`'s string context.
- `reverseList xs` — `xs` in reverse order.
- `remove e xs` — `xs` without every element `== e`.
- `recursiveUpdate lhs rhs` — `lhs // rhs`, recursing where both sides hold an attrset at the same
  name; anywhere else `rhs` wins.

### Door constructs

Shared by every published gen door. Each takes the name of the door the caller invoked and
refuses, catchably, as `<door>: … (in prelude.<construct>)`:

- `checkOptions door accepted opts` — a closed options set; an unknown field is refused by name.
- `checkRequired door required record` — an open data record; a missing field is refused, an
  extra one admitted.
- `checkGuarded door guardName guardedNames record` — a record field that is one of a sibling
  options step's own names is refused by name.
- `refusals` — the text of every refusal above, as values: each construct throws exactly
  `refusals.<name>` of its own arguments (`optionsNotASet`, `unknownOption`, `recordNotASet`,
  `missingField`, `guardedField`, `unknownReference`, `ambiguousDeclaration`,
  `unregisteredDeclaration`, `unlocatedDeclaration`, `notAReference`). A consumer's test composes
  its expected message through them with its own literal door, field and accepted set, so it keeps
  every assertion and pins none of this library's wording.
- `door { name; required ? [ ]; optional ? [ ]; open ? false; optionsStep ? null; next ? null; } body`
  — the door constructor: a
  functor that publishes its field contract as data, `__contract` plus the
  derived `__functionArgs` (required ↦ `false`, optional ↦ `true`), and checks its argument at its
  own application — `checkRequired` for an `open` record, `checkOptions ∘ checkRequired` for a
  closed one — before `body` runs. A curried door is a chain of doors, one per record step. The spec record is itself
  checked at `door spec`: an unknown field, and a field both required and optional, are refused by
  name.
  - `next` publishes the chain's later steps as data, `__contract.next` (OQ16 "nest"): the record
    step's spec, bound once and used both as `next` and as `door recordSpec`. A positional step
    between two record steps is the node `{ positional = "<operand>"; next = recordSpec; }`. A door
    declaring `next` refuses, by name, a body whose result is not a door of `next.name` (or, behind a
    positional node, not a function). `__functionArgs` still reads step 1 only.
  - A record step naming its `optionsStep` is refused at `door spec` unless that door's `next`
    reaches exactly this step's contract: an undeclared chain and a same-name drift both refuse once
    per spec, never per application.
- `identifierOf { hint ? "name"; form ? "an attrset"; } { entries; isCanonical; } door ref` — a
  reference written as an identifier (a string) or a declaration value, to its identifier. Options
  first, then the registry; both steps are doors. The `hint` field only locates candidates; the
  member's `isCanonical v k` decides, and nothing is minted.

### gen-prelude-original (no nixpkgs equivalent)

Four helpers with no `nixpkgs.lib` counterpart, so they are covered by the
literal-expectation `prelude` suite rather than `prelude-fidelity`:

- `indexOf xs x` — first position of `x` in `xs` (structural `==`), or `-1` if absent.
  List-first arg order (`xs` then `x`), built on the same stack-safe first-match scan as
  `findFirst`.

- `iterateBounded strict step init bound` — `step` applied once per element of `bound`,
  returning the state after the last application. **The elements of `bound` are ignored**:
  only its length is read, as the bound on how many steps can be productive, so a caller
  passes a list it already holds and the loop allocates nothing of its own.

  The stack-safe encoding for a loop that carries state, as `findFirst`'s scan is for one
  that does not. A loop written as a self-applying lambda spends one evaluator frame per
  iteration — Nix does not reuse the frame of a tail call — so its descent depth is the
  iteration count and past `max-call-depth` it aborts with a stack overflow `tryEval`
  cannot catch; `foldl'` is a C-level loop whose frame cost is constant in the iteration
  count. Iterating a fixed number of times where a recursion would run to its own fixed
  point is sound on two properties the **caller** owes: at most `length bound` steps do
  work, and `step` is the identity once no work remains, so the surplus steps idle.

  `strict` names the loop-carried fields and is forced on every intermediate state.
  `foldl'` forces its accumulator only to WHNF — for a record, the record and not its
  fields — so a field left unforced accumulates a thunk chain as long as the loop, and
  forcing it at the end costs C stack: a second, distinct overflow that no
  `max-call-depth` setting bounds and that `tryEval` does not contain either. Pass
  `_: null` when there is nothing to force.

  ```nix
  # gen-graph's Kahn loop: the node-key list is the bound, and every accumulating field of
  # the state is what `strict` forces — `emitted` by its LENGTH, because forcing the spine
  # each step is what keeps its pending carries one deep rather than n.
  prelude.iterateBounded
    (st: builtins.seq st.base (builtins.seq st.residue (
      builtins.seq st.width (builtins.seq st.ready (
        builtins.seq st.count (builtins.length st.emitted))))))
    step
    { base = indeg0; residue = { }; width = 0; ready = heapOfSources; emitted = [ ]; count = 0; }
    keys
  ```

- `absorb { fn; subject; at; } kept twins` — the quotient rule: a collapse of
  data equal under `==` but differing in string context keeps the union of the twins'
  dependency edges. A string `kept` carries it by its context. A non-string `kept` cannot, so a
  collapse that would lose an edge is refused, and so is any collapse holding a coercible set
  that is not a derivation and has attributes beside its coercion (an edge the walk cannot
  read). The refusal is `throw "${fn}: …"` with `fn` the caller's full door name, so it names
  the door the caller invoked. The caller owes that `kept` and the twins already passed its own
  walk. One home for every `==`-collapsing site (gen-view's dedup and set union, gen-scope's
  `set` and `mergeAttrsDeep`), cells in `ci/tests/absorb.nix`.

- `dedupByKey getKey list` — first-occurrence-wins dedup by `getKey x`, order-preserving.
  A `null` key is **always kept and never deduplicated** — the safe direction against
  silent cross-scope content-loss (a keyless element cannot be proven a duplicate, so a
  false-keep equal-merges harmlessly whereas a false-collapse silently drops distinct
  content). Vendored from den-hoag `lib/dedup-by-key.nix`. `getKey` must return a string
  or `null`: any other type is an interpreter type error at the attribute-name site, which
  `tryEval` does **not** catch.

## Testing

```sh
nix develop ./ci --command ci   # guarded
nix flake check ./ci            # the gates too; unguarded
```

`ci` refuses when anything under a declared read root is unknown to git — any extension or name,
`_`-prefixed included — and the remedy is `git add` or a move. The bare `nix-unit --flake ./ci#tests`
and `nix flake check ./ci` are unguarded: they read a git-filtered copy of the tree, so an untracked
cell is silently absent and the run stays green.

The `ci/` directory is a separate flake (it pulls nixpkgs only to supply the `lib`
oracle the fidelity suite compares against — the lib itself pulls nothing). It runs
319 tests across 17 suites (`nix-unit --flake ./ci#tests` ⇒ `319/319 successful`) <!-- gen:tests -->. The four
core suites:

- **`entry`** (1) — the standalone-leaf check: the root `default.nix` is a nullary function
  whose `{ }` call forwards the flake's published surface, the uniform entry call across the
  roster regardless of whether a given library takes a dependency.

- **`prelude`** (66) — readable literal-expectation sanity checks (`genAttrs`, `unique`,
  `filterAttrs`, `fix`, the `toposort` absence + its `sort` control, empty-list throw, `groupBy` basic +
  empty + collision-order stability, plus the gen-prelude-originals `dedupByKey`
  first-occurrence + null-keep + empty, `indexOf` present/absent/first, `findFirst`
  match/default, and `iterateBounded` count + ignored elements + empty bound + surplus-step
  idling + forced/unforced pair + stack safety at 20000 iterations + a guarded step carrying
  a field `strict` does not name, at 100000). The `iterateBounded` arms that must FAIL — a
  self-applying loop at the same size, and that last loop with its guard deleted — are not
  here: a stack overflow is an uncatchable abort, so no in-language assertion observes it,
  and the red arms are shell commands.

  `unique`'s two-path carries its own group: first-occurrence ORDER (including two traps
  that a construction sorting keys rather than indices fails); STRING CONTEXT (a
  context-carrying string is a legal element and an illegal attribute name, so this arm
  fails as an uncatchable abort rather than a wrong answer, and no other arm sees it);
  NON-STRING ROUTING over ints, lists, attrsets, a mixed list and a 24-element attrset
  list, each asserted element-for-element against the incumbent expression rather than
  merely "does not throw"; and STRICTNESS PARITY over 14 value classes via
  `tryEval ∘ length`, the only instrument that observes how much a construction forces —
  every arm comparing under `==` forces both sides and is structurally blind to it. The
  load-bearing case is `unique [ (throw "BOOM") ]` ⇒ 1, not an abort. `dedupByKey` adds
  null-keep at EQUAL content, order across a mixed keyed/unkeyed input, and stack safety
  at 50,000 elements.

- **`prelude-fidelity`** (87) — the load-bearing guard: for every nixpkgs-vendored
  utility, `prelude.X input == lib.X input` over normal and boundary inputs (empty lists,
  absent prefixes, reversed ranges, cycles). This is what keeps the vendored copies
  byte-behavior-identical to nixpkgs `lib`. (`indexOf` is additionally cross-checked
  against `lib.lists.findFirstIndex`; `dedupByKey` has no nixpkgs oracle and lives only in
  the `prelude` suite. `groupBy` has no arm here either — it is a `builtins` re-export, and
  nixpkgs' own `lib.groupBy` is `builtins.groupBy or (…)`, so a fidelity arm over it would
  compare the primop with itself.)

  Eighteen of those arms are `escapeRegex`'s metacharacter set, which gets per-member
  coverage rather than a table of representative cases: which member is wrong decides which
  needle notices, so a sample cannot see it. Twelve `test-escset-*` arms cover a member
  DROPPED (the needle stops being quoted and becomes a pattern — eight flip the boolean,
  four raise); `test-escapeRegex-printable-ascii` covers a member ADDED, by byte-identity
  against `lib.escapeRegex` over all 95 printable ASCII characters. The remaining five hold
  `]` to being a NON-member from both sides — escaping it emits `\]`, which the regex engine
  rejects, so the needle aborts where nixpkgs answers, and `tryEval` does not catch it.

- **`purity`** (11) — purity as a CHECKED property rather than a structural argument. This
  suite used to be absent, and the reason given was that the lib flake declares no inputs,
  so there is no `nixpkgs.lib` in scope to accidentally depend on. That argument is sound
  and it rests on a premise nothing asserted: an `inputs` attribute added to the root
  `flake.nix` puts `nixpkgs` back in scope, and no test saw it.
  `test-flake-declares-no-inputs` is that premise, written down as the flake's own
  attribute names — this is the load-bearing cell, and the token scan over `lib/**.nix`
  plus the root `default.nix` is the second line behind it.

  Four more cells are what make an empty violation list mean something. The
  detector is run over the same corpus with one synthetic tether appended and must produce
  exactly that violation; `builtins.readDir lib/` is pinned so a file — or a subdirectory
  the flat read would not descend into — arrives as a red rather than as unscanned code;
  the labels are shown to carry this repository's live text rather than a constant
  (`test-scan-reads-are-live`); and the scan is run over the RAW text as well, where it must
  fire, because this library's own header truly states it is nixpkgs-lib-free and names the
  `lib.types`/`mkOption`/`evalModules` tier.

  The remaining three cells guard the comment-strip itself, which is what makes the green
  above a statement about code rather than about text already blinded: the strip's premise
  holds of what was actually read from disk (`test-strip-premise-holds`); the premise
  predicate is shown capable of saying no, over a literal unseverable from the tree
  (`test-strip-premise-scan-is-live`); and multiline string blocks — which a line-local
  premise cannot see across — are declared rather than trusted in silence
  (`test-strip-premise-multiline-strings`). The scanner is this library's own `hasInfix`
  scanning this library, so the detector cell is also what stands between a `hasInfix`
  broken to always answer false and a clean-looking report.

## Performance

Two functions here have costs worth knowing before you reach for them. Both are stated in
two variables, because one variable hides the answer: **N** is the list length and **K** the
distinct-element count, `1 ≤ K ≤ N`.

`unique` is a guarded two-path. A list of **strings** builds a key→first-index table in one
pass and costs `2N + 3K + 3` list elements — linear in both variables. Anything else takes
the original fold, which costs `K(K+1)/2 + K + N + 2`: **quadratic in K, not in N**, because
`acc ++ [ x ]` copies the whole accumulator on each of the K first-sightings. The append is
the cost, not the membership test — which is why swapping in an O(1) attrset lookup while
keeping the append changes nothing.

That makes the trade explicit rather than uniform:

| shape                                        | which path wins       | measured                                                                                                                       |
| -------------------------------------------- | --------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| K ≈ N (all-distinct)                         | string path, by a lot | 8,010,002 → 20,003 elements at N = K = 4,000                                                                                   |
| N ≈ 2K (an endpoint union over an edge list) | string path           | 23.3× fewer at N = 640, 91.9× at N = 2,560, doubling with every doubling                                                       |
| K ≪ N (few distinct values, long list)       | the fold              | string path converges to exactly 2.00× more allocation, and time drifts as `log N / K` — measured +29.5% at N = 400,000, K = 8 |

The string path is chosen whenever it applies because the K ≪ N penalty is bounded at 2.00×
while the K ≈ N saving is unbounded and grows with input size. If you are deduplicating a
long list with very few distinct values and it is hot, that is the one case where this
library is knowingly slower than it was, and the reason is in the table.

The **non-string fold is not a leftover**. There is no total, injective, pure value→string
key in Nix — `builtins.toJSON` is not one, since it aborts on functions and forces deeply —
so a non-string list has no index table to build at all, and the fold is what keeps `unique`
total on ints, lists, attrsets and functions. The guard is per-**list**, not per-element: a
mixed list routes whole to the fold.

`dedupByKey` is linear (`5N + 3`) and frame-flat. It previously used a non-tail `[ x ] ++ go … rest` recursion, which was quadratic **in N** whatever the distinct count and, worse, spent
one evaluator frame per element — so it aborted uncatchably past `max-call-depth` at around
10,000 elements. Every step is now a primop, so there is no descent left to overflow.

## Provenance

gen-prelude has no research lineage — it is plumbing, with one exception: `iterateBounded`
is an encoding decision rather than a copy, and its rationale is stated with it above.
The `builtins` members are direct
re-exports of the Nix `builtins` set. The vendored utilities are copied
behavior-identically from `nixpkgs` `lib`:

| Utility                                                                                                                                              | nixpkgs source                             |
| ---------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------ |
| `genAttrs`, `filterAttrs`, `mapAttrsToList`, `nameValuePair`, `optionalAttrs`, `recursiveUpdate`                                                     | `lib/attrsets.nix`                         |
| `optional`, `last`, `init`, `unique`, `imap0`, `range`, `findFirst`, `reverseList`, `remove`                                                         | `lib/lists.nix`                            |
| `optionalString`, `concatMapStringsSep`, `concatMapStrings`, `hasPrefix`, `hasSuffix`, `removePrefix`, `removeSuffix`, `splitString`, `isStringLike` | `lib/strings.nix`                          |
| `fix`, `max`                                                                                                                                         | `lib/trivial.nix` / `lib/fixed-points.nix` |

The `prelude-fidelity` test suite asserts each utility stays
behavior-identical to its `nixpkgs.lib` original, so the vendoring cannot silently
drift.

Three members are **gen-prelude-original** (no nixpkgs origin), so they are held by the
literal-expectation `prelude` suite rather than `prelude-fidelity`:

| Utility          | origin                                                                                                                                                                      |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `indexOf`        | gen-prelude-original — small list helper (den-hoag hand-roll shape); shares the internal stack-safe `findFirstIndex` scan (`lib/lists.nix:575`) that also backs `findFirst` |
| `iterateBounded` | gen-prelude-original — the stack-safe loop encoding for state a scan cannot carry; nothing was vendored, so there is no fidelity oracle to hold it against                  |
| `dedupByKey`     | vendored from den-hoag `lib/dedup-by-key.nix` (itself the port of v1 scope-walk `dedupByKey`); null-keep semantics have no `nixpkgs.lib` counterpart                        |

## License

MIT — see `LICENSE`.
