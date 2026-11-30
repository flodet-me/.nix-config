# A GTK 4 window with planted faults for ux-drive's desktop test
# (pkgs/ux-drive/desktop-test.nix): an icon-only button without a name, a
# button the keyboard cannot reach, a label that does not wrap (clipped in a
# small window). good.py is the same window fixed.
import sys

import gi

gi.require_version("Gtk", "4.0")
from gi.repository import Gio, Gtk  # noqa: E402


def activate(app):
    win = Gtk.ApplicationWindow(application=app, title="Trash")
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
    for side in ("top", "bottom", "start", "end"):
        getattr(box, f"set_margin_{side}")(12)
    box.append(
        Gtk.Label(
            label="Empty the trash? The files in it are deleted for good and cannot be restored.",
            xalign=0,
        )
    )
    buttons = Gtk.Box(spacing=6)
    buttons.append(Gtk.Button(icon_name="view-refresh-symbolic"))
    cancel = Gtk.Button(label="Cancel")
    cancel.set_focusable(False)
    cancel.connect("clicked", lambda _: app.quit())
    buttons.append(cancel)
    empty = Gtk.Button(label="Empty Trash")
    empty.add_css_class("destructive-action")
    empty.connect("clicked", lambda _: app.quit())
    buttons.append(empty)
    box.append(buttons)
    win.set_child(box)
    win.present()


app = Gtk.Application(application_id="org.example.UxBad")
quit_action = Gio.SimpleAction(name="quit")
quit_action.connect("activate", lambda *_: app.quit())
app.add_action(quit_action)
app.set_accels_for_action("app.quit", ["<Control>q"])
app.connect("activate", activate)
sys.exit(app.run(None))
