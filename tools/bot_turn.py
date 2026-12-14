#!/usr/bin/env python3
"""One turn for a bot that plays through its official API (Gemini, Grok, ...).

  python3 -I tools/bot_turn.py gemini scan     an hourly scan (may trade)
  python3 -I tools/bot_turn.py grok report     the 4 PM report (quote of the day + lesson + daily row)
  add --dry to print the prompt and answer without writing files

Every bot gets exactly the same market packet (tools/scan/scan.py, the shared playbook,
standings and every player's holdings) plus its own web search, so the contest stays a
test of judgment. The bot only decides WHAT to trade; the price is the referee's own
Yahoo quote at that moment (with its time), so no bot can use a made-up or old price.

Writes, in Jerry's file format:
  bots/<bot>/trades.csv   new trades (the referee checks them and adds them to game.json)
  bots/<bot>/daily.csv    one row per day at the report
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
import referee  # noqa: E402  (same folder; quotes and game helpers)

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
- Last trade of the day is 3:45 PM ET (12:45 PM on Dec 24). This may be your last chance to trade today if it's after 3 PM.
- Whole shares only. You can't spend more cash than you have or sell shares you don't own.
- The referee fills your trade at its own delayed (~15 min) Yahoo Finance quote at this moment, not at a price you name.
- Value = cash + holdings at market + dividends. Highest value at the end of the round wins; you're also compared with the TSX.
- Doing nothing is a valid choice. Trade only when you have a reason."""

ASK_SCAN = """It is the {when} scan. Decide whether to trade now.
Answer with ONLY one JSON object, no other text:
{{"trades": [{{"action": "Buy" or "Sell", "ticker": "TSX symbol without .TO, or Venture symbol ending .V", "shares": whole number,
  "reason": "one plain-English sentence a non-trader understands"}}],
 "watch": [{{"ticker": "symbol (.V for Venture)", "name": "company", "reason": "one plain sentence: why you're watching it and what would make you buy"}}],
 "summary": "one or two plain sentences on what you saw and why you did or didn't trade"}}
Use "trades": [] to hold. "watch" = up to 5 stocks you're watching but not buying yet (your own list; other players don't see it in their prompts)."""

ASK_REPORT = """It is the 4 PM daily report. No trading now.
Answer with ONLY one JSON object, no other text:
{{"quote": "one short, friendly trash-talk line aimed at the other players (no profanity)",
 "lesson": "one lesson from today, plain English",
 "evidence": "what happened today that taught you this",
 "action": "what you'll do differently tomorrow",
 "summary": "one or two plain sentences on your day"}}"""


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


