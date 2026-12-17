# Doing everything by hand — n8n without the script

This guide does **everything `n8n-manager` does, using only direct commands** — no script files, no `if`/`for`
logic. Copy one command, run it, check the result, go to the next.

- Examples use **Docker**, a folder `~/n8n-home`, the container name `n8n`, port `5678` and n8n `2.35.7`.
  **Change those values** to yours. Where Podman differs, a separate **Podman** block is given.
- No `sudo` unless the command shows it. Without Docker-group permission (§2), put `sudo` in front of `docker`.
- Run commands as your normal user, in a terminal.

## Contents

| § | What | Script command it replaces |
|---|---|---|
| 1 | Check what's installed and whether it can run | setup step 1 |
| 2 | Install, update or uninstall Docker or Podman, set permissions | setup, `set engine`, `engine …` |
| 3 | Make the folders | setup step 2 |
| 4 | Start n8n (the full command) | `start` |
| 5 | Who can open n8n, ports below 1024 | `access`, `set port` |
| 6 | HTTPS with your own CA | `set protocol https`, `cert` |
| 7 | Stop, start, status, logs, start after reboot | `stop`, `restart`, `status`, `logs` |
| 8 | Change a setting | `set …` |
| 9 | Backups, automatic backups, restore | `backup`, `restore` |
| 10 | Update, with a way back | `update` |
| 11 | Disk use, cleaning, compacting | `storage`, `clean` |
| 12 | Disk alerts and phone/chat notifications | `check`, `set alert-url` |
| 13 | Extra variables, proxy, own CA, log file | `env`, `set proxy` … |
| 14 | Firewall | `access report` |
| 15 | Move the data | `move`, `organize` |
| 16 | Adopt an n8n that already exists | setup "Manage n8n" |
| 17 | A second n8n | setup "separate n8n" |
| 18 | License slot | `license` |
| 19 | Remove, reset, uninstall | `remove`, `reset`, `uninstall` |
| 20 | Switch Docker ↔ Podman | `set engine` |
| 21 | Cheat sheet | |

---

## 1. Check what's installed and whether it can run

```bash
docker --version
podman --version
docker ps -a --format '{{.Names}}  {{.Image}}  {{.Status}}'      # is an n8n already there? look for n8nio/n8n
podman ps -a --format '{{.Names}}  {{.Image}}  {{.Status}}'
```

**Can Docker run containers for you?**

```bash
docker info                      # prints server info = works. "permission denied" = §2 (docker group). "Cannot connect" = service is off
systemctl is-active docker       # must say: active
id -nG                           # the list must contain: docker (or you must use sudo)
```

**Can Podman run containers for you?** (rootless)

```bash
podman --version                 # 4.3 or newer
grep "^$USER:" /etc/subuid /etc/subgid    # both must print a line. No line = see below
podman info                      # prints info = works
```

**Why Podman needs the range:** it runs containers as you, with no root service. An image holds files owned by many
different users, and Podman needs spare user IDs (a block of 65 536) to unpack them; `/etc/subuid` and `/etc/subgid`
are where the system hands a block to each user. The IDs belong to no account on the machine and give you no extra
rights. Only root can edit those files, hence `sudo`. Without the block Podman can't pull n8n's image.

No line in `/etc/subuid` (typical error: *"cannot find UID/GID for user"*):

```bash
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER
podman system migrate
```

**Which one?** Podman runs n8n as your own user (no root service, your firewall applies to its ports). Docker is
more common but runs through a root service, its published ports bypass ufw/firewalld, and the `docker` group is
root-equivalent. Choose one whose check above works.

---

## 2. Install Docker or Podman, set permissions

### Podman

```bash
sudo apt-get update && sudo apt-get install -y podman passt uidmap       # Debian, Ubuntu, Kali, Parrot
sudo dnf install -y podman passt shadow-utils                            # Fedora, RHEL, Rocky, Alma
sudo zypper install -y podman passt                                      # openSUSE
sudo pacman -S --needed --noconfirm podman passt                         # Arch
```

Then the ID range if §1 showed none:
`sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER` and `podman system migrate`.

### Docker

```bash
sudo apt-get update && sudo apt-get install -y docker.io && sudo systemctl enable --now docker     # Debian, Ubuntu, Kali, Parrot
sudo zypper install -y docker && sudo systemctl enable --now docker                                # openSUSE
sudo pacman -S --needed --noconfirm docker && sudo systemctl enable --now docker                   # Arch
```

Fedora / RHEL / Rocky / Alma use Docker's own repository (replace `fedora` in the URL with `rhel` or `centos`):

```bash
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager addrepo --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo
sudo dnf install -y docker-ce docker-ce-cli containerd.io
sudo systemctl enable --now docker
```

(older `dnf4`: use `sudo dnf config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo`)

### Use Docker without `sudo` (optional — the docker group is root-equivalent; only on a machine you trust)

```bash
sudo usermod -aG docker $USER
newgrp docker                    # applies it to this terminal; or log out and in
docker info
```

