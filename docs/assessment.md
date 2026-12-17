# n8n-manager — security and ease-of-use assessment

Date: 2026-12-12 · Scope: the `n8n-manager` script (~2,400 lines of Bash), the
live instance on this machine (n8n 3.5.6 Community Edition, rootless Podman 5.4.2,
Parrot Linux VM), and tests on throwaway containers.
Goal: cybersecurity best practice and ease of use.

## 1. What's already in good shape

| Area | Current state |
|---|---|
| Container engine | Rootless Podman by default: no root daemon, n8n's user mapped to yours |
| Container hardening | No Linux capabilities (`--cap-drop=ALL`), no privilege escalation (`no-new-privileges`) |
| Network exposure | Local-only by default; network access is opt-in, per IP, with warnings |
| Encryption in transit | HTTPS option with a private CA or your company's certificate; Secure cookies |
| Files at rest | Everything `700`/`600`; n8n enforces permissions on its settings file |
| Settings handling | Settings file parsed, never executed; whitelisted keys, validated values |
| Updates | Pinned versions; n8n's upgrade path enforced; backup before, automatic rollback |
| Destructive actions | Confirmations; `reset` needs `DELETE`; old data never auto-deleted on move |
| n8n defaults | Execute Command node blocked; `$env` access blocked; telemetry off |
| Monitoring | Hourly check: disk space, certificate expiry, new fixes for your version line |
| Layout | One folder, relocatable; `organize`/`relocate` verify before switching |

## 2. Findings — security

Priority: **Critical** = fix now · **High** = fix soon · **Medium** = planned improvement · **Low** = nice to have.

| # | Priority | Finding | Risk | Recommendation |
|---|---|---|---|---|
| S1 | **Critical** → accepted | (Clean test machine: accepted for now — create the owner before real use.) The n8n **owner account was never created** (`userManagement.isInstanceOwnerSetUp = false`) | The first person or process to open n8n can create the admin account and take it over. Today: anything on this machine; with network access: anyone who can reach it | Open http://localhost:5678 now, create the owner with a strong password, then turn on two-factor login (Settings → Personal). Script: refuse `access lan/<IP>` until the owner exists; show it in `status` |
| S2 | **High** | **Backups aren't encrypted** and include `data/config` (n8n's encryption key) | Anyone with a backup file can decrypt every saved credential — your Defender/CrowdStrike API secrets | Encrypt backups to a public key (`age` or `gpg`); the private key kept off this machine. Script: `set backup-encrypt <public key>` |
| S3 | **High** | **No scheduled backups**, and backups stay on the same disk | A disk failure or ransomware loses data and backups together; you can only restore to the last manual/automatic-before-change point | Daily backup timer with retention; copy off the machine (another host, NAS, object storage); test a restore monthly. Script: `set backup-schedule daily`, optional `backup-copy` target |
| S4 | **High** | **Disk not encrypted** (`/dev/sda1` plain btrfs) | Anyone with the VM files (host, snapshot, backup of the VM) reads all n8n data | Encrypt the VM (VMware: VM Settings → Options → Access Control → Encrypt) or the disk (LUKS) |
| S5 | Medium | Login sessions last **7 days** (`N8N_USER_MANAGEMENT_JWT_DURATION_HOURS=168`) | A stolen session cookie stays valid for a week | Shorter sessions for a security-tooling instance (e.g. 12 h). Script: `set session-hours 12` (part of the production profile) |
| S6 | Medium | Container filesystem is writable; no memory limit | A compromised workflow can modify the app inside the container; a runaway workflow can exhaust host memory | Read-only root filesystem with small in-memory `/tmp` and cache, memory limit (e.g. 2 GB), process limit 512 — **tested: n8n and Code nodes work** |
| S7 | Medium | Image pinned by **tag**, not digest | A re-published tag would be pulled silently on a re-download | Record the image digest at update time and run by digest (`n8n@sha256:…`); show it in `version` |
| S8 | Medium | n8n's **internal task-runner mode is deprecated** (logged at start) | A future n8n version will require the Code-node runner in a separate container; updates would break | Support external runners (n8n's `runners` image as a second container). Also stronger isolation of Code-node code from n8n's credentials |
| S9 | Medium | Network access over HTTP is allowed (with a warning) | Credentials cross the network in clear text if someone ignores the warning | Require `protocol https` for `access lan/<IP>` unless `--insecure` is given |
| S10 | Medium | Community nodes can be installed (verified ones, by default in 3.x) | Third-party code running inside n8n, next to your credentials | Setting to turn community packages off (`N8N_COMMUNITY_PACKAGES_ENABLED=false`) — on in the production profile |
| S11 | Medium | No single place to see the security posture | Problems like S1 go unnoticed | `n8n-manager security` command: owner set, 2FA per user, HTTPS when exposed, firewall, permissions, version, backup age/encryption, certificate, disk encryption, clock sync, plus n8n's own `n8n audit` report |
| S12 | Low | Proxy credentials (if set) are passed with `-e` | Visible to your user in `podman inspect` and briefly in the process list | Pass secrets through a private env file instead |
| S13 | Low | The private CA key sits in `config/tls/ca.key` | A copy of the folder lets someone issue certificates your machines trust (only if they installed the CA) | Fine for a lab; for production use your company's CA (`set tls-cert`) |
| S14 | Low | n8n still contacts its servers for templates and version notices | Minor information about the instance leaves the machine | Optional `privacy strict` setting turning these off |
| S15 | Low | The script itself isn't versioned or checksummed | Hard to tell which version runs, or if it was altered | Put the folder's script and docs under `git`; add `n8n-manager --version` |

