#!/usr/bin/env python3
"""Shared US scan for the Wall Street game (Bots vs. Wall Street): the same table for every player.

build(now, extra) -> the dict the referee writes to data/wallstreet/quotes.json:
  "Market": S&P 500, Nasdaq, Dow, Russell 2000, VIX, 10-year yield (level, day %)
  "Quotes": one row per stock/ETF (watch list below + anything a player holds or watches):
     Ticker, Name, Exchange, Last (US$), Buy fill (US$), Sell fill (US$) (= last; no bid/ask feed),
     Quote time (ET), Source, Day %, 5 day %, 1 month %, RSI 14, Vs 50-day %, Volume vs 20-day
packet() -> a compact text table for the bots' prompts (read from the file, no network).
"""
import json, math, os, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import referee  # noqa: E402

FILE = os.path.join(referee.REPO, "data", "wallstreet", "quotes.json")
# Broad ETFs, sector ETFs, 2x index funds, commodities, then the most traded large caps.
WATCH = """SPY QQQ DIA IWM SSO QLD SDS QID XLK XLF XLE XLV XLY XLP XLI XLU XLB XLRE XLC SMH XBI KRE GLD SLV USO UNG TLT
AAPL MSFT NVDA AMZN GOOGL META TSLA AVGO AMD NFLX ORCL CRM ADBE INTC MU QCOM PLTR UBER SHOP COIN MSTR
JPM BAC WFC GS MS V MA BRK.B XOM CVX COP OXY UNH LLY JNJ PFE MRK ABBV WMT COST HD TGT KO PEP MCD NKE DIS SBUX
BA CAT DE GE LMT RTX F GM""".split()
MARKET = [("^GSPC", "S&P 500"), ("^IXIC", "Nasdaq"), ("^DJI", "Dow"), ("^RUT", "Russell 2000"), ("^VIX", "VIX"),
          ("^TNX", "US 10-year yield")]


def chart(ysym):
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(ysym) + "?interval=1d&range=6mo"
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=referee.UA), timeout=20))["chart"]["result"][0]


def pct(a, b):
    return round((a / b - 1) * 100, 2) if a and b else None


def rsi(closes, n=14):
    if len(closes) <= n:
        return None
    gains = losses = 0.0
    for i in range(1, n + 1):
        d = closes[i] - closes[i - 1]
        gains += max(d, 0); losses += max(-d, 0)
    ag, al = gains / n, losses / n
    for i in range(n + 1, len(closes)):
        d = closes[i] - closes[i - 1]
        ag = (ag * (n - 1) + max(d, 0)) / n; al = (al * (n - 1) + max(-d, 0)) / n
    return 100.0 if al == 0 else round(100 - 100 / (1 + ag / al), 1)


def row(t):
    try:
        r = chart(referee.ysym_of(t, "US"))
    except Exception:
        return None
    m = r["meta"]
    exch = (m.get("fullExchangeName") or m.get("exchangeName") or "").upper()
    if not any(w in exch for w in referee.US_EXCHANGES) or (m.get("currency") or "USD") != "USD":
        return None
    q = r["indicators"]["quote"][0]
    days = [(datetime.fromtimestamp(ts, referee.ET).date(), c, v) for ts, c, v in zip(r["timestamp"], q["close"], q["volume"]) if c]
    if len(days) < 25:
        return None
    last = m.get("regularMarketPrice") or days[-1][1]
    when = datetime.fromtimestamp(m["regularMarketTime"], referee.ET)
    closes = [c for _, c, _ in days]
    if days[-1][0] == when.date():
        closes[-1] = last
        prev = days[-2][1]
    else:
        closes.append(last)
        prev = days[-1][1]
    vols = [v for d, _, v in days if v is not None and d < when.date()][-20:]
    today_vol = days[-1][2] if days[-1][0] == when.date() else None
    ma50 = sum(closes[-50:]) / len(closes[-50:])
    ex = "Nasdaq" if "NASDAQ" in exch else ("NYSE Arca" if "ARCA" in exch else ("NYSE American" if "AMERICAN" in exch else "NYSE"))
    return {"Ticker": t, "Name": m.get("longName") or m.get("shortName") or t, "Exchange": ex,
            "Last (US$)": referee.px(last), "Buy fill (US$)": referee.px(last), "Sell fill (US$)": referee.px(last),
            "Quote time (ET)": when.strftime("%Y-%m-%d %H:%M"), "Source": "Yahoo Finance",
            "Day %": pct(last, prev), "5 day %": pct(last, closes[-6]), "1 month %": pct(last, closes[-22]),
            "RSI 14": rsi(closes), "Vs 50-day %": pct(last, ma50),
            "Volume vs 20-day": round(today_vol / (sum(vols) / len(vols)), 2) if today_vol and vols else None}


