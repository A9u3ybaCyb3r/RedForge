# ═════════════════════════════════════════════════════════════════
# WALLPAPER + LOGIN BACKGROUND — one image for the desktop and the
# LightDM login screen. Images that ship with RedForge live in
# assets/wallpapers/ next to the script; any other image path works too.
# The image is copied to /usr/share/backgrounds/redforge/ because the
# login screen runs as the 'lightdm' user and can't read your home.
# Backups: the greeter config gets <file>.redforge.bak (first run only);
# your previous desktop wallpaper is saved in ~/.config/redforge/wallpaper.prev.
# ═════════════════════════════════════════════════════════════════
WP_SYS_DIR="/usr/share/backgrounds/redforge"
WP_ASSETS="$(dirname "$(readlink -f "${BASH_SOURCE[0]:-$0}")")/assets/wallpapers"
WP_CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/redforge"
WP_PREV="$WP_CONF_DIR/wallpaper.prev"

wp_shipped() { local f; for f in "$WP_ASSETS"/*; do [ -f "$f" ] && wp_is_image "$f" && echo "$f"; done; return 0; }
wp_is_image() { case "${1,,}" in *.png|*.jpg|*.jpeg|*.webp|*.svg) [ -r "$1" ] ;; *) return 1 ;; esac; }
wp_desktop() {  # xfce | mate | gnome | kde | "" — from the session, else from what's installed
  local d="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}"; d="${d,,}"
  case "$d" in
    *xfce*) echo xfce ;; *mate*) echo mate ;; *gnome*|*unity*|*budgie*|*cinnamon*) echo gnome ;; *kde*|*plasma*) echo kde ;;
    *) if command -v xfconf-query >/dev/null 2>&1; then echo xfce
       elif command -v gsettings >/dev/null 2>&1 && gsettings list-schemas 2>/dev/null | grep -qx org.mate.background; then echo mate
       elif command -v plasma-apply-wallpaperimage >/dev/null 2>&1; then echo kde
       elif command -v gsettings >/dev/null 2>&1; then echo gnome; fi ;;
  esac
}
wp_greeter() {  # gtk | slick | gdm | "" — which login screen this machine uses
  local g=""
  [ -f /etc/lightdm/lightdm-gtk-greeter.conf ] && g=gtk
  [ -f /etc/lightdm/slick-greeter.conf ] && g=slick
  case "$(readlink -f /etc/alternatives/lightdm-greeter 2>/dev/null)" in
    *slick*) g=slick ;; *gtk*) g=gtk ;;
  esac
  [ -z "$g" ] && grep -qs gdm /etc/X11/default-display-manager && g=gdm
  echo "$g"
}

# Copy the image where every account (including lightdm) can read it; prints the new path.
wp_install_image() {
  local src="$1" dst
  dst="$WP_SYS_DIR/$(basename "$1")"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would copy $(basename "$src") to $WP_SYS_DIR/ (mode 644)" >&2
  else
    sudo install -D -m 644 "$src" "$dst" || return 1
    sudo chmod 755 "$WP_SYS_DIR"
  fi
  echo "$dst"
}

# Desktop wallpaper for the logged-in user (needs the desktop session's D-Bus).
wp_set_desktop() {
  local img="$1" de p n=0
  de="$(wp_desktop)"
  case "$de" in
    xfce)
      local props
      props="$(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep '/last-image$')"
      if [ -z "$props" ]; then
        # no backdrop yet (fresh profile): create it for every connected monitor
        local m
        for m in $(xrandr --listmonitors 2>/dev/null | awk 'NR>1{print $NF}'); do props+="/backdrop/screen0/monitor${m}/workspace0/last-image"$'\n'; done
        [ -n "$props" ] || props="/backdrop/screen0/monitor0/workspace0/last-image"
      fi
      if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would set $(wc -l <<<"$props") XFCE backdrop(s) to $img (zoomed)"; return 0; fi
      if ! xfconf-query -c xfce4-desktop -l >/dev/null 2>&1; then
        warn "Can't reach the XFCE settings (run this from your desktop session, not SSH/root)."; return 1
      fi
      [ -s "$WP_PREV" ] || { mkdir -p "$WP_CONF_DIR"; while IFS= read -r p; do [ -n "$p" ] && printf 'xfce\t%s\t%s\n' "$p" "$(xfconf-query -c xfce4-desktop -p "$p" 2>/dev/null)"; done <<<"$props" > "$WP_PREV"; }
      while IFS= read -r p; do
        [ -n "$p" ] || continue
        xfconf-query -c xfce4-desktop -p "$p" -n -t string -s "$img" 2>/dev/null || xfconf-query -c xfce4-desktop -p "$p" -s "$img" || continue
        xfconf-query -c xfce4-desktop -p "${p%/last-image}/image-style" -n -t int -s 5 2>/dev/null || xfconf-query -c xfce4-desktop -p "${p%/last-image}/image-style" -s 5 2>/dev/null
        n=$((n + 1))
      done <<<"$props"
      [ "$n" -gt 0 ] && info "Desktop wallpaper set on $n XFCE backdrop(s) (zoomed to fill)." ;;
    mate)
      [ "$DRY_RUN" = true ] && { echo -e "${DIM}[dry-run]${NC} would set MATE picture-filename to $img (zoom)"; return 0; }
      [ -s "$WP_PREV" ] || { mkdir -p "$WP_CONF_DIR"; printf 'mate\t%s\n' "$(gsettings get org.mate.background picture-filename 2>/dev/null)" > "$WP_PREV"; }
      gsettings set org.mate.background picture-filename "$img" && gsettings set org.mate.background picture-options zoom \
        && info "Desktop wallpaper set (MATE)." ;;
    gnome)
      [ "$DRY_RUN" = true ] && { echo -e "${DIM}[dry-run]${NC} would set GNOME picture-uri (light + dark) to file://$img"; return 0; }
      [ -s "$WP_PREV" ] || { mkdir -p "$WP_CONF_DIR"; printf 'gnome\t%s\n' "$(gsettings get org.gnome.desktop.background picture-uri 2>/dev/null)" > "$WP_PREV"; }
      gsettings set org.gnome.desktop.background picture-uri "file://$img" \
        && { gsettings set org.gnome.desktop.background picture-uri-dark "file://$img" 2>/dev/null || true; } \
        && gsettings set org.gnome.desktop.background picture-options zoom && info "Desktop wallpaper set (GNOME)." ;;
    kde)
      dry_or_run "Setting the Plasma wallpaper" plasma-apply-wallpaperimage "$img" ;;
    *) warn "No supported desktop found (XFCE, MATE, GNOME, KDE) — set the wallpaper by hand: $img"; return 1 ;;
  esac
}

# Login screen background (LightDM). Edits the [greeter] section in place, backup first.
wp_set_login() {
  local img="$1" g conf sec key extra
  g="$(wp_greeter)"
  case "$g" in
    gtk)   conf=/etc/lightdm/lightdm-gtk-greeter.conf; sec='[greeter]'; key=background; extra="user-background" ;;
    slick) conf=/etc/lightdm/slick-greeter.conf;       sec='[Greeter]'; key=background; extra="draw-user-backgrounds" ;;
    gdm)   warn "GDM login screen: its background is part of the GNOME Shell theme — not changed. Desktop wallpaper only."; return 1 ;;
    *)     warn "No LightDM greeter config found — login background not changed."; return 1 ;;
  esac
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would back up $conf and set ${key}=${img}, ${extra}=false"
    return 0
  fi
  ensure_sudo || return 1
  [ -f "$conf" ] || printf '%s\n' "$sec" | sudo tee "$conf" >/dev/null
  [ -f "$conf.redforge.bak" ] || sudo cp -p "$conf" "$conf.redforge.bak"
  # awk: replace key/extra inside the section (commented or not), add them if missing
  mkdir -p "$WP_CONF_DIR"
  awk -v sec="$sec" -v k="$key" -v v="$img" -v x="$extra" '
    function flush() { if (insec) { if (!dk) print k " = " v; if (!dx) print x " = false" } }
    /^\[/ { flush(); insec = ($0 == sec); if (insec) seen = 1; print; next }
    insec && $0 ~ "^#? *" k " *=" { if (!dk) print k " = " v; dk = 1; next }
    insec && $0 ~ "^#? *" x " *=" { if (!dx) print x " = false"; dx = 1; next }
    { print }
    END { flush(); if (!seen) { print sec; print k " = " v; print x " = false" } }
  ' "$conf" > "$WP_CONF_DIR/.greeter.tmp" && sudo install -m 644 "$WP_CONF_DIR/.greeter.tmp" "$conf"
  rm -f "$WP_CONF_DIR/.greeter.tmp"
  grep -q "^${key} = ${img}$" "$conf" && info "Login background set ($(basename "$conf"); backup: $conf.redforge.bak). You'll see it at the next login or lock." \
    || { error "Couldn't update $conf."; return 1; }
}

cmd_wallpaper() {  # [image|restore] [--desktop-only|--login-only]
  local img="" what=both a restore=0
  for a in "$@"; do
    case "$a" in
      --desktop-only) what=desktop ;;
      --login-only)   what=login ;;
      restore)        restore=1 ;;
      -*) error "Usage: ./${APP_CMD} wallpaper [image|restore] [--desktop-only|--login-only]"; return 1 ;;
      *) img="$a" ;;
    esac
  done
  [ "$restore" = 0 ] || { wp_restore "$what"; return; }
  if [ -z "$img" ]; then img="$(wp_shipped | head -1)"; fi
  [ -n "$img" ] || { error "No image given and none ship in $WP_ASSETS."; return 1; }
  [ -f "$img" ] || [ ! -f "$WP_ASSETS/$img" ] || img="$WP_ASSETS/$img"
  wp_is_image "$img" || { error "'$img' isn't a readable .png/.jpg/.jpeg/.webp/.svg image."; return 1; }
  img="$(readlink -f "$img")"
  section "$(wp_what_label "$what")"
  echo -e "  ${DIM}Image${NC}    $(basename "$img")"
  echo -e "  ${DIM}Desktop${NC}  $(wp_desktop || true)${DIM}   Login screen${NC}  $( g="$(wp_greeter)"; case "$g" in gtk) echo "LightDM (GTK greeter)" ;; slick) echo "LightDM (Slick greeter)" ;; gdm) echo "GDM" ;; *) echo "none found" ;; esac)"
  [ "$DRY_RUN" = true ] || ensure_sudo || return 1
  local dst rc=0
  dst="$(wp_install_image "$img")" || { error "Couldn't copy the image to $WP_SYS_DIR."; return 1; }
  [ "$DRY_RUN" = true ] || info "Image installed: $dst"
  [ "$what" = login ]   || wp_set_desktop "$dst" || rc=1
  [ "$what" = desktop ] || wp_set_login "$dst" || rc=1
  return $rc
}

wp_what_label() {  # both|desktop|login → section title
  case "$1" in
    desktop) echo "Desktop wallpaper" ;;
    login)   echo "Login + lock screen background" ;;
    *)       echo "Wallpaper + login background" ;;
  esac
}
wp_restore() {  # [both|desktop|login]
  local what="${1:-both}" conf done=0 de p v
  case "$what" in
    desktop) section "Restore desktop wallpaper" ;;
    login)   section "Restore login + lock screen background" ;;
    *)       section "Restore wallpaper + login background" ;;
  esac
  [ "$what" = desktop ] || for conf in /etc/lightdm/lightdm-gtk-greeter.conf /etc/lightdm/slick-greeter.conf; do
    [ -f "$conf.redforge.bak" ] || continue
    dry_or_run "Restoring $(basename "$conf")" sudo cp -p "$conf.redforge.bak" "$conf" && done=1
  done
  if [ "$what" != login ] && [ -s "$WP_PREV" ]; then
    while IFS=$'\t' read -r de p v; do
      case "$de" in
        xfce)  [ -n "$v" ] && { [ "$DRY_RUN" = true ] && echo -e "${DIM}[dry-run]${NC} would set $p back to $v" || xfconf-query -c xfce4-desktop -p "$p" -s "$v" 2>/dev/null || xfconf-query -c xfce4-desktop -p "$p" -n -t string -s "$v"; } ;;
        mate)  [ "$DRY_RUN" = true ] || gsettings set org.mate.background picture-filename "$p" ;;
        gnome) [ "$DRY_RUN" = true ] || gsettings set org.gnome.desktop.background picture-uri "$p" ;;
      esac
    done < "$WP_PREV"
    [ "$DRY_RUN" = true ] || rm -f "$WP_PREV"
    done=1; [ "$DRY_RUN" = true ] || info "Desktop wallpaper restored."
  fi
  [ "$done" = 1 ] || case "$what" in
    desktop) note "Nothing to restore — RedForge hasn't changed the desktop wallpaper here." ;;
    login)   note "Nothing to restore — RedForge hasn't changed the login screen here." ;;
    *)       note "Nothing to restore — RedForge hasn't changed the wallpaper or login screen here." ;;
  esac
}

wallpaper_menu_ui() {
  local f start="" v
  while true; do
    ui_reset
    UI_HDRFN=ui_header_main; UI_TITLE="Wallpaper + login background"
    ui_head "SHIPPED WITH REDFORGE"
    while IFS= read -r f; do
      [ -n "$f" ] && ui_item "$(basename "${f%.*}" | tr '_-' '  ')" "img:$f" "Use $(basename "$f") — next you choose: desktop wallpaper + login screen, the desktop only, or the login/lock screen only." "$(file -b "$f" 2>/dev/null | grep -o '[0-9]* x [0-9]*' | tr -d ' ')" "$DIM"
    done < <(wp_shipped)
    ui_head "OTHER"
    ui_item "Use another image…" other "Type the full path where your image is stored (e.g. ~/Pictures/wallpaper.png), then choose where it goes." "" ""
    ui_item "Restore the originals…" restore "Put back your previous desktop wallpaper, the original login screen, or both." "" ""
    ui_item "Back" back "" "" ""
    UI_HINT="↑↓ move · enter apply · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"; clear 2>/dev/null || true
    v="${UI_VAL[$UI_PICK]}"
    case "$v" in
      img:*) wp_target_apply "${v#img:}" ;;
      other) wp_ask_path && wp_target_apply "$WP_ANS" ;;
      restore) wp_target_apply "" ;;
      back) return 0 ;;
    esac
  done
}
# Ask for the path of the user's own image; Tab completes paths, empty answer cancels.
wp_ask_path() {
  local f
  echo -e "  ${DIM}Full path to the image (.png .jpg .jpeg .webp .svg), e.g. ~/Pictures/my-wallpaper.png — Tab completes, Enter on empty cancels.${NC}"
  while true; do
    read -rep "$(echo -e "${CYAN}?${NC} Image path: ")" f || return 1
    [ -n "$f" ] || { note "Cancelled."; pauseenter; return 1; }
    f="${f/#\~/$HOME}"; f="${f%/}"
    f="${f#\"}"; f="${f%\"}"; f="${f#\'}"; f="${f%\'}"   # pasted with quotes
    if [ -d "$f" ]; then warn "'$f' is a folder — give the image file inside it."; continue; fi
    [ -e "$f" ] || { warn "No file at '$f'."; continue; }
    wp_is_image "$f" || { warn "'$f' isn't a readable .png/.jpg/.jpeg/.webp/.svg image."; continue; }
    WP_ANS="$(readlink -f "$f")"; return 0
  done
}

wp_target_menu() {  # $1 = image path, or empty for restore; sets WP_ANS=both|desktop|login, returns 1 on back
  local img="$1" verb="Set" de gr
  [ -n "$img" ] || verb="Restore"
  de="$(wp_desktop 2>/dev/null || true)"; de="${de:-no desktop found}"
  gr="$(wp_greeter)"; case "$gr" in gtk) gr="LightDM GTK greeter" ;; slick) gr="LightDM Slick greeter" ;; gdm) gr="GDM — not changed" ;; *) gr="none found" ;; esac
  ui_reset
  UI_HDRFN=ui_header_main
  if [ -n "$img" ]; then UI_TITLE="Where should $(basename "$img") go?"; else UI_TITLE="What should be restored?"; fi
  ui_head "APPLY TO"
  ui_item "Desktop wallpaper + login screen" both "$verb both: the desktop wallpaper ($de) and the login + lock screen background ($gr)." "" ""
  ui_item "Desktop wallpaper only" desktop "$verb only the desktop wallpaper ($de). The login screen stays as it is." "" ""
  ui_item "Login + lock screen only" login "$verb only the background behind the login and lock screen ($gr; on Kali the lock screen is the same LightDM screen). Your desktop stays as it is." "" ""
  ui_item "Back" back "" "" ""
  UI_HINT="↑↓ move · enter choose · esc back"; UI_START=""
  ui_run
  [ "$UI_RET" = enter ] || return 1
  WP_ANS="${UI_VAL[$UI_PICK]}"
  [ "$WP_ANS" != back ]
}
wp_target_apply() {  # $1 = image (empty = restore)
  local img="$1" flag=""
  wp_target_menu "$img" || return 0
  clear 2>/dev/null || true
  case "$WP_ANS" in desktop) flag=--desktop-only ;; login) flag=--login-only ;; esac
  if [ -n "$img" ]; then cmd_wallpaper "$img" ${flag:+"$flag"}; else cmd_wallpaper restore ${flag:+"$flag"}; fi
  pauseenter
}

