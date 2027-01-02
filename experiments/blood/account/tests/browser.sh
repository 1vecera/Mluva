#!/bin/sh
# A stand-in for the browser: `browser.sh FILE ADDRESS` writes the address down, but only after this program has ended,
# as a real one leaves the browser running behind it.
(sleep 0.3; printf '%s' "$2" >"$1.part" && mv "$1.part" "$1") >/dev/null 2>&1 &
