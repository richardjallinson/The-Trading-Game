# Rounds (seasons) and the Hall of Fame

Each round is 10 TSX trading days. The next round starts on the very next trading day;
weekends and market holidays are skipped. Round 1: Fri Dec 11 to Thu Dec 24, 2026.
Round 2: Tue Dec 29, 2026 to Tue Jan 12, 2027 (TSX closed Dec 25, Dec 28 and Jan 1).
The iPhone app works these dates out itself from the TSX holiday list.

## data/game.json (optional field)
`"round": {"Number": 2}` tells the app which round the numbers belong to. `"Name"` and
`"Days"` (list of yyyy-MM-dd) are optional overrides. Without the field the app uses the
round that contains the `updated` date.

Standings rows may carry `"Color": "#RRGGBB"` for a new player (any number of players works).

## data/rounds.json
- `past`: finished rounds, newest or oldest first (the app sorts them):
  `{"Number": 1, "Name": "Round 1", "Start": "2026-12-11", "End": "2026-12-24",
    "Winner": "Jerry (ChatGPT)", "TSX return": -0.0123,
    "Final": [<standings rows exactly as in game.json>],
    "File": "data/rounds/round-1.json"}`
- `holidays`: extra TSX closure days (yyyy-MM-dd) not in the app's built-in list.
- `note`: one line shown under the Hall of Fame (e.g. "Grok joins in Round 3").

## At the end of a round
1. Copy the final data/game.json to data/rounds/round-N.json.
2. Add the round to `past` in data/rounds.json (winner = top of the final standings).
3. Reset data/game.json for the next round: every player back to $10,000, empty trades,
   positions, race (plus the starting row), quotes, lessons and picks, and set
   `"round": {"Number": N+1}`.
