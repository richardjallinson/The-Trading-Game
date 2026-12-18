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
# Wall Street tab (person approved Dec 18): its own strip in "us", led by S&P 500, Dow, Nasdaq. "indices" is unchanged.
US_INDICES = [("^GSPC", "S&P 500", "S&P 500"), ("^DJI", "Dow", "Dow"), ("^IXIC", "Nasdaq Composite", "Nasdaq"),
              ("^RUT", "Russell 2000", "Russell 2000"), ("^VIX", "VIX", "VIX"), ("^TNX", "US 10-year yield", "10-yr"),
              ("CL=F", "WTI", "WTI"), ("GC=F", "Gold", "Gold")]
CHART.update({"^IXIC": "$COMPQ", "^RUT": "$RUT", "^VIX": "$VIX", "^TNX": "$UST10Y"})
# NYSE/Nasdaq calendar (same dates as tools/referee.py US_HOLIDAYS). Regular session 9:30 AM-4:00 PM ET.
US_HOLIDAYS = {"2026-12-25": "Christmas", "2027-01-01": "New Year's Day", "2027-01-18": "Martin Luther King Jr. Day",
               "2027-02-15": "Presidents' Day", "2027-03-26": "Good Friday", "2027-05-31": "Memorial Day",
               "2027-06-18": "Juneteenth (observed)", "2027-07-05": "Independence Day (observed)", "2027-09-06": "Labor Day",
               "2027-11-25": "Thanksgiving", "2027-12-24": "Christmas (observed)"}
US_EARLY_CLOSE = {"2026-12-24": "13:00", "2027-11-26": "13:00"}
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


def us_market(now):
    """NYSE/Nasdaq status for the Wall Street tab: Open / Closed / Holiday, today's hours, next open."""
    from datetime import timedelta
    def hours(d):
        k = d.isoformat()
        if d.weekday() >= 5 or k in US_HOLIDAYS:
            return None
        return "09:30", US_EARLY_CLOSE.get(k, "16:00")
    today = now.date(); h = hours(today); hm = now.strftime("%H:%M")
    if h is None:
        status = "Holiday" if today.isoformat() in US_HOLIDAYS else "Closed"
    else:
        status = "Open" if h[0] <= hm < h[1] else "Closed"
    d = today if (h and hm < h[0]) else today + timedelta(days=1)
    while hours(d) is None:
        d += timedelta(days=1)
    return {"Exchange": "NYSE / Nasdaq", "Status": status, "Holiday": US_HOLIDAYS.get(today.isoformat()),
            "Today open (ET)": h[0] if h else None, "Today close (ET)": h[1] if h else None,
            "Early close": bool(h and h[1] != "16:00"), "Next open (ET)": f"{d.isoformat()}T09:30:00",
            "Holidays": [{"Date": k, "Name": v} for k, v in sorted(US_HOLIDAYS.items())],
            "Early closes": [{"Date": k, "Close (ET)": v} for k, v in sorted(US_EARLY_CLOSE.items())]}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "data", "indices.json")
    old = {}
    for p in (out, os.path.join(REPO, "data", "indices.json")):
        try:
            d0 = json.load(open(p, encoding="utf-8"))
            old = {i["Symbol"]: i for i in d0["indices"] + d0.get("us", [])}; break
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
    got = {r["Symbol"]: r for r in rows}
    us = []
    for sym, name, short in US_INDICES:
        try:
            us.append(dict(got[sym], Name=name, Short=short) if sym in got else one(sym, name, short))
        except Exception as e:
            print(f"  {sym}: {e}")
            if sym in old:
                us.append(old[sym])
    data = {"updated": iso(datetime.now(ET)), "indices": rows, "us": us, "us_market": us_market(datetime.now(ET)),
            "source": "Yahoo Finance (TSX about 15 min delayed)"}
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False); f.write("\n")
    print("Indices: " + ", ".join(f"{r['Short']} {r['Level']:,} ({r['Change %']:+.2f}%)" for r in rows if r.get("Change %") is not None))


if __name__ == "__main__":
    main()
