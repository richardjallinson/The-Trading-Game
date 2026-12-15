#!/usr/bin/env python3
"""Hourly sweep for the Trading Game: market drivers + every watchlist ticker.

Usage: python3 -I scan.py [--hold=SHOP:18,CVE:80,AC:110] [--value=10066] [extra tickers...]
  --hold = your holdings (ticker:shares) for the risk section; --value = account value. TG_ROUND_END env = last day (default 2026-12-24).
Reads watchlist.txt next to this script. Yahoo Finance chart API (~15 min delayed for TSX).
Sections: market drivers (oil, gold, CAD, US futures...), top/bottom movers, unusual volume,
momentum leaders, then the full table. Confirm any trade price with quotes.py (adds TMX) first.

Columns: day% = vs previous close; 5d%/20d% = vs close 5/20 sessions ago;
vsMA20 = % above/below 20-day average; RVOL = today's volume / 20-day average volume,
scaled for how much of the session has passed (6.5 h); hi52 = % below 52-week high;
mom = momentum score = 5d% + 0.5*20d% + vsMA20 (only meaningful as a ranking);
RSI = 14-day RSI (Wilder); MACDh = MACD(12,26,9) histogram as % of price; trend = price vs 50/200-day MA,
GOLDEN/DEATH = 50-day crossed above/below 200-day in the last 5 sessions. Same indicators StockCharts shows.
"""
import json, sys, os, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, time as dtime
from zoneinfo import ZoneInfo

import importlib.util
ET = ZoneInfo("America/Toronto")
_spec = importlib.util.spec_from_file_location("tg_patterns", os.path.join(os.path.dirname(os.path.abspath(__file__)), "patterns.py"))
patterns = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(patterns)
_spec2 = importlib.util.spec_from_file_location("tg_sectors", os.path.join(os.path.dirname(os.path.abspath(__file__)), "sectors.py"))
sectors = importlib.util.module_from_spec(_spec2); _spec2.loader.exec_module(sectors)
_spec3 = importlib.util.spec_from_file_location("tg_livecues", os.path.join(os.path.dirname(os.path.abspath(__file__)), "livecues.py"))
livecues = importlib.util.module_from_spec(_spec3); _spec3.loader.exec_module(livecues)
UA = {"User-Agent": "Mozilla/5.0"}
here = os.path.dirname(os.path.abspath(__file__))
tickers = []
for line in open(os.path.join(here, "watchlist.txt")):
    if not line.startswith("#"):
        tickers += line.split()
HOLD, VALUE, extra = {}, 10000.0, []
for a in sys.argv[1:]:
    if a.startswith("--hold="):
        HOLD = {k: float(v) for k, v in (x.split(":") for x in a[7:].split(",") if x)}
    elif a.startswith("--value="):
        VALUE = float(a[8:])
    else:
        extra.append(a)
tickers += [t for t in extra + list(HOLD) if t not in tickers]
ROUND_END = os.environ.get("TG_ROUND_END", "2026-12-24")

DRIVERS = [("CL=F", "WTI oil"), ("BZ=F", "Brent oil"), ("NG=F", "Nat gas"), ("GC=F", "Gold"),
           ("SI=F", "Silver"), ("HG=F", "Copper"), ("CADUSD=X", "CAD in USD"), ("ES=F", "S&P 500 fut"),
           ("NQ=F", "Nasdaq fut"), ("^VIX", "VIX fear"), ("^TNX", "US 10y yield"), ("^GSPTSE", "TSX index")]


def fetch(ysym):
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(ysym) + "?interval=1d&range=1y"
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]


def ysym(sym):
    """TSX tickers as-is (CCL.B), TSX Venture tickers end in :V (HSTR:V)."""
    if sym.endswith(":V"):
        return sym[:-2].replace(".", "-") + ".V"
    return sym.replace(".", "-") + ".TO"


def tmx_div(sym):
    q = {"operationName": "getQuoteBySymbol", "variables": {"symbol": sym.replace(":V", ""), "locale": "en"},
         "query": "query getQuoteBySymbol($symbol: String, $locale: String) { getQuoteBySymbol(symbol: $symbol, locale: $locale) { dividendAmount dividendFrequency exDividendDate dividendPayDate } }"}
    try:
        req = urllib.request.Request("https://app-money.tmx.com/graphql", data=json.dumps(q).encode(),
                                     headers={**UA, "Content-Type": "application/json", "Origin": "https://money.tmx.com", "Referer": "https://money.tmx.com/"})
        return json.load(urllib.request.urlopen(req, timeout=15))["data"]["getQuoteBySymbol"] or {}
    except Exception:
        return {}


