#!/usr/bin/env python3
"""Pick-the-winner votes: reads the iPhone app's CloudKit "Vote" records and writes game.json "votes".

Record type "Vote" (public database): fields "round" (Int64, queryable) and "pick" (full player name);
recordName "vote-r<round>-<user>", so one vote per Apple ID per round. Votes changed after the cutoff
(end of Day 3 of the round, 4 PM ET) don't count.

Called by tools/referee.py on every run. Needs CLOUDKIT_KEY_ID and CLOUDKIT_PRIVATE_KEY (the same
server key as the instant alerts); without them the old "votes" block is kept as it is.
Run by hand: python3 -I tools/votes.py   (prints the tally, writes nothing)
"""
import base64, datetime, hashlib, json, os, sys, urllib.request
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import referee  # noqa: E402

CONTAINER = "iCloud.com.richardallinson.botsvsbaystreet"
ET = ZoneInfo("America/Toronto")
ROUND1_START = datetime.date(2026, 12, 11)
ROUND_DAYS = 10
CUTOFF_DAY = 3


def trading_days_from(start, n):
    out, d = [], start
    while len(out) < n:
        if referee.trading_day(d):
            out.append(d)
        d += datetime.timedelta(days=1)
    return out


def round_days(number):
    start = ROUND1_START
    for _ in range(number - 1):
        last = trading_days_from(start, ROUND_DAYS)[-1]
        start = trading_days_from(last + datetime.timedelta(days=1), 1)[0]
    return trading_days_from(start, ROUND_DAYS)


def cutoff(number):
    d = round_days(number)[CUTOFF_DAY - 1]
    return datetime.datetime(d.year, d.month, d.day, referee.close_hour(d), 0, tzinfo=ET)


def ck(subpath_tail, payload):
    key_id = os.environ.get("CLOUDKIT_KEY_ID", "").strip()
    pem = os.environ.get("CLOUDKIT_PRIVATE_KEY", "").strip()
    env = os.environ.get("CLOUDKIT_ENV", "").strip() or "production"
    if not key_id or not pem:
        return None
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    key = serialization.load_pem_private_key(pem.encode(), password=None)
    subpath = f"/database/1/{CONTAINER}/{env}/public/{subpath_tail}"
    body = json.dumps(payload).encode()
    date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    h = base64.b64encode(hashlib.sha256(body).digest()).decode()
    sig = key.sign(f"{date}:{h}:{subpath}".encode(), ec.ECDSA(hashes.SHA256()))
    req = urllib.request.Request("https://api.apple-cloudkit.com" + subpath, data=body, method="POST", headers={
        "Content-Type": "application/json", "X-Apple-CloudKit-Request-KeyID": key_id,
        "X-Apple-CloudKit-Request-ISO8601Date": date,
        "X-Apple-CloudKit-Request-SignatureV1": base64.b64encode(sig).decode()})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())


def fetch_votes(number):
    """[(pick, modified datetime ET)] for the round, or None if CloudKit isn't reachable/configured."""
    out, marker = [], None
    for _ in range(50):
        payload = {"query": {"recordType": "Vote", "filterBy": [{"fieldName": "round", "comparator": "EQUALS",
                                                                 "fieldValue": {"value": number, "type": "INT64"}}]},
                   "resultsLimit": 200}
        if marker:
            payload["continuationMarker"] = marker
        res = ck("records/query", payload)
        if res is None:
            return None
        for rec in res.get("records", []):
            if "serverErrorCode" in rec:
                continue
            pick = rec.get("fields", {}).get("pick", {}).get("value")
            ms = rec.get("modified", {}).get("timestamp") or rec.get("created", {}).get("timestamp") or 0
            out.append((pick, datetime.datetime.fromtimestamp(ms / 1000, ET)))
        marker = res.get("continuationMarker")
        if not marker:
            break
    return out


def update(game, now):
    number = int((game.get("round") or {}).get("Number") or 1)
    cut = cutoff(number)
    players = [s["Player"] for s in game["standings"]]
    try:
        votes = fetch_votes(number)
    except Exception as e:  # CloudKit down or schema not deployed yet: keep what we had
        detail = ""
        try:
            detail = e.read().decode()[:300]
        except Exception:
            pass
        print(f"Votes: CloudKit query failed ({e}) {detail}; keeping the last tally.")
        return
    if votes is None:
        print("Votes: no CloudKit key here; keeping the last tally.")
        return
    counts = {p: 0 for p in players}
    for pick, when in votes:
        if pick in counts and when <= cut:
            counts[pick] += 1
    game["votes"] = {"Round": number, "Cutoff (ET)": referee.iso(cut), "Open": now < cut,
                     "Total": sum(counts.values()),
                     "Counts": [{"Player": p, "Votes": counts[p]} for p in players],
                     "Updated": referee.iso(now)}
    print("Votes:", ", ".join(f"{p} {n}" for p, n in counts.items()), f"(cutoff {cut:%a %b %-d %-I:%M %p} ET)")


def probe():
    """Which CloudKit environment does the server key work in? Reads only."""
    for env in ("production", "development"):
        os.environ["CLOUDKIT_ENV"] = env
        try:
            res = ck("records/lookup", {"records": [{"recordName": "probe-does-not-exist"}]})
            print(f"probe {env} lookup: auth OK ->", json.dumps(res)[:200])
        except Exception as e:
            body = ""
            try:
                body = e.read().decode()[:200]
            except Exception:
                pass
            print(f"probe {env} lookup: {e} {body}")
        for rt in ("Alert", "Vote"):
            try:
                res = ck("records/query", {"query": {"recordType": rt}, "resultsLimit": 1})
                print(f"probe {env} {rt}: OK, {len(res.get('records', []))} record(s) returned")
            except Exception as e:
                body = ""
                try:
                    body = e.read().decode()[:200]
                except Exception:
                    pass
                print(f"probe {env} {rt}: {e} {body}")


if __name__ == "__main__" and "--probe" in sys.argv:
    probe(); sys.exit(0)

if __name__ == "__main__":
    g = json.load(open(referee.GAME, encoding="utf-8"))
    print("Round 1 days:", [str(d) for d in round_days(1)], "cutoff", cutoff(1))
    print("Round 2 days:", [str(d) for d in round_days(2)], "cutoff", cutoff(2))
    update(g, referee.now_et())
