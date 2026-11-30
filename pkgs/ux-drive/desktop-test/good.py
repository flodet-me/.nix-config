# bad.py fixed (pkgs/ux-drive/desktop-test.nix): the icon button has a name
# and a tooltip, every button takes keyboard focus, the label wraps.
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
            wrap=True,
        )
    )
    buttons = Gtk.Box(spacing=6)
    refresh = Gtk.Button(icon_name="view-refresh-symbolic", tooltip_text="Refresh")
    refresh.update_property([Gtk.AccessibleProperty.LABEL], ["Refresh"])
    buttons.append(refresh)
    cancel = Gtk.Button(label="Cancel")
    cancel.connect("clicked", lambda _: app.quit())
    buttons.append(cancel)
    empty = Gtk.Button(label="Empty Trash")
    empty.add_css_class("destructive-action")
    empty.connect("clicked", lambda _: app.quit())
    buttons.append(empty)
    box.append(buttons)
    win.set_child(box)
    win.present()


app = Gtk.Application(application_id="org.example.UxGood")
quit_action = Gio.SimpleAction(name="quit")
quit_action.connect("activate", lambda *_: app.quit())
app.add_action(quit_action)
app.set_accels_for_action("app.quit", ["<Control>q"])
app.connect("activate", activate)
sys.exit(app.run(None))
