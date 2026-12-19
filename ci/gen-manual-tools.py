#!/usr/bin/env python3
"""Generate docs/manual/installation/03-tools-by-category.md — the manual commands for every tool.

Input: a dry-run transcript of `./redforge --dry-run --yes install-all` captured on a machine where
nothing is installed (a fresh Kali container), plus redforge.pins and the script itself.

  docker run --rm -v "$PWD":/rf:ro -v /tmp/out:/out kalilinux/kali-rolling bash -c '
    apt-get update -qq && apt-get install -y -qq sudo curl ca-certificates git >/dev/null
    useradd -m -s /bin/bash -G sudo kali && echo "kali ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/k
    su - kali -c "NO_TUI=1 bash /rf/redforge --no-color --dry-run --yes install-all </dev/null" > /out/install-all.txt 2>&1'
  python3 ci/gen-manual-tools.py /tmp/out/install-all.txt > docs/manual/installation/03-tools-by-category.md
  python3 ci/gen-manual-tools.py /tmp/out/install-all.txt --reference > docs/manual/tools/tool-reference.md
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = (ROOT / "redforge").read_text()
PINS = (ROOT / "redforge.pins").read_text()
TRANSCRIPT = Path(sys.argv[1]).read_text()

# ── pins ──────────────────────────────────────────────────────────
DL, GIT, ROLLING, KEY, GH = {}, {}, set(), {}, {}
for line in PINS.splitlines():
    f = line.split()
    if not f or f[0].startswith("#"):
        continue
    if f[0] == "dl" and len(f) >= 4:
        DL[f[1]] = (f[2], f[3])
    elif f[0] == "git" and len(f) >= 3:
        GIT[f[1].removesuffix(".git").rstrip("/")] = f[2]
    elif f[0] == "rolling":
        ROLLING.add(f[1])
    elif f[0] == "key":
        KEY[f[1]] = f[2]
    elif f[0] == "gh" and len(f) >= 5 and not re.search(r"arm64|aarch64", f[3]):
        GH.setdefault(f[1], []).append((f[2], f[3], f[4]))   # amd64 builds only

# ── tool descriptions (TOOL_NAME → TOOL_DESC) ─────────────────────
NAME2KEY = {v: k for k, v in re.findall(r'^TOOL_NAME\[(\w+)\]="([^"]*)"', SCRIPT, re.M)}
DESC = dict(re.findall(r'^TOOL_DESC\[(\w+)\]="([^"]*)"', SCRIPT, re.M))


def home(s):
    s = re.sub(r"'(/home/kali[^']*)'", r'"\1"', s)
    s = re.sub(r'(?<!["\w/])(/home/kali/[^\s"\']+)', r'"\1"', s)   # quote bare paths too
    s = s.replace("/home/kali", "$HOME")
    s = s.replace(" docker kali", ' docker "$USER"')
    return s


def homep(p):
    """A path the caller quotes itself: just /home/kali → $HOME."""
    return p.replace("/home/kali", "$HOME")


def download(url, dest, extra=""):
    """curl + sha256 check, using the immutable URL from redforge.pins."""
    dest = homep(dest.strip("'\""))
    out = []
    if url in DL:
        real, sha = DL[url]
        out.append(f'curl -fL -o "{dest}" {real}')
        out.append(f'echo "{sha}  {dest}" | sha256sum -c -')
    else:
        out.append(f'curl -fL -o "{dest}" {url}')
        if url in ROLLING:
            out.append("# (changes upstream constantly — no fixed checksum; HTTPS only)")
    if extra:
        out.append(home(extra.strip()))
    return out


def clone(args):
    toks = args.split()
    flags, rest = [], []
    i = 0
    while i < len(toks):
        t = toks[i]
        if t == "--quiet":
            pass
        elif t == "--depth":
            flags += [t, toks[i + 1]]
            i += 1
        elif t.startswith("-"):
            flags.append(t)
        else:
            rest.append(t)
        i += 1
    url, dest = rest[0], homep(rest[1])
    pin = GIT.get(url.removesuffix(".git").rstrip("/"))
    if pin:
        flags = [f for j, f in enumerate(flags) if f != "--depth" and not (j > 0 and flags[j - 1] == "--depth")]
        out = [f'git clone {" ".join(flags) + " " if flags else ""}{url} "{dest}"'.replace("  ", " "),
               f'git -C "{dest}" checkout {pin}        # the commit RedForge pins (reviewed version)']
        if "--recursive" in flags:
            out.append(f'git -C "{dest}" submodule update --init --recursive')
        return out
    return [f'git clone {" ".join(flags) + " " if flags else ""}{url} "{dest}"']


def convert(cmd):
    """One dry-run command → list of manual shell lines."""
    cmd = cmd.strip()
    m = re.match(r"sudo apt-get install -y -qq (.+)$", cmd)
    if m:
        return [f"sudo apt install -y {m.group(1)}"]
    if cmd.startswith("rf_clone "):
        return clone(cmd[len("rf_clone "):])
    if cmd.startswith("bash -c "):
        body = cmd[len("bash -c "):]
        m = re.match(r"rf_wget -q -O '([^']+)' (\S+)(.*)$", body)
        if m:
            return download(m.group(2), m.group(1), m.group(3).strip().removeprefix("&&").strip())
        m = re.match(r"rf_dl '([^']+)' '([^']+)'$", body)
        if m:
            return download(m.group(1), m.group(2))
        return [home(body)]
    return [home(cmd)]


# ── hand-written equivalents for steps that run internal logic ────
def gh(repo, dest, after=(), rx=""):
    _, real, sha = next(e for e in GH[repo] if rx in e[0])
    return [f'curl -fL -o "{dest}" {real}', f'echo "{sha}  {dest}" | sha256sum -c -', *after]


SPECIAL = {
    "Chisel": lambda: ['mkdir -p "$HOME/Desktop/Tools"'] + gh("jpillora/chisel", "$HOME/Desktop/Tools/chisel.gz",
               ['gunzip -f "$HOME/Desktop/Tools/chisel.gz"', 'chmod +x "$HOME/Desktop/Tools/chisel"']),
    "Ligolo-ng": lambda: (['mkdir -p "$HOME/Desktop/Tools/ligolo-ng"']
               + gh("nicocha30/ligolo-ng", "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz", rx="proxy")
               + gh("nicocha30/ligolo-ng", "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_agent_windows_amd64.zip", rx="agent")),
    "GoPhish": lambda: ['mkdir -p "$HOME/Desktop/Tools/gophish"'] + gh("gophish/gophish", "$HOME/Desktop/Tools/gophish/gophish.zip",
               ['unzip -q -o "$HOME/Desktop/Tools/gophish/gophish.zip" -d "$HOME/Desktop/Tools/gophish"', 'chmod +x "$HOME/Desktop/Tools/gophish/gophish"']),
    "PingCastle": lambda: ['mkdir -p "$HOME/Desktop/Tools/windows-bins"'] + gh("vletoux/pingcastle", "$HOME/Desktop/Tools/windows-bins/PingCastle.zip"),
    "DSInternals": lambda: ['mkdir -p "$HOME/Desktop/Tools/windows-bins"'] + gh("MichaelGrafnetter/DSInternals", "$HOME/Desktop/Tools/windows-bins/DSInternals.zip"),
    "RustScan": lambda: ['mkdir -p "$HOME/Desktop/Tools/rustscan"'] + gh("RustScan/RustScan", "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip",
               ['unzip -oq "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip" -d "$HOME/Desktop/Tools/rustscan"',
                'sudo dpkg -i "$HOME"/Desktop/Tools/rustscan/rustscan_*_amd64.deb',
                'sudo apt-get -f install -y        # pulls in any missing dependencies']),
    "SharpHound": lambda: ['mkdir -p "$HOME/Desktop/Tools/windows-bins"'] + gh("SpecterOps/SharpHound", "$HOME/Desktop/Tools/windows-bins/SharpHound.zip"),
    "Nessus Essentials": lambda: [
        'mkdir -p "$HOME/Desktop/Tools/nessus"',
        '# Find the newest Debian amd64 package in Tenable\'s download API:',
        "url=$(curl -fsSL https://www.tenable.com/downloads/api/v2/pages/nessus/files | grep -Po '\"file_url\":\\s*\"\\K[^\"]*debian[^\"]*amd64\\.deb' | head -1)",
        'echo "$url"',
        'curl -fL -o "$HOME/Desktop/Tools/nessus/nessus.deb" "${url}?i_agree_to_tenable_license_agreement=true"',
        'sudo dpkg -i "$HOME/Desktop/Tools/nessus/nessus.deb"',
        'sudo systemctl enable --now nessusd',
        '# (or download it in a browser from https://www.tenable.com/downloads/nessus, accept the licence, then dpkg -i)'],
    "UDPz": lambda: None,  # handled by the generic path + WRAPPER below
    "Sublime Text": lambda: [
        'sudo mkdir -p /etc/apt/keyrings',
        'curl -fsSL -o /tmp/sublimehq-pub.gpg https://download.sublimetext.com/sublimehq-pub.gpg',
        f'gpg --show-keys /tmp/sublimehq-pub.gpg        # fingerprint must be {KEY["https://download.sublimetext.com/sublimehq-pub.gpg"]}',
        'sudo install -m 644 /tmp/sublimehq-pub.gpg /etc/apt/keyrings/sublimehq-pub.asc',
        "printf 'Types: deb\\nURIs: https://download.sublimetext.com/\\nSuites: apt/stable/\\nSigned-By: /etc/apt/keyrings/sublimehq-pub.asc\\n' | sudo tee /etc/apt/sources.list.d/sublime-text.sources",
        'sudo apt update',
        'sudo apt install -y sublime-text'],
    "VM Guest Tools": lambda: [
        '# Pick the line for your hypervisor (check with: systemd-detect-virt)',
        'sudo apt install -y open-vm-tools-desktop                        # VMware',
        'sudo apt install -y virtualbox-guest-x11 virtualbox-guest-utils  # VirtualBox',
        'sudo apt install -y spice-vdagent qemu-guest-agent               # QEMU/KVM'],
    "Disable Power Management": lambda: ["# See 01-new-vm-setup.md → step 7 (XFCE / MATE / GNOME commands)."],
    "Silence PC Speaker": lambda: ["echo 'blacklist pcspkr' | sudo tee /etc/modprobe.d/nobeep.conf"],
}

BH_CTL = '''mkdir -p "$HOME/.local/bin"
cat > "$HOME/.local/bin/bloodhound-stop" <<'EOF'
#!/bin/bash
if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
echo " Stopping bhapi..."; pkill -f '/bhapi' && echo "  stopped" || echo "  not running"
echo " Stopping neo4j..."; neo4j stop || true
echo " Done. PostgreSQL left running (systemctl stop postgresql to stop it too)."
EOF
cat > "$HOME/.local/bin/bloodhound-restart" <<'EOF'
#!/bin/bash
if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
pkill -f '/bhapi' 2>/dev/null; sleep 1
exec bloodhound
EOF
cat > "$HOME/.local/bin/bloodhound-status" <<'EOF'
#!/bin/bash
if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
echo "== neo4j ==";    neo4j status 2>/dev/null || echo "  not running"
echo "== bhapi ==";    pgrep -af bhapi || echo "  not running"
echo "== postgres =="; systemctl is-active postgresql
printf "== UI :8080 == "; curl -s -o /dev/null -w "HTTP %{http_code}\\n" http://127.0.0.1:8080/ui/login
ss -tlnp | grep -E ':8080|:7474|:7687|:5432'
EOF
chmod +x "$HOME/.local/bin/bloodhound-stop" "$HOME/.local/bin/bloodhound-restart" "$HOME/.local/bin/bloodhound-status"'''

UDPZ_WRAPPER = '''sudo tee /usr/local/bin/udpz > /dev/null <<'WRAPPER_EOF'
#!/bin/bash
set -e
UDPZ_IMAGE="udpz"
if ! docker info >/dev/null 2>&1; then
  echo "Error: Cannot access Docker. Try: sudo systemctl start docker" >&2
  exit 1
fi
if [[ "$(docker images -q $UDPZ_IMAGE 2> /dev/null)" == "" ]]; then
  echo "Error: UDPz image not found. Rebuild it (docker build --tag=udpz ...)." >&2
  exit 1
fi
docker run --rm --network="host" --name="udpz" --volume="$(pwd):/output" -it "$UDPZ_IMAGE" "$@"
WRAPPER_EOF
sudo chmod +x /usr/local/bin/udpz'''

# ── parse the transcript ──────────────────────────────────────────
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
lines = [ANSI.sub("", l) for l in TRANSCRIPT.splitlines()]
cats, cur_cat, cur = [], None, None
prereq = set()
skip_next_install = None
i = 0
while i < len(lines):
    l = lines[i]
    m = re.match(r"› Installing all tools in: (.+?) \(\d+/\d+ already", l)
    if m:
        cur_cat = {"name": m.group(1), "tools": []}
        cats.append(cur_cat)
        cur = None
        i += 1
        continue
    m = re.match(r"› Checking (.+?)\.\.\.", l)
    if m and cur_cat is not None:
        cur = {"name": m.group(1), "cmds": [], "notes": []}
        cur_cat["tools"].append(cur)
        i += 1
        continue
    if cur is None:
        i += 1
        continue
    m = re.match(r"\s*▲ (?:'([^']+)' not found — installing '([^']+)'|Package '([^']+)' not installed — installing)", l)
    if m:
        prereq.add(m.group(2) or m.group(3))
        skip_next_install = m.group(2) or m.group(3)
        i += 1
        continue
    m = re.match(r"\[dry-run\] (.*?): (.*)$", l)
    if m and not m.group(1).startswith("would"):
        desc, cmd = m.group(1), m.group(2)
        if skip_next_install and desc == f"Installing {skip_next_install}":
            skip_next_install = None
            i += 1
            continue
        skip_next_install = None
        # multi-line commands (Sublime source) — swallow continuation lines
        while i + 1 < len(lines) and lines[i + 1] and not re.match(r"(\[dry-run\]|›|\s+[✔▲○✖]|\s*$)", lines[i + 1]):
            i += 1
        cur["cmds"].append((desc, cmd))
        i += 1
        continue
    m = re.match(r"\[dry-run\] would create directory: (.+)$", l)
    if m:
        cur["cmds"].append(("Create the folder", "MKDIR " + m.group(1)))
        i += 1
        continue
    m = re.match(r"\[dry-run\] (would .*)$", l)
    if m:
        cur["cmds"].append(("WOULD", m.group(1)))
        i += 1
        continue
    m = re.match(r"\s+✔ (.*)$", l)
    if m:
        cur["notes"].append(m.group(1))
        i += 1
        continue
    if l.startswith("    ") and cur["notes"] and cur["notes"][-1].startswith("Run these yourself"):
        cur["cmds"].append(("Run", l.strip()))
    i += 1

# ── install commands for one tool (shared by both documents) ──────
def build_body(t):
    body = []
    special = SPECIAL.get(t["name"])
    sp = special() if special else None
    if sp is not None:
        body = sp
    else:
        for desc, cmd in t["cmds"]:
            if cmd.startswith("MKDIR "):
                body.append(f'mkdir -p "{homep(cmd[6:])}"')
            elif desc == "WOULD":
                if "bloodhound-stop" in cmd:
                    body.append(BH_CTL)
                elif "wrapper script to /usr/local/bin/udpz" in cmd:
                    body.append(UDPZ_WRAPPER)
                elif "PATH block" in cmd:
                    continue
                else:
                    body.append(f"# {cmd}")
            elif desc == "Run":
                body.append(cmd)
            else:
                body.extend(convert(cmd))
    seen, final = set(), []          # de-duplicate repeated mkdir lines
    for b in body:
        if b.startswith("mkdir -p") and b in seen:
            continue
        seen.add(b)
        final.append(b)
    return final


if "--reference" in sys.argv:
    import gen_tool_reference  # noqa: E402  (ci/gen_tool_reference.py)
    gen_tool_reference.render(cats, build_body, NAME2KEY, DESC, SCRIPT, home)
    sys.exit(0)

# ── render ────────────────────────────────────────────────────────
out = []
w = out.append
w("# Installing the tools by hand — every category, every tool")
w("")
w("> Generated from RedForge's own install code (`ci/gen-manual-tools.py`): these are the exact")
w("> commands `./redforge install <category>` runs on a fresh Kali, with RedForge's internal helpers")
w("> written out as plain shell. Download URLs, SHA-256 checksums and git commits come from")
w("> `redforge.pins` — the versions RedForge has reviewed.")
w("")
w("## Before you start")
w("")
w("Most sections need these once (RedForge installs them automatically the first time a tool needs one):")
w("")
w("```bash")
w("sudo apt update")
w(f"sudo apt install -y {' '.join(sorted(prereq | {'git', 'curl'}))}")
w("```")
w("")
w("Make sure `~/.local/bin` (pipx) and `~/go/bin` (go install) are on your `PATH` — see")
w("[02-dev-toolchains.md](02-dev-toolchains.md#the-path-block). Everything downloaded goes under")
w("`~/Desktop/Tools`.")
w("")
w("**How to read a step**")
w("")
w("- `sudo apt install -y …` — a distro package.")
w("- `pipx install …` — a Python tool in its own virtualenv; `git+https://…@<commit>` installs that exact commit.")
w("- `go install …@<version>` — a Go tool, built into `~/go/bin`.")
w("- `curl -fL -o …` followed by `sha256sum -c` — download, then check the file is exactly the reviewed")
w("  one. If `sha256sum` prints **FAILED**, delete the file and don't use it.")
w("- `git clone …` followed by `git checkout <commit>` — the source at the reviewed commit. Skip the")
w("  checkout if you want the newest code instead.")
w("")
w("## Contents")
w("")
for c in cats:
    anchor = re.sub(r"[^a-z0-9 -]", "", c["name"].lower()).replace(" ", "-")
    w(f"- [{c['name']}](#{anchor}) — {len(c['tools'])} tool{'s' if len(c['tools']) != 1 else ''}")
w("")

for c in cats:
    w(f"## {c['name']}")
    w("")
    for t in c["tools"]:
        key = NAME2KEY.get(t["name"], "")
        w(f"### {t['name']}")
        w("")
        if DESC.get(key):
            w(DESC[key])
            w("")
        final = build_body(t)
        if final:
            w("```bash")
            w("\n".join(final))
            w("```")
            w("")
        notes = [n for n in t["notes"] if not n.startswith("Run these yourself")]
        if notes:
            for n in notes:
                w(f"- {home(n)}")
            w("")
print("\n".join(out).rstrip() + "\n")
