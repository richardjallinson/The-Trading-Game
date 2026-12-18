#!/usr/bin/env python3
"""Open game ("anyone can play"), stage 2, TEST ONLY: fills players' orders from the iPhone app.

Reads (never writes) the app's CloudKit public records with the referee's server key:
  Player  recordName "player-<userRecordName>": name, nameKey, joined, env ("test"), status ("active")
  Order   player (= the Player recordName), game ("open"), action ("Buy"/"Sell"), ticker, shares (Int64),
          note, placed (Date)
An order counts only if the iCloud user who CREATED it owns that Player record, so nobody can trade
for someone else.

Writes only data/open-test/game.json (same shape as data/game.json: standings, positions, trades,
race, benchmark). Each filled trade carries "Order id" (the Order recordName); refused orders go to
"rejected" with a reason. Nothing in the Regular or Leveraged games, alerts, votes or race changes.

Fills use the bots' rules: cash only (no margin or shorts), TSX shares/ETFs or qualifying TSX
Venture stocks, filled at the referee's own quote (Venture +/-1%), between 9:30 AM ET and the
last-trade time (3:55 PM; 12:55 PM on early-close days). An order placed outside those hours waits
for the next price run in the trading day.

  python3 -I tools/opengame.py --dry      print what would happen, write nothing
  python3 -I tools/opengame.py            fill and write data/open-test/game.json
"""
import datetime, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import referee  # noqa: E402
import votes    # noqa: E402  (CloudKit request signing)

OUT = os.path.join(referee.REPO, "data", "open-test", "game.json")
ENV = "test"
GAME = "open"
MAX_SHARES = 1_000_000


def query_all(record_type, filters):
    out, marker = [], None
    for _ in range(50):
        payload = {"query": {"recordType": record_type, "filterBy": filters}, "resultsLimit": 200}
        if marker:
            payload["continuationMarker"] = marker
        res = votes.ck("records/query", payload)
        if res is None:
            return None
        out += [r for r in res.get("records", []) if "serverErrorCode" not in r]
        marker = res.get("continuationMarker")
        if not marker:
            break
    return out


def field(rec, name, default=None):
    return (rec.get("fields", {}).get(name) or {}).get("value", default)


def stamp(rec, name):
    v = field(rec, name)
    if v is None:
        v = (rec.get("created") or {}).get("timestamp")
    return datetime.datetime.fromtimestamp(v / 1000, referee.ET) if v else None


def eq(name, value):
    return {"fieldName": name, "comparator": "EQUALS", "fieldValue": {"value": value, "type": "STRING"}}


def new_game(now):
    q = referee.quote("^GSPTSE")
    start, asof = (q["price"], referee.iso(q["time"])) if q else (None, None)
    return {"game": "open-test", "test": True, "updated": referee.iso(now),
            "standings": [], "positions": [], "trades": [], "rejected": [], "race": [],
            "benchmark": {"Index": referee.INDEX, "Start": start, "Start date": now.date().isoformat(),
                          "Latest": start, "As of (ET)": asof, "Return": 0.0, "Source": "Yahoo Finance (^GSPTSE)"},
            "quotes": [], "lessons": [], "picks": []}


