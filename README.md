# RedForge

Interactive, categorized red team workstation installer for Kali Linux and
Parrot Security. Wraps `apt`/`pipx`/`git clone` installs behind one
menu-driven or scriptable CLI, with an install-state check for every tool so
nothing gets reinstalled by accident, a `--dry-run` mode to preview every
command before it touches the system. It is a single pure-bash file —
nothing extra to install to run it (the Python tools it installs bring their
own python3, which Kali and Parrot ship by default).

**Prefer to do it by hand?** [docs/manual/](docs/manual/README.md) has every step the script
automates as plain commands: [New VM setup](docs/manual/installation/01-new-vm-setup.md),
[dev toolchains](docs/manual/installation/02-dev-toolchains.md),
[every tool](docs/manual/installation/03-tools-by-category.md),
a [tool reference](docs/manual/tools/tool-reference.md) (install check, install commands and fixes
for each tool),
[terminal background](docs/manual/terminal/terminal-background.md),
[corrupt zsh history](docs/manual/terminal/zsh-corrupt-history.md),
[wallpaper + login background](docs/manual/wallpaper/wallpaper-and-login-background.md) and
[username + hostname](docs/manual/identity/username-and-hostname.md).

Beyond tool installs it can also run the first-run setup for a fresh VM or
physical machine (works on both Kali and Parrot), upgrade Kali/Parrot safely
(`upgrade` — shows removals, kernel and Python changes before anything runs),
set up the dev toolchains offensive work needs (pipx, Go, Rust with a Windows
target, Nim with Windows-API and Linux packages), set up
Docker or Podman, install two side-by-side Impacket versions, and replace the
default `kali`/`parrot` account with your own sudo user and hostname.

It is the single tool for the whole post-install workflow: tool installs, first-run
setup (`newvm`), the zsh setup with selectable prompt styles and themes (`shell`), user/hostname flow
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
./redforge upgrade [--check]         # upgrade Kali/Parrot: preflight → plan → ask → full-upgrade → cleanup → reboot check
./redforge toolchain [status]        # pipx, Go, Rust, Nim: versions, health, shell PATH
./redforge toolchain all             # set up all four (Rust + Windows target, Nim + both package sets)
./redforge toolchain pipx [setup|upgrade|repair|install <app>]
./redforge toolchain rust [setup|windows|update|verify]
./redforge toolchain nim  [setup|windows|linux|add <pkg>|update|verify]
./redforge toolchain shell           # one managed PATH block in ~/.zshrc and ~/.bashrc
./redforge --plain                   # numbered menus instead of arrow-key menus
./redforge maintenance [sub]        # update | upgrade | autoremove | fixbroken | all
./redforge vm-tools                 # hypervisor guest tools for the detected VM
./redforge mirror                   # fastest Kali mirror speedtest + sources rewrite (on confirm)
./redforge container [docker|podman|both]   # install a container engine + compose
./redforge identity [init|rename|cleanup|username|hostname [name]|status]   # new sudo user + hostname
./redforge fix <item>               # signkey | timezone | keyboard | upgrade | headers | vm | brokenxfce | peas | vscode | grub
./redforge enable-root              # opt-in, gated root login (Kali)

./redforge shell                    # zsh setup: pick a prompt style + colors with a live preview
./redforge shell styles             # see every prompt style and theme rendered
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

The menu is grouped the way you work: **Setup** (new VM, your toolset) ·
**Tools by category** (live installed/total counts) · **Keep current** (upgrade
Kali/Parrot, check and update outdated tools) · **Dev toolchains** (pipx · Go ·
Rust · Nim) · **System & more** (maintenance, shell, doctor, uninstall, help).
Every tool row has a status badge, so you see what a run will change before you
confirm. The tool scan runs once and is cached; only the tool you just installed
is re-checked.

#### Arrow-key menus

