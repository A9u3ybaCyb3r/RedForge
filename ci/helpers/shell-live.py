#!/usr/bin/env python3
"""The generated ~/.zshrc, used for real: interactive zsh sessions in pseudo-terminals, each with a
throw-away HOME. Checks the Enter timestamp, command durations, exit codes, the shared target, and
that apply → remove gives back the original file. Usage: shell-live.py <redforge>   (PASS/FAIL lines)"""
import fcntl, os, pty, re, select, shutil, struct, subprocess, sys, tempfile, termios, time
from concurrent.futures import ThreadPoolExecutor

RF = os.path.realpath(sys.argv[1])
TOP = tempfile.mkdtemp(prefix="rf-shell-")
SKEL = "# mine, first\nalias keep=true\n\nexport MINE=1\n# mine, last\n"
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()=>].?|[\x08\r]")
out = []


def check(name, ok, detail=""):
    out.append(("PASS " if ok else "FAIL ") + name + ("" if ok else " — " + repr(detail)[-500:]))


def home(name):
    h = f"{TOP}/{name}"
    os.makedirs(h + "/.config")
    open(h + "/.zshrc", "w").write(SKEL)
    return h


def env(h, **kw):
    e = {k: v for k, v in os.environ.items() if not k.startswith(("RF_", "TARGET", "ZDOTDIR", "SUDO_"))}
    return dict(e, HOME=h, XDG_CONFIG_HOME=h + "/.config", TERM="xterm-256color", NO_TUI="1", SHELL=shutil.which("zsh"), **kw)


def rf(h, *a):
    p = subprocess.run(["bash", RF, "--no-color", *a], env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    return p.stdout + p.stderr


def setup(name, style, extras="helpers"):
    h = home(name)
    o = rf(h, "shell", "--style", style, "--theme", "kali-red", "--extras", extras)
    rc = open(h + "/.zshrc").read()
    # never the real /run/user file of whoever runs the tests
    rc2 = rc.replace('RF_TFILE="/run/user/${SUDO_UID:-$UID}"', f'RF_TFILE="{TOP}/run"')
    os.makedirs(TOP + "/run", exist_ok=True)
    open(h + "/.zshrc", "w").write(rc2)
    return h, o, rc


class Zsh:
    def __init__(self, h, cols=120, **kw):
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.chdir(h)
            os.execvpe("zsh", ["zsh", "-d", "-i"], env(h, **kw))
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, cols, 0, 0))
        self.read(1.5)

    def read(self, t, until=None):
        b, end = b"", time.time() + t
        while time.time() < end:
            if select.select([self.fd], [], [], 0.05)[0]:
                try:
                    b += os.read(self.fd, 65536)
                except OSError:
                    break
            elif until and until in ANSI.sub("", b.decode(errors="replace")):
                break
        return ANSI.sub("", b.decode(errors="replace"))

    def run(self, line, t=1.2, until=None):
        os.write(self.fd, line.encode())
        self.read(0.3)
        os.write(self.fd, b"\r")
        return self.read(t, until)

    def close(self):
        try:
            os.write(self.fd, b"\x03exit\r"); self.read(0.3); os.kill(self.pid, 9)
        except OSError:
            pass
        os.waitpid(self.pid, 0); os.close(self.fd)


