#!/usr/bin/env python3
"""One turn for a bot that plays through its official API (Gemini, Grok, ...).

  python3 -I tools/bot_turn.py gemini scan     an hourly scan (may trade)
  python3 -I tools/bot_turn.py grok report     the 4 PM report (quote of the day + lesson + daily row)
  python3 -I tools/bot_turn.py gemini brief    the 9:00 AM morning brief (news only, no trades)
  add --dry to print the prompt and answer without writing files

Every bot gets exactly the same market packet (tools/scan/scan.py, the shared playbook,
standings and every player's holdings) plus its own web search, so the contest stays a
test of judgment. The bot only decides WHAT to trade; the price is the referee's own
Yahoo quote at that moment (with its time), so no bot can use a made-up or old price.

Writes, in Jerry's file format:
  bots/<bot>/trades.csv   new trades (the referee checks them and adds them to game.json)
  bots/<bot>/daily.csv    one row per day at the report
  bots/<bot>/orders.csv   stop-loss / take-profit orders (the referee fires them, see referee.py)
  bots/<bot>/brief.md     today's 9:00 AM morning brief (read again at every scan that day)
  bots/<bot>/log.jsonl    each turn's raw answer, for the record
  bots/<bot>/reports.jsonl  the 4 PM quote of the day and lesson (the referee copies them into game.json)
This script never writes data/game.json itself; only the referee does.

Secrets (repo Settings > Secrets and variables > Actions): GEMINI_API_KEY, XAI_API_KEY.
Optional variables: GEMINI_MODEL, GROK_MODEL.
"""
import csv, json, os, re, subprocess, sys, urllib.request
from datetime import datetime
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "scan"))
import referee  # noqa: E402  (same folder; quotes and game helpers)
import rounds  # noqa: E402  (the round calendar)

BOTS = {
    "gemini": {"player": "Gemini", "key": "GEMINI_API_KEY", "model_var": "GEMINI_MODEL", "model": "gemini-4-carbon"},
    "grok": {"player": "Grok", "key": "XAI_API_KEY", "model_var": "GROK_MODEL", "model": "grok-4.7"},
}
CSV_HEAD = ["decision_time_et", "company", "ticker", "action", "shares", "price_cad", "total_cad",
            "cash_left_cad", "quote_time_et", "quote_source", "notes"]
DAILY_HEAD = ["date", "cash_cad", "holdings_value_cad", "dividends_cad", "total_value_cad", "note"]

RULES = """RULES (from the referee):
- You have a C$10,000 paper account. TSX-listed shares and ETFs (including TSX 2x leveraged/inverse ETFs
  such as HOU/HOD/HNU/HND, held 1-3 days) and, from Dec 14, TSX Venture Exchange stocks.
  Write a Venture ticker with ".V" (e.g. "ABC.V"); plain tickers mean the TSX. CSE and US listings are not allowed.
  Venture safeguards: the stock must trade at least C$100,000 a day (20-day average) and cost at least C$0.10; buys fill 1% above the last
  price and sells 1% below (the spread); one Venture stock can be at most 25% of your account after a buy.
- Cash only: no margin, short selling or options. No commissions.
- Last trade of the day is 3:55 PM ET (12:55 PM on Dec 24). If it's after 3:30 PM, this is your last chance to trade today.
- Whole shares only. You can't spend more cash than you have or sell shares you don't own.
- The referee fills your trade at its own delayed (~15 min) Yahoo Finance quote at this moment, not at a price you name.
- Value = cash + holdings at market + dividends. Highest value at the end of the round wins; you're also compared with the TSX.
- Stop-loss / take-profit orders: you may set, for any stock you hold, "sell all if it falls to X" and/or
  "sell all if it rises to Y" (a C$ price, or a percent of your average cost such as "8%"). The referee checks
  them with its own quote every 15 minutes (:05, :20, :35, :50) until the last-trade time and sells the whole position at its normal
  sell price if a level is reached. An order is used once; setting a new one for a stock replaces the old one.
- Doing nothing is a valid choice. Trade only when you have a reason."""

ASK_SCAN = """It is the {when} scan. Decide whether to trade now.
Answer with ONLY one JSON object, no other text:
{{"trades": [{{"action": "Buy" or "Sell", "ticker": "TSX symbol without .TO, or Venture symbol ending .V", "shares": whole number,
  "reason": "one plain-English sentence a non-trader understands"}}],
 "watch": [{{"ticker": "symbol (.V for Venture)", "name": "company", "reason": "one plain sentence: why you're watching it and what would make you buy"}}],
 "summary": "one or two plain sentences on what you saw and why you did or didn't trade"}}
Optional "orders": [{{"ticker": "a stock you hold or are buying now", "stop_loss": "a C$ price like 21.50, or a percent below your average cost like 8%, or empty",
  "take_profit": "a C$ price, or a percent above your average cost like 12%, or empty", "note": "short reason"}}] replaces your standing
  order for that stock (both empty cancels it). Leave "orders" out to keep your standing orders as they are.
Use "trades": [] to hold. "watch" = up to 5 stocks you're watching but not buying yet (your own list; other players don't see it in their prompts)."""

