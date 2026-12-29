# sml-vdom

[![CI](https://github.com/sjqtentacles/sml-vdom/actions/workflows/ci.yml/badge.svg)](https://github.com/sjqtentacles/sml-vdom/actions/workflows/ci.yml)

A **virtual DOM** for Standard ML: a `diff` that turns two HTML trees into a
**minimal patch list**, plus a reference `apply` that replays patches onto a
tree. Built directly on the verified
[`sml-html`](https://github.com/sjqtentacles/sml-html) node type, and the
update engine behind [`sml-tea`](https://github.com/sjqtentacles/sml-tea).

The whole library is anchored by one law — the **round-trip**:

```
apply old (diff old new) = new
```

A real browser client would mirror `apply` against the live DOM; here `apply` is
the pure oracle that proves `diff` correct. Patches are emitted in a fixed
**pre-order** traversal, so the patch list is **byte-identical** on **MLton** and
**Poly/ML**.

No FFI, no clock — same trees in, same patches out.

## API

```sml
structure Vdom : sig
  type vnode = Html.node                         (* reuse the verified AST *)
  type path  = int list                          (* child indices from root *)

  datatype patch =
      Replace of path * vnode
    | UpdateText of path * string
    | SetAttr of path * (string * string)
    | RemoveAttr of path * string
    | InsertChild of path * int * vnode
    | RemoveChild of path * int

  exception Vdom of string

  val diff  : vnode -> vnode -> patch list        (* minimal, pre-order *)
  val apply : vnode -> patch list -> vnode        (* the round-trip oracle *)

  val render     : vnode -> string                (* HTML serialization *)
  val renderList : vnode list -> string
  val document   : vnode -> string
end
```

### Addressing

A `path` is the list of child indices from the root: the root is `[]`, its
i-th child is `[i]`, and child `j` of that is `[i, j]`. `SetAttr`/`RemoveAttr`/
`InsertChild`/`RemoveChild` all address the *element* at their `path`.

### Determinism & scope

- **Pre-order patches.** A node's own attribute patches come first, then its
  children left-to-right — a single, documented order, identical on both
  compilers.
- **Attribute order.** Attributes are an ordered list. A stable `view` function
  keeps surviving attributes in order and appends new ones, which gives minimal
  attribute patches. After any other reordering the attributes from the first
  difference on are removed and set again, and an element that repeats an
  attribute name may be replaced whole; the round-trip law holds in every case.
- **v1 scope (as planned).** Index-path diffing — no keyed-list reconciliation.
  A middle insert may produce a correct-but-non-minimal patch list; the
  round-trip law still holds.

### Example

```sml
open Html
open Vdom

val v1 = el "ul" [] [el "li" [] [text "a"]]
val v2 = el "ul" [] [el "li" [] [text "a"], el "li" [] [text "b"]]

val patches = diff v1 v2          (* [InsertChild ([], 1, <li>b</li>)] *)
val true = (render (apply v1 patches) = render v2)   (* the round-trip law *)
```

Running [`examples/demo.sml`](examples/demo.sml) with `make example` writes
[`assets/patch.txt`](assets/patch.txt) (byte-identical on both compilers):

```
sml-vdom demo - diff/patch a todo list

before: <ul class="todo"><li class="done">Write sml-css</li><li>Write sml-vdom</li></ul>
after:  <ul class="todo"><li class="done">Ship sml-css</li><li class="done">Write sml-vdom</li><li>Write sml-tea</li></ul>

patches (3):
  UpdateText [0,0] "Ship sml-css"
  SetAttr [1] class="done"
  InsertChild [] @2 <li>Write sml-tea</li>

apply v1 patches = v2 : true
```

## Build & test

Requires [MLton](http://mlton.org/) and/or [Poly/ML](https://polyml.org/).

```sh
make test        # build + run the suite under MLton
make test-poly   # run the suite under Poly/ML
make all-tests   # both
make example     # build + run the demo (writes assets/patch.txt)
make clean
```

## Installing with smlpkg

```sh
smlpkg add github.com/sjqtentacles/sml-vdom
smlpkg sync
```

Reference `src/vdom.mlb` from your own `.mlb` (MLton / MLKit), or feed
`test/sources.mlb` to `tools/polybuild` (Poly/ML).

## Layout

```
sml.pkg                                       smlpkg manifest
Makefile                                      MLton + Poly/ML targets
.github/workflows/ci.yml                      CI: MLton + Poly/ML (Variant A)
src/
  vdom.sig       VDOM signature
  vdom.sml       diff/apply + HTML re-exports
  vdom.mlb       library basis (vendors sml-html)
lib/github.com/sjqtentacles/                  vendored deps (byte-identical)
  sml-html/      HTML AST + safe rendering
  sml-buffer/    string buffer (transitive)
examples/
  demo.sml       diff a todo list -> assets/patch.txt
test/
  harness.sml    shared assertion harness
  test.sml       diff vectors + round-trip battery (32 checks)
  entry.sml / main.sml
tools/polybuild  Poly/ML build wrapper
```

## Tests

32 deterministic checks: the diff vectors (identical trees, text change, attr
add/remove/change, child append/remove, tag change, text↔element replace, nested
pre-order paths) and the round-trip law `apply old (diff old new) = new` across a
battery (including middle inserts, attribute churn, and a deep restructure), plus
`apply` guards and HTML serialization. Run `make all-tests` to verify identical
output under both compilers.

## License

MIT. See [LICENSE](LICENSE).
