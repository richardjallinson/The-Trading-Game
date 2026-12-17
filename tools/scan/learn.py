#!/usr/bin/env python3
"""Learning tools, the same for every player (data/learning.json). No AI: plain numbers from public prices
and the referee's own trade log, so it costs nothing and every bot, Jerry, Claude and Richard read the same file.

  python3 -I tools/scan/learn.py [OUT.json]      build (default data/learning.json)
  import learn; learn.block(player, mode, tickers)  short text for a prompt

What it holds (spec: /mnt/project-files/automation/LEARNING-SPEC.md):
1. post_mortems: each player's trades from the last 5 trading days in both games, with what the stock did next
   (next close, 3 days later, now) and a plain verdict. Players write one rule from it in their 4 PM report.
2. backtests: for every stock/ETF in the shared watch list, how simple setups worked over the last year
   (after a 3% drop day, a 3% jump day, RSI under 30, a 20-day high, 3 down days in a row): how often, the
   average move 1 and 5 days later, and how often it was up 5 days later. "Today" lists setups firing now.
3. mistakes: each player's "don't do this again" list from their own losing trades, sales that were followed by a
   big rise, and buys followed by a big drop, plus which kinds of trades have worked for them.
4. market_mood: how each TSX sector moved with oil, the US 10-year yield, the S&P 500 and the Canadian dollar over
   the last 60 trading days (beta = sector % move per 1% move in the driver, and the correlation).
"""
import json
import math
import os
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import scorecard  # noqa: E402

ET = ZoneInfo("America/Toronto")
UA = {"User-Agent": "Mozilla/5.0 (bots-vs-bay-street referee)"}
SECTORS = [("XEG", "Energy"), ("ZEB", "Banks"), ("XFN", "Financials"), ("XGD", "Gold miners"), ("XMA", "Materials"),
           ("XIT", "Tech"), ("ZIN", "Industrials"), ("XUT", "Utilities"), ("XRE", "Real estate"), ("XST", "Consumer staples"),
           ("^GSPTSE", "TSX index")]
DRIVERS = [("CL=F", "Oil"), ("^TNX", "US 10-yr yield"), ("^GSPC", "S&P 500"), ("CADUSD=X", "Canadian dollar")]
GAMES = [("Regular", "data/game.json"), ("Leveraged", "data/leveraged/game.json")]


def now_et():
    return datetime.now(ET)


def ysym(t):
    t = t.strip()
    if t.startswith("^") or "=" in t:
        return t
    if t.endswith(":V") or t.endswith(".V"):
        return t[:-2].replace(".", "-") + ".V"
    return t.replace(".", "-") + ".TO"


def history(sym, rng="1y"):
    """[(date, close)] daily, oldest first, completed days only (today's bar dropped until the close)."""
    url = f"https://query1.finance.yahoo.com/v8/finance/chart/{urllib.request.quote(ysym(sym))}?interval=1d&range={rng}"
    try:
        r = json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20))["chart"]["result"][0]
        raw = [(datetime.fromtimestamp(t, ET).date(), c) for t, c in zip(r["timestamp"], r["indicators"]["quote"][0]["close"]) if c]
        # Share consolidations/splits (BetaPro ETFs have them) show as huge one-day jumps: rescale the earlier closes.
        out, k = [], 1.0
        for i in range(len(raw) - 1, -1, -1):
            if i < len(raw) - 1:
                jump = raw[i + 1][1] / raw[i][1]
                if jump > 1.8 or jump < 0.55:
                    k *= jump
            out.append((raw[i][0], raw[i][1] * k))
        out.reverse()
        n = now_et()
        if out and out[-1][0] == n.date() and (n.hour, n.minute) < (16, 0):
            out = out[:-1]
        return out
    except Exception:
        return []


def watch_tickers():
    out = []
    for line in open(os.path.join(HERE, "watchlist.txt"), encoding="utf-8"):
        if line.startswith("#"):
            continue
        out += line.split()
    return list(dict.fromkeys(out))


# ------------------------------------------------------------------ 2. backtests
def rsi(closes, n=14):
    out = [None] * len(closes)
    g = l = 0.0
    for i in range(1, len(closes)):
        d = closes[i] - closes[i - 1]
        up, dn = max(d, 0), max(-d, 0)
        if i <= n:
            g += up / n; l += dn / n
            if i == n:
                out[i] = 100 - 100 / (1 + g / l) if l else 100
        else:
            g = (g * (n - 1) + up) / n; l = (l * (n - 1) + dn) / n
            out[i] = 100 - 100 / (1 + g / l) if l else 100
    return out


