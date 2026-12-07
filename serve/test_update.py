"""serve/test_update.py - About > Updates: the version compare, the release summary, which folders may update themselves,
and the update itself (a fast-forward to the release's tag, then the server's exit for maya.py) - against a throwaway
git "origin" with two releases, nothing from the network.

    python -m unittest serve.test_update -v
"""
from __future__ import annotations

import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.error
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from serve import update as U  # noqa: E402

HAVE_GIT = shutil.which("git") is not None

FORK = "someone/project-maya-arm64"          # a fork that builds Maya for a platform upstream does not


def release(version, body="**Something new.**"):
    """GitHub's answer for one release, in the shape the page reads it."""
    return {"tag_name": f"v{version}", "html_url": f"https://github.com/x/tag/v{version}", "body": body,
            "published_at": "2026-01-01T00:00:00Z", "prerelease": False}


def http_error(code):
    # a body of its own, and closed on the spot: the check drops an HTTPError it has read, and an open one would
    # surface as a ResourceWarning from the garbage collector rather than in the test
    e = urllib.error.HTTPError("https://api.github.com/repos/x/releases/latest", code, "no", None, io.BytesIO(b"{}"))
    e.close()
    return e


def not_found():
    return http_error(404)                    # a repository with no published, non-draft release answers this way


def github_api(table):
    """A stand-in for GitHub: (asked, urlopen), answering each request from table - a payload to hand back, or the
    exception to raise - by the part of the URL after /repos/, first match wins."""
    asked = []

    def urlopen(req, timeout=None):
        path = req.full_url.split("/repos/", 1)[1]
        for key, answer in table.items():
            if path.startswith(key):
                asked.append(path)
                if isinstance(answer, Exception):
                    raise answer
                r = mock.MagicMock()
                r.__enter__.return_value = r
                r.read.return_value = json.dumps(answer).encode("utf-8")
                return r
        raise AssertionError(f"the check asked something unplanned: {path}")

    return asked, urlopen


def sh(cwd, *args):
    subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "init.defaultBranch=main", *args],
                   cwd=cwd, check=True, capture_output=True)