ASK_REPORT = """It is the 4 PM daily report. No trading now.
Answer with ONLY one JSON object, no other text:
{{"quote": "one short, friendly trash-talk line aimed at the other players (no profanity)",
 "lesson": "one lesson from today, plain English",
 "evidence": "what happened today that taught you this",
 "action": "what you'll do differently tomorrow",
 "summary": "one or two plain sentences on your day"}}"""


BRIEF_CHECKLIST = """It is 9:00 AM ET, before the TSX opens. Write YOUR OWN morning brief for today. News only: you can't trade now;
you'll read this brief at every scan today, starting 9:45. Cover, in this order, only what matters today:
1. Economic releases: today's 8:30 AM US/Canada numbers, any Bank of Canada / Fed event, and on Wednesdays the 10:30 AM EIA oil inventories.
2. Earnings and ex-dividend dates today or this week for TSX names you hold or watch (the packet lists ex-dividend dates).
3. Catalyst news: analyst upgrades/downgrades and price-target changes, mergers and takeovers, big contracts, guidance changes.
4. Insider buying clusters (SEDI) on TSX names, if any (low weight).
5. Overnight cues: US futures, the Canadian dollar, Asia and Europe closes, oil and gold (the packet's market drivers).
6. News on YOUR holdings and YOUR watch list (listed below).
Then: 3-5 bullets of what you plan to look for at the 9:45 scan.
Use web search for the news: at most 5 searches this turn (the referee pays for each one).
Answer with ONLY one JSON object, no other text:
{"brief": "the brief as short plain-English bullet lines starting with '- ', at most 300 words",
 "summary": "one plain sentence: the one thing that matters most today"}"""


def section(text, start, stop=None):
    """One section of the scan packet, from the line starting with `start` up to the next blank-line-separated header."""
    i = text.find(start)
    if i < 0:
        return ""
    j = text.find("\n\n", i)
    if stop:
        k = text.find(stop, i + len(start))
        j = k if k > 0 else j
    return text[i:j if j > 0 else None].strip()


def brief_today(bot, today):
    p = os.path.join(REPO, "bots", bot, "brief.md")
    if not os.path.exists(p):
        return ""
    txt = open(p, encoding="utf-8").read()
    return txt if today.isoformat() in txt.split("\n", 1)[0] else ""


def my_orders(player, game):
    try:
        return [o for o in referee.active_orders(game) if o["Player"] == player]
    except Exception:
        return []


LEV_GAME = os.path.join(REPO, "data", "leveraged", "game.json")
LEV = None   # the leveraged game (data/leveraged/game.json), loaded in main() when it exists

LEV_RULES = """SECOND ACCOUNT: THE LEVERAGED GAME (separate C$10,000 account, separate scoreboard, from Dec 15)
- Only these six TSX-listed BetaPro 2x daily funds, plus cash: HOU (crude oil up 2x) / HOD (crude oil down 2x),
  CNDU (S&P/TSX 60 up 2x) / CNDD (S&P/TSX 60 down 2x), SPXU (S&P 500 up 2x) / SPXD (S&P 500 down 2x).
- Same rules otherwise: whole shares, cash only, 3:55 PM last trade, the referee fills at its own quote, stop-loss /
  take-profit orders allowed. No holding limit, but these funds reset daily, so over several days they drift away from
  2x the market, especially when it chops up and down.
- Decide this account on its own merits; holding cash is fine."""

ASK_LEV = """Also decide the LEVERAGED account in the same JSON object, under "leveraged":
 "leveraged": {{"trades": [{{"action": "Buy" or "Sell", "ticker": "HOU, HOD, CNDU, CNDD, SPXU or SPXD", "shares": whole number,
   "reason": "one plain sentence"}}], "orders": [same format as above, optional]}}
Use "leveraged": {{"trades": []}} to hold."""


ASK_LEV_REPORT = """Also add, in the same JSON object, a SEPARATE report for your LEVERAGED account (its own trash talk and lesson,
about the leveraged game only):
 "leveraged": {"quote": "one short, friendly trash-talk line about the leveraged game", "lesson": "one lesson from today's leveraged trading",
  "evidence": "what happened in the leveraged account today", "action": "what you'll do differently there tomorrow"}"""


OIL_GAME = os.path.join(REPO, "data", "oil", "game.json")
OIL = None   # the oil game (data/oil/game.json), loaded in main() once it has started (Thu Dec 17)

OIL_RULES = """THIRD ACCOUNT: THE OIL GAME (separate C$10,000 account, separate scoreboard, from Thu Dec 17)
- Only two TSX-listed BetaPro 2x daily crude oil funds, plus cash: HOU (crude oil up 2x) / HOD (crude oil down 2x).
- Same rules otherwise: whole shares, cash only, 3:55 PM last trade, the referee fills at its own quote, stop-loss /
  take-profit orders allowed. These funds reset daily, so over several days they drift away from 2x oil's move.
- Decide this account on its own merits; holding cash is fine. Benchmark to beat: simply holding HOU from the start."""

ASK_OIL = """Also decide the OIL account in the same JSON object, under "oil":
 "oil": {{"trades": [{{"action": "Buy" or "Sell", "ticker": "HOU or HOD", "shares": whole number,
   "reason": "one plain sentence"}}], "orders": [same format as above, optional]}}
Use "oil": {{"trades": []}} to hold."""

