# ux-drive desktop's AT-SPI reader (ux-drive.sh calls it with the session's
# AT_SPI_BUS_ADDRESS):
#   a11y.py tree W H [SCREENSHOT.ppm SCALE]   every application's tree
#   a11y.py focused W H                       the focused element, or "none"
# A line: role "name" [desc "..."] [states] X,Y WxH, in the window's logical
# pixels (the window fills the W x H output); names are JSON strings. A
# showing element that ends past the output is "clipped", or "offscreen" when
# it also lies outside an ancestor's box (scrolled out of view). With a
# screenshot, a text element gets its contrast: its most common colour (the
# background) against the colour that contrasts most with it. Objects that
# vanish while being read are skipped and counted on a last "#" line; the walk
# stops at MAX_NODES with a "# truncated" line.
import json
import math
import sys
from collections import Counter

import pyatspi

STATES = (
    "focusable",
    "focused",
    "sensitive",
    "showing",
    "checked",
    "selected",
    "expanded",
    "editable",
    "modal",
)
TEXT_ROLES = {"label", "text", "static", "heading", "paragraph"}
MAX_NODES = 5000
MAX_PIXELS = 40000  # sampled per element for its contrast


def ppm(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, size, maxval, pixels = data.split(b"\n", 3)
    assert magic == b"P6" and maxval == b"255", f"{path}: not a P6 PPM"
    w, h = map(int, size.split())
    return w, h, pixels


def lum(c):
    def f(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2])


def ratio(a, b):
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def contrast(shot, scale, x, y, w, h):
    sw, sh, px = shot
    x0, y0 = max(0, x * scale), max(0, y * scale)
    x1, y1 = min(sw, (x + w) * scale), min(sh, (y + h) * scale)
    if x1 <= x0 or y1 <= y0:
        return ""
    # every step-th row and column: a stroke is at least `scale` pixels wide
    step = max(1, math.ceil(math.sqrt((x1 - x0) * (y1 - y0) / MAX_PIXELS)))
    colors = Counter(
        px[(row * sw + col) * 3 : (row * sw + col) * 3 + 3]
        for row in range(y0, y1, step)
        for col in range(x0, x1, step)
    )
    if len(colors) < 2:
        return ""
    bg = colors.most_common(1)[0][0]
    # a text colour covers a few pixels at least; antialiasing makes the rest
    fg = max(
        (c for c, n in colors.items() if n >= 4 and c != bg),
        key=lambda c: ratio(c, bg),
        default=None,
    )
    if fg is None:
        return ""
    return f" contrast {ratio(fg, bg):.2f}:1 #{fg.hex()} on #{bg.hex()}"


def inside(e, box):
    x, y, w, h = box
    return e.x >= x and e.y >= y and e.x + e.width <= x + w and e.y + e.height <= y + h


def line(acc, out, shot, scale, boxes):
    """The element's line and its box (None without one)."""
    states = acc.getState()
    names = [
        s for s in STATES if states.contains(getattr(pyatspi, "STATE_" + s.upper()))
    ]
    role = acc.getRoleName()
    text = f"{role} {json.dumps(acc.name or '', ensure_ascii=False)}"
    if acc.description:
        text += f" desc {json.dumps(acc.description, ensure_ascii=False)}"
    text += f" [{' '.join(names)}]"
    try:
        e = acc.queryComponent().getExtents(pyatspi.WINDOW_COORDS)
    except NotImplementedError:
        return text, None
    text += f" {e.x},{e.y} {e.width}x{e.height}"
    if "showing" in names and (e.x + e.width > out[0] or e.y + e.height > out[1]):
        hidden = any(not inside(e, b) for b in boxes)
        text += " offscreen" if hidden else " clipped"
    if shot and "showing" in names and role in TEXT_ROLES and acc.name:
        text += contrast(shot, scale, e.x, e.y, e.width, e.height)
    return text, (e.x, e.y, e.width, e.height)


class Walk:
    def __init__(self, out, shot, scale):
        self.out, self.shot, self.scale = out, shot, scale
        self.nodes = self.vanished = 0
        self.first_error = None
        self.truncated = False

    def node(self, acc, read):
        """read(acc), or None when the object vanished (counted)."""
        try:
            return read(acc)
        except Exception as err:  # GLib.GError, LookupError: gone mid-read
            self.vanished += 1
            self.first_error = self.first_error or f"{type(err).__name__}: {err}"
            return None

    def tree(self, acc, depth=0, boxes=()):
        if self.nodes >= MAX_NODES:
            self.truncated = True
            return
        got = self.node(
            acc,
            lambda a: (line(a, self.out, self.shot, self.scale, boxes), list(a)),
        )
        if got is None:
            return
        (text, box), children = got
        self.nodes += 1
        print("  " * depth + text)
        if box and box[2] > 0 and box[3] > 0 and depth > 0:  # not the app's root
            boxes = (*boxes, box)
        for child in children:
            if child is not None:
                self.tree(child, depth + 1, boxes)

    def focused(self, acc):
        got = self.node(
            acc, lambda a: (a.getState().contains(pyatspi.STATE_FOCUSED), list(a))
        )
        if got is None:
            return None
        if got[0]:
            return acc
        for child in got[1]:
            found = child is not None and self.focused(child)
            if found:
                return found
        return None

    def footer(self):
        if self.truncated:
            print(f"# truncated at {MAX_NODES} nodes")
        if self.vanished:
            print(
                f"# {self.vanished} objects vanished while being read"
                f" (first: {self.first_error})"
            )


def main(argv):
    mode, out_w, out_h = argv[1], int(argv[2]), int(argv[3])
    shot = ppm(argv[4]) if len(argv) > 4 else None
    scale = int(argv[5]) if len(argv) > 5 else 1
    walk = Walk((out_w, out_h), shot, scale)
    apps = [a for a in pyatspi.Registry.getDesktop(0) if a is not None]
    if mode == "tree":
        for app in apps:
            walk.tree(app)
        walk.footer()
        return
    found = next((f for f in map(walk.focused, apps) if f), None)
    print(line(found, walk.out, None, 1, ())[0] if found else "none")


if __name__ == "__main__":
    main(sys.argv)
