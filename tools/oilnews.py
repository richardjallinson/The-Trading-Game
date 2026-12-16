#!/usr/bin/env python3
"""Oil News feed: data/oil-news.json, shared equally with every player (bots, Jerry, Claude, Richard) and shown in the
app/website News tab. Built from public sources only. It's separate from any private tools.

Usage: python3 tools/oilnews.py [OUT.json]       (default data/oil-news.json; the previous file is read from the same path
                                                 or from data/oil-news.json, so headlines and past results carry over)

What it holds (spec: /mnt/project-files/automation/OIL-NEWS-SPEC.md):
- prices: WTI (CL=F) and Brent (BZ=F) futures, change vs the previous settle (Yahoo Finance).
- brief: the 9:00 AM oil brief, written on the first run between 8:30 and 9:45 AM ET (overnight move, top headlines,
  today's calendar). No AI is used: it's the same facts for everyone.
- calendar: the weekly U.S. inventory reports. API (American Petroleum Institute) estimate Tuesday 4:30 PM ET, EIA
  (government) Weekly Petroleum Status Report Wednesday 10:30 AM ET (a day later after a Monday U.S. holiday). Before
  release each has a heads-up note; after, the first headlines about it and, when a headline states them, the actual and
  expected crude stock change in millions of barrels.
- headlines: oil headlines from the last 36 hours, newest first (Google News, OilPrice.com, Yahoo Finance).
"""
import html
import json
import os
import re
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ElementTree
from datetime import datetime, timedelta, date
from email.utils import parsedate_to_datetime
from zoneinfo import ZoneInfo

ET = ZoneInfo("America/Toronto")
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
UA = {"User-Agent": "Mozilla/5.0 (bots-vs-bay-street referee)"}

FEEDS = [
    ("Google News", "https://news.google.com/rss/search?q=" + urllib.parse.quote(
        '"crude oil" OR OPEC OR "oil prices" OR "crude inventories" OR "oil stocks" when:2d') + "&hl=en-CA&gl=CA&ceid=CA:en"),
    ("Google News", "https://news.google.com/rss/search?q=" + urllib.parse.quote(
        'EIA OR "API" crude inventories OR stockpiles when:2d') + "&hl=en-US&gl=US&ceid=US:en"),
    ("OilPrice.com", "https://oilprice.com/rss/main"),
    ("Yahoo Finance", "https://feeds.finance.yahoo.com/rss/2.0/headline?s=CL=F,BZ=F&region=US&lang=en-US"),
]
OIL_WORDS = re.compile(r"\b(oil|crude|opec\+?|brent|wti|barrels?|petroleum|refiner\w*|gasoline|distillate|"
                       r"stockpiles?|inventor(y|ies)|eia|shale|rig count)\b", re.I)
TAGS = [("Inventory", re.compile(r"inventor|stockpile|\bEIA\b|\bAPI\b|draw|crude stocks|build", re.I)),
        ("OPEC", re.compile(r"opec|saudi|output cut|production cut|quota", re.I)),
        ("Geopolitics", re.compile(r"iran|iraq|russia|ukraine|israel|gaza|houthi|red sea|venezuela|libya|sanction|strait|"
                                   r"attack|war\b|missile|drone|pipeline", re.I))]
US_MONDAY_HOLIDAYS = {"2027-01-18", "2027-02-15", "2027-05-31", "2027-09-06", "2027-10-11"}
MAX_HEADLINES = 30


def get(url, timeout=20):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout).read()


def iso(dt):
    return dt.astimezone(ET).strftime("%Y-%m-%dT%H:%M:%S")


def clean_title(t, source):
    t = html.unescape(re.sub(r"<[^>]+>", "", t or "")).strip()
    if source and t.endswith(" - " + source):
        t = t[: -len(source) - 3].strip()
    return re.sub(r"\s+", " ", t)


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
            if not title or not OIL_WORDS.search(title):
                continue
            tag = next((name for name, rx in TAGS if rx.search(title)), "Price")
            out.append({"Time": iso(when), "Title": title, "Source": src, "URL": link, "Tag": tag})
    return out


def norm(t):
    return re.sub(r"[^a-z0-9 ]", "", t.lower())[:70]


def merge_headlines(new, old, now):
    seen, keep = set(), []
    cutoff = iso(now - timedelta(hours=36))
    for h in sorted(new + old, key=lambda h: h["Time"], reverse=True):
        k = norm(h["Title"])
        if k in seen or h["Time"] < cutoff or h["Time"] > iso(now + timedelta(minutes=5)):
            continue
        seen.add(k)
        keep.append(h)
    return keep[:MAX_HEADLINES]


