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
GAME = os.path.join(REPO, "data", "game.json")
LOG = os.path.join(REPO, "data", "referee-log.json")
UA = {"User-Agent": "Mozilla/5.0"}
INDEX = "S&P/TSX Composite"
START_CASH = 10000.0

# Each bot's own trade and daily files (Jerry's format, see jerry/README or JERRY-FILES.md).
BOT_FILES = {
    "Jerry (ChatGPT)": ("jerry/trades.csv", "jerry/daily.csv"),
    "Gemini": ("bots/gemini/trades.csv", "bots/gemini/daily.csv"),
    "Grok": ("bots/grok/trades.csv", "bots/grok/daily.csv"),
    "Claude (AI)": ("bots/claude/trades.csv", "bots/claude/daily.csv"),
}

# TSX closed (2026-2027). Early close 1 PM ET on Dec 24 and Dec 31? Only Dec 24 is early in 2026.
HOLIDAYS = {"2026-12-25", "2026-12-28", "2027-01-01", "2027-02-15", "2027-03-26", "2027-05-24",
            "2027-07-01", "2027-08-02", "2027-09-06", "2027-10-11", "2027-12-27", "2027-12-28"}
EARLY_CLOSE = {"2026-12-24": 13, "2027-12-24": 13}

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
    """Reason a Venture buy breaks the safeguards, or None."""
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
            "exchange": "TSX Venture" if is_venture(sym) else "TSX", "dollar_volume": dollar_vol}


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


def quote(sym):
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
        for r in read_csv(tfile):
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
            last = max((parse_time(t.get("Decision time (ET)")) for t in game["trades"] if t.get("Player") == player
                        and parse_time(t.get("Decision time (ET)"))), default=None)
            if last and when < last:
                reject("decision time is earlier than the player's last logged trade (backdated)"); continue
            if when > now_et() + timedelta(minutes=5):
                reject("decision time is in the future"); continue
            if accepted is None and when > trade_deadline(when.date()):
                reject(f"decided at {when:%-I:%M %p} ET, after the {trade_deadline(when.date()):%-I:%M %p} ET last-trade time"); continue
            q = quote(ticker)
            if not q:
                reject("not a TSX or TSX Venture symbol the referee can quote (CSE and other exchanges aren't allowed)"); continue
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


# ---------------------------------------------------------------- step 1b: API bots' 4 PM quote and lesson
def keep_bot_rows(game, old):
    """For tools/build.py: a game.json rebuilt from the tracker keeps the bot trades, quotes,
    lessons and report status the referee already published, until the tracker catches up."""
    log = {"rejected": []}
    ingest(game, log, now_et().date(), accepted=old.get("trades", []))
    merge_reports(game)
    for s in game["standings"]:
        o = next((x for x in old.get("standings", []) if x["Player"] == s["Player"]), {})
        if "Report" in o and "Report" not in s:
            s["Report"] = o["Report"]
    if any(t.get("Player") for t in game["trades"]):
        totals(game)
    if "referee" in old:
        game.setdefault("referee", old["referee"])
    for k in ("radar", "votes"):
        if k in old:
            game.setdefault(k, old[k])


def merge_reports(game):
    for player, (tfile, _) in BOT_FILES.items():
        p = os.path.join(REPO, os.path.dirname(tfile), "reports.jsonl")
        if not os.path.exists(p):
            continue
        for line in open(p, encoding="utf-8"):
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if r.get("Quote") and not any(q.get("Player") == player and str(q.get("Date", ""))[:10] == r["Date"]
                                          for q in game.setdefault("quotes", [])):
                game["quotes"].append({"Date": r["Date"], "Player": player, "Quote": r["Quote"]})
            if r.get("Lesson") and not any(l.get("Player") == player and l.get("Lesson") == r["Lesson"]
                                           for l in game.setdefault("lessons", [])):
                game["lessons"].append({"Time": r["Time"], "Player": player, "Lesson": r["Lesson"],
                                        "Evidence": r.get("Evidence", ""), "Action": r.get("Action", "")})


# ---------------------------------------------------------------- step 2-4: prices, totals, race
def totals(game):
    b = game["benchmark"]
    for s in game["standings"]:
        sv = r2(sum(p["Value"] for p in game["positions"] if p["Player"] == s["Player"]))
        s["Shares value"] = sv
        s["Total value"] = r2(s["Cash"] + sv + float(s.get("Dividends") or 0))
        s["Return"] = s["Total value"] / START_CASH - 1
        s["Vs TSX"] = s["Return"] - b["Return"]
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
    b = game["benchmark"]
    q = quote("^GSPTSE")
    if q:
        b["Latest"] = q["price"]; b["As of (ET)"] = iso(q["time"])
        b["Return"] = q["price"] / b["Start"] - 1; b["Source"] = f"{q['source']} (^GSPTSE)"
    else:
        missing.append("^GSPTSE")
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


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    force = "--force" in sys.argv
    mode = args[0] if args else "scan"
    now = now_et(); today = now.date()
    if not trading_day(today) and not force and mode != "radar":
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
    before = json.dumps(game, sort_keys=True)
    nrej = len(log["rejected"])

    if mode == "radar":                        # radar (and votes) only: no trades, prices or race point
        build_radar(game, game.get("radar"), now)
        update_votes(game, now)
        if not dry:
            with open(GAME, "w", encoding="utf-8") as f:
                json.dump(game, f, indent=1, ensure_ascii=False); f.write("\n")
        print(json.dumps(game["radar"], indent=1)[:600]); return 0
    added = ingest(game, log, today)
    merge_reports(game)
    missing = reprice(game, mode, today)
    report_status(game, mode, today)
    build_radar(game, json.loads(before).get("radar"), now)
    update_votes(game, now)
    game["updated"] = iso(now)
    game["referee"] = {"Last run (ET)": iso(now), "Mode": mode,
                       "Missing quotes": missing, "Trades added": added}

    print(f"Mode {mode}, {iso(now)} ET. Trades added: {added or 'none'}. Missing quotes: {missing or 'none'}.")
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
