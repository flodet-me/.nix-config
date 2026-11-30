# ux-drive desktop's AT-SPI reader (ux-drive.sh calls it with the session's
# AT_SPI_BUS_ADDRESS):
#   a11y.py tree W H [SCREENSHOT.ppm SCALE]   every application's tree
#   a11y.py focused W H                       the focused element, or "none"
# A line: role "name" [desc "..."] [states] X,Y WxH, in the window's logical
# pixels (the window fills the W x H output); "clipped" marks an element that
# ends past the output. With a screenshot, a text element gets its contrast:
# its most common colour (the background) against the colour furthest from it.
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
    colors = Counter(
        px[(row * sw + col) * 3 : (row * sw + col) * 3 + 3]
        for row in range(y0, y1)
        for col in range(x0, x1)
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


def line(acc, out_w, out_h, shot, scale):
    states = acc.getState()
    names = [
        s for s in STATES if states.contains(getattr(pyatspi, "STATE_" + s.upper()))
    ]
    text = f'{acc.getRoleName()} "{acc.name}"'
    if acc.description:
        text += f' desc "{acc.description}"'
    text += f" [{' '.join(names)}]"
    try:
        e = acc.queryComponent().getExtents(pyatspi.WINDOW_COORDS)
    except NotImplementedError:
        return text
    text += f" {e.x},{e.y} {e.width}x{e.height}"
    if "showing" in names and (e.x + e.width > out_w or e.y + e.height > out_h):
        text += " clipped"
    if shot and "showing" in names and acc.getRoleName() in TEXT_ROLES and acc.name:
        text += contrast(shot, scale, e.x, e.y, e.width, e.height)
    return text


def tree(acc, depth, *args):
    print("  " * depth + line(acc, *args))
    for child in acc:
        if child is not None:
            tree(child, depth + 1, *args)


def focused(acc):
    if acc.getState().contains(pyatspi.STATE_FOCUSED):
        return acc
    for child in acc:
        found = child is not None and focused(child)
        if found:
            return found
    return None


def main():
    mode, out_w, out_h = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    shot = ppm(sys.argv[4]) if len(sys.argv) > 4 else None
    scale = int(sys.argv[5]) if len(sys.argv) > 5 else 1
    apps = [a for a in pyatspi.Registry.getDesktop(0) if a is not None]
    if mode == "tree":
        for app in apps:
            tree(app, 0, out_w, out_h, shot, scale)
        return
    found = next((f for f in map(focused, apps) if f), None)
    print(line(found, out_w, out_h, None, 1) if found else "none")


main()
