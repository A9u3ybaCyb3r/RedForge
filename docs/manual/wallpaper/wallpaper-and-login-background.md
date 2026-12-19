# Change the wallpaper and login background by hand

What `./redforge wallpaper` (menu **SYSTEM & MORE → Wallpaper + login background**) does, as plain
commands. The image that ships with RedForge is `assets/wallpapers/Sith-Darkside-Hacker.png`; any
`.png`, `.jpg`, `.jpeg`, `.webp` or `.svg` works the same way.

**Only want one of them?** The steps are independent: do 1 + 2 for the desktop wallpaper only, or
1 + 3 for the login + lock screen only (on Kali the lock screen is the same LightDM screen). That's
what `./redforge wallpaper --desktop-only` / `--login-only` do.

Run the desktop steps **from a terminal inside your desktop session** (not over SSH, not as root):
they talk to the desktop's settings service.

## Contents

1. [Copy the image where the login screen can read it](#1-copy-the-image-where-the-login-screen-can-read-it)
2. [Desktop wallpaper](#2-desktop-wallpaper) — XFCE (Kali) · MATE (Parrot) · GNOME · KDE
3. [Login screen background](#3-login-screen-background) — LightDM GTK greeter (Kali) · Slick greeter
4. [Restore the originals](#4-restore-the-originals)

---

## 1. Copy the image where the login screen can read it

The login screen runs as the `lightdm` user, which can't read files in your home folder, so the image
goes in a system folder:

```bash
IMG=~/Desktop/RedForge/assets/wallpapers/Sith-Darkside-Hacker.png     # or your own image
sudo install -D -m 644 "$IMG" /usr/share/backgrounds/redforge/"$(basename "$IMG")"
sudo chmod 755 /usr/share/backgrounds/redforge
WP=/usr/share/backgrounds/redforge/"$(basename "$IMG")"
ls -la "$WP"
```

The rest of this page uses `$WP` for that path — keep the same terminal open, or set it again.

## 2. Desktop wallpaper

Which desktop are you on?

```bash
echo "$XDG_CURRENT_DESKTOP"
```

### XFCE (Kali's default)

XFCE keeps one wallpaper per monitor and workspace. Set every one of them, zoomed to fill the screen
(`image-style` 5):

```bash
# note the current wallpaper(s) first, to restore later
xfconf-query -c xfce4-desktop -l | grep '/last-image$' | while read -r p; do
  printf '%s\t%s\n' "$p" "$(xfconf-query -c xfce4-desktop -p "$p")"
done | tee ~/.config/wallpaper.prev

xfconf-query -c xfce4-desktop -l | grep '/last-image$' | while read -r p; do
  xfconf-query -c xfce4-desktop -p "$p" -s "$WP"
  xfconf-query -c xfce4-desktop -p "${p%/last-image}/image-style" -s 5
done
```

Nothing listed (a brand-new profile)? Create the property for each monitor:

```bash
for m in $(xrandr --listmonitors | awk 'NR>1{print $NF}'); do
  xfconf-query -c xfce4-desktop -p "/backdrop/screen0/monitor$m/workspace0/last-image" -n -t string -s "$WP"
  xfconf-query -c xfce4-desktop -p "/backdrop/screen0/monitor$m/workspace0/image-style" -n -t int -s 5
done
```

Or with the mouse: right-click the desktop → **Desktop Settings** → pick the image, Style **Zoomed**,
and apply to every workspace.

### MATE (Parrot's default)

```bash
gsettings get org.mate.background picture-filename      # note the current one
gsettings set org.mate.background picture-filename "$WP"
gsettings set org.mate.background picture-options zoom
```

### GNOME

```bash
gsettings get org.gnome.desktop.background picture-uri  # note the current one
gsettings set org.gnome.desktop.background picture-uri "file://$WP"
gsettings set org.gnome.desktop.background picture-uri-dark "file://$WP"
gsettings set org.gnome.desktop.background picture-options zoom
```

### KDE Plasma

```bash
plasma-apply-wallpaperimage "$WP"
```

## 3. Login screen background

Which login screen?

```bash
ls /etc/lightdm/*greeter*.conf
readlink -f /etc/alternatives/lightdm-greeter
```

### LightDM GTK greeter (Kali)

Edit the `[greeter]` section of `/etc/lightdm/lightdm-gtk-greeter.conf`: point `background` at the
image and turn off `user-background` (otherwise the greeter shows each user's own desktop wallpaper
instead). Leave every other line alone.

```bash
f=/etc/lightdm/lightdm-gtk-greeter.conf
sudo cp -p "$f" "$f.redforge.bak"            # backup — do this only the first time
sudoedit "$f"
```

Inside `[greeter]`, make these two lines read (replace a commented `#background=` /
`#user-background=` line if there is one, or add them):

```ini
background = /usr/share/backgrounds/redforge/Sith-Darkside-Hacker.png
user-background = false
```

Or without an editor — replace an existing `background` line, then add `user-background` after it:

```bash
sudo sed -i -E "s|^#? *background *=.*|background = $WP|" "$f"
sudo sed -i -E '/^#? *user-background *=/d' "$f"
sudo sed -i -E "/^background = /a user-background = false" "$f"
grep -nE '^(background|user-background|theme-name)' "$f"
```

(If `grep` shows no `background` line, add both lines under `[greeter]` with `sudoedit`.)

### Slick greeter

Same idea in `/etc/lightdm/slick-greeter.conf`, section `[Greeter]`:

```ini
background=/usr/share/backgrounds/redforge/Sith-Darkside-Hacker.png
draw-user-backgrounds=false
```

```bash
sudo cp -p /etc/lightdm/slick-greeter.conf /etc/lightdm/slick-greeter.conf.redforge.bak
sudoedit /etc/lightdm/slick-greeter.conf
```

### GDM (GNOME's login screen)

Its background is part of the GNOME Shell theme — RedForge doesn't change it.

**See it:** lock the screen (Kali: `xflock4`) or log out. Restarting LightDM also works but ends your
session: `sudo systemctl restart lightdm`.

## 4. Restore the originals

```bash
# login screen
sudo cp -p /etc/lightdm/lightdm-gtk-greeter.conf.redforge.bak /etc/lightdm/lightdm-gtk-greeter.conf
# (Slick: sudo cp -p /etc/lightdm/slick-greeter.conf.redforge.bak /etc/lightdm/slick-greeter.conf)

# XFCE desktop — from the list saved in step 2
while IFS=$'\t' read -r p v; do
  xfconf-query -c xfce4-desktop -p "$p" -s "$v"
done < ~/.config/wallpaper.prev

# MATE / GNOME: set picture-filename / picture-uri back to the value you noted
```

The copied image in `/usr/share/backgrounds/redforge/` can stay, or remove it:
`sudo rm -r /usr/share/backgrounds/redforge`.
