(* Tests for sml-vdom: diff produces the expected minimal patch lists, and the
   round-trip law `apply old (diff old new) = new` holds across a battery of
   tree pairs. Patch lists are compared via a deterministic string rendering. *)

structure Tests =
struct
  open Harness
  open Html
  open Vdom

  (* ---- deterministic stringification for assertions ---- *)
  fun pathS p = "[" ^ String.concatWith "," (List.map Int.toString p) ^ "]"

  fun patchS (Replace (p, n)) = "Replace(" ^ pathS p ^ "," ^ render n ^ ")"
    | patchS (UpdateText (p, s)) = "UpdateText(" ^ pathS p ^ ",\"" ^ s ^ "\")"
    | patchS (SetAttr (p, (k, v))) = "SetAttr(" ^ pathS p ^ "," ^ k ^ "=" ^ v ^ ")"
    | patchS (RemoveAttr (p, k)) = "RemoveAttr(" ^ pathS p ^ "," ^ k ^ ")"
    | patchS (InsertChild (p, i, n)) =
        "InsertChild(" ^ pathS p ^ "," ^ Int.toString i ^ "," ^ render n ^ ")"
    | patchS (RemoveChild (p, i)) =
        "RemoveChild(" ^ pathS p ^ "," ^ Int.toString i ^ ")"

  fun patchesS ps = "[" ^ String.concatWith "; " (List.map patchS ps) ^ "]"

  fun checkDiff name (expected, old, new) =
    checkString name (expected, patchesS (diff old new))

  (* round-trip law, checked via rendered HTML (robust to attr-order quirks) *)
  fun checkRT name (old, new) =
    checkString name (render new, render (apply old (diff old new)))

  fun runAll () =
    let
      (* ---- diff: leaf / attribute / child cases ---- *)
      val () = section "diff"

      val divHi = el "div" [] [text "hi"]
      val () = checkDiff "identical -> []" ("[]", divHi, divHi)

      val () = checkDiff "changed text"
                 ("[UpdateText([0],\"bye\")]",
                  el "div" [] [text "hi"], el "div" [] [text "bye"])

      val () = checkDiff "added attribute"
                 ("[SetAttr([],class=box)]",
                  el "div" [] [], el "div" [("class", "box")] [])

      val () = checkDiff "removed attribute"
                 ("[RemoveAttr([],id)]",
                  el "div" [("id", "x")] [], el "div" [] [])

      val () = checkDiff "changed attribute value"
                 ("[SetAttr([],class=b)]",
                  el "div" [("class", "a")] [], el "div" [("class", "b")] [])

      val () = checkDiff "appended child"
                 ("[InsertChild([],1,<li>b</li>)]",
                  el "ul" [] [el "li" [] [text "a"]],
                  el "ul" [] [el "li" [] [text "a"], el "li" [] [text "b"]])

      val () = checkDiff "removed child"
                 ("[RemoveChild([],1)]",
                  el "ul" [] [el "li" [] [text "a"], el "li" [] [text "b"]],
                  el "ul" [] [el "li" [] [text "a"]])

      val () = checkDiff "tag change -> Replace"
                 ("[Replace([],<span>x</span>)]",
                  el "div" [] [text "x"], el "span" [] [text "x"])

      val () = checkDiff "text->element -> Replace"
                 ("[Replace([],<b>!</b>)]",
                  text "hi", el "b" [] [text "!"])

      (* nested path: pre-order address into a grandchild text node *)
      val () = checkDiff "nested text change (pre-order path)"
                 ("[UpdateText([0,0],\"yo\")]",
                  el "div" [] [el "p" [] [text "hi"]],
                  el "div" [] [el "p" [] [text "yo"]])

      (* ---- the round-trip law: apply old (diff old new) = new ---- *)
      val () = section "round-trip law"
      val () = checkRT "rt identical" (divHi, divHi)
      val () = checkRT "rt text change"
                 (el "div" [] [text "hi"], el "div" [] [text "bye"])
      val () = checkRT "rt add attr"
                 (el "div" [] [], el "div" [("class", "box")] [])
      val () = checkRT "rt remove attr"
                 (el "div" [("id", "x")] [], el "div" [] [])
      val () = checkRT "rt append child"
                 (el "ul" [] [el "li" [] [text "a"]],
                  el "ul" [] [el "li" [] [text "a"], el "li" [] [text "b"]])
      val () = checkRT "rt remove child"
                 (el "ul" [] [el "li" [] [text "a"], el "li" [] [text "b"]],
                  el "ul" [] [el "li" [] [text "a"]])
      val () = checkRT "rt tag change"
                 (el "div" [] [text "x"], el "span" [] [text "x"])
      val () = checkRT "rt middle insert"
                 (el "ul" [] [el "li" [] [text "a"], el "li" [] [text "c"]],
                  el "ul" [] [el "li" [] [text "a"], el "li" [] [text "b"],
                              el "li" [] [text "c"]])
      val () = checkRT "rt attr churn (add/update/remove)"
                 (el "div" [("a", "1"), ("b", "2")] [text "x"],
                  el "div" [("b", "3"), ("c", "4")] [text "x"])
      val () = checkRT "rt deep restructure"
                 (el "section" [("id", "s")]
                    [el "h1" [] [text "Title"],
                     el "ul" [] [el "li" [] [text "one"]]],
                  el "section" [("id", "s"), ("class", "active")]
                    [el "h2" [] [text "Title!"],
                     el "ul" [] [el "li" [] [text "one"], el "li" [] [text "two"]]])

      (* ---- attribute order and repeated names ---- *)
      val () = section "attribute order"
      fun p attrs = el "p" attrs [text "x"]
      val () = checkDiff "new attribute placed first"
                 ("[RemoveAttr([],id); SetAttr([],class=on); SetAttr([],id=x)]",
                  p [("id", "x")], p [("class", "on"), ("id", "x")])
      val () = checkDiff "reorder keeps the common prefix"
                 ("[RemoveAttr([],b); RemoveAttr([],c); SetAttr([],c=3); SetAttr([],b=2)]",
                  p [("a", "1"), ("b", "2"), ("c", "3")],
                  p [("a", "1"), ("c", "3"), ("b", "2")])
      val () = checkDiff "repeated name -> Replace"
                 ("[Replace([],<p class=\"a\" class=\"b\">x</p>)]",
                  p [("class", "a")], p [("class", "a"), ("class", "b")])
      val () = checkDiff "unchanged repeated name -> []"
                 ("[]", p [("k", "1"), ("k", "2")], p [("k", "1"), ("k", "2")])
      (* every pair of attribute lists up to length 3 over two names and values *)
      val atoms = [("a", "1"), ("a", "2"), ("b", "1"), ("b", "2")]
      fun extend ls = List.concat (List.map (fn l => List.map (fn a => a :: l) atoms) ls)
      val one = extend [[]] val two = extend one
      val lists = [] :: one @ two @ extend two
      val () = check "round trip for all small attribute lists"
                 (List.all (fn a => List.all (fn b =>
                     apply (p a) (diff (p a) (p b)) = p b) lists) lists)

      (* ---- apply guards ---- *)
      val () = section "apply guards"
      fun updateText node =
        render (apply node [UpdateText ([], "new")]) handle Vdom _ => "Vdom"
      val () = checkString "UpdateText on Text" ("new", updateText (text "old"))
      val () = checkString "UpdateText on Element raises"
                 ("Vdom", updateText (el "div" [] [el "p" [] []]))
      val () = checkString "UpdateText on Raw raises" ("Vdom", updateText (raw "<b>"))
      val () = checkRaises "SetAttr on Text raises"
                 (fn () => apply (text "x") [SetAttr ([], ("k", "v"))])
      val () = checkRaises "RemoveChild out of range raises"
                 (fn () => apply (el "div" [] []) [RemoveChild ([], 5)])

      (* ---- HTML serialization re-export ---- *)
      val () = section "render"
      val () = checkString "render element"
                 ("<a href=\"/x\">go</a>",
                  render (el "a" [("href", "/x")] [text "go"]))
      val () = checkString "document prepends doctype"
                 ("<!DOCTYPE html>\n<html></html>", document (el "html" [] []))
    in
      ()
    end

  fun run () = (reset (); runAll (); Harness.run ())
end
