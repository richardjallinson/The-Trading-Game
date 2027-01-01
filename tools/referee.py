#!/usr/bin/env python3
"""The referee: keeps data/game.json up to date on its own, with no chat session running.

Runs from the GitHub Action .github/workflows/referee.yml on every TSX trading day:
  python3 -I tools/referee.py scan     after each hourly scan (9:50 AM to 3:50 PM ET)
  python3 -I tools/referee.py close    after the close (4:10 PM ET; 1:10 PM on early-close days)
  python3 -I tools/referee.py radar    rebuild only the "radar" block (any day)
Add --dry to print what would change without writing.

What it does each run:
 1. Picks up new trades the bots wrote to their own files (see BOT_FILES), checks each one
    (real TSX symbol, enough cash or shares, price close to the referee's own quote, not
    backdated) and adds the good ones to game.json. A rejected row is listed in
    data/referee-log.json with the reason; it is never added.
 2. Re-prices every holding and the S&P/TSX Composite from Yahoo Finance (TMX as a
    fallback), with the quote time.
 3. Recomputes each player's total, return, return vs the TSX and rank.
 4. Adds today's point to the race chart ("Latest" during the day, "Close" after the close).
 5. After the close, marks any player whose 4 PM report hasn't come in with
    "Report": "No report yet" (and says so in the Note), so a missed report never looks
    like current data.

Field names and order in game.json stay as they are (the iPhone app and instant alerts
read them). New fields are only added: standings "Report", top-level "referee".
"""
import csv, io, json, os, sys, urllib.request
from datetime import datetime, date, timedelta
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, "scan"))   # sectors.py, scorecard.py (shared with every player's scan)
if HERE not in sys.path:
    sys.path.insert(0, HERE)                      # python -I leaves the script's folder off the path
import rounds                                      # the round calendar (tools/rounds.py)
GAME = os.path.join(REPO, "data", "game.json")
LOG = os.path.join(REPO, "data", "referee-log.json")
TOOLS = os.path.join(REPO, "data", "bot-tools.json")
GAME_NAME = "regular"
ALLOWED = None          # None = the regular game's rules; a set = only these tickers (leveraged game)
LEVERAGED = {"HOU", "HOD", "CNDU", "CNDD", "SPXU", "SPXD"}   # oil, S&P/TSX 60, S&P 500 2x bull/bear (BetaPro)
OIL = {"HOU", "HOD"}                                          # the oil game: crude oil 2x bull/bear only
# Side games (each player has a separate C$10,000 account in each). Spec: /mnt/project-files/automation/
SIDE_GAMES = {
    "leveraged": {"allowed": LEVERAGED, "start": "2026-12-15", "end": "2026-12-24", "hold": "CNDU",
                  "hold_label": "Hold CNDU (2x TSX 60)",
                  "note": "Leveraged game: oil, TSX 60 and S&P 500 2x funds only"},
    # Bots vs. Wall Street (person said build it Dec 18; starts Mon Dec 28, the person's Dec 25 change): NYSE/Nasdaq stocks and
    # ETFs, US$10,000 each, US market hours and holidays, benchmark S&P 500 + "Hold QQQ". Spec: WALLSTREET-SPEC.md.
    "wallstreet": {"allowed": None, "market": "US", "start": "2026-12-28", "end": "2026-12-31", "hold": "QQQ",
                   "hold_label": "Hold QQQ (Nasdaq 100)", "round": 1, "round_offset": 1,
                   "note": "Wall Street game: NYSE and Nasdaq stocks and ETFs, US$"},
    # "oil" (HOU/HOD only) was built Dec 16 and taken out the same evening at the person's ask; it may come back
    # after Dec 24 as {"allowed": OIL, "start": ..., "end": ..., "hold": "HOU", "hold_label": "Hold HOU (2x oil)", ...}.
}
UA = {"User-Agent": "Mozilla/5.0"}
INDEX = "S&P/TSX Composite"
BENCH_SYM = "^GSPTSE"
MARKET = "TSX"          # "US" in the Wall Street game (use_game): US quotes, holidays and safeguards
CURRENCY = "CAD"
START_CASH = 10000.0

# Each bot's own trade and daily files (Jerry's format, see jerry/README or JERRY-FILES.md).
BOT_FILES = {
    "Jerry (ChatGPT)": ("jerry/trades.csv", "jerry/daily.csv"),
    "Gemini": ("bots/gemini/trades.csv", "bots/gemini/daily.csv"),
    "Grok": ("bots/grok/trades.csv", "bots/grok/daily.csv"),
    "Claude (AI)": ("bots/claude/trades.csv", "bots/claude/daily.csv"),
    "Richard": ("human/trades.csv", "human/daily.csv"),   # the person's own account (trades relayed from chat)
}
# Players who joined after the start: they get a fresh C$10,000 row in each game's standings.
JOINERS = {"Richard": ("2026-12-15", "Human player, joined Tue Dec 15")}


def ensure_players(game):
    for name, (since, note) in JOINERS.items():
        if not any(s["Player"] == name for s in game["standings"]):
            game["standings"].append({"Player": name, "Total value": START_CASH, "Return": 0.0, "Cash": START_CASH,
                                      "Shares value": 0.0, "Vs TSX": 0.0, "Note": note, "Rank": len(game["standings"]) + 1})

# TSX closed (2026-2027). Early close 1 PM ET on Dec 24 and Dec 31? Only Dec 24 is early in 2026.
HOLIDAYS = {"2026-12-25", "2026-12-28", "2027-01-01", "2027-02-15", "2027-03-26", "2027-05-24",
            "2027-07-01", "2027-08-02", "2027-09-06", "2027-10-11", "2027-12-27", "2027-12-28"}
EARLY_CLOSE = {"2026-12-24": 13, "2027-12-24": 13}
# NYSE/Nasdaq closed (Wall Street game) and 1 PM ET early closes.
US_HOLIDAYS = {"2026-12-25", "2027-01-01", "2027-01-18", "2027-02-15", "2027-03-26", "2027-05-31", "2027-06-18",
               "2027-07-05", "2027-09-06", "2027-11-25", "2027-12-24"}
US_EARLY_CLOSE = {"2026-12-24": 13, "2027-11-26": 13}
# US safeguards (Wall Street game): no penny stocks, enough trading, no 3x funds (2x is allowed, as on the TSX).
US_MIN_PRICE = 1.0
US_MIN_DOLLAR_VOLUME = 1_000_000.0
US_EXCHANGES = ("NYSE", "NASDAQ")        # NYSE, NYSE American, NYSE Arca, Nasdaq GS/GM/CM; not OTC or Cboe
US_3X = {"TQQQ", "SQQQ", "SPXL", "SPXS", "UPRO", "SPXU", "UDOW", "SDOW", "TNA", "TZA", "SOXL", "SOXS", "TECL", "TECS",
         "FAS", "FAZ", "LABU", "LABD", "NUGT", "DUST", "JNUG", "JDST", "TMF", "TMV", "YINN", "YANG", "ERX", "ERY", "NAIL",
         "DRN", "DRV", "CURE", "MIDU", "WEBL", "WEBS", "FNGU", "FNGD", "BULZ", "BERZ", "HIBL", "HIBS", "DFEN", "DPST",
         "UMDD", "URTY", "SRTY", "TYD", "TYO", "EDC", "EDZ", "BNKU", "BNKD", "GUSH", "DRIP", "UTSL", "RETL", "PILL", "TPOR"}

PRICE_TOLERANCE = 0.03   # a bot's price must be within 3% of the referee's fill price

# TSX Venture Exchange (allowed from Mon Dec 14, 2026). CSE and other exchanges are not allowed.
VENTURE_MIN_DOLLAR_VOLUME = 100000.0  # 20-day average traded value (close x volume), C$ per day
VENTURE_MIN_PRICE = 0.10
VENTURE_SPREAD = 0.01                 # no free bid/ask feed: buys fill 1% above the last price, sells 1% below
VENTURE_MAX_SHARE = 0.25              # one Venture stock can be at most 25% of the account, right after a buy


def px(x):
    """Prices: cents for normal stocks, a tenth of a cent under $1 (Venture penny stocks)."""
    x = float(x)
    return round(x, 3 if x < 1 else 2)


def fill_price(q, ticker, action):
    p = float(q["price"])
    if is_venture(ticker):
        p *= (1 + VENTURE_SPREAD) if action == "Buy" else (1 - VENTURE_SPREAD)
    return px(p)


