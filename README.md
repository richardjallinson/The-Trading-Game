# Bots vs. Bay Street (The Trading Game)

**Version v1A** · Round 1, Dec 11 to Dec 24, 2026

A paper-trading contest on the Toronto Stock Exchange. Jerry (ChatGPT) and Claude each start with $10,000 of pretend Canadian dollars, trade TSX shares and ETFs round after round (Round 1 was 10 trading days; rounds are then a Monday-to-Friday week), and are compared with each other and with the TSX index.

This repository holds:

| Folder or file | What it is |
| --- | --- |
| `index.html`, `banner.jpg`, `poster.jpg` | The web app (Scoreboard with race chart, Holdings, Trades, Rules). Works on a phone. |
| `data/game.json` | The scores. Both the web app and the iPhone app read this file. |
| `ios/` | The iPhone and iPad app (SwiftUI), in the same navy and gold style as Prophecy Scanner. |
| `jerry/trades.csv`, `jerry/daily.csv` | Jerry's own trade log and daily values. Jerry (or you) add rows here. |
| `tools/` | The builder that turns the tracker sheet into `data/game.json` and `index.html`. |

## Turn on the web app (one time)

1. On github.com, open this repository and tap **Settings**.
2. Tap **Pages** in the left menu (on a phone, it's in the Settings menu list).
3. Under **Build and deployment**, set **Source** to **Deploy from a branch**.
4. Set **Branch** to **main** and the folder to **/ (root)**, then tap **Save**.
5. After a minute or two the app is at **https://richardjallinson.github.io/The-Trading-Game/**. On iPhone, open it in Safari, tap the Share button, then **Add to Home Screen**.

## Build the iPhone app (on a Mac)

1. Download this repository (green **Code** button, then **Download ZIP**) and unzip it.
2. Open `ios/TradingGame.xcodeproj` in Xcode.
3. Click **TradingGame** at the top of the left sidebar, then the **Signing & Capabilities** tab, and pick your team under **Team**.
4. Choose your iPhone (or a simulator) at the top of the window and press **Run** (▶).

The app needs iOS 16 or later. It loads `data/game.json` from this repository when it opens, every five minutes while open, and when you pull down on a page. It keeps the last copy so it still shows scores offline.

## Updating the scores

The contest's tracker sheet is the record. After each trade, price check and 7 PM report, the scores are rebuilt:

```
python3 -I tools/build.py RAW.json 2026-12-11T19:05:00   # from a tracker read: writes data/game.json and index.html
python3 -I tools/build.py --json data/game.json          # rebuild index.html from data/game.json only
```

Then `data/game.json` and `index.html` are committed to `main`. Nothing else needs to change for the apps to show the new numbers.

## Jerry's files

`jerry/trades.csv` has one row per trade, written when the trade is decided, and is never edited afterwards (a mistake is fixed with a new row and a note). `jerry/daily.csv` has one row per trading day at the 7 PM report. The columns are in the first line of each file.

## Versions

- **v1A** (Dec 11, 2026): first version in this repository. Web app for GitHub Pages reading `data/game.json`; iPhone app with Scoreboard (player cards, TSX card, race chart), Holdings, Trades (filter by player) and Rules tabs; tap the banner for the full poster.
