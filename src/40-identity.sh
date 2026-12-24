# ═════════════════════════════════════════════════════════════════
# IDENTITY — new sudo user instead of the default kali/parrot account,
# plus a custom hostname. Three stages,
# because Linux can't rename the account you're logged in as:
#   init     (as the default user)  set hostname + create a temp admin
#   rename   (as the temp admin)    rename kali/parrot -> your username
#   cleanup  (as your new user)     delete the temp admin, set password
# Choices are kept in /etc/redforge.conf between stages.
# ═════════════════════════════════════════════════════════════════
ID_CONF="/etc/redforge.conf"
ID_HOSTNAME=""; ID_NEW_USER=""; ID_TEMP_ADMIN=""
ID_ANS=""

# Parse the config as plain KEY="value" lines (never source it), and only
# accept values that pass the same validation the prompts use.
id_load_conf() {
  ID_HOSTNAME=""; ID_NEW_USER=""; ID_TEMP_ADMIN=""; ID_OLD_USER=""
  local conf="$ID_CONF"
  [ -r "$conf" ] || return 0
  local k v
  while IFS='=' read -r k v; do
    v="${v%\"}"; v="${v#\"}"
    case "$k" in
      RF_HOSTNAME)   id_valid_host "$v" && ID_HOSTNAME="$v" ;;
      RF_NEW_USER)   id_valid_user "$v" && ID_NEW_USER="$v" ;;
      RF_TEMP_ADMIN) id_valid_user "$v" && ID_TEMP_ADMIN="$v" ;;
      RF_OLD_USER)   id_valid_user "$v" && ID_OLD_USER="$v" ;;
    esac
  done < "$conf"
}
id_save_conf() {
  [ "$DRY_RUN" = true ] && { echo -e "${DIM}[dry-run]${NC} would save choices to $ID_CONF"; return 0; }
  printf 'RF_HOSTNAME="%s"\nRF_NEW_USER="%s"\nRF_TEMP_ADMIN="%s"\nRF_OLD_USER="%s"\n' "$1" "$2" "$3" "${4:-}" | sudo tee "$ID_CONF" >/dev/null
  sudo chmod 644 "$ID_CONF"
}

