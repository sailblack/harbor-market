#!/usr/bin/env python3
# trace.py WHO SESSION : print tool calls and tool results of a Hermes session.
import sys, sqlite3, json
who, sid = sys.argv[1:3]
h = "/workspace/hermes-nous-messaging-demo/home" if who == "nous" else "/workspace/hermes-gemini-free-demo/home"
c = sqlite3.connect(f"file:{h}/state.db?mode=ro", uri=True)
n = 0
for role, content, calls, tname in c.execute("select role, content, tool_calls, tool_name from messages where session_id=? order by id", (sid,)):
    if calls:
        try:
            for tc in json.loads(calls):
                f = tc.get("function", tc)
                print(f"  CALL {f.get('name')} {str(f.get('arguments'))[:300]}"); n += 1
        except Exception as e:
            print("  CALL? ", str(calls)[:200])
    if role == "tool":
        print(f"    -> {tname or ''}: {str(content)[:220].replace(chr(10), ' ')}")
print(f"  ({n} tool calls)")
