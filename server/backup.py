#!/usr/bin/env python3
"""Daily backup of the online database. Runs on your own server.

Reads SUPABASE_URL and SUPABASE_SECRET_KEY from ~/.jewellery-backup and writes
~/jewellery-backups/DATE.json.gz. Keeps the newest 60 files.
"""
import datetime
import gzip
import json
import os
import pathlib
import sys
import urllib.request

HOME = pathlib.Path.home()
KEEP = 60
PAGE = 200

settings = dict(
    line.strip().split("=", 1)
    for line in (HOME / ".jewellery-backup").read_text().splitlines()
    if "=" in line
)
URL = settings["SUPABASE_URL"].rstrip("/")
KEY = settings["SUPABASE_SECRET_KEY"]


def read(table, order):
    rows = []
    while True:
        request = urllib.request.Request(
            f"{URL}/rest/v1/{table}?select=*&order={order}"
            f"&limit={PAGE}&offset={len(rows)}",
            headers={"apikey": KEY},
        )
        with urllib.request.urlopen(request, timeout=60) as reply:
            page = json.load(reply)
        rows += page
        if len(page) < PAGE:
            return rows


data = {"members": read("members", "user_id"), "docs": read("docs", "kind,id")}
if not data["docs"]:
    sys.exit("No records found, so no backup was written. Check the settings.")
folder = HOME / "jewellery-backups"
folder.mkdir(mode=0o700, exist_ok=True)
final = folder / f"{datetime.date.today()}.json.gz"
temp = final.with_suffix(".tmp")
with gzip.open(temp, "wt", encoding="utf-8") as out:
    json.dump(data, out, ensure_ascii=False)
os.chmod(temp, 0o600)
temp.replace(final)
for old in sorted(folder.glob("*.json.gz"))[:-KEEP]:
    old.unlink()
print(f"Saved {len(data['docs'])} records to {final}")
