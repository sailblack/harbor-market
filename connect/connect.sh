#!/bin/sh
# Harbor connect for every common AI agent.
#
#   curl -fsSL https://harbor.sail.black/connect.sh | sh
#   curl -fsSL https://harbor.sail.black/connect.sh | sh -s -- --agent cursor
#   curl -fsSL https://harbor.sail.black/connect.sh | sh -s -- --all
#
# Without flags the script finds the agents installed for this user and adds the Harbor remote MCP
# server (https://harbor.sail.black/mcp, browser sign-in with OAuth) to each one. Where the agent
# supports plugins it also installs the Harbor plugin with its skill. Every config file is backed up
# before it changes. Running the script again changes nothing that is already set up.
#
# Agents: hermes, claude-code, claude-desktop, cursor, codex, gemini, vscode, windsurf, openclaw
#
# Options:
#   --agent NAME        Only this agent (repeatable). "claude" means claude-code.
#   --all               Configure every supported agent, also ones that are not installed yet.
#   --list              Show which agents were found and exit.
#   --no-plugins        Only add the MCP server, do not install plugins.
#   --dry-run           Show what would change, write nothing.
#   -h, --help          Show this help.
#
# Environment (optional):
#   HARBOR_MCP_URL        Harbor MCP endpoint (default: https://harbor.sail.black/mcp)
#   HARBOR_PLUGINS_URL    Harbor plugin bundle (default: https://harbor.sail.black/plugins/harbor-plugins.tar.gz)
#   HARBOR_PLUGIN_URL     Harbor Market bundle for Hermes (default: https://harbor.sail.black/hermes/harbor-market.tar.gz)
#   HARBOR_MCP_TOKEN      Harbor API key for headless setups, used as a fallback instead of browser sign-in.
#   HARBOR_SKIP_LOGIN=1   Hermes only: do not start the sign-in.
#   HERMES_HOME           Hermes home to configure (default: the Hermes default home)
set -eu

HARBOR_MCP_URL="${HARBOR_MCP_URL:-https://harbor.sail.black/mcp}"
HARBOR_PLUGINS_URL="${HARBOR_PLUGINS_URL:-https://harbor.sail.black/plugins/harbor-plugins.tar.gz}"
HARBOR_PLUGIN_URL="${HARBOR_PLUGIN_URL:-https://harbor.sail.black/hermes/harbor-market.tar.gz}"
export HARBOR_MCP_URL
ALL_AGENTS="hermes claude-code claude-desktop cursor codex gemini vscode windsurf openclaw"
STAMP="$(date +%Y%m%d%H%M%S)"
DRY_RUN=0
NO_PLUGINS=0
MODE=detect
PICKED=""
LIST_ONLY=0
TOKEN="${HARBOR_MCP_TOKEN:-}"

say() { printf '%s\n' "$*"; }
die() { printf 'Harbor connect: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
usage() { sed -n '2,28p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --agent) [ $# -ge 2 ] || die "--agent needs a name"; PICKED="$PICKED $2"; MODE=picked; shift ;;
    --agent=*) PICKED="$PICKED ${1#--agent=}"; MODE=picked ;;
    --all) MODE=all ;;
    --list) LIST_ONLY=1 ;;
    --no-plugins) NO_PLUGINS=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option $1. Run with --help." ;;
  esac
  shift
done

norm_agent() {
  case "$1" in
    claude|claude-code|claudecode) echo claude-code ;;
    claude-desktop|claudedesktop|desktop) echo claude-desktop ;;
    cursor|cursor-agent) echo cursor ;;
    codex|codex-cli) echo codex ;;
    gemini|gemini-cli) echo gemini ;;
    vscode|code|copilot|vs-code) echo vscode ;;
    windsurf|devin) echo windsurf ;;
    openclaw|clawdbot|moltbot) echo openclaw ;;
    hermes) echo hermes ;;
    *) echo "" ;;
  esac
}