If you skip this, put `sudo` in front of every `docker …` command in this guide. (The script's own commands need the group, because they run `docker` as you.) Podman needs no group.

### Update Docker or Podman

First check whether there is a newer version (no sudo; apt shows what the last `apt-get update` knows):

```bash
apt-cache policy podman docker.io                 # Debian, Ubuntu, Kali, Parrot — compare Installed and Candidate
dnf check-update podman docker-ce                 # Fedora, RHEL, Rocky, Alma — lists a line only if there is an update
zypper list-updates | grep -E 'podman|docker'     # openSUSE
pacman -Qu podman docker                          # Arch
```

n8n's data is in `~/n8n-home`, not in the engine, so updating the engine never touches it. Stop n8n first
(`docker stop -t 30 n8n`, Podman: `podman stop -t 30 n8n`) and start it again afterwards.

```bash
sudo apt-get update && sudo apt-get install -y --only-upgrade podman                                    # Debian, Ubuntu, Kali, Parrot — Podman
sudo apt-get update && sudo apt-get install -y --only-upgrade docker.io                                 # … Docker from the distro (Docker's own repo: docker-ce docker-ce-cli containerd.io)
sudo dnf upgrade -y podman                                                                              # Fedora, RHEL, Rocky, Alma — Podman
sudo dnf upgrade -y docker-ce docker-ce-cli containerd.io                                               # … Docker
sudo zypper --non-interactive update podman                                                             # openSUSE (Docker: docker)
sudo pacman -S --noconfirm podman                                                                       # Arch (Docker: docker)
docker --version                                                                                        # what you have now (podman --version)
docker start n8n                                                                                        # start n8n again
```

### Uninstall Docker or Podman

Do this **only when no n8n runs on it** (move it first, §20), or stop and remove that n8n container first (`docker stop -t 30 n8n && docker rm n8n`). Your n8n folder is not touched.

```bash
sudo apt-get remove -y podman                                                                           # Debian, Ubuntu, Kali, Parrot — Podman
sudo systemctl disable --now docker.socket docker.service                                               # Docker: stop the service first
sudo apt-get remove -y docker.io                                                                        # … then the packages (docker-ce docker-ce-cli containerd.io for Docker's own repo)
sudo dnf remove -y podman                                                                               # Fedora, RHEL, Rocky, Alma (Docker: docker-ce docker-ce-cli containerd.io)
sudo zypper --non-interactive remove podman                                                             # openSUSE (Docker: docker)
sudo pacman -Rs --noconfirm podman                                                                      # Arch (Docker: docker)
```

Containers, images and volumes the software stored stay on disk. To delete them **too** (cannot be undone — check
`docker ps -a` and `docker images` first):

```bash
podman system reset --force                                  # Podman: run this BEFORE removing the package
sudo rm -rf /var/lib/docker /var/lib/containerd              # Docker: run this AFTER removing the packages
sudo gpasswd -d $USER docker                                 # optional: leave the docker group
```

---

## 3. Make the folders

Everything in one folder, readable only by you:

```bash
mkdir -p ~/n8n-home/config/tls/live ~/n8n-home/data ~/n8n-home/backups
chmod 700 ~/n8n-home ~/n8n-home/config ~/n8n-home/config/tls ~/n8n-home/data ~/n8n-home/backups
```

| Folder | Holds |
|---|---|
| `data/` | everything n8n stores: workflows, **credentials**, execution history, data tables, files |
| `config/` | your extra variables (§13) and certificates (§6) |
| `backups/` | `n8n-backup_*.tar.gz` (§9) |

n8n runs as user `node` (UID 1000) inside the image and must own `data/`:

```bash
sudo chown -R 1000:1000 ~/n8n-home/data              # Docker
podman unshare chown -R 0:0 ~/n8n-home/data          # Podman (rootless)
```

(If your own user is UID 1000 — check with `id -u` — Docker's `chown` changes nothing and needs no `sudo`.)

---

## 4. Start n8n

### 4.1 Download the image (about 1.5 GB the first time)

```bash
docker pull docker.n8n.io/n8nio/n8n:2.35.7
```

No version number yet? Pull `stable`, read its number, and tag it so that number always means this release:

```bash
docker pull docker.n8n.io/n8nio/n8n:stable
docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' docker.n8n.io/n8nio/n8n:stable
docker tag docker.n8n.io/n8nio/n8n:stable docker.n8n.io/n8nio/n8n:2.35.7     # use the number printed above
```

"Docker Hub limits anonymous downloads" → wait an hour or run `docker login docker.io`. Behind a proxy:
`HTTPS_PROXY=http://proxy:8080 docker pull …`.

### 4.2 Create and start the container (Docker)

Default: this machine only, HTTP, hardened, old runs pruned, telemetry off.

```bash
docker run -d --name n8n \
  --restart unless-stopped --stop-timeout 30 \
  --cap-drop=ALL --security-opt=no-new-privileges \
  -p 127.0.0.1:5678:5678 \
  -v ~/n8n-home/data:/home/node/.n8n \
  -e TZ=Europe/Madrid -e GENERIC_TIMEZONE=Europe/Madrid \
  -e N8N_PORT=5678 -e N8N_HOST=localhost -e N8N_PROTOCOL=http \
  -e N8N_EDITOR_BASE_URL=http://localhost:5678/ -e N8N_WEBHOOK_URL=http://localhost:5678/ \
  -e N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=true -e N8N_SECURE_COOKIE=false \
  -e EXECUTIONS_DATA_PRUNE=true -e EXECUTIONS_DATA_MAX_AGE=336 \
  -e EXECUTIONS_DATA_PRUNE_MAX_COUNT=10000 -e EXECUTIONS_DATA_PRUNE_HARD_DELETE_INTERVAL=1 \
  -e N8N_DATA_TABLES_MAX_SIZE_BYTES=209715200 -e EXECUTIONS_DATA_SAVE_ON_SUCCESS=all \
  -e N8N_LOG_LEVEL=info -e N8N_LOG_FORMAT=text \
  -e N8N_DIAGNOSTICS_ENABLED=false -e N8N_PERSONALIZATION_ENABLED=false \
  docker.n8n.io/n8nio/n8n:2.35.7
```

### 4.3 The same, with Podman

Differences: restart policy `always`, and `--userns keep-id` so UID 1000 in the container is **you** on the host.

```bash
podman run -d --name n8n \
  --restart always --stop-timeout 30 \
  --cap-drop=ALL --security-opt=no-new-privileges \
  --userns keep-id:uid=1000,gid=1000 \
  -p 127.0.0.1:5678:5678 \
  -v ~/n8n-home/data:/home/node/.n8n \
  -e TZ=Europe/Madrid -e GENERIC_TIMEZONE=Europe/Madrid \
  -e N8N_PORT=5678 -e N8N_HOST=localhost -e N8N_PROTOCOL=http \
  -e N8N_EDITOR_BASE_URL=http://localhost:5678/ -e N8N_WEBHOOK_URL=http://localhost:5678/ \
  -e N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=true -e N8N_SECURE_COOKIE=false \
  -e EXECUTIONS_DATA_PRUNE=true -e EXECUTIONS_DATA_MAX_AGE=336 \
  -e EXECUTIONS_DATA_PRUNE_MAX_COUNT=10000 -e EXECUTIONS_DATA_PRUNE_HARD_DELETE_INTERVAL=1 \
  -e N8N_DATA_TABLES_MAX_SIZE_BYTES=209715200 -e EXECUTIONS_DATA_SAVE_ON_SUCCESS=all \
  -e N8N_LOG_LEVEL=info -e N8N_LOG_FORMAT=text \
  -e N8N_DIAGNOSTICS_ENABLED=false -e N8N_PERSONALIZATION_ENABLED=false \
  docker.n8n.io/n8nio/n8n:2.35.7
```

**SELinux** (Fedora, RHEL, Rocky): add `:Z` to every `-v` value, e.g. `-v ~/n8n-home/data:/home/node/.n8n:Z`.
**n8n older than 2.0:** the variable `N8N_WEBHOOK_URL` is called `WEBHOOK_URL`.

| Part | Meaning |
|---|---|
| `--restart …`, `--stop-timeout 30` | start again after a reboot; on stop, give running workflows up to 30 s |
| `--cap-drop=ALL`, `no-new-privileges` | n8n needs no extra Linux powers; nothing inside may gain any |
| `-p 127.0.0.1:5678:5678` | published only on this machine (§5) |
| `-v …/data:/home/node/.n8n` | **all** your data, kept outside the container |
| `N8N_HOST`, `PROTOCOL`, `EDITOR_BASE_URL`, `WEBHOOK_URL` | the address n8n puts in links, e-mails, webhooks |
| `N8N_SECURE_COOKIE=false` | plain HTTP can't use secure cookies; with HTTPS use `true` |
| `EXECUTIONS_DATA_*` | delete runs older than 14 days (336 h) or beyond 10 000; purge every minute |
| `N8N_DATA_TABLES_MAX_SIZE_BYTES` | 200 MB for all data tables |
| `N8N_DIAGNOSTICS_ENABLED=false` … | no usage data sent to n8n |

### 4.4 Optional extra settings (add as more `-e` / options before the image name)

| Want | Add |
|---|---|
| Stop a run after 300 s (max 3600 s) | `-e EXECUTIONS_TIMEOUT=300 -e EXECUTIONS_TIMEOUT_MAX=3600` |
| At most 10 runs at once | `-e N8N_CONCURRENCY_PRODUCTION_LIMIT=10` |
| Turn the REST API off | `-e N8N_PUBLIC_API_DISABLED=true` |
| Block workflows from calling private addresses | `-e N8N_SSRF_PROTECTION_ENABLED=true` |
| Keep data only of failed runs | change to `-e EXECUTIONS_DATA_SAVE_ON_SUCCESS=none` |
| JSON logs | change to `-e N8N_LOG_FORMAT=json` |
| Behind a reverse proxy or tunnel | `-e N8N_PROXY_HOPS=1`, and set `N8N_HOST`, `N8N_EDITOR_BASE_URL`, `N8N_WEBHOOK_URL` to the public address |
| Join a container network | `--network NAME` (create it once: `docker network create NAME`) |

### 4.5 Is it up?

```bash
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:5678/healthz     # 200 = ready (first start: up to ~2 minutes)
docker logs --tail 25 n8n                                                     # if it isn't
```

Open **http://localhost:5678** and create the owner account.

---

## 5. Who can open n8n

Only the `-p` option decides (plus your firewall, §14). Change it by recreating the container (§8).

| Want | `-p` option(s) |
|---|---|
| This machine only (safest) | `-p 127.0.0.1:5678:5678` |
| Also by this machine's name (Debian maps it to 127.0.1.1) | add `-p 127.0.1.1:5678:5678` (find it: `getent ahostsv4 $(hostname)`) |
| One network address only | `-p 127.0.0.1:5678:5678 -p 192.168.1.50:5678:5678` (addresses: `ip -4 -o addr show scope global`) |
| Every network interface | `-p 0.0.0.0:5678:5678` |

Before exposing n8n to a network: HTTPS (§6), **create the owner account first** (whoever opens a fresh n8n first
becomes admin), and a firewall (§14). Is the port free? `ss -Hltn "sport = :5678"` prints nothing when free.

**Port below 1024** (e.g. 443, so the address needs no `:5678`). Docker can publish it as is
(`-p 127.0.0.1:443:5678`). Rootless Podman needs this first (allows ports ≥ 443 for every user on the machine):

```bash
echo 'net.ipv4.ip_unprivileged_port_start=443' | sudo tee /etc/sysctl.d/90-n8n-manager.conf
sudo sysctl -w net.ipv4.ip_unprivileged_port_start=443
```

(n8n still listens on 5678 inside; `N8N_PORT` stays `5678`.) Undo:
`sudo rm /etc/sysctl.d/90-n8n-manager.conf` and `sudo sysctl -w net.ipv4.ip_unprivileged_port_start=1024`.

---

## 6. HTTPS with your own CA

n8n serves TLS itself from a certificate and key. Your browser warns once until it trusts your CA (or use your
company's or Let's Encrypt files: skip 6.1–6.2, put them in `~/n8n-home/config/tls/live/` as `cert.pem` and `key.pem`).

### 6.1 The CA (valid 5 years)

```bash
cd ~/n8n-home/config/tls
openssl req -x509 -new -nodes -newkey ec -pkeyopt ec_paramgen_curve:P-256 -sha256 -days 1825 -keyout ca.key -out ca.crt -subj "/O=n8n-manager/CN=n8n CA" -addext "basicConstraints=critical,CA:TRUE,pathlen:0" -addext "keyUsage=critical,keyCertSign,cRLSign" -addext "subjectKeyIdentifier=hash"
chmod 600 ca.key
chmod 644 ca.crt
```

`ca.crt` is public. **Never copy `ca.key`** — it can create certificates your machines would trust.

### 6.2 The server certificate (valid 397 days)

Put **every name and address** people will type in `subjectAltName` (edit the list):

```bash
printf '%s\n' "basicConstraints=critical,CA:FALSE" "keyUsage=critical,digitalSignature" "extendedKeyUsage=serverAuth" "subjectAltName=DNS:myhost,DNS:myhost.lan,DNS:localhost,IP:127.0.0.1,IP:192.168.1.50" "subjectKeyIdentifier=hash" "authorityKeyIdentifier=keyid" > ext.cnf
openssl req -new -nodes -newkey ec -pkeyopt ec_paramgen_curve:P-256 -sha256 -keyout live/key.pem -out req.csr -subj "/O=n8n-manager/CN=myhost"
openssl x509 -req -in req.csr -CA ca.crt -CAkey ca.key -set_serial "0x$(openssl rand -hex 16)" -days 397 -sha256 -extfile ext.cnf -out live/cert.pem
rm req.csr ext.cnf
chmod 644 live/cert.pem
chmod 600 live/key.pem
sudo chown 1000:1000 live/cert.pem live/key.pem        # Docker: n8n (UID 1000) must be able to read the key
```

Check it:

```bash
openssl verify -CAfile ca.crt live/cert.pem                      # → live/cert.pem: OK
openssl x509 -in live/cert.pem -noout -checkhost myhost          # → Hostname myhost does match certificate
openssl x509 -in live/cert.pem -noout -enddate                   # when it expires
openssl x509 -in live/cert.pem -noout -checkend 0                # "will not expire" = valid now
openssl x509 -in live/cert.pem -noout -pubkey | sha256sum        # these two lines must be identical
openssl pkey -in live/key.pem -pubout | sha256sum
```

(a key with a password is not accepted by n8n — make it without one, as above.)

### 6.3 Run n8n with it

Recreate the container (§8) with these changed/added options (the rest as in §4.2):

```
  -v ~/n8n-home/config/tls/live:/opt/n8n-manager/tls:ro
  -e N8N_SSL_CERT=/opt/n8n-manager/tls/cert.pem -e N8N_SSL_KEY=/opt/n8n-manager/tls/key.pem
  -e N8N_PROTOCOL=https -e N8N_SECURE_COOKIE=true
  -e N8N_EDITOR_BASE_URL=https://myhost:5678/ -e N8N_WEBHOOK_URL=https://myhost:5678/
```

(SELinux: `:ro,Z`.) Open `https://myhost:5678`. Old `http://` bookmarks, webhook URLs and OAuth redirect URLs
registered elsewhere stop working — update them.

### 6.4 Remove the browser warning (only on your own machines)

```bash
sudo cp ca.crt /usr/local/share/ca-certificates/n8n-manager-ca.crt && sudo update-ca-certificates            # Debian, Ubuntu, Kali, Parrot
sudo cp ca.crt /etc/pki/ca-trust/source/anchors/n8n-manager-ca.crt && sudo update-ca-trust                  # RHEL, Fedora, Rocky
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.crt                 # macOS
```

Firefox has its own store: Settings → Privacy & Security → Certificates → View Certificates → Authorities → Import.
Microsoft and other cloud services never trust a private CA — for their webhooks use a public address.

### 6.5 Renew and go back to HTTP

* Renew **before 30 days remain**: repeat 6.2 (the CA stays), then recreate the container (§8).
* Back to HTTP: recreate with the §4.2 options (no TLS mount, `N8N_PROTOCOL=http`, `N8N_SECURE_COOKIE=false`, `http://` URLs).

---

## 7. Stop, start, status, logs, start after reboot

```bash
docker stop -t 30 n8n           # lets running workflows finish (up to 30 s)
docker start n8n
docker restart n8n              # same settings; for NEW settings see §8
docker ps -a --filter name=n8n
docker logs -f n8n              # Ctrl+C stops following; use --tail 100 for the last lines
docker port n8n                 # what is published, and on which addresses
docker inspect --format '{{.Config.Image}} {{.State.Status}}' n8n
du -sh ~/n8n-home/data          # size of the data
```

Which n8n version runs:

```bash
docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.version"}}' docker.n8n.io/n8nio/n8n:2.35.7
```

### After a reboot

**Docker:** `--restart unless-stopped` is enough while the service is enabled (`sudo systemctl enable docker`). A
container you stopped by hand stays stopped.

**Podman** has no service of its own. Two commands make it come back:

```bash
sudo loginctl enable-linger $USER                       # keeps your user's services running without a login
systemctl --user enable --now podman-restart.service    # starts every container whose policy is "always"
```

That service starts only `always` containers, so "keep it stopped" and "start again" are:

```bash
podman stop n8n && podman update --restart no n8n
podman update --restart always n8n && podman start n8n
```

Podman's helper processes live in the control group of whatever started the container; started from a terminal
they can die with it. Start it in its own scope instead:

```bash
systemd-run --user --scope --collect --quiet --description="n8n: podman start" -- podman start n8n
```

---

## 8. Change a setting

Settings are options of the `run` command, so a new value means: stop, remove, run again with the change.
**Your data is in `~/n8n-home/data`, outside the container, so nothing is lost.**

```bash
docker stop -t 30 n8n
docker rm n8n
```

Then repeat the `docker run …` command of §4.2 with the changed option. Tip: keep your full command in a text file
(any name, e.g. `~/n8n-home/config/run-command.txt`) so you can edit and paste it again.

---

## 9. Backups, automatic backups, restore

A backup is one `.tar.gz` of `data/` (workflows, **credentials**, history…). Stop n8n while copying so the database
is consistent (a few seconds). The encryption key for credentials is the file `data/config`, so it is inside the
archive — keep backups where only you can read them, and **copy them off this disk** (a backup on the same disk
as the data is not a safety net).

### 9.1 Make a backup

```bash
docker stop -t 30 n8n
sudo tar -czf ~/n8n-home/backups/n8n-backup_$(date +%Y-%m-%d_%H%M%S)_manual.tar.gz -C ~/n8n-home/data .
docker start n8n
```

(Podman: no `sudo`. If your user is UID 1000 with Docker, `sudo` isn't needed either.)

Check the newest one and lock it down:

```bash
tar -tzf $(ls -1t ~/n8n-home/backups/n8n-backup_*.tar.gz | head -1) > /dev/null && echo "archive is readable"
chmod 600 ~/n8n-home/backups/n8n-backup_*.tar.gz
```

Keep only the newest 7:

```bash
ls -1t ~/n8n-home/backups/n8n-backup_*.tar.gz | tail -n +8 | xargs -r rm --
```

Copy off this machine: `scp ~/n8n-home/backups/n8n-backup_*.tar.gz user@other-host:/backups/` or `rsync -a ~/n8n-home/backups/ user@other-host:/backups/`.

### 9.2 Automatic daily backup (cron lines)

```bash
crontab -e
```

Add these two lines (daily at 03:00 backup; 03:30 keep 7). In cron `%` must be written `\%`:

```
0 3 * * * docker stop -t 30 n8n; tar -czf $HOME/n8n-home/backups/n8n-backup_$(date +\%Y-\%m-\%d)_daily.tar.gz -C $HOME/n8n-home/data .; docker start n8n
30 3 * * * ls -1t $HOME/n8n-home/backups/n8n-backup_*.tar.gz | tail -n +8 | xargs -r rm --
```

Weekly instead (Sundays): change the first `* * *` to `* * 0`. Look at what is scheduled: `crontab -l`. Turn off:
`crontab -e` and delete the lines. (Docker with a data folder owned by another UID than yours: put the lines in
`sudo crontab -e` instead and write the full path instead of `$HOME`.)

### 9.3 Restore a backup

Replaces the current data. Do these in order.

```bash
tar -tzf ~/n8n-home/backups/n8n-backup_2026-12-14_031500_daily.tar.gz > /dev/null && echo readable            # 1. readable?
tar -tzf ~/n8n-home/backups/n8n-backup_2026-12-14_031500_daily.tar.gz | grep -E '^/|\.\.' ; echo "(nothing above = safe paths)"
tar -tzf ~/n8n-home/backups/n8n-backup_2026-12-14_031500_daily.tar.gz | grep -E 'database.sqlite|config$'      # must list something
docker stop -t 30 n8n                                                                                          # 2. stop
sudo tar -czf ~/n8n-home/backups/n8n-backup_before-restore.tar.gz -C ~/n8n-home/data .                         # 3. save what is there now
mkdir ~/n8n-home/.n8n-data.restoring                                                                           # 4. unpack NEXT to the data
sudo tar -xzf ~/n8n-home/backups/n8n-backup_2026-12-14_031500_daily.tar.gz -C ~/n8n-home/.n8n-data.restoring
mv ~/n8n-home/data ~/n8n-home/.n8n-data.old                                                                    # 5. swap
mv ~/n8n-home/.n8n-data.restoring ~/n8n-home/data
sudo chown -R 1000:1000 ~/n8n-home/data                                                                        # Podman: podman unshare chown -R 0:0 ~/n8n-home/data
docker start n8n                                                                                               # 6. start
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:5678/healthz                                       # 200 after ~20 s
sudo rm -rf ~/n8n-home/.n8n-data.old                                                                           # 7. only when satisfied
```

---

## 10. Update, with a way back

### 10.1 What is available

```bash
curl -fsSL https://api.github.com/repos/n8n-io/n8n/releases/latest | grep -oE '"tag_name": *"n8n@[0-9.]+"'     # current stable
curl -fsSL "https://api.github.com/repos/n8n-io/n8n/releases?per_page=30" | grep -oE '"tag_name": *"n8n@[0-9.]+"|"prerelease": *(true|false)'
```

Rules (the script enforces them; by hand it's on you):

* **Go up one major version at a time** (1.x → 2.x → 3.x).
* Before a major move, update to the **latest of your current major first**, then open n8n → *Settings → Migration Report*,
  fix what it lists, and read n8n's "Breaking changes" page.
* **A database can't go back to an older n8n.** Going back = restoring a backup taken before the update (§9.3).

### 10.2 Update (from 2.35.7 to 2.50.11 as example)

```bash
docker pull docker.n8n.io/n8nio/n8n:2.50.11                       # download first; nothing changes yet
docker stop -t 30 n8n                                             # backup, named with the OLD version
sudo tar -czf ~/n8n-home/backups/n8n-backup_$(date +%Y-%m-%d_%H%M%S)_before-update-2.35.7.tar.gz -C ~/n8n-home/data .
docker rm n8n
```

Run the `docker run …` of §4.2 again with the image **`…/n8n:2.50.11`**, then:

```bash
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:5678/healthz      # 200 = updated
```

The old image `…/n8n:2.35.7` stays on disk for a rollback.

### 10.3 The new version doesn't start: roll back

The new version may already have changed the database, so put the **data back as it was** too:

```bash
docker rm -f n8n
mkdir ~/n8n-home/.n8n-data.restoring
sudo tar -xzf ~/n8n-home/backups/n8n-backup_…_before-update-2.35.7.tar.gz -C ~/n8n-home/.n8n-data.restoring
sudo rm -rf ~/n8n-home/data
mv ~/n8n-home/.n8n-data.restoring ~/n8n-home/data
```

Run the `docker run …` of §4.2 again with the old image `…/n8n:2.35.7`. Later free the old image: §11.4.

---

## 11. Disk use, cleaning, compacting

n8n keeps almost everything in **one file**, `data/database.sqlite`. Install the viewer: `sudo apt install sqlite3`
(or your distro's package). Read with `-readonly`; stop n8n before changing anything.

### 11.1 What uses space

```bash
du -sh ~/n8n-home/data ~/n8n-home/backups
ls -lh ~/n8n-home/data/database.sqlite*
df -h ~/n8n-home
docker system df
sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT m.tbl_name, SUM(d.pgsize) FROM dbstat d JOIN sqlite_master m ON m.name=d.name GROUP BY m.tbl_name ORDER BY 2 DESC LIMIT 10;"
sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT count(*) FROM execution_entity;"
sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT count(*) FROM workflow_entity; SELECT count(*) FROM credentials_entity;"
du -sh ~/n8n-home/data/storage
```

### 11.2 Delete old runs now

n8n already deletes old runs itself (§4.2). To delete more **now**: stop n8n, back up (§9.1), mark the rows deleted
two hours ago (n8n's purge waits one hour after marking), start n8n.

```bash
docker stop -t 30 n8n
sqlite3 ~/n8n-home/data/database.sqlite "UPDATE execution_entity SET deletedAt = strftime('%Y-%m-%d %H:%M:%f','now','-2 hours') WHERE deletedAt IS NULL AND stoppedAt IS NOT NULL AND status NOT IN ('new','running','waiting') AND stoppedAt < strftime('%Y-%m-%d %H:%M:%f','now','-30 days') AND id NOT IN (SELECT executionId FROM execution_annotations);"
docker start n8n
sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT count(*) FROM execution_entity WHERE deletedAt IS NOT NULL;"      # → 0 when n8n has finished (a minute or so)
```

(30 days here; annotated runs are kept. To delete all finished runs, remove the `stoppedAt < …` and `id NOT IN …` conditions.)

### 11.3 Give the space back to the disk

Deleting rows doesn't shrink the file. You need about the database's size in free space, and n8n stopped:

```bash
docker stop -t 30 n8n
sqlite3 ~/n8n-home/data/database.sqlite "PRAGMA wal_checkpoint(TRUNCATE); VACUUM;"
docker start n8n
```

### 11.4 Old images and backups

```bash
docker images docker.n8n.io/n8nio/n8n          # versions on disk, ~1.5 GB each
docker rmi docker.n8n.io/n8nio/n8n:2.35.7      # remove one you no longer need (not the running one)
ls -1t ~/n8n-home/backups/n8n-backup_*.tar.gz | tail -n +8 | xargs -r rm --
```

---

## 12. Disk alerts and notifications

**Look now:** `df -h ~/n8n-home` (the `Use%` column).

**Hourly check, one cron line** (`crontab -e`). Warns on the desktop and in the system log when the disk is more than
90 % full:

```
0 * * * * [ "$(df --output=pcent $HOME/n8n-home | tail -1 | tr -dc 0-9)" -gt 90 ] && { logger -t n8n "disk almost full"; notify-send -u critical "n8n: disk almost full" "Free space: $(df -h --output=avail $HOME/n8n-home | tail -1)"; }
```

**Send an alert to a phone or chat** (add one of these after the check in the same cron line, or run it by hand to test):

```bash
curl -fsS -H "Title: n8n: disk almost full" -H "Tags: n8n" --data-binary "Only 8% free on $(hostname)" https://ntfy.sh/my-n8n-alerts
curl -fsS -H 'Content-Type: application/json' -d '{"content":"**n8n: disk almost full** — 8% free"}' "https://discord.com/api/webhooks/…"
curl -fsS -H 'Content-Type: application/json' -d '{"text":"n8n: disk almost full — 8% free"}' "https://hooks.slack.com/services/…"
```

**A newer Docker or Podman** (one more cron line, hourly; apt only knows what the last `apt-get update` fetched, which Debian-family systems do by themselves daily):

```
0 * * * * apt-cache policy docker.io podman | awk '/Installed:/{i=$2} /Candidate:/{if ($2 != i) print "engine update available:", $2}' | logger -t n8n
```

**Certificate expiring** (prints a line when under 30 days remain):

```bash
openssl x509 -in ~/n8n-home/config/tls/live/cert.pem -noout -checkend 2592000 || echo "certificate expires within 30 days"
```

---

## 13. Extra variables, proxy, own CA, log file

All are more options in the `run` command (§8 to apply).

**Any other n8n variable** from a private file:

```bash
touch ~/n8n-home/config/n8n-extra.env && chmod 600 ~/n8n-home/config/n8n-extra.env
echo 'N8N_METRICS=true' >> ~/n8n-home/config/n8n-extra.env
```

then add `--env-file ~/n8n-home/config/n8n-extra.env` to the `run` command. A `-e` option on the command line wins over
the file. **Never put `N8N_ENCRYPTION_KEY` there on an instance that already has data** — it must match the key in
`data/config` or stored credentials stop working. See what the container really uses: `docker exec n8n env | sort`.

**Outbound proxy:**

```
-e HTTP_PROXY=http://proxy.corp:8080 -e HTTPS_PROXY=http://proxy.corp:8080 -e NO_PROXY=localhost,127.0.0.1,.corp.local
```

**Trust your organization's CA** (TLS inspection) — a PEM file with `BEGIN CERTIFICATE`:

```
-v /path/to/company-ca.pem:/opt/n8n-manager/ca.pem:ro -e NODE_EXTRA_CA_CERTS=/opt/n8n-manager/ca.pem
```

**Write the log to a file** (for a SIEM; 16 MB per file, five kept) — create the folder first:

```bash
mkdir ~/n8n-home/data/logs
sudo chown 1000:1000 ~/n8n-home/data/logs
```

```
-e N8N_LOG_OUTPUT=console,file -e N8N_LOG_FILE_LOCATION=/home/node/.n8n/logs/n8n.log -e N8N_LOG_FILE_SIZE_MAX=16 -e N8N_LOG_FILE_COUNT_MAX=5
```

---

## 14. Firewall

Who can reach n8n now?

```bash
ss -Hltn "sport = :5678"          # 127.0.0.1:5678 = this machine only; 0.0.0.0:5678 = every interface
docker port n8n
sudo ufw status
sudo firewall-cmd --list-all
```

Allow the port only from your own network (keeps SSH open):

```bash
sudo ufw allow ssh && sudo ufw allow from 192.168.1.0/24 to any port 5678 proto tcp && sudo ufw enable        # Debian, Ubuntu, Kali, Parrot
sudo firewall-cmd --permanent --add-rich-rule='rule family=ipv4 source address=192.168.1.0/24 port port=5678 protocol=tcp accept' && sudo firewall-cmd --reload     # Fedora, RHEL
```

**Docker caveat:** ports Docker publishes are inserted ahead of ufw/firewalld, so those rules do **not** apply to
them. Either publish on one address only (§5), use Podman, or drop the rest in Docker's own chain:

```bash
sudo iptables -I DOCKER-USER -p tcp --dport 5678 ! -s 192.168.1.0/24 -j DROP
```

Before exposing n8n, check that the owner account exists (`true`) and turn on MFA in n8n's settings:

```bash
sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT value FROM settings WHERE key='userManagement.isInstanceOwnerSetUp';"
```

---

## 15. Move the data to another drive or folder

The new place must be a **local Linux filesystem** (ext4, xfs, btrfs) — not FAT/NTFS, tmpfs or a network share — and
its path must not contain `:` or `,`. Check: `stat -f -c %T /mnt/bigdisk`.

```bash
sudo mkdir -p /mnt/bigdisk/n8n-data && sudo chown $USER: /mnt/bigdisk/n8n-data     # once, if you can't write there
docker stop -t 30 n8n
# back up first (§9.1)
cp -a ~/n8n-home/data/. /mnt/bigdisk/n8n-data/                                       # copy; the original stays for now
sqlite3 -batch -readonly /mnt/bigdisk/n8n-data/database.sqlite 'PRAGMA quick_check;'   # must print: ok
docker rm n8n
```

Run the `docker run …` of §4.2 again with `-v /mnt/bigdisk/n8n-data:/home/node/.n8n`, check `/healthz` (§4.5), and only
when you are happy rename the old folder: `mv ~/n8n-home/data ~/n8n-home/data.old-delete-later`.

* Check the drive is mounted (`ls /mnt/bigdisk/n8n-data/database.sqlite`) **before** every start: an unmounted drive
  would give n8n an empty folder, which looks as if all workflows are gone.
* Backups on another drive than the data are safer: `mv ~/n8n-home/backups/*.tar.gz /other/disk/backups/`.
* **Gather a loose old install into one folder** (same drive = instant rename, nothing copied; n8n stopped):
  `mv ~/old/n8n-data/. ~/n8n-home/data/` and `mv ~/old/n8n-tls/. ~/n8n-home/config/tls/`.
* **Move the whole folder:** stop n8n, `mv ~/n8n-home /new/place/n8n-home`, remove the container, run §4.2 with the new
  `-v` paths, and fix the paths in your cron lines (§9.2, §12).

---

## 16. Adopt an n8n that already exists

Goal: manage it your way **without losing anything**. First read the facts of the running container:

```bash
docker inspect n8n --format '{{.Config.Image}}'                                              # image and version
docker inspect n8n --format '{{range .Mounts}}{{.Type}} {{.Source}} -> {{.Destination}}{{"\n"}}{{end}}'    # its DATA (… -> /home/node/.n8n)
docker inspect n8n --format '{{json .HostConfig.PortBindings}}'                              # port and addresses
docker inspect n8n --format '{{.HostConfig.NetworkMode}}'                                    # its network
docker inspect n8n --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -E '^(TZ|N8N_|EXECUTIONS_|WEBHOOK)'    # its variables
```

Then:

1. Save the old setup and a copy of the data: `docker inspect n8n > ~/n8n-container-before.json` and a backup (§9.1).
2. **Data in a Docker volume** (`Type` says `volume`, not `bind`)? Copy it into a folder first:
   `docker run --rm -v VOLUMENAME:/from -v ~/n8n-home/data:/to alpine cp -a /from/. /to/`.
3. Keep the **same data folder**, **version** (use the image tag it runs), **port**, **timezone** and **network**.
   If other containers reach n8n by name, join the same network (`--network NAME`) or they can no longer find it.
4. Variables set on the old container are not carried over automatically: copy the ones n8n really needs into
   `n8n-extra.env` (§13). Keep `N8N_ENCRYPTION_KEY` if it was set that way.
5. Stop and remove the old container (`docker stop -t 30 n8n` then `docker rm n8n`), run §4.2 with the same mount.
6. Check nothing was lost:

```bash
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:5678/healthz
sqlite3 -readonly ~/n8n-home/data/database.sqlite "SELECT count(*) FROM workflow_entity; SELECT count(*) FROM credentials_entity; PRAGMA quick_check;"
```

Same workflow count, same credential count, `ok` — and the encryption key file must match the old one
(`cmp ~/old-data/config ~/n8n-home/data/config` prints nothing).

---

## 17. A second n8n

Everything is separate: **container name, data folder, port**:

```bash
mkdir -p ~/n8n-home-2/data ~/n8n-home-2/backups ~/n8n-home-2/config/tls/live
docker ps -a --format '{{.Names}}'                  # the name must not exist yet
ss -Hltn "sport = :5679"                            # the port must be free (prints nothing)
```

Then §3 (permissions) and §4.2 with `--name n8n-2`, `-p 127.0.0.1:5679:5678` (inside the container n8n stays on `5678`;
use `5679` in the `N8N_EDITOR_BASE_URL` / `N8N_WEBHOOK_URL` values) and `-v ~/n8n-home-2/data:/home/node/.n8n`. Cron
lines (§9.2, §12) need the new names. **Never share one data folder between two containers** — two n8n processes
writing one SQLite file corrupt it.

---

## 18. License slot

If you activated a license key on this n8n, release it **before** deleting the instance (activations are limited).
n8n must be running:

```bash
docker exec -u node n8n n8n license:info        # is it valid, which plan
docker exec -u node n8n n8n license:clear       # releases the activation
```

---

## 19. Remove, reset, uninstall

**Remove only the container** (data stays; §4.2 brings n8n back):

```bash
docker stop -t 30 n8n
docker rm n8n
```

**Remove the cron lines:** `crontab -e` and delete the n8n lines.

**Remove the images** (about 1.5 GB each):

```bash
docker images docker.n8n.io/n8nio/n8n
docker rmi docker.n8n.io/n8nio/n8n:2.35.7
```

**Remove the low-port setting** (§5), if you made it:
`sudo rm /etc/sysctl.d/90-n8n-manager.conf` and `sudo sysctl -w net.ipv4.ip_unprivileged_port_start=1024`.

**Reset** = a fresh, empty n8n with the same settings. Back up first (§9.1), then:

```bash
docker stop -t 30 n8n
docker rm n8n
sudo find ~/n8n-home/data -mindepth 1 -delete
```

and run §4.2 again.

**Delete everything** — all workflows, credentials, history. Release the license (§18) and make a final backup
**outside** the folder first:

```bash
sudo tar -czf ~/n8n-final-backup.tar.gz -C ~/n8n-home/data .
chmod 600 ~/n8n-final-backup.tar.gz
sudo rm -rf ~/n8n-home
```

---

## 20. Switch between Docker and Podman

Data and settings don't change, only the program that runs the container. Make sure the other one can run containers
(§1) **before** you touch the running n8n:

```bash
podman info                                          # works? (§1)
podman pull docker.n8n.io/n8nio/n8n:2.35.7           # it has its own image store
# back up (§9.1)
docker stop -t 30 n8n
docker rm n8n
podman unshare chown -R 0:0 ~/n8n-home/data          # fix ownership for Podman (§3)
```

Run the Podman command of §4.3. Going the other way: `podman stop -t 30 n8n`, `podman rm n8n`,
`sudo chown -R 1000:1000 ~/n8n-home/data`, then §4.2. If the new engine fails, run the old command again — the data
folder was never deleted.

---

## 21. Cheat sheet

| Script command | By hand |
|---|---|
| `start` | §4.1 pull, §4.2 run, §4.5 check |
| `stop` / `restart` | §7 |
| `status` / `logs` | §7, §11.1 |
| `set port / access / protocol / …` | change the option, §8 |
| `set profile production` | §4.4 options + §9.2 + §12 |
| `backup` / `restore` | §9.1 / §9.3 |
| `set backup-schedule` | §9.2 |
| `update` | §10 |
| `cert` / `set protocol https` | §6 |
| `storage` / `clean …` | §11 |
| `check` / `set disk-alert` / `set alert-url` | §12 |
| `env …` / `set proxy` / `set ca-cert` / `set log-file` | §13 |
| `access` / `access report` | §5, §14 |
| `move` / `organize` | §15 |
| setup (adopt) / setup (separate n8n) | §16 / §17 |
| `license` | §18 |
| `uninstall` / `remove` / `reset` | §19 |
| `set engine` | §20 |
| `engine install` / `engine update` / `engine uninstall` | §2 |

> **What the script adds on top:** it makes the checks before changing anything, refuses values that can't work
> (a missing network, a taken port, an engine that can't run), recreates the container only when a setting changed,
> backs up before every risky step and rolls back by itself. By hand, those checks are yours.