id_valid_host() { [[ "$1" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]]; }
id_valid_user() { [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; }

# Prompts set the global ID_ANS (not stdout) so warnings can't pollute it.
id_ask_hostname() {
  local v
  while true; do
    read -rp "$(echo -e "${CYAN}?${NC} Hostname for this machine [current: $(hostname)]: ")" v || return 1
    id_valid_host "$v" && { ID_ANS="$v"; return 0; }
    warn "Invalid hostname — letters, numbers, hyphens only; can't start/end with a hyphen."
  done
}
id_ask_user() {   # id_ask_user <label> [default]
  local v sfx=""; [ -n "${2:-}" ] && sfx=" [${2}]"
  while true; do
    read -rp "$(echo -e "${CYAN}?${NC} ${1}${sfx}: ")" v || return 1
    v="${v:-${2:-}}"
    id_valid_user "$v" && { ID_ANS="$v"; return 0; }
    warn "Invalid username — lowercase letters/numbers/_/-, must start with a letter or underscore."
  done
}
id_ask_password() {
  local p1 p2
  while true; do
    read -rsp "$(echo -e "${CYAN}?${NC} ${1}: ")" p1; echo
    [ "${#p1}" -ge 8 ] || { warn "Too short — use at least 8 characters."; continue; }
    read -rsp "$(echo -e "${CYAN}?${NC} Confirm: ")" p2; echo
    [ "$p1" = "$p2" ] || { warn "Passwords didn't match."; continue; }
    ID_ANS="$p1"; return 0
  done
}
# A normal, human account — never touch root/system users.
id_is_human() { local u; u="$(id -u "$1" 2>/dev/null)" && [ "$u" -ge 1000 ] && [ "$u" -lt 60000 ]; }

# Set the hostname. /etc/hosts is updated FIRST: if the live name changed
# first, the next sudo would fail with "unable to resolve host <name>".
id_set_hostname() {
  local h="$1"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would back up /etc/hosts, point 127.0.1.1 at '$h', and run hostnamectl set-hostname $h"
    return 0
  fi
  run_step "Backing up /etc/hosts" sudo cp -n /etc/hosts /etc/hosts.redforge.bak
  if grep -q '^127\.0\.1\.1' /etc/hosts; then
    sudo sed -i "s/^127\.0\.1\.1.*/127.0.1.1\t${h}/" /etc/hosts
  else
    printf '127.0.1.1\t%s\n' "$h" | sudo tee -a /etc/hosts >/dev/null
  fi
  if command -v hostnamectl >/dev/null 2>&1 && run_step "Setting hostname to ${h}" sudo hostnamectl set-hostname "$h"; then
    return 0
  fi
  # no systemd (or hostnamectl failed): write /etc/hostname and set the running name directly
  warn "hostnamectl unavailable or failed — writing /etc/hostname instead."
  if printf '%s\n' "$h" | sudo tee /etc/hostname >/dev/null && sudo hostname "$h"; then
    info "Hostname set to ${h} via /etc/hostname."
  else
    error "Could not set the hostname to '${h}'."; return 1
  fi
}

cmd_identity_hostname() {
  ensure_sudo
  local h="${1:-}"
  if [ -z "$h" ]; then id_ask_hostname || return 1; h="$ID_ANS"; fi
  id_valid_host "$h" || { error "Invalid hostname '$h'."; return 1; }
  id_set_hostname "$h" || return 1
  info "Hostname is now '$h' (new terminals pick it up; reboot to be sure everything does)."
}

id_stage1_init() {
  ensure_sudo
  is_bare_metal && warn "Bare metal: there's no VM snapshot to roll back to — make sure you have a backup (or a Timeshift snapshot) before changing accounts."
  local nh nu ta tp="" only="${1:-}"
  if [ "$only" = user-only ]; then
    step "Stage 1/3 — create a temporary admin account (hostname stays '$(hostname)')."
  else
    step "Stage 1/3 — set hostname and create a temporary admin account."
  fi
  step "You'll log in as that temp admin next, to rename the default user safely."
  echo ""
  if [ "$only" = user-only ]; then nh="$(hostname)"
  else id_ask_hostname || return 1; nh="$ID_ANS"; fi
  id_ask_user "Your new username" || return 1;        nu="$ID_ANS"
  id_ask_user "Temp admin account name" temp_admin || return 1; ta="$ID_ANS"
  [ "$ta" != "$nu" ] || { error "Temp admin name can't be the same as your new username."; return 1; }
  if id "$nu" &>/dev/null; then error "User '$nu' already exists — pick another name."; return 1; fi
  if id "$ta" &>/dev/null; then
    warn "'$ta' already exists — won't recreate it."
  elif [ "$DRY_RUN" != true ]; then
    id_ask_password "Password for ${ta}" || return 1; tp="$ID_ANS"
  fi
  echo ""
  if [ "$only" != user-only ]; then
    id_set_hostname "$nh" || { error "Stopping before creating any account — fix the hostname problem above, then re-run identity init."; return 1; }
  fi
  if ! id "$ta" &>/dev/null; then
    if [ "$DRY_RUN" = true ]; then
      echo -e "${DIM}[dry-run]${NC} would create '$ta' (home, bash, group sudo) and set its password"
    else
      run_step "Creating temp admin '${ta}'" sudo useradd -m -s /bin/bash -G sudo "$ta" || return 1
      printf '%s:%s\n' "$ta" "$tp" | sudo chpasswd && info "Password set for '${ta}'."
    fi
  fi
  id_save_conf "$nh" "$nu" "$ta" "$(whoami)"
  echo ""
  info "Done. Log out, log back in as '${ta}', then run:  ./${APP_CMD} identity rename"
}

# Change only the username: the same 3 stages as the full identity flow, minus the hostname question.
id_change_username() { id_stage1_init user-only; }

id_stage2_rename() {
  id_load_conf
  local old="" nu="$ID_NEW_USER" ta="${ID_TEMP_ADMIN:-temp_admin}"
  if [ -n "$ID_OLD_USER" ] && [ "$ID_OLD_USER" != "$nu" ] && id "$ID_OLD_USER" &>/dev/null; then old="$ID_OLD_USER"
  elif id kali &>/dev/null; then old=kali
  elif id parrot &>/dev/null; then old=parrot
  else
    warn "Neither 'kali' nor 'parrot' exists."
    id_ask_user "Current default username to rename" || return 1; old="$ID_ANS"
  fi
  id_is_human "$old" || { error "'$old' isn't a regular user account (UID must be 1000+) — refusing to rename it."; return 1; }
  if [ -z "$nu" ]; then warn "No saved config — choosing now."; id_ask_user "Your new username" || return 1; nu="$ID_ANS"; fi
  [ "$(whoami)" != "$old" ] || { error "You're logged in as '$old'. Log in as '$ta' first (stage 1 creates it)."; return 1; }
  id "$old" &>/dev/null || { error "User '$old' not found — already renamed?"; return 1; }
  id "$nu" &>/dev/null && { error "User '$nu' already exists."; return 1; }
  [ -e "/home/$nu" ] && { error "/home/$nu already exists — move it away first."; return 1; }
  read -rp "$(echo -e "${CYAN}?${NC} Rename '${old}' → '${nu}' (home moves to /home/${nu})? [Y/n]: ")" c
  [[ "$c" =~ ^[Nn]$ ]] && { warn "Cancelled."; return 0; }
  ensure_sudo
  # Things that still mention the old name and silently break after a rename.
  local hits
  hits="$(grep -rlsE "autologin-user=${old}\b|^AutomaticLogin *= *${old}\b|^User=${old}\b" /etc/lightdm /etc/gdm3 /etc/sddm.conf /etc/sddm.conf.d 2>/dev/null)"
  [ -n "$hits" ] && warn "Auto-login still names '${old}' in: $(echo $hits) — update it, or login-screen auto-login will fail."
  hits="$(grep -rlsw "$old" /etc/sudoers.d 2>/dev/null)"
  [ -n "$hits" ] && warn "sudoers rules mention '${old}': $(echo $hits) — review with 'sudo visudo -f <file>'."
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would: pkill -u $old; usermod -l $nu $old; usermod -m -d /home/$nu $nu; groupmod -n $nu $old"
    return 0
  fi
  step "Clearing lingering processes for '${old}'…"
  sudo pkill -u "$old" 2>/dev/null || true; sleep 1
  run_step "Renaming login '${old}' → '${nu}'" sudo usermod -l "$nu" "$old" || return 1
  run_step "Moving home to /home/${nu}" sudo usermod -m -d "/home/${nu}" "$nu" || return 1
  sudo groupmod -n "$nu" "$old" 2>/dev/null || warn "Primary group rename failed — fix with: sudo groupmod -n ${nu} ${old}"
  echo ""
  info "Done. Log out, log in as '${nu}', then run:  ./${APP_CMD} identity cleanup"
}

# ── leftover paths to the old home folder ────────────────────────────────────────
# usermod -m moves /home/<old> to /home/<new>, but settings files that spell out the old path
# (QTerminal's bookmarks file, PATH lines in ~/.zshrc / ~/.zprofile, pipx/venv launchers, XFCE
# settings, links) keep pointing at a folder that no longer exists. This finds them in your
# settings — dotfiles in ~, ~/.config, ~/.local, ~/.ssh; never ~/Desktop, documents, shell
# history, backups or browser profiles — and rewrites /home/<old> to /home/<new> after a backup.
ID_PATH_RX() { printf '/home/%s(/|$|[^A-Za-z0-9_.-])' "$1"; }
id_old_ref_files() {  # old — text files under your settings that mention /home/<old>
  local old="$1" rx; rx="$(ID_PATH_RX "$old")"
  {
    find "$HOME" -maxdepth 1 -type f -name '.*' ! -name '.*history' ! -name '*.bak*' ! -name '.*.swp' -print0 2>/dev/null
    find "$HOME/.config" "$HOME/.local" "$HOME/.ssh" -xdev \( -path "$HOME/.local/share/Trash" \
      -o -path "$HOME/.config/google-chrome" -o -path "$HOME/.config/chromium" -o -path "$HOME/.config/BraveSoftware" \
      -o -path "$HOME/.config/redforge" -o -name .git \) -prune -o -type f -size -2M ! -name '*.bak*' -print0 2>/dev/null
  } | xargs -0 -r grep -lIE "$rx" 2>/dev/null
}
id_old_ref_links() {  # old — links in ~/.config / ~/.local whose target is under /home/<old>
  find "$HOME/.config" "$HOME/.local" -xdev -type l \( -lname "/home/$1" -o -lname "/home/$1/*" \) 2>/dev/null
}
id_fix_old_paths() {  # [old-user] [new-user] — find + rewrite leftover /home/<old> paths (asks first)
  local old="${1:-}" new="${2:-$(whoami)}" files links f n=0 bk c xf ch p v
  if [ -z "$old" ]; then
    id_load_conf; old="${ID_OLD_USER:-}"
    if [ -z "$old" ] || [ "$old" = "$new" ]; then
      old=""; for c in kali parrot; do [ "$c" != "$new" ] && ! id "$c" &>/dev/null && [ -n "$(id_old_ref_files "$c" | head -1)" ] && { old="$c"; break; }; done
    fi
  fi
  section "Leftover paths to the old home folder"
  [ -n "$old" ] || { info "No settings point at /home/kali or /home/parrot — nothing to fix."; return 0; }
  id_valid_user "$old" || { error "'$old' isn't a valid username."; return 1; }
  [ "$old" != "$new" ] || { error "Old and new username are both '$new'."; return 1; }
  if [ -d "/home/$old" ]; then warn "/home/$old still exists — these paths may be correct. Nothing changed."; return 0; fi
  files="$(id_old_ref_files "$old")"; links="$(id_old_ref_links "$old")"
  if [ -z "$files$links" ]; then info "Nothing in your settings points at /home/$old any more."; return 0; fi
  echo -e "  These still point at ${BOLD}/home/$old${NC}, which no longer exists — they'll point at ${BOLD}/home/$new${NC}:"
  while IFS= read -r f; do [ -n "$f" ] && { n=$((n+1)); echo -e "    ${DIM}${f/#$HOME/\~}${NC}  ($(grep -cE "$(ID_PATH_RX "$old")" "$f") line(s))"; }; done <<<"$files"
  while IFS= read -r f; do [ -n "$f" ] && { n=$((n+1)); echo -e "    ${DIM}${f/#$HOME/\~}${NC}  (link → $(readlink "$f"))"; }; done <<<"$links"
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would back up these $n item(s) to ~/.config/redforge/ and rewrite /home/$old → /home/$new"; return 0; fi
  if [ "$ASSUME_YES" != true ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Rewrite them? A backup is taken first. [Y/n]: ")" c
    [[ "$c" =~ ^[Nn]$ ]] && { note "Left as they are. Run it later: ./${APP_CMD} identity fix-paths"; return 0; }
  fi
  mkdir -p "$HOME/.config/redforge"; bk="$HOME/.config/redforge/old-home-paths-$(date +%Y%m%d-%H%M%S).tar.gz"
  # shellcheck disable=SC2086
  { printf '%s\n' "$files"; printf '%s\n' "$links"; } | sed '/^$/d' | sed "s|^$HOME/||" | tar -C "$HOME" -czf "$bk" -T - 2>/dev/null \
    && info "Backup: ${bk/#$HOME/\~}" || { error "Couldn't write the backup — nothing changed."; return 1; }
  local sedx="s#/home/${old}(/|\$|[^A-Za-z0-9_.-])#/home/${new}\\1#g"
  xf=false; pgrep -u "$(id -u)" -x xfconfd >/dev/null 2>&1 && command -v xfconf-query >/dev/null 2>&1 && xf=true
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in
      "$HOME/.config/qterminal.org/qterminal.ini")
        if pgrep -u "$(id -u)" -x qterminal >/dev/null 2>&1; then
          # QTerminal writes this file back when it closes — fix it right after that
          setsid -f bash -c 'while pgrep -u "$(id -u)" -x qterminal >/dev/null 2>&1; do sleep 1; done; sleep 1; sed -i -E "$2" "$1"' _ "$f" "$sedx" >/dev/null 2>&1 </dev/null
          info "${f/#$HOME/\~}: fixed as soon as you close every QTerminal window (it rewrites this file on exit)"; continue
        fi ;;
      "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml/"*.xml)
        if [ "$xf" = true ]; then   # the settings daemon owns these files — change them through it
          ch="$(basename "$f" .xml)"
          xfconf-query -c "$ch" -lv 2>/dev/null | while read -r p v; do
            [[ "$v" =~ /home/${old}(/|$|[^A-Za-z0-9_.-]) ]] && xfconf-query -c "$ch" -p "$p" -s "$(sed -E "$sedx" <<<"$v")"
          done
          info "${f/#$HOME/\~}: updated through xfconf"; continue
        fi ;;
    esac
    sed -i -E "$sedx" "$f" && info "${f/#$HOME/\~}"
  done <<<"$files"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    ln -sfn "$(readlink "$f" | sed -E "$sedx")" "$f" && info "${f/#$HOME/\~} → $(readlink "$f")"
  done <<<"$links"
  note "Open a new terminal (or log out and back in) so programs re-read the fixed settings."
}
id_stage3_cleanup() {
  id_load_conf
  local nu="${ID_NEW_USER:-$(whoami)}" ta="${ID_TEMP_ADMIN:-temp_admin}"
  [ "$(whoami)" = "$nu" ] || { error "Logged in as '$(whoami)', expected '$nu'. Log in as '$nu' first."; return 1; }
  ensure_sudo
  if [ "$ta" != "$nu" ] && id "$ta" &>/dev/null && id_is_human "$ta"; then
    read -rp "$(echo -e "${CYAN}?${NC} Delete temp admin '${ta}' and its home directory? [Y/n]: ")" c
    if [[ ! "$c" =~ ^[Nn]$ ]]; then
      dry_or_run "Removing '${ta}'" sudo userdel -r "$ta"
    fi
  else
    warn "Temp admin '${ta}' not found — nothing to remove."
  fi
  echo ""
  if [ -n "$ID_OLD_USER" ] && [ "$ID_OLD_USER" != "$nu" ]; then id_fix_old_paths "$ID_OLD_USER" "$nu"; echo ""; fi
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would offer to run passwd for '$(whoami)'"
  else
    read -rp "$(echo -e "${CYAN}?${NC} Set your final password now? [Y/n]: ")" c
    [[ "$c" =~ ^[Nn]$ ]] || passwd
  fi
  echo ""
  cmd_identity_status
  warn "Reboot once so everything picks up the new identity:  sudo reboot"
  is_installed_cmd systemd-detect-virt && [ -n "$VIRT_TYPE" ] && info "Next: ./${APP_CMD} install optimize  (VM guest tools + power management)"
}