class Pieces(unittest.TestCase):
    def test_versions(self):
        self.assertEqual(U.vtuple("v1.0.18"), (1, 0, 18))
        self.assertEqual(U.vtuple("1.0.9"), (1, 0, 9))
        self.assertGreater(U.vtuple("v1.0.10"), U.vtuple("1.0.9"))     # numbers, not text
        self.assertIsNone(U.vtuple("--upload-pack=x"))                  # never handed to git
        self.assertIsNone(U.vtuple(None))

    def test_a_fork_build_of_a_version_is_still_that_version(self):
        self.assertEqual(U.vtuple("v1.1.81-arm64"), (1, 1, 81))       # the suffix is not part of the ordering
        self.assertEqual(U.build_of("v1.1.81-arm64"), "-arm64")
        self.assertEqual(U.build_of("v1.1.81"), "")
        self.assertGreater(U.vtuple("v1.1.81"), U.vtuple("v1.1.74-arm64"))
        self.assertIsNone(U.vtuple("--upload-pack=x"))                # still not a version, still never handed to git
        self.assertIsNone(U.vtuple("v1.1.81; rm -rf"))

    def test_a_build_is_not_newer_than_the_version_it_builds(self):
        u = U.Updater("1.1.81")                                       # this folder already runs the ARM build
        u.latest = {"version": "1.1.81-arm64", "tag": "v1.1.81-arm64"}
        self.assertFalse(u.newer())                                   # so: no nagging, and no update to take

    def test_upstream_ahead_of_the_build_is_news_not_an_update(self):
        u = U.Updater("1.1.81")
        u.latest = {"version": "1.1.81-arm64", "tag": "v1.1.81-arm64", "repo": "someone/project-maya"}
        u.upstream = {"version": "1.1.83", "tag": "v1.1.83", "url": "https://github.com/mw00/project-maya"}
        info = u.info()
        self.assertFalse(info["newer"])                               # the page offers nothing it can't install
        self.assertEqual(info["waiting"]["version"], "1.1.83")        # ... and says why
        self.assertIn("v1.1.81-arm64", info["by_hand"])               # the by-hand step names the build's own tag
        u.upstream = None
        self.assertIsNone(u.info()["waiting"])                        # no upstream news asked for: nothing to say

    def test_upstream_catching_up_to_what_the_folder_runs_is_not_news(self):
        # this folder is the 1.1.86 port, before its own tag is published: the fork's newest release is two old
        u = U.Updater("1.1.86")
        u.latest = {"version": "1.1.81-arm64", "tag": "v1.1.81-arm64", "repo": FORK}
        u.upstream = {"version": "1.1.86", "tag": "v1.1.86", "url": "https://github.com/mw00/project-maya"}
        self.assertIsNone(u.info()["waiting"])          # upstream passed the fork's older build, not this folder
        u.current = "1.1.84"                            # the same two releases, on a checkout that is behind
        self.assertEqual(u.info()["waiting"]["version"], "1.1.86")
        u.current = "1.1.87"                            # and a folder ahead of upstream hears nothing either
        self.assertIsNone(u.info()["waiting"])

    def test_summary_is_the_first_sentence(self):
        notes = "**Maya-L is out: the closest to FP8.**\nUpdate: `git pull`\n\n## What's new\n- a"
        self.assertEqual(U.summary(notes), "Maya-L is out: the closest to FP8.")
        self.assertEqual(U.summary("## What's new\n- only a list"), "- only a list")

    def test_newer(self):
        u = U.Updater("1.0.17", root=Path(tempfile.gettempdir()) / "maya-no-such-checkout")   # (no git: VERSION decides)
        u.latest = {"version": "1.0.18", "tag": "v1.0.18"}
        self.assertTrue(u.newer())
        u.latest = {"version": "1.0.17", "tag": "v1.0.17"}
        self.assertFalse(u.newer())

    def test_github_unreachable_is_said_and_retried_later(self):
        u = U.Updater("1.0.17")
        with mock.patch.object(U, "origin_repo", return_value=U.REPO), \
                mock.patch.object(U.urllib.request, "urlopen", side_effect=OSError("offline")):
            info = u.check()
        self.assertIn("GitHub could not be reached", info["error"])
        self.assertFalse(info["newer"])
        with mock.patch.object(U.urllib.request, "urlopen") as again:
            u.check()                                   # within the retry pause: not asked again
            again.assert_not_called()

    def test_version_file_is_the_changelog_s_release(self):
        """The server's version is the VERSION file: a release whose file stayed at the one before (v1.1.86's) was
        offered as an update for ever.  The changelog's newest entry and the file name the same release."""
        root = Path(U.__file__).resolve().parents[1]
        top = re.search(r"^## v(\d+\.\d+\.\d+)\b", (root / "CHANGELOG.md").read_text(encoding="utf-8"), re.M)
        self.assertIsNotNone(top)
        self.assertEqual((root / "VERSION").read_text(encoding="utf-8").strip(), top.group(1))

    def test_check_off(self):
        with mock.patch.dict(os.environ, {"MAYA_UPDATE_CHECK": "0"}), \
                mock.patch.object(U.urllib.request, "urlopen") as net:
            self.assertFalse(U.Updater("1.0.17").check(force=True)["enabled"])
            net.assert_not_called()

    # ---------------------------------------------------------------- the two questions, asked apart
    # The row the page exists for on a fork is "did upstream move?" - and the three ways a fork's own side has no
    # answer (no release yet, a build kept as a pre-release, a git origin that isn't GitHub) must not take it with them.

    def test_a_fork_that_published_nothing_is_said_plainly_and_upstream_is_still_read(self):
        asked, net = github_api({f"{FORK}/releases/latest": not_found(),          # the fork: no release at all
                                 f"{FORK}/releases?per_page=1": [],
                                 f"{U.REPO}/releases/latest": release("1.1.86")})
        with mock.patch.object(U, "origin_repo", return_value=FORK), \
                mock.patch.object(U.urllib.request, "urlopen", side_effect=net):
            info = U.Updater("1.1.84").check(force=True)
        self.assertIsNone(info["latest"])                                          # nothing of its own to offer
        self.assertIn("no published release", info["error"])                       # said as itself, not as "offline"
        self.assertEqual(info["waiting"]["version"], "1.1.86")                     # and upstream's news still arrives
        self.assertIn(f"{U.REPO}/releases/latest", asked)

    def test_a_build_held_back_as_a_prerelease_is_still_found(self):
        rel = release("1.1.86-arm64")
        rel["prerelease"] = True
        asked, net = github_api({f"{FORK}/releases/latest": not_found(),          # /releases/latest hides pre-releases
                                 f"{FORK}/releases?per_page=1": [rel],
                                 f"{U.REPO}/releases/latest": release("1.1.86")})
        with mock.patch.object(U, "origin_repo", return_value=FORK), \
                mock.patch.object(U.urllib.request, "urlopen", side_effect=net):
            info = U.Updater("1.1.84").check(force=True)
        self.assertEqual(info["latest"]["version"], "1.1.86-arm64")
        self.assertTrue(info["latest"]["prerelease"])                              # so the page can say so too
        self.assertTrue(info["newer"])
        self.assertIsNone(info["error"])
        self.assertIsNone(info["waiting"])                                         # an update to take outranks the news

    def test_an_origin_that_is_not_github_is_said_rather_than_guessed_at(self):
        """A clone of a clone: its git origin is a folder on this PC.  Reading upstream's releases as if they were
        this folder's own would offer an update it cannot install - and used to take the news row with it."""
        asked, net = github_api({f"{U.REPO}/releases/latest": release("1.1.86")})
        with mock.patch.object(U, "origin_repo", return_value=None), \
                mock.patch.object(U.urllib.request, "urlopen", side_effect=net):
            info = U.Updater("1.1.84").check(force=True)
        self.assertIn("not a GitHub repository", info["error"])
        self.assertIsNone(info["latest"])                                          # no update offered from a guess
        self.assertEqual(info["waiting"]["version"], "1.1.86")                     # ... and the news still shows
        self.assertEqual(asked, [f"{U.REPO}/releases/latest"])                     # asked once: there was nothing else to ask

    def test_a_rate_limited_check_still_shows_what_upstream_has(self):
        asked, net = github_api({f"{FORK}/releases/latest": http_error(403),
                                 f"{FORK}/releases?per_page=1": http_error(403),
                                 f"{U.REPO}/releases/latest": release("1.1.86")})
        u = U.Updater("1.1.84")
        with mock.patch.object(U, "origin_repo", return_value=FORK), \
                mock.patch.object(U.urllib.request, "urlopen", side_effect=net):
            info = u.check(force=True)
        self.assertIn("could not be reached", info["error"])                       # the fork's side: honest
        self.assertEqual(info["waiting"]["version"], "1.1.86")                     # the news: unaffected
        self.assertGreater(u.next_check - u.checked, 3600)                         # a half-answer is settled: no hammering


