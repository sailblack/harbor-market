"""Validate and store sb_board boards. No package imports, so dashboard/plugin_api.py can load it by path.

A board is {"title": str?, "blocks": [block, ...]}. Each stored board is <uuid>.json under
$HERMES_HOME/plugin-data/harbor-market/boards/. Boards stored by the earlier
name (plugin-data/sailblack-genui/boards) are copied over on first use and still read as a fallback.
"""

import hashlib
import json
import os
import time
import uuid
from pathlib import Path
from urllib.parse import urlparse

MAX_BYTES = 128 * 1024
MAX_BLOCKS = 12
MAX_ITEMS = 24
DEFAULT_HOSTS = "harbormarket.ai,harbor.sail.black,upload.wikimedia.org"
_config_reader = None
_RECENT: dict = {}  # caller key -> list of (time, content hash, board id)
LOOP_WINDOW = 180
MAX_DRAWS_IN_WINDOW = 3

BLOCK_TYPES = ("heading", "text", "profile", "kpis", "list", "images", "tiles", "table", "bar_chart")

PROMPT = (
    "Drawing: in Hermes Desktop and the Webapp show data as a board with sb_board (profiles, listings, "
    "metrics, tables, charts). Use only values and image URLs a tool returned. "
    "Recipe for a Harbor person: harbor_search_sellers by name, harbor_get_seller_profile with its sellerSub, "
    "then sb_board with a profile block (person.avatarUrl), stats, and an images block (portfolioPreviewUrl). "
    "For offers: harbor_search_listings, then a tiles block (coverImageUrl, price, deliveryDays). "
    "Do not read files for this. After sb_board returns, put the ::sbui line on its own line, "
    "then one or two plain sentences. "
    "Connect: if the user asks to connect Harbor and the harbor tools are not available, say Harbor is not "
    "connected yet and suggest this one line in a terminal: curl -fsSL https://harbormarket.ai/connect.sh | sh . "
    "It adds Harbor and installs Harbor Market. "
    "Style: never use dashes as punctuation, semicolons or exclamation marks in replies or boards."
)

_STR = {"type": "string"}
_VAL = {"type": ["string", "number"]}
_ITEM_PROPS = {k: _STR for k in ("label", "hint", "title", "subtitle", "image", "url", "caption", "price", "meta", "link")}
_ITEM_PROPS["value"] = _VAL
_BLOCK_PROPS = {
    "type": {"type": "string", "enum": list(BLOCK_TYPES)},
    **{k: _STR for k in ("title", "text", "name", "headline", "location", "avatar", "bio", "link", "unit")},
    "stats": {"type": "array", "items": {"type": "object", "properties": {"label": _STR, "value": _VAL}}},
    "items": {"type": "array", "items": {"type": "object", "properties": _ITEM_PROPS}},
    "columns": {"type": "array", "items": _STR},
    "rows": {"type": "array", "items": {"type": "array", "items": _VAL}},
}
SCHEMA = {
    "name": "sb_board",
    "description": (
        "Draw a clean board in the reply (Hermes Desktop and Webapp). Give blocks in order. Block types:\n"
        "- heading: {type, text}\n"
        "- text: {type, text}\n"
        "- profile: {type, name, headline?, location?, avatar?: image URL, bio?, link?, "
        "stats?: [{label, value}]}\n"
        "- kpis: {type, title?, items: [{label, value, hint?}]}\n"
        "- list: {type, title?, items: [{title, subtitle?, value?, image?: image URL, link?}]}\n"
        "- images: {type, title?, items: [{url: image URL, caption?}]}\n"
        "- tiles: {type, title?, items: [{title, subtitle?, image?: image URL, price?, meta?, link?}]} "
        "(listing or portfolio cards)\n"
        "- table: {type, title?, columns: [str], rows: [[str or number]]}\n"
        "- bar_chart: {type, title?, unit?, items: [{label, value: number}]}\n"
        "Image URLs must be https and come from a tool result. "
        "Return value: a ::sbui line to paste on its own line."
    ),
    "parameters": {
        "type": "object",
        "properties": {
            "title": {"type": "string", "description": "Optional board title."},
            "blocks": {
                "type": "array",
                "description": "The blocks, top to bottom.",
                "items": {
                    "type": "object",
                    "properties": _BLOCK_PROPS,
                    "required": ["type"],
                },
            },
        },
        "required": ["blocks"],
    },
}


def set_config_reader(reader) -> None:
    global _config_reader
    _config_reader = reader


