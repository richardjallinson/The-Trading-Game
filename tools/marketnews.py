#!/usr/bin/env python3
"""Markets News feed: data/market-news.json, shared equally with every player (bots, Jerry, Claude, Richard) and shown
in the app/website News page beside Oil. Built from public sources only. Same shape as data/oil-news.json.

Usage: python3 tools/marketnews.py [OUT.json]    (default data/market-news.json; the previous file is read from the same
                                                path or from data/market-news.json, so headlines and results carry over)

What it holds (spec: /mnt/project-files/automation/MARKET-NEWS-SPEC.md):
- prices: U.S. stock futures (S&P 500, Nasdaq 100, Dow), S&P/TSX Composite, VIX, U.S. 10-year yield, the Canadian
  dollar, Nikkei and Euro Stoxx 50 (Yahoo Finance), change vs the previous close.
- brief: the 9 AM markets brief, written on the first run between 8:30 and 9:45 AM ET (futures, overnight markets,
  VIX, today's releases, top headlines). No AI: the same facts for everyone.
- calendar: the big U.S. and Canadian releases (CPI, jobs, Fed and Bank of Canada decisions, Canadian GDP and retail)
  from official schedules (BLS, Statistics Canada, Federal Reserve, Bank of Canada). Before release: a heads-up note.
  After: the first headlines about it and, when a headline states them, the actual and expected numbers.
- headlines: market headlines from the last 36 hours, newest first (Google News, Yahoo Finance).
"""
import json
import os
import re
import sys
import urllib.parse
import xml.etree.ElementTree as ElementTree
from datetime import datetime, timedelta
from email.utils import parsedate_to_datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from oilnews import ET, REPO, get, iso, clean_title, merge_headlines, fut  # noqa: E402

FEEDS = [
    ("Google News", "https://news.google.com/rss/search?q=" + urllib.parse.quote(
        '"stock market" OR "Wall Street" OR "S&P 500" OR Nasdaq OR TSX OR "Bay Street" OR "stock futures" when:1d')
     + "&hl=en-CA&gl=CA&ceid=CA:en"),
    ("Google News", "https://news.google.com/rss/search?q=" + urllib.parse.quote(
        '"Federal Reserve" OR "Bank of Canada" OR inflation OR CPI OR "jobs report" OR payrolls OR unemployment '
        'OR "Statistics Canada" OR GDP when:1d') + "&hl=en-CA&gl=CA&ceid=CA:en"),
    ("Yahoo Finance", "https://feeds.finance.yahoo.com/rss/2.0/headline?s=%5EGSPC,%5EGSPTSE,ES=F&region=US&lang=en-US"),
]
MARKET_WORDS = re.compile(r"\b(stocks?|shares|equit\w+|markets?|wall street|s&p|nasdaq|dow|tsx|bay street|futures|"
                          r"fed|federal reserve|powell|bank of canada|macklem|rates?|inflation|cpi|jobs?|payrolls?|"
                          r"unemployment|gdp|recession|economy|treasur\w+|yields?|tariffs?|vix|selloff|sell-off|rally)\b", re.I)
TAGS = [("Central banks", re.compile(r"federal reserve|\bfed\b|fomc|powell|bank of canada|\bboc\b|macklem|rate (cut|hike|decision)", re.I)),
        ("Economy", re.compile(r"inflation|\bcpi\b|jobs|payroll|unemployment|jobless|\bgdp\b|retail sales|recession|"
                               r"statistics canada|labour force|economy", re.I)),
        ("TSX", re.compile(r"\btsx\b|bay street|canad", re.I))]
PRICES = [("ES=F", "S&P 500 futures"), ("NQ=F", "Nasdaq 100 futures"), ("YM=F", "Dow futures"),
          ("^GSPTSE", "S&P/TSX Composite"), ("^VIX", "VIX (fear index)"), ("^TNX", "U.S. 10-year yield"),
          ("CADUSD=X", "Canadian dollar (US$)"), ("^N225", "Nikkei 225"), ("^STOXX50E", "Euro Stoxx 50")]
