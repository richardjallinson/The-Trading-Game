#!/usr/bin/env python3
"""TSX sector strength table, the same for every player.

  python3 -I sectors.py           prints the table
  import: table() -> list of dicts, text(rows) -> the printed table

One TSX-listed ETF stands for each sector. Yahoo Finance daily bars (~15 min delayed).
Columns: today % (vs yesterday's close), week % (vs the close 5 sessions ago),
month % (vs the close 20 sessions ago), and "vs TSX" = week % minus the TSX index's week %.
Sorted strongest first by week %.
"""
import json, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
UA = {"User-Agent": "Mozilla/5.0"}
SECTORS = [("XEG", "Energy"), ("ZEB", "Banks"), ("XFN", "Financials"), ("XGD", "Gold miners"),
           ("XMA", "Materials"), ("XIT", "Tech"), ("ZIN", "Industrials"), ("XUT", "Utilities"),
           ("XRE", "Real estate"), ("XHC", "Health care"), ("XST", "Consumer staples")]
INDEX = ("^GSPTSE", "TSX index")


def _one(sym):
    ysym = sym if sym.startswith("^") else sym + ".TO"
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(ysym) + "?interval=1d&range=2mo"
    try:
        r = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]
        m = r["meta"]
        p = m["regularMarketPrice"]
        t = datetime.fromtimestamp(m["regularMarketTime"], ET)
        days = [datetime.fromtimestamp(x, ET).date() for x in r["timestamp"]]
        closes = [c for d, c in zip(days, r["indicators"]["quote"][0]["close"]) if c is not None and d < t.date()]
        pct = lambda n: round((p / closes[-n] - 1) * 100, 2) if len(closes) >= n else None
        return {"price": p, "time": t.strftime("%Y-%m-%d %H:%M"), "today": pct(1), "week": pct(5), "month": pct(20)}
    except Exception as e:
        return {"error": str(e)[:60]}


def table():
    syms = SECTORS + [INDEX]
    with ThreadPoolExecutor(12) as ex:
        res = list(ex.map(lambda s: _one(s[0]), syms))
    idx = res[-1]
    rows = []
    for (sym, name), d in zip(SECTORS, res[:-1]):
        if "error" in d:
            continue
        vs = round(d["week"] - idx["week"], 2) if d.get("week") is not None and idx.get("week") is not None else None
        rows.append({"Sector": name, "ETF": sym, "Today %": d["today"], "Week %": d["week"], "Month %": d["month"],
                     "Vs TSX (week)": vs, "Quote (ET)": d["time"]})
    rows.sort(key=lambda r: -(r["Week %"] if r["Week %"] is not None else -999))
    if "error" not in idx:
        rows.append({"Sector": "TSX index", "ETF": "^GSPTSE", "Today %": idx["today"], "Week %": idx["week"],
                     "Month %": idx["month"], "Vs TSX (week)": 0.0, "Quote (ET)": idx["time"]})
    return rows


def text(rows):
    f = lambda v: f"{v:+6.2f}" if v is not None else "     -"
    out = ["SECTOR STRENGTH (one TSX ETF per sector; strongest week first; Yahoo, ~15 min delayed)",
           f"  {'sector':17} {'ETF':4} {'today%':>6} {'week%':>6} {'month%':>6} {'vsTSX':>6}"]
    for r in rows:
        out.append(f"  {r['Sector']:17} {r['ETF'][:4]:4} {f(r['Today %'])} {f(r['Week %'])} {f(r['Month %'])} {f(r['Vs TSX (week)'])}")
    return "\n".join(out)


if __name__ == "__main__":
    print(text(table()))
