#!/bin/sh
# Runs transmission_done_test.py: the finished-torrent sorter that replaced the
# cobra repo's incron pipeline. Python stdlib only; no host, no Transmission.
#
#   tests/unit/transmission_done_test.sh
set -u

CDPATH=''
HERE=$(cd -- "$(dirname -- "$0")" && pwd)
exec python3 -I "$HERE/transmission_done_test.py"
