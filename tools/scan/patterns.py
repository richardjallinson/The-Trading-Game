"""Rule-based chart pattern detection on daily bars (used by scan.py).

detect(highs, lows, closes, volumes, price) -> list of strings like
  "Cup & handle (breakout, vol 2.1x)" or "Double bottom (forming, neckline 54.20)".
Patterns are judged on the last ~120 sessions. A pattern is "forming" until the price crosses its
trigger line, then "breakout"/"breakdown"; a break on volume >= 1.5x the 20-day average is marked "vol Nx".
These are heuristics: treat them as one input next to the indicators, never as a signal on their own.
"""


NEAR = 3.0  # report a forming pattern only within this % of its trigger line


def pivots(vals, w, kind):
    """Indices that are the max (kind='H') or min ('L') within +/- w bars."""
    out = []
    for i in range(w, len(vals) - w):
        seg = vals[i - w:i + w + 1]
        if (kind == "H" and vals[i] == max(seg)) or (kind == "L" and vals[i] == min(seg)):
            if not out or i - out[-1] > w:
                out.append(i)
    return out


def slope(points):
    """Least-squares slope and intercept of (x, y) points."""
    n = len(points)
    mx = sum(x for x, _ in points) / n
    my = sum(y for _, y in points) / n
    den = sum((x - mx) ** 2 for x, _ in points) or 1
    b = sum((x - mx) * (y - my) for x, y in points) / den
    return b, my - b * mx


