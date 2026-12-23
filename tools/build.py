#!/usr/bin/env python3
"""Build the Trading Game web page and data/game.json for this repository.

Two ways to run it, from the repository's top folder:

  python3 -I tools/build.py RAW.json [UPDATED_ISO_ET]
      RAW.json is what the Claude Docs `read` of the tracker sheet returns: either the whole
      project read (value.workbook.readCells), or a JSON list of readCells answers
      ({"sheet":..., "rows":{...}}), one each for Scoreboard, Trades, Prices, Daily values.
      Writes data/game.json and index.html.

  python3 -I tools/build.py --json data/game.json
      Rebuilds index.html from an existing data/game.json (no tracker read needed).

The iPhone app and the web page both read data/game.json, so that file is the one that must
be pushed after each refresh. index.html carries a copy of the numbers as a fallback.
"""
import json, sys, os, html as _h
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)

def app_build():
    """Short id of the page code. Changes only when the page's look or code changes, not with new scores."""
    import hashlib
    h = hashlib.sha1()
    for f in ('style.html', 'body.html', 'render.js'):
        h.update(open(os.path.join(HERE, 'template', f), 'rb').read())
    return h.hexdigest()[:10]

def cell(c):
    if c is None or not isinstance(c, (dict, list)): return c
    if isinstance(c, list): return ', '.join(str(cell(x)) for x in c if cell(x) is not None)
    if 'value' in c: return cell(c['value'])
    if 'number' in c: return c['number']
    for k in ('dateTime', 'date', 'time', 'markdown', 'name'):
        if k in c: return c[k]
    return None

def sheets_from(raw):
    if isinstance(raw, dict) and 'verdict' in raw: raw = raw.get('value', raw)
    if isinstance(raw, dict) and 'workbook' in raw: raw = raw['workbook']['readCells']
    if isinstance(raw, dict) and 'readCells' in raw: raw = raw['readCells']
    if isinstance(raw, dict) and 'rows' in raw: raw = [raw]
    out = {}
    for ans in raw:
        if 'value' in ans and 'rows' not in ans: ans = ans['value']
        rows = ans.get('rows') or {}
        last = max([int(k) for k in rows] or [0])
        out[ans['sheet']] = [[cell(c) for c in (rows.get(str(r)) or [])] for r in range(1, last + 1)]
    return out

blank = lambda row: not row or all(x in (None, '') for x in row)

def section(grid, test, names):
    for i, row in enumerate(grid):
        if test(row + [None, None]):
            res = []
            for r in grid[i + 1:]:
                if blank(r): break
                r = r + [None] * len(names)
                res.append({n: r[j] for j, n in enumerate(names)})
            return res
    return []

def table(grid):
    if not grid: return []
    names = [str(h) if h is not None else f'Column {j+1}' for j, h in enumerate(grid[0])]
    out = []
    for r in grid[1:]:
        if blank(r): continue
        r = r + [None] * len(names)
        out.append({n: r[j] for j, n in enumerate(names)})
    return out

def num(x):
    try: return float(x)
    except (TypeError, ValueError): return None