SETUPS = ["Drop day (-3% or worse)", "Jump day (+3% or more)", "RSI under 30", "New 20-day high", "3 down days in a row"]


def setups_on(closes, r, i):
    if i < 20:
        return []
    ch = closes[i] / closes[i - 1] - 1
    s = []
    if ch <= -0.03: s.append(SETUPS[0])
    if ch >= 0.03: s.append(SETUPS[1])
    if r[i] is not None and r[i] < 30: s.append(SETUPS[2])
    if closes[i] > max(closes[i - 20:i]): s.append(SETUPS[3])
    if closes[i] < closes[i - 1] < closes[i - 2] < closes[i - 3]: s.append(SETUPS[4])
    return s


def backtest(ticker, hist):
    closes = [c for _, c in hist]
    if len(closes) < 60:
        return None
    r = rsi(closes)
    rec = {s: [] for s in SETUPS}
    for i in range(20, len(closes) - 5):
        for s in setups_on(closes, r, i):
            rec[s].append((closes[i + 1] / closes[i] - 1, closes[i + 5] / closes[i] - 1))
    base = [closes[i + 5] / closes[i] - 1 for i in range(len(closes) - 5)]
    daily = [closes[i] / closes[i - 1] - 1 for i in range(1, len(closes))]
    mean = sum(daily) / len(daily)
    pc = lambda x: round(x * 100, 2)
    rows = []
    for s, v in rec.items():
        if len(v) >= 3:
            rows.append({"Setup": s, "Times": len(v), "Avg next day %": pc(sum(a for a, _ in v) / len(v)),
                         "Avg 5 days %": pc(sum(b for _, b in v) / len(v)),
                         "Up after 5 days": round(sum(1 for _, b in v if b > 0) / len(v), 2)})
    return {"Ticker": ticker, "Days": len(closes), "As of": str(hist[-1][0]), "Year %": pc(closes[-1] / closes[0] - 1),
            "Daily swing %": pc(math.sqrt(sum((d - mean) ** 2 for d in daily) / len(daily))),
            "Any 5 days %": pc(sum(base) / len(base)), "Any 5 days up": round(sum(1 for b in base if b > 0) / len(base), 2),
            "Today": setups_on(closes, r, len(closes) - 1), "Setups": rows}


# ------------------------------------------------------------------ 4. market mood
def returns(hist):
    return {d: hist[i][1] / hist[i - 1][1] - 1 for i, (d, _) in enumerate(hist) if i}


def mood(H):
    out = []
    drv = {name: returns(H[s][-61:]) for s, name in DRIVERS if H.get(s)}
    if "US 10-yr yield" in drv:   # yield: use the change in points x10 so "1" = a 0.1-point move
        h = H["^TNX"][-61:]
        drv["US 10-yr yield"] = {h[i][0]: (h[i][1] - h[i - 1][1]) * 10 / 100 for i in range(1, len(h))}
    for sym, name in SECTORS:
        if not H.get(sym):
            continue
        sr = returns(H[sym][-61:])
        row = {"Sector": name, "Symbol": sym}
        for dname, dr in drv.items():
            days = [d for d in sr if d in dr]
            if len(days) < 20:
                continue
            x = [dr[d] for d in days]; y = [sr[d] for d in days]
            mx, my = sum(x) / len(x), sum(y) / len(y)
            sxy = sum((a - mx) * (b - my) for a, b in zip(x, y)); sxx = sum((a - mx) ** 2 for a in x); syy = sum((b - my) ** 2 for b in y)
            if sxx and syy:
                row[dname] = {"Beta": round(sxy / sxx, 2), "Corr": round(sxy / math.sqrt(sxx * syy), 2)}
        out.append(row)
    return out


def mood_text(rows):
    lines = []
    for r in rows:
        parts = []
        for d, label in (("Oil", "oil"), ("US 10-yr yield", "+0.1pt 10-yr"), ("S&P 500", "S&P"), ("Canadian dollar", "C$")):
            v = r.get(d)
            if v and abs(v["Corr"]) >= 0.3:
                parts.append(f"{v['Beta']:+.2f}% per 1% {label} (corr {v['Corr']:+.2f})" if d != "US 10-yr yield"
                             else f"{v['Beta']:+.2f}% per {label} (corr {v['Corr']:+.2f})")
        lines.append(f"  {r['Sector']} ({r['Symbol']}): " + ("; ".join(parts) if parts else "moves on its own (no strong link)"))
    return lines


