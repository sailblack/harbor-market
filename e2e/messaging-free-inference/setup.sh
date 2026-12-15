#!/usr/bin/env bash
# Sets up the isolated Harbor messaging e2e with two Hermes instances on free inference:
#   Gemini free (seller Sofia Marquez, demo account) on port 9123
#   Nous free   (buyer Lena Hoffmann, demo account)  on port 9124
# Both talk to an isolated local Harbor on 127.0.0.1:3032 with seeded demo data.
# Never touches production Hermes (~/.hermes-gemini, 9121) or the 9122 demo home.
# Usage: GEMINI_SOURCE_HOME=/workspace/hermes-genui-demo/home ./setup.sh
set -euo pipefail
E2E_DIR=${HARBOR_E2E_DIR:-/workspace/harbor-messaging-e2e}
SRC_HOME=${GEMINI_SOURCE_HOME:-/workspace/hermes-genui-demo/home}
HERE=$(cd "$(dirname "$0")" && pwd)
GEM_HOME=${GEMINI_DEMO_HOME:-/workspace/hermes-gemini-free-demo/home}
NOUS_HOME=${NOUS_DEMO_HOME:-/workspace/hermes-nous-messaging-demo/home}
export HARBOR_E2E_DIR=$E2E_DIR

mkdir -p "$E2E_DIR"/{data,keys,mails,runs} && chmod 700 "$E2E_DIR/keys"
if [ ! -d "$E2E_DIR/harbor/.git" ]; then git clone -q https://github.com/sailblack/harbor.git "$E2E_DIR/harbor"; fi
(cd "$E2E_DIR/harbor" && npm ci --silent && npm run build >/dev/null)

if [ ! -f "$E2E_DIR/oauth-signing.jwk" ]; then
  (cd "$E2E_DIR" && node --input-type=module -e '
    import fs from "node:fs"; import { createRequire } from "node:module";
    const { generateKeyPair, exportJWK } = await import(createRequire(process.cwd() + "/harbor/package.json").resolve("jose"));
    const { privateKey } = await generateKeyPair("EdDSA", { crv: "Ed25519", extractable: true });
    const j = await exportJWK(privateKey); j.alg = "EdDSA"; j.kid = "harbor-e2e";
    fs.writeFileSync("oauth-signing.jwk", JSON.stringify(j), { mode: 0o600 });')
fi

if [ ! -f "$E2E_DIR/data/demo-manifest.json" ]; then
  (cd "$E2E_DIR/harbor/services/harbor" && HARBOR_DATA_PATH="$E2E_DIR/data/harbor-store.json" \
    HARBOR_OBJECT_STORAGE_PATH="$E2E_DIR/data/object-storage" HARBOR_PUBLIC_BASE_URL=http://127.0.0.1:3032 \
    node scripts/seed-demo.mjs >/dev/null)
  # Give the two demo accounts test-only example.test emails so they can sign in to the web inbox by magic link.
  python3 - "$E2E_DIR/data/harbor-store.json" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
for u in d["users"]:
    if u.get("displayName") == "Lena Hoffmann": u["email"] = "harbor-e2e-buyer-lena@example.test"
    if u.get("displayName") == "Sofia Marquez": u["email"] = "harbor-e2e-seller-sofia@example.test"
json.dump(d, open(p, "w"), indent=1)
PY
fi

cp "$HERE/smtp-sink.mjs" "$HERE/run-harbor.sh" "$HERE/mint.mjs" "$E2E_DIR/"
ss -ltn | grep -q '127.0.0.1:2526 ' || (cd "$E2E_DIR" && nohup node smtp-sink.mjs > smtp-sink.log 2>&1 &)
ss -ltn | grep -q '127.0.0.1:3032 ' || (cd "$E2E_DIR" && nohup ./run-harbor.sh > harbor.log 2>&1 &)
for i in $(seq 1 30); do curl -sf -o /dev/null http://127.0.0.1:3032/health && break; sleep 1; done
(cd "$E2E_DIR" && node mint.mjs)

for spec in "$GEM_HOME" "$NOUS_HOME"; do
  mkdir -p "$spec/plugins" && chmod 700 "$spec"
  for f in config.yaml .env auth.json SOUL.md; do [ -f "$spec/$f" ] || cp -p "$SRC_HOME/$f" "$spec/$f"; done
  for p in google hermes-mobile-app-connector qqbot weixin harbor-market; do
    [ -e "$SRC_HOME/plugins/$p" ] && [ ! -e "$spec/plugins/$p" ] && cp -rp "$SRC_HOME/plugins/$p" "$spec/plugins/"
  done
done
python3 "$HERE/configure-home.py" "$GEM_HOME" 9123 gemini-free gemini-flash-lite-latest "$E2E_DIR/keys/seller.jwt"
python3 "$HERE/configure-home.py" "$NOUS_HOME" 9124 nous upstage/solar-mini-4-5:free "$E2E_DIR/keys/buyer.jwt"

ss -ltn | grep -q '127.0.0.1:9123 ' || (cd "$(dirname "$GEM_HOME")" && HERMES_HOME=$GEM_HOME nohup hermes gateway run > gateway-run.out 2>&1 &)
ss -ltn | grep -q '127.0.0.1:9124 ' || (cd "$(dirname "$NOUS_HOME")" && HERMES_HOME=$NOUS_HOME nohup hermes gateway run > gateway-run.out 2>&1 &)
for i in $(seq 1 60); do curl -sf -o /dev/null http://127.0.0.1:9123/ && curl -sf -o /dev/null http://127.0.0.1:9124/ && break; sleep 1; done
echo "gemini free (seller): http://127.0.0.1:9123 -> $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:9123/)"
echo "nous free (buyer):    http://127.0.0.1:9124 -> $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:9124/)"
echo "local harbor:         http://127.0.0.1:3032 -> $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3032/health)"
