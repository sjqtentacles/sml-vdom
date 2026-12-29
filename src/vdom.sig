(* vdom.sig

   A virtual DOM over the verified `sml-html` node type, plus a `diff` that
   produces a minimal patch list and a reference `apply` that replays patches
   onto a tree. The central law is the round-trip:

       apply old (diff old new) = new

   for every pair of trees in the covered subset. A browser client runtime
   would mirror `apply` against a real DOM; here `apply` is the pure oracle that
   proves `diff` correct, and `render` serializes any tree back to HTML.

   Determinism: patches are emitted in a fixed PRE-ORDER traversal (a node's own
   attribute patches first, then its children left-to-right), so the patch list
   is byte-identical on MLton and Poly/ML.

   Addressing: a `path` is the list of child indices from the root. The root is
   `[]`; the i-th child of the root is `[i]`; child j of that is `[i, j]`.

   Scope (v1, as planned): index-path diffing - NO keyed-list reconciliation.
   Attributes are an ordered list. A stable `view` function keeps surviving
   attributes in order and appends new ones, which gives minimal attribute
   patches. After any other reordering the attributes from the first difference
   on are removed and set again, and an element that repeats an attribute name
   may be replaced whole; the round-trip law holds in every case. *)

signature VDOM =
sig
  (* Reuse the verified HTML AST as the virtual-DOM node type. *)
  type vnode = Html.node

  (* A node address: child indices from the root (root = []). *)
  type path = int list

  datatype patch =
      Replace of path * vnode                  (* swap the whole subtree at path *)
    | UpdateText of path * string              (* change a Text node's content *)
    | SetAttr of path * (string * string)      (* add or update an attribute *)
    | RemoveAttr of path * string              (* drop an attribute by name *)
    | InsertChild of path * int * vnode        (* insert child at index under path *)
    | RemoveChild of path * int                (* remove child at index under path *)

  (* Raised when a patch addresses a non-existent / wrong-kind node. *)
  exception Vdom of string

  (* The minimal patch list turning `old` into `new` (pre-order). *)
  val diff : vnode -> vnode -> patch list

  (* Replay patches onto a tree (the pure reference applier). *)
  val apply : vnode -> patch list -> vnode

  (* HTML serialization (re-exported from sml-html for convenience). *)
  val render     : vnode -> string
  val renderList : vnode list -> string
  val document   : vnode -> string
end