cmd_identity_status() {
  id_load_conf
  echo -e "${BOLD}Identity${NC}"
  echo -e "  User      $(whoami)   ${DIM}(groups: $(id -nG | tr ' ' ','))${NC}"
  echo -e "  Hostname  $(hostnamectl --static 2>/dev/null || hostname)"
  echo -e "  Home      $HOME"
  local d=""
  id kali &>/dev/null && d=kali; id parrot &>/dev/null && d="${d:+$d, }parrot"
  [ -n "$d" ] && echo -e "  ${YELLOW}Default account still present:${NC} $d" || echo -e "  ${GREEN}No default kali/parrot account${NC}"
  if [ -n "$ID_NEW_USER$ID_TEMP_ADMIN$ID_HOSTNAME" ]; then
    echo -e "  ${DIM}Saved plan: host=${ID_HOSTNAME:-?} user=${ID_NEW_USER:-?} temp=${ID_TEMP_ADMIN:-?}${NC}"
  fi
  echo -e "  Next step  $(id_next_stage_label)"
}

# Work out which stage applies to whoever is logged in right now.
id_next_stage() {
  id_load_conf
  local me; me="$(whoami)"
  if [ -n "$ID_NEW_USER" ] && [ "$me" = "$ID_NEW_USER" ]; then
    id "${ID_TEMP_ADMIN:-temp_admin}" &>/dev/null && { echo cleanup; return; }
    echo 'done'; return
  fi
  if [ -n "$ID_TEMP_ADMIN" ] && [ "$me" = "$ID_TEMP_ADMIN" ]; then echo rename; return; fi
  if [ -n "$ID_OLD_USER" ] && [ "$me" = "$ID_OLD_USER" ] && [ -n "$ID_TEMP_ADMIN" ] && id "$ID_TEMP_ADMIN" &>/dev/null \
     && ! id "${ID_NEW_USER:-_}" &>/dev/null; then echo login; return; fi
  if [ "$me" = kali ] || [ "$me" = parrot ]; then echo init; return; fi
  if id kali &>/dev/null || id parrot &>/dev/null; then echo init; else echo 'done'; fi
}
id_next_stage_label() {
  case "$(id_next_stage)" in
    init)    echo "init    — set hostname + create temp admin  (./${APP_CMD} identity init)" ;;
    rename)  echo "rename  — rename the default user           (./${APP_CMD} identity rename)" ;;
    cleanup) echo "cleanup — remove temp admin, set password   (./${APP_CMD} identity cleanup)" ;;
    login)   echo "log in as '${ID_TEMP_ADMIN}' to rename '${ID_OLD_USER}' → '${ID_NEW_USER}'" ;;
    *)       echo "nothing — already on a custom user" ;;
  esac
}

