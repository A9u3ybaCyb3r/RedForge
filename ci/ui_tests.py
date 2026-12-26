#!/usr/bin/env python3
"""Drives the real ./redforge menus through a pseudo-terminal with simulated key presses.

Everything runs with --dry-run in a throw-away HOME, so nothing is installed and
nothing outside the temp folder is touched. Standard library only.

Usage: ci/ui_tests.py [path-to-redforge]       exit 0 = all passed
"""
import fcntl
import os
import pty
import re
import select
import shutil
import signal
import struct
import sys
import tempfile
import termios
import time
from pathlib import Path

SCRIPT = str(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "redforge")
KEYS = {"up": "\x1b[A", "down": "\x1b[B", "right": "\x1b[C", "left": "\x1b[D", "enter": "\r",
        "space": " ", "esc": "\x1b", "pgdn": "\x1b[6~", "pgup": "\x1b[5~", "home": "\x1b[H", "end": "\x1b[F"}
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


class Session:
    """One redforge process attached to a pty."""

    def __init__(self, args=(), rows=40, cols=110, env=None):
        self.home = tempfile.mkdtemp(prefix="rf-ui-")
        e = dict(os.environ, TERM="xterm-256color", HOME=self.home, XDG_CONFIG_HOME=self.home + "/.config",
                 GOPATH=self.home + "/go", GOCACHE=self.home + "/.cache/go", NO_COLOR="")
        e.pop("NO_COLOR", None)
        e.pop("NO_TUI", None)
        e.update(env or {})
        self.buf = b""
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.chdir(self.home)
            signal.signal(signal.SIGINT, signal.SIG_DFL)  # a terminal never starts programs with Ctrl-C ignored; "&" in a script does
            os.execvpe("bash", ["bash", SCRIPT, *args], e)
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))
        self.alive = True

    def pump(self, seconds=0.3):
        end = time.time() + seconds
        while time.time() < end and self.alive:
            r, _, _ = select.select([self.fd], [], [], 0.05)
            if r:
                try:
                    d = os.read(self.fd, 65536)
                except OSError:
                    self.alive = False
                    break
                if not d:
                    self.alive = False
                    break
                self.buf += d

    def screen(self):
        """The last full frame, escape codes stripped."""
        txt = self.buf.decode("utf8", "replace")
        return ANSI.sub("", txt.split("\x1b[H")[-1])

    def settle(self, quiet=0.2, limit=3):
        """Read until nothing new arrives: on a busy machine a frame can come in pieces."""
        end, seen = time.time() + limit, -1
        while len(self.buf) != seen and self.alive and time.time() < end:
            seen = len(self.buf)
            self.pump(quiet)

    def raw(self):
        return self.buf.decode("utf8", "replace")

    def wait_for(self, text, timeout=25):
        end = time.time() + timeout
        while time.time() < end:
            self.pump(0.2)
            if text in self.screen():
                self.settle()
                return True
            if not self.alive:
                break
        return text in self.screen()

    def wait_text(self, text, timeout=25):
        """Like wait_for but searches everything printed since the start (for non-menu output)."""
        end = time.time() + timeout
        while time.time() < end:
            self.pump(0.2)
            if text in ANSI.sub("", self.raw()):
                return True
            if not self.alive:
                break
        return text in ANSI.sub("", self.raw())

    def send(self, *keys, settle=0.4):
        for k in keys:
            seen, end = len(self.buf), time.time() + 3
            os.write(self.fd, KEYS.get(k, k).encode())
            # on a busy machine the redraw can take longer than `settle`: wait for it to start
            while len(self.buf) == seen and self.alive and time.time() < end:
                self.pump(0.05)
            self.pump(settle)

    def cursor_line(self):
        for line in self.screen().splitlines():
            if "❯" in line:
                return line.split("❯", 1)[1].strip()
        return None

    def exited(self, timeout=8):
        end = time.time() + timeout
        while time.time() < end:
            self.pump(0.2)
            try:
                pid, _ = os.waitpid(self.pid, os.WNOHANG)
            except ChildProcessError:
                return True
            if pid:
                return True
        return False

    def close(self):
        try:
            os.kill(self.pid, signal.SIGKILL)
            os.waitpid(self.pid, 0)
        except (ProcessLookupError, ChildProcessError):
            pass
        try:
            os.close(self.fd)
        except OSError:
            pass
        shutil.rmtree(self.home, ignore_errors=True)


results = []


