#!/bin/sh
# A stand-in for secret-tool: `keyring.sh FOLDER store|lookup|clear …`. It notes how it was called.
folder=$1; act=$2; shift
echo "$*" >>"$folder/calls"
[ -e "$folder/locked" ] && exit 1
case $act in
    store) cat >"$folder/secret" ;;
    lookup) cat "$folder/secret" 2>/dev/null ;;
    clear) rm -f "$folder/secret" ;;
esac
