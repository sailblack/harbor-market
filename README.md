# sailblack-genui

Our own Hermes plugin for clean, aligned GenUI boards in Hermes Desktop and the Webapp.

- Agent half: `board.py` registers the `sb_board` tool. It validates blocks, keeps only https images from allowed hosts (default `harbor.sail.black`, `upload.wikimedia.org`), stores the board as `<uuid>.json` in `$HERMES_HOME/plugin-data/sailblack-genui/boards/` and returns a `::sbui{id="..."}` line.
- Backend: `dashboard/plugin_api.py` serves `/api/plugins/sailblack-genui/boards/<id>` and `/style`.
- Desktop half: `desktop/plugin.js` (plain ESM, no build) registers the `sbui` transcript directive and draws the board. Styles are in `desktop/board.css`.

Block types: heading, text, profile, kpis, list, images, tiles, table, bar_chart.

## Install into a Hermes home

    cp -r . $HERMES_HOME/plugins/sailblack-genui
    HERMES_HOME=... hermes plugins enable sailblack-genui

Then switch on the desktop half once in the Webapp under Capabilities, Plugins.
