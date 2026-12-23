#!/usr/bin/env python3
"""Refresh games-seed.json.gz, the offline copy of Discord's game list bundled with the app."""

import gzip
import json
import os
import re
import urllib.request

URL = "https://discord.com/api/v9/applications/detectable"
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "games-seed.json.gz")


def normalize(name):
    return re.sub(r"[^a-z0-9]", "", name.lower())


# Same format as GameList in app/matcher.swift.
exes, names, skus = [], [], {}
req = urllib.request.Request(URL, headers={"User-Agent": "CrossPresence"})
with urllib.request.urlopen(req, timeout=60) as resp:
    apps = json.load(resp)
for app in apps:
    ref = [app["id"], app["name"]]
    names += [[normalize(n)] + ref for n in [app["name"]] + (app.get("aliases") or []) if normalize(n)]
    for sku in app.get("third_party_skus") or []:
        if sku.get("distributor") in ("steam", "epic", "gog") and sku.get("id"):
            skus.setdefault(f"{sku['distributor']}:{sku['id'].lower()}", ref)
    for exe in app.get("executables") or []:
        if exe.get("os") == "win32" and not exe.get("is_launcher") and exe.get("name"):
            exes.append([exe["name"].lower().replace("\\", "/"), exe.get("arguments") or ""] + ref)

with gzip.open(OUT, "wt", compresslevel=9) as f:
    json.dump({"exes": exes, "names": names, "skus": skus}, f, separators=(",", ":"))
print(f"wrote {OUT}: {len(skus)} store IDs, {len(names)} names, {len(exes)} exes")
