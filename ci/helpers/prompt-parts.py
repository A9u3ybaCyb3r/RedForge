#!/usr/bin/env python3
"""What the prompt shows (--show) in every style, read from real zsh, Bash and PowerShell screens in
private tmux servers with throw-away HOMEs. Usage: prompt-parts.py <redforge>  (PASS/FAIL/SKIP lines)"""
import glob, itertools, os, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor

RF = os.path.realpath(sys.argv[1])
TOP = tempfile.mkdtemp(prefix="rf-parts-")
PWSH = shutil.which("pwsh")
ALL = "client,target,vpn,git,venv,took,exit,clock"
USER, HOST = subprocess.run("id -un; uname -n", shell=True, capture_output=True, text=True).stdout.split()[:2]
HOST = HOST.split(".")[0]
PROFILE = ".config/powershell/Microsoft.PowerShell_profile.ps1"
out = []
COUNT = itertools.count()   # one tmux server per terminal


def check(name, ok, detail=""):
    out.append(("PASS " if ok else "FAIL ") + name + ("" if ok else " — " + repr(detail)[-900:]))


def env(h, **kw):
    e = {k: v for k, v in os.environ.items() if not k.startswith(("RF_", "TARGET", "SUDO_", "TMUX", "ENG", "DOMAIN", "VIRTUAL_ENV", "PROMPT_COMMAND"))}
    return dict(e, HOME=h, XDG_CONFIG_HOME=h + "/.config", XDG_CACHE_HOME=h + "/.cache", TERM="xterm-256color", NO_TUI="1", LANG="C.UTF-8", SHELL=shutil.which("zsh"),
                POWERSHELL_TELEMETRY_OPTOUT="1", POWERSHELL_UPDATECHECK="Off", **kw)


