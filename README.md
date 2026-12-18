# RedForge

*(formerly `pentestkit` — the script is now `./redforge`)*

Interactive, categorized red team workstation installer for Kali Linux and
Parrot Security. Wraps `apt`/`pipx`/`git clone` installs behind one
menu-driven or scriptable CLI, with an install-state check for every tool so
nothing gets reinstalled by accident, a `--dry-run` mode to preview every
command before it touches the system. It is a single pure-bash file —
nothing extra to install to run it (the Python tools it installs bring their
own python3, which Kali and Parrot ship by default).

Beyond tool installs it can also run the first-run setup for a fresh VM or
physical machine (works on both Kali and Parrot), set up
Docker or Podman, install two side-by-side Impacket versions, and replace the
default `kali`/`parrot` account with your own sudo user and hostname.

It is the single tool for the whole post-install workflow: tool installs, first-run
setup (`newvm`), the Exegol-style shell setup (`shell`), user/hostname flow
(`identity`) and system fixes (`fix`).

A companion [`DOCUMENTATION.md`](./DOCUMENTATION.md) walks through the
script section by section (distro detection, the install-state system, the
four tool-install patterns, shell setup, dispatch, and — in the last section —
what v3 added) for anyone extending it.

## Requirements

- Kali Linux or Parrot Security (Debian-based — other Debian derivatives will
  work too, with a warning banner)
- bash and sudo (run it as your normal user; if started with `sudo` it re-launches as
  the invoking user so files land in your home)