def main():
    dry = "--dry" in sys.argv
    now = referee.now_et(); today = now.date()
    players = query_all("Player", [eq("env", ENV)])
    if players is None:
        print("Open game: no CloudKit key here; nothing to do."); return 0
    orders = query_all("Order", [eq("game", GAME)])
    game = json.load(open(OUT, encoding="utf-8")) if os.path.exists(OUT) else new_game(now)
    old = {k: v for k, v in game.items() if k not in ("updated", "referee")} if os.path.exists(OUT) else None
    game.setdefault("rejected", [])
    if game["benchmark"].get("Start") is None:
        game["benchmark"] = new_game(now)["benchmark"]

    # Players: one row each, C$10,000 to start. A player's name can change; their record stays the key.
    by_id = {}
    for p in players:
        rid, name = p.get("recordName", ""), (field(p, "name") or "").strip()
        if not rid.startswith("player-") or not name:
            continue
        by_id[rid] = p
        row = next((s for s in game["standings"] if s.get("Player id") == rid), None)
        if row is None:
            joined = stamp(p, "joined") or now
            row = {"Player": name, "Player id": rid, "Total value": referee.START_CASH, "Return": 0.0,
                   "Cash": referee.START_CASH, "Shares value": 0.0, "Vs TSX": 0.0,
                   "Note": f"Joined {joined:%a %b %-d}", "Joined": referee.iso(joined)}
            game["standings"].append(row)
            print(f"New player: {name}")
        if row["Player"] != name:          # renamed: carry the new name everywhere
            for coll in ("positions", "trades"):
                for x in game[coll]:
                    if x.get("Player") == row["Player"]:
                        x["Player"] = name
            row["Player"] = name
        row["Status"] = field(p, "status") or "active"
    referee.totals(game)    # Total value is needed for the Venture 25% check

    done = {t.get("Order id") for t in game["trades"]} | {r.get("Order id") for r in game["rejected"]}
    open_now = referee.trading_day(today) and (9, 30) <= (now.hour, now.minute) and now <= referee.trade_deadline(today)
    filled, refused, waiting = [], [], 0
    for o in sorted(orders or [], key=lambda r: stamp(r, "placed") or now):
        oid = o.get("recordName")
        if not oid or oid in done:
            continue
        placed = stamp(o, "placed") or now
        pid = field(o, "player") or ""
        row = next((s for s in game["standings"] if s.get("Player id") == pid), None)
        action = str(field(o, "action") or "").strip().capitalize()
        ticker = referee.norm_ticker(field(o, "ticker"))
        shares = field(o, "shares")

        def reject(why):
            game["rejected"].append({"Order id": oid, "Player": row["Player"] if row else pid, "Action": action,
                                     "Ticker": ticker, "Shares": shares, "Placed (ET)": referee.iso(placed),
                                     "Reason": why, "At (ET)": referee.iso(now)})
            refused.append(f"{row['Player'] if row else pid}: {action} {shares} {ticker} -> {why}")

        creator = (o.get("created") or {}).get("userRecordName", "")
        if row is None or pid not in by_id:
            reject("no such test player"); continue
        if "player-" + creator != pid:
            reject("order wasn't placed by that player"); continue
        if row.get("Status", "active") != "active":
            reject("player isn't active"); continue
        if action not in ("Buy", "Sell"):
            reject("action must be Buy or Sell"); continue
        if not isinstance(shares, int) or not 0 < shares <= MAX_SHARES:
            reject("shares must be a whole number from 1 to 1,000,000"); continue
        if not open_now:
            waiting += 1; continue            # fills at the next run during trading hours
        q = referee.quote(ticker)
        if not q:
            reject("not a TSX or TSX Venture symbol the referee can quote (CSE and other exchanges aren't allowed)"); continue
        price = referee.fill_price(q, ticker, action)
        vp = referee.venture_problem(game, row["Player"], ticker, action, shares, price, q)
        if vp:
            reject(vp); continue
        total = referee.r2(shares * price)
        pos = next((p for p in game["positions"] if p["Player"] == row["Player"] and p["Ticker"] == ticker), None)
        if action == "Buy" and total > row["Cash"] + 0.005:
            reject(f"not enough cash (C${row['Cash']:,.2f} left, the order costs C${total:,.2f})"); continue
        if action == "Sell" and (pos is None or shares > pos["Shares"] + 1e-6):
            reject(f"sells {shares} shares but holds {pos['Shares'] if pos else 0:g} (no short selling)"); continue
        name = q.get("name") or ticker
        row["Cash"] = referee.r2(row["Cash"] + (total if action == "Sell" else -total))
        if action == "Buy":
            if pos:
                pos["Shares"] += shares; pos["Cost"] = referee.r2(pos["Cost"] + total)
            else:
                game["positions"].append({"Player": row["Player"], "Ticker": ticker, "Name": name, "Shares": shares,
                                          "Price": price, "Value": total, "Quote time": referee.iso(q["time"]),
                                          "Cost": total, "Gain": 0.0, "Bought (ET)": referee.iso(now)})
        else:
            avg = pos["Cost"] / pos["Shares"]
            pos["Shares"] -= shares; pos["Cost"] = referee.r2(avg * pos["Shares"])
            if pos["Shares"] < 1e-6:
                game["positions"].remove(pos)
        game["trades"].append({
            "Player": row["Player"], "Decision time (ET)": referee.iso(placed), "Filled (ET)": referee.iso(now),
            "Company or ETF": name, "Ticker": ticker, "Action": action, "Shares": shares, "Price (C$)": price,
            "Total (C$)": total, "Cash left (C$)": row["Cash"],
            "Quote time and source": f"{referee.iso(q['time'])}, {q['source']} (referee fill)",
            "Notes": str(field(o, "note") or "").strip()[:200], "Order id": oid})
        filled.append(f"{row['Player']}: {action} {shares} {ticker} @ {price}")
        referee.totals(game)

    missing = referee.reprice(game, "scan", today) if referee.trading_day(today) else []
    game["updated"] = referee.iso(now)
    game["referee"] = {"Last run (ET)": referee.iso(now), "Filled": filled, "Refused": len(refused),
                       "Waiting": waiting, "Missing quotes": missing}
    print(f"Open game (test) {referee.iso(now)} ET: {len(by_id)} player(s), {len(orders or [])} order(s); "
          f"filled {len(filled)}, refused {len(refused)}, waiting {waiting}. Missing quotes: {missing or 'none'}.")
    for x in filled:
        print("  FILLED", x)
    for x in refused:
        print("  REFUSED", x)
    for s in game["standings"]:
        print(f"  {s.get('Rank')}. {s['Player']}: C${s['Total value']:,.2f} ({s['Return']*100:+.2f}%)")
    if dry:
        print("(dry run, nothing written)"); return 0
    if old is not None and json.dumps(old, sort_keys=True) == json.dumps(
            {k: v for k, v in game.items() if k not in ("updated", "referee")}, sort_keys=True):
        print("No change; file left as it is."); return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(game, f, indent=1, ensure_ascii=False); f.write("\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:     # CloudKit or quotes down: never break the referee run that calls this
        detail = ""
        try:
            detail = e.read().decode()[:300]
        except Exception:
            pass
        print(f"Open game failed: {e} {detail}")
        sys.exit(0)