def rf(h, *a):
    p = subprocess.run(["bash", RF, "--no-color", *a], env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    return p.stdout + p.stderr


def setup(name, style, *args):
    h = f"{TOP}/{name}"
    os.makedirs(h + "/repo/.git/refs"); os.makedirs(h + "/run"); os.makedirs(h + "/.config")
    open(h + "/repo/.git/HEAD", "w").write("ref: refs/heads/feature/x\n")
    # Kali sets the window title from its own ~/.zshrc
    open(h + "/.zshrc", "w").write("TERM_TITLE=$'\\e]0;%n@%m: %~\\a'\nprecmd() { print -Pnr -- \"$TERM_TITLE\" }\n")
    open(h + "/.bashrc", "w").write('PROMPT_COMMAND="PROMPT_COMMAND=echo"\n')
    o = rf(h, "shell", "--style", style, "--theme", "blood", "--also", "bash,pwsh" if PWSH else "bash", *args)
    for f in (".zshrc", ".bashrc", PROFILE):
        if os.path.exists(f"{h}/{f}"):
            s = open(f"{h}/{f}").read()
            for real in ("/run/user/${SUDO_UID:-$UID}", "/run/user/$(& id -u)"):
                s = s.replace(real, h + "/run")
            s = s.replace("rf_tunip() {", "rf_tunip() { echo 10.10.14.7; return;").replace("function global:rf_tunip {", "function global:rf_tunip { return '10.10.14.7';")
            open(f"{h}/{f}", "w").write(s)
    return h, o


class Term:
    def __init__(self, h, sh, **kw):
        self.e, self.sock = env(h, **kw), f"{h}/s-{sh}-{next(COUNT)}"
        self.t("-f", "/dev/null", "new-session", "-d", "-x", "170", "-y", "40", "-c", h + "/repo", "pwsh -NoLogo" if sh == "pwsh" else sh)
        self.ready()

    def t(self, *a):
        return subprocess.run(["tmux", "-S", self.sock, *a], env=self.e, capture_output=True, text=True).stdout

    def ready(self, timeout=30):
        """wait for a still screen whose last line is a prompt with nothing typed"""
        end, old = time.time() + timeout, None
        while time.time() < end:
            s = self.t("capture-pane", "-p")
            last = (s.rstrip().splitlines() or [""])[-1]
            if s == old and re.search(r"([$#>❯]|\d\d:\d\d|" + re.escape(HOST) + r")$", last):
                return s
            old = s; time.sleep(0.25)
        return old or ""

    def run(self, line, wait=0.5):
        self.t("send-keys", "-l", line); time.sleep(0.35)
        self.t("send-keys", "Enter"); time.sleep(wait)
        return self.ready()

    def close(self):
        self.t("kill-server")


WANT = {"client": "acme", "target": "target 10.9.8.7", "vpn": "vpn 10.10.14.7", "git": "⎇ feature/x", "venv": "myenv", "took": "took 2s", "exit": "✘ 3"}


def t_style(style):
    h, o = setup(style, style, "--show", ALL, "--extras", "helpers,engage")
    subprocess.run(["python3", "-I", h + "/.config/redforge/engage.py", "acme", "--target", "10.9.8.7"], env=env(h, RF_TFILE=h + "/run/redforge-target"), capture_output=True)
    for sh in ["zsh", "bash"] + (["pwsh"] if PWSH else []):
        a = Term(h, sh, VIRTUAL_ENV="/x/myenv")
        a.run("clear")
        s = a.run("bash -c 'sleep 2.1; exit 3'", 2.6)
        i = s.rfind("exit 3'")
        last = s[i:]
        missing = [k for k, v in WANT.items() if v not in last]
        check(f"{style} {sh}: shows all parts", i >= 0 and not missing, (missing, s))
        check(f"{style} {sh}: stamps the time of Enter", re.search(r"\d\d:\d\d:\d\d", s[:i + 170]), s)
        if style == "report":
            title = a.t("display-message", "-p", "#{pane_title}").strip()
            check(f"report {sh}: no user, host, folder or skull — also not in the window title",
                  not any(x in s for x in ("💀", HOST, "repo", USER + "@")) and title == "Terminal", (s, title))
        check(f"{style} {sh}: no errors", not re.search(r"command not found|syntax error|Exception|not recognized|bad ", s + o), s)
        a.close()


def t_none():
    for style in ("classic", "powerline", "minimal"):
        h, o = setup("none-" + style, style, "--show", "none", "--extras", "helpers")
        for sh in ("zsh", "bash"):
            a = Term(h, sh, VIRTUAL_ENV="/x/myenv", TARGET="10.9.8.7")
            a.run("clear")
            s = a.run("bash -c 'sleep 2.1; exit 3'", 2.6)
            check(f"{style} {sh}: --show none shows nothing extra", "~/repo" in s and not any(v in s for v in WANT.values()) and not re.search(r"\d\d:\d\d", s), s)
            a.close()


def t_git():
    h, o = setup("git", "classic", "--show", "git")
    grab = lambda f, a, b: re.search(a + r".*?" + b, open(f"{h}/{f}").read(), re.S).group(0)
    r = h + "/g"
    def repo(name, head):
        os.makedirs(f"{r}/{name}/.git"); open(f"{r}/{name}/.git/HEAD", "w").write(head)
    repo("plain", "ref: refs/heads/main\n"); os.makedirs(r + "/plain/a/b")
    repo("detached", "0123456789abcdef0123456789abcdef01234567\n")
    repo("nonl", "ref: refs/heads/dev")
    repo("evil", "ref: refs/heads/$(touch " + h + "/pwned)`id`%F{red}\x1b]0;x\x07\n")
    # a config that makes git itself run a program
    repo("hostile", "ref: refs/heads/main\n"); open(r + "/hostile/.git/config", "w").write(f"[core]\n\tfsmonitor = touch {h}/pwned\n\trepositoryformatversion = 0\n")
    os.makedirs(r + "/tree"); open(r + "/tree/.git", "w").write("gitdir: ../plain/.git/worktrees/tree\n")
    os.makedirs(r + "/plain/.git/worktrees/tree"); open(r + "/plain/.git/worktrees/tree/HEAD", "w").write("ref: refs/heads/wt\n")
    os.makedirs(r + "/empty/.git"); os.makedirs(r + "/no-repo")
    want = {"plain": "main", "plain/a/b": "main", "detached": "0123456", "nonl": "dev", "hostile": "main", "tree": "wt", "empty": "", "no-repo": ""}
    code = {"zsh": ["zsh", "-f", "-c", grab(".zshrc", r"rf_git\(\) \{", r"\n}\n") + 'for d in "$@"; do cd "$d" && rf_git && print -r -- "[$RF_GIT]"; done', "x"],
            "bash": ["bash", "--norc", "-c", grab(".bashrc", r"rf_git\(\) \{", r"\n}\n") + 'for d in "$@"; do cd "$d" && rf_git && echo "[$RF_GIT]"; done', "x"]}
    if PWSH:
        open(h + "/g.ps1", "w").write(grab(PROFILE, r"function global:rf_git \{", r"\n}\n") + 'foreach ($d in $args) { Set-Location $d; "[$(rf_git)]" }')
        code["pwsh"] = ["pwsh", "-NoProfile", "-File", h + "/g.ps1"]
    for sh, c in code.items():
        p = subprocess.run(c + [f"{r}/{d}" for d in [*want, "evil", ""]], env=env(h), capture_output=True, text=True)
        got = p.stdout.splitlines()
        check(f"git ({sh}): branch, sub-folder, detached, worktree, broken and no repository", got[:-2] == [f"[{v}]" for v in want.values()], p)
        check(f"git ({sh}): a hostile branch name is made harmless", len(got) > 9 and re.fullmatch(r"\[[A-Za-z0-9._/?-]+\]", got[-2] if len(got) == 10 else got[8]) is not None and not os.path.exists(h + "/pwned"), p)


def t_compact(style):
    n = f"compact history ({style})"
    h, o = setup("compact-" + style, style, "--extras", "helpers,compact", *(["--show", ALL] if style in ("hud", "classic") else []))
    a = Term(h, "zsh", VIRTUAL_ENV="/x/myenv", TARGET="10.9.8.7")
    full = {"classic": "┌─", "hud": "┌─", "powerline": "\ue0b0", "starship": "\ue0b0", "minimal": "~/repo"}[style]
    a.run("clear")
    s = a.run("print one; print two")
    check(f"{n}: the used prompt is one line with the time, the new one is complete", re.search(r"^\d\d:\d\d:\d\d [❯#] print one; print two\none\ntwo\n", s.lstrip("\n"), re.M) and s.count(full) >= 1 and full not in s.split("two\n")[0], s)
    a.run("bash -c 'sleep 2.1; exit 3'", 2.6)
    s = a.run("print after")
    check(f"{n}: how a command ended stays under its output", re.search(r"exit 3'\n+✘ 3 took 2s *\n\d\d:\d\d:\d\d [❯#] print after\nafter", s), s)
    s = a.run("print rc=$?.")
    check(f"{n}: a clean exit adds no line, and $? is yours", re.search(r"^after\n+\d\d:\d\d:\d\d [❯#] print rc=\$\?\.\nrc=0\.", s, re.M), s)
    a.run(""); a.run("")
    a.run("for i in 1 2; do"); a.t("send-keys", "-l", "print L$i; done"); time.sleep(.3); a.t("send-keys", "Enter"); time.sleep(.6)
    s = a.ready()
    check(f"{n}: empty lines and multi-line commands", "L1\nL2" in s and s.count("💀") <= 1, s)
    a.run("seq 60")
    s = a.run("print bottom")
    check(f"{n}: at the bottom of the window too", re.search(r"^60\n+\d\d:\d\d:\d\d [❯#] print bottom\nbottom\n", s, re.M), s)
    s = a.run("PROMPT='MINE$ '; RPROMPT=''")
    check(f"{n}: a prompt you set yourself isn't overwritten", s.rstrip().endswith("MINE$"), s)
    a.close()


def t_custom():
    h, o = setup("custom", "powerline", "--extras", "helpers", "--colors", "frame=33,user=#00ff00,accent=orange,path=117")
    conf = lambda: open(h + "/.config/redforge/shell.conf").read()
    z = lambda: open(h + "/.zshrc").read()
    check("custom theme: saved with the theme it started from", 'THEME="custom"' in conf() and 'CUSTOM="blood 33 46 196 117 208 160 196 88 231 234"' in conf(), conf() + o)
    check("custom theme: used in zsh, Bash and PowerShell", "RF_FR='33'" in z() and "38;5;33m" in open(h + "/.bashrc").read() and (not PWSH or "FR = 33" in open(f"{h}/{PROFILE}").read()))
    check("custom theme: typing colors follow", "ZSH_HIGHLIGHT_STYLES[command]='fg=46'" in z(), z())
    rf(h, "shell", "--colors", "frame=39")
    check("custom theme: a second change builds on it", 'CUSTOM="blood 39 46 196 117 208 160 196 88 231 234"' in conf(), conf())
    rf(h, "shell", "--theme", "matrix")
    check("custom theme: kept when you use another one", 'THEME="matrix"' in conf() and 'CUSTOM="blood 39' in conf(), conf())
    o = rf(h, "shell", "--theme", "custom")
    check("custom theme: and there when you come back", 'THEME="custom"' in conf() and "RF_FR='39'" in z(), o)
    rf(h, "shell", "--colors", "user=196,frame=196")
    check("custom theme: commands you type are never red", not re.search(r"\[(command|alias|commandseparator|single-hyphen-option)\]='fg=(196|1|red)", z()) and "RF_US='196'" in z(), z())
    before = conf()
    for bad in ("frame=256", "frame=$(touch pwned)", "nose=3", "frame", "frame=#12345"):
        o = rf(h, "shell", "--colors", bad)
        check(f"custom theme: refuses {bad}", ("isn't a color" in o or "Unknown part" in o) and conf() == before, o)
    open(h + "/.config/redforge/shell.conf", "w").write('THEME="custom"\nCUSTOM="blood 1 2 $(touch ' + h + '/pwned) 4 5 6 7 8 9 10"\n')
    o = rf(h, "--dry-run", "shell", "--style", "classic")
    check("custom theme: a damaged setting is ignored, never run", "theme kali-red" in o and not os.path.exists(h + "/pwned"), o)


def t_vpn(style, sh):
    """a VPN that comes up, drops, is dismissed and comes back; the address is read from a file here"""
    h, o = setup(f"vpn-{style}-{sh}", style, "--show", "vpn,exit", "--extras", "helpers" + (",compact" if style == "minimal" else ""))
    boot = open("/proc/sys/kernel/random/boot_id").read()
    ip, seen = h + "/ip", h + "/run/redforge-vpn"
    open(ip, "w").close()
    for f in (".zshrc", ".bashrc", PROFILE):
        if os.path.exists(f"{h}/{f}"):
            s = open(f"{h}/{f}").read()
            s = s.replace("rf_tunip() { echo 10.10.14.7; return;", f"rf_tunip() {{ cat {ip}; return;").replace("rf_tunip { return '10.10.14.7';", f"rf_tunip {{ return [IO.File]::ReadAllText('{ip}').Trim();")
            open(f"{h}/{f}", "w").write(s)
    n = f"vpn ({style} {sh})"
    if os.path.exists(seen): os.remove(seen)
    open(ip, "w").close()
    a, b = Term(h, sh), None
    last = lambda s: s.rstrip()[s.rstrip().rfind("echo "):]
    s = a.run("echo one")
    check(f"{n}: no VPN yet, no warning", "vpn" not in last(s) and not os.path.exists(seen), s)
    open(ip, "w").write("10.10.14.7")
    s = a.run("echo two")
    check(f"{n}: up shows the address", "vpn 10.10.14.7" in last(s) and "down" not in last(s) and open(seen).read() == boot, s)
    open(ip, "w").close()
    s = a.run("echo three")
    check(f"{n}: a drop shows the warning", "✘ vpn down" in last(s) and "vpn 10" not in last(s), s)
    s = a.run("bash -c 'exit 3'")
    check(f"{n}: the exit code is still right", "✘ 3" in s[s.rfind("exit 3'"):], s)
    if sh == "zsh":
        b = Term(h, "zsh"); s = b.run("echo other")
        check(f"{n}: in a new terminal too", "✘ vpn down" in last(s), s); b.close()
        if style == "minimal":
            s = a.run("echo four")
            check(f"{n}: compact history keeps the warning on the short line", re.search(r"✘ vpn down [❯#] echo four", s), s)
    a.run("vpnok"); s = a.run("echo five")
    check(f"{n}: vpnok clears it", "vpn down" not in last(s) and "no warning until" in s, s)
    open(ip, "w").write("10.10.14.9"); a.run("echo six"); open(ip, "w").close()
    s = a.run("echo seven")
    check(f"{n}: and the next drop warns again", "✘ vpn down" in last(s), s)
    open(seen, "w").write("an-older-boot\n"); s = a.run("echo eight")
    check(f"{n}: a leftover from before a reboot doesn't warn", "vpn down" not in last(s), s)
    a.close()


def t_vpn_sh():
    """tmux's status script and Starship, with a fake 'ip' command"""
    h, o = setup("vpnsh", "starship" if shutil.which("starship") else "hud", "--show", "vpn", "--extras", "helpers", *(["--also", "bash,tmux"]))
    os.makedirs(h + "/bin"); ip, seen = h + "/ip", h + "/run/redforge-vpn"
    open(h + "/bin/ip", "w").write(f"#!/bin/sh\necho '1: lo    inet 127.0.0.1/8 scope host lo'\ncat {ip}\n"); os.chmod(h + "/bin/ip", 0o755)
    up = "7: tun0    inet 10.10.14.7/23 scope global tun0\n"
    e = env(h); e["PATH"] = h + "/bin:" + e["PATH"]
    def patch(f):
        s = open(f).read().replace("f=/run/user/${SUDO_UID:-$(id -u)}", f"f={h}/run").replace("f=/run/user/$(id -u)", f"f={h}/run"); open(f, "w").write(s)
    runs = {"tmux": (h + "/.config/redforge/tmux-status.sh", ["sh", h + "/.config/redforge/tmux-status.sh"])}
    if shutil.which("starship"): runs["Starship"] = (h + "/.config/starship.toml", ["starship", "prompt"])
    for n, (f, c) in runs.items():
        patch(f)
        if os.path.exists(seen): os.remove(seen)
        got = []
        for text in ("", up, "", "gone"):
            if text == "gone": os.remove(seen)
            open(ip, "w").write("" if text == "gone" else text)
            p = subprocess.run(c, env=dict(e, STARSHIP_SHELL=""), cwd=h, capture_output=True, text=True); got.append(re.sub(r"\x1b\[[0-9;]*m|#\[[^]]*\]", "", p.stdout) + p.stderr)
        check(f"vpn ({n}): nothing, the address, the warning, nothing after vpnok",
              "vpn" not in got[0] and "vpn 10.10.14.7" in got[1] and "down" not in got[1] and "✘ vpn down" in got[2] and "vpn" not in got[3], got)


def t_examples():
    """'shell styles' shows a VPN drop and compact history, whatever style is saved"""
    for name, conf in (("star", 'STYLE="starship"\nSTARSHIP="redforge"'), ("preset", 'STYLE="starship"\nSTARSHIP="tokyo-night"'), ("report", 'STYLE="report"')):
        if name != "report" and not shutil.which("starship"): continue
        h = f"{TOP}/ex-{name}"; os.makedirs(h + "/.config/redforge"); open(h + "/.config/redforge/shell.conf", "w").write(conf + "\n")
        p = subprocess.run(["bash", RF, "shell", "styles"], env=env(h, RF_STYLES_NODEPS="1"), stdin=subprocess.DEVNULL, capture_output=True, text=True)
        s = re.sub(r"\x1b\[[0-9;]*m", "", p.stdout); s = s[s.find("When the VPN drops"):s.find("Color themes")]
        check(f"examples ({name}): VPN drop and compact history", "✘ vpn down" in s and "vpn 10" not in s and re.search(r"❯ nmap -sV 10.129.2.5\n +…output…", s) and not p.stderr, s + p.stderr)


def t_colors():
    h, o = setup("tint", "classic", "--extras", "helpers,toolcolors")
    z = lambda: open(h + "/.zshrc").read()
    theme = h + "/.config/bat/themes/RedForge.tmTheme"
    d = h + "/d"; os.makedirs(d + "/sub")
    for f in ("a.zip", "k.kdbx", "id_rsa", "x.sh", "n.txt"): open(f"{d}/{f}", "w").close()
    os.chmod(d + "/x.sh", 0o755); os.symlink("no", d + "/broken")
    def block(f, a): return re.search(rf"# redforge-{a}-start\n(.*?)# redforge-{a}-end", open(f"{h}/{f}").read(), re.S).group(1)
    line = lambda name: re.search(rf"^export {name}='(.*)'$", block(".zshrc", "extras"), re.M).group(1)
    p = subprocess.run(["ls", "--color=always", d], env=dict(env(h), LS_COLORS=line("LS_COLORS")), capture_output=True, text=True)
    check("toolcolors: ls accepts them; folders, programs, archives, keys and broken links differ",
          not p.stderr and len({re.search(r"\x1b\[([0-9;]+)m" + re.escape(f), p.stdout).group(1) for f in ("sub", "x.sh", "a.zip", "k.kdbx", "broken")}) == 5
          and "\x1b[1;4;38;5;208mid_rsa" in p.stdout and "n.txt" in p.stdout, p)
    # the way your terminals load it, a shell inside a shell included
    q = 'print -r -- "$BAT_THEME|$FZF_DEFAULT_OPTS"; zstyle -a ":completion:*" list-colors c; print -r -- "${#c}"; '
    p = subprocess.run(["zsh", "-ic", q + "zsh -ic '" + q.replace("'", "") + "'"], env=env(h, FZF_DEFAULT_OPTS="--height 40%"), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    out_ = [l for l in p.stdout.splitlines() if "RedForge|" in l]
    check("toolcolors: your own fzf options stay, ours are added once", len(out_) == 2 and out_[0] == out_[1] and "|--height 40% --color=" in out_[0], p)
    check("toolcolors: the Tab menu uses them", any(l.isdigit() and int(l) > 30 for l in p.stdout.splitlines()), p)
    if shutil.which("fzf"):
        p = subprocess.run(["fzf", "-f", "b"], input="a\nb\n", env=env(h, FZF_DEFAULT_OPTS=out_[0].split("|")[1]) if out_ else env(h), capture_output=True, text=True)
        check("toolcolors: fzf accepts them", p.stdout == "b\n" and not p.stderr, p)
    else: out.append("SKIP toolcolors in fzf (not installed)")
    if shutil.which("eza"):
        p = subprocess.run(["eza", "--color=always", d], env=dict(env(h), LS_COLORS=line("LS_COLORS"), EZA_COLORS=line("EZA_COLORS")), stdin=subprocess.DEVNULL, capture_output=True, text=True)
        check("toolcolors: eza uses them", "38;5;208mid_rsa" in p.stdout and not p.stderr, p)
    else: out.append("SKIP toolcolors in eza (not installed)")
    if PWSH:
        p = subprocess.run(["pwsh", "-NoLogo", "-Command", "$env:BAT_THEME; $env:LS_COLORS; $PSStyle.FileInfo.Directory.Length"], env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
        check("toolcolors: PowerShell has them too", "RedForge" in p.stdout and line("LS_COLORS") in p.stdout and not p.stderr, p)
    import xml.dom.minidom
    xml.dom.minidom.parse(theme)
    bat = shutil.which("batcat") or shutil.which("bat")
    cache = h + "/.cache/bat/"
    bate = lambda: subprocess.run([bat, "-p", "--color=always", "-l", "bash"], input="if echo 'x'; then exit 4; fi # c\n", env=env(h, BAT_THEME="RedForge"), capture_output=True, text=True)
    if bat:
        p = bate()
        check("toolcolors: bat uses the theme's own color numbers", "\x1b[32mecho" in p.stdout and "\x1b[1;34mif" in p.stdout and not p.stderr, p)
        open(cache + "metadata.yaml", "w").write("bat_version: 0.1.0\ncreation_time: null\n"); open(cache + "redforge", "w").write("older bat\n")
        broken = bate()
        subprocess.run(["zsh", "-ic", ":"], env=env(h), stdin=subprocess.DEVNULL, capture_output=True)
        p = bate()
        check("toolcolors: bat keeps working after an update of bat", broken.returncode != 0 and p.returncode == 0 and not p.stderr, (broken, p))
    else: out.append("SKIP toolcolors in bat (not installed)")
    a = line("LS_COLORS"); x = open(theme).read()
    rf(h, "shell", "--theme", "matrix")
    check("toolcolors: follow a theme change", line("LS_COLORS") != a and open(theme).read() != x and "di=38;5;118;1" in line("LS_COLORS"), line("LS_COLORS"))
    for t in "kali-red matrix red-team blue-team purple-team cyberpunk blood ghost dracula tokyo-night".split():
        rf(h, "shell", "--theme", t)
        k = dict(e.split("=", 1) for e in line("LS_COLORS").split(":"))
        main = [k["di"], k["ln"], k["ex"], k["*.zip"]]
        check(f"toolcolors: {t}: four different colors, none of them red", len(set(main)) == 4 and not re.search(r"38;5;(1|9|160|196|197)(;|$)", "|".join(main).replace("|", ";|") ), main)
    own = h + "/.config/bat/themes/mine.tmTheme"; open(own, "w").write(open(theme).read())
    rf(h, "shell", "--extras", "helpers")
    check("toolcolors: turning it off removes our bat theme and keeps yours", not os.path.exists(theme) and os.path.exists(own) and "LS_COLORS" not in z() and "BAT_THEME" not in open(h + "/.bashrc").read())
    os.remove(own); rf(h, "shell", "--extras", "helpers,toolcolors"); rf(h, "--yes", "shell", "remove")
    check("toolcolors: shell remove leaves nothing behind", not os.path.exists(h + "/.config/bat") and not os.path.exists(cache), subprocess.run(["find", h + "/.config", h + "/.cache"], capture_output=True, text=True).stdout)


def t_conf():
    h, o = setup("conf", "powerline", "--extras", "helpers")
    conf = lambda: open(h + "/.config/redforge/shell.conf").read()
    check("--show: nothing is saved while you use the style's default", "SHOW=" not in conf(), conf())
    rf(h, "shell", "--show", "git,client,exit,took,clock,venv")
    check("--show is saved in a fixed order", 'SHOW="client git venv took exit clock"' in conf(), conf())
    rf(h, "shell", "--theme", "matrix")
    check("--show survives a theme change", 'SHOW="client git venv took exit clock"' in conf() and "RF_SHOW=' client git venv took exit clock '" in open(h + "/.zshrc").read(), conf())
    rf(h, "shell", "--show", "default")
    check("--show default goes back to the style's own", "SHOW=" not in conf(), conf())
    h, o = setup("nohelp", "powerline", "--show", "target,clock", "--extras", "none")
    check("a prompt that shows the target brings settarget along", "settarget()" in open(h + "/.zshrc").read() and "settarget()" in open(h + "/.bashrc").read())
    if not shutil.which("starship"):
        out.append("SKIP Starship parts (starship not installed)"); return
    h, o = setup("star", "starship", "--show", "client,target,vpn,git,exit", "--extras", "helpers")
    subprocess.run(["git", "init", "-q", "-b", "main", h + "/real"], env=env(h))
    p = subprocess.run(["starship", "prompt", "--status", "3", "--terminal-width", "150"], cwd=h + "/real",
                       env=env(h, TARGET="10.9.8.7", ENGAGEMENT="acme", RF_FAKE_TUN="10.10.14.7", STARSHIP_SHELL="", VIRTUAL_ENV="/x/myenv"), capture_output=True, text=True)
    s = re.sub(r"\x1b\[[0-9;]*m", "", p.stdout)
    check("Starship: RedForge themes show the parts you pick, and only those", all(x in s for x in ("vpn 10.10.14.7", "acme", "target 10.9.8.7", "main", "✘ 3")) and "myenv" not in s and not re.search(r"\d\d:\d\d:\d\d", s), (s, p.stderr))
    p = subprocess.run(["starship", "prompt"], cwd=h, env=env(h, STARSHIP_SHELL=""), capture_output=True, text=True)
    check("Starship: empty parts leave nothing behind", "target" not in p.stdout and not p.stderr, p)


jobs = [lambda s=s: t_style(s) for s in ("classic", "exegol", "hud", "minimal", "powerline", "report")] + [t_none, t_git, t_conf, t_custom, t_vpn_sh, t_colors, t_examples] + \
    [lambda s=s, sh=sh: t_vpn(s, sh) for s in ("hud", "minimal", "powerline") for sh in ("zsh", "bash", *(["pwsh"] if PWSH else []))] + \
    [lambda s=s: t_compact(s) for s in ("classic", "hud", "minimal", "powerline", *(["starship"] if shutil.which("starship") else []))]


def guard(i):
    try:
        jobs[i]()
    except Exception as exc:
        check(f"prompt parts test {i} ran to the end", False, repr(exc))


try:
    if not shutil.which("tmux"):
        out.append("SKIP prompt parts (tmux not installed)")
    else:
        with ThreadPoolExecutor(4 if os.environ.get("RF_SHELL_SEQ") else 6) as pool:
            list(pool.map(guard, [int(x) for x in sys.argv[2:]] or range(len(jobs))))
finally:
    # a theme change leaves a helper waiting for QTerminal to close: stop the ones started here
    for f in glob.glob(TOP + "/*/.config/redforge/qterminal-pending.pid"):
        subprocess.run(["kill", open(f).read().strip()], capture_output=True)
    shutil.rmtree(TOP, ignore_errors=True)
print("\n".join(out))