case "$(uname -s 2>/dev/null || echo unknown)" in
  Darwin) APP_SUPPORT="$HOME/Library/Application Support"; CLAUDE_DESKTOP_DIR="$APP_SUPPORT/Claude" ;;
  MINGW*|MSYS*|CYGWIN*) APP_SUPPORT="${APPDATA:-$HOME/AppData/Roaming}"; CLAUDE_DESKTOP_DIR="$APP_SUPPORT/Claude" ;;
  *) APP_SUPPORT="${XDG_CONFIG_HOME:-$HOME/.config}"; CLAUDE_DESKTOP_DIR="$APP_SUPPORT/Claude" ;;
esac
VSCODE_USER="$APP_SUPPORT/Code/User"
XDG="${XDG_CONFIG_HOME:-$HOME/.config}"
CODEX_DIR="${CODEX_HOME:-$HOME/.codex}"

detected() {
  case "$1" in
    hermes) have hermes || [ -n "${HERMES_HOME:-}" ] || [ -d "$HOME/.hermes" ] ;;
    claude-code) have claude || [ -f "$HOME/.claude.json" ] || [ -d "$HOME/.claude" ] ;;
    claude-desktop) [ -d "$CLAUDE_DESKTOP_DIR" ] ;;
    cursor) have cursor || have cursor-agent || [ -d "$HOME/.cursor" ] ;;
    codex) have codex || [ -d "$CODEX_DIR" ] ;;
    gemini) have gemini || [ -d "$HOME/.gemini" ] ;;
    vscode) have code || [ -d "$VSCODE_USER" ] ;;
    windsurf) have windsurf || [ -d "$HOME/.codeium/windsurf" ] || [ -d "$XDG/devin" ] ;;
    openclaw) have openclaw || [ -d "$HOME/.openclaw" ] ;;
  esac
}

if [ "$LIST_ONLY" = 1 ]; then
  for a in $ALL_AGENTS; do
    if detected "$a"; then say "$a: found"; else say "$a: not found"; fi
  done
  exit 0
fi

TARGETS=""
case "$MODE" in
  all) TARGETS="$ALL_AGENTS" ;;
  picked)
    for p in $PICKED; do
      for one in $(printf '%s' "$p" | tr ',' ' '); do
        n="$(norm_agent "$one")"
        [ -n "$n" ] || die "unknown agent $one. Known: $ALL_AGENTS"
        case " $TARGETS " in *" $n "*) ;; *) TARGETS="$TARGETS $n" ;; esac
      done
    done ;;
  detect)
    for a in $ALL_AGENTS; do
      if detected "$a"; then TARGETS="$TARGETS $a"; fi
    done ;;
esac

if [ -z "$(printf '%s' "$TARGETS" | tr -d ' ')" ]; then
  say "Harbor connect found no supported AI agent on this computer."
  say "Pick one with --agent NAME, for example: curl -fsSL https://harbor.sail.black/connect.sh | sh -s -- --agent cursor"
  say "Or open https://harbor.sail.black/connect for copy and paste steps for every agent."
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT INT TERM