def venture_problem(game, player, ticker, action, shares, price, q):
    """Reason a Venture buy (or a Wall Street buy) breaks the safeguards, or None."""
    if q.get("market") == "US" and action == "Buy":
        return us_problem(ticker, q)
    if not is_venture(ticker) or action != "Buy":
        return None
    if float(q["price"]) < VENTURE_MIN_PRICE:
        return f"price ${q['price']} is under the ${VENTURE_MIN_PRICE:.2f} minimum for Venture stocks"
    dv = q.get("dollar_volume")
    if dv is None or dv < VENTURE_MIN_DOLLAR_VOLUME:
        return (f"too thinly traded for the game: about ${dv or 0:,.0f} a day changes hands "
                f"(minimum ${VENTURE_MIN_DOLLAR_VOLUME:,.0f})")
    me = next(s for s in game["standings"] if s["Player"] == player)
    held = sum(p["Value"] for p in game["positions"] if p["Player"] == player and p["Ticker"] == ticker)
    after = held + shares * price
    if after > VENTURE_MAX_SHARE * me["Total value"] + 0.01:
        return (f"would make {ticker} {after / me['Total value'] * 100:.0f}% of the account "
                f"(Venture limit {int(VENTURE_MAX_SHARE * 100)}% per stock)")
    return None


def us_problem(ticker, q):
    name = (q.get("name") or "").upper()
    if ticker in US_3X or "3X" in name.replace(" ", "") or "ULTRAPRO" in name.replace(" ", ""):
        return "3x leveraged funds aren't allowed (2x is the limit)"
    if float(q["price"]) < US_MIN_PRICE:
        return f"price US${q['price']} is under the US${US_MIN_PRICE:.2f} minimum (no penny stocks)"
    dv = q.get("dollar_volume")
    if dv is None or dv < US_MIN_DOLLAR_VOLUME:
        return (f"too thinly traded for the game: about US${dv or 0:,.0f} a day changes hands "
                f"(minimum US${US_MIN_DOLLAR_VOLUME:,.0f})")
    return None


def now_et():
    return datetime.now(ET)


def trading_day(d):
    return d.weekday() < 5 and d.isoformat() not in HOLIDAYS


def close_hour(d):
    return EARLY_CLOSE.get(d.isoformat(), 16)


def trade_deadline(d):
    """Last trade time of the day: 3:55 PM ET (12:55 PM on early-close days) from Tue Dec 15, 2026;
    3:45 PM before that (the person's rule change of Dec 14)."""
    minute = 45 if d < date(2026, 12, 15) else 55
    return datetime(d.year, d.month, d.day, close_hour(d) - 1, minute, 59, tzinfo=ET)


# ---------------------------------------------------------------- quotes
def norm_ticker(t):
    """'ABC', 'ABC.TO', 'TSX:ABC' -> 'ABC' (TSX).  'ABC.V', 'TSXV:ABC', 'CVE:ABC' -> 'ABC.V' (TSX Venture)."""
    t = str(t or "").strip().upper().replace(" ", "")
    for pre in ("TSXV:", "TSX-V:", "CVE:", "V:"):
        if t.startswith(pre):
            return t[len(pre):] + ".V"
    for pre in ("TSX:", "TO:"):
        if t.startswith(pre):
            t = t[len(pre):]
    if t.endswith(":V"):
        return t[:-2] + ".V"
    if t.endswith(".TO"):
        t = t[:-3]
    return t


def is_venture(ticker):
    return ticker.endswith(".V")


def ysym_of(sym, market=None):
    """Yahoo symbol: TSX 'BBD.B' -> 'BBD-B.TO', Venture 'ABC.V' -> 'ABC.V', US 'BRK.B' -> 'BRK-B'."""
    market = market or MARKET
    if sym.startswith("^") or "=" in sym:
        return sym
    if market == "US":
        return sym.replace(".", "-")
    if is_venture(sym):
        return sym[:-2].replace(".", "-") + ".V"
    return sym.replace(".", "-") + ".TO"


def yahoo_us(sym):
    ysym = ysym_of(sym, "US")
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(ysym) + "?interval=1d&range=1mo"
    r = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]
    m = r["meta"]
    exch = (m.get("fullExchangeName") or m.get("exchangeName") or "").upper()
    if not sym.startswith("^") and (not any(w in exch for w in US_EXCHANGES) or (m.get("currency") or "USD") != "USD"):
        raise ValueError(f"{ysym} trades on {exch or 'an unknown exchange'}, not NYSE or Nasdaq")
    if (now_et() - datetime.fromtimestamp(m["regularMarketTime"], ET)).days > 5:
        raise ValueError(f"{ysym} quote is stale (delisted?)")
    qd = (r.get("indicators", {}).get("quote") or [{}])[0]
    ts = r.get("timestamp") or []
    today = now_et().date()
    pairs = [(c, v) for t_, c, v in zip(ts, qd.get("close") or [], qd.get("volume") or [])
             if c and v is not None and datetime.fromtimestamp(t_, ET).date() < today][-20:]
    dollar_vol = sum(c * v for c, v in pairs) / len(pairs) if pairs else None
    ex = "Nasdaq" if "NASDAQ" in exch else ("NYSE Arca" if "ARCA" in exch else ("NYSE American" if "AMERICAN" in exch else "NYSE"))
    return {"price": m.get("regularMarketPrice"), "time": datetime.fromtimestamp(m["regularMarketTime"], ET),
            "name": m.get("longName") or m.get("shortName"), "source": "Yahoo Finance", "market": "US",
            "exchange": ex if not sym.startswith("^") else "Index", "dollar_volume": dollar_vol,
            "high": m.get("regularMarketDayHigh"), "low": m.get("regularMarketDayLow")}


def yahoo(sym):
    if sym.startswith("^"):
        ysym = sym
    elif is_venture(sym):
        ysym = sym[:-2].replace(".", "-") + ".V"
    else:
        ysym = sym.replace(".", "-") + ".TO"
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + urllib.request.quote(ysym) + "?interval=1d&range=1mo"
    r = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]
    m = r["meta"]
    exch = (m.get("fullExchangeName") or m.get("exchangeName") or "").upper()
    if not sym.startswith("^"):
        want = ("TSXV", "VAN") if is_venture(sym) else ("TORONTO", "TOR")
        if not any(w in exch for w in want):
            raise ValueError(f"{ysym} trades on {exch or 'an unknown exchange'}")
    if (now_et() - datetime.fromtimestamp(m["regularMarketTime"], ET)).days > 5:
        raise ValueError(f"{ysym} quote is stale (moved exchange or delisted?)")
    qd = (r.get("indicators", {}).get("quote") or [{}])[0]
    ts = r.get("timestamp") or []
    today = now_et().date()
    # The 20 full trading days BEFORE today (today's partial volume doesn't count).
    pairs = [(c, v) for t_, c, v in zip(ts, qd.get("close") or [], qd.get("volume") or [])
             if c and v is not None and datetime.fromtimestamp(t_, ET).date() < today][-20:]
    dollar_vol = sum(c * v for c, v in pairs) / len(pairs) if pairs else None
    return {"price": m.get("regularMarketPrice"), "time": datetime.fromtimestamp(m["regularMarketTime"], ET),
            "name": m.get("longName") or m.get("shortName"), "source": "Yahoo Finance",
            "exchange": "TSX Venture" if is_venture(sym) else "TSX", "dollar_volume": dollar_vol,
            "high": m.get("regularMarketDayHigh"), "low": m.get("regularMarketDayLow")}


def tmx(sym):
    base = sym[:-2] if is_venture(sym) else sym
    q = {"operationName": "getQuoteBySymbol", "variables": {"symbol": base, "locale": "en"},
         "query": "query getQuoteBySymbol($symbol: String, $locale: String) { getQuoteBySymbol(symbol: $symbol, locale: $locale) { price name exchangeName averageVolume30D } }"}
    req = urllib.request.Request("https://app-money.tmx.com/graphql", data=json.dumps(q).encode(),
                                 headers={**UA, "Content-Type": "application/json", "Origin": "https://money.tmx.com",
                                          "Referer": "https://money.tmx.com/"})
    d = json.load(urllib.request.urlopen(req, timeout=20))["data"]["getQuoteBySymbol"]
    if not d or d.get("price") is None:
        raise ValueError("no TMX quote")
    ex = (d.get("exchangeName") or "")
    if ("Venture" in ex) != is_venture(sym):
        raise ValueError(f"{base} is listed on {ex}")
    av = d.get("averageVolume30D")
    return {"price": d["price"], "time": now_et() - timedelta(minutes=15), "name": d.get("name"),
            "source": "TMX Money (time approx.)", "exchange": "TSX Venture" if is_venture(sym) else "TSX",
            "dollar_volume": (av * d["price"]) if av else None}


