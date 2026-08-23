# pentestkit

Interactive, categorized red team tool installer for Kali Linux and Parrot
Security. Wraps `apt`/`pipx`/`git clone` installs behind one menu-driven or
scriptable CLI, with an install-state check for every tool so nothing gets
reinstalled by accident, and a `--dry-run` mode to preview every command
before it touches the system.

Companion to `pimpmypentest` (hostname/user identity setup for a fresh VM) —
that stays a separate script since identity setup is a one-time flow.
`pentestkit shell` is a self-contained copy of pimpmypentest's shell setup,
so running it from either script is interchangeable.

A companion [`DOCUMENTATION.md`](./DOCUMENTATION.md) walks through the
entire script section by section (distro detection, the install-state
system, the four tool-install patterns, shell setup, dispatch) for anyone
extending it.

## Requirements

- Kali Linux or Parrot Security (Debian-based — other Debian derivatives will
  work too, with a warning banner)
- bash, sudo
- `apt-get` reachable (the script never runs `apt update` itself — run
  `sudo apt update && sudo apt upgrade` yourself first)

## Usage

```
./pentestkit                      # interactive menu
./pentestkit list                 # show every tool + install status, by category
./pentestkit install <category>   # install every tool in a category
./pentestkit install <cat> <tool> # install one specific tool
./pentestkit install-all          # install everything, every category
./pentestkit shell                # set up the Exegol-style zsh environment
./pentestkit shell restore        # roll ~/.zshrc back to a pre-change backup
./pentestkit --dry-run ...        # print what would run without executing it
```

`--dry-run` can be combined with any of the above (e.g.
`./pentestkit --dry-run install-all`) to preview every command before it
touches the system.

The interactive menu shows live install counts per category (`(14 tools, 6
installed)`) and a ✓/○ status badge next to every tool, so you always know
what a run will actually change before confirming.

## Categories & tools

87 tools across 14 categories. Run `./pentestkit list` for the live,
current tool list with install status — the table below is the full
category → tool map, but the script itself is the source of truth if it
ever drifts.

### OSINT (`osint`) — 14 tools
theHarvester, SpiderFoot, Amass, Sherlock, Maigret, GHunt, Recon-ng,
dnsrecon, Sublist3r, Metagoofil, ExifTool, Holehe, h8mail, Shodan CLI

### Web App Pentesting (`webapp`) — 14 tools
Burp Suite Community, ffuf, sqlmap, Nuclei, feroxbuster, WPScan, Nikto,
wfuzz, WhatWeb, testssl.sh, Commix, Arjun, jwt_tool, XSStrike

### Phishing (`phishing`) — 1 tool
GoPhish

### Active Directory Tools (`ad`) — 24 tools
Impacket, BloodHound (GUI/CE), BloodHound CLI, BloodHound.py (CE Ingestor),
BloodyAD, Certipy, ASRepCatcher, ldapdomaindump, NetExec, SCCMSecrets.py,
Pre2k, bofhound, PKINITtools, pywhisker, targetedKerberoast, Inveigh,
DomainPasswordSpray, ADScan Pro, Responder, Coercer, Kerbrute,
enum4linux-ng, SharpHound, Rubeus

### Privilege Escalation (`privesc`) — 5 tools
PEASS-ng (linPEAS/winPEAS), pspy, linux-exploit-suggester, Seatbelt,
PrivescCheck

### Command & Control / Shells (`c2`) — 8 tools
Penelope, Sliver C2, rlwrap, PHP Reverse Shell, Netcat64 (Windows), Chisel,
Donut, Evilginx

### Pivoting & Tunneling (`pivot`) — 1 tool
Ligolo-ng

### Reconnaissance & Scanning (`recon`) — 5 tools
Naabu, Gobuster, Dirsearch, SMB_Killer.py, UDPz

### Web & File Transfer (`web`) — 1 tool
Updog

### Windows Post-Exploitation Binaries (`winpostex`) — 4 tools
Mimikatz, LaZagne, JuicyPotatoNG, Sysinternals Suite

### Cloud (AWS) (`cloud`) — 2 tools
AWS CLI, Pacu

### OPSEC (`opsec`) — 3 tools
RedWarden, Mangle, proxychains-ng

### System & Quality of Life (`system`) — 2 tools
Sublime Text, System Update (reminder)

### System Optimization (VM/Bare-Metal) (`optimize`) — 3 tools
VM Guest Tools, Disable Power Management, Silence PC Speaker

Each tool is installed by whichever method fits it best — `apt`, `pipx`,
a `git clone` into `~/Desktop/Tools/<tool>`, or a direct downloaded-file
install — and each has its own already-installed check, so re-running
`install-all` only touches what's missing.