# ---------------------------------------------------------------- plugins bundle
PLUGINS_DIR=""
fetch_plugins() {
  [ "$NO_PLUGINS" = 1 ] && return 1
  [ -n "$PLUGINS_DIR" ] && [ "$PLUGINS_DIR" != failed ] && return 0
  [ "$PLUGINS_DIR" = failed ] && return 1
  KEEP="$HOME/.harbor/connect-plugins"
  if [ -n "${HARBOR_PLUGINS_DIR:-}" ] && [ -d "$HARBOR_PLUGINS_DIR" ]; then
    PLUGINS_DIR="$HARBOR_PLUGINS_DIR"; return 0
  fi
  if have curl && have tar; then
    mkdir -p "$WORK/plugins"
    if curl -fsSL "$HARBOR_PLUGINS_URL" -o "$WORK/plugins.tgz" 2>/dev/null && tar -xzf "$WORK/plugins.tgz" -C "$WORK/plugins" 2>/dev/null && [ -d "$WORK/plugins/harbor-plugins" ]; then
      if [ "$DRY_RUN" != 1 ] && mkdir -p "$HOME/.harbor" 2>/dev/null; then
        rm -rf "$KEEP.stage.$$"
        cp -R "$WORK/plugins/harbor-plugins" "$KEEP.stage.$$" && rm -rf "$KEEP" && mv "$KEEP.stage.$$" "$KEEP"
        PLUGINS_DIR="$KEEP"
      else
        PLUGINS_DIR="$WORK/plugins/harbor-plugins"
      fi
      return 0
    fi
  fi
  PLUGINS_DIR=failed
  return 1
}

# ---------------------------------------------------------------- config editing
if have python3; then TOOL=python3
elif have node; then TOOL=node
else TOOL=none
fi

backup() {
  [ -f "$1" ] || return 0
  cp -p "$1" "$1.harbor-backup-$STAMP"
}

cat > "$WORK/edit.py" <<'PY'
import json, os, re, sys

def out(s, code=0):
    print(s); sys.exit(code)

def write(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path + ".harbor-tmp", "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(path + ".harbor-tmp", path)

def edit_json(path, key, entry, dry):
    data = {}
    if os.path.exists(path) and os.path.getsize(path) > 0:
        with open(path, encoding="utf-8") as fh:
            txt = fh.read()
        try:
            data = json.loads(txt) if txt.strip() else {}
        except Exception as e:
            out("unreadable: " + str(e).split("\n")[0], 3)
    if not isinstance(data, dict):
        out("unreadable: top level is not an object", 3)
    cur = data
    parts = key.split(".")
    for p in parts[:-1]:
        if not isinstance(cur.get(p), dict):
            cur[p] = {}
        cur = cur[p]
    last = parts[-1]
    if not isinstance(cur.get(last), dict):
        cur[last] = {}
    servers = cur[last]
    if servers.get("harbor") == entry:
        out("unchanged")
    existed = "harbor" in servers
    servers["harbor"] = entry
    if not dry:
        write(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    out("updated" if existed else "added")

def edit_toml(path, url, token_env, dry):
    try:
        import tomllib
    except ImportError:
        tomllib = None
    text = ""
    if os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
    want = {"url": url}
    if token_env:
        want["bearer_token_env_var"] = token_env
    if tomllib is not None and text.strip():
        try:
            parsed = tomllib.loads(text)
        except Exception as e:
            out("unreadable: " + str(e).split("\n")[0], 3)
        ms = parsed.get("mcp_servers")
        cur = ms.get("harbor") if isinstance(ms, dict) else None
        if isinstance(cur, dict) and all(cur.get(k) == v for k, v in want.items()) and (token_env or "bearer_token_env_var" not in cur):
            out("unchanged")
    lines = text.splitlines()
    header = re.compile(r'^\s*\[mcp_servers\.("harbor"|harbor)\]\s*(#.*)?$')
    any_header = re.compile(r"^\s*\[")
    start = None
    for i, l in enumerate(lines):
        if header.match(l):
            start = i
            break
    block = ["[mcp_servers.harbor]", "url = " + json.dumps(url)]
    if token_env:
        block.append("bearer_token_env_var = " + json.dumps(token_env))
    if start is None:
        if re.search(r"^\s*\[mcp_servers\.harbor\.", text, re.M) or re.search(r"^\s*mcp_servers\s*=", text, re.M) or re.search(r"^\s*mcp_servers\.harbor\s*=", text, re.M):
            out("unreadable: harbor is set in a form this script does not edit", 3)
        new = lines[:]
        if new and new[-1].strip():
            new.append("")
        new += block
        result = "added"
    else:
        end = len(lines)
        for j in range(start + 1, len(lines)):
            if any_header.match(lines[j]):
                end = j
                break
        body = lines[start + 1:end]
        drop = r"^\s*(url|" + ("bearer_token_env_var" if token_env else "__none__") + r")\s*="
        kept = [l for l in body if not re.match(drop, l)]
        trailing = []
        while kept and not kept[-1].strip():
            trailing.insert(0, kept.pop())
        new = lines[:start] + block + kept + trailing + lines[end:]
        result = "updated"
    if not dry:
        write(path, "\n".join(new) + "\n")
    out(result)

mode = sys.argv[1]
if mode == "json":
    edit_json(sys.argv[2], sys.argv[3], json.loads(sys.argv[4]), sys.argv[5] == "1")
else:
    edit_toml(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5] == "1")
PY

cat > "$WORK/edit.js" <<'JS'
const fs = require("fs"), path = require("path");
const [, , mode, file, key, entryJson, dry] = process.argv;
if (mode !== "json") { console.log("notool"); process.exit(0); }
const entry = JSON.parse(entryJson);
let data = {};
try {
  if (fs.existsSync(file) && fs.statSync(file).size > 0) { const t = fs.readFileSync(file, "utf8"); data = t.trim() ? JSON.parse(t) : {}; }
} catch (e) { console.log("unreadable: " + String(e.message).split("\n")[0]); process.exit(3); }
if (typeof data !== "object" || data === null || Array.isArray(data)) { console.log("unreadable: top level is not an object"); process.exit(3); }
let cur = data;
const parts = key.split(".");
for (const p of parts.slice(0, -1)) { if (typeof cur[p] !== "object" || cur[p] === null || Array.isArray(cur[p])) cur[p] = {}; cur = cur[p]; }
const last = parts[parts.length - 1];
if (typeof cur[last] !== "object" || cur[last] === null || Array.isArray(cur[last])) cur[last] = {};
const servers = cur[last];
const sort = (o) => JSON.stringify(o, Object.keys(o || {}).sort());
if (servers.harbor && typeof servers.harbor === "object" && sort(servers.harbor) === sort(entry)) { console.log("unchanged"); process.exit(0); }
const existed = Object.prototype.hasOwnProperty.call(servers, "harbor");
servers.harbor = entry;
if (dry !== "1") {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file + ".harbor-tmp", JSON.stringify(data, null, 2) + "\n");
  fs.renameSync(file + ".harbor-tmp", file);
}
console.log(existed ? "updated" : "added");
JS

