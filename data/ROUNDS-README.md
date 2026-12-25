# Rounds (seasons) and the Hall of Fame

Round calendar (person's decision, Dec 23, 2026; code: tools/rounds.py):
- Round 1: Fri Dec 11 to Thu Dec 24, 2026 (10 TSX trading days, early close 1 PM on Dec 24).
- Round 2: Tue Dec 29 to Thu Dec 31, 2026 (a short three-day round; TSX closed Dec 25 and Dec 28).
- Round 3 and every round after: one calendar week, Monday to Friday, from Mon Jan 4, 2027 (Round 3 = Jan 4-8).
  A week with a market holiday simply has fewer days (a Monday holiday means the round starts Tuesday).
Every game (Bay Street, Leveraged, Wall Street, the open player game) uses the same weeks; each market skips its own
holidays. Wall Street numbers its own rounds from 1 on Mon Dec 28 (the NYSE is open that day, the TSX is not): its Round 1 is the four-day Dec 28-31 round, then weekly rounds like the others.
Pick-the-winner votes close at the end of Day 3 in Round 1 and at the close of Day 1 in every later round.

## data/game.json (optional field)
`"round": {"Number": 2}` tells the app which round the numbers belong to. From Round 2 on the referee
fills in `"Start"`, `"End"` and `"Days"` (list of yyyy-MM-dd, that market's trading days) on every run, so the
apps and the website should read these and not count ten days. `"Name"` is an optional override. Without the field
the app uses the round that contains the `updated` date (Round 1 only).

Standings rows may carry `"Color": "#RRGGBB"` for a new player (any number of players works).

## data/rounds.json
- `past`: finished rounds, newest or oldest first (the app sorts them):
  `{"Number": 1, "Name": "Round 1", "Start": "2026-12-11", "End": "2026-12-24",
    "Winner": "Jerry (ChatGPT)", "TSX return": -0.0123,
    "Final": [<standings rows exactly as in game.json>],
    "File": "data/rounds/round-1.json"}`
- `holidays`: extra TSX closure days (yyyy-MM-dd) not in the app's built-in list.
- `note`: one line shown under the Hall of Fame (e.g. "Grok joins in Round 3").

## At the end of a round (automatic from Round 2)
`python3 -I tools/referee.py rollover [--game=leveraged|wallstreet]` (workflow mode "rollover", kicked every weekday at
4:25 PM ET) does steps 1-3 for each game by itself once the round's last day has its 4:10 PM Close point; it does nothing
on any other day and is safe to run twice. Archives: data/rounds/round-N.json (Bay Street), data/leveraged/rounds/,
data/wallstreet/rounds/ (its own numbering), data/open/rounds/ and data/open/wallstreet/rounds/ (the open player games,
which follow the real game's round). Lessons keep running; quotes, picks, trades and positions restart. After the reset the
referee ignores trades and quotes dated before the round's Start. Round 1 of Bay Street and Leveraged (ends Dec 24) is
archived and reset by hand; the steps below are what it does.


1. Copy the final data/game.json to data/rounds/round-N.json.
2. Add the round to `past` in data/rounds.json (winner = top of the final standings).
3. Reset data/game.json for the next round: every player back to $10,000, empty trades,
   positions, race (plus the starting row), quotes, lessons and picks, and set
   `"round": {"Number": N+1}`.
