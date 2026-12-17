# n8n-manager — how it works

Internals of `n8n-manager`, for when you want to know what it does under the
hood or do something by hand. For everyday use see [usage.md](usage.md).

---

## 0. Folder layout

`SCRIPT_DIR` (the folder holding the script, symlinks resolved) is the home of
everything. `set_layout` picks the paths once per run:

| Item | Folder layout | Older loose layout (until `organize`) |
|---|---|---|
| Settings | `config/n8n-manager.env` | `n8n-manager.env` |
| Extra variables | `config/n8n-extra.env` | `n8n-extra.env` |
| HTTPS | `config/tls/` | `n8n-tls/` |
| Data (default) | `data/` | `n8n-data/` |
| Backups (default) | `backups/` | `backups/` |
| Lock, version cache | `.state/lock`, `.state/versions` | `.n8n-manager.lock`, `.n8n-manager.versions` |

The older layout is detected by any of its files being next to the script while
`config/n8n-manager.env` doesn't exist. `organize` moves the items with `mv`
(same drive only), staged in a hidden `.n8n-manager.organizing` folder that is
renamed to the target at the end; each move is recorded and undone in reverse
order if a later one fails. Only `n8n-backup_*.tar.gz` files are taken from
`backups/`, so other files there stay. The script then runs its new copy:
`start` (recreating the container with the new data path and rewriting the
hourly unit's `ExecStart`) if n8n was running. `move`d data/backups
(`DATA_DIR`/`BACKUP_DIR` set) stay where they are.

`relocate` moves the whole folder: `mv` on the same drive; otherwise `cp -a` to
`.n8n-manager.relocating` next to the target, compare file count, apparent bytes
and `PRAGMA quick_check`, rename into place, then `chmod a-x` the old script and
write `MOVED.txt` so the stale copy can't start n8n against old data. Symlinks on
`PATH` named `n8n-manager` that point at the script are re-pointed.

---

## 1. Picking the container engine

In the guided setup **you choose** (`pick_engine`); the choice is saved as `ENGINE` in `config/n8n-manager.env`
and re-checked every run.

| Situation | What setup does |
|---|---|
| One engine installed and able to run | Asks "Use Docker to run n8n?" — Enter accepts; `n` opens the list |
| Two installed, or the single one was refused | An arrow-key list; each engine shows *ready*, *can't run here: reason*, *needs permission* (Docker group) or *not installed* |
| Neither installed | The same list; picking one offers to install it — `apt` (Debian/Ubuntu/Parrot/Kali), `dnf` (Fedora/RHEL/Rocky: Podman; Docker CE from Docker's repo), `zypper` (openSUSE) or `pacman` |
| `--engine X` given (no terminal) | Used if it can run; otherwise refused with the reason |
| No saved engine and no wizard (e.g. a plain `start`) | The first of [engine holding the container, Podman, Docker] that really can run; if none can, each reason is printed |
| `docker` is the **podman-docker** shim | Counted as Podman — it *is* Podman |

`engine_check ENGINE` is the one test behind all of this. It returns *ready*, *not installed*, *can't run* (with the
reason in `ENGINE_WHY` and the fix in `ENGINE_FIX`) or *Docker needs the group permission*:

| Engine | Check | If it fails |
|---|---|---|
| Docker | `docker info` works | Service down → can't run; service up but no permission → setup offers `usermod -aG docker` (if declined, setup continues and says `sudo` is then needed) |
| Docker | not rootless Docker | Refused — unsupported, use Podman |
| Podman | version ≥ 4.3 | Refused — needed for `--userns keep-id:uid=…` |
| Podman | an ID range for your user in `/etc/subuid` and `/etc/subgid` | Refused — images can't be unpacked; the install adds it automatically (with an explanation before the sudo prompt), the wizard's fix for an installed Podman asks first |
| Podman | `podman info` works | Refused |

Switching (`set engine`, `--engine`, the start menu's *Switch container software*) runs `ensure_engine_usable`
**before** anything is removed: it offers to install or fix the engine and refuses, changing nothing, if it still
can't run. (An earlier version removed the running container first and checked afterwards.)

### Looking after the software itself (`engine`)

`n8n-manager engine [status|install|update|uninstall] [docker|podman]` works on Docker and Podman, not on n8n. It runs
before the wizard and before `select_engine`, from any folder, and never registers the folder. Package names come from
`engine_pkg_candidates` (apt/dnf: `docker.io docker-ce docker-ce-cli containerd.io …`; others: `docker`; Podman: `podman`);
only packages that are really installed are touched (`pkg_installed`), so a Docker installed another way is left to you.

| Action | What it does |
|---|---|
| `install` | `engine_pkg_install` (the same function the wizard uses; it changes no setting). Docker: offers the `docker` group (`engine_fix` → `docker_user_access`) and says what declining means. Podman: adds the `/etc/subuid` + `/etc/subgid` block automatically, after `podman_range_explain` says what and why |
| `update` | `engine_update_info` first, **without sudo**: apt reads `apt-cache policy` (and shows the age of the package list), dnf/zypper ask the repositories, pacman reads its synced database. Only a newer version leads to the question; then refresh the list, stop n8n if it runs on that engine, upgrade, start n8n again. A failed upgrade starts n8n again too |
| `uninstall` | `homes_using_engine` lists every registered n8n that runs on it (this folder plus the registry). If there is one, a terminal and the typed word `REMOVE` are required (`--yes` is refused); each is then stopped with its own `remove --yes`, **passing that install's container name explicitly** (a name taken from the wrong place once removed another n8n's container). Stored containers and images go only if `DELETE` is typed (Podman: `system reset`; Docker: `/var/lib/docker`, `/var/lib/containerd`) |

The hourly `check` runs `engine_update_info` for the engine n8n uses and notifies once per version (`.state/engine-notified`).
The start screen, the Container software menu and `engine` show the result (`engine_update_text`).

A cancelled setup removes any settings file it created (`WIZ_FRESH_CONFIG` / `WIZ_DONE`), so the next run starts clean.

Every engine call goes through one function (`eng`), which also closes the
script's lock file descriptor so Podman's long-lived `conmon` process can't
inherit it (it would otherwise hold the lock forever).

---

## 2. The n8n container

One container named `n8n`, from `docker.n8n.io/n8nio/n8n:<version>`:

| Option | Value | Why |
|---|---|---|
| `--restart always` (Podman) / `unless-stopped` (Docker) | | Comes back after a reboot (see §6) |
| `--cap-drop=ALL` | | n8n gets no Linux capabilities (it needs none: unprivileged user, port 5678) |
| `--security-opt=no-new-privileges` | | Nothing in the container can gain privileges (setuid binaries, etc.) |
| `--stop-timeout 30` | | Running workflows get 30 s to finish on stop |
| `-p` | `127.0.0.1:5678` + `127.0.1.1:5678` (local) or `0.0.0.0:5678` (lan) | See §3 |
| `-v` | `<data folder>:/home/node/.n8n` (`:Z` on SELinux systems) | n8n's whole state |
| `--userns keep-id:uid=1000,gid=1000` | rootless Podman only | n8n's user (1000) = you on the host, so the files are yours |
| `--label n8n-manager.config=<hash>` | | Settings fingerprint (§4) |

Environment variables:

| Variable | Value | Purpose |
|---|---|---|
| `TZ`, `GENERIC_TIMEZONE` | `timezone` setting | Schedules and dates |
| `N8N_PORT` | `5678` | n8n's port inside the container; `-p` maps the chosen port (e.g. 443) to it |
| `N8N_HOST`, `N8N_PROTOCOL` | hostname (FQDN) or the host of `public-url`, `http`/`https` | How n8n names itself |
| `N8N_EDITOR_BASE_URL`, `N8N_WEBHOOK_URL` | `public-url`, else `<protocol>://<host>[:<port>]/` — the port is left out when it's 443 (https) or 80 (http) | Links and webhook URLs (`WEBHOOK_URL` only for n8n < 2.0; 3.x removed it; `N8N_BASE_URL` isn't an n8n variable) |
| `N8N_PROXY_HOPS` | `1` when `public-url` is set | Trust the tunnel/proxy's `X-Forwarded-*` headers |
| `N8N_SECURE_COOKIE` | `true` with https, `false` with http | Browsers drop Secure cookies on plain HTTP, so login would fail |
| `N8N_SSL_CERT`, `N8N_SSL_KEY` (+ `config/tls/live/` mounted read-only at `/opt/n8n-manager/tls`) | https only | n8n serves TLS itself; no reverse proxy needed |
| `N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS` | `true` | n8n keeps its `config` file private |
| `EXECUTIONS_DATA_PRUNE` | `true` | n8n deletes old runs itself |
| `EXECUTIONS_DATA_MAX_AGE` | `keep-days` × 24 (hours) | …older than this |
| `EXECUTIONS_DATA_PRUNE_MAX_COUNT` | `keep-executions` | …beyond this many |
| `EXECUTIONS_DATA_PRUNE_HARD_DELETE_INTERVAL` | `1` (minute) | Deleted runs are removed for good quickly (default 15) |
| `N8N_DATA_TABLES_MAX_SIZE_BYTES` | `tables-max-mb` × 1 MiB | Cap on all data tables together |
| `EXECUTIONS_DATA_SAVE_ON_SUCCESS` | `save-success` | Keep data of successful runs (`all`/`none`) |
| `N8N_LOG_LEVEL`, `N8N_LOG_FORMAT` | `log-level`, `log-format` | Log detail and format |

