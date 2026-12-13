"""Start Firefox on a profile we control and drive it over Marionette.

We talk to Marionette directly instead of going through geckodriver,
because geckodriver rewrites the profile's user.js with about 55 test prefs
of its own (it even points Remote Settings at a dummy server). That would
make "stock" anything but stock. Here the profile holds only HARNESS_PREFS
plus whatever user.js is under test.

Standard library only.
"""

import json
import os
import shutil
import signal
import socket
import subprocess
import tempfile
import time

# Prefs written into every test profile, stock and Muzzle alike.
#
# Marionette applies its own "recommended" prefs to any browser it drives
# unless told not to: it turns off telemetry, Safe Browsing, tab unloading,
# ML and more. We switch that off, so stock stays stock. The other prefs
# only stop first-run pages and dialogs from opening extra tabs, and pick a
# free port.
HARNESS_PREFS = {
    "remote.prefs.recommended": False,
    "marionette.port": 0,
    "browser.shell.checkDefaultBrowser": False,
    "browser.startup.homepage_override.mstone": "ignore",
    "startup.homepage_welcome_url": "about:blank",
    "startup.homepage_welcome_url.additional": "",
    "termsofuse.bypassNotification": True,
    "datareporting.policy.dataSubmissionPolicyBypassNotification": True,
    "browser.tabs.warnOnClose": False,
    "browser.warnOnQuit": False,
}


def pref_line(name, value):
    return f'user_pref("{name}", {json.dumps(value)});'


def make_profile(user_js=None, extra=None):
    """Create a fresh profile directory with harness prefs and a user.js.

    user_js: path to a user.js to include (None for stock).
    extra: dict of further prefs, applied after it.
    """
    path = tempfile.mkdtemp(prefix="muzzle-profile-")
    lines = [pref_line(k, v) for k, v in HARNESS_PREFS.items()]
    if user_js:
        with open(user_js) as f:
            lines.append(f.read())
    for k, v in (extra or {}).items():
        lines.append(pref_line(k, v))
    with open(os.path.join(path, "user.js"), "w") as f:
        f.write("\n".join(lines) + "\n")
    return path


def remove_profile(path):
    shutil.rmtree(path, ignore_errors=True)


class MarionetteError(Exception):
    pass


