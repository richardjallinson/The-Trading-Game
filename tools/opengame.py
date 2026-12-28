#!/usr/bin/env python3
"""Open game ("anyone can play"), stage 2, TEST ONLY: fills players' orders from the iPhone app.

Reads (never writes) the app's CloudKit public records with the referee's server key:
  Player  recordName "player-<userRecordName>": name, nameKey, joined, env ("test"), status ("active")
  Order   player (= the Player recordName), game ("open"), action ("Buy"/"Sell"), ticker, shares (Int64),
          note, placed (Date)
An order counts only if the iCloud user who CREATED it owns that Player record, so nobody can trade
for someone else.

Writes data/open/game.json and data/open/wallstreet/game.json (stage 3; open-test was stage 2) (same shape as data/game.json: standings, positions, trades,
race, benchmark). Each filled trade carries "Order id" (the Order recordName); refused orders go to
"rejected" with a reason. Nothing in the Regular or Leveraged games, alerts, votes or race changes.

Fills use the bots' rules: cash only (no margin or shorts), TSX shares/ETFs or qualifying TSX
Venture stocks, filled at the referee's own quote (Venture +/-1%), between 9:30 AM ET and the
last-trade time (3:55 PM; 12:55 PM on early-close days). An order placed outside those hours waits
for the next price run in the trading day.

  python3 -I tools/opengame.py --dry      print what would happen, write nothing
  python3 -I tools/opengame.py            fill and write data/open-test/game.json
"""
import base64, datetime, hashlib, json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import referee  # noqa: E402
import votes    # noqa: E402  (CloudKit request signing)
import rollover  # noqa: E402  (round archive and reset)

MAX_SHARES = 1_000_000
DUP_SECONDS = 20             # an identical order this soon after the last one is treated as a double tap
MODERATION = os.path.join(referee.REPO, "data", "open", "moderation.json")
REPORTS_TO_HIDE = 2          # distinct people reporting a name hides it (shown as "Player xxxx") until it changes
BAD_WORDS = ("fuck", "shit", "cunt", "bitch", "nigg", "fag", "rape", "nazi", "hitler", "porn", "dick", "cock", "pussy",
             "whore", "slut", "retard", "kill")

# Order "game" -> output file. Test ("test") and App Store ("live") players play together in the public files;
# data/open-test/game.json (stage 2) is no longer written.
OUTS = {"open": "data/open/game.json", "open-wall": "data/open/wallstreet/game.json"}
ENVS = ("test", "live")
GAME, OUT = "open", os.path.join(referee.REPO, OUTS["open"])


def public_id(record_name):
    """The id shown in the public files: a short hash of the CloudKit Player recordName (never the iCloud id)."""
    return "p-" + hashlib.sha256(record_name.encode()).hexdigest()[:12]


# ---- Share my holdings (app v4A): Player "share" = off / friends / everyone, "shareWith" = friends' p-ids.
# Public files carry positions/trades only for "everyone". Each player gets a "private" blob (AES-256-GCM, key =
# SHA-256("bvbs-private-v1:" + Player recordName), which only the referee and that player's phone know) holding
# their own rows plus those of friends who share with them. The full state lives encrypted in state.enc.
SHARES = ("off", "friends", "everyone")


def _state_key():
    pem = os.environ.get("CLOUDKIT_PRIVATE_KEY", "").strip()
    return hashlib.sha256(("bvbs-state-v1:" + pem).encode()).digest() if pem else None


def seal(key, data):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    nonce = os.urandom(12)
    return base64.b64encode(nonce + AESGCM(key).encrypt(nonce, data, None)).decode()


def unseal(key, blob):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    raw = base64.b64decode(blob)
    return AESGCM(key).decrypt(raw[:12], raw[12:], None)


def state_path():
    return os.path.join(os.path.dirname(OUT), "state.enc")


def load_state():
    """The full game (everyone's holdings), or None if there's no readable state yet."""
    key, path = _state_key(), state_path()
    if not key or not os.path.exists(path):
        return None
    try:
        return json.loads(unseal(key, open(path, encoding="utf-8").read().strip()))
    except Exception as e:
        print("Open game: state.enc can't be read (key changed?); starting from the public file.", repr(e)[:100])
        return None


