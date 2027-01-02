#!/bin/sh
# A stand-in for a browser with a window of its own: `opener.sh FOLDER FLAG…`. It notes the address of `--app`, waits
# for one in FOLDER/redirect and opens it as Chromium does. With FOLDER/close the person closes the window.
folder=$1
for word; do case $word in --app=*) printf '%s' "${word#--app=}" >"$folder/opened" ;; esac; done
[ -e "$folder/close" ] && { sleep 2; exit 0; }
while [ ! -s "$folder/redirect" ]; do sleep 0.05; done
xdg-open "$(cat "$folder/redirect")"
sleep 60
