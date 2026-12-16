#!/usr/bin/env python3
# Dump marketplace threads and messages from the local test Harbor store.
import json, os
d = json.load(open(os.path.join(os.environ.get("HARBOR_E2E_DIR", "/workspace/harbor-messaging-e2e"), "data/harbor-store.json")))
names = {u["librebaseSub"]: u.get("displayName") for u in d["users"]}
for t in d.get("marketplaceThreads", []):
    print(f"THREAD {t['id']} buyer={names.get(t['buyerSub'])} seller={names.get(t['sellerSub'])} listing={t.get('listingId')}")
    for m in d.get("marketplaceMessages", []):
        if m["threadId"] == t["id"]:
            print(f"   [{m.get('createdAt')}] {str(m.get('direction')) + '/' + str(m.get('kind'))}: {m.get('bodyText')}")