MAX_HEADLINES = 30
# Stock-pick clickbait isn't market news: skip it.
JUNK = re.compile(r"\?$|\bI'd\b|\bI'm\b|\bto buy\b|buy (now|before|and hold)|too good|millionaire|should you|"
                  r"\bforever\b|no-brainer|top \d+ (stocks|picks)|(stock|stocks) to (watch|own)", re.I)

# Official dates (checked Dec 16, 2026): BLS 2027 schedule, StatCan 2026/2027 release calendars, Federal Reserve
# FOMC calendar, Bank of Canada 2027 schedule. Add the next months' dates before Round 3.
UP_GOOD = "Hotter than expected usually hurts stocks (good for CNDD/SPXD); cooler usually helps (good for CNDU/SPXU)."
JOBS = "A much stronger or weaker number than expected can swing stocks and rate-cut bets either way."
RATE = "A surprise cut usually lifts stocks (CNDU/SPXU); a surprise hold or hike, or a tough tone, usually hurts (CNDD/SPXD)."
GROWTH = "Stronger than expected is usually good for Canadian stocks (CNDU); weaker is good for CNDD."
EVENTS = [
    ("2026-12-18T08:30", "CA-RETAIL", "Canada retail sales (Oct)", "%", GROWTH),
    ("2026-12-23T08:30", "CA-GDP", "Canada GDP by industry (Oct)", "%", GROWTH),
    ("2027-01-08T08:30", "US-JOBS", "U.S. jobs report (Dec payrolls)", "K jobs", JOBS),
    ("2027-01-08T08:30", "CA-JOBS", "Canada Labour Force Survey (Dec)", "K jobs", JOBS),
    ("2027-01-13T08:30", "US-CPI", "U.S. CPI inflation (Dec)", "%", UP_GOOD),
    ("2027-01-18T08:30", "CA-CPI", "Canada CPI inflation (Dec)", "%", UP_GOOD),
    ("2027-01-27T09:45", "BOC", "Bank of Canada rate decision", "%", RATE),
    ("2027-01-27T14:00", "FED", "U.S. Federal Reserve (FOMC) rate decision", "%", RATE),
]
MATCH = {
    "CA-RETAIL": r"retail (sales|trade)",
    "CA-GDP": r"\bgdp\b|econom\w+ (grew|shrank|contract|expand)",
    "US-JOBS": r"payroll|jobs report|nonfarm|employers (added|cut)|jobs in",
    "CA-JOBS": r"labour force|canad\w* (added|lost|shed)|jobs",
    "US-CPI": r"\bcpi\b|inflation|consumer prices",
    "CA-CPI": r"\bcpi\b|inflation|consumer prices",
    "BOC": r"bank of canada|\bboc\b|macklem",
    "FED": r"\bfed\b|federal reserve|fomc|powell",
}
COUNTRY = {"CA": re.compile(r"canad|statistics canada|statcan|bank of canada", re.I),
           "US": re.compile(r"\bu\.?s\.?\b|american|\bfed\b|federal reserve|nonfarm|payroll|wall street|bls", re.I)}


def fetch_headlines():
    out = []
    for feed, url in FEEDS:
        try:
            root = ElementTree.fromstring(get(url))
        except Exception as e:
            print(f"  {feed}: {e}")
            continue
        for it in root.iter("item"):
            src = (it.findtext("source") or feed).strip()
            title = clean_title(it.findtext("title"), src)
            link = (it.findtext("link") or "").strip()
            try:
                when = parsedate_to_datetime(it.findtext("pubDate")).astimezone(ET)
            except Exception:
                continue
            if not title or not MARKET_WORDS.search(title) or JUNK.search(title):
                continue
            tag = next((name for name, rx in TAGS if rx.search(title)), "Markets")
            out.append({"Time": iso(when), "Title": title, "Source": src, "URL": link, "Tag": tag})
    return out


PCT = r"(-?\d+(?:\.\d+)?)\s*(?:%|per ?cent|percent)"
JOBN = r"(\d[\d,]*(?:\.\d+)?)\s*(k|thousand|,000)?\s*(?:new\s+)?jobs"
EXP = r"(?:expected|forecast|estimates?|economists?|analysts?|consensus|poll)"


