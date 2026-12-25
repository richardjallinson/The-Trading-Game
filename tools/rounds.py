#!/usr/bin/env python3
"""The round calendar (person's decision, Dec 23, 2026).

Round 1: Fri Dec 11 to Thu Dec 24, 2026 (10 trading days, as planned).
Round 2: Mon Dec 28 to Thu Dec 31, 2026. The NYSE is open Dec 28 and the TSX is not, so the TSX games' Round 2 is the
three days Dec 29-31 and Bots vs. Wall Street's Round 1 (this window) is four days, Dec 28-31 (person, Dec 25).
Round 3 and on: one calendar week each, Monday to Friday, from Mon Jan 4, 2027.
A week with a market holiday simply has fewer days; a week with no trading day has no round.

All functions take `is_open(date) -> bool` (the market's own trading-day test), so the same calendar serves the TSX
games and the Wall Street game (its own holidays). Pure functions, no I/O.
"""
import datetime

ROUND1_START = datetime.date(2026, 12, 11)
ROUND1_END = datetime.date(2026, 12, 24)
ROUND2_START = datetime.date(2026, 12, 28)
ROUND2_END = datetime.date(2026, 12, 31)
WEEKLY_FROM = datetime.date(2027, 1, 4)        # Round 3's Monday


def _days(start, end, is_open):
    out, d = [], start
    while d <= end:
        if is_open(d):
            out.append(d)
        d += datetime.timedelta(days=1)
    return out


def days(number, is_open):
    """Trading days of round `number` (empty list if it has none)."""
    if number <= 1:
        return _days(ROUND1_START, ROUND1_END, is_open)
    if number == 2:
        return _days(ROUND2_START, ROUND2_END, is_open)
    monday = WEEKLY_FROM + datetime.timedelta(days=7 * (number - 3))
    return _days(monday, monday + datetime.timedelta(days=4), is_open)


def span(number, is_open):
    """(first trading day, last trading day) of the round, or None."""
    d = days(number, is_open)
    return (d[0], d[-1]) if d else None


def number_for(day, is_open=None):
    """The round number whose calendar window contains `day` (None on a weekend gap or between rounds)."""
    if day < ROUND1_START:
        return None
    if day <= ROUND1_END:
        return 1
    if day < ROUND2_START:
        return None
    if day <= ROUND2_END:
        return 2
    if day < WEEKLY_FROM:
        return None
    monday = day - datetime.timedelta(days=day.weekday())
    if day.weekday() > 4:
        return None
    return 3 + (monday - WEEKLY_FROM).days // 7


def cutoff_day(number):
    """Pick-the-winner votes close at the end of this day of the round: Day 3 in Round 1 (as announced),
    Day 1 in every later round (they are short)."""
    return 3 if number <= 1 else 1


def describe(number, is_open):
    s = days(number, is_open)
    if not s:
        return None
    return {"Number": number, "Start": s[0].isoformat(), "End": s[-1].isoformat(),
            "Days": [d.isoformat() for d in s]}


if __name__ == "__main__":
    ok = lambda d: d.weekday() < 5 and d.isoformat() not in {"2026-12-25", "2026-12-28", "2027-01-01", "2027-02-15"}
    for n in range(1, 9):
        s = describe(n, ok)
        print(n, s["Start"], s["End"], len(s["Days"]), "days; votes close Day", cutoff_day(n))
