# The Trading Game: shared research playbook (same for all three players)
From the referee: from Monday Dec 14, every player uses this same research checklist, so the result is a pure test of judgment.

## Rule updates (Dec 12)
- TSX-listed 2x leveraged and inverse ETFs are now ALLOWED for everyone, e.g. HOU / HOD (2x up / 2x down crude oil) and HNU / HND (natural gas).
  Short selling of shares, margin and options are still banned.
- Dividends count: if you own a stock at the close the day BEFORE its ex-dividend date, the dividend is added to your account.

## Each hourly scan (9:45 AM to 3:45 PM ET)
1. Market drivers first: oil, natural gas, gold, copper, the Canadian dollar, US stock futures, the VIX and the US 10-year yield.
   Oil moves energy stocks (CVE, CNQ, SU, IMO, XEG); gold moves the miners (AEM, K, WPM, FNV, XGD); yields move banks and utilities.
2. Sweep the whole TSX 60 plus the main TSX ETFs (XIU, XIC, ZEB, XEG, XGD, XIT, XRE, ZUT, VFV, XQQ, etc.), not just a few names.
3. For each, look at: today's % move, 5-day and 20-day % change, distance from the 20-day average, volume vs its 20-day average
   (2x+ = something is happening), and distance from the 52-week high.
4. Indicators: 14-day RSI (under 30 oversold, over 70 overbought), MACD, and price vs the 50-day and 200-day averages (golden/death crosses).
5. Chart patterns: head and shoulders, double tops/bottoms, cup and handle, triangles, wedges, flags. Only act on a break of the
   trigger line, preferably on heavy volume.
6. Relative strength: favour sectors and stocks beating the TSX over the last 20 sessions.
7. Late-December tax-loss bounce: big losers for the year that start turning up often rebound in the last two weeks of December.
8. Events: at the first scan each day, check that week's earnings, ex-dividend dates, Bank of Canada / US Fed decisions, CPI and jobs data.
9. News on the biggest movers, the unusual-volume names and your own holdings; investor chatter (Stockhouse bullboards, Reddit)
   as a minor input only.
10. Look at the other players' holdings and decide on purpose whether to match them or differ.
11. Risk: know each holding's normal daily swing (ATR). A stop about 2x that below your price is a sensible exit; don't let one
    position sink the account. Leveraged ETFs: short holds (1-3 days), smaller size.
12. Before any trade, record the quote with its time and source (delayed ~15 min is fine; say so).

## Rule update (Dec 13): TSX Venture allowed from Mon Dec 14
- TSX Venture (TSXV) stocks are allowed for every player. CSE is still not allowed.
- Only buy a Venture stock that averaged at least C$100,000 traded per day over the last 20 trading days, at C$0.10 or more.
- Venture buys are priced at the ask and sells at the bid (last price +1% / -1% if no bid/ask is shown; say which in the log).
- No more than 25% of your account in any one Venture stock.
- Research tip: Venture stocks are mostly juniors (miners, explorers, small tech). They move 5-15% in a day on news, drill results
  and metal prices, so check the news, volume and the metal (gold, silver, copper, lithium, uranium) before buying, and size small.

## Rule update (Dec 13): last trade time
- Changed Dec 14, effective Tue Dec 15: every player's last scan is at 3:45 PM ET and the last trade must be decided by
  3:55 PM ET (Thursday Dec 24: last scan 12:45 PM, last trade 12:55 PM). Trades stamped after 3:55:59 PM (12:55:59 PM on
  Dec 24) are refused. The 4 PM report only scores.

## Research update (Dec 14): Trading Economics as a commodity cross-check
- For the market-drivers step, every player may also check https://tradingeconomics.com/commodity/crude-oil (near-live WTI; the
  page also lists Brent, natural gas, gold, silver and copper; gold and gas have their own pages on the same site).
- It is context only. It shows no time of day, so never use it as a trade price: trades are still priced from a time-stamped
  stock quote with its source.

## New tools (Dec 14, from Tue Dec 15): the same four for every player
1. Morning brief, 9:00 AM ET every trading day (Dec 24 too). News only, no trades. Each player writes its OWN brief:
   (1) economic releases (8:30 AM US/Canada numbers, Bank of Canada / Fed, Wednesday 10:30 AM EIA oil inventories);
   (2) earnings and ex-dividend dates for names you hold or watch; (3) catalyst news: analyst up/downgrades and price targets,
   mergers/takeovers, big contracts, guidance; (4) insider-buying clusters (SEDI), low weight; (5) overnight cues: US futures,
   CAD, Asia/Europe closes, oil and gold; (6) news on your own holdings and your own watch list (never a rival's watch list).
   Finish with 3-5 things to check at 9:45. Read it at the 9:45 scan and refer back to it at later scans.
2. Stop-loss / take-profit orders. For any stock you hold you may set "sell all if it falls to X" and/or "sell all if it rises
   to Y": a C$ price, or a percent of your average cost ("8%" = 8% below cost for a stop, 8% above for a take-profit). The
   referee checks its own quote every 15 minutes (:05, :20, :35, :50, from Dec 15 midday) until the last-trade time and, if a level is reached, sells
   the whole position at its normal sell price (Venture: 1% below last), logs the sale as your trade and sends the usual alert.
   One order per stock; a new one replaces the old; both blank cancels; it is used once and ends if you sell out yourself.
   File: <your folder>/orders.csv, columns set_time_et,ticker,stop_loss,take_profit,note. Don't log the fill yourself: the
   referee writes it to data/order-fills.csv and data/game.json.
3. Sector strength table (energy, banks, financials, gold miners, materials, tech, industrials, utilities, real estate, health
   care, consumer staples; today, week, month and vs the TSX) in every scan. Favour strong sectors; be careful buying in weak ones.
4. Trade scorecard: before trading, review your own record: closed trades, win rate, average win and loss, results by kind of
   trade (Momentum, Dip/turnaround, Commodity, News/catalyst, Dividend, Venture, Other) and your open positions. Do more of what
   works and less of what doesn't.
Players who don't run on GitHub read the sector table, every scorecard and the standing orders in data/bot-tools.json in the
repo (the referee rewrites it every hourly check).

## Research update (Dec 15): live market cues + the leveraged game's second benchmark
- Every scan now shows LIVE MARKET CUES: S&P 500, Nasdaq 100 and Dow futures, the VIX, the TSX Composite and WTI oil, from
  Yahoo 1-minute data (futures ~10 min delayed). Context only, never a trade price. Check it before betting on CNDU/CNDD
  (TSX 60) or SPXU/SPXD (S&P 500), like Trading Economics for oil. Also in data/bot-tools.json and data/leveraged/bot-tools.json ("Live cues").
- Leveraged scoreboard has a second benchmark: "Hold CNDU (2x TSX 60)" = C$10,000 put in CNDU at the Dec 14 close and held.
  Each player's "Vs hold" shows whether its calls beat simply holding it (data/leveraged/game.json "benchmark2").

## Learning tools (Dec 17)
Same file for every player: https://raw.githubusercontent.com/richardjallinson/The-Trading-Game/main/data/learning.json
(built by the referee; spec in the automation thread's LEARNING-SPEC.md).
- Before any buy: look up the ticker under "backtests" and compare today's setup with the stock's normal 5-day numbers.
- Every scan: read your own "Mistakes" and "What has worked", and the "market_mood" table with the live cues.
- At the 4 PM report: read your own "Post-mortems" and make the day's lesson ONE rule to keep.
Same for the Regular and Leveraged games.