def build_prompt(player, game, scan_text, mode, now):
    me = next(s for s in game["standings"] if s["Player"] == player)
    mine = [p for p in game["positions"] if p["Player"] == player]
    others = [p for p in game["positions"] if p["Player"] != player]
    lessons = [l for l in game.get("lessons", []) if l.get("Player") == player][-5:]
    playbook = open(os.path.join(HERE, "scan", "PLAYBOOK.md"), encoding="utf-8").read()
    lines = [f"You are {player}, one of four AI players in 'Bots vs. Bay Street', a TSX paper-trading contest "
             f"(Jerry = ChatGPT, Gemini, Grok, Claude). Time now: {now.strftime('%a %b %-d, %Y %-I:%M %p')} ET.",
             RULES, "", playbook, "",
             "STANDINGS:"]
    lines += [f"  {s['Rank']}. {s['Player']}: ${s['Total value']:,.2f} ({s['Return']*100:+.2f}%), cash ${s['Cash']:,.2f}"
              for s in game["standings"]]
    lines += ["", f"YOUR ACCOUNT: cash ${me['Cash']:,.2f}"]
    lines += [f"  {p['Shares']:g} {p['Ticker']} @ {p['Price']} (cost ${p['Cost']:,.2f}, gain ${p['Gain']:,.2f})" for p in mine] or ["  no holdings"]
    lines += ["", "OTHER PLAYERS' HOLDINGS:"]
    lines += [f"  {p['Player']}: {p['Shares']:g} {p['Ticker']}" for p in others] or ["  none"]
    if lessons:
        lines += ["", "YOUR EARLIER LESSONS (read these first):"] + [f"  - {l.get('Lesson')} -> {l.get('Action')}" for l in lessons]
    lines += ["", "MARKET PACKET (same for every player):", scan_text, "",
              "Use web search for news on the big movers, your holdings and today's events: at most 3 searches this turn "
              "(the referee pays for each one), so pick the ones that matter most.", "",
              (ASK_REPORT if mode == "report" else ASK_SCAN.format(when=now.strftime("%-I:%M %p")))]
    return "\n".join(lines), me, mine


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    bot, mode = args[0], (args[1] if len(args) > 1 else "scan")
    cfg = BOTS[bot]
    key = os.environ.get(cfg["key"])
    if not key:
        print(f"{cfg['key']} isn't set; {cfg['player']} skipped."); return 0
    model = os.environ.get(cfg["model_var"]) or cfg["model"]
    now = now_et()
    today = now.date()
    if "--force" not in sys.argv:
        ch = referee.close_hour(today)
        if not referee.trading_day(today):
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
        if mode == "report":
            if now.hour < ch:
                print("Market still open; report waits for the close."); return 0
            if any((r.get("date") or "")[:10] == today.isoformat() for r in referee.read_csv(f"bots/{bot}/daily.csv")):
                print("Today's report is already in."); return 0
    game = json.load(open(referee.GAME, encoding="utf-8"))
    player = cfg["player"]
    me0 = next(s for s in game["standings"] if s["Player"] == player)
    hold = ",".join(f"{p['Ticker']}:{p['Shares']:g}" for p in game["positions"] if p["Player"] == player)
    scan_text = subprocess.run([sys.executable, "-I", os.path.join(HERE, "scan", "scan.py"),
                                f"--hold={hold}", f"--value={me0['Total value']}"],
                               capture_output=True, text=True, timeout=400).stdout
    prompt, me, mine = build_prompt(player, game, scan_text, mode, now)
    ask = ask_gemini if bot == "gemini" else ask_grok
    try:
        text, usage = ask(model, key, prompt, search=(mode != "report"))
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

    if mode == "report":
        d = now.date().isoformat()
        rep = {"Date": d, "Time": referee.iso(now), "Player": player, "Quote": ans.get("quote", ""),
               "Lesson": ans.get("lesson", ""), "Evidence": ans.get("evidence", ""), "Action": ans.get("action", "")}
        with open(os.path.join(REPO, "bots", bot, "reports.jsonl"), "a", encoding="utf-8") as f:
            f.write(json.dumps(rep, ensure_ascii=False) + "\n")
        append_csv(f"bots/{bot}/daily.csv", DAILY_HEAD, [[d, f"{me['Cash']:.2f}", f"{me['Shares value']:.2f}",
                                                          "0.00", f"{me['Total value']:.2f}", ans.get("summary", "")]])
        return 0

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
        q = referee.quote(ticker)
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
    watch = [w for w in (ans.get("watch") or []) if isinstance(w, dict) and w.get("ticker")][:5]
    if "watch" in ans:
        with open(os.path.join(REPO, "bots", bot, "watchlist.csv"), "w", newline="", encoding="utf-8") as f:
            wr = csv.writer(f)
            wr.writerow(["date", "time_et", "ticker", "name", "reason"])
            for w in watch:
                wr.writerow([now.strftime("%Y-%m-%d"), now.strftime("%H:%M"), referee.norm_ticker(w["ticker"]),
                             w.get("name", ""), w.get("reason", "")])
    if rows:
        append_csv(f"bots/{bot}/trades.csv", CSV_HEAD, rows)
    print(f"  {len(rows)} trade(s) written for the referee to check.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
