#!/usr/bin/env python3
"""Fetch delayed TSX quotes with timestamps.

Usage: python3 -I quotes.py SHOP CVE AC RY [^GSPTSE] [HSTR:V]   (TSX Venture tickers end in :V)
Primary: Yahoo Finance chart API (query1.finance.yahoo.com), ~15 min delayed, gives the quote time.
Cross-check: TMX Money GraphQL (app-money.tmx.com), TSX's own site.
Prints one line per ticker: ticker, Yahoo price, quote time (ET), TMX price.
"""
import json, sys, urllib.request
from datetime import datetime
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
UA = {"User-Agent": "Mozilla/5.0"}


def yahoo(sym):
    if sym.startswith("^"):
        ysym = sym
    elif sym.endswith(":V"):  # TSX Venture
        ysym = sym[:-2].replace(".", "-") + ".V"
    else:
        ysym = sym.replace(".", "-") + ".TO"
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(ysym) + "?interval=1d&range=5d"
    m = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=15))["chart"]["result"][0]["meta"]
    t = datetime.fromtimestamp(m["regularMarketTime"], ET)
    return m.get("regularMarketPrice"), t.strftime("%Y-%m-%d %H:%M ET")


def tmx(sym):
    if sym.startswith("^"):
        return None
    q = {"operationName": "getQuoteBySymbol", "variables": {"symbol": sym.replace(":V", ""), "locale": "en"},
         "query": "query getQuoteBySymbol($symbol: String, $locale: String) { getQuoteBySymbol(symbol: $symbol, locale: $locale) { price prevClose } }"}
    req = urllib.request.Request("https://app-money.tmx.com/graphql", data=json.dumps(q).encode(),
                                 headers={**UA, "Content-Type": "application/json", "Origin": "https://money.tmx.com", "Referer": "https://money.tmx.com/"})
    return json.load(urllib.request.urlopen(req, timeout=15))["data"]["getQuoteBySymbol"]["price"]


for s in sys.argv[1:]:
    try:
        p, t = yahoo(s)
    except Exception as e:
        p, t = None, f"yahoo error: {e}"
    try:
        x = tmx(s)
    except Exception as e:
        x = f"tmx error: {e}"
    extra = ""
    if s.endswith(":V") and isinstance(p, (int, float)):
        extra = f"\tventure: buy@{p * 1.01:.4f} sell@{p * 0.99:.4f} (last +/-1%, no free bid/ask feed)"
    print(f"{s}\tyahoo={p}\tat={t}\ttmx={x}{extra}")
