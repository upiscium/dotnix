# Whose words a transcript line holds. Shared by handoff-digest.jq (the summary's
# material) and handoff-record.sh (last_user_prompt), so the two never disagree.
def text: if type == "string" then .
          elif type == "array" then map(select(.type == "text") | .text) | join("\n")
          else "" end;

# A message passed on from another session holds the owner's own words in
# <cited … author="user" …> at the start of a line, and often the question they
# answer in a cited tag of the sending session. The rest is that session's note.
# A cited tag that does not start a line (indented) is not one. Bodies run over
# several lines ("p": "." also matches a newline); ".*?" keeps two tags in a row apart.
def cited:
  [scan("(?:^|\\n)<cited ([^>\\n]*)>\\n(.*?)\\n</cited>"; "p")
   | {owner: (.[0] | test("author=\"user\"")),
      body: (.[1] | gsub("(?<s>^|\n)    "; "\(.s)"))}];  # the 4-space indent the relay adds
def owner_cited: test("(^|\\n)<cited [^>\\n]*author=\"user\"");

# Typed text that is not the owner's: notifications, reminders, relayed messages
# (read through cited), the summary written before a compaction.
def typed_by_owner:
  (startswith("<") or startswith("This session is being continued from a previous conversation")) | not;

# tool_use id -> tool name, over the slurped lines.
def tool_names:
  [.[] | select(.type == "assistant") | .message.content | arrays | .[]
   | select(.type == "tool_use") | {(.id // ""): .name}] | add // {};

# The items of one user line, oldest first:
#   {kind: "typed", text}           the owner typed it
#   {kind: "relayed", parts}        passed on from another session (parts: cited)
#   {kind: "answer", text}          the owner's answer to AskUserQuestion
#   {kind: "summary", text}         the summary before a compaction (Claude's)
#   {kind: "result", text}          any other tool result
def user_items($tools):
  if .type != "user" then empty
  elif (.message.content | type) == "array" and any(.message.content[]; .type == "tool_result") then
    .message.content[] | select(.type == "tool_result")
    | ($tools[.tool_use_id // ""] // "") as $tool
    | (.content | if type == "array" then text else (. // "" | tostring) end) as $r
    | select($r | length > 0)
    | if $tool == "AskUserQuestion" or ($r | test("^(The user answered|User has answered)")) then
        {kind: "answer", text: $r}
      elif $tool == "ReadNotifications" and ($r | owner_cited) then
        {kind: "relayed", parts: ($r | cited)}
      else {kind: "result", text: $r} end
  elif .isMeta | not then
    (.message.content | text) as $t | select($t | length > 0)
    | if ($t | startswith("<cross-session-message")) then
        ($t | cited) as $c | select(any($c[]; .owner)) | {kind: "relayed", parts: $c}
      elif ($t | typed_by_owner) then {kind: "typed", text: $t}
      elif ($t | startswith("<")) then empty
      else {kind: "summary", text: $t} end
  else empty end;

# The owner's own request in one item, or empty.
def owner_request:
  if .kind == "typed" then .text
  elif .kind == "relayed" then [.parts[] | select(.owner) | .body] | join("\n")
  else empty end
  | select(length > 0);