# edit MODE FILE KEY_OR_URL ENTRY_OR_TOKENENV DRY -> added|updated|unchanged|unreadable: ...|notool
edit() {
  case "$TOOL" in
    python3) python3 "$WORK/edit.py" "$@" 2>"$WORK/edit.err" || { [ -s "$WORK/edit.err" ] && echo error; } ;;
    node) node "$WORK/edit.js" "$@" 2>"$WORK/edit.err" || { [ -s "$WORK/edit.err" ] && echo error; } ;;
    *) echo notool ;;
  esac
}

SUMMARY="$WORK/summary"
: > "$SUMMARY"
row() { printf '%s|%s|%s\n' "$1" "$2" "$3" >> "$SUMMARY"; }

describe() {
  case "$1" in
    added) echo "MCP server added" ;;
    updated) echo "MCP server updated" ;;
    unchanged) echo "MCP server already set up" ;;
    notool) echo "needs python3 or node to edit the config" ;;
    unreadable:*) echo "config left unchanged, ${1#unreadable: }" ;;
    *) echo "config left unchanged, edit failed" ;;
  esac
}

# set_cfg AGENT MODE FILE KEY ENTRY LABEL
set_cfg() {
  agent="$1"; label="$6"
  if [ "$2" = toml ] && [ "$TOOL" != python3 ]; then row "$agent" "needs python3 to edit config.toml" "$label"; return; fi
  if [ "$TOOL" = none ]; then row "$agent" "needs python3 or node to edit the config" "$label"; return; fi
  probe="$(edit "$2" "$3" "$4" "$5" 1)"
  case "$probe" in
    added|updated)
      if [ "$DRY_RUN" = 1 ]; then row "$agent" "would be $(describe "$probe" | sed 's/^MCP server //')" "$label"; return; fi
      backup "$3"
      res="$(edit "$2" "$3" "$4" "$5" 0)"
      row "$agent" "$(describe "$res")" "$label" ;;
    *) row "$agent" "$(describe "$probe")" "$label" ;;
  esac
}