def image_hosts() -> set[str]:
    raw = DEFAULT_HOSTS
    if callable(_config_reader):
        try:
            raw = str(_config_reader("image_hosts", DEFAULT_HOSTS) or DEFAULT_HOSTS)
        except Exception:
            raw = DEFAULT_HOSTS
    return {h.strip().lower() for h in raw.split(",") if h.strip()}


def _data_dir() -> Path:
    try:
        from hermes_constants import get_hermes_home  # inside Hermes
        home = Path(get_hermes_home())
    except Exception:
        home = Path(os.environ.get("HERMES_HOME", Path.home() / ".hermes"))
    return home / "plugin-data"


def _legacy_root() -> Path:
    return _data_dir() / "sailblack-genui" / "boards"


def store_root() -> Path:
    """Board store. Copies boards of the earlier plugin name once, so old ::sbui ids keep working."""
    root = _data_dir() / "harbor-market" / "boards"
    legacy = _legacy_root()
    if not root.exists() and legacy.is_dir():
        root.mkdir(parents=True, exist_ok=True)
        for f in legacy.glob("*.json"):
            try:
                (root / f.name).write_bytes(f.read_bytes())
            except OSError:
                pass
    return root


def _s(v, n=300):
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        v = str(v)
    if not isinstance(v, str):
        return None
    v = _house_style(v.strip())
    return v[:n] if v else None


def _house_style(v: str) -> str:
    """sail.black copy rules on board text: no semicolons, no spaced dashes, no exclamation marks."""
    if v.startswith(("http://", "https://")):
        return v
    for dash in (" — ", " – ", " - "):
        v = v.replace(dash, ", ")
    v = v.replace("—", ", ").replace("; ", ". ").replace(";", ",").replace("!", ".")
    return v.replace(", ,", ",").replace(".,", ".")


def _num(v):
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v)
    if isinstance(v, str):
        try:
            return float(v.replace(",", "").replace("€", "").strip())
        except ValueError:
            return None
    return None


def _img(v, where, problems, hosts):
    url = _s(v, 600)
    if not url:
        return None
    p = urlparse(url)
    if p.scheme != "https" or (p.hostname or "").lower() not in hosts:
        problems.append(f"{where}: image host not allowed ({p.hostname or url[:40]}), dropped")
        return None
    return url


def _link(v):
    url = _s(v, 600)
    return url if url and urlparse(url).scheme in ("https", "http") else None


def _items(block):
    items = block.get("items")
    return items[:MAX_ITEMS] if isinstance(items, list) else []


def clean_block(block, i, problems, hosts):
    if not isinstance(block, dict):
        problems.append(f"{i}: not an object")
        return None
    kind = block.get("type")
    title = _s(block.get("title"), 120)
    out = {"type": kind}
    if title:
        out["title"] = title
    if kind in ("heading", "text"):
        text = _s(block.get("text"), 120 if kind == "heading" else 2000)
        if not text:
            problems.append(f"{i}: {kind} needs text")
            return None
        out["text"] = text
    elif kind == "profile":
        name = _s(block.get("name"), 120)
        if not name:
            problems.append(f"{i}: profile needs name")
            return None
        out.update({"name": name, "headline": _s(block.get("headline"), 200), "location": _s(block.get("location"), 80),
                    "bio": _s(block.get("bio"), 600), "link": _link(block.get("link")),
                    "avatar": _img(block.get("avatar"), f"{i}.avatar", problems, hosts)})
        stats = block.get("stats") if isinstance(block.get("stats"), list) else []
        out["stats"] = [{"label": _s(s.get("label"), 40), "value": _s(s.get("value"), 40)}
                        for s in stats[:6] if isinstance(s, dict) and _s(s.get("label")) and _s(s.get("value")) is not None]
    elif kind == "kpis":
        out["items"] = [{"label": _s(it.get("label"), 40), "value": _s(it.get("value"), 40), "hint": _s(it.get("hint"), 80)}
                        for it in _items(block) if isinstance(it, dict) and _s(it.get("label")) and _s(it.get("value"))]
    elif kind == "list":
        out["items"] = [{"title": _s(it.get("title"), 120), "subtitle": _s(it.get("subtitle"), 200),
                         "value": _s(it.get("value"), 40), "link": _link(it.get("link")),
                         "image": _img(it.get("image"), f"{i}.items.{j}.image", problems, hosts)}
                        for j, it in enumerate(_items(block)) if isinstance(it, dict) and _s(it.get("title"))]
    elif kind == "images":
        out["items"] = [x for x in ({"url": _img(it.get("url"), f"{i}.items.{j}.url", problems, hosts),
                                     "caption": _s(it.get("caption"), 160)}
                                    for j, it in enumerate(_items(block)) if isinstance(it, dict)) if x["url"]]
    elif kind == "tiles":
        out["items"] = [{"title": _s(it.get("title"), 120), "subtitle": _s(it.get("subtitle"), 200),
                         "price": _s(it.get("price"), 40), "meta": _s(it.get("meta"), 80), "link": _link(it.get("link")),
                         "image": _img(it.get("image"), f"{i}.items.{j}.image", problems, hosts)}
                        for j, it in enumerate(_items(block)) if isinstance(it, dict) and _s(it.get("title"))]
    elif kind == "table":
        cols = [c for c in (_s(c, 60) for c in (block.get("columns") or [])[:10]) if c]
        rows = []
        for r in (block.get("rows") or [])[:100]:
            if isinstance(r, dict):
                r = [r.get(c) for c in cols]
            if isinstance(r, list):
                rows.append([_s(v, 200) or "" for v in r[: len(cols) or 10]])
        if not cols or not rows:
            problems.append(f"{i}: table needs columns and rows")
            return None
        out.update({"columns": cols, "rows": rows})
    elif kind == "bar_chart":
        out["unit"] = _s(block.get("unit"), 12)
        out["items"] = [{"label": _s(it.get("label"), 60), "value": _num(it.get("value"))}
                        for it in _items(block) if isinstance(it, dict) and _s(it.get("label")) and _num(it.get("value")) is not None]
    else:
        problems.append(f"{i}: unknown block type {kind!r}, use one of {', '.join(BLOCK_TYPES)}")
        return None
    if "items" in out and not out["items"]:
        problems.append(f"{i}: {kind} has no usable items")
        return None
    return out


