"""The dashboard's About > Updates: is a newer Project Maya release out, and updating this folder to it.

The check asks GitHub for the latest release of the repository this folder was cloned from (git's origin; else
mw00/project-maya) - only when the dashboard asks, at most every six hours (MAYA_UPDATE_CHECK=0 turns it off).
Updating fast-forwards the git checkout to that release's tag, then the server ends with UPDATE_EXIT: maya.sh /
START-MAYA.bat (maya.py) start Maya again, which compiles what changed in the engine and loads the model.  A folder
that can't do that (no git, local changes, a server started some other way) gets the reason and the steps by hand.

A fork of Maya releases its own builds of one upstream version, tagged with a suffix (v1.1.81-arm64: Windows on ARM,
which upstream does not build for).  The version still decides what is newer and the tag is still what the folder
fast-forwards to; upstream's own newest release is reported beside it, as news, for the wait between builds.

The two questions - "what is this folder's newest release" and "what has upstream done" - are asked on their own,
because the answers fail apart: a fork that has published nothing yet, a build published as a pre-release, and a
folder whose git origin is not a GitHub repository (a clone of a clone, a folder copied from one) all have no
release of their own to read, and each of them still deserves to hear that upstream reached a newer version.
MAYA_GITHUB_TOKEN raises GitHub's anonymous rate limit (60 requests an hour per IP, shared with everything else
on that IP) to 5000; the check works without it."""
import json
import os
import re
import subprocess
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = "mw00/project-maya"
UPDATE_EXIT = 75                    # the server's exit code that tells maya.py: updated, start again (EX_TEMPFAIL)
RESTART_EXIT = 76                   # ... the dashboard saved a new port: start again with the saved config
SUPERVISED = "MAYA_RESTART_ON_UPDATE"   # set by maya.py for the server it starts: it starts it again after an update
CHECK_EVERY = 6 * 3600
RETRY_AFTER = 10 * 60               # GitHub not reached: ask again after this
TAG = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)(-[a-z][a-z0-9.]*)?$")   # a fork's own build of a release: v1.1.81-arm64


def vtuple(v):
    m = TAG.match(str(v or "").strip())
    return tuple(int(x) for x in m.groups()[:3]) if m else None    # the build's suffix is not part of the ordering


def build_of(tag):
    """A release tag's build suffix ("" for a plain release): v1.1.81-arm64 -> "-arm64".  A fork of Maya tags its own
    releases this way because they are one upstream version built for a platform upstream does not build for; the
    version still decides what is newer, and the suffix only says which build of it this is."""
    m = TAG.match(str(tag or "").strip())
    return (m.group(4) or "") if m else ""


def git(root, *args, timeout=60):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True, timeout=timeout,
                          stdin=subprocess.DEVNULL)


def last_line(text: str) -> str:
    lines = [ln.strip() for ln in (text or "").splitlines() if ln.strip()]
    return lines[-1] if lines else "no output"


class NoRelease(Exception):
    """A readable GitHub repository with no release to point at: none published, or only a draft (which the
    public API does not hand out).  Not a network failure, so asking again in ten minutes will not help."""


