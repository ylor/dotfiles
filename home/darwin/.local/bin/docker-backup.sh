#!/bin/sh
src="$HOME/Developer/stack"
dest="/Volumes/Void/backup"
log="$HOME/Library/Logs/User/homelab-backup/$(date +'%Y%m%d_%H%M%S').txt"

mkdir -p "$(dirname "$log")"

rsync \
    --archive \
    --delete \
    --update \
    --verbose \
    --exclude="node_modules" \
    --exclude="*.ipc" \
    --exclude="*.resume" \
    --exclude="*.stversions" \
    --exclude="MediaCover" \
    --log-file="$log" \
    --temp-dir="$TMPDIR" \
    "$src" \
    "$dest"
