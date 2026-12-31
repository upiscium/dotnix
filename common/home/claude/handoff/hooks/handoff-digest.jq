# The end of a transcript (slurped lines) as text for the summary, oldest first.
# What the owner decided is kept whole: typed, chosen in a question, or passed on
# from another session. Everything else a tool returned is cut to one short line.
def text: if type == "string" then .
          elif type == "array" then map(select(.type == "text") | .text) | join("\n")
          else "" end;
def short(n): if length > n then .[0:n] + "…" else . end;

# A message passed on from another session holds the owner's own words in
# <cited … author="user" …> at the start of a line, and often the question they
# answer in a cited tag of the sending session. The rest is that session's note.
def passed_on:
  [scan("(?:^|\\n)<cited ([^>\\n]*)>\\n(.*?)\\n</cited>"; "s")] as $c
  | if any($c[]; .[0] | test("author=\"user\"")) then
      ($c[] | if (.[0] | test("author=\"user\""))
              then "### 本人（別のセッションから中継。本人の言葉そのまま）\n" + (.[1] | short(2000))
              else "### 中継したセッションの文（本人の言葉ではない。何への返事かを知るため）\n"
                   + (.[1] | short(2000)) end)
    else empty end;

([.[] | select(.type == "assistant") | .message.content | arrays | .[]
  | select(.type == "tool_use") | {(.id // ""): .name}] | add // {}) as $tools
| .[]
| if .type == "user" and (.message.content | type) == "array"
     and any(.message.content[]; .type == "tool_result") then
    .message.content[] | select(.type == "tool_result")
    | ($tools[.tool_use_id // ""] // "") as $tool
    | (.content | if type == "array" then text else (. // "" | tostring) end) as $r
    | select($r | length > 0)
    | if $tool == "AskUserQuestion" or ($r | test("^(The user answered|User has answered)")) then
        "### 本人の回答\n" + ($r | short(3000))
      elif $tool == "ReadNotifications" and ($r | test("(^|\\n)<cited [^>\\n]*author=\"user\"")) then
        ($r | passed_on)
      else "  → " + ($r | gsub("\\s+"; " ") | short(240)) end
  elif .type == "user" and (.isMeta | not) then
    (.message.content | text) as $t | select($t | length > 0)
    | if ($t | startswith("<cross-session-message")) then ($t | passed_on)
      elif ($t | startswith("<")) then empty
      elif ($t | startswith("This session is being continued from a previous conversation")) then
        "### 圧縮の前のまとめ（Claude が書いた。本人の言葉ではない）\n" + ($t | short(6000))
      else "### 本人\n" + ($t | short(1500)) end
  elif .type == "assistant" then
    (.message.content
     | if type == "array" then
         (map(select(.type == "text") | .text) | join("\n") | select(length > 0)
          | "### Claude\n" + short(2000)),
         (.[] | select(.type == "tool_use")
          | "- tool " + .name + " " + ((.input.description // .input.command // .input.file_path // .input.pattern // "") | tostring | short(160)))
       else empty end)
  else empty end
