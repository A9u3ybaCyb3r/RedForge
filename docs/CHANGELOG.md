# n8n-manager changelog

`n8n-manager --version` shows the version you have.

## 3.9.0 — 2026-12-15 · Guided setup, manager menu, run-anywhere, Docker support, container software (engine install/update/uninstall), manual guide, MIT license

| Area | Change |
|---|---|
| Folder name | The suggested install folder is now `n8n-home` (`~/n8n-home`, `~/.local/share/n8n-home`, `/opt/n8n-home`) and the first-run question is "Where should n8n live?". Folders already named `n8n-manager` keep working |
| Manual guide | New `docs/manual-install.md`: everything the script does as plain commands (Docker and Podman) — engine checks and install, the full `run` command, HTTPS CA and certificate, backups and restore, update with rollback, cleaning, timers, alerts, firewall, moving data, adopting an existing n8n, uninstall — with a script-command → by-hand cheat sheet |
| Both engines installed | Step 1 of setup says which engine can really run n8n (`✔ ready` / `! installed, but can't run n8n yet: reason`) instead of a plain tick for anything installed; the engine list starts the cursor on the first engine that works, so Enter alone is a safe choice; an unmanaged n8n is adopted on the engine it already uses; `engine uninstall` also names and cleanly stops n8n containers n8n-manager doesn't manage yet |
| Fixed: `https://localhost:443` | The start-screen card built its address by hand and showed `https://localhost:443`. It now follows the manager's address rules: no port for 443 (HTTPS) or 80 (HTTP); only this machine → the machine's name first and `localhost` as a second line when both work; on the network → just the name; a custom port is shown for both |
| HTTPS means port 443 | Choosing HTTPS now defaults to port 443 (when it's free), so the address is `https://<hostname>` with no port. In setup, the encryption question comes before the port question and the port default follows it; turning HTTPS on with `set protocol https` offers the move to 443 with *Yes* as the default (it was *No*). Another port is still your choice, and the address then shows it. The hostname is left as the machine reports it |
| Where n8n runs, said plainly | The n8n card on the start screen has a **Runs on** row (engine and version, and whether the other engine is installed but unused); the engine overview, the *Switch* guide and the setup engine list say which n8n (name, port, state) is on each engine, managed or not, or "none" |
| You choose the engine | With both Podman and Docker installed, nothing is picked silently any more: setup shows a recommendation with the reason and lets you choose (the cursor starts on the recommendation); without a terminal it refuses and tells you what to pass (`--engine=podman|docker`). Switching an existing n8n between engines is a guided choice — a table of both, a recommendation, and options *Switch*, *Fix/Install the other one, then switch*, or *Stay* — and nothing changes until you confirm |
| Fixed: wizard settings lost | On a fresh folder the wizard exported a "cancel cleans up" marker that the `set` commands it runs inherited; each `set` then deleted the settings file it had just written, so the port, access, HTTPS and backup choices were silently dropped. The marker now belongs to the wizard's own process; smoke tests added (102 checks) |
| Docker permission | Installing Docker offers to add you to the `docker` group (explains that it is root-equivalent) and activates it without logging out. Declining finishes the install, continues to the n8n settings, and the last question reads "Save these settings? (n8n won't start yet…)"; `engine install docker` also says every docker command then needs sudo |
| Podman ID range | Installing Podman adds the `/etc/subuid` + `/etc/subgid` block automatically (no question — Podman cannot run without it) after printing what it is, why Podman needs it, that it is safe and why sudo asks for a password |
| Safer removal | `engine uninstall` removes another n8n's container using that install's own container name (a name taken from the wrong place once removed a different n8n's container during testing) |
| Docs | `manual-install.md` is plain direct commands only (no script files; cron lines for backups and alerts), with the engine update/uninstall and the "newer version?" checks; `how-it-works.md` documents `engine`; `assessment.md` has a 3.8.1 review |
| Container software | New `engine` command and menu (Setup & maintenance › Container software): see Docker and Podman with version, state and which n8n runs on them; `engine install`, `engine update` (checks first without sudo and shows installed → available; stops and restarts n8n only when it runs on that software; the hourly check reminds you once per new version) and `engine uninstall` (if an n8n runs on it you must type `REMOVE`; its container is removed, n8n data is never touched; stored containers and images deleted only after typing `DELETE`). Also on the start screen. Works with apt, dnf, zypper and pacman. 14 new smoke checks (96 in all) |
| Same format everywhere | The table-and-header format now covers the whole manager, not only setup: the header above every menu is a table (n8n state, software and folder, who can open it, data location and size, backups and free disk); every menu has a header row (`Action \| What it does`); menus align correctly with ✔ marks (padding counts characters, not bytes) |
| Setup as tables | Every setup screen reads like a table: menus have a header row and a rule (`Choice \| What it does`), the settings questions (who can open n8n, HTTPS, automatic backups) are arrow-key menus instead of typed numbers, the review step is a 3-column table (setting · your choice · what it means), and adopting an existing n8n shows a table of what is kept, unchanged and not carried over |
| Start screen | (shown as a table; menu columns line up, the selected row no longer sits one character off) The first screen now states plainly that n8n is installed and shows a fact sheet for each one found: whether it is **running and answering** (it asks n8n itself, not just the engine), **where to visit it** (and the address for other PCs when it is exposed), version, **where its data is stored (with size)** and which folder manages it. The menu below it is short: Manage, Switch to the other engine (says "not available here — needs a one-time fix" when it can't run), Install a separate n8n, Quit |
| Readable wizard | Every step has one header with a progress marker (`Step 2 of 4 ● ● ○ ○ Where n8n lives`) and a one-line purpose; the software check is a short aligned list instead of a wide table; menu rows are cut to the window width (a long description used to wrap and garble the redraw); the existing-n8n choices and the "variables won't carry over" notice are shorter |
| Engine choice | Setup now asks which container software to use. One engine found: a yes/no question ("Use Docker to run n8n?"); "n" (or two engines found) opens a list that shows each engine as ready, needing a fix, or not installed. An engine that **can't run containers** (Podman without a `/etc/subuid` range, Podman older than 4.3, Docker not running or rootless) is refused with the reason, and setup offers the fix. `set engine`, `--engine` and the start menu's "Switch container software" do the same check **before** touching the running n8n. A cancelled setup leaves no half-made settings |
| Settings help | Every setting has a help card: what it does, what you can enter, examples and a tip (`./n8n-manager set <setting>` with no value shows it). In the menus, fixed-choice settings (engine, protocol, backup schedule, on/off…) are picked from a list; typed values are checked at once and re-asked on a mistake, with the reason. A wrong value, a missing file or a missing container network is refused **before** anything is touched (a missing network used to leave n8n removed). Yes/no questions no longer treat an unclear answer such as `q` as "yes" |
| Plain-language UX | Every arrow menu shows a hint line (`↑ ↓ move · Enter choose · Esc go back/quit/cancel setup`); the setup banner explains how to use it; typing `q` at any setup question cancels cleanly with "nothing was changed"; each area of the manager has a one-line explanation; new **How this works** guide; variables and restore menus are now arrow-key; prompts say "(Enter = cancel)"; applying a profile asks for confirmation first |
| Run it anywhere | Every folder that manages an n8n is remembered in `~/.config/n8n-manager/homes`. Typed in a folder that doesn't manage one, a command (`status`, `backup`, `stop`…) is handed to the n8n-manager that does ("→ using the one in ~/Desktop/n8n-home"); with several, you pick. The start menu adds **Switch container software** (Docker ↔ Podman for the existing n8n, data kept). `setup`, `organize` and `relocate` still act on the folder you are in |
| Start menu | Opened in a folder that doesn't manage an n8n yet, `./n8n-manager` first shows a short menu: **Manage n8n** (if it is already managed from another folder, it opens that folder's manager), **Adopt** one found but not managed, **Install n8n** / **Install a separate n8n**, or Quit — instead of going straight into the wizard |
| Manager menu | `./n8n-manager` on a managed n8n opens an arrow-key manager (↑/↓, Enter, Esc = back): a live status panel (running or stopped, address, access, HTTP/HTTPS, data folder and size, last backup, disk), then **Run n8n** (start/stop/restart/status/logs, labels follow the state), **Network & encryption** (only this machine / LAN / one IP, HTTP / HTTPS, port, public address, with a ✔ on what is set now), **Data & backups** (back up now, restore, automatic backups, storage, **Organize** = move n8n's data into the manager's folder, move to another drive), **Settings** (pick any setting from a list, variables, updates), **Setup & maintenance** |
| Existing n8n first | Step 1 shows what is on the machine: Podman and Docker (installed or not) **and every n8n container found** (any name) with its data folder. If one exists it comes first: the menu offers **Manage <name>** (adopt its data folder, version and port under its own container name; recreated after a backup; variables set on the old container are listed because they don't carry over), **Set up a separate n8n**, or cancel. Adopting skips the engine question (it uses the engine that n8n runs on). `start --yes` refuses to replace a container it doesn't manage |
| Setup order | Banner, then **a check of the software on this machine** (Podman and Docker: installed or not), then choosing and installing the engine, **then** the folder question, then settings and install (4 steps). The folder move carries the wizard on, so nothing is asked twice |
| Folder picker | The first-run folder question is an arrow-key menu (↑/↓, number keys, Enter). The default is an `n8n-home` **beside the script's folder** (script in `~/Desktop/N8N-Manager` → `~/Desktop/n8n-home`); other choices: `~/n8n-home`, the XDG data folder, `/opt/n8n-home`, here, and last **Write your own path...** (Tab completes) |
| Guided setup | New `setup` command, also the first run of `./n8n-manager` / `start` in a terminal: 1) choose Podman (recommended) or Docker — shown even when one is installed, 2) installs the one you pick, 3) asks who can open n8n, port, HTTPS, backups, then installs and starts n8n |
| Flags | `setup --engine podman\|docker --access --port --protocol --backup-schedule`; with `--yes` nothing is asked |
| Docker permission | Offers to add your user to the `docker` group (root-equivalent) and continues without a re-login via `sg`; if you decline, settings are saved, n8n is not started, and it says Docker then needs sudo |
| Podman | Offers to add the missing `/etc/subuid` range |
| `set engine` | Naming an engine that isn't installed now offers to install **that** engine (before, it silently fell back to the other one) |
| Docker install | Fedora/RHEL/Rocky/Alma install Docker Engine from Docker's own repository (before: instructions only) |
| `restore` | With no backups and no terminal it now ends with one clear message instead of "Unexpected error" |
| Tests | `SMOKE_ENGINE=docker tests/smoke.sh` runs the suite on Docker (default Podman) |
| License | MIT (`LICENSE`) |

