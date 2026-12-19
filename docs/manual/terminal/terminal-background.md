# Change the terminal background by hand (QTerminal)

What `./redforge terminal` (menu **SYSTEM & MORE → Terminal background**) does, as plain steps.

Kali's terminal, QTerminal, uses the **Kali-Dark** color scheme: background `rgb(35,37,46)` at 95%
opacity, plus **5% terminal transparency** — that's why it looks grey and the wallpaper shows
through. RedForge installs its own scheme with a solid background and sets the transparency you
choose.

## Contents

1. [Quickest: with the mouse](#1-quickest-with-the-mouse)
2. [Install a RedForge color scheme](#2-install-a-redforge-color-scheme)
3. [Switch QTerminal to it](#3-switch-qterminal-to-it)
4. [Back to Kali's default](#4-back-to-kalis-default)
5. [The colors for each theme](#5-the-colors-for-each-theme)

---

## 1. Quickest: with the mouse

Right-click inside QTerminal → **Preferences** → **Appearance**:

- **Color scheme** — pick one (`WhiteOnBlack` and `GreenOnBlack` are solid black built-ins, or a
  `RedForge-…` one after step 2).
- **Terminal transparency** — `0 %` for a solid background; higher shows more wallpaper.

Click **OK**. It applies at once and is saved when QTerminal closes.

## 2. Install a RedForge color scheme

A scheme is a small text file in QTerminal's scheme folder. This one is `RedForge-Blood` (the
`blood` theme's near-black red); for another theme change the name and the `Background` /
`Foreground` lines using the [table below](#5-the-colors-for-each-theme).

```bash
sudo tee /usr/share/qtermwidget6/color-schemes/RedForge-Blood.colorscheme >/dev/null <<'EOF'
[General]
Description=RedForge Blood
Blur=false
Opacity=1

[Background]
Color=16,4,4

[BackgroundIntense]
Color=16,4,4

[Foreground]
Color=235,225,225

[ForegroundIntense]
Color=235,255,235

[Color0]
Color=0,0,0

[Color0Intense]
Color=110,110,110

[Color1]
Color=255,60,60

[Color1Intense]
Color=255,100,100

[Color2]
Color=0,215,0

[Color2Intense]
Color=0,255,70

[Color3]
Color=255,215,0

[Color3Intense]
Color=255,255,95

[Color4]
Color=80,150,255

[Color4Intense]
Color=120,180,255

[Color5]
Color=215,95,215

[Color5Intense]
Color=255,135,255

[Color6]
Color=0,215,215

[Color6Intense]
Color=95,255,255

[Color7]
Color=208,208,208

[Color7Intense]
Color=255,255,255
EOF
```

(Older releases use `/usr/share/qtermwidget5/color-schemes/` — check which folder exists.)

`Opacity=1` makes the scheme itself solid; how see-through the terminal is comes from
QTerminal's own transparency setting in step 3.

## 3. Switch QTerminal to it

Either pick it with the mouse ([step 1](#1-quickest-with-the-mouse)), or edit the settings file.
**Close every QTerminal window first** — QTerminal writes its settings back when it closes, which
would undo your edit. Run this from another terminal (e.g. `xfce4-terminal`, or a TTY with
Ctrl+Alt+F3):

```bash
pgrep -x qterminal && echo "QTerminal is still open — close it first"
f=~/.config/qterminal.org/qterminal.ini
cp -p "$f" "$f.bak.$(date +%s)"
sed -i 's/^colorScheme=.*/colorScheme=RedForge-Blood/; s/^TerminalTransparency=.*/TerminalTransparency=0/' "$f"
grep -E '^(colorScheme|TerminalTransparency)=' "$f"
```

Transparency is a percentage: `0` solid, `10` slightly see-through, `20` see-through, `35` very
see-through. Open QTerminal again to see it.

(RedForge does the same, but when QTerminal is open it waits in the background and writes the two
lines the moment the last QTerminal window closes.)

## 4. Back to Kali's default

```bash
f=~/.config/qterminal.org/qterminal.ini
sed -i 's/^colorScheme=.*/colorScheme=Kali-Dark/; s/^TerminalTransparency=.*/TerminalTransparency=5/' "$f"
```

(Again with QTerminal closed — or pick **Kali-Dark** and **5 %** in Preferences.) To remove a
RedForge scheme: `sudo rm /usr/share/qtermwidget6/color-schemes/RedForge-Blood.colorscheme`.

## 5. The colors for each theme

| Theme | Scheme name | Background | Foreground (text) |
|---|---|---|---|
| kali-red | RedForge-Kali-Red | 22,10,12 | 230,230,230 |
| matrix | RedForge-Matrix | 0,0,0 | 200,240,200 |
| red-team | RedForge-Red-Team | 20,6,8 | 235,230,230 |
| blue-team | RedForge-Blue-Team | 6,12,26 | 220,230,245 |
| purple-team | RedForge-Purple-Team | 16,8,26 | 230,225,245 |
| cyberpunk | RedForge-Cyberpunk | 14,4,24 | 235,235,255 |
| blood | RedForge-Blood | 16,4,4 | 235,225,225 |
| ghost | RedForge-Ghost | 14,14,16 | 225,225,225 |
| dracula | RedForge-Dracula | 40,42,54 | 248,248,242 |
| tokyo-night | RedForge-Tokyo-Night | 26,27,38 | 192,202,245 |
| (pure black) | RedForge-Black | 0,0,0 | 220,220,220 |

For `matrix` the `Color0Intense` line is `100,110,100`; everything else is the same as above.
