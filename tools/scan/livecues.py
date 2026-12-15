#!/usr/bin/env python3
"""Near-live stock-market cues, the same for every player: US stock futures, the VIX and the TSX indexes.

  python3 -I livecues.py        prints the block;  import: rows() -> list of dicts, text(rows)

Yahoo Finance 1-minute data (futures ~10 min delayed, VIX ~15, TSX ~15). CONTEXT ONLY: never a trade price.
Day % is against the previous session's close/settle. Useful before betting on CNDU/CNDD (TSX 60) or SPXU/SPXD (S&P 500).
"""
import json, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
UA = {"User-Agent": "Mozilla/5.0"}
CUES = [("ES=F", "S&P 500 futures"), ("NQ=F", "Nasdaq 100 futures"), ("YM=F", "Dow futures"),
        ("^VIX", "VIX (fear index)"), ("^GSPTSE", "TSX Composite"), ("^TX60", "S&P/TSX 60"), ("CL=F", "WTI oil")]


def _one(sym):
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(sym) + "?interval=1m&range=1d"
    try:
        m = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=15))["chart"]["result"][0]["meta"]
        p, prev = m["regularMarketPrice"], m.get("chartPreviousClose") or m.get("previousClose")
        return {"price": p, "day": round((p / prev - 1) * 100, 2) if prev else None,
                "time": datetime.fromtimestamp(m["regularMarketTime"], ET).strftime("%Y-%m-%d %H:%M")}
    except Exception as e:
        return {"error": str(e)[:50]}


def rows():
    with ThreadPoolExecutor(8) as ex:
        res = list(ex.map(lambda c: _one(c[0]), CUES))
    return [{"Cue": name, "Symbol": sym, "Price": r["price"], "Day %": r["day"], "Time (ET)": r["time"]}
            for (sym, name), r in zip(CUES, res) if "error" not in r]


def text(rs):
    out = ["LIVE MARKET CUES (Yahoo 1-minute data, futures ~10 min delayed; context only, never a trade price)"]
    for r in rs:
        d = f"{r['Day %']:+.2f}%" if r["Day %"] is not None else "-"
        out.append(f"  {r['Cue']:20} {r['Price']:>10.2f}  day {d:>7}  ({r['Time (ET)'][11:]} ET)")
    return "\n".join(out)


if __name__ == "__main__":
    print(text(rows()))