## 3.8.0 — 2026-12-12 · HTTPS guidance, other distros, GitHub

| Area | Change |
|---|---|
| HTTPS | After `set protocol https`: explains the browser warning and how to import `ca.crt` (only on your own machines) |
| Back to HTTP | `set protocol http` shows what you lose (encryption, Secure cookies, registered URLs) and needs confirmation (`y` / `--yes`) |
| Other distros | Engine install, sqlite3 install and package names for apt, dnf, zypper and pacman |
| Help | `help`, `commands`, `completion` work before required tools are installed |
| Git | `.gitignore` (script, docs, tests only); docs for GitHub and moving n8n between machines |
| Docs | Downgrade steps; example IPs made generic |
| Tests | 83 checks |

## 3.7.0 — 2026-12-12 · https://hostname and license

| Area | Change |
|---|---|
| HTTPS | `set protocol https` explains that `https://parrot` means port 443 and offers to move n8n there (sudo once for rootless Podman); `set protocol http` on 443 offers to move back to 5678 |
| `license` | Shows `n8n license:info` as a table, and how activation slots work |
| `license clear` | Runs `n8n license:clear` (only when a license is active) and restarts n8n; recorded in `history` |
| `reset`, `uninstall` | Offer to release an active license before deleting |
| Tests | 81 checks |

