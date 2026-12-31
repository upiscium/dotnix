# The end of a transcript (slurped lines) as text for the summary, oldest first.
# What the owner decided is kept whole: typed, chosen in a question, or passed on
# from another session. Everything else a tool returned is cut to one short line.
# Whose words are whose: handoff-owner.jq.
include "handoff-owner" {search: "./"};
def short(n): if length > n then .[0:n] + "…" else . end;

tool_names as $tools
| .[]
| if .type == "user" then
    user_items($tools)
    | if .kind == "typed" then "### 本人\n" + (.text | short(1500))
      elif .kind == "answer" then "### 本人の回答\n" + (.text | short(3000))
      elif .kind == "relayed" then
        .parts[]
        | if .owner then "### 本人（別のセッションから中継。本人の言葉そのまま）\n" + (.body | short(2000))
          else "### 中継したセッションの文（本人の言葉ではない。何への返事かを知るため）\n"
               + (.body | short(2000)) end
      elif .kind == "summary" then
        "### 圧縮の前のまとめ（Claude が書いた。本人の言葉ではない）\n" + (.text | short(6000))
      else "  → " + (.text | gsub("\\s+"; " ") | short(240)) end
  elif .type == "assistant" then
    (.message.content
     | if type == "array" then
         (map(select(.type == "text") | .text) | join("\n") | select(length > 0)
          | "### Claude\n" + short(2000)),
         (.[] | select(.type == "tool_use")
          | "- tool " + .name + " " + ((.input.description // .input.command // .input.file_path // .input.pattern // "") | tostring | short(160)))
       else empty end)
  else empty end
