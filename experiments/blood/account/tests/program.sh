#!/bin/sh
# A stand-in for Mluva: `program.sh FOLDER ADDRESS` notes the address the sign-in came back with.
printf '%s' "$2" >"$1/returned.part" && mv "$1/returned.part" "$1/returned"