@unittest.skipUnless(HAVE_GIT, "git is not installed")
class Updating(unittest.TestCase):
    """An origin with v1.0.0 and v1.0.1, a clone at v1.0.0, and the server's side of the update."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        src = self.tmp / "src"
        src.mkdir()
        sh(src, "init")
        (src / "VERSION").write_text("1.0.0\n")
        sh(src, "add", "VERSION")
        sh(src, "commit", "-m", "1.0.0")
        sh(src, "tag", "-a", "v1.0.0", "-m", "v1.0.0")
        sh(self.tmp, "clone", "-q", str(src), "clone")
        (src / "VERSION").write_text("1.0.1\n")
        sh(src, "commit", "-am", "1.0.1")
        sh(src, "tag", "-a", "v1.0.1", "-m", "v1.0.1")
        self.clone = self.tmp / "clone"
        self.src = src
        self.u = U.Updater("1.0.0", root=self.clone)
        self.u.latest = {"version": "1.0.1", "tag": "v1.0.1", "url": None, "summary": ""}
        self.env = mock.patch.dict(os.environ, {U.SUPERVISED: "1"})
        self.env.start()

    def tearDown(self):
        self.env.stop()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def svc(self):
        s = mock.Mock()
        s.fifo = threading.Lock()
        return s

    def run_update(self):
        svc = self.svc()
        with mock.patch.object(U.os, "_exit") as ex:
            self.u.start(svc)
            self.u.thread.join(60)
        return svc, ex

    def test_update_moves_to_the_tag_and_ends_for_maya_py(self):
        info = self.u.info()
        self.assertTrue(info["can_update"], info["blocker"])
        svc, ex = self.run_update()
        self.assertEqual((self.clone / "VERSION").read_text().strip(), "1.0.1")
        svc.close_for_restart.assert_called_once()
        ex.assert_called_once_with(U.UPDATE_EXIT)

    def test_a_release_this_folder_already_holds_is_not_offered(self):
        """v1.1.86: the tag's VERSION file still said 1.1.85, so after the update the page offered v1.1.86 again, and
        every click was a model reload.  A folder at the release's tag (or past it) has nothing to update to."""
        sh(self.clone, "fetch", "-q", "--tags", "origin")
        self.assertTrue(self.u.info()["newer"])                 # the tag is known, HEAD is before it: offered
        sh(self.clone, "merge", "-q", "--ff-only", "refs/tags/v1.0.1")
        u = U.Updater("1.0.0", root=self.clone)                 # (started again; the version file left behind)
        u.latest = dict(self.u.latest)
        info = u.info()
        self.assertFalse(info["newer"])
        self.assertFalse(info["can_update"])
        with self.assertRaisesRegex(ValueError, "latest version"):
            u.start(self.svc())
        sh(self.clone, "commit", "-q", "--allow-empty", "-m", "past the release")
        u = U.Updater("1.0.0", root=self.clone)
        u.latest = dict(self.u.latest)
        self.assertFalse(u.info()["newer"])
    def test_a_build_tag_fast_forwards_like_the_release_it_builds(self):
        sh(self.src, "tag", "-a", "v1.0.1-arm64", "-m", "the same release, built for one platform")
        self.u.latest = {"version": "1.0.1-arm64", "tag": "v1.0.1-arm64", "url": None, "summary": ""}
        info = self.u.info()
        self.assertTrue(info["can_update"], info["blocker"])
        self.assertIn("v1.0.1-arm64", info["by_hand"])
        svc, ex = self.run_update()
        self.assertEqual((self.clone / "VERSION").read_text().strip(), "1.0.1")
        ex.assert_called_once_with(U.UPDATE_EXIT)

    def test_local_changes_block_it(self):
        (self.clone / "VERSION").write_text("mine\n")
        info = self.u.info()
        self.assertFalse(info["can_update"])
        self.assertIn("changed by hand", info["blocker"])
        with self.assertRaises(ValueError):
            self.u.start(self.svc())

    def test_not_started_by_maya_sh(self):
        del os.environ[U.SUPERVISED]
        self.assertIn("setup.sh", self.u.info()["blocker"])

    def test_not_a_checkout(self):
        shutil.rmtree(self.clone / ".git", onerror=lambda f, p, e: (os.chmod(p, 0o700), f(p)))
        self.assertIn("not a git checkout", self.u.info()["blocker"])
        self.assertIn("download", self.u.info()["by_hand"])

    def test_a_diverged_folder_fails_and_keeps_serving(self):
        sh(self.clone, "commit", "--allow-empty", "-m", "a commit of my own")
        svc, ex = self.run_update()
        ex.assert_not_called()
        svc.close_for_restart.assert_not_called()
        self.assertEqual(self.u.state["state"], "failed")
        self.assertIn("git pull", self.u.state["error"])
        self.assertEqual((self.clone / "VERSION").read_text().strip(), "1.0.0")


if __name__ == "__main__":
    unittest.main()