def goto(s, label, steps=60):
    """Move the cursor with the arrow keys until it sits on the row starting with `label`."""
    s.send("home")
    for _ in range(steps):
        if (s.cursor_line() or "").startswith(label):
            return True
        s.send("down", settle=0.12)
    return (s.cursor_line() or "").startswith(label)


def check(name, cond, detail=""):
    results.append((name, bool(cond)))
    print(("ok     - " if cond else "NOT OK - ") + name)
    if not cond and detail:
        for line in str(detail).splitlines()[:25]:
            print("         | " + line)


def with_session(fn, *a, **kw):
    s = Session(*a, **kw)
    try:
        fn(s)
    except Exception as exc:  # a crashed test must not hide the others
        check(fn.__name__ + " (no exception)", False, repr(exc) + "\n" + s.screen()[-1500:])
    finally:
        s.close()


# ── tests ────────────────────────────────────────────────────────

def t_main_menu_renders(s):
    ok = s.wait_for("SETUP")
    scr = s.screen()
    check("main menu: renders in the arrow-key UI", ok and "TOOLS BY CATEGORY" in scr and "KEEP CURRENT" in scr, scr)
    check("main menu: cursor starts on the first item", (s.cursor_line() or "").startswith("New VM setup") or (s.cursor_line() or "").startswith("New system setup"), s.cursor_line())
    check("main menu: no letter shortcuts are drawn beside items", not re.search(r"^ {2}[❯ ] [A-Z0-9=?] {1,2}[A-Za-z]", scr, re.M), scr)
    check("main menu: hint line has no letter-shortcut text", "shortcut" not in scr.lower(), scr)
    check("main menu: update + outdated entries exist", goto(s, "Check for outdated tools") and goto(s, "Update outdated tools"), s.screen())
    check("main menu: system upgrade entry exists", re.search(r"Upgrade (Kali|Parrot|the system) \(system packages\)", scr) is not None, scr)
    check("main menu: big RedForge logo on a tall terminal", "██████╗ ███████╗██████╗" in scr, scr)
    check("main menu: Identity entry under SETUP", [l.strip() for l in scr.splitlines()].index("SETUP") + 2 == next((i for i, l in enumerate(scr.splitlines()) if "Identity — your username + hostname" in l), -1), scr)
    check("main menu: dev toolchains entry exists (list scrolls to it)", goto(s, "pipx · Go · Rust · Nim"), s.cursor_line())


def t_arrows_move_cursor(s):
    s.wait_for("SETUP")
    first = s.cursor_line()
    s.send("down")
    second = s.cursor_line()
    s.send("down", "up")
    back = s.cursor_line()
    check("arrows: down moves the cursor", second and second != first, f"{first!r} -> {second!r}")
    check("arrows: up returns to the previous item", back == second, f"{back!r} vs {second!r}")
    s.send("end")
    last = s.cursor_line()
    check("arrows: End jumps to the last item (Quit)", last and last.startswith("Quit"), last)
    s.send("down")
    check("arrows: down at the bottom wraps to the top", s.cursor_line() == first, s.cursor_line())


def t_letters_do_nothing(s):
    s.wait_for("SETUP")
    before = s.cursor_line()
    s.send("t", "m", "d", "o", "p", "n", "u", "s", "r", "?")  # all former shortcuts
    after = s.cursor_line()
    check("letters: former shortcut keys no longer jump or act", before == after and s.alive and "SETUP" in s.screen(), f"{before!r} -> {after!r}")


def t_open_submenu_and_back(s):
    s.wait_for("SETUP")
    goto(s, "My toolset")
    s.send("enter")
    ok = s.wait_for("Modify my toolset", 10)
    scr = s.screen()
    check("submenu: Enter opens My toolset", ok and "Install my toolset" in scr and "Engagement install" in scr, scr)
    s.send("esc")
    ok = s.wait_for("TOOLS BY CATEGORY", 10)
    check("submenu: Esc returns to the main menu", ok, s.screen())
    check("submenu: cursor position is remembered on return", (s.cursor_line() or "").startswith("My toolset"), s.cursor_line())


def t_category_ticking(s):
    s.wait_for("SETUP")
    goto(s, "OSINT")
    s.send("enter")
    ok = s.wait_for("0 selected", 10)
    check("category: tool picker opens with nothing ticked", ok and "[ ]" in s.screen(), s.screen())
    s.send("space", "space")
    check("category: Space ticks and advances", "2 selected" in s.screen() and "[✔]" in s.screen(), s.screen())
    s.send("n")
    check("category: n clears the ticks", "0 selected" in s.screen(), s.screen())
    s.send("a")
    sel = re.search(r"(\d+) selected", s.screen())
    check("category: a ticks every tool that is not installed yet", sel is not None and int(sel.group(1)) >= 1, s.screen())
    s.send("n", "space", "enter")  # install one ticked tool (dry-run)
    ok = s.wait_text("Dry-run summary", 30)
    check("category: Enter runs the install for ticked tools (dry-run summary printed)", ok, ANSI.sub("", s.raw())[-1200:])
    check("category: dry-run never reports a real install", "Installed:" not in ANSI.sub("", s.raw()).split("Dry-run summary")[-1][:300], ANSI.sub("", s.raw())[-600:])


