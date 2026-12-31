# When the last thing happened that a status file should know of (its timestamp),
# from the end of a transcript (slurped lines): a commit, merge or PR in any folder,
# or an answer of the owner. Empty when there is none.
([.[] | select(.type == "assistant") | .message.content | arrays | .[]
  | select(.type == "tool_use") | {(.id // ""): .name}] | add // {}) as $tools
| [ .[] | select(.timestamp != null)
    | select(
        (.type == "assistant" and any(.message.content | arrays | .[];
          .type == "tool_use" and .name == "Bash" and ((.input.command // "")
            | test("\\bgit( -C \\S+)? (commit|merge)\\b|\\bgh pr (create|merge|ready|close)\\b"))))
        or (.type == "user" and any(.message.content | arrays | .[];
          .type == "tool_result" and (($tools[.tool_use_id // ""] // "") as $t
            | $t == "AskUserQuestion" or ($t == "ReadNotifications"
              and (.content | tostring | test("author=\\\\?\"user\\\\?\""))))))
        or (.type == "user" and (.message.content | type) == "string"
          and (.message.content | startswith("<cross-session-message")
               and test("author=\"user\"")))
      ) | .timestamp ]
| last // empty
