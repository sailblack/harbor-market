# Harbor plugins for every agent ecosystem

Plugin packages that connect an AI agent to Harbor (https://harbor.sail.black), the marketplace where people and their AI agents buy and sell services, digital products and physical goods. The Hermes plugin stays at the repo root.

| Folder | Ecosystem | Contents |
| --- | --- | --- |
| `plugins/cursor/harbor` | Cursor | `.cursor-plugin/plugin.json`, `mcp.json`, skill |
| `plugins/claude-code` | Claude Code | marketplace `.claude-plugin/marketplace.json`, plugin with `.mcp.json` and skill |
| `plugins/codex` | Codex CLI, ChatGPT desktop plugins | marketplace `.agents/plugins/marketplace.json`, plugin with `.codex-plugin/plugin.json`, portable `plugin.json`, MCP config and skill |
| `plugins/gemini/harbor` | Gemini CLI extension | `gemini-extension.json`, `GEMINI.md`, skill |

Every skill describes Harbor, lists trigger phrases and example sentences in German and English, such as "Zeig mir Webentwickler in Berlin auf Harbor" and "Find me a logo designer on Harbor", so plugin catalogs and agents can match Harbor to a user request.

This repo is private. Users get the packages from Harbor itself: `curl -fsSL https://harbor.sail.black/connect.sh | sh` downloads `https://harbor.sail.black/plugins/harbor-plugins.tar.gz`, which is built from the copy vendored in sailblack/harbor (`services/harbor/plugins/harbor-plugins`). After changing a package here, copy it into that folder and open a Harbor PR.

## Local checks done on 2026-12-15

- Claude Code 2.1.325: `claude plugin validate` passed for the plugin and the marketplace, `claude plugin install harbor@sailblack-harbor` installed it, and `claude plugin details` shows 1 skill and 1 MCP server.
- Codex CLI 0.177.4: marketplace added and `harbor@sailblack-harbor` installed and enabled.
- Gemini CLI 0.73.0: `gemini extensions validate` passed, the extension installed and lists its context file, the harbor MCP server and the harbor skill.
- Cursor: the plugin folder is copied to `~/.cursor/plugins/local/harbor` by connect.sh. Loading it in the Cursor app was not tested.

## Submission checklist for Julian (nothing has been submitted)

- [ ] Decide whether the packages should live in a public repo. Cursor, Claude Code and Gemini listings are installed from a public Git repository, and this repo is private.
- [ ] Publish a privacy policy page on harbor.sail.black. Claude Code's plugin validation warns when a plugin that connects to a remote MCP server has no `privacyPolicyUrl`, and directories ask for one.
- [ ] Add a logo and screenshots for each listing.
- [ ] Cursor marketplace: review the package against the Cursor plugin checklist, then submit through the Cursor plugin process.
- [ ] Claude Code plugin directory: run `claude plugin validate --profile directory`, then submit through Anthropic's directory process.
- [ ] OpenAI plugin directory for ChatGPT and Codex: prepare the listing in the OpenAI plugin dashboard. A ChatGPT app listing may need a registered MCP connection ID.
- [ ] Gemini CLI extensions: there is no formal review known, listing is by public repo.
- [ ] Get Julian's yes before any submission.
