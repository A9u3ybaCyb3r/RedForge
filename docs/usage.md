# n8n-manager — user guide

`n8n-manager` runs **n8n** on this machine with **Podman** or **Docker** and looks
after its data: where it's stored, how big it is, backups, and freeing up space.

Everything it uses lives in **one folder**, `~/n8n-home/` (or wherever setup put it — you choose in step 2):

```
n8n-home/
├── n8n-manager        the script — the only thing you run
├── README.md          what's where, quick start
├── config/            n8n-manager.env (settings), n8n-extra.env (optional), tls/ (HTTPS)
├── data/              everything n8n stores (workflows, credentials, history, data tables)
├── backups/           backups of data/ (+ archive/ with the retired v1 files)
├── docs/              usage.md (this guide), how-it-works.md
└── .state/            lock file, cached list of n8n versions (hidden, nothing to edit)
```

```bash
cd ~/n8n-home
./n8n-manager                 # menu
./n8n-manager help            # overview, as tables
./n8n-manager help backup     # one command in detail, with examples
./n8n-manager --version       # n8n-manager's own version
```

| Make it easier | How |
|---|---|
| Run it from anywhere | It already finds your n8n from any folder (§1, "Running it from anywhere"). For a plain `n8n-manager` command: `ln -s ~/n8n-home/n8n-manager ~/.local/bin/n8n-manager` |
| Tab completion (bash/zsh) | `n8n-manager completion install` — then Tab completes commands, settings, values and backup files |
| Folder somewhere else | `n8n-manager relocate` (§6) |

> Want to see exactly what the script runs, or do it without the script? [manual-install.md](manual-install.md) lists every command.

> Older installs (and the earlier `n8ndeck`) kept these files loose next to the
> script. They keep working, with a reminder, until you run `./n8n-manager organize`,
> which moves them into this layout (§6).

---

## 1. Quick start

| Step | Command | What happens |
|---|---|---|
| 1 | `./n8n-manager` | The guided setup (below) on a first run; the manager menu afterwards |
| 2 | open **http://localhost:5678** (the setup prints the address) | n8n's editor — create your account on first visit |
| 3 | `./n8n-manager status` | Is it running, where to open it, what uses space |

n8n starts again by itself after a reboot.

### The guided setup

It has four steps, each with a header such as `Step 2 of 4 ● ● ○ ○ Where n8n lives`.
Pick with **↑ ↓** and **Enter**; **Enter** also keeps the `[default]` shown; **Esc** goes back;
**`q`** at any question (or Ctrl+C) cancels — a cancelled setup leaves nothing behind.

1. **Container software.** Shows what is installed (Podman, Docker) and whether an n8n already
   exists. If one does, it comes first: *Manage* it (adopt: same data, version, port and container
   network, after a backup), *set up a separate n8n*, or cancel. Then you choose the engine: with one
   engine found it asks "Use Docker to run n8n?"; with several, or if you answer `n`, a list shows
   each as *ready*, *can't run here: reason* or *not installed* (setup offers to install or fix it).
   An engine that can't run containers is refused — see §10 "Podman or Docker".
   Docker needs your user in the `docker` group: setup offers to add it; if you decline it continues
   and tells you that n8n then needs `sudo` until you are in the group.
2. **Where n8n lives.** The one folder for settings, data and backups. The default is `~/Desktop/n8n-home`
   (or your own path); choose with the arrow keys.
3. **Settings.** Four questions, each an arrow-key menu with a short explanation per choice: who can open n8n
   (this machine / your network), the port (typed; the next free one is suggested), HTTPS, automatic backups.
4. **Review and install.** A table of your choices with what each means; nothing is installed until you confirm.
   When adopting an existing n8n the table shows what is kept (data folder, workflows, version, port, container
   network) and what is not carried over.

Without a terminal, give the answers as flags:
`./n8n-manager setup --engine docker --access local --port 5678 --protocol http --backup-schedule daily --yes`.

### Running it from anywhere