def public_view(game, info):
    """info: public id -> (Player recordName, share, shareWith set). Returns the public file content."""
    by_name = {s["Player"]: s.get("Player id") for s in game["standings"]}
    everyone = {pid for pid, (_, sh, _) in info.items() if sh == "everyone"}
    pub = {k: v for k, v in game.items() if not k.startswith("_")}
    for coll in ("positions", "trades", "rejected"):
        pub[coll] = [x for x in game[coll] if by_name.get(x.get("Player")) in everyone]
    rows = {}
    for coll in ("positions", "trades", "rejected"):
        for x in game[coll]:
            pid = by_name.get(x.get("Player"))
            if pid:
                rows.setdefault(pid, {"positions": [], "trades": [], "rejected": []})[coll].append(x)
    cache, private = game.setdefault("_cache", {}), {}
    for viewer, (rid, _, _) in info.items():
        owners = [viewer] + sorted(o for o, (_, sh, w) in info.items() if o != viewer and sh == "friends" and viewer in w)
        body = {o: {k: v for k, v in rows.get(o, {"positions": [], "trades": [], "rejected": []}).items()
                    if o == viewer or k != "rejected"} for o in owners}
        plain = json.dumps(body, sort_keys=True, ensure_ascii=False).encode()
        digest = hashlib.sha256(plain).hexdigest()
        if cache.get(viewer, [None])[0] != digest:     # re-seal only when the contents change
            cache[viewer] = [digest, seal(hashlib.sha256(("bvbs-private-v1:" + rid).encode()).digest(), plain)]
        private[viewer] = cache[viewer][1]
    for v in [v for v in cache if v not in info]:
        del cache[v]
    pub["private"] = private
    return pub


def clean_name(name):
    low = "".join(ch for ch in name.lower() if ch.isalnum())
    return not any(w in low for w in BAD_WORDS)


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
    q = referee.quote(referee.BENCH_SYM)
    start, asof = (q["price"], referee.iso(q["time"])) if q else (None, None)
    return {"game": GAME, "test": False, "currency": referee.CURRENCY, "updated": referee.iso(now),
            "standings": [], "positions": [], "trades": [], "rejected": [], "race": [], "leaderboard": [],
            "benchmark": {"Index": referee.INDEX, "Start": start, "Start date": now.date().isoformat(),
                          "Latest": start, "As of (ET)": asof, "Return": 0.0, "Source": f"Yahoo Finance ({referee.BENCH_SYM})"},
            "quotes": [], "lessons": [], "picks": []}


def moderation():
    try:
        m = json.load(open(MODERATION, encoding="utf-8"))
    except (OSError, ValueError):
        m = {}
    return set(m.get("hidden", [])), set(m.get("banned", []))


def purge(game, pid, name):
    """A deleted or banned player: remove every row of theirs (deleted accounts leave nothing behind)."""
    game["standings"] = [s for s in game["standings"] if s.get("Player id") != pid]
    for coll in ("positions", "trades", "rejected"):
        game[coll] = [x for x in game.get(coll, []) if x.get("Player") != name and x.get("Player id") != pid]
    game["race"] = [r for r in game.get("race", []) if r.get("Series") != name]


def leaderboard(game):
    """Everyone together: open-game players + the bots and Richard from the real game (read only), ranked by Return."""
    real = os.path.join(referee.REPO, "data", "wallstreet" if GAME == "open-wall" else "", "game.json")
    rows = [{"Name": s["Player"], "Player id": s["Player id"], "Kind": "Player", "Return": s["Return"],
             "Total value": s["Total value"], "Today %": s.get("Today %"), "Joined": s.get("Joined")}
            for s in game["standings"]]
    try:
        rg = json.load(open(real, encoding="utf-8"))
        for s in rg["standings"]:
            rows.append({"Name": s["Player"], "Player id": None, "Kind": "Human" if s["Player"] in referee.JOINERS else "Bot",
                         "Return": s["Return"], "Total value": s["Total value"], "Today %": s.get("Today %"),
                         "Joined": None, **({"Color": s["Color"]} if s.get("Color") else {})})
    except (OSError, ValueError, KeyError):
        pass
    rows.sort(key=lambda r: -(r["Return"] or 0))
    for i, r in enumerate(rows):
        r["Rank"] = i + 1
    return rows


