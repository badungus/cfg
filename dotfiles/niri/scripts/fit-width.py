#!/usr/bin/env python3
"""Keep the columns on screen filling exactly one screen width in niri.

Usage: fit-width.py next|prev|+10|-10|focus-left|focus-right|
                    focus-first|focus-last|move-left|move-right|
                    maximize|close|ws-down|ws-up|ws=N

The three-finger touchpad swipe is niri's own and can't be hooked: niri
snaps it itself and doesn't report where the view ends up. Super + two-
finger sideways scroll is bound to focus-left/right instead (binds.kdl).

Whenever the focused column ends up at 100% (any mode, incl. maximize =
Super+F), the script waits for the redraw and centers it. A centered
full-width column fills the screen exactly, so no neighbour peeks in.

next/prev (Super+R / Super+Shift+R) step the focused column through the
presets 100 -> 50 -> 33, then fix up the neighbours that are on screen:
  - The "visible neighbour" is the column sharing the screen with the
    focused one (left one preferred). If the focused column was 100%,
    nothing else is visible and the column to the right (else left) is
    used instead.
  - If the space left over after the focused column AND that neighbour is
    a preset (33% / 50%), the neighbour keeps its size and the next column
    is pulled in at that width (other side of the focused column first).
      33|67* -> R -> 33|33*|33
  - Otherwise the visible neighbour takes all the remaining space.
      50|50* -> R -> 67|33*
  - Columns that were on screen but no longer fit are reset to 100%.
      33|33*|33 -> Shift+R -> 50|50*  (the third one goes back to 100%)
  - Going to 100% leaves the neighbours alone (they are off-screen).

+10/-10 (Super+Equal / Super+Minus) only resize the visible neighbour to
the remainder; nothing is pulled in.

move-left/right (Super+Shift+H/L) move the column, then: full window ->
fill the screen; fits with its new neighbours -> just align; otherwise
pair with the column it just passed (that one takes the rest if 100%,
else both go 50/50).

close (Super+Q) and ws-down/ws-up/ws=N (move column to a workspace):
the columns that shared the screen with it are fixed up afterwards (one
left -> 100%, two left -> 50/50). A column moved to another workspace is
then followed and fitted in there: 100% -> fills the screen; fits ->
align; else pairs with its left neighbour (100% one takes the rest,
narrow one 50/50); alone -> 100%.

focus-first/last (Super+Home/End) jump to the first/last column and fill
the screen from there inward with the same rules as the full-window case
below (align / remainder / 50-50 / go 100%).

focus-left/right (Super+H/L) move focus one column and make the column you
land on fit on screen together with the one you came from:
  - landing column is 100%, or it already shares a screenful with the
    column you came from (50|50, 33|67, 33|33|33): just focus.
  - the column you came from is 100%: it is never resized. If the target
    already fills a screen with the columns beyond it, that is shown;
    otherwise the column beyond takes the remainder (or both go 50/50 if
    it is narrowed already). No column beyond: the target goes 100%.
  - both are already narrowed to a pair that doesn't fit: both 50/50.

niri does not report which columns are on screen, so it is inferred from
widths: the run of columns around the focused one that sums to 100%. If
two runs fit (e.g. 50|50*|50), the side you last arrived from with
Super+H/L wins, defaulting to the left.

How the view is kept in place: niri keeps the FOCUSED column's left edge
fixed on screen while sizes change, and it only knows a window's new size
once the app has redrawn. So the script (1) briefly focuses the leftmost
on-screen column if it stays leftmost, so the layout grows from the left
screen edge, (2) sends all resizes in one write, (3) waits until the apps
have redrawn at the new sizes, then (4) focuses the leftmost and rightmost
columns of the new screenful and finally the original column, which lines
the view up exactly (all in one frame, so no visible hop).
"""
import json
import os
import socket
import sys
import time

GAP = 8                        # must match `gaps` in cfg/layout.kdl
PRESETS = [1.0, 0.5, 0.33333]  # must match preset-column-widths
TOL = 0.03                     # widths within 3% count as equal
STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"),
                     "niri-fit-width.json")


