"""A window with an ordinary field and a password field; it writes both texts to the given file on every change.

A line `first`, `secret` or `type WORDS` on the input moves the keyboard or changes the ordinary field.
"""

import os
import sys

import gi

gi.require_version("Gtk", "4.0")
from gi.repository import GLib, Gtk  # noqa: E402


def activate(app: Gtk.Application) -> None:
    """Shows the two fields with the keyboard in the first."""
    window = Gtk.ApplicationWindow(application=app, title="Test fields", default_width=700, default_height=300)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
    first, secret = Gtk.Entry(), Gtk.PasswordEntry()

    def save(_entry: Gtk.Widget) -> None:
        with open(sys.argv[1], "w", encoding="utf-8") as out:
            out.write(f"first={first.get_text()}\nsecret={secret.get_text()}\n")

    def hear(source: int, _condition: GLib.IOCondition) -> bool:
        lines = os.read(source, 4096).decode().splitlines()
        for line in lines:
            if line.startswith("type "):
                first.set_text(line[5:])
                first.set_position(-1)
            else:
                {"first": first, "secret": secret}[line].grab_focus()
        return bool(lines)

    for entry in (first, secret):
        entry.connect("changed", save)
        box.append(entry)
    window.set_child(box)
    window.present()
    first.grab_focus()
    GLib.io_add_watch(0, GLib.IO_IN, hear)


app = Gtk.Application(application_id="com.mluva.BloodTestFields")
app.connect("activate", activate)
app.run([])