def t_style(style):
    h, o, _ = setup(style, style)
    z = Zsh(h)
    z.read(2.3)                       # sit at the prompt: its own clock is now 2+ seconds old
    z.run("true", 0)
    now = time.time()
    seen = z.read(1)
    # the stamp is on the redrawn prompt of the command line, before the next prompt
    stamps = re.findall(r"\d\d:\d\d:\d\d", seen)
    ok = bool(stamps) and stamps[0] in {time.strftime("%H:%M:%S", time.localtime(now + d)) for d in (-1, 0, 1)}
    check(f"{style}: shows the time Enter was pressed, not when the prompt appeared", ok, (stamps, time.strftime("%X", time.localtime(now)), seen))
    seen = z.run("sleep 2.2", 5, "took")
    check(f"{style}: slow commands show how long they took", "took 2s" in seen, seen)
    seen = z.run("print quick", 1)
    check(f"{style}: the duration is gone after a quick command", "took" not in seen.split("quick\n")[-1], seen)
    if style in ("hud", "minimal", "powerline"):
        z.run("(exit 7)", 1)
        seen = z.run("print next", 1)
        check(f"{style}: the redraw keeps the exit code", "✘ 7" in seen.split("next\n")[0] and "✘" not in seen.split("next\n")[-1], seen)
    seen = z.run("print rc=$?-ok", 1)
    check(f"{style}: $? still belongs to your command", "rc=0-ok" in seen, seen)
    check(f"{style}: no zsh errors", not re.search(r"zsh:|command not found|bad (sub|math)|_rf|no such", seen + o), seen + o)
    z.close()


def t_narrow():
    h, _, _ = setup("narrow", "classic")
    z = Zsh(h, cols=34)
    seen = z.run("print one; print two", 1.2)
    check("narrow window: output is complete after the redraw", re.search(r"\none\n+two\n", seen) is not None, seen)
    z.close()


def t_target():
    h, _, rc = setup("target", "hud")
    f = TOP + "/run/redforge-target"
    a, b = Zsh(h), Zsh(h)
    seen = a.run("settarget 10.9.8.7")
    check("target: settarget confirms", "TARGET=10.9.8.7" in seen and "target 10.9.8.7" in seen, seen)
    check("target: the file is private", oct(os.stat(f).st_mode & 0o777) == "0o600")
    seen = b.run("print T=$TARGET.")
    check("target: a terminal that was already open uses it in its very next command", "T=10.9.8.7." in seen, seen)
    c = Zsh(h)
    check("target: a new terminal has it", "T=10.9.8.7." in c.run("print T=$TARGET."))
    c.run("settarget --here dc01.lab.local")
    check("target: --here stays in one terminal", "T=dc01.lab.local." in c.run("print T=$TARGET.") and "T=10.9.8.7." in b.run("print T=$TARGET."))
    c.run("unsettarget")
    check("target: unsettarget after --here goes back to the shared one", "T=10.9.8.7." in c.run("print T=$TARGET."))
    seen = a.run("settarget '$(touch pwned)'")
    check("target: something that isn't a host is refused", "doesn't look like" in seen and open(f).read() == "10.9.8.7\n", seen)
    open(f, "w").write("x$(touch " + h + "/pwned)`id`%F{red}\n")
    b.run("print T=$TARGET.")
    check("target: a tampered file is ignored and never run", "T=10.9.8.7." in b.run("print T=$TARGET.") and not os.path.exists(h + "/pwned"))
    a.run("settarget 10.1.1.1"); a.run("unsettarget")
    check("target: unsettarget clears it everywhere", "T=." in b.run("print T=$TARGET.") and "T=." in c.run("print T=$TARGET."))
    d = Zsh(h, TARGET="10.5.5.5", RF_TARGET_SHARED="10.5.5.5")
    check("target: an old value inherited from a long-running tmux is dropped", "T=." in d.run("print T=$TARGET."))
    e = Zsh(h, TARGET="10.6.6.6")
    check("target: a TARGET you exported yourself is kept", "T=10.6.6.6." in e.run("print T=$TARGET."))
    for z in (a, b, c, d, e):
        z.close()


