#!/usr/bin/env python3
"""Round rollover: archive a finished round, then reset the game for the next one (spec: data/ROUNDS-README.md).

Called by `python3 -I tools/referee.py rollover [--game=leveraged|wallstreet]` (each game in its own process) and by
tools/opengame.py (the open player game, which follows the real game's round number). Safe to run twice: a game is
archived and reset only while its round is over, and the reset moves it to the next round, which is not over.

A game's round is over when the End day has a "Close" race point (the 4:10 PM run) and it is 15 minutes past that
day's close (the kick runs at 4:25 PM ET). The archive is data/[<game>/]rounds/round-N.json (the final file as it was).
The Regular game's finished rounds also go to data/rounds.json "past" (the Hall of Fame).

The reset: every player back to the starting cash, no trades, positions, quotes or picks, a fresh race starting row
(the close before the new round opens, 0%) and a fresh index benchmark. Lessons keep running (the bots' memory).
The referee then ignores trades and quotes dated before the new round's Start, so the players' cumulative
trades.csv / reports files don't put the old round back.

Round 1 of the Regular and Leveraged games (ends Dec 24) is archived and reset by the website thread, as agreed;
this runs from Round 2 on (Wall Street counts its own Round 1 as round 2 of the calendar).

  python3 -I tools/rollover.py --self-test     run the checks on a copy of the data (no network, writes nothing)
"""
import copy, datetime, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import rounds  # noqa: E402

WAIT_MINUTES = 15       # after the End day's close (the 4:10 PM close run has scored it by then)
LEVERAGED_R1_RESET = "2026-12-28"     # the Leveraged game's Round 1 -> 2 reset day (no tracker involved)
DROP_ROW_KEYS = ("Today", "Today %", "Today date", "Report", "Dividends", "Vs hold", "Vs index")


def _dump(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, ensure_ascii=False); f.write("\n")


def global_number(game, offset=0):
    r = game.get("round")
    return int(r["Number"]) + offset if isinstance(r, dict) and r.get("Number") else None


def floor_for(game, offset=0):
    """First date (yyyy-mm-dd) whose trades and quotes count in this game's current round, or None (Round 1)."""
    g = global_number(game, offset)
    r = game.get("round") or {}
    return r.get("Start") if g and g >= 2 and r.get("Start") else None


def is_over(game, now, is_open_close_hour, force=False):
    """(over?, why not). is_open_close_hour(end_iso) -> the market's closing hour that day."""
    r = game.get("round") or {}
    end = r.get("End")
    if not end:
        return False, "the round has no End date yet"
    if force:
        return True, ""
    today = now.date().isoformat()
    if today < end:
        return False, f"round ends {end}"
    closed = any(x.get("Date") == end and x.get("Point") == "Close" for x in game.get("race", []) if x.get("Kind") == "Player")
    if not closed:
        return False, f"no Close point for {end} yet (the 4:10 PM close run hasn't scored the last day)"
    if today == end and now.hour * 60 + now.minute < is_open_close_hour(end) * 60 + WAIT_MINUTES:
        return False, f"waiting until {WAIT_MINUTES} minutes after the close so the last reports are in"
    return True, ""


def reset_standings(game, new_local, cfg_note, cash, joiners):
    rows = []
    for i, s in enumerate(sorted(game["standings"], key=lambda s: s.get("Rank", 99))):
        n = {k: v for k, v in s.items() if k not in DROP_ROW_KEYS}
        n.update({"Total value": cash, "Return": 0.0, "Cash": cash, "Shares value": 0.0, "Vs TSX": 0.0, "Rank": i + 1,
                  "Note": joiners[s["Player"]][1] if s["Player"] in joiners else f"Round {new_local}"})
        rows.append(n)
    return rows


