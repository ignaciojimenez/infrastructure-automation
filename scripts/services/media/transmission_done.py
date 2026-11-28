#!/usr/bin/env python3
"""Sort a finished torrent into the media library, then drop it from Transmission.

    transmission_done.py                 # as Transmission's script-torrent-done
    transmission_done.py --backlog       # sort everything already in download_dir
    transmission_done.py --backlog --dry-run [--no-rpc]   # print the plan only

Run by transmission-daemon once per finished torrent, after it has moved the
files from incomplete-dir to download-dir (3.00: torrent.c calls the script
after tr_torrentSetLocation). It reads TR_TORRENT_ID, TR_TORRENT_DIR and
TR_TORRENT_NAME from the environment.

Episodes (S01E02, 1x02) go to <series_dir>/<Show>/Season <n>/, films to
<movies_dir>/, subtitles follow whichever their name matches. Plex reads these
names itself, so no metadata lookup is needed. Other files (samples, .nfo, .txt)
are deleted with the torrent's folder.

The torrent is removed from Transmission (data kept) BEFORE its files move, so
the daemon never seeds from a path that is gone. If that removal fails, nothing
is moved: the files stay in download_dir, where check_downloads_sorted.sh pages
on them. Replaces the cobra repo's incron + rename.py + tvnamer pipeline, which
had stopped working by 2025-09 (docs/archive/DONE.md).

Config: a JSON file (default /etc/transmission-daemon/done.json) with
download_dir, movies_dir, series_dir, rpc_url, rpc_username, rpc_password.
"""

import argparse
import base64
import json
import os
import re
import shutil
import sys
import urllib.error
import urllib.request

CONFIG = "/etc/transmission-daemon/done.json"
VIDEO = {".mkv", ".mp4", ".avi", ".m4v", ".mov", ".mpg", ".mpeg", ".vob", ".iso", ".ts", ".wmv"}
SUBS = {".srt", ".sub", ".ass", ".ssa", ".idx"}

# S01E02, s1e2, S01EP02; or 1x02. The NxNN form needs a word boundary on both
# sides, so a resolution such as 1920x1080 does not read as season 20.
EPISODE = re.compile(r"[sS](\d{1,2})[ ._-]?(?:[eE][pP]?)(\d{1,3})|\b(\d{1,2})x(\d{2,3})\b")
# A leading release-site tag: "www.UIndex.org    -    ", "[ Torrent911.me ] ", "[EZTV] ".
SITE_PREFIX = re.compile(r"^\s*(?:\[[^\]]*\]\s*|(?:www\.)?[\w-]+\.(?:org|to|com|me|net|cc|io)\s*-\s*)+", re.I)
SAMPLE = re.compile(r"(?:^|[\W_])sample(?:[\W_]|$)", re.I)


def log(msg):
    print("transmission-done: " + msg, flush=True)


def episode_of(name):
    """(show, season) for an episode file name, or None for anything else."""
    m = EPISODE.search(name)
    if not m:
        return None
    season = int(m.group(1) or m.group(3))
    show = SITE_PREFIX.sub("", name[: m.start()])
    show = re.sub(r"[._]+", " ", show)
    show = re.sub(r"[\s\-–]+$", "", show)
    show = re.sub(r"\s+", " ", show).strip()
    if not show:
        return None
    return show, season


def destination(path, cfg):
    """Where a file belongs, or None if it is not media and should be deleted."""
    name = os.path.basename(path)
    ext = os.path.splitext(name)[1].lower()
    if ext not in VIDEO and ext not in SUBS:
        return None
    if ext in VIDEO and SAMPLE.search(os.path.splitext(name)[0]):
        return None
    ep = episode_of(name)
    if ep:
        show, season = ep
        return os.path.join(cfg["series_dir"], show, "Season %d" % season, name)
    return os.path.join(cfg["movies_dir"], name)


def free_name(dest):
    """dest, or dest with " (n)" before the extension if it already exists."""
    if not os.path.exists(dest):
        return dest
    stem, ext = os.path.splitext(dest)
    n = 1
    while os.path.exists("%s (%d)%s" % (stem, n, ext)):
        n += 1
    return "%s (%d)%s" % (stem, n, ext)


def plan(path, cfg):
    """[(src, dest-or-None)] for every file under path (a file or a folder)."""
    if os.path.isfile(path):
        return [(path, destination(path, cfg))]
    moves = []
    for root, dirs, files in os.walk(path):
        dirs.sort()
        for f in sorted(files):
            src = os.path.join(root, f)
            moves.append((src, destination(src, cfg)))
    return moves


def inside(path, directory):
    path, directory = os.path.realpath(path), os.path.realpath(directory)
    return os.path.commonpath([path, directory]) == directory and path != directory