## 3. Findings — ease of use

| # | Finding | Status (n8n-manager 3.1.0) |
|---|---|---|
| E1 | The menu doesn't offer newer commands | **Done** — Run · Data · Setup, 17 items, restore by number, automatic-backup submenu |
| E2 | No `--version` / changelog | **Done** — `--version`, `docs/CHANGELOG.md` |
| E3 | Long `help` output | **Done** — short overview, `help <command>` with examples, Tab completion (bash/zsh) |
| E4 | Alerts are desktop pop-ups only | **Done** — `alert-url` (ntfy, Slack, Teams, Discord, any webhook) |
| E5 | Backups miss `config/` | **Done** — settings + certificate included (not `ca.key`); restored and re-applied |
| E6 | No `uninstall` | **Done** |
| E7 | Log noise at every start (Python runner, runner-mode deprecation) | Open — `N8N_PYTHON_ENABLED=false` doesn't silence it in 3.5.6 (tested); goes away with external runners (S8). `help logs` says it's harmless |
| E8 | `status` lacks backup age / posture | **Done** for backups (last, next, schedule, alerts); posture waits for S11 |
| E9 | Folder on the Desktop | **Done** — `relocate` |
| E10 | (found while testing) n8n started from a terminal or timer job could lose its network when that ended | **Fixed** — container starts in its own systemd scope |
| E11 | (found while testing) Menu crashed on unknown terminal types | **Fixed** |

S3 (scheduled backups) is half done: automatic, but still on the same disk.

## 4. Recommended order

| Step | What | Who |
|---|---|---|
| 1 | Create the n8n owner account + two-factor login (S1) | You, before real use (test machine now) |
| 2 | `security` posture command (S11) incl. owner/2FA checks and `n8n audit` | Script |
| 3 | Scheduled, encrypted backups with an off-machine copy (S2, S3, E5) | Script + a backup destination from you |
| 4 | Read-only container, limits, shorter sessions, community nodes off, HTTPS required on the network (S5, S6, S9, S10) — in the production profile | Script |
| 5 | Encrypt the VM / disk (S4) | You (VMware) |
| 6 | Menu, `--version`, completion, uninstall, alert channel (E1–E4, E6, E8) | Script |
| 7 | External task runner, digest pinning (S7, S8) | Script, before n8n removes internal mode |

## 5. Code review — n8n-manager 3.5.0 (2026-12-12)

