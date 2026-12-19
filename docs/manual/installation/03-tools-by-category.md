# Installing the tools by hand — every category, every tool

> Generated from RedForge's own install code (`ci/gen-manual-tools.py`): these are the exact
> commands `./redforge install <category>` runs on a fresh Kali, with RedForge's internal helpers
> written out as plain shell. Download URLs, SHA-256 checksums and git commits come from
> `redforge.pins` — the versions RedForge has reviewed.

## Before you start

Most sections need these once (RedForge installs them automatically the first time a tool needs one):

```bash
sudo apt update
sudo apt install -y curl docker.io git golang-go make pipx python3-venv unzip
```

Make sure `~/.local/bin` (pipx) and `~/go/bin` (go install) are on your `PATH` — see
[02-dev-toolchains.md](02-dev-toolchains.md#the-path-block). Everything downloaded goes under
`~/Desktop/Tools`.

**How to read a step**

- `sudo apt install -y …` — a distro package.
- `pipx install …` — a Python tool in its own virtualenv; `git+https://…@<commit>` installs that exact commit.
- `go install …@<version>` — a Go tool, built into `~/go/bin`.
- `curl -fL -o …` followed by `sha256sum -c` — download, then check the file is exactly the reviewed
  one. If `sha256sum` prints **FAILED**, delete the file and don't use it.
- `git clone …` followed by `git checkout <commit>` — the source at the reviewed commit. Skip the
  checkout if you want the newest code instead.

## Contents

- [OSINT](#osint) — 10 tools
- [Web App Pentesting](#web-app-pentesting) — 13 tools
- [Phishing](#phishing) — 1 tool
- [Active Directory Tools](#active-directory-tools) — 58 tools
- [Privilege Escalation](#privilege-escalation) — 6 tools
- [Command & Control / Shells](#command--control--shells) — 9 tools
- [Pivoting & Tunneling](#pivoting--tunneling) — 4 tools
- [Reconnaissance & Scanning](#reconnaissance--scanning) — 8 tools
- [Web & File Transfer](#web--file-transfer) — 1 tool
- [Windows Post-Exploitation Binaries](#windows-post-exploitation-binaries) — 3 tools
- [Cloud (AWS)](#cloud-aws) — 2 tools
- [OPSEC](#opsec) — 1 tool
- [System & Quality of Life](#system--quality-of-life) — 3 tools
- [System Optimization (VM/Bare-Metal)](#system-optimization-vmbare-metal) — 3 tools

## OSINT

### theHarvester

Email/subdomain/employee-name recon aggregator across search engines and public APIs.

```bash
sudo apt install -y theharvester
```

### Amass

OWASP subdomain enumeration and external attack-surface mapping.

```bash
sudo apt install -y amass
```

### Sherlock

Username enumeration across hundreds of social platforms.

```bash
pipx install sherlock-project
```

### Maigret

Deeper username OSINT than Sherlock — 200+ sites plus profile-detail parsing/report generation.

```bash
pipx install maigret
```

### GHunt

Google account OSINT — Gaia ID resolution, Calendar, Maps reviews, and other exposed Google account artifacts.

```bash
sudo apt install -y build-essential
sudo apt install -y python3-dev
sudo apt install -y libjpeg-dev
sudo apt install -y zlib1g-dev
pipx install ghunt
```

- Run 'ghunt login' once to authenticate before using its lookup commands.

### Metagoofil

Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata (authors, software, paths).

```bash
sudo apt install -y metagoofil
```

### Holehe

Checks an email address against 120+ sites' password-reset/signup flows to find where it's registered.

```bash
pipx install holehe
```

### Shodan CLI

Command-line client for Shodan's internet-wide device/service search — quick exposure checks by IP/org/query.

```bash
pipx install shodan
```

- Run 'shodan init <API_KEY>' once (free account at shodan.io) before using lookups.

### bbot

Recursive OSINT / attack-surface scanner (subdomains, ports, web, cloud buckets) from BlackLantern — modular, chainable recon.

```bash
pipx install bbot
```

### subfinder

Fast passive subdomain enumeration from ProjectDiscovery — pulls from dozens of sources, chains into httpx/nuclei.

```bash
go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@v2.17.0
```

## Web App Pentesting

### ffuf

Fast Go-based fuzzer — directories, parameters, headers, vhosts, not just paths.

```bash
sudo apt install -y ffuf
```

### sqlmap

SQL injection detection and exploitation automation.

```bash
sudo apt install -y sqlmap
```

### Nuclei

Template-driven vulnerability scanner (ProjectDiscovery) with a huge community template library.

```bash
sudo apt install -y nuclei
nuclei -update-templates
```

### httpx (ProjectDiscovery)

Fast HTTP probing (ProjectDiscovery) — tech detection, status/title/screenshot, chains into nuclei/katana.

```bash
sudo apt install -y httpx-toolkit
```

### katana

Fast, headless-capable web crawler (ProjectDiscovery) — feeds URLs into httpx/nuclei pipelines.

```bash
sudo apt install -y katana
```

### feroxbuster

Recursive content discovery, faster than dirsearch on large directory trees.

```bash
sudo apt install -y feroxbuster
```

### wfuzz

Veteran web fuzzer — payload injection into any part of a request (URL, headers, POST body, cookies).

```bash
sudo apt install -y wfuzz
```

### testssl.sh

TLS/SSL configuration scanner — protocol/cipher weaknesses, cert issues, known vulns (Heartbleed, etc.).

```bash
sudo apt install -y testssl.sh
```

### Arjun

HTTP parameter discovery — finds hidden GET/POST/JSON parameters an app accepts but doesn't document.

```bash
pipx install arjun
```

### jwt_tool

JWT security testing — signature tampering, alg-confusion, known-key/weak-secret cracking, claim fuzzing.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/ticarpi/jwt_tool.git "$HOME/Desktop/Tools/jwt_tool"
git -C "$HOME/Desktop/Tools/jwt_tool" checkout 3bc7407cf2222d6a821dcc19c776e5a1b1cb9a9b        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/jwt_tool/venv"
"$HOME/Desktop/Tools/jwt_tool/venv/bin/pip" install -q -r "$HOME/Desktop/Tools/jwt_tool/requirements.txt"
chmod +x "$HOME/Desktop/Tools/jwt_tool/jwt_tool.py"
```

- Run via: "$HOME/Desktop/Tools/jwt_tool/venv/bin/python" "$HOME/Desktop/Tools/jwt_tool/jwt_tool.py"

### XSStrike

Advanced XSS detection — context-aware payload generation, DOM analysis, WAF fingerprinting/bypass.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/s0md3v/XSStrike.git "$HOME/Desktop/Tools/XSStrike"
git -C "$HOME/Desktop/Tools/XSStrike" checkout ab27955d367432f944d8f29897e09c15356e76f7        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/XSStrike/venv"
"$HOME/Desktop/Tools/XSStrike/venv/bin/pip" install -q -r "$HOME/Desktop/Tools/XSStrike/requirements.txt"
```

- Run via: "$HOME/Desktop/Tools/XSStrike/venv/bin/python" "$HOME/Desktop/Tools/XSStrike/xsstrike.py"

### webanalyze

Wappalyzer fingerprinting at scale (Go) — crawl and tech-ID many hosts quickly.

```bash
go install github.com/rverton/webanalyze/cmd/webanalyze@v0.4.6
```

### SSLyze

Scriptable TLS/SSL configuration scanner (ciphers, protocols, cert chain, known TLS flaws).

```bash
pipx install sslyze
```

## Phishing

### GoPhish

Open-source phishing campaign framework — templates, landing pages, tracking, and result dashboards.

```bash
mkdir -p "$HOME/Desktop/Tools/gophish"
curl -fL -o "$HOME/Desktop/Tools/gophish/gophish.zip" https://github.com/gophish/gophish/releases/download/v0.12.1/gophish-v0.12.1-linux-64bit.zip
echo "44f598c1eeb72c3b08fa73d57049022d96cea2872283b87a73d21af78a2c6d47  $HOME/Desktop/Tools/gophish/gophish.zip" | sha256sum -c -
unzip -q -o "$HOME/Desktop/Tools/gophish/gophish.zip" -d "$HOME/Desktop/Tools/gophish"
chmod +x "$HOME/Desktop/Tools/gophish/gophish"
```

- Launch with: cd "$HOME/Desktop/Tools/gophish" && sudo ./gophish — admin UI defaults to https://127.0.0.1:3333
- First-run admin password is printed to the console/log on initial launch.

## Active Directory Tools

### Impacket (stable)

Distro-packaged Impacket — the build most tools work with. Commands: impacket-secretsdump, impacket-GetUserSPNs, …

```bash
sudo apt install -y python3-impacket impacket-scripts
```

### Impacket (latest)

Newest Impacket from PyPI in an isolated pipx venv. Commands: secretsdump.py, GetUserSPNs.py, … Can break some tools — use alongside stable.

```bash
pipx install impacket
```

- Latest Impacket commands end in .py (secretsdump.py); stable ones are impacket-* — they don't clash.

### BloodHound (GUI/CE)

Graph-based AD/Azure attack path analysis tool — self-hosted Community Edition web UI.

```bash
sudo apt install -y bloodhound
```

- Kali/Parrot apt package: run 'sudo bloodhound-setup' once (neo4j + postgres first-run), then 'sudo bloodhound' to start. UI: http://localhost:8080/ui/login

### BloodHound Control Scripts

bloodhound-stop/-restart/-status wrappers in ~/.local/bin — the apt 'bloodhound' package ships only start + first-run setup, no stop/status of its own.

```bash
mkdir -p "$HOME/.local/bin"
mkdir -p "$HOME/.local/bin"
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
printf "== UI :8080 == "; curl -s -o /dev/null -w "HTTP %{http_code}\n" http://127.0.0.1:8080/ui/login
ss -tlnp | grep -E ':8080|:7474|:7687|:5432'
EOF
chmod +x "$HOME/.local/bin/bloodhound-stop" "$HOME/.local/bin/bloodhound-restart" "$HOME/.local/bin/bloodhound-status"
```

### BloodHound CLI

Official CLI for managing a self-hosted BloodHound Community Edition deployment.

```bash
mkdir -p "$HOME/Desktop/Tools/bloodhound-cli"
curl -fL -o "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz" https://github.com/SpecterOps/bloodhound-cli/releases/download/v0.2.1/bloodhound-cli-linux-amd64.tar.gz
echo "2f932d8174f3ed69adf38a8ae94fa58f56d92fadecae8e240f767bb88d449983  $HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz" | sha256sum -c -
tar -xzf "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz" -C "$HOME/Desktop/Tools/bloodhound-cli" && chmod +x "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli"
```

- Binary at: "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli" (symlink to /usr/local/bin if you want it on PATH)

### BloodHound.py (CE Ingestor)

Python ingestor that collects AD data for BloodHound CE — adds 'bloodhound-ce-python' to PATH.

```bash
pipx install bloodhound-ce
```

### BloodBash

Serverless BloodHound alternative — ingests the same collector output BloodHound does for quick AD enumeration, with no database or web UI to stand up.

```bash
pipx install git+https://github.com/DotNetRussell/BloodBash@0a7339b6171d9fa4a8150a67dbe3f40195c79894
```

### BloodyAD

AD privilege escalation framework for DACL abuse (ACL-based attacks like write permissions on objects).

```bash
pipx install bloodyad
```

### Certipy

AD CS (Active Directory Certificate Services) enumeration and abuse tool — finds and exploits ESC1-style misconfigurations.

```bash
pipx install certipy-ad
```

### ASRepCatcher

Listens for and captures AS-REP hashes on the fly by manipulating DNS/timing during password-spray-style AS-REQs.

```bash
pipx install git+https://github.com/Yaxxine7/ASRepCatcher@4b70dcaf09dc75b4c1b60965c883ada2128adf8c
```

### ldapdomaindump

Dumps an AD domain via LDAP into human-readable HTML/JSON/greppable reports (users, groups, computers, policy).

```bash
pipx install ldapdomaindump
```

### adidnsdump

Dumps AD-integrated DNS zones over LDAP — finds internal hostnames DNS recon alone would miss.

```bash
pipx install adidnsdump
```

- Run 'adidnsdump -u <domain>\<user> -p <pass> <dc-ip>' to dump the zone.

### Group3r

Enumerates AD Group Policy Objects (GPOs) and flags misconfigurations — run from a domain-joined Windows host.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/Group3r.exe" https://github.com/Group3r/Group3r/releases/download/1.0.69/Group3r.exe
echo "8f71cf000b5092e214f6e52470b702ce662ad2ed0deff86c26728a0e3532ef25  $HOME/Desktop/Tools/windows-bins/Group3r.exe" | sha256sum -c -
```

- Windows tool — run from a domain-joined host, e.g. Group3r.exe -f out.log

### ADRecon

One-pass PowerShell extraction of ACLs, GPOs, trusts, and CA templates into a single Excel report — run on a domain host.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/adrecon/ADRecon "$HOME/Desktop/Tools/ADRecon"
git -C "$HOME/Desktop/Tools/ADRecon" checkout d2ba12c71aef40e07cfe6be6fd98e94f2406b85c        # the commit RedForge pins (reviewed version)
```

- Windows tool — copy ADRecon.ps1 to a domain-joined host and run it there.

### AD-PathFinder

Attack-path mapping across AD, ADCS, SCCM, and MSSQL on top of BloodHound CE + OpenGraph data — finds the choke points that collapse the most attack paths at once.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/NetSPI/AD-PathFinder.git "$HOME/Desktop/Tools/AD-PathFinder"
git -C "$HOME/Desktop/Tools/AD-PathFinder" checkout 8a30308e67373de49c2011db3954e6de5586da28        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/AD-PathFinder/.venv"
cd "$HOME/Desktop/Tools/AD-PathFinder" && "$HOME/Desktop/Tools/AD-PathFinder/.venv/bin/pip" install -q -e .
```

- Run via: "$HOME/Desktop/Tools/AD-PathFinder/.venv/bin/adpathfinder" --help (or activate the venv first)

### NetExec

Swiss-army-knife network protocol pentesting tool (SMB/WinRM/LDAP/SSH/etc.) — spiritual successor to CrackMapExec.

```bash
pipx install git+https://github.com/Pennyw0rth/NetExec@b78e4a5c0913b4649e1d1c779fbdeffc92b2fd48
```

### SCCMSecrets.py

Exploits misconfigured SCCM (Configuration Manager) Policies/Network Access Accounts to extract credentials.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/synacktiv/SCCMSecrets.git "$HOME/Desktop/Tools/SCCMSecrets"
git -C "$HOME/Desktop/Tools/SCCMSecrets" checkout 5488158d097a7f76b879e0e5db7d9e123380fd7a        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/SCCMSecrets/.venv"
"$HOME/Desktop/Tools/SCCMSecrets/.venv/bin/pip" install -q -r "$HOME/Desktop/Tools/SCCMSecrets/requirements.txt"
```

- Run via: "$HOME/Desktop/Tools/SCCMSecrets/.venv/bin/python" "$HOME/Desktop/Tools/SCCMSecrets/sccmsecrets.py"

### Pre2k

Finds and exploits pre-Windows 2000 compatible computer accounts with predictable default passwords.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/garrettfoster13/pre2k.git "$HOME/Desktop/Tools/pre2k"
git -C "$HOME/Desktop/Tools/pre2k" checkout 55b1c530cb6c49858e7a9d36afd33be7ba3c9e1e        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/pre2k" && pipx install .
```

### Invoke-Pre2kSpray

Low-noise pre2k-style password spray (PowerShell) that skips actively-rotating (recently password-changed) computer accounts.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
curl -fL -o "$HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1" https://raw.githubusercontent.com/eversinc33/Invoke-Pre2kSpray/8f44af80fc343502ad67a848766dd6a5bbac8b38/Pre2kSpray.ps1
echo "2e484e42b1ec441c51a7ffbf873281048ca1918e542e484ba1bf0fdc93edafa7  $HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1" | sha256sum -c -
```

### bofhound

Parses Beacon Object File (BOF) output from Cobalt Strike/Sliver AD collection into BloodHound-importable JSON — OPSEC-friendly ingestion.

```bash
pipx install bofhound
```

### ADExplorerSnapshot.py

Converts a Microsoft-signed AD Explorer snapshot into BloodHound JSON — collect with a legitimate tool, avoid offensive-collector signatures.

```bash
pipx install git+https://github.com/c3c/ADExplorerSnapshot.py.git@4772430ced2e4c0bc3cdf21ad6b4f9428f32501c
```

### PKINITtools

gettgtpkinit / getnthash / gets4uticket — Kerberos PKINIT abuse scripts (certificate-based auth attacks).

```bash
mkdir -p "$HOME/.local/bin"
curl -fL -o "$HOME/.local/bin/gettgtpkinit.py" https://raw.githubusercontent.com/dirkjanm/PKINITtools/0f0cfa542b0348609ad494713e84744234b2d3b0/gettgtpkinit.py
echo "69f379c4d9f373cb0f4b9933a2ae01fa5e6c232062219014d6aebf681479774a  $HOME/.local/bin/gettgtpkinit.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/gettgtpkinit.py"
curl -fL -o "$HOME/.local/bin/getnthash.py" https://raw.githubusercontent.com/dirkjanm/PKINITtools/0f0cfa542b0348609ad494713e84744234b2d3b0/getnthash.py
echo "b2a8317bc529a4f30b1ab604e64822a7336b6d7b6c03552128e0d67333c9ea98  $HOME/.local/bin/getnthash.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/getnthash.py"
curl -fL -o "$HOME/.local/bin/gets4uticket.py" https://raw.githubusercontent.com/dirkjanm/PKINITtools/0f0cfa542b0348609ad494713e84744234b2d3b0/gets4uticket.py
echo "1ccf444857eb6d43026a843ce7a7a32cea43d94008785e37c6540610c6241518  $HOME/.local/bin/gets4uticket.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/gets4uticket.py"
```

### pywhisker

Abuses msDS-KeyCredentialLink for Shadow Credentials attacks (adds attacker-controlled certs to an account).

```bash
mkdir -p "$HOME/.local/bin"
curl -fL -o "$HOME/.local/bin/pywhisker.py" https://raw.githubusercontent.com/ShutdownRepo/pywhisker/76d7e5d366d64ee79edc30e62e1b1274c9300ce4/pywhisker/pywhisker.py
echo "df4b2277c59a49545b56ed9acd91a1e66e1894706910cad86c8a46d3bee5d840  $HOME/.local/bin/pywhisker.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/pywhisker.py"
```

### targetedKerberoast

Kerberoasts accounts without needing an SPN-granting privilege — requests service tickets for accounts you specify.

```bash
mkdir -p "$HOME/.local/bin"
curl -fL -o "$HOME/.local/bin/targetedKerberoast.py" https://raw.githubusercontent.com/ShutdownRepo/targetedKerberoast/5857fb41300e934068f500fa545b2f005be0df11/targetedKerberoast.py
echo "29aacdd2ff7ea1e7ca85723b54780ea68bd6573a464b1f836116387c75ec23bd  $HOME/.local/bin/targetedKerberoast.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/targetedKerberoast.py"
```

### Timeroast

Retrieves unauthenticated MS-SNTP hashes for every machine account via NTP, for offline cracking — no domain creds needed.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/SecuraBV/Timeroast "$HOME/Desktop/Tools/Timeroast"
git -C "$HOME/Desktop/Tools/Timeroast" checkout ec58a2a6ca7bedccc82d467bda906b7901b612c9        # the commit RedForge pins (reviewed version)
```

- Linux tool — run: sudo python3 "$HOME/Desktop/Tools/Timeroast/timeroast.py" <DC-IP>

### Inveigh

Windows-side LLMNR/NBNS/mDNS spoofer and man-in-the-middle tool (C#/PowerShell, run on a Windows host/relay point).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/Kevin-Robertson/Inveigh "$HOME/Desktop/Tools/Inveigh"
git -C "$HOME/Desktop/Tools/Inveigh" checkout 7aea2e7213c9e89ad13fb132d048cf589c6a03f7        # the commit RedForge pins (reviewed version)
```

- Inveigh is a Windows tool — copy the repo's compiled binary or .ps1 to your target/relay Windows host.

### DomainPasswordSpray

PowerShell script for password-spraying an AD domain (respects lockout policy).

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
curl -fL -o "$HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1" https://raw.githubusercontent.com/dafthack/DomainPasswordSpray/7c4b3ea421facc264a4898199f4fabb5697bda00/DomainPasswordSpray.ps1
echo "bc11725508647db65d34def9d38ab690c66ed38a4f37d06c2cb9f131e34f6957  $HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1" | sha256sum -c -
```

### Coercer

Automates authentication-coercion attacks (PetitPotam-style) against a list of targets to force them to auth to you.

```bash
pipx install coercer
```

### Kerbrute

Fast Kerberos pre-auth username enumeration and password spraying — no lockout-triggering LDAP/SMB binds.

```bash
go install github.com/ropnop/kerbrute@v1.0.3
```

### enum4linux-ng

Modernized SMB/AD enumeration (users, groups, shares, policy) — actively maintained successor to enum4linux.

```bash
sudo apt install -y enum4linux-ng
```

### SharpHound

Official native Windows BloodHound collector — an OPSEC-tunable alternative to the Python ingestor for on-host collection.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/SharpHound.zip" https://github.com/SpecterOps/SharpHound/releases/download/v2.18.0/SharpHound_v2.18.0_windows_x86.zip
echo "e2338709ee9d4b11c17ae965dfec121a97927c4510b0a32f7a48e5b0a082c169  $HOME/Desktop/Tools/windows-bins/SharpHound.zip" | sha256sum -c -
```

- Windows tool — copy SharpHound.exe/.ps1 from the zip to your target/relay Windows host.

### RustHound-CE

Cross-platform (Rust) BloodHound Community Edition collector — runs from a Linux attack box, no Windows foothold needed.

```bash
mkdir -p "$HOME/Desktop/Tools/rusthound-ce"
curl -fL -o "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz" https://github.com/g0h4n/RustHound-CE/releases/download/v2.5.53/rusthound-ce-Linux-gnu-x86_64.tar.gz
echo "49e0015384e5fbde68b04f9a36a8794117f86835875b4726874ec2bab87b61fd  $HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz" | sha256sum -c -
tar -xzf "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz" -C "$HOME/Desktop/Tools/rusthound-ce" && chmod +x "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce" 2>/dev/null || true
```

- Linux collector — run: "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce" -d <domain> -u <user> -p <pass> -c All --zip

### SOAPHound

Collects AD data via Active Directory Web Services (ADWS) instead of direct LDAP — a quieter network footprint. C#, run on Windows.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/FalconForceTeam/SOAPHound "$HOME/Desktop/Tools/SOAPHound"
git -C "$HOME/Desktop/Tools/SOAPHound" checkout 818a0b5add9d70c3d210f0ddcde781a85cd0cba2        # the commit RedForge pins (reviewed version)
```

- Source only — build with 'dotnet build -c Release', then transfer SOAPHound.exe to a domain host.

### SOAPy

Offensive Active Directory Web Services (ADWS) interaction over a SOCKS5 proxy — enumerate/act through ADWS from a pivot instead of direct LDAP.

```bash
pipx install git+https://github.com/logangoins/SOAPy@8b13636f99a063135fd672d022e6322efcbafbf9
```

- Run 'SOAPy -h' to get started (needs a SOCKS5 proxy to the target's ADWS).

### adwsdomaindump

Dumps Active Directory information via ADWS (SOAP) rather than LDAP, for a quieter, more evasion-friendly collection footprint.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/mverschu/adwsdomaindump "$HOME/Desktop/Tools/adwsdomaindump"
git -C "$HOME/Desktop/Tools/adwsdomaindump" checkout cf64e95df3029659da786a809467f480b27efa6c        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/adwsdomaindump" && pipx install .
```

- Run 'adwsdomaindump -h' to get started.

### Rubeus

Kerberos ticket abuse toolkit (ticket requests/renewal, kerberoasting, ASREPRoasting, ticket harvesting) — .NET, standard Impacket companion.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/GhostPack/Rubeus "$HOME/Desktop/Tools/Rubeus"
git -C "$HOME/Desktop/Tools/Rubeus" checkout 74215f68ea70bd6a66c008da91bf5fe21d20b154        # the commit RedForge pins (reviewed version)
```

- GhostPack ships source only (by design, to avoid stale AV signatures on prebuilt binaries).
- Build with Visual Studio or 'msbuild Rubeus.sln' on a Windows dev box, then transfer the compiled .exe.

### smbmap

Enumerates SMB share access/permissions across hosts, and can read/write/exec over shares with creds.

```bash
pipx install smbmap
```

### TREVORspray

Modular password sprayer (O365/external) with SSH-proxy IP rotation and lockout/MFA awareness.

```bash
pipx install git+https://github.com/blacklanternsecurity/trevorspray@33637c4b5e565c157fc0ea9321197159b5246494
```

### pypykatz

Pure-Python Mimikatz — parses LSASS minidumps, SAM/SECURITY/SYSTEM hives, and DPAPI offline (no binary on target).

```bash
pipx install pypykatz
```

### lsassy

Remotely dumps and parses LSASS across many hosts (also a NetExec module) to harvest credentials at scale.

```bash
pipx install lsassy
```

### DonPAPI

Mass DPAPI secret harvesting across hosts (browser creds, saved RDP/WiFi, vaults) — needs local admin on targets.

```bash
pipx install git+https://github.com/login-securite/DonPAPI@4f01e2b893d3dfbc327b68797943cc2f00c5dd94
```

### HEKATOMB

Domain-wide DPAPI harvesting — pulls every machine/user DPAPI blob via the domain backup key and decrypts offline.

```bash
pipx install hekatomb
```

### pyldapsearch

Runs ad-hoc LDAP queries and logs them in a format BOFHound can convert to BloodHound JSON — the Linux companion to bofhound.

```bash
pipx install pyldapsearch
```

### PetitPotam

MS-EFSR authentication coercion (classic PetitPotam) — forces a DC/host to authenticate to you for relaying.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/topotam/PetitPotam "$HOME/Desktop/Tools/PetitPotam"
git -C "$HOME/Desktop/Tools/PetitPotam" checkout c5d5221dc5e6aac3bc7de97a34fa8d89c2f1900b        # the commit RedForge pins (reviewed version)
```

- Needs Impacket. Run via: python3 "$HOME/Desktop/Tools/PetitPotam/PetitPotam.py" <ATTACKER_IP> <DC_IP>

### krbrelayx

Kerberos relay / unconstrained-delegation TGT capture, plus addspn.py / dnstool.py / printerbug.py / dementor.py helpers.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/dirkjanm/krbrelayx "$HOME/Desktop/Tools/krbrelayx"
git -C "$HOME/Desktop/Tools/krbrelayx" checkout dd2294331affb46e1dfb5bd761b59fcfec8d5714        # the commit RedForge pins (reviewed version)
```

- Needs Impacket. Scripts (krbrelayx.py, printerbug.py, dnstool.py, addspn.py) in "$HOME/Desktop/Tools/krbrelayx"

### PlumHound

Turns a live BloodHound/Neo4j graph into HTML/CSV reports via canned queries — needs BloodHound + Neo4j running first.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/PlumHound/PlumHound "$HOME/Desktop/Tools/PlumHound"
git -C "$HOME/Desktop/Tools/PlumHound" checkout 2e4cd1deff6cefe111f94858c9fed3bb90e931fe        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/PlumHound/.venv"
"$HOME/Desktop/Tools/PlumHound/.venv/bin/pip" install -q -r "$HOME/Desktop/Tools/PlumHound/requirements.txt"
```

- Run via: "$HOME/Desktop/Tools/PlumHound/.venv/bin/python" "$HOME/Desktop/Tools/PlumHound/PlumHound.py" --easy -p <NEO4J_PASS>

### PingCastle

AD security maturity/health audit with a scored HTML report (Windows, run against the domain).

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/PingCastle.zip" https://github.com/netwrix/pingcastle/releases/download/4.1.2.0/PingCastle_4.1.2.0.zip
echo "2bac3ef6fcb8f9eac2c578962b5b7be155c05c4a179e8cce49fd00d26b7e114c  $HOME/Desktop/Tools/windows-bins/PingCastle.zip" | sha256sum -c -
```

- Windows tool — unzip on a domain host and run: PingCastle.exe --healthcheck --server <DOMAIN>

### SharpLDAPMonitor

Real-time monitoring of LDAP object/attribute changes in a domain (C#, plus Python/PowerShell versions in the repo).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/p0dalirius/LDAPmonitor "$HOME/Desktop/Tools/LDAPmonitor"
git -C "$HOME/Desktop/Tools/LDAPmonitor" checkout 6f9dfcbaacd30d68d1f040c705c3b536722faa80        # the commit RedForge pins (reviewed version)
```

- Python version runs now (python3 "$HOME/Desktop/Tools/LDAPmonitor/Python/pyLDAPmonitor.py" ...); build the C# SharpLDAPMonitor for Windows.

### SCCMHound

Collects SCCM/MCM data (local-admin and session info) into BloodHound — uses a SharpHoundCommon submodule, so clone --recursive.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone --recursive https://github.com/CrowdStrike/sccmhound "$HOME/Desktop/Tools/sccmhound"
git -C "$HOME/Desktop/Tools/sccmhound" checkout 35709e57d2e2eda5f69ccc452c7cce9aa6a762e8        # the commit RedForge pins (reviewed version)
git -C "$HOME/Desktop/Tools/sccmhound" submodule update --init --recursive
```

- C# — build with 'dotnet build -c Release' and run against the SCCM server on Windows.

### Sift

Hunts secrets/sensitive data across filesystems, SMB, AD, and M365 (cross-platform Go CLI).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/Stratus-Security/Sift "$HOME/Desktop/Tools/Sift"
git -C "$HOME/Desktop/Tools/Sift" checkout defae31523ebfa2666f58f96a04dcb284e62b764        # the commit RedForge pins (reviewed version)
```

- Build with 'go build' in "$HOME/Desktop/Tools/Sift" (or grab a release binary); then: sift domain -u <USER> -p <PASS> -d <DOMAIN>

### Certify

GhostPack ADCS enumeration/abuse (find vulnerable templates, request/forge certs) — Windows (.NET).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/GhostPack/Certify "$HOME/Desktop/Tools/Certify"
git -C "$HOME/Desktop/Tools/Certify" checkout ce9a4d27d2f18d391c141ebdc8cb82fa5f6b88e3        # the commit RedForge pins (reviewed version)
```

- GhostPack ships source only — build in Visual Studio, then run on Windows: Certify.exe find /vulnerable

### Stifle

Writes explicit certificate mappings to altSecurityIdentities (ESC14 abuse) — Windows (.NET).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/logangoins/Stifle "$HOME/Desktop/Tools/Stifle"
git -C "$HOME/Desktop/Tools/Stifle" checkout eeb42c5dedcada38694f6737f5415fbd8c91ef2f        # the commit RedForge pins (reviewed version)
```

- Source only — build with 'dotnet build -c Release', then run on Windows.

### Add-AltSecIDMapping.ps1

SpecterOps ESC14 toolkit — writes an explicit X509 cert mapping to a victim's altSecurityIdentities attribute.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
git clone https://github.com/JonasBK/Powershell "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell"
git -C "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell" checkout 026cd882a22080093c9012f4a2c22ee3b197db3b        # the commit RedForge pins (reviewed version)
```

- Add-/Get-/Remove-AltSecIDMapping.ps1 are in "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell" — transfer to the Windows host.

### Whisker

Windows-native Shadow Credentials (writes msDS-KeyCredentialLink) — the on-host counterpart to pywhisker.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/eladshamir/Whisker "$HOME/Desktop/Tools/Whisker"
git -C "$HOME/Desktop/Tools/Whisker" checkout 9a236c063e37f2d59c1637bdefcae6b4371bf466        # the commit RedForge pins (reviewed version)
```

- Source only — build in Visual Studio, then run on Windows: Whisker.exe add /target:<VICTIM>

### SharpSCCM

SCCM/MECM recon and abuse (NAA/credential extraction, client-push coercion) — Windows (.NET).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/Mayyhem/SharpSCCM "$HOME/Desktop/Tools/SharpSCCM"
git -C "$HOME/Desktop/Tools/SharpSCCM" checkout d985c6931ee4901091ee98a7c1d80faf1b3d88a2        # the commit RedForge pins (reviewed version)
```

- Source only — build in Visual Studio, then run on Windows: SharpSCCM.exe local site-info

### CMLoot

Mines SCCM distribution-point shares for files and credentials (Python port).

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/shelltrail/cmloot "$HOME/Desktop/Tools/cmloot"
git -C "$HOME/Desktop/Tools/cmloot" checkout cfe1ae884e7ea224a44da8e9432fb8852e625e23        # the commit RedForge pins (reviewed version)
```

- Needs Impacket. Run via: python3 "$HOME/Desktop/Tools/cmloot/cmloot.py" '<DOMAIN>/<USER>:<PASS>'@<DP_HOST>

### DSInternals

Offline NTDS.dit parsing and AD credential/attribute analysis (PowerShell module, Windows).

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/DSInternals.zip" https://github.com/MichaelGrafnetter/DSInternals/releases/download/v7.2/DSInternals_v7.2.zip
echo "867d397c5bde61adad5d974c81c6ab54737b532d85cff31886becea8b05b3461  $HOME/Desktop/Tools/windows-bins/DSInternals.zip" | sha256sum -c -
```

- Windows PowerShell module — unzip on Windows and 'Import-Module', or just 'Install-Module DSInternals' there.

### ADCSTemplate

PowerShell module to export/create AD CS certificate templates — handy for standing up (or studying) vulnerable templates in a lab.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
git clone https://github.com/GoateePFE/ADCSTemplate "$HOME/Desktop/Tools/windows-scripts/ADCSTemplate"
git -C "$HOME/Desktop/Tools/windows-scripts/ADCSTemplate" checkout fb4563a0646ed60368ba778f0060183c16164e27        # the commit RedForge pins (reviewed version)
```

- Windows PowerShell module — Import-Module the .psm1 on a CA/admin host (or 'Install-Module ADCSTemplate').

## Privilege Escalation

### PEASS-ng (linPEAS/winPEAS)

The canonical automated priv-esc enumeration pair — linPEAS.sh runs as-is, winPEAS ships prebuilt .exe binaries in the same repo.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/peass-ng/PEASS-ng.git "$HOME/Desktop/Tools/PEASS-ng"
git -C "$HOME/Desktop/Tools/PEASS-ng" checkout 8cae1aea553a4b60a34ffaeb1c5068b3037258c0        # the commit RedForge pins (reviewed version)
```

- linPEAS: "$HOME/Desktop/Tools/PEASS-ng/linPEAS/linpeas.sh" (run directly on a Linux target)
- winPEAS: prebuilt exes under "$HOME/Desktop/Tools/PEASS-ng/winPEAS/winPEASexe/binaries/"

### pspy

Root-less Linux process/cron monitoring — catches scheduled-task and cron-based privesc paths without needing privileges to view them.

```bash
mkdir -p "$HOME/Desktop/Tools"
curl -fL -o "$HOME/Desktop/Tools/pspy64" https://github.com/DominicBreuker/pspy/releases/download/v1.2.1/pspy64
echo "c93f29a5cc1347bdb90e14a12424e6469c8cfea9a20b800bc249755f0043a3bb  $HOME/Desktop/Tools/pspy64" | sha256sum -c -
chmod +x "$HOME/Desktop/Tools/pspy64"
```

- Static binary, no deps — copy "$HOME/Desktop/Tools/pspy64" to a Linux target and run it directly.

### linux-exploit-suggester

Suggests known local-privesc kernel/CVE exploits based on the target's kernel version and installed packages.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/mzet-/linux-exploit-suggester.git "$HOME/Desktop/Tools/linux-exploit-suggester"
git -C "$HOME/Desktop/Tools/linux-exploit-suggester" checkout ac83741d8fd315ad5b3aae0cb3c32a715edee76a        # the commit RedForge pins (reviewed version)
chmod +x "$HOME/Desktop/Tools/linux-exploit-suggester/les.sh"
```

- Run directly on a Linux target: "$HOME/Desktop/Tools/linux-exploit-suggester/les.sh"

### Seatbelt

.NET Windows situational-awareness/privesc-check tool (GhostPack) — patch level, AV, autologon creds, tokens, etc.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/GhostPack/Seatbelt "$HOME/Desktop/Tools/Seatbelt"
git -C "$HOME/Desktop/Tools/Seatbelt" checkout 392171df84472591d4eae7ebd5b1cdc96ba91377        # the commit RedForge pins (reviewed version)
```

- GhostPack ships source only — build with Visual Studio or 'msbuild Seatbelt.sln' on Windows, then transfer the .exe.

### PrivescCheck

PowerShell equivalent of winPEAS/PowerUp — useful on hosts where dropping a .NET binary is too loud.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/itm4n/PrivescCheck.git "$HOME/Desktop/Tools/PrivescCheck"
git -C "$HOME/Desktop/Tools/PrivescCheck" checkout a3a75f67a3b2e1a1f1c971dd6cd25104ca906d3f        # the commit RedForge pins (reviewed version)
```

- Windows tool — copy "$HOME/Desktop/Tools/PrivescCheck/PrivescCheck.ps1" to your target/relay Windows host.

### Set-UserRights.ps1

PowerShell to enumerate/assign Windows user-rights assignments (e.g. grant SeBackup/SeImpersonate) for privesc.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
git clone https://github.com/blakedrumm/SCOM-Scripts-and-SQL "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL"
git -C "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL" checkout 0930946683889e9955b5dfaced0796cad8e6fa67        # the commit RedForge pins (reviewed version)
```

- Find Set-UserRights.ps1 under "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL" and transfer it to the Windows target.

## Command & Control / Shells

### Penelope

Modern netcat replacement / shell handler for RCE post-exploitation — auto-upgrades shells, logging, more.

```bash
pipx install git+https://github.com/brightio/penelope@f72cd94c3793132c35cc2c87c28f0f6b8e4a6d79
```

### Sliver C2

Full-featured, open-source C2 framework (Cobalt Strike-style implants, cross-platform).

```bash
sudo apt install -y sliver
sudo systemctl enable sliver
sudo apt install -y mingw-w64
```

### rlwrap

Readline wrapper — gives raw netcat shells command history and arrow-key line editing before you upgrade them.

```bash
sudo apt install -y rlwrap
```

### PHP Reverse Shell

Single-file PHP reverse shell script for web app RCE / file upload exploitation.

```bash
mkdir -p "$HOME/Desktop/Tools/shells"
curl -fL -o "$HOME/Desktop/Tools/shells/php_reverse_shell.php" https://raw.githubusercontent.com/ivan-sincek/php-reverse-shell/9d9df91c1a82422079467454014ce58b6a274154/src/reverse/php_reverse_shell.php
echo "3d91abd9fcc9a2602231d0a554ddc1dcf0d8b8d63d4d2cb5fefd66d1fa340b11  $HOME/Desktop/Tools/shells/php_reverse_shell.php" | sha256sum -c -
```

### Chisel

Single-binary fast TCP/UDP tunneling over HTTP — pairs with Ligolo-ng for pivoting into hosts already reached via C2.

```bash
mkdir -p "$HOME/Desktop/Tools"
curl -fL -o "$HOME/Desktop/Tools/chisel.gz" https://github.com/jpillora/chisel/releases/download/v1.12.0/chisel_1.12.0_linux_amd64.gz
echo "f3f180f1d93aa72cce4e6386f98cc06569a0146fbd65eb4423cf83e6434bcfe6  $HOME/Desktop/Tools/chisel.gz" | sha256sum -c -
gunzip -f "$HOME/Desktop/Tools/chisel.gz"
chmod +x "$HOME/Desktop/Tools/chisel"
```

- Binary at "$HOME/Desktop/Tools/chisel" — symlink to /usr/local/bin if you want it on PATH.

### Donut

Converts PE/.NET assemblies into position-independent shellcode — used to build custom Sliver stagers/loaders.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/TheWover/donut.git "$HOME/Desktop/Tools/donut"
git -C "$HOME/Desktop/Tools/donut" checkout 47758d787209dd1744f58c140102ac91b649df16        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/donut" && make
```

- Binary at "$HOME/Desktop/Tools/donut/donut"

### Evilginx

Reverse-proxy phishing framework for session/token capture (bypasses simple MFA) — often the initial-access step feeding a C2 op.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/kgretzky/evilginx2.git "$HOME/Desktop/Tools/evilginx2"
git -C "$HOME/Desktop/Tools/evilginx2" checkout 4c0988a1d9db4d172a185e979a38bfd0efdb5830        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/evilginx2" && make
```

- Binary + phishlets/redirectors at "$HOME/Desktop/Tools/evilginx2/build" — run 'sudo ./evilginx' from that directory.

### pypsrp

Python PowerShell Remoting Protocol client (WinRM over NTLM/Kerberos/CredSSP) — installed into its own venv since it is a library, not a CLI.

```bash
mkdir -p "$HOME/Desktop/Tools/pypsrp"
python3 -m venv "$HOME/Desktop/Tools/pypsrp/.venv"
"$HOME/Desktop/Tools/pypsrp/.venv/bin/pip" install -q pypsrp
```

- Library venv at "$HOME/Desktop/Tools/pypsrp/.venv" — 'source' it, then 'import psrp' in your scripts.

### Hydra

THC-Hydra parallel network login brute-forcer (RDP/WinRM/SSH/HTTP and many more).

```bash
sudo apt install -y hydra
```

## Pivoting & Tunneling

### Ligolo-ng

Tunneling/pivoting tool using TUN interfaces — reach internal networks through a compromised host.

```bash
mkdir -p "$HOME/Desktop/Tools/ligolo-ng"
curl -fL -o "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz" https://github.com/nicocha30/ligolo-ng/releases/download/v0.9.3/ligolo-ng_proxy_0.9.3_linux_amd64.tar.gz
echo "751ba2694dc001ad4c3ea5fba8445cb5c5cc54638f592cf7d073d6aefa8a2a9a  $HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz" | sha256sum -c -
curl -fL -o "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_agent_windows_amd64.zip" https://github.com/nicocha30/ligolo-ng/releases/download/v0.9.3/ligolo-ng_agent_0.9.3_windows_amd64.zip
echo "c90118d87cbd0ba30e02367b8f6e7433bdafd9313b13b1a5c932364b29fd238f  $HOME/Desktop/Tools/ligolo-ng/ligolo-ng_agent_windows_amd64.zip" | sha256sum -c -
```

- Extract the proxy tarball locally; drop the agent zip's .exe on the target.

### rdp2tcp

Tunnels TCP forwards over an existing RDP virtual channel — pivot through a host you can only reach via RDP.

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/V-E-O/rdp2tcp "$HOME/Desktop/Tools/rdp2tcp"
git -C "$HOME/Desktop/Tools/rdp2tcp" checkout 0a54991e669e8636b129a60e9ff5baa2fc91d1af        # the commit RedForge pins (reviewed version)
```

- Build the Linux client with 'make' in "$HOME/Desktop/Tools/rdp2tcp;" transfer rdp2tcp.exe to the Windows RDP session.

### Remmina

GTK remote-desktop client with saved profiles — RDP (via FreeRDP), VNC, SSH and SPICE.

```bash
sudo apt install -y remmina remmina-plugin-rdp remmina-plugin-vnc remmina-plugin-secret
```

### xfreerdp3 (FreeRDP 3)

FreeRDP 3 command-line RDP client — scriptable, /pth pass-the-hash (Restricted Admin), drive redirection.

```bash
sudo apt install -y freerdp3-x11
```

## Reconnaissance & Scanning

### Naabu

Fast Go-based port scanner from ProjectDiscovery — built for chaining into other recon tools.

```bash
sudo apt install -y libpcap-dev
go install -v github.com/projectdiscovery/naabu/v2/cmd/naabu@v2.8.0
```

### masscan

Internet-scale async TCP port scanner — scans whole ranges in minutes (needs root/raw sockets; keep --rate sane on a client network).

```bash
sudo apt install -y masscan
```

### Gobuster

Fast Go-based directory/DNS/vhost brute-forcer.

```bash
sudo apt install -y gobuster
```

### Dirsearch

Directory/file brute-forcer for web content discovery.

```bash
sudo apt install -y dirsearch
```

### SMB_Killer.py

Forces SMB signing-off targets to respond, useful for relay-attack setup validation.

```bash
mkdir -p "$HOME/Desktop/Tools"
curl -fL -o "$HOME/Desktop/Tools/SMB_Killer.py" https://raw.githubusercontent.com/overgrowncarrot1/SMB_Killer/65bd1640873f184f05df5276cb0d78f2fc4981fa/SMB_Killer.py
echo "cc2080c76d851b322508f22234e402bcd36b023f3d4870ee0b81c7cc5ae9771a  $HOME/Desktop/Tools/SMB_Killer.py" | sha256sum -c -
```

### UDPz

Docker-based UDP service scanner/prober — installs a native-feeling 'udpz' wrapper command backed by a container.

```bash
sudo systemctl enable --now docker
mkdir -p "$HOME/Desktop/Tools/udpz"
git clone https://github.com/FalconOpsLLC/udpz.git "$HOME/Desktop/Tools/udpz"
git -C "$HOME/Desktop/Tools/udpz" checkout d3dedb66727b9fea2140266f9df26c889518bf13        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/udpz" && sudo docker build --tag=udpz --network=host .
sudo usermod -aG docker "$USER"
sudo tee /usr/local/bin/udpz > /dev/null <<'WRAPPER_EOF'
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
sudo chmod +x /usr/local/bin/udpz
```

- udpz command installed to /usr/local/bin — log out/in for docker group to apply.

### RustScan

Ultra-fast Rust port scanner that pipes open ports straight into nmap for service/script scanning.

```bash
mkdir -p "$HOME/Desktop/Tools/rustscan"
curl -fL -o "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip" https://github.com/bee-san/RustScan/releases/download/2.4.1/rustscan.deb.zip
echo "9606f9a4b2ed3b46e6f23d3f5e135e9920ab81ba30af576ac3b68fb6702eeb6a  $HOME/Desktop/Tools/rustscan/rustscan.deb.zip" | sha256sum -c -
unzip -oq "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip" -d "$HOME/Desktop/Tools/rustscan"
sudo dpkg -i "$HOME"/Desktop/Tools/rustscan/rustscan_*_amd64.deb
sudo apt-get -f install -y        # pulls in any missing dependencies
```

### Nessus Essentials

Tenable Nessus vulnerability scanner (web UI at https://localhost:8834) — best-effort install of the latest Debian amd64 build + nessusd service.

```bash
mkdir -p "$HOME/Desktop/Tools/nessus"
# Find the newest Debian amd64 package in Tenable's download API:
url=$(curl -fsSL https://www.tenable.com/downloads/api/v2/pages/nessus/files | grep -Po '"file_url":\s*"\K[^"]*debian[^"]*amd64\.deb' | head -1)
echo "$url"
curl -fL -o "$HOME/Desktop/Tools/nessus/nessus.deb" "${url}?i_agree_to_tenable_license_agreement=true"
sudo dpkg -i "$HOME/Desktop/Tools/nessus/nessus.deb"
sudo systemctl enable --now nessusd
# (or download it in a browser from https://www.tenable.com/downloads/nessus, accept the licence, then dpkg -i)
```

- Finish in the browser at https://localhost:8834 — create an account, pick Nessus Essentials, wait for plugins to compile.

## Web & File Transfer

### Updog

SimpleHTTPServer replacement with upload support, ad hoc SSL, and basic auth — quick file transfer during engagements.

```bash
pipx install updog
```

## Windows Post-Exploitation Binaries

### Mimikatz

Credential extraction tool for Windows (LSASS dumping, Kerberos ticket abuse, etc.).

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip" https://github.com/gentilkiwi/mimikatz/releases/download/2.2.0-20220919/mimikatz_trunk.zip
echo "7accd179e8a6b2fc907e7e8d087c52a7f48084852724b03d25bebcada1acbca5  $HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip" | sha256sum -c -
```

### LaZagne

Retrieves passwords stored locally on a Windows host (browsers, WiFi, mail clients, etc.).

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/LaZagne.exe" https://github.com/AlessandroZ/LaZagne/releases/download/v2.4.7/LaZagne.exe
echo "dc06d62ee95062e714f2566c95b8edaabfd387023b1bf98a09078b84007d5268  $HOME/Desktop/Tools/windows-bins/LaZagne.exe" | sha256sum -c -
```

### Sysinternals Suite

Microsoft's official Windows admin/troubleshooting toolset — useful for living-off-the-land style operations.

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite.zip" https://download.sysinternals.com/files/SysinternalsSuite.zip
# (changes upstream constantly — no fixed checksum; HTTPS only)
unzip -q -o "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite.zip" -d "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite/"
```

## Cloud (AWS)

### AWS CLI

Official AWS command-line tool — credentials/session setup that Pacu and most AWS attack tooling build on top of.

```bash
mkdir -p "$HOME/Desktop/Tools/aws-cli"
curl -fL -o "$HOME/Desktop/Tools/aws-cli/awscliv2.zip" https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
# (changes upstream constantly — no fixed checksum; HTTPS only)
unzip -q -o "$HOME/Desktop/Tools/aws-cli/awscliv2.zip" -d "$HOME/Desktop/Tools/aws-cli"
sudo "$HOME/Desktop/Tools/aws-cli/aws/install"
```

- Run 'aws configure' to set your access key/secret before using Pacu or any AWS tooling.

### Pacu

AWS exploitation framework (Rhino Security Labs) — enumeration, privesc, persistence, and exfil modules against an AWS account.

```bash
pipx install pacu
```

- Requires the AWS CLI tool's credentials (or its own 'set_keys') — launch with: pacu

## OPSEC

### proxychains-ng

Force any TCP client through a SOCKS/HTTP proxy chain — routes tools through your pivots/C2 egress.

```bash
sudo apt install -y proxychains4
```

## System & Quality of Life

### Sublime Text

Text editor, useful for quick script edits/report writing outside a full IDE.

```bash
sudo mkdir -p /etc/apt/keyrings
curl -fsSL -o /tmp/sublimehq-pub.gpg https://download.sublimetext.com/sublimehq-pub.gpg
gpg --show-keys /tmp/sublimehq-pub.gpg        # fingerprint must be 1EDDE2CDFC025D17F6DA9EC0ADAE6AD28A8F901A
sudo install -m 644 /tmp/sublimehq-pub.gpg /etc/apt/keyrings/sublimehq-pub.asc
printf 'Types: deb\nURIs: https://download.sublimetext.com/\nSuites: apt/stable/\nSigned-By: /etc/apt/keyrings/sublimehq-pub.asc\n' | sudo tee /etc/apt/sources.list.d/sublime-text.sources
sudo apt update
sudo apt install -y sublime-text
```

### Terminator

Multi-pane terminal emulator — split/tile many tool sessions side by side in one window.

```bash
sudo apt install -y terminator
```

### System Update (reminder)

Not automated on purpose — prints the commands to run yourself: apt update/upgrade + updatedb.

```bash
sudo apt update && sudo apt upgrade -y
sudo updatedb
```

## System Optimization (VM/Bare-Metal)

### VM Guest Tools

Installs the guest-additions package matching the detected hypervisor (VMware/VirtualBox/QEMU-KVM). No-op on bare metal.

```bash
# Pick the line for your hypervisor (check with: systemd-detect-virt)
sudo apt install -y open-vm-tools-desktop                        # VMware
sudo apt install -y virtualbox-guest-x11 virtualbox-guest-utils  # VirtualBox
sudo apt install -y spice-vdagent qemu-guest-agent               # QEMU/KVM
```

### Disable Power Management

Disables screen blanking/suspend/lock on GNOME or XFCE — keeps long-running engagement sessions from locking the screen.

```bash
# See 01-new-vm-setup.md → step 7 (XFCE / MATE / GNOME commands).
```

### Silence PC Speaker

Blacklists the pcspkr kernel module so terminal bells stop making noise.

```bash
echo 'blacklist pcspkr' | sudo tee /etc/modprobe.d/nobeep.conf
```

