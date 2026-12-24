# 🛠️ Fix: `zsh: corrupt history file ~/.zsh_history`

## Purpose
zsh prints this when it starts and hits something it can't read in `~/.zsh_history`. It stops
loading there, so later commands are missing from Ctrl+R until the file is repaired.

**With the script:** `./redforge fix history` (or **System & maintenance → Corrupt zsh history**).
`./redforge fix history --check` only looks. The steps below do the same by hand.

| Item | Detail |
|------|--------|
| Cause | NUL bytes (`^@`) in the file: a shell killed mid-write, two shells writing at once, a crash or a VM powered off |
| Fix | Back up, remove the NUL bytes, check that zsh loads the file |
| Risk | Low, as long as you back up first |

---

## 🎯 Procedure

Close your other terminals first: they also write to this file.

### 1. Back up
```bash
cp -p ~/.zsh_history ~/.zsh_history.corrupt-backup-$(date +%Y%m%d-%H%M%S)
chmod 600 ~/.zsh_history.corrupt-backup-*
```

### 2. Confirm the problem
```bash
zsh -f -c 'HISTSIZE=1000000; SAVEHIST=0; fc -R ~/.zsh_history && echo OK'
grep -c -a -P '\x00' ~/.zsh_history      # lines with NUL bytes
```
> Don't check with `zsh -ic …`: an interactive shell **saves the history again when it exits**,
> which silently drops the damaged entries. `zsh -f -c` only reads.

### 3. See the damaged lines
```bash
grep -n -a -P '\x00' ~/.zsh_history | cat -A | cut -c1-200
```

### 4. Repair
**Option A — remove the NUL bytes (keeps every command, use this first):**
```bash
( umask 077; tr -d '\000' < ~/.zsh_history > ~/.zsh_history.clean ) && mv ~/.zsh_history.clean ~/.zsh_history
```
**Option B — keep only readable text** (if A isn't enough):
```bash
( umask 077; strings -n 1 -eS ~/.zsh_history > ~/.zsh_history.clean ) && mv ~/.zsh_history.clean ~/.zsh_history
```
**Option C — start empty** (same as `./redforge fix history --reset`):
```bash
mv ~/.zsh_history ~/.zsh_history_bad && ( umask 077; touch ~/.zsh_history )
```

### 5. Verify
Run step 2 again: expect `OK` and `0`. Then open a new terminal.

---

## ⚠️ OPSEC
- History holds hostnames, IPs and sometimes passwords. Keep it and its backups at `chmod 600`,
  don't use `/tmp` for the cleaned copy, and delete the backup once you're happy.

## 🛠️ Troubleshooting
| Problem | Fix |
|---------|-----|
| It keeps coming back | Add `setopt HIST_FCNTL_LOCK` to `~/.zshrc` (the script's shell setup includes it), and shut the VM down instead of powering it off |
| Commands are missing after a repair | They're in the backup: `tr -d '\000' < <backup> \| less` |
| `strings: command not found` | `sudo apt install -y binutils` |

## 🔗 Quick reference
```bash
./redforge fix history --check
./redforge fix history
./redforge doctor
```