cmd_identity() {
  local sub="${1:-}"
  case "$sub" in
    init)            id_stage1_init ;;
    rename|rename-user) id_stage2_rename ;;
    cleanup)         id_stage3_cleanup ;;
    hostname)        cmd_identity_hostname "${2:-}" ;;
    username|user)   id_change_username ;;
    fix-paths|paths) id_fix_old_paths "${2:-}" ;;
    status)          cmd_identity_status ;;
    "")              identity_menu ;;
    *)               error "Usage: ./${APP_CMD} identity [init|rename|cleanup|username|hostname [name]|fix-paths [old-user]|status]"; return 1 ;;
  esac
}

identity_menu() {
  local start="" nxt
  ui_interactive || { identity_menu_plain; return; }
  while true; do
    id_load_conf; nxt="$(id_next_stage)"
    ui_reset
    UI_HDRFN=ui_header_identity; UI_TITLE="Identity — your username + hostname"
    ui_head "GUIDED"
    case "$nxt" in
      init)    ui_item "Start: choose your username + hostname" next "Stage 1/3: sets the hostname now and creates a temporary admin. Then log in as that admin and come back here to rename '$(id kali &>/dev/null && echo kali || echo parrot)' to your name (UID, groups, files and home are kept)." "next step" "$YELLOW" ;;
      rename)  ui_item "Continue: rename the default user" next "Stage 2/3: renames the default account to '${ID_NEW_USER:-your name}' and moves its home. Run it from the temp admin." "next step" "$YELLOW" ;;
      cleanup) ui_item "Finish: remove temp admin + set password" next "Stage 3/3: deletes the temporary admin and lets you set your final password." "next step" "$YELLOW" ;;
      login)   ui_item "Waiting: log in as '${ID_TEMP_ADMIN}'" next "Your rename '${ID_OLD_USER}' → '${ID_NEW_USER}' is planned. Log out, log in as '${ID_TEMP_ADMIN}', open RedForge → Identity → Continue: rename." "log out first" "$YELLOW" ;;
      *)       ui_item "Rename / set up identity" next "Nothing left to do — you're on your own user. Use 'Change username' or 'Change hostname only' below." "done" "$GREEN" ;;
    esac
    ui_item "Change username" user "Same 3 stages as above, without the hostname: create a temp admin → log in as it and rename kali/parrot to your name → log in as you and remove the admin. UID, groups, files and home kept." "$(whoami)" "$DIM"
    ui_item "Change hostname only" host "Set a new hostname now (updates /etc/hostname and /etc/hosts). No account changes." "$(hostname)" "$DIM"
    ui_item "Fix leftover /home/kali paths" paths "After a rename: settings that still point at the old home folder (QTerminal bookmarks, PATH lines in ~/.zshrc, launchers, links) are shown, backed up and rewritten to your home. Stage 3 does this too." "" ""
    ui_head "STAGES (manual)"
    ui_item "Stage 1: init — hostname + temp admin" s1 "Asks for the hostname, your new username and a temp admin name/password. Run it as kali/parrot." "" ""
    ui_item "Stage 2: rename — default user → your name" s2 "Renames kali/parrot to your username (usermod -l / -m -d, groupmod -n). Run it as the temp admin." "" ""
    ui_item "Stage 3: cleanup — remove temp admin" s3 "Deletes the temp admin and sets your password. Run it as your new user." "" ""
    ui_item "Back" back "" "" ""
    UI_HINT="↑↓ move · enter run · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"; clear 2>/dev/null || true
    case "${UI_VAL[$UI_PICK]}" in
      next) case "$nxt" in
              init) id_stage1_init ;; rename) id_stage2_rename ;; cleanup) id_stage3_cleanup ;;
              login) cmd_identity_status ;;
              *) info "Nothing left to do — you're already on a custom user."; cmd_identity_status ;;
            esac; pauseenter ;;
      user) id_change_username; pauseenter ;;
      host) cmd_identity_hostname; pauseenter ;;
      paths) id_fix_old_paths; pauseenter ;;
      s1)   id_stage1_init; pauseenter ;;
      s2)   id_stage2_rename; pauseenter ;;
      s3)   id_stage3_cleanup; pauseenter ;;
      back) return 0 ;;
    esac
  done
}

