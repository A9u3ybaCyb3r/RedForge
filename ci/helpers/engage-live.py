#!/usr/bin/env python3
"""engage, recording, transcripts and safe history, used for real: zsh, bash and PowerShell in private
tmux servers with a throw-away HOME. Usage: engage-live.py <redforge>   (PASS/FAIL/SKIP lines)"""
import os, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor

RF = os.path.realpath(sys.argv[1])
TOP = tempfile.mkdtemp(prefix="rf-eng-")
ROOT = os.geteuid() == 0
END = "#" if ROOT else r"\$"
out = []


def check(name, ok, detail=""):
    out.append(("PASS " if ok else "FAIL ") + name + ("" if ok else " — " + repr(detail)[-900:]))


def env(h, **kw):
    e = {k: v for k, v in os.environ.items()
         if not k.startswith(("RF_", "TARGET", "ZDOTDIR", "SUDO_", "TMUX", "ENG", "DOMAIN", "HIST", "VIRTUAL_ENV"))}
    return dict(e, HOME=h, XDG_CONFIG_HOME=h + "/.config", TERM="xterm-256color", NO_TUI="1", LANG="C.UTF-8", SHELL=shutil.which("zsh"), **kw)


def setup(name, style="hud", extras="helpers,engage,safehist", also="bash,tmux,pwsh"):
    h = f"{TOP}/{name}"
    os.makedirs(h + "/.config/powershell"); os.makedirs(h + "/run")
    open(h + "/.zshrc", "w").write("# z\n")
    # like Kali's: this line rewrites PROMPT_COMMAND after the first prompt
    open(h + "/.bashrc", "w").write('PROMPT_COMMAND="PROMPT_COMMAND=echo"\n')
    also = ",".join(a for a in also.split(",") if shutil.which(a)) or "none"
    p = subprocess.run(["bash", RF, "--no-color", "shell", "--style", style, "--theme", "blood", "--extras", extras, "--also", also],
                       env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    for f in (".zshrc", ".bashrc", ".tmux.conf", ".config/powershell/Microsoft.PowerShell_profile.ps1", ".config/redforge/tmux-status.sh"):
        if os.path.exists(f"{h}/{f}"):
            s = open(f"{h}/{f}").read()
            for real in ("/run/user/${SUDO_UID:-$UID}", "/run/user/$(id -u)", "/run/user/$(& id -u)"):
                s = s.replace(real, h + "/run")
            open(f"{h}/{f}", "w").write(s)
    return h, p.stdout + p.stderr


class Term:
    n = 0
    def __init__(self, h, cmd="zsh", conf="/dev/null", **kw):
        Term.n += 1
        self.e, self.sock = env(h, **kw), f"{h}/s{Term.n}"
        self.t("-f", conf, "new-session", "-d", "-x", "150", "-y", "50", "-c", h, cmd)
        self.ready()

    def t(self, *a):
        return subprocess.run(["tmux", "-S", self.sock, *a], env=self.e, capture_output=True, text=True).stdout

    def text(self):
        return self.t("capture-pane", "-p", "-J")

    def alive(self):
        return bool(self.t("list-sessions"))

    def ready(self, timeout=25):
        """wait for a prompt with nothing typed after it, and a still screen"""
        end, old = time.time() + timeout, None
        while time.time() < end:
            s = self.text()
            if s == old and re.search(rf"(─|PS)[$#>] *\Z", s.rstrip()):
                return s
            if old is not None and not s and not self.alive():
                return ""
            old = s; time.sleep(0.2)
        return old or ""

    def run(self, line, clear=True):
        if clear:
            self.t("send-keys", "C-l"); time.sleep(0.25)
        self.t("send-keys", "-l", line); time.sleep(0.3)
        self.t("send-keys", "Enter"); time.sleep(0.5)
        return self.ready()

    def close(self):
        self.t("kill-server")


def line(s, start):
    return next((l for l in s.splitlines() if l.startswith(start)), "")


def mode(p):
    return oct(os.stat(p).st_mode & 0o777)


SHOW = "echo E=$ENGAGEMENT T=$TARGET D=$DOMAIN W=$PWD."
PSHOW = 'echo "E=$env:ENGAGEMENT T=$env:TARGET D=$env:DOMAIN W=$PWD."'


def t_engage():
    h, o = setup("engage")
    check("setup writes engage.py", os.path.exists(h + "/.config/redforge/engage.py"), o)
    a, b = Term(h), Term(h, "bash")
    s = a.run("engage acme --target 10.9.8.7 --domain corp.local")
    d = h + "/engagements/acme"
    check("engage creates a private folder", os.path.isdir(d + "/scans") and mode(d) == "0o700" and mode(d + "/engagement.conf") == "0o600", s)
    check("engage goes there and the HUD shows client and target", "[acme]" in s and "target 10.9.8.7" in s and "~/engagements/acme]" in s, s)
    s = b.run(SHOW)
    check("a Bash terminal that was already open follows, without moving", f"E=acme T=10.9.8.7 D=corp.local W={h}." in s, s)
    s = b.run("settarget 10.9.8.8"); s = a.run(SHOW)
    check("settarget reaches the others and is saved with the client", "T=10.9.8.8 " in s and "TARGET=10.9.8.8\n" in open(d + "/engagement.conf").read(), s)
    s = a.run("engage beta")
    check("a new client starts without the old client's target or domain", f"E=beta T= D= W={h}/engagements/beta." in a.run(SHOW) and "E=beta T= D= " in b.run(SHOW), s)
    s = b.run("engage acme")
    check("going back restores target, domain and folder (from Bash)", f"E=acme T=10.9.8.8 D=corp.local W={d}." in b.run(SHOW), s)
    s = b.run("engage --domain new.lab"); s = a.run(SHOW)
    check("--domain changes the active one everywhere", "E=acme T=10.9.8.8 D=new.lab " in s, s)
    a.run("settarget --here 1.1.1.1")
    check("settarget --here isn't saved", "TARGET=10.9.8.8\n" in open(d + "/engagement.conf").read() and "T=1.1.1.1 " in a.run(SHOW))
    a.run("unsettarget")
    s = a.run("engage")
    check("engage alone shows the active one and the others", "acme  ~/engagements/acme" in s and "beta" in s and "new.lab" in s, s)
    a.t("send-keys", "C-l"); time.sleep(.2); a.t("send-keys", "-l", "engage acmee"); time.sleep(.3); a.t("send-keys", "Enter"); time.sleep(.9)
    q = a.text(); a.run("", clear=False)
    check("a likely typo asks before creating anything", "there is 'acme'" in q and not os.path.exists(h + "/engagements/acmee"), q)
    for bad in ("../x", "a/b", "'$(touch pwned)'", "-x", "log x", "target"):
        a.run("engage " + bad)
    check("bad names are refused", sorted(os.listdir(h + "/engagements")) == ["acme", "beta"] and "E=acme " in a.run(SHOW), os.listdir(h + "/engagements"))
    os.makedirs(h + "/engagements/old/work"); open(h + "/engagements/old/notes.md", "w").write("mine")
    s = a.run("engage old")
    check("a folder you already had is used as it is", sorted(os.listdir(h + "/engagements/old")) == ["engagement.conf", "notes.md", "work"] and open(h + "/engagements/old/notes.md").read() == "mine", s)
    open(d + "/engagement.conf", "w").write("TARGET=$(touch " + h + "/pwned)\nDOMAIN=`id`\nLOG=$(id)\n")
    a.run("engage acme")
    check("a tampered engagement.conf is never run", "E=acme T= D= " in a.run(SHOW) and not os.path.exists(h + "/pwned"))
    st = h + "/run/redforge-engage"
    open(st, "w").write("x$(touch " + h + "/pwned)\n/tmp\n`id`\nyes\n")
    check("nor is a tampered state file", "E= T= D= " in a.run(SHOW) and "E= T= D= " in b.run(SHOW) and not os.path.exists(h + "/pwned"), a.text())
    a.run("engage acme --target 10.2.2.2 --domain corp.local"); s = a.run("engage off")
    check("engage off clears it everywhere", "E= T= D= " in a.run(SHOW) and "E= T= D= " in b.run(SHOW), s)
    c = Term(h, DOMAIN="my.own", ENGAGEMENT="stale", RF_ENG="stale", ENGDIR="/x")
    check("your own $DOMAIN is kept, a stale engagement from a long-running tmux is dropped", "E= T= D=my.own " in c.run(SHOW), c.text())
    s = b.run('[[ abc =~ b(.) ]]') and b.run('echo M=${BASH_REMATCH[1]}.')
    check("Bash: your own =~ match survives to the next command", "M=c." in s, s)
    for x in (a, b, c): x.close()


def t_record(sh):
    n = f"recording ({sh})"
    h, o = setup("rec-" + sh)
    a, b = Term(h, sh), Term(h, "bash" if sh == "zsh" else "zsh")
    d = h + "/engagements/acme"
    a.run("MINE=outer"); a.run("engage acme")
    check(f"{n}: off unless you ask", not os.path.exists(d + "/logs"))
    s = a.run("engage log on")
    check(f"{n}: says it's on, and the HUD shows a dot", "Recording this terminal" in s and "[acme ●]" in s, s)
    s = b.run("echo hi")
    check(f"{n}: another open terminal says it isn't included", "not in this terminal" in s, s)
    a.run("echo first; echo second")
    a.run("printf no-newline")
    a.run("(exit 3)")
    a.run(" echo with-space")
    a.run("echo again"); a.run("echo again")
    a.run(r"printf 'part 10%%\rpart 99%%\rdone     \n'")
    a.run(r"""printf '\033[31mred\033[0m \033]0;title\007plain\n'""")
    a.run(r"""printf '\033[?1049hSECRETSCREEN\033[?1049l'; echo after-full""")
    a.run(r"""printf '\033]7757;0000000000000000;E;1\007forged\n'""")
    a.run("sleep 2.1")
    a.run("nxc-not-there -u bob -p 'Winter2024!'")
    a.run("cd /usr/share")
    if sh == "zsh": a.run("bash -c 'echo from-$0' inner")
    s = a.run("engage log off")
    check(f"{n}: 'log off' gives this same terminal back, in the folder you were in", "Recording stopped" in s and "●" not in s.split("Recording stopped")[-1] and f"W=/usr/share." in a.run(SHOW) and "outer" in a.run("echo $MINE"), s)
    a.run("echo not-recorded")
    s = a.run("engage transcript")
    try: t = open(d + "/transcript.txt").read()
    except OSError: t = ""
    body = lambda cmd: next((x for x in t.split("\n\n") if x.split("\n")[0].endswith(" $ " + cmd)), None) if t else None
    check(f"{n}: transcript is private", t and mode(d + "/transcript.txt") == "0o600" and mode(d + "/logs") == "0o700" and all(mode(f"{d}/logs/{f}") == "0o600" for f in os.listdir(d + "/logs")), s)
    x = body("echo first; echo second")
    check(f"{n}: command, folder, time and output", x and re.match(r"\[\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\] ~/engagements/acme \$ ", x) and x.strip().endswith("second\nfirst\nsecond"), (x, t))
    want = {"printf no-newline": "no-newline", "(exit 3)": "(exit code 3)", "echo with-space": "with-space", "sleep 2.1": "(took 0:00:02)",
            r"printf 'part 10%%\rpart 99%%\rdone     \n'": "done", r"""printf '\033[31mred\033[0m \033]0;title\007plain\n'""": "red plain",
            r"""printf '\033[?1049hSECRETSCREEN\033[?1049l'; echo after-full""": "[full-screen program]\nafter-full",
            r"""printf '\033]7757;0000000000000000;E;1\007forged\n'""": "forged"}
    got = {c: (body(c) or "?\n?").strip().split("\n", 1)[-1] for c in want}
    check(f"{n}: every kind of output comes out clean", got == want, (got, t))
    check(f"{n}: repeats are all there", t.count(" $ echo again\n") == 2, t)
    check(f"{n}: nothing from outside the recording", "not-recorded" not in t, t)
    hist = h + ("/.zsh_history" if sh == "zsh" else "/.bash_history")
    hs = open(hist).read() if os.path.exists(hist) else ""
    check(f"{n}: history rules still apply while recording", "echo again" in hs and "with-space" not in hs and "Winter2024" not in hs and hs.count("echo again") == 1, hs)
    a.close(); b.close()


def t_switch(sh):
    n = f"recording ({sh})"
    h, o = setup("switch-" + sh)
    a, d = Term(h, sh), h + "/engagements/acme"
    # new terminals join; switching client moves the recording, unless jobs are running
    a.run("engage acme"); a.run("engage log on"); a.run("echo tag-acme-1")
    c = Term(h, sh)
    s = c.run("echo tag-acme-2")
    check(f"{n}: a new terminal is recorded from the start", "Recording this terminal" in c.t("capture-pane", "-p", "-S", "-100") and "[acme ●]" in s, s)
    c.run("sleep 300 &")
    a.run("engage beta"); s = a.run("echo tag-beta")
    check(f"{n}: switching to a client without recording stops it", "[beta]" in s, s)
    s = c.run("echo x")
    check(f"{n}: background jobs aren't killed by a switch", "background jobs" in s and "sleep 300" in c.run("jobs"), s)
    s = c.run("echo tag-late"); c.run("kill %1"); c.run("true"); s = c.run("echo y")
    check(f"{n}: it stops once they're done", "[beta]" in s and "●" not in s, s)
    a.run("engage acme"); s = a.run("echo z")
    check(f"{n}: going back to a recorded client records again", "[acme ●]" in s, s)
    a.run("engage transcript")
    t = open(d + "/transcript.txt").read()
    check(f"{n}: terminals are merged; another client's commands are left out", "tag-acme-1" in t and "tag-acme-2" in t and "tag-beta" not in t and "tag-late" not in t, t)
    p = subprocess.run([sh, "-i", "-c", "echo ran-$((1+1))"], env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    check(f"{n}: '{sh} -i -c' still just runs", "ran-2" in p.stdout and "Recording" not in p.stdout, p)
    e = Term(h, f"{sh} -i -c 'echo ran-3; sleep 3'")
    check(f"{n}: also with a terminal", "Recording" not in e.text())
    a.run("exit"); time.sleep(.6)
    check(f"{n}: exit closes the terminal in one go", not a.alive(), a.text())
    # logs can't be written: say so, keep the terminal
    shutil.rmtree(d + "/logs"); open(d + "/logs", "w").close()
    f = Term(h, sh)
    s = f.run("echo usable")
    check(f"{n}: if it can't record, it says so and the terminal still works", "NOT being recorded" in f.t("capture-pane", "-p", "-S", "-100") and "usable" in s, s)
    for x in (a, c, e, f): x.close()


SECRET = r"""nxc smb 10.0.0.1 -u bob -p 'Winter2024!'
nxc smb 10.0.0.1 -u bob -p Winter2024
sudo netexec ldap dc -u bob -p "Pass word"
nxc smb dc -u bob -H aad3b435b51404eeaad3b435b51404ee
nxc smb dc -u bob -H :31d6cfe0d16ae931b73c59d7e0c089c0
evil-winrm -i 10.0.0.1 -u admin -p Passw0rd
evil-winrm -i 10.0.0.1 -u admin -H 31d6cfe0d16ae931b73c59d7e0c089c0
proxychains4 -q nxc smb dc -u bob -p hunter2
sshpass -p hunter2 ssh bob@10.0.0.1
sshpass -phunter2 ssh bob@10.0.0.1
mysql -u root -phunter2 -h db
impacket-secretsdump corp.local/bob:Passw0rd@10.0.0.1
impacket-secretsdump 'corp.local/bob:Pa$s@10.0.0.1'
impacket-GetUserSPNs corp.local/bob:Passw0rd -dc-ip 10.0.0.1 -request
GetNPUsers.py corp.local/bob:Passw0rd
impacket-psexec -hashes aad3b435b51404eeaad3b435b51404ee:31d6cfe0d16ae931b73c59d7e0c089c0 corp/admin@dc
impacket-getTGT -aesKey 4a3f5c4a3f5c4a3f5c4a3f5c4a3f5c4a3f5c4a3f5c4a3f5c4a3f5c4a3f5c4a3f corp/bob
bloodhound-ce-python -u bob -p Passw0rd -d corp.local -c All
certipy find -u bob@corp.local -p Passw0rd -dc-ip 10.0.0.1
bloodyAD -u bob -p Passw0rd --host dc get object x
smbclient -U 'corp\bob%Passw0rd' //10.0.0.1/C$
rpcclient -U bob%Passw0rd 10.0.0.1
curl -u admin:s3cret http://10.0.0.1/
curl http://admin:s3cret@10.0.0.1/
curl -H 'Authorization: Bearer eyJhbGciOi' http://x
curl -H "X-API-Key: abcd1234" http://x
wget --password=hunter2 http://x
wpscan --url http://x --api-token abcd1234
xfreerdp /v:10.0.0.1 /u:bob /p:Passw0rd
xfreerdp3 /v:10.0.0.1 /u:bob /pth:31d6cfe0d16ae931b73c59d7e0c089c0
export PASS='Winter2024!'
PASS=Winter2024
export GITHUB_TOKEN=ghp_abcdef
AWS_SECRET_ACCESS_KEY=abc aws s3 ls
echo hunter2 | sudo -S id
echo 'bob:hunter2' | sudo chpasswd
hydra -l bob -p hunter2 ssh://10.0.0.1
sometool -u bob -p Passw0rd
nxc smb dc -u u.txt -p pw.txt -H 31d6cfe0d16ae931b73c59d7e0c089c0
sometool --user bob --dc x -p 'Winter2024!'
curl http://admin:12345@10.0.0.1:8080/""".split("\n")
PLAIN = r"""nmap -p 80,443 10.0.0.1
nmap -sC -sV -p- 10.0.0.1
nmap -p 22 --script ssh-auth-methods 10.0.0.1
mkdir -p a/b/c
ssh -p 2222 bob@10.0.0.1
scp -P 22 f bob@10.0.0.1:/tmp/x
docker run -p 8080:80 nginx
docker run --rm -it -p 127.0.0.1:80:80 img:latest
nxc smb $TARGET -u bob -p "$PASS"
nxc smb $TARGET -u bob -p $PASS
nxc smb $TARGET -u bob -H $HASH
nxc smb 10.0.0.1 -u 'anonymous' -p ''
nxc smb 10.0.0.1 -u users.txt -p passwords.txt
nxc smb 10.0.0.0/24
impacket-secretsdump corp.local/bob@10.0.0.1
impacket-psexec -k -no-pass corp.local/bob@dc
impacket-GetUserSPNs corp.local/bob -dc-ip 10.0.0.1
sshpass -e ssh bob@10.0.0.1
sshpass -f pw.txt ssh bob@10.0.0.1
mysql -u root -p
mysql -u root -p mydb
docker run -u 1000 -p 8080:80 x
docker pull nginx:latest@sha256:abcdef
curl http://10.0.0.1:8080/a@b
curl -u admin http://10.0.0.1
git clone git@github.com:a/b.git
git clone https://github.com/a/b.git
TOKEN=$(cat token.txt)
export PASS="$(pass show x)"
echo $PASS
cat /etc/passwd
sudo passwd bob
hashcat -m 1000 hashes.txt rockyou.txt
date +%H:%M
ffuf -u http://10.0.0.1/FUZZ -w words.txt -H 'Host: x'
ffuf -u http://10.0.0.1/?id=1 -H "Cookie: a=b"
hydra -L users.txt -P rockyou.txt ssh://10.0.0.1
wpscan --url http://x --passwords rockyou.txt
settarget 10.0.0.1
rsync -av src/ bob@host:/dst/
python3 -m http.server 80
read -s PASS""".split("\n")


def t_rules():
    h, _ = setup("rules", "classic", "safehist")
    grab = lambda f, a, b: re.search(a + ".*?" + b, open(f"{h}/{f}").read(), re.S).group(0)
    code = {"zsh": grab(".zshrc", r"RF_SECRET=\(", r"\n  return 1\n}\n"), "bash": grab(".bashrc", r"RF_SECRET=\(", r"\n  return 1\n}\n")}
    data = "\n".join(SECRET + PLAIN) + "\n"
    want = [1] * len(SECRET) + [0] * len(PLAIN)
    runs = {s: [s, *(["-f"] if s == "zsh" else ["--norc"]), "-c", code[s] + 'while IFS= read -r l; do rf_secret "$l"$\'\\n\' && echo 1 || echo 0; done'] for s in code}
    if shutil.which("pwsh"):
        ps = grab(".config/powershell/Microsoft.PowerShell_profile.ps1", r"\$global:RF_Secret = @\(", r"\n  \$false\n}\n")
        open(h + "/r.ps1", "w").write(ps + "foreach ($l in [Console]::In.ReadToEnd().TrimEnd(\"`n\").Split(\"`n\")) { if (rf_secret $l) { 1 } else { 0 } }\n")
        runs["pwsh"] = ["pwsh", "-NoProfile", "-File", h + "/r.ps1"]
    for s, c in runs.items():
        p = subprocess.run(c, input=data, env=env(h), capture_output=True, text=True)
        got = [int(x) for x in p.stdout.split() if x in "01"]
        wrong = [(l, w) for l, w, g in zip(SECRET + PLAIN, want, got) if w != g]
        check(f"safe history ({s}): {len(SECRET)} commands with secrets caught, {len(PLAIN)} normal ones left alone", len(got) == len(want) and not wrong, wrong or p)


def t_history(sh):
    h, _ = setup("hist-" + sh, "classic", "safehist")
    f = {"zsh": "/.zsh_history", "bash": "/.bash_history", "pwsh": "/.local/share/powershell/PSReadLine/ConsoleHost_history.txt"}[sh]
    a = Term(h, "pwsh -NoLogo" if sh == "pwsh" else sh)
    a.run("true PASS=Hunter2first")          # the very first command, with an empty history
    a.run("echo one"); s = a.run("echo PASS=Hunter2x"); a.run("echo two"); a.run("echo TOKEN=Hunter2y")
    if sh != "bash":
        a.t("send-keys", "Up"); time.sleep(.5)
        check(f"safe history ({sh}): Up still brings it back", "TOKEN=Hunter2y" in line(a.text().rstrip().split("\n")[-1] + "\n", a.text().rstrip().split("\n")[-1]), a.text())
        a.t("send-keys", "C-u"); time.sleep(.2)
    a.run("echo three"); a.run("exit"); time.sleep(.5)
    t = open(h + f).read() if os.path.exists(h + f) else ""
    check(f"safe history ({sh}): the file has the normal commands and no secrets", all(x in t for x in ("echo one", "echo two", "echo three")) and "Hunter2" not in t, t)
    a.close()


def t_pwsh():
    h, o = setup("ps")
    p, z = Term(h, "pwsh -NoLogo"), Term(h)
    s = p.run("engage acme --target 10.9.8.7 --domain corp.local")
    check("PowerShell: engage works, with the client in the HUD", "[acme]" in s and "target 10.9.8.7" in s, s)
    s = p.run(PSHOW)
    check("PowerShell: variables and folder are set", f"E=acme T=10.9.8.7 D=corp.local W={h}/engagements/acme." in s, s)
    check("PowerShell: zsh follows", "E=acme T=10.9.8.7 D=corp.local " in z.run(SHOW), z.text())
    p.run("settarget 10.9.8.8")
    check("PowerShell: settarget is saved with the client", "TARGET=10.9.8.8\n" in open(h + "/engagements/acme/engagement.conf").read())
    z.run("engage off")
    check("PowerShell: follows engage off", "E= T= D= " in p.run(PSHOW), p.text())
    check("PowerShell: no errors", not re.search("Exception|not recognized|Error", p.text() + s), p.text())
    p.close(); z.close()


def t_misc():
    h, o = setup("misc", "classic", "engage", "bash,tmux")   # without helpers: settarget must come along
    a = Term(h, "zsh", h + "/.tmux.conf")
    s = a.run("engage acme --target 10.3.3.3")
    check("engage works without the helpers extra", "T=10.3.3.3" in a.run(SHOW), s)
    a.run("engage log on")
    end = time.time() + 12
    while time.time() < end:
        s = subprocess.run(["sh", h + "/.config/redforge/tmux-status.sh"], env=env(h), capture_output=True, text=True).stdout
        if "acme" in s: break
        time.sleep(.5)
    check("tmux: status bar shows client, recording dot and target", re.search(r"acme.*●.*target 10\.3\.3\.3", s), s)
    a.close()
    p = subprocess.run(["bash", RF, "--no-color", "--yes", "shell", "remove"], env=env(h), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    check("shell remove takes engage out and keeps your engagements", open(h + "/.zshrc").read() == "# z\n" and not os.path.exists(h + "/.config/redforge/engage.py") and os.path.isdir(h + "/engagements/acme/logs"), p.stdout)
    h, o = setup("off", "classic", "helpers", "bash")
    check("nothing of it is written when both extras are off", "rf_eng_" not in open(h + "/.zshrc").read() + open(h + "/.bashrc").read() and not os.path.exists(h + "/.config/redforge/engage.py"))
    if shutil.which("starship"):
        h, o = setup("star", "starship", "engage,safehist", "bash")
        for sh in ("zsh", "bash"):
            a = Term.__new__(Term); Term.n += 1
            a.e, a.sock = env(h), f"{h}/s{Term.n}"
            a.ready = lambda timeout=0, a=a: (time.sleep(1.2), a.text())[1]
            a.t("-f", "/dev/null", "new-session", "-d", "-x", "150", "-y", "50", "-c", h, sh); time.sleep(2)
            a.run("engage " + {"zsh": "alpha", "bash": "omega"}[sh]); a.run("engage log on"); a.run("echo in-star"); a.run("engage log off"); s = a.run("engage transcript")
            f = f"{h}/engagements/{'alpha' if sh == 'zsh' else 'omega'}/transcript.txt"
            t = open(f).read() if os.path.exists(f) else ""
            check(f"Starship style ({sh}): engage and recording work", re.search(r"\$ echo in-star\nin-star\n", t), (s, t))
            a.close()
    else: out.append("SKIP Starship style with engage (starship not installed)")


jobs = [t_engage, lambda: t_record("zsh"), lambda: t_record("bash"), lambda: t_switch("zsh"), lambda: t_switch("bash"), t_rules, lambda: t_history("zsh"), lambda: t_history("bash"), t_misc]
if shutil.which("pwsh"): jobs += [t_pwsh, lambda: t_history("pwsh")]
else: out.append("SKIP PowerShell engagement tests (pwsh not installed)")
only = sys.argv[2:]


def guard(i):
    try:
        jobs[i]()
    except Exception as exc:
        check(f"engage test {i} ran to the end", False, repr(exc))


try:
    if not shutil.which("tmux"):
        out.append("SKIP engagement tests (tmux not installed)")
    else:
        with ThreadPoolExecutor(4 if os.environ.get("RF_SHELL_SEQ") else 6) as pool:
            list(pool.map(guard, [int(x) for x in only] or range(len(jobs))))
finally:
    shutil.rmtree(TOP, ignore_errors=True)
print("\n".join(out))