def run(ref, game, now, dry=False, force=False):
    """Archive and reset `game` (the referee's current game, already loaded and round-stamped) in place.
    Returns True if it changed the game (the caller writes it)."""
    offset = (ref.SIDE_GAMES.get(ref.GAME_NAME) or {}).get("round_offset", 0)
    n = global_number(game, offset)
    if not n:
        print("Rollover: this game's file has no round Number; nothing to do."); return False
    local = int(game["round"]["Number"])
    if n < 2 and not force:
        # Bay Street Round 1 is the website thread's (it needs the tracker). Leveraged Round 1 is reset here on Dec 28.
        if ref.GAME_NAME == "regular" or now.date().isoformat() < LEVERAGED_R1_RESET:
            print(f"Rollover ({ref.GAME_NAME}): Round {local} is archived and reset elsewhere (website thread, Dec 28 for Leveraged); nothing to do."); return False
    over, why = is_over(game, now, lambda d: ref.close_hour(datetime.date.fromisoformat(d)), force)
    if not over:
        print(f"Rollover ({ref.GAME_NAME}): Round {local} not finished: {why}."); return False

    r = game["round"]
    standings = copy.deepcopy(game["standings"])
    base = os.path.dirname(ref.GAME)
    arch = os.path.join(base, "rounds", f"round-{local}.json")
    rel = os.path.relpath(arch, ref.REPO)
    print(f"Rollover ({ref.GAME_NAME}): Round {local} ({r.get('Start')} to {r.get('End')}) is over. "
          f"Winner {standings[0]['Player']} ({standings[0]['Return'] * 100:+.2f}%). Archive -> {rel}")
    if not dry and not os.path.exists(arch):
        _dump(arch, game)
    if ref.GAME_NAME == "regular":
        hof = os.path.join(ref.REPO, "data", "rounds.json")
        try:
            hall = json.load(open(hof, encoding="utf-8"))
        except (OSError, ValueError):
            hall = {"note": "", "holidays": [], "past": []}
        if not any(p.get("Number") == local for p in hall.get("past", [])):
            hall.setdefault("past", []).append({
                "Number": local, "Name": r.get("Name") or f"Round {local}", "Start": r.get("Start"), "End": r.get("End"),
                "Winner": standings[0]["Player"], "TSX return": game["benchmark"].get("Return"),
                "Final": standings, "File": rel})
            print(f"  Hall of Fame: added Round {local}.")
            if not dry:
                _dump(hof, hall)

    new_local = local + 1
    desc = rounds.describe(new_local + offset, ref.trading_day)
    if not desc:
        print(f"Rollover: the calendar has no Round {new_local + offset}; nothing reset."); return False
    bdate, bprice = ref.close_before(ref.BENCH_SYM, desc["Start"])
    game["standings"] = reset_standings(game, new_local, None, ref.START_CASH, ref.JOINERS)
    game["positions"], game["trades"], game["quotes"], game["picks"] = [], [], [], []
    game["benchmark"] = {"Index": ref.INDEX, "Start": bprice, "Start date": bdate, "Latest": bprice,
                         "As of (ET)": bdate + "T16:00:00", "Return": 0.0, "Source": f"Yahoo Finance ({ref.BENCH_SYM})"}
    game.pop("allin", None)                # the all-in week's daily checks (referee.all_in_check) belong to that round
    game.pop("benchmark2", None)           # the referee re-creates "Hold ..." from the close before the new Start
    race = [{"Date": bdate, "Series": s["Player"], "Kind": "Player", "Return": 0.0, "Point": "Close"} for s in game["standings"]]
    race.append({"Date": bdate, "Series": ref.INDEX, "Kind": "Benchmark", "Return": 0.0, "Point": "Close"})
    if ref.GAME_NAME != "regular":
        race.append({"Date": bdate, "Series": ref.HOLD_LABEL, "Kind": "Benchmark2", "Return": 0.0, "Point": "Close"})
    game["race"] = race
    game["round"] = {"Number": new_local}
    ref.stamp_round(game)
    game["updated"] = ref.iso(now)
    print(f"  Reset: Round {new_local} ({game['round'].get('Start')} to {game['round'].get('End')}), "
          f"{len(game['standings'])} players at {ref.START_CASH:,.0f}, index start {bprice} ({bdate}).")
    return True