def collect(raw, updated=None):
    S = sheets_from(raw)
    sb = S.get('Scoreboard', [])
    players = section(sb, lambda r: r[0] == 'Player' and r[1] == 'Start (C$)', ['Player', 'Start', 'Cash', 'Shares value', 'Total value', 'Return', 'Note'])
    bench = section(sb, lambda r: r[0] == 'Index', ['Index', 'Start', 'Latest', 'As of (ET)', 'Return', 'Source'])
    holds = section(sb, lambda r: r[0] == 'Player' and r[1] == 'Ticker', ['Player', 'Ticker', 'Shares', 'Price', 'Value'])
    trades = table(S.get('Trades', []))
    # Daily trash talk (Quotes tab: Date, Player, Quote).
    quotes = [{'Date': str(q.get('Date') or '')[:10], 'Player': q.get('Player'), 'Quote': q.get('Quote')}
              for q in table(S.get('Quotes', [])) if q.get('Player') and q.get('Quote')]
    # What each bot learned (Lessons tab). Older rows have no Player column: those are Claude's.
    lessons = [{'Time': str(l.get('Date/time (ET)') or l.get('Date') or ''), 'Player': l.get('Player') or 'Claude (AI)',
                'Lesson': l.get('Lesson'), 'Evidence': l.get('Evidence'), 'Action': l.get('Action taken')}
               for l in table(S.get('Lessons', [])) if l.get('Lesson')]
    # Fans' picks for the winner (Picks tab: Date, Fan, Pick, Note).
    picks = [{'Date': str(k.get('Date') or '')[:10], 'Fan': k.get('Fan'), 'Pick': k.get('Pick'), 'Note': k.get('Note')}
             for k in table(S.get('Picks', [])) if k.get('Fan') and k.get('Pick')]
    prices = {p.get('Ticker'): p for p in table(S.get('Prices', []))}
    hist = table(S.get('Daily values', []))
    b = bench[0] if bench else None
    tsx = num(b['Return']) if b else None
    bname0 = b['Index'] if b else 'S&P/TSX Composite'
    # TSX return at each close, to compare a late joiner from the day they started.
    tsx_at = {str(r['Date'])[:10]: num(r.get('Return')) for r in hist if r.get('Player') == bname0 and r.get('Date')}
    first_day = {}
    for r in hist:
        if r.get('Player') and r.get('Date') and r.get('Player') != bname0:
            d = str(r['Date'])[:10]
            first_day[r['Player']] = min(first_day.get(r['Player'], d), d)
    def vs_tsx(player, ret):
        if tsx is None or ret is None: return None
        d0 = first_day.get(player)
        if d0 is None: return None
        base = tsx_at.get(d0)
        if base is None: return None
        return ret - ((1 + tsx) / (1 + base) - 1)
    standings = sorted(({'Player': p['Player'], 'Total value': num(p['Total value']), 'Return': num(p['Return']),
                         'Cash': num(p['Cash']), 'Shares value': num(p['Shares value']),
                         'Vs TSX': vs_tsx(p['Player'], num(p['Return'])), 'Note': p.get('Note')}
                        for p in players if p['Player']), key=lambda r: -(r['Total value'] if r['Total value'] is not None else -1e18))
    for i, r in enumerate(standings): r['Rank'] = i + 1
    # What each player paid for each stock still held (average cost; a sale removes shares at that average).
    cost = {}
    for t in sorted(trades, key=lambda t: str(t.get('Decision time (ET)') or '')):
        k = (t.get('Player'), t.get('Ticker')); sh = num(t.get('Shares')) or 0; px = num(t.get('Price (C$)'))
        held, paid = cost.get(k, (0.0, 0.0))
        if t.get('Action') == 'Buy' and px is not None: cost[k] = (held + sh, paid + sh * px)
        elif t.get('Action') == 'Sell' and held > 0: cost[k] = (held - sh, paid - paid / held * min(sh, held))
    positions = []
    for h in holds:
        if h['Player'] and h['Ticker'] and (num(h['Shares']) or 0) > 0:
            p = prices.get(h['Ticker'], {})
            positions.append({'Player': h['Player'], 'Ticker': h['Ticker'], 'Name': p.get('Name'), 'Shares': int(num(h['Shares'])) if num(h['Shares']).is_integer() else num(h['Shares']),
                              'Price': num(h['Price']), 'Value': num(h['Value']), 'Quote time': p.get('Quote time (ET)')})
            held, paid = cost.get((h['Player'], h['Ticker']), (0.0, 0.0))
            if held > 0 and positions[-1]['Value'] is not None:
                c = paid / held * num(h['Shares'])
                positions[-1]['Cost'] = round(c, 2)
                positions[-1]['Gain'] = round(positions[-1]['Value'] - c, 2)
    bname = b['Index'] if b else 'S&P/TSX Composite'
    race = [{'Date': str(r['Date'])[:10], 'Series': r['Player'], 'Kind': 'Benchmark' if r['Player'] == bname else 'Player',
             'Return': num(r['Return']), 'Point': 'Close'} for r in hist if r.get('Date') and r.get('Player') and num(r.get('Return')) is not None]
    last = max([r['Date'] for r in race] or [''])
    as_of = str(b['As of (ET)'])[:10] if b and b.get('As of (ET)') else None
    if as_of and as_of > last:
        for p in standings:
            if p['Return'] is not None and p['Player'] in first_day: race.append({'Date': as_of, 'Series': p['Player'], 'Kind': 'Player', 'Return': p['Return'], 'Point': 'Latest'})
        if tsx is not None: race.append({'Date': as_of, 'Series': bname, 'Kind': 'Benchmark', 'Return': tsx, 'Point': 'Latest'})
    keep = ['Player', 'Decision time (ET)', 'Company or ETF', 'Ticker', 'Action', 'Shares', 'Price (C$)', 'Total (C$)', 'Cash left (C$)', 'Quote time and source', 'Notes']
    data = {'updated': updated, 'standings': standings, 'benchmark': b, 'positions': positions, 'race': race,
            'trades': [{k: t.get(k) for k in keep} for t in trades],
            'quotes': quotes, 'lessons': lessons, 'picks': picks}
    return data

