#!/usr/bin/env python3
"""Bash, tmux and PowerShell with RedForge's look, used for real. Every shell runs in a private tmux
server, so the checks read what is actually on the screen. Throw-away HOMEs; the user's own tmux
server and target file are never touched. Usage: shell-more-live.py <redforge>   (PASS/FAIL/SKIP lines)"""
import glob, os, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor

RF = os.path.realpath(sys.argv[1])
TOP = tempfile.mkdtemp(prefix="rf-more-")
os.makedirs(TOP + "/run")
PWSH = shutil.which("pwsh")
KALI_RC = '# mine\nNEWLINE_BEFORE_PROMPT=yes\n[ "$NEWLINE_BEFORE_PROMPT" = yes ] && PROMPT_COMMAND="PROMPT_COMMAND=echo"\nalias keep=true\n'
FILES = {"bash": ".bashrc", "tmux": ".tmux.conf", "pwsh": ".config/powershell/Microsoft.PowerShell_profile.ps1"}
ORIG = {"bash": KALI_RC, "tmux": "set -g mouse on\n", "pwsh": 'function prompt { "KALI> " }\n'}
CLOCK = r"\d\d:\d\d:\d\d"
out = []


def check(name, ok, detail=""):
    out.append(("PASS " if ok else "FAIL ") + name + ("" if ok else " — " + repr(detail)[-700:]))


def env(h, **kw):
    e = {k: v for k, v in os.environ.items() if not k.startswith(("RF_", "TARGET", "TMUX", "SUDO_", "VIRTUAL_ENV", "PROMPT_COMMAND"))}
    return dict(e, HOME=h, XDG_CONFIG_HOME=h + "/.config", TERM="xterm-256color", LANG="C.UTF-8", LC_ALL="C.UTF-8", NO_TUI="1",
                SHELL=shutil.which("zsh"), TMUX_TMPDIR=h, POWERSHELL_TELEMETRY_OPTOUT="1", POWERSHELL_UPDATECHECK="Off", **kw)