def analyse(sym, ysym):
    try:
        r = fetch(ysym)
        m = r["meta"]
        p = m["regularMarketPrice"]
        t = datetime.fromtimestamp(m["regularMarketTime"], ET)
        if (datetime.now(ET) - t).days > 5:
            return {"sym": sym, "err": f"stale quote from {t:%Y-%m-%d} (delisted or moved exchange?)"}
        q = r["indicators"]["quote"][0]
        days = [datetime.fromtimestamp(x, ET).date() for x in r["timestamp"]]
        hist = [(d, c, v) for d, c, v in zip(days, q["close"], q["volume"]) if c is not None]
        past = [h for h in hist if h[0] < t.date()]          # completed sessions before the quote's day
        today = [h for h in hist if h[0] == t.date()]
        closes = [c for _, c, _ in past]
        prev = closes[-1] if closes else None
        pct = lambda n: (p / closes[-n] - 1) * 100 if len(closes) >= n else None
        ma20 = sum(closes[-20:]) / 20 if len(closes) >= 20 else None
        vols = [v for _, _, v in past[-20:] if v]
        rvol = None
        if vols and today and today[0][2]:
            o, c = dtime(9, 30), dtime(16, 0)
            now = t.time()
            frac = 1.0 if now >= c else max(((now.hour * 60 + now.minute) - 570) / 390, 0.05)
            rvol = today[0][2] / (sum(vols) / len(vols)) / frac
        hi = max([c for _, c, _ in hist] + [p])
        d = {"sym": sym, "p": p, "t": t.strftime("%m-%d %H:%M"),
             "day": (p / prev - 1) * 100 if prev else None, "d5": pct(5), "d20": pct(20),
             "ma": (p / ma20 - 1) * 100 if ma20 else None, "rvol": rvol, "hi": (p / hi - 1) * 100}
        vv20 = [(c_ or 0) * (v_ or 0) for _, c_, v_ in past[-20:]]
        d["dollar_vol"] = sum(vv20) / len(vv20) if vv20 else 0
        hl = [(hh, ll, cc) for hh, ll, cc in zip(q["high"], q["low"], q["close"]) if None not in (hh, ll, cc)]
        trs = [max(hl[i][0] - hl[i][1], abs(hl[i][0] - hl[i - 1][2]), abs(hl[i][1] - hl[i - 1][2])) for i in range(1, len(hl))]
        d["atr"] = sum(trs[-14:]) / 14 if len(trs) >= 14 else None
        ye = [c for dd, c, _ in past if dd.year < t.date().year]
        d["ytd"] = (p / ye[-1] - 1) * 100 if ye else None
        bars = [(hh, ll, cc, vv) for hh, ll, cc, vv in zip(q["high"], q["low"], q["close"], q["volume"]) if None not in (hh, ll, cc)]
        try:
            d["pat"] = patterns.detect([b[0] for b in bars], [b[1] for b in bars], [b[2] for b in bars], [b[3] or 0 for b in bars], p)
        except Exception as e:
            d["pat"] = [f"pattern error {e}"]
        d["mom"] = (d["d5"] or 0) + 0.5 * (d["d20"] or 0) + (d["ma"] or 0)
        cl = closes + [p]                                   # include the live price
        d["rsi"] = rsi(cl)
        d["macd"] = macd_hist(cl)
        ma50 = sum(cl[-50:]) / 50 if len(cl) >= 50 else None
        ma200 = sum(cl[-200:]) / 200 if len(cl) >= 200 else None
        d["trend"] = ("" if ma50 is None else ("50+" if p > ma50 else "50-")) + ("" if ma200 is None else ("/200+" if p > ma200 else "/200-"))
        if ma50 and ma200 and len(cl) >= 206:
            o50, o200 = sum(cl[-55:-5]) / 50, sum(cl[-205:-5]) / 200
            if o50 <= o200 and ma50 > ma200: d["trend"] += " GOLDEN"
            if o50 >= o200 and ma50 < ma200: d["trend"] += " DEATH"
        return d
    except Exception as e:
        return {"sym": sym, "err": str(e)[:60]}


def rsi(c, n=14):
    if len(c) <= n: return None
    g = l = 0.0
    for i in range(1, n + 1):
        ch = c[i] - c[i - 1]; g += max(ch, 0); l += max(-ch, 0)
    g /= n; l /= n
    for i in range(n + 1, len(c)):
        ch = c[i] - c[i - 1]
        g = (g * (n - 1) + max(ch, 0)) / n; l = (l * (n - 1) + max(-ch, 0)) / n
    return 100.0 if l == 0 else 100 - 100 / (1 + g / l)


def ema(c, n):
    k, e, out = 2 / (n + 1), c[0], []
    for x in c:
        e = x * k + e * (1 - k); out.append(e)
    return out


def macd_hist(c):
    """MACD(12,26,9) histogram as % of price: >0 = bullish momentum, sign flip = crossover."""
    if len(c) < 35: return None
    m = [a - b for a, b in zip(ema(c, 12), ema(c, 26))]
    return (m[-1] - ema(m, 9)[-1]) / c[-1] * 100