## 3.6.0 — 2026-12-12 · production address and Microsoft

| Area | Change |
|---|---|
| Port 443 | `set port 443` works with rootless Podman: explains and (with sudo, once) allows ports from 443 up; checked again before creating the container |
| Addresses | Default ports are left out: `https://parrot` instead of `https://parrot:443` |
| Variables | `N8N_PORT=5678` set explicitly |
| `public-url` | Public address (tunnel / reverse proxy) for webhooks, OAuth callbacks, emails; sets `N8N_PROXY_HOPS=1`; the access report checks it answers with a publicly trusted certificate |
| `connectivity` | Tests from inside n8n that it can reach Microsoft (Entra ID, Graph, Defender XDR, Defender for Endpoint, Azure, Log Analytics) or any address, and explains failures |
| Tests | 73 checks |

## 3.5.0 — 2026-12-12 · modern, safer bash

| Area | Change |
|---|---|
| Start checks | Linux + bash ≥ 4.4 required; missing tools listed with the install command (apt/dnf/zypper/pacman); refuses to run under `sudo` when the folder is yours |
| Safety net | Interrupted or failed backup/restore/move/clean/update no longer leaves n8n stopped or half-written files behind (tested with hang-up and kill) |
| Errors | Message names the function and line, once; suggests `--debug` |
| Flags | `--debug` (trace with function:line), `--no-color`, `<command> --help`; flags work anywhere on the line |
| Typos | Unknown command → "Did you mean" |
| `history` | Audit log of every change: when, who, what, result; secrets and webhook addresses masked |
| Robustness | Pipelines that could fail at random under `pipefail` (release list, database check) rewritten; one helper for this machine's IPs instead of 6 copies; `for ((…))` instead of `seq` |
| Tests | `tests/smoke.sh` — 61 automated checks on a throwaway instance (`--quick`: 15, no container) |

