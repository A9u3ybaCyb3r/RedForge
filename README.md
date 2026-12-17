# n8n-manager

Runs **n8n** (Community Edition) on this machine with **Podman** or **Docker**,
and looks after its data, backups, versions and HTTPS — from a guided setup and an
arrow-key menu, so you don't need to remember commands.

```bash
./n8n-manager                 # first run: guided setup (choose Podman or Docker, settings, install); afterwards: the manager menu
./n8n-manager setup --engine docker --access local --port 5678 --yes   # same, no questions
./n8n-manager status          # is it running, where to open it, last backup, what uses space
./n8n-manager help            # every command · help <command> for details
n8n-manager completion install   # Tab completion (bash/zsh)
```

## How it behaves

- **Run it from anywhere.** It remembers every folder that manages an n8n. Typed in a folder that
  doesn't manage one, `./n8n-manager` offers to open the existing n8n (or set up a separate one),
  and commands like `status` or `backup` are handed to the n8n-manager that owns it.
- **An existing n8n comes first.** Setup finds an n8n that is already installed (any name, Docker
  or Podman) and offers to *adopt* it — same data, version, port and container network, with a
  backup first — before anything new is installed.
- **Docker and Podman are managed too.** `n8n-manager engine` shows both; `engine install`, `engine update` and `engine uninstall` look after the software itself (n8n's data is never touched, and removing the software n8n runs on needs you to type `REMOVE`).
- **You choose the engine.** One engine found: a yes/no question. Several (or you refuse it): a list
  showing which are ready, which need a fix and which would be installed. An engine that can't run
  containers on this machine is refused, with the reason and the fix.
- **Every menu says how to leave it** (`Esc` goes back, `q` cancels setup), and every setting has a
  help card with examples: `./n8n-manager set <setting>`.

## Get it on another machine

```bash
git clone git@github.com:<you>/n8n-manager.git ~/n8n-home
cd ~/n8n-home && ./n8n-manager
ln -s ~/n8n-home/n8n-manager ~/.local/bin/n8n-manager   # run it from anywhere
```

Linux only (bash ≥ 4.4): Debian, Ubuntu, Parrot, Kali, Fedora, RHEL, openSUSE, Arch.
Git holds only the script, docs and tests. Your settings, data, keys and backups
stay on each machine (`.gitignore`). Moving n8n itself: `backup` → copy → `restore`
([usage §15](docs/usage.md)).

## What's in this folder

| Path | What it is | Back it up? |
|---|---|---|
| `n8n-manager` | The script — the only thing you run | — |
| `config/n8n-manager.env` | Settings (`./n8n-manager set` to view/change) | yes |
| `config/n8n-extra.env` | Any other n8n variables — manage with `n8n-manager env` | yes (in backups) |
| `config/tls/` | HTTPS certificates; `ca.key` is secret | yes (private) |
| `data/` | Everything n8n stores: workflows, credentials, history, data tables | via `./n8n-manager backup` |
| `backups/` | Backups of `data/` and the settings (`archive/` = retired v1 files); automatic: `set backup-schedule daily` | copy them off this disk |
| `tests/smoke.sh` | Automated tests — run after changing the script (`--quick` for a 5-second check; `SMOKE_ENGINE=docker tests/smoke.sh` to test with Docker) | — |
| `docs/` | [usage.md](docs/usage.md) (user guide), [manual-install.md](docs/manual-install.md) (everything by hand, no script), [how-it-works.md](docs/how-it-works.md), [assessment.md](docs/assessment.md), [CHANGELOG.md](docs/CHANGELOG.md) | — |
| `.state/` | Lock file and cached version list — nothing to edit | no |
| `.gitignore` | Keeps `config/`, `data/`, `backups/`, `.state/` out of git | — |

Everything here is readable only by you: `data/` and `config/` hold credentials
and keys.

Outside this folder: the n8n image (Podman storage, `./n8n-manager clean images`)
the hourly check and automatic backups (`~/.config/systemd/user/n8n-manager-*`), the list of
n8n-manager folders that lets it find your n8n from anywhere (`~/.config/n8n-manager/homes`), and the
`~/.local/bin/n8n-manager` shortcut. `./n8n-manager uninstall` removes them.

## License

[MIT](LICENSE)
