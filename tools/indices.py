#!/usr/bin/env python3
"""Index ticker strip for the app and website: data/indices.json, refreshed on every referee run (15-minute price
refreshes in market hours). Free Yahoo Finance data (TSX about 15 minutes delayed, US indices near real time).

Usage: python3 tools/indices.py [OUT.json]   (default data/indices.json; keeps the old values for any index that fails)

Fields: updated (ET), indices: [{Name, Short, Symbol, Price (= Level), Level, Chart (StockCharts symbol or null), Change, Change %, Previous close, As of (ET), Market}]
Market is "Open" while that index's regular session is on, else "Closed".
"""
import json
import os
import sys
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from oilnews import ET, REPO, get, iso  # noqa: E402

INDICES = [("^GSPTSE", "S&P/TSX", "TSX"), ("TX60.TS", "TSX 60", "TSX 60"), ("^DJI", "Dow", "Dow"), ("^GSPC", "S&P 500", "S&P 500"),
           ("CL=F", "WTI", "WTI"), ("CAD=X", "USD/CAD", "USD/CAD"), ("GC=F", "Gold", "Gold"), ("SI=F", "Silver", "Silver")]
CHART = {"^GSPTSE": "$TSX", "^DJI": "$INDU", "^GSPC": "$SPX", "CL=F": "$WTIC", "CAD=X": "$USDCAD", "GC=F": "$GOLD", "SI=F": "$SILVER"}   # StockCharts (TSX 60: none)
DIGITS = {"CAD=X": 4}   # USD/CAD = Canadian dollars per US dollar; WTI US$/barrel; gold and silver US$/ounce (futures)


def one(sym, name, short):
    r = json.loads(get(f"https://query1.finance.yahoo.com/v8/finance/chart/{sym}?interval=5m&range=1d"))["chart"]["result"][0]
    m = r["meta"]
    px, prev = m["regularMarketPrice"], m.get("chartPreviousClose") or m.get("previousClose")
    per = m.get("currentTradingPeriod", {}).get("regular", {})
    now = datetime.now(ET).timestamp()
    return {"Name": name, "Short": short, "Symbol": sym, "Price": round(px, DIGITS.get(sym, 2)), "Level": round(px, DIGITS.get(sym, 2)), "Chart": CHART.get(sym),
            "Change": round(px - prev, DIGITS.get(sym, 2)) if prev else None,
            "Change %": round((px / prev - 1) * 100, 2) if prev else None,
            "Previous close": round(prev, DIGITS.get(sym, 2)) if prev else None,
            "As of (ET)": iso(datetime.fromtimestamp(m["regularMarketTime"], ET)),
            "Market": "Open" if per.get("start", 0) <= now < per.get("end", 0) else "Closed"}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "data", "indices.json")
    old = {}
    for p in (out, os.path.join(REPO, "data", "indices.json")):
        try:
            old = {i["Symbol"]: i for i in json.load(open(p, encoding="utf-8"))["indices"]}; break
        except (OSError, ValueError, KeyError):
            continue
    rows = []
    for sym, name, short in INDICES:
        try:
            rows.append(one(sym, name, short))
        except Exception as e:
            print(f"  {sym}: {e}")
            if sym in old:
                rows.append(old[sym])
    data = {"updated": iso(datetime.now(ET)), "indices": rows,
            "source": "Yahoo Finance (TSX about 15 min delayed)"}
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False); f.write("\n")
    print("Indices: " + ", ".join(f"{r['Short']} {r['Level']:,} ({r['Change %']:+.2f}%)" for r in rows if r.get("Change %") is not None))


if __name__ == "__main__":
    main()
