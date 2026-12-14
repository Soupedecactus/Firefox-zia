"""Minimal, dependency-free Marionette client for Firefox-Zia functional tests.

Only talks to a Firefox started by this harness (``-marionette -no-remote``)
with a test profile. It never attaches to an already running browser.
"""
from __future__ import annotations

import json
import os
import socket
import subprocess
import time
from pathlib import Path


class MarionetteError(RuntimeError):
    pass


class Client:
    def __init__(self, port: int, timeout: float = 30):
        self.seq = 0
        self.conn = socket.create_connection(("127.0.0.1", port), timeout=2)
        self.conn.settimeout(timeout)
        self.reader = self.conn.makefile("rb")
        hello = self._read()
        if hello.get("marionetteProtocol") != 3:
            raise MarionetteError("Unknown Marionette protocol: %r" % hello)
        self.call("WebDriver:NewSession", {"capabilities": {"alwaysMatch": {"pageLoadStrategy": "none"}}})
        self.context = None
        self.set_context("chrome")

    # -- protocol ---------------------------------------------------------
    def _read(self):
        length = bytearray()
        while True:
            ch = self.reader.read(1)
            if ch == b":":
                break
            if not ch or len(length) > 10:
                raise ConnectionError("Incomplete Marionette frame")
            length += ch
        return json.loads(self.reader.read(int(length)))

    def call(self, method, params=None):
        self.seq += 1
        data = json.dumps([0, self.seq, method, params or {}], separators=(",", ":")).encode()
        self.conn.sendall(str(len(data)).encode() + b":" + data)
        while True:
            msg = self._read()
            if msg[0] == 1 and msg[1] == self.seq:
                break
        if msg[2]:
            err = msg[2]
            raise MarionetteError("%s: %s" % (method, str(err.get("message", err))[:600]))
        payload = msg[3]
        return payload.get("value", payload) if isinstance(payload, dict) else payload

    # -- helpers ----------------------------------------------------------
    def set_context(self, ctx):
        if ctx != self.context:
            self.call("Marionette:SetContext", {"value": ctx})
            self.context = ctx

    def js(self, script, *args, sandbox=True):
        """Run a script in the current context (chrome by default)."""
        return self.call("WebDriver:ExecuteScript", {"script": script, "args": list(args), "newSandbox": sandbox})

    def async_js(self, script, *args):
        return self.call("WebDriver:ExecuteAsyncScript", {"script": script, "args": list(args), "newSandbox": True})

    def actions(self, actions):
        self.call("WebDriver:PerformActions", {"actions": actions})
        self.call("WebDriver:ReleaseActions")

    def key(self, *keys):
        steps = [{"type": "keyDown", "value": k} for k in keys]
        steps += [{"type": "keyUp", "value": k} for k in reversed(keys)]
        self.actions([{"id": "kbd", "type": "key", "actions": steps}])

    def type_text(self, text):
        steps = []
        for ch in text:
            steps += [{"type": "keyDown", "value": ch}, {"type": "keyUp", "value": ch}]
        self.actions([{"id": "kbd", "type": "key", "actions": steps}])

    def move(self, x, y, duration=10):
        self.call("WebDriver:PerformActions", {"actions": [{"type": "pointer", "id": "mouse",
                  "parameters": {"pointerType": "mouse"}, "actions": [{"type": "pointerMove",
                  "origin": "viewport", "x": int(x), "y": int(y), "duration": duration}]}]})

    def click_at(self, x, y):
        self.call("WebDriver:PerformActions", {"actions": [{"type": "pointer", "id": "mouse",
                  "parameters": {"pointerType": "mouse"}, "actions": [
                      {"type": "pointerMove", "origin": "viewport", "x": int(x), "y": int(y), "duration": 5},
                      {"type": "pointerDown", "button": 0}, {"type": "pointerUp", "button": 0}]}]})

    def center(self, selector):
        return self.js("""const e=document.querySelector(arguments[0]); if(!e) return null;
            const b=e.getBoundingClientRect(); return [b.x+b.width/2,b.y+b.height/2,b.width,b.height];""", selector)

    def screenshot_chrome(self, path):
        import base64
        data = self.call("WebDriver:TakeScreenshot", {"full": False, "hash": False})
        Path(path).write_bytes(base64.b64decode(data))

    def quit(self):
        try:
            self.call("Marionette:Quit", {"flags": ["eAttemptQuit"]})
        except Exception:
            pass
        finally:
            try:
                self.reader.close()
                self.conn.close()
            except Exception:
                pass


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def set_profile_pref(profile: Path, name: str, value):
    """Set a pref for the TEST profile by appending to prefs.js (never user.js,
    which is managed by the installer)."""
    prefs = Path(profile) / "prefs.js"
    line = "user_pref(%s, %s);\n" % (json.dumps(name), json.dumps(value))
    text = prefs.read_text(encoding="utf-8") if prefs.exists() else ""
    lines = [l for l in text.splitlines(True) if not l.startswith("user_pref(%s," % json.dumps(name))]
    prefs.write_text("".join(lines) + line, encoding="utf-8")


def wait(test, timeout=15.0, interval=0.2, label="condition"):
    end = time.time() + timeout
    last = None
    while time.time() < end:
        try:
            last = test()
            if last:
                return last
        except Exception as e:  # keep polling
            last = e
        time.sleep(interval)
    raise TimeoutError("Timed out waiting for %s (last=%r)" % (label, last))


def start_firefox(exe: Path, profile: Path, port: int, args=(), log=None, headless=False, width=1440, height=900):
    """Start the test copy with Marionette and chrome access; returns (proc, client)."""
    set_profile_pref(profile, "marionette.port", port)
    env = dict(os.environ, MOZ_REMOTE_ALLOW_SYSTEM_ACCESS="1")
    cmd = [str(exe), "-no-remote", "-profile", str(profile), "-marionette", "-remote-allow-system-access"]
    if headless:
        env.update(MOZ_HEADLESS_WIDTH=str(width), MOZ_HEADLESS_HEIGHT=str(height))
        cmd.append("-headless")
    cmd += list(args)
    out = open(log, "ab") if log else subprocess.DEVNULL
    proc = subprocess.Popen(cmd, stdout=out, stderr=out, env=env)

    def connect():
        if proc.poll() is not None:
            raise RuntimeError("Firefox exited with code %s" % proc.returncode)
        try:
            return Client(port)
        except (ConnectionRefusedError, socket.timeout, ConnectionError, OSError):
            return None

    try:
        client = wait(lambda: _raise_or(connect), 60, 0.5, "Marionette connection")
    except Exception:
        proc.terminate()
        raise
    return proc, client


def _raise_or(fn):
    r = fn()
    if isinstance(r, Exception):
        raise r
    return r
