# a11y.py's tree walk against fake accessibles (no AT-SPI bus; run by
# test.nix): names quoted, clipped vs offscreen, vanished objects, the node
# cap, sampled contrast.  python3 a11y-test.py A11Y.py
import contextlib
import importlib.util
import io
import sys
import types

fake = types.ModuleType("pyatspi")
fake.WINDOW_COORDS = 0
for s in ("focusable", "focused", "sensitive", "showing", "checked", "selected"):
    setattr(fake, "STATE_" + s.upper(), s)
for s in ("expanded", "editable", "modal"):
    setattr(fake, "STATE_" + s.upper(), s)
sys.modules["pyatspi"] = fake
sys.dont_write_bytecode = True  # no __pycache__ next to a11y.py
spec = importlib.util.spec_from_file_location("a11y", sys.argv[1])
a11y = importlib.util.module_from_spec(spec)
spec.loader.exec_module(a11y)


class States:
    def __init__(self, states):
        self.states = set(states)

    def contains(self, s):
        return s in self.states


class Box:
    def __init__(self, x, y, w, h):
        self.x, self.y, self.width, self.height = x, y, w, h


class Node:
    def __init__(self, role, name="", box=None, children=(), gone=False):
        self.role, self.name, self.box = role, name, box
        self.children, self.gone = list(children), gone
        self.description = ""

    def getState(self):
        if self.gone:
            raise RuntimeError("the object is gone")
        return States(("showing",))

    def getRoleName(self):
        return self.role

    def queryComponent(self):
        if self.box is None:
            raise NotImplementedError
        return self

    def getExtents(self, _coords):
        return Box(*self.box)

    def __iter__(self):
        return iter(self.children)


def tree(root, out=(400, 300), shot=None):
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        walk = a11y.Walk(out, shot, 1)
        walk.tree(root)
        walk.footer()
    return buf.getvalue().splitlines()


failed = []


def check(what, ok, lines):
    print(("ok    " if ok else "FAIL  ") + what)
    if not ok:
        print("\n".join("      | " + line for line in lines))
        failed.append(what)


app = Node(
    "application",
    "app",
    children=[
        Node(
            "frame",
            "Trash",
            (0, 0, 661, 300),
            [
                Node("label", 'say "hi"\nnow', (12, 12, 637, 17)),
                Node(
                    "scroll pane",
                    "",
                    (0, 40, 400, 200),
                    [Node("label", "row 9", (0, 320, 100, 20))],
                ),
                Node("button", "Gone", (0, 0, 10, 10), gone=True),
            ],
        )
    ],
)
lines = tree(app)
check(
    "a name with a quote and a newline stays one JSON string",
    any(line.strip().startswith('label "say \\"hi\\"\\nnow" ') for line in lines),
    lines,
)
check(
    "past the window inside its parent: clipped",
    any('"say' in line and line.endswith(" clipped") for line in lines)
    and any(line.startswith('  frame "Trash"') and "clipped" in line for line in lines),
    lines,
)
check(
    "past the window and outside a scroll pane: offscreen",
    any('"row 9"' in line and line.endswith(" offscreen") for line in lines),
    lines,
)
check(
    "a vanished object is skipped and counted",
    not any("Gone" in line for line in lines)
    and lines[-1].startswith("# 1 objects vanished while being read (first: Runtime"),
    lines,
)

a11y.MAX_NODES = 3
lines = tree(app)
check(
    "the walk stops at MAX_NODES",
    len([x for x in lines if not x.startswith("#")]) == 3
    and "# truncated at 3 nodes" in lines,
    lines,
)
a11y.MAX_NODES = 5000

# 400x400 white with a 2 px black stripe: sampled every 2nd pixel, still found
w = h = 400
px = bytearray(b"\xff" * (w * h * 3))
for row in range(h):
    for col in (101, 102):
        px[(row * w + col) * 3 : (row * w + col) * 3 + 3] = b"\0\0\0"
lines = tree(Node("label", "big", (0, 0, w, h)), (w, h), (w, h, bytes(px)))
check(
    "contrast is sampled on a large element and still finds the text",
    lines and lines[0].endswith("contrast 21.00:1 #000000 on #ffffff"),
    lines,
)

if failed:
    sys.exit(f"{len(failed)} check(s) failed")