Every folder that manages an n8n is remembered in `~/.config/n8n-manager/homes`. In any other folder,
`./n8n-manager` first shows what is installed — for each n8n whether it is running and answering, **the address to visit it at**, its version, **where
its data is stored (and how big it is)** and which folder manages it — then a short menu: *Manage* the existing n8n,
*Switch* to the other engine (greyed out in words when it can't run here), *Install a separate n8n*, *Quit* — and a command such as `status`, `backup` or `stop` is handed to the folder that
manages the n8n ("→ this folder doesn't manage an n8n; using the one in …"). With several, you pick.
`setup`, `organize` and `relocate` always act on the folder you are in.

---

## 2. Commands

### Run n8n

| Command | What it does |
|---|---|
| `start` | Start n8n (sets it up the first time; applies changed settings) |
| `stop` | Stop n8n (running workflows get up to 30 s to finish) |
| `restart` | Restart n8n |
| `status` | State, version, address, exposure, engine, data folder, plus the storage tables |
| `access [local\|lan\|<IP>]` | Who can open n8n — shows the result in plain words, asks before exposing (§12) |
| `logs` | Follow n8n's logs — Ctrl+C to stop (`--no-follow` just prints them) |
| `version` | Running version, latest of your version line, latest stable, beta — and what to do |
| `update` | Update n8n: pick from a list (or `update stable`, `update 3.5.6`); backs up first, rolls back by itself if it fails |
| `cert` | HTTPS certificate: names, expiry, fingerprint, and how to trust it (`cert renew` renews now) |
| `help [command]` | Overview, or one command in detail with examples |
| `commands` | Every command, including the clean-up ones |
| `history [N]` | Every change made with n8n-manager: when, who, what, ok/failed/interrupted (secrets masked) |
| `<command> --help` | Same as `help <command>` |
| `--debug` | Show every step (for troubleshooting); also `N8N_MANAGER_DEBUG=1` |
| `--no-color` | Plain output (also `NO_COLOR=1`) |

### Your data

| Command | What it does |
|---|---|
| `storage` | What uses space: past runs, data tables, files, backups, disk |
| `clean` | Free up space — pick from a list (or use the commands in §5) |
| `backup` | Back up workflows, credentials, data tables, history and n8n-manager's settings |
| `backups` | List your backups |
| `restore [file]` | Restore a backup (asks which one if you don't give a file) |
| `move [folder]` | Move n8n's data to another folder or drive (`--backups` moves backups too) |
| `remove` | Remove the n8n container — your data is kept |
| `reset` | Delete **all** n8n data (makes a final backup first; you must type `DELETE`) |
| `engine` | Docker and Podman themselves: versions and state · `engine install [docker\|podman]` · `engine update [docker\|podman]` · `engine uninstall [docker\|podman]` (see §10 "Podman or Docker") |
| `uninstall` | Remove the container, timers and shortcut; asks about images; deleting the folder needs `DELETE` (final backup to your home folder first) |

### Settings and options

| Command | What it does |
|---|---|
| `set` | Show all settings and folders |
| `set <setting> <value>` | Change a setting (see §10) — applied right away |
| `set profile production` | Apply the recommended production values (§11); `set profile default` undoes it |
| `env` | Any other n8n variable: list, `env set`, `env unset`, `env edit`, `env running` (§10) |
| `--yes` / `-y` | Answer yes to confirmations (for scripts). Never deletes the old copy after a `move`, images on `uninstall`, or the folder |
| `completion [bash\|zsh\|install]` | Tab completion |
| `--version` / `-V` | n8n-manager's version (changes: `docs/CHANGELOG.md`) |

---

## 3. The menu

`./n8n-manager` (in a folder that manages an n8n) opens the manager menu. Move with **↑ ↓** (or `j`/`k`, or a
number), **Enter** chooses, **Esc** goes back (on the first screen it quits; n8n keeps running). Every menu has a header
row (`Action | What it does`) and a hint line saying what Esc does, and each area has a one-line explanation.
Above every menu a table shows n8n at a glance: whether it is running and its address, the software and folder, who can
open it and whether it is encrypted, where the data is stored and how big it is, the age of the last backup and the free
disk (red when the disk is almost full).

| Area | What you can do there |
|---|---|
| **Run n8n** | Start / Stop (the entry changes with the state), Restart, Status, Logs |
| **Network & encryption** | Only this machine · Everyone on my network (LAN) · One network address; HTTP / HTTPS; port; public address; network report. A ✔ marks what is set now |
| **Data & backups** | Back up now · Backups & restore (pick one from a list) · Automatic backups (daily / weekly / off / time) · Storage & free up space · Move data to another drive |
| **Settings** | Change a setting (help card, choice lists, checked values) · Show all settings · n8n variables · Versions & update · Production profile (asks first) |
| **Setup & maintenance** | Guided setup again · Container software (install, update, uninstall Docker or Podman) · HTTPS certificate · Move n8n-manager's folder · All commands · Uninstall · Delete all n8n data (each asks first) |
| **How this works** | A short guide in plain English |

Nothing changes until you confirm an action; anything that deletes data says so and asks first.

---

## 4. Where your data is stored

Everything n8n saves is in **one folder**: `~/n8n-home/data`
(inside the container n8n sees it as `/home/node/.n8n`). Check it any time with
`./n8n-manager storage`.

| File / folder | What it holds | Grows? | How to delete it |
|---|---|---|---|
| `database.sqlite` | Workflows, credentials, users, **data tables**, **execution history** (every run's inputs and outputs), insights | **Yes — the main one** | `clean executions`, `clean table` (§5) |
| `database.sqlite-wal` | Recent writes, merged into the database automatically | Temporarily | Nothing to do |
| `storage/` | Files produced by runs (downloads, images, PDFs) | Yes, if workflows handle files | Deleted together with their runs |
| `n8nEventLog*.log` | n8n's event / audit log | No — rotated, max ~40 MB | Automatic |
| `config` | The key that encrypts your saved credentials | No | **Never delete it** — without it no credential can be read |
| `nodes/` | Community nodes you install | Rarely | Uninstall the node in n8n |

Data tables and execution history are **tables inside `database.sqlite`**, not
separate files — so delete them with the commands below, not with a file manager.

Outside that folder (not your data):

| What | Where | Size |
|---|---|---|
| Backups | `~/n8n-home/backups` | small; newest 7 kept |
| The n8n program (image) | `~/.local/share/containers/storage` | ~1.5 GB, doesn't grow with use |
| n8n's console log | system journal (`journalctl --user CONTAINER_NAME=n8n`) | capped by Linux |
| Settings | `~/n8n-home/config/n8n-manager.env` | tiny |

---

## 5. Freeing up space

`./n8n-manager clean` (menu option 8) shows the storage tables, then a list:

| # | Clean up | Same as the command |
|---|---|---|
| 1 | Past runs older than N days | `clean executions --older-than <days>` |
| 2 | All past runs | `clean executions --all` |
| 3 | Rows in a data table | `clean table "<name>" --older-than <days>` or `--all` |
| 4 | Old n8n versions you're not running | `clean images` |
| 5 | Old backups (keeps the newest 7) | `clean backups` |
| 6 | Compact the database | `clean compact` |

What each deletion does:

| Step | Why |
|---|---|
| Asks first (shows how many runs / rows) | Nothing is deleted by surprise |
| Makes a safety backup, if the disk has room | You can undo it with `restore` |
| Stops n8n while it works | The database is never changed under a running n8n |
| Keeps **annotated** runs when deleting by age | Runs you marked in n8n are kept (`--all` deletes them too) |
| Compacts the database afterwards | Deleting inside SQLite doesn't shrink the file by itself |
| Starts n8n again | Back to how it was |

`--older-than` for data tables uses each row's creation time. The table itself
always stays — delete a whole table inside n8n.

### What happens automatically

| Limit | Default | Change with |
|---|---|---|
| Past runs older than this are deleted | 14 days | `set keep-days 30` |
| At most this many past runs are kept | 10,000 | `set keep-executions 5000` (0 = no limit) |
| All data tables together may use | 200 MB | `set tables-max-mb 500` |
| Backups kept | newest 7 | `set keep-backups 3` |
| Event logs | ~40 MB | (n8n rotates them) |

### Disk alert

Every hour a check looks at the drive holding n8n's data. Below **10 % free** it
shows a desktop notification, writes to the system log, and the menu and
`status` turn red.

| Do this | Command |
|---|---|
| Change the threshold | `./n8n-manager set disk-alert 15` |
| Turn it off | `./n8n-manager set disk-alert off` |
| Run the check now | `./n8n-manager check` |
| See past alerts | `journalctl --user -t n8n-manager` |
| Also get alerts on your phone / Slack / Teams | `./n8n-manager set alert-url …` (§7) |

---

## 6. Moving the data to another drive

### Gathering an older install into one folder: `organize`

```bash
./n8n-manager organize            # into ./n8n-manager/ next to the script (or in place if the folder is already its own)
./n8n-manager organize ~/n8n      # or a folder you choose (same drive)
```

It shows a table of what moves where and asks first. Only n8n-manager's own files
move (settings, data, certificates, its backups, its docs, the script); anything
else in that folder is left alone and listed if it shares a folder (e.g. a
`backups/` with other files in it). Every step is a rename on the same drive,
so it's instant; if one fails, everything is put back. n8n is stopped for a
moment and restarted from the new folder. A first `start` in a folder full of
other things offers to set up in its own folder the same way.

### Choosing where the folder lives: `relocate`

```bash
./n8n-manager relocate                     # suggests places, lists drives, asks
./n8n-manager relocate ~/n8n-home       # or name the folder
```

| Suggested place | Good for |
|---|---|
| `~/n8n-home` | Simple, out of the Desktop |
| `~/.local/share/n8n-manager` | Linux's standard place for an app's data (hidden) |
| `/opt/n8n-manager` | A server (create it once: `sudo mkdir /opt/n8n-manager && sudo chown $USER: /opt/n8n-manager`) |
| A folder on another drive | More space; the data drive must be mounted at boot (`/etc/fstab`) |

| Step | Same drive | Another drive |
|---|---|---|
| Checks | path, not inside itself, new or empty folder, filesystem type, space, write access, fstab | same |
| Move | one rename — instant | copy → compare files, bytes and database (`PRAGMA quick_check`) → switch |
| After | n8n restarts from the new place; `~/.local/bin/n8n-manager` shortcut and hourly check updated | same; the old copy is **disabled** (script not runnable, `MOVED.txt` inside) and deleted only if you say so |

The first `start` of a fresh copy also asks where to set up (same suggestions).

### Moving the data to another drive

```bash
./n8n-manager move                      # lists your drives and asks where
./n8n-manager move /mnt/data            # data goes to /mnt/data/n8n-data
./n8n-manager move /mnt/data --backups  # backups go to /mnt/data/backups too
./n8n-manager move ~/n8n-home   # back to the default place (data/)
```

| Step | What happens |
|---|---|
| 1. Check | Destination is a suitable drive with enough free space |
| 2. Copy | n8n is stopped and the data is copied |
| 3. Verify | Same number of files, same bytes, database passes an integrity check |
| 4. Switch | n8n starts from the new place; if it doesn't, it switches back |
| 5. Old copy | Deleted only if you say yes at the prompt — never with `--yes` |
| 6. Backups | Asks whether to move them too (keeping them on a *different* drive is safer) |

It refuses destinations that can't hold the database safely:

| Destination | Why |
|---|---|
| FAT / exFAT / NTFS (USB sticks, Windows drives) | No Linux ownership/permissions |
| Network shares (NFS, SMB) | SQLite isn't safe over the network |
| `/tmp` and other in-memory folders | Wiped on reboot |

If the drive isn't in `/etc/fstab` you're warned: n8n can't start until it's
mounted. If the drive is ever missing, n8n refuses to start with a clear message
instead of starting with an empty database.

### Adding a drive in VMware

This machine is a VMware virtual machine with one 60 GB disk. To add a second one:

| Step | Do this |
|---|---|
| 1 | VMware → VM settings → **Add → Hard Disk** (e.g. 100 GB) → boot the VM |
| 2 | Find it: `lsblk` (e.g. `sdb`, with no partitions) |
| 3 | Format it: `sudo mkfs.ext4 /dev/sdb` (**check the name — this erases it**) |
| 4 | Mount point: `sudo mkdir -p /mnt/data` |
| 5 | Get its id: `sudo blkid /dev/sdb` → copy the `UUID` |
| 6 | Mount at boot — add to `/etc/fstab`: `UUID=<uuid> /mnt/data ext4 defaults,nofail 0 2` |
| 7 | `sudo mount -a && sudo chown $USER: /mnt/data` |
| 8 | `./n8n-manager move /mnt/data` |

(Alternative: make the existing virtual disk bigger in VMware and grow the partition.)

---

## 7. Backups, restore and updates

Backups are `n8n-backup_<date>_<time>_<why>.tar.gz` in the backups folder,
readable only by you. n8n is paused for a few seconds while one is made, so the
database is captured consistently. `./n8n-manager backups` lists them.

| When a backup is made | Name ends in |
|---|---|
| You run `backup` | `_manual` |
| Automatic backup (`backup-schedule`) | `_scheduled` |
| Before an update | `_before-update-<old version>` |
| Before a restore | `_before-restore` |
| Before `reset` | `_before-reset` |
| Before deleting runs / table rows | `_before-clean-executions` / `_before-clean-table` |

**What's inside:** n8n's data (workflows, credentials, the encryption key, data
tables, history) and n8n-manager's settings — `config/n8n-manager.env`,
`n8n-extra.env` and the HTTPS certificate in use. The private CA key
(`config/tls/ca.key`) is left out on purpose. Backups aren't encrypted: keep
them as private as the data.

**Automatic backups:**

```bash
n8n-manager set backup-schedule daily     # or weekly (Sundays), off
n8n-manager set backup-time 02:30         # default 03:00
```

A systemd timer runs `backup --scheduled`. If the machine was off at that time,
it runs at the next boot. The newest `keep-backups` (default 7) are kept;
`status` shows the last backup and the next run. If an automatic backup
fails, you get an alert. `set profile production` turns on daily backups.

**Restore:** `./n8n-manager restore` shows the list and asks which one (menu
7: type its number). Your current data is backed up first, and the backup is
checked before anything is replaced. If the backup has settings: on a machine
without settings they're used automatically (a full restore on a new machine);
otherwise you're asked. Your previous settings are kept as `*.before-restore`,
and the container and timers are updated to match.

**Alerts somewhere other than the desktop** (useful on a server without a desktop):

```bash
n8n-manager set alert-url https://ntfy.sh/<your-topic>        # phone push via ntfy
n8n-manager set alert-url https://hooks.slack.com/services/…  # Slack / Teams / Discord
n8n-manager set alert-url none                                # off
```

Disk-space, certificate, update and failed-backup alerts go there too. Setting
it sends a test alert. Other addresses get JSON
`{"text", "title", "message", "host"}`, so an n8n Webhook node on another
machine works as well. The address is treated as a secret: `set` and `status`
show only its host.

Updates have their own section: §8.

---

## 8. Versions and updates

n8n releases a new minor version most weeks. n8n's guidance, which the script follows:

| n8n says | How n8n-manager applies it |
|---|---|
| `stable` is the version for production; `beta` is the newest and may be unstable | `update` recommends stable versions; a beta needs an extra confirmation |
| Update often (at least monthly) so you never jump many versions at once | The hourly check notifies you once when a fix for your version line is out; `status` shows it too |
| Read the release notes / breaking changes first | Shown before every new major version |
| Before 2.x → 3.x, run **Settings → Migration Report** on 2.x | Required: first the latest 2.x, then the Migration Report, then 3.x |

**The version is always pinned** (e.g. `3.5.6`). It never changes by itself, not even
after a reboot or a re-download. A new install takes n8n's current stable and pins it.

```bash
./n8n-manager version            # what you run vs what's available (checks GitHub; cached 6 h)
./n8n-manager update             # choose from a list (or, without a terminal: the latest of your line)
./n8n-manager update stable      # n8n's recommended production version
./n8n-manager update 3.5.6       # a specific version
./n8n-manager update beta        # testing only
```

| Rule | Why |
|---|---|
| Same major version (e.g. 2.35 → 2.50): allowed any time | Bug and security fixes, same features, low risk |
| Next major version (2.x → 3.x): only from the **latest** 2.x, after you confirm the Migration Report | It has breaking changes; the latest 2.x has the newest report |
| Skipping a major version (1.x → 3.x): refused | Go one major version at a time |
| Older version (downgrade): refused | n8n changes the database one way. The message names the backup to restore instead |
| Without a terminal (scripts, timers): only same-major updates; a major or beta needs `--yes` | No unattended breaking upgrades |

What `update` does:

| Step | What happens |
|---|---|
| 1 | Downloads the version (skipped if it's already on disk) |
| 2 | Keeps the old version and backs up your data (`_before-update-<old version>`) |
| 3 | Starts the new version and pins it |
| 4 | If it fails: puts back the old version **and** the data as it was |

**Going back to an older version (downgrade)** — e.g. a workflow misbehaves on 3.x.
`update <older version>` is refused on purpose: n8n upgrades its database one way, and
an older n8n can't read it. Instead, restore the backup the update made before leaving
that version, then pin the version:

```bash
n8n-manager backups                                   # find _before-update-2.50.9
n8n-manager restore n8n-backup_<date>_before-update-2.50.9.tar.gz
n8n-manager set version 2.50.9
```

Anything changed in n8n after that backup (new workflows, runs, credentials) is lost:
export new workflows first (in n8n: ⋯ → Download) and import them afterwards.

**Docker Hub download limit:** n8n's images are hosted on Docker Hub, which allows
anonymous users a limited number of downloads per hour. If an update says so, wait
an hour, or sign in once with a free account: `podman login docker.io`.

---

## 9. HTTPS and the hostname

| Setting | Default | What it does |
|---|---|---|
| `hostname` | `auto` | The name in n8n's links, webhook URLs and certificate. `auto` = this machine's **FQDN** (`hostname -f`, e.g. `n8n01.corp.example.com`), or its short name if it has no domain (this VM: `parrot`) |
| `protocol` | `http` | `https` encrypts everything between browsers and n8n |
| `tls-cert` / `tls-key` | `auto` | Which certificate HTTPS uses |

```bash
./n8n-manager set hostname n8n01.corp.example.com   # or leave auto when the machine has its FQDN
./n8n-manager set protocol https
./n8n-manager cert                                   # details + how to trust it
```

### Certificates

| Option | How | Best for |
|---|---|---|
| **Automatic** (default) | n8n-manager creates its own private CA (`config/tls/ca.crt`, 5 years) and a certificate for the hostname, FQDN, `localhost` and the network IP (397 days, renewed automatically on start when < 30 days remain or the names change). Install `ca.crt` once on each machine that opens n8n (`cert` shows the command per OS) | A lab, a small team, no company CA |
| **Your company's CA** | Get a certificate for the FQDN, then `set tls-cert /path/n8n.crt` and `set tls-key /path/n8n.key`. Checked before use: key matches, not expired, names the hostname, no password | **Production** — every company machine already trusts it |
| Back to automatic | `set tls-cert auto` | |

Security notes:

| Item | Detail |
|---|---|
| Keys | ECDSA P-256, SHA-256; private keys readable only by you (`600`) |
| `config/tls/ca.key` | Can create certificates your machines would trust — never copy it anywhere; it isn't in n8n backups |
| Cookies | With HTTPS, login cookies are marked `Secure` (sent only over HTTPS) |
| Plain HTTP | Turned off completely when `protocol https` |
| Expiry | The hourly check notifies you when < 30 days remain |
| Microsoft sign-in (OAuth) | Works from other machines with HTTPS (it rejects `http://<IP>`) |

### Turning HTTPS on: what happens and the browser warning

`n8n-manager set protocol https`:

| Step | What happens |
|---|---|
| 1 | Explains that `https://parrot` (no port) means port 443, and offers to move n8n there |
| 2 | Rootless Podman: asks for sudo once to allow port 443 (saved in `/etc/sysctl.d/90-n8n-manager.conf`) |
| 3 | Creates the private CA (`config/tls/ca.crt` + `ca.key`) and n8n's certificate (`config/tls/live/`) |
| 4 | Recreates n8n with `N8N_PROTOCOL=https`, the certificate, Secure cookies and `https://…` addresses |
| 5 | Prints the note below |

> **About the browser warning.** Your browser warns because it doesn't know your
> private CA. To stop the warning, import `~/n8n-home/config/tls/ca.crt`
> into the browser as a trusted authority (Firefox: Settings → Privacy & Security →
> Certificates → View Certificates → Authorities → Import, tick *Trust this CA to
> identify websites*). **Do this only on your own machines.** `n8n-manager cert` shows
> the commands for Linux, Windows and macOS.

Importing `ca.crt` is safe: it has no secret. Never copy `ca.key`.
Microsoft and other cloud services never trust this private CA, so their webhooks
need a public address (§13).

### Going back to HTTP

```bash
n8n-manager set protocol http
```

It shows a warning first and changes nothing unless you confirm (`y`, or `--yes` in scripts):

| What changes | What it means |
|---|---|
| No encryption | Passwords, API keys and workflow data travel in clear text |
| Login cookies | No longer marked Secure |
| Address changes | `http://…`: bookmarks, webhook URLs and OAuth redirect URLs registered in other services (Entra ID, Slack…) stop working until you update them |
| Exposure | With `access local` the risk is low; with `lan`/`<IP>` everything crosses the network unencrypted |
| Kept | The certificate and CA stay in `config/tls`: `set protocol https` brings them back |

On port 443 it also offers to move back to 5678 (`http://parrot:5678`).

### Production address: `https://parrot` on port 443

What `-p 443:5678 -e N8N_PROTOCOL=https -e N8N_PORT=5678 -e N8N_HOST=… -e N8N_EDITOR_BASE_URL=… -e N8N_WEBHOOK_URL=…`
does by hand, n8n-manager does with two settings:

```bash
n8n-manager set protocol https     # certificate, Secure cookies, N8N_PROTOCOL=https
n8n-manager set port 443           # -p 443:5678 → https://parrot (no port in the address)
```

**Why `https://parrot` needs port 443:** an address without a port always means the
protocol's default port: 443 for `https://`, 80 for `http://`. n8n listens on 5678 by
default, so with HTTPS alone its address is `https://parrot:5678`. `set protocol https`
explains this and offers to move n8n to 443 in the same step (asking for sudo once if
needed). Answer no to keep 5678. `set protocol http` on port 443 offers to move back to 5678.

| You'd write | n8n-manager sets it from |
|---|---|
| `-p 443:5678` | `port` (+ `access` decides which addresses listen) |
| `N8N_PROTOCOL=https` | `protocol` |
| `N8N_PORT=5678` | always (n8n's port inside the container) |
| `N8N_HOST=parrot` | `hostname` (default: this machine's full name), or the host of `public-url` |
| `N8N_EDITOR_BASE_URL=https://parrot/` | `hostname` + `port` (or `public-url`) |
| `N8N_WEBHOOK_URL=https://parrot/` | same. (`WEBHOOK_URL` was removed in n8n 3.x — older n8n gets it automatically; `N8N_BASE_URL` isn't an n8n variable) |
| `N8N_PROXY_HOPS=1` | when `public-url` is set |

**Port 443 with rootless Podman:** Linux keeps ports below 1024 for root. `set port 443`
explains this and offers to allow ports from 443 up for ordinary programs
(`net.ipv4.ip_unprivileged_port_start=443`, saved in `/etc/sysctl.d/90-n8n-manager.conf`,
asks for sudo once). Trade-off: any program on the machine may then use ports 443–1023.
That's fine on a one-person machine; on a shared server keep 5678 and put a reverse proxy in front.
Docker (root daemon) can use 443 without this.

### What still needs more than HTTPS

Webhooks **from** cloud services (Defender, CrowdStrike Falcon Fusion…) need n8n
reachable **from the internet** at a public HTTPS address (a reverse proxy or tunnel
in your DMZ). That's a network design decision, not a setting here. Calling those
services' APIs **from** n8n works without it (§13).

---

## 10. Settings

`./n8n-manager set` shows them all, grouped in tables. `./n8n-manager set <setting> <value>`
changes one and applies it right away (n8n is recreated if needed — your data is kept).

### Basics

| Setting | Default | Values | What it means |
|---|---|---|---|
| `engine` | chosen in setup | `podman`, `docker` | Which container engine runs n8n — see below |
| `version` | current stable, pinned | e.g. `3.5.6` | Changed with `update` (§8) — `set version` goes through the same checks |
| `access` | `local` | `local`, `lan`, or one of this machine's IPs | Who can reach n8n — see §12 |
| `port` | `5678` | 1–65535 (below 1024 asks for extra permission) | Port n8n is reached on |
| `hostname` | `auto` (FQDN) | `auto`, an FQDN, or an IP | Name in n8n's links, webhooks and certificate (§9) |
| `protocol` | `http` | `http`, `https` | Encryption (§9) |
| `tls-cert`, `tls-key` | `auto` | `auto` or PEM files | HTTPS certificate (§9) |
| `timezone` | this machine's | e.g. `America/Puerto_Rico` | For schedules and dates |

### Help for every setting

`./n8n-manager set <setting>` (no value) prints a card: what the setting does, what you can enter, examples
and a tip — for example `set backup-time` says "Write 02:30, not 2:30 or 2am". In the menu
(Settings → Change a setting) the same card appears; settings with a few fixed options (engine, protocol,
backup schedule, on/off) are picked from a list, and a typed value is checked at once and asked again, with the
reason, until it is valid (Enter cancels). A wrong value, a missing certificate file or a container network that
doesn't exist is refused **before** anything is touched.

### Podman or Docker

Both work the same way with this script. Setup asks you which to use (see §1); the one it recommends is
Podman for its security, but only an engine that can really run containers here can be chosen. Switch any time
with `./n8n-manager set engine docker` (or `podman`): the container moves, your data
stays.

**An engine that can't run is refused**, before your running n8n is touched. Reasons: Podman has no user-ID range
for your account in `/etc/subuid` (fix: `sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER`,
which setup offers to run), Podman older than 4.3, Docker's service not running, rootless Docker, or Docker without
permission for your user (add yourself to the `docker` group). If the engine you name isn't installed, the script offers to install it (`apt`, `dnf`, `zypper` or `pacman`; asks for sudo). After installing Docker, log out and back in once so your user can use it.
Some distros ship a `docker` command that is really Podman; the script detects that and treats it as Podman.

**Which address is shown.** Only this machine: the machine's name (e.g. `https://SithStalker`) and, on a second line, `https://localhost` — both work here. Open to the network: only the name. The port appears only when it isn't the standard one.

**HTTPS and the port.** An address has no port only when it uses the standard one: 443 for HTTPS, 80 for HTTP. Setup asks about encryption first, then offers 443 as the port when you chose HTTPS (if nothing else uses it); `set protocol https` offers the same move. Any other port stays possible, and then the address shows it, e.g. `https://host:8443`.

**Where n8n runs.** The n8n card on the start screen has a *Runs on* row. `n8n-manager engine`, the *Switch* guide and the setup engine list show, for each engine, which n8n is on it (name, port, state — managed by n8n-manager or not) or `none`, so you can decide with the facts in front of you.

**When both are installed.** Setup step 1 shows, for each, whether it can really run n8n here. The list starts on the first one that works. An n8n that already exists is kept on the engine it runs on (adopting never moves it). A new install is never given an engine silently: you see a recommendation with its reason (both work → Podman; only one works → that one; n8n already runs on one that works → keep it) and you choose; without a terminal it refuses and names `--engine=podman|docker`. To move an n8n that runs on one engine to the other, pick *Switch to …* on the start screen: it shows both engines side by side, recommends one, and offers *Switch*, *Fix (or install) the other one, then switch*, or *Stay* — nothing changes until you confirm. An n8n that isn't managed by n8n-manager yet is never replaced: setup offers to adopt it or to set up a separate one, and a plain `start` refuses with the reason.

**Look after the software itself: `n8n-manager engine`** (menu: Setup & maintenance › Container software)

| Command | What it does |
|---|---|
| `engine` | Table with Podman and Docker: version, whether it can run n8n, **whether a newer version exists**, and which n8n runs on it |
| `engine install [docker\|podman]` | Installs it with your package manager (asks for sudo) and offers the fixes it needs (Docker group, Podman ID range). It does **not** change which software your n8n uses — that is `set engine` |
| `engine update [docker\|podman]` | **First checks, without sudo, whether a newer version exists** and shows installed → available. Only if there is one does it ask; then it refreshes the package list, stops n8n (only if it runs on that software), updates, and starts n8n again. If the check says you are up to date (apt: as of the last package-list refresh, with its age shown) it offers a refresh and re-checks |
| `engine uninstall [docker\|podman]` | Removes its packages. If an n8n runs on it, you are told what will happen and must type `REMOVE`: n8n is stopped and its container removed (its data, backups and settings stay); `set engine` first avoids the downtime. `--yes` alone is refused in that case. Containers and images that the software stored are kept unless you type `DELETE` |

**Running Docker without `sudo`:** after installing Docker, `engine install docker` (and setup) offers to add you to the `docker` group (it explains that this group is root-equivalent) and activates it in the same terminal, so you don't have to log out. If you decline, it says that every docker command then needs `sudo` and n8n-manager can't run n8n on Docker for you; run `engine install docker` again any time to be asked again. Podman needs no group — it runs as your user — only a block of user IDs in `/etc/subuid` (without it Podman cannot unpack images, so n8n could not run). The install adds it automatically with sudo and says so; no question is asked.

The hourly `check` also looks for a newer version of the software n8n runs on and sends one reminder per version (desktop, journal, `alert-url`). The start screen and the Container software menu show "update available" too.

`engine` is also on the start screen (the one you get when n8n is already installed) and in Setup & maintenance › Container software: **Install** a missing one, **Fix** one that is installed but can't run n8n yet, **Update**, **Uninstall**.

All three work from any folder, ask before changing anything, and need a terminal or `--yes` (`--yes` never deletes the stored containers and images). Only software installed with the system's package manager can be updated or removed this way; if you installed it another way, use that way.

| | Podman (recommended) | Docker |
|---|---|---|
| Runs as | **your user** (rootless) — no root daemon | a root daemon (`dockerd`) |
| If n8n were compromised | attacker is your unprivileged user at most | daemon is root; the `docker` group is root-equivalent |
| Host firewall (ufw/firewalld) | applies to n8n's port | **bypassed** by published ports |
| Hardening applied by the script | no capabilities, no privilege escalation, user mapped to you | no capabilities, no privilege escalation |
| Install | `apt install podman` / `dnf install podman` | `apt install docker.io` / Docker CE repo |

### Data & retention

| Setting | Default | Values | What it means |
|---|---|---|---|
| `keep-days` | `14` | days | Run history older than this is deleted |
| `keep-executions` | `10000` | number, `0` = no limit | Most past runs kept |
| `save-success` | `all` | `all`, `none` | Keep the data of successful runs (failed runs are always kept) |
| `tables-max-mb` | `200` | MB | Total size n8n allows for all data tables |
| `keep-backups` | `7` | number | How many backups are kept |
| `disk-alert` | `10` | percent, `off` | Warn when free disk space drops below this |

### Security & limits

| Setting | Default | Values | What it means |
|---|---|---|---|
| `telemetry` | `off` | `on`, `off` | Send anonymous usage data to n8n (n8n's own default is on) |
| `public-api` | `on` | `on`, `off` | n8n's REST API (`/api/v1`) used with API keys |
| `ssrf-protection` | `off` | `on`, `off` | Block workflows from calling private/internal addresses |
| `run-timeout` | `off` | seconds, `off` | Stop a run that takes longer than this |
| `max-concurrent` | no limit | number, `off` | Most runs at the same time from triggers and webhooks |

### Network (corporate networks)

| Setting | Default | Values | What it means |
|---|---|---|---|
| `proxy` | none | `http://host:port`, `none` | Send all of n8n's outbound requests through this proxy |
| `no-proxy` | none | `host,.domain,10.0.0.0/8` | Extra destinations that skip the proxy (localhost always does) |
| `ca-cert` | none | a `.pem` file, `none` | Trust your organization's CA (needed behind TLS inspection) |

### Logging

| Setting | Default | Values | What it means |
|---|---|---|---|
| `log-file` | `off` | `on`, `off` | Also write logs to `data/logs/n8n.log` (5 files × 16 MB max) |
| `log-format` | `text` | `text`, `json` | `json` is easiest for a SIEM to read |
| `log-level` | `info` | `error`, `warn`, `info`, `debug` | How much is logged |

Folders are changed with `move` (§6), not `set`.

### Any other n8n variable: `n8n-manager env`

n8n has hundreds of environment variables. The common ones are settings above.
Everything else goes through `env` and is kept in `config/n8n-extra.env`, which
is private and included in backups:

| Do this | Command |
|---|---|
| See yours (and useful ones when empty) | `n8n-manager env` |
| Add or change one | `n8n-manager env set N8N_METRICS true` |
| Several at once | `n8n-manager env set N8N_SMTP_HOST=smtp.corp.local N8N_SMTP_PORT=587` |
| A password or token | `n8n-manager env set N8N_SMTP_PASS` — typed hidden, so it isn't in your shell history |
| Remove one (n8n's default comes back) | `n8n-manager env unset N8N_METRICS` |
| Edit the file in your editor | `n8n-manager env edit` (`$EDITOR`, else nano/vim) — checked when you close it |
| What n8n actually runs with, the default of each, and where each value comes from | `n8n-manager env running` |
| **Every** n8n variable with its default and current value | `n8n-manager env all` (scrolls in `less`; `q` quits) |
| Search them (all words must match name or group) | `n8n-manager env all smtp` · `env all execution timeout` |
| Only the ones not left to n8n's default | `n8n-manager env all --set` |
| One variable: group, default, value now, who set it, how to change it | `n8n-manager env show N8N_PAYLOAD_SIZE_MAX` |

Changes apply at once: n8n restarts in a few seconds (like `set`). Menu: 14.
`env set` and `env unset` print n8n's default next to the change.

**Where the full list comes from.** It isn't typed into n8n-manager, so it
can't go out of date. On first use for each n8n version, n8n-manager reads it from the n8n
image itself: about 600 variables that n8n declares with their defaults (grouped
the way n8n groups its settings, e.g. `userManagement.emails.smtp`), plus about 50 that
n8n's code reads directly (default shown when known, else `(not set)`). It runs
once in a throwaway container with no network and no privileges and is cached in
`.state/env-catalog-<version>.tsv`. After an update the new version's list is read again.
Descriptions of each variable: <https://docs.n8n.io/hosting/configuration/environment-variables/>.

| Safety check | Example |
|---|---|
| Name typos: the name is looked up in the n8n version you run | `N8N_SMTP_HOTS` → "doesn't use … Did you mean: N8N_SMTP_HOST" (asks) |
| Variables a setting controls: refused, with the setting to use | `N8N_HOST` → `set hostname` |
| Variables that break this setup: refused, with the reason | `N8N_ENCRYPTION_KEY`, `DB_*`, `N8N_USER_FOLDER`, `N8N_PORT`, `N8N_RUNNERS_MODE`, `NODE_OPTIONS` |
| Values that loosen security: warning, then asks | `N8N_BLOCK_ENV_ACCESS_IN_NODE=false`, `NODES_EXCLUDE`, unverified community packages, `NODE_FUNCTION_ALLOW_BUILTIN=*` |
| Secrets (`*PASS*`, `*TOKEN*`, `*KEY*`, `*SECRET*`…) | shown as `•••••• (9 characters)` everywhere |

Without a terminal (scripts), questions count as "no" unless `--yes` is given.

| Useful variable | Example | What it's for |
|---|---|---|
| `N8N_SSRF_ALLOWED_IP_RANGES` | `10.0.5.0/24` | Internal ranges workflows may still call with `ssrf-protection on` |
| `N8N_SSRF_ALLOWED_HOSTNAMES` | `splunk.corp.local` | Same, by name |
| `N8N_EMAIL_MODE`, `N8N_SMTP_HOST`, `N8N_SMTP_PORT`, `N8N_SMTP_USER`, `N8N_SMTP_PASS`, `N8N_SMTP_SENDER` | `smtp`, `smtp.corp.local`, … | Invite users and reset passwords by email |
| `N8N_METRICS` | `true` | Prometheus metrics at `/metrics` for monitoring |
| `N8N_TEMPLATES_ENABLED` | `false` | Hide the online template library |
| `N8N_VERSION_NOTIFICATIONS_ENABLED` | `false` | Stop checking n8n's servers for new versions |
| `N8N_PAYLOAD_SIZE_MAX` | `32` | Largest request body in MB (default 16) |
| `N8N_MFA_ENABLED` | `true` (default) | Two-factor login is available — turn it **on** for each user in n8n |

Two to avoid: **don't set or change `N8N_ENCRYPTION_KEY`** after n8n's first start
(n8n already keeps its key in `data/config`; a different key makes every saved
credential unreadable), and **don't switch `DB_TYPE` to Postgres** here — the
`storage` and `clean` commands work with n8n's built-in SQLite database.

---

## 11. Production setup

One step applies the recommended values:

```bash
./n8n-manager set profile production     # back with: ./n8n-manager set profile default
```

| Setting | Default | Production | Why |
|---|---|---|---|
| `protocol` | http | **https** | Encrypts logins, API keys and data in transit (§9) |
| `telemetry` | off | off | No usage data leaves the machine |
| `public-api` | on | **off** | One less way in — turn on only if something uses n8n's API |
| `run-timeout` | off | **300 s** | A stuck workflow can't run forever |
| `max-concurrent` | no limit | **10** | An alert storm can't overload the machine |
| `save-success` | all | all | Keeps a record of what every automation did (audit trail) |
| `keep-days` | 14 | **30** | A month of run history for investigations |
| `log-file` | off | **on** | Logs in a file your SIEM / log agent can collect |
| `log-format` | text | **json** | Structured logs for a SIEM |
| `disk-alert` | 10% | **15%** | Earlier warning |

Already safe by default in this n8n version (nothing to set):

| Protection | n8n's default |
|---|---|
| "Execute Command" and "Local File Trigger" nodes | Disabled |
| Workflows reading n8n's environment variables (`$env`) | Blocked |
| Workflows reading/writing files | Only inside `~/.n8n-files` in the container; n8n's own files blocked |
| Two-factor login | Available — enable it per user in n8n → Settings → Personal |

Also part of a production setup:

| Do | Why |
|---|---|
| Update at least monthly with `update` (the version is pinned in between) | Security fixes without surprise upgrades (§8) |
| Use a certificate from your company's CA and the machine's FQDN | Trusted everywhere without installing anything (§9) |
| Use a strong password **and** two-factor login for every n8n user | n8n holds API keys to your security tools |
| Keep a copy of `data/config` somewhere safe and separate | It decrypts all saved credentials — and anyone with it plus a backup can too |
| Keep backups on another drive (`move … --backups`) | One failing drive can't take both |
| Run n8n on a supported server OS for real production | See §13 |

---

## 12. Exposing n8n to the network (instead of only this machine)

| `access` | Who can open n8n | Listens on | Use it for |
|---|---|---|---|
| `local` (default) | Only this machine | 127.0.0.1 (+ `parrot`) | One person working on this machine — safest |
| `192.168.1.50` (one of this machine's IPs) | This machine + that network | 127.0.0.1, `parrot`, that IP | **Recommended way to share it** — only the network you choose |
| `lan` | Every network this machine is on | all interfaces (0.0.0.0) | Includes any VPN or new interface added later — broadest |

```bash
n8n-manager access                        # who can open n8n now, the choices, and asks
n8n-manager access 192.168.1.50         # share on this network only
n8n-manager access lan                    # every network
n8n-manager access local                  # back to this machine only (default)
n8n-manager set hostname 192.168.1.50   # optional: links/webhooks use the IP (others can't resolve "parrot")
```

(`set access …` does the same.) Before exposing, it says what will happen and
asks (scripts: `--yes`). Afterwards it prints the result in plain words. It's
also shown by `n8n-manager access` at any time, and in short by `status` and the menu header:

| Row | What it tells you |
|---|---|
| Who can open n8n | e.g. *Only this machine*, or *This machine and anyone who can reach it on any of its networks* |
| Addresses | Where to open it, here and from other computers |
| Listening now | What n8n is **really** listening on, checked with `ss`; ✘ if it doesn't match the choice |
| Encryption | ✔ HTTPS · ✘ HTTP when exposed |
| Owner account | ✘ when exposed and nobody has created it (the first visitor would become admin); two-factor count when created |
| Firewall | ufw/firewalld on or off; Docker warning |
| Virtual machine | NAT means only the host computer can reach it |

Then a numbered **To do** list with the exact commands (HTTPS, owner account,
firewall rule for your subnet, Bridged networking), and a verdict:
*✔ Not exposed: n8n's web page can only be opened on this machine*, or
*! Exposed: n8n's web page can be opened by others on your network — 2 item(s) need attention*.

### Important on this machine: it's a VMware VM on a NAT network

`192.168.19.x` is VMware's private NAT network. With `access` on that IP, n8n is
reachable from **your physical PC and other VMs on that NAT network — not from
other computers on your real LAN**. To reach it from the real LAN:

| Option | How | Result |
|---|---|---|
| Bridged networking | VMware → VM settings → Network Adapter → **Bridged** | The VM gets an IP on your real LAN; then `set access <new IP>` |
| NAT port forwarding | VMware → Virtual Network Editor → NAT → NAT Settings → Add: host port 5678 → `192.168.1.50:5678` | Others use `http://<your PC's IP>:5678` |

### How it affects you and your services

| Area | `local` | Network access (`<IP>` or `lan`) |
|---|---|---|
| Who can try to log in | Only you, on this machine | Anyone who can reach the address |
| Passwords, API keys typed into n8n | Never leave the machine | With `http`: cross the network **unencrypted**. With `https`: encrypted |
| Login cookies | Local only | `https`: marked Secure, encrypted |
| Webhook URLs n8n shows | `http://parrot:5678/webhook/…` | Same — set `hostname` to the IP if other machines can't resolve `parrot` |
| Webhooks from **cloud** services (Microsoft, CrowdStrike, …) | Can't reach it | **Still can't** — a private 192.168.x address isn't reachable from the internet (§13) |
| n8n calling APIs (Defender, CrowdStrike, Splunk…) | Works | Works — outbound calls don't depend on `access` |
| Microsoft sign-in (OAuth) redirect | `http://localhost` allowed by Microsoft | Needs `https` (Microsoft rejects `http://<IP>`) |
| Other services on this machine | Unaffected | Unaffected — only port 5678 is opened; n8n's internal port 5679 stays private |
| Firewall | Nothing to do | `ufw` is installed but **disabled** here. If you enable it (it then drops incoming traffic), allow n8n: `sudo ufw allow from 192.168.1.0/24 to any port 5678 proto tcp` |

Before using network access with real credentials: turn on two-factor login for
every user, use a strong password, limit it to one network (`access <IP>`) and
turn on HTTPS (`set protocol https`, §9).

---

## 13. Using n8n with security tools (Microsoft Defender, CrowdStrike, …)

### What's included in this n8n

| Tool | In n8n |
|---|---|
| CrowdStrike Falcon | "CrowdStrike OAuth2 API" credential — use it with the **HTTP Request** node |
| Microsoft Defender / Graph Security | "Microsoft Graph Security OAuth2 API" and "Microsoft Entra ID" credentials; **HTTP Request** node for the Defender API |
| Splunk, Elastic, QRadar | Splunk and Elastic nodes; QRadar credential (HTTP Request) |
| TheHive, Cortex, MISP | Nodes included |
| VirusTotal, urlscan.io | VirusTotal credential (HTTP Request); urlscan.io node |
| Okta | Node included |

### Recommended way to connect: n8n calls the tools (outbound)

| | n8n calls the API on a schedule (**recommended**) | The tool sends a webhook to n8n |
|---|---|---|
| Works with `access local` | **Yes** | No |
| Needs n8n reachable from the internet | No | **Yes** — a public HTTPS address |
| Example | Every 5 min: "new Defender alerts / CrowdStrike detections?" → enrich → ticket / contain | Falcon Fusion workflow or a Defender/Sentinel playbook calls n8n |
| Setup | An API client: Entra app registration (client credentials) / CrowdStrike API client | Plus a reverse proxy or tunnel with HTTPS and webhook authentication |

### Settings for this use

| Do | Setting / action | Why |
|---|---|---|
| Recommended values | `set profile production` | Timeouts, concurrency, logs, no public API |
| Keep an audit trail of actions | `save-success all`, `keep-days` per your policy (e.g. 90) | Proves what an automation did (e.g. which host it contained) |
| Send n8n's logs to your SIEM | `log-file on`, `log-format json` → collect `data/logs/n8n.log` with your agent | n8n activity next to your other security logs |
| Survive alert storms | `max-concurrent 10` (or what the machine can handle) | Bursts queue instead of overloading |
| Corporate proxy | `set proxy http://proxy:8080`, `set no-proxy .corp.local` | Reach the cloud APIs from a locked-down network |
| TLS inspection (e.g. Zscaler, Netskope) | `set ca-cert /path/corp-ca.pem` | Otherwise API calls fail with certificate errors |
| Limit what workflows can reach | `ssrf-protection on` + `N8N_SSRF_ALLOWED_IP_RANGES` in `config/n8n-extra.env` | Only the internal systems you list |
| Least privilege | Give each API client only the scopes its workflow needs — read-only for enrichment, write only where it acts (e.g. host containment) | A leaked key can do less |
| Protect the keys | 2FA on n8n users; keep `data/config` and backups private | n8n holds your security tools' credentials |

### Microsoft: both directions

| Direction | Example | What's needed | Check |
|---|---|---|---|
| **n8n → Microsoft** (outbound) | Workflow reads Defender alerts, queries Sentinel, sends Teams messages via Graph | Internet access from this machine (proxy/CA settings on corporate networks) + an Entra ID app registration with the API permissions | `n8n-manager connectivity` |
| **Microsoft → n8n** (inbound) | Graph change notifications, Defender/Sentinel automation (Logic App) or Teams calling an n8n webhook | A **public HTTPS address with a publicly trusted certificate** that reaches n8n — a VM on NAT or a private CA won't do | `n8n-manager access` (Public address row) |

`n8n-manager connectivity` tests, from inside n8n, that it can reach Entra ID sign-in,
Microsoft Graph, Defender XDR, Defender for Endpoint, Azure Resource Manager and Log
Analytics. Any HTTP answer (even 401) means reachable; failures say why (DNS, firewall,
proxy, certificate). Other services: `n8n-manager connectivity api.crowdstrike.com`.

For inbound webhooks, put n8n behind something that has a public name and certificate:

| Option | How | Then |
|---|---|---|
| Tunnel (no open ports) | Cloudflare Tunnel, ngrok, … pointing at `http(s)://localhost:5678` | `n8n-manager set public-url https://n8n.yourdomain.com` |
| Reverse proxy | Nginx/Caddy/Traefik on a public host with Let's Encrypt, forwarding to this machine | same |
| Company gateway | Azure Application Gateway / front door publishing n8n | same |

`public-url` makes n8n put that address in webhook URLs, OAuth callbacks and emails,
and trust the proxy's `X-Forwarded-*` headers (`N8N_PROXY_HOPS=1`). The access report
checks it answers with a publicly trusted certificate. Before publishing: create the
owner account with two-factor login, and restrict the tunnel/proxy to Microsoft's
ranges if you can.

### Running an EDR agent on the n8n machine

| Topic | Recommendation |
|---|---|
| Supported OS | Microsoft Defender for Endpoint and CrowdStrike Falcon support specific Linux distributions; Parrot is usually **not** on those lists. For production, run n8n on a supported server OS (e.g. Ubuntu LTS, Debian, RHEL) — `n8n-manager` works the same there |
| Expected alerts | Parrot ships offensive security tools (Burp Suite, SecLists, …) — expect detections on this machine |
| Containers | Both agents see processes inside Podman/Docker containers on supported systems |
| Exclusions | None needed by default. If scanning slows n8n, exclude only `data/database.sqlite*` (frequent writes) — never the whole folder, and per your vendor's guidance |

---

## 13b. n8n license and activation slots

```bash
n8n-manager license          # n8n license:info, summarised: activated or not, IDs, expiry
n8n-manager license clear    # n8n license:clear: remove the license here and free the slot
```

The n8n server CLI only has `n8n license:info` (shows this instance's license) and
`n8n license:clear` (removes it locally). n8n-manager runs them inside the container as
the `node` user (by hand: `podman exec -u node n8n n8n license:info`).

| Fact | What it means |
|---|---|
| A registered key, including the free Community key, allows several activations (up to 5) | VM-A and VM-B can run with the same key at the same time |
| Each activation registers the instance's own ID with n8n's license server | Deleting the data or the VM doesn't tell the server, so the slot stays counted |
| Before deleting an instance | Run `n8n-manager license clear` **while it still has internet**, then stop it. `reset` and `uninstall` offer this automatically when a license is active |
| On the free key | Users report that `license:clear` doesn't always lower the counter on n8n's side |
| All slots used | You aren't locked out: request a new free key in n8n (**Settings → Usage and plan**), or ask n8n support (license@n8n.io / support@n8n.io) to reset the counter |

This instance (2026-12-12): no key activated — plain Community Edition, nothing to release.

## 14. Troubleshooting

| Problem | What to do |
|---|---|
| "n8n-manager's files are spread out" | An older layout — `./n8n-manager organize` gathers them into one folder (§6) |
| "Port 5678 is already used by another program" | `./n8n-manager set port 5679` |
| "n8n didn't start correctly" | `./n8n-manager logs` shows why |
| Can't log in at http://parrot:5678 | Use the address `status` shows; try http://localhost:5678 |
| "n8n's data folder … is missing" | The drive holding it isn't mounted — mount it, then `start` |
| "Another n8n-manager command is already running" | Wait for it to finish (one change at a time) |
| "Disk almost full" notification | `./n8n-manager storage`, then `./n8n-manager clean` |
| Status says "settings changed" | `./n8n-manager start` applies them |
| API calls fail with certificate errors | Behind TLS inspection: `set ca-cert <your CA .pem>` |
| API calls time out on a corporate network | `set proxy http://<proxy>:<port>` |
| Others can't open n8n after `set access <IP>` | On VMware NAT only the host PC can reach it — see §12 |
| An update broke something | It rolls back by itself; or `restore` the `before-update` backup (§8) |
| "Docker Hub limits anonymous downloads" | Wait an hour, or `podman login docker.io` (free account) |
| Browser says the certificate isn't trusted | Install `config/tls/ca.crt` on that machine (`./n8n-manager cert`), or use your company's certificate |
| Browser says the name doesn't match | Open n8n by a name listed in `./n8n-manager cert`, or set `hostname` to the name you use |
| n8n doesn't come back after a reboot | Fixed: Podman containers now use restart policy `always`; `stop` keeps it stopped across reboots |
| "Podman can't run n8n on this machine … /etc/subuid" | Run the command shown (`sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER`) or choose Docker |
| "Your user is not allowed to use Docker" | Setup offers to add you to the `docker` group; then log out and in, or run through `sg docker` |
| The setup was cancelled halfway | Nothing is kept — run `./n8n-manager` again |
| Something else | `./n8n-manager status`, then `./n8n-manager logs --no-follow` |

---

## 14b. Requirements, safety net and tests

| Item | Detail |
|---|---|
| Runs on | Linux only, bash 4.4 or newer (checked at start). Tested on Parrot/Debian; package names and install commands also for Fedora/RHEL (`dnf`), Ubuntu (`apt`), openSUSE (`zypper`) and Arch (`pacman`) — see §15 |
| Tools | awk, sed, tar, gzip, curl, ip, flock, findmnt, realpath, sha256sum, df, du, stat, find, getent (+ openssl for HTTPS, sqlite3 for storage/clean). Missing ones are named with the install command for your distro |
| Don't use `sudo` | Run it as yourself; it asks for sudo when it needs it. With `sudo`, files in your folder would become root's — it refuses |
| Typos | `n8n-manager stauts` → *Did you mean: start status?* |
| Interrupted? | If a backup, restore, move, clean or update is stopped midway (terminal closed, Ctrl+C, kill, error), n8n is started again and half-written files are removed. Recorded in `history` as *interrupted* / *failed* |
| Errors | An unexpected error names the function and line, and the exact `--debug` command to see more |
| Tests | `tests/smoke.sh` (102 checks with `SMOKE_ENGINE=docker`, ~3 min; Podman is the default engine) or `tests/smoke.sh --quick` (15 checks, seconds). Uses its own container, port 5695, folder and timers — safe next to your n8n |

---

## 15. Another Linux machine and GitHub

### Running on another Linux machine

The script is self-contained: copy (or `git clone`) the folder to any Linux machine
with bash ≥ 4.4 and run `./n8n-manager`. On first run it:

| Step | Behaviour |
|---|---|
| Tools | Checks them and names the missing ones with **that distro's** install command (`apt-get`, `dnf`, `zypper`, `pacman`) |
| Container engine | None installed → setup shows Podman and Docker and installs the one you choose with the package manager. An installed engine that can't run containers is refused, with the reason (§10) |
| Hostname, IP | Read from the new machine (`hostname -f`), not copied |
| Folders | Creates `config/`, `data/`, `backups/`, `.state/` next to the script, private to you |
| SELinux (Fedora/RHEL) | Detected; volumes get `:Z` |
| Firewall | ufw or firewalld commands, whichever the machine uses |
| Port 443 | Same sysctl step on rootless Podman |

Checked on 2026-12-12 in fresh containers of Fedora 45, Ubuntu 24.04, Arch and
openSUSE Tumbleweed: `--version`, `help`, missing-tool detection and package names.
Full runs (start, HTTPS, backups, the 102 tests) were done on this Parrot/Kali machine; on
another distro, run `tests/smoke.sh` once to confirm.

| Needs | Why |
|---|---|
| systemd (user services) | Hourly check, scheduled backups, n8n restarting after reboot. Without it n8n still runs; those extras are skipped |
| Podman ≥ 4.3 or Docker | Older Podman lacks `--userns keep-id:uid=` |
| Not supported | macOS, WSL1, Alpine/BusyBox systems (no GNU tools) |

### Putting it on GitHub

Only the script, docs and tests go to git. `.gitignore` keeps everything a machine
creates **on that machine**:

| In git | Never in git (`.gitignore`) |
|---|---|
| `n8n-manager`, `README.md`, `docs/`, `tests/`, `.gitignore` | `config/` (settings, TLS keys, extra variables that may hold secrets), `data/` (database, credentials, encryption key), `backups/`, `.state/`, `*.tar.gz` |

```bash
# once, on this machine (use a PRIVATE repository)
cd ~/n8n-home
git add . && git commit -m "n8n-manager"
git remote add origin git@github.com:<you>/n8n-manager.git
git push -u origin main

# on another machine
git clone git@github.com:<you>/n8n-manager.git ~/n8n-home
cd ~/n8n-home && ./n8n-manager            # fresh, empty n8n
ln -s ~/n8n-home/n8n-manager ~/.local/bin/n8n-manager

# later: get script updates (your data is untouched)
git pull
```

Before each push, `git status` should list no `config/`, `data/` or `backups/` files.

### Moving your n8n (workflows and data) to the other machine

Git carries the script, not your n8n. To move n8n itself:

| Step | Where | Command |
|---|---|---|
| 1 | Old machine | `n8n-manager backup` (includes settings; not `ca.key`) |
| 2 | — | Copy the `.tar.gz` from `backups/` (scp, USB…); it holds credentials, so keep it private |
| 3 | New machine | `n8n-manager restore /path/to/n8n-backup_….tar.gz` |
| 4 | New machine | `n8n-manager status` — new hostname and certificate are picked up automatically; import the new `ca.crt` in browsers |
| 5 | Old machine | If an n8n license key is activated: `n8n-manager license clear` before deleting it (§13b) |

## 16. Files the script creates

| Path | What it is |
|---|---|
All in `~/n8n-home/`:

| Path | What it is |
|---|---|
| `n8n-manager` | The script |
| `README.md` | What's where, quick start |
| `config/n8n-manager.env` | Settings (readable only by you; read as data, never run) |
| `config/n8n-extra.env` | Optional: any other n8n variables (§10) |
| `config/tls/` | HTTPS: `ca.crt` (install on clients), `ca.key` (secret), `live/` (the certificate n8n uses) |
| `data/` | n8n's data (can be moved with `move`); `data/logs/` when `log-file on` |
| `backups/` | Backups (can be moved with `move --backups`); `backups/archive/` holds the retired v1 files |
| `docs/` | This guide and how-it-works.md |
| `.state/lock` | Stops two commands changing things at once |
| `.state/versions` | Cached list of n8n releases (refreshed every 6 h) |
| `.state/history.log` | Every change made with n8n-manager (`history`) |
| `.state/env-catalog-<version>.tsv` | All of n8n's variables and defaults (`env all`) |
| `tests/smoke.sh` | Automated tests |
| `.gitignore` | Keeps config/, data/, backups/, .state/ out of git (§15) |

Outside the folder: `~/.config/systemd/user/n8n-manager-diskcheck.{service,timer}`
(hourly check), `n8n-manager-backup.{service,timer}` (automatic backups, if on),
`~/.local/bin/n8n-manager` (shortcut), `~/.local/share/n8n-manager/completion.*`
(tab completion, if installed), and the n8n images in Podman's storage.
`uninstall` removes all of these except the images (asked) and the completion line in your shell's rc file.

How it works inside, and the equivalent manual commands: [how-it-works.md](how-it-works.md).
