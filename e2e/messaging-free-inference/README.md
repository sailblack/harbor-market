# Harbor messaging e2e with Hermes on free inference

End-to-end test of Harbor messaging (MCP tools `harbor_send_message`, `harbor_reply_message`,
`harbor_get_thread`, `harbor_list_my_threads`, `harbor_message_updates`, plus the logged-in web
inbox `/messages`) driven by two Hermes agents on free inference:

| Instance | Home | Port | Model | Harbor identity |
|---|---|---|---|---|
| Gemini free | `/workspace/hermes-gemini-free-demo/home` | 9123 | `gemini-flash-lite-latest` (provider `gemini-free`) | seller, demo account Sofia Marquez |
| Nous free | `/workspace/hermes-nous-messaging-demo/home` | 9124 | `upstage/solar-mini-4-5:free` (provider `nous`) | buyer, demo account Lena Hoffmann |

Both use an isolated local Harbor on `http://127.0.0.1:3032` with the seeded demo data, so no
message reaches a real member on staging or prod. Mail goes to a local SMTP sink on 2526 and only
to `example.test` addresses. Production Hermes (`~/.hermes-gemini`, 9121) and the 9122 demo home
are not touched.

## Setup

    GEMINI_SOURCE_HOME=/workspace/hermes-genui-demo/home ./setup.sh

`setup.sh` clones and builds sailblack/harbor into `$HARBOR_E2E_DIR` (default
`/workspace/harbor-messaging-e2e`), seeds the demo store, creates a local OAuth signing key,
starts the mail sink and Harbor, mints one 30 day access token per test identity (signed with that
local key, stored with mode 600 in `keys/`), copies config, env, auth and plugins from the source
home into the two new homes, points their Harbor MCP at the local Harbor with the messaging tools
enabled, and starts both gateways if they are not running. It prints the HTTP status of each.
Tokens and keys are never printed and must not be committed.

The Gemini key comes from `GEMINI_API_KEY` in the home's `.env`, copied from the source home.
Nous uses the copied `auth.json` login.

## Running the test

Prompts are natural language, sent with `hermes -z` so the free models' own tool use is tested:

    ./ask.sh nous  c1-nous-ask   "Hi, I'm Lena ... send Sofia a message about her logo refresh listing ..."
    ./ask.sh gemini c1-gemini-reply "Hi, I'm Sofia ... check my Harbor inbox ... reply in the same thread ..."
    ./ask.sh nous  c1-nous-read  "Did Sofia reply? ..." <nous session id>

`ask.sh` records the answer, timing and usage in `runs/`. `trace.py WHO SESSION` lists the tool
calls of a session, `threads.py` dumps the threads and messages from the Harbor store.

Web inbox: `web_login.py EMAIL STATE` signs a test account in through the magic link from the mail
sink, `web_shot.py STATE PATH OUT.png` screenshots a page, `web_reply.py STATE THREAD TEXT OUT.png`
sends a human reply from the thread page.

## Results 2026-12-15

See `RESULTS.md`.