_cache = {}


def quote(sym, market=None):
    """The referee's quote. market "US" (Wall Street game) = NYSE/Nasdaq via Yahoo; default = this run's MARKET."""
    market = market or MARKET
    if market == "US":
        key = ("US", sym)
        if key not in _cache:
            try:
                _cache[key] = yahoo_us(sym)
            except Exception:
                _cache[key] = None
        return _cache[key]
    if sym in _cache:
        return _cache[sym]
    q = None
    for f in (yahoo, tmx):
        if f is tmx and sym.startswith("^"):
            continue
        try:
            q = f(sym)
            if q and q.get("price"):
                break
        except Exception:
            q = None
    _cache[sym] = q
    return q


# ---------------------------------------------------------------- helpers
def iso(dt):
    return dt.strftime("%Y-%m-%dT%H:%M:%S")


def r2(x):
    return round(float(x) + 0.0, 2)


def parse_time(s):
    s = (s or "").strip().replace("T", " ")
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try:
            return datetime.strptime(s[:19], fmt).replace(tzinfo=ET)
        except ValueError:
            pass
    return None


def read_csv(rel):
    p = os.path.join(REPO, rel)
    if not os.path.exists(p):
        return []
    with open(p, newline="", encoding="utf-8") as f:
        return [r for r in csv.DictReader(f) if any((v or "").strip() for v in r.values())]


def num(s):
    try:
        return float(str(s).replace(",", "").replace("$", "").strip())
    except (TypeError, ValueError):
        return None


def same_trade(t, player, ticker, action, shares, price):
    return (t.get("Player") == player and str(t.get("Ticker", "")).upper() == ticker and t.get("Action") == action
            and abs(float(t.get("Shares") or 0) - shares) < 1e-6 and abs(float(t.get("Price (C$)") or 0) - price) < 0.006)


# ---------------------------------------------------------------- step 1: new trades
def ingest(game, log, today, accepted=None):
    """accepted: when given (tracker rebuilds), only re-add rows the referee already accepted
    into that earlier list of trades, without new checks or log entries."""
    added = []
    for player, (tfile, _) in BOT_FILES.items():
        row_of = next((s for s in game["standings"] if s["Player"] == player), None)
        if row_of is None:
            continue
        fills = [r for r in read_csv(FILLS) if r.get("player") == player]   # stop-loss / take-profit sales
        for r in read_csv(tfile) + fills:
            ticker = norm_ticker(r.get("ticker"))
            action = (r.get("action") or "").strip().capitalize()
            shares = num(r.get("shares")) or 0.0
            price = num(r.get("price_cad"))
            if action not in ("Buy", "Sell") or not ticker or shares <= 0 or price is None:
                continue
            if any(same_trade(t, player, ticker, action, shares, price) for t in game["trades"]):
                continue
            if accepted is not None and not any(same_trade(t, player, ticker, action, shares, price) for t in accepted):
                continue
            key = f"{player}|{ticker}|{action}|{shares}|{price}|{r.get('decision_time_et')}"
            if any(x.get("key") == key for x in log["rejected"]):
                continue

            def reject(why):
                log["rejected"].append({"key": key, "player": player, "row": r, "reason": why, "at": iso(now_et())})

            when = parse_time(r.get("decision_time_et"))
            if when is None:
                reject("no decision time"); continue
            if ROUND_FLOOR and when.date().isoformat() < ROUND_FLOOR:
                continue                          # an earlier round's trade (archived)
            last = max((parse_time(t.get("Decision time (ET)")) for t in game["trades"] if t.get("Player") == player
                        and parse_time(t.get("Decision time (ET)"))), default=None)
            if last and when < last:
                reject("decision time is earlier than the player's last logged trade (backdated)"); continue
            if when > now_et() + timedelta(minutes=5):
                reject("decision time is in the future"); continue
            if accepted is None and when > trade_deadline(when.date()):
                reject(f"decided at {when:%-I:%M %p} ET, after the {trade_deadline(when.date()):%-I:%M %p} ET last-trade time"); continue
            if ALLOWED is not None and ticker not in ALLOWED:
                reject(f"{ticker} isn't allowed in the {GAME_NAME} game (only {', '.join(sorted(ALLOWED))})"); continue
            q = quote(ticker)
            if not q:
                reject("not a NYSE or Nasdaq symbol the referee can quote (OTC and other exchanges aren't allowed)" if MARKET == "US" else
                       "not a TSX or TSX Venture symbol the referee can quote (CSE and other exchanges aren't allowed)"); continue
            # Only a same-day trade can be price-checked against the live quote.
            ref = fill_price(q, ticker, action)
            if accepted is None and when.date() == today and abs(price - ref) / ref > PRICE_TOLERANCE:
                reject(f"price {price} is more than {int(PRICE_TOLERANCE*100)}% from the referee's fill price {ref} ({q['source']})")
                continue
            if accepted is None:
                vp = venture_problem(game, player, ticker, action, shares, price, q)
                if vp:
                    reject(vp); continue
            total = r2(shares * price)
            held = sum(p["Shares"] for p in game["positions"] if p["Player"] == player and p["Ticker"] == ticker)
            if action == "Buy" and total > row_of["Cash"] + 0.005:
                reject(f"not enough cash (${row_of['Cash']:.2f} left, trade costs ${total:.2f})"); continue
            if action == "Sell" and shares > held + 1e-6:
                reject(f"sells {shares:g} shares but holds {held:g} (no short selling)"); continue

            # Apply it.
            name = (r.get("company") or "").strip() or q.get("name") or ticker
            row_of["Cash"] = r2(row_of["Cash"] + (total if action == "Sell" else -total))
            pos = next((p for p in game["positions"] if p["Player"] == player and p["Ticker"] == ticker), None)
            if action == "Buy":
                if pos:
                    pos["Shares"] += shares; pos["Cost"] = r2(pos["Cost"] + total)
                else:
                    game["positions"].append({"Player": player, "Ticker": ticker, "Name": name, "Shares": shares,
                                              "Price": price, "Value": total, "Quote time": iso(when), "Cost": total, "Gain": 0.0})
            else:
                avg = pos["Cost"] / pos["Shares"]
                pos["Shares"] -= shares; pos["Cost"] = r2(avg * pos["Shares"])
                if pos["Shares"] < 1e-6:
                    game["positions"].remove(pos)
            qt = (r.get("quote_time_et") or "").strip()
            src = (r.get("quote_source") or "").strip()
            game["trades"].append({
                "Player": player, "Decision time (ET)": iso(when), "Company or ETF": name, "Ticker": ticker,
                "Action": action, "Shares": shares, "Price (C$)": price, "Total (C$)": total,
                "Cash left (C$)": row_of["Cash"],
                "Quote time and source": ", ".join(x for x in (qt, src) if x) or "not given",
                "Notes": (r.get("notes") or "").strip()})
            added.append(f"{player}: {action} {shares:g} {ticker} @ {price}")
    return added


# ---------------------------------------------------------------- step 1a: stop-loss / take-profit orders
# Each player may keep <their folder>/orders.csv: set_time_et,ticker,stop_loss,take_profit,note
#   stop_loss / take_profit: a C$ price ("21.50") or a percent of the player's average cost ("8%" = 8% below
#   the cost for a stop, 8% above it for a take-profit). The latest row for a ticker replaces earlier ones;
#   both blank (or "cancel") cancels. An order covers the WHOLE position and is used once. It ends when it
#   fires or when the player sells out of that stock after setting it.
# At each scan run up to the last-trade time, the referee checks its own quote: at or below the stop, or at or
# above the take-profit, it sells all the shares at its normal sell fill price and writes the sale to
# data/order-fills.csv (player, order_key + the usual trade columns). ingest() then logs it like any trade.
FILLS = os.path.join("data", "order-fills.csv")
FILL_HEAD = ["player", "order_key", "decision_time_et", "company", "ticker", "action", "shares", "price_cad", "total_cad",
             "cash_left_cad", "quote_time_et", "quote_source", "notes"]