Script: ~3,650 lines of bash, 220 functions. Checked by hand plus targeted searches
(ShellCheck couldn't be installed here: `sudo apt install shellcheck`, then `shellcheck n8n-manager`).

### Fixed in 3.5.0

| # | Finding | Risk | Fix |
|---|---|---|---|
| C1 | Interrupting a command that stops n8n for a moment (backup, restore, move, clean, update) left n8n **stopped** and half-written files behind | n8n down until someone notices | Exit handler restarts n8n and removes temp files; tested with hang-up (closed terminal) and kill |
| C2 | Release-list and database-check pipelines could fail at random under `pipefail` (SIGPIPE) | "Unexpected error" during `update --check`, `move`, `relocate` | Rewritten so the reader consumes all input |
| C3 | No check for Linux / bash version / required tools | Confusing failures midway | Checked at start, with the install command |
| C4 | Running with `sudo` was allowed | Root-owned files in your folder; later commands fail | Refused, with the right command |
| C5 | Unexpected errors showed only a line number, sometimes twice | Hard to troubleshoot | Function + line, once, plus the `--debug` command |
| C6 | No trace mode, no per-command `--help`, no typo help | Ease of use | `--debug`, `--help`, "Did you mean" |
| C7 | No record of who changed what | Audit / accountability | `history` (secrets masked) |
| C8 | Same IP-listing pipeline copied 6 times; `seq` loops | Maintainability | One helper; `for ((…))` |
| C9 | No automated tests — most bugs this week were found by hand | Regressions | `tests/smoke.sh`: 61 checks, ~2 min, safe next to live (102 checks at 3.9.0) |

### Still open (recommendations)

| # | Item | Recommendation |
|---|---|---|
| R1 | No version control for the script | `git init` in the folder (ignore `data/`, `backups/`, `config/`, `.state/`) so every change is reviewable and revertible |
| R2 | ShellCheck not run | Install it and run it in `tests/smoke.sh --quick` |
| R3 | Mixed `[ ]` (≈580) and `[[ ]]` (≈90) tests | New code uses `[[ ]]`. A bulk rewrite adds risk for no change in behaviour — convert when touching a function |
| R4 | One 3,650-line file | Keep a single file (easy to copy, relocate, audit); it's organised in sections. Splitting into `lib/*.sh` only pays off with several maintainers |
| R5 | Not tested: real Docker, rootful Podman, automatic update rollback, cross-drive move on real hardware | Add to `tests/` on a machine that has them |
| R6 | Container hardening backlog: read-only root filesystem, memory/pids limits (tested OK), digest pinning, external task runners | See S6–S8 above |

## 6. Review — n8n-manager 3.9.0 (2026-12-15): production readiness

Script: ~5,700 lines of bash, 313 functions. Checked with `bash -n`, ShellCheck (clean at error level; 16 warnings and
34 notes left, all style: unquoted unit names, `local x=$(…)`), 97 smoke checks on Docker (all pass), a sweep of 81
setting values (a good and a bad one for every setting), the menus driven on throwaway instances, and stubbed runs for
everything that installs or removes software.

### Bugs found and fixed in this round

| # | Finding | Fix |
|---|---|---|
| B1 | Switching engines removed the running n8n before checking the new engine could run; a stray answer counted as yes | The engine is checked first (`ensure_engine_usable`); unclear answers are asked again |
| B2 | A bad network name removed the container before failing | Every setting is checked (`setting_check`) before anything changes |
| B3 | A cancelled first setup left a half-made config | Removed on exit (`WIZ_FRESH_CONFIG`) |
| B4 | The smoke test added its folder to the real registry | `N8N_MANAGER_HOMES_FILE` |
| B5 | Menu rows wrapped and garbled the screen; selection and ✔ marks off by one column | Descriptions truncated to the width; padding counts characters |
| B6 | `engine uninstall` stopped another n8n by a name that fell back to the default and hit a different container | The container name of each install is passed explicitly |
| B7 | The last setup question said "Install and start" when nothing could start (Docker group declined) | Reads "Save these settings?" |
| B8 | An unquoted search word in the menu's variable search | Quoted |
| B9 | **On a fresh folder the settings chosen in the wizard (port, access, HTTPS, backups) were silently lost**: the wizard's "delete my half-made config if cancelled" marker leaked into the `set` commands it ran, and each deleted the file it had just written | The marker now holds the wizard's own process id and only that process acts on it; smoke tests cover it |
| B10 | Setup step 1 ticked any installed engine (`✔ Podman 5.8.6`) even when it could not run n8n | Shows `ready` or `installed, but can't run n8n yet: reason`; the engine list starts on one that works |
| B11 | `engine uninstall` only warned about n8n installs n8n-manager manages | Also lists and cleanly stops n8n containers it doesn't manage yet |

### Still missing for production (in order)

| # | Item | Why it matters |
|---|---|---|
| P1 | Nothing is committed yet; the scripts are not executable in git | No history, no release to install from |
| P2 | No installer (`install.sh`/one-liner), tags or checksums | Installing means cloning and running by hand |
| P3 | No CI (ShellCheck + smoke test on each push) | New bugs are found by hand |
| P4 | Not run for real: the first-run wizard end to end, a real engine install/update/remove, Podman on a machine that can run it, a restore onto a populated instance | These paths are covered by stubs and throwaway instances only |
| P5 | Backups stay on the same disk by default; no off-machine or encrypted copy | The encryption key for credentials is inside every backup |
| P6 | Docker's published ports bypass ufw/firewalld | Documented and warned about; a `DOCKER-USER` rule could be an option |
| P7 | SQLite only (no Postgres, queue mode, reverse-proxy recipes) | Fine for one person; the limit should be stated |
| P8 | No SECURITY.md / CONTRIBUTING.md / man page; one 5,700-line file | Hygiene |

Doing everything without the script: [manual-install.md](manual-install.md).