def ipc(*requests):
    """Send requests on one connection; return the replies in order."""
    s = socket.socket(socket.AF_UNIX)
    s.connect(os.environ["NIRI_SOCKET"])
    s.sendall("".join(json.dumps(r) + "\n" for r in requests).encode())
    s.shutdown(socket.SHUT_WR)
    with s, s.makefile() as f:
        replies = [json.loads(line) for line in f if line.strip()]
    for r in replies:
        if "Err" in r:
            sys.exit(f"niri: {r['Err']}")
    return [r["Ok"] for r in replies]


def width(p, wid=None):
    return {"Action": {"SetWindowWidth": {
        "id": wid, "change": {"SetProportion": round(p * 100, 3)}}}}


def focus_col(index):
    return {"Action": {"FocusColumn": {"index": index}}}


def near(a, b):
    return abs(a - b) < TOL


def load_state():
    try:
        with open(STATE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_state(window_id, came_from):
    try:
        with open(STATE, "w") as f:
            json.dump({"id": window_id, "came_from": came_from}, f)
    except OSError:
        pass


CENTER = {"Action": {"CenterColumn": {}}}


def wait_for(want):
    """Wait (max 0.6 s) until windows {id: px} have redrawn at that width.

    A px of None means "any width different from now". Also returns early
    once the windows have stopped changing: some apps (e.g. browsers) have a
    minimum width and never reach a smaller target."""
    start = prev = None
    t0 = last_change = time.monotonic()
    while time.monotonic() - t0 < 0.6:
        got = {w["id"]: w["layout"]["tile_size"][0]
               for w in ipc("Windows")[0]["Windows"]}
        now = time.monotonic()
        if start is None:
            start = dict(got)
        if prev is not None and any(got.get(i) != prev.get(i) for i in want):
            last_change = now
        prev = got
        if all((got.get(i) != start.get(i)) if px is None
               else abs(got.get(i, px) - px) < 3 for i, px in want.items()):
            return got
        changed = any(got.get(i) != start.get(i) for i in want)
        # Settled short of the target: stable for 100 ms after moving, or
        # nothing moved at all for 250 ms.
        if (changed and now - last_change > 0.1) or \
                (not changed and now - t0 > 0.25):
            return got
        time.sleep(0.01)
    return got


def apply(c, cols, targets, old_group, new_group, expected_px, final_focus):
    """Resize `targets` {col: frac} and line the view up on `new_group`.

    `c` is the focused column, `final_focus` the column to end focused on.
    """
    old_l = min(old_group) if old_group else c
    anchor = old_l if old_l == min(new_group) and old_l != c else None
    requests = [focus_col(anchor)] if anchor is not None else []
    # Explicit ids: focus may be on the anchor, not on column c.
    requests += [width(p, cols[i][0]) for i, p in targets.items()]
    ipc(*requests)

    got = wait_for({cols[i][0]: expected_px(p) for i, p in targets.items()})
    fit_min_widths(cols, targets, new_group, got, expected_px)

    ipc(focus_col(min(new_group)), focus_col(max(new_group)),
        focus_col(final_focus))


def fit_min_widths(cols, targets, group, got, expected_px):
    """Make `group` fill exactly one screen even if an app refused to shrink.

    Apps with a minimum width (browsers) can end up wider than asked, so the
    group sums to more than 100%. Columns that are stuck wider than their
    target keep their size; the others share what is left, in proportion to
    the widths they were given."""
    if len(group) < 2:
        return
    one = expected_px(1.0) + GAP                  # px per 100%, incl. a gap
    actual = {i: got.get(cols[i][0], 0) for i in group}
    want = {i: expected_px(targets[i]) if i in targets else actual[i]
            for i in group}
    stuck = [i for i in group if actual[i] > want[i] + 3]
    flex = [i for i in group if i not in stuck]
    if not stuck or not flex:
        return
    # Screen space for the flexible columns, in px of tile width.
    room = (one - GAP) - GAP * (len(group) - 1) - sum(actual[i] for i in stuck)
    share = sum(want[i] for i in flex)
    new = {}
    for i in flex:
        px = room * want[i] / share
        new[i] = (px + GAP) / one                 # back to a fraction
    if any(p < 0.1 for p in new.values()):
        return                                    # no sensible fit; leave it
    ipc(*[width(p, cols[i][0]) for i, p in new.items()])
    wait_for({cols[i][0]: expected_px(p) for i, p in new.items()})


def visible_group(c, cols, prefer_right):
    """Columns sharing the screen with column c, inferred from widths."""
    left = [[c - 2, c - 1, c], [c - 1, c, c + 1], [c - 1, c]]
    right = [[c, c + 1, c + 2], [c - 1, c, c + 1], [c, c + 1]]
    order = (right + left) if prefer_right else (left + right)
    for g in [[c]] + order:
        if all(i in cols for i in g) and near(sum(cols[i][1] for i in g), 1):
            return g
    return None


def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else "next"
    win, out, windows = ipc("FocusedWindow", "FocusedOutput", "Windows")
    win, out, windows = win["FocusedWindow"], out["FocusedOutput"], windows["Windows"]
    pos = (win or {}).get("layout", {}).get("pos_in_scrolling_layout")

    # Floating / no window: behave like the plain niri actions.
    if not pos:
        if arg in ("next", "prev"):
            act = {"SwitchPresetColumnWidth" if arg == "next"
                   else "SwitchPresetColumnWidthBack": {}}
        elif arg in ("focus-left", "focus-right"):
            act = {"FocusColumnLeft" if arg == "focus-left"
                   else "FocusColumnRight": {}}
        elif arg in ("move-left", "move-right"):
            act = {"MoveColumnLeft" if arg == "move-left"
                   else "MoveColumnRight": {}}
        elif arg == "close":
            act = {"CloseWindow": {"id": None}}
        elif arg == "ws-down":
            act = {"MoveColumnToWorkspaceDown": {"focus": True}}
        elif arg == "ws-up":
            act = {"MoveColumnToWorkspaceUp": {"focus": True}}
        elif arg.startswith("ws="):
            act = {"MoveColumnToWorkspace": {
                "reference": {"Index": int(arg[3:])}, "focus": True}}
        elif arg in ("focus-first", "focus-last"):
            act = {"FocusColumnFirst" if arg == "focus-first"
                   else "FocusColumnLast": {}}
        elif arg == "maximize":
            act = {"MaximizeColumn": {}}
        else:
            act = {"SetColumnWidth": {"change": {"AdjustProportion": float(arg)}}}
        ipc({"Action": act})
        return

    c = pos[0]
    out_w = out["logical"]["width"]

    def frac(tile_w):
        return (tile_w + GAP) / (out_w - GAP)

    def expected_px(p):
        return (out_w - GAP) * p - GAP

    # Column index -> (a window id in it, its width as a fraction).
    cols = {w["layout"]["pos_in_scrolling_layout"][0]:
            (w["id"], frac(w["layout"]["tile_size"][0]))
            for w in windows
            if w["workspace_id"] == win["workspace_id"]
            and w["layout"].get("pos_in_scrolling_layout")}
    cur = cols[c][1]

    # ── Super+F ── (toggle full width; niri restores the old width)
    if arg == "maximize":
        ipc({"Action": {"MaximizeColumn": {}}})
        got = wait_for({win["id"]: None})
        if frac(got.get(win["id"], 0)) > 1 - TOL:
            ipc(CENTER)
        return

    def fill(target, step, frm):
        """Land on narrow `target` and make the screen it is on full.

        `step` (+1/-1) is the side the rest of the screen lies on. `frm` is
        the column we came from; it is never resized if it is 100%."""
        tid, tw = cols[target]
        for n in (2, 3):
            run = [target + step * k for k in range(n)]
            if all(i in cols for i in run) and \
                    near(sum(cols[i][1] for i in run), 1):
                ipc(focus_col(run[-1]), focus_col(target))   # just align
                return
        beyond = target + step
        if beyond not in cols or (beyond == frm and cols[frm][1] > 1 - TOL):
            # Nothing usable on that side: the target goes full width.
            ipc(width(1.0, tid))
            wait_for({tid: expected_px(1.0)})
            ipc(focus_col(target), CENTER)
            return
        bid, bw = cols[beyond]
        if bw > 1 - TOL:
            targets = {beyond: 1 - tw}             # free column: remainder
        else:
            targets = {target: 0.5, beyond: 0.5}   # conflict -> 50/50
        apply(frm, cols, targets, [frm], sorted([target, beyond]),
              expected_px, target)

    def land(frm, target, focus_req):
        """The Super+H/L rules: arrive on `target` coming from `frm`.

        `focus_req` is the focus action to send."""
        tid, tw = cols[target]
        fw_ = cols[frm][1]
        pre = [focus_req]
        # Already fits: some run of 2-3 adjacent columns containing both
        # sums to 100% (50|50, 33|67, 33|33|33 ...).
        lo = min(frm, target)
        runs = [list(range(a, a + n)) for n in (2, 3)
                for a in range(lo - n + 2, lo + 1)]
        fit_runs = [r for r in runs
                    if frm in r and target in r and all(i in cols for i in r)
                    and near(sum(cols[i][1] for i in r), 1)]
        if tw > 1 - TOL:
            ipc(*pre, CENTER)       # full window: fill the screen exactly
            return
        if fit_runs:
            ipc(*pre)               # niri scrolls it into view itself
            return
        if fw_ > 1 - TOL:
            # Leaving a full window: never resize it; fill the screen on
            # the far side of the target instead.
            fill(target, target - frm, frm)
            return
        targets = {frm: 0.5, target: 0.5}          # conflict -> 50/50
        apply(frm, cols, targets, [frm], sorted([frm, target]),
              expected_px, target)

    def snapshot():
        """Fresh (focused window, its column, {col: (id, frac)}, ncount)."""
        w_, ws_ = ipc("FocusedWindow", "Windows")
        w_, ws_ = w_["FocusedWindow"], ws_["Windows"]
        if not w_ or not w_["layout"].get("pos_in_scrolling_layout"):
            return w_, None, {}, {}
        cs, count = {}, {}
        for w in ws_:
            ps = w["layout"].get("pos_in_scrolling_layout")
            if w["workspace_id"] == w_["workspace_id"] and ps:
                cs[ps[0]] = (w["id"], frac(w["layout"]["tile_size"][0]))
                count[ps[0]] = count.get(ps[0], 0) + 1
        return w_, w_["layout"]["pos_in_scrolling_layout"][0], cs, count

    def settle(arrival=False):
        """Make the focused column's screen full after a layout change.

        100% -> center. Fits with neighbours -> align. Otherwise, only for
        an arriving column: pair with the left neighbour (else right; a
        100% one takes the rest, a narrow one goes 50/50); no neighbour ->
        go 100%."""
        w_, f, cs, _ = snapshot()
        if f is None:
            return
        fw = cs[f][1]
        if fw > 1 - TOL:
            ipc(CENTER)
            return
        for n in (2, 3):
            for a in range(f - n + 1, f + 1):
                run = range(a, a + n)
                if all(i in cs for i in run) and \
                        near(sum(cs[i][1] for i in run), 1):
                    ipc(focus_col(run[0]), focus_col(run[-1]), focus_col(f))
                    return
        if not arrival:
            return
        p_ = f - 1 if (f - 1) in cs else (f + 1 if (f + 1) in cs else None)
        if p_ is None:
            ipc(width(1.0, cs[f][0]))
            wait_for({cs[f][0]: expected_px(1.0)})
            ipc(CENTER)
            return
        if cs[p_][1] > 1 - TOL:
            targets = {p_: 1 - fw}
        else:
            targets = {f: 0.5, p_: 0.5}
        apply(f, cs, targets, [f], sorted([f, p_]), expected_px, f)

    def leftovers():
        """Widths for the columns left behind on screen when c goes away:
        one left -> 100%, two left -> 50/50. {column index: frac}."""
        if cur > 1 - TOL:
            return {}
        st = load_state()
        pr = st.get("id") == win["id"] and st.get("came_from") == "right"
        rest = [i for i in (visible_group(c, cols, pr) or []) if i != c]
        if len(rest) == 1:
            return {rest[0]: 1.0}
        return {i: 0.5 for i in rest}

    # ── Super+Q ──
    if arg == "close":
        _, _, _, count = snapshot()
        t = leftovers() if count.get(c, 1) == 1 else {}
        close = {"Action": {"CloseWindow": {"id": win["id"]}}}
        if not t:
            ipc(close)
            return
        # Fix the screen FIRST, while the window still exists: the leftovers
        # grow into place and focus moves onto them (the one next to the
        # closing window, left preferred). Then close it: focus is already
        # on this screen, so niri has nothing to scroll to.
        near_ = c - 1 if (c - 1) in t else c + 1
        old = {i: cols[i][1] for i in t}
        apply(c, cols, t, sorted(set(t) | {c}), sorted(t), expected_px, near_)
        ipc(close)
        deadline = time.monotonic() + 1.5
        while time.monotonic() < deadline:
            ids = {w["id"] for w in ipc("Windows")[0]["Windows"]}
            if win["id"] not in ids:
                if len(t) == 1:
                    ipc(CENTER)       # lone leftover: fill screen exactly
                return
            time.sleep(0.02)
        # Not closed (e.g. a "save changes?" dialog was cancelled): undo.
        ipc(*[width(p, cols[i][0]) for i, p in old.items()],
            {"Action": {"FocusWindow": {"id": win["id"]}}})
        return

    # ── Super+Ctrl+U/I, Super+Shift+1-9 ──
    if arg in ("ws-down", "ws-up") or arg.startswith("ws="):
        if arg == "ws-down":
            act = {"MoveColumnToWorkspaceDown": {"focus": False}}
        elif arg == "ws-up":
            act = {"MoveColumnToWorkspaceUp": {"focus": False}}
        else:
            act = {"MoveColumnToWorkspace": {
                "reference": {"Index": int(arg[3:])}, "focus": False}}
        t = leftovers()
        ipc({"Action": act})
        moved = [w for w in ipc("Windows")[0]["Windows"] if w["id"] == win["id"]]
        if not moved or moved[0]["workspace_id"] == win["workspace_id"]:
            return                    # nothing moved (same workspace)
        if t:                         # fix the workspace we left
            ipc(*[width(p, cols[i][0]) for i, p in t.items()])
            got = wait_for({cols[i][0]: expected_px(p) for i, p in t.items()})
            # Ids only, so the old column numbers are fine after the move.
            fit_min_widths(cols, t, sorted(t), got, expected_px)
            # Line up on the leftovers, not wherever niri moved focus.
            near_ = c - 1 if (c - 1) in t else c + 1
            ipc({"Action": {"FocusWindow": {"id": cols[near_][0]}}})
            settle()
        ipc({"Action": {"FocusWindow": {"id": win["id"]}}})
        settle(arrival=True)          # fit in on the new workspace
        return

    # ── Super+Shift+H / Super+Shift+L ──
    if arg in ("move-left", "move-right"):
        d = -1 if arg == "move-left" else 1
        move = {"Action": {"MoveColumnLeft" if d < 0 else "MoveColumnRight": {}}}
        nc, s_ = c + d, c          # our new index; the column we swapped with
        if nc not in cols:
            ipc(move)
            return
        # Moving doesn't change sizes, so the new layout is known right away.
        new = dict(cols)
        new[nc], new[s_] = cols[c], cols[nc]
        if cur > 1 - TOL:
            ipc(move, CENTER)       # full window: fill the screen exactly
            return
        for n in (2, 3):
            for a in range(nc - n + 1, nc + 1):
                run = range(a, a + n)
                if all(i in new for i in run) and \
                        near(sum(new[i][1] for i in run), 1):
                    ipc(move, focus_col(run[0]), focus_col(run[-1]),
                        focus_col(nc))                  # fits: just align
                    return
        # Doesn't fit: pair with the column we just passed (it is on screen
        # next to us). Free (100%) column takes the rest, else 50/50.
        sid, sw = new[s_]
        if sw > 1 - TOL:
            targets = {s_: 1 - cur}
        else:
            targets = {nc: 0.5, s_: 0.5}
        ipc(move)
        apply(nc, new, targets, [nc], sorted([nc, s_]), expected_px, nc)
        return

    # ── Super+Home / Super+End ──
    if arg in ("focus-first", "focus-last"):
        target = min(cols) if arg == "focus-first" else max(cols)
        step = 1 if arg == "focus-first" else -1   # screen extends inward
        if target == c:
            return
        tid, tw = cols[target]
        save_state(tid, "right" if arg == "focus-first" else "left")
        if tw > 1 - TOL:
            ipc(focus_col(target), CENTER)
        else:
            fill(target, step, c)
        return

    # ── Super+H / Super+L ──
    if arg in ("focus-left", "focus-right"):
        focus = {"Action": {"FocusColumnLeft" if arg == "focus-left"
                            else "FocusColumnRight": {}}}
        target = c - 1 if arg == "focus-left" else c + 1
        if target not in cols:
            ipc(focus)
            return
        # Landing via focus-right puts the target flush right, so the
        # column we came from is on its left (and vice versa).
        save_state(cols[target][0], "left" if arg == "focus-right" else "right")
        land(c, target, focus)
        return

    # ── Super+R / Super+Minus / Super+Equal ──
    if arg in ("next", "prev"):
        i = min(range(len(PRESETS)), key=lambda k: abs(PRESETS[k] - cur))
        step = 1 if arg == "next" else -1
        new = PRESETS[(i + step) % len(PRESETS)]
    else:
        new = min(1.0, max(0.1, round(cur + int(arg) / 100, 2)))

    if new > 1 - TOL:
        ipc(width(1.0, win["id"]))
        wait_for({win["id"]: expected_px(1.0)})
        ipc(CENTER)
        return

    state = load_state()
    prefer_right = state.get("id") == win["id"] and state.get("came_from") == "right"
    group = visible_group(c, cols, prefer_right)
    others = [i for i in (group or []) if i != c]

    # Visible neighbour P: on screen with us (left preferred, or right if we
    # arrived from the right). Nothing visible: right one, else left one.
    if others:
        sides = ([c + 1, c - 1] if prefer_right else [c - 1, c + 1])
        p = next(i for i in sides if i in others)
    elif group is None and (c - 1) in cols:
        p = c - 1                     # layout unclear: assume left visible
    else:
        p = c + 1 if (c + 1) in cols else (c - 1 if (c - 1) in cols else None)

    if p is None:                     # only column on the workspace
        ipc(width(new))
        return

    def nominal(w):
        """A window stuck a bit above a preset (an app at its minimum width,
        e.g. a browser at 37.8% when asked for 33%) counts as that preset."""
        for x in sorted(PRESETS):
            if x - TOL <= w <= x + 0.08:
                return x
        return w

    rest = 1 - new
    pw = nominal(cols[p][1])
    keep = {c, p}
    q = None
    if arg in ("next", "prev") and others:
        leftover = rest - pw
        if any(near(leftover, x) for x in PRESETS[1:]):
            # Pull in the next column: opposite side of us first, else
            # beyond P.
            opp = c + (c - p)
            beyond = p + (p - c)
            q = opp if opp in cols else (beyond if beyond in cols else None)

    targets = {c: new}
    if q is not None:
        targets[q] = leftover
        # Re-ask P for its nominal width, so the min-width check below sees
        # it as stuck and shrinks the others to fit exactly.
        targets[p] = pw
        keep.add(q)
    else:
        targets[p] = rest
    # Columns that were on screen but no longer fit go back to 100%.
    for i in others:
        if i not in keep:
            targets[i] = 1.0
    apply(c, cols, targets, group or [c], sorted(keep), expected_px, c)


if __name__ == "__main__":
    main()
