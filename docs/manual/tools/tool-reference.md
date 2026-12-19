# Tool reference — install, check, fix

Every tool RedForge installs (122), each with:

- **Is it installed?** — the same check RedForge's menus use, as one line you can paste.
- **Install** — the exact commands the script runs (pinned versions, checksums).
- **If it breaks** — first aid for this tool, then the common fixes for how it was installed.

> Generated from the script (`python3 ci/gen-manual-tools.py <transcript> --reference`), so it
> matches what RedForge does. The same install commands, grouped for reading straight through, are in
> [../installation/03-tools-by-category.md](../installation/03-tools-by-category.md).

## With RedForge

```bash
./redforge list                          # every tool with ✓ installed / ✗ missing
./redforge install CATEGORY TOOL         # install one tool (skips it if it's already there)
./redforge uninstall TOOL && ./redforge install CATEGORY TOOL   # clean reinstall
./redforge outdated TOOL                 # newer version available?
./redforge update TOOL                   # update it
./redforge fix-missing                   # re-check the base setup (headers, go/pipx, PATH …)
./redforge doctor                        # distro, containers, toolchains, key dependencies
```

`TOOL` is the key shown under each tool's name below; `CATEGORY` is the one next to it.

## Common fixes by install method

### apt packages

**`E: Unable to locate package` / `has no installation candidate`**

```bash
sudo apt update
apt-cache policy PACKAGE        # empty = not in your repos (check /etc/apt/sources.list.d/)
```

**`dpkg was interrupted` / `held broken packages`**

```bash
sudo dpkg --configure -a
sudo apt --fix-broken install -y
```

**Files missing or a command crashes after an upgrade**

```bash
sudo apt install --reinstall -y PACKAGE
```

**`NO_PUBKEY` / `The following signatures were invalid` on `apt update`**

```bash
./redforge fix signkey       # or by hand: ../installation/01-new-vm-setup.md#1-kali-archive-signing-key
```

### pipx (Python apps)

**`command not found` right after installing**

```bash
echo "$PATH" | tr ':' '\n' | grep -x "$HOME/.local/bin" || pipx ensurepath
exec zsh                     # or open a new terminal
```

**Worked before, now `bad interpreter` / `No module named …` / `python3.X: No such file` (the system Python was upgraded — common on rolling Kali/Parrot)**

```bash
pipx reinstall NAME
pipx reinstall-all            # every pipx app at once
```

**`'NAME' already seems to be installed` but it's broken**

```bash
pipx install --force SPEC     # SPEC = what the install block passes to pipx install
```

**The install fails while building a dependency (`gssapi`, `krb5-config`, `Python.h`, `openssl` …)**

```bash
sudo apt install -y build-essential python3-dev libssl-dev libffi-dev libkrb5-dev
# then run the pipx install line again
```

### git clones (and their virtualenvs)

**`destination path '…' already exists`**

```bash
git -C DIR status             # leftovers from an earlier try?
rm -rf DIR                    # then run the tool's install block again
```

**`pathspec '<commit>' did not match` on checkout**

```bash
git -C DIR fetch --all --tags
git -C DIR checkout COMMIT
```

**`venv/bin/python: No such file` / imports fail after a Python upgrade**

```bash
rm -rf DIR/venv               # then the tool's python3 -m venv + pip install lines again
```

**`Permission denied` running the script**

```bash
chmod +x DIR/SCRIPT.py
```

### go install (Go tools)

**`go: command not found`**

```bash
sudo apt install -y golang-go
```

