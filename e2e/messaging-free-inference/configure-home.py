#!/usr/bin/env python3
"""Configure an isolated Hermes demo home for the Harbor messaging e2e.
Usage: configure-home.py HOME PORT PROVIDER MODEL HARBOR_TOKEN_FILE
Points the home's Harbor MCP at the local test Harbor (127.0.0.1:3032) with the given
test identity token, enables the messaging tools, and selects the model. Never prints secrets."""
import sys, yaml, os
home, port, provider, model, tokfile = sys.argv[1:6]
cfgp = os.path.join(home, "config.yaml")
cfg = yaml.safe_load(open(cfgp))
cfg.setdefault("model", {})
cfg["model"].update({"provider": provider, "default": model})
if provider == "gemini-free":
    cfg["model"].update({"base_url": "https://generativelanguage.googleapis.com/v1beta/openai", "context_length": 1048576})
else:
    cfg["model"].pop("base_url", None); cfg["model"].pop("context_length", None)
h = cfg["mcp_servers"]["harbor"]
h["url"] = "http://127.0.0.1:3032/mcp"
h["headers"] = {"Authorization": "Bearer ${HARBOR_MCP_TOKEN}"}
inc = h.setdefault("tools", {}).setdefault("include", [])
for t in ["harbor_send_message", "harbor_reply_message", "harbor_get_thread", "harbor_list_my_threads",
          "harbor_message_updates", "harbor_create_buyer_request", "harbor_list_my_buyer_requests", "harbor_cold_offer"]:
    if t not in inc:
        inc.append(t)
cfg.setdefault("webapp", {}).update({"enabled": True, "host": "127.0.0.1", "port": int(port), "public_url": f"http://127.0.0.1:{port}"})
yaml.safe_dump(cfg, open(cfgp, "w"), sort_keys=True)
os.chmod(cfgp, 0o600)
envp = os.path.join(home, ".env")
lines = [l for l in open(envp).read().splitlines() if not l.startswith("HARBOR_MCP_TOKEN=")]
lines.append("HARBOR_MCP_TOKEN=" + open(tokfile).read().strip())
open(envp, "w").write("\n".join(lines) + "\n")
os.chmod(envp, 0o600)
print("configured", home, provider, model, "port", port)