def page(data):
    data['app_build'] = app_build()
    blob = json.dumps(data, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')
    T = lambda f: open(os.path.join(HERE, 'template', f), encoding='utf-8').read()
    html = ('<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
            '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">\n'
            '<meta name="theme-color" content="#0A1630">\n<meta name="apple-mobile-web-app-capable" content="yes">\n'
            '<meta name="apple-mobile-web-app-title" content="Bots vs. Bay Street">\n'
            '<meta name="tg-build" content="' + data['app_build'] + '">\n'
            '<link rel="apple-touch-icon" href="apple-touch-icon.png?v=4">\n'
            '<link rel="icon" type="image/png" sizes="32x32" href="favicon-32.png?v=4">\n'
            '<link rel="manifest" href="manifest.webmanifest">\n'
            '<title>Bots vs. Bay Street - The Trading Game</title>\n<meta name="claude:search" content="A scoreboard for a paper-trading contest on the Toronto Stock Exchange where AI players each start with $10,000. Shows standings, a race chart against the TSX index, each player\'s holdings and a full trade log, in navy and gold with a boxing-robots poster.">\n' + T('style.html') + '\n</head>\n<body>\n'
            + T('body.html') + '\n<script id="tg-data" type="application/json">' + blob + '</script>\n<script>\n'
            + T('render.js') + '</script>\n</body>\n</html>\n')
    out = os.path.join(REPO, 'index.html')
    open(out, 'w', encoding='utf-8').write(html)
    return out

def write_json(data):
    data['app_build'] = app_build()
    os.makedirs(os.path.join(REPO, 'data'), exist_ok=True)
    out = os.path.join(REPO, 'data', 'game.json')
    with open(out, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write('\n')
    return out

if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == '--json':
        data = json.load(open(sys.argv[2], encoding='utf-8'))
        print('wrote', write_json(data))
    else:
        data = collect(json.load(open(sys.argv[1], encoding='utf-8')), sys.argv[2] if len(sys.argv) > 2 else None)
        # Keep bot trades the referee already published that the tracker doesn't have yet.
        try:
            sys.path.insert(0, HERE)
            import referee
            old = json.load(open(os.path.join(REPO, 'data', 'game.json'), encoding='utf-8'))
            referee.keep_bot_rows(data, old)
            # The round (Number/Start/End) is set in data/game.json at each round change; a tracker rebuild keeps it.
            if isinstance(old.get('round'), dict):
                data.setdefault('round', old['round'])
        except Exception as e:
            print('note: could not merge referee rows:', e)
        print('wrote', write_json(data))
    print('wrote', page(data), '|', ', '.join(f"{r['Player']} {r['Total value']}" for r in data['standings']), '| trades', len(data['trades']), '| race points', len(data['race']))