- `curl`, `git`, `gpg` and `sha256sum` (all present on Kali and Parrot; `fix-missing`
  installs any that are not) — downloads are checksum-verified, see
  [Pinned & verified downloads](#pinned--verified-downloads)
- x86_64 is the primary target; arm64 is supported for tools that publish arm64
  builds (see [Bare metal](#bare-metal-physical-machines))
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
./redforge uninstall <tool>         # remove a tool (asks first; --yes skips, --dry-run previews)
./redforge impacket                 # show installed Impacket versions (stable + latest) and newest on PyPI
./redforge impacket repair          # reinstall the distro Impacket packages

./redforge newvm                    # first-run VM setup (first-run setup, Kali + Parrot)
./redforge fix-missing              # same fixes without the final prompts
./redforge my-toolset                # install your personal toolset (also offered inside newvm)
./redforge my-toolset list           # show your toolset's tools + install status, without installing
./redforge my-toolset edit           # pick your toolset with arrow keys + space (saved to ~/.config/redforge/toolset.conf)
./redforge my-toolset add|remove <tool>   # same without the picker (works in scripts)
./redforge my-toolset extras         # install your toolset FIRST, then pick extra tools for this engagement
./redforge my-toolset reset          # back to the built-in default list
./redforge outdated [--all] [target…] # which installed tools are behind apt / PyPI / git pins / Go (read-only)
./redforge update [target…]          # update what `outdated` finds (shows the plan first; --yes skips the prompt)
./redforge state [list|sync|path]    # the install state file behind `outdated`
./redforge --plain                   # numbered menus instead of arrow-key menus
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
| `--yes`, `-y`, `--auto` | No questions — take the default answer. `newvm --yes` runs fully unattended: it installs your personal toolset and never enables root login |
| `--no-color` | No colors (also honours `NO_COLOR`; automatic when output is piped) |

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

The full fix-all bundle, working on both distros. Kali-only steps (archive signing
key, `kali-undercover`, LightDM theme, the SSH wide-compat config, the spike pin) are
skipped on Parrot with a note. In order, it: fixes apt sources (Kali, with a backup),
updates apt, then applies the system fixes (hushlogin, `xhost` for root, GRUB
`mitigations=off`, smb.conf SMBv1, `binfmt_misc`, nmap NSE scripts), installs
dev and everyday packages, rockyou and Go/pipx paths, silences the PC speaker,
sets up a container engine, Chrome, Ghidra, VS Code and
gowitness/httprobe/assetfinder/waybackrust, installs the tools in `NEWVM_TOOLS`
(including both Impacket builds, NetExec, Remmina, xfreerdp3, masscan and Naabu),
then **your personal toolset** (below), then hypervisor guest tools — or, on
bare metal, the hardware setup. Python 2/pip2 is intentionally skipped.

Before it starts it asks `Proceed?` and shows what will change; `--yes` skips the
questions and takes each default. On **bare metal** the risky changes (GRUB
`mitigations=off`, sleep/lock settings, SMBv1, legacy SSH algorithms,
`/etc/fstab`, the NVIDIA driver) default to *no* — see [Bare metal](#bare-metal-physical-machines).
Downloads are checksum-verified ([Pinned & verified downloads](#pinned--verified-downloads)),
and the run ends with a summary and a log in `~/redforge-logs/`. Preview everything first
with `./redforge --dry-run newvm`.

#### Personal toolset

After the base `newvm` bundle, RedForge asks (default yes, skippable with
`n`) whether to also install your personal toolset: the baseline kit you want
on every machine. It ships with a built-in default (`DEFAULT_MY_TOOLSET` in the
script); your own list lives in `~/.config/redforge/toolset.conf` (one tool
key per line) and overrides it, so changing your kit never means editing the
script. It goes through the normal `install_tool`/`TOOL_CHECK` machinery, so
already-installed entries are skipped.

- **Change it:** *My toolset* → *Modify my toolset* (arrows + space to tick any
  tool in the catalog, enter to save), or `./redforge my-toolset add|remove <tool>`.
  `my-toolset reset` goes back to the default.
- **Per-engagement extras:** *My toolset* → *Engagement install* (or
  `./redforge my-toolset extras`) installs your main toolset first, then shows
  a checklist of everything else that isn't installed yet. Ticked extras are
  installed for this engagement only, unless you answer *yes* to adding them to
  your saved toolset.

In non-interactive runs (`--dry-run`, piped output, cron) the toolset installs
without asking.

#### Arrow-key menus

On a real terminal the menu is arrow-driven: **↑/↓** move, **Enter** opens,
**Space** ticks tools in a list, **a** ticks all missing / **n** clears, **u**
uninstalls the highlighted tool, **/** searches, **Esc** goes back (and quits on
the main screen).
Menu items are chosen with the arrows and Enter only — there are no letter
shortcuts. Without a TTY (pipes, cron, CI) or with `--plain` / `NO_TUI=1` you get
the original numbered menus, which do use letters.

#### Keeping tools current (`outdated`, state file)

RedForge records what it installs in `~/.config/redforge/installed.tsv`
(`key`, install method, version/commit, date, and whether it was
*installed* by RedForge or *adopted* because it was already there). The first
`outdated`/`state` run adopts everything already installed.

`./redforge outdated` then compares each tracked tool against its source:
**apt** (candidate vs installed, as of your last `apt update`), **pipx**
(latest on PyPI, or the pinned commit for git installs), **git clones** and
**go** installs (the commit/version in `redforge.pins`, or upstream with
`--latest`). Binaries, single scripts and containers are shown as *not
version-tracked*. It is read-only; add `--all` to list current tools too, or a
category/tool name to check just that.

**Updating:** `./redforge update [category|tool …]` shows the plan, asks, then updates
each tool the way it was installed — one `apt-get install --only-upgrade` for all
apt tools (after an `apt update`, skip with `--no-refresh`), `pipx upgrade` for
PyPI tools, a reinstall at the pinned commit for pipx git installs, a
fetch + checkout of the pinned commit for git clones (clones with local changes
are left alone; a `.venv` gets its requirements refreshed), and `go install` at
the pinned version. Each tool is re-checked afterwards and the state file
refreshed. Updates follow `redforge.pins` — run `./redforge pins update` to move
the pins first, or add `--latest` to ignore them. Without a terminal, `update`
only applies changes when you pass `--yes`. In the menu, *Update outdated
tools* lists what's outdated with everything ticked so you can untick what to skip.

### Bare metal (physical machines)

RedForge detects whether it runs in a VM or on real hardware (Kali and Parrot).
**x86_64 is the primary target; arm64 is supported for the tools that publish arm64 builds.**
On bare metal, "New VM setup" becomes "New system setup" and the
guest-additions step is replaced by `./redforge hardware` (also `fix hardware`,
menu `G`): CPU microcode (Intel/AMD), firmware for the Wi-Fi/GPU actually
fitted, `smartmontools`, `fwupd`, `nvme-cli`, and *asked, default-no* extras:
NVIDIA (driver + OpenCL ICD)/AMD/Intel OpenCL for hashcat (packages a distro doesn't carry are skipped), TLP on laptops, monitor-mode Wi-Fi
drivers, Timeshift snapshots. `doctor` shows model, chassis, CPU, GPU, UEFI and
Secure Boot (with a MOK warning for DKMS drivers).

**Nothing that weakens or reconfigures the machine runs silently on real hardware.** On bare metal
these ask first and default to *no* (and `--yes` keeps the *no*): `mitigations=off` (grub),
disabling sleep/lid/screen lock, SMBv1 client support (`smb.conf`), the legacy-SSH-algorithms
client config, and the optional NVIDIA driver / TLP / Wi-Fi-injection drivers. `/etc/fstab` is never
edited on bare metal (and `binfmt_misc` is left alone when systemd already mounted it). Files that
are edited get a one-time `*.redforge.bak` copy next to them. To opt in deliberately use
`./redforge fix grub|smb|ssh` — running the fix yourself counts as consent. Identity changes warn
that there is no VM snapshot to roll back; `newvm` prints what it will and won't touch, and
`./redforge hardware` offers Timeshift.

**CPU architecture.** Prebuilt binaries are picked per architecture (`doctor` shows it). On
**arm64**, bloodhound-cli, RustHound-CE, Chisel, Ligolo-ng and the AWS CLI use their arm64 builds
(each pinned and checksum-verified); GoPhish, Nessus and RustScan's upstream `.deb` have no ARM
build and are skipped with a hint (RustScan installs from apt when the distro carries it).
`REDFORGE_ARCH=arm64` forces the arm64 selection logic for testing on an x86 box.
`REDFORGE_VIRT=none` forces bare-metal mode for testing.

**NVIDIA GPUs.** The optional NVIDIA step installs `nvidia-driver`, `nvidia-opencl-icd` and
`nvidia-smi` (enough for hashcat; Kali's repo has no CUDA toolkit package). It is the riskiest step on real
hardware: the driver is built against the running kernel and replaces the GL stack, and with Secure Boot on
the module must be signed (MOK enrollment). Parrot is not documented as Secure-Boot-signed, and its repo
pins an older driver, so forum reports of black screens/login loops after installing it are common —
take a snapshot first, know how to reach a TTY (Ctrl+Alt+F3), and answer *no* unless you need GPU cracking.

### System fixes (`fix`, menu `M`)

Everything from the system-fixes menu that isn't a
catalogue tool: `fix signkey` (Kali archive key, verified by fingerprint),
`fix timezone`, `fix keyboard`, `fix upgrade` (sources, kernel
headers for every installed kernel, `apt upgrade`, then guest additions),
`fix vm` (hypervisor guest additions: VirtualBox incl. the host-matched Guest
Additions ISO and the `vboxsf` group, VMware `open-vm-tools`, QEMU/KVM agents),
`fix brokenxfce`, `fix peas` (Lin/WinPEAS release binaries to `/opt/linpeas`
and `/opt/winpeas`), `fix vscode`, `fix grub`, `fix smb` (allow SMBv1 in the smbclient config for legacy lab
targets) and `fix ssh` (the Kali legacy-SSH-algorithms client config). On bare metal `grub`, `smb`
and `ssh` are opt-in: running the fix yourself is the consent.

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

122 tools across 14 categories. `./redforge list` is the live source of
truth, with install status and versions; `./redforge search <term>` finds a
tool by name or description. Tools that Kali and Parrot already ship by
default (Nmap, Metasploit, Burp, Hashcat, John, Nikto, …) are not in the
catalog unless `newvm` installs them; stale or niche tools were pruned.

| Category | Key | Tools |
|---|---|---|
| OSINT | `osint` | 13 |
| Web App Pentesting | `webapp` | 14 |
| Phishing | `phishing` | 1 |
| Active Directory Tools | `ad` | 73 |
| Privilege Escalation | `privesc` | 8 |
| Command & Control / Shells | `c2` | 11 |
| Pivoting & Tunneling | `pivot` | 4 |
| Reconnaissance & Scanning | `recon` | 8 |
| Web & File Transfer | `web` | 1 |
| Windows Post-Exploitation Binaries | `winpostex` | 3 |
| Cloud (AWS) | `cloud` | 2 |
| OPSEC | `opsec` | 1 |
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

## Unattended runs, logs and sudo

- **Unattended:** `./redforge newvm --yes` (alias `--auto`) asks nothing. It
  needs passwordless sudo or an already-cached sudo password, and it never
  enables root login (that always needs you present). Prompts elsewhere take
  their default answer, so optional extras that default to "no" are skipped.
- **Non-interactive apt:** every `sudo apt-get`/`apt`/`dpkg` call runs with
  `DEBIAN_FRONTEND=noninteractive`, keeps your existing config files, and
  waits up to 5 minutes for the dpkg lock — a fresh VM often has
  `unattended-upgrades` or PackageKit running at first boot.
- **Run log:** the first real step creates `~/redforge-logs/redforge-<time>.log`
  with every step's result and captured output plus all info/warning lines.
  The path is printed when the run ends.
- **End-of-run report:** `newvm`, `fix-missing` and `my-toolset` finish with a
  summary (installed / skipped / failed), a list of any failed steps, and the
  log path. They exit non-zero if anything failed. Re-running is safe: finished
  items are skipped, so it only retries what failed.
- **`sudo ./redforge`:** if started with sudo, it re-launches itself as the
  invoking user so tools, `~/Desktop/Tools` and shell config land in your home,
  not `/root`. Running as a real root login, or `identity`, is unchanged.

## Pinned & verified downloads

Fragile downloads — GitHub release binaries, raw scripts, `git clone`s, `pipx git+` installs, `go install`s and apt signing keys — are pinned in **`redforge.pins`** (plain data next to the script, never executed; override with `REDFORGE_PINS`). Every pinned file is fetched from an immutable URL (release tag or commit) and its **sha256 must match**, otherwise nothing is installed and the run exits non-zero. Git repos are checked out at the pinned commit, Go packages are installed at the pinned version (Go also verifies module hashes against sum.golang.org), and apt keys must match a pinned fingerprint.

| Command / flag | What it does |
|---|---|
| `./redforge pins list` | Show every pin |
| `./redforge pins check` | Verify every pin still resolves (URLs alive, commits/versions exist, key fingerprints unchanged) |
| `./redforge pins update [--missing] [filter]` | Re-resolve pins to what upstream serves **now** — review the diff before trusting it (a `.bak` is kept) |
| `--latest` | Ignore pins for this run; downloads are checked against GitHub's own release digest when it publishes one |
| `--strict` | Refuse any download that has no pin/checksum to check it against |
| `--allow-unverified` | Allow running an unpinned vendor install script (it is never piped to a shell — you see its sha256 and approve it first) |

Honest limits: hashes are **trust-on-first-use** as of the day they were pinned (GitHub-recorded digests were used where the release had them, e.g. PEASS-ng; older releases were hashed on download). A pin proves "same bytes as when pinned", not "safe". Items that change constantly on purpose (Sysinternals, AWS CLI, Chrome, Kali keyring) are listed as `rolling`. Anything installed without a pin is listed at the end of the run and in the log. Sliver now installs from apt when available instead of `curl | sudo bash`.

## Tests & CI

Everything runs through one entry point, locally or in CI — no root and no network needed for the default run, and nothing on the host is changed (every test uses a throw-away `HOME`, and anything that could install runs with `--dry-run`):

```bash
ci/run-tests.sh            # static + cli + ui  (about 2-3 minutes)
ci/run-tests.sh static     # bash -n, ShellCheck (zero warnings), pins-lint, catalog consistency
ci/run-tests.sh cli        # every command in --dry-run, every category, state file, my-toolset, error handling
ci/run-tests.sh ui         # the arrow-key menus, driven through a real pseudo-terminal
RF_TEST_NETWORK=1 ci/run-tests.sh network   # real git/pipx/(Go) updates in a temp HOME, pins check + pins-verify
```

| Group | What it proves |
|---|---|
| **static** | Syntax, ShellCheck at warning level is clean, `redforge.pins` is well-formed, and the catalog is consistent (`ci/catalog_check.py`: every tool has a description, check and installer, lives in exactly one category, and is referenced correctly by the newvm/toolset bundles and the docs). The catalog check is itself tested against a deliberately broken copy. |
| **cli** | `version`/`help`/`doctor`/`list`/`search`, typo suggestions, bad input rejected, a dry-run of `newvm`, `my-toolset`, `install-all` and every category with no runtime errors and no install target touched, the saved toolset (`add`/`remove`/`reset`), the state file format, and `update`/`outdated` argument handling. |
| **ui** | Menus render, arrows move/wrap/jump, the old letter shortcuts do nothing, Enter/Esc navigate and remember position, ticking tools works, the terminal is restored on Esc and Ctrl-C, a 16-row terminal scrolls, and piped input falls back to the numbered menu. |
| **network** | An old git clone, pipx package and Go build are each reported outdated and then brought to the pinned/latest version; a non-terminal `update` without `--yes` refuses and changes nothing; clones with local changes are left alone; plus `pins check` and `ci/pins-verify.sh`. |

`.github/workflows/ci.yml` runs **static** and then **cli + ui** inside `kalilinux/kali-rolling` (and `parrotsec/core`, currently non-blocking) on every push and pull request. The **network** group runs weekly and on demand, because upstream links and files rot while nobody pushes — a red weekly run usually means an upstream moved, not that your commit broke something; review it, then `./redforge pins update <filter>`.

`ci/pins-lint.sh` is offline and also fails when the script downloads something with no pin, or reintroduces a bare `wget`, `git clone`, `go install …@latest` or `curl | bash`.

## Uninstalling

`./redforge uninstall <tool>` (or `U` in the menu, or `u<number>` inside a category) reverses an install using
the tool's own install check, shows what it will remove, and asks first:

- **apt** packages are removed (never purged). A simulation runs first; if it
  would also remove unrelated packages or a `kali-*`/`parrot-*` metapackage,
  that step is skipped.
- **pipx** apps are uninstalled.
- **git clones / downloaded binaries** are deleted only inside `~/Desktop/Tools`,
  `~/.local`, `~/go/bin`, `~/.cargo/bin` or `/usr/local/bin`; symlinks that
  pointed into a removed folder are cleaned up too.
- Anything else (e.g. VM guest tools) is reported, not touched.
