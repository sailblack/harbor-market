#!/usr/bin/env bash
# ask.sh WHO LABEL PROMPT [SESSION]
# Sends one natural-language prompt to the Hermes instance WHO (nous = buyer Lena, gemini = seller Sofia)
# and records output, timing and usage under runs/.
set -u
WHO=$1; LABEL=$2; PROMPT=$3; SESSION=${4:-}
case $WHO in
  nous) H=/workspace/hermes-nous-messaging-demo/home ;;
  gemini) H=/workspace/hermes-gemini-free-demo/home ;;
  *) echo bad who; exit 2 ;;
esac
cd "${HARBOR_E2E_DIR:-/workspace/harbor-messaging-e2e}"
S=$(date +%s.%N)
if [ -n "$SESSION" ]; then
  HERMES_HOME=$H timeout 600 hermes --resume "$SESSION" -z "$PROMPT" --usage-file runs/$LABEL.usage.json > runs/$LABEL.out 2> runs/$LABEL.err
else
  HERMES_HOME=$H timeout 600 hermes -z "$PROMPT" --usage-file runs/$LABEL.usage.json > runs/$LABEL.out 2> runs/$LABEL.err
fi
RC=$?
E=$(date +%s.%N)
python3 - "$LABEL" "$WHO" "$RC" "$S" "$E" <<'PY'
import sys, json, datetime
label, who, rc, s, e = sys.argv[1:]
try: u = json.load(open(f"runs/{label}.usage.json"))
except Exception: u = {}
rec = dict(label=label, who=who, rc=int(rc), secs=round(float(e)-float(s),1), at=datetime.datetime.fromtimestamp(float(s)).isoformat(timespec="seconds"),
  model=u.get("model"), provider=u.get("provider"), api_calls=u.get("api_calls"), session=u.get("session_id"), failed=u.get("failed"), exit=u.get("turn_exit_reason"), cost=u.get("estimated_cost_usd"))
open("runs/index.jsonl","a").write(json.dumps(rec)+"\n")
print(json.dumps(rec))
PY
echo "--- answer:"; cat runs/$LABEL.out; echo; [ -s runs/$LABEL.err ] && { echo "--- stderr:"; tail -5 runs/$LABEL.err; }