def run_one(dry):
    now = referee.now_et(); today = now.date()
    if GAME == "open" and os.path.exists(os.path.join(referee.REPO, "data", "BAY-PAUSED")):
        print("Open Bay Street game is paused (data/BAY-PAUSED); nothing to do."); return 0
    if GAME == "open-wall" and os.path.exists(os.path.join(referee.REPO, "data", "wallstreet", "PAUSED")):
        print("Open Wall Street is paused (data/wallstreet/PAUSED); nothing to do."); return 0
    if GAME == "open-wall" and today.isoformat() < referee.SIDE_GAMES["wallstreet"]["start"]:
        print(f"Open Wall Street starts {referee.SIDE_GAMES['wallstreet']['start']}; nothing to do."); return 0
    players = []
    for env in ENVS:
        got = query_all("Player", [eq("env", env)])
        if got is None:
            print("Open game: no CloudKit key here; nothing to do."); return 0
        players += got
    orders = query_all("Order", [eq("game", GAME)])
    try:
        reports = query_all("Report", []) or []
    except Exception:          # record type not deployed yet
        reports = []
    hidden, banned = moderation()
    reports = [(field(r, "player") or "", (r.get("created") or {}).get("userRecordName", ""),
                ((r.get("created") or {}).get("timestamp") or 0) / 1000) for r in reports
               if not (field(r, "reason") or "").startswith("Chat ")]   # chat reports hide a message, not the name
    game = load_state()
    if game is None:
        game = json.load(open(OUT, encoding="utf-8")) if os.path.exists(OUT) else new_game(now)
        game.pop("private", None)
    old = {k: v for k, v in game.items() if k not in ("updated", "referee", "_cache")} if os.path.exists(OUT) else None
    old = None if old is None else dict(old, _share=old.get("_share"))
    share_info = {}
    for k in ("rejected", "leaderboard"):
        game.setdefault(k, [])
    if game["benchmark"].get("Start") is None:
        game["benchmark"] = new_game(now)["benchmark"]
    # Follow the real game's round: when it moves on, archive this round's public file and give everyone a fresh start.
    real_file = os.path.join(referee.REPO, "data", "wallstreet" if GAME == "open-wall" else "", "game.json")
    try:
        changed = rollover.run_open(referee, game, real_file, OUT, now, dry)
    except Exception as e:          # never let a calendar or quote hiccup stop the order filling
        print("Open game: round check failed:", repr(e)[:120])
    reset_at = (game.get("round") or {}).get("Reset at")

    # Players: one row each, 10,000 to start. The public "Player id" is a hash; the CloudKit record stays private.
    by_id, gone = {}, []
    for p in players:
        rid, name = p.get("recordName", ""), " ".join((field(p, "name") or "").split())[:20]
        status = field(p, "status") or "active"
        if not rid.startswith("player-") or not name:
            continue
        pid = public_id(rid)
        if status in ("deleted", "banned") or pid in banned:
            gone.append(pid); continue
        by_id[rid] = (p, pid)
        nkey = hashlib.sha256((rid + name).encode()).hexdigest()[:12]   # private salt: hidden names can't be guessed
        row = next((s for s in game["standings"] if s.get("Player id") == pid), None)
        if row is None:
            joined = stamp(p, "joined") or now
            row = {"Player": name, "Player id": pid, "Total value": referee.START_CASH, "Return": 0.0,
                   "Cash": referee.START_CASH, "Shares value": 0.0, "Vs TSX": 0.0,
                   "Note": f"Joined {joined:%a %b %-d}", "Joined": referee.iso(joined),
                   "Name key": nkey, "Name since": now.timestamp()}
            game["standings"].append(row)
            print(f"New player: {pid}")
        if row.get("Name key") != nkey:     # renamed: earlier reports were about the old name
            row["Name key"], row["Name since"] = nkey, now.timestamp()
        nrep = len({who for p_, who, t in reports if p_ == pid and who and t >= row.get("Name since", 0)})
        row["Status"] = status
        share = (field(p, "share") or "off").strip().lower()
        share = share if share in SHARES else "off"
        row["Share"] = share
        share_info[pid] = (rid, share, {x.strip() for x in (field(p, "shareWith") or "").split(",") if x.strip()})
        row["Hidden"] = pid in hidden or not clean_name(name) or nrep >= REPORTS_TO_HIDE
        show = f"Player {pid[2:6]}" if row["Hidden"] else name    # a hidden name never appears in the public file
        if row["Player"] != show:          # carry the shown name everywhere
            for coll in ("positions", "trades", "rejected"):
                for x in game[coll]:
                    if x.get("Player") == row["Player"]:
                        x["Player"] = show
            game["race"] = [dict(r, Series=show) if r.get("Series") == row["Player"] else r for r in game["race"]]
            row["Player"] = show
    live_ids = {pid for _, pid in by_id.values()}
    if players or len(game["standings"]) <= 1:        # never purge everyone on an empty (failed) query
        for s in list(game["standings"]):
            if s["Player id"] not in live_ids:
                print(f"Removed player: {s['Player']} ({'banned' if s['Player id'] in banned else 'account deleted'})")
                purge(game, s["Player id"], s["Player"])
    referee.totals(game)    # Total value is needed for the Venture 25% check
    done = {t.get("Order id") for t in game["trades"]} | {r.get("Order id") for r in game["rejected"]}
    open_now = referee.trading_day(today) and (9, 30) <= (now.hour, now.minute) and now <= referee.trade_deadline(today)
    filled, refused, waiting = [], [], 0
    seen = {}
    for o in sorted(orders or [], key=lambda r: stamp(r, "placed") or now):
        oid = o.get("recordName")
        placed = stamp(o, "placed") or now
        rid = field(o, "player") or ""
        # Same player, same order, placed within DUP_SECONDS of the last one: a double tap or app retry, not a new order.
        dkey = (rid, str(field(o, "action") or "").strip().lower(), str(field(o, "ticker") or "").strip().upper(),
                field(o, "shares"))
        prev = seen.get(dkey)
        seen[dkey] = placed
        if not oid or oid in done:
            continue
        if reset_at and referee.iso(placed) < reset_at:
            continue               # placed in an earlier round (the game was reset after it)
        dup = prev is not None and abs((placed - prev).total_seconds()) <= DUP_SECONDS
        pid = by_id[rid][1] if rid in by_id else ""
        row = next((s for s in game["standings"] if s.get("Player id") == pid), None) if pid else None
        action = str(field(o, "action") or "").strip().capitalize()
        ticker = referee.norm_ticker(field(o, "ticker"))
        shares = field(o, "shares")

        def reject(why):
            game["rejected"].append({"Order id": oid, "Player": row["Player"] if row else "unknown", "Player id": pid or None, "Action": action,
                                     "Ticker": ticker, "Shares": shares, "Placed (ET)": referee.iso(placed),
                                     "Reason": why, "At (ET)": referee.iso(now)})
            refused.append(f"{row['Player'] if row else 'unknown'}: {action} {shares} {ticker} -> {why}")

        creator = (o.get("created") or {}).get("userRecordName", "")
        if row is None:
            reject("no such player"); continue
        if dup:
            reject("duplicate: the same order was placed seconds earlier"); continue
        if "player-" + creator != rid:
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
    game["leaderboard"] = leaderboard(game)
    game["updated"] = referee.iso(now)
    game["referee"] = {"Last run (ET)": referee.iso(now), "Filled": filled, "Refused": len(refused),
                       "Waiting": waiting, "Missing quotes": missing}
    print(f"Open game {GAME} {referee.iso(now)} ET: {len(by_id)} player(s), {len(orders or [])} order(s); "
          f"filled {len(filled)}, refused {len(refused)}, waiting {waiting}. Missing quotes: {missing or 'none'}.")
    for x in filled:
        print("  FILLED", x)
    for x in refused:
        print("  REFUSED", x)
    for s in game["standings"]:
        print(f"  {s.get('Rank')}. {s['Player']}: C${s['Total value']:,.2f} ({s['Return']*100:+.2f}%)")
    if dry:
        print("(dry run, nothing written)"); return 0
    key = _state_key()
    if not key:
        print("Open game: no CloudKit key, so holdings can't be kept private; nothing written."); return 0
    share_info = {pid: v for pid, v in share_info.items() if any(s.get("Player id") == pid for s in game["standings"])}
    game["_share"] = {pid: [v[1], sorted(v[2])] for pid, v in sorted(share_info.items())}   # so a change re-writes
    pub = public_view(game, share_info)      # also refreshes game["_cache"] (sealed blobs)
    if old is not None and os.path.exists(state_path()) and json.dumps(old, sort_keys=True) == json.dumps(
            {k: v for k, v in game.items() if k not in ("updated", "referee", "_cache")}, sort_keys=True):
        print("No change; file left as it is."); return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(pub, f, indent=1, ensure_ascii=False); f.write("\n")
    with open(state_path(), "w", encoding="utf-8") as f:
        f.write(seal(key, json.dumps(game, ensure_ascii=False).encode()) + "\n")
    shared = sum(1 for v in share_info.values() if v[1] != "off")
    print(f"Open game: wrote public file ({len(pub['positions'])} public holding row(s), {shared} sharing) and state.enc.")
    return 0


def main():
    """No --game: run each game in its own process (the Wall Street one switches the referee to US quotes)."""
    global GAME, OUT
    g = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--game=")), None)
    if g is None:
        for name in OUTS:
            subprocess.run([sys.executable, "-I", os.path.abspath(__file__), f"--game={name}"] +
                           (["--dry"] if "--dry" in sys.argv else []), timeout=300)
        return 0
    GAME, OUT = g, os.path.join(referee.REPO, OUTS[g])
    if g == "open-wall":
        referee.use_game("wallstreet")
    return run_one("--dry" in sys.argv)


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
