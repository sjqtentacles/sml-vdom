(* vdom.sml -- virtual-DOM diff/apply over the sml-html node type.

   `diff` walks both trees in lockstep, emitting patches in pre-order. `apply`
   is the inverse oracle: folding `diff old new` over `old` reconstructs `new`.

   The two are kept mutually consistent so the round-trip law holds by
   construction:
     - matching tags  -> attribute patches then recursive child patches;
     - differing tags / node kinds, or an attribute list that attribute
       patches cannot express (a repeated name) -> a single `Replace`;
     - extra old children -> `RemoveChild` from the END inward (descending
       index), so earlier indices stay valid as patches are applied;
     - extra new children -> `InsertChild` at ascending indices (append order). *)

structure Vdom :> VDOM =
struct
  open Html

  type vnode = Html.node
  type path = int list

  datatype patch =
      Replace of path * vnode
    | UpdateText of path * string
    | SetAttr of path * (string * string)
    | RemoveAttr of path * string
    | InsertChild of path * int * vnode
    | RemoveChild of path * int

  exception Vdom of string

  (* ---- attribute helpers ---- *)
  fun lookupAttr (_, []) = NONE
    | lookupAttr (k, (k2, v2) :: rest) =
        if k = k2 then SOME v2 else lookupAttr (k, rest)

  fun setAttrList ([], k, v) = [(k, v)]
    | setAttrList ((k2, v2) :: rest, k, v) =
        if k = k2 then (k, v) :: rest else (k2, v2) :: setAttrList (rest, k, v)

  fun removeAttrList (lst, k) = List.filter (fn (k2, _) => k2 <> k) lst

  (* what `apply` makes of an attribute list, given attribute patches *)
  fun applyAttrs (attrs, patches) =
    List.foldl
      (fn (SetAttr (_, (k, v)), acc) => setAttrList (acc, k, v)
        | (RemoveAttr (_, k), acc) => removeAttrList (acc, k)
        | (_, acc) => acc)
      attrs patches

  (* ---- diff ---- *)

  (* The patches turning the attribute list oldA into newA, or NONE when
     SetAttr/RemoveAttr cannot express newA (a repeated name). *)
  fun diffAttrs (path, oldA, newA) =
    let
      val sets =
        List.mapPartial
          (fn (k, v) =>
              case lookupAttr (k, oldA) of
                  SOME ov => if ov = v then NONE else SOME (SetAttr (path, (k, v)))
                | NONE => SOME (SetAttr (path, (k, v))))
          newA
      val removes =
        List.mapPartial
          (fn (k, _) =>
              case lookupAttr (k, newA) of
                  SOME _ => NONE
                | NONE => SOME (RemoveAttr (path, k)))
          oldA
      val minimal = sets @ removes
      (* SetAttr can only append, so a new order needs the attributes from the
         first difference on to be dropped and set again. *)
      fun rebuild (a :: old', b :: new') =
            if a = b then rebuild (old', new') else retail (a :: old', b :: new')
        | rebuild rest = retail rest
      and retail (old', new') =
            List.map (fn (k, _) => RemoveAttr (path, k)) old'
            @ List.map (fn kv => SetAttr (path, kv)) new'
      fun works patches = applyAttrs (oldA, patches) = newA
    in
      if works minimal then SOME minimal
      else
        let val patches = rebuild (oldA, newA)
        in if works patches then SOME patches else NONE end
    end

  fun diffNode (path, old, new) =
    case (old, new) of
        (Text a, Text b) =>
          if a = b then [] else [UpdateText (path, b)]
      | (Raw a, Raw b) =>
          if a = b then [] else [Replace (path, new)]
      | (Element e1, Element e2) =>
          if #tag e1 <> #tag e2 then [Replace (path, new)]
          else
            (case diffAttrs (path, #attrs e1, #attrs e2) of
                 SOME patches =>
                   patches @ diffChildren (path, #children e1, #children e2)
               | NONE => [Replace (path, new)])
      | _ => [Replace (path, new)]

  and diffChildren (path, oldC, newC) =
    let
      val m = List.length oldC
      val n = List.length newC
      val common = Int.min (m, n)
      fun recur i =
        if i >= common then []
        else diffNode (path @ [i], List.nth (oldC, i), List.nth (newC, i))
             @ recur (i + 1)
      val recPatches = recur 0
      val removes =
        if m > n
        then List.tabulate (m - n, fn k => RemoveChild (path, m - 1 - k))
        else []
      val inserts =
        if n > m
        then List.tabulate (n - m, fn k => InsertChild (path, m + k, List.nth (newC, m + k)))
        else []
    in recPatches @ removes @ inserts end

  fun diff old new = diffNode ([], old, new)

  (* ---- apply ---- *)
  fun insertAt (lst, i, x) =
    if i < 0 orelse i > List.length lst then raise Vdom "InsertChild index out of range"
    else List.take (lst, i) @ (x :: List.drop (lst, i))

  fun removeAt (lst, i) =
    if i < 0 orelse i >= List.length lst then raise Vdom "RemoveChild index out of range"
    else List.take (lst, i) @ List.drop (lst, i + 1)

  (* Apply `f` to the node at `path`, rebuilding the spine above it. *)
  fun atPath (node, [], f) = f node
    | atPath (Element { tag, attrs, children }, i :: rest, f) =
        let
          fun go (_, []) = raise Vdom "path child index out of range"
            | go (j, c :: cs) =
                if j = i then atPath (c, rest, f) :: cs else c :: go (j + 1, cs)
        in Element { tag = tag, attrs = attrs, children = go (0, children) } end
    | atPath (_, _ :: _, _) = raise Vdom "path descends into a non-element node"

  fun asElement what (Element e) g = g e
    | asElement what _ _ = raise Vdom (what ^ " on a non-element node")

  fun applyPatch (root, patch) =
    case patch of
        Replace (p, n) => atPath (root, p, fn _ => n)
      | UpdateText (p, s) =>
          atPath (root, p, fn Text _ => Text s
                            | _ => raise Vdom "UpdateText on a non-text node")
      | SetAttr (p, (k, v)) =>
          atPath (root, p, fn node =>
            asElement "SetAttr" node (fn e =>
              Element { tag = #tag e
                      , attrs = setAttrList (#attrs e, k, v)
                      , children = #children e }))
      | RemoveAttr (p, k) =>
          atPath (root, p, fn node =>
            asElement "RemoveAttr" node (fn e =>
              Element { tag = #tag e
                      , attrs = removeAttrList (#attrs e, k)
                      , children = #children e }))
      | InsertChild (p, i, n) =>
          atPath (root, p, fn node =>
            asElement "InsertChild" node (fn e =>
              Element { tag = #tag e
                      , attrs = #attrs e
                      , children = insertAt (#children e, i, n) }))
      | RemoveChild (p, i) =>
          atPath (root, p, fn node =>
            asElement "RemoveChild" node (fn e =>
              Element { tag = #tag e
                      , attrs = #attrs e
                      , children = removeAt (#children e, i) }))

  fun apply node patches = List.foldl (fn (p, acc) => applyPatch (acc, p)) node patches

  (* ---- HTML serialization (re-exported) ---- *)
  val render = Html.render
  val renderList = Html.renderList
  val document = Html.document
end