ui_header_identity() {
  local d=""
  ui_header_main
  id kali &>/dev/null && d=kali; id parrot &>/dev/null && d="${d:+$d, }parrot"
  echo
  echo -e "  ${DIM}User${NC}       $(whoami)   ${DIM}Hostname${NC}  $(hostname)   ${DIM}Home${NC}  $HOME"
  if [ -n "$d" ]; then echo -e "  ${YELLOW}Default account still present:${NC} $d"
  else echo -e "  ${GREEN}✔${NC} No default kali/parrot account"; fi
  echo -e "  ${DIM}Next step${NC}  $(id_next_stage_label)"
  echo "  "   # spacer ($(...) would strip a bare blank line)
}

identity_menu_plain() {
  while true; do
    echo -e "\n${CYAN}IDENTITY — new sudo user + hostname${NC}\n"
    cmd_identity_status
    echo -e "\n  ${GREEN}1)${NC} Run the next step ${DIM}(guided — recommended)${NC}"
    echo -e "  ${GREEN}2)${NC} Change hostname only"
    echo -e "  ${GREEN}3)${NC} Stage 1: init     ${DIM}(hostname + temp admin)${NC}"
    echo -e "  ${GREEN}4)${NC} Stage 2: rename   ${DIM}(rename kali/parrot → your user)${NC}"
    echo -e "  ${GREEN}5)${NC} Stage 3: cleanup  ${DIM}(delete temp admin, set password)${NC}"
    echo -e "  ${GREEN}6)${NC} Change username   ${DIM}(same stages, hostname unchanged)${NC}"
    echo -e "  ${GREEN}7)${NC} Fix leftover /home/kali paths ${DIM}(settings that still point at the old home)${NC}"
    echo -e "  ${YELLOW}B)${NC} Back\n"
    menu_read "${CYAN}?${NC} Choice: "
    case "$choice" in
      1) case "$(id_next_stage)" in
           init) id_stage1_init ;; rename) id_stage2_rename ;; cleanup) id_stage3_cleanup ;;
           *) info "Nothing left to do — you're already on a custom user." ;;
         esac; pauseenter ;;
      2) cmd_identity_hostname; pauseenter ;;
      3) id_stage1_init; pauseenter ;;
      4) id_stage2_rename; pauseenter ;;
      5) id_stage3_cleanup; pauseenter ;;
      6) id_change_username; pauseenter ;;
      7) id_fix_old_paths; pauseenter ;;
      [Bb]|__eof__) return ;;
      '') ;;
      *) warn "Invalid choice."; sleep 1 ;;
    esac
  done
}

