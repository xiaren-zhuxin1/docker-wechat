#!/usr/bin/env python3
"""Minimal same-origin clipboard bridge for the Xvnc display.

Caddy exposes this on /clip behind the existing Basic Auth.  GET reads the
X CLIPBOARD selection; POST writes it.  Text only, 2 MiB limit.
"""
import json
import os
import re
import subprocess
import time
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DISPLAY = os.environ.get("WECHAT_WEB_DISPLAY", os.environ.get("DISPLAY", ":99"))
RESOLUTION_FILE = Path(os.environ.get(
    "WECHAT_WEB_RESOLUTION_FILE",
    str(Path.home() / ".local/share/wechat-web/resolution-mode"),
))
MAX_TEXT_BYTES = 2 * 1024 * 1024
MAX_IMAGE_BYTES = 20 * 1024 * 1024


def xenv():
    env = os.environ.copy()
    env["DISPLAY"] = DISPLAY
    return env


def wechat_bus_address():
    """Find the nested D-Bus address of the Xvnc WeChat process."""
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            cmdline = (entry / "cmdline").read_bytes().replace(b"\0", b" ").decode(errors="ignore")
            if not (
                cmdline.startswith("/opt/wechat/wechat")
                or cmdline.startswith("/usr/bin/wechat")
            ) or "--ozone-platform=x11" not in cmdline:
                continue
            env = (entry / "environ").read_bytes().split(b"\0")
            for item in env:
                if item.startswith(b"DBUS_SESSION_BUS_ADDRESS="):
                    return item.split(b"=", 1)[1].decode()
        except Exception:
            continue
    return None


def wetypex_runtime_ready():
    """True when the WeTypeX runtime archive has been unpacked."""
    candidates = []
    data_home = os.environ.get("XDG_DATA_HOME")
    if data_home:
        candidates.append(Path(data_home) / "fcitx5-wetypex/runtime/manifest.txt")
    candidates.append(Path("/config/xdg/data/fcitx5-wetypex/runtime/manifest.txt"))
    candidates.append(Path.home() / ".local/share/fcitx5-wetypex/runtime/manifest.txt")
    return any(p.exists() for p in candidates)


def current_manual_mode():
    """Return the persisted manual mode, or None when auto/fit is active."""
    try:
        mode = RESOLUTION_FILE.read_text().strip()
    except Exception:
        return None
    if re.fullmatch(r"[0-9]{3,4}x[0-9]{3,4}", mode):
        return mode
    return None


def screen_size():
    try:
        out = subprocess.check_output(["xdpyinfo"], env=xenv(), timeout=2).decode()
        m = re.search(r"dimensions:\s+(\d+)x(\d+)", out)
        if m:
            return int(m.group(1)), int(m.group(2))
    except Exception:
        pass
    return None


def find_wechat_window():
    """Return the largest matching WeChat window (ignore the tiny login dialog)."""
    try:
        ids = subprocess.check_output(
            ["xdotool", "search", "--name", "^(微信|WeChat|Wechat|wechat|Weixin|weixin)$"],
            env=xenv(), timeout=2,
        ).split()
    except Exception:
        return None
    best = None
    best_area = 0
    for raw in ids:
        try:
            wid = raw.decode()
            geom = subprocess.check_output(
                ["xdotool", "getwindowgeometry", "--shell", wid], env=xenv(), timeout=2
            ).decode()
            vals = dict(line.split("=", 1) for line in geom.splitlines() if "=" in line)
            width = int(vals.get("WIDTH", "0") or 0)
            height = int(vals.get("HEIGHT", "0") or 0)
            area = width * height
            if width > 500 and area > best_area:
                best, best_area = wid, area
        except Exception:
            continue
    return best


