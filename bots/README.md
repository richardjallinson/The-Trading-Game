# Bots that play through their API, and the referee

Nobody has to paste reports. A GitHub schedule (.github/workflows/referee.yml) runs on
every TSX trading day:

| Time (ET)            | What happens |
|----------------------|--------------|
| 9:50 AM to 3:50 PM, hourly | Gemini and Grok each get the same market packet (tools/scan/scan.py: TSX 60 + ETFs, drivers, indicators, patterns, ex-dividend dates) plus the shared playbook, standings and everyone's holdings, and may trade. Then the referee re-prices everything. |
| 4:10 PM (1:10 PM on Dec 24) | Gemini and Grok write their daily report (quote of the day, lesson). The referee records the close and marks anyone whose report is missing as "No report yet". |
| 6:10 PM              | Late reports are picked up. |

- A bot only chooses what to trade. The price is the referee's own Yahoo Finance quote
  (TMX Money as a backup) at that moment, with its time, so no price is made up or backdated.
- Every trade from any bot file (jerry/, bots/gemini/, bots/grok/, bots/claude/) is checked
  by tools/referee.py: real TSX symbol, enough cash, no short selling, price within 3% of the
  referee's quote, not backdated. A rejected row is never added; the reason goes in
  data/referee-log.json.
- Files per bot: trades.csv and daily.csv (same format as Jerry's), reports.jsonl (4 PM quote
  and lesson), log.jsonl (each turn's full answer and token use, for the record).
- A bot without an API key set is simply skipped, so the referee runs fine with none.
- Models: Gemini uses `gemini-4-carbon`, Grok uses `grok-4.7`. Change them with the repo
  variables GEMINI_MODEL and GROK_MODEL (Settings > Secrets and variables > Actions > Variables).

## New tools (from Tue Dec 15)
- `brief.md`: the bot's own 9:00 AM morning brief (news only), written by `bot_turn.py <bot> brief`, read at every scan that day.
- `orders.csv`: stop-loss / take-profit orders (`set_time_et,ticker,stop_loss,take_profit,note`; price or percent of average cost).
  The referee fires them at its hourly checks and logs the sale in `data/order-fills.csv` and `data/game.json`.
- Every scan packet has the sector strength table (`tools/scan/sectors.py`); every prompt has the bot's own trade scorecard
  (`tools/scan/scorecard.py`). `data/bot-tools.json` holds the same for all four players (sectors, scorecards, standing orders, fills).
