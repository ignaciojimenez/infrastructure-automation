"""Tests for scripts/services/media/transmission_done.py (run by transmission_done_test.sh).

Names are the real ones found in cobra's download folder on 2026-11-28, where
72 episodes had waited since 2025-09 because nothing sorted them. A fake RPC
server stands in for Transmission and records the calls it gets.
"""

import base64
import importlib.util
import json
import os
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
spec = importlib.util.spec_from_file_location(
    "transmission_done", os.path.join(ROOT, "scripts/services/media/transmission_done.py"))
td = importlib.util.module_from_spec(spec)
spec.loader.exec_module(td)


class FakeTransmission(BaseHTTPRequestHandler):
    calls = []          # (method, arguments)
    torrents = []
    fail_with = None    # HTTP status to answer every call with
    session = "sess-1"

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.fail_with:
            self.send_response(self.fail_with)
            self.end_headers()
            return
        if self.headers.get("X-Transmission-Session-Id") != self.session:
            self.send_response(409)
            self.send_header("X-Transmission-Session-Id", self.session)
            self.end_headers()
            return
        expected = "Basic " + base64.b64encode(b"admin:pw").decode()
        if self.headers.get("Authorization") != expected:
            self.send_response(401)
            self.end_headers()
            return
        FakeTransmission.calls.append((body["method"], body["arguments"]))
        args = {"torrents": FakeTransmission.torrents} if body["method"] == "torrent-get" else {}
        out = json.dumps({"result": "success", "arguments": args}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def log_message(self, *a):
        pass


class Base(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = HTTPServer(("127.0.0.1", 0), FakeTransmission)
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()

    def setUp(self):
        FakeTransmission.calls, FakeTransmission.torrents, FakeTransmission.fail_with = [], [], None
        self.tmp = tempfile.TemporaryDirectory()
        base = self.tmp.name
        self.cfg = {
            "download_dir": os.path.join(base, "ready"),
            "movies_dir": os.path.join(base, "Peliculas_pending"),
            "series_dir": os.path.join(base, "Series_pending"),
            "rpc_url": "http://127.0.0.1:%d/transmission/rpc" % self.server.server_port,
            "rpc_username": "admin",
            "rpc_password": "pw",
        }
        os.makedirs(self.cfg["download_dir"])
        self.config = os.path.join(base, "done.json")
        with open(self.config, "w") as f:
            json.dump(self.cfg, f)
        self.out = []
        self._print = td.print if hasattr(td, "print") else None
        td.log = self.out.append

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, rel, data=b"x"):
        path = os.path.join(self.cfg["download_dir"], rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)
        return path

    def series(self, *parts):
        return os.path.join(self.cfg["series_dir"], *parts)

    def done(self, torrent_id, name, tdir=None):
        env = {"TR_TORRENT_ID": str(torrent_id), "TR_TORRENT_NAME": name,
               "TR_TORRENT_DIR": tdir or self.cfg["download_dir"]}
        old = dict(os.environ)
        os.environ.update(env)
        try:
            return td.main(["--config", self.config])
        finally:
            os.environ.clear()
            os.environ.update(old)


class Parsing(unittest.TestCase):
    def test_real_episode_names(self):
        cases = {
            "Homeland S06E06 The Return 720p WEB-DL DD5 1 H 264-NTb.mkv": ("Homeland", 6),
            "www.UIndex.org    -    Homeland S01E03 Clean Skin 720p WEB-DL DD5 1 h 264-NTb.mkv": ("Homeland", 1),
            "Slow Horses S05E06 Scars 720p ATVP WEB-DL DDP5 1 Atmos H 264-FLUX[EZTVx.to].mkv": ("Slow Horses", 5),
            "Foundation.2021.S03E10.720p.WEB.H264-JFF.mkv": ("Foundation 2021", 3),
            "Ramy (2019) - S01E04 - Strawberries (1080p HULU WEB-DL x265 Silence).mkv": ("Ramy (2019)", 1),
            "sherlock.4x02.the.lying.detective.mkv": ("sherlock", 4),
        }
        for name, want in cases.items():
            self.assertEqual(td.episode_of(name), want, name)

    def test_films_are_not_episodes(self):
        for name in [
            "Hidden.Figures.2016.PROPER.1080p.BluRay.H264.AAC-LAMA.mp4",
            "THX.1138.1971.1080p.BluRay.x264.AAC5.1-[YTS.MX].mp4",
            "Some.Film.2020.1920x1080.x265.mkv",
            "[ Torrent911.me ] l.envol.2022.french.1080p.web.h264-seight.mkv",
        ]:
            self.assertIsNone(td.episode_of(name), name)

    def test_destinations(self):
        cfg = {"movies_dir": "/M", "series_dir": "/S"}
        self.assertEqual(td.destination("/r/x/Homeland S08E01 Deception.mkv", cfg),
                         "/S/Homeland/Season 8/Homeland S08E01 Deception.mkv")
        self.assertEqual(td.destination("/r/Under.the.Skin.2013.1080p.mp4", cfg), "/M/Under.the.Skin.2013.1080p.mp4")
        self.assertEqual(td.destination("/r/Under.the.Skin.2013.1080p.srt", cfg), "/M/Under.the.Skin.2013.1080p.srt")
        self.assertIsNone(td.destination("/r/x/Torrent Downloaded From UIndex.org .txt", cfg))
        self.assertIsNone(td.destination("/r/x/release.nfo", cfg))
        self.assertIsNone(td.destination("/r/x/Some.Film.2020.sample.mkv", cfg))


class OnDone(Base):
    def test_episode_folder_is_sorted_and_torrent_removed_first(self):
        name = "www.UIndex.org    -    Homeland S06E06 The Return 720p WEB-DL DD5 1 H 264-NTb"
        self.put(name + "/Homeland S06E06 The Return 720p WEB-DL DD5 1 H 264-NTb.mkv")
        self.put(name + "/Torrent Downloaded From     UIndex.org      .txt")
        self.put(name + "/Homeland S06E06 The Return 720p WEB-DL DD5 1 H 264-NTb.nfo")
        self.assertEqual(self.done(7, name), 0)
        self.assertEqual(FakeTransmission.calls, [("torrent-remove", {"ids": [7], "delete-local-data": False})])
        self.assertTrue(os.path.isfile(self.series(
            "Homeland", "Season 6", "Homeland S06E06 The Return 720p WEB-DL DD5 1 H 264-NTb.mkv")))
        self.assertEqual(os.listdir(self.cfg["download_dir"]), [], "leftovers deleted")

    def test_single_file_film(self):
        name = "Hidden.Figures.2016.PROPER.1080p.BluRay.H264.AAC-LAMA.mp4"
        self.put(name, b"film")
        self.assertEqual(self.done(3, name), 0)
        with open(os.path.join(self.cfg["movies_dir"], name), "rb") as f:
            self.assertEqual(f.read(), b"film")

    def test_rpc_refusal_moves_nothing(self):
        name = "Slow Horses S05E06 Scars 720p ATVP WEB-DL DDP5 1 Atmos H 264-FLUX[EZTVx.to].mkv"
        src = self.put(name)
        FakeTransmission.fail_with = 401
        self.assertEqual(self.done(9, name), 1)
        self.assertTrue(os.path.isfile(src), "file stays where the check will see it")
        self.assertFalse(os.path.exists(self.cfg["series_dir"]))
        self.assertTrue(any("FAILED" in line and "401" in line for line in self.out), self.out)

    def test_wrong_password_moves_nothing(self):
        self.cfg["rpc_password"] = "wrong"
        with open(self.config, "w") as f:
            json.dump(self.cfg, f)
        src = self.put("Some.Film.2020.mkv")
        self.assertEqual(self.done(1, "Some.Film.2020.mkv"), 1)
        self.assertTrue(os.path.isfile(src))

    def test_torrent_outside_download_dir_is_left_alone(self):
        other = os.path.join(self.tmp.name, "elsewhere")
        os.makedirs(other)
        open(os.path.join(other, "Film.2020.mkv"), "w").close()
        self.assertEqual(self.done(2, "Film.2020.mkv", tdir=other), 0)
        self.assertEqual(FakeTransmission.calls, [])
        self.assertTrue(os.path.isfile(os.path.join(other, "Film.2020.mkv")))

    def test_name_escaping_download_dir_is_refused(self):
        self.assertEqual(self.done(4, "../../etc"), 1)
        self.assertTrue(any("outside download_dir" in line for line in self.out), self.out)

    def test_existing_destination_is_not_overwritten(self):
        os.makedirs(self.cfg["movies_dir"])
        with open(os.path.join(self.cfg["movies_dir"], "Film.2020.mkv"), "wb") as f:
            f.write(b"old")
        self.put("Film.2020.mkv", b"new")
        self.assertEqual(self.done(5, "Film.2020.mkv"), 0)
        with open(os.path.join(self.cfg["movies_dir"], "Film.2020.mkv"), "rb") as f:
            self.assertEqual(f.read(), b"old")
        with open(os.path.join(self.cfg["movies_dir"], "Film.2020 (1).mkv"), "rb") as f:
            self.assertEqual(f.read(), b"new")


class Backlog(Base):
    def test_backlog_removes_finished_torrents_and_sorts_orphans(self):
        self.put("A Show S01E01/A Show S01E01.mkv")
        self.put("Orphan.Film.1999.mkv")
        FakeTransmission.torrents = [
            {"id": 11, "name": "A Show S01E01", "downloadDir": self.cfg["download_dir"], "percentDone": 1},
            {"id": 12, "name": "Elsewhere", "downloadDir": "/other", "percentDone": 1},
        ]
        self.assertEqual(td.main(["--config", self.config, "--backlog"]), 0)
        self.assertIn(("torrent-remove", {"ids": [11], "delete-local-data": False}), FakeTransmission.calls)
        self.assertNotIn(12, [c[1].get("ids", [None])[0] for c in FakeTransmission.calls])
        self.assertTrue(os.path.isfile(self.series("A Show", "Season 1", "A Show S01E01.mkv")))
        self.assertTrue(os.path.isfile(os.path.join(self.cfg["movies_dir"], "Orphan.Film.1999.mkv")))
        self.assertEqual(os.listdir(self.cfg["download_dir"]), [])

    def test_dry_run_changes_nothing(self):
        src = self.put("A Show S01E01/A Show S01E01.mkv")
        FakeTransmission.torrents = [
            {"id": 11, "name": "A Show S01E01", "downloadDir": self.cfg["download_dir"], "percentDone": 1}]
        self.assertEqual(td.main(["--config", self.config, "--backlog", "--dry-run"]), 0)
        self.assertTrue(os.path.isfile(src))
        self.assertEqual([c[0] for c in FakeTransmission.calls], ["torrent-get"])
        self.assertTrue(any("move" in line and "Season 1" in line for line in self.out), self.out)


if __name__ == "__main__":
    unittest.main(verbosity=1)