def fut(symbol, name, digits=2):
    try:
        r = json.loads(get(f"https://query1.finance.yahoo.com/v8/finance/chart/{symbol}?interval=5m&range=1d"))
        m = r["chart"]["result"][0]["meta"]
        price, prev = m["regularMarketPrice"], m.get("chartPreviousClose") or m.get("previousClose")
        return {"Name": name, "Symbol": symbol, "Price": round(price, digits),
                "Change %": round((price / prev - 1) * 100, 2) if prev else None,
                "As of (ET)": iso(datetime.fromtimestamp(m["regularMarketTime"], ET))}
    except Exception as e:
        print(f"  {symbol}: {e}")
        return None


def week_events(monday):
    shift = 1 if monday.isoformat() in US_MONDAY_HOLIDAYS else 0
    api = datetime.combine(monday + timedelta(days=1 + shift), datetime.min.time(), ET).replace(hour=16, minute=30)
    eia = datetime.combine(monday + timedelta(days=2 + shift), datetime.min.time(), ET).replace(hour=10, minute=30)
    return [("API", "API weekly crude inventories (industry estimate)", api),
            ("EIA", "EIA Weekly Petroleum Status Report (official)", eia)]


NUM = r"(\d+(?:\.\d+)?)\s*(?:million|mln|m)\b"


DOWN = r"down\b|draw|drew|fell|fall|falls|drop\w*|declin\w*|decreas\w*|slid\w*|plunge\w*|shr[ae]nk\w*"
UP = r"up\b|rose|rise|rises|build|built|increas\w*|gain\w*|jump\w*|climb\w*|swell\w*|grew|grow\w*"


def parse_change(text):
    """Best effort: (actual, expected) crude stock change in millions of barrels from a headline. None when unclear."""
    t = text.lower()
    actual = expected = None
    m = (re.search(r"(?:stocks|inventories|stockpiles|crude)[^.;]{0,25}?(" + DOWN + "|" + UP + r")[^.;]{0,15}?" + NUM, t)
         or re.search(NUM + r"[^.;,]{0,20}?\b(draw|build)\b", t))
    if m:
        verb, num = (m.group(1), m.group(2)) if not m.group(1)[0].isdigit() else (m.group(2), m.group(1))
        v = float(num)
        actual = -v if re.match(DOWN, verb) else v
    e = (re.search(NUM + r"\s*(?:barrels?|bbl)?\s*(draw|build|decline|increase)?\s*(?:was\s*|were\s*)?\b(?:expected|forecast|estimated)\b", t)
         or re.search(r"\b(?:expected|forecast|estimated|analysts?|poll)\b[^.;]{0,30}?" + NUM + r"\s*(?:barrels?|bbl)?\s*(draw|build|decline|increase)?", t))
    if e:
        v = float(e.group(1))
        kind = e.group(2) or ""
        expected = -v if re.match(r"draw|decline", kind) else v
    return actual, expected


def build_calendar(now, headlines, old_cal):
    today = now.date()
    monday = today - timedelta(days=today.weekday())
    old = {(c.get("Kind"), c.get("Time")): c for c in old_cal or []}
    cal = []
    for wk in (monday - timedelta(days=7), monday, monday + timedelta(days=7)):
        for kind, name, when in week_events(wk):
            key = (kind, iso(when))
            prev = old.get(key, {})
            c = {"Time": iso(when), "Event": name, "Kind": kind, "Actual": prev.get("Actual"),
                 "Expected": prev.get("Expected"), "Previous": None, "Headlines": prev.get("Headlines", [])}
            if now < when:
                hrs = (when - now).total_seconds() / 3600
                c["Status"] = "Today" if when.date() == today else "Upcoming"
                c["Note"] = (f"{'Heads-up: ' if hrs <= 24 else ''}{kind} report {when:%a %b %-d at %-I:%M %p} ET. "
                             "A bigger crude draw than expected usually lifts oil (good for HOU); a surprise build "
                             "usually pushes oil down (good for HOD).")
            else:
                c["Status"] = "Out"
                rx = re.compile(r"\bEIA\b|energy information" if kind == "EIA" else r"\bAPI\b|american petroleum", re.I)
                hits = [h for h in headlines if rx.search(h["Title"]) and iso(when) <= h["Time"] <= iso(when + timedelta(hours=8))
                        and re.search(r"inventor|stock|draw|build|crude", h["Title"], re.I)]
                hits.sort(key=lambda h: h["Time"])
                if hits:
                    c["Headlines"] = [{"Time": h["Time"], "Title": h["Title"], "Source": h["Source"], "URL": h["URL"]}
                                      for h in hits[:3]]
                for h in c["Headlines"]:
                    a, e = parse_change(h["Title"])
                    c["Actual"] = c["Actual"] if c["Actual"] is not None else a
                    c["Expected"] = c["Expected"] if c["Expected"] is not None else e
                if c["Actual"] is not None:
                    a = c["Actual"]
                    c["Note"] = f"Crude stocks {'fell' if a < 0 else 'rose'} {abs(a):g}M barrels"
                    if c["Expected"] is not None:
                        c["Note"] += f" vs {c['Expected']:+g}M expected"
                elif c["Headlines"]:
                    c["Note"] = "Out: see the headlines."
                else:
                    c["Note"] = "Out: waiting for the first headlines."
            cal.append(c)
    for kind in ("API", "EIA"):           # "Previous" = the same report the week before
        rows = [c for c in cal if c["Kind"] == kind]
        for a, b in zip(rows, rows[1:]):
            b["Previous"] = a["Actual"]
    # Show last week's reports only until this week's are out, plus this and next week's.
    return [c for c in cal if c["Time"] >= iso(now - timedelta(days=8))]