f = lambda v, w=6, dp=1: (f"{v:{w}.{dp}f}" if v is not None else " " * (w - 1) + "-")


def line(d):
    return (f"{d['sym']:7} {d['p']:9.2f} {f(d['day'])} {f(d['d5'])} {f(d['d20'])} {f(d['ma'])} "
            f"{f(d['rvol'], 5)} {f(d['hi'])} {f(d['mom'])} {f(d.get('rsi'), 4, 0)} {f(d.get('macd'), 6, 2)}  {d.get('trend', ''):17} {d['t']}")


HDR = f"{'ticker':7} {'price':>9} {'day%':>6} {'5d%':>6} {'20d%':>6} {'vsMA20':>6} {'RVOL':>5} {'hi52':>6} {'mom':>6} {'RSI':>4} {'MACDh':>6}  {'trend(50/200MA)':17} quote(ET)"

with ThreadPoolExecutor(16) as ex:
    drv = list(ex.map(lambda a: (a[1], analyse(a[0], a[0])), DRIVERS))
    rows = list(ex.map(lambda s: analyse(s, ysym(s)), tickers))

    divs = dict(zip(tickers, ex.map(tmx_div, tickers)))
tsx = dict(drv)["TSX index"]
for d in rows:
    if "err" not in d:
        d["rs"] = (d["d20"] - tsx["d20"]) if d.get("d20") is not None and tsx.get("d20") is not None else None
now = datetime.now(ET).strftime("%Y-%m-%d %H:%M ET")
print(f"== Trading Game sweep, run {now}. Yahoo Finance, ~15 min delayed ==\n\nMARKET DRIVERS")
for name, d in drv:
    if "err" in d:
        print(f"  {name:13} FAILED {d['err']}")
    else:
        print(f"  {name:13} {d['p']:10.4g}  day {f(d['day'])}%  5d {f(d['d5'])}%  ({d['t']})")

try:
    print("\n" + livecues.text(livecues.rows()))
except Exception as e:
    print(f"\nLIVE MARKET CUES failed: {e}")
try:
    print("\n" + sectors.text(sectors.table()))
except Exception as e:
    print(f"\nSECTOR STRENGTH failed: {e}")

ok = [d for d in rows if "err" not in d and d["day"] is not None]
by = lambda k, rev=True, n=10, flt=lambda d: True: sorted([d for d in ok if d[k] is not None and flt(d)], key=lambda d: d[k], reverse=rev)[:n]
for title, lst in [("TOP MOVERS TODAY", by("day")), ("BOTTOM MOVERS TODAY", by("day", False)),
                   ("UNUSUAL VOLUME (RVOL >= 1.5)", by("rvol", flt=lambda d: d["rvol"] >= 1.5)),
                   ("MOMENTUM LEADERS (above MA20, within 5% of 52w high)", by("mom", flt=lambda d: (d["ma"] or -1) > 0 and d["hi"] > -5)),
                   ("OVERSOLD (RSI < 30)", by("rsi", False, flt=lambda d: d.get("rsi") is not None and d["rsi"] < 30)),
                   ("OVERBOUGHT (RSI > 70)", by("rsi", flt=lambda d: d.get("rsi") is not None and d["rsi"] > 70)),
                   ("NEW GOLDEN / DEATH CROSSES (50 vs 200-day MA, last 5 sessions)", [d for d in ok if "GOLDEN" in d.get("trend", "") or "DEATH" in d.get("trend", "")]),
                   ("BEATEN DOWN, TURNING UP (5d% > 0, 20d% < -5)", by("d5", flt=lambda d: (d["d20"] or 0) < -5 and (d["d5"] or 0) > 0))]:
    print(f"\n{title}\n{HDR}")
    for d in lst:
        print(line(d))
today = datetime.now(ET).date().isoformat()
print(f"\nEX-DIVIDEND DATES TODAY..{ROUND_END} (own it at the close the day BEFORE the ex-date to get the dividend; TMX Money)")
for sym in sorted(tickers, key=lambda s_: (divs.get(s_, {}).get("exDividendDate") or "9")):
    dv = divs.get(sym, {})
    ex_ = (dv.get("exDividendDate") or "")[:10]
    if ex_ and today <= ex_ <= ROUND_END:
        pr = next((d["p"] for d in rows if d["sym"] == sym and "p" in d), None)
        yld = f"{dv['dividendAmount'] / pr * 100:.2f}% of price" if pr and dv.get("dividendAmount") else ""
        print(f"  {sym:7} ex {ex_}  ${dv.get('dividendAmount')} ({dv.get('dividendFrequency')}) {yld}  pay {dv.get('dividendPayDate')}{'  << HELD' if sym in HOLD else ''}")

