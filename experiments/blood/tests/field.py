"""A test window with one text field; it writes the field's text to the given file on every change."""

import sys

import gi

gi.require_version("Gtk", "4.0")
from gi.repository import Gtk  # noqa: E402


def activate(app: Gtk.Application) -> None:
    """Shows the focused field."""
    window = Gtk.ApplicationWindow(application=app, title="Test field")
    view = Gtk.TextView(wrap_mode=Gtk.WrapMode.WORD, left_margin=12, top_margin=12)
    buffer = view.get_buffer()

    def save(_buffer: Gtk.TextBuffer) -> None:
        with open(sys.argv[1], "w", encoding="utf-8") as out:
            out.write(buffer.get_text(*buffer.get_bounds(), False))

    buffer.connect("changed", save)
    window.set_child(view)
    window.present()
    view.grab_focus()


app = Gtk.Application(application_id="com.mluva.BloodTestField")
app.connect("activate", activate)
app.run([])