# ------------------------------------------------------------------ 1 + 3. post-mortems and mistakes
def close_on_or_after(hist, d, k=0):
    idx = [i for i, (x, _) in enumerate(hist) if x >= d]   # an intraday trade is judged from that day's close
    return hist[idx[k]][1] if len(idx) > k else None


def post_mortems(trades, H, game_name, since):
    out = []
    for t in trades:
        act = str(t.get("Action", "")).capitalize()
        if act not in ("Buy", "Sell") or str(t.get("Decision time (ET)", ""))[:10] < since:
            continue
        tk, px = t["Ticker"], float(t["Price (C$)"])
        h = H.get(tk) or []
        d = datetime.fromisoformat(str(t["Decision time (ET)"])[:10]).date()
        nxt, three = close_on_or_after(h, d, 0), close_on_or_after(h, d, 2)
        last = h[-1][1] if h else None
        chg = lambda p: round((p / px - 1) * 100, 2) if p else None
        now_ch = chg(last) if last and h[-1][0] >= d else None
        if now_ch is None:
            verdict = "Too early to judge (no close since)."
        elif act == "Buy":
            verdict = "Good buy so far." if now_ch > 0.5 else ("Bad buy so far." if now_ch < -0.5 else "Flat so far.")
        else:
            verdict = ("Sold too early: it kept rising." if now_ch > 1 else
                       "Good sale: it fell after." if now_ch < -0.5 else "Sale was about right.")
        out.append({"Game": game_name, "Time (ET)": t["Decision time (ET)"], "Action": act, "Ticker": tk,
                    "Shares": t.get("Shares"), "Price": px, "Reason": (t.get("Notes") or "")[:140],
                    "Next close %": chg(nxt), "3 days later %": chg(three), "Since %": now_ch, "Verdict": verdict})
    return out


def mistakes(game, player, pms, game_name):
    card = scorecard.card(game, player)
    out = []
    # Losing round trips, from the scorecard's own matching.
    trades = sorted([t for t in game.get("trades", []) if t.get("Player") == player], key=lambda t: str(t.get("Decision time (ET)")))
    lots = {}
    for t in trades:
        act = str(t.get("Action", "")).capitalize()
        if act == "Buy":
            lots.setdefault(t["Ticker"], []).append((float(t["Price (C$)"]), t.get("Notes") or ""))
        elif act == "Sell" and lots.get(t["Ticker"]):
            cost, why = lots[t["Ticker"]][0]
            pct = (float(t["Price (C$)"]) / cost - 1) * 100
            if pct < -1:
                out.append({"Game": game_name, "Ticker": t["Ticker"], "What": f"Lost {pct:.1f}% round trip",
                            "Kind": scorecard.kind_of(t["Ticker"], why), "Bought because": why[:120]})
            if not any(x for x in game.get("positions", []) if x.get("Player") == player and x.get("Ticker") == t["Ticker"]):
                lots[t["Ticker"]] = []
    for p in pms:
        if p["Action"] == "Sell" and (p["Since %"] or 0) >= 4:
            out.append({"Game": game_name, "Ticker": p["Ticker"], "What": f"Sold, then it rose {p['Since %']:.1f}%",
                        "Kind": "Sold too early", "Bought because": p["Reason"]})
        if p["Action"] == "Buy" and (p["Next close %"] or 0) <= -3:
            out.append({"Game": game_name, "Ticker": p["Ticker"], "What": f"Bought, then it fell {p['Next close %']:.1f}% by the next close",
                        "Kind": scorecard.kind_of(p["Ticker"], p["Reason"]), "Bought because": p["Reason"]})
    kinds = [f"{k['Kind']}: {k['Closed']} closed, {k['Win rate']*100:.0f}% wins, avg {k['Average %']:+.2f}%"
             for k in card.get("By kind", []) if k.get("Closed")]
    return out[-8:], kinds