def parse_value(title, unit):
    """Best effort (actual, expected) from a headline: % numbers or jobs in thousands. None when unclear."""
    t = title.lower().replace("’", "'")
    if unit == "K jobs":
        nums = []
        for m in re.finditer(JOBN, t):
            n = float(m.group(1).replace(",", ""))
            if m.group(2) is None and n >= 1000:
                n /= 1000
            lost = re.search(r"(lost|shed|cut|fell|drop)\w*\s*$", t[:m.start()])
            nums.append((m.start(), -n if lost else n))
        if not nums:
            return None, None
        e = re.search(EXP, t)
        if e and len(nums) > 1:
            later = [n for pos, n in nums if pos > e.start()] or [nums[-1][1]]
            return nums[0][1], later[0]
        return nums[0][1], None
    nums = [(m.start(), float(m.group(1))) for m in re.finditer(PCT, t)]
    if not nums:
        return None, None
    e = re.search(EXP, t)
    actual = next((n for pos, n in nums if not e or pos < e.start()), None)
    expected = next((n for pos, n in nums if e and pos > e.start()), None)
    if expected is None and len(nums) > 1:      # "... 2.9%, above 2.8% forecast" / "2.1% vs 2.3% expected"
        m = re.search(PCT + r"\s*(?:was\s+|were\s+)?" + EXP, t)
        if m and m.start() > nums[0][0]:
            expected, actual = float(m.group(1)), nums[0][1]
    if actual is None and len(nums) > 1:
        actual = nums[0][1]
    return actual, expected


def build_calendar(now, headlines, old_cal):
    old = {(c.get("Kind"), c.get("Time")): c for c in old_cal or []}
    cal = []
    for t, kind, name, unit, why in EVENTS:
        when = datetime.fromisoformat(t).replace(tzinfo=ET)
        if when < now - timedelta(days=8) or when > now + timedelta(days=45):
            continue
        prev = old.get((kind, iso(when)), {})
        c = {"Time": iso(when), "Event": name, "Kind": kind, "Unit": unit, "Actual": prev.get("Actual"),
             "Expected": prev.get("Expected"), "Previous": prev.get("Previous"), "Headlines": prev.get("Headlines", [])}
        if now < when:
            hrs = (when - now).total_seconds() / 3600
            c["Status"] = "Today" if when.date() == now.date() else "Upcoming"
            c["Note"] = f"{'Heads-up: ' if hrs <= 24 else ''}{name}, {when:%a %b %-d at %-I:%M %p} ET. {why}"
        else:
            c["Status"] = "Out"
            rx = re.compile(MATCH[kind], re.I)
            country = COUNTRY[kind[:2]] if kind[:2] in COUNTRY else COUNTRY["CA" if kind == "BOC" else "US"]
            hits = [h for h in headlines if rx.search(h["Title"]) and iso(when - timedelta(minutes=2)) <= h["Time"] <= iso(when + timedelta(hours=8))
                    and (kind in ("BOC", "FED") or country.search(h["Title"]))]
            hits.sort(key=lambda h: h["Time"])
            if hits:
                c["Headlines"] = [{"Time": h["Time"], "Title": h["Title"], "Source": h["Source"], "URL": h["URL"]}
                                  for h in hits[:3]]
            for h in c["Headlines"]:
                a, e = parse_value(h["Title"], unit)
                c["Actual"] = c["Actual"] if c["Actual"] is not None else a
                c["Expected"] = c["Expected"] if c["Expected"] is not None else e
            if c["Actual"] is not None:
                c["Note"] = f"Actual {c['Actual']:g}{'%' if unit == '%' else 'K jobs'}"
                if c["Expected"] is not None:
                    c["Note"] += f" vs {c['Expected']:g}{'%' if unit == '%' else 'K'} expected"
            elif c["Headlines"]:
                c["Note"] = "Out: see the headlines."
            else:
                c["Note"] = "Out: waiting for the first headlines."
        cal.append(c)
    return cal