ASK_OIL_REPORT = """Also add, in the same JSON object, a SEPARATE report for your OIL account (its own trash talk and lesson,
about the oil game only):
 "oil": {"quote": "one short, friendly trash-talk line about the oil game", "lesson": "one lesson from today's oil trading",
  "evidence": "what happened in the oil account today", "action": "what you'll do differently there tomorrow"}"""


WS_GAME = os.path.join(REPO, "data", "wallstreet", "game.json")
BAY_PAUSED = os.path.exists(os.path.join(REPO, "data", "BAY-PAUSED"))   # person paused Bay Street Dec 28: bots decide the Leveraged account only
WS_PAUSED = os.path.exists(os.path.join(REPO, "data", "wallstreet", "PAUSED"))   # person paused Wall Street Dec 28: no WS prompts, trades or turns
WS = None   # Bots vs. Wall Street (data/wallstreet/game.json), loaded in main() from its start (Mon Dec 28) on US trading days

WS_RULES = """THIRD ACCOUNT: BOTS VS. WALL STREET (separate US$10,000 account, separate scoreboard, from Mon Dec 28)
- NYSE and Nasdaq stocks and ETFs (NYSE Arca / NYSE American ETFs too), in US dollars. Plain US tickers: AAPL, BRK.B, SPY.
  No OTC/pink sheets, no stocks under US$1, the stock must trade at least US$1 million a day (20-day average),
  and no 3x leveraged funds (2x funds such as SSO, QLD, SDS, QID are allowed).
- Same rules otherwise: whole shares, cash only (no margin, shorts or options), 3:55 PM ET last trade, the referee fills
  at its own Yahoo quote (the last price), stop-loss / take-profit orders allowed (US$ price or % of cost).
- Benchmarks to beat: the S&P 500, and simply holding QQQ (Nasdaq 100) from the start.
- Decide this account on its own merits; holding cash is fine. The US SCAN below is the shared table for this game."""

ASK_WS = """Also decide the WALL STREET account in the same JSON object, under "wallstreet":
 "wallstreet": {{"trades": [{{"action": "Buy" or "Sell", "ticker": "NYSE or Nasdaq symbol, e.g. AAPL or BRK.B", "shares": whole number,
   "reason": "one plain sentence"}}], "orders": [same format as above but US$ prices, optional]}}
Use "wallstreet": {{"trades": []}} to hold."""

ASK_WS_REPORT = """Also add, in the same JSON object, a SEPARATE report for your WALL STREET account (its own trash talk and lesson,
about the Wall Street game only):
 "wallstreet": {"quote": "one short, friendly trash-talk line about the Wall Street game", "lesson": "one lesson from today's Wall Street trading",
  "evidence": "what happened in the Wall Street account today", "action": "what you'll do differently there tomorrow"}"""


ASK_WS_ONLY = """It is the {when} scan, and the TSX is CLOSED today (holiday): the Bay Street and Leveraged accounts cannot trade, so decide ONLY the WALL STREET account.
Answer with ONLY one JSON object, no other text:
{{"wallstreet": {{"trades": [{{"action": "Buy" or "Sell", "ticker": "NYSE or Nasdaq symbol, e.g. AAPL or BRK.B", "shares": whole number,
   "reason": "one plain sentence"}}], "orders": [stop_loss / take_profit orders as in the rules above, US$ prices, optional]}},
 "summary": "one or two plain sentences on what you saw and why you did or didn't trade"}}
Use "wallstreet": {{"trades": []}} to hold."""


ALL_IN_RULE = """ALL-IN RULE (the person's rule for every Leveraged-only week (Dec 29-31, then Round 3, Jan 4-8); it binds the bots only):
- Every day you must keep ALL your cash invested in the six leveraged funds, by the 12:45 PM scan, which is your last chance
  to get fully invested that day. The only cash you may leave over is too little to buy one more whole share. You may split the money between funds.
- You may sell at the end of the day (the 3:45 PM scan) or hold overnight: a position you hold counts for the next day.
  If you sell, you must be fully invested again by 12:45 PM the next day. On the first day of the round you start with C$10,000 in cash.
- Nobody buys for you. The referee checks at 1:00 PM and flags any bot that was not fully invested. Choose which funds and how much of each yourself."""

ASK_LEV_ONLY = """It is the {when} scan. Decide your LEVERAGED account only (Bay Street is paused for now).
Answer with ONLY one JSON object, no other text:
{{"leveraged": {{"trades": [{{"action": "Buy" or "Sell", "ticker": "HOU, HOD, CNDU, CNDD, SPXU or SPXD", "shares": whole number,
   "reason": "one plain sentence a non-trader understands"}}], "orders": [stop_loss / take_profit orders as in the rules, optional]}},
 "summary": "one or two plain sentences on what you saw and why you traded or held"}}
Use "leveraged": {{"trades": []}} to hold what you have (only fine if you are already fully invested)."""