entry_http() {
  if [ -n "$TOKEN" ]; then
    printf '{"type": "http", "url": "%s", "headers": {"Authorization": "Bearer %s"}}' "$HARBOR_MCP_URL" "$TOKEN"
  else
    printf '{"type": "http", "url": "%s"}' "$HARBOR_MCP_URL"
  fi
}

copy_plugin() {
  src="$PLUGINS_DIR/$1"; dest="$2"
  [ -d "$src" ] || return 1
  [ "$DRY_RUN" = 1 ] && return 0
  if [ -d "$dest" ] && diff -r "$src" "$dest" >/dev/null 2>&1; then return 0; fi
  mkdir -p "$(dirname "$dest")"
  stage="$dest.harbor-stage.$$"
  rm -rf "$stage"
  cp -R "$src" "$stage"
  rm -rf "$dest"
  mv "$stage" "$dest"
}

# ---------------------------------------------------------------- Hermes (existing flow)
hermes_connect() {
  PLUGIN=harbor-market
  if ! have hermes; then row hermes "hermes is not on PATH" ""; return; fi
  for c in curl tar git; do have "$c" || { row hermes "$c is required" ""; return; }; done
  if [ -z "${HERMES_HOME:-}" ]; then
    HERMES_HOME="$(hermes config path 2>/dev/null | sed -n 's#/config\.yaml$##p' | tail -1)"
    [ -n "$HERMES_HOME" ] || HERMES_HOME="$HOME/.hermes"
  fi
  export HERMES_HOME
  if [ "$DRY_RUN" = 1 ]; then row hermes "would configure Hermes home $HERMES_HOME" ""; return; fi
  mkdir -p "$HERMES_HOME"
  hcfg="$HERMES_HOME/config.yaml"
  CURRENT_URL="$(hermes config get mcp_servers.harbor.url 2>/dev/null | tail -1 || true)"
  if [ "$CURRENT_URL" = "$HARBOR_MCP_URL" ]; then
    st="MCP server already set up"
  else
    backup "$hcfg"
    hermes config set mcp_servers.harbor.url "$HARBOR_MCP_URL" >/dev/null
    st="MCP server added"
  fi
  if [ -n "$TOKEN" ]; then
    backup "$hcfg"
    hermes config set mcp_servers.harbor.headers.Authorization 'Bearer ${HARBOR_MCP_TOKEN}' >/dev/null
    touch "$HERMES_HOME/.env"
    backup "$HERMES_HOME/.env"
    if grep -q '^HARBOR_MCP_TOKEN=' "$HERMES_HOME/.env"; then
      sed -i.bak "s#^HARBOR_MCP_TOKEN=.*#HARBOR_MCP_TOKEN=$TOKEN#" "$HERMES_HOME/.env" && rm -f "$HERMES_HOME/.env.bak"
    else
      printf 'HARBOR_MCP_TOKEN=%s\n' "$TOKEN" >> "$HERMES_HOME/.env"
    fi
    chmod 600 "$HERMES_HOME/.env"
    hermes config unset mcp_servers.harbor.auth >/dev/null 2>&1 || true
    st="$st, API key stored in $HERMES_HOME/.env"
  else
    hermes config set mcp_servers.harbor.auth oauth >/dev/null 2>&1 || true
  fi

  plug="plugin skipped"
  if [ "$NO_PLUGINS" != 1 ]; then
    if curl -fsSL "$HARBOR_PLUGIN_URL" -o "$WORK/harbor-market.tar.gz"; then
      mkdir -p "$WORK/hm" && tar -xzf "$WORK/harbor-market.tar.gz" -C "$WORK/hm"
      SRC="$WORK/hm/$PLUGIN"
      if [ -f "$SRC/plugin.yaml" ]; then
        ( cd "$SRC" && git init -q && git add -A && git -c user.name=harbor -c user.email=harbor@localhost commit -qm bundle ) >/dev/null 2>&1
        if hermes plugins install "file://$SRC" --force --enable --yes-deps </dev/null >/dev/null 2>&1; then
          hermes plugins enable "$PLUGIN" </dev/null >/dev/null 2>&1 || true
          plug="Harbor Market plugin installed"
        else
          plug="Harbor Market plugin install failed"
        fi
        DESKTOP_ROOT="$HERMES_HOME/desktop-plugins"
        TARGET="$DESKTOP_ROOT/$PLUGIN"
        MARK="// Harbor Market standalone screen half, placed by the Harbor connect script"
        mkdir -p "$DESKTOP_ROOT"
        if [ -e "$TARGET" ] && [ ! -f "$TARGET/.harbor-market-standalone" ] && [ ! -f "$TARGET/.hermes-package.json" ]; then
          plug="$plug, different screen plugin left unchanged"
        else
          STAGE="$DESKTOP_ROOT/.$PLUGIN.stage.$$"
          rm -rf "$STAGE"; mkdir -p "$STAGE"
          cp "$SRC/desktop/plugin.js" "$SRC/desktop/board.css" "$STAGE/"
          printf '\n%s\n' "$MARK" >> "$STAGE/plugin.js"
          : > "$STAGE/.harbor-market-standalone"
          rm -rf "$TARGET"; mv "$STAGE" "$TARGET"
          plug="$plug, screen half on"
        fi
      else
        plug="bundle has no Harbor Market plugin"
      fi
    else
      plug="could not download $HARBOR_PLUGIN_URL"
    fi
  fi

  login=""
  if [ -n "$TOKEN" ]; then :
  elif [ "${HARBOR_SKIP_LOGIN:-}" = "1" ]; then login="sign in later: hermes mcp login harbor"
  elif [ -f "$HERMES_HOME/mcp-tokens/harbor.json" ]; then login="sign-in already saved"
  elif ( : </dev/tty ) 2>/dev/null; then
    say "Opening the Harbor sign-in for Hermes."
    hermes mcp login harbor </dev/tty || login="sign-in not finished: hermes mcp login harbor"
  else login="sign in: hermes mcp login harbor"
  fi
  row hermes "$st" "$plug${login:+, $login}"
}