def rf(h, *a):
    p = subprocess.run(["bash", RF, "--no-color", *a], env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    return p.stdout + p.stderr


def read(h, t):
    try:
        return open(f"{h}/{FILES[t]}").read()
    except FileNotFoundError:
        return None


def setup(name, style, also, extras="helpers"):
    h = f"{TOP}/{name}"
    os.makedirs(h + "/.config/powershell")
    open(h + "/.zshrc", "w").write("# z\n")
    for t in FILES:
        open(f"{h}/{FILES[t]}", "w").write(ORIG[t])
    o = rf(h, "shell", "--style", style, "--theme", "blood", "--extras", extras, "--also", also)
    for f in list(FILES.values()) + [".config/redforge/tmux-status.sh"]:   # a target file of our own
        p = f"{h}/{f}"
        if os.path.exists(p):
            s = open(p).read()
            for real in ("/run/user/${SUDO_UID:-$UID}", "/run/user/$(id -u)", "/run/user/$(& id -u)"):
                s = s.replace(real, TOP + "/run")
            open(p, "w").write(s)
    return h, o


class Screen:
    """A shell in its own tmux server; no user configuration unless `conf` is given."""
    def __init__(self, h, cmd, cols=110, rows=40, conf="/dev/null", **kw):
        self.h, self.e = h, env(h, **kw)
        self.sock = f"{h}/s{time.monotonic_ns()}"
        self.t("-f", conf, "new-session", "-d", "-x", str(cols), "-y", str(rows), "-c", h, cmd)

    def t(self, *a):
        return subprocess.run(["tmux", "-S", self.sock, *a], env=self.e, capture_output=True, text=True).stdout

    def text(self, join=False):   # join: wrapped lines as one
        return self.t("capture-pane", "-p", *(["-J"] if join else []))

    def wait(self, pattern, timeout=15):
        end = time.time() + timeout
        while time.time() < end:
            if re.search(pattern, self.text(), re.M):
                time.sleep(0.25)
                return self.text()
            time.sleep(0.1)
        return self.text()

    def run(self, line, until=None, timeout=10):
        """Type a line, press Enter, wait for a marker (or a fresh prompt) and return the screen."""
        self.t("send-keys", "-l", line)
        time.sleep(0.35)
        self.t("send-keys", "Enter")
        time.sleep(0.6)
        return self.wait(until, timeout) if until else self.text()

    def close(self):
        self.t("kill-server")


def line_with(scr, text):
    return next((l for l in scr.splitlines() if text in l), "")


ROOT = os.geteuid() == 0   # containers run this as root, whose prompts end in #
E, CH = (r"(PS)?#", "#") if ROOT else (r"(PS>|\$)", "❯")
PROMPT_END = {"classic": rf"└─{E} ?$", "exegol": rf"~ {E} ?$", "hud": rf"─{E} ?$", "minimal": rf"~ {CH} ?$", "powerline": rf"^(PS )?{CH} ?$"}


def t_shell(sh, style):
    n = f"{sh} {style}"
    h, o = setup(f"{sh}-{style}", style, sh)
    s = Screen(h, "bash" if sh == "bash" else "pwsh -NoLogo")
    scr = s.wait(PROMPT_END[style], 25)
    check(f"{n}: prompt appears", re.search(PROMPT_END[style], scr, re.M), scr + o[-400:])
    time.sleep(1.2)
    scr = s.run("echo first-one", r"^first-one")
    now = {time.strftime("%H:%M:%S", time.localtime(time.time() - d)) for d in range(0, 5)}
    lines = scr.splitlines()
    i = next((k for k, l in enumerate(lines) if "echo first-one" in l), 0)
    near = lines[i] if sh == "bash" or style in ("exegol", "minimal") else lines[i - 1]
    stamps = re.findall(CLOCK, near)
    check(f"{n}: the time of Enter is on the command's own prompt", stamps and stamps[-1] in now, (near, now, scr))
    check(f"{n}: the output follows directly, nothing overwritten", i + 1 < len(lines) and lines[i + 1] == "first-one", scr)
    s.run("sleep 2.1", r"took 2s", 8)
    scr = s.text()
    check(f"{n}: slow commands show how long they took", "took 2s" in scr, scr)
    s.t("send-keys", "C-l"); time.sleep(0.4)
    s.run("bash -c 'exit 7'")
    if style in ("hud", "minimal", "powerline"):
        check(f"{n}: a failed command shows its code", "✘ 7" in s.wait("✘ 7", 5), s.text())
    scr = s.run("echo rc=$?-$LASTEXITCODE." if sh == "pwsh" else "echo rc=$?.", r"^rc=")
    check(f"{n}: the exit code is still yours to read", re.search(r"^rc=False-7\.$" if sh == "pwsh" else r"^rc=7\.$", scr, re.M), scr)
    # at the bottom of the window every line scrolls: the redraw must still land in the right place
    s.run("seq 60"); s.wait(r"^60$", 5)
    scr = s.run("echo at-bottom", r"^at-bottom")
    tail = scr[scr.rfind("60\n"):]
    check(f"{n}: at the bottom of the window too", tail.startswith("60\n") and tail.count("echo at-bottom") == 1 and tail.count("\nat-bottom") == 1 and re.search(CLOCK, tail), tail)
    check(f"{n}: no errors on screen", not re.search(r"command not found|syntax error|Exception|not recognized|bad ", scr + o), scr + o)
    s.close()


def t_bash_edges():
    h, _ = setup("bash-edges", "classic", "bash")
    evil = h + "/$(touch pwned)`touch pwned2`"
    os.makedirs(evil + "/venv$(touch pwned3)")
    s = Screen(h, "bash", cols=60, VIRTUAL_ENV=evil + "/venv$(touch pwned3)")
    s.wait(r"└─[$#]")
    s.run("cd '$(touch pwned)`touch pwned2`'"); s.run("true"); s.run("true")
    bad = [f for r, _, fs in os.walk(h) for f in fs if f.startswith("pwned")]
    check("bash: a folder or venv name with $(…) in it is never run", not bad and "touch pwned" in s.text(), (bad, s.text()))
    s.run("cd ~; clear")
    scr = s.run("echo aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-end", r"-end"); scr = s.text(join=True)
    check("bash: a wrapped command isn't overwritten by the time", scr.count("a" * 84 + "-end") == 2 and re.search(rf"^{CLOCK}$", scr, re.M), scr)
    scr = s.run("echo some-word >/dev/null"); scr = s.run('echo "last=$_"', "^last=")
    check("bash: $_ still works", re.search(r"^last=some-word$", scr, re.M), scr)
    s.run("trap 'true mine' DEBUG"); s.run("source ~/.bashrc")
    scr = s.run("trap -p DEBUG; echo n=$(grep -o rf_prompt <<<\"${PROMPT_COMMAND[*]}\" | wc -l)", "^n=")
    check("bash: your own DEBUG trap is kept, and loading ~/.bashrc twice is fine", "true mine" in scr and "\nn=1" in scr, scr)
    s.close()
    p = subprocess.run(["bash", "-c", "source ~/.bashrc; echo ok"], env=env(h), capture_output=True, text=True)
    check("bash: scripts that load ~/.bashrc print nothing extra", p.stdout == "ok\n" and not p.stderr, p)
    if shutil.which("starship"):
        h, _ = setup("bash-starship", "starship", "bash")
        s = Screen(h, "bash"); s.run("true"); s.run("true")
        scr = s.run("sleep 2.1", "⏱", 8)
        check("bash: Starship keeps working after the first prompt", scr.count("💀") >= 3 and "⏱" in scr, scr)
        s.close()


def t_target():
    h, _ = setup("target", "classic", "bash,tmux" + (",pwsh" if PWSH else ""))
    f = TOP + "/run/redforge-target"
    b = Screen(h, "bash"); b.wait(r"└─[$#]")
    p = Screen(h, "pwsh -NoLogo") if PWSH else None
    if p:
        p.wait("PS[>#]", 25)
    status = lambda: subprocess.run(["sh", h + "/.config/redforge/tmux-status.sh"], env=env(h), capture_output=True, text=True).stdout
    scr = b.run("settarget 10.9.8.7", "TARGET=10")
    check("target: bash sets it", "TARGET=10.9.8.7" in scr and open(f).read() == "10.9.8.7\n" and oct(os.stat(f).st_mode & 0o777) == "0o600", scr)
    check("target: tmux's status bar shows it", "target 10.9.8.7" in status(), status())
    if p:
        scr = p.run('echo "T=$TARGET E=$env:TARGET."', "^T=")
        check("target: PowerShell already open uses it in its next command", "\nT=10.9.8.7 E=10.9.8.7." in scr, scr)
        scr = p.run("settarget 10.1.2.3", "TARGET=10.1.2.3")
        check("target: PowerShell sets it, privately", open(f).read() == "10.1.2.3\n" and oct(os.stat(f).st_mode & 0o777) == "0o600", scr)
        scr = b.run("echo T=$TARGET.", "^T=")
        check("target: bash already open uses it in its next command", "\nT=10.1.2.3." in scr, scr)
        scr = p.run("settarget 'x;$(id)'", "look like")
        check("target: PowerShell refuses what isn't a host", open(f).read() == "10.1.2.3\n", scr)
    scr = b.run("settarget 'a#(id)'", "look like")
    check("target: bash refuses what isn't a host", "look like" in scr and "#" not in open(f).read(), scr)
    open(f, "w").write("#(touch " + h + "/pwned)\n")
    check("target: tmux never sees a tampered file", "#(" not in status() and "target" not in status(), status())
    if p:
        p.run("unsettarget")
    else:
        b.run("unsettarget")
    b.t("send-keys", "C-l"); time.sleep(.3)
    b.run("true"); scr = b.run("echo U=$TARGET.", "^U=")
    check("target: unsettarget clears it everywhere", not os.path.exists(f) and "\nU=." in scr, scr)
    b.close()
    if p:
        p.close()


def t_tmux():
    h, o = setup("tmux", "classic", "tmux")
    conf = f"{h}/{FILES['tmux']}"
    s = Screen(h, "sh", conf=conf)
    time.sleep(0.5)
    opt = s.t("show", "-gv", "status-right") + s.t("show", "-gv", "status-style") + s.t("show", "-gv", "mouse")
    check("tmux: the config loads, with your own settings", "tmux-status.sh" in opt and "bg=colour234" in opt and "on" in opt, opt + o)
    p = subprocess.run(["tmux", "-S", s.sock, "source-file", conf], env=env(h), capture_output=True, text=True)
    check("tmux: no errors in it", p.returncode == 0 and not p.stderr + p.stdout, p)
    s.close()
    # RedForge finds a running server (the default socket in this HOME) and updates it
    e = env(h)
    subprocess.run(["tmux", "-f", conf, "new-session", "-d", "sh"], env=e)
    show = lambda k: subprocess.run(["tmux", "show", "-gv", k], env=e, capture_output=True, text=True).stdout.strip()
    o = rf(h, "shell", "--theme", "matrix")
    check("tmux: running sessions change with the theme", "bg=colour22" in show("status-style") and "already" in o, show("status-style") + o)
    rf(h, "--yes", "shell", "remove")
    check("tmux: running sessions go back to normal after remove", "colour" not in show("status-style") and "tmux-status" not in show("status-right") and show("mouse") == "on", show("status-style"))
    check("tmux: the status script is gone too", not os.path.exists(h + "/.config/redforge/tmux-status.sh"))
    subprocess.run(["tmux", "kill-server"], env=e)


def t_files():
    also = "bash,tmux" + (",pwsh" if PWSH else "")
    h, o = setup("files", "minimal", also)
    ts = also.split(",")
    check("files: one block each", all(read(h, t).count(f"# redforge-{t}-start") == 1 for t in ts), o)
    rf(h, "shell", "--style", "classic")
    check("files: a new style without --also reaches them all, still one block", all(read(h, t).count(f"# redforge-{t}-start") == 1 for t in ts) and "style: classic" in read(h, "bash"))
    rf(h, "shell", "--also", "bash")
    check("files: leaving one out takes RedForge out of it, and keeps the rest", all(read(h, t) == ORIG[t] for t in ts if t != "bash") and "redforge-bash" in read(h, "bash"), read(h, "tmux"))
    b = [open(f"{h}/{FILES[t]}").read() for t in FILES]
    o = rf(h, "--dry-run", "shell", "--also", also)
    check("files: dry-run changes nothing and says what it would do", b == [open(f"{h}/{FILES[t]}").read() for t in FILES] and "would write the same look" in o, o)
    rf(h, "shell", "--also", also)
    o = rf(h, "--yes", "shell", "remove")
    check("files: remove gives every file back exactly as it was", all(read(h, t) == ORIG[t] for t in FILES), [read(h, t) for t in FILES] + [o])
    h = TOP + "/fresh"; os.makedirs(h); open(h + "/.zshrc", "w").close()
    rf(h, "shell", "--style", "classic", "--also", "tmux"); made = read(h, "tmux"); rf(h, "--yes", "shell", "remove")
    check("files: a file RedForge created is gone after remove", made and read(h, "tmux") is None, made)
    o = rf(h, "shell", "--also", "fish")
    check("files: unknown names are refused", "Unknown name 'fish'" in o, o)


jobs = [("edges", t_bash_edges), ("target", t_target), ("tmux", t_tmux), ("files", t_files)]
styles = ("classic", "exegol", "hud", "minimal", "powerline")
if PWSH:
    jobs += [(f"pwsh {s}", lambda s=s: t_shell("pwsh", s)) for s in styles]
else:
    out.append("SKIP PowerShell isn't installed")
jobs += [(f"bash {s}", lambda s=s: t_shell("bash", s)) for s in styles]


def guard(j):
    try:
        j[1]()
    except Exception as exc:
        check(f"{j[0]} ran to the end", False, repr(exc))


try:
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(guard, jobs))
finally:
    # a theme change leaves a helper waiting for QTerminal to close: stop the ones started here
    for f in glob.glob(TOP + "/*/.config/redforge/qterminal-pending.pid"):
        subprocess.run(["kill", open(f).read().strip()], capture_output=True)
    shutil.rmtree(TOP, ignore_errors=True)
print("\n".join(out))