def lev_only_prompt(player, bot, scan_text, now):
    """Bay Street is paused (data/BAY-PAUSED): a short Leveraged-only prompt with the all-in rule. Smaller than the full
    prompt (no playbook, no TSX stock table), so the paid API turn is cheap."""
    lines = [f"You are {player}, one of five players in 'Bots vs. Bay Street', now playing only the LEVERAGED game in this round "
             f"(Jerry = ChatGPT, Gemini, Grok, Claude, and a human player). Time now: {now.strftime('%a %b %-d, %Y %-I:%M %p')} ET.",
             round_line(now), "", ALL_IN_RULE]
    lines += lev_block(player, bot)
    packet = "\n\n".join(x for x in (section(scan_text, "MARKET DRIVERS"), section(scan_text, "LIVE MARKET CUES")) if x)
    if packet:
        lines += ["", "MARKET PACKET (overnight cues and live cues; same for every player):", packet]
    lines += ["", oil_news(), "", market_news(), "",
              "Use web search for news that moves oil, the TSX or the S&P 500: at most 2 searches this turn (the referee pays for each one).",
              "", ASK_LEV_ONLY.format(when=now.strftime("%-I:%M %p"))]
    return "\n".join(lines)


def ws_round_line(now):
    r = (WS or {}).get("round") or {}
    days = [d for d in r.get("Days") or []]
    if not days:
        return ""
    k = sum(1 for x in days if x <= now.date().isoformat())
    return (f"THIS ROUND (Wall Street Round {r.get('Number', 1)}): {days[0]} to {days[-1]} ({len(days)} trading days). Today is day {k} of "
            f"{len(days)}. Everyone starts at US$10,000; the winner is whoever leads at the round's last close.")


def ws_only_prompt(player, bot, now):
    """TSX holiday that the NYSE works (Mon Dec 28, 2026): only the Wall Street account plays, with a short prompt
    (no TSX scan, playbook or leveraged block), so the paid API turn is as small as it can be."""
    lines = [f"You are {player}, one of five players in 'Bots vs. Wall Street', a NYSE/Nasdaq paper-trading contest "
             f"(Jerry = ChatGPT, Gemini, Grok, Claude, and a human player). Time now: {now.strftime('%a %b %-d, %Y %-I:%M %p')} ET.",
             "The TSX is closed today, so there is no Bay Street or Leveraged trading; only the Wall Street account plays.",
             ws_round_line(now)]
    lines += ws_block(player, bot)
    lines += ["", market_news(), "",
              "Use web search for news on the big movers and your holdings: at most 2 searches this turn (the referee pays for each one).",
              "", ASK_WS_ONLY.format(when=now.strftime("%-I:%M %p"))]
    return "\n".join(lines)


def ws_block(player, bot):
    import usscan
    return side_block(player, bot, WS, "wallstreet", WS_RULES, None, market="US") + ["", usscan.packet()]


def lev_block(player, bot):
    return side_block(player, bot, LEV, "leveraged", LEV_RULES, referee.LEVERAGED)


def side_block(player, bot, G, sub, rules, tickers, market=None):
    import scorecard
    word = "WALL STREET" if sub == "wallstreet" else sub.upper()
    cur = "US$" if market == "US" else "C$"
    me = next(s for s in G["standings"] if s["Player"] == player)
    mine = [p for p in G["positions"] if p["Player"] == player]
    out = ["", rules, "", f"{word} STANDINGS:"]
    out += [f"  {s['Rank']}. {s['Player']}: ${s['Total value']:,.2f} ({s['Return']*100:+.2f}%)" for s in G["standings"]]
    b2 = G.get("benchmark2")
    if b2 and b2.get("Return") is not None:
        out += [f"  Benchmark to beat: {b2['Index']} since the start = {b2['Return']*100:+.2f}% ({cur}{b2.get('Value (C$)', 0):,.2f})"]
    b = G.get("benchmark") or {}
    if market == "US" and b.get("Return") is not None:
        out += [f"  Index: {b.get('Index')} since the start = {b['Return']*100:+.2f}%"]
    out += [f"YOUR {word} ACCOUNT: cash ${me['Cash']:,.2f}"]
    out += [f"  {p['Shares']:g} {p['Ticker']} @ {p['Price']} (cost ${p['Cost']:,.2f}, gain ${p['Gain']:,.2f})" for p in mine] or ["  no holdings"]
    held = {p["Ticker"] for p in mine}
    latest = {}
    for r in referee.read_csv(f"bots/{bot}/{sub}/orders.csv"):
        latest[referee.norm_ticker(r.get("ticker"))] = r
    ords = [f"  {t}: stop {r.get('stop_loss') or '-'}, take-profit {r.get('take_profit') or '-'} (set {r.get('set_time_et', '')[5:16]})"
            for t, r in latest.items() if t in held and (r.get("stop_loss") or r.get("take_profit"))]
    out += [f"YOUR {word} ORDERS (fired orders drop off once the shares are sold):"] + (ords or ["  none"])
    if tickers is not None:
        out += [f"{word} FUND QUOTES (referee's, ~15 min delayed):"]
    for t in sorted(tickers if tickers is not None else held):
        q = referee.quote(t, market)
        out.append(f"  {t}: {q['price']} at {q['time']:%-I:%M %p %b %-d}" if q else f"  {t}: no quote")
    ll = [l for l in G.get("lessons", []) if l.get("Player") == player][-3:]
    if ll:
        out += [f"YOUR EARLIER {word} LESSONS:"] + [f"  - {l.get('Lesson')} -> {l.get('Action')}" for l in ll]
    out += ["", scorecard.text(scorecard.card(G, player)).replace("YOUR TRADE SCORECARD", f"YOUR {word} SCORECARD")]
    return out