`vm_guest_tools` reports `(n/a — bare metal)` instead of an install status
when no hypervisor is detected, since there's nothing to check for on real
hardware. `system_update` and `disable_power_mgmt` are one-shot actions
rather than installs, so they show `(action)` instead of a ✓/○ badge.

## `shell` — the Exegol-style terminal setup

`./pentestkit shell` configures zsh with:

- **zsh-autosuggestions** — ghost-text suggests a full past command as you type
- **zsh-syntax-highlighting** — commands turn green/red as valid/invalid while you type
- **fzf** — Ctrl+R fuzzy history search, Ctrl+T fuzzy file search
- **Tuned history** — 50k entries, shared across terminals, deduped, saved immediately
- **An Exegol-inspired two-line prompt** with a live Python venv indicator:

  ```
  ┌──(you💀hostname)-[~/engagements/acme]
  └─$
  ```

Everything it writes into `~/.zshrc` is wrapped in matched
`# pimpmypentest-<name>-start` / `-end` marker comments. Re-running
`./pentestkit shell` always finds and replaces its own blocks cleanly instead
of appending duplicates, so it's safe to run repeatedly (e.g. after a script
update) — it will offer to refresh if it detects an existing setup.

Every run backs up `~/.zshrc` first, to `~/.zshrc.bak.<timestamp>`.
`./pentestkit shell restore` lists those backups (newest first) and restores
whichever one you pick — and snapshots the current file before doing so, so
a restore is never a one-way trip either.

### Known issue this script now works around: prompt gets silently overridden on Parrot

**Symptom:** after running `./pentestkit shell`, the managed prompt block is
present in `~/.zshrc` and sources without error, but a new terminal still
shows the plain default prompt (`user@host ~/path %`) instead of the
Exegol-style two-line prompt. This showed up on Parrot Security but not Kali.

**Root cause:** Parrot's default `~/.zshrc` (inherited from Debian's shell
skeleton) runs:

```zsh
autoload -Uz promptinit
promptinit
prompt adam1
```

`prompt adam1` doesn't just set the prompt once — zsh's prompt-theme system
registers a **`precmd` hook** (a function zsh re-runs immediately before
*every* prompt is drawn) that rebuilds `PROMPT` from scratch each time. The
`pentestkit shell` block appends a static `PROMPT='...'` assignment near the
bottom of the file; that line does execute, but the leftover adam1 hook then
fires right before the first prompt is drawn and overwrites it again. File
order doesn't matter once a hook is involved — the hook always wins because
it re-runs on every render, not just at shell startup. Kali's default
`~/.zshrc` never calls `prompt adam1` in the first place, so there's no hook
to conflict with there.

**Fix:** the `exegol-prompt` block now starts with:

```zsh
autoload -Uz promptinit && promptinit   # guarantee the `prompt` command exists
prompt off 2>/dev/null                  # unregister any active theme's precmd hook
```

`prompt off` is zsh's own built-in way to deactivate whichever theme is
currently active, cleanly removing its `precmd` hook before the custom
`PROMPT` is set. On a shell with no theme active (a bare Kali shell, for
example) it's a no-op, so this is safe on both distros.

No action needed beyond re-running `./pentestkit shell` on any machine where
the block was written before this fix — it will refresh the block in place.

## How installs are tracked

Every tool has a `TOOL_CHECK` spec (`apt:<pkg>`, `pipx:<pkg>`, `cmd:<bin>`,
`file:<path>`, or a custom `func:<name>` check for anything that can't be
expressed as one static condition — e.g. BloodHound, which can land via
more than one method). `./pentestkit list`, the interactive menu, and every
`install-*` command's pre-flight summary all read from the same checks, so
the "already installed" status you see before confirming an install is
exactly what decides whether that tool's installer actually runs.

## Notes

- Distro detection (`kali` vs `parrot` vs other) is cosmetic/display-only — it
  drives the banner and warning text, not which commands run. Both distros
  are Debian-based, so the same `apt` package names and commands apply to
  both; where a package genuinely doesn't exist on one distro's repos, the
  affected tool's own `install_<tool>` function handles it individually.
- `~/Desktop/Tools/` is where anything transferable lands (git clones,
  downloaded binaries, Windows payload scripts), organized into per-tool
  subfolders, for easy drag-and-drop off the VM.
- The script never runs destructive operations without an explicit
  confirmation prompt (category/tool installs before `install-all`, changing
  the default shell, overwriting legacy `.zshrc` blocks, etc.).
