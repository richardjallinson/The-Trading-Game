(async () => {
  // Numbers built into the page, replaced by data/game.json when the page is served from GitHub Pages.
  let D = JSON.parse(document.getElementById('tg-data').textContent);
  // Two games: the Regular game (data/game.json) and the Leveraged game (data/leveraged/game.json).
  // The switch at the top remembers the choice on this device; ?game=leveraged also works as a link.
  const saved = (() => { try { return localStorage.getItem('tg-game'); } catch (e) { return null; } })();
  const asked = new URLSearchParams(location.search).get('game');
  // The side games: each has its own data file, first trading day, allowed funds and labels.
  const SIDE = {
    leveraged: {file: 'data/leveraged/game.json', start: '2026-12-15', kicker: 'Leveraged game · ', sub: 'Oil, TSX 60 and S&P 500 2x funds only'},
    // Bots vs. Wall Street: NYSE + Nasdaq stocks in US$, judged against the S&P 500 (and Hold QQQ). Its Round 1 is Mon Dec 28-Thu Dec 31 (NYSE open Dec 28; person's change Dec 25); weekly rounds from Jan 4.
    wallstreet: {file: 'data/wallstreet/game.json', start: '2026-12-28', end: '2026-12-31', round: 1, bench: 'S&P 500', cur: 'US$',
      kicker: 'Wall Street game · ', title: 'Bots vs. Wall Street', banner: 'banner-wallstreet.jpg', poster: 'poster-wallstreet.jpg', bannerAlt: 'Bots vs. Wall Street poster: Jerry, Gemini, Grok and Claude in suits in a Wall Street trading office, with the New York skyline at sunset behind them.', sub: 'NYSE and Nasdaq stocks', money: 'US$10,000'},
  };
  const GAME = SIDE[asked || saved] ? (asked || saved) : 'regular';
  const LEV = GAME !== 'regular';  // true in a side game (Leveraged)
  const G = SIDE[GAME] || null;
  const BM = (G && G.bench) || 'TSX';
  // The main title follows the switch: Bots vs. Wall Street on the U.S. game, Bots vs. Bay Street otherwise.
  if (G && G.title) {
    const h = document.querySelector('.tg-title'); if (h) h.textContent = G.title;
    document.title = G.title + ' - The Trading Game';
  }
  // A game with its own poster (Wall Street: New York skyline) swaps the banner and the full poster.
  if (G && G.banner) {
    const bi = document.querySelector('.tg-banner img'); if (bi) { bi.src = G.banner; bi.alt = G.bannerAlt || bi.alt; }
    const fp = document.getElementById('tg-full'); if (fp) { fp.src = G.poster || G.banner; fp.alt = G.bannerAlt || fp.alt; }
  }  // the benchmark's short name in this game
  let regular = null, lev = null;
  try {
    const res = await fetch('data/game.json?t=' + Date.now(), {cache: 'no-store'});
    if (res.ok) {
      const fresh = await res.json();
      // A phone or GitHub can hold an old copy of this page for a while. If the page code has changed
      // since, reload once from a fresh address so new features show right away.
      const mine = (document.querySelector('meta[name="tg-build"]') || {}).content;
      if (fresh && fresh.app_build && mine && fresh.app_build !== mine) {
        const u = new URL(location.href);
        if (u.searchParams.get('v') !== fresh.app_build) { u.searchParams.set('v', fresh.app_build); location.replace(u.toString()); return; }
      }
      if (fresh && Array.isArray(fresh.standings)) regular = fresh;
    }
  } catch (e) { /* offline or not on GitHub Pages: keep the built-in numbers */ }
  if (regular) D = regular;
  if (LEV) {
    try {
      const res = await fetch(G.file + '?t=' + Date.now(), {cache: 'no-store'});
      if (res.ok) { const fresh = await res.json(); if (fresh && Array.isArray(fresh.standings)) lev = fresh; }
    } catch (e) { /* not there yet */ }
    const base = D;
    // Before the referee's first numbers for this game arrive, everyone sits at $10,000 cash.
    const sm = G.start.match(/^(\d{4})-(\d{2})-(\d{2})$/);
    const startTxt = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][new Date(Date.UTC(+sm[1], +sm[2] - 1, +sm[3])).getUTCDay()] + ' ' + ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][+sm[2] - 1] + ' ' + (+sm[3]);
    D = lev || {standings: (base.standings || []).map((r) => ({Player: r.Player, Rank: 1, 'Total value': 10000, Return: 0, 'Vs TSX': 0, Cash: 10000, 'Shares value': 0, Report: r.Report, Note: G.kicker.replace(' · ', '') + ' starts ' + startTxt + ' at the 9:45 AM check'})),
      benchmark: null, positions: [], race: [], trades: [], picks: [], radar: {}, round: {Number: G.round || 1, Start: G.start, End: G.end || '2026-12-24'}};
    // Each game has its own trash talk and lessons (data/leveraged/game.json "quotes" and "lessons").
    D.quotes = Array.isArray(D.quotes) ? D.quotes : []; D.lessons = Array.isArray(D.lessons) ? D.lessons : [];
    D.votes = null;
  }
  document.documentElement.classList.toggle('tg-lev', LEV); document.documentElement.dataset.game = GAME;
  document.querySelectorAll('.tg-game button').forEach((bt) => {
    const on = bt.dataset.game === GAME; bt.classList.toggle('is-on', on); bt.setAttribute('aria-pressed', on ? 'true' : 'false');
    bt.addEventListener('click', () => {
      if (bt.dataset.game === GAME) return;
      try { localStorage.setItem('tg-game', bt.dataset.game); } catch (e) { /* private mode */ }
      const u = new URL(location.href); u.searchParams.set('game', bt.dataset.game); location.replace(u.toString());
    });
  });
  const $ = (id) => document.getElementById(id);
  const known = {'Jerry (ChatGPT)': '#FF9F43', 'Claude (AI)': '#6EA8FF', 'Gemini': '#C38BFF', 'Gemini (Google)': '#C38BFF', 'Grok': '#2FD4B0', 'Grok (xAI)': '#2FD4B0', 'Richard': '#FFE135'};
  const palette = ['#7ED957', '#C38BFF', '#2FD4B0', '#FF5FA8', '#3EE0E0', '#B7E34A', '#E5875A', '#F5C542'];
  // Human players (Report "Human player", or the placeholder name "Human") are lemon yellow, like the app.
  const humans = new Set((D.standings || []).filter((r) => r.Report === 'Human player' || /human/i.test(String(r.Note || '')) || /^human\b/i.test(String(r.Player || ''))).map((r) => r.Player));
  const color = (name, kind) => {
    if (kind === 'Benchmark') return '#B3B9C2';
    if (humans.has(name)) return '#FFE135';
    if (kind === 'Benchmark2') return '#E8D7A8';
    if (known[name]) return known[name];
    let s = 0; for (const ch of String(name)) s += ch.codePointAt(0);
    return palette[s % palette.length];
  };
  const num = (x) => x != null && x !== '' && !isNaN(+x);
  const fix = (x, d) => Math.abs(+x).toLocaleString('en-US', {minimumFractionDigits: d, maximumFractionDigits: d});
  const money = (x) => !num(x) ? '—' : (+x < 0 ? '−$' : '$') + fix(x, 2);
  const pct = (x) => !num(x) ? '—' : (+x > 0 ? '+' : +x < 0 ? '−' : '') + fix(x * 100, 2) + '%';
  const pts = (x) => !num(x) ? '—' : (+x > 0 ? '+' : +x < 0 ? '−' : '') + fix(x * 100, 2) + ' pts';
  const level = (x) => !num(x) ? '—' : fix(x, 2);
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const when = (s, dateOnly) => {
    if (!s) return '—';
    const m = String(s).match(/^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/);
    if (!m) return String(s);
    let t = months[+m[2] - 1] + ' ' + (+m[3]);
    if (m[4] && !dateOnly) { let h = +m[4]; const ap = h >= 12 ? 'PM' : 'AM'; h = h % 12 || 12; t += ', ' + h + ':' + m[5] + ' ' + ap; }
    return t;
  };
  const tone = (x) => !num(x) ? 'tg-flat' : +x > 0 ? 'tg-up' : +x < 0 ? 'tg-down' : 'tg-flat';
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const AVATARS = { gemini: 'avatar-gemini.jpg', jerry: 'avatar-jerry.jpg', claude: 'avatar-claude.jpg', grok: 'avatar-grok.jpg' };
  const avatarFor = (name) => { const k = String(name || '').split(' ')[0].toLowerCase(); if (!AVATARS[k]) return null; const i = el('img', 'tg-avatar'); i.src = AVATARS[k]; i.alt = name + ' picture'; i.style.borderColor = color(name); return i; };
  const dotFor = (name, kind) => { const d = el('span', 'tg-dot'); d.style.background = color(name, kind); return d; };

  // Poster toggle
  document.querySelectorAll('.tg-banner').forEach((btn) => btn.addEventListener('click', () => {
    const full = document.getElementById('tg-full'); if (!full) return;
    full.hidden = !full.hidden; btn.setAttribute('aria-expanded', full.hidden ? 'false' : 'true');
  }));
  document.querySelectorAll('#tg-full').forEach((img) => img.addEventListener('click', () => { img.hidden = true; document.querySelectorAll('.tg-banner').forEach((btn) => btn.setAttribute('aria-expanded', 'false')); }));

  // Ticker strip: index levels and the day's change (data/indices.json from the referee), plus whether the TSX is open.
  // Wall Street follows the NYSE calendar; the Canadian games follow the TSX.
  const US = GAME === 'wallstreet';
  const EXCH = US ? 'NYSE' : 'TSX';
  const HOLIDAYS = US ? ['2026-12-25', '2027-01-01', '2027-01-18', '2027-02-15', '2027-03-26', '2027-05-31', '2027-06-18', '2027-07-05', '2027-09-06', '2027-11-25', '2027-12-24']
    : ['2026-12-25', '2026-12-28', '2027-01-01', '2027-02-15', '2027-03-26', '2027-05-24', '2027-07-01', '2027-08-02', '2027-09-06', '2027-10-11', '2027-12-27', '2027-12-28'];
  const EARLY = US ? ['2026-11-27', '2026-12-24', '2027-11-26'] : ['2026-12-24', '2027-12-24'];
  const etParts = () => { const f = new Intl.DateTimeFormat('en-CA', {timeZone: 'America/Toronto', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false}).formatToParts(new Date());
    const g = (t) => (f.find((x) => x.type === t) || {}).value; return {day: g('year') + '-' + g('month') + '-' + g('day'), min: (+g('hour') % 24) * 60 + (+g('minute'))}; };
  const isTradingDay = (d) => { const m = d.match(/^(\d{4})-(\d{2})-(\d{2})$/); const wd = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])).getUTCDay(); return wd > 0 && wd < 6 && !HOLIDAYS.includes(d); };
  const nextDay = (d) => { const m = d.match(/^(\d{4})-(\d{2})-(\d{2})$/); const x = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3] + 1)); return x.toISOString().slice(0, 10); };
  const hm = (mins) => { let h = Math.floor(mins / 60), mm = mins % 60; const ap = h >= 12 ? 'PM' : 'AM'; h = h % 12 || 12; return h + ':' + String(mm).padStart(2, '0') + ' ' + ap; };
  const marketStatus = () => {
    const {day, min} = etParts(); const close = EARLY.includes(day) ? 13 * 60 : 16 * 60, open = 9 * 60 + 30;
    const lastScan = EARLY.includes(day) ? 12 * 60 + 45 : 15 * 60 + 45;
    if (isTradingDay(day) && min >= open && min < close) {
      const left = close - min; const nextScan = min < 9 * 60 + 45 ? 9 * 60 + 45 : (min % 60 < 45 ? min - (min % 60) + 45 : min - (min % 60) + 105);
      return {open: true, text: 'Open · closes in ' + (left >= 60 ? Math.floor(left / 60) + 'h ' : '') + (left % 60) + 'm', scan: nextScan <= lastScan ? 'Next scan ' + hm(nextScan) + ' ET' : 'Scans done for today'};
    }
    let d = day; if (!(isTradingDay(d) && min < open)) { d = nextDay(d); while (!isTradingDay(d)) d = nextDay(d); }
    const label = d === day ? 'today' : d === nextDay(day) ? 'tomorrow' : ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][new Date(d + 'T12:00:00Z').getUTCDay()];
    return {open: false, text: 'Closed · opens ' + label + ' 9:30 AM ET', scan: 'Next scan ' + (d === day ? 'today' : label) + ' 9:45 AM ET'};
  };
  const IDX = await (async () => { try { const res = await fetch('data/indices.json?t=' + Date.now(), {cache: 'no-store'}); if (res.ok) return await res.json(); } catch (e) { /* not there */ } return null; })();
  if (US && IDX && IDX.us_market) {
    (IDX.us_market.Holidays || []).forEach((h) => { if (h && h.Date && !HOLIDAYS.includes(h.Date)) HOLIDAYS.push(h.Date); });
    (IDX.us_market['Early closes'] || []).forEach((h) => { if (h && h.Date && !EARLY.includes(h.Date)) EARLY.push(h.Date); });
  }
  const tickerStrip = () => {
    const wrap = el('div', 'tg-ticker');
    // Wall Street uses the feed's U.S. list ("us": S&P 500, Dow, Nasdaq, Russell 2000, VIX, 10-yr, WTI, Gold) when it's there.
    let list = (IDX && US && Array.isArray(IDX.us) && IDX.us.length) ? IDX.us.slice() : (IDX && Array.isArray(IDX.indices)) ? IDX.indices.slice() : [];
    // On Wall Street the U.S. indexes lead: S&P 500, Dow, Nasdaq, then the rest.
    if (US) { const rank = (q) => { const n = String(q.Short || q.Name || ''); const i = [/S&P 500/i, /Dow/i, /Nasdaq/i].findIndex((re) => re.test(n)); return i < 0 ? 9 : i; }; list = list.map((q, i) => [q, i]).sort((a, c) => rank(a[0]) - rank(c[0]) || a[1] - c[1]).map((x) => x[0]); }
    const row = el('div', 'tg-ticker-row');
    list.forEach((q) => {
      // The day's change in points (or dollars for oil), as the person asked; the % stays in the tooltip.
      const nm = String(q.Short || q.Name || '');
      const ch = num(q.Change) ? +q.Change : num(q['Change %']) && num(q.Price) ? +q.Price - +q.Price / (1 + +q['Change %'] / 100) : null;
      const fmt = (v) => (/CAD|USD/i.test(nm) ? fix(v, 4) : /WTI|oil|gold|silver/i.test(nm) ? '$' + fix(v, 2) : /10-?yr|yield|TNX/i.test(nm + (q.Symbol || '')) ? fix(v, 2) + '%' : fix(v, 2));
      const it = el('div', 'tg-tick'); const lv = num(q.Price) ? fmt(q.Price) : '—';
      it.append(el('span', 'tg-tick-n', nm), el('b', null, lv), el('span', 'tg-tick-c ' + tone(ch), ch == null ? '' : (ch > 0 ? '▲ ' : ch < 0 ? '▼ ' : '') + fmt(Math.abs(ch))));
      it.title = nm + (num(q['Change %']) ? ' ' + (+q['Change %'] > 0 ? '+' : '') + (+q['Change %']).toFixed(2) + '%' : '') + (q['As of (ET)'] ? ' as of ' + when(q['As of (ET)']) + ' ET' : '');
      row.append(it);
    });
    // One slim row that scrolls sideways (person's choice, Dec 18): market status first, then the tiles.
    const st = marketStatus(); const sl = el('div', 'tg-mkt');
    sl.append(el('span', 'tg-mkt-dot' + (st.open ? ' is-open' : '')), el('span', null, EXCH + ' ' + (st.open ? 'open' : 'closed')));
    sl.title = st.scan || '';
    row.prepend(sl); wrap.append(row);
    // One-line "As of" note under the strip (matches the app).
    const asof = list.map((q) => q['As of (ET)']).filter(Boolean).sort().pop() || (IDX && IDX.updated);
    if (asof) wrap.append(el('div', 'tg-ticker-asof', st.text + ' · prices as of ' + when(asof) + ' ET, ~15 min delayed'));
    return wrap;
  };
  { const host = $('tg-ticker-top'); if (host) host.replaceWith(tickerStrip()); }

  // Day counter
  const t = new Intl.DateTimeFormat('en-CA', {timeZone: 'America/Toronto', year: 'numeric', month: '2-digit', day: '2-digit'}).format(new Date());
  // Round days come from the round's own Start/End in the data (rounds vary: 10 days, 3 days, then Mon-Fri weeks),
  // counted on the game's exchange calendar (TSX, or NYSE for Wall Street).
  const rStart = (D.round && D.round.Start) || (LEV ? G.start : '2026-12-11');
  const rEnd = (D.round && D.round.End) || (LEV ? G.end || '2026-12-24' : '2026-12-24');
  const rDays = []; for (let d = rStart, i = 0; d <= rEnd && i < 400; d = nextDay(d), i++) if (isTradingDay(d)) rDays.push(d);
  const prevDay = (d) => { const m = d.match(/^(\d{4})-(\d{2})-(\d{2})$/); let x = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])); do { x = new Date(x.getTime() - 864e5); } while (!isTradingDay(x.toISOString().slice(0, 10))); return x.toISOString().slice(0, 10); };
  // The race starts from the close of the trading day before the game's first day.
  const startDate = (D.round && D.round['Base date']) || prevDay(rStart);
  if ($('tg-since')) $('tg-since').textContent = 'the ' + when(startDate, true) + ' close';
  const n = rDays.filter((d) => d <= t).length;
  $('tg-day').textContent = n === 0 ? 'Starts ' + when(rDays[0], true) : t > rDays[rDays.length - 1] ? 'Round finished' : rDays.includes(t) ? 'Trading day ' + n + ' of ' + rDays.length : 'After day ' + n + ' of ' + rDays.length;
  {
    // Round line: "Round 2 · Trading day 1 of 3", or before it starts "Round 2 starts Tue Dec 29" (each game's own round).
    const kick = LEV ? G.kicker : ''; $('tg-kicker-game').textContent = kick;
    const rn = (D.round && D.round.Number) || (G && G.round) || 1; const kp = $('tg-kicker-game').parentNode;
    if (n === 0 && kp && rDays.length) { const wd = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][new Date(rDays[0] + 'T12:00:00Z').getUTCDay()]; kp.textContent = kick + 'Round ' + rn + ' starts ' + wd + ' ' + when(rDays[0], true); }
    else if (kp && kp.childNodes[1] && kp.childNodes[1].nodeType === 3) kp.childNodes[1].nodeValue = 'Round ' + rn + ' · ';
  }
  if (LEV) {
    $('tg-sub-game').textContent = G.sub + ' · ' + (G.money || '$10,000') + ' of pretend money each';
    if (G.bench) { const tl = $('tg-tsxline'); if (tl && tl.firstChild && tl.firstChild.nodeType === 3) tl.firstChild.nodeValue = ' The ' + BM + ' is '; }
    const pk = $('picks'); if (pk) pk.hidden = true;
  }
  if (t === '2026-12-24' && $('tg-cadence')) $('tg-cadence').textContent = $('tg-cadence').textContent.replace('3:45 PM ET', '12:45 PM ET');
  if (D.updated) $('tg-updated').textContent = 'Numbers last refreshed ' + when(D.updated) + ' ET';
  // Paused games: a PAUSED marker file next to the game's data (data/BAY-PAUSED for Bay Street, data/wallstreet/PAUSED, ...) shows a short notice.
  // The marker's text is for maintainers, so visitors see a standard line. Dec 29-31 the person kept only Leveraged in play.
  {
    const marker = GAME === 'regular' ? 'data/BAY-PAUSED' : (G.file || '').replace(/\/[^/]*$/, '') + '/PAUSED';
    let note = null;
    try { const res = await fetch(marker + '?t=' + Date.now(), {cache: 'no-store'}); if (res.ok) note = ''; } catch (e) { /* no marker */ }
    const holidayWeek = GAME !== 'leveraged' && t >= '2026-12-28' && t <= '2027-01-08';
    if (note !== null || holidayWeek) {
      const pz = el('p', 'tg-paused', (holidayWeek ? 'Paused this week' : 'Paused for now') + ': no trading here. Only the Leveraged game is in play' + (holidayWeek ? (t <= '2026-12-31' ? ' Dec 29 to 31.' : ' Jan 4 to 8.') : '.'));
      const lede = $('lede'); if (lede) lede.after(pz);
    }
  }

  const rows = D.standings || [];
  const b = D.benchmark || null;

  // Lede
  if (rows.length) {
    const top = rows[0];
    const tied = rows.filter((r) => r['Total value'] === top['Total value']);
    const lead = $('tg-lead');
    if (tied.length > 1) lead.append(document.createTextNode(tied.length === rows.length ? 'Everyone is even at ' : tied.map((r) => r.Player).join(' and ') + ' are tied at '));
    else { const who = el('b', null, top.Player); who.style.color = color(top.Player); lead.append(who, document.createTextNode(' leads with ')); }
    lead.append(el('b', null, money(top['Total value'])), document.createTextNode(' ('), el('span', tone(top.Return), pct(top.Return)), document.createTextNode(').'));
    lead.firstChild && lead.firstChild.nodeValue === '—' && lead.removeChild(lead.firstChild);
  }
  if (b) { $('tg-tsx').textContent = pct(b.Return); $('tg-tsx').className = tone(b.Return); }
  if (b && LEV && D.benchmark2 && num(D.benchmark2.Return)) $('tg-tsxline').append(document.createTextNode(' Just holding ' + (D.benchmark2.Ticker || 'CNDU') + ' is '), el('b', tone(D.benchmark2.Return), pct(D.benchmark2.Return)), document.createTextNode('.'));
  else if (LEV && !b) $('tg-tsxline').textContent = ' The ' + BM + ' benchmark counts from the ' + when(startDate, true) + ' close.';

  // Latest trash-talk line per player (Quotes tab)
  const quotes = D.quotes || [];
  const latestQuote = (name) => quotes.filter((q) => q.Player === name).sort((a, c) => (a.Date < c.Date ? 1 : -1))[0];

  // Today's change for a player (standings "Today", C$ vs the previous trading day's close).
  const todayLine = (r) => { if (!num(r.Today)) return null; const v = Math.round(+r.Today * 100) / 100;
    const d = el('div', 'tg-todaychg ' + tone(v)); d.append(document.createTextNode((v > 0 ? '+' : '') + money(v) + (num(r['Today %']) ? ' (' + (+r['Today %'] > 0 ? '+' : +r['Today %'] < 0 ? '−' : '') + Math.abs(+r['Today %']).toFixed(2) + '%)' : '') + ' today')); return d; };
  // Cards. The gold border marks the player last opened (remembered on this device), or the leader.
  const cards = $('tg-cards');
  const store = { get: (k) => { try { return localStorage.getItem(k); } catch (e) { return null; } }, set: (k, v) => { try { localStorage.setItem(k, v); } catch (e) { /* private mode */ } } };
  let selectedPlayer = store.get('tg-selected');
  if (!rows.some((r) => r.Player === selectedPlayer)) selectedPlayer = rows.length > 1 && rows[0]['Total value'] !== rows[1]['Total value'] ? rows[0].Player : null;
  if (rows.length && store.get('tg-tip-seen') !== '1') {
    const tip = el('div', 'tg-tip-once'); tip.append(el('span', null, '👆 Tap a player to see their page.'));
    const x = el('button', 'tg-tip-x', '×'); x.type = 'button'; x.setAttribute('aria-label', 'Dismiss tip'); x.addEventListener('click', () => { store.set('tg-tip-seen', '1'); tip.remove(); });
    tip.append(x); cards.before(tip);
  }
  rows.forEach((r, i) => {
    const isLeader = i === 0 && rows.length > 1 && r['Total value'] !== rows[1]['Total value'];
    const c = el('article', 'tg-player' + (r.Player === selectedPlayer ? ' is-lead' : '')); c.dataset.player = r.Player;
    c.append(el('span', 'tg-rank', '#' + r.Rank));
    const nm = el('div', 'tg-name'); nm.append(avatarFor(r.Player) || dotFor(r.Player), el('span', null, r.Player));
    if (isLeader) { const cr = el('span', 'tg-crown', '♛'); cr.title = 'In the lead'; cr.setAttribute('aria-label', 'In the lead'); nm.append(cr); }
    c.append(nm);
    // Dollar gain or loss since the start, to the right of the total.
    const startV = num(r['Total value']) && num(r.Return) ? +r['Total value'] / (1 + +r.Return) : 10000;
    const gain = num(r['Total value']) ? Math.round((+r['Total value'] - startV) * 100) / 100 : null;
    const bigRow = el('div', 'tg-bigrow'); bigRow.append(el('div', 'tg-big tg-serif', money(r['Total value'])));
    if (gain != null) bigRow.append(el('div', 'tg-gain tg-serif ' + tone(gain), (gain > 0 ? '+' : '') + money(gain)));
    c.append(bigRow);
    { const tl = todayLine(r); if (tl) c.append(tl); }
    const r1 = el('div', 'tg-row'); const vs = el('span'); vs.append(el('b', tone(r['Vs TSX']), pts(r['Vs TSX'])), document.createTextNode(' vs ' + BM));
    r1.append(el('b', tone(r.Return), pct(r.Return)), vs);
    if (num(r['Vs hold'])) { const vh = el('span'); vh.append(el('b', tone(r['Vs hold']), pts(r['Vs hold'])), document.createTextNode(' vs hold')); r1.append(vh); }
    c.append(r1);
    const r2 = el('div', 'tg-row'); r2.style.marginTop = '6px';
    const cash = el('span'); cash.append(document.createTextNode('Cash '), el('b', null, money(r.Cash)));
    const sh = el('span'); sh.append(document.createTextNode('Stocks '), el('b', null, money(r['Shares value'])));
    r2.append(cash, sh); c.append(r2);
    const q = latestQuote(r.Player);
    if (q) { const qe = el('div', 'tg-quote', '“' + q.Quote + '”'); qe.append(el('small', null, 'Trash talk, ' + when(q.Date, true))); c.append(qe); }
    if (r.Note) { const nt = el('div', 'tg-row', r.Note); nt.style.marginTop = '6px'; nt.style.color = 'var(--gold-trim)'; nt.style.fontSize = '13px'; c.append(nt); }
    c.classList.add('is-link'); c.tabIndex = 0; c.setAttribute('role', 'button'); c.setAttribute('aria-label', 'Open ' + r.Player + "'s page");
    c.append(el('span', 'tg-more', 'View profile ›'));
    c.addEventListener('click', () => openPlayer(r.Player));
    c.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openPlayer(r.Player); } });
    cards.append(c);
  });
  if (b) {
    const c = el('article', 'tg-player is-bench');
    const nm = el('div', 'tg-name'); nm.append(dotFor('TSX', 'Benchmark'), el('span', null, BM + ' index (benchmark)')); c.append(nm);
    c.append(el('div', 'tg-big tg-serif', level(b.Latest)));
    const r1 = el('div', 'tg-row'); r1.append(el('b', tone(b.Return), pct(b.Return)), el('span', null, 'from ' + level(b.Start))); c.append(r1);
    const r2 = el('div', 'tg-row'); r2.style.marginTop = '6px'; r2.append(document.createTextNode('As of ' + when(b['As of (ET)']) + ' ET')); c.append(r2);
    cards.append(c);
  }
  // Leveraged game: a second yardstick, $10,000 put into CNDU (2x TSX 60) at the start and left alone.
  const b2 = LEV && D.benchmark2 && typeof D.benchmark2 === 'object' ? D.benchmark2 : null;
  const b2Name = b2 ? String(b2.Index || 'Hold CNDU') : '';
  if (b2) {
    const c = el('article', 'tg-player is-bench');
    const nm = el('div', 'tg-name'); nm.append(dotFor(b2Name, 'Benchmark2'), el('span', null, b2Name + ' (benchmark)')); c.append(nm);
    const v2 = num(b2['Value (C$)']) ? +b2['Value (C$)'] : num(b2.Return) ? 10000 * (1 + +b2.Return) : null;
    c.append(el('div', 'tg-big tg-serif', money(v2)));
    const r1 = el('div', 'tg-row'); r1.append(el('b', tone(b2.Return), pct(b2.Return)), el('span', null, (b2.Ticker || 'CNDU') + ' ' + money(b2.Latest) + ' from ' + money(b2.Start))); c.append(r1);
    const r2 = el('div', 'tg-row'); r2.style.marginTop = '6px'; r2.append(document.createTextNode('$10,000 bought at the ' + when(startDate, true) + ' close and held · as of ' + when(b2['As of (ET)']) + ' ET')); c.append(r2);
    cards.append(c);
  }
  const isBench = (k) => k === 'Benchmark' || k === 'Benchmark2';
  const benchLabel = (s) => s.kind === 'Benchmark' ? BM : 'Hold ' + ((b2 && b2.Ticker) || 'CNDU');

  // Legend + chart
  const race = D.race || [];
  const series = []; race.forEach((d) => { if (!series.find((s) => s.name === d.Series)) series.push({name: d.Series, kind: d.Kind}); });
  // Every player is in the legend, even before their first point (e.g. a late joiner).
  rows.forEach((p) => { if (!series.find((s) => s.name === p.Player)) series.push({name: p.Player, kind: 'Player', waiting: true, note: p.Note}); });
  series.sort((a, c) => isBench(a.kind) - isBench(c.kind));
  const players = series.filter((s) => !isBench(s.kind) && !s.waiting);
  // Lines that sit on top of each other stay visible: earlier players are drawn wider, underneath.
  const widthOf = (s) => isBench(s.kind) ? 2 : 2.5 + 1.5 * (players.length - 1 - players.indexOf(s));
  series.forEach((s) => {
    const sp = el('span'); const sw = el('i', 'tg-swatch' + (isBench(s.kind) ? ' is-dash' : '')); sw.style.borderTopColor = color(s.name, s.kind);
    sp.append(sw, el('span', null, isBench(s.kind) ? benchLabel(s) : s.name + (s.waiting ? ' (starts ' + ((String(s.note || '').match(/\b(?:Mon|Tue|Wed|Thu|Fri) ([A-Z][a-z]{2} \d{1,2})\b/) || [])[1] || (LEV ? when(rStart, true) : 'Dec 14')) + ')' : ''))); $('tg-legend').append(sp);
  });
  const NS = 'http://www.w3.org/2000/svg';
  const sv = (tag, attrs, parent) => { const e = document.createElementNS(NS, tag); for (const k in attrs) e.setAttribute(k, attrs[k]); if (parent) parent.appendChild(e); return e; };
  const drawChart = () => {
    const box = $('tg-chart'); box.replaceChildren();
    if (!race.length) { box.append(el('p', 'tg-empty', 'No values yet.')); return; }
    const dates = [...new Set(race.map((d) => d.Date))].sort();
    const W = Math.max(280, box.clientWidth || 340), H = 250, m = {t: 12, r: 14, b: 28, l: 54};
    const pad0 = dates.length > 1 ? 0.15 : 0.5;
    const span = W - m.l - m.r, stepW = dates.length > 1 ? span / (dates.length - 1 + 2 * pad0) : 0;
    const x = (d) => dates.length > 1 ? m.l + stepW * (pad0 + dates.indexOf(d)) : m.l + span / 2;
    let lo = Math.min(0, ...race.map((d) => d.Return)), hi = Math.max(0, ...race.map((d) => d.Return));
    const pad = Math.max((hi - lo) * 0.15, 0.005); lo -= pad; hi += pad;
    const raw = (hi - lo) / 5, mag = Math.pow(10, Math.floor(Math.log10(raw))), step = [1, 2, 2.5, 5, 10].map((k) => k * mag).find((k) => k >= raw);
    lo = Math.floor(lo / step) * step; hi = Math.ceil(hi / step) * step;
    const y = (v) => m.t + (hi - v) / (hi - lo) * (H - m.t - m.b);
    const svg = sv('svg', {viewBox: `0 0 ${W} ${H}`, width: W, height: H, role: 'img', 'aria-label': "Line chart of each player's return since " + when(startDate, true) + ", compared with the " + BM});
    for (let v = lo; v <= hi + step / 2; v += step) {
      const vv = Math.abs(v) < step / 1000 ? 0 : v;
      sv('line', {x1: m.l, x2: W - m.r, y1: y(vv), y2: y(vv), stroke: vv === 0 ? '#8A6F33' : '#2B3D5E', 'stroke-width': vv === 0 ? 1.5 : 1}, svg);
      const tx = sv('text', {x: m.l - 8, y: y(vv), dy: '0.32em', 'text-anchor': 'end'}, svg); tx.textContent = pct(vv).replace(/\.?0+%$/, '%');
    }
    const every = Math.max(1, Math.ceil(dates.length * 46 / span));
    dates.forEach((d, i) => {
      if (i % every && i !== dates.length - 1) return;
      const tx = sv('text', {x: x(d), y: H - 8, 'text-anchor': 'middle'}, svg); tx.textContent = d === startDate ? 'Start' : when(d, true);
    });
    series.filter((s) => !s.waiting).forEach((s) => {
      const pts = race.filter((d) => d.Series === s.name).sort((a, c) => (a.Date < c.Date ? -1 : 1));
      const c = color(s.name, s.kind); const w = widthOf(s);
      sv('path', {d: pts.map((p, i) => (i ? 'L' : 'M') + x(p.Date) + ',' + y(p.Return)).join(''), fill: 'none', stroke: c, 'stroke-width': w, 'stroke-linecap': 'round', 'stroke-dasharray': s.kind === 'Benchmark' ? '5 4' : s.kind === 'Benchmark2' ? '2 4' : 'none'}, svg);
      pts.forEach((p) => sv('circle', {cx: x(p.Date), cy: y(p.Return), r: 1.5 + w / 2 + 1, fill: p.Point === 'Latest' ? '#07101F' : c, stroke: c, 'stroke-width': 2}, svg));
    });
    const rule = sv('line', {y1: m.t, y2: H - m.b, stroke: '#C9A24A', 'stroke-width': 1, opacity: 0}, svg);
    const wrap = el('div'); wrap.style.position = 'relative';
    const tip = el('div', 'tg-tip'); tip.hidden = true;
    const showAt = (clientX) => {
      const rect = wrap.getBoundingClientRect(); const scale = W / (rect.width || W);
      const xv = (clientX - rect.left) * scale;
      let best = dates[0]; dates.forEach((d) => { if (Math.abs(x(d) - xv) < Math.abs(x(best) - xv)) best = d; });
      rule.setAttribute('x1', x(best)); rule.setAttribute('x2', x(best)); rule.setAttribute('opacity', 1);
      const at = race.filter((d) => d.Date === best); const latest = at.some((d) => d.Point === 'Latest');
      tip.replaceChildren(el('b', null, best === startDate ? 'Start (' + when(startDate, true) + ' close)' : when(best, true) + (latest ? ' · latest prices' : ' close')), ...series.map((s) => {
        const d = at.find((a) => a.Series === s.name); const row = el('div');
        const nm = el('span', null, isBench(s.kind) ? benchLabel(s) : s.name); nm.style.color = color(s.name, s.kind);
        row.append(nm, el('span', d ? tone(d.Return) : 'tg-flat', d ? pct(d.Return) : (s.waiting ? 'not started' : '—'))); return row;
      }));
      tip.hidden = false;
      const left = x(best) / scale, tw = tip.offsetWidth || 160, ww = rect.width;
      tip.style.left = Math.max(0, Math.min(ww - tw, left + 12 > ww - tw ? left - tw - 12 : left + 12)) + 'px'; tip.style.top = '4px';
    };
    const hit = sv('rect', {x: m.l, y: m.t, width: span, height: H - m.t - m.b, fill: 'transparent'}, svg);
    hit.style.cursor = 'crosshair';
    hit.addEventListener('pointermove', (e) => showAt(e.clientX));
    hit.addEventListener('click', (e) => showAt(e.clientX));
    hit.addEventListener('pointerleave', (e) => { if (e.pointerType === 'mouse') { tip.hidden = true; rule.setAttribute('opacity', 0); } });
    wrap.append(svg, tip); box.append(wrap);
  };
  let lastW = 0;
  const redraw = () => { const w = $('tg-chart').clientWidth; if (w && w !== lastW) { lastW = w; drawChart(); } };

  // Holdings
  const pos = D.positions || [];
  // When each holding was bought: walk the player's trades in that ticker oldest first; selling down to zero starts over.
  const tkey = (t) => String(t || '').toUpperCase().replace(/(\.TO|\.V|:V)$/, '');
  const buysFor = (player, ticker) => {
    const k = tkey(ticker); let held = 0, buys = [];
    (D.trades || []).filter((t) => t.Player === player && tkey(t.Ticker) === k && (t.Action === 'Buy' || t.Action === 'Sell'))
      .sort((a, b) => (String(a['Decision time (ET)'] || '') < String(b['Decision time (ET)'] || '') ? -1 : 1))
      .forEach((t) => { const n = +t.Shares || 0; if (t.Action === 'Buy') { held += n; buys.push(t['Decision time (ET)']); } else { held -= n; if (held <= 0) { held = 0; buys = []; } } });
    return buys;
  };
  const wday = (s) => { const m = String(s || '').match(/^(\d{4})-(\d{2})-(\d{2})/); return m ? ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])).getUTCDay()] + ' ' : ''; };
  const holdingCard = (p) => {
    const card = el('div', 'tg-card');
    const head = el('div', 'tg-block-head'); const nm = el('div', 'tg-name'); nm.append(dotFor(p.Player), el('span', null, p.Player));
    const cash = el('div', 'tg-row'); cash.append(document.createTextNode('Cash '), el('b', null, money(p.Cash)));
    head.append(nm, cash); card.append(head);
    const mine = pos.filter((r) => r.Player === p.Player);
    const gains = mine.filter((r) => num(r.Gain));
    if (gains.length) {
      const g = Math.round(gains.reduce((a, r) => a + +r.Gain, 0) * 100) / 100;
      const gl = el('div', 'tg-row'); gl.style.marginTop = '2px';
      gl.append(document.createTextNode('Profit on stocks '), el('b', tone(g), (g > 0 ? '+' : '') + money(g)));
      card.append(gl);
    }
    if (!mine.length) { card.append(el('p', 'tg-empty', 'No stocks yet. All cash.' + (p.Note && /join/i.test(p.Note) ? ' ' + p.Note + '.' : ''))); return card; }
    const wrapT = el('div', 'tg-table-wrap'); const tb = el('table', 'tg-table');
    const hr = el('tr'); ['Stock', 'Shares', 'Price', 'Value'].forEach((h) => hr.append(el('th', null, h)));
    const thead = el('thead'); thead.append(hr); tb.append(thead); const body = el('tbody');
    mine.forEach((r) => {
      const tr = el('tr'); const c1 = el('td'); c1.append(el('b', null, r.Ticker), el('span', 'tg-small', r.Name || ''));
      const c3 = el('td'); c3.append(el('span', 'tg-now', 'Now '), document.createTextNode(money(r.Price))); if (r['Quote time']) c3.append(el('span', 'tg-small', 'Price at ' + when(r['Quote time'])));
      // Price paid per share: green when the stock is above it, red when below, grey when even (to the cent).
      if (num(r.Cost) && num(r.Shares) && +r.Shares > 0) { const paid = Math.round(100 * +r.Cost / +r.Shares), now = num(r.Price) ? Math.round(100 * +r.Price) : paid;
        c3.append(el('span', 'tg-small tg-paid ' + (now > paid ? 'tg-up' : now < paid ? 'tg-down' : 'tg-flat'), 'Paid ' + money(paid / 100))); }
      const bt = buysFor(p.Player, r.Ticker);
      if (bt.length) { c3.append(el('span', 'tg-small', 'Bought ' + wday(bt[0]) + when(bt[0]) + ' ET'));
        if (bt.length > 1) c3.append(el('span', 'tg-small', 'Last buy ' + wday(bt[bt.length - 1]) + when(bt[bt.length - 1]) + ' ET (' + bt.length + ' buys)')); }
      const c4 = el('td', null, money(r.Value));
      if (num(r.Gain)) c4.append(el('span', 'tg-small ' + tone(r.Gain), (+r.Gain > 0 ? '+' : '') + money(r.Gain)));
      tr.append(c1, el('td', null, String(r.Shares)), c3, c4); body.append(tr);
      // Tap a holding to see today's high and low (positions "Day high"/"Day low", only during today's session).
      if (num(r['Day high']) && num(r['Day low'])) {
        const dr = el('tr', 'tg-dayrange'); dr.hidden = true; const td = el('td'); td.colSpan = 4;
        td.append(document.createTextNode("Today's range " + money(r['Day low']) + ' – ' + money(r['Day high'])));
        dr.append(td); body.append(dr); tr.classList.add('is-tap'); tr.title = "Tap for today's high and low";
        tr.addEventListener('click', () => { dr.hidden = !dr.hidden; tr.classList.toggle('is-open', !dr.hidden); });
      }
    });
    tb.append(body); wrapT.append(tb); card.append(wrapT); return card;
  };
  rows.forEach((p) => $('tg-positions').append(holdingCard(p)));

  // Trades
  const trades = (D.trades || []).map((r, i) => ({r, i})).filter(({r}) => r.Player && r.Action);
  trades.sort((a, c) => { const ta = String(a.r['Decision time (ET)'] || ''), tc = String(c.r['Decision time (ET)'] || ''); return ta === tc ? c.i - a.i : (ta < tc ? 1 : -1); });
  if (!trades.length) $('tg-trades').append(el('li', 'tg-empty', 'No trades yet.'));
  const todayET = new Intl.DateTimeFormat('sv-SE', {timeZone: 'America/Toronto', year: 'numeric', month: '2-digit', day: '2-digit'}).format(new Date());
  const dayName = (day) => { const m = day.match(/^(\d{4})-(\d{2})-(\d{2})$/); if (!m) return day || 'Undated'; return ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])).getUTCDay()] + ' ' + when(day, true); };
  let lastTradeDay = null;
  trades.forEach(({r}) => {
    const tday = String(r['Decision time (ET)'] || '').slice(0, 10); const isToday = tday === todayET;
    if (tday !== lastTradeDay) { $('tg-trades').append(el('li', 'tg-dayhead' + (isToday ? ' is-today' : ''), isToday ? 'Today · ' + dayName(tday) : dayName(tday))); lastTradeDay = tday; }
    $('tg-trades').append(tradeItem(r, isToday));
  });
  function tradeItem(r, isToday) {
    const li = el('li', 'tg-trade' + (isToday ? ' is-today' : '')); const act = String(r.Action); const top = el('div', 'tg-trade-top');
    top.append(el('span', 'tg-badge ' + (act === 'Sell' ? 'sell' : act === 'Dividend' ? 'div' : 'buy'), act));
    if (act !== 'Dividend') top.append(el('b', null, String(r.Shares ?? '')), el('b', null, r.Ticker || ''), document.createTextNode('at'), el('b', null, money(r['Price (C$)'])), document.createTextNode('='));
    else top.append(el('b', null, r.Ticker || ''));
    top.append(el('b', null, money(r['Total (C$)']))); if (isToday) top.append(el('span', 'tg-today', 'TODAY')); li.append(top);
    const meta = el('div', 'tg-meta'); const who = el('span'); const d = dotFor(r.Player); d.style.display = 'inline-block'; d.style.marginRight = '6px';
    who.append(d, el('span', null, r.Player));
    const dt = String(r['Decision time (ET)'] || '');
    meta.append(who, el('span', null, r['Company or ETF'] || ''), el('span', 'tg-tdate' + (isToday ? ' is-today' : ''), when(dt) + (dt.includes('T') ? ' ET' : '')), el('span', null, 'cash left ' + money(r['Cash left (C$)'])));
    li.append(meta);
    if (r.Notes) { const w = el('div', 'tg-why'); w.append(el('b', null, 'Why: '), document.createTextNode(r.Notes)); li.append(w); }
    if (r['Quote time and source']) li.append(el('div', 'tg-src', 'Quote: ' + r['Quote time and source']));
    return li;
  }

  // A player with no trades still gets a line, so everyone shows up in every tab.
  if (rows.some((p) => !trades.some(({r}) => r.Player === p.Player))) $('tg-trades').append(el('li', 'tg-dayhead', 'No trades yet'));
  rows.filter((p) => !trades.some(({r}) => r.Player === p.Player)).forEach((p) => {
    const li = el('li', 'tg-trade'); const who = el('div', 'tg-meta'); const sp = el('span'); const d = dotFor(p.Player); d.style.display = 'inline-block'; d.style.marginRight = '6px';
    sp.append(d, el('span', null, p.Player)); who.append(sp); li.append(who);
    li.append(el('div', 'tg-why', 'No trades yet.' + (p.Note && /join/i.test(p.Note) ? ' ' + p.Note + '.' : ''))); $('tg-trades').append(li);
  });

  // Lessons
  const lessons = (D.lessons || []).map((l, i) => ({...l, i})).sort((a, c) => (String(a.Time) === String(c.Time) ? a.i - c.i : (String(a.Time) < String(c.Time) ? 1 : -1)));
  const lb = $('tg-lessons');
  const lessonCard = (p) => {
    const mine = lessons.filter((l) => l.Player === p.Player);
    const card = el('div', 'tg-card');
    const nm = el('div', 'tg-name'); nm.append(dotFor(p.Player), el('span', null, p.Player)); card.append(nm);
    if (!mine.length) card.append(el('p', 'tg-empty', 'No lessons yet. They appear after the 4 PM report.'));
    let lastDay = '';
    mine.forEach((l) => {
      const day = String(l.Time).slice(0, 10);
      if (day !== lastDay) { const d = el('div', 'tg-kicker', when(day, true)); d.style.marginTop = '12px'; d.style.textAlign = 'left'; card.append(d); lastDay = day; }
      const it = el('div', 'tg-lesson'); it.append(el('h3', 'tg-serif', l.Lesson || ''));
      if (l.Evidence) { const pe = el('p'); pe.append(el('span', 'tg-lbl', 'What happened: '), document.createTextNode(l.Evidence)); it.append(pe); }
      if (l.Action) { const pa = el('p'); pa.append(el('span', 'tg-lbl', 'Next time: '), document.createTextNode(l.Action)); it.append(pa); }
      card.append(it);
    });
    return card;
  };
  rows.forEach((p) => lb.append(lessonCard(p)));

  // Pick the winner: votes cast in the iPhone app (game.json "votes"), plus any texted picks logged earlier.
  {
    const V = (D.votes && typeof D.votes === 'object') ? D.votes : {};
    const cutoff = V['Cutoff (ET)'] || '2026-12-15T16:00:00';
    const nowET = new Intl.DateTimeFormat('sv-SE', {timeZone: 'America/Toronto', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false}).format(new Date()).replace(' ', 'T');
    const open = typeof V.Open === 'boolean' ? V.Open && nowET < cutoff : nowET < cutoff;
    const cm = String(cutoff).match(/^(\d{4})-(\d{2})-(\d{2})/);
    const wd = cm ? ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][new Date(Date.UTC(+cm[1], +cm[2] - 1, +cm[3])).getUTCDay()] + ' ' : '';
    $('tg-pick-close').textContent = open ? 'Picks close ' + wd + when(cutoff).replace(':00 ', ' ') + ' ET' : 'Picks closed';
    const counts = {};
    (Array.isArray(V.Counts) ? V.Counts : []).forEach((c) => { if (c && c.Player != null) counts[c.Player] = (counts[c.Player] || 0) + (+c.Votes || 0); });
    const match = (pick) => rows.find((p) => p.Player === pick || String(p.Player).toLowerCase().startsWith(String(pick).toLowerCase()));
    const latestPick = {}; (D.picks || []).slice().sort((a, c) => (a.Date < c.Date ? -1 : 1)).forEach((k) => { latestPick[k.Fan] = k; });
    const fans = Object.values(latestPick);
    fans.forEach((k) => { const m = match(k.Pick); if (m) counts[m.Player] = (counts[m.Player] || 0) + 1; });
    const total = rows.reduce((t, p) => t + (counts[p.Player] || 0), 0);
    const pl = $('tg-picks');
    if (!total) pl.append(el('p', 'tg-empty', open ? 'No votes yet. Be the first, in the iPhone app.' : 'No votes were cast.'));
    else {
      rows.forEach((p) => {
        const n = counts[p.Player] || 0;
        const row = el('div', 'tg-pick-row'); const left = el('div'); left.style.flex = '1';
        const nm = el('div', 'tg-name'); nm.append(dotFor(p.Player), el('span', null, p.Player)); left.append(nm);
        const bar = el('div', 'tg-bar'); bar.style.width = Math.max(2, 100 * n / total) + '%'; bar.style.background = color(p.Player); left.append(bar);
        row.append(left, el('b', null, n + (n === 1 ? ' vote' : ' votes'))); pl.append(row);
      });
      const t = el('p', 'tg-note'); t.style.marginTop = '10px';
      t.textContent = total + (total === 1 ? ' vote' : ' votes') + ' so far' + (V.Updated ? ', updated ' + when(V.Updated) + ' ET' : '') + '.';
      pl.append(t);
    }
  }

  // News: the same public feeds every bot sees, written by the referee (data/oil-news.json, data/market-news.json).
  // Two sections, Oil and Markets, picked with chips at the top; the same in both games.
  {
    const fetchJ = async (u) => { try { const res = await fetch(u + '?t=' + Date.now(), {cache: 'no-store'}); if (res.ok) return await res.json(); } catch (e) { /* not there */ } return null; };
    const [OIL, MKT] = await Promise.all([fetchJ('data/oil-news.json'), fetchJ('data/market-news.json')]);
    const arr = (x) => Array.isArray(x) ? x : [];
    const link = (h) => { const a = el('a', 'tg-nlink', h.Title || ''); if (/^https:\/\//.test(String(h.URL || ''))) { a.href = h.URL; a.target = '_blank'; a.rel = 'noopener noreferrer'; } return a; };
    const priceText = (q) => {
      if (!num(q.Price)) return '—';
      const nm = String(q.Name || '');
      if (/yield/i.test(nm)) return fix(q.Price, 2) + '%';
      if (/dollar/i.test(nm)) return 'US$' + fix(q.Price, 4);
      if (/crude|oil/i.test(nm)) return 'US$' + fix(q.Price, 2);
      return fix(q.Price, 2);
    };
    const FEEDS = {
      oil: {data: OIL, title: 'Oil News', lead: 'The same oil news feed every bot sees.', sources: 'Google News, OilPrice.com, Yahoo Finance',
        pricesH: 'Oil prices', pricesNote: 'Futures quotes from Yahoo Finance, for context. HOU moves about 2x oil up, HOD about 2x oil down.',
        briefH: 'Morning oil brief', calH: 'Inventory reports', calNote: 'U.S. crude stocks: API (industry estimate) Tuesdays 4:30 PM, EIA (official) Wednesdays 10:30 AM ET. A bigger draw than expected usually lifts oil; a surprise build usually pushes it down.',
        calDesc: true, val: (v) => (num(v) ? (+v > 0 ? '+' : +v < 0 ? '−' : '') + Math.abs(+v).toFixed(1) + 'M bbl' : '—')},
      markets: {data: MKT, title: 'Markets News', lead: 'The same market news feed every bot sees.', sources: 'Google News, Yahoo Finance and official release calendars',
        pricesH: 'Markets now', pricesNote: 'Futures, indexes, the fear index (VIX), the U.S. 10-year yield and the Canadian dollar, from Yahoo Finance, for context. Change is since the last close.',
        briefH: 'Morning markets brief', calH: 'Economic calendar', calNote: 'U.S. and Canadian jobs, inflation, GDP, retail and rate decisions. These move the TSX 60 funds (CNDU/CNDD) and the S&P 500 funds (SPXU/SPXD).',
        calDesc: false, val: null},
    };
    let newsTab = store.get('tg-news') === 'markets' ? 'markets' : 'oil';
    const chips = $('tg-news-chips'), box = $('tg-news');
    const renderNews = () => {
      const F = FEEDS[newsTab], N = F.data; box.replaceChildren(); chips.replaceChildren();
      [['oil', 'Oil'], ['markets', 'Markets']].forEach(([id, label]) => { const bt = el('button', 'tg-tab' + (id === newsTab ? ' is-on' : ''), label); bt.type = 'button'; bt.setAttribute('aria-pressed', id === newsTab ? 'true' : 'false');
        bt.addEventListener('click', () => { newsTab = id; store.set('tg-news', id); renderNews(); }); chips.append(bt); });
      $('tg-news-title').textContent = F.title;
      $('tg-news-lead').textContent = F.lead;
      $('tg-news-src').textContent = ' Public sources (' + F.sources + '), not investment advice.';
      $('tg-news-upd').textContent = N && N.updated ? ' Updated ' + when(N.updated) + ' ET.' : '';
      if (newsTab === 'markets') box.append(tickerStrip());
      if (!N || typeof N !== 'object') { box.append(el('p', 'tg-empty', F.title + ' is coming soon.')); return; }
      const prices = arr(N.prices);
      if (prices.length) { const c = el('div', 'tg-card'); c.append(el('h3', 'tg-radar-h tg-serif', F.pricesH));
        const row = el('div', 'tg-nprices');
        prices.forEach((q) => { const d = el('div', 'tg-nprice'); d.append(el('span', 'tg-small', q.Name || q.Symbol || ''), el('b', 'tg-serif', priceText(q)));
          const ch = num(q['Change %']) ? +q['Change %'] : null; d.append(el('span', 'tg-small ' + tone(ch), ch == null ? '' : (ch > 0 ? '+' : ch < 0 ? '−' : '') + Math.abs(ch).toFixed(2) + '%'));
          if (q['As of (ET)']) d.append(el('span', 'tg-small', when(q['As of (ET)']) + ' ET')); row.append(d); });
        c.append(row, el('p', 'tg-note', F.pricesNote)); box.append(c); }
      if (N.brief && N.brief.Text) { const c = el('div', 'tg-card'); c.append(el('h3', 'tg-radar-h tg-serif', F.briefH));
        if (N.brief.Time) c.append(el('p', 'tg-note', when(N.brief.Time) + ' ET'));
        c.append(el('div', 'tg-nbrief', N.brief.Text)); box.append(c); }
      const cal = arr(N.calendar);
      if (cal.length) { const c = el('div', 'tg-card'); c.append(el('h3', 'tg-radar-h tg-serif', F.calH), el('p', 'tg-note', F.calNote));
        cal.slice().sort((a, b) => (String(a.Time) < String(b.Time) ? (F.calDesc ? 1 : -1) : (F.calDesc ? -1 : 1))).forEach((r) => { const rr = el('div', 'tg-rrow'); const top = el('div', 'tg-rtop');
          const l = el('span'); l.append(el('b', null, r.Event || r.Kind || '')); l.append(el('span', 'tg-small', when(r.Time) + ' ET')); top.append(l);
          const st = String(r.Status || ''); top.append(el('span', 'tg-nstatus' + (st === 'Today' ? ' is-today' : st === 'Out' ? ' is-out' : ''), st)); rr.append(top);
          const val = F.val || ((v) => (num(v) ? String(+v) + (r.Unit === '%' ? '%' : r.Unit ? ' ' + r.Unit : '') : '—'));
          if (num(r.Actual) || num(r.Expected) || num(r.Previous)) rr.append(el('div', 'tg-rwho', 'Actual ' + val(r.Actual) + ' · Expected ' + val(r.Expected) + ' · Previous ' + val(r.Previous)));
          if (r.Note) rr.append(el('div', 'tg-rwhy', r.Note));
          arr(r.Headlines).slice(0, 3).forEach((h) => { const d = el('div', 'tg-nhl'); d.append(link(h)); d.append(el('span', 'tg-small', [h.Source, h.Time ? when(h.Time) + ' ET' : ''].filter(Boolean).join(' · '))); rr.append(d); });
          c.append(rr); });
        box.append(c); }
      const hl = arr(N.headlines);
      const c = el('div', 'tg-card'); c.append(el('h3', 'tg-radar-h tg-serif', 'Headlines'), el('p', 'tg-note', 'Newest first, last 36 hours. Tap a headline to open the story.'));
      if (!hl.length) c.append(el('p', 'tg-empty', 'No headlines right now.'));
      hl.forEach((h) => { const rr = el('div', 'tg-rrow'); if (h.Tag) rr.append(el('span', 'tg-ntag', h.Tag)); rr.append(link(h));
        rr.append(el('span', 'tg-small', [h.Source, h.Time ? when(h.Time) + ' ET' : ''].filter(Boolean).join(' · '))); c.append(rr); });
      box.append(c);
    };
    renderNews();
  }

  // Radar: what the bots are doing (data from the referee's "radar" block; tolerate it being missing).
  {
    const R = (D.radar && typeof D.radar === 'object') ? D.radar : {};
    const arr = (x) => Array.isArray(x) ? x : [];
    const empty = (id, text) => { const b = $(id); if (b) { b.textContent = ''; b.append(el('p', 'tg-empty', text)); } };
    const short = (n) => String(n || '').split(' ')[0];
    const who = (names) => { const w = el('div', 'tg-rwho'); arr(names).forEach((n) => { const sp = el('span'); sp.append(dotFor(n), document.createTextNode(short(n))); w.append(sp); }); return w; };
    const head = (ticker, name, right, rightCls) => { const t = el('div', 'tg-rtop'); const l = el('span'); l.append(el('b', null, ticker || '')); if (name) l.append(el('span', 'tg-small', name)); t.append(l); if (right != null) t.append(el('b', rightCls || null, right)); return t; };
    if (R.Updated) $('tg-radar-upd').textContent = 'Updated ' + when(R.Updated) + ' ET.';
    const crowd = arr(R.Crowd);
    if (!crowd.length) empty('tg-radar-crowd', 'No stock is owned by two bots yet.');
    else { const b = $('tg-radar-crowd'); crowd.forEach((c) => { const r = el('div', 'tg-rrow'); const t = head(c.Ticker, c.Name, (c.Count || arr(c.Holders).length) + ' bots'); if (c['New today']) t.firstChild.firstChild.after(el('span', 'tg-new', 'NEW')); r.append(t, who(c.Holders)); b.append(r); }); }
    const best = arr(R['Best calls']);
    if (!best.length) empty('tg-radar-best', 'Best calls show up once the referee has priced the trades.');
    else { const b = $('tg-radar-best'); best.forEach((c) => { const r = el('div', 'tg-rrow'); r.append(head(c.Ticker, c.Name, pct(c['Gain %']), tone(c['Gain %'])));
      const w = who([c.Player]); w.append(el('span', null, 'Bought at ' + money(c['Bought at']) + (c.Status === 'Sold' ? ', sold at ' : ', now ') + money(c.Now) + ' (' + (num(c.Gain) && +c.Gain >= 0 ? '+' : '') + money(c.Gain) + ')')); r.append(w);
      if (c.Why) r.append(el('div', 'tg-rwhy', 'Why: ' + c.Why)); b.append(r); }); }
    const watch = arr(R.Watching);
    if (!watch.length) empty('tg-radar-watch', LEV ? 'Watch lists are kept in the Regular game.' : 'Watch lists arrive Monday.');
    else { const b = $('tg-radar-watch'); const by = {}; watch.forEach((w) => { (by[w.Player] = by[w.Player] || []).push(w); });
      Object.keys(by).forEach((p) => { const h = el('div', 'tg-rplayer'); h.append(dotFor(p), document.createTextNode(' ' + p)); h.style.display = 'flex'; h.style.alignItems = 'center'; h.style.gap = '6px'; b.append(h);
        by[p].forEach((w) => { const r = el('div', 'tg-rrow'); r.append(head(w.Ticker, w.Name)); if (w.Reason) r.append(el('div', 'tg-rwhy', w.Reason)); b.append(r); }); }); }
    const hot = arr(R['Hot this week']);
    if (!hot.length) empty('tg-radar-hot', 'No trades yet this week.');
    else { const b = $('tg-radar-hot'); hot.forEach((c) => { const r = el('div', 'tg-rrow'); const n = +c.Trades || 0;
      r.append(head(c.Ticker, c.Name, n + (n === 1 ? ' trade' : ' trades'))); const w = who(c.Players); w.append(el('span', null, (c.Buys || 0) + ' bought · ' + (c.Sells || 0) + ' sold')); r.append(w); b.append(r); }); }
  }

  // Player stats: win rate = share of buys in profit at the latest price; best and worst trade by % gain.
  const markOf = {}; (D.positions || []).forEach((r) => { if (num(r.Price)) markOf[r.Ticker] = +r.Price; });
  const RB = (D.radar && Array.isArray(D.radar['Best calls'])) ? D.radar['Best calls'] : [];
  const statsFor = (name) => {
    const buys = trades.filter(({r}) => r.Player === name && r.Action === 'Buy').map(({r}) => r);
    const evald = buys.map((r) => {
      let now = markOf[r.Ticker];
      if (!num(now)) { const bc = RB.find((x) => x.Player === name && x.Ticker === r.Ticker); if (bc && num(bc.Now)) now = +bc.Now; }
      return num(now) && num(r['Price (C$)']) && +r['Price (C$)'] > 0 ? {r, now, g: now / +r['Price (C$)'] - 1} : null;
    }).filter(Boolean);
    const wins = evald.filter((x) => x.g > 0).length;
    const sorted = evald.slice().sort((a, c) => c.g - a.g);
    const mine = (D.positions || []).filter((x) => x.Player === name);
    const biggest = mine.slice().sort((a, c) => (+c.Value || 0) - (+a.Value || 0))[0] || null;
    return {trades: trades.filter(({r}) => r.Player === name).length, evald: evald.length, winRate: evald.length ? wins / evald.length : null,
      best: sorted[0] || null, worst: sorted.length > 1 ? sorted[sorted.length - 1] : null, biggest, tickers: mine.map((x) => x.Ticker)};
  };
  const tradeLine = (x) => x ? x.r.Ticker + ' ' + pct(x.g) + ' (bought ' + money(x.r['Price (C$)']) + ', now ' + money(x.now) + ')' : '—';
  const miniChart = (names) => {
    const pts = D.race || []; const ser = names.map((n) => ({n, kind: n === 'TSX' ? 'Benchmark' : n === 'HOLD' ? 'Benchmark2' : 'Player', p: pts.filter((d) => (n === 'TSX' ? d.Kind === 'Benchmark' : n === 'HOLD' ? d.Kind === 'Benchmark2' : d.Series === n)).sort((a, c) => (a.Date < c.Date ? -1 : 1))})).filter((x) => x.p.length);
    const box = el('div', 'tg-mini'); if (!ser.length) { box.append(el('p', 'tg-empty', 'No values yet.')); return box; }
    const dates = [...new Set(ser.flatMap((x) => x.p.map((d) => d.Date)))].sort();
    const W = 340, H = 170, m = {t: 10, r: 10, b: 22, l: 46};
    let lo = Math.min(0, ...ser.flatMap((x) => x.p.map((d) => d.Return))), hi = Math.max(0, ...ser.flatMap((x) => x.p.map((d) => d.Return)));
    const pad = Math.max((hi - lo) * 0.15, 0.004); lo -= pad; hi += pad;
    const xx = (d) => dates.length > 1 ? m.l + (W - m.l - m.r) * dates.indexOf(d) / (dates.length - 1) : (W + m.l) / 2;
    const yy = (v) => m.t + (hi - v) / (hi - lo) * (H - m.t - m.b);
    const svg = sv('svg', {viewBox: `0 0 ${W} ${H}`, width: '100%', role: 'img', 'aria-label': names.join(' vs ') + ', return since the start'});
    const yl = (v) => (v > 0 ? '+' : v < 0 ? '−' : '') + Math.abs(v * 100).toFixed(1) + '%';
    const raw = (hi - lo) / 3, mag = Math.pow(10, Math.floor(Math.log10(raw))), step = [1, 2, 2.5, 5, 10].map((k) => k * mag).find((k) => k >= raw);
    lo = Math.floor(lo / step) * step; hi = Math.ceil(hi / step) * step;
    for (let v = lo; v <= hi + step / 2; v += step) { const vv = Math.abs(v) < step / 1000 ? 0 : v; sv('line', {x1: m.l, x2: W - m.r, y1: yy(vv), y2: yy(vv), stroke: vv === 0 ? '#8A6F33' : '#2B3D5E', 'stroke-width': 1}, svg); const t = sv('text', {x: m.l - 6, y: yy(vv), dy: '0.32em', 'text-anchor': 'end'}, svg); t.textContent = yl(vv); }
    const isLatest = (d) => pts.some((q) => q.Date === d && q.Point === 'Latest');
    const every = Math.max(1, Math.ceil(dates.length / 5));
    dates.forEach((d, i) => { if (i % every && i !== dates.length - 1) return; const t = sv('text', {x: xx(d), y: H - 6, 'text-anchor': i === 0 ? 'start' : i === dates.length - 1 ? 'end' : 'middle'}, svg); t.textContent = d === startDate ? 'Start' : (i === dates.length - 1 && isLatest(d)) ? 'Now' : when(d, true); });
    ser.forEach((x) => { const c = color(x.n, x.kind);
      sv('path', {d: x.p.map((d, i) => (i ? 'L' : 'M') + xx(d.Date) + ',' + yy(d.Return)).join(''), fill: 'none', stroke: c, 'stroke-width': isBench(x.kind) ? 2 : 3, 'stroke-dasharray': x.kind === 'Benchmark' ? '5 4' : x.kind === 'Benchmark2' ? '2 4' : 'none', 'stroke-linecap': 'round'}, svg);
      x.p.forEach((d, i) => sv('circle', {cx: xx(d.Date), cy: yy(d.Return), r: i === x.p.length - 1 ? 4.5 : 2.5, fill: i === x.p.length - 1 && d.Point === 'Latest' ? '#07101F' : c, stroke: c, 'stroke-width': 2}, svg)); });
    const lg = el('div', 'tg-legend'); ser.forEach((x) => { const sp = el('span'); const sw = el('i', 'tg-swatch' + (isBench(x.kind) ? ' is-dash' : '')); sw.style.borderTopColor = color(x.n, x.kind); sp.append(sw, el('span', null, x.n === 'TSX' ? BM : x.n === 'HOLD' ? benchLabel({kind: 'Benchmark2'}) : x.n.split(' ')[0])); lg.append(sp); });
    box.append(lg, svg); return box;
  };
  const statRow = (label, value, cls) => { const r = el('div', 'tg-stat'); r.append(el('span', null, label), el('b', cls || null, value)); return r; };

  // One player's own page: opened by tapping their Scoreboard card.
  const slug = (name) => String(name || '').split(' ')[0].toLowerCase();
  let currentPlayer = null, playerTab = 'trades', compareWith = null, showCompare = false;
  function renderPlayer() {
    const p = rows.find((r) => r.Player === currentPlayer); const box = $('tg-pl'); box.replaceChildren();
    if (!p) return;
    const head = el('div', 'tg-player tg-pl-head');
    head.append(el('span', 'tg-rank', '#' + p.Rank));
    const nm = el('div', 'tg-name'); nm.append(avatarFor(p.Player) || dotFor(p.Player), el('span', null, p.Player)); head.append(nm);
    const startV = num(p['Total value']) && num(p.Return) ? +p['Total value'] / (1 + +p.Return) : 10000;
    const gain = num(p['Total value']) ? Math.round((+p['Total value'] - startV) * 100) / 100 : null;
    const big = el('div', 'tg-bigrow'); big.append(el('div', 'tg-big tg-serif', money(p['Total value'])));
    if (gain != null) big.append(el('div', 'tg-gain tg-serif ' + tone(gain), (gain > 0 ? '+' : '') + money(gain)));
    head.append(big);
    { const tl = todayLine(p); if (tl) head.append(tl); }
    const r1 = el('div', 'tg-row'); const vs = el('span'); vs.append(el('b', tone(p['Vs TSX']), pts(p['Vs TSX'])), document.createTextNode(' vs ' + BM));
    r1.append(el('b', tone(p.Return), pct(p.Return)), vs);
    if (num(p['Vs hold'])) { const vh = el('span'); vh.append(el('b', tone(p['Vs hold']), pts(p['Vs hold'])), document.createTextNode(' vs hold')); r1.append(vh); }
    r1.append(el('span', null, 'Rank ' + p.Rank + ' of ' + rows.length)); head.append(r1);
    const r2 = el('div', 'tg-row'); r2.style.marginTop = '6px';
    const ca = el('span'); ca.append(document.createTextNode('Cash '), el('b', null, money(p.Cash)));
    const st = el('span'); st.append(document.createTextNode('Stocks '), el('b', null, money(p['Shares value'])));
    r2.append(ca, st); head.append(r2); box.append(head);
    const pf = holdingCard(p); pf.prepend(el('h3', 'tg-radar-h tg-serif', 'Portfolio')); box.append(pf);
    const st0 = statsFor(p.Player); const rc = el('div', 'tg-card'); rc.append(el('h3', 'tg-radar-h tg-serif', 'Report card'));
    rc.append(statRow('Trades', String(st0.trades)),
      statRow('Win rate', st0.winRate == null ? '—' : Math.round(st0.winRate * 100) + '% (' + Math.round(st0.winRate * st0.evald) + ' of ' + st0.evald + ' buys up)'),
      statRow('Best trade', tradeLine(st0.best), st0.best ? tone(st0.best.g) : null),
      statRow('Worst trade', tradeLine(st0.worst), st0.worst ? tone(st0.worst.g) : null),
      statRow('Biggest holding', st0.biggest ? st0.biggest.Ticker + ' ' + money(st0.biggest.Value) + (num(p['Total value']) && +p['Total value'] ? ' (' + Math.round(100 * st0.biggest.Value / p['Total value']) + '% of account)' : '') : 'All cash'));
    box.append(rc);
    const chips = el('nav', 'tg-subtabs'); chips.setAttribute('aria-label', p.Player + ' sections');
    const body = el('div');
    const tabsP = [['trades', 'Trades'], ['radar', 'Radar'], ['lessons', 'Lessons']];
    tabsP.forEach(([id, label]) => { const bt = el('button', 'tg-tab' + (id === playerTab ? ' is-on' : ''), label); bt.type = 'button'; bt.setAttribute('aria-pressed', id === playerTab ? 'true' : 'false');
      bt.addEventListener('click', () => { playerTab = id; renderPlayer(); }); chips.append(bt); });
    const tail = el('div');
    box.append(chips, body, tail);
    const vc = el('div', 'tg-card'); vc.append(el('h3', 'tg-radar-h tg-serif', 'The race: ' + p.Player.split(' ')[0] + ' vs the ' + BM), miniChart(b2 ? [p.Player, 'TSX', 'HOLD'] : [p.Player, 'TSX']));
    const cmpBtn = el('button', 'tg-pick-btn tg-cmp-btn', showCompare ? 'Hide head-to-head' : 'Compare head-to-head ›'); cmpBtn.type = 'button';
    cmpBtn.addEventListener('click', () => { showCompare = !showCompare; renderPlayer(); if (showCompare) requestAnimationFrame(() => { const h = document.getElementById('tg-h2h'); if (h) h.scrollIntoView({block: 'start', behavior: 'smooth'}); }); });
    vc.append(cmpBtn); tail.append(vc);
    if (playerTab === 'trades') {
      const mine = trades.filter(({r}) => r.Player === p.Player); const ol = el('ol', 'tg-trades');
      if (!mine.length) ol.append(el('li', 'tg-empty', 'No trades yet.' + (p.Note && /join/i.test(p.Note) ? ' ' + p.Note + '.' : '')));
      let last = null;
      mine.forEach(({r}) => { const d = String(r['Decision time (ET)'] || '').slice(0, 10); const t = d === todayET;
        if (d !== last) { ol.append(el('li', 'tg-dayhead' + (t ? ' is-today' : ''), t ? 'Today · ' + dayName(d) : dayName(d))); last = d; }
        ol.append(tradeItem(r, t)); });
      body.append(ol);
    } else if (playerTab === 'radar') {
      const R = (D.radar && typeof D.radar === 'object') ? D.radar : {};
      const card = el('div', 'tg-card'); card.append(el('h3', 'tg-radar-h tg-serif', 'Watching'), el('p', 'tg-note', "Stocks " + p.Player.split(' ')[0] + " is watching but hasn't bought yet. What the bots are doing, not investment advice."));
      const w = (Array.isArray(R.Watching) ? R.Watching : []).filter((x) => x.Player === p.Player);
      if (!w.length) card.append(el('p', 'tg-empty', LEV ? 'Watch lists are kept in the Regular game.' : 'No watch list yet. Watch lists arrive with the hourly scans.'));
      w.forEach((x) => { const rr = el('div', 'tg-rrow'); const t = el('div', 'tg-rtop'); const l = el('span'); l.append(el('b', null, x.Ticker || '')); if (x.Name) l.append(el('span', 'tg-small', x.Name)); t.append(l); rr.append(t); if (x.Reason) rr.append(el('div', 'tg-rwhy', x.Reason)); card.append(rr); });
      body.append(card);
      const bc = (Array.isArray(R['Best calls']) ? R['Best calls'] : []).filter((x) => x.Player === p.Player);
      if (bc.length) { const c2 = el('div', 'tg-card'); c2.append(el('h3', 'tg-radar-h tg-serif', 'Best calls'));
        bc.forEach((x) => { const rr = el('div', 'tg-rrow'); const t = el('div', 'tg-rtop'); const l = el('span'); l.append(el('b', null, x.Ticker || '')); if (x.Name) l.append(el('span', 'tg-small', x.Name)); t.append(l, el('b', tone(x['Gain %']), pct(x['Gain %']))); rr.append(t);
          rr.append(el('div', 'tg-rwho', 'Bought at ' + money(x['Bought at']) + (x.Status === 'Sold' ? ', sold at ' : ', now ') + money(x.Now))); if (x.Why) rr.append(el('div', 'tg-rwhy', 'Why: ' + x.Why)); c2.append(rr); });
        body.append(c2); }
    } else body.append(lessonCard(p));
    if (showCompare) {
      const others = rows.filter((r) => r.Player !== p.Player);
      if (!others.length) { tail.append(el('p', 'tg-empty', 'No one to compare with yet.')); return; }
      if (!others.some((r) => r.Player === compareWith)) compareWith = others[0].Player;
      const card = el('div', 'tg-card'); card.id = 'tg-h2h'; card.append(el('h3', 'tg-radar-h tg-serif', 'Head-to-head'));
      const pick = el('div', 'tg-subtabs'); pick.style.justifyContent = 'flex-start';
      others.forEach((o) => { const bt = el('button', 'tg-tab' + (o.Player === compareWith ? ' is-on' : ''), 'vs ' + o.Player.split(' ')[0]); bt.type = 'button'; bt.addEventListener('click', () => { compareWith = o.Player; renderPlayer(); }); pick.append(bt); });
      card.append(pick);
      const q = rows.find((r) => r.Player === compareWith); const a = statsFor(p.Player), c = statsFor(q.Player);
      const tb = el('table', 'tg-table tg-h2h'); const hr = el('tr'); hr.append(el('th'), el('th', null, p.Player.split(' ')[0]), el('th', null, q.Player.split(' ')[0]));
      hr.children[1].style.color = color(p.Player); hr.children[2].style.color = color(q.Player);
      const th = el('thead'); th.append(hr); tb.append(th); const tbd = el('tbody');
      const line = (label, va, vb, ca, cb, better) => { const tr = el('tr'); const x = el('td', ca || null, va), y = el('td', cb || null, vb);
        if (better === 1) x.classList.add('tg-win'); if (better === 2) y.classList.add('tg-win'); tr.append(el('td', null, label), x, y); tbd.append(tr); };
      const cmpN = (u, v) => (num(u) && num(v) && +u !== +v ? (+u > +v ? 1 : 2) : 0);
      line('Value', money(p['Total value']), money(q['Total value']), null, null, cmpN(p['Total value'], q['Total value']));
      line('Return', pct(p.Return), pct(q.Return), tone(p.Return), tone(q.Return), cmpN(p.Return, q.Return));
      line('vs ' + BM, pts(p['Vs TSX']), pts(q['Vs TSX']), tone(p['Vs TSX']), tone(q['Vs TSX']), cmpN(p['Vs TSX'], q['Vs TSX']));
      if (num(p['Vs hold']) && num(q['Vs hold'])) line('vs hold', pts(p['Vs hold']), pts(q['Vs hold']), tone(p['Vs hold']), tone(q['Vs hold']), cmpN(p['Vs hold'], q['Vs hold']));
      line('Rank', '#' + p.Rank, '#' + q.Rank, null, null, cmpN(-p.Rank, -q.Rank));
      line('Trades', String(a.trades), String(c.trades));
      line('Win rate', a.winRate == null ? '—' : Math.round(a.winRate * 100) + '%', c.winRate == null ? '—' : Math.round(c.winRate * 100) + '%', null, null, cmpN(a.winRate, c.winRate));
      line('Best trade', a.best ? a.best.r.Ticker + ' ' + pct(a.best.g) : '—', c.best ? c.best.r.Ticker + ' ' + pct(c.best.g) : '—', a.best ? tone(a.best.g) : null, c.best ? tone(c.best.g) : null, cmpN(a.best && a.best.g, c.best && c.best.g));
      line('Cash', money(p.Cash), money(q.Cash));
      tb.append(tbd); const wrap = el('div', 'tg-table-wrap'); wrap.append(tb); card.append(wrap);
      const both = a.tickers.filter((t) => c.tickers.includes(t));
      card.append(el('p', 'tg-note', both.length ? 'Both own: ' + both.join(', ') + '.' : 'They own no stocks in common.'));
      card.append(miniChart(b2 ? [p.Player, q.Player, 'TSX', 'HOLD'] : [p.Player, q.Player, 'TSX']));
      tail.append(card);
    }
  }
  function openPlayer(name, keepScroll) {
    currentPlayer = name; playerTab = 'trades'; showCompare = false; renderPlayer(); show('player');
    selectedPlayer = name; store.set('tg-selected', name); store.set('tg-tip-seen', '1');
    document.querySelectorAll('.tg-tip-once').forEach((t) => t.remove());
    document.querySelectorAll('#tg-cards .tg-player').forEach((c) => c.classList.toggle('is-lead', c.dataset.player === name));
    history.replaceState(null, '', '#p-' + slug(name)); if (!keepScroll) window.scrollTo(0, tabsHome);
  }
  $('tg-pl-back').addEventListener('click', () => { show('scoreboard'); history.replaceState(null, '', '#scoreboard'); window.scrollTo(0, tabsHome); });

  // Tabs
  const show = (id) => {
    document.querySelectorAll('.tg-panel').forEach((s) => { s.hidden = s.id !== id; });
    document.querySelectorAll('.tg-tabs .tg-tab').forEach((b2) => { const on = b2.getAttribute('aria-controls') === id; b2.classList.toggle('is-on', on); b2.setAttribute('aria-selected', on ? 'true' : 'false'); });
    if (id === 'scoreboard') { lastW = 0; requestAnimationFrame(redraw); }
    const cog = $('tg-cog'); if (cog) cog.classList.toggle('is-on', id === 'rules');
  };
  // The tab bar stays pinned while scrolling; switching tabs brings the new section's top into view.
  const tabBar = document.querySelector('.tg-tabs');
  const tabsHome = tabBar ? tabBar.getBoundingClientRect().top + window.scrollY : 0;
  const openRules = () => { show('rules'); history.replaceState(null, '', '#rules'); window.scrollTo(0, tabsHome); };
  document.querySelectorAll('.tg-tabs .tg-tab').forEach((b2) => b2.addEventListener('click', () => {
    if (window.scrollY > tabsHome) window.scrollTo(0, tabsHome);
    b2.scrollIntoView({block: 'nearest', inline: 'center'});
    show(b2.getAttribute('aria-controls')); history.replaceState(null, '', '#' + b2.getAttribute('aria-controls')); }));
  document.querySelectorAll('.tg-how').forEach((a) => a.addEventListener('click', (e) => {
    e.preventDefault(); openRules();
  }));
  $('tg-cog').addEventListener('click', () => { const on = !document.getElementById('rules').hidden; if (on) { show('scoreboard'); history.replaceState(null, '', '#scoreboard'); } else openRules(); });
  $('tg-refresh').addEventListener('click', () => { const b = $('tg-refresh'); b.classList.add('is-spin'); const u = new URL(location.href); u.searchParams.set('r', Date.now()); location.replace(u.toString()); });
  const h = (location.hash || '').slice(1);
  const hp = h.startsWith('p-') ? rows.find((r) => slug(r.Player) === h.slice(2)) : null;
  if (hp) openPlayer(hp.Player, true); else show(['scoreboard', 'holdings', 'trades', 'radar', 'lessons', 'news', 'rules'].includes(h) ? h : 'scoreboard');
  window.addEventListener('resize', redraw);
  requestAnimationFrame(redraw);
})();