def sort_path(path, cfg, dry_run=False):
    """Move the media under path into the library and delete what is left."""
    if not inside(path, cfg["download_dir"]):
        raise ValueError("refusing a path outside download_dir: %s" % path)
    for src, dest in plan(path, cfg):
        if dest is None:
            log("discard %s" % src)
            continue
        if not dry_run:
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            dest = free_name(dest)
            shutil.move(src, dest)
        log("move %s -> %s" % (src, dest))
    if dry_run:
        return
    # Media has moved out; what remains is the leftovers the old pipeline deleted.
    if os.path.isdir(path):
        shutil.rmtree(path)
    elif os.path.exists(path):
        os.remove(path)


class Rpc:
    """The smallest Transmission RPC client: basic auth plus the session-id dance."""

    def __init__(self, cfg):
        self.url = cfg["rpc_url"]
        token = "%s:%s" % (cfg["rpc_username"], cfg["rpc_password"])
        self.auth = "Basic " + base64.b64encode(token.encode()).decode()
        self.session = ""

    def call(self, method, arguments):
        body = json.dumps({"method": method, "arguments": arguments}).encode()
        for _ in range(2):
            req = urllib.request.Request(self.url, data=body, method="POST")
            req.add_header("Authorization", self.auth)
            req.add_header("X-Transmission-Session-Id", self.session)
            req.add_header("Content-Type", "application/json")
            try:
                with urllib.request.urlopen(req, timeout=30) as resp:
                    reply = json.load(resp)
            except urllib.error.HTTPError as e:
                e.close()
                if e.code == 409:
                    self.session = e.headers.get("X-Transmission-Session-Id", "")
                    continue
                raise RuntimeError("RPC %s: HTTP %d" % (method, e.code)) from None
            if reply.get("result") != "success":
                raise RuntimeError("RPC %s: %s" % (method, reply.get("result")))
            return reply.get("arguments", {})
        raise RuntimeError("RPC %s: no session id after 409" % method)

    def remove(self, torrent_id):
        self.call("torrent-remove", {"ids": [torrent_id], "delete-local-data": False})


def on_done(cfg, rpc, env):
    torrent_id = int(env["TR_TORRENT_ID"])
    tdir, name = env["TR_TORRENT_DIR"], env["TR_TORRENT_NAME"]
    if os.path.realpath(tdir) != os.path.realpath(cfg["download_dir"]):
        log("torrent %d finished in %s, not download_dir; left alone" % (torrent_id, tdir))
        return
    rpc.remove(torrent_id)
    log("removed torrent %d (%s) from Transmission" % (torrent_id, name))
    sort_path(os.path.join(tdir, name), cfg)


def backlog(cfg, rpc, dry_run):
    """Sort every entry already in download_dir, removing its torrent first."""
    by_name = {}
    if rpc is not None:
        torrents = rpc.call("torrent-get", {"fields": ["id", "name", "downloadDir", "percentDone"]})
        for t in torrents.get("torrents", []):
            if os.path.realpath(t["downloadDir"]) == os.path.realpath(cfg["download_dir"]):
                by_name[t["name"]] = t
    failures = 0
    for entry in sorted(os.listdir(cfg["download_dir"])):
        path = os.path.join(cfg["download_dir"], entry)
        t = by_name.get(entry)
        try:
            if t is not None and t["percentDone"] < 1:
                log("skip %s: still downloading" % entry)
                continue
            if t is not None and not dry_run:
                rpc.remove(t["id"])
                log("removed torrent %d (%s) from Transmission" % (t["id"], entry))
            sort_path(path, cfg, dry_run=dry_run)
        except Exception as e:  # one bad entry must not stop the rest
            failures += 1
            log("FAILED %s: %s" % (entry, e))
    return failures


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--config", default=CONFIG)
    ap.add_argument("--backlog", action="store_true", help="sort everything already in download_dir")
    ap.add_argument("--dry-run", action="store_true", help="print the plan, change nothing")
    ap.add_argument("--no-rpc", action="store_true", help="with --dry-run: do not ask Transmission")
    args = ap.parse_args(argv)
    if args.no_rpc and not args.dry_run:
        ap.error("--no-rpc only makes sense with --dry-run")

    with open(args.config) as f:
        cfg = json.load(f)
    rpc = None if args.no_rpc else Rpc(cfg)

    try:
        if args.backlog:
            return 1 if backlog(cfg, rpc, args.dry_run) else 0
        on_done(cfg, rpc, os.environ)
        return 0
    except Exception as e:
        log("FAILED: %s" % e)
        return 1


if __name__ == "__main__":
    sys.exit(main())