Added only when a setting asks for it:

| Variable | When | Value |
|---|---|---|
| `N8N_DIAGNOSTICS_ENABLED`, `N8N_PERSONALIZATION_ENABLED` | `telemetry off` | `false` |
| `EXECUTIONS_TIMEOUT`, `EXECUTIONS_TIMEOUT_MAX` | `run-timeout` > 0 | the seconds; max = the larger of it and 3600 |
| `N8N_CONCURRENCY_PRODUCTION_LIMIT` | `max-concurrent` > 0 | the number |
| `N8N_PUBLIC_API_DISABLED` | `public-api off` | `true` |
| `N8N_SSRF_PROTECTION_ENABLED` | `ssrf-protection on` | `true` |
| `N8N_LOG_OUTPUT`, `N8N_LOG_FILE_LOCATION`, `N8N_LOG_FILE_SIZE_MAX`, `N8N_LOG_FILE_COUNT_MAX` | `log-file on` | `console,file`, `/home/node/.n8n/logs/n8n.log`, `16`, `5` |
| `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY` | `proxy` set | the proxy; `NO_PROXY` = `localhost,127.0.0.1,::1` + `no-proxy` |
| `NODE_EXTRA_CA_CERTS` (+ the file mounted read-only at `/opt/n8n-manager/ca.pem`) | `ca-cert` set | Node.js adds the CA to its trusted list |
| everything in `config/n8n-extra.env` (`--env-file`) | the file exists | checked (`KEY=value` lines only) and made private; its checksum is part of the fingerprint (§4), so editing it + `start` applies it |