def maximize_wechat(target_w=None, target_h=None):
    try:
        wid = find_wechat_window()
        if not wid:
            return
        hexid = f"0x{int(wid):x}"
        geom = subprocess.check_output(
            ["xdotool", "getwindowgeometry", "--shell", wid], env=xenv(), timeout=2
        ).decode()
        vals = {}
        for line in geom.splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                vals[key] = value
        width = int(vals.get("WIDTH", "0") or 0)
        height = int(vals.get("HEIGHT", "0") or 0)
        if width <= 500:
            return
        need_more = bool(target_w and target_h and (width < target_w or height < target_h))
        if need_more:
            # WeChat caps its own window height (e.g. 1700) through
            # WM_NORMAL_HINTS. Clear the hint so openbox can maximize it to
            # the browser-fit framebuffer; the client re-adds it on the next
            # RandR change and we clear it again there.
            subprocess.run(["xprop", "-id", wid, "-remove", "WM_NORMAL_HINTS"],
                           env=xenv(), capture_output=True, timeout=2)
            subprocess.run(
                ["wmctrl", "-i", "-r", hexid,
                 "-b", "remove,maximized_vert,maximized_horz"],
                env=xenv(), capture_output=True, timeout=2,
            )
            time.sleep(0.12)
            subprocess.run(
                ["wmctrl", "-i", "-r", hexid,
                 "-b", "add,maximized_vert,maximized_horz"],
                env=xenv(), capture_output=True, timeout=2,
            )
        else:
            subprocess.run(
                ["wmctrl", "-i", "-r", hexid,
                 "-b", "add,maximized_vert,maximized_horz"],
                env=xenv(), capture_output=True, timeout=2,
            )
    except Exception:
        pass


def set_framebuffer(width, height):
    if screen_size() == (width, height):
        maximize_wechat(width, height)
        return True
    # Xvnc may accept the HTTP request just before RandR is ready; retry
    # briefly so the first browser fit does not fail silently.
    proc = None
    for _ in range(10):
        proc = subprocess.run(
            ["xrandr", "--fb", f"{width}x{height}"], env=xenv(),
            capture_output=True, timeout=5,
        )
        if proc.returncode == 0:
            break
        time.sleep(0.4)
    if proc is None or proc.returncode != 0:
        return False
    time.sleep(0.35)
    maximize_wechat(width, height)
    return True


def set_wetypex():
    bus = wechat_bus_address()
    if not bus:
        return None
    env = xenv()
    env["DBUS_SESSION_BUS_ADDRESS"] = bus
    env["XDG_RUNTIME_DIR"] = str(Path.home() / ".local/share/wechat-web/run")
    try:
        res = subprocess.run(["fcitx5-remote", "-s", "wetypex"], env=env,
                             capture_output=True, timeout=2)
        if res.returncode == 0:
            return "wetypex"
    except Exception:
        pass
    try:
        res = subprocess.run(
            ["dbus-send", "--session", "--print-reply",
             "--dest=org.fcitx.Fcitx5", "/controller",
             "org.fcitx.Fcitx.Controller1.SetCurrentIM", "string:wetypex"],
            env=env, capture_output=True, timeout=2,
        )
        if res.returncode == 0:
            return "wetypex"
    except Exception:
        pass
    return None


