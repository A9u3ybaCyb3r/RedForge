#!/bin/bash
# Table test for custom_normalize + custom_detect (the "Add a tool" install-check detection).
# Usage: custom-detect.sh <path-to-redforge>    Prints "PASS <what>" / "FAIL <what>" lines.
# shellcheck disable=SC1090,SC2034,SC2088,SC2016
set -u
RF="$1"; STATE_DIR=/nonexistent; TOOLS_DIR="$HOME/Desktop/Tools"; GO_BIN="$HOME/go/bin"
source <(sed -n '/^CUSTOM_FILE=/,/^# custom_find_dup /p' "$RF")
d() {  # command | name | expected check
  local got; got="$(custom_detect "$(custom_normalize "$1")" "$2")"
  if [ "$got" = "$3" ]; then echo "PASS check for: ${1//$'\n'/ ; } → ${3:-asks you}"; else echo "FAIL check for: ${1//$'\n'/ ; } — got '$got', expected '$3'"; fi
}
n() { local got; got="$(custom_normalize "$1")"; if [ "$got" = "$2" ]; then echo "PASS '$1' runs as '$2'"; else echo "FAIL '$1' → '$got', expected '$2'"; fi; }
d 'sudo apt install -y gobuster' Gobuster 'apt:gobuster'
d 'apt install gobuster' Gobuster 'apt:gobuster'
d 'sudo apt update && sudo apt-get install -y -t kali-rolling libfoo gobuster=3.6' Gobuster 'apt:gobuster'
d 'sudo apt install -y ./thing.deb' Thing ''
d 'pipx install netexec' NetExec 'pipx:netexec'
d 'pipx install --python python3.12 "certipy-ad[extra]==5.0"' Certipy 'pipx:certipy-ad'
d 'pipx install git+https://github.com/Pennyw0rth/NetExec.git@main' nxc 'pipx:NetExec'
d 'sudo apt install -y libkrb5-dev && pipx install foo' Foo 'pipx:foo'
d 'go install github.com/ropnop/kerbrute@latest' Kerbrute 'cmd:kerbrute file:~/go/bin/kerbrute'
d 'CGO_ENABLED=0 go install -v github.com/OJ/gobuster/v3@latest' Gobuster 'cmd:gobuster file:~/go/bin/gobuster'
d 'git clone --depth 1 https://github.com/a/Tool.git' Tool 'file:~/Desktop/Tools/Tool/.git'
d 'git clone https://github.com/a/Tool ~/opt/t && cd ~/opt/t && pip install -r requirements.txt' Tool 'file:~/opt/t/.git'
d $'cd sub\ngit clone https://github.com/a/b' B 'file:~/Desktop/Tools/sub/b/.git'
d 'cargo install rustscan' RustScan 'cmd:rustscan'
d 'sudo gem install evil-winrm' EvilWinRM 'cmd:evil-winrm'
d 'sudo npm install -g @scope/x' X ''
d 'curl -fL -o ~/.local/bin/foo https://x.y/foo && chmod +x ~/.local/bin/foo' Foo 'file:~/.local/bin/foo'
d 'curl -fsSL https://x.y/install.sh | bash' Foo ''
d 'make install' Foo ''
n 'apt install gobuster' 'sudo apt install -y gobuster'
n 'sudo apt-get install -qqy x' 'sudo apt-get install -qqy x'
n 'pipx install apt-thing' 'pipx install apt-thing'
