# Harbor Market

Hermes plugin that draws clean, aligned boards (profiles, listings, figures, tables, charts) inside Hermes Desktop and Webapp replies. Display name: **Harbor Market**. Plugin id: `harbor-market`.

- Agent half: `board.py` registers the `sb_board` tool. It validates blocks, keeps only https images from allowed hosts (default `harbor.sail.black`, `upload.wikimedia.org`), stores the board as `<uuid>.json` in `$HERMES_HOME/plugin-data/harbor-market/boards/` and returns a `::sbui{id="..."}` line.
- Backend: `dashboard/plugin_api.py` serves `/api/plugins/harbor-market/boards/<id>` and `/style`.
- Desktop half: `desktop/plugin.js` (plain ESM, no build) registers the `sbui` transcript directive and draws the board. Styles are in `desktop/board.css`.

Block types: heading, text, profile, kpis, list, images, tiles, table, bar_chart.

## Naming decisions

The plugin was first called `sailblack-genui`. It is now `harbor-market` everywhere a user or an operator sees it: plugin id, label, install folder, toolset, API path, board store path.

Two internal names are kept on purpose:

- The tool name `sb_board` and the transcript marker `::sbui{id="..."}`. Existing chats contain `::sbui` lines, and a renamed marker would stop rendering them. Models also already call `sb_board`. Neither name is shown to users.
- Boards stored under `plugin-data/sailblack-genui/boards` are copied to `plugin-data/harbor-market/boards` on first use and the old folder is still read as a fallback, so old boards keep rendering.

## Install into a Hermes home

    cp -r . $HERMES_HOME/plugins/harbor-market
    HERMES_HOME=... hermes plugins enable harbor-market

Then switch on the desktop half once in the Webapp under Capabilities, Plugins. If you had the plugin under its old name, disable `sailblack-genui` first.

## Harbor tools

The Harbor MCP server publishes real input schemas for its tools (seller_sub, listing_id, query and so on), so the plugin prompt does not need to spell them out.