def t_toolset_editor_checklist(s):
    s.wait_for("SETUP")
    goto(s, "My toolset")
    s.send("enter")
    s.wait_for("Modify my toolset", 10)
    s.send("down", "down", "enter")  # Modify my toolset
    ok = s.wait_for("Modify my toolset", 10) and s.wait_for("selected", 10)
    scr = s.screen()
    check("toolset editor: checklist opens, grouped by category", ok and "OSINT" in scr and "selected" in scr, scr)
    n = re.search(r"(\d+) selected", scr)
    check("toolset editor: current toolset is pre-ticked", n is not None and int(n.group(1)) > 10, scr)
    s.send("esc")
    check("toolset editor: Esc cancels without saving", not Path(s.home, ".config/redforge/toolset.conf").exists())


def t_identity_menu(s):
    s.wait_for("SETUP")
    check("identity: reachable from the main menu", goto(s, "Identity — your username"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("STAGES (manual)", 10)
    scr = s.screen()
    check("identity: arrow-key screen with status, guided step, hostname and stages",
          ok and "Hostname" in scr and "Change username" in scr and "Change hostname only" in scr and "Fix leftover /home/kali paths" in scr and "Stage 2: rename" in scr and "Next step" in scr, scr)
    check("identity: no letter/number shortcuts", not re.search(r"^\s+[0-9A-Z]\) ", scr, re.M), scr)
    s.send("esc")
    check("identity: Esc returns to the main menu", s.wait_for("TOOLS BY CATEGORY", 10), s.screen())


def t_custom_tools(s):
    """Real save (throw-away HOME); every install question is answered no."""
    conf = s.home + "/.config/redforge/custom-tools.conf"
    s.wait_for("SETUP")
    check("custom: reachable from the main menu", goto(s, "My custom tools"), s.cursor_line())
    s.send("enter")
    check("custom: screen offers 'Add a tool'", s.wait_for("Add a tool…", 10), s.screen())
    s.send("enter")
    s.wait_text("Name:", 10)
    s.send("Gobuster\r", settle=0.8)
    check("custom: a built-in tool is recognised by name", s.wait_text("already has this tool: Gobuster", 10), ANSI.sub("", s.raw())[-800:])
    s.send("\r", settle=0.8)
    s.wait_for("Add a tool…", 10)
    s.send("enter")
    s.pump(1)
    s.send("My Tool\r", settle=0.8)
    s.send("apt install rf-no-such-pkg\r", settle=0.8)
    check("custom: asks for further commands", s.wait_text("Next command (Enter = done)", 10), ANSI.sub("", s.raw())[-800:])
    s.send("\r", settle=0.8)
    ok = s.wait_for("Which category?", 10)
    check("custom: category is picked with the arrows", ok and goto(s, "Reconnaissance"), s.screen())
    s.send("enter")
    s.wait_text("Short description", 10)
    s.send("Testing\r", settle=1.5)
    ok = s.wait_text("Save it?", 10)
    out = ANSI.sub("", s.raw())[-1500:]
    check("custom: summary shows the exact command, the check and the apt warning",
          ok and "sudo apt install -y rf-no-such-pkg" in out and "apt package 'rf-no-such-pkg'" in out and "isn't in this machine's apt repos" in out, out)
    s.send("y\r", settle=0.8)
    s.wait_text("personal toolset too", 10)
    s.send("n\r", settle=0.8)
    s.wait_text("Install it now?", 10)
    s.send("n\r", settle=0.8)
    saved = open(conf).read() if os.path.exists(conf) else ""
    check("custom: saved to custom-tools.conf", "[my_tool]" in saved and "check = apt:rf-no-such-pkg" in saved and "category = recon" in saved, saved)
    s.send("\r", settle=0.8)
    check("custom: the tool shows on the custom screen", s.wait_for("YOUR TOOLS", 10) and goto(s, "My Tool"), s.screen())
    s.send("enter")
    ok = s.wait_for("Remove from RedForge", 10)
    check("custom: the tool has install, edit and remove", ok and "Install" in s.screen() and "Edit" in s.screen(), s.screen())
    goto(s, "Edit")
    s.send("enter")
    s.wait_text("Edit My Tool", 10)
    s.send(" 2\r", settle=0.8)            # name is prefilled: append
    s.send("\r", "\r", "\r", settle=0.8)  # command, no more commands, check: keep
    s.wait_for("Which category?", 10)
    check("custom: edit starts on the current category", (s.cursor_line() or "").startswith("Reconnaissance"), s.screen())
    s.send("enter", settle=0.8)
    s.send("\r", settle=0.8)
    s.send("y\r", settle=0.8)
    s.wait_text("Install it now?", 5)
    s.send("n\r", settle=0.8)
    saved = open(conf).read()
    check("custom: edit keeps the key and changes the name", saved.count("[my_tool]") == 1 and "name = My Tool 2" in saved and "description = Testing" in saved, saved)


def t_move_and_retry(s):
    s.wait_for("SETUP")
    check("menu: 'Finish interrupted installs' is hidden when nothing is left", not goto(s, "Finish interrupted installs", 45), s.screen())
    check("menu: self-update entry", goto(s, "Update RedForge itself"), s.cursor_line())
    check("menu: export/import entry", goto(s, "Move my setup"), s.cursor_line())
    s.send("enter")
    s.wait_text("Choice (Enter = cancel)", 10)
    s.send("1\r", settle=0.8)
    check("menu: export from the menu (dry-run)", s.wait_text("would export your custom tools", 10), ANSI.sub("", s.raw())[-600:])


def t_terminal_menu(s):
    s.wait_for("SETUP")
    check("terminal: reachable from the main menu", goto(s, "Terminal background"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("ANY THEME'S TINT", 10)
    scr = s.screen()
    check("terminal: offers theme match, pure black, Kali default and every theme",
          ok and all(t in scr for t in ("Match my shell theme", "Pure black", "Kali default", "kali-red")), scr)
    goto(s, "Pure black")
    s.send("enter")
    ok = s.wait_for("How see-through?", 10)
    scr = s.screen()
    check("terminal: asks how see-through (solid … very see-through)", ok and "Solid" in scr and "Very see-through" in scr, scr)
    goto(s, "Slightly see-through")
    s.send("enter")
    ok = s.wait_text("Press Enter", 15)
    out = ANSI.sub("", s.raw())[-1500:]
    check("terminal: pure black at 10% (dry-run) — or a clear note without QTerminal",
          ok and ("colorScheme=RedForge-Black, TerminalTransparency=10" in out or "QTerminal isn't installed" in out), out)
    s.send("\r", settle=0.8)
    check("terminal: back on the terminal screen afterwards", s.wait_for("ANY THEME'S TINT", 10), s.screen())
    s.send("esc")
    check("terminal: Esc returns to the main menu", s.wait_for("SYSTEM & MORE", 10), s.screen())


def t_wallpaper_menu(s):
    s.wait_for("SETUP")
    check("wallpaper: reachable from the main menu", goto(s, "Wallpaper + login background"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("SHIPPED WITH REDFORGE", 10)
    scr = s.screen()
    check("wallpaper: lists the shipped image, another image and restore",
          ok and "Sith Darkside Hacker" in scr and "Use another image" in scr and "Restore the originals" in scr, scr)
    goto(s, "Use another image")
    s.send("enter")
    check("wallpaper: 'another image' asks for the path where it's stored", s.wait_text("Image path:", 10), ANSI.sub("", s.raw())[-800:])
    s.send(s.home + "\r", settle=0.8)
    check("wallpaper: a folder is refused with a hint", s.wait_text("is a folder", 5), ANSI.sub("", s.raw())[-800:])
    s.send(s.home + "/nope.png\r", settle=0.8)
    check("wallpaper: a missing file is refused", s.wait_text("No file at", 5), ANSI.sub("", s.raw())[-800:])
    img = os.path.join(s.home, "my wall.jpg")
    open(img, "wb").write(b"\xff\xd8\xff")
    s.send("'" + img + "'\r", settle=0.8)   # pasted with quotes, space in the name
    ok = s.wait_for("Where should my wall.jpg go?", 10)
    scr = s.screen()
    check("wallpaper: a valid image path asks where it goes (both / desktop / login)",
          ok and all(t in scr for t in ("Desktop wallpaper + login screen", "Desktop wallpaper only", "Login + lock screen only")), scr)
    s.send("esc")
    check("wallpaper: Esc on the target screen returns to the wallpaper screen", s.wait_for("SHIPPED WITH REDFORGE", 10), s.screen())
    # shipped image → desktop only (dry-run): no login-screen change
    goto(s, "Sith Darkside Hacker")
    s.send("enter")
    s.wait_for("Where should Sith-Darkside-Hacker.png go?", 10)
    check("wallpaper: 'Desktop wallpaper only' reachable", goto(s, "Desktop wallpaper only"), s.cursor_line())
    s.send("enter")
    ok = s.wait_text("Press Enter", 15)
    out = ANSI.sub("", s.raw())[-1500:]
    check("wallpaper: desktop only leaves the login screen alone", ok and "━━ Desktop wallpaper ━" in out and "greeter.conf and set" not in out, out)
    s.send("\r", settle=0.8)
    s.wait_for("SHIPPED WITH REDFORGE", 10)
    # login only
    goto(s, "Sith Darkside Hacker")
    s.send("enter")
    s.wait_for("Where should Sith-Darkside-Hacker.png go?", 10)
    goto(s, "Login + lock screen only")
    s.send("enter")
    ok = s.wait_text("Press Enter", 15)
    out = ANSI.sub("", s.raw())[-1500:]
    check("wallpaper: login only leaves the desktop alone", ok and "Login + lock screen background" in out and "XFCE backdrop" not in out and "gsettings" not in out, out)
    s.send("\r", settle=0.8)
    s.wait_for("SHIPPED WITH REDFORGE", 10)
    # restore asks what to restore
    goto(s, "Restore the originals")
    s.send("enter")
    ok = s.wait_for("What should be restored?", 10)
    check("wallpaper: restore asks what to restore", ok and "Desktop wallpaper only" in s.screen(), s.screen())
    s.send("esc")
    check("wallpaper: Esc on restore returns to the wallpaper screen", s.wait_for("SHIPPED WITH REDFORGE", 10), s.screen())
    s.send("esc")
    check("wallpaper: Esc returns to the main menu", s.wait_for("SYSTEM & MORE", 10), s.screen())


def t_toolchain_menu(s):
    s.wait_for("SETUP")
    check("toolchains: reachable with the arrows", goto(s, "pipx · Go · Rust · Nim"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("PYTHON APPS (PIPX)", 10)
    scr = s.screen()
    check("toolchains: menu opens with pipx, Go, Rust and Nim sections", ok and all(h in scr for h in ("GO", "RUST", "NIM")), scr)
    check("toolchains: Nim Windows package picker reachable", goto(s, "Packages for Windows"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("winim", 10)
    scr = s.screen()
    check("toolchains: Windows package picker lists winim with a description", ok and "Windows API" in scr and "selected" in scr, scr)
    s.send("esc")
    check("toolchains: picker Esc returns to the toolchain menu", s.wait_for("PYTHON APPS (PIPX)", 10), s.screen())
    s.send("esc")
    check("toolchains: Esc goes back to the main menu", s.wait_for("TOOLS BY CATEGORY", 10), s.screen())


def t_shell_prompt_picker(s):
    s.wait_for("SETUP")
    check("shell: picker reachable with the arrows", goto(s, "Shell — prompt style"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("1/5  Prompt style", 15)
    scr = s.screen()
    check("shell: style picker shows a live preview of the current prompt", ok and "live preview" in scr and "┌──(" in scr and "💀" in scr, scr)
    check("shell: busy preview shows the venv in the frame", "┌─.venv─(" in scr, scr)
    s.send("down", settle=0.8)
    scr = s.screen()
    check("shell: ↓ to Exegol re-renders the preview with a timestamp", (s.cursor_line() or "").startswith("Exegol") and re.search(r"\[\w{3} \d\d, \d{4} - \d\d:\d\d:\d\d", scr), scr)
    s.send("down", settle=0.8)
    scr = s.screen()
    check("shell: Pentest HUD preview shows VPN IP, target and failed exit code", "vpn 10.10.14.7" in scr and "target 10.129.2.5" in scr and "✘ 1" in scr, scr)
    s.send("enter")
    ok = s.wait_for("2/5  Color theme", 15)
    check("shell: Enter goes to the color theme screen", ok, s.screen())
    mark = len(s.buf)
    s.send("down", settle=0.8)
    check("shell: ↓ to matrix repaints the preview green on black (256-color 46 / bg 22)",
          (s.cursor_line() or "").startswith("matrix") and b"38;5;46" in s.buf[mark:], s.cursor_line())
    s.send("esc")
    check("shell: Esc on themes goes back to the style screen", s.wait_for("1/5  Prompt style", 10), s.screen())
    s.send("enter")
    s.wait_for("2/5  Color theme", 10)
    s.send("down", "enter")
    ok = s.wait_for("3/5  What the prompt shows", 15)
    scr = s.screen()
    ticked = [l.split("—")[0] for l in scr.splitlines() if "✔" in l and "—" in l]
    check("shell: parts screen starts with the style's own defaults ticked", ok and any("Client" in l for l in ticked) and any("VPN IP" in l for l in ticked) and not any("Git" in l for l in ticked) and "Git branch" in scr, scr)
    s.send("space", settle=1.0)      # Client off
    scr = s.screen()
    check("shell: unticking a part takes it out of the preview at once", "[acme]" not in scr and "target 10.129.2.5" in scr, scr)
    s.send("down", settle=1.0)
    scr = s.screen()
    check("shell: on VPN IP the preview shows a drop", (s.cursor_line() or "").find("VPN IP") >= 0 and "when the VPN drops" in scr and "✘ vpn down" in scr and "vpn 10.10.14.7" not in scr, scr)
    s.send("down", "space", settle=1.0)   # space already moved one down
    check("shell: ticking Git branch adds it to the preview", "⎇ main" in s.screen(), s.screen())
    s.send("enter")
    ok = s.wait_for("4/5  Extras", 15)
    scr = s.screen()
    check("shell: extras checklist lists helpers, zoxide, eza, atuin, engagements, safe history", ok and all(x in scr for x in ("Pentest helpers", "zoxide", "eza", "atuin", "Engagements", "Safe history", "Matching colors")), scr)
    s.send("end", settle=1.0)
    scr = s.screen()
    check("shell: on Matching colors the preview shows ls, bat and fzf", all(x in scr for x in ("loot/", "id_rsa", "# comment", "nxc smb")) and b"118;1mloot" in s.buf, scr)
    s.send("up", settle=1.0)
    scr = s.screen()
    check("shell: on Compact history the preview shows short lines, then the full prompt",
          re.search(r"\d\d:\d\d:\d\d [❯#] nmap -sV.*…output….*✘ 1 took 42s\s+│ \d\d:\d\d:\d\d [❯#] ls loot.*…output….*┌─.*└─", scr, re.S), scr)
    s.send("home", "down")
    check("shell: ↓ moves to zoxide in the extras checklist", "zoxide" in (s.cursor_line() or ""), s.cursor_line())
    s.send("space")
    s.send("enter")
    ok = s.wait_for("5/5  Same look in", 15)
    scr = s.screen()
    check("shell: last screen offers Bash, tmux and PowerShell; Bash is ticked", ok and all(x in scr for x in ("tmux", "PowerShell")) and any("Bash" in l and "✔" in l for l in scr.splitlines()), scr)
    s.send("esc")
    check("shell: Esc there goes back to the extras", s.wait_for("4/5  Extras", 10), s.screen())
    s.send("enter")
    s.wait_for("5/5  Same look in", 10)
    s.send("enter")
    ok = s.wait_for("Your shell", 15)
    scr = s.screen() if "Your shell" in s.screen() else ANSI.sub("", s.raw())
    check("shell: summary shows the chosen style, theme and extras", ok and "Pentest HUD · theme matrix" in scr and "target vpn git venv took exit clock" in scr and "helpers zoxide" in scr, scr[-1500:])
    check("shell: dry-run only describes the change", "[dry-run]" in scr and "would write prompt style 'hud'" in scr, scr[-1500:])
    check("shell: dry-run left ~/.zshrc and shell.conf untouched",
          not os.path.exists(s.home + "/.zshrc") and not os.path.exists(s.home + "/.config/redforge/shell.conf"), os.listdir(s.home))


def t_shell_own_colors(s):
    s.wait_for("SETUP")
    goto(s, "Shell — prompt style")
    s.send("enter")
    s.wait_for("1/5  Prompt style", 15)
    s.send("enter")
    s.wait_for("2/5  Color theme", 15)
    s.send("end", settle=0.8)
    check("colors: the theme screen ends with 'Make your own colors'", (s.cursor_line() or "").startswith("Make your own colors"), s.screen())
    s.send("enter")
    ok = s.wait_for("2/5  Your own colors", 15)
    check("colors: the editor starts on Frame with the current theme", ok and (s.cursor_line() or "").startswith("Frame") and "‹ kali-red ›" in s.screen(), s.screen())
    mark = len(s.buf)
    s.send("right", settle=0.8)
    check("colors: → changes the color and the preview at once", b"38;5;196m" in s.buf[mark:] and "███ red" in (s.cursor_line() or ""), s.cursor_line())
    s.send("up", "right", settle=0.8)
    check("colors: ←→ on the first row loads another theme's colors", "‹ matrix ›" in s.screen(), s.screen())
    s.send("down", "down", "enter")
    ok = s.wait_for("Color for: Username", 15)
    s.send("end", "enter")
    s.wait_text("0-255 or #rrggbb", 10)
    s.send("#ff8800", settle=0.2); s.send("enter")
    ok = s.wait_for("2/5  Your own colors", 15)
    check("colors: a typed web color becomes the nearest terminal color", ok and "███ orange" in (s.cursor_line() or "") or "███ color 208" in (s.cursor_line() or ""), s.screen())
    s.send("esc")
    check("colors: Esc drops the changes", s.wait_for("2/5  Color theme", 10) and "Make your own colors" in s.screen(), s.screen())
    s.send("end", "enter")
    s.wait_for("2/5  Your own colors", 15)
    s.send("right", "end", "enter")
    s.wait_for("3/5  What the prompt shows", 15)
    s.send("enter"); s.wait_for("4/5  Extras", 15)
    s.send("enter"); s.wait_for("5/5  Same look in", 15)
    s.send("enter")
    ok = s.wait_text("Your shell", 15)
    check("colors: the summary shows your own theme", ok and "theme custom" in ANSI.sub("", s.raw()), s.screen())


def t_shell_starship_screen(s):
    if not shutil.which("starship"):
        print("skip   - shell: Starship screen (starship not installed)")
        return
    s.wait_for("SETUP")
    goto(s, "Shell — prompt style")
    s.send("enter")
    s.wait_for("1/5  Prompt style", 15)
    s.send("end", settle=1.0)   # Starship is the last style (goto can't be used: previews contain ❯)
    s.send("enter")
    ok = s.wait_for("2/5  Starship look", 30)
    scr = s.screen()
    check("shell: Starship screen lists RedForge themes and Starship presets",
          ok and "RedForge color themes" in scr and "Starship's own presets" in scr, scr)
    check("shell: Starship preview is drawn by starship (user💀host segment)", "💀" in scr and "/tmp/engagements/acme" in scr, scr)
    mark = len(s.buf)
    s.send("down", settle=1.0)
    check("shell: ↓ on the Starship screen re-renders it (matrix green)", b"38;5;46" in s.buf[mark:], s.cursor_line())


def t_shell_styles_preview_entry(s):
    s.wait_for("SETUP")
    check("styles: 'Preview all styles and themes' reachable with the arrows", goto(s, "Preview all styles"), s.cursor_line())
    s.send("enter")
    end = time.time() + 60
    while time.time() < end:   # without starship/fonts it first offers to install them: decline
        s.pump(0.3)
        txt = ANSI.sub("", s.raw())
        if "Prompt styles" in txt:
            break
        if re.search(r"\[[yY]/[nN]\]:? *$", txt.rstrip("\n")):
            s.send("n\r")
    s.pump(2)
    txt = ANSI.sub("", s.raw())
    check("styles: preview opens with styles and themes", "Prompt styles" in txt and "┌──(" in txt, txt[-1500:])
    paged = shutil.which("less") is not None
    if paged:
        s.send("G", settle=1.0)  # less: jump to the end
    else:
        s.wait_text("Press Enter to continue", 30)
    txt = ANSI.sub("", s.raw())
    check("styles: the end of the preview says nothing was changed", "Nothing was changed" in txt, txt[-1500:])
    s.send("q" if paged else "enter")
    check("styles: q returns to the main menu", s.wait_for("Preview all styles", 15) and "SYSTEM & MORE" in s.screen(), s.screen()[-1500:])
    check("styles: preview wrote no ~/.zshrc or shell.conf",
          not os.path.exists(s.home + "/.zshrc") and not os.path.exists(s.home + "/.config/redforge/shell.conf"), os.listdir(s.home))


def t_quit_restores_terminal(s):
    s.wait_for("SETUP")
    s.send("esc", settle=0.8)
    done = s.exited()
    raw = s.raw()
    enter_alt, leave_alt = raw.rfind("\x1b[?1049h"), raw.rfind("\x1b[?1049l")
    check("quit: Esc on the main menu exits", done)
    check("quit: leaves the alternate screen and shows the cursor again", leave_alt > enter_alt >= 0 and raw.rfind("\x1b[?25h") > raw.rfind("\x1b[?25l"), raw[-300:])


def t_ctrl_c_restores_terminal(s):
    s.wait_for("SETUP")
    s.send("\x03", settle=0.8)
    done = s.exited()
    raw = s.raw()
    check("Ctrl-C: exits and restores the terminal", done and raw.rfind("\x1b[?1049l") > raw.rfind("\x1b[?1049h"), raw[-300:])


def t_system_menu(s):
    s.wait_for("SETUP")
    goto(s, "System & maintenance")
    check("system menu: reachable with the arrows", (s.cursor_line() or "").startswith("System & maintenance"), s.cursor_line())
    s.send("enter")
    ok = s.wait_for("FIXES", 10)
    check("system menu: opens (apt + fixes sections)", ok and "apt update" in s.screen(), s.screen())
    check("system menu: has the full-upgrade and preview entries", "full-upgrade, with plan" in s.screen() and "upgrade" in s.screen().lower(), s.screen())
    s.send("esc")
    check("system menu: Esc goes back", s.wait_for("My custom tools", 10) and (s.cursor_line() or "").startswith("System & maintenance"), s.screen())


def t_small_terminal_scrolls(s):
    s.wait_for("SETUP", 15)
    s.send("end")
    check("small terminal (80x16): list scrolls and still reaches the last item", (s.cursor_line() or "").startswith("Quit") and re.search(r"\d+/\d+", s.screen()) is not None, s.screen())


def t_piped_falls_back_to_plain():
    import subprocess
    home = tempfile.mkdtemp(prefix="rf-plain-")
    try:
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=home + "/.config")
        p = subprocess.run(["bash", SCRIPT, "--no-color"], input="q\n", capture_output=True, text=True, env=env, timeout=120)
        out = p.stdout + p.stderr
        check("plain fallback: piped stdin gets the numbered menu (no arrow UI)", "SYSTEM & VM SETUP" in out and "N) " in out and "\x1b[?1049h" not in out, out[-800:])
        check("plain fallback: quits cleanly on q", p.returncode == 0 and "Bye." in out, out[-400:])
    finally:
        shutil.rmtree(home, ignore_errors=True)


def t_plain_flag_on_tty(s):
    ok = s.wait_for("Choice (number or letter)", 25)
    check("--plain on a terminal: numbered menu instead of arrows", ok and "❯" not in s.screen(), s.screen())
    s.send("q\r")
    check("--plain: q quits", s.exited())


DRY = ["--dry-run"]
SESSIONS = [(fn, DRY, {}) for fn in (
    t_main_menu_renders, t_arrows_move_cursor, t_letters_do_nothing, t_open_submenu_and_back, t_category_ticking,
    t_toolset_editor_checklist, t_system_menu, t_identity_menu, t_move_and_retry, t_terminal_menu, t_wallpaper_menu,
    t_toolchain_menu, t_shell_prompt_picker, t_shell_own_colors, t_shell_starship_screen, t_shell_styles_preview_entry,
    t_quit_restores_terminal, t_ctrl_c_restores_terminal)]
SESSIONS += [(t_custom_tools, [], {}), (t_small_terminal_scrolls, DRY, {"rows": 16, "cols": 80}),
             (t_plain_flag_on_tty, DRY + ["--plain"], {}), (t_piped_falls_back_to_plain, None, {})]


def run_parallel(jobs):
    """Each test has its own process, terminal and HOME, so they can overlap. RF_UI_JOBS=1 runs them in turn."""
    import subprocess
    from concurrent.futures import ThreadPoolExecutor

    def one(i):
        p = subprocess.run([sys.executable, "-B", "-I", os.path.abspath(__file__), SCRIPT, "--only", str(i)], capture_output=True, text=True)
        out = p.stdout + p.stderr
        if p.returncode and "NOT OK" not in out or "ran-to-the-end" not in out:
            out += "NOT OK - " + SESSIONS[i][0].__name__ + " (did not run to the end)\n"
        return out.replace("ran-to-the-end\n", "")   # no checks at all is fine: a test may skip itself
    with ThreadPoolExecutor(jobs) as pool:
        out = "".join(pool.map(one, range(len(SESSIONS))))
    good, bad = len(re.findall(r"^ok ", out, re.M)), len(re.findall(r"^NOT OK", out, re.M))
    print(out + f"\nui_tests: {good}/{good + bad} passed")
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) > 3 and sys.argv[2] == "--only":
        fn, args, kw = SESSIONS[int(sys.argv[3])]
        with_session(fn, args, **kw) if args is not None else fn()
        print("ran-to-the-end")
        sys.exit(0 if all(ok for _, ok in results) else 1)
    sys.exit(run_parallel(max(1, int(os.environ.get("RF_UI_JOBS", "3")))))
