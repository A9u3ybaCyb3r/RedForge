# New VM setup by hand

Everything **New VM setup** (`./redforge newvm`, menu **SETUP → New VM setup**) does on a fresh Kali
VM, in the same order, written out as the commands you'd type yourself. Run them as your normal
user (not root); `sudo` is used where it's needed.

The script skips any step that's already done, so you can do the same: each step says how to check.

> On **Parrot** the Kali-only steps (signing key, `kali.sources`, kali-undercover, the LightDM theme,
> spike 2.9 and the SSH wide-compat file) don't apply — skip them. On **bare metal** the script asks
> before steps 6 (grub), 7 (SMBv1), 13 (power management) and 15 (legacy SSH algorithms) and
> defaults to **no**; do the same.

## Contents

1. [Kali archive signing key](#1-kali-archive-signing-key)
2. [Refresh the package lists](#2-refresh-the-package-lists)
3. [apt sources: deb-src + non-free-firmware](#3-apt-sources-deb-src--non-free-firmware)
4. [Quiet login banner (~/.hushlogin)](#4-quiet-login-banner-hushlogin)
5. [Let root use your X display](#5-let-root-use-your-x-display)
6. [grub: mitigations=off](#6-grub-mitigationsoff)
7. [smb.conf: allow SMBv1 clients](#7-smbconf-allow-smbv1-clients)
8. [binfmt_misc](#8-binfmt_misc)
9. [Remove kali-undercover](#9-remove-kali-undercover)
10. [LightDM dark theme](#10-lightdm-dark-theme)
11. [Base build and dev packages](#11-base-build-and-dev-packages)
12. [Everyday tools](#12-everyday-tools)
13. [rockyou.txt, PATH block, PC speaker, power management](#13-rockyoutxt-path-block-pc-speaker-power-management)
14. [nmap scripts](#14-nmap-scripts)
15. [SSH wide-compat client config](#15-ssh-wide-compat-client-config)
16. [Containers: Docker (or Podman) + compose](#16-containers-docker-or-podman--compose)
17. [Google Chrome, gowitness, httprobe, assetfinder](#17-google-chrome-gowitness-httprobe-assetfinder)
18. [waybackrust](#18-waybackrust)
19. [spike 2.9 (pinned)](#19-spike-29-pinned)
20. [The New-VM tool bundle](#20-the-new-vm-tool-bundle)
21. [Ghidra](#21-ghidra)
22. [VS Code](#22-vs-code)
23. [VM guest tools (or bare-metal hardware)](#23-vm-guest-tools-or-bare-metal-hardware)
24. [Clean up apt](#24-clean-up-apt)
25. [Your personal toolset](#25-your-personal-toolset)
26. [Wallpaper + login background (optional)](#26-wallpaper--login-background-optional)
27. [Reboot, then identity](#27-reboot-then-identity)

---

## 1. Kali archive signing key

Installs Kali's current repository key, but only if it's the genuine one (fingerprint check).

```bash
# Already done?  (prints the fingerprint if the key is installed)
gpg --show-keys --with-colons /usr/share/keyrings/kali-archive-keyring.gpg | grep -i 827C8569F2518CC677FECA1AED65462EC8D5E4C5

curl -fsSL -o /tmp/kali-archive-keyring.gpg https://archive.kali.org/archive-keyring.gpg
gpg --show-keys --with-colons /tmp/kali-archive-keyring.gpg | grep -i 827C8569F2518CC677FECA1AED65462EC8D5E4C5   # must print a line
sudo install -m 644 /tmp/kali-archive-keyring.gpg /usr/share/keyrings/kali-archive-keyring.gpg
rm /tmp/kali-archive-keyring.gpg
```

If the `grep` after the download prints nothing, **stop** — the file isn't Kali's key.

## 2. Refresh the package lists

```bash
sudo apt-get -y update
```

## 3. apt sources: deb-src + non-free-firmware

Enables source packages and the firmware component. Current Kali uses the deb822 file
`/etc/apt/sources.list.d/kali.sources`; older installs use `/etc/apt/sources.list`.

```bash
# deb822 format (current Kali)
f=/etc/apt/sources.list.d/kali.sources
sudo cp -n "$f" "$f.redforge.bak"                                   # backup (only the first time)
grep -qiE '^Types:.*deb-src' "$f" || sudo sed -i -E 's/^(Types:[[:space:]].*\bdeb)([[:space:]]*)$/\1 deb-src/I' "$f"
grep -qiE '^Components:.*non-free-firmware' "$f" || sudo sed -i -E 's/^(Components:.*)$/\1 non-free-firmware/I' "$f"
cat "$f"
```

```bash
# one-line format (older installs)
f=/etc/apt/sources.list
sudo cp -n "$f" "$f.redforge.bak"
sudo sed -i -E 's/^#\s*(deb-src https?:\/\/[^ ]+ kali-rolling.*)/\1/' "$f"
sudo sed -i -E '/kali-rolling/ { /non-free-firmware/! s/non-free([[:space:]]|$)/non-free non-free-firmware\1/ }' "$f"
```

## 4. Quiet login banner (~/.hushlogin)

```bash
touch ~/.hushlogin
```

## 5. Let root use your X display

Only in a graphical session, and only if `xhost` is installed — lets GUI tools started with `sudo`
open windows.

```bash
xhost +SI:localuser:root
```

## 6. grub: mitigations=off

Turns off the CPU Spectre/Meltdown mitigations for speed. Fine on a lab VM; **don't** do it on a
physical machine you care about.

```bash
grep -q 'mitigations=off' /etc/default/grub && echo "already set"
sudo cp -n /etc/default/grub /etc/default/grub.redforge.bak
sudo sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/ s/"$/ mitigations=off"/' /etc/default/grub
grep GRUB_CMDLINE_LINUX_DEFAULT /etc/default/grub
sudo update-grub
```

Takes effect after a reboot.

## 7. smb.conf: allow SMBv1 clients

Lets `smbclient`/`mount.cifs` talk to old SMBv1 hosts. Only if `/etc/samba/smb.conf` exists.

```bash
f=/etc/samba/smb.conf
grep -qi 'client min protocol = LANMAN1' "$f" && echo "already set"
sudo cp -n "$f" "$f.redforge.bak"
if grep -qiE '^\s*client min protocol' "$f"; then
  sudo sed -i -E 's/^\s*client min protocol =.*/   client min protocol = LANMAN1/I' "$f"
else
  sudo sed -i '/^\[global\]/a\   client min protocol = LANMAN1' "$f"
fi
```

## 8. binfmt_misc

Needed to run foreign-architecture binaries (e.g. with qemu-user). Modern systems mount it on demand.

```bash
[ -e /proc/sys/fs/binfmt_misc/status ] && echo "already mounted — nothing to do"

sudo modprobe binfmt_misc
sudo mount binfmt_misc
# VM only — make it permanent (backup first):
sudo cp -n /etc/fstab /etc/fstab.redforge.bak
grep -qi binfmt_misc /etc/fstab || echo 'binfmt_misc /proc/sys/fs/binfmt_misc binfmt_misc defaults 0 0' | sudo tee -a /etc/fstab
```

## 9. Remove kali-undercover

```bash
dpkg -s kali-undercover >/dev/null 2>&1 && sudo apt-get remove -y kali-undercover
```

## 10. LightDM dark theme

Only if the login screen still uses the light theme.

```bash
grep -q 'Kali-Light' /etc/lightdm/lightdm-gtk-greeter.conf && \
  sudo sed -i 's/Kali-Light/Kali-Dark/g' /etc/lightdm/lightdm-gtk-greeter.conf
```

## 11. Base build and dev packages

```bash
sudo apt install -y build-essential dkms "linux-headers-$(uname -r)" golang-go pipx \
  python3-venv python3-pip python3-setuptools python3-dev libssl-dev net-tools \
  dnsutils jq git curl wget unzip virt-what cifs-utils dbus-x11 seclists wordlists \
  autogen automake libu2f-udev libwacom-common libguestfs-tools nmap
```

If apt says a package "has no installation candidate" (for example `libu2f-udev` on some
releases), remove it from the line and run it again — the script skips those too.

## 12. Everyday tools

```bash
sudo apt install -y gedit htop locate flameshot sshuttle neo4j set gcc-mingw-w64-x86-64-win32 \
  python3-pyftpdlib python3-future enum4linux
```

(`python3-future` isn't packaged on every release — drop it if apt complains. Python 2 / pip2
modules are no longer installed: Python 2 is end-of-life.)

## 13. rockyou.txt, PATH block, PC speaker, power management

**rockyou.txt** — Kali ships it gzipped:

```bash
[ -f /usr/share/wordlists/rockyou.txt.gz ] && sudo gzip -df /usr/share/wordlists/rockyou.txt.gz
ls -la /usr/share/wordlists/rockyou.txt
```

**PATH block** — so pipx, Go, Rust and Nim tools are found. See
[02-dev-toolchains.md → The PATH block](02-dev-toolchains.md#the-path-block) for the exact lines to
add to `~/.zshrc` and `~/.bashrc`.

**Silence the PC speaker** (the terminal beep):

```bash
echo "blacklist pcspkr" | sudo tee /etc/modprobe.d/nobeep.conf
```

**Disable power management / screen lock** (lab VM convenience — on a physical machine this keeps a
laptop awake and unlocked). Run the block for your desktop:

```bash
# XFCE (Kali's default) — replaces the power-manager settings file
mkdir -p ~/.config/xfce4/xfconf/xfce-perchannel-xml
cat > ~/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml <<'XFCE_EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfce4-power-manager" version="1.0">
  <property name="xfce4-power-manager" type="empty">
    <property name="power-button-action" type="empty"/>
    <property name="show-panel-label" type="empty"/>
    <property name="show-tray-icon" type="bool" value="false"/>
    <property name="lock-screen-suspend-hibernate" type="bool" value="false"/>
    <property name="logind-handle-lid-switch" type="bool" value="false"/>
    <property name="blank-on-ac" type="int" value="0"/>
    <property name="dpms-on-ac-sleep" type="uint" value="0"/>
    <property name="dpms-on-ac-off" type="uint" value="0"/>
  <property name="dpms-enabled" type="bool" value="false"/>
  </property>
</channel>
XFCE_EOF
```

```bash
# MATE (Parrot's default)
gsettings set org.mate.screensaver idle-activation-enabled false
gsettings set org.mate.screensaver lock-enabled false
gsettings set org.mate.session idle-delay 0
gsettings set org.mate.power-manager sleep-display-ac 0
gsettings set org.mate.power-manager sleep-computer-ac 0
gsettings set org.mate.power-manager sleep-display-battery 0
gsettings set org.mate.power-manager sleep-computer-battery 0
gsettings set org.mate.power-manager button-power nothing
gsettings set org.mate.power-manager button-lid-ac nothing
```

```bash
# GNOME
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-timeout 0
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-timeout 0
gsettings set org.gnome.settings-daemon.plugins.power power-button-action nothing
gsettings set org.gnome.settings-daemon.plugins.power idle-brightness 0
gsettings set org.gnome.desktop.session idle-delay 0
gsettings set org.gnome.desktop.screensaver lock-enabled false
```

## 14. nmap scripts

Replaces two NSE scripts with the fixed upstream versions, then rebuilds the script database.

```bash
curl -fL -o /tmp/clamav-exec.nse https://raw.githubusercontent.com/nmap/nmap/049fc8a3ff9c36a6830f2edcc17f87bee7e9ae35/scripts/clamav-exec.nse
echo "34c7b72531cc6aa6b073c2a23c17903a2ff6b1e96d9419cc6536bdf91da020c9  /tmp/clamav-exec.nse" | sha256sum -c -
sudo install -m 644 /tmp/clamav-exec.nse /usr/share/nmap/scripts/clamav-exec.nse

curl -fL -o /tmp/http-shellshock.nse https://raw.githubusercontent.com/nmap/nmap/049fc8a3ff9c36a6830f2edcc17f87bee7e9ae35/scripts/http-shellshock.nse
echo "8593318a088dd8d400fc5da99bedd8ed5512ec81efaaa054430c27baf47c4662  /tmp/http-shellshock.nse" | sha256sum -c -
sudo install -m 644 /tmp/http-shellshock.nse /usr/share/nmap/scripts/http-shellshock.nse

sudo nmap --script-updatedb
```

## 15. SSH wide-compat client config

Lets your `ssh` client connect to old servers with legacy algorithms (client side only — the SSH
server isn't touched). Kali ships the file; this just enables it.

```bash
[ -f /etc/ssh/ssh_config.d/kali-wide-compat.conf ] && echo "already enabled"
sudo cp -f /usr/share/kali-defaults/etc/ssh/ssh_config.d/kali-wide-compat.conf /etc/ssh/ssh_config.d/kali-wide-compat.conf
```

## 16. Containers: Docker (or Podman) + compose

If neither engine is installed, the script asks which one (unattended runs take Docker).

**Docker:**

```bash
sudo apt install -y docker.io
# compose — the first of these your distro has:
sudo apt install -y docker-compose-v2 || sudo apt install -y docker-compose-plugin || sudo apt install -y docker-compose
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"      # log out and back in for this to apply
```

Members of the `docker` group are effectively root on the machine.

**Podman** (rootless, no daemon):

```bash
sudo apt install -y podman uidmap podman-compose
# optional — make 'docker …' commands run Podman:
sudo apt install -y podman-docker
```

**Already have an engine?** Just make sure compose is there: `podman-compose` for Podman, or the
compose package above for Docker.

## 17. Google Chrome, gowitness, httprobe, assetfinder

Chrome is what gowitness uses for screenshots (amd64 only).

```bash
command -v google-chrome || {
  curl -fL -o /tmp/google-chrome.deb https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
  sudo apt-get install -y /tmp/google-chrome.deb
  rm /tmp/google-chrome.deb
}
sudo apt install -y gowitness httprobe assetfinder
```

If one isn't in your distro's repos, the script builds it with Go instead:

```bash
go install github.com/sensepost/gowitness@v0.0.0-20261011045312-601c84367aaf
go install github.com/tomnomnom/httprobe@v0.1.2
go install github.com/tomnomnom/assetfinder@latest
```

## 18. waybackrust

```bash
curl -fL -o /tmp/waybackrust.tar.gz https://github.com/Neolex-Security/WaybackRust/releases/download/v0.2.12/waybackrust-x86_64-unknown-linux-gnu.tar.gz
echo "583f17de1b2f361680fb4b468dcfc78e76a52adc25e08c0513f92fada64db512  /tmp/waybackrust.tar.gz" | sha256sum -c -
sudo tar xzf /tmp/waybackrust.tar.gz -C /usr/local/bin waybackrust
sudo chmod +x /usr/local/bin/waybackrust
rm /tmp/waybackrust.tar.gz
```

## 19. spike 2.9 (pinned)

Kali-only. Installs spike 2.9 from the Kali archive and holds it there, because newer builds break
some fuzzing scripts.

```bash
dpkg -s spike 2>/dev/null | grep '^Version: 2.9-1kali6' && echo "already on 2.9"
curl -fL -o /tmp/spike_2.9-1kali6_amd64.deb https://old.kali.org/kali/pool/main/s/spike/spike_2.9-1kali6_amd64.deb
echo "cd0a8895f267c3f36c5674dbd489e1105bbeabba86650c437fd98db4a6b0252a  /tmp/spike_2.9-1kali6_amd64.deb" | sha256sum -c -
sudo apt-mark unhold spike
sudo apt-get install -y /tmp/spike_2.9-1kali6_amd64.deb
sudo apt-mark hold spike
rm /tmp/spike_2.9-1kali6_amd64.deb
```

## 20. The New-VM tool bundle

These tools are installed next. The exact commands for each one are in
[03-tools-by-category.md](03-tools-by-category.md):

Impacket (stable) · Impacket (latest) · NetExec · PEASS-ng · Chisel · proxychains-ng · Amass ·
sqlmap · Hydra · wfuzz · ffuf · Gobuster · enum4linux-ng · theHarvester · PlumHound · Remmina ·
xfreerdp3 · masscan · Naabu

## 21. Ghidra

Needs a Java JDK. The script takes the first one your distro has: `openjdk-25-jdk`,
`openjdk-23-jdk`, `openjdk-21-jdk`, `default-jdk`.

```bash
sudo apt install -y openjdk-25-jdk unzip
curl -fL -o /tmp/ghidra.zip https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip
echo "2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67  /tmp/ghidra.zip" | sha256sum -c -
mkdir -p /tmp/ghidra && unzip -qq -o /tmp/ghidra.zip -d /tmp/ghidra
sudo rm -rf /opt/ghidra && sudo mkdir -p /opt/ghidra
sudo mv /tmp/ghidra/ghidra_*/* /opt/ghidra/
sudo ln -sf /opt/ghidra/ghidraRun /usr/local/bin/ghidra
printf '[Desktop Entry]\nVersion=1.0\nName=Ghidra\nComment=Open-source reverse engineering tool\nExec=/opt/ghidra/ghidraRun\nIcon=/opt/ghidra/docs/images/GHIDRA_1.png\nTerminal=false\nType=Application\nCategories=Development;ReverseEngineering;\n' \
  | sudo tee /usr/share/applications/ghidra.desktop
rm -rf /tmp/ghidra /tmp/ghidra.zip
```

## 22. VS Code

Adds Microsoft's apt repository (key fingerprint checked first).

```bash
sudo apt install -y wget gpg apt-transport-https
curl -fsSL -o /tmp/microsoft.asc https://packages.microsoft.com/keys/microsoft.asc
gpg --show-keys /tmp/microsoft.asc          # fingerprint must be BC528686B50D79E339D3721CEB3E94ADBE1229CF
sudo mkdir -p /etc/apt/keyrings
gpg --dearmor < /tmp/microsoft.asc | sudo tee /etc/apt/keyrings/packages.microsoft.gpg >/dev/null
echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" \
  | sudo tee /etc/apt/sources.list.d/vscode.list
sudo apt update && sudo apt install -y code
rm /tmp/microsoft.asc
```

## 23. VM guest tools (or bare-metal hardware)

First the kernel headers (guest drivers are built against them):

```bash
sudo apt install -y "linux-headers-$(uname -r)"
systemd-detect-virt          # vmware / oracle / kvm / qemu / none
```

**VMware:**

```bash
dpkg -s fuse >/dev/null 2>&1 && sudo apt-get remove -y fuse     # conflicts with open-vm-tools
sudo apt-get install --reinstall -y open-vm-tools-desktop fuse3
```

**VirtualBox:**

```bash
sudo apt-get install --reinstall -y virtualbox-dkms virtualbox-guest-x11
sudo apt install -y dmidecode
sudo adduser "$USER" vboxsf        # shared folders; log out/in afterwards
```

The script also installs the Guest Additions ISO that matches your VirtualBox host version
(`./redforge vm-tools`). By hand: VirtualBox menu **Devices → Insert Guest Additions CD image**, then
`sudo sh /media/cdrom0/VBoxLinuxAdditions.run`. Reboot afterwards.

**QEMU/KVM:**

```bash
sudo apt-get install --reinstall -y spice-vdagent qemu-guest-agent
```

**Bare metal** runs the hardware setup instead (microcode, firmware, GPU/Wi-Fi drivers) — see
`./redforge hardware`; each part asks first.

## 24. Clean up apt

```bash
sudo apt-get -y autoremove
sudo apt-get -y --fix-broken install
```

## 25. Your personal toolset

The script asks *"Also install your personal toolset?"* and installs every tool in it. Your list is
saved in `~/.config/redforge/toolset.conf` (see it with `./redforge my-toolset`). The built-in
default list is:

Ligolo-ng · Rubeus · Mimikatz · PHP Reverse Shell · PKINITtools · pywhisker · targetedKerberoast ·
Sliver C2 · LaZagne · Sysinternals Suite · Certify · Updog · adidnsdump · SOAPy · adwsdomaindump ·
bofhound · Inveigh · DomainPasswordSpray · TREVORspray · SMB_Killer.py · UDPz · RustHound-CE ·
Penelope · rlwrap · Pre2k · BloodHound (GUI/CE) · BloodHound Control Scripts · BloodyAD · Naabu ·
Nuclei · httpx · katana · feroxbuster · Dirsearch · BloodBash

Each one's commands are in [03-tools-by-category.md](03-tools-by-category.md).

## 26. Wallpaper + login background (optional)

Asked up front (*"Also set the RedForge wallpaper … [Y/n]"*) and done at the end. Manual steps:
[../wallpaper/wallpaper-and-login-background.md](../wallpaper/wallpaper-and-login-background.md).

## 27. Reboot, then identity

```bash
sudo reboot
```

The reboot applies grub, the guest tools and the docker group. Next, replace the default `kali` user
and set your hostname: [../identity/username-and-hostname.md](../identity/username-and-hostname.md).