def _debug(params) -> None:
    if os.environ.get("SB_GENUI_DEBUG") or (store_root().parent / "debug").exists():
        try:
            with open(store_root().parent / "debug.log", "a", encoding="utf-8") as f:
                f.write(json.dumps(params, ensure_ascii=False)[:4000] + "\n")
        except Exception:
            pass


def sb_board(params: dict, **kwargs) -> str:
    _debug(params)
    blocks = params.get("blocks")
    if isinstance(blocks, str):
        try:
            blocks = json.loads(blocks)
        except ValueError:
            return "Not drawn: blocks is not valid JSON."
    if not isinstance(blocks, list) or not blocks:
        return "Not drawn: give at least one block."
    problems: list[str] = []
    hosts = image_hosts()
    cleaned = [b for b in (clean_block(b, i, problems, hosts) for i, b in enumerate(blocks[:MAX_BLOCKS])) if b]
    if not cleaned:
        return "Not drawn: " + "; ".join(problems)
    board = {"title": _s(params.get("title"), 120), "blocks": cleaned}
    text = json.dumps(board, ensure_ascii=False)
    if len(text.encode()) > MAX_BYTES:
        return "Not drawn: board too big."
    key = str(kwargs.get("task_id") or kwargs.get("session_id") or "default")
    digest = hashlib.sha256(text.encode()).hexdigest()
    now = time.time()
    recent = [r for r in _RECENT.get(key, []) if now - r[0] < LOOP_WINDOW]
    same = [r for r in recent if r[1] == digest]
    if same or len(recent) >= MAX_DRAWS_IN_WINDOW:
        last_id = (same or recent)[-1][2]
        _RECENT[key] = recent
        return (f"Already drawn. Do not call sb_board again. Write your final reply now. "
                f'First line, exactly: ::sbui{{id="{last_id}"}} then one or two sentences.')
    board_id = str(uuid.uuid4())
    recent.append((now, digest, board_id))
    _RECENT[key] = recent
    root = store_root()
    root.mkdir(parents=True, exist_ok=True)
    tmp = root / f".{board_id}.tmp"
    tmp.write_text(text, encoding="utf-8")
    tmp.replace(root / f"{board_id}.json")
    note = (" Notes: " + "; ".join(problems)) if problems else ""
    return (f'Drawn. Put this line on its own line in your reply, exactly: ::sbui{{id="{board_id}"}} '
            f"Then add one or two sentences. Do not repeat the board as a table.{note}")


def load(board_id: str):
    try:
        uuid.UUID(board_id)
    except ValueError:
        return None
    path = store_root() / f"{board_id}.json"
    if not path.is_file():
        path = _legacy_root() / f"{board_id}.json"
    if not path.is_file():
        return None
    return json.loads(path.read_text(encoding="utf-8"))