**`requires go >= 1.xx` (the distro's Go is older than the tool needs)**

```bash
GOTOOLCHAIN=auto go install MODULE@VERSION     # Go fetches the toolchain it needs
```

**Installed but `command not found`**

```bash
ls "$(go env GOPATH)/bin"      # the binary is here — add it to PATH:
# ../installation/02-dev-toolchains.md#the-path-block
```

**Odd build errors after a Go upgrade**

```bash
go clean -cache -modcache
# then the go install line again
```

### downloads (curl + sha256sum)

**`sha256sum` prints **FAILED****

```bash
rm -f FILE                    # delete it — never run a file that fails the check
# download again; if it still fails, the publisher changed the file since RedForge reviewed it:
# update RedForge, or (accepting an unreviewed file) ./redforge --latest install CATEGORY TOOL
```

**`curl: (22) … 404`**

```bash
# the release was removed upstream — ./redforge --latest install CATEGORY TOOL fetches the newest
```

**`unzip`/`tar`/`gunzip`: unexpected end of file**

```bash
rm -f FILE                    # half-finished download — run the curl line again
```

### Docker / Podman stacks

**`permission denied … /var/run/docker.sock`**

```bash
sudo usermod -aG docker "$USER"    # then log out and back in (or: newgrp docker)
```

**`Cannot connect to the Docker daemon`**

```bash
sudo systemctl enable --now docker
```

**A web UI doesn't open / port already in use**

```bash
ss -ltnp | grep -E ':(8080|7474|7687)\b'
```

**See what a container is doing**

```bash
docker ps -a
docker logs CONTAINER --tail 50
```

## Tools

- [OSINT](#osint) — [theHarvester](#theharvester), [Amass](#amass), [Sherlock](#sherlock), [Maigret](#maigret), [GHunt](#ghunt), [Metagoofil](#metagoofil), [Holehe](#holehe), [Shodan CLI](#shodan-cli), [bbot](#bbot), [subfinder](#subfinder)
- [Web App Pentesting](#web-app-pentesting) — [ffuf](#ffuf), [sqlmap](#sqlmap), [Nuclei](#nuclei), [httpx (ProjectDiscovery)](#httpx-projectdiscovery), [katana](#katana), [feroxbuster](#feroxbuster), [wfuzz](#wfuzz), [testssl.sh](#testsslsh), [Arjun](#arjun), [jwt_tool](#jwttool), [XSStrike](#xsstrike), [webanalyze](#webanalyze), [SSLyze](#sslyze)
- [Phishing](#phishing) — [GoPhish](#gophish)
- [Active Directory Tools](#active-directory-tools) — [Impacket (stable)](#impacket-stable), [Impacket (latest)](#impacket-latest), [BloodHound (GUI/CE)](#bloodhound-guice), [BloodHound Control Scripts](#bloodhound-control-scripts), [BloodHound CLI](#bloodhound-cli), [BloodHound.py (CE Ingestor)](#bloodhoundpy-ce-ingestor), [BloodBash](#bloodbash), [BloodyAD](#bloodyad), [Certipy](#certipy), [ASRepCatcher](#asrepcatcher), [ldapdomaindump](#ldapdomaindump), [adidnsdump](#adidnsdump), [Group3r](#group3r), [ADRecon](#adrecon), [AD-PathFinder](#ad-pathfinder), [NetExec](#netexec), [SCCMSecrets.py](#sccmsecretspy), [Pre2k](#pre2k), [Invoke-Pre2kSpray](#invoke-pre2kspray), [bofhound](#bofhound), [ADExplorerSnapshot.py](#adexplorersnapshotpy), [PKINITtools](#pkinittools), [pywhisker](#pywhisker), [targetedKerberoast](#targetedkerberoast), [Timeroast](#timeroast), [Inveigh](#inveigh), [DomainPasswordSpray](#domainpasswordspray), [Coercer](#coercer), [Kerbrute](#kerbrute), [enum4linux-ng](#enum4linux-ng), [SharpHound](#sharphound), [RustHound-CE](#rusthound-ce), [SOAPHound](#soaphound), [SOAPy](#soapy), [adwsdomaindump](#adwsdomaindump), [Rubeus](#rubeus), [smbmap](#smbmap), [TREVORspray](#trevorspray), [pypykatz](#pypykatz), [lsassy](#lsassy), [DonPAPI](#donpapi), [HEKATOMB](#hekatomb), [pyldapsearch](#pyldapsearch), [PetitPotam](#petitpotam), [krbrelayx](#krbrelayx), [PlumHound](#plumhound), [PingCastle](#pingcastle), [SharpLDAPMonitor](#sharpldapmonitor), [SCCMHound](#sccmhound), [Sift](#sift), [Certify](#certify), [Stifle](#stifle), [Add-AltSecIDMapping.ps1](#add-altsecidmappingps1), [Whisker](#whisker), [SharpSCCM](#sharpsccm), [CMLoot](#cmloot), [DSInternals](#dsinternals), [ADCSTemplate](#adcstemplate)
- [Privilege Escalation](#privilege-escalation) — [PEASS-ng (linPEAS/winPEAS)](#peass-ng-linpeaswinpeas), [pspy](#pspy), [linux-exploit-suggester](#linux-exploit-suggester), [Seatbelt](#seatbelt), [PrivescCheck](#privesccheck), [Set-UserRights.ps1](#set-userrightsps1)
- [Command & Control / Shells](#command--control--shells) — [Penelope](#penelope), [Sliver C2](#sliver-c2), [rlwrap](#rlwrap), [PHP Reverse Shell](#php-reverse-shell), [Chisel](#chisel), [Donut](#donut), [Evilginx](#evilginx), [pypsrp](#pypsrp), [Hydra](#hydra)
- [Pivoting & Tunneling](#pivoting--tunneling) — [Ligolo-ng](#ligolo-ng), [rdp2tcp](#rdp2tcp), [Remmina](#remmina), [xfreerdp3 (FreeRDP 3)](#xfreerdp3-freerdp-3)
- [Reconnaissance & Scanning](#reconnaissance--scanning) — [Naabu](#naabu), [masscan](#masscan), [Gobuster](#gobuster), [Dirsearch](#dirsearch), [SMB_Killer.py](#smbkillerpy), [UDPz](#udpz), [RustScan](#rustscan), [Nessus Essentials](#nessus-essentials)
- [Web & File Transfer](#web--file-transfer) — [Updog](#updog)
- [Windows Post-Exploitation Binaries](#windows-post-exploitation-binaries) — [Mimikatz](#mimikatz), [LaZagne](#lazagne), [Sysinternals Suite](#sysinternals-suite)
- [Cloud (AWS)](#cloud-aws) — [AWS CLI](#aws-cli), [Pacu](#pacu)
- [OPSEC](#opsec) — [proxychains-ng](#proxychains-ng)
- [System & Quality of Life](#system--quality-of-life) — [Sublime Text](#sublime-text), [Terminator](#terminator), [System Update (reminder)](#system-update-reminder)
- [System Optimization (VM/Bare-Metal)](#system-optimization-vmbare-metal) — [VM Guest Tools](#vm-guest-tools), [Disable Power Management](#disable-power-management), [Silence PC Speaker](#silence-pc-speaker)

## OSINT

### theHarvester

Email/subdomain/employee-name recon aggregator across search engines and public APIs.  
`theharvester` · category `osint`

**Is it installed?** — apt package `theharvester`

```bash
dpkg -s theharvester >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y theharvester
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y theharvester
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall theharvester && ./redforge install osint theharvester`

### Amass

OWASP subdomain enumeration and external attack-surface mapping.  
`amass` · category `osint`

**Is it installed?** — apt package `amass`

```bash
dpkg -s amass >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y amass
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y amass
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall amass && ./redforge install osint amass`

### Sherlock

Username enumeration across hundreds of social platforms.  
`sherlock` · category `osint`

**Is it installed?** — pipx app `sherlock-project` **or** command `sherlock` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^sherlock-project ' || command -v sherlock >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install sherlock-project
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall sherlock-project
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall sherlock && ./redforge install osint sherlock`

### Maigret

Deeper username OSINT than Sherlock — 200+ sites plus profile-detail parsing/report generation.  
`maigret` · category `osint`

**Is it installed?** — pipx app `maigret`

```bash
pipx list --short 2>/dev/null | grep -qiE '^maigret ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install maigret
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall maigret
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall maigret && ./redforge install osint maigret`

### GHunt

Google account OSINT — Gaia ID resolution, Calendar, Maps reviews, and other exposed Google account artifacts.  
`ghunt` · category `osint`

**Is it installed?** — pipx app `ghunt`

```bash
pipx list --short 2>/dev/null | grep -qiE '^ghunt ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y build-essential
sudo apt install -y python3-dev
sudo apt install -y libjpeg-dev
sudo apt install -y zlib1g-dev
pipx install ghunt
```

- Run 'ghunt login' once to authenticate before using its lookup commands.

**If it breaks**

- Reinstall the packages:

  ```bash
  sudo apt update && sudo apt install --reinstall -y build-essential python3-dev libjpeg-dev zlib1g-dev
  ```
- Rebuild its pipx environment:

  ```bash
  pipx reinstall ghunt
  ```
- More: [apt packages](#apt-packages) · [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall ghunt && ./redforge install osint ghunt`

### Metagoofil

Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata (authors, software, paths).  
`metagoofil` · category `osint`

**Is it installed?** — apt package `metagoofil`

```bash
dpkg -s metagoofil >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y metagoofil
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y metagoofil
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall metagoofil && ./redforge install osint metagoofil`

### Holehe

Checks an email address against 120+ sites' password-reset/signup flows to find where it's registered.  
`holehe` · category `osint`

**Is it installed?** — pipx app `holehe`

```bash
pipx list --short 2>/dev/null | grep -qiE '^holehe ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install holehe
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall holehe
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall holehe && ./redforge install osint holehe`

### Shodan CLI

Command-line client for Shodan's internet-wide device/service search — quick exposure checks by IP/org/query.  
`shodan_cli` · category `osint`

**Is it installed?** — pipx app `shodan`

```bash
pipx list --short 2>/dev/null | grep -qiE '^shodan ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install shodan
```

- Run 'shodan init <API_KEY>' once (free account at shodan.io) before using lookups.

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall shodan
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall shodan_cli && ./redforge install osint shodan_cli`

### bbot

Recursive OSINT / attack-surface scanner (subdomains, ports, web, cloud buckets) from BlackLantern — modular, chainable recon.  
`bbot` · category `osint`

**Is it installed?** — pipx app `bbot` **or** command `bbot` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^bbot ' || command -v bbot >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install bbot
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall bbot
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall bbot && ./redforge install osint bbot`

### subfinder

Fast passive subdomain enumeration from ProjectDiscovery — pulls from dozens of sources, chains into httpx/nuclei.  
`subfinder` · category `osint`

**Is it installed?** — command `subfinder` on your PATH **or** `$HOME/go/bin/subfinder` exists

```bash
{ command -v subfinder >/dev/null || test -e "$HOME/go/bin/subfinder"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@v2.17.0
```

**If it breaks**

- Rebuild it with the Go version it asks for:

  ```bash
  GOTOOLCHAIN=auto go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@v2.17.0
  ```
- More: [go install (Go tools)](#go-install-go-tools)
- With RedForge: `./redforge uninstall subfinder && ./redforge install osint subfinder`

## Web App Pentesting

### ffuf

Fast Go-based fuzzer — directories, parameters, headers, vhosts, not just paths.  
`ffuf` · category `webapp`

**Is it installed?** — apt package `ffuf`

```bash
dpkg -s ffuf >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y ffuf
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y ffuf
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall ffuf && ./redforge install webapp ffuf`

### sqlmap

SQL injection detection and exploitation automation.  
`sqlmap` · category `webapp`

**Is it installed?** — apt package `sqlmap`

```bash
dpkg -s sqlmap >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y sqlmap
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y sqlmap
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall sqlmap && ./redforge install webapp sqlmap`

### Nuclei

Template-driven vulnerability scanner (ProjectDiscovery) with a huge community template library.  
`nuclei` · category `webapp`

**Is it installed?** — apt package `nuclei`

```bash
dpkg -s nuclei >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y nuclei
nuclei -update-templates
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y nuclei
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall nuclei && ./redforge install webapp nuclei`

### httpx (ProjectDiscovery)

Fast HTTP probing (ProjectDiscovery) — tech detection, status/title/screenshot, chains into nuclei/katana.  
`httpx` · category `webapp`

**Is it installed?** — apt package `httpx-toolkit` **or** command `httpx-toolkit` on your PATH **or** `$HOME/go/bin/httpx` exists

```bash
{ dpkg -s httpx-toolkit >/dev/null 2>&1 || command -v httpx-toolkit >/dev/null || test -e "$HOME/go/bin/httpx"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y httpx-toolkit
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y httpx-toolkit
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall httpx && ./redforge install webapp httpx`

### katana

Fast, headless-capable web crawler (ProjectDiscovery) — feeds URLs into httpx/nuclei pipelines.  
`katana` · category `webapp`

**Is it installed?** — apt package `katana` **or** command `katana` on your PATH

```bash
{ dpkg -s katana >/dev/null 2>&1 || command -v katana >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y katana
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y katana
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall katana && ./redforge install webapp katana`

### feroxbuster

Recursive content discovery, faster than dirsearch on large directory trees.  
`feroxbuster` · category `webapp`

**Is it installed?** — apt package `feroxbuster`

```bash
dpkg -s feroxbuster >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y feroxbuster
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y feroxbuster
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall feroxbuster && ./redforge install webapp feroxbuster`

### wfuzz

Veteran web fuzzer — payload injection into any part of a request (URL, headers, POST body, cookies).  
`wfuzz` · category `webapp`

**Is it installed?** — apt package `wfuzz`

```bash
dpkg -s wfuzz >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y wfuzz
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y wfuzz
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall wfuzz && ./redforge install webapp wfuzz`

### testssl.sh

TLS/SSL configuration scanner — protocol/cipher weaknesses, cert issues, known vulns (Heartbleed, etc.).  
`testssl` · category `webapp`

**Is it installed?** — apt package `testssl.sh`

```bash
dpkg -s testssl.sh >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y testssl.sh
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y testssl.sh
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall testssl && ./redforge install webapp testssl`

### Arjun

HTTP parameter discovery — finds hidden GET/POST/JSON parameters an app accepts but doesn't document.  
`arjun` · category `webapp`

**Is it installed?** — pipx app `arjun`

```bash
pipx list --short 2>/dev/null | grep -qiE '^arjun ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install arjun
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall arjun
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall arjun && ./redforge install webapp arjun`

### jwt_tool

JWT security testing — signature tampering, alg-confusion, known-key/weak-secret cracking, claim fuzzing.  
`jwt_tool` · category `webapp`

**Is it installed?** — `$HOME/Desktop/Tools/jwt_tool/venv` exists

```bash
test -e "$HOME/Desktop/Tools/jwt_tool/venv" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/ticarpi/jwt_tool.git "$HOME/Desktop/Tools/jwt_tool"
git -C "$HOME/Desktop/Tools/jwt_tool" checkout 3bc7407cf2222d6a821dcc19c776e5a1b1cb9a9b        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/jwt_tool/venv"
"$HOME/Desktop/Tools/jwt_tool/venv/bin/pip" install -q -r "$HOME/Desktop/Tools/jwt_tool/requirements.txt"
chmod +x "$HOME/Desktop/Tools/jwt_tool/jwt_tool.py"
```

- Run via: "$HOME/Desktop/Tools/jwt_tool/venv/bin/python" "$HOME/Desktop/Tools/jwt_tool/jwt_tool.py"

**If it breaks**

- Rebuild its virtualenv:

  ```bash
  rm -rf "$HOME/Desktop/Tools/jwt_tool/venv"
  # then run the python3 -m venv and pip lines from the install block again
  ```
- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/jwt_tool"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall jwt_tool && ./redforge install webapp jwt_tool`

### XSStrike

Advanced XSS detection — context-aware payload generation, DOM analysis, WAF fingerprinting/bypass.  
`xsstrike` · category `webapp`

**Is it installed?** — `$HOME/Desktop/Tools/XSStrike/venv` exists

```bash
test -e "$HOME/Desktop/Tools/XSStrike/venv" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/s0md3v/XSStrike.git "$HOME/Desktop/Tools/XSStrike"
git -C "$HOME/Desktop/Tools/XSStrike" checkout ab27955d367432f944d8f29897e09c15356e76f7        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/XSStrike/venv"
"$HOME/Desktop/Tools/XSStrike/venv/bin/pip" install -q -r "$HOME/Desktop/Tools/XSStrike/requirements.txt"
```

- Run via: "$HOME/Desktop/Tools/XSStrike/venv/bin/python" "$HOME/Desktop/Tools/XSStrike/xsstrike.py"

**If it breaks**

- Rebuild its virtualenv:

  ```bash
  rm -rf "$HOME/Desktop/Tools/XSStrike/venv"
  # then run the python3 -m venv and pip lines from the install block again
  ```
- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/XSStrike"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall xsstrike && ./redforge install webapp xsstrike`

### webanalyze

Wappalyzer fingerprinting at scale (Go) — crawl and tech-ID many hosts quickly.  
`webanalyze` · category `webapp`

**Is it installed?** — command `webanalyze` on your PATH **or** `$HOME/go/bin/webanalyze` exists

```bash
{ command -v webanalyze >/dev/null || test -e "$HOME/go/bin/webanalyze"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
go install github.com/rverton/webanalyze/cmd/webanalyze@v0.4.6
```

**If it breaks**

- Rebuild it with the Go version it asks for:

  ```bash
  GOTOOLCHAIN=auto go install github.com/rverton/webanalyze/cmd/webanalyze@v0.4.6
  ```
- More: [go install (Go tools)](#go-install-go-tools)
- With RedForge: `./redforge uninstall webanalyze && ./redforge install webapp webanalyze`

### SSLyze

Scriptable TLS/SSL configuration scanner (ciphers, protocols, cert chain, known TLS flaws).  
`sslyze` · category `webapp`

**Is it installed?** — pipx app `sslyze` **or** command `sslyze` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^sslyze ' || command -v sslyze >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install sslyze
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall sslyze
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall sslyze && ./redforge install webapp sslyze`

## Phishing

### GoPhish

Open-source phishing campaign framework — templates, landing pages, tracking, and result dashboards.  
`gophish` · category `phishing`

**Is it installed?** — `$HOME/Desktop/Tools/gophish/gophish` exists

```bash
test -e "$HOME/Desktop/Tools/gophish/gophish" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/gophish"
curl -fL -o "$HOME/Desktop/Tools/gophish/gophish.zip" https://github.com/gophish/gophish/releases/download/v0.12.1/gophish-v0.12.1-linux-64bit.zip
echo "44f598c1eeb72c3b08fa73d57049022d96cea2872283b87a73d21af78a2c6d47  $HOME/Desktop/Tools/gophish/gophish.zip" | sha256sum -c -
unzip -q -o "$HOME/Desktop/Tools/gophish/gophish.zip" -d "$HOME/Desktop/Tools/gophish"
chmod +x "$HOME/Desktop/Tools/gophish/gophish"
```

- Launch with: cd "$HOME/Desktop/Tools/gophish" && sudo ./gophish — admin UI defaults to https://127.0.0.1:3333
- First-run admin password is printed to the console/log on initial launch.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/gophish/gophish.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall gophish && ./redforge install phishing gophish`

## Active Directory Tools

### Impacket (stable)

Distro-packaged Impacket — the build most tools work with. Commands: impacket-secretsdump, impacket-GetUserSPNs, …  
`impacket_stable` · category `ad`

**Is it installed?** — apt package `python3-impacket`

```bash
dpkg -s python3-impacket >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y python3-impacket impacket-scripts
```

**If it breaks**

- Reinstall the packages:

  ```bash
  sudo apt update && sudo apt install --reinstall -y python3-impacket impacket-scripts
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall impacket_stable && ./redforge install ad impacket_stable`

### Impacket (latest)

Newest Impacket from PyPI in an isolated pipx venv. Commands: secretsdump.py, GetUserSPNs.py, … Can break some tools — use alongside stable.  
`impacket` · category `ad`

**Is it installed?** — pipx app `impacket`

```bash
pipx list --short 2>/dev/null | grep -qiE '^impacket ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install impacket
```

- Latest Impacket commands end in .py (secretsdump.py); stable ones are impacket-* — they don't clash.

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall impacket
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall impacket && ./redforge install ad impacket`

### BloodHound (GUI/CE)

Graph-based AD/Azure attack path analysis tool — self-hosted Community Edition web UI.  
`bloodhound` · category `ad`

**Is it installed?**

```bash
{ dpkg -s bloodhound >/dev/null 2>&1 || test -e "$HOME/Desktop/Tools/bloodhound-ce/docker-compose.yml"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y bloodhound
```

- Kali/Parrot apt package: run 'sudo bloodhound-setup' once (neo4j + postgres first-run), then 'sudo bloodhound' to start. UI: http://localhost:8080/ui/login

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y bloodhound
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall bloodhound && ./redforge install ad bloodhound`

### BloodHound Control Scripts

bloodhound-stop/-restart/-status wrappers in ~/.local/bin — the apt 'bloodhound' package ships only start + first-run setup, no stop/status of its own.  
`bloodhound_ctl` · category `ad`

**Is it installed?** — `$HOME/.local/bin/bloodhound-status` exists

```bash
test -e "$HOME/.local/bin/bloodhound-status" && echo "installed" || echo "NOT installed"
```

**Install**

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

**If it breaks**

- With RedForge: `./redforge uninstall bloodhound_ctl && ./redforge install ad bloodhound_ctl`

### BloodHound CLI

Official CLI for managing a self-hosted BloodHound Community Edition deployment.  
`bloodhound_cli` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli` exists

```bash
test -e "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/bloodhound-cli"
curl -fL -o "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz" https://github.com/SpecterOps/bloodhound-cli/releases/download/v0.2.1/bloodhound-cli-linux-amd64.tar.gz
echo "2f932d8174f3ed69adf38a8ae94fa58f56d92fadecae8e240f767bb88d449983  $HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz" | sha256sum -c -
tar -xzf "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz" -C "$HOME/Desktop/Tools/bloodhound-cli" && chmod +x "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli"
```

- Binary at: "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli" (symlink to /usr/local/bin if you want it on PATH)

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall bloodhound_cli && ./redforge install ad bloodhound_cli`

### BloodHound.py (CE Ingestor)

Python ingestor that collects AD data for BloodHound CE — adds 'bloodhound-ce-python' to PATH.  
`bloodhound_py` · category `ad`

**Is it installed?** — pipx app `bloodhound-ce`

```bash
pipx list --short 2>/dev/null | grep -qiE '^bloodhound-ce ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install bloodhound-ce
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall bloodhound-ce
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall bloodhound_py && ./redforge install ad bloodhound_py`

### BloodBash

Serverless BloodHound alternative — ingests the same collector output BloodHound does for quick AD enumeration, with no database or web UI to stand up.  
`bloodbash` · category `ad`

**Is it installed?** — pipx app `bloodbash` **or** command `bloodbash` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^bloodbash ' || command -v bloodbash >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/DotNetRussell/BloodBash@0a7339b6171d9fa4a8150a67dbe3f40195c79894
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall bloodbash
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall bloodbash && ./redforge install ad bloodbash`

### BloodyAD

AD privilege escalation framework for DACL abuse (ACL-based attacks like write permissions on objects).  
`bloodyad` · category `ad`

**Is it installed?** — pipx app `bloodyad`

```bash
pipx list --short 2>/dev/null | grep -qiE '^bloodyad ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install bloodyad
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall bloodyad
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall bloodyad && ./redforge install ad bloodyad`

### Certipy

AD CS (Active Directory Certificate Services) enumeration and abuse tool — finds and exploits ESC1-style misconfigurations.  
`certipy_ad` · category `ad`

**Is it installed?** — pipx app `certipy-ad`

```bash
pipx list --short 2>/dev/null | grep -qiE '^certipy-ad ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install certipy-ad
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall certipy-ad
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall certipy_ad && ./redforge install ad certipy_ad`

### ASRepCatcher

Listens for and captures AS-REP hashes on the fly by manipulating DNS/timing during password-spray-style AS-REQs.  
`asrepcatcher` · category `ad`

**Is it installed?** — pipx app `asrepcatcher` **or** command `asrepcatcher` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^asrepcatcher ' || command -v asrepcatcher >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/Yaxxine7/ASRepCatcher@4b70dcaf09dc75b4c1b60965c883ada2128adf8c
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall asrepcatcher
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall asrepcatcher && ./redforge install ad asrepcatcher`

### ldapdomaindump

Dumps an AD domain via LDAP into human-readable HTML/JSON/greppable reports (users, groups, computers, policy).  
`ldapdomaindump` · category `ad`

**Is it installed?** — pipx app `ldapdomaindump`

```bash
pipx list --short 2>/dev/null | grep -qiE '^ldapdomaindump ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install ldapdomaindump
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall ldapdomaindump
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall ldapdomaindump && ./redforge install ad ldapdomaindump`

### adidnsdump

Dumps AD-integrated DNS zones over LDAP — finds internal hostnames DNS recon alone would miss.  
`adidnsdump` · category `ad`

**Is it installed?** — pipx app `adidnsdump` **or** command `adidnsdump` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^adidnsdump ' || command -v adidnsdump >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install adidnsdump
```

- Run 'adidnsdump -u <domain>\<user> -p <pass> <dc-ip>' to dump the zone.

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall adidnsdump
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall adidnsdump && ./redforge install ad adidnsdump`

### Group3r

Enumerates AD Group Policy Objects (GPOs) and flags misconfigurations — run from a domain-joined Windows host.  
`group3r` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/Group3r.exe` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/Group3r.exe" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/Group3r.exe" https://github.com/Group3r/Group3r/releases/download/1.0.69/Group3r.exe
echo "8f71cf000b5092e214f6e52470b702ce662ad2ed0deff86c26728a0e3532ef25  $HOME/Desktop/Tools/windows-bins/Group3r.exe" | sha256sum -c -
```

- Windows tool — run from a domain-joined host, e.g. Group3r.exe -f out.log

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/Group3r.exe"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall group3r && ./redforge install ad group3r`

### ADRecon

One-pass PowerShell extraction of ACLs, GPOs, trusts, and CA templates into a single Excel report — run on a domain host.  
`adrecon` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/ADRecon/.git` exists

```bash
test -e "$HOME/Desktop/Tools/ADRecon/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/adrecon/ADRecon "$HOME/Desktop/Tools/ADRecon"
git -C "$HOME/Desktop/Tools/ADRecon" checkout d2ba12c71aef40e07cfe6be6fd98e94f2406b85c        # the commit RedForge pins (reviewed version)
```

- Windows tool — copy ADRecon.ps1 to a domain-joined host and run it there.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/ADRecon"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall adrecon && ./redforge install ad adrecon`

### AD-PathFinder

Attack-path mapping across AD, ADCS, SCCM, and MSSQL on top of BloodHound CE + OpenGraph data — finds the choke points that collapse the most attack paths at once.  
`adpathfinder` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/AD-PathFinder/.venv` exists

```bash
test -e "$HOME/Desktop/Tools/AD-PathFinder/.venv" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/NetSPI/AD-PathFinder.git "$HOME/Desktop/Tools/AD-PathFinder"
git -C "$HOME/Desktop/Tools/AD-PathFinder" checkout 8a30308e67373de49c2011db3954e6de5586da28        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/AD-PathFinder/.venv"
cd "$HOME/Desktop/Tools/AD-PathFinder" && "$HOME/Desktop/Tools/AD-PathFinder/.venv/bin/pip" install -q -e .
```

- Run via: "$HOME/Desktop/Tools/AD-PathFinder/.venv/bin/adpathfinder" --help (or activate the venv first)

**If it breaks**

- Rebuild its virtualenv:

  ```bash
  rm -rf "$HOME/Desktop/Tools/AD-PathFinder/.venv"
  # then run the python3 -m venv and pip lines from the install block again
  ```
- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/AD-PathFinder"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall adpathfinder && ./redforge install ad adpathfinder`

### NetExec

Swiss-army-knife network protocol pentesting tool (SMB/WinRM/LDAP/SSH/etc.) — spiritual successor to CrackMapExec.  
`netexec` · category `ad`

**Is it installed?** — pipx app `netexec`

```bash
pipx list --short 2>/dev/null | grep -qiE '^netexec ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/Pennyw0rth/NetExec@b78e4a5c0913b4649e1d1c779fbdeffc92b2fd48
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall netexec
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall netexec && ./redforge install ad netexec`

### SCCMSecrets.py

Exploits misconfigured SCCM (Configuration Manager) Policies/Network Access Accounts to extract credentials.  
`sccmsecrets` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/SCCMSecrets/.venv` exists

```bash
test -e "$HOME/Desktop/Tools/SCCMSecrets/.venv" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/synacktiv/SCCMSecrets.git "$HOME/Desktop/Tools/SCCMSecrets"
git -C "$HOME/Desktop/Tools/SCCMSecrets" checkout 5488158d097a7f76b879e0e5db7d9e123380fd7a        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/SCCMSecrets/.venv"
"$HOME/Desktop/Tools/SCCMSecrets/.venv/bin/pip" install -q -r "$HOME/Desktop/Tools/SCCMSecrets/requirements.txt"
```

- Run via: "$HOME/Desktop/Tools/SCCMSecrets/.venv/bin/python" "$HOME/Desktop/Tools/SCCMSecrets/sccmsecrets.py"

**If it breaks**

- Rebuild its virtualenv:

  ```bash
  rm -rf "$HOME/Desktop/Tools/SCCMSecrets/.venv"
  # then run the python3 -m venv and pip lines from the install block again
  ```
- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/SCCMSecrets"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall sccmsecrets && ./redforge install ad sccmsecrets`

### Pre2k

Finds and exploits pre-Windows 2000 compatible computer accounts with predictable default passwords.  
`pre2k` · category `ad`

**Is it installed?** — pipx app `pre2k`

```bash
pipx list --short 2>/dev/null | grep -qiE '^pre2k ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/garrettfoster13/pre2k.git "$HOME/Desktop/Tools/pre2k"
git -C "$HOME/Desktop/Tools/pre2k" checkout 55b1c530cb6c49858e7a9d36afd33be7ba3c9e1e        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/pre2k" && pipx install .
```

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/pre2k"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall pre2k && ./redforge install ad pre2k`

### Invoke-Pre2kSpray

Low-noise pre2k-style password spray (PowerShell) that skips actively-rotating (recently password-changed) computer accounts.  
`invoke_pre2kspray` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1` exists

```bash
test -e "$HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
curl -fL -o "$HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1" https://raw.githubusercontent.com/eversinc33/Invoke-Pre2kSpray/8f44af80fc343502ad67a848766dd6a5bbac8b38/Pre2kSpray.ps1
echo "2e484e42b1ec441c51a7ffbf873281048ca1918e542e484ba1bf0fdc93edafa7  $HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1" | sha256sum -c -
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-scripts/Pre2kSpray.ps1"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall invoke_pre2kspray && ./redforge install ad invoke_pre2kspray`

### bofhound

Parses Beacon Object File (BOF) output from Cobalt Strike/Sliver AD collection into BloodHound-importable JSON — OPSEC-friendly ingestion.  
`bofhound` · category `ad`

**Is it installed?** — pipx app `bofhound`

```bash
pipx list --short 2>/dev/null | grep -qiE '^bofhound ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install bofhound
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall bofhound
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall bofhound && ./redforge install ad bofhound`

### ADExplorerSnapshot.py

Converts a Microsoft-signed AD Explorer snapshot into BloodHound JSON — collect with a legitimate tool, avoid offensive-collector signatures.  
`adexplorersnapshot` · category `ad`

**Is it installed?** — pipx app `adexplorersnapshot` **or** command `adexplorersnapshot` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^adexplorersnapshot ' || command -v adexplorersnapshot >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/c3c/ADExplorerSnapshot.py.git@4772430ced2e4c0bc3cdf21ad6b4f9428f32501c
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall adexplorersnapshot
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall adexplorersnapshot && ./redforge install ad adexplorersnapshot`

### PKINITtools

gettgtpkinit / getnthash / gets4uticket — Kerberos PKINIT abuse scripts (certificate-based auth attacks).  
`pkinit_tools` · category `ad`

**Is it installed?** — `$HOME/.local/bin/gettgtpkinit.py` exists

```bash
test -e "$HOME/.local/bin/gettgtpkinit.py" && echo "installed" || echo "NOT installed"
```

**Install**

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

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/.local/bin/gettgtpkinit.py"
  # then the curl + sha256sum lines again
  ```
- Download it again:

  ```bash
  rm -f "$HOME/.local/bin/getnthash.py"
  # then the curl + sha256sum lines again
  ```
- Download it again:

  ```bash
  rm -f "$HOME/.local/bin/gets4uticket.py"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall pkinit_tools && ./redforge install ad pkinit_tools`

### pywhisker

Abuses msDS-KeyCredentialLink for Shadow Credentials attacks (adds attacker-controlled certs to an account).  
`pywhisker` · category `ad`

**Is it installed?** — `$HOME/.local/bin/pywhisker.py` exists

```bash
test -e "$HOME/.local/bin/pywhisker.py" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/.local/bin"
curl -fL -o "$HOME/.local/bin/pywhisker.py" https://raw.githubusercontent.com/ShutdownRepo/pywhisker/76d7e5d366d64ee79edc30e62e1b1274c9300ce4/pywhisker/pywhisker.py
echo "df4b2277c59a49545b56ed9acd91a1e66e1894706910cad86c8a46d3bee5d840  $HOME/.local/bin/pywhisker.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/pywhisker.py"
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/.local/bin/pywhisker.py"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall pywhisker && ./redforge install ad pywhisker`

### targetedKerberoast

Kerberoasts accounts without needing an SPN-granting privilege — requests service tickets for accounts you specify.  
`targeted_kerberoast` · category `ad`

**Is it installed?** — `$HOME/.local/bin/targetedKerberoast.py` exists

```bash
test -e "$HOME/.local/bin/targetedKerberoast.py" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/.local/bin"
curl -fL -o "$HOME/.local/bin/targetedKerberoast.py" https://raw.githubusercontent.com/ShutdownRepo/targetedKerberoast/5857fb41300e934068f500fa545b2f005be0df11/targetedKerberoast.py
echo "29aacdd2ff7ea1e7ca85723b54780ea68bd6573a464b1f836116387c75ec23bd  $HOME/.local/bin/targetedKerberoast.py" | sha256sum -c -
chmod +x "$HOME/.local/bin/targetedKerberoast.py"
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/.local/bin/targetedKerberoast.py"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall targeted_kerberoast && ./redforge install ad targeted_kerberoast`

### Timeroast

Retrieves unauthenticated MS-SNTP hashes for every machine account via NTP, for offline cracking — no domain creds needed.  
`timeroast` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Timeroast/timeroast.py` exists

```bash
test -e "$HOME/Desktop/Tools/Timeroast/timeroast.py" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/SecuraBV/Timeroast "$HOME/Desktop/Tools/Timeroast"
git -C "$HOME/Desktop/Tools/Timeroast" checkout ec58a2a6ca7bedccc82d467bda906b7901b612c9        # the commit RedForge pins (reviewed version)
```

- Linux tool — run: sudo python3 "$HOME/Desktop/Tools/Timeroast/timeroast.py" <DC-IP>

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Timeroast"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall timeroast && ./redforge install ad timeroast`

### Inveigh

Windows-side LLMNR/NBNS/mDNS spoofer and man-in-the-middle tool (C#/PowerShell, run on a Windows host/relay point).  
`inveigh` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Inveigh/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Inveigh/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/Kevin-Robertson/Inveigh "$HOME/Desktop/Tools/Inveigh"
git -C "$HOME/Desktop/Tools/Inveigh" checkout 7aea2e7213c9e89ad13fb132d048cf589c6a03f7        # the commit RedForge pins (reviewed version)
```

- Inveigh is a Windows tool — copy the repo's compiled binary or .ps1 to your target/relay Windows host.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Inveigh"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall inveigh && ./redforge install ad inveigh`

### DomainPasswordSpray

PowerShell script for password-spraying an AD domain (respects lockout policy).  
`domain_password_spray` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1` exists

```bash
test -e "$HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
curl -fL -o "$HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1" https://raw.githubusercontent.com/dafthack/DomainPasswordSpray/7c4b3ea421facc264a4898199f4fabb5697bda00/DomainPasswordSpray.ps1
echo "bc11725508647db65d34def9d38ab690c66ed38a4f37d06c2cb9f131e34f6957  $HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1" | sha256sum -c -
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-scripts/DomainPasswordSpray.ps1"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall domain_password_spray && ./redforge install ad domain_password_spray`

### Coercer

Automates authentication-coercion attacks (PetitPotam-style) against a list of targets to force them to auth to you.  
`coercer` · category `ad`

**Is it installed?** — pipx app `coercer`

```bash
pipx list --short 2>/dev/null | grep -qiE '^coercer ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install coercer
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall coercer
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall coercer && ./redforge install ad coercer`

### Kerbrute

Fast Kerberos pre-auth username enumeration and password spraying — no lockout-triggering LDAP/SMB binds.  
`kerbrute` · category `ad`

**Is it installed?** — command `kerbrute` on your PATH **or** `$HOME/go/bin/kerbrute` exists

```bash
{ command -v kerbrute >/dev/null || test -e "$HOME/go/bin/kerbrute"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
go install github.com/ropnop/kerbrute@v1.0.3
```

**If it breaks**

- Rebuild it with the Go version it asks for:

  ```bash
  GOTOOLCHAIN=auto go install github.com/ropnop/kerbrute@v1.0.3
  ```
- More: [go install (Go tools)](#go-install-go-tools)
- With RedForge: `./redforge uninstall kerbrute && ./redforge install ad kerbrute`

### enum4linux-ng

Modernized SMB/AD enumeration (users, groups, shares, policy) — actively maintained successor to enum4linux.  
`enum4linux_ng` · category `ad`

**Is it installed?** — apt package `enum4linux-ng`

```bash
dpkg -s enum4linux-ng >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y enum4linux-ng
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y enum4linux-ng
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall enum4linux_ng && ./redforge install ad enum4linux_ng`

### SharpHound

Official native Windows BloodHound collector — an OPSEC-tunable alternative to the Python ingestor for on-host collection.  
`sharphound` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/SharpHound.zip` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/SharpHound.zip" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/SharpHound.zip" https://github.com/SpecterOps/SharpHound/releases/download/v2.18.0/SharpHound_v2.18.0_windows_x86.zip
echo "e2338709ee9d4b11c17ae965dfec121a97927c4510b0a32f7a48e5b0a082c169  $HOME/Desktop/Tools/windows-bins/SharpHound.zip" | sha256sum -c -
```

- Windows tool — copy SharpHound.exe/.ps1 from the zip to your target/relay Windows host.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/SharpHound.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall sharphound && ./redforge install ad sharphound`

### RustHound-CE

Cross-platform (Rust) BloodHound Community Edition collector — runs from a Linux attack box, no Windows foothold needed.  
`rusthound` · category `ad`

**Is it installed?** — command `rusthound-ce` on your PATH **or** `$HOME/Desktop/Tools/rusthound-ce/rusthound-ce` exists

```bash
{ command -v rusthound-ce >/dev/null || test -e "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/rusthound-ce"
curl -fL -o "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz" https://github.com/g0h4n/RustHound-CE/releases/download/v2.5.53/rusthound-ce-Linux-gnu-x86_64.tar.gz
echo "49e0015384e5fbde68b04f9a36a8794117f86835875b4726874ec2bab87b61fd  $HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz" | sha256sum -c -
tar -xzf "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz" -C "$HOME/Desktop/Tools/rusthound-ce" && chmod +x "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce" 2>/dev/null || true
```

- Linux collector — run: "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce" -d <domain> -u <user> -p <pass> -c All --zip

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/rusthound-ce/rusthound-ce-linux.tar.gz"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall rusthound && ./redforge install ad rusthound`

### SOAPHound

Collects AD data via Active Directory Web Services (ADWS) instead of direct LDAP — a quieter network footprint. C#, run on Windows.  
`soaphound` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/SOAPHound/.git` exists

```bash
test -e "$HOME/Desktop/Tools/SOAPHound/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/FalconForceTeam/SOAPHound "$HOME/Desktop/Tools/SOAPHound"
git -C "$HOME/Desktop/Tools/SOAPHound" checkout 818a0b5add9d70c3d210f0ddcde781a85cd0cba2        # the commit RedForge pins (reviewed version)
```

- Source only — build with 'dotnet build -c Release', then transfer SOAPHound.exe to a domain host.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/SOAPHound"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall soaphound && ./redforge install ad soaphound`

### SOAPy

Offensive Active Directory Web Services (ADWS) interaction over a SOCKS5 proxy — enumerate/act through ADWS from a pivot instead of direct LDAP.  
`soapy` · category `ad`

**Is it installed?** — command `SOAPy` on your PATH **or** pipx app `soapy` **or** pipx app `soapy`

```bash
{ command -v SOAPy >/dev/null || pipx list --short 2>/dev/null | grep -qiE '^soapy ' || pipx list --short 2>/dev/null | grep -qiE '^soapy '; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/logangoins/SOAPy@8b13636f99a063135fd672d022e6322efcbafbf9
```

- Run 'SOAPy -h' to get started (needs a SOCKS5 proxy to the target's ADWS).

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall soapy
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall soapy && ./redforge install ad soapy`

### adwsdomaindump

Dumps Active Directory information via ADWS (SOAP) rather than LDAP, for a quieter, more evasion-friendly collection footprint.  
`adwsdomaindump` · category `ad`

**Is it installed?** — pipx app `adwsdomaindump` **or** command `adwsdomaindump` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^adwsdomaindump ' || command -v adwsdomaindump >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/mverschu/adwsdomaindump "$HOME/Desktop/Tools/adwsdomaindump"
git -C "$HOME/Desktop/Tools/adwsdomaindump" checkout cf64e95df3029659da786a809467f480b27efa6c        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/adwsdomaindump" && pipx install .
```

- Run 'adwsdomaindump -h' to get started.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/adwsdomaindump"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall adwsdomaindump && ./redforge install ad adwsdomaindump`

### Rubeus

Kerberos ticket abuse toolkit (ticket requests/renewal, kerberoasting, ASREPRoasting, ticket harvesting) — .NET, standard Impacket companion.  
`rubeus` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Rubeus/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Rubeus/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/GhostPack/Rubeus "$HOME/Desktop/Tools/Rubeus"
git -C "$HOME/Desktop/Tools/Rubeus" checkout 74215f68ea70bd6a66c008da91bf5fe21d20b154        # the commit RedForge pins (reviewed version)
```

- GhostPack ships source only (by design, to avoid stale AV signatures on prebuilt binaries).
- Build with Visual Studio or 'msbuild Rubeus.sln' on a Windows dev box, then transfer the compiled .exe.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Rubeus"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall rubeus && ./redforge install ad rubeus`

### smbmap

Enumerates SMB share access/permissions across hosts, and can read/write/exec over shares with creds.  
`smbmap` · category `ad`

**Is it installed?** — pipx app `smbmap` **or** command `smbmap` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^smbmap ' || command -v smbmap >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install smbmap
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall smbmap
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall smbmap && ./redforge install ad smbmap`

### TREVORspray

Modular password sprayer (O365/external) with SSH-proxy IP rotation and lockout/MFA awareness.  
`trevorspray` · category `ad`

**Is it installed?** — pipx app `trevorspray` **or** command `trevorspray` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^trevorspray ' || command -v trevorspray >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/blacklanternsecurity/trevorspray@33637c4b5e565c157fc0ea9321197159b5246494
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall trevorspray
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall trevorspray && ./redforge install ad trevorspray`

### pypykatz

Pure-Python Mimikatz — parses LSASS minidumps, SAM/SECURITY/SYSTEM hives, and DPAPI offline (no binary on target).  
`pypykatz` · category `ad`

**Is it installed?** — pipx app `pypykatz` **or** command `pypykatz` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^pypykatz ' || command -v pypykatz >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install pypykatz
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall pypykatz
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall pypykatz && ./redforge install ad pypykatz`

### lsassy

Remotely dumps and parses LSASS across many hosts (also a NetExec module) to harvest credentials at scale.  
`lsassy` · category `ad`

**Is it installed?** — pipx app `lsassy` **or** command `lsassy` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^lsassy ' || command -v lsassy >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install lsassy
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall lsassy
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall lsassy && ./redforge install ad lsassy`

### DonPAPI

Mass DPAPI secret harvesting across hosts (browser creds, saved RDP/WiFi, vaults) — needs local admin on targets.  
`donpapi` · category `ad`

**Is it installed?** — pipx app `donpapi` **or** command `donpapi` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^donpapi ' || command -v donpapi >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/login-securite/DonPAPI@4f01e2b893d3dfbc327b68797943cc2f00c5dd94
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall donpapi
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall donpapi && ./redforge install ad donpapi`

### HEKATOMB

Domain-wide DPAPI harvesting — pulls every machine/user DPAPI blob via the domain backup key and decrypts offline.  
`hekatomb` · category `ad`

**Is it installed?** — pipx app `hekatomb` **or** command `hekatomb` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^hekatomb ' || command -v hekatomb >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install hekatomb
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall hekatomb
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall hekatomb && ./redforge install ad hekatomb`

### pyldapsearch

Runs ad-hoc LDAP queries and logs them in a format BOFHound can convert to BloodHound JSON — the Linux companion to bofhound.  
`pyldapsearch` · category `ad`

**Is it installed?** — pipx app `pyldapsearch` **or** command `pyldapsearch` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^pyldapsearch ' || command -v pyldapsearch >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install pyldapsearch
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall pyldapsearch
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall pyldapsearch && ./redforge install ad pyldapsearch`

### PetitPotam

MS-EFSR authentication coercion (classic PetitPotam) — forces a DC/host to authenticate to you for relaying.  
`petitpotam` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/PetitPotam/.git` exists

```bash
test -e "$HOME/Desktop/Tools/PetitPotam/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/topotam/PetitPotam "$HOME/Desktop/Tools/PetitPotam"
git -C "$HOME/Desktop/Tools/PetitPotam" checkout c5d5221dc5e6aac3bc7de97a34fa8d89c2f1900b        # the commit RedForge pins (reviewed version)
```

- Needs Impacket. Run via: python3 "$HOME/Desktop/Tools/PetitPotam/PetitPotam.py" <ATTACKER_IP> <DC_IP>

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/PetitPotam"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall petitpotam && ./redforge install ad petitpotam`

### krbrelayx

Kerberos relay / unconstrained-delegation TGT capture, plus addspn.py / dnstool.py / printerbug.py / dementor.py helpers.  
`krbrelayx` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/krbrelayx/.git` exists

```bash
test -e "$HOME/Desktop/Tools/krbrelayx/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/dirkjanm/krbrelayx "$HOME/Desktop/Tools/krbrelayx"
git -C "$HOME/Desktop/Tools/krbrelayx" checkout dd2294331affb46e1dfb5bd761b59fcfec8d5714        # the commit RedForge pins (reviewed version)
```

- Needs Impacket. Scripts (krbrelayx.py, printerbug.py, dnstool.py, addspn.py) in "$HOME/Desktop/Tools/krbrelayx"

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/krbrelayx"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall krbrelayx && ./redforge install ad krbrelayx`

### PlumHound

Turns a live BloodHound/Neo4j graph into HTML/CSV reports via canned queries — needs BloodHound + Neo4j running first.  
`plumhound` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/PlumHound/.venv` exists

```bash
test -e "$HOME/Desktop/Tools/PlumHound/.venv" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/PlumHound/PlumHound "$HOME/Desktop/Tools/PlumHound"
git -C "$HOME/Desktop/Tools/PlumHound" checkout 2e4cd1deff6cefe111f94858c9fed3bb90e931fe        # the commit RedForge pins (reviewed version)
python3 -m venv "$HOME/Desktop/Tools/PlumHound/.venv"
"$HOME/Desktop/Tools/PlumHound/.venv/bin/pip" install -q -r "$HOME/Desktop/Tools/PlumHound/requirements.txt"
```

- Run via: "$HOME/Desktop/Tools/PlumHound/.venv/bin/python" "$HOME/Desktop/Tools/PlumHound/PlumHound.py" --easy -p <NEO4J_PASS>

**If it breaks**

- Rebuild its virtualenv:

  ```bash
  rm -rf "$HOME/Desktop/Tools/PlumHound/.venv"
  # then run the python3 -m venv and pip lines from the install block again
  ```
- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/PlumHound"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall plumhound && ./redforge install ad plumhound`

### PingCastle

AD security maturity/health audit with a scored HTML report (Windows, run against the domain).  
`pingcastle` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/PingCastle.zip` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/PingCastle.zip" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/PingCastle.zip" https://github.com/netwrix/pingcastle/releases/download/4.1.2.0/PingCastle_4.1.2.0.zip
echo "2bac3ef6fcb8f9eac2c578962b5b7be155c05c4a179e8cce49fd00d26b7e114c  $HOME/Desktop/Tools/windows-bins/PingCastle.zip" | sha256sum -c -
```

- Windows tool — unzip on a domain host and run: PingCastle.exe --healthcheck --server <DOMAIN>

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/PingCastle.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall pingcastle && ./redforge install ad pingcastle`

### SharpLDAPMonitor

Real-time monitoring of LDAP object/attribute changes in a domain (C#, plus Python/PowerShell versions in the repo).  
`sharpldapmonitor` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/LDAPmonitor/.git` exists

```bash
test -e "$HOME/Desktop/Tools/LDAPmonitor/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/p0dalirius/LDAPmonitor "$HOME/Desktop/Tools/LDAPmonitor"
git -C "$HOME/Desktop/Tools/LDAPmonitor" checkout 6f9dfcbaacd30d68d1f040c705c3b536722faa80        # the commit RedForge pins (reviewed version)
```

- Python version runs now (python3 "$HOME/Desktop/Tools/LDAPmonitor/Python/pyLDAPmonitor.py" ...); build the C# SharpLDAPMonitor for Windows.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/LDAPmonitor"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall sharpldapmonitor && ./redforge install ad sharpldapmonitor`

### SCCMHound

Collects SCCM/MCM data (local-admin and session info) into BloodHound — uses a SharpHoundCommon submodule, so clone --recursive.  
`sccmhound` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/sccmhound/.git` exists

```bash
test -e "$HOME/Desktop/Tools/sccmhound/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone --recursive https://github.com/CrowdStrike/sccmhound "$HOME/Desktop/Tools/sccmhound"
git -C "$HOME/Desktop/Tools/sccmhound" checkout 35709e57d2e2eda5f69ccc452c7cce9aa6a762e8        # the commit RedForge pins (reviewed version)
git -C "$HOME/Desktop/Tools/sccmhound" submodule update --init --recursive
```

- C# — build with 'dotnet build -c Release' and run against the SCCM server on Windows.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/sccmhound"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall sccmhound && ./redforge install ad sccmhound`

### Sift

Hunts secrets/sensitive data across filesystems, SMB, AD, and M365 (cross-platform Go CLI).  
`sift` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Sift/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Sift/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/Stratus-Security/Sift "$HOME/Desktop/Tools/Sift"
git -C "$HOME/Desktop/Tools/Sift" checkout defae31523ebfa2666f58f96a04dcb284e62b764        # the commit RedForge pins (reviewed version)
```

- Build with 'go build' in "$HOME/Desktop/Tools/Sift" (or grab a release binary); then: sift domain -u <USER> -p <PASS> -d <DOMAIN>

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Sift"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall sift && ./redforge install ad sift`

### Certify

GhostPack ADCS enumeration/abuse (find vulnerable templates, request/forge certs) — Windows (.NET).  
`certify` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Certify/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Certify/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/GhostPack/Certify "$HOME/Desktop/Tools/Certify"
git -C "$HOME/Desktop/Tools/Certify" checkout ce9a4d27d2f18d391c141ebdc8cb82fa5f6b88e3        # the commit RedForge pins (reviewed version)
```

- GhostPack ships source only — build in Visual Studio, then run on Windows: Certify.exe find /vulnerable

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Certify"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall certify && ./redforge install ad certify`

### Stifle

Writes explicit certificate mappings to altSecurityIdentities (ESC14 abuse) — Windows (.NET).  
`stifle` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Stifle/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Stifle/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/logangoins/Stifle "$HOME/Desktop/Tools/Stifle"
git -C "$HOME/Desktop/Tools/Stifle" checkout eeb42c5dedcada38694f6737f5415fbd8c91ef2f        # the commit RedForge pins (reviewed version)
```

- Source only — build with 'dotnet build -c Release', then run on Windows.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Stifle"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall stifle && ./redforge install ad stifle`

### Add-AltSecIDMapping.ps1

SpecterOps ESC14 toolkit — writes an explicit X509 cert mapping to a victim's altSecurityIdentities attribute.  
`add_altsecidmapping` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell/.git` exists

```bash
test -e "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
git clone https://github.com/JonasBK/Powershell "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell"
git -C "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell" checkout 026cd882a22080093c9012f4a2c22ee3b197db3b        # the commit RedForge pins (reviewed version)
```

- Add-/Get-/Remove-AltSecIDMapping.ps1 are in "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell" — transfer to the Windows host.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/windows-scripts/JonasBK-Powershell"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall add_altsecidmapping && ./redforge install ad add_altsecidmapping`

### Whisker

Windows-native Shadow Credentials (writes msDS-KeyCredentialLink) — the on-host counterpart to pywhisker.  
`whisker` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/Whisker/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Whisker/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/eladshamir/Whisker "$HOME/Desktop/Tools/Whisker"
git -C "$HOME/Desktop/Tools/Whisker" checkout 9a236c063e37f2d59c1637bdefcae6b4371bf466        # the commit RedForge pins (reviewed version)
```

- Source only — build in Visual Studio, then run on Windows: Whisker.exe add /target:<VICTIM>

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Whisker"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall whisker && ./redforge install ad whisker`

### SharpSCCM

SCCM/MECM recon and abuse (NAA/credential extraction, client-push coercion) — Windows (.NET).  
`sharpsccm` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/SharpSCCM/.git` exists

```bash
test -e "$HOME/Desktop/Tools/SharpSCCM/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/Mayyhem/SharpSCCM "$HOME/Desktop/Tools/SharpSCCM"
git -C "$HOME/Desktop/Tools/SharpSCCM" checkout d985c6931ee4901091ee98a7c1d80faf1b3d88a2        # the commit RedForge pins (reviewed version)
```

- Source only — build in Visual Studio, then run on Windows: SharpSCCM.exe local site-info

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/SharpSCCM"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall sharpsccm && ./redforge install ad sharpsccm`

### CMLoot

Mines SCCM distribution-point shares for files and credentials (Python port).  
`cmloot` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/cmloot/.git` exists

```bash
test -e "$HOME/Desktop/Tools/cmloot/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/shelltrail/cmloot "$HOME/Desktop/Tools/cmloot"
git -C "$HOME/Desktop/Tools/cmloot" checkout cfe1ae884e7ea224a44da8e9432fb8852e625e23        # the commit RedForge pins (reviewed version)
```

- Needs Impacket. Run via: python3 "$HOME/Desktop/Tools/cmloot/cmloot.py" '<DOMAIN>/<USER>:<PASS>'@<DP_HOST>

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/cmloot"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall cmloot && ./redforge install ad cmloot`

### DSInternals

Offline NTDS.dit parsing and AD credential/attribute analysis (PowerShell module, Windows).  
`dsinternals` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/DSInternals.zip` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/DSInternals.zip" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/DSInternals.zip" https://github.com/MichaelGrafnetter/DSInternals/releases/download/v7.2/DSInternals_v7.2.zip
echo "867d397c5bde61adad5d974c81c6ab54737b532d85cff31886becea8b05b3461  $HOME/Desktop/Tools/windows-bins/DSInternals.zip" | sha256sum -c -
```

- Windows PowerShell module — unzip on Windows and 'Import-Module', or just 'Install-Module DSInternals' there.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/DSInternals.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall dsinternals && ./redforge install ad dsinternals`

### ADCSTemplate

PowerShell module to export/create AD CS certificate templates — handy for standing up (or studying) vulnerable templates in a lab.  
`adcstemplate` · category `ad`

**Is it installed?** — `$HOME/Desktop/Tools/windows-scripts/ADCSTemplate/.git` exists

```bash
test -e "$HOME/Desktop/Tools/windows-scripts/ADCSTemplate/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
git clone https://github.com/GoateePFE/ADCSTemplate "$HOME/Desktop/Tools/windows-scripts/ADCSTemplate"
git -C "$HOME/Desktop/Tools/windows-scripts/ADCSTemplate" checkout fb4563a0646ed60368ba778f0060183c16164e27        # the commit RedForge pins (reviewed version)
```

- Windows PowerShell module — Import-Module the .psm1 on a CA/admin host (or 'Install-Module ADCSTemplate').

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/windows-scripts/ADCSTemplate"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall adcstemplate && ./redforge install ad adcstemplate`

## Privilege Escalation

### PEASS-ng (linPEAS/winPEAS)

The canonical automated priv-esc enumeration pair — linPEAS.sh runs as-is, winPEAS ships prebuilt .exe binaries in the same repo.  
`peass_ng` · category `privesc`

**Is it installed?** — `$HOME/Desktop/Tools/PEASS-ng/.git` exists

```bash
test -e "$HOME/Desktop/Tools/PEASS-ng/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/peass-ng/PEASS-ng.git "$HOME/Desktop/Tools/PEASS-ng"
git -C "$HOME/Desktop/Tools/PEASS-ng" checkout 8cae1aea553a4b60a34ffaeb1c5068b3037258c0        # the commit RedForge pins (reviewed version)
```

- linPEAS: "$HOME/Desktop/Tools/PEASS-ng/linPEAS/linpeas.sh" (run directly on a Linux target)
- winPEAS: prebuilt exes under "$HOME/Desktop/Tools/PEASS-ng/winPEAS/winPEASexe/binaries/"

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/PEASS-ng"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall peass_ng && ./redforge install privesc peass_ng`

### pspy

Root-less Linux process/cron monitoring — catches scheduled-task and cron-based privesc paths without needing privileges to view them.  
`pspy` · category `privesc`

**Is it installed?** — `$HOME/Desktop/Tools/pspy64` exists

```bash
test -e "$HOME/Desktop/Tools/pspy64" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
curl -fL -o "$HOME/Desktop/Tools/pspy64" https://github.com/DominicBreuker/pspy/releases/download/v1.2.1/pspy64
echo "c93f29a5cc1347bdb90e14a12424e6469c8cfea9a20b800bc249755f0043a3bb  $HOME/Desktop/Tools/pspy64" | sha256sum -c -
chmod +x "$HOME/Desktop/Tools/pspy64"
```

- Static binary, no deps — copy "$HOME/Desktop/Tools/pspy64" to a Linux target and run it directly.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/pspy64"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall pspy && ./redforge install privesc pspy`

### linux-exploit-suggester

Suggests known local-privesc kernel/CVE exploits based on the target's kernel version and installed packages.  
`linux_exploit_suggester` · category `privesc`

**Is it installed?** — `$HOME/Desktop/Tools/linux-exploit-suggester/.git` exists

```bash
test -e "$HOME/Desktop/Tools/linux-exploit-suggester/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/mzet-/linux-exploit-suggester.git "$HOME/Desktop/Tools/linux-exploit-suggester"
git -C "$HOME/Desktop/Tools/linux-exploit-suggester" checkout ac83741d8fd315ad5b3aae0cb3c32a715edee76a        # the commit RedForge pins (reviewed version)
chmod +x "$HOME/Desktop/Tools/linux-exploit-suggester/les.sh"
```

- Run directly on a Linux target: "$HOME/Desktop/Tools/linux-exploit-suggester/les.sh"

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/linux-exploit-suggester"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall linux_exploit_suggester && ./redforge install privesc linux_exploit_suggester`

### Seatbelt

.NET Windows situational-awareness/privesc-check tool (GhostPack) — patch level, AV, autologon creds, tokens, etc.  
`seatbelt` · category `privesc`

**Is it installed?** — `$HOME/Desktop/Tools/Seatbelt/.git` exists

```bash
test -e "$HOME/Desktop/Tools/Seatbelt/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/GhostPack/Seatbelt "$HOME/Desktop/Tools/Seatbelt"
git -C "$HOME/Desktop/Tools/Seatbelt" checkout 392171df84472591d4eae7ebd5b1cdc96ba91377        # the commit RedForge pins (reviewed version)
```

- GhostPack ships source only — build with Visual Studio or 'msbuild Seatbelt.sln' on Windows, then transfer the .exe.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/Seatbelt"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall seatbelt && ./redforge install privesc seatbelt`

### PrivescCheck

PowerShell equivalent of winPEAS/PowerUp — useful on hosts where dropping a .NET binary is too loud.  
`privesccheck` · category `privesc`

**Is it installed?** — `$HOME/Desktop/Tools/PrivescCheck/.git` exists

```bash
test -e "$HOME/Desktop/Tools/PrivescCheck/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/itm4n/PrivescCheck.git "$HOME/Desktop/Tools/PrivescCheck"
git -C "$HOME/Desktop/Tools/PrivescCheck" checkout a3a75f67a3b2e1a1f1c971dd6cd25104ca906d3f        # the commit RedForge pins (reviewed version)
```

- Windows tool — copy "$HOME/Desktop/Tools/PrivescCheck/PrivescCheck.ps1" to your target/relay Windows host.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/PrivescCheck"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall privesccheck && ./redforge install privesc privesccheck`

### Set-UserRights.ps1

PowerShell to enumerate/assign Windows user-rights assignments (e.g. grant SeBackup/SeImpersonate) for privesc.  
`set_userrights` · category `privesc`

**Is it installed?** — `$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL/.git` exists

```bash
test -e "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-scripts"
git clone https://github.com/blakedrumm/SCOM-Scripts-and-SQL "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL"
git -C "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL" checkout 0930946683889e9955b5dfaced0796cad8e6fa67        # the commit RedForge pins (reviewed version)
```

- Find Set-UserRights.ps1 under "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL" and transfer it to the Windows target.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/windows-scripts/SCOM-Scripts-and-SQL"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall set_userrights && ./redforge install privesc set_userrights`

## Command & Control / Shells

### Penelope

Modern netcat replacement / shell handler for RCE post-exploitation — auto-upgrades shells, logging, more.  
`penelope` · category `c2`

**Is it installed?** — pipx app `penelope-shell-handler` **or** command `penelope` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^penelope-shell-handler ' || command -v penelope >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install git+https://github.com/brightio/penelope@f72cd94c3793132c35cc2c87c28f0f6b8e4a6d79
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall penelope-shell-handler
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall penelope && ./redforge install c2 penelope`

### Sliver C2

Full-featured, open-source C2 framework (Cobalt Strike-style implants, cross-platform).  
`sliver` · category `c2`

**Is it installed?** — command `sliver-server` on your PATH

```bash
command -v sliver-server >/dev/null && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y sliver
sudo systemctl enable sliver
sudo apt install -y mingw-w64
```

**If it breaks**

- Reinstall the packages:

  ```bash
  sudo apt update && sudo apt install --reinstall -y sliver mingw-w64
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall sliver && ./redforge install c2 sliver`

### rlwrap

Readline wrapper — gives raw netcat shells command history and arrow-key line editing before you upgrade them.  
`rlwrap` · category `c2`

**Is it installed?** — apt package `rlwrap`

```bash
dpkg -s rlwrap >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y rlwrap
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y rlwrap
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall rlwrap && ./redforge install c2 rlwrap`

### PHP Reverse Shell

Single-file PHP reverse shell script for web app RCE / file upload exploitation.  
`php_reverse_shell` · category `c2`

**Is it installed?** — `$HOME/Desktop/Tools/shells/php_reverse_shell.php` exists

```bash
test -e "$HOME/Desktop/Tools/shells/php_reverse_shell.php" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/shells"
curl -fL -o "$HOME/Desktop/Tools/shells/php_reverse_shell.php" https://raw.githubusercontent.com/ivan-sincek/php-reverse-shell/9d9df91c1a82422079467454014ce58b6a274154/src/reverse/php_reverse_shell.php
echo "3d91abd9fcc9a2602231d0a554ddc1dcf0d8b8d63d4d2cb5fefd66d1fa340b11  $HOME/Desktop/Tools/shells/php_reverse_shell.php" | sha256sum -c -
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/shells/php_reverse_shell.php"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall php_reverse_shell && ./redforge install c2 php_reverse_shell`

### Chisel

Single-binary fast TCP/UDP tunneling over HTTP — pairs with Ligolo-ng for pivoting into hosts already reached via C2.  
`chisel` · category `c2`

**Is it installed?** — `$HOME/Desktop/Tools/chisel` exists

```bash
test -e "$HOME/Desktop/Tools/chisel" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
curl -fL -o "$HOME/Desktop/Tools/chisel.gz" https://github.com/jpillora/chisel/releases/download/v1.12.0/chisel_1.12.0_linux_amd64.gz
echo "f3f180f1d93aa72cce4e6386f98cc06569a0146fbd65eb4423cf83e6434bcfe6  $HOME/Desktop/Tools/chisel.gz" | sha256sum -c -
gunzip -f "$HOME/Desktop/Tools/chisel.gz"
chmod +x "$HOME/Desktop/Tools/chisel"
```

- Binary at "$HOME/Desktop/Tools/chisel" — symlink to /usr/local/bin if you want it on PATH.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/chisel.gz"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall chisel && ./redforge install c2 chisel`

### Donut

Converts PE/.NET assemblies into position-independent shellcode — used to build custom Sliver stagers/loaders.  
`donut` · category `c2`

**Is it installed?** — `$HOME/Desktop/Tools/donut/donut` exists

```bash
test -e "$HOME/Desktop/Tools/donut/donut" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/TheWover/donut.git "$HOME/Desktop/Tools/donut"
git -C "$HOME/Desktop/Tools/donut" checkout 47758d787209dd1744f58c140102ac91b649df16        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/donut" && make
```

- Binary at "$HOME/Desktop/Tools/donut/donut"

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/donut"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall donut && ./redforge install c2 donut`

### Evilginx

Reverse-proxy phishing framework for session/token capture (bypasses simple MFA) — often the initial-access step feeding a C2 op.  
`evilginx` · category `c2`

**Is it installed?** — `$HOME/Desktop/Tools/evilginx2/build/evilginx` exists

```bash
test -e "$HOME/Desktop/Tools/evilginx2/build/evilginx" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/kgretzky/evilginx2.git "$HOME/Desktop/Tools/evilginx2"
git -C "$HOME/Desktop/Tools/evilginx2" checkout 4c0988a1d9db4d172a185e979a38bfd0efdb5830        # the commit RedForge pins (reviewed version)
cd "$HOME/Desktop/Tools/evilginx2" && make
```

- Binary + phishlets/redirectors at "$HOME/Desktop/Tools/evilginx2/build" — run 'sudo ./evilginx' from that directory.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/evilginx2"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall evilginx && ./redforge install c2 evilginx`

### pypsrp

Python PowerShell Remoting Protocol client (WinRM over NTLM/Kerberos/CredSSP) — installed into its own venv since it is a library, not a CLI.  
`pypsrp` · category `c2`

**Is it installed?** — `$HOME/Desktop/Tools/pypsrp/.venv` exists

```bash
test -e "$HOME/Desktop/Tools/pypsrp/.venv" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/pypsrp"
python3 -m venv "$HOME/Desktop/Tools/pypsrp/.venv"
"$HOME/Desktop/Tools/pypsrp/.venv/bin/pip" install -q pypsrp
```

- Library venv at "$HOME/Desktop/Tools/pypsrp/.venv" — 'source' it, then 'import psrp' in your scripts.

**If it breaks**

- With RedForge: `./redforge uninstall pypsrp && ./redforge install c2 pypsrp`

### Hydra

THC-Hydra parallel network login brute-forcer (RDP/WinRM/SSH/HTTP and many more).  
`hydra` · category `c2`

**Is it installed?** — apt package `hydra` **or** command `hydra` on your PATH

```bash
{ dpkg -s hydra >/dev/null 2>&1 || command -v hydra >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y hydra
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y hydra
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall hydra && ./redforge install c2 hydra`

## Pivoting & Tunneling

### Ligolo-ng

Tunneling/pivoting tool using TUN interfaces — reach internal networks through a compromised host.  
`ligolo_ng` · category `pivot`

**Is it installed?** — `$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_${ARCH_DEB}.tar.gz` exists

```bash
test -e "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_${ARCH_DEB}.tar.gz" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/ligolo-ng"
curl -fL -o "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz" https://github.com/nicocha30/ligolo-ng/releases/download/v0.9.3/ligolo-ng_proxy_0.9.3_linux_amd64.tar.gz
echo "751ba2694dc001ad4c3ea5fba8445cb5c5cc54638f592cf7d073d6aefa8a2a9a  $HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz" | sha256sum -c -
curl -fL -o "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_agent_windows_amd64.zip" https://github.com/nicocha30/ligolo-ng/releases/download/v0.9.3/ligolo-ng_agent_0.9.3_windows_amd64.zip
echo "c90118d87cbd0ba30e02367b8f6e7433bdafd9313b13b1a5c932364b29fd238f  $HOME/Desktop/Tools/ligolo-ng/ligolo-ng_agent_windows_amd64.zip" | sha256sum -c -
```

- Extract the proxy tarball locally; drop the agent zip's .exe on the target.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz"
  # then the curl + sha256sum lines again
  ```
- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/ligolo-ng/ligolo-ng_agent_windows_amd64.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall ligolo_ng && ./redforge install pivot ligolo_ng`

### rdp2tcp

Tunnels TCP forwards over an existing RDP virtual channel — pivot through a host you can only reach via RDP.  
`rdp2tcp` · category `pivot`

**Is it installed?** — `$HOME/Desktop/Tools/rdp2tcp/.git` exists

```bash
test -e "$HOME/Desktop/Tools/rdp2tcp/.git" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
git clone https://github.com/V-E-O/rdp2tcp "$HOME/Desktop/Tools/rdp2tcp"
git -C "$HOME/Desktop/Tools/rdp2tcp" checkout 0a54991e669e8636b129a60e9ff5baa2fc91d1af        # the commit RedForge pins (reviewed version)
```

- Build the Linux client with 'make' in "$HOME/Desktop/Tools/rdp2tcp;" transfer rdp2tcp.exe to the Windows RDP session.

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/rdp2tcp"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs)
- With RedForge: `./redforge uninstall rdp2tcp && ./redforge install pivot rdp2tcp`

### Remmina

GTK remote-desktop client with saved profiles — RDP (via FreeRDP), VNC, SSH and SPICE.  
`remmina` · category `pivot`

**Is it installed?** — apt package `remmina` **or** command `remmina` on your PATH

```bash
{ dpkg -s remmina >/dev/null 2>&1 || command -v remmina >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y remmina remmina-plugin-rdp remmina-plugin-vnc remmina-plugin-secret
```

**If it breaks**

- Reinstall the packages:

  ```bash
  sudo apt update && sudo apt install --reinstall -y remmina remmina-plugin-rdp remmina-plugin-vnc remmina-plugin-secret
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall remmina && ./redforge install pivot remmina`

### xfreerdp3 (FreeRDP 3)

FreeRDP 3 command-line RDP client — scriptable, /pth pass-the-hash (Restricted Admin), drive redirection.  
`xfreerdp3` · category `pivot`

**Is it installed?** — apt package `freerdp3-x11` **or** command `xfreerdp3` on your PATH

```bash
{ dpkg -s freerdp3-x11 >/dev/null 2>&1 || command -v xfreerdp3 >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y freerdp3-x11
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y freerdp3-x11
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall xfreerdp3 && ./redforge install pivot xfreerdp3`

## Reconnaissance & Scanning

### Naabu

Fast Go-based port scanner from ProjectDiscovery — built for chaining into other recon tools.  
`naabu` · category `recon`

**Is it installed?** — command `naabu` on your PATH **or** `$HOME/go/bin/naabu` exists

```bash
{ command -v naabu >/dev/null || test -e "$HOME/go/bin/naabu"; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y libpcap-dev
go install -v github.com/projectdiscovery/naabu/v2/cmd/naabu@v2.8.0
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y libpcap-dev
  ```
- Rebuild it with the Go version it asks for:

  ```bash
  GOTOOLCHAIN=auto go install -v
  ```
- More: [apt packages](#apt-packages) · [go install (Go tools)](#go-install-go-tools)
- With RedForge: `./redforge uninstall naabu && ./redforge install recon naabu`

### masscan

Internet-scale async TCP port scanner — scans whole ranges in minutes (needs root/raw sockets; keep --rate sane on a client network).  
`masscan` · category `recon`

**Is it installed?** — apt package `masscan` **or** command `masscan` on your PATH

```bash
{ dpkg -s masscan >/dev/null 2>&1 || command -v masscan >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y masscan
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y masscan
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall masscan && ./redforge install recon masscan`

### Gobuster

Fast Go-based directory/DNS/vhost brute-forcer.  
`gobuster` · category `recon`

**Is it installed?** — apt package `gobuster`

```bash
dpkg -s gobuster >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y gobuster
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y gobuster
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall gobuster && ./redforge install recon gobuster`

### Dirsearch

Directory/file brute-forcer for web content discovery.  
`dirsearch` · category `recon`

**Is it installed?** — apt package `dirsearch`

```bash
dpkg -s dirsearch >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y dirsearch
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y dirsearch
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall dirsearch && ./redforge install recon dirsearch`

### SMB_Killer.py

Forces SMB signing-off targets to respond, useful for relay-attack setup validation.  
`smb_killer` · category `recon`

**Is it installed?** — `$HOME/Desktop/Tools/SMB_Killer.py` exists

```bash
test -e "$HOME/Desktop/Tools/SMB_Killer.py" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools"
curl -fL -o "$HOME/Desktop/Tools/SMB_Killer.py" https://raw.githubusercontent.com/overgrowncarrot1/SMB_Killer/65bd1640873f184f05df5276cb0d78f2fc4981fa/SMB_Killer.py
echo "cc2080c76d851b322508f22234e402bcd36b023f3d4870ee0b81c7cc5ae9771a  $HOME/Desktop/Tools/SMB_Killer.py" | sha256sum -c -
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/SMB_Killer.py"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall smb_killer && ./redforge install recon smb_killer`

### UDPz

Docker-based UDP service scanner/prober — installs a native-feeling 'udpz' wrapper command backed by a container.  
`udpz` · category `recon`

**Is it installed?** — `/usr/local/bin/udpz` exists

```bash
test -e "/usr/local/bin/udpz" && echo "installed" || echo "NOT installed"
```

**Install**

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

**If it breaks**

- Start over (fresh clone):

  ```bash
  rm -rf "$HOME/Desktop/Tools/udpz"
  # then run the whole install block again
  ```
- More: [git clones (and their virtualenvs)](#git-clones-and-their-virtualenvs) · [Docker / Podman stacks](#docker--podman-stacks)
- With RedForge: `./redforge uninstall udpz && ./redforge install recon udpz`

### RustScan

Ultra-fast Rust port scanner that pipes open ports straight into nmap for service/script scanning.  
`rustscan` · category `recon`

**Is it installed?** — command `rustscan` on your PATH

```bash
command -v rustscan >/dev/null && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/rustscan"
curl -fL -o "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip" https://github.com/bee-san/RustScan/releases/download/2.4.1/rustscan.deb.zip
echo "9606f9a4b2ed3b46e6f23d3f5e135e9920ab81ba30af576ac3b68fb6702eeb6a  $HOME/Desktop/Tools/rustscan/rustscan.deb.zip" | sha256sum -c -
unzip -oq "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip" -d "$HOME/Desktop/Tools/rustscan"
sudo dpkg -i "$HOME"/Desktop/Tools/rustscan/rustscan_*_amd64.deb
sudo apt-get -f install -y        # pulls in any missing dependencies
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/rustscan/rustscan.deb.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall rustscan && ./redforge install recon rustscan`

### Nessus Essentials

Tenable Nessus vulnerability scanner (web UI at https://localhost:8834) — best-effort install of the latest Debian amd64 build + nessusd service.  
`nessus` · category `recon`

**Is it installed?** — `/opt/nessus/sbin/nessusd` exists

```bash
test -e "/opt/nessus/sbin/nessusd" && echo "installed" || echo "NOT installed"
```

**Install**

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

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/nessus/nessus.deb"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall nessus && ./redforge install recon nessus`

## Web & File Transfer

### Updog

SimpleHTTPServer replacement with upload support, ad hoc SSL, and basic auth — quick file transfer during engagements.  
`updog` · category `web`

**Is it installed?** — pipx app `updog`

```bash
pipx list --short 2>/dev/null | grep -qiE '^updog ' && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install updog
```

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall updog
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall updog && ./redforge install web updog`

## Windows Post-Exploitation Binaries

### Mimikatz

Credential extraction tool for Windows (LSASS dumping, Kerberos ticket abuse, etc.).  
`mimikatz` · category `winpostex`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip" https://github.com/gentilkiwi/mimikatz/releases/download/2.2.0-20220919/mimikatz_trunk.zip
echo "7accd179e8a6b2fc907e7e8d087c52a7f48084852724b03d25bebcada1acbca5  $HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip" | sha256sum -c -
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/mimikatz_trunk.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall mimikatz && ./redforge install winpostex mimikatz`

### LaZagne

Retrieves passwords stored locally on a Windows host (browsers, WiFi, mail clients, etc.).  
`lazagne` · category `winpostex`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/LaZagne.exe` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/LaZagne.exe" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/LaZagne.exe" https://github.com/AlessandroZ/LaZagne/releases/download/v2.4.7/LaZagne.exe
echo "dc06d62ee95062e714f2566c95b8edaabfd387023b1bf98a09078b84007d5268  $HOME/Desktop/Tools/windows-bins/LaZagne.exe" | sha256sum -c -
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/LaZagne.exe"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall lazagne && ./redforge install winpostex lazagne`

### Sysinternals Suite

Microsoft's official Windows admin/troubleshooting toolset — useful for living-off-the-land style operations.  
`sysinternals` · category `winpostex`

**Is it installed?** — `$HOME/Desktop/Tools/windows-bins/SysinternalsSuite` exists

```bash
test -e "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/windows-bins"
curl -fL -o "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite.zip" https://download.sysinternals.com/files/SysinternalsSuite.zip
# (changes upstream constantly — no fixed checksum; HTTPS only)
unzip -q -o "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite.zip" -d "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite/"
```

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/windows-bins/SysinternalsSuite.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall sysinternals && ./redforge install winpostex sysinternals`

## Cloud (AWS)

### AWS CLI

Official AWS command-line tool — credentials/session setup that Pacu and most AWS attack tooling build on top of.  
`aws_cli` · category `cloud`

**Is it installed?** — command `aws` on your PATH

```bash
command -v aws >/dev/null && echo "installed" || echo "NOT installed"
```

**Install**

```bash
mkdir -p "$HOME/Desktop/Tools/aws-cli"
curl -fL -o "$HOME/Desktop/Tools/aws-cli/awscliv2.zip" https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
# (changes upstream constantly — no fixed checksum; HTTPS only)
unzip -q -o "$HOME/Desktop/Tools/aws-cli/awscliv2.zip" -d "$HOME/Desktop/Tools/aws-cli"
sudo "$HOME/Desktop/Tools/aws-cli/aws/install"
```

- Run 'aws configure' to set your access key/secret before using Pacu or any AWS tooling.

**If it breaks**

- Download it again:

  ```bash
  rm -f "$HOME/Desktop/Tools/aws-cli/awscliv2.zip"
  # then the curl + sha256sum lines again
  ```
- More: [downloads (curl + sha256sum)](#downloads-curl--sha256sum)
- With RedForge: `./redforge uninstall aws_cli && ./redforge install cloud aws_cli`

### Pacu

AWS exploitation framework (Rhino Security Labs) — enumeration, privesc, persistence, and exfil modules against an AWS account.  
`pacu` · category `cloud`

**Is it installed?** — pipx app `pacu` **or** command `pacu` on your PATH

```bash
{ pipx list --short 2>/dev/null | grep -qiE '^pacu ' || command -v pacu >/dev/null; } && echo "installed" || echo "NOT installed"
```

**Install**

```bash
pipx install pacu
```

- Requires the AWS CLI tool's credentials (or its own 'set_keys') — launch with: pacu

**If it breaks**

- Rebuild its pipx environment:

  ```bash
  pipx reinstall pacu
  ```
- More: [pipx (Python apps)](#pipx-python-apps)
- With RedForge: `./redforge uninstall pacu && ./redforge install cloud pacu`

## OPSEC

### proxychains-ng

Force any TCP client through a SOCKS/HTTP proxy chain — routes tools through your pivots/C2 egress.  
`proxychains_ng` · category `opsec`

**Is it installed?** — apt package `proxychains4`

```bash
dpkg -s proxychains4 >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y proxychains4
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y proxychains4
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall proxychains_ng && ./redforge install opsec proxychains_ng`

## System & Quality of Life

### Sublime Text

Text editor, useful for quick script edits/report writing outside a full IDE.  
`sublime_text` · category `system`

**Is it installed?** — apt package `sublime-text`

```bash
dpkg -s sublime-text >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo mkdir -p /etc/apt/keyrings
curl -fsSL -o /tmp/sublimehq-pub.gpg https://download.sublimetext.com/sublimehq-pub.gpg
gpg --show-keys /tmp/sublimehq-pub.gpg        # fingerprint must be 1EDDE2CDFC025D17F6DA9EC0ADAE6AD28A8F901A
sudo install -m 644 /tmp/sublimehq-pub.gpg /etc/apt/keyrings/sublimehq-pub.asc
printf 'Types: deb\nURIs: https://download.sublimetext.com/\nSuites: apt/stable/\nSigned-By: /etc/apt/keyrings/sublimehq-pub.asc\n' | sudo tee /etc/apt/sources.list.d/sublime-text.sources
sudo apt update
sudo apt install -y sublime-text
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y sublime-text
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall sublime_text && ./redforge install system sublime_text`

### Terminator

Multi-pane terminal emulator — split/tile many tool sessions side by side in one window.  
`terminator` · category `system`

**Is it installed?** — apt package `terminator`

```bash
dpkg -s terminator >/dev/null 2>&1 && echo "installed" || echo "NOT installed"
```

**Install**

```bash
sudo apt install -y terminator
```

**If it breaks**

- Reinstall the package:

  ```bash
  sudo apt update && sudo apt install --reinstall -y terminator
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall terminator && ./redforge install system terminator`

### System Update (reminder)

Not automated on purpose — prints the commands to run yourself: apt update/upgrade + updatedb.  
`system_update` · category `system`

**Is it installed?**

This is a one-off action, not an install — there's nothing to check afterwards.

**Install**

```bash
sudo apt update && sudo apt upgrade -y
sudo updatedb
```

**If it breaks**

- More: [apt packages](#apt-packages)
- With RedForge: run it again — `./redforge install system system_update`

## System Optimization (VM/Bare-Metal)

### VM Guest Tools

Installs the guest-additions package matching the detected hypervisor (VMware/VirtualBox/QEMU-KVM). No-op on bare metal.  
`vm_guest_tools` · category `optimize`

**Is it installed?**

```bash
case "$(systemd-detect-virt)" in
  vmware)          dpkg -s open-vm-tools-desktop >/dev/null 2>&1 ;;
  oracle)          dpkg -s virtualbox-guest-x11 >/dev/null 2>&1 ;;
  kvm|qemu)        dpkg -s spice-vdagent >/dev/null 2>&1 ;;
  *)               false ;;
esac && echo "installed" || echo "NOT installed (or bare metal — nothing to install)"
```

**Install**

```bash
# Pick the line for your hypervisor (check with: systemd-detect-virt)
sudo apt install -y open-vm-tools-desktop                        # VMware
sudo apt install -y virtualbox-guest-x11 virtualbox-guest-utils  # VirtualBox
sudo apt install -y spice-vdagent qemu-guest-agent               # QEMU/KVM
```

**If it breaks**

- Reinstall the packages:

  ```bash
  sudo apt update && sudo apt install --reinstall -y open-vm-tools-desktop virtualbox-guest-x11 virtualbox-guest-utils spice-vdagent qemu-guest-agent
  ```
- More: [apt packages](#apt-packages)
- With RedForge: `./redforge uninstall vm_guest_tools && ./redforge install optimize vm_guest_tools`

### Disable Power Management

Disables screen blanking/suspend/lock on GNOME or XFCE — keeps long-running engagement sessions from locking the screen.  
`disable_power_mgmt` · category `optimize`

**Is it installed?**

This is a one-off action, not an install — there's nothing to check afterwards.

**Install**

```bash
# See 01-new-vm-setup.md → step 7 (XFCE / MATE / GNOME commands).
```

**If it breaks**

- With RedForge: run it again — `./redforge install optimize disable_power_mgmt`

### Silence PC Speaker

Blacklists the pcspkr kernel module so terminal bells stop making noise.  
`silence_pcbeep` · category `optimize`

**Is it installed?** — `/etc/modprobe.d/nobeep.conf` exists

```bash
test -e "/etc/modprobe.d/nobeep.conf" && echo "installed" || echo "NOT installed"
```

**Install**

```bash
echo 'blacklist pcspkr' | sudo tee /etc/modprobe.d/nobeep.conf
```

**If it breaks**

- With RedForge: `./redforge uninstall silence_pcbeep && ./redforge install optimize silence_pcbeep`