def market_row(sym, name):
    try:
        r = chart(sym)
    except Exception:
        return None
    m = r["meta"]
    q = [c for c in r["indicators"]["quote"][0]["close"] if c]
    last = m.get("regularMarketPrice")
    prev = m.get("chartPreviousClose") if len(q) < 2 else (q[-2] if datetime.fromtimestamp(m["regularMarketTime"], referee.ET).date()
                                                          == datetime.fromtimestamp(r["timestamp"][-1], referee.ET).date() else q[-1])
    return {"Name": name, "Symbol": sym, "Level": round(last, 2), "Day %": pct(last, prev),
            "As of (ET)": datetime.fromtimestamp(m["regularMarketTime"], referee.ET).strftime("%Y-%m-%d %H:%M")}


def build(now, extra=()):
    tickers = list(dict.fromkeys(WATCH + [t for t in extra if t]))
    with ThreadPoolExecutor(12) as ex:
        rows = [r for r in ex.map(row, tickers) if r]
        mk = [r for r in ex.map(lambda x: market_row(*x), MARKET) if r]
    return {"Updated (ET)": referee.iso(now), "Game": "wallstreet", "Currency": "USD",
            "Note": "The referee's own US quotes (Yahoo Finance). Log Wall Street trades at Buy fill / Sell fill (= last price, "
                    "no bid/ask feed) with this quote time and source. Day/5 day/1 month % are price changes; RSI 14 under 30 = "
                    "oversold, over 70 = overbought; Vs 50-day = distance from the 50-day average; Volume vs 20-day = today's "
                    "volume so far vs the 20-day average. 3x funds, OTC and stocks under US$1 aren't allowed.",
            "Market": mk, "Quotes": rows}


def packet(max_rows=90):
    try:
        d = json.load(open(FILE, encoding="utf-8"))
    except (OSError, ValueError):
        return "US SCAN: not available yet."
    out = [f"US SCAN (shared, referee's quotes at {d.get('Updated (ET)', '')[11:16]} ET; same for every player):"]
    out += ["  " + ", ".join(f"{m['Name']} {m['Level']:,} ({m['Day %']:+.2f}%)" for m in d.get("Market", []) if m.get("Day %") is not None)]
    out += ["  Ticker | Last US$ | Day % | 5d % | 1mo % | RSI | vs50d % | Vol x"]
    f = lambda v: "-" if v is None else (f"{v:+.1f}" if isinstance(v, float) else str(v))
    for r in d.get("Quotes", [])[:max_rows]:
        out.append(f"  {r['Ticker']} | {r['Last (US$)']} | {f(r['Day %'])} | {f(r['5 day %'])} | {f(r['1 month %'])} | "
                   f"{r['RSI 14'] if r['RSI 14'] is not None else '-'} | {f(r['Vs 50-day %'])} | {r['Volume vs 20-day'] or '-'}")
    return "\n".join(out)


if __name__ == "__main__":
    d = build(referee.now_et(), sys.argv[1:])
    print(len(d["Quotes"]), "quotes"); print(json.dumps(d["Market"], indent=0)[:600])
    print(json.dumps(d["Quotes"][:3], indent=0))
