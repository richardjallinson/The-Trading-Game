#!/usr/bin/env python3
"""Instant trade alerts for the Bots vs. Bay Street iPhone app.

Compares the previous and new data/game.json, and for each new trade (counted per player,
so a corrected price or time never counts as new) or change of leader, writes an "Alert"
record to the app's public CloudKit database. CloudKit then pushes it to every iPhone that
turned on trade alerts. No server of our own is involved.

Usage: push_alerts.py OLD.json NEW.json        (normal run from the GitHub Action)
       push_alerts.py --test                   (sends one test alert)

Needs these GitHub secrets (Settings > Secrets and variables > Actions):
  CLOUDKIT_KEY_ID        the Key ID shown in CloudKit Console for the server-to-server key
  CLOUDKIT_PRIVATE_KEY   the private key (eckey.pem contents)
Optional variable CLOUDKIT_ENV: "production" (default; TestFlight and App Store) or "development".
"""
import base64, datetime, hashlib, json, os, sys, urllib.request

CONTAINER = "iCloud.com.richardallinson.botsvsbaystreet"


def short(name):
    i = name.find(" (")
    return name[:i] if i > 0 else name


def money(v):
    if v is None:
        return ""
    return ("-$" if v < 0 else "$") + f"{abs(v):,.2f}"


def pct(v):
    if v is None:
        return ""
    s = "+" if v > 0.000001 else ("-" if v < -0.000001 else "")
    return f"{s}{abs(v) * 100:.2f}%"


def shares(v):
    try:
        f = float(v)
        return str(int(f)) if f == int(f) else f"{f:.2f}"
    except (TypeError, ValueError):
        return ""


def num(v):
    try:
        return float(str(v).replace(",", ""))
    except (TypeError, ValueError):
        return None


def trades(game):
    return [t for t in game.get("trades", []) if t.get("Player") and t.get("Action")]


def sole_leader(game):
    rows = game.get("standings", [])
    if len(rows) < 2 or rows[0].get("Total value") == rows[1].get("Total value"):
        return None
    return rows[0]


def news(old, new):
    out = []
    old_counts, new_counts = {}, {}
    for t in trades(old):
        old_counts[t["Player"]] = old_counts.get(t["Player"], 0) + 1
    for t in trades(new):
        new_counts[t["Player"]] = new_counts.get(t["Player"], 0) + 1
    fresh = []
    for player, n in new_counts.items():
        before = old_counts.get(player, 0)
        if n > before:
            theirs = [t for t in trades(new) if t["Player"] == player]
            theirs.sort(key=lambda t: str(t.get("Decision time (ET)", "")))
            fresh += theirs[before - n:] if before else theirs
    if len(fresh) > 3:
        who = ", ".join(sorted({short(t["Player"]) for t in fresh}))
        out.append((f"{len(fresh)} new trades", f"{who} made moves. Tap to see the trade log."))
    else:
        for t in fresh:
            sell = str(t.get("Action", "")).lower().startswith("s")
            what = t.get("Ticker") or t.get("Company or ETF", "")
            body = f"{shares(t.get('Shares'))} {what}"
            if num(t.get("Price (C$)")) is not None:
                body += f" at {money(num(t.get('Price (C$)')))}"
            if num(t.get("Total (C$)")) is not None:
                body += f" ({money(num(t.get('Total (C$)')))})"
            body += "."
            if t.get("Notes"):
                body += " Why: " + str(t["Notes"])
            out.append((f"{short(t['Player'])} {'sold' if sell else 'bought'} {what}", body))
    a, b = sole_leader(old), sole_leader(new)
    if a and b and a.get("Player") != b.get("Player"):
        out.append((f"{short(b['Player'])} takes the lead",
                    f"{b['Player']} is now first with {money(num(b.get('Total value')))} "
                    f"({pct(num(b.get('Return')))}), passing {short(a['Player'])}."))
    return out


def send(alerts):
    key_id = os.environ.get("CLOUDKIT_KEY_ID", "").strip()
    pem = os.environ.get("CLOUDKIT_PRIVATE_KEY", "").strip()
    env = os.environ.get("CLOUDKIT_ENV", "").strip() or "production"
    if not key_id or not pem:
        print("Instant alerts aren't set up yet (no CLOUDKIT_KEY_ID / CLOUDKIT_PRIVATE_KEY). Skipping.")
        return
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec

    key = serialization.load_pem_private_key(pem.encode(), password=None)
    subpath = f"/database/1/{CONTAINER}/{env}/public/records/modify"
    ops = [{"operationType": "create", "record": {"recordType": "Alert", "fields": {
        "title": {"value": title[:120]}, "body": {"value": body[:500]}, "tab": {"value": "trades"}}}}
        for title, body in alerts]
    payload = json.dumps({"operations": ops}).encode()
    date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    body_hash = base64.b64encode(hashlib.sha256(payload).digest()).decode()
    signature = key.sign(f"{date}:{body_hash}:{subpath}".encode(), ec.ECDSA(hashes.SHA256()))
    req = urllib.request.Request("https://api.apple-cloudkit.com" + subpath, data=payload, method="POST", headers={
        "Content-Type": "application/json",
        "X-Apple-CloudKit-Request-KeyID": key_id,
        "X-Apple-CloudKit-Request-ISO8601Date": date,
        "X-Apple-CloudKit-Request-SignatureV1": base64.b64encode(signature).decode(),
    })
    with urllib.request.urlopen(req, timeout=30) as resp:
        result = json.loads(resp.read())
    errors = [r for r in result.get("records", []) if "serverErrorCode" in r]
    if errors:
        print("CloudKit refused some alerts:", json.dumps(errors, indent=2))
        sys.exit(1)
    print(f"Sent {len(alerts)} alert(s) to CloudKit ({env}).")


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--test":
        alerts = [("Bots vs. Bay Street", "Instant alerts are working. You'll hear about every trade within seconds.")]
    else:
        def load(p):
            try:
                with open(p) as f:
                    return json.load(f)
            except (OSError, ValueError):
                return {}
        old, new = load(sys.argv[1]), load(sys.argv[2])
        if not old:
            print("No previous game.json to compare with. Nothing sent.")
            return
        alerts = news(old, new)
    for t, b in alerts:
        print("ALERT:", t, "|", b)
    if alerts:
        send(alerts)
    else:
        print("No new trades or lead change.")


if __name__ == "__main__":
    main()