def _level(v, cost, side):
    v = str(v or "").strip().replace("$", "").replace(",", "")
    if not v or v.lower() in ("cancel", "none", "-"):
        return None
    try:
        if v.endswith("%"):
            pc = abs(float(v[:-1])) / 100
            return round(cost * (1 - pc) if side == "stop" else cost * (1 + pc), 4)
        x = float(v)
        return x if x > 0 else None
    except ValueError:
        return None


def active_orders(game):
    """The orders now standing, one per player and stock held, with their C$ trigger levels."""
    fired = {r.get("order_key") for r in read_csv(FILLS)}
    out = []
    for player, (tfile, _) in BOT_FILES.items():
        latest = {}
        for r in read_csv(os.path.join(os.path.dirname(tfile), "orders.csv")):
            tk = norm_ticker(r.get("ticker")); when = parse_time(r.get("set_time_et"))
            if tk and when and (tk not in latest or when >= latest[tk][0]):
                latest[tk] = (when, r)
        for tk, (when, r) in latest.items():
            pos = next((p for p in game["positions"] if p["Player"] == player and p["Ticker"] == tk), None)
            if not pos or pos["Shares"] <= 0:
                continue
            # Sold out of it after the order was set (and maybe bought again)? Then the order has ended.
            held, ended = 0.0, False
            for t in sorted((t for t in game["trades"] if t["Player"] == player and t["Ticker"] == tk),
                            key=lambda t: t["Decision time (ET)"]):
                held += t["Shares"] if t["Action"] == "Buy" else -t["Shares"]
                if held < 1e-6 and parse_time(t["Decision time (ET)"]) >= when:
                    ended = True
            key = f"{player}|{tk}|{iso(when)}"
            if ended or key in fired:
                continue
            cost = pos["Cost"] / pos["Shares"]
            stop, take = _level(r.get("stop_loss"), cost, "stop"), _level(r.get("take_profit"), cost, "take")
            if stop is None and take is None:
                continue
            out.append({"Player": player, "Ticker": tk, "Shares": pos["Shares"], "Average cost": round(cost, 4),
                        "Stop loss (C$)": stop, "Take profit (C$)": take, "Set (ET)": iso(when),
                        "Order": {"stop_loss": r.get("stop_loss", ""), "take_profit": r.get("take_profit", "")},
                        "Note": (r.get("note") or "").strip(), "key": key})
    return out


def run_orders(game, now):
    """Fire the orders whose level the referee's quote has reached. Returns a list of what fired."""
    if now > trade_deadline(now.date()) or (now.hour, now.minute) < (9, 45):
        return []
    fired, rows = [], []
    for o in active_orders(game):
        q = quote(o["Ticker"])
        if not q or q["time"].date() != now.date():
            continue                                    # no quote from today's session yet
        last = q["price"]
        why = None
        if o["Stop loss (C$)"] is not None and last <= o["Stop loss (C$)"]:
            why = f"Stop-loss order hit: last {px(last)} at or below {px(o['Stop loss (C$)'])}"
        elif o["Take profit (C$)"] is not None and last >= o["Take profit (C$)"]:
            why = f"Take-profit order hit: last {px(last)} at or above {px(o['Take profit (C$)'])}"
        if not why:
            continue
        me = next(s for s in game["standings"] if s["Player"] == o["Player"])
        price = fill_price(q, o["Ticker"], "Sell"); total = r2(price * o["Shares"])
        rows.append([o["Player"], o["key"], now.strftime("%Y-%m-%d %H:%M:%S"), q.get("name") or o["Ticker"], o["Ticker"],
                     "Sell", f"{o['Shares']:g}", f"{price:g}", f"{total:.2f}", f"{me['Cash'] + total:.2f}",
                     q["time"].strftime("%Y-%m-%d %H:%M"), q["source"], f"{why} (order set {o['Set (ET)'][:16].replace('T', ' ')} ET, filled by the referee)"])
        fired.append(f"{o['Player']}: {why} -> sell {o['Shares']:g} {o['Ticker']} @ {price}")
    if rows:
        p = os.path.join(REPO, FILLS)
        new = not os.path.exists(p)
        with open(p, "a", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            if new:
                w.writerow(FILL_HEAD)
            w.writerows(rows)
    return fired


def _cues():
    try:
        import livecues
        return livecues.rows()
    except Exception as e:
        print(f"Live cues failed: {e}"); return []


HOLD_FUND = "CNDU"   # leveraged game's second benchmark: C$10,000 put in the S&P/TSX 60 2x bull fund at the start
HOLD_LABEL = "Hold CNDU (2x TSX 60)"   # use_game() sets both per game (oil: Hold HOU)


def hold_benchmark(game, mode, today):
    """data/leveraged/game.json "benchmark2": what simply holding CNDU from the first day would be worth.
    Start = CNDU's close the day before the game began. Race points use Kind "Benchmark2"."""
    b2 = game.get("benchmark2")
    if not b2:
        start_date = game.get("round", {}).get("Start") or today.isoformat()
        q = quote(HOLD_FUND)
        if not q:
            return
        # The day before the game started: Yahoo daily closes before the start date.
        try:
            url = ("https://query1.finance.yahoo.com/v8/finance/chart/" + ysym_of(HOLD_FUND) + "?interval=1d&range=1mo")
            r = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]
            closes = [(datetime.fromtimestamp(t, ET).date().isoformat(), c) for t, c in
                      zip(r["timestamp"], r["indicators"]["quote"][0]["close"]) if c]
            start = round([c for d, c in closes if d < start_date][-1], 4)
        except Exception:
            return
        b2 = game["benchmark2"] = {"Index": HOLD_LABEL, "Ticker": HOLD_FUND, "Start": start,
                                   "Start value (C$)": START_CASH}
    q = quote(HOLD_FUND)
    if not q:
        return
    b2["Latest"] = q["price"]; b2["As of (ET)"] = iso(q["time"]); b2["Return"] = q["price"] / b2["Start"] - 1
    b2["Value (C$)"] = r2(START_CASH * (1 + b2["Return"])); b2["Source"] = f"{q['source']} ({HOLD_FUND})"
    d = today.isoformat()
    point = "Close" if mode == "close" else "Latest"
    game["race"] = [x for x in game["race"] if not (x["Date"] == d and x["Series"] == b2["Index"])] + \
        [{"Date": d, "Series": b2["Index"], "Kind": "Benchmark2", "Return": b2["Return"], "Point": point}]
    for s in game["standings"]:
        s["Vs hold"] = s["Return"] - b2["Return"]


