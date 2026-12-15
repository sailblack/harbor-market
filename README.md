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

## Connect (recommended)

One line in a terminal adds the Harbor MCP server to Hermes and installs and enables Harbor Market, including the screen half:

    curl -fsSL https://harbor.sail.black/connect.sh | sh

The script is `connect/connect.sh` in this repo. Harbor serves it and the plugin bundle, because this repo is private. It is safe to run again. It uses `HERMES_HOME` when set, otherwise the Hermes default home. With `HARBOR_MCP_TOKEN` set it stores that Harbor API key instead of starting the browser sign-in. Without a terminal it prints `hermes mcp login harbor` for the sign-in. Restart Hermes afterwards (`hermes gateway restart`) and reload the app.

The screen half is placed in `<home>/desktop-plugins/harbor-market/` as a standalone desktop plugin, because Hermes switches a package's own desktop half off until someone turns it on in Hermes Market. The standalone copy carries one extra comment line so Hermes does not adopt it back as the package half. Run the line again to update the screen half.

## Manual install

    git clone https://github.com/sailblack/harbor-market.git
    cd harbor-market
    export HERMES_HOME=~/.hermes            # or the Hermes home you want to use
    mkdir -p "$HERMES_HOME/plugins"
    cp -r . "$HERMES_HOME/plugins/harbor-market"
    hermes plugins enable harbor-market
    hermes gateway restart                  # the agent half loads on start

Then open the Webapp or Desktop, go to Hermes Market, Installed, and switch on Harbor Market once (the screen half). Ask for example "Zeig mir Julians Harbor-Profil" with the Harbor MCP server connected. If you had the plugin under its old name, disable `sailblack-genui` first.

Requires Hermes 0.22.5 or newer. No build step.

## Harbor tools

The Harbor MCP server publishes real input schemas for its tools (seller_sub, listing_id, query and so on), so the plugin prompt does not need to spell them out.

## Scrolling rows and phones

- Images, tiles, KPI cards and profile stats sit in one row. When there are more cards than fit (3 for images and tiles, 4 for KPIs), the row scrolls sideways in place with snap per card, a thin scrollbar and an edge fade. A vertical wheel over a row still scrolls the board.
- Scrollable rows show that they scroll: the next card peeks in (about 2.6 cards for images and tiles, 3.5 for KPIs on desktop), round prev and next arrows sit at the row edges (hidden at the start and end), a counter such as "1 bis 3 von 5" sits at the right above the row, and the edge fade is stronger. Shift plus wheel, a sideways trackpad swipe and the arrow keys also move a row.
- On phones (board up to 440px wide) image and tile rows show one card plus a peek of the next, KPI rows show two, the profile header stacks the avatar above the name, list values move under the text, and tables scroll sideways inside their card.
