(* demo.sml - diff two versions of a small page, print the minimal patch list,
   and prove `apply old patches` reconstructs the new tree. Writes the report to
   assets/patch.txt (byte-identical on MLton and Poly/ML). *)

open Html
open Vdom

(* version 1: a todo list with one open item *)
val v1 =
  el "ul" [("class", "todo")]
    [ el "li" [("class", "done")] [text "Write sml-css"]
    , el "li" [] [text "Write sml-vdom"] ]

(* version 2: first item text tweaked, second marked done, a third appended *)
val v2 =
  el "ul" [("class", "todo")]
    [ el "li" [("class", "done")] [text "Ship sml-css"]
    , el "li" [("class", "done")] [text "Write sml-vdom"]
    , el "li" [] [text "Write sml-tea"] ]

val patches = diff v1 v2
val rebuilt = apply v1 patches
val ok = (render rebuilt = render v2)

fun pathS p = "[" ^ String.concatWith "," (List.map Int.toString p) ^ "]"
fun patchS (Replace (p, n)) = "Replace " ^ pathS p ^ " " ^ render n
  | patchS (UpdateText (p, s)) = "UpdateText " ^ pathS p ^ " \"" ^ s ^ "\""
  | patchS (SetAttr (p, (k, v))) = "SetAttr " ^ pathS p ^ " " ^ k ^ "=\"" ^ v ^ "\""
  | patchS (RemoveAttr (p, k)) = "RemoveAttr " ^ pathS p ^ " " ^ k
  | patchS (InsertChild (p, i, n)) =
      "InsertChild " ^ pathS p ^ " @" ^ Int.toString i ^ " " ^ render n
  | patchS (RemoveChild (p, i)) = "RemoveChild " ^ pathS p ^ " @" ^ Int.toString i

val report =
  String.concatWith "\n"
    ([ "sml-vdom demo - diff/patch a todo list"
     , ""
     , "before: " ^ render v1
     , "after:  " ^ render v2
     , ""
     , "patches (" ^ Int.toString (List.length patches) ^ "):" ]
     @ List.map (fn p => "  " ^ patchS p) patches
     @ [ ""
       , "apply v1 patches = v2 : " ^ Bool.toString ok ])
  ^ "\n"

val () =
  let val os = TextIO.openOut "assets/patch.txt"
  in TextIO.output (os, report); TextIO.closeOut os end

val () = print report