def t_files():
    # apply twice, remove → byte-identical, also through a symlink
    h = home("files")
    os.rename(h + "/.zshrc", h + "/dot"); os.symlink("dot", h + "/.zshrc")
    os.makedirs(h + "/.config/redforge")
    rf(h, "shell", "--style", "classic"); rf(h, "shell", "--style", "minimal", "--extras", "helpers,eza" if shutil.which("eza") else "helpers")
    rc = open(h + "/dot").read()
    check("files: applying twice leaves one block and no extra blank lines", rc.count("# redforge-prompt-start") == 1 and "\n\n\n" not in rc, rc[:900])
    o = rf(h, "shell", "remove")
    check("remove: needs a yes", "--yes" in o and open(h + "/dot").read() == rc, o)
    o = rf(h, "--dry-run", "shell", "remove")
    check("remove: dry-run changes nothing", open(h + "/dot").read() == rc, o)
    o = rf(h, "--yes", "shell", "remove")
    check("remove: ~/.zshrc is exactly what it was", open(h + "/dot").read() == SKEL, open(h + "/dot").read() + o)
    check("remove: a symlinked ~/.zshrc stays a symlink", os.path.islink(h + "/.zshrc"))
    check("remove: a second time says there's nothing", "no RedForge shell setup" in rf(h, "--yes", "shell", "remove"))

    # every extra at once, as real commands on PATH
    h = home("extras"); b = h + "/bin"; os.mkdir(b)
    for c in ("zoxide", "eza", "atuin", "batcat"):
        open(f"{b}/{c}", "w").write("#!/bin/sh\nexit 0\n"); os.chmod(f"{b}/{c}", 0o755)
    p = subprocess.run(["bash", RF, "--no-color", "shell", "--style", "classic", "--extras", "helpers,zoxide,eza,atuin", "--also", "bash"],
                       env=dict(env(h), PATH=b + ":" + os.environ["PATH"]), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    rc = open(h + "/.zshrc").read()
    check("extras: all of them together are written and accepted", "doesn't parse" not in p.stdout and all(x in rc for x in ("zoxide init", "alias ll='eza", "atuin init")), p.stdout[-1500:])
    p = subprocess.run(["bash", "-i", "-c", "alias ll; type serve"], env=dict(env(h), PATH=b + ":" + os.environ["PATH"]), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    check("extras: eza and the helpers work in Bash too", "eza" in p.stdout and "function" in p.stdout, p)

    # a hand-damaged block must never swallow the rest of the file
    h = home("damaged")
    open(h + "/.zshrc", "w").write("# redforge-prompt-start\nPROMPT=x\nalias precious=1\n")
    o = rf(h, "shell", "--style", "classic")
    check("damaged block: lines after a missing end marker survive", "alias precious=1" in open(h + "/.zshrc").read() and "without its" in o, o)
    rf(h, "shell", "--style", "minimal")
    check("damaged block: and they survive the next run too", "alias precious=1" in open(h + "/.zshrc").read())

    # backups: the first one and the 5 newest; never anyone else's files
    h = home("backups")
    old = [f"{h}/.zshrc.bak.17{i:08d}" for i in range(8)]
    for p in old + [h + "/.zshrc.bak.mine"]:
        open(p, "w").write(p)
    rf(h, "shell", "--style", "classic")
    left = sorted(x for x in os.listdir(h) if x.startswith(".zshrc.bak."))
    check("backups: the original and the 5 newest are kept", len(left) == 7 and os.path.exists(old[0]) and not os.path.exists(old[1]) and os.path.exists(old[7]), left)
    check("backups: a file you named yourself is never deleted", os.path.exists(h + "/.zshrc.bak.mine"))
    o = subprocess.run(["bash", RF, "--no-color", "shell", "restore"], env=env(h), input="6\n", capture_output=True, text=True).stdout
    check("restore: works for the oldest backup", open(h + "/.zshrc").read() == old[0] or "17000000" in open(h + "/.zshrc").read(), o)


jobs = [lambda s=s: t_style(s) for s in ("classic", "exegol", "hud", "minimal", "powerline")] + [t_narrow, t_target, t_files]


def guard(f):
    try:
        f()
    except Exception as exc:
        check(f"{getattr(f, '__name__', f)} ran to the end", False, repr(exc))


try:
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(guard, jobs))
finally:
    shutil.rmtree(TOP, ignore_errors=True)
print("\n".join(out))
