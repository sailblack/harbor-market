#!/usr/bin/env bash
# Isolated local Harbor test instance for the messaging e2e (seeded demo data, Stripe test mode, local mail sink).
E2E_DIR=${HARBOR_E2E_DIR:-/workspace/harbor-messaging-e2e}
cd "$E2E_DIR/harbor/services/harbor"
export HOST=127.0.0.1 PORT=3032 HARBOR_DEMO_ENABLED=true HARBOR_STRIPE_MODE=test
export HARBOR_PUBLIC_BASE_URL=http://127.0.0.1:3032
export HARBOR_DATA_PATH=$E2E_DIR/data/harbor-store.json
export HARBOR_OBJECT_STORAGE_PATH=$E2E_DIR/data/object-storage
export HARBOR_OAUTH_SIGNING_KEY="$(cat "$E2E_DIR/oauth-signing.jwk")"
export HARBOR_SMTP_URL=smtp://127.0.0.1:2526 HARBOR_MAIL_FROM=harbor-e2e@example.test
unset DATABASE_URL
exec nice -n 10 node dist/http.js