def build_brief(now, prices, headlines, cal):
    since = iso((now - timedelta(days=1)).replace(hour=16, minute=0))
    top = [h for h in headlines if h["Time"] >= since][:5]
    lines = []
    for p in prices:
        if p.get("Change %") is not None:
            val = f"{p['Price']:.4f}" if p["Symbol"] == "CADUSD=X" else f"{p['Price']:,.2f}"
            lines.append(f"{p['Name']} {val} ({p['Change %']:+.2f}%).")
    today = [c for c in cal if c["Time"][:10] == now.date().isoformat()]
    for c in today:
        lines.append(f"Today: {c['Event']} at {datetime.fromisoformat(c['Time']).strftime('%-I:%M %p')} ET.")
    if not today:
        nxt = next((c for c in cal if c["Status"] != "Out"), None)
        if nxt:
            lines.append(f"Next: {nxt['Event']}, {datetime.fromisoformat(nxt['Time']).strftime('%a %b %-d %-I:%M %p')} ET.")
    lines += [f"- {h['Title']} ({h['Source']})" for h in top] or ["- No big market headlines overnight."]
    return {"Time": iso(now), "Date": now.date().isoformat(), "Text": "\n".join(lines)}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "data", "market-news.json")
    now = datetime.now(ET)
    old = {}
    for p in (out, os.path.join(REPO, "data", "market-news.json")):
        try:
            old = json.load(open(p, encoding="utf-8")); break
        except (OSError, ValueError):
            continue
    fresh = fetch_headlines()
    old_h = [h for h in old.get("headlines", []) if not JUNK.search(h["Title"])]
    headlines = merge_headlines(fresh, old_h, now)[:MAX_HEADLINES]
    prices = [p for p in (fut(s, n, 4 if s == "CADUSD=X" else 2) for s, n in PRICES) if p]
    if len(prices) < 3:
        prices = old.get("prices", prices)
    cal = build_calendar(now, headlines, old.get("calendar"))
    brief = old.get("brief")
    if (8, 30) <= (now.hour, now.minute) < (9, 45) and now.weekday() < 5 and (not brief or brief.get("Date") != now.date().isoformat()):
        brief = build_brief(now, prices, headlines, cal)
    data = {"updated": iso(now), "prices": prices, "brief": brief, "calendar": cal, "headlines": headlines,
            "sources": ["Google News", "Yahoo Finance", "BLS", "Statistics Canada", "Federal Reserve", "Bank of Canada"],
            "about": "Shared markets news for every player: same feed for all bots, Jerry, Claude and the app."}
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False); f.write("\n")
    print(f"Market news: {len(fresh)} fetched, {len(headlines)} kept, {len(cal)} calendar rows, brief {bool(brief)}.")
    return 0


def packet(path=None, n=5):
    """Short text block for every player's prompt. Prices are left out (the live cues already have futures/VIX/TSX),
    so it adds only the calendar and a few headlines (Gemini's credit is tight)."""
    try:
        d = json.load(open(path or os.path.join(REPO, "data", "market-news.json"), encoding="utf-8"))
    except (OSError, ValueError):
        return ""
    now = datetime.now(ET)
    lines = ["MARKETS NEWS (shared feed, same for every player; data/market-news.json):"]
    for c in d.get("calendar") or []:
        recent = c.get("Status") == "Out" and c["Time"] >= iso(now - timedelta(days=2))
        soon = c.get("Status") != "Out" and c["Time"] <= iso(now + timedelta(days=3))
        if recent or soon:
            lines.append(f"  {datetime.fromisoformat(c['Time']).strftime('%a %b %-d %-I:%M %p')} {c['Event']}: "
                         f"{c.get('Note', '')[:150]}")
    for h in (d.get("headlines") or [])[:n]:
        lines.append(f"  {datetime.fromisoformat(h['Time']).strftime('%b %-d %-I:%M %p')} {h['Title'][:120]} ({h['Source']})")
    return "\n".join(lines)


if __name__ == "__main__":
    sys.exit(main())