n8n sends its own outbound HTTP(S) through the proxy: it installs a global
proxy agent when `HTTP_PROXY`/`HTTPS_PROXY` are set.

"Ready" means n8n's editor page (`/`) answers on `127.0.0.1:<port>` — not
`/healthz`, which answers a few seconds before the editor is usable. Startup
waits up to 2 minutes (first start and upgrades run database migrations).

---

## 3. Address and hostname

The hostname is read from the machine on every run unless the `hostname` setting
overrides it: the FQDN from `hostname -f` when it contains a domain, otherwise the
short name (`parrot` here — this VM has no domain). With `access <IP>` and a name
that doesn't resolve yet, links use the IP and a note says to add the name to DNS.

| `access` | Published on | Address shown |
|---|---|---|
| `local` | `127.0.0.1`, plus the loopback address the hostname points to (`127.0.1.1` on Debian/Parrot) | `http://parrot:5678` |
| `local`, hostname → a network IP | `127.0.0.1` only | `http://localhost:5678` (with a note) |
| `local`, hostname doesn't resolve | `127.0.0.1` only | `http://localhost:5678` (with a note) |
| `<IP>` (one of this machine's addresses) | `127.0.0.1`, the hostname's loopback address, and that IP | `http://parrot:5678` + `http://<IP>:5678` |
| `lan` | `0.0.0.0` (all interfaces) | `http://parrot:5678` + this machine's IP |

With `protocol https` every address above starts with `https://`. So in `local` mode `http://parrot:5678` works on this machine but nothing is
reachable from the network. `set access <IP>` is refused if the machine doesn't
have that address, and so is `start` if the address disappeared since.

---

## 4. Applying setting changes

Most container options can only be set when a container is created. Instead of
checking each one, the script hashes the full option list plus the image name
and stores the hash as a label:

| On `start` | Result |
|---|---|
| No container | Create it |
| Label ≠ current hash | "Settings changed" → stop, remove, create again (data is a mounted folder, so it's kept) |
| Same hash, stopped | Start it |
| Same hash, running | Nothing to do |

Containers made before the rename carry the label as `n8ndeck.config`; that
name is still read, so they aren't recreated just because of the rename.

---

## 5. Where the data lives, and how it's deleted

| What | Physically |
|---|---|
| Workflows, credentials, users, history | tables in `database.sqlite` |
| Execution history | `execution_entity`, `execution_data`, `execution_metadata`, … in `database.sqlite`, plus files in `storage/` |
| Data tables | one SQLite table per data table, `data_table_user_<id>`; names in `data_table` |
| Files stored in the database | `binary_data` |
| Dashboard statistics | `insights_*` |

`storage` reads sizes from SQLite's `dbstat` (pages per table and its indexes),
read-only, so it's safe while n8n runs. It needs the `sqlite3` tool (offered for
install when missing).

| Deletion | How | Why this way |
|---|---|---|
| Past runs | With n8n stopped, matching runs get `deletedAt` set to 2 hours ago — the same mark n8n's own pruning sets. n8n then starts and permanently deletes them, with their files, within about a minute (§2) | n8n 2.x stores run data and files in several places; letting n8n remove them leaves nothing orphaned. Annotated runs are skipped unless `--all` |
| Data table rows | `DELETE FROM data_table_user_<id> [WHERE createdAt < …]` with n8n stopped | A plain table; the table and its columns stay |
| Compact | `PRAGMA wal_checkpoint(TRUNCATE); VACUUM;` with n8n stopped | SQLite keeps freed space for reuse; VACUUM rewrites the file without it. Needs about the database's size free for a moment; temp files go next to the data, not `/tmp` |
| Old images | `rmi` of n8n images neither configured nor in use | Removing one also removes the option to roll back to it |

Before any deletion inside the database: a safety backup if the backups drive has
twice the data size free; otherwise you're asked whether to go on without one.

---

## 6. Data ownership and restart after reboot

| Engine | Files in the data folder belong to | How |
|---|---|---|
| Rootless Podman | **you** | `--userns keep-id:uid=1000` maps n8n's user to you. Older data owned by a sub-UID (e.g. 100999) is fixed once with `podman unshare chown -R 0:0` |
| Docker / rootful Podman | UID 1000 | `chown 1000:1000` (with `sudo` if you aren't UID 1000) |

Rootless Podman has no always-on daemon, so `--restart` alone doesn't bring n8n
back after a reboot. On `start` the script makes sure that:

| Needed | Check | Fix |
|---|---|---|
| Your user session runs without a login | `loginctl show-user $USER -p Linger` = `yes` | `sudo loginctl enable-linger $USER` (asks once) |
| Containers are restarted at boot | `systemctl --user is-enabled podman-restart.service` | `systemctl --user enable podman-restart.service` |

`podman-restart.service` only starts containers whose restart policy is
`always` (it ignores `unless-stopped`), so on Podman the container is created with
`always`. To keep "stopped" meaning stopped: `./n8n-manager stop` switches it to
`no` (`podman update --restart no`), and `start` switches it back to `always`.

**Own scope.** Rootless Podman leaves its helpers (`conmon`, the `pasta` network
helper) in the cgroup of whatever ran `podman start`. If that's a terminal
window or a timer job, closing the window or ending the job kills them, and n8n
keeps running but can't be reached. So the script starts the container with
`systemd-run --user --scope --collect podman start …`, which gives the helpers a
scope of their own (`run-…scope`). Check it with
`cat /proc/$(podman inspect n8n -f '{{.State.ConmonPid}}')/cgroup`.

---

## 7. Backups, restore, update

| Operation | Steps |
|---|---|
| Backup | stop n8n → `tar -czf <file>.partial -C <data> . -C <folder> config` (config stored as `.n8n-manager-config/`, without `tls/ca.key`) → verify with `tar -t` → rename → start n8n → delete backups beyond `keep-backups` |
| Automatic backup | `~/.config/systemd/user/n8n-manager-backup.timer` (`OnCalendar=*-*-* 03:00`, or `Sun …` for weekly; `Persistent=true` catches up after downtime) → `n8n-manager backup --scheduled`; on failure an alert goes to the desktop, journal and `alert-url` |
| Restore | check the archive (readable, no absolute or `..` paths, contains `config` or `database.sqlite`) → back up current data → stop → extract into `.n8n-data.restoring` next to the data (without `.n8n-manager-config/`) → swap folders → fix ownership → if settings are restored: move current ones to `*.before-restore`, put the saved ones in place, re-sync timers, `start` (recreates the container if the settings changed); else plain start |
| Alert | `logger -t n8n-manager` + `notify-send` + `alert-url`: ntfy gets plain text with a `Title` header; Discord gets `{"content"}`; anything else (Slack, Teams workflows, n8n webhook) gets `{"text","title","message","host"}`; 15 s timeout, through `proxy` if set |
| `env` | validate name (`[A-Za-z_][A-Za-z0-9_]*`), refuse blocked names and names `build_run_args` sets, warn on risky values, look the name up in the running image (`grep -rqswF` in n8n's `dist`) → write `config/n8n-extra.env` atomically (temp file `600` + `mv`), one line per name → `start` (the file's sha256 is part of the config hash, so the container is recreated). n8n gets it via `--env-file`; settings use `-e`, which wins over `--env-file` |
| Variable catalog | `podman run --rm --network none --cap-drop=ALL --entrypoint sh <image>`: Node script wraps `@n8n/config`'s `Env` decorator before loading the config classes, records each (variable, class, field), clears n8n variables from the environment, reads each default with `Container.get(class)[field]`, groups by the field's path in `GlobalConfig`; plus `grep process.env.X` in n8n's code for variables read directly → `.state/env-catalog-<version>.tsv` (name, default, group, kind) |
| Safety net | `main` notes whether n8n ran when the command started. Temp paths are appended to `$XDG_RUNTIME_DIR/n8n-manager.<pid>.cleanup` (work often runs in `$(…)` subshells, whose variables the main process can't see). `trap on_exit EXIT` (INT→130, TERM→143, HUP→129): delete the listed paths; if the exit code isn't 0, n8n ran at start, the command wasn't `stop`/`reset`/`remove`/`uninstall`, and the container exists but isn't running → `podman start`. Then append the `history` line |
| Pipelines | `set -o pipefail` is on, so a producer killed by SIGPIPE fails the pipeline: never pipe into `grep -q` / `head` / `awk '{…exit}'` when the producer can write a lot — use `grep -q … <<< "$(…)"` or `sed -n 1p` |
| Uninstall | stop + remove container → disable and delete both timers → remove `PATH` shortcuts that point at the script → remove completion file → (tty, asked) remove images → (tty, type `DELETE`) final backup to `~/n8n-final-backup_<date>.tar.gz`, delete the folder |
| Update | resolve the target (list choice, `stable`, `beta` or a number) → path checks (below) → pull unless that version is on disk → tag the old image as its version → backup → pin `version` → recreate → if not ready: restore the backup, recreate with the old version, pin it back |
| Move | checks (filesystem type, space, write access, fstab) → stop → `cp -a` to `.n8n-data.moving` → compare file count, bytes and `PRAGMA quick_check` → rename → save `DATA_DIR` → recreate → if not ready: switch back |

### Versions

| Item | How |
|---|---|
| Release list | `GET api.github.com/repos/n8n-io/n8n/releases?per_page=100` and `/releases/latest` (= n8n's stable), through `proxy` / `ca-cert` if set; parsed without `jq`; cached in `.state/versions` for 6 h (offline: last list, marked) |
| Running version | The image's `org.opencontainers.image.version` label |
| Pinning | A channel (`stable`, `latest`, `beta`) in the settings becomes the running (or newly downloaded) version number on `start`; the image is tagged with it |
| Path checks | target = running → nothing; older → refused, names the `before-update-<target>` backup; > 1 major ahead → refused; next major → only from the newest release of the current major, after the Migration Report confirmation; newer than stable → beta confirmation |
| Unattended (`check`, no terminal) | `update` takes only the newest release of the current major; a major or beta needs `--yes` |
| Reminder | `check` (hourly) refreshes the list at most every 6 h and notifies once per new release of your major version |

### HTTPS certificate

| Item | How |
|---|---|
| CA | `config/tls/ca.crt` + `ca.key` (600): EC P-256, self-signed, `CA:TRUE, pathlen:0`, `keyCertSign, cRLSign`, 1825 days; replaced (with a warning) when < 400 days remain |
| Server certificate | `config/tls/live/cert.pem` + `key.pem` (600): EC P-256, SHA-256, `CA:FALSE`, `digitalSignature`, `serverAuth`, 397 days, random 128-bit serial |
| Names | hostname / FQDN, short name, `localhost`, `127.0.0.1`, plus the `access` IP (or every global IPv4 with `lan`) |
| Renewal | on `start`/`restart`/`update` when missing, < 30 days left, names changed, or not signed by the current CA; the certificate is part of the settings hash, so n8n is recreated with it |
| Your own certificate | `tls-cert` + `tls-key` are checked (PEM, key matches, not expired, no password, hostname listed), then copied into `live/` |
| Docker / rootful | files are given to UID 1000 so n8n can read the key |

Backups made by the old `n8ndeck` (archive paths starting with `n8n-data/`) can
still be restored.

---

## 8. Disk alert

`start` installs two systemd **user** units:

| Unit | Does |
|---|---|
| `n8n-manager-diskcheck.timer` | Runs the service hourly (`OnCalendar=hourly`, catches up after downtime) |
| `n8n-manager-diskcheck.service` | Runs `n8n-manager check`: disk space, HTTPS certificate expiry (< 30 days), new n8n release for your version line |

`check` measures the drive that holds the data folder. Below `disk-alert` percent
free it exits with status 2, logs to the journal (tag `n8n-manager`) and sends a
desktop notification with `notify-send`. `set disk-alert off` removes both units.

```bash
systemctl --user list-timers n8n-manager-diskcheck.timer   # next run
journalctl --user -t n8n-manager                           # past alerts
```

---

## 9. Safety rules built in

| Rule | Where |
|---|---|
| Settings file is parsed, never executed; only known keys with valid values are read | `load_config` |
| Only one command can change things at a time (`flock` on `.state/lock`) | every changing command |
| Nothing is deleted without confirmation; without a terminal the answer is "no" unless `--yes` | `ask` |
| `reset` needs you to type `DELETE` | `reset` |
| The original data is never deleted automatically by `move`, not even with `--yes` | `move` |
| A missing data folder on another drive is never re-created empty | `bring_up`, `ensure_data_dir` |
| Backups and settings are readable only by you (`umask 077`) | everywhere |
| Data-table ids are checked before they're used in SQL | `safe_id` |
| Version changes only through `update` (backup, path checks, rollback); downgrades and skipped majors refused | `check_update_path` |
| TLS private keys `600`; CA key never mounted into the container nor included in backups | `ensure_tls` |

---

## 10. Doing it by hand

Every action as plain commands, with no script: **[manual-install.md](manual-install.md)**. A few everyday ones (Podman; for Docker replace `podman` with `docker`):

| Task | Command |
|---|---|
| Is it running? | `podman ps --filter name=n8n` |
| Logs | `podman logs -f --tail 100 n8n` |
| Shell inside n8n | `podman exec -it n8n sh` |
| Where is the data mounted from? | `podman inspect n8n --format '{{range .Mounts}}{{.Source}}{{end}}'` |
| n8n's environment | `podman exec n8n printenv \| grep N8N_` |
| Size per table in the database | `sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT m.tbl_name, SUM(d.pgsize) FROM dbstat d JOIN sqlite_master m ON m.name = d.name GROUP BY 1 ORDER BY 2 DESC LIMIT 10;"` |
| List data tables | `sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT id, name FROM data_table;"` |
| Engine disk usage | `podman system df` |
| Images | `podman images` |
| Disk alert timer | `systemctl --user status n8n-manager-diskcheck.timer` |

## Portability

| Topic | How |
|---|---|
| Package manager | `pkg_family` detects apt-get, dnf, zypper or pacman; `pkg_name` maps each tool to that distro's package (e.g. sqlite3 → `sqlite` on Fedora/Arch, ss → `iproute` on Fedora) |
| Help without tools | `help`, `commands`, `completion` run before the tool check, so a fresh machine can read them |
| Port below 1024 | Reads `/proc/sys/net/ipv4/ip_unprivileged_port_start`; `allow_low_port` writes `/etc/sysctl.d/90-n8n-manager.conf` |
| Git | `.gitignore` excludes `config/`, `data/`, `backups/`, `.state/`, `*.tar.gz`: everything a machine creates stays on it |
