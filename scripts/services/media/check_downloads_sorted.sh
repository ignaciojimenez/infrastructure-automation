#!/bin/sh
# Alert when a finished download has not been sorted into the library.
#
#   check_downloads_sorted.sh <download_dir> [max_age_minutes]   (default 360)
#
# Looks at the outcome, not the mechanism: whatever sorts downloads, anything
# still sitting in download_dir after max_age has not been sorted. From 2025-09
# to 2026-11 the old incron trigger was dead (it never re-armed after booting
# before the drive mounted, and it listened for the wrong event) and 72 episodes
# piled up here with every service check green.
#
# Exit 0 when nothing is older than max_age; 1 when something is, or the
# directory is missing (an unmounted drive must not read as "all sorted").
set -u

dir=${1:?usage: $0 <download_dir> [max_age_minutes]}
max=${2:-360}

if [ ! -d "$dir" ]; then
    echo "❌ $dir does not exist (drive not mounted?)"
    exit 1
fi

stale=$(find "$dir" -mindepth 1 -maxdepth 1 -mmin +"$max" | wc -l | tr -d ' ')
if [ "$stale" -eq 0 ]; then
    echo "✅ nothing in $dir older than $max min"
    exit 0
fi

echo "❌ $stale download(s) in $dir unsorted for over $max min; see journalctl -u transmission-daemon. Oldest:"
# Oldest first; names only, at most five.
find "$dir" -mindepth 1 -maxdepth 1 -mmin +"$max" -exec ls -1dtr {} + | head -5 | sed 's#.*/#  #'
exit 1