def origin_repo(root=ROOT) -> str | None:
    """owner/name of the GitHub repository this folder was cloned from (a fork checks its own releases), or None
    when its git origin is not a GitHub repository at all: a local folder, another host, no origin.  Guessing
    upstream there would read upstream's releases as if they were this folder's own - it would offer an update
    `git fetch origin` cannot deliver, and hide the news the page is for - so it says what it can't tell."""
    try:
        r = git(root, "remote", "get-url", "origin", timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    m = re.search(r"github\.com[:/]([\w.-]+/[\w.-]+?)(?:\.git)?/?$", (r.stdout or "").strip())
    return m.group(1) if r.returncode == 0 and m else None


def summary(notes: str) -> str:
    """A release's first sentence (the notes open with one bold summary sentence)."""
    for ln in (notes or "").splitlines():
        ln = ln.strip()
        if ln and not ln.startswith("#"):
            return re.sub(r"[*_`]", "", ln)[:300]
    return ""


class Updater:
    def __init__(self, current: str | None, root: Path = ROOT):
        self.current = current
        self.root = Path(root)
        self.lock = threading.Lock()       # one check or one update at a time
        self.latest = None                 # {"version", "tag", "url", "summary", "published", "repo", "build"}
        self.upstream = None               # upstream's own latest release, when this folder updates from a fork
        self.repo = None                   # owner/name the last check asked about (None: its origin is not on GitHub)
        self.checked = 0.0
        self.next_check = 0.0
        self.error = None
        self.state = None                  # {"state": "updating" | "failed", "to", "started", "error"}
        self.thread = None
        self.held = {}                     # tag -> this checkout already holds that release (asked of git once)

    # ---------------------------------------------------------------- is there a newer release
    def enabled(self) -> bool:
        return os.environ.get("MAYA_UPDATE_CHECK", "1") != "0"

    def check(self, force: bool = False) -> dict:
        if self.enabled() and (force or time.time() >= self.next_check):
            with self.lock:
                if force or time.time() >= self.next_check:
                    self._fetch_latest()
        return self.info()

    def _get(self, repo: str, what: str):
        """One GitHub API call about one repository (a dict, or a list for a collection)."""
        headers = {"Accept": "application/vnd.github+json", "User-Agent": f"project-maya/{self.current or '?'}"}
        token = os.environ.get("MAYA_GITHUB_TOKEN")          # optional: 60 anonymous calls an hour go fast
        if token:
            headers["Authorization"] = f"Bearer {token.strip()}"
        with urllib.request.urlopen(urllib.request.Request(f"https://api.github.com/repos/{repo}/{what}",
                                                           headers=headers), timeout=8) as r:
            return json.loads(r.read().decode("utf-8"))

    def _release(self, repo: str) -> dict:
        """One repository's latest release, as the page wants it.  Raises NoRelease when it has none to point at,
        ValueError when its tag is not a version (both say the same thing about this folder until it changes), and
        OSError when GitHub is not reached - which is what the short pause before asking again is for."""
        try:
            rel = self._get(repo, "releases/latest")
            prerelease = False
        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise
            # No published, non-draft release.  A fork's own builds are often marked pre-release, and a release
            # still in draft is invisible to the public API: look once more at the newest release of any kind,
            # so the page can name the build it found instead of saying there is nothing.
            try:
                newest = self._get(repo, "releases?per_page=1") or []
            except urllib.error.HTTPError as e2:
                if e2.code != 404:
                    raise e2
                newest = []
            newest = [r for r in newest if isinstance(r, dict) and r.get("tag_name")]
            if not newest:
                raise NoRelease(f"github.com/{repo} has no published release to check (one still in draft does not count)")
            rel, prerelease = newest[0], True
        tag = str(rel.get("tag_name") or "")
        if not vtuple(tag):
            raise ValueError(f"the latest release's tag is not a version ({tag[:40]!r})")
        return {"version": tag.lstrip("v"), "tag": tag, "url": rel.get("html_url"),
                "summary": summary(rel.get("body") or ""), "published": rel.get("published_at"),
                "repo": repo, "build": build_of(tag), "prerelease": prerelease or bool(rel.get("prerelease"))}

    def _fetch_latest(self):
        repo = origin_repo(self.root) if (self.root / ".git").exists() else REPO
        self.repo, self.latest, self.upstream = repo, None, None
        asked_again = False                     # GitHub's good mood decides this one: ask again soon
        if repo is None:
            self.error = ("this folder's git origin is not a GitHub repository, so Maya can't tell which releases "
                          "it should follow (git remote get-url origin says what it points at)")
        else:
            try:
                self.latest = self._release(repo)
                self.error = None
            except NoRelease as e:
                self.error = str(e)             # reached it, and there is nothing there yet: asking again changes nothing
            except (OSError, ValueError) as e:  # offline, GitHub's rate limit, a proxy: say so, ask later
                self.error = f"GitHub could not be reached ({getattr(e, 'reason', None) or e})"
                asked_again = True
        if repo != REPO:
            # A fork's releases are its own builds of one upstream version, so upstream's newest release is a second
            # piece of news the page can use: "upstream reached 1.1.83, the build for this PC is not made from it yet"
            # rather than silence.  It is asked for on its own two feet: this is the row that answers "did upstream
            # move?" when this folder's own side has no answer - no release yet, a build kept as a pre-release, or no
            # GitHub origin to ask.  It stays a nicety: failing to hear from upstream does not fail the check.
            try:
                self.upstream = self._release(REPO)
            except (OSError, ValueError, NoRelease):
                pass
        self.checked = time.time()
        # Nothing at all came of it and GitHub's mood was the reason: ask again soon.  Anything the page can say -
        # a release, upstream's news, even "this fork has published nothing" - is settled, and worth keeping for
        # the usual six hours.
        self.next_check = self.checked + (RETRY_AFTER if asked_again and not (self.latest or self.upstream)
                                          else CHECK_EVERY)

    def holds(self, tag: str) -> bool:
        """This checkout is already at the release `tag` or past it (the tag's commit is in HEAD's history).  A release
        whose VERSION file was left at the one before (v1.1.86's) would else be offered again after every update, each
        one a model reload.  No git, no such tag here yet, a shallow clone without it: False, and VERSION decides."""
        if tag not in self.held:
            try:
                ok = ((self.root / ".git").exists() and bool(vtuple(tag))
                      and git(self.root, "merge-base", "--is-ancestor", f"refs/tags/{tag}", "HEAD",
                              timeout=20).returncode == 0)
            except (OSError, subprocess.SubprocessError):
                ok = False
            self.held[tag] = ok
        return self.held[tag]

    def newer(self) -> bool:
        cur, new = vtuple(self.current), vtuple(self.latest and self.latest["version"])
        return bool(cur and new and new > cur) and not self.holds(self.latest.get("tag") or "")

    # ---------------------------------------------------------------- can this folder update itself
    def blocker(self) -> str | None:
        """Why this install can't update itself from the page (None: it can)."""
        if not os.environ.get(SUPERVISED):
            return "this server was not started by ./setup.sh or START-MAYA.bat, which start it again after an update"
        if not (self.root / ".git").exists():
            return "this folder is not a git checkout (it was downloaded as an archive)"
        try:
            r = git(self.root, "status", "--porcelain", "--untracked-files=no", timeout=20)
        except (OSError, subprocess.SubprocessError):
            return "git is not installed"
        if r.returncode != 0:
            return f"git can't read this folder ({last_line(r.stderr)})"
        if r.stdout.strip():
            return "files in this folder were changed by hand (git status lists them)"
        return None

    def waiting(self) -> dict | None:
        """Upstream's newest release when it is newer than everything this folder has: the release it updates from
        and the version it is running, whichever is later.  A fork builds its platforms every few releases, so its
        checkout is usually ahead of its own last published build - and upstream passing the running version is no
        news at all, only upstream passing both is.  With no release of its own to read, the running version alone
        decides: the news is the same one, and silence is not the honest answer."""
        up, new = self.upstream, self.latest
        cu = vtuple((up or {}).get("version"))
        have = [t for t in (vtuple((new or {}).get("version")), vtuple(self.current)) if t]
        cn = max(have) if have else None       # (vtuple gives None for a version nothing told it: no release, no VERSION)
        return {"version": up["version"], "url": up.get("url")} if up and cu and cn and cu > cn else None

    def info(self) -> dict:
        newer = self.newer()
        why = self.blocker() if newer else None
        state = dict(self.state) if self.state else None
        tag = str((self.latest or {}).get("tag") or "")
        by_hand = ("download the new release from GitHub into a new folder" if not (self.root / ".git").exists()
                   else (f"git fetch --tags && git merge --ff-only refs/tags/{tag}, then start Maya again (./setup.sh or "
                         "START-MAYA.bat)" if build_of(tag)      # a build's tag is not what a plain git pull brings in
                         else "git pull, then start Maya again (./setup.sh or START-MAYA.bat)"))
        return {"current": self.current, "enabled": self.enabled(), "latest": self.latest, "newer": newer,
                "checked": self.checked or None, "error": self.error, "can_update": newer and why is None,
                "blocker": why, "state": state, "upstream": self.upstream, "waiting": self.waiting() if not newer else None,
                "repo": self.repo, "by_hand": by_hand}

    def busy(self) -> bool:
        return bool(self.state) and self.state.get("state") == "updating"

    # ---------------------------------------------------------------- the update itself
    def start(self, svc) -> dict:
        """Update to the latest release on a thread (after the request in flight; new requests get a 503 meanwhile)."""
        with self.lock:                                 # two clicks: one update
            if not self.newer():
                raise ValueError("this is the latest version")
            why = self.blocker()
            if why:
                raise ValueError(f"Maya can't update itself here: {why}")
            if self.busy():
                raise ValueError("an update is already running")
            self.state = {"state": "updating", "to": self.latest["version"], "started": time.time(), "error": None}
            self.thread = threading.Thread(target=self._update, args=(svc, self.latest["tag"]), daemon=True)
            self.thread.start()
            return dict(self.state)

    def _update(self, svc, tag: str):
        with svc.fifo:                                  # the request in flight finishes first
            print(f"[maya] updating Project Maya to {tag} ...", flush=True)
            before = None
            try:
                before = git(self.root, "rev-parse", "HEAD", timeout=20).stdout.strip()
                r = git(self.root, "fetch", "--tags", "origin", timeout=600)
                if r.returncode:
                    raise RuntimeError(f"git fetch failed: {last_line(r.stderr)}")
                r = git(self.root, "merge", "--ff-only", f"refs/tags/{tag}", timeout=120)
                if r.returncode:
                    raise RuntimeError(f"this folder can't move straight to {tag} ({last_line(r.stderr)}); "
                                       "update it by hand: git pull")
            except (OSError, subprocess.SubprocessError, RuntimeError) as e:
                err = str(e)
                print(f"[maya] the update did not happen: {err}", flush=True)
                self.state.update(state="failed", error=err, ended=time.time())
                return
            print(f"[maya] updated the files {before[:9] if before else ''} -> {tag}; Maya starts again (maya.py "
                  "compiles what changed in the engine, then loads the model) ...", flush=True)
            svc.close_for_restart()
            os._exit(UPDATE_EXIT)