On a real terminal the menu is arrow-driven: **↑/↓** move, **Enter** opens,
**Space** ticks tools in a list, **a** ticks all missing / **n** clears, **u**
uninstalls the highlighted tool, **/** searches, **Esc** goes back (and quits on
the main screen).
Menu items are chosen with the arrows and Enter only — there are no letter
shortcuts. Without a TTY (pipes, cron, CI) or with `--plain` / `NO_TUI=1` you get
the numbered menus, which do use letters: a number opens a category, `/name`
searches, `N` new VM, `T` toolset, `O`/`P` outdated/update tools, `K` upgrade
Kali/Parrot, `V` preview the upgrade, `L` toolchain status, `M` maintenance, `Q` quit.

Output uses one symbol per meaning everywhere: `✔` done, `▲` warning, `✖` error,
`○` already installed / skipped, `›` a step, `━━` a new stage. Long steps show a
spinner with the elapsed time and the newest line the command printed (apt's
*Unpacking …*, git, pipx), so a slow step never looks frozen; a failed step shows
its last 40 lines of output (the full output is in the run log).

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

#### Upgrading Kali / Parrot (`upgrade`)

Both are rolling Debian derivatives that are meant to be upgraded with
`full-upgrade` (plain `upgrade` holds back anything needing a new dependency or a
removal). `./redforge upgrade` does it in stages and shows you the plan first:

1. **Preflight** — free disk space, the repo entry (`kali-rolling`, or Parrot's
   repo), held packages, and an interrupted dpkg run (finished first with
   `dpkg --configure -a`).
2. **Refresh** — `apt-get update`. On Kali a missing/expired archive key is
   re-installed (fingerprint-checked) and the update retried.
3. **Plan** — from a simulated `full-upgrade`: how many upgrades and new
   packages, **every package that would be removed** (listed in red), the
   download size, a new kernel, and a Python minor-version change.
4. **Ask** — `y` to go ahead; if anything gets removed you must type `yes`.
   Without a terminal it refuses unless you pass `--yes`.
5. **Apply** — `full-upgrade` (your changed config files are kept), `autoremove
   --purge`, `autoclean`, and `linux-headers` for the newest kernel so DKMS
   modules (guest additions, Wi-Fi, NVIDIA) rebuild.
6. **After** — if Python moved to a new version, pipx apps whose virtualenv broke
   are reinstalled; then it tells you whether a reboot is needed (and for which
   packages) and how many old kernels are left.

`./redforge upgrade --check` stops after the plan and changes nothing.
`--no-refresh` skips `apt-get update`. If an upgrade stops part-way, run
`./redforge maintenance fixbroken` and then `upgrade` again — it continues where
it stopped.

#### Dev toolchains (`toolchain`)

`./redforge toolchain` shows versions and health; each one is set up per user,
from pinned downloads, and **test-built** after install, so "installed" means "it
compiles":

| Toolchain | What you get | Where |
|---|---|---|
| **pipx** | pipx + argcomplete from apt, `~/.local/bin` on PATH, `pipx <Tab>` completion in zsh and bash. `upgrade` = `pipx upgrade-all`; `repair` finds apps whose virtualenv points at a Python that no longer exists (what happens after Kali/Parrot move to a new Python) and reinstalls just those; `install <app>` takes a PyPI name or `git+https://…` | `~/.local/share/pipx` |
| **Go** | `golang-go` from apt; the real `go install` directory (`$GOBIN`, else `$(go env GOPATH)/bin`) on PATH | as Go reports it |
| **Rust** | rustup + stable from the sha256-pinned `rustup-init` (apt's `rustc` is left alone; rustup's comes first in new shells). `windows` adds `x86_64-pc-windows-gnu` and `mingw-w64` and test-builds a Windows `.exe` | `~/.cargo`, `~/.rustup` |
| **Nim** | The pinned upstream Nim build (same version on Kali and Parrot), nimble, gcc and `mingw-w64` for `nim c -d:mingw`. Then two package sets — **Windows:** `winim` (Win32/COM/CLR API), `ptr_math`, `nimcrypto`, `zippy`, `puppy`; **Linux:** `cligen`, `jsony`, `regex`, `nimcrypto`, `zippy`, `puppy`. `add <pkg>` installs any other nimble package. A test build compiles a Linux binary and a winim Windows `.exe` | `~/.local/share/nim`, `~/.nimble` |

Override the package sets with `REDFORGE_NIM_WINDOWS` / `REDFORGE_NIM_LINUX`
(space-separated names). In the menu, *Packages for Windows…* / *for Linux…* open
a checklist with every missing package ticked.

**Shell PATH.** Everything above goes on PATH through one managed block in
`~/.zshrc` and `~/.bashrc`, between `# >>> redforge paths >>>` and
`# <<< redforge paths <<<`. Re-running rewrites only that block, nothing else in
the file is touched, and the file is backed up first (`~/.zshrc.bak.<time>` —
`./redforge shell restore` can roll it back). New VM setup writes it too.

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
catalogue tool: `fix history` (repairs `zsh: corrupt history file`: backup, remove
the NUL bytes, check that zsh loads everything; `--check` only looks, `--reset`
starts empty; `doctor` spots the problem too), `fix signkey` (Kali archive key, verified by fingerprint),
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

### Identity — new sudo user + hostname (`identity`)

In the menu: **SETUP → Identity — your username + hostname** (the right
column shows where you are: `default user`, `stage 2 of 3`, `stage 3 of 3` or
`✓ <you>`). The screen shows your user, hostname and the next step, with a
guided entry, **Change hostname only**, and the three stages.

Linux can't rename the account you're logged in as, so it runs in three
stages (the guided option picks the right one for whoever is logged in):

1. `identity init` — as the default `kali`/`parrot` user: set the hostname and
   create a temporary sudo admin.
2. `identity rename` — as the temp admin: rename `kali`/`parrot` to your
   username and move the home directory.
3. `identity cleanup` — as your new user: delete the temp admin, set your
   password, print a summary.

Because it's a **rename** (`usermod -l`, `usermod -m -d`, `groupmod -n`) and
not a new account, you keep the same UID and GID, every group (`sudo`,
`wireshark`, `docker`…), every file, your login shell, and your `~/.zshrc` —
so run `./redforge shell` first and your new user already has the prompt you
picked. Before renaming it warns about auto-login settings and sudoers rules
that still name the old user.

**Change username** (`identity username`) is the same three stages without
the hostname question: the hostname stays as it is.

**Leftover `/home/kali` paths.** The rename moves the home folder, but some
settings spell out the old path and keep pointing at a folder that no longer
exists — QTerminal's bookmarks file ("Cannot write bookmarks to
/home/kali/…"), `PATH` lines in `~/.zshrc` / `~/.zprofile`, pipx launchers,
links. Stage 3 lists them, backs them up
(`~/.config/redforge/old-home-paths-<date>.tar.gz`) and rewrites them to your
new home. Already renamed (by hand or with an older version)? Run it on its
own — the old name is detected:

```bash
./redforge identity fix-paths          # or: identity fix-paths <old-user>
```

It looks only at your settings (dotfiles in `~`, `~/.config`, `~/.local`,
`~/.ssh`) — never `~/Desktop`, documents, shell history or backups. QTerminal
rewrites its file when it closes, so that one is fixed right after you close
the last QTerminal window; XFCE settings go through `xfconf-query`.

`identity hostname <name>` changes only the hostname. Snapshot the VM first.

### Terminal background (`terminal`)

Kali's QTerminal uses the **Kali-Dark** scheme: a grey-blue background that
is slightly see-through (95% opacity + 5% terminal transparency), so the
wallpaper shows behind the text. Menu **SYSTEM & MORE → Terminal
background** replaces it:

| Choice | Background |
|---|---|
| Match my shell theme | a solid dark tint of your prompt theme (`RedForge-<Theme>`, e.g. near-black red for `blood`, navy for `blue-team`, the official Dracula / Tokyo Night colors) |
| Pure black | `RedForge-Black` |
| Any theme's tint | pick another theme's background without changing your prompt |
| Kali default | puts back what you had before (Kali-Dark, 5%) |

Then choose how see-through: **Solid** (0%), **Slightly** (10%), **See-through**
(20%) or **Very** (35%).

```bash
./redforge terminal                        # your shell theme's tint, solid
./redforge terminal black --transparency 10
./redforge terminal blood -t 20            # any theme: kali-red matrix red-team blue-team …
./redforge terminal kali                   # back to Kali's see-through default
```

- Once you use a RedForge background, picking another theme in **Shell**
  switches the terminal to that theme's tint automatically (same
  transparency). `matrix` still switches to pure black on its own.
- The schemes are installed next to QTerminal's own
  (`/usr/share/qtermwidget6/color-schemes/`, needs sudo); `qterminal.ini`
  is backed up before every change.
- QTerminal saves its settings when it closes, so if it's open (it usually
  is — you're running the script in it), the change is queued and written
  the moment you close the last QTerminal window. To see it right away:
  right-click → **Preferences → Appearance → Color scheme**.
- Other terminals: set the colors in their own preferences.

### Wallpaper + login background (`wallpaper`)

Menu: **SYSTEM & MORE → Wallpaper + login background**. Pick an image that
ships with RedForge (`assets/wallpapers/`, currently
`Sith-Darkside-Hacker.png`) or type the path of your own, then choose where
it goes:

| Choice | Changes |
|---|---|
| Desktop wallpaper + login screen | both, with the same image |
| Desktop wallpaper only | the desktop; the login screen stays as it is |
| Login + lock screen only | the screen behind the login and lock prompt (on Kali the lock screen is the same LightDM screen); the desktop stays as it is |

**Restore the originals…** offers the same three choices.

```bash
./redforge wallpaper                          # the shipped image, desktop + login
./redforge wallpaper ~/Pictures/other.jpg     # any .png/.jpg/.webp/.svg
./redforge wallpaper --desktop-only           # only the desktop wallpaper
./redforge wallpaper --login-only             # only the login + lock screen
./redforge wallpaper restore                  # put both originals back
./redforge wallpaper restore --login-only     # or just one (--desktop-only)
```

- The image is copied to `/usr/share/backgrounds/redforge/` (the login
  screen runs as the `lightdm` user and can't read your home).
- Desktop: XFCE (Kali) via `xfconf-query`, every monitor/workspace, zoomed
  to fill; MATE (Parrot) and GNOME via `gsettings`; KDE via
  `plasma-apply-wallpaperimage`. Run it from your desktop session.
- Login: LightDM GTK greeter (`/etc/lightdm/lightdm-gtk-greeter.conf`) or
  Slick greeter — `background = <image>` and the per-user background turned
  off, other settings untouched, original saved as `<file>.redforge.bak`.
  GDM isn't changed (its background is part of the GNOME Shell theme).
- `restore` puts the greeter backup and your previous wallpaper back — or
  only one of them with `--desktop-only` / `--login-only`.
- **New VM setup** asks once, up front, whether to set the shipped wallpaper
  (`[Y/n]`); it's applied at the end. Answer no and everything else still
  runs; if the step fails, the setup still finishes. Unattended runs
  (`--yes`, no terminal) skip it.
- **Your own image** is a standalone option only (not in New VM setup):
  menu **Use another image…** asks for the full path where it's stored
  (Tab completes, quotes from a paste are fine, folders and missing files are
  refused), or pass it on the command line: `./redforge wallpaper <path>`.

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

Examples: `./redforge install gobuster`, `./redforge install certipy rustscan`,
`./redforge install ad` (the whole category). Names work the way you'd type them: the
name in the menu, the package name (`certipy-ad`), any upper/lower case.

## Add your own tools (`add-tool`)

Menu **My custom tools → Add a tool…**, or `./redforge add-tool`: type the
name and the command you'd use to install it, pick a category, done.

```
? Name: Nikto
? Install command: sudo apt install -y nikto
? Next command (Enter = done):
  … pick the category with the arrows, add a description if you like …
? Save it? This command runs as shown, with your rights. [Y/n]:
```

From then on it behaves like a built-in tool: it shows in its category
(marked `[custom]`) with its installed state, and works with `install`,
`install-all`, `search`, `my-toolset` (so New VM setup too), `outdated`,
`update` and `uninstall`. If RedForge already has the tool, it says so and
adds nothing.

Without questions (`--cmd` can be repeated for several steps):

```bash
./redforge add-tool --name "Nikto" --cmd "sudo apt install -y nikto" --category webapp --yes
./redforge add-tool --name "My Tool" --cmd "curl -fsSL https://example.com/install.sh | bash" \
                    --check mytool --category recon --install
./redforge custom                    # list; also: custom edit <tool> · custom remove <tool> · custom path
```

**How it knows a tool is installed.** Worked out from the command — `apt
install X` → the package, `pipx install X` → the app, `go install …/X` and
`cargo install X` → the command, `git clone …` → the folder. For anything
else it asks which command or file the tool adds (`--check`).

**Good to know**

- Commands run in `~/Desktop/Tools`, without a chance to ask questions. `apt
  install x` is saved as `sudo apt install -y x` for that reason.
- Built-in tools use pinned versions and checksums. **Yours run exactly what
  you typed**, so only add commands from sources you trust. `--strict`
  refuses custom commands other than plain apt installs.
- `update` handles apt, pipx, git and Go installs; `uninstall` also deletes
  single files and folders it can trace. Anything else is up to you.
- They're stored in `~/.config/redforge/custom-tools.conf`, never in the
  script, so updating RedForge keeps them. **On a new VM, copy that file to
  the same place**, or use `export` / `import`. You can edit it by
  hand; a broken entry is reported and skipped.

## Working in the RedForge shell

- **When did I run that?** The prompt line is stamped with the time you
  pressed Enter (every style except Starship, whose clock is the time the
  prompt appeared), so scrollback and `script` logs match the
  client's logs. Commands of 2 seconds or more also show how long they took,
  on the next prompt.
- **One target everywhere.** `settarget 10.10.10.5` sets `$TARGET` in all your
  open terminals, from their next command on. `settarget` alone shows it,
  `settarget --here <ip>` changes one terminal only, `unsettarget` clears it.
  It's forgotten when you log out or reboot, so an old target can't slip into
  a new job.
- **More room on the screen** (extra `compact`, zsh). When you press Enter the
  prompt above your command shrinks to the time and `❯`. Only the prompt you're
  typing at is drawn in full. If the previous command failed or was slow, that
  stays under its output (as long as your prompt shows those parts):

  ```
  17:40:02 ❯ nmap -sV 10.10.10.5
  …output…
  ✘ 1 took 42s
  17:41:10 ❯ settarget 10.10.10.6
  ```

  The folder isn't kept on the short line; `engage transcript` has it for every
  command.
- **Know when the VPN drops.** If the prompt shows your VPN IP, the address
  turns into a red `✘ vpn down` when the VPN goes away, in every terminal and
  in the tmux bar, until it's back. Disconnected on purpose? `vpnok` clears it.
  - The prompt is checked when it's drawn, so you see the warning at your next
    prompt. The tmux bar checks every 5 seconds, also while a scan runs.
  - It notices that the VPN's network interface or address is gone. A tunnel
    that is still there but no longer passes traffic looks fine to it.
  - With two VPNs up you're only warned when both are gone.
- **Matching colors** (extra `toolcolors`). Folders, links, programs and
  archives in `ls` and `eza`, the Tab menu, fzf's Ctrl+R window and bat's
  highlighting use your theme and change with it. Private keys, `.kdbx`,
  `.ccache`, `.kirbi`, `.ovpn` and similar files are bold and underlined. It
  replaces your own `LS_COLORS`; fzf options you set yourself stay.
- **Root looks like root.** Say yes to the question after `shell` (or use
  `--root`) and `sudo -s` gets your style with a red user and frame. It follows
  later style changes; `--no-root` stops that.
- **The same look elsewhere.** The last screen of `shell` (or
  `--also bash,tmux,pwsh`) brings your style and theme to:
  - **Bash:** same prompt, durations, helpers and target. The Enter time sits
    at the right edge of the line. Grey suggestions and colored typing stay
    zsh-only.
  - **tmux:** a themed status bar with your VPN IP, target and clock. Your key
    bindings aren't touched, and running sessions change right away.
  - **PowerShell:** same prompt, Enter time, helpers and target, with your
    theme's colors as you type. In commands use `$TARGET` or `$env:TARGET`.

  They follow later style changes. `--also none` turns them off. eza works in
  zsh and Bash; atuin in zsh only.
- **One client at a time** (extra `engage`). `engage acme` creates
  `~/engagements/acme`, goes there, and sets `$ENGAGEMENT`, `$ENGDIR`,
  `$TARGET` and `$DOMAIN` in every open terminal, including PowerShell. The HUD
  prompt and the tmux bar show the client.
  - `engage acme --target 10.10.10.5 --domain corp.local` sets both at once.
    `settarget` and `engage --domain <domain>` change them later, and they're
    saved with the client.
  - `engage beta` switches. The old client's target is cleared, never carried
    over. `engage off` leaves. After a reboot nothing is active until you say so.
  - `engage log on` records this client's terminals: every command and
    everything shown on screen, in `logs/`. It's off until you turn it on, and
    `engage log off` stops it. `engage transcript` turns the recordings into one
    text file with time, folder, command, output and exit code.
  - **Recordings contain the passwords and hashes your tools print.** Only you
    can read the files, but they aren't encrypted. Check a transcript before you
    share it.
  - A recorded terminal runs a new shell inside the old one, so variables you
    set there are gone after `engage log off`. PowerShell is recorded when you
    open it from a recorded zsh or Bash.
- **Passwords stay out of your history** (extra `safehist`). Commands with
  something like `-p 'Winter2024!'`, `-H <hash>`, `user:pass@host` or `TOKEN=…`
  aren't written to the history file. In zsh and PowerShell the Up key still
  brings them back until you close the terminal; Bash drops them when the
  command finishes. It works by pattern, so it can miss an unusual command, and
  it doesn't clean what's already in your history or change what atuin stores.
- **Taking it out.** `shell remove` deletes only RedForge's blocks, for root,
  Bash, tmux and PowerShell too. `shell restore` brings back a whole older `~/.zshrc`. RedForge keeps
  your original and the 5 newest backups.

## Finish, move and update

**A download failed, or you pressed Ctrl-C halfway?** RedForge remembers what
was left. `./redforge retry-failed` (or **Finish interrupted installs** in the
menu, shown when there is something to finish) installs just that.
`retry-failed list` shows it, `retry-failed clear` forgets it.

**New machine?** Take your setup along in one file:

```bash
./redforge export                      # → ~/redforge-export-<date>.tar.gz
./redforge import redforge-export-<date>.tar.gz             # on the new machine
./redforge import redforge-export-<date>.tar.gz --install   # also set up the shell and install the tools
```

It holds your custom tools, toolset, shell settings and the list of installed
tools. Import shows every custom command and asks first. Only import files you
trust, and keep the file private if your commands contain tokens.

**Update RedForge itself** with `./redforge self-update` (`--check` only
looks). A git clone is fast-forwarded, never over your own edits; a downloaded
copy is replaced after a check, with a backup in `~/.config/redforge/`. The
new version comes from this repository's main branch over HTTPS.

## `shell` — prompt styles, color themes and extras

`./redforge shell` always sets up zsh with **zsh-autosuggestions** (ghost-text
from your history), **zsh-syntax-highlighting**, **fzf** (Ctrl+R history,
Ctrl+T files) and **tuned history** (50k entries, shared, deduped). Then it
opens a five-step arrow-key picker. Every screen shows a **live preview**
rendered by zsh itself, so what you see is exactly what your terminal will
draw — once for a normal prompt, once with a venv active, the last command
failed, a VPN up and a target set:

1. **Prompt style**

   | Style | Looks like |
   |---|---|
   | `classic` (default) | `┌──(you💀host)-[~/path]` / `└─$` — venv shown in the frame |
   | `exegol` | `[Dec 18, 2026 - 21:05:12 (EST)] host ~/path $` — timestamp on every prompt |
   | `hud` | `┌─[21:05:12]─[vpn 10.10.14.7]─[target 10.129.2.5]─[.venv]` / `└─(you💀host)─[~/path]─[✘ 1]─$` |
   | `minimal` | `~/path ❯` … `✘ 1 host 21:05` on the right |
   | `powerline` | solid segments `user💀host  path  venv  ✘ 1` in the theme's colors (arrows need a Powerline font — Fira Code and Hack have them; otherwise RedForge installs `fonts-powerline`) |
   | `report` | `[21:05:12] target 10.129.2.5 $` — for screenshots: no username, hostname, folder or skull, and a neutral window title |
   | `starship` | [Starship](https://starship.rs) from apt: in any RedForge theme (generated config: user💀host, path, git, venv, duration, status, time) or one of Starship's own presets (tokyo-night, gruvbox-rainbow, pastel-powerline, catppuccin-powerline, bracketed-segments, plain-text-symbols, no-nerd-font) |

2. **Color theme** — high-contrast palettes for a dark terminal:

   | Theme | Colors |
   |---|---|
   | `kali-red` (default) | red frame, green user and host — the current Kali look |
   | `matrix` | green on black: dim frame, bright user, pale path, yellow venv, white typed commands; switches QTerminal to pure black (`RedForge-Matrix`) — see [Terminal background](#terminal-background-terminal) for every theme |
   | `red-team` | bright red frame, white user and path, red host |
   | `blue-team` | electric blue frame, white user, cyan host |
   | `purple-team` | red user, blue host, violet frame |
   | `cyberpunk` | neon magenta, cyan and yellow |
   | `blood` | crimson frame, white user, orange accents |
   | `ghost` | white and grey; red only for errors |
   | `dracula`, `tokyo-night` | the popular editor palettes |

   With Starship this screen lists the RedForge themes first, then Starship's
   own presets.

   **Your own colors.** The last entry, *Make your own colors…*, starts from the
   theme you're using. ←→ changes the highlighted color while the preview
   follows; Enter shows all colors, or lets you type a number (0-255) or a web
   color like `#ff8800`, which becomes the nearest of the terminal's 256 colors.
   It's saved as the theme `custom`, stays there when you switch to another
   theme, and is part of `export`. Commands you type never turn red, even if you
   pick red: red always means a typo.

   **Typing colors (Kali's style).** Each theme also sets
   zsh-syntax-highlighting and the autosuggestion "shadow", following Kali's
   own pattern: a known command and its flags in one color, paths that exist
   in **bold**, quoted text yellow, `|` `&&` `;` `>` in a second color, and
   `sudo`/`nice`-style precommands underlined. `kali-red`, `red-team` and
   `blood` use Kali's exact colors (green commands, yellow strings, blue
   separators); the other themes use their own palette (matrix bright green,
   blue-team cyan, dracula green, …). An unknown command turns **red** — red
   is used only for errors, and a test enforces that no theme colors
   commands, flags or separators red. The suggestion from your history
   appears dimmed after the cursor (→ or End accepts it). Flags are colored
   by shape (`-x`, `--xyz`), not checked against the tool. The previews show
   a typed command in these colors.
3. **What the prompt shows** (checkboxes, with the preview changing as you tick):
   client, target, VPN IP, git branch, Python venv, duration, exit code and the
   time you pressed Enter. Every style starts with its own defaults; any style
   can show any part, so Powerline can have your target and VPN IP too.
   - The client needs the `engage` extra; the target needs nothing else.
   - The git branch is read from the `.git` folder without running git, so a
     repository you don't trust can't use its config to run something.
   - Starship's own presets decide for themselves, so this screen is skipped
     for them.
4. **Extras** (checkboxes):
   - **helpers** (on by default) — `myip`, `tunip`, `settarget`/`unsettarget`
     (`$TARGET` in every open terminal, shown by the HUD prompt), `serve [port]` (web server here),
     `listen [port]` (rlwrap + nc listener)
   - **zoxide** — `z eng` jumps to folders you use often
   - **eza + bat** — `ls`/`ll`/`la`/`lt` with colors, git status and tree view; `bat` for reading files
   - **atuin** — Ctrl+R over a local SQLite history with time, folder and exit
     code of every command (sync stays off unless you register)
   - **engage** — `engage acme` sets folder, target and domain for a client in
     every terminal, and can record them
   - **compact** — old prompts shrink to one short line (zsh). See below
   - **toolcolors** — `ls`, `eza`, the Tab menu, fzf and bat in your theme's colors
   - **safehist** — commands with passwords, hashes or tokens aren't saved to history

   Highlight *Compact history* or *Matching colors* to see an example of it in
   the preview, in your theme.

   If your distro's repos don't have zoxide, eza or atuin (Kali has currently
   dropped atuin), RedForge says so and skips that extra.

Then a summary with the preview, one confirmation, and it's applied. Esc on any
screen goes back one step.

```bash
./redforge shell                       # the picker
./redforge shell styles                # every style and theme, rendered, nothing changed
                                       # (menu: SYSTEM & MORE → Preview all styles and themes)
./redforge shell --style hud --theme tokyo-night --extras helpers,zoxide
./redforge shell --show client,target,vpn,git,venv,took,exit,clock   # what the prompt shows (or none, default)
./redforge shell --colors frame=33,accent=#ff8800    # your own theme, on top of the one in use
./redforge shell --extras helpers,eza,toolcolors    # ls, fzf and bat in your theme's colors
./redforge shell --style report        # clean prompt for report screenshots
./redforge shell --extras helpers,engage,safehist     # add the engagement tools, keep your style
./redforge shell --style starship --theme matrix      # Starship in a RedForge theme
./redforge shell --style starship --preset gruvbox-rainbow
./redforge shell --also bash,tmux,pwsh # the same look in Bash, tmux and PowerShell
./redforge shell --root                # give root's shell (sudo -s) the same look, with a red user
./redforge shell remove                # take out only what RedForge added
./redforge shell restore               # roll ~/.zshrc back
```

The choice is saved to `~/.config/redforge/shell.conf`, so re-running starts
on what you have. Everything written to `~/.zshrc` sits between
`# redforge-<name>-start` / `-end` markers (`history-tuning`, `prompt`,
`extras`) and is replaced — never stacked — on every run. Blocks written by
older versions of the script (their older marker names, and the
earlier `redforge-exegol-prompt`) are found and replaced too. After writing,
the file is checked with `zsh -n`; if it doesn't parse, the backup is put back.

Every run backs up `~/.zshrc` first, to `~/.zshrc.bak.<timestamp>`.
`./redforge shell restore` lists those backups (newest first) and restores
whichever one you pick — and snapshots the current file before doing so, so
a restore is never a one-way trip either. Starship's previous
`~/.config/starship.toml` is backed up the same way.

**Seeing Starship and Powerline before choosing:** if Starship isn't
installed, or no font has the Powerline arrows / Nerd Font icons, `shell
styles` and the picker offer to install `starship`, `fonts-powerline` and
`fonts-nerd-symbols` (apt) so the previews draw properly — even in `--dry-run`,
because that doesn't touch `~/.zshrc`. Fonts are detected by glyph
(`fc-list :charset=…`), not by name. If Starship isn't in the distro's repos,
RedForge says so and keeps the Classic prompt.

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

**Fix:** every prompt block starts with:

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
  subfolders, for easy drag-and-drop off the VM. Set `REDFORGE_TOOLS_DIR` to
  use another folder (for example on a machine without a Desktop).
- Go tools are looked for where `go install` really puts them (`$GOBIN`, else
  `$(go env GOPATH)/bin`), not a hard-coded `~/go/bin`. While it runs, RedForge
  also adds `~/.local/bin`, that Go directory, `~/.cargo/bin` and Nim's folders
  to its own PATH, so a tool installed a minute ago is found before you open a
  new shell.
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

## Changing the script

`redforge` is built from the files in `src/`, so there's still just one file to
download. Edit the part you need in `src/`, then:

```bash
ci/build.sh            # writes ./redforge
ci/run-tests.sh        # also fails if redforge and src/ don't match
```

## Tests & CI

Everything runs through one entry point, locally or in CI — no root and no network needed for the default run, and nothing on the host is changed (every test uses a throw-away `HOME`, and anything that could install runs with `--dry-run`):

```bash
ci/run-tests.sh            # static + cli + ui  (about 2-3 minutes)
ci/run-tests.sh static     # bash -n, ShellCheck (zero warnings), pins-lint, catalog consistency
ci/run-tests.sh cli        # every command in --dry-run, every category, state file, my-toolset, error handling
ci/run-tests.sh ui         # the arrow-key menus, driven through a real pseudo-terminal
RF_TEST_NETWORK=1 ci/run-tests.sh network   # real git/pipx/(Go) updates in a temp HOME, pins check + pins-verify
RF_TEST_NETWORK=1 RF_TEST_TOOLCHAINS=1 ci/run-tests.sh network   # + real Nim and Rust installs and Linux/Windows test builds
```

| Group | What it proves |
|---|---|
| **static** | Syntax, ShellCheck at warning level is clean, `redforge.pins` is well-formed, and the catalog is consistent (`ci/catalog_check.py`: every tool has a description, check and installer, lives in exactly one category, and is referenced correctly by the newvm/toolset bundles and the docs). The catalog check is itself tested against a deliberately broken copy. |
| **cli** | `version`/`help`/`doctor`/`list`/`search`, typo suggestions, bad input rejected, a dry-run of `newvm`, `my-toolset`, `install-all` and every category with no runtime errors and no install target touched, the saved toolset (`add`/`remove`/`reset`), the state file format, and `update`/`outdated` argument handling; `toolchain` status and a dry-run of `toolchain all` that touches nothing; the shell PATH block really written in the sandbox (existing lines kept, one block, backup, idempotent, loads in bash and zsh without errors); `upgrade --check` preview and the non-terminal refusal; `shell styles` renders, bad styles/themes/extras are rejected, a dry-run writes nothing, and a real write replaces legacy blocks, keeps other lines, saves `shell.conf` and loads in zsh. |
| **ui** | Menus render, arrows move/wrap/jump, the old letter shortcuts do nothing, Enter/Esc navigate and remember position, ticking tools works, the terminal is restored on Esc and Ctrl-C, a 16-row terminal scrolls, piped input falls back to the numbered menu, the main menu has the upgrade and toolchain entries, the toolchain menu and its Nim package picker open and close, and the shell picker re-renders its live preview as you move (style → theme → extras, Esc steps back). |
| **network** | An old git clone, pipx package and Go build are each reported outdated and then brought to the pinned/latest version; a non-terminal `update` without `--yes` refuses and changes nothing; clones with local changes are left alone; plus `pins check` and `ci/pins-verify.sh`. With `RF_TEST_TOOLCHAINS=1`: Nim and Rust really install and test-build a Linux binary and a Windows `.exe`. |

`.github/workflows/ci.yml` runs **static** and then **cli + ui** inside `kalilinux/kali-rolling` (and `parrotsec/core`, currently non-blocking) on every push and pull request. The **network** group runs weekly and on demand, because upstream links and files rot while nobody pushes — a red weekly run usually means an upstream moved, not that your commit broke something; review it, then `./redforge pins update <filter>`.

`ci/container-e2e.sh` is the full end-to-end run in a disposable Kali or Parrot
container: the whole test suite, then the identity flow for real (the default
user builds the shell → `init` → `rename` → `cleanup`, then it checks the new
user kept UID, groups, sudo, files, zsh and the prompt), then Starship and every
shell extra installed for real:

```bash
docker run --rm --cap-add SYS_ADMIN -v "$PWD":/rf:ro kalilinux/kali-rolling bash /rf/ci/container-e2e.sh kali
docker run --rm --cap-add SYS_ADMIN -v "$PWD":/rf:ro parrotsec/core:latest  bash /rf/ci/container-e2e.sh parrot
```

`SYS_ADMIN` is only used to unmount Docker's bind-mounted `/etc/hosts` and
`/etc/hostname` and set the container's own hostname, so the identity step
edits real files as it would on a VM (`hostnamectl` is replaced by a tiny
stand-in, since containers have no systemd).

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