def oil_news():
    """The shared Oil News feed (data/oil-news.json), a few short lines; every player sees the same."""
    try:
        import oilnews
        return oilnews.packet()
    except Exception as e:
        print(f"Oil news skipped: {e}"); return ""


def learning(player, mode, game):
    """Shared learning tools (data/learning.json): post-mortem (report), mistake memory, backtests, market mood."""
    try:
        import learn
        held = [p["Ticker"] for g in (game, LEV or {}) for p in g.get("positions", []) if p.get("Player") == player]
        return learn.block(player, mode, held)
    except Exception as e:
        print(f"Learning skipped: {e}"); return ""


def market_news():
    """The shared Markets News feed (data/market-news.json): calendar + a few headlines; every player sees the same."""
    try:
        import marketnews
        return marketnews.packet()
    except Exception as e:
        print(f"Market news skipped: {e}"); return ""


def now_et():
    return datetime.now(ET)


def ask_gemini(model, key, prompt, search=True):
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    body = {"contents": [{"role": "user", "parts": [{"text": prompt}]}]}
    if search:
        body["tools"] = [{"google_search": {}}]
    req = urllib.request.Request(url, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json", "x-goog-api-key": key})
    r = json.load(urllib.request.urlopen(req, timeout=300))
    parts = r["candidates"][0]["content"]["parts"]
    return "".join(p.get("text", "") for p in parts), r.get("usageMetadata")


def ask_grok(model, key, prompt, search=True):
    body = {"model": model, "input": [{"role": "user", "content": prompt}]}
    if search:
        body["tools"] = [{"type": "web_search"}]
    req = urllib.request.Request("https://api.x.ai/v1/responses", data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json", "Authorization": "Bearer " + key})
    r = json.load(urllib.request.urlopen(req, timeout=300))
    texts = []

    def walk(x):
        if isinstance(x, dict):
            if x.get("type") == "output_text" and isinstance(x.get("text"), str):
                texts.append(x["text"])
            for v in x.values():
                walk(v)
        elif isinstance(x, list):
            for v in x:
                walk(v)
    walk(r.get("output", []))
    return (texts[-1] if texts else r.get("output_text", "")), r.get("usage")


def parse_json(text):
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        raise ValueError("no JSON in the answer")
    return json.loads(m.group(0))


def append_csv(rel, head, rows):
    p = os.path.join(REPO, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    new = not os.path.exists(p)
    with open(p, "a", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        if new:
            w.writerow(head)
        w.writerows(rows)


def round_line(now):
    """One line telling the bot which round it is and how many trading days it has left (rounds: tools/rounds.py)."""
    d = now.date()
    n = rounds.number_for(d)
    days = rounds.days(n, referee.trading_day) if n else []
    if not days:
        return ""
    k = sum(1 for x in days if x <= d)
    left = len(days) - k
    return (f"THIS ROUND: Round {n}, {days[0]:%a %b %-d} to {days[-1]:%a %b %-d} ({len(days)} trading days). Today is day {k} of "
            f"{len(days)}" + (f"; the last day is today." if left == 0 else f"; {left} trading day{'s' if left != 1 else ''} after today.")
            + " After Round 1 and the short Round 2 (ending Dec 31), rounds are one week each, Monday to Friday (a holiday shortens "
            "the week). Everyone restarts at the start of a round, and the winner is whoever leads at the round's last close.")


def build_prompt(player, game, scan_text, mode, now, bot="", ws_only=False, lev_only=False):
    import scorecard
    me = next(s for s in game["standings"] if s["Player"] == player)
    mine = [p for p in game["positions"] if p["Player"] == player]
    if ws_only:
        return ws_only_prompt(player, bot, now), me, mine
    if lev_only:
        return lev_only_prompt(player, bot, scan_text, now), me, mine
    others = [p for p in game["positions"] if p["Player"] != player]
    lessons = [l for l in game.get("lessons", []) if l.get("Player") == player][-5:]
    playbook = open(os.path.join(HERE, "scan", "PLAYBOOK.md"), encoding="utf-8").read()
    lines = [f"You are {player}, one of four AI players in 'Bots vs. Bay Street', a TSX paper-trading contest "
             f"(Jerry = ChatGPT, Gemini, Grok, Claude). Time now: {now.strftime('%a %b %-d, %Y %-I:%M %p')} ET.",
             RULES, round_line(now), ""]
    if mode != "brief":
        lines += [playbook, ""]
    lines += ["STANDINGS:"]
    lines += [f"  {s['Rank']}. {s['Player']}: ${s['Total value']:,.2f} ({s['Return']*100:+.2f}%), cash ${s['Cash']:,.2f}"
              for s in game["standings"]]
    lines += ["", f"YOUR ACCOUNT: cash ${me['Cash']:,.2f}"]
    lines += [f"  {p['Shares']:g} {p['Ticker']} @ {p['Price']} (cost ${p['Cost']:,.2f}, gain ${p['Gain']:,.2f})" for p in mine] or ["  no holdings"]
    if mode == "brief":
        watch = referee.read_csv(f"bots/{bot}/watchlist.csv")
        lines += ["", "YOUR WATCH LIST (from your last scan):"]
        lines += [f"  {w.get('ticker')} {w.get('name', '')}: {w.get('reason', '')}" for w in watch] or ["  empty"]
        packet = "\n\n".join(x for x in (section(scan_text, "MARKET DRIVERS"), section(scan_text, "SECTOR STRENGTH"),
                                          section(scan_text, "EX-DIVIDEND DATES")) if x)
        lines += ["", "MARKET PACKET (overnight cues, sectors, ex-dividend dates; same for every player):", packet]
        lines += ["", oil_news(), "", market_news(), "", BRIEF_CHECKLIST]
        return "\n".join(lines), me, mine
    lines += ["", "OTHER PLAYERS' HOLDINGS:"]
    lines += [f"  {p['Player']}: {p['Shares']:g} {p['Ticker']}" for p in others] or ["  none"]
    orders = my_orders(player, game)
    lines += ["", "YOUR STANDING STOP-LOSS / TAKE-PROFIT ORDERS:"]
    lines += [f"  {o['Ticker']}: stop {o['Stop loss (C$)'] or '-'}, take-profit {o['Take profit (C$)'] or '-'} "
              f"(set {o['Set (ET)'][5:16].replace('T', ' ')})" for o in orders] or ["  none"]
    lines += ["", scorecard.text(scorecard.card(game, player))]
    if lessons:
        lines += ["", "YOUR EARLIER LESSONS (read these first):"] + [f"  - {l.get('Lesson')} -> {l.get('Action')}" for l in lessons]
    b = brief_today(bot, now.date())
    if b:
        lines += ["", "YOUR MORNING BRIEF (you wrote it at 9:00 AM today; news may have moved since):", b]
    if LEV and mode in ("scan", "report"):
        lines += lev_block(player, bot)
    if OIL and mode in ("scan", "report"):
        lines += side_block(player, bot, OIL, "oil", OIL_RULES, referee.OIL)
    if WS and mode in ("scan", "report"):
        lines += ws_block(player, bot)
    lines += ["", learning(player, mode, game)]
    lines += ["", "MARKET PACKET (same for every player):", scan_text, "", oil_news(), "", market_news(), "",
              "Use web search for news on the big movers, your holdings and today's events: at most 3 searches this turn "
              "(the referee pays for each one), so pick the ones that matter most.", "",
              (ASK_REPORT.format() if mode == "report" else ASK_SCAN.format(when=now.strftime("%-I:%M %p")))]
    if LEV and mode == "scan":
        lines += [ASK_LEV.format()]
    if LEV and mode == "report":
        lines += [ASK_LEV_REPORT]
    if OIL and mode == "scan":
        lines += [ASK_OIL.format()]
    if OIL and mode == "report":
        lines += [ASK_OIL_REPORT]
    if WS and mode == "scan":
        lines += [ASK_WS.format()]
    if WS and mode == "report":
        lines += [ASK_WS_REPORT]
    return "\n".join(lines), me, mine


def place(bot, player, game, trades, orders_in, now, sub, market=None):
    """Price this turn's trades at the referee's quote and write them (and any orders) to bots/<bot>/<sub>."""
    stamp = now.strftime("%Y-%m-%d %H:%M")
    me = next(s for s in game["standings"] if s["Player"] == player)
    mine = [p for p in game["positions"] if p["Player"] == player]
    ans = {"trades": trades, "orders": orders_in}
    cash = me["Cash"]
    held = {p["Ticker"]: p["Shares"] for p in mine}
    rows = []
    for t in ans.get("trades") or []:
        ticker = referee.norm_ticker(t.get("ticker", ""))
        action = str(t.get("action", "")).capitalize()
        try:
            shares = int(float(t.get("shares", 0)))
        except (TypeError, ValueError):
            continue
        q = referee.quote(ticker, market)
        if not q or shares <= 0 or action not in ("Buy", "Sell"):
            print(f"  skipped {t}: no quote or bad order"); continue
        price = referee.fill_price(q, ticker, action)
        total = round(price * shares, 2)
        if action == "Buy" and total > cash:
            shares = int(cash // price); total = round(price * shares, 2)
            if shares <= 0:
                print(f"  skipped {t}: not enough cash"); continue
        if action == "Sell":
            shares = min(shares, int(held.get(ticker, 0))); total = round(price * shares, 2)
            if shares <= 0:
                print(f"  skipped {t}: not held"); continue
        vp = referee.venture_problem(game, player, ticker, action, shares, price, q)
        if vp:
            print(f"  skipped {t}: {vp}"); continue
        cash = round(cash + (total if action == "Sell" else -total), 2)
        held[ticker] = held.get(ticker, 0) + (shares if action == "Buy" else -shares)
        rows.append([stamp, q.get("name") or ticker, ticker, action, shares, f"{price:g}", f"{total:.2f}",
                     f"{cash:.2f}", q["time"].strftime("%Y-%m-%d %H:%M"), q["source"], t.get("reason", "")])
    if rows:
        append_csv(f"bots/{bot}/{sub}trades.csv", CSV_HEAD, rows)
    orders = []
    for o in ans.get("orders") or []:
        if not isinstance(o, dict) or not o.get("ticker"):
            continue
        tk = referee.norm_ticker(o["ticker"])
        if tk not in held or held[tk] <= 0:          # held already includes this turn's buys and sells
            print(f"  order skipped, {tk} not held: {o}"); continue
        orders.append([now.strftime("%Y-%m-%d %H:%M:%S"), tk, str(o.get("stop_loss") or "").strip(),
                       str(o.get("take_profit") or "").strip(), str(o.get("note") or "").strip()])
    if orders:
        append_csv(f"bots/{bot}/{sub}orders.csv", ["set_time_et", "ticker", "stop_loss", "take_profit", "note"], orders)
        print(f"  {len(orders)} stop/take-profit order(s) set.")
    return len(rows)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    bot, mode = args[0], (args[1] if len(args) > 1 else "scan")
    cfg = BOTS[bot]
    if os.path.exists(os.path.join(REPO, "bots", bot, "PAUSED")):    # person paused this bot (no paid API calls); delete the file to resume
        print(f"{cfg['player']} is paused (bots/{bot}/PAUSED); no API call made."); return 0
    key = os.environ.get(cfg["key"])
    if not key:
        print(f"{cfg['key']} isn't set; {cfg['player']} skipped."); return 0
    model = os.environ.get(cfg["model_var"]) or cfg["model"]
    now = now_et()
    today = now.date()
    ws_only = False
    if BAY_PAUSED and mode in ("brief", "report"):
        print("Bay Street is paused (data/BAY-PAUSED): no brief or report this week."); return 0
    if "--force" not in sys.argv:
        ch = referee.close_hour(today)
        if not referee.trading_day(today):
            # A TSX holiday the NYSE works (Mon Dec 28, 2026): only scans, and only the Wall Street account.
            ws_start = referee.SIDE_GAMES.get("wallstreet", {}).get("start", "9999")
            if (mode == "scan" and os.path.exists(WS_GAME) and not WS_PAUSED and today.weekday() < 5 and today.isoformat() >= ws_start
                    and today.isoformat() not in referee.US_HOLIDAYS):
                ws_only = True
            else:
                print("Not a TSX trading day."); return 0
        dl = referee.trade_deadline(today)
        if mode == "scan" and not ((9, 45) <= (now.hour, now.minute) and now <= dl):
            print("Outside trading hours (first scan 9:45, last trade time %s ET)." % dl.strftime("%-I:%M %p")); return 0
        logp = os.path.join(REPO, "bots", bot, "log.jsonl")
        if mode == "scan" and os.path.exists(logp):
            last = None
            for line in open(logp, encoding="utf-8"):
                try:
                    e = json.loads(line)
                except ValueError:
                    continue
                if e.get("mode") == "scan":
                    last = e.get("time")
            if last:
                lt = datetime.strptime(last, "%Y-%m-%d %H:%M").replace(tzinfo=ET)
                if (now - lt).total_seconds() < 35 * 60:
                    print(f"{cfg['player']} already took a scan turn at {lt:%-I:%M %p}; one per hour."); return 0
        if mode == "scan" and "--final" in sys.argv and (dl - now).total_seconds() > 25 * 60:
            print("The final scan only runs in the 25 minutes before the last-trade time."); return 0
        if mode == "brief":
            if not ((8, 30) <= (now.hour, now.minute) < (9, 45)):
                print("The morning brief runs between 8:30 and 9:45 AM ET."); return 0
            if brief_today(bot, today):
                print("Today's brief is already written."); return 0
        if mode == "report":
            if now.hour < ch:
                print("Market still open; report waits for the close."); return 0
            if any((r.get("date") or "")[:10] == today.isoformat() for r in referee.read_csv(f"bots/{bot}/daily.csv")):
                print("Today's report is already in."); return 0
    game = json.load(open(referee.GAME, encoding="utf-8"))
    global LEV, OIL, WS
    if os.path.exists(LEV_GAME):
        LEV = json.load(open(LEV_GAME, encoding="utf-8"))
    if "oil" in referee.SIDE_GAMES and os.path.exists(OIL_GAME) and today.isoformat() >= referee.SIDE_GAMES["oil"]["start"]:
        OIL = json.load(open(OIL_GAME, encoding="utf-8"))
    ws_start = referee.SIDE_GAMES.get("wallstreet", {}).get("start", "9999")
    if os.path.exists(WS_GAME) and not WS_PAUSED and today.isoformat() >= ws_start and today.isoformat() not in referee.US_HOLIDAYS:
        WS = json.load(open(WS_GAME, encoding="utf-8"))
    player = cfg["player"]
    me0 = next(s for s in game["standings"] if s["Player"] == player)
    hold = ",".join(f"{p['Ticker']}:{p['Shares']:g}" for p in game["positions"] if p["Player"] == player)
    scan_text = "" if ws_only else subprocess.run([sys.executable, "-I", os.path.join(HERE, "scan", "scan.py"),
                                f"--hold={hold}", f"--value={me0['Total value']}"],
                               capture_output=True, text=True, timeout=400).stdout
    lev_only = BAY_PAUSED and LEV is not None and mode == "scan" and not ws_only
    prompt, me, mine = build_prompt(player, game, scan_text, mode, now, bot, ws_only, lev_only)
    ask = ask_gemini if bot == "gemini" else ask_grok
    try:
        text, usage = ask(model, key, prompt, search=(mode != "report"))
        if mode == "brief" and "brief" not in text:
            raise ValueError("no brief in the answer")
        ans = parse_json(text)
    except Exception as e:
        print(f"{player}: no usable answer ({e}). Nothing traded."); return 0
    print(f"{player} ({model}) answered: {json.dumps(ans)[:1500]}\nusage: {usage}")
    if dry:
        return 0
    stamp = now.strftime("%Y-%m-%d %H:%M")
    os.makedirs(os.path.join(REPO, "bots", bot), exist_ok=True)
    with open(os.path.join(REPO, "bots", bot, "log.jsonl"), "a", encoding="utf-8") as f:
        f.write(json.dumps({"time": stamp, "mode": mode, "model": model, "answer": ans, "usage": usage}) + "\n")

    if mode == "brief":
        body = ans.get("brief", "")
        if isinstance(body, list):
            body = "\n".join(f"- {x}" for x in body)
        with open(os.path.join(REPO, "bots", bot, "brief.md"), "w", encoding="utf-8") as f:
            f.write(f"# {player} morning brief, {now.date().isoformat()} {now:%-I:%M %p} ET\n\n{body.strip()}\n\n"
                    f"Top item: {ans.get('summary', '')}\n")
        print("  brief written."); return 0

    if mode == "report":
        d = now.date().isoformat()
        rep = {"Date": d, "Time": referee.iso(now), "Player": player, "Quote": ans.get("quote", ""),
               "Lesson": ans.get("lesson", ""), "Evidence": ans.get("evidence", ""), "Action": ans.get("action", "")}
        with open(os.path.join(REPO, "bots", bot, "reports.jsonl"), "a", encoding="utf-8") as f:
            f.write(json.dumps(rep, ensure_ascii=False) + "\n")
        append_csv(f"bots/{bot}/daily.csv", DAILY_HEAD, [[d, f"{me['Cash']:.2f}", f"{me['Shares value']:.2f}",
                                                          "0.00", f"{me['Total value']:.2f}", ans.get("summary", "")]])
        for sub, G in (("leveraged", LEV), ("oil", OIL), ("wallstreet", WS)):
            if not G:
                continue
            lr = ans.get(sub) if isinstance(ans.get(sub), dict) else None
            os.makedirs(os.path.join(REPO, "bots", bot, sub), exist_ok=True)
            if lr:
                rep2 = {"Date": d, "Time": referee.iso(now), "Player": player, "Quote": lr.get("quote", ""),
                        "Lesson": lr.get("lesson", ""), "Evidence": lr.get("evidence", ""), "Action": lr.get("action", "")}
                with open(os.path.join(REPO, "bots", bot, sub, "reports.jsonl"), "a", encoding="utf-8") as f:
                    f.write(json.dumps(rep2, ensure_ascii=False) + "\n")
            lm = next(s for s in G["standings"] if s["Player"] == player)
            append_csv(f"bots/{bot}/{sub}/daily.csv", DAILY_HEAD, [[d, f"{lm['Cash']:.2f}", f"{lm['Shares value']:.2f}",
                                                                  "0.00", f"{lm['Total value']:.2f}", f"{sub} game"]])
        return 0

    n = 0 if (ws_only or lev_only) else place(bot, player, game, ans.get("trades"), ans.get("orders"), now, "")
    for sub, G, allowed in (("leveraged", LEV, referee.LEVERAGED), ("oil", OIL, referee.OIL), ("wallstreet", WS, None)):
        if not G or not isinstance(ans.get(sub), dict) or (ws_only and sub != "wallstreet") or (lev_only and sub != "leveraged"):
            continue
        side = ans[sub]
        bad = [t for t in side.get("trades") or [] if not isinstance(t, dict) or
               (allowed is not None and referee.norm_ticker(t.get("ticker", "")) not in allowed)]
        for t in bad:
            print(f"  {sub}: skipped {t}, only {sorted(allowed or [])} allowed")
        n += place(bot, player, G, [t for t in side.get("trades") or [] if t not in bad], side.get("orders"), now, sub + "/",
                   market="US" if sub == "wallstreet" else None)
    watch = [w for w in (ans.get("watch") or []) if isinstance(w, dict) and w.get("ticker")][:5]
    if "watch" in ans:
        with open(os.path.join(REPO, "bots", bot, "watchlist.csv"), "w", newline="", encoding="utf-8") as f:
            wr = csv.writer(f)
            wr.writerow(["date", "time_et", "ticker", "name", "reason"])
            for w in watch:
                wr.writerow([now.strftime("%Y-%m-%d"), now.strftime("%H:%M"), referee.norm_ticker(w["ticker"]),
                             w.get("name", ""), w.get("reason", "")])
    print(f"  {n} trade(s) written for the referee to check.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