def detect(H, L, C, V, price):
    n = len(C)
    if n < 60:
        return []
    found = []
    avgv = sum(v for v in V[-21:-1] if v) / max(len([v for v in V[-21:-1] if v]), 1)
    vr = (V[-1] or 0) / avgv if avgv else 0
    vol = lambda: f", vol {vr:.1f}x" if vr >= 1.5 else ""
    start = max(0, n - 120)
    h, l = H[start:], L[start:]
    off = start
    ph = [i + off for i in pivots(h, 4, "H")]
    pl = [i + off for i in pivots(l, 4, "L")]

    def state(up_trigger=None, down_trigger=None):
        """None = not actionable: forming but > NEAR from the trigger, or the break is older than 3 sessions."""
        if up_trigger is not None:
            if price > up_trigger:
                return f"breakout{vol()}" if C[-4] <= up_trigger else None
            gap = (up_trigger / price - 1) * 100
            return f"forming, {gap:.1f}% below trigger {up_trigger:.2f}" if gap <= NEAR else None
        if price < down_trigger:
            return f"breakdown{vol()}" if C[-4] >= down_trigger else None
        gap = (1 - down_trigger / price) * 100
        return f"forming, {gap:.1f}% above trigger {down_trigger:.2f}" if gap <= NEAR else None

    def add(name, st):
        if st:
            found.append(f"{name} ({st})")

    # Double top / bottom: last two pivots within 3%, a 5%+ swing between, second one in the last 40 bars
    recent_top = bool(ph) and (not pl or ph[-1] > pl[-1])
    if recent_top and len(ph) >= 2 and n - ph[-1] <= 40:
        a, b = ph[-2], ph[-1]
        mid = min(L[a:b + 1])
        if abs(H[a] - H[b]) / H[a] <= 0.03 and mid <= min(H[a], H[b]) * 0.95 and b - a >= 8:
            add("Double top", state(down_trigger=mid))
    if not recent_top and len(pl) >= 2 and n - pl[-1] <= 40:
        a, b = pl[-2], pl[-1]
        mid = max(H[a:b + 1])
        if abs(L[a] - L[b]) / L[a] <= 0.03 and mid >= max(L[a], L[b]) * 1.05 and b - a >= 8:
            add("Double bottom", state(up_trigger=mid))

    # Head & shoulders: three pivot highs, middle highest by 3%+, shoulders within 6%
    if len(ph) >= 3 and n - ph[-1] <= 30:
        a, b, c = ph[-3:]
        if H[b] > max(H[a], H[c]) * 1.03 and abs(H[a] - H[c]) / H[a] <= 0.06:
            neck = min(min(L[a:b + 1]), min(L[b:c + 1]))
            add("Head & shoulders", state(down_trigger=neck))
    if len(pl) >= 3 and n - pl[-1] <= 30:
        a, b, c = pl[-3:]
        if L[b] < min(L[a], L[c]) * 0.97 and abs(L[a] - L[c]) / L[a] <= 0.06:
            neck = max(max(H[a:b + 1]), max(H[b:c + 1]))
            add("Inverse head & shoulders", state(up_trigger=neck))

    # Cup & handle: left rim, 12-35% deep rounded cup over 25-100 bars, right rim within 5%,
    # then a handle pulling back less than half the cup depth over the last 3-20 bars
    for span in (100, 75, 50, 30):
        if n < span + 5:
            continue
        seg = C[n - span - 5:n]
        left = max(range(0, span // 3), key=lambda i: seg[i])
        bottom = min(range(left, len(seg)), key=lambda i: seg[i])
        rim = seg[left]
        depth = (rim - seg[bottom]) / rim
        if not (0.12 <= depth <= 0.35) or not (len(seg) // 3 <= bottom <= len(seg) * 3 // 4):
            continue
        right = max(range(bottom, len(seg)), key=lambda i: seg[i])
        if seg[right] < rim * 0.95 or len(seg) - 1 - right > 20:
            continue
        handle_low = min(seg[right:]) if right < len(seg) - 1 else seg[right]
        pull = (seg[right] - handle_low) / (seg[right] - seg[bottom] or 1)
        if right <= len(seg) - 3 and pull <= 0.5:
            add("Cup & handle", state(up_trigger=max(rim, seg[right])))
            break

    # Triangles / wedges over the last 20-40 bars, from pivot lines (2-bar pivots)
    seg0 = n - 40
    sh = [i + seg0 for i in pivots(H[seg0:], 2, "H")]
    sl = [i + seg0 for i in pivots(L[seg0:], 2, "L")]
    if len(sh) >= 2 and len(sl) >= 2:
        bh, ah = slope([(i, H[i]) for i in sh])
        bl, al = slope([(i, L[i]) for i in sl])
        top_now, bot_now = ah + bh * (n - 1), al + bl * (n - 1)
        width0 = (ah + bh * seg0) - (al + bl * seg0)
        width1 = top_now - bot_now
        rel = lambda b: b * 20 / price  # % change of the line over 20 bars
        flat = 0.015
        if width1 > 0 and width1 < width0 * 0.8:  # converging
            if abs(rel(bh)) < flat and rel(bl) > flat:
                add("Ascending triangle", state(up_trigger=top_now))
            elif rel(bh) < -flat and abs(rel(bl)) < flat:
                add("Descending triangle", state(down_trigger=bot_now))
            elif rel(bh) < -flat and rel(bl) > flat:
                add("Symmetrical triangle", state(up_trigger=top_now) if price >= (top_now + bot_now) / 2 else state(down_trigger=bot_now))
            elif rel(bh) > flat and rel(bl) > flat:
                add("Rising wedge, bearish", state(down_trigger=bot_now))
            elif rel(bh) < -flat and rel(bl) < -flat:
                add("Falling wedge, bullish", state(up_trigger=top_now))

    # Flag / pennant: an 8%+ move in <= 10 bars ("pole"), then 4-15 bars of tight consolidation
    for cons in range(4, 16):
        p_end = n - 1 - cons
        p_start = p_end - 10
        if p_start < 0:
            break
        move = (C[p_end] - min(C[p_start:p_end + 1])) / min(C[p_start:p_end + 1])
        drop = (C[p_end] - max(C[p_start:p_end + 1])) / max(C[p_start:p_end + 1])
        box = C[p_end:]
        rng = (max(box) - min(box)) / C[p_end]
        if move >= 0.10 and rng <= move * 0.35 and min(box) > C[p_end] - (C[p_end] - min(C[p_start:p_end + 1])) * 0.5:
            add("Bull flag", state(up_trigger=max(H[p_end:n - 1] or [C[p_end]])))
            break
        if drop <= -0.10 and rng <= -drop * 0.35 and max(box) < C[p_end] + (max(C[p_start:p_end + 1]) - C[p_end]) * 0.5:
            add("Bear flag", state(down_trigger=min(L[p_end:n - 1] or [C[p_end]])))
            break
    return found