def build_brief(now, prices, headlines, cal):
    since = iso((now - timedelta(days=1)).replace(hour=16, minute=0))
    top = [h for h in headlines if h["Time"] >= since][:5]
    lines = []
    for p in prices:
        if p and p.get("Change %") is not None:
            lines.append(f"{p['Name']} {p['Price']:.2f} ({p['Change %']:+.2f}% vs the last settle).")
    today = [c for c in cal if c["Time"][:10] == now.date().isoformat()]
    for c in today:
        lines.append(f"Today: {c['Event']} at {datetime.fromisoformat(c['Time']).strftime('%-I:%M %p')} ET.")
    if not today:
        nxt = next((c for c in cal if c["Status"] != "Out"), None)
        if nxt:
            lines.append(f"Next: {nxt['Event']}, {datetime.fromisoformat(nxt['Time']).strftime('%a %-I:%M %p')} ET.")
    lines += [f"- {h['Title']} ({h['Source']})" for h in top] or ["- No oil headlines overnight."]
    return {"Time": iso(now), "Date": now.date().isoformat(), "Text": "\n".join(lines)}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "data", "oil-news.json")
    now = datetime.now(ET)
    old = {}
    for p in (out, os.path.join(REPO, "data", "oil-news.json")):
        try:
            old = json.load(open(p, encoding="utf-8")); break
        except (OSError, ValueError):
            continue
    fresh = fetch_headlines()
    headlines = merge_headlines(fresh, old.get("headlines", []), now)
    prices = [p for p in (fut("CL=F", "WTI crude"), fut("BZ=F", "Brent crude")) if p] or old.get("prices", [])
    cal = build_calendar(now, headlines, old.get("calendar"))
    brief = old.get("brief")
    if (8, 30) <= (now.hour, now.minute) < (9, 45) and now.weekday() < 5 and (not brief or brief.get("Date") != now.date().isoformat()):
        brief = build_brief(now, prices, headlines, cal)
    data = {"updated": iso(now), "prices": prices, "brief": brief, "calendar": cal, "headlines": headlines,
            "sources": ["Google News", "OilPrice.com", "Yahoo Finance"],
            "about": "Shared oil news for every player: same feed for all bots, Jerry, Claude and the app."}
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False); f.write("\n")
    print(f"Oil news: {len(fresh)} fetched, {len(headlines)} kept, {len(cal)} calendar rows, brief {bool(brief)}.")
    return 0


def packet(path=None, n=6):
    """Short text block for every player's prompt (kept small: Gemini's credit is tight)."""
    try:
        d = json.load(open(path or os.path.join(REPO, "data", "oil-news.json"), encoding="utf-8"))
    except (OSError, ValueError):
        return ""
    lines = ["OIL NEWS (shared feed, same for every player; data/oil-news.json):"]
    for p in d.get("prices") or []:
        if p.get("Change %") is not None:
            lines.append(f"  {p['Name']} {p['Price']:.2f} ({p['Change %']:+.2f}%)")
    for c in d.get("calendar") or []:
        recent = c.get("Status") == "Out" and c["Time"] >= iso(datetime.now(ET) - timedelta(days=2))
        soon = c.get("Status") != "Out" and c["Time"] <= iso(datetime.now(ET) + timedelta(days=2))
        if recent or soon:
            lines.append(f"  {c['Kind']} {datetime.fromisoformat(c['Time']).strftime('%a %-I:%M %p')}: {c.get('Note', '')[:140]}")
    for h in (d.get("headlines") or [])[:n]:
        lines.append(f"  {datetime.fromisoformat(h['Time']).strftime('%b %-d %-I:%M %p')} {h['Title'][:120]} ({h['Source']})")
    return "\n".join(lines)


if __name__ == "__main__":
    sys.exit(main())