def write_quotes(now):
    """data/quotes.json: the referee's own time-stamped quotes for every ticker a player might trade right now
    (the six leveraged funds, everything any player holds in either game, every watch list), so a player who
    can't reach Yahoo (Jerry) logs trades at the same prices the API bots fill at. Venture: buy/sell = last +/-1%."""
    tickers = set(LEVERAGED)
    for g in ("game.json", os.path.join("leveraged", "game.json"), os.path.join("oil", "game.json")):
        try:
            tickers |= {p["Ticker"] for p in json.load(open(os.path.join(REPO, "data", g), encoding="utf-8"))["positions"]}
        except (OSError, ValueError, KeyError):
            pass
    for f in ("jerry/watchlist.csv", "bots/gemini/watchlist.csv", "bots/grok/watchlist.csv", "bots/claude/watchlist.csv"):
        tickers |= {norm_ticker(r.get("ticker")) for r in read_csv(f) if r.get("ticker")}
    try:   # the shared scan list too (TSX 60, ETFs, Venture names), so any likely trade has a referee price
        for line in open(os.path.join(HERE, "scan", "watchlist.txt"), encoding="utf-8"):
            if not line.startswith("#"):
                tickers |= {norm_ticker(x) for x in line.split()}
    except OSError:
        pass
    from concurrent.futures import ThreadPoolExecutor
    order = sorted(x for x in tickers if x)
    with ThreadPoolExecutor(12) as ex:
        got = dict(zip(order, ex.map(quote, order)))
    rows = []
    for t in order:
        q = got.get(t)
        if not q:
            continue
        rows.append({"Ticker": t, "Name": q.get("name") or t, "Exchange": q.get("exchange", "TSX"), "Last (C$)": px(q["price"]),
                     "Buy fill (C$)": fill_price(q, t, "Buy"), "Sell fill (C$)": fill_price(q, t, "Sell"),
                     "Quote time (ET)": q["time"].strftime("%Y-%m-%d %H:%M"), "Source": q["source"]})
    out = {"Updated (ET)": iso(now), "Note": "The referee's own quotes (Yahoo Finance, ~15 min delayed; TMX if Yahoo fails). "
           "Log a trade at the Buy fill / Sell fill price with this quote time and source. No bid/ask feed: Venture fills are "
           "last +/-1%, TSX fills are the last price.", "Quotes": rows}
    with open(os.path.join(REPO, "data", "quotes.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1, ensure_ascii=False); f.write("\n")
    return len(rows)


def write_us_quotes(now):
    """data/wallstreet/quotes.json: the Wall Street game's shared US scan + the referee's fill prices (see usscan.py).
    Every player reads the same file (Jerry by URL, the API bots in their prompt, Claude via the game thread)."""
    sys.path.insert(0, os.path.join(HERE, "scan"))
    import usscan
    held = set()
    try:
        held = {p["Ticker"] for p in json.load(open(GAME, encoding="utf-8"))["positions"]}
    except (OSError, ValueError, KeyError):
        pass
    for pl, (tfile, _) in BOT_FILES.items():
        held |= {norm_ticker(r.get("ticker")) for r in read_csv(os.path.join(os.path.dirname(tfile), "watchlist.csv")) if r.get("ticker")}
    out = usscan.build(now, extra=sorted(x for x in held if x))
    os.makedirs(os.path.join(REPO, "data", "wallstreet"), exist_ok=True)
    with open(os.path.join(REPO, "data", "wallstreet", "quotes.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1, ensure_ascii=False); f.write("\n")
    return len(out["Quotes"])


def write_tools(game, now, sector_rows):
    """data/bot-tools.json: the sector table, every player's scorecard and standing orders, and order fills,
    so players who don't run on GitHub (Jerry, Claude) read exactly what Gemini and Grok get."""
    import scorecard
    old = {}
    p = TOOLS
    if os.path.exists(p):
        try:
            old = json.load(open(p, encoding="utf-8"))
        except ValueError:
            old = {}
    out = {"Updated (ET)": iso(now),
           "Sectors": sector_rows or old.get("Sectors", []),
           "Live cues": _cues() or old.get("Live cues", []),
           "Scorecards": {pl: scorecard.card(game, pl) for pl in BOT_FILES},
           "Orders": [{k: v for k, v in o.items() if k != "key"} for o in active_orders(game)],
           "Order fills": read_csv(FILLS)[-20:],
           "Help": "Sectors = TSX sector strength (tools/scan/sectors.py). Scorecards = each player's own trade record "
                   "(tools/scan/scorecard.py). Orders = standing stop-loss/take-profit orders from <folder>/orders.csv; "
                   "fills are logged by the referee as trades (data/order-fills.csv) - don't log them yourself."}
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1, ensure_ascii=False); f.write("\n")


# ---------------------------------------------------------------- step 1b: API bots' 4 PM quote and lesson
def keep_bot_rows(game, old):
    """For tools/build.py: a game.json rebuilt from the tracker keeps the bot trades, quotes,
    lessons and report status the referee already published, until the tracker catches up."""
    log = {"rejected": []}
    ensure_players(game)
    set_floor(old)
    ingest(game, log, now_et().date(), accepted=old.get("trades", []))
    merge_reports(game)
    # Positions the tracker doesn't carry (e.g. the human player's, rebuilt at cost by ingest) take the
    # freshest price for that ticker from this rebuild or the referee's last published file.
    best = {}
    for p in old.get("positions", []) + game["positions"]:
        if p.get("Price") and p.get("Quote time") and str(p["Quote time"]) >= str(best.get(p["Ticker"], {}).get("Quote time", "")):
            best[p["Ticker"]] = p
    for p in game["positions"]:
        b = best.get(p["Ticker"])
        if b and b is not p and str(b["Quote time"]) > str(p.get("Quote time") or ""):
            p["Price"] = b["Price"]; p["Value"] = r2(p["Shares"] * b["Price"])
            p["Quote time"] = b["Quote time"]; p["Gain"] = r2(p["Value"] - p["Cost"])
            for k in ("Quote kind", "Source", "Day high", "Day low", "Day range date"):
                if k in b:
                    p[k] = b[k]
    for s in game["standings"]:
        o = next((x for x in old.get("standings", []) if x["Player"] == s["Player"]), {})
        if "Report" in o and "Report" not in s:
            s["Report"] = o["Report"]
    if any(t.get("Player") for t in game["trades"]) or best:
        totals(game)
    keep_joiner_race(game, old)
    if "referee" in old:
        game.setdefault("referee", old["referee"])
    for k in ("radar", "votes"):
        if k in old:
            game.setdefault(k, old[k])


def keep_joiner_race(game, old):
    """The tracker's Daily values tab has no rows for late joiners (Richard), so a rebuild would drop their race line.
    Keep their points from the last published file and give them today's point like everyone else."""
    have = {(r["Date"], r["Series"]) for r in game["race"]}
    game["race"] += [r for r in old.get("race", []) if r["Series"] in JOINERS and (r["Date"], r["Series"]) not in have]
    last = max([r["Date"] for r in game["race"] if r["Series"] not in JOINERS] or [""])
    point = next((r.get("Point") for r in game["race"] if r["Date"] == last and r["Series"] not in JOINERS), "Latest")
    for name in JOINERS:
        s = next((x for x in game["standings"] if x["Player"] == name), None)
        if s and last and s.get("Return") is not None:
            game["race"] = [r for r in game["race"] if not (r["Series"] == name and r["Date"] == last)]
            game["race"].append({"Date": last, "Series": name, "Kind": "Player", "Return": s["Return"], "Point": point})
    game["race"] = [r for r in game["race"] if not (r["Series"] in JOINERS and r["Date"] < last and r.get("Point") == "Latest")]
    game["race"].sort(key=lambda r: r["Date"])
    day_change(game)   # Today's change needs the joiners' race points restored above (was +whole gain after a rebuild)


def merge_reports(game):
    for player, (tfile, _) in BOT_FILES.items():
        p = os.path.join(REPO, os.path.dirname(tfile), "reports.jsonl")
        rows = []
        if os.path.exists(p):
            for line in open(p, encoding="utf-8"):
                try:
                    rows.append(json.loads(line))
                except ValueError:
                    continue
        # Players who don't write JSON (Jerry, Claude via the GitHub thread) may use reports.csv:
        # date,time_et,quote,lesson,evidence,action
        for r in read_csv(os.path.join(os.path.dirname(tfile), "reports.csv")):
            d = (r.get("date") or "").strip()[:10]
            if d:
                rows.append({"Date": d, "Time": f"{d}T{(r.get('time_et') or '16:00').strip()[:5]}:00",
                             "Quote": (r.get("quote") or "").strip(), "Lesson": (r.get("lesson") or "").strip(),
                             "Evidence": (r.get("evidence") or "").strip(), "Action": (r.get("action") or "").strip()})
        for r in rows:
            if ROUND_FLOOR and str(r.get("Date", ""))[:10] < ROUND_FLOOR:
                continue                          # an earlier round's quote (archived); lessons keep running
            if r.get("Quote") and not any(q.get("Player") == player and str(q.get("Date", ""))[:10] == r["Date"]
                                          for q in game.setdefault("quotes", [])):
                game["quotes"].append({"Date": r["Date"], "Player": player, "Quote": r["Quote"]})
            if r.get("Lesson") and not any(l.get("Player") == player and l.get("Lesson") == r["Lesson"]
                                           for l in game.setdefault("lessons", [])):
                game["lessons"].append({"Time": r["Time"], "Player": player, "Lesson": r["Lesson"],
                                        "Evidence": r.get("Evidence", ""), "Action": r.get("Action", "")})


# ---------------------------------------------------------------- step 2-4: prices, totals, race
def trading_day(d):
    return d.weekday() < 5 and d.isoformat() not in HOLIDAYS


def session_date(game):
    """The trading day the scores belong to: today on a trading day, else the last day in the race."""
    n = now_et()
    if trading_day(n.date()):      # before the open the prices are still yesterday's close, so the change is ~0
        return n.date().isoformat()
    return max([r["Date"] for r in game.get("race", [])] or [n.date().isoformat()])


def day_change(game):
    """Each player's change on the day: total now vs their total at the previous close (race "Close" point)."""
    d = session_date(game)
    for s in game["standings"]:
        prev = [r for r in game.get("race", []) if r["Series"] == s["Player"] and r["Date"] < d and r.get("Point") == "Close"]
        base = START_CASH * (1 + max(prev, key=lambda r: r["Date"])["Return"]) if prev else START_CASH
        s["Today"] = r2(s["Total value"] - base) + 0.0
        s["Today %"] = round((s["Total value"] / base - 1) * 100, 2) + 0.0 if base else None
        s["Today date"] = d


def totals(game):
    b = game["benchmark"]
    for s in game["standings"]:
        sv = r2(sum(p["Value"] for p in game["positions"] if p["Player"] == s["Player"]))
        s["Shares value"] = sv
        s["Total value"] = r2(s["Cash"] + sv + float(s.get("Dividends") or 0))
        s["Return"] = s["Total value"] / START_CASH - 1
        s["Vs TSX"] = s["Return"] - b["Return"]
        if GAME_NAME == "wallstreet":
            s["Vs index"] = s["Vs TSX"]      # vs this game's benchmark (S&P 500); "Vs TSX" kept for the same shape
    day_change(game)
    order = sorted(game["standings"], key=lambda s: -s["Total value"])
    for i, s in enumerate(order):
        s["Rank"] = i + 1
    game["standings"] = order

    return order


def reprice(game, mode, today):
    missing = []
    for p in game["positions"]:
        q = quote(p["Ticker"])
        if not q:
            missing.append(p["Ticker"]); continue
        p["Price"] = px(q["price"]); p["Value"] = r2(p["Shares"] * q["price"])
        p["Quote time"] = iso(q["time"]); p["Gain"] = r2(p["Value"] - p["Cost"])
        if q.get("high") and q.get("low") and q["time"].date() == today:   # today's range, shown when a holding is tapped
            p["Day high"] = px(q["high"]); p["Day low"] = px(q["low"]); p["Day range date"] = today.isoformat()
        else:
            for k in ("Day high", "Day low", "Day range date"):
                p.pop(k, None)
    b = game["benchmark"]
    q = quote(BENCH_SYM)
    if q:
        b["Latest"] = q["price"]; b["As of (ET)"] = iso(q["time"])
        b["Return"] = q["price"] / b["Start"] - 1; b["Source"] = f"{q['source']} ({BENCH_SYM})"
    else:
        missing.append(BENCH_SYM)
    order = totals(game)

    # Race chart: one point per series for today. "Latest" intraday, "Close" after the close.
    point = "Close" if mode == "close" else "Latest"
    d = today.isoformat()
    game["race"] = [r for r in game["race"] if not (r["Date"] == d)] + \
        [{"Date": d, "Series": s["Player"], "Kind": "Player", "Return": s["Return"], "Point": point} for s in order] + \
        [{"Date": d, "Series": INDEX, "Kind": "Benchmark", "Return": b["Return"], "Point": point}]
    # Drop old "Latest" points from earlier days that never got a close.
    game["race"] = [r for r in game["race"] if r["Date"] == d or r.get("Point") != "Latest"]
    return missing


# ---------------------------------------------------------------- step 6: radar (spec: RADAR-SPEC.md)
WATCH_FILES = {"Jerry (ChatGPT)": "jerry/watchlist.csv", "Gemini": "bots/gemini/watchlist.csv",
               "Grok": "bots/grok/watchlist.csv", "Claude (AI)": "bots/claude/watchlist.csv"}


def build_radar(game, old_radar, now):
    today = now.date()
    names = {}
    for t in game["trades"]:
        names.setdefault(t.get("Ticker"), t.get("Company or ETF"))
    for p in game["positions"]:
        names[p["Ticker"]] = p.get("Name") or names.get(p["Ticker"])
    order = [s["Player"] for s in game["standings"]]

    # Crowd favourites
    holders = {}
    for p in game["positions"]:
        if p["Shares"] > 0:
            holders.setdefault(p["Ticker"], [])
            if p["Player"] not in holders[p["Ticker"]]:
                holders[p["Ticker"]].append(p["Player"])
    old_crowd = {c["Ticker"]: c for c in (old_radar or {}).get("Crowd", [])}
    crowd = []
    for tk, who in holders.items():
        if len(who) < 2:
            continue
        since = old_crowd.get(tk, {}).get("Since")
        if not since and old_radar is None:    # first radar ever: date the overlap began, from the buys
            firsts = [min((str(t.get("Decision time (ET)"))[:10] for t in game["trades"]
                           if t.get("Player") == pl and t.get("Ticker") == tk and t.get("Action") == "Buy"), default="")
                      for pl in who]
            since = max(firsts) or None
        since = since or today.isoformat()
        crowd.append({"Ticker": tk, "Name": names.get(tk) or tk, "Holders": sorted(who, key=order.index),
                      "Count": len(who), "Since": since, "New today": since == today.isoformat()})
    crowd.sort(key=lambda c: (c["Since"], c["Count"]), reverse=True)
    alerted = list((old_radar or {}).get("Crowd alerted", []))
    # Every stock that is (or was) a crowd favourite; push_alerts.py fires for ones not in the OLD list.
    alerted = sorted(set(alerted) | {c["Ticker"] for c in crowd})

    # Best calls: each buy, priced now (still held) or at its sale (sold)
    price_now = {(p["Player"], p["Ticker"]): p["Price"] for p in game["positions"]}
    calls = []
    for t in game["trades"]:
        if t.get("Action") != "Buy":
            continue
        pl, tk, buy = t["Player"], t["Ticker"], float(t.get("Price (C$)") or 0)
        if buy <= 0:
            continue
        sale = next((x for x in game["trades"] if x.get("Player") == pl and x.get("Ticker") == tk
                     and x.get("Action") == "Sell" and str(x.get("Decision time (ET)")) > str(t.get("Decision time (ET)"))), None)
        if (pl, tk) in price_now and not sale:
            now_p, status = price_now[(pl, tk)], "Open"
        elif sale:
            now_p, status = float(sale.get("Price (C$)") or 0), "Sold"
        else:
            continue
        sh = float(t.get("Shares") or 0)
        calls.append({"Player": pl, "Ticker": tk, "Name": t.get("Company or ETF") or tk, "Bought at": buy,
                      "Now": now_p, "Gain": r2((now_p - buy) * sh), "Gain %": now_p / buy - 1,
                      "Status": status, "Why": t.get("Notes", "")})
    calls.sort(key=lambda c: -c["Gain %"])

    # Watching
    watching = []
    for pl, f in WATCH_FILES.items():
        if pl not in order:
            continue
        for r in read_csv(f)[:5]:
            tk = norm_ticker(r.get("ticker"))
            if not tk:
                continue
            when = parse_time(f"{(r.get('date') or '').strip()} {(r.get('time_et') or '').strip()}")
            watching.append({"Player": pl, "Ticker": tk, "Name": (r.get("name") or "").strip() or tk,
                             "Reason": (r.get("reason") or "").strip(), "As of": iso(when) if when else ""})

    # Hot this week (Mon-Fri of the current week)
    monday = today - timedelta(days=today.weekday())
    hot = {}
    for t in game["trades"]:
        d = parse_time(t.get("Decision time (ET)"))
        if not d or d.date() < monday or t.get("Action") not in ("Buy", "Sell"):
            continue
        h = hot.setdefault(t["Ticker"], {"Ticker": t["Ticker"], "Name": t.get("Company or ETF") or t["Ticker"],
                                         "Trades": 0, "Buys": 0, "Sells": 0, "Players": []})
        h["Trades"] += 1; h["Buys" if t["Action"] == "Buy" else "Sells"] += 1
        if t["Player"] not in h["Players"]:
            h["Players"].append(t["Player"])
    hot_list = sorted(hot.values(), key=lambda h: (-h["Trades"], -len(h["Players"])))[:5]

    game["radar"] = {"Updated": iso(now), "Crowd": crowd, "Best calls": calls[:5], "Watching": watching,
                     "Hot this week": hot_list, "Crowd alerted": alerted}


# ---------------------------------------------------------------- step 5: report status
def report_status(game, mode, today):
    d = today.isoformat()
    for s in game["standings"]:
        p = s["Player"]
        has_quote = any(q.get("Player") == p and str(q.get("Date", ""))[:10] == d for q in game.get("quotes", []))
        daily = BOT_FILES.get(p, (None, None))[1]
        has_daily = bool(daily) and any((r.get("date") or "").strip()[:10] == d for r in read_csv(daily))
        if p in JOINERS:                       # a human player has no daily report to file
            s["Report"] = "Human player"
            continue
        note = s.get("Note") or ""
        note = note.replace(" · No report yet today", "").replace("No report yet today", "").strip(" ·")
        if mode != "close":
            s["Report"] = "Due 4 PM"
        elif has_quote or has_daily:
            s["Report"] = "In"
        else:
            s["Report"] = "No report yet"
            note = (note + " · " if note else "") + "No report yet today"
        s["Note"] = note


def update_votes(game, now):
    try:
        if HERE not in sys.path:
            sys.path.insert(0, HERE)     # python -I leaves the script's folder off the path
        import votes
        votes.update(game, now)
    except Exception as e:
        print("Votes skipped:", e)


def use_game(name):
    """Switch every path to a side game: data/<name>/ and each player's <folder>/<name>/ files
    (specs: /mnt/project-files/automation/LEVERAGED-SPEC.md, OIL-SPEC.md)."""
    global GAME, LOG, TOOLS, FILLS, BOT_FILES, WATCH_FILES, ALLOWED, GAME_NAME, HOLD_FUND, HOLD_LABEL
    cfg = SIDE_GAMES[name]
    GAME_NAME = name
    GAME = os.path.join(REPO, "data", name, "game.json")
    LOG = os.path.join(REPO, "data", name, "referee-log.json")
    TOOLS = os.path.join(REPO, "data", name, "bot-tools.json")
    FILLS = os.path.join("data", name, "order-fills.csv")
    BOT_FILES = {pl: (f"{os.path.dirname(t)}/{name}/trades.csv", f"{os.path.dirname(d)}/{name}/daily.csv")
                 for pl, (t, d) in BOT_FILES.items()}
    WATCH_FILES = {}
    ALLOWED = set(cfg["allowed"]) if cfg.get("allowed") else None
    HOLD_FUND, HOLD_LABEL = cfg["hold"], cfg["hold_label"]
    if cfg.get("market") == "US":
        global MARKET, CURRENCY, HOLIDAYS, EARLY_CLOSE, INDEX, BENCH_SYM
        MARKET, CURRENCY, INDEX, BENCH_SYM = "US", "USD", "S&P 500", "^GSPC"
        HOLIDAYS, EARLY_CLOSE = US_HOLIDAYS, US_EARLY_CLOSE


def use_leveraged():
    use_game("leveraged")


def close_before(ticker, date_iso):
    """Yahoo daily close of a ticker on the last trading day before date_iso, with that day's date."""
    sym = ysym_of(ticker)
    url = "https://query1.finance.yahoo.com/v8/finance/chart/" + sym + "?interval=1d&range=1mo"
    r = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]
    closes = [(datetime.fromtimestamp(t, ET).date().isoformat(), c) for t, c in
              zip(r["timestamp"], r["indicators"]["quote"][0]["close"]) if c]
    return [(d, round(c, 2)) for d, c in closes if d < date_iso][-1]


def stamp_round(game):
    """From Round 2 on, write the round's Start, End and Days (trading days of THIS market) into game["round"], from the
    shared calendar in tools/rounds.py (R1 ten days, R2 Dec 28-31 (Dec 28 only where the market is open), then Monday-Friday weeks). The apps and the website
    read these instead of counting ten days. A game whose file has no "round" field (Round 1 of the Regular game) or is
    still in Round 1 is left exactly as it is. The Wall Street game numbers its own rounds from 1 on Dec 28 (offset 1)."""
    r = game.get("round")
    if not isinstance(r, dict) or not r.get("Number"):
        return
    offset = (SIDE_GAMES.get(GAME_NAME) or {}).get("round_offset", 0)
    n = int(r["Number"]) + offset
    if n < 2 and not offset:
        return
    d = rounds.describe(n, trading_day)
    if d:
        r.update(Start=d["Start"], End=d["End"], Days=d["Days"])


ROUND_FLOOR = None      # first date whose trades and quotes count in this game's current round (None in Round 1)


def set_floor(game):
    """From Round 2 on, trades and quotes dated before the round's Start belong to an earlier round: the players'
    cumulative trades.csv / reports files must not put them back after the archive and reset (tools/rollover.py)."""
    global ROUND_FLOOR
    import rollover
    ROUND_FLOOR = rollover.floor_for(game, (SIDE_GAMES.get(GAME_NAME) or {}).get("round_offset", 0))


def new_side_game(name):
    """A fresh data/<name>/game.json: a C$10,000 account per player, TSX benchmark from the close before the start."""
    cfg = SIDE_GAMES[name]
    reg = json.load(open(os.path.join(REPO, "data", "game.json"), encoding="utf-8"))
    if name == "leveraged":
        q = quote("^GSPTSE"); start, sdate, asof = q["price"], q["time"].date().isoformat(), iso(q["time"])
    else:
        sdate, start = close_before(BENCH_SYM, cfg["start"]); asof = sdate + "T16:00:00"
    extra = {"currency": CURRENCY, "market": "NYSE and Nasdaq"} if cfg.get("market") == "US" else {}
    return {"game": name, **extra, "round": {"Number": cfg.get("round", 1), "Start": cfg["start"], "End": cfg["end"],
                                                      **({"Days": rounds.describe(cfg["round"] + cfg.get("round_offset", 0), trading_day)["Days"]}
                                                         if cfg.get("round_offset") else {})},
            "allowed": sorted(cfg["allowed"]) if cfg.get("allowed") else "NYSE and Nasdaq stocks and ETFs (no 3x funds)",
            "updated": iso(now_et()),
            "standings": [{"Player": s["Player"], "Total value": START_CASH, "Return": 0.0, "Cash": START_CASH,
                           "Shares value": 0.0, "Vs TSX": 0.0, "Note": cfg["note"], "Rank": i + 1,
                           **({"Color": s["Color"]} if "Color" in s else {})} for i, s in enumerate(reg["standings"])],
            "benchmark": {"Index": INDEX, "Start": start, "Start date": sdate, "Latest": start,
                          "As of (ET)": asof, "Return": 0.0, "Source": f"Yahoo Finance ({BENCH_SYM})"},
            "positions": [], "race": [], "trades": [], "quotes": [], "lessons": [], "picks": []}


def side_game_can_start(name):
    """A side game's file is created after the close of the last trading day before its start (or on/after the start)."""
    n = now_et(); start = date.fromisoformat(SIDE_GAMES[name]["start"])
    if n.date() >= start:
        return True
    d = start - timedelta(days=1)
    while not trading_day(d):
        d -= timedelta(days=1)
    return n.date() > d or (n.date() == d and n.hour >= close_hour(d))


ALLIN_STARTS = ("2026-12-29", "2027-01-04")      # all-in weeks (person): Dec 29-31, then Round 3 Jan 4-8, Leveraged only
ALLIN_CHECK_FROM = (13, 0)     # the 12:45 PM scan's trades are in by 1:00 PM ET
ALLIN_BOTS = ("Jerry (ChatGPT)", "Gemini", "Grok", "Claude (AI)")     # the rule binds the bots, not the human player


def all_in_check(game, now):
    """Person's rule for the week of Dec 29-31 (Leveraged only): every bot keeps ALL its cash invested every day, by the
    12:45 PM scan (apart from cash too small for one more share). The referee never trades for a bot; it only records, once
    a day at 1:00 PM ET, whether each bot met it (game["allin"]), so the shortfall is visible and counted."""
    if GAME_NAME != "leveraged" or (game.get("round") or {}).get("Start") not in ALLIN_STARTS:
        return
    d = now.date().isoformat()
    if d not in (game["round"].get("Days") or []) or (now.hour, now.minute) < ALLIN_CHECK_FROM:
        return
    rows = game.setdefault("allin", [])
    prices = [q["price"] for q in (quote(t) for t in sorted(ALLOWED or LEVERAGED)) if q and q.get("price")]
    if not prices:
        return
    cheapest = min(prices)
    for s in game["standings"]:
        if s["Player"] not in ALLIN_BOTS or any(r["Date"] == d and r["Player"] == s["Player"] for r in rows):
            continue
        cash, total = float(s.get("Cash") or 0), float(s.get("Total value") or 0)
        met = cash < cheapest
        rows.append({"Date": d, "Player": s["Player"], "Cash": round(cash, 2), "Cash %": round(cash / total, 4) if total else 0.0,
                     "Met": met, "Checked (ET)": iso(now),
                     "Note": "All in by the 12:45 PM scan" if met else
                             f"Not all in: C${cash:,.2f} cash ({(cash / total * 100) if total else 0:.0f}% of the account) was still idle after the 12:45 PM scan"})
        print(f"  ALL-IN {d} {s['Player']}: {'met' if met else 'MISSED'} (cash C${cash:,.2f}, cheapest fund C${cheapest:,.2f})")


def new_leveraged_game():
    return new_side_game("leveraged")


def main():
    side = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--game=")), "regular")
    if side != "regular" and side not in SIDE_GAMES:
        print(f"There is no {side} game."); return 0
    if side != "regular":
        use_game(side)
        if side == "wallstreet" and os.path.exists(os.path.join(REPO, "data", "wallstreet", "PAUSED")) and "--force" not in sys.argv:
            print("Bots vs. Wall Street is paused (data/wallstreet/PAUSED): no scoring, trades or orders."); return 0
        early = not side_game_can_start(side)
        if not os.path.exists(GAME) and not early:     # before the start, create it only after today's close
            os.makedirs(os.path.dirname(GAME), exist_ok=True)
            with open(GAME, "w", encoding="utf-8") as f:
                json.dump(new_side_game(side), f, indent=1, ensure_ascii=False); f.write("\n")
            print(f"Started data/{side}/game.json")
        if now_et().date().isoformat() < SIDE_GAMES[side]["start"] and "--force" not in sys.argv:
            if side == "wallstreet" and os.path.exists(GAME) and "--dry" not in sys.argv:
                try:     # so the shared US scan is ready for the first scan of Day 1
                    print(f"data/wallstreet/quotes.json: {write_us_quotes(now_et())} quotes")
                except Exception as e:
                    print(f"US quotes file failed: {e}")
            print(f"The {side} game starts {SIDE_GAMES[side]['start']}; nothing to score yet."); return 0
    if side == "regular" and os.path.exists(os.path.join(REPO, "data", "BAY-PAUSED")) and "--force" not in sys.argv:
        print("Bots vs. Bay Street (Regular) is paused (data/BAY-PAUSED): no scoring, trades or orders."); return 0
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    force = "--force" in sys.argv
    mode = args[0] if args else "scan"
    now = now_et(); today = now.date()
    if not trading_day(today) and not force and mode not in ("radar", "rollover"):
        print(f"{today} is not a TSX trading day; nothing to do."); return 0
    if not force:
        if mode == "scan" and (now.hour, now.minute) < (9, 45):
            print("Before the first scan; nothing to do."); return 0
        if mode == "scan" and now.hour >= close_hour(today):
            mode = "close"
        if mode == "close" and now.hour < close_hour(today):
            print("Market still open; close run skipped."); return 0
    game = json.load(open(GAME, encoding="utf-8"))
    log = json.load(open(LOG, encoding="utf-8")) if os.path.exists(LOG) else {"rejected": []}
    ensure_players(game)
    stamp_round(game)
    set_floor(game)
    before = json.dumps(game, sort_keys=True)
    nrej = len(log["rejected"])

    if mode == "rollover":                     # archive a finished round and reset the game (tools/rollover.py)
        import rollover
        changed = rollover.run(sys.modules[__name__], game, now, dry, force)
        if changed and not dry:
            if GAME_NAME == "regular":
                update_votes(game, now)
            with open(GAME, "w", encoding="utf-8") as f:
                json.dump(game, f, indent=1, ensure_ascii=False); f.write("\n")
        elif changed:
            print("(dry run, nothing written)")
        return 0
    if mode == "prices":                       # 15-minute price-only refresh: no trades, orders, reports or alerts
        if not force and not ((9, 30) <= (now.hour, now.minute) and now.hour * 60 + now.minute <= close_hour(today) * 60 + 15):
            print("Market closed; price refresh skipped."); return 0
        # Stop-loss / take-profit orders are checked on every refresh too (person's ask, Dec 15).
        if not dry:      # the human player's relayed trades don't wait for the next hourly scan (bots' trades do)
            global BOT_FILES
            all_files = BOT_FILES
            BOT_FILES = {pl: v for pl, v in all_files.items() if pl in JOINERS}
            try:
                for x in ingest(game, log, today):
                    print(f"  HUMAN TRADE {x}")
            finally:
                BOT_FILES = all_files
            if len(log["rejected"]) != nrej:
                with open(LOG, "w", encoding="utf-8") as f:
                    json.dump(log, f, indent=1, ensure_ascii=False); f.write("\n")
        fired = run_orders(game, now) if not dry else []
        if fired:
            added = ingest(game, log, today)
            for x in fired:
                print(f"  ORDER FIRED {x}")
            with open(LOG, "w", encoding="utf-8") as f:
                json.dump(log, f, indent=1, ensure_ascii=False); f.write("\n")
            with open("/tmp/orders-fired", "a") as f:    # tells the workflow to send the usual trade alerts
                f.write("\n".join(added) + "\n")
        missing = reprice(game, "scan", today)
        if GAME_NAME != "regular":
            hold_benchmark(game, "scan", today)
        all_in_check(game, now)
        if game.get("radar"):     # refresh only Best calls' prices; crowd/alert state waits for the hourly run
            tmp = json.loads(json.dumps(game))
            build_radar(tmp, game["radar"], now)
            game["radar"]["Best calls"] = tmp["radar"]["Best calls"]
        game["updated"] = iso(now)
        game.setdefault("referee", {})["Last price refresh (ET)"] = iso(now)
        print(f"Prices refreshed {iso(now)} ET ({GAME_NAME}). Missing quotes: {missing or 'none'}.")
        if not dry and GAME_NAME == "wallstreet":
            try:
                print(f"data/wallstreet/quotes.json: {write_us_quotes(now)} quotes")
            except Exception as e:
                print(f"US quotes file failed: {e}")
        if not dry and GAME_NAME == "regular":
            try:
                print(f"data/quotes.json: {write_quotes(now)} quotes")
            except Exception as e:
                print(f"Quotes file failed: {e}")
        if not dry:
            with open(GAME, "w", encoding="utf-8") as f:
                json.dump(game, f, indent=1, ensure_ascii=False); f.write("\n")
        return 0
    if mode == "radar":                        # radar (and votes) only: no trades, prices or race point
        build_radar(game, game.get("radar"), now)
        if GAME_NAME == "regular":
            update_votes(game, now)
        if not dry:
            with open(GAME, "w", encoding="utf-8") as f:
                json.dump(game, f, indent=1, ensure_ascii=False); f.write("\n")
        print(json.dumps(game["radar"], indent=1)[:600]); return 0
    added = ingest(game, log, today)
    fired = run_orders(game, now) if mode == "scan" and not dry else []
    if fired:
        added += ingest(game, log, today)
    merge_reports(game)
    missing = reprice(game, mode, today)
    if GAME_NAME != "regular":
        hold_benchmark(game, mode, today)
    all_in_check(game, now)
    report_status(game, mode, today)
    build_radar(game, json.loads(before).get("radar"), now)
    if GAME_NAME == "regular":
        update_votes(game, now)
    game["updated"] = iso(now)
    game["referee"] = {"Last run (ET)": iso(now), "Mode": mode,
                       "Missing quotes": missing, "Trades added": added}
    if fired:
        game["referee"]["Orders fired"] = fired
    if not dry:
        try:
            import sectors
            srows = [] if GAME_NAME == "wallstreet" else sectors.table()   # TSX sectors; the US scan has sector ETFs
        except Exception as e:
            print(f"Sector table failed: {e}"); srows = []
        write_tools(game, now, srows)
        try:
            if GAME_NAME == "wallstreet":
                print(f"data/wallstreet/quotes.json: {write_us_quotes(now)} quotes")
            else:
                print(f"data/quotes.json: {write_quotes(now)} quotes")
        except Exception as e:
            print(f"Quotes file failed: {e}")

    print(f"Mode {mode}, {iso(now)} ET. Trades added: {added or 'none'}. Missing quotes: {missing or 'none'}.")
    for x in fired:
        print(f"  ORDER FIRED {x}")
    for x in log["rejected"][nrej:]:
        print(f"  REJECTED {x['player']} {x['row'].get('action')} {x['row'].get('shares')} {x['row'].get('ticker')}: {x['reason']}")
    for s in game["standings"]:
        print(f"  {s['Rank']}. {s['Player']}: ${s['Total value']:,.2f} ({s['Return']*100:+.2f}%), report: {s.get('Report')}")
    if dry:
        print("(dry run, nothing written)"); return 0
    if json.dumps(game, sort_keys=True) != before:
        with open(GAME, "w", encoding="utf-8") as f:
            json.dump(game, f, indent=1, ensure_ascii=False); f.write("\n")
    if len(log["rejected"]) != nrej:
        with open(LOG, "w", encoding="utf-8") as f:
            json.dump(log, f, indent=1, ensure_ascii=False); f.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