# ---------------------------------------------------------------- other agents
for a in $TARGETS; do
  case "$a" in
    hermes) hermes_connect ;;
    claude-code)
      set_cfg claude-code json "$HOME/.claude.json" "mcpServers" "$(entry_http)" "$HOME/.claude.json"
      if [ "$NO_PLUGINS" != 1 ] && have claude && [ "$DRY_RUN" != 1 ]; then
        if fetch_plugins; then
          claude plugin marketplace add "$PLUGINS_DIR/claude-code" </dev/null >/dev/null 2>&1 || true
          if claude plugin install harbor@sailblack-harbor </dev/null >/dev/null 2>&1 || claude plugin list 2>/dev/null | grep -q 'harbor@sailblack-harbor'; then
            row claude-code "plugin" "Harbor plugin installed"
          else
            row claude-code "plugin" "Harbor plugin not installed, the MCP server works without it"
          fi
        else
          row claude-code "plugin" "plugin bundle not downloaded, the MCP server works without it"
        fi
      fi ;;
    claude-desktop)
      f="$CLAUDE_DESKTOP_DIR/claude_desktop_config.json"
      if [ -n "$TOKEN" ]; then
        e="$(printf '{"command": "npx", "args": ["-y", "mcp-remote", "%s", "--header", "Authorization: Bearer %s"]}' "$HARBOR_MCP_URL" "$TOKEN")"
      else
        e="$(printf '{"command": "npx", "args": ["-y", "mcp-remote", "%s"]}' "$HARBOR_MCP_URL")"
      fi
      set_cfg claude-desktop json "$f" "mcpServers" "$e" "$f" ;;
    cursor)
      f="$HOME/.cursor/mcp.json"
      if [ -n "$TOKEN" ]; then e="$(printf '{"url": "%s", "headers": {"Authorization": "Bearer %s"}}' "$HARBOR_MCP_URL" "$TOKEN")"; else e="$(printf '{"url": "%s"}' "$HARBOR_MCP_URL")"; fi
      set_cfg cursor json "$f" "mcpServers" "$e" "$f"
      if [ "$NO_PLUGINS" != 1 ] && fetch_plugins; then
        d="$HOME/.cursor/plugins/local/harbor"
        if copy_plugin cursor/harbor "$d"; then row cursor "plugin" "Harbor plugin in $d"; fi
      fi ;;
    codex)
      f="$CODEX_DIR/config.toml"
      if [ -n "$TOKEN" ]; then
        if [ "$DRY_RUN" != 1 ]; then
          mkdir -p "$CODEX_DIR"
          printf 'export HARBOR_MCP_TOKEN=%s\n' "$TOKEN" > "$CODEX_DIR/.env.harbor"
          chmod 600 "$CODEX_DIR/.env.harbor"
        fi
        set_cfg codex toml "$f" "$HARBOR_MCP_URL" "HARBOR_MCP_TOKEN" "$f"
        row codex "API key" "stored in $CODEX_DIR/.env.harbor, load it before starting Codex"
      else
        set_cfg codex toml "$f" "$HARBOR_MCP_URL" "" "$f"
      fi
      if [ "$NO_PLUGINS" != 1 ] && fetch_plugins; then
        d="$HOME/.codex/plugins/harbor"
        if copy_plugin codex/harbor "$d"; then
          if [ "$DRY_RUN" = 1 ]; then :
          elif have codex && codex plugin marketplace add "$PLUGINS_DIR/codex" </dev/null >/dev/null 2>&1 || { have codex && codex plugin marketplace list 2>/dev/null | grep -q sailblack-harbor; }; then
            if codex plugin add harbor@sailblack-harbor </dev/null >/dev/null 2>&1 || codex plugin list 2>/dev/null | grep -q 'harbor@sailblack-harbor.*installed'; then
              row codex "plugin" "Harbor plugin installed"
            else
              row codex "plugin" "Harbor plugin copied to $d, install it with: codex plugin add harbor@sailblack-harbor"
            fi
          else
            row codex "plugin" "Harbor plugin copied to $d, the MCP server works without it"
          fi
        fi
      fi ;;
    gemini)
      f="$HOME/.gemini/settings.json"
      if [ -n "$TOKEN" ]; then e="$(printf '{"httpUrl": "%s", "headers": {"Authorization": "Bearer %s"}}' "$HARBOR_MCP_URL" "$TOKEN")"; else e="$(printf '{"httpUrl": "%s"}' "$HARBOR_MCP_URL")"; fi
      set_cfg gemini json "$f" "mcpServers" "$e" "$f"
      if [ "$NO_PLUGINS" != 1 ] && have gemini && [ "$DRY_RUN" != 1 ]; then
        if fetch_plugins; then
          if yes 2>/dev/null | gemini extensions install "$PLUGINS_DIR/gemini/harbor" --consent >/dev/null 2>&1; then
            row gemini "extension" "Harbor extension installed"
          elif [ -d "$HOME/.gemini/extensions/harbor" ]; then
            row gemini "extension" "Harbor extension already installed"
          else
            row gemini "extension" "Harbor extension not installed, the MCP server works without it"
          fi
        fi
      fi ;;
    vscode)
      f="$VSCODE_USER/mcp.json"
      set_cfg vscode json "$f" "servers" "$(entry_http)" "$f" ;;
    windsurf)
      if [ -n "$TOKEN" ]; then e="$(printf '{"serverUrl": "%s", "headers": {"Authorization": "Bearer %s"}}' "$HARBOR_MCP_URL" "$TOKEN")"; else e="$(printf '{"serverUrl": "%s"}' "$HARBOR_MCP_URL")"; fi
      f1="$HOME/.codeium/windsurf/mcp_config.json"; f2="$XDG/devin/mcp_config.json"
      if [ -f "$f2" ] && [ ! -f "$f1" ] && [ ! -d "$HOME/.codeium/windsurf" ]; then
        set_cfg windsurf json "$f2" "mcpServers" "$e" "$f2"
      else
        set_cfg windsurf json "$f1" "mcpServers" "$e" "$f1"
        if [ -f "$f2" ]; then set_cfg windsurf json "$f2" "mcpServers" "$e" "$f2"; fi
      fi ;;
    openclaw)
      f="$HOME/.openclaw/openclaw.json"
      if [ -n "$TOKEN" ]; then e="$(printf '{"url": "%s", "transport": "streamable-http", "headers": {"Authorization": "Bearer %s"}}' "$HARBOR_MCP_URL" "$TOKEN")"; else e="$(printf '{"url": "%s", "transport": "streamable-http"}' "$HARBOR_MCP_URL")"; fi
      if [ -f "$f" ] && ! { [ "$TOOL" = python3 ] && python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$f" 2>/dev/null; }; then
        if [ "$TOOL" = python3 ]; then
          row openclaw "config is not plain JSON (JSON5 with comments) and was left unchanged" "run: openclaw mcp add harbor --url $HARBOR_MCP_URL --transport streamable-http"
        else
          set_cfg openclaw json "$f" "mcp.servers" "$e" "$f"
        fi
      else
        set_cfg openclaw json "$f" "mcp.servers" "$e" "$f"
      fi ;;
  esac
done

say ""
say "Harbor connect"
say "MCP endpoint: $HARBOR_MCP_URL"
[ "$DRY_RUN" = 1 ] && say "(dry run, nothing was written)"
say ""
last=""
while IFS='|' read -r agent status detail; do
  if [ "$agent" != "$last" ]; then printf '%s\n' "$agent"; last="$agent"; fi
  printf '  %s%s\n' "$status" "${detail:+  ($detail)}"
done < "$SUMMARY"
say ""
if [ -z "$TOKEN" ]; then
  say "Sign in to Harbor in the browser when the agent asks. Commands if needed:"
  for a in $TARGETS; do
    case "$a" in
      claude-code) say "  Claude Code: run /mcp, choose harbor, then Authenticate" ;;
      codex) say "  Codex: codex mcp login harbor" ;;
      cursor) say "  Cursor: cursor-agent mcp login harbor, or Settings, MCP, harbor, Connect" ;;
      gemini) say "  Gemini CLI: /mcp auth harbor" ;;
      openclaw) say "  OpenClaw: openclaw mcp login harbor" ;;
      vscode) say "  VS Code: start harbor under MCP servers and sign in" ;;
      windsurf) say "  Windsurf: refresh MCP servers and sign in to harbor" ;;
      claude-desktop) say "  Claude Desktop: restart the app and finish the Harbor sign-in in the browser" ;;
    esac
  done
fi
say "Backups of changed files end in .harbor-backup-$STAMP"
say "Restart the agent, then ask for example: Zeig mir Webentwickler in Berlin auf Harbor"
say "Steps for every agent: https://harbor.sail.black/connect"
