# Change the username and hostname by hand

What RedForge's **Identity** screen (menu **SETUP → Identity — your username + hostname**, or
`./redforge identity`) does, as plain commands:

- [Change username + hostname](#change-username--hostname-3-stages) — the full flow (stages 1–3).
- [Change username only](#change-username-only) — the same three stages without the hostname.
- [Change hostname only](#change-hostname-only) — no account changes.

**Before you start: take a VM snapshot.** On bare metal, make a backup (or a Timeshift snapshot)
first — there's no undo button for account changes.

In the examples below, replace:

| Placeholder    | Meaning                                   | Example        |
|----------------|-------------------------------------------|----------------|
| `kali`         | the default account you're renaming       | `kali` / `parrot` |
| `NEWUSER`      | your new username                         | `a9u3ybacyb3r` |
| `TEMPADMIN`    | a temporary admin account                 | `temp_admin`   |
| `NEWHOST`      | the new hostname                          | `SithStalker`  |

Usernames: lowercase letters, digits, `_` and `-`, starting with a letter or `_`, at most 32
characters. Hostnames: letters, digits and hyphens, not starting or ending with a hyphen.

## Why three stages?

Linux can't rename the account you're logged in as. So you create a temporary admin, log in as it,
rename the default account, log back in under the new name and delete the temporary admin.

It's a **rename** (`usermod -l`), not a new account: you keep the same UID and GID, every group
(`sudo`, `wireshark`, `docker`, …), every file in your home, your login shell and your `~/.zshrc`.

---

## Change username + hostname (3 stages)

### Stage 1 — as `kali`: set the hostname and create a temporary admin

**1a. Set the hostname.** `/etc/hosts` is updated **first**: if the hostname changed first, the
next `sudo` would complain *"unable to resolve host NEWHOST"*.

```bash
sudo cp -n /etc/hosts /etc/hosts.redforge.bak          # backup (only the first time)
if grep -q '^127\.0\.1\.1' /etc/hosts; then
  sudo sed -i "s/^127\.0\.1\.1.*/127.0.1.1\tNEWHOST/" /etc/hosts
else
  printf '127.0.1.1\tNEWHOST\n' | sudo tee -a /etc/hosts
fi
sudo hostnamectl set-hostname NEWHOST
```

No systemd / `hostnamectl` fails? Do it directly:

```bash
echo NEWHOST | sudo tee /etc/hostname
sudo hostname NEWHOST
```

Check:

```bash
hostname; cat /etc/hostname; grep 127.0.1.1 /etc/hosts
```

**1b. Create the temporary admin** (home folder, bash, member of `sudo`) and give it a password:

```bash
sudo useradd -m -s /bin/bash -G sudo TEMPADMIN
sudo passwd TEMPADMIN                  # at least 8 characters
id TEMPADMIN                           # groups should include sudo
```

**1c. Log out** of the desktop (or close the SSH session) and **log in as `TEMPADMIN`**.

### Stage 2 — as `TEMPADMIN`: rename `kali` to `NEWUSER`

**2a. Check nothing still points at the old name.** Auto-login and sudoers rules that name `kali`
silently break after the rename:

```bash
grep -rsE "autologin-user=kali\b|^AutomaticLogin *= *kali\b|^User=kali\b" /etc/lightdm /etc/gdm3 /etc/sddm.conf /etc/sddm.conf.d
grep -rlsw kali /etc/sudoers.d
```

If either prints something, edit that file to say `NEWUSER` after the rename (for sudoers files
use `sudo visudo -f <file>`).

**2b. Make sure `NEWUSER` and `/home/NEWUSER` don't exist yet:**

```bash
id NEWUSER          # must say "no such user"
ls -d /home/NEWUSER # must say "No such file or directory"
```

**2c. Rename.** First end any leftover `kali` processes (the desktop session you logged out of may
still have some), then rename the login, move the home folder and rename the primary group:

```bash
sudo pkill -u kali; sleep 1
sudo usermod -l NEWUSER kali                  # rename the login
sudo usermod -m -d /home/NEWUSER NEWUSER      # move /home/kali → /home/NEWUSER
sudo groupmod -n NEWUSER kali                 # rename the primary group
```

Check:

```bash
id NEWUSER                      # same uid as kali had (usually 1000), same groups
ls -ld /home/NEWUSER            # owned by NEWUSER
getent passwd NEWUSER           # home /home/NEWUSER, shell unchanged
```

**2d. Log out** and **log in as `NEWUSER`** — the password is the one `kali` had.

### Stage 3 — as `NEWUSER`: remove the temporary admin and set your password

```bash
sudo userdel -r TEMPADMIN       # deletes the account and its home folder
passwd                          # set your own password
id; hostname
```

**Fix settings that still point at `/home/kali`.** The home folder moved, but some settings files
spell out the old path — for example QTerminal's bookmarks file (that's the *"Cannot write bookmarks
to /home/kali/…"* warning), a `PATH` line in `~/.zshrc` or `~/.zprofile`, pipx launchers, links.
Find them (only your settings — not your Desktop, documents or shell history):

```bash
{ find ~ -maxdepth 1 -type f -name '.*' ! -name '.*history' ! -name '*.bak*' -print0
  find ~/.config ~/.local ~/.ssh -xdev \( -path ~/.local/share/Trash -o -path ~/.config/google-chrome \
       -o -path ~/.config/chromium -o -path ~/.config/BraveSoftware -o -name .git \) -prune \
       -o -type f -size -2M ! -name '*.bak*' -print0 2>/dev/null
} | xargs -0 -r grep -lIE '/home/kali(/|$|[^A-Za-z0-9_.-])'
find ~/.config ~/.local -xdev -type l \( -lname /home/kali -o -lname '/home/kali/*' \)    # links
```

Back them up, then rewrite them. **Close QTerminal first** if `qterminal.ini` is in the list (it
writes the file back when it closes) — run this from another terminal:

```bash
files=( ~/.zshrc ~/.zprofile ~/.config/qterminal.org/qterminal.ini )   # ← the files the search printed
tar -czf ~/old-home-paths-backup.tar.gz "${files[@]}"
sed -i -E 's#/home/kali(/|$|[^A-Za-z0-9_.-])#/home/NEWUSER\1#g' "${files[@]}"
grep -nE '/home/kali(/|$)' "${files[@]}" || echo "all fixed"
```

For each link the search printed: `ln -sfn "$(readlink LINK | sed 's#^/home/kali#/home/NEWUSER#')" LINK`.

Then reboot, so everything picks up the new identity:

```bash
sudo reboot
```

---

## Change username only

Exactly the same three stages, **without step 1a** — the hostname stays as it is:

1. As `kali`: [1b](#stage-1--as-kali-set-the-hostname-and-create-a-temporary-admin) (create
   `TEMPADMIN`), then log out and log in as `TEMPADMIN`.
2. As `TEMPADMIN`: [stage 2](#stage-2--as-tempadmin-rename-kali-to-newuser) (check, rename), then
   log out and log in as `NEWUSER`.
3. As `NEWUSER`: [stage 3](#stage-3--as-newuser-remove-the-temporary-admin-and-set-your-password)
   (delete `TEMPADMIN`, set your password, fix leftover `/home/kali` paths, reboot).

## Change hostname only

Just [step 1a](#stage-1--as-kali-set-the-hostname-and-create-a-temporary-admin), from any account
with sudo. New terminals show the new name straight away; reboot to be sure every program does.

---

## If something goes wrong

| Problem | Fix |
|---|---|
| `sudo: unable to resolve host …` | `/etc/hosts` doesn't have the new name: `sudo sed -i "s/^127\.0\.1\.1.*/127.0.1.1\t$(hostname)/" /etc/hosts` (or restore `/etc/hosts.redforge.bak`). |
| `usermod: user kali is currently used by process …` | A `kali` process is still running: `sudo pkill -u kali` (or `sudo pkill -9 -u kali`), then retry. |
| Login screen still offers `kali` / auto-login fails | Auto-login still names `kali` — fix the file found in 2a, or turn auto-login off. |
| Group rename failed | `sudo groupmod -n NEWUSER kali` |
| Locked out | Revert the VM snapshot. |
