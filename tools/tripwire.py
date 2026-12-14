#!/usr/bin/env python3
"""Owner's private 15-minute price tripwire (not part of the game; the bots don't use it).

Looks for a sudden move in a few markets over the last ~15-30 minutes. If one trips, it leaves a
short opaque comment on the mailbox pull request (repo variable WATCH_PR), which wakes the owner's
own reviewer. It writes nothing to the repo and prints only "tripped"/"quiet".
"""
import json, os, sys, time, urllib.request, urllib.parse
from datetime import datetime
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
UA = {"User-Agent": "Mozilla/5.0"}
# code: (yahoo symbol, % move in ~15 min, % move in ~30 min)
WATCH = {"CL": ("CL=F", 0.9, 1.3), "BZ": ("BZ=F", 0.9, 1.3), "NG": ("NG=F", 2.2, 3.2),
         "GC": ("GC=F", 0.5, 0.8), "SI": ("SI=F", 1.0, 1.6),
         "HU": ("HOU.TO", 2.0, 3.0), "HD": ("HOD.TO", 2.0, 3.0)}
QUIET_MIN = 60  # don't re-ping the same market+direction within this many minutes


def get(url, headers=UA, data=None, method=None):
    req = urllib.request.Request(url, headers=headers, data=data, method=method)
    return json.load(urllib.request.urlopen(req, timeout=20))


def moves(sym):
    r = get(f"https://query1.finance.yahoo.com/v8/finance/chart/{urllib.parse.quote(sym)}?interval=5m&range=1d")
    res = r["chart"]["result"][0]
    if time.time() - res["meta"]["regularMarketTime"] > 40 * 60:
        return None, None  # closed / stale
    c = [x for x in res["indicators"]["quote"][0]["close"] if x]
    if len(c) < 7:
        return None, None
    return (c[-1] - c[-4]) / c[-4] * 100, (c[-1] - c[-7]) / c[-7] * 100


def main():
    now = datetime.now(ET)
    if now.weekday() > 4 or not (8 <= now.hour < 18):
        print("quiet"); return
    trips = []
    for code, (sym, t15, t30) in WATCH.items():
        try:
            m15, m30 = moves(sym)
        except Exception:
            continue
        if m15 is None:
            continue
        if abs(m15) >= t15 or abs(m30) >= t30:
            trips.append(code + ("+" if (m30 if abs(m30) >= t30 else m15) > 0 else "-"))
    if not trips:
        print("quiet"); return
    repo, pr, tok = os.environ["GITHUB_REPOSITORY"], os.environ.get("WATCH_PR"), os.environ["GH_TOKEN"]
    if not pr:
        print("quiet"); return
    h = {"Authorization": f"Bearer {tok}", "Accept": "application/vnd.github+json", "User-Agent": "tripwire"}
    recent = get(f"https://api.github.com/repos/{repo}/issues/{pr}/comments?per_page=30&sort=created&direction=desc", h)
    seen = set()
    for cm in recent:
        t = datetime.fromisoformat(cm["created_at"].replace("Z", "+00:00")).timestamp()
        if time.time() - t < QUIET_MIN * 60:
            seen.update(cm["body"].split()[1:])
    new = [t for t in trips if t not in seen]
    if not new:
        print("quiet"); return
    body = "check " + " ".join(new)
    get(f"https://api.github.com/repos/{repo}/issues/{pr}/comments", h, json.dumps({"body": body}).encode(), "POST")
    print("tripped")


main()
