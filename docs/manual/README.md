# RedForge — doing it by hand

RedForge automates these jobs. These guides show every step it takes as the plain commands you'd
type yourself, so you can do it without the script, understand what the script changed, or repeat
a single step.

| Folder | Guide | What it covers |
|---|---|---|
| [installation/](installation/) | [01-new-vm-setup.md](installation/01-new-vm-setup.md) | Everything **New VM setup** does, in order: signing key, apt sources, system tweaks, base packages, containers, Chrome, Ghidra, VS Code, guest tools, clean-up. |
| | [02-dev-toolchains.md](installation/02-dev-toolchains.md) | pipx, Go, Rust (+ Windows target), Nim (+ packages) and the PATH block for your shell. |
| | [03-tools-by-category.md](installation/03-tools-by-category.md) | Every tool in every category (122), with exact install commands, checksums and pinned versions. |
| [tools/](tools/) | [tool-reference.md](tools/tool-reference.md) | Every tool: a one-line check that it's installed, the install commands, and what to do when it breaks — per tool, plus common fixes for apt, pipx, git, Go, downloads and Docker. |
| [terminal/](terminal/) | [terminal-background.md](terminal/terminal-background.md) | QTerminal's background color and transparency: a theme tint, pure black, or back to Kali's default. |
| | [zsh-corrupt-history.md](terminal/zsh-corrupt-history.md) | Repair `zsh: corrupt history file` without losing entries. |
| [wallpaper/](wallpaper/) | [wallpaper-and-login-background.md](wallpaper/wallpaper-and-login-background.md) | Desktop wallpaper (XFCE, MATE, GNOME, KDE) and the LightDM login-screen background, plus restore. |
| [identity/](identity/) | [username-and-hostname.md](identity/username-and-hostname.md) | Rename the default `kali`/`parrot` user and set the hostname — together, username only, or hostname only. |

## Conventions

- Run commands as your normal user; `sudo` is written where it's needed.
- `$HOME` / `~` is your home folder. Downloads go under `~/Desktop/Tools`, like the script does.
- Downloads are followed by a `sha256sum -c` line with the checksum RedForge has reviewed (from
  `redforge.pins`). If it prints **FAILED**, delete the file and don't use it.
- `git clone` is followed by `git checkout <commit>` — the reviewed commit. Leave the checkout out if
  you'd rather have the newest code.
- Steps RedForge only does on a VM (or asks about on bare metal) are marked.
- Commands are written for Kali on amd64 (x86_64). Differences for Parrot and arm64 are noted where
  they matter.

## Keeping the tool guide current

`installation/03-tools-by-category.md` and `tools/tool-reference.md` are generated from the script,
so they match what RedForge runs. After tools, checks or pins change, regenerate them
(instructions at the top of `ci/gen-manual-tools.py`); a test fails when the reference is missing a
tool or shows an outdated check.