def run_open(ref, game, real_path, public_path, now, dry, start_cash=10000.0):
    """The open player game follows its real game's round. If `real_path` is in a later round than `game`, archive
    the public file and reset everyone to the starting cash. Returns True if it changed `game`.
    `game["round"]` = {"Number", "Reset at"}; orders placed before "Reset at" are ignored by tools/opengame.py."""
    try:
        real = json.load(open(real_path, encoding="utf-8"))
    except (OSError, ValueError):
        return False
    rr = real.get("round")
    if not isinstance(rr, dict) or not rr.get("Number"):
        return False
    mine = game.get("round")
    if not isinstance(mine, dict) or not mine.get("Number"):      # first time: follow the real game, nothing to reset
        game["round"] = {k: rr[k] for k in ("Number", "Start", "End", "Days") if k in rr}
        print(f"Open game: now follows Round {rr['Number']}.")
        return True
    if int(rr["Number"]) <= int(mine["Number"]):
        if any(rr.get(k) != mine.get(k) for k in ("Start", "End", "Days") if k in rr):
            mine.update({k: rr[k] for k in ("Start", "End", "Days") if k in rr}); return True
        return False
    old = int(mine["Number"])
    arch = os.path.join(os.path.dirname(public_path), "rounds", f"round-{old}.json")
    print(f"Open game: Round {old} is over (the real game is in Round {rr['Number']}). Archive -> {os.path.relpath(arch, ref.REPO)}")
    if not dry and not os.path.exists(arch) and os.path.exists(public_path):
        pub = json.load(open(public_path, encoding="utf-8"))
        pub.pop("private", None)
        _dump(arch, pub)
    bdate, bprice = ref.close_before(ref.BENCH_SYM, rr["Start"])
    for s in game["standings"]:
        for k in DROP_ROW_KEYS:
            s.pop(k, None)
        s.update({"Total value": start_cash, "Return": 0.0, "Cash": start_cash, "Shares value": 0.0, "Vs TSX": 0.0,
                  "Note": f"Round {rr['Number']}"})
    game["positions"], game["trades"], game["rejected"], game["quotes"], game["picks"] = [], [], [], [], []
    game["race"] = [{"Date": bdate, "Series": s["Player"], "Kind": "Player", "Return": 0.0, "Point": "Close"}
                    for s in game["standings"]] + \
                   [{"Date": bdate, "Series": ref.INDEX, "Kind": "Benchmark", "Return": 0.0, "Point": "Close"}]
    game["benchmark"] = {"Index": ref.INDEX, "Start": bprice, "Start date": bdate, "Latest": bprice,
                         "As of (ET)": bdate + "T16:00:00", "Return": 0.0, "Source": f"Yahoo Finance ({ref.BENCH_SYM})"}
    game["round"] = {k: rr[k] for k in ("Number", "Start", "End", "Days") if k in rr}
    game["round"]["Reset at"] = ref.iso(now)
    print(f"Open game: reset {len(game['standings'])} players for Round {rr['Number']}.")
    return True


def _self_test():
    """Offline checks on a copy of the real files: archive + reset + idempotence, the ingest floor and quote filter."""
    import tempfile
    sys.path.insert(0, HERE)
    import referee
    tmp = tempfile.mkdtemp()
    referee.REPO = tmp
    referee.GAME = os.path.join(tmp, "data", "game.json")
    referee.close_before = lambda sym, d: ("2026-12-31", 35000.0)
    src = os.path.join(os.path.dirname(HERE), "data", "game.json")
    g = json.load(open(src, encoding="utf-8"))
    g["round"] = {"Number": 2}
    referee.stamp_round(g)
    end = g["round"]["End"]
    print("Round 2 stamped:", g["round"]["Start"], "to", end)
    g["race"] += [{"Date": end, "Series": s["Player"], "Kind": "Player", "Return": s["Return"], "Point": "Close"} for s in g["standings"]]
    et = referee.ET
    early = datetime.datetime(2026, 12, 31, 16, 12, tzinfo=et)
    late = datetime.datetime(2026, 12, 31, 16, 25, tzinfo=et)
    assert run(referee, copy.deepcopy(g), early, dry=True) is False, "must wait until 15 minutes after the close"
    assert run(referee, copy.deepcopy(g), datetime.datetime(2026, 12, 30, 16, 25, tzinfo=et), dry=True) is False, "not over yet"
    h = copy.deepcopy(g)
    assert run(referee, h, late) is True
    assert h["round"]["Number"] == 3 and h["round"]["Start"] == "2027-01-04" and h["round"]["End"] == "2027-01-08", h["round"]
    assert all(s["Cash"] == 10000.0 and s["Return"] == 0.0 for s in h["standings"]) and not h["trades"] and not h["positions"]
    assert os.path.exists(os.path.join(tmp, "data", "rounds", "round-2.json"))
    hall = json.load(open(os.path.join(tmp, "data", "rounds.json")))
    assert len(hall["past"]) == 1 and hall["past"][0]["Number"] == 2 and hall["past"][0]["Winner"] == g["standings"][0]["Player"]
    assert run(referee, h, late) is False, "second run must do nothing"
    assert len(json.load(open(os.path.join(tmp, "data", "rounds.json")))["past"]) == 1
    assert floor_for(h) == "2027-01-04" and floor_for({"round": {"Number": 1, "Start": "2026-12-11"}}) is None
    print("self-test OK: wait, archive, Hall of Fame, reset, round 3 = Jan 4-8, second run is a no-op.")


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        _self_test()