def build(out_path):
    n = now_et()
    games = {}
    for name, rel in GAMES:
        try:
            games[name] = json.load(open(os.path.join(REPO, rel), encoding="utf-8"))
        except (OSError, ValueError):
            pass
    traded = {t["Ticker"] for g in games.values() for t in g.get("trades", []) if t.get("Ticker")}
    held = {p["Ticker"] for g in games.values() for p in g.get("positions", [])}
    wl = watch_tickers()
    syms = list(dict.fromkeys(wl + sorted(traded | held) + [s for s, _ in SECTORS] + [s for s, _ in DRIVERS]))
    with ThreadPoolExecutor(8) as ex:
        H = dict(zip(syms, ex.map(history, syms)))
    tests = {}
    for t in dict.fromkeys(wl + sorted(held)):
        b = backtest(t, H.get(t) or [])
        if b:
            tests[t.replace(":V", ".V")] = b
    since = (n.date() - timedelta(days=8)).isoformat()
    players = {}
    for gname, g in games.items():
        for s in g.get("standings", []):
            pl = s["Player"]
            mine = [t for t in g.get("trades", []) if t.get("Player") == pl]
            pms = post_mortems(mine, H, gname, since)
            ms, kinds = mistakes(g, pl, pms, gname)
            e = players.setdefault(pl, {"Post-mortems": [], "Mistakes": [], "What has worked": []})
            e["Post-mortems"] += pms
            e["Mistakes"] += ms
            e["What has worked"] += [f"{gname} {k}" for k in kinds]
    data = {"updated": n.strftime("%Y-%m-%dT%H:%M:%S"), "date": n.date().isoformat(),
            "about": "Shared learning tools: same numbers for every player. Prices from Yahoo Finance (daily closes).",
            "post_mortems_and_mistakes": players, "backtests": tests, "market_mood": mood(H)}
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False); f.write("\n")
    print(f"Learning: {len(tests)} backtests, {len(players)} players, {len(data['market_mood'])} sectors.")


# ------------------------------------------------------------------ prompt block
def block(player, mode, tickers=(), path=None):
    """Short text for a player's prompt (kept small: Gemini's credit is tight)."""
    try:
        d = json.load(open(path or os.path.join(REPO, "data", "learning.json"), encoding="utf-8"))
    except (OSError, ValueError):
        return ""
    me = d.get("post_mortems_and_mistakes", {}).get(player, {})
    L = [f"LEARNING TOOLS (shared file data/learning.json, same for every player; as of {d.get('updated', '')[:16].replace('T', ' ')} ET):"]
    if mode == "report":
        pm = me.get("Post-mortems", [])[-10:]
        L += ["YOUR POST-MORTEM (your trades this week, both games, and what the stock did next):"]
        L += [f"  {p['Game']} {p['Time (ET)'][5:16]} {p['Action']} {p['Ticker']} @ {p['Price']}: next close "
              f"{p['Next close %'] if p['Next close %'] is not None else '-'}%, since {p['Since %'] if p['Since %'] is not None else '-'}%. "
              f"{p['Verdict']}" for p in pm] or ["  no trades this week"]
        L += ["Make your lesson ONE rule to keep, drawn from this post-mortem (what to repeat or never do again)."]
    ms = me.get("Mistakes", [])[-5:]
    L += ["YOUR MISTAKE MEMORY (don't repeat these):"]
    L += [f"  {m['Game']} {m['Ticker']}: {m['What']} ({m['Kind']})" for m in ms] or ["  none yet"]
    if me.get("What has worked"):
        L += ["WHAT HAS WORKED FOR YOU (by kind of trade): " + "; ".join(me["What has worked"][:6])]
    if mode == "scan":
        bt = d.get("backtests", {})
        def edge(b):   # how unusual today's setup has been for this stock (vs any 5 days), with enough history
            rows = [s for s in b["Setups"] if s["Setup"] in b["Today"] and s["Times"] >= 8]
            return max([abs(s["Avg 5 days %"] - b["Any 5 days %"]) for s in rows] or [0])
        firing = sorted([t for t, b in bt.items() if b.get("Today") and edge(b) > 0], key=lambda t: -edge(bt[t]))
        want = [t for t in dict.fromkeys(list(tickers) + firing) if t in bt][:12]
        L += ["BACKTEST (last year; before you buy, check how that setup has worked for that stock):"]
        for t in want:
            b = bt[t]
            today = [s for s in b["Setups"] if s["Setup"] in b.get("Today", [])]
            if today:
                s = today[0]
                L.append(f"  {t}: today = {s['Setup']}; past {s['Times']}x: avg {s['Avg 5 days %']:+.2f}% after 5 days, "
                         f"up {s['Up after 5 days']*100:.0f}% of the time (any 5 days: {b['Any 5 days %']:+.2f}%, up {b['Any 5 days up']*100:.0f}%)")
            else:
                L.append(f"  {t}: no setup today; daily swing {b['Daily swing %']}%, year {b['Year %']:+.1f}%")
        L += ["MARKET MOOD (how each sector moved with the drivers, last 60 days):"] + mood_text(d.get("market_mood", []))
    return "\n".join(L)


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "data", "learning.json"))