## 3.4.0 — 2026-12-12 · network access in plain words

| Area | Change |
|---|---|
| `access [local\|lan\|<IP>]` | Shows who can open n8n, the choices and their consequences; asks before exposing (`--yes` for scripts) |
| Exposure report | After every access/protocol/port change: who can open it, addresses, what's really listening (checked), encryption, owner account, firewall, VM networking; numbered to-do list with exact commands; verdict *Not exposed* / *Exposed* |
| `status`, menu | Exposure line; menu 13 = Network access, 18 = All commands |
| `commands` | Every command incl. clean-up ones |
| Logs | Containers started by n8n-manager get a short systemd description; the variable-catalog container doesn't write to the journal |

## 3.3.0 — 2026-12-12 · every n8n variable, with defaults

| Area | Change |
|---|---|
| `env all [words] [--set]` | Every variable the installed n8n knows (~650 in 3.5.6), with group, default, value now and who set it; search; only-explicit view |
| `env show NAME` | Default, value now, who set it, how to change it (or why it can't be) |
| `env running` | Default column |
| `env set`/`unset` | Show n8n's default; typo check against the full list with "Did you mean" |
| Completion | All variable names |
| Fix | Secret detection no longer masks `N8N_SECURE_COOKIE` or `N8N_SKIP_AUTH_ON_OAUTH_CALLBACK` |
| Fix | Rootful Podman: engine label no longer crashes the script |

## 3.2.0 — 2026-12-12 · n8n variables

| Area | Change |
|---|---|
| `env` | List, set (one or several, hidden input for secrets), unset, edit in your editor, show what n8n runs with and where each value comes from; applies at once |
| Safety | Typo check against the running n8n version; refuses variables that break the setup or that a setting controls; warns before loosening security; secrets masked |
| Menu | 13 = n8n variables (Setup items renumbered) |
| Completion | `env` subcommands and variable names |

## 3.1.0 — 2026-12-12 · ease of use

| Area | Change |
|---|---|
| Menu | Regrouped into Run · Data · Setup; adds versions, certificate, automatic backups, folder move, help, uninstall; header shows version, data size, free disk, last backup; pick a backup to restore by number |
| Help | Short overview; `help <command>` gives details and examples; `--version` |
| Tab completion | `completion install` (bash/zsh): commands, settings, their values, backup files |
| Backups | Automatic `backup-schedule daily\|weekly` at `backup-time`; alert if one fails; `status` shows last/next backup |
| Backups | Now include n8n-manager's settings and the HTTPS certificate (not the CA key); restore brings them back (automatic on a new machine, asked otherwise) and re-applies them |
| Alerts | `alert-url`: ntfy, Slack, Teams, Discord or any webhook, besides the desktop and the journal; test alert on set; shown masked |
| Uninstall | `uninstall`: container, timers, shortcut, completion; images and folder only when asked (folder: type `DELETE`, final backup first) |
| Folder | `relocate [folder]`: move the whole folder anywhere, any drive (verified copy); first start asks where to set up |
| Fix | Containers start in their own systemd scope. Before, n8n started from a terminal or timer job could lose its network when that window/job ended |
| Fix | The screen-clear in the menu no longer crashes on unknown terminal types |
| Profile | `set profile production` turns on daily backups |

## 3.0 — 2026-12

Folder layout (`config/`, `data/`, `backups/`, `docs/`), `organize`, versions
and safe updates (pinning, upgrade path, rollback), HTTPS with a private CA or
your own certificate, FQDN hostname, Podman default with Docker option,
production profile, container hardening.