print("\nTAX-LOSS BOUNCE CANDIDATES (YTD <= -15%, turning up: 5d% > 0 or MACDh > 0; strongest in late Dec)")
for d in sorted([d for d in ok if (d.get("ytd") or 0) <= -15 and ((d["d5"] or 0) > 0 or (d.get("macd") or 0) > 0)], key=lambda d: d["ytd"])[:12]:
    print(f"  {d['sym']:7} {d['p']:9.2f}  YTD {d['ytd']:6.1f}%  5d {f(d['d5'])}%  RSI {f(d.get('rsi'), 4, 0)}  MACDh {f(d.get('macd'), 6, 2)}")

print(f"\nRELATIVE STRENGTH vs TSX over 20 sessions (TSX 20d {f(tsx.get('d20'))}%)")
SECTOR = {"XFN": "Financials", "ZEB": "Banks", "XEG": "Energy", "XGD": "Gold miners", "XMA": "Materials", "XIT": "Tech",
          "XRE": "Real estate", "XUT": "Utilities", "XHC": "Health care", "ZIN": "Industrials", "VFV": "US S&P 500", "XQQ": "Nasdaq 100",
          "XEF": "Intl developed", "XEC": "Emerging", "CGL.C": "Gold bullion", "XBB": "Bonds"}
secs = sorted([d for d in ok if d["sym"] in SECTOR and d.get("rs") is not None], key=lambda d: -d["rs"])
print("  Sectors: " + ", ".join(f"{SECTOR[d['sym']]} {d['rs']:+.1f}" for d in secs))
rs = sorted([d for d in ok if d.get("rs") is not None and d["sym"] not in SECTOR], key=lambda d: -d["rs"])
print("  Leaders: " + ", ".join(f"{d['sym']} {d['rs']:+.1f}" for d in rs[:10]))
print("  Laggards: " + ", ".join(f"{d['sym']} {d['rs']:+.1f}" for d in rs[-10:]))

print(f"\nRISK RULES (account ~${VALUE:,.0f}; stop = price - 2x ATR14; size so a stop-out costs <= 1.5% of account; cap 35% per name)")
def risk_line(d, held=None):
    if not d.get("atr"):
        return
    stop = d["p"] - 2 * d["atr"]
    size = min(VALUE * 0.015 / (2 * d["atr"]), VALUE * 0.35 / d["p"])
    extra_ = ""
    if held is not None:
        extra_ = f"  hold {held:g} (${held * d['p']:,.0f}, {held * d['p'] / VALUE * 100:.0f}% of acct); risk to stop ${held * 2 * d['atr']:,.0f}"
        if held > size * 1.25:
            extra_ += "  << OVERSIZED"
    print(f"  {d['sym']:7} {d['p']:9.2f}  ATR {d['atr']:.2f} ({d['atr'] / d['p'] * 100:.1f}%/day)  stop {stop:.2f}  max shares {size:.0f}{extra_}")
for sym, sh in HOLD.items():
    dd = next((d for d in ok if d["sym"] == sym), None)
    if dd:
        risk_line(dd, sh)
print("  Top momentum candidates:")
for dd in by("mom", n=5, flt=lambda d: d["sym"] not in HOLD):
    risk_line(dd)

vent = [d for d in ok if d["sym"].endswith(":V")]
if vent:
    print("\nTSX VENTURE (allowed from Dec 14: 20-day avg >= C$100,000 traded/day and price >= C$0.10; buys at ask / sells at bid,"
          " or last +1% / -1% when no bid/ask is shown; max 25% of account per Venture stock)")
    for d in sorted(vent, key=lambda d: -(d["day"] or 0)):
        ok_ = d["dollar_vol"] >= 100000 and d["p"] >= 0.10
        print(f"  {d['sym']:8} {d['p']:8.3f}  day {f(d['day'])}%  5d {f(d['d5'])}%  C${d['dollar_vol']:,.0f}/day  RSI {f(d.get('rsi'), 4, 0)}  "
              f"{'ELIGIBLE' if ok_ else 'NOT ELIGIBLE (liquidity/price)'}  buy@{d['p'] * 1.01:.3f} sell@{d['p'] * 0.99:.3f}  max ${VALUE * 0.25:,.0f}")

print("\nCHART PATTERNS (heuristic; one input among many; 'vol Nx' = breakout on heavy volume)")
for d in sorted([d for d in ok if d.get("pat")], key=lambda d: d["sym"]):
    print(f"  {d['sym']:7} {d['p']:9.2f}  " + "; ".join(d["pat"]))
print(f"\nALL {len(ok)} TICKERS (by day%)\n{HDR}")
for d in sorted(ok, key=lambda d: -d["day"]):
    print(line(d))
for d in rows:
    if "err" in d or d.get("day") is None:
        print(f"FAILED {d['sym']}: {d.get('err', 'no previous close')}")