class Handler(BaseHTTPRequestHandler):
    server_version = "WeChatClip/1.0"

    def _send(self, code, body=b"", content_type="text/plain; charset=utf-8"):
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        if self.path == "/im":
            body = json.dumps({
                "current": set_wetypex() or "unknown",
                "runtime": wetypex_runtime_ready(),
            }).encode()
            self._send(200, body, "application/json")
            return
        if self.path == "/vnc-password":
            # Only reachable through nginx's auth_request-protected location.
            password = os.environ.get("VNC_PASSWORD", "")
            if not password:
                self._send(404, b"no vnc password")
                return
            body = json.dumps({"password": password}).encode()
            self._send(200, body, "application/json")
            return
        if self.path == "/resolution":
            mode = "auto"
            try:
                if RESOLUTION_FILE.exists():
                    mode = RESOLUTION_FILE.read_text().strip() or "auto"
            except Exception:
                pass
            body = json.dumps({"mode": mode}).encode()
            self._send(200, body, "application/json")
            return
        if self.path == "/clip-image":
            for mime in ("image/png", "image/jpeg", "image/gif"):
                try:
                    proc = subprocess.run(
                        ["xclip", "-o", "-selection", "clipboard", "-t", mime],
                        env=xenv(), capture_output=True, timeout=3,
                    )
                    if proc.returncode == 0 and proc.stdout:
                        self._send(200, proc.stdout, mime)
                        return
                except Exception:
                    pass
            self._send(404, b"no image")
            return
        if self.path not in ("/", "/clip"):
            self._send(404, b"not found")
            return
        try:
            proc = subprocess.run(
                ["xclip", "-o", "-selection", "clipboard"],
                env=xenv(), capture_output=True, timeout=3,
            )
            body = proc.stdout if proc.returncode == 0 else b""
        except Exception:
            body = b""
        self._send(200, body)

    def do_POST(self):
        if self.path == "/im":
            body = json.dumps({
                "current": set_wetypex() or "unknown",
                "runtime": wetypex_runtime_ready(),
            }).encode()
            self._send(200, body, "application/json")
            return
        if self.path == "/fit":
            if current_manual_mode():
                body = json.dumps({"error": "manual resolution mode is active"}).encode()
                self._send(409, body, "application/json")
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                length = 0
            if length <= 0 or length > 100:
                self._send(413, b"bad length")
                return
            mode = self.rfile.read(length).decode("ascii", "ignore").strip()
            m = re.fullmatch(r"([0-9]{3,4})x([0-9]{3,4})", mode)
            if not m:
                self._send(400, b"bad size")
                return
            w, h = int(m.group(1)), int(m.group(2))
            if not (640 <= w <= 4096 and 400 <= h <= 2304):
                self._send(400, b"out of range")
                return
            if not set_framebuffer(w, h):
                self._send(500, b"xrandr failed")
                return
            body = json.dumps({"width": w, "height": h, "mode": "auto"}).encode()
            self._send(200, body, "application/json")
            return
        if self.path == "/resolution":
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                length = 0
            if length <= 0 or length > 100:
                self._send(413, b"bad length")
                return
            mode = self.rfile.read(length).decode("ascii", "ignore").strip()
            if mode != "auto" and not re.fullmatch(r"[0-9]{3,4}x[0-9]{3,4}", mode):
                self._send(400, b"bad mode")
                return
            if mode == "auto":
                try:
                    RESOLUTION_FILE.unlink()
                except FileNotFoundError:
                    pass
            else:
                w, h = (int(x) for x in mode.split("x"))
                if not (1280 <= w <= 3840 and 720 <= h <= 2160):
                    self._send(400, b"out of range")
                    return
                RESOLUTION_FILE.parent.mkdir(parents=True, exist_ok=True)
                RESOLUTION_FILE.write_text(mode + "\n")
                set_framebuffer(w, h)
            body = json.dumps({"mode": mode}).encode()
            self._send(200, body, "application/json")
            return
        if self.path not in ("/", "/clip", "/paste", "/paste-image"):
            self._send(404, b"not found")
            return
        is_image = self.path == "/paste-image"
        ctype = (self.headers.get("Content-Type") or "text/plain").split(";")[0].strip()
        if is_image and not ctype.startswith("image/"):
            self._send(415, b"expected image/*")
            return
        limit = MAX_IMAGE_BYTES if is_image else MAX_TEXT_BYTES
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length <= 0 or length > limit:
            self._send(413, b"bad length")
            return
        data = self.rfile.read(length)
        try:
            # xclip forks to own the selection and can keep the parent alive
            # until another client takes ownership.  A timeout here is normal.
            cmd = ["xclip", "-selection", "clipboard"]
            if is_image:
                cmd += ["-t", ctype, "-i"]
            else:
                cmd += ["-i"]
            proc = subprocess.Popen(
                cmd, stdin=subprocess.PIPE, env=xenv(),
            )
            try:
                proc.communicate(data, timeout=1.0)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.communicate()
        except Exception:
            self._send(500, b"xclip failed")
            return
        if self.path in ("/paste", "/paste-image"):
            # Give the X selection owner a moment, then send Ctrl+V to the
            # currently focused X11 window (the WeChat message input).
            time.sleep(0.15)
            try:
                subprocess.run(
                    ["xdotool", "key", "--clearmodifiers", "ctrl+v"],
                    env=xenv(), capture_output=True, timeout=2,
                )
            except Exception:
                self._send(500, b"xdotool failed")
                return
        self._send(204)

    def log_message(self, fmt, *args):
        pass


if __name__ == "__main__":
    port = int(os.environ.get("WECHAT_WEB_CLIP_PORT")
               or os.environ.get("WECHAT_CLIP_PORT")
               or "6090")
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()