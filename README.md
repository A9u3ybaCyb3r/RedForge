# RedForge

*(formerly `pentestkit` — the script is now `./redforge`)*

Interactive, categorized red team workstation installer for Kali Linux and
Parrot Security. Wraps `apt`/`pipx`/`git clone` installs behind one
menu-driven or scriptable CLI, with an install-state check for every tool so
nothing gets reinstalled by accident, a `--dry-run` mode to preview every
command before it touches the system, and a modern [Rich](https://github.com/Textualize/rich)
terminal interface (animated banner, live progress bars, spinners, tables)
that falls back to plain text anywhere Rich or a terminal isn't available.

Beyond tool installs it can also run the first-run setup for a fresh VM (the
pimpmykali "N" flow, adapted so it works on both Kali and Parrot), set up
Docker or Podman, install two side-by-side Impacket versions, and replace the
default `kali`/`parrot` account with your own sudo user and hostname.

It is the single tool for the whole post-install workflow — it replaces the
separate `pimpmypentest` script, whose shell setup (`shell`), user/hostname
flow (`identity`) and system fixes (`fix`) now live here. Existing setups keep
working: old `pimpmypentest-…` blocks in `~/.zshrc` are migrated to the new
`redforge-…` markers automatically on the next `./redforge shell`, and a plan
left in `/etc/pimpmypentest.conf` is still picked up by `identity`.

A companion [`DOCUMENTATION.md`](./DOCUMENTATION.md) walks through the
script section by section (distro detection, the install-state system, the
four tool-install patterns, shell setup, dispatch, and — in the last section —
what v3 added) for anyone extending it.

## Requirements

- Kali Linux or Parrot Security (Debian-based — other Debian derivatives will
  work too, with a warning banner)
- bash, sudo
- Optional but recommended: `python3-rich` (`sudo apt install python3-rich`)
  for the modern interface — without it you get the plain-text UI. `redforge
  doctor` tells you whether it's installed
- `apt-get` reachable (the script never runs `apt update` itself — run
  `sudo apt update && sudo apt upgrade` yourself first)

## Usage

```
./redforge                          # interactive menu
./redforge doctor                   # check distro (Kali/Parrot), Docker/Podman, Impacket, key deps
./redforge version                  # print the version   (also -V / --version)
./redforge list                     # every tool + install status, by category
./redforge search <term>            # find a tool by name or description
./redforge install <category>       # install every tool in a category
./redforge install <cat> <tool>     # install one specific tool
./redforge install-all              # install everything, every category
./redforge impacket                 # show installed Impacket versions (stable + latest) and newest on PyPI
./redforge impacket repair          # reinstall the distro Impacket packages

./redforge newvm                    # first-run VM setup (pimpmykali "N" flow, Kali + Parrot)
./redforge fix-missing              # same fixes without the final prompts
./redforge maintenance [sub]        # update | upgrade | autoremove | fixbroken | all
./redforge vm-tools                 # hypervisor guest tools for the detected VM
./redforge mirror                   # fastest Kali mirror speedtest + sources rewrite (on confirm)
./redforge container [docker|podman|both]   # install a container engine + compose
./redforge identity [init|rename|cleanup|hostname [name]|status]   # new sudo user + hostname
./redforge fix <item>               # signkey | timezone | keyboard | upgrade | vm | brokenxfce | peas | vscode | grub
./redforge enable-root              # opt-in, gated root login (Kali)

./redforge shell                    # set up the Exegol-style zsh environment
./redforge shell restore            # roll ~/.zshrc back to a pre-change backup
```

**Options** (combine with any command):

| Flag | Effect |
|---|---|
| `--dry-run` | Print what would run without executing it |
| `--no-color` | No colors (also honours `NO_COLOR`; automatic when output is piped) |
| `--plain` | Skip the Rich interface and use simple text output |
| `--no-anim` | Disable animations |

`--dry-run` can appear before or after the command, e.g.
`./redforge --dry-run install-all`, to preview every command before it
touches the system.

**Interactive menu keys:** a number opens a category · `/name` searches for a
tool · `N` new VM setup · `M` maintenance · `F` fix missing · `G` guest tools ·
`=` mirror speedtest · `E` enable root · `C` Docker/Podman · `I` identity ·
`A` install everything · `S` shell · `R` restore zshrc · `D` doctor · `?` help ·
`Q` quit. The menu shows live install counts per category and a status badge
(with versions where relevant) next to every tool, so you always know what a
run will change before confirming. The tool scan runs once and is cached;
only the tool you just installed is re-checked.

### What `doctor` and the header check

- **Kali / Parrot:** detected from `/etc/os-release` (by `ID`, falling back to
  `ID_LIKE`/name), shown with its version. Any other distro gets a warning but
  the script still runs.
- **Containers:** Docker and Podman — installed? version? usable? A `docker`
  command that is really the `podman-docker` shim is reported as such rather
  than as a second engine. It also notes if RedForge itself is running inside
  a container.

### New VM setup (`newvm`, menu `N`)

Port of pimpmykali's `fix_all` that works on both distros. Kali-only steps
(archive signing key, `kali-undercover`, LightDM theme, SSH wide-compat,
spike pin) are skipped on Parrot with a note. It sets up apt sources, GRUB
`mitigations=off`, smb.conf, binfmt, rockyou, Go/pipx paths, power
management, nmap NSE fixes, a container engine, Chrome, Ghidra, VS Code,
gowitness/httprobe/assetfinder/waybackrust, a set of dev/everyday packages,
the pentest tools RedForge already has installers for (including both
Impacket builds), then hypervisor guest tools and cleanup. Python 2/pip2 is
intentionally skipped. Preview it first with `./redforge --dry-run newvm`.

### Bare metal (physical machines)

RedForge detects whether it runs in a VM or on real hardware (Kali and Parrot,
x86 and ARM). On bare metal, "New VM setup" becomes "New system setup" and the
guest-additions step is replaced by `./redforge hardware` (also `fix hardware`,
menu `G`): CPU microcode (Intel/AMD), firmware for the Wi-Fi/GPU actually
fitted, `smartmontools`, `fwupd`, `nvme-cli`, and *asked, default-no* extras:
NVIDIA/AMD/Intel OpenCL for hashcat, TLP on laptops, monitor-mode Wi-Fi
drivers, Timeshift snapshots. `doctor` shows model, chassis, CPU, GPU, UEFI and
Secure Boot (with a MOK warning for DKMS drivers).

Two VM-oriented tweaks are **not** applied silently on real hardware:
`mitigations=off` (grub) and disabling sleep/lid/screen lock now ask first and
default to no. Identity changes warn that there is no VM snapshot to roll back.
`REDFORGE_VIRT=none` forces bare-metal mode for testing.

### System fixes (`fix`, menu `M`)

Everything from the old pimpmykali/pimpmypentest tools menu that isn't a
catalogue tool: `fix signkey` (Kali archive key, verified by fingerprint),
`fix timezone`, `fix keyboard`, `fix upgrade` ("pimpmyupgrade": sources, kernel
headers for every installed kernel, `apt upgrade`, then guest additions),
`fix vm` (hypervisor guest additions: VirtualBox incl. the host-matched Guest
Additions ISO and the `vboxsf` group, VMware `open-vm-tools`, QEMU/KVM agents),
`fix brokenxfce`, `fix peas` (Lin/WinPEAS release binaries to `/opt/linpeas`
and `/opt/winpeas`), `fix vscode` and `fix grub`.

Deliberately not carried over: the old "Nuke Impacket" option, which
recursively deleted `impacket*` directories and installed Impacket 0.9.19 on
Python 2 — unavailable on current Kali/Parrot. Use the two side-by-side
Impacket builds instead, and `impacket repair` if the distro package breaks.

### Identity — new sudo user + hostname (`identity`, menu `I`)

Linux can't rename the account you're logged in as, so it runs in three
stages (the guided option picks the right one for whoever is logged in):

1. `identity init` — as the default `kali`/`parrot` user: set the hostname and
   create a temporary sudo admin.
2. `identity rename` — as the temp admin: rename `kali`/`parrot` to your
   username and move the home directory.
3. `identity cleanup` — as your new user: delete the temp admin, set your
   password, print a summary.

`identity hostname <name>` changes only the hostname. Snapshot the VM first.

### Impacket — two versions side by side

`impacket_stable` is the distro package (commands `impacket-*`, e.g.
`impacket-secretsdump`); `impacket` is the newest PyPI release in an
isolated pipx venv (commands `*.py`, e.g. `secretsdump.py`). The newest build
can break some third-party tools, which is why both are kept — and the
command names don't collide. `./redforge impacket` shows both versions.

## Categories & tools

171 tools across 15 categories. `./redforge list` is the live source of
truth, with install status and versions; `./redforge search <term>` finds a
tool by name or description.

| Category | Key | Tools |
|---|---|---|
| OSINT | `osint` | 17 |
| Web App Pentesting | `webapp` | 21 |
| Phishing | `phishing` | 1 |
| Active Directory Tools | `ad` | 75 |
| Privilege Escalation | `privesc` | 8 |
| Password Cracking | `cracking` | 2 |
| Command & Control / Shells | `c2` | 15 |
| Pivoting & Tunneling | `pivot` | 2 |
| Reconnaissance & Scanning | `recon` | 13 |
| Web & File Transfer | `web` | 1 |
| Windows Post-Exploitation Binaries | `winpostex` | 4 |
| Cloud (AWS) | `cloud` | 2 |
| OPSEC | `opsec` | 4 |
| System & Quality of Life | `system` | 3 |
| System Optimization (VM/Bare-Metal) | `optimize` | 3 |

Examples: `./redforge install ad impacket_stable`, `./redforge install recon nmap`.

## `shell` — the Exegol-style terminal setup

`./redforge shell` configures zsh with:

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
`# redforge-<name>-start` / `-end` marker comments. Re-running
`./redforge shell` always finds and replaces its own blocks cleanly instead
of appending duplicates, so it's safe to run repeatedly (e.g. after a script
update) — it will offer to refresh if it detects an existing setup.

Every run backs up `~/.zshrc` first, to `~/.zshrc.bak.<timestamp>`.
`./redforge shell restore` lists those backups (newest first) and restores
whichever one you pick — and snapshots the current file before doing so, so
a restore is never a one-way trip either.

### Known issue this script now works around: prompt gets silently overridden on Parrot

**Symptom:** after running `./redforge shell`, the managed prompt block is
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
`redforge shell` block appends a static `PROMPT='...'` assignment near the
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

No action needed beyond re-running `./redforge shell` on any machine where
the block was written before this fix — it will refresh the block in place.

## How installs are tracked

Every tool has a `TOOL_CHECK` spec (`apt:<pkg>`, `pipx:<pkg>`, `cmd:<bin>`,
`file:<path>`, or a custom `func:<name>` check for anything that can't be
expressed as one static condition — e.g. BloodHound, which can land via
more than one method). `./redforge list`, the interactive menu, and every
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
