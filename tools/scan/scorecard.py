#!/usr/bin/env python3
"""Trade scorecard: how a player's own trades have worked, computed the same way for everyone
from the referee's trade log (data/game.json "trades" and "positions").

  python3 -I scorecard.py data/game.json "Grok"      prints that player's scorecard
  import: card(game, player) -> dict, text(card) -> plain text for a prompt

Closed trade = a sale matched to the shares it sells (first bought, first sold).
Its result is the sale price vs the average cost of those shares. A win is a gain above 0.
Open positions count separately, at today's price (not wins or losses yet).
Each trade gets a "kind" from the reason written when it was BOUGHT (simple keywords), so a
player can see which kinds of ideas worked: Momentum, Dip/turnaround, Commodity, News/catalyst,
Dividend, Venture, Other. Stop-loss and take-profit sales are counted under their buy's kind.
"""
import json, sys

KINDS = [  # first match wins
    ("Venture", None),
    ("Commodity", ["oil", "crude", "gas", "gold", "silver", "copper", "uranium", "commodit", "hou", "hod", "hnu", "hnd", "wti", "brent"]),
    ("Dividend", ["dividend", "ex-div", "yield"]),
    ("News/catalyst", ["earnings", "upgrade", "downgrade", "target", "deal", "acqui", "merger", "contract", "guidance",
                       "news", "announce", "takeover", "results", "catalyst"]),
    ("Dip/turnaround", ["dip", "oversold", "rebound", "bounce", "turnaround", "turning", "beaten", "tax-loss", "tax loss",
                        "pullback", "recover", "undervalued", "cheap"]),
    ("Momentum", ["momentum", "breakout", "break out", "high", "rally", "surge", "climb", "leader", "strength", "trend",
                  "up ", "jump", "golden"]),
]


def kind_of(ticker, reason):
    r = (reason or "").lower()
    for k, words in KINDS:
        if words is None:
            if str(ticker).upper().endswith(".V"):
                return k
            continue
        if any(w in r for w in words):
            return k
    return "Other"


def card(game, player):
    trades = sorted([t for t in game.get("trades", []) if t.get("Player") == player],
                    key=lambda t: str(t.get("Decision time (ET)")))
    lots, closed, divs = {}, [], 0.0
    for t in trades:
        act = str(t.get("Action", "")).strip().capitalize()
        if act == "Dividend":                       # income, not a sale
            try:
                divs += float(t.get("Total (C$)") or float(t["Shares"]) * float(t["Price (C$)"]))
            except (TypeError, ValueError, KeyError):
                pass
            continue
        if act not in ("Buy", "Sell"):
            continue
        tk, sh, pr = t["Ticker"], float(t["Shares"]), float(t["Price (C$)"])
        if act == "Buy":
            lots.setdefault(tk, []).append([sh, pr, kind_of(tk, t.get("Notes")), t["Decision time (ET)"]])
            continue
        left, cost, kinds = sh, 0.0, []
        q = lots.get(tk, [])
        while left > 1e-9 and q:
            take = min(left, q[0][0])
            cost += take * q[0][1]; kinds.append(q[0][2]); opened = q[0][3]
            q[0][0] -= take; left -= take
            if q[0][0] <= 1e-9:
                q.pop(0)
        matched = sh - left
        if matched <= 0:
            continue
        gain = matched * pr - cost
        closed.append({"Ticker": tk, "Kind": kinds[0], "Shares": matched, "Gain (C$)": round(gain, 2),
                       "Gain %": round(gain / cost * 100, 2), "Sold (ET)": t["Decision time (ET)"],
                       "How": "stop/take-profit" if "order" in (t.get("Notes") or "").lower() and "hit" in (t.get("Notes") or "").lower() else "own sale"})
    wins = [c for c in closed if c["Gain (C$)"] > 0]
    losses = [c for c in closed if c["Gain (C$)"] <= 0]
    avg = lambda xs: round(sum(x["Gain %"] for x in xs) / len(xs), 2) if xs else None
    by = {}
    for c in closed:
        by.setdefault(c["Kind"], []).append(c)
    opens = []
    for p in game.get("positions", []):
        if p.get("Player") != player:
            continue
        kinds = [l[2] for l in lots.get(p["Ticker"], [])]
        cost = float(p.get("Cost") or 0)
        opens.append({"Ticker": p["Ticker"], "Kind": kinds[0] if kinds else "Other",
                      "Gain %": round((float(p["Value"]) - cost) / cost * 100, 2) if cost else None})
    return {
        "Player": player, "Closed trades": len(closed), "Wins": len(wins), "Losses": len(losses),
        "Win rate": round(len(wins) / len(closed), 3) if closed else None,
        "Average win %": avg(wins), "Average loss %": avg(losses),
        "Realized gain (C$)": round(sum(c["Gain (C$)"] for c in closed) + divs, 2),
        "Dividends (C$)": round(divs, 2),
        "By kind": [{"Kind": k, "Closed": len(v), "Win rate": round(sum(1 for c in v if c["Gain (C$)"] > 0) / len(v), 3),
                     "Average %": avg(v)} for k, v in sorted(by.items())],
        "Open": opens, "Last closed": closed[-5:],
    }


def text(c):
    pct = lambda v: f"{v:+.2f}%" if v is not None else "-"
    out = [f"YOUR TRADE SCORECARD (review before trading; same method for every player)"]
    if not c["Closed trades"]:
        out.append("  No closed trades yet (nothing sold), so no win rate yet.")
    else:
        out.append(f"  Closed trades {c['Closed trades']}: {c['Wins']} wins, {c['Losses']} losses, win rate "
                   f"{c['Win rate']*100:.0f}%, average win {pct(c['Average win %'])}, average loss {pct(c['Average loss %'])}, "
                   f"realized C${c['Realized gain (C$)']:+,.2f} (incl. C${c.get('Dividends (C$)', 0):,.2f} dividends)")
        for k in c["By kind"]:
            out.append(f"  {k['Kind']:15} {k['Closed']} closed, win rate {k['Win rate']*100:.0f}%, average {pct(k['Average %'])}")
        for x in c["Last closed"]:
            out.append(f"  last: {x['Ticker']} {x['Kind']} {pct(x['Gain %'])} ({x['How']}, {x['Sold (ET)'][:16]})")
    if c["Open"]:
        out.append("  Open now: " + ", ".join(f"{o['Ticker']} ({o['Kind']}) {pct(o['Gain %'])}" for o in c["Open"]))
    return "\n".join(out)


if __name__ == "__main__":
    g = json.load(open(sys.argv[1], encoding="utf-8"))
    print(text(card(g, sys.argv[2])))
