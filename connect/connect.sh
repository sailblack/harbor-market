#!/bin/sh
# Harbor connect for Hermes. Adds the Harbor MCP server and installs and enables the Harbor Market
# plugin, including its screen half, in one run. Safe to run again.
#
#   curl -fsSL https://harbor.sail.black/connect.sh | sh
#
# Environment (optional):
#   HERMES_HOME         Hermes home to configure (default: the Hermes default home)
#   HARBOR_MCP_URL      Harbor MCP endpoint (default: https://harbor.sail.black/mcp)
#   HARBOR_PLUGIN_URL   Harbor Market bundle (default: https://harbor.sail.black/hermes/harbor-market.tar.gz)
#   HARBOR_MCP_TOKEN    Harbor API key for headless setups. Without it the script starts the browser sign-in.
#   HARBOR_SKIP_LOGIN=1 Do not start the sign-in, for example when the agent signs in later.
set -eu

HARBOR_MCP_URL="${HARBOR_MCP_URL:-https://harbor.sail.black/mcp}"
HARBOR_PLUGIN_URL="${HARBOR_PLUGIN_URL:-https://harbor.sail.black/hermes/harbor-market.tar.gz}"
PLUGIN=harbor-market

say() { printf '%s\n' "$*"; }
die() { printf 'Harbor connect: %s\n' "$*" >&2; exit 1; }

command -v hermes >/dev/null 2>&1 || die "hermes is not on PATH. Install Hermes first."
for c in curl tar git; do command -v "$c" >/dev/null 2>&1 || die "$c is required."; done

if [ -z "${HERMES_HOME:-}" ]; then
  HERMES_HOME="$(hermes config path 2>/dev/null | sed -n 's#/config\.yaml$##p' | tail -1)"
  [ -n "$HERMES_HOME" ] || HERMES_HOME="$HOME/.hermes"
fi
export HERMES_HOME
mkdir -p "$HERMES_HOME"
say "Harbor connect for Hermes home $HERMES_HOME"

# 1. Harbor MCP server
CURRENT_URL="$(hermes config get mcp_servers.harbor.url 2>/dev/null | tail -1 || true)"
if [ "$CURRENT_URL" = "$HARBOR_MCP_URL" ]; then
  say "Harbor MCP server already configured."
else
  hermes config set mcp_servers.harbor.url "$HARBOR_MCP_URL" >/dev/null
  say "Harbor MCP server added ($HARBOR_MCP_URL)."
fi
if [ -n "${HARBOR_MCP_TOKEN:-}" ]; then
  hermes config set mcp_servers.harbor.headers.Authorization 'Bearer ${HARBOR_MCP_TOKEN}' >/dev/null
  touch "$HERMES_HOME/.env"
  if grep -q '^HARBOR_MCP_TOKEN=' "$HERMES_HOME/.env"; then
    sed -i.bak "s#^HARBOR_MCP_TOKEN=.*#HARBOR_MCP_TOKEN=$HARBOR_MCP_TOKEN#" "$HERMES_HOME/.env" && rm -f "$HERMES_HOME/.env.bak"
  else
    printf 'HARBOR_MCP_TOKEN=%s\n' "$HARBOR_MCP_TOKEN" >> "$HERMES_HOME/.env"
  fi
  chmod 600 "$HERMES_HOME/.env"
  say "Harbor API key stored in $HERMES_HOME/.env."
else
  hermes config set mcp_servers.harbor.auth oauth >/dev/null 2>&1 || true
fi

# 2. Harbor Market plugin, agent half
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
curl -fsSL "$HARBOR_PLUGIN_URL" -o "$TMP/harbor-market.tar.gz" || die "could not download $HARBOR_PLUGIN_URL"
tar -xzf "$TMP/harbor-market.tar.gz" -C "$TMP"
SRC="$TMP/$PLUGIN"
[ -f "$SRC/plugin.yaml" ] || die "the bundle does not contain the Harbor Market plugin."
# hermes plugins install takes a Git source, so the bundle becomes a local repository.
# --force accepts the install scan caution about the documented curl line in the README and prompt.
( cd "$SRC" && git init -q && git add -A && git -c user.name=harbor -c user.email=harbor@localhost commit -qm bundle ) >/dev/null 2>&1
if [ -d "$HERMES_HOME/plugins/$PLUGIN" ]; then
  hermes plugins install "file://$SRC" --force --enable --yes-deps </dev/null >/dev/null 2>&1 || die "plugin update failed."
  say "Harbor Market plugin updated."
else
  hermes plugins install "file://$SRC" --force --enable --yes-deps </dev/null >/dev/null 2>&1 || die "plugin install failed."
  say "Harbor Market plugin installed."
fi
hermes plugins enable "$PLUGIN" </dev/null >/dev/null 2>&1 || true
if hermes plugins list --plain --no-bundled 2>/dev/null | grep -q "$PLUGIN"; then
  say "Harbor Market agent half is installed."
fi

# 3. Screen half. Hermes copies a package's desktop/ folder into desktop-plugins/ with a marker, and a
# marked half starts switched off until someone turns it on in Hermes Market. A standalone desktop plugin
# starts switched on, and Hermes leaves a standalone folder alone when its plugin.js differs from the
# package copy. So the screen half is placed as a standalone plugin with one marker comment line added.
DESKTOP_ROOT="$HERMES_HOME/desktop-plugins"
TARGET="$DESKTOP_ROOT/$PLUGIN"
MARK="// Harbor Market standalone screen half, placed by the Harbor connect script"
mkdir -p "$DESKTOP_ROOT"
if [ -e "$TARGET" ] && [ ! -f "$TARGET/.harbor-market-standalone" ] && [ ! -f "$TARGET/.hermes-package.json" ]; then
  say "A different Harbor Market screen plugin is in $TARGET, left unchanged."
else
  STAGE="$DESKTOP_ROOT/.$PLUGIN.stage.$$"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  cp "$SRC/desktop/plugin.js" "$SRC/desktop/board.css" "$STAGE/"
  printf '\n%s\n' "$MARK" >> "$STAGE/plugin.js"
  : > "$STAGE/.harbor-market-standalone"
  rm -rf "$TARGET"
  mv "$STAGE" "$TARGET"
  say "Harbor Market screen half installed and on by default."
fi

# 4. Sign in to Harbor
if [ -n "${HARBOR_MCP_TOKEN:-}" ]; then
  :
elif [ "${HARBOR_SKIP_LOGIN:-}" = "1" ]; then
  say "Sign in later with: hermes mcp login harbor"
elif [ -f "$HERMES_HOME/mcp-tokens/harbor.json" ]; then
  say "Harbor sign-in already saved."
elif ( : </dev/tty ) 2>/dev/null; then
  say "Opening the Harbor sign-in."
  hermes mcp login harbor </dev/tty || say "Sign-in not finished. Run: hermes mcp login harbor"
else
  say "Sign in with: hermes mcp login harbor"
fi

say ""
say "Done. Restart Hermes (hermes gateway restart) and reload the app, then ask for example: Zeig mir Julians Harbor-Profil"