class Firefox:
    """A running Firefox with a Marionette session."""

    def __init__(self, binary, profile, headless=False, timeout=60):
        self.profile = profile
        args = [binary, "-no-remote", "-profile", profile, "-marionette"]
        if headless:
            args.append("-headless")
        # Chrome-context scripts (reading prefs, memory) need system access.
        env = dict(os.environ, MOZ_REMOTE_ALLOW_SYSTEM_ACCESS="1")
        self.started = time.monotonic()
        self.proc = subprocess.Popen(
            args, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        self._id = 0
        self._buf = b""
        self.sock = self._connect(timeout)
        self._read()  # greeting
        self.cmd("WebDriver:NewSession", {"capabilities": {}})

    # --- protocol -------------------------------------------------------

    def _connect(self, timeout):
        port_file = os.path.join(self.profile, "MarionetteActivePort")
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if self.proc.poll() is not None:
                raise MarionetteError("Firefox exited during startup")
            try:
                port = int(open(port_file).read().strip())
                # A command that takes longer than this means Firefox is stuck;
                # fail the run instead of waiting forever.
                return socket.create_connection(("127.0.0.1", port), timeout=150)
            except (OSError, ValueError):
                time.sleep(0.2)
        raise MarionetteError("Marionette did not start")

    def _recv(self):
        chunk = self.sock.recv(65536)
        if not chunk:
            raise MarionetteError("connection closed")
        self._buf += chunk

    def _read(self):
        while b":" not in self._buf:
            self._recv()
        head, _ = self._buf.split(b":", 1)
        n = int(head)
        start = len(head) + 1
        while len(self._buf) < start + n:
            self._recv()
        body = self._buf[start:start + n]
        self._buf = self._buf[start + n:]
        return json.loads(body)

    def cmd(self, name, params=None):
        self._id += 1
        data = json.dumps([0, self._id, name, params or {}]).encode()
        self.sock.sendall(str(len(data)).encode() + b":" + data)
        while True:
            msg = self._read()
            if msg[0] == 1 and msg[1] == self._id:
                break
        if msg[2]:
            raise MarionetteError(f"{name}: {msg[2].get('message', msg[2])}")
        res = msg[3]
        return res.get("value", res) if isinstance(res, dict) else res

    # --- helpers --------------------------------------------------------

    def set_context(self, ctx):
        self.cmd("Marionette:SetContext", {"value": ctx})

    def js(self, script, args=None, chrome=False):
        self.set_context("chrome" if chrome else "content")
        return self.cmd("WebDriver:ExecuteScript",
                        {"script": script, "args": args or []})

    def js_async(self, script, args=None, chrome=False, timeout_ms=120000):
        self.set_context("chrome" if chrome else "content")
        self.cmd("WebDriver:SetTimeouts", {"script": timeout_ms})
        return self.cmd("WebDriver:ExecuteAsyncScript",
                        {"script": script, "args": args or []})

    def navigate(self, url, timeout_ms=60000):
        self.set_context("content")
        self.cmd("WebDriver:SetTimeouts", {"pageLoad": timeout_ms})
        self.cmd("WebDriver:Navigate", {"url": url})

    def new_tab(self):
        self.set_context("content")
        h = self.cmd("WebDriver:NewWindow", {"type": "tab", "focus": True})
        self.cmd("WebDriver:SwitchToWindow", {"handle": h["handle"]})
        return h["handle"]

    def handles(self):
        return self.cmd("WebDriver:GetWindowHandles")

    def switch(self, handle):
        self.cmd("WebDriver:SwitchToWindow", {"handle": handle})

    def read_prefs(self, names):
        return json.loads(self.js(_READ_PREFS, [list(names)], chrome=True))

    def pids(self):
        """Firefox's main process and all its descendants."""
        children = {}
        for d in os.listdir("/proc"):
            if not d.isdigit():
                continue
            try:
                stat = open(f"/proc/{d}/stat").read()
                ppid = int(stat.rsplit(")", 1)[1].split()[1])
            except (OSError, IndexError, ValueError):
                continue
            children.setdefault(ppid, []).append(int(d))
        out, todo = [], [self.proc.pid]
        while todo:
            p = todo.pop()
            out.append(p)
            todo.extend(children.get(p, []))
        return out

    def quit(self):
        # Firefox may shut down before it answers, so don't wait long for
        # the reply; the process exit below is what counts.
        try:
            self.sock.settimeout(10)
            self.cmd("Marionette:Quit", {"flags": ["eForceQuit"]})
        except Exception:
            pass
        finally:
            self.sock.close()
        try:
            self.proc.wait(30)
        except subprocess.TimeoutExpired:
            os.killpg(self.proc.pid, signal.SIGKILL)
            self.proc.wait()


_READ_PREFS = """
const names = arguments[0];
const P = Services.prefs;
function val(branch, n) {
  // getPrefType on the default branch also reports prefs that only have a
  // user value, and reading those throws, so treat a throw as "no value".
  try {
    switch (branch.getPrefType(n)) {
      case P.PREF_BOOL: return branch.getBoolPref(n);
      case P.PREF_INT: return branch.getIntPref(n);
      case P.PREF_STRING: return branch.getStringPref(n);
    }
  } catch (e) {}
  return null;
}
const d = P.getDefaultBranch("");
const out = {};
for (const n of names) {
  out[n] = {
    exists: P.getPrefType(n) != P.PREF_INVALID,
    hasDefault: val(d, n) !== null,
    default: val(d, n),
    value: val(P, n),
    userSet: P.prefHasUserValue(n),
  };
}
return JSON.stringify(out);
"""
