#!/bin/sh
# What a host carries that a revert could leave behind, for
# tests/rig_loop.sh --revert-check (docs/ROLLBACK.md § 3).
#
#   rig_snapshot.sh take <out-file> <scripts_dir>   # ON THE TEST CONTAINER, as root
#   rig_snapshot.sh diff <before> <after>           # on the workbench
#
# `take` writes one sorted, tab-separated record per line,
# "<kind>\t<key>\t<value>":
#
#   file    <path>          <sha256>   regular files under /etc, /usr/local,
#   link    <path>          <target>   /opt and <scripts_dir>; links carry
#   dir     <path>          -          systemd enablement (/etc/systemd/system)
#   cron    <user>: <name>  <line>     crontab entries; <name> is the Ansible
#                                      cron name when there is one, else the line
#   pkg     <package>       <version>  installed packages
#   failed  <unit>          -          units systemd reports failed
#
# `diff` prints what <after> has that <before> does not, one line each:
# "added|changed|removed <kind> <key>". Empty output means the two match.
#
# Why these: they are what a role writes and Ansible never takes back once a
# task stops mentioning it (ROLLBACK.md, "What a revert does not undo"). What
# they cannot see: file mode and ownership, anything outside the paths above
# (/var/lib, /srv, the rest of the home directory, Docker volumes, service
# data), running processes, and a unit that is inactive without having failed.
#
# Left out, because a converge makes them without the change asking: Ansible's
# own backups (<file>.<pid>.<YYYY-MM-DD@HH:MM:SS>~, written by the revert when
# it restores a file) and __pycache__. Logs and state live outside the paths.
#
# Fails rather than writing a short snapshot, when a source cannot be read:
# a snapshot with no packages in it would make every comparison look clean.
#
# RIG_SNAPSHOT_ROOT prefixes every path read (not the ones written), for
# tests/unit/rig_revert_check_test.sh. Unset on a real container.

set -eu

TAB=$(printf '\t')
die() { printf 'rig_snapshot: %s\n' "$1" >&2; exit 1; }

take() {
    _out=$1
    _scripts=$2
    _r=${RIG_SNAPSHOT_ROOT:-}
    _tmp=$(mktemp -d)
    # shellcheck disable=SC2064  # expand now: _tmp is local to this call
    trap "rm -rf '$_tmp'" EXIT
    : > "$_tmp/records"

    # Ansible's backup suffix, and nothing wider: a hand-made `foo~` is still
    # something the change left.
    _bak='*.[0-9]*.[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]@[0-9][0-9]:[0-9][0-9]:[0-9][0-9]~'

    for _d in /etc /usr/local /opt "$_scripts"; do
        [ -n "$_d" ] && [ -d "$_r$_d" ] || continue
        find "$_r$_d" -xdev -name __pycache__ -prune -o -type d -print > "$_tmp/dirs" ||
            die "cannot walk $_d"
        find "$_r$_d" -xdev -name __pycache__ -prune -o -type f ! -name "$_bak" \
            -exec sha256sum {} + > "$_tmp/sums" || die "cannot hash every file under $_d"
        find "$_r$_d" -xdev -name __pycache__ -prune -o -type l -exec sh -c \
            'for l; do printf "%s\t%s\n" "$l" "$(readlink "$l")"; done' sh {} + > "$_tmp/links" ||
            die "cannot read the links under $_d"
        # sha256sum prints "<64 hex>  <path>"; the root prefix is cut so a
        # test's snapshot reads like a host's.
        awk -v r="$_r" '
            function strip(p) { return (r != "" && index(p, r) == 1) ? substr(p, length(r) + 1) : p }
            FILENAME ~ /dirs$/  { printf "dir\t%s\t-\n", strip($0); next }
            FILENAME ~ /sums$/  { printf "file\t%s\t%s\n", strip(substr($0, 67)), substr($0, 1, 64); next }
            FILENAME ~ /links$/ { i = index($0, "\t"); printf "link\t%s\t%s\n", strip(substr($0, 1, i - 1)), substr($0, i + 1) }
        ' "$_tmp/dirs" "$_tmp/sums" "$_tmp/links" >> "$_tmp/records"
    done
    grep -q "^file$TAB" "$_tmp/records" || die "no file found under /etc: wrong root?"

    # Crontabs, one record per entry. The spool is root-only on Debian, so
    # reading it as anyone else fails here rather than reporting no cron.
    _spool="$_r/var/spool/cron/crontabs"
    if [ -d "$_spool" ]; then
        ls "$_spool" > "$_tmp/users" 2>/dev/null || die "cannot list $_spool (not root?)"
        while IFS= read -r _u; do
            [ -f "$_spool/$_u" ] || continue
            [ -r "$_spool/$_u" ] || die "cannot read the crontab of $_u"
            awk -v u="$_u" '
                /^#Ansible: / { name = substr($0, 11); next }
                /^[[:space:]]*(#|$)/ { name = ""; next }
                { printf "cron\t%s: %s\t%s\n", u, (name != "" ? name : $0), $0; name = "" }
            ' "$_spool/$_u" >> "$_tmp/records"
        done < "$_tmp/users"
    fi

    command -v dpkg-query >/dev/null 2>&1 || die "no dpkg-query"
    # shellcheck disable=SC2016  # dpkg-query's own ${field} syntax
    dpkg-query -W -f '${db:Status-Status}\t${binary:Package}\t${Version}\n' > "$_tmp/dpkg" ||
        die "dpkg-query failed"
    awk -F '\t' '$1 == "installed" { printf "pkg\t%s\t%s\n", $2, $3 }' "$_tmp/dpkg" > "$_tmp/pkg"
    [ -s "$_tmp/pkg" ] || die "dpkg-query listed no installed package"
    cat "$_tmp/pkg" >> "$_tmp/records"

    command -v systemctl >/dev/null 2>&1 || die "no systemctl"
    systemctl list-units --state=failed --no-legend --plain --no-pager > "$_tmp/failed" ||
        die "systemctl list-units failed"
    awk 'NF { printf "failed\t%s\t-\n", $1 }' "$_tmp/failed" >> "$_tmp/records"

    LC_ALL=C sort -u "$_tmp/records" > "$_out.tmp"
    mv "$_out.tmp" "$_out"
}

# A snapshot without packages or files is a failed snapshot, not an empty
# host: comparing two of them would report a clean revert that was never
# looked at.
check_snapshot() {
    [ -r "$1" ] || die "no snapshot at $1"
    if ! grep -q "^pkg$TAB" "$1" || ! grep -q "^file$TAB" "$1"; then
        die "$1 has no package or no file records: not a snapshot of a host"
    fi
}

compare() {
    check_snapshot "$1"
    check_snapshot "$2"
    awk -F '\t' '
        NR == FNR { before[$1 FS $2] = $3; next }
        { k = $1 FS $2; seen[k] = 1
          if (!(k in before)) print "added " $1 " " $2
          else if (before[k] != $3) print "changed " $1 " " $2 }
        END { for (k in before) if (!(k in seen)) { split(k, p, FS); print "removed " p[1] " " p[2] } }
    ' "$1" "$2" | LC_ALL=C sort
}

case "${1:-}" in
    take) [ $# -eq 3 ] || die "usage: rig_snapshot.sh take <out-file> <scripts_dir>"; take "$2" "$3" ;;
    diff) [ $# -eq 3 ] || die "usage: rig_snapshot.sh diff <before> <after>"; compare "$2" "$3" ;;
    *) die "usage: rig_snapshot.sh take <out-file> <scripts_dir> | diff <before> <after>" ;;
esac
