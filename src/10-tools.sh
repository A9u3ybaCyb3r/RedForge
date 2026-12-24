# ═════════════════════════════════════════════════════════════════
# TOOL DEFINITIONS
#
# Each tool has: a name, a one-line description, and an install_<key>
# function. The FIRST thing every install_<key> function does is an
# already-installed check appropriate to how that tool gets installed
# — see "Adding a new tool" in the documentation for the four patterns
# (apt / pipx / binary-on-PATH / downloaded-file) with naabu as the
# worked example (it combines an apt dependency + a go-install binary
# check).
# ═════════════════════════════════════════════════════════════════

declare -A TOOL_NAME
declare -A TOOL_DESC

CATEGORY_KEYS=(osint webapp phishing ad privesc c2 pivot recon web winpostex cloud opsec system optimize)
declare -A CATEGORY_LABEL=(
  [osint]="OSINT"
  [webapp]="Web App Pentesting"
  [phishing]="Phishing"
  [ad]="Active Directory Tools"
  [privesc]="Privilege Escalation"
  [c2]="Command & Control / Shells"
  [pivot]="Pivoting & Tunneling"
  [recon]="Reconnaissance & Scanning"
  [web]="Web & File Transfer"
  [winpostex]="Windows Post-Exploitation Binaries"
  [cloud]="Cloud (AWS)"
  [opsec]="OPSEC"
  [system]="System & Quality of Life"
  [optimize]="System Optimization (VM/Bare-Metal)"
)
declare -A CATEGORY_TOOLS=(
  [osint]="theharvester amass sherlock maigret ghunt metagoofil holehe shodan_cli bbot subfinder"
  [webapp]="ffuf sqlmap nuclei httpx katana feroxbuster wfuzz testssl arjun jwt_tool xsstrike webanalyze sslyze"
  [phishing]="gophish"
  [ad]="impacket_stable impacket bloodhound bloodhound_ctl bloodhound_cli bloodhound_py bloodbash bloodyad certipy_ad asrepcatcher ldapdomaindump adidnsdump group3r adrecon adpathfinder netexec sccmsecrets pre2k invoke_pre2kspray bofhound adexplorersnapshot pkinit_tools pywhisker targeted_kerberoast timeroast inveigh domain_password_spray coercer kerbrute enum4linux_ng sharphound rusthound soaphound soapy adwsdomaindump rubeus smbmap trevorspray pypykatz lsassy donpapi hekatomb pyldapsearch petitpotam krbrelayx plumhound pingcastle sharpldapmonitor sccmhound sift certify stifle add_altsecidmapping whisker sharpsccm cmloot dsinternals adcstemplate"
  [privesc]="peass_ng pspy linux_exploit_suggester seatbelt privesccheck set_userrights"
  [c2]="penelope sliver rlwrap php_reverse_shell chisel donut evilginx pypsrp hydra"
  [pivot]="ligolo_ng rdp2tcp remmina xfreerdp3"
  [recon]="naabu masscan gobuster dirsearch smb_killer udpz rustscan nessus"
  [web]="updog"
  [winpostex]="mimikatz lazagne sysinternals"
  [cloud]="aws_cli pacu"
  [opsec]="proxychains_ng"
  [system]="sublime_text terminator system_update"
  [optimize]="vm_guest_tools disable_power_mgmt silence_pcbeep"
)

# ── Active Directory ──────────────────────────────────────────
# ── Impacket: two side-by-side versions ────────────────────────
#   stable = the distro package (python3-impacket + impacket-scripts).
#            Commands are named impacket-*  (e.g. impacket-secretsdump).
#            This is the build most tools are tested against.
#   latest = newest release from PyPI, isolated in its own pipx venv.
#            Commands are named *.py        (e.g. secretsdump.py).
#            Newest can break some third-party tools — that's expected,
#            which is why both are kept. The command names don't collide.
imp_ver_stable() {
  local v; v="$(dpkg-query -W -f='${Version}' python3-impacket 2>/dev/null)" || return 1
  [ -n "$v" ] || return 1
  v="${v#*:}"; echo "${v%%-*}" | sed -E 's/\+.*//'
}
imp_ver_latest() {
  local py="${PIPX_HOME:-$HOME/.local/share/pipx}/venvs/impacket/bin/python"
  [ -x "$py" ] || return 1
  "$py" -I -c 'import importlib.metadata as m; print(m.version("impacket"))' 2>/dev/null
}
imp_ver_pypi() {   # newest published release (network, short timeout)
  curl -fsS -m 4 https://pypi.org/pypi/impacket/json 2>/dev/null \
    | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["info"]["version"])' 2>/dev/null
}
# " (v0.12.0)" suffix for the tool list badge
tool_version_suffix() {
  local v=""
  case "$1" in
    impacket_stable) v="$(imp_ver_stable)" ;;
    impacket)        v="$(imp_ver_latest)" ;;
    remmina)         v="$(rdp_ver_remmina)" ;;
    xfreerdp3)       v="$(rdp_ver_xfreerdp3)" ;;
  esac
  [ -n "$v" ] && printf ' %s(v%s)%s' "$DIM" "$v" "$NC"
}

cmd_impacket() {
  if [ "${1:-}" = "repair" ]; then
    ensure_sudo
    dry_or_run "Reinstalling distro Impacket (python3-impacket + impacket-scripts)" \
      sudo apt-get install --reinstall -y -qq python3-impacket impacket-scripts
    return $?
  fi
  local s l p
  s="$(imp_ver_stable)"; l="$(imp_ver_latest)"; p="$(imp_ver_pypi)"
  echo -e "${BOLD}Impacket${NC}\n"
  if [ -n "$s" ]; then
    echo -e "  ${GREEN}✔${NC} stable  v${s}   ${DIM}distro package · commands: impacket-<name>  (e.g. impacket-secretsdump)${NC}"
  else
    echo -e "  ${YELLOW}✘${NC} stable  not installed   ${DIM}→ ./${APP_CMD} install ad impacket_stable${NC}"
  fi
  if [ -n "$l" ]; then
    echo -e "  ${GREEN}✔${NC} latest  v${l}   ${DIM}pipx (PyPI) · commands: <name>.py  (e.g. secretsdump.py)${NC}"
  else
    echo -e "  ${YELLOW}✘${NC} latest  not installed   ${DIM}→ ./${APP_CMD} install ad impacket${NC}"
  fi
  if [ -n "$p" ]; then
    if [ -n "$l" ] && [ "$l" != "$p" ]; then
      echo -e "\n  ${YELLOW}!${NC} Newest on PyPI is v${p} — update with: ${GREEN}pipx upgrade impacket${NC}"
    else
      echo -e "\n  ${DIM}Newest on PyPI: v${p}${NC}"
    fi
  else
    echo -e "\n  ${DIM}(couldn't reach PyPI to check the newest version)${NC}"
  fi
  echo -e "  ${DIM}Use stable by default; reach for latest when a tool needs a newer attack/fix.${NC}\n"
}

TOOL_NAME[impacket_stable]="Impacket (stable)"
TOOL_DESC[impacket_stable]="Distro-packaged Impacket — the build most tools work with. Commands: impacket-secretsdump, impacket-GetUserSPNs, …"
TOOL_CHECK[impacket_stable]="apt:python3-impacket"
install_impacket_stable() {
  is_installed_apt python3-impacket && { skip "Impacket (stable)"; return 0; }
  apt_install_multi python3-impacket impacket-scripts
}

TOOL_NAME[impacket]="Impacket (latest)"
TOOL_DESC[impacket]="Newest Impacket from PyPI in an isolated pipx venv. Commands: secretsdump.py, GetUserSPNs.py, … Can break some tools — use alongside stable."
TOOL_CHECK[impacket]="pipx:impacket"
install_impacket() {
  is_installed_pipx impacket && { skip "Impacket (latest)"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing latest Impacket via pipx" pipx install impacket
  info "Latest Impacket commands end in .py (secretsdump.py); stable ones are impacket-* — they don't clash."
}

TOOL_NAME[bloodhound]="BloodHound (GUI/CE)"
TOOL_DESC[bloodhound]="Graph-based AD/Azure attack path analysis tool — self-hosted Community Edition web UI."
TOOL_CHECK[bloodhound]="func:check_installed_bloodhound"
# Container engine picked once per run and reused across the pull/up
# steps below — set by choose_container_engine(), not re-detected.
_bh_engine=""
_bh_compose=""
choose_container_engine() {
  local have_docker=0 have_podman=0
  is_installed_cmd docker && have_docker=1
  is_installed_cmd podman && have_podman=1

  if [ "$have_docker" -eq 1 ] && [ "$have_podman" -eq 0 ]; then
    _bh_engine="docker"
  elif [ "$have_podman" -eq 1 ] && [ "$have_docker" -eq 0 ]; then
    _bh_engine="podman"
  elif [ "$have_docker" -eq 1 ] && [ "$have_podman" -eq 1 ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Both Docker and Podman found — which should run BloodHound CE? [docker/podman]: ")" choice
    [[ "$choice" =~ ^[Pp] ]] && _bh_engine="podman" || _bh_engine="docker"
  else
    read -rp "$(echo -e "${CYAN}?${NC} Neither Docker nor Podman found — which should be installed? [docker/podman]: ")" choice
    if [[ "$choice" =~ ^[Pp] ]]; then
      _bh_engine="podman"
      apt_install_multi podman podman-compose
    else
      _bh_engine="docker"
      apt_install docker.io "https://docs.docker.com/engine/install/debian/" && \
        dry_or_run "Enabling Docker service" sudo systemctl enable --now docker
    fi
  fi

  if [ "$_bh_engine" = "docker" ]; then
    _bh_compose="sudo docker compose"
  elif is_installed_cmd podman-compose; then
    _bh_compose="podman-compose"
  else
    _bh_compose="podman compose"
  fi
  info "Using ${_bh_engine} (${_bh_compose}) for BloodHound CE"
}

# "Installed" here means either the apt package is present, or the
# docker-compose quickstart has already been laid down under TOOLS_DIR
# — covers both install paths install_bloodhound() below can take.
check_installed_bloodhound() {
  is_installed_apt bloodhound && return 0
  is_installed_file "$TOOLS_DIR/bloodhound-ce/docker-compose.yml" && return 0
  return 1
}

install_bloodhound() {
  check_installed_bloodhound && { skip "BloodHound (GUI/CE)"; return 0; }

  if apt-cache show bloodhound &>/dev/null; then
    dry_or_run "Installing bloodhound" sudo apt-get install -y -qq bloodhound
    info "Kali/Parrot apt package: run 'sudo bloodhound-setup' once (neo4j + postgres first-run), then 'sudo bloodhound' to start. UI: http://localhost:8080/ui/login"
    return 0
  fi

  warn "'bloodhound' isn't in this distro's apt repos (Kali and Parrot both ship it — other Debian derivatives may not) — using the official docker-compose quickstart instead."
  choose_container_engine
  check_tool curl curl
  ensure_dir "$TOOLS_DIR/bloodhound-ce"
  dry_or_run "Downloading BloodHound CE docker-compose.yml" bash -c \
    "rf_dl https://raw.githubusercontent.com/SpecterOps/BloodHound/main/examples/docker-compose/docker-compose.yml '$TOOLS_DIR/bloodhound-ce/docker-compose.yml'" || return 1
  dry_or_run "Pulling BloodHound CE images (${_bh_engine})" bash -c \
    "cd '$TOOLS_DIR/bloodhound-ce' && ${_bh_compose} pull"
  dry_or_run "Starting BloodHound CE (${_bh_engine})" bash -c \
    "cd '$TOOLS_DIR/bloodhound-ce' && ${_bh_compose} up -d"
  info "UI: http://localhost:8080/ui/login — initial admin password is in the logs:"
  echo "    cd '$TOOLS_DIR/bloodhound-ce' && ${_bh_compose} logs bloodhound | grep -i password"
}

TOOL_NAME[bloodhound_ctl]="BloodHound Control Scripts"
TOOL_DESC[bloodhound_ctl]="bloodhound-stop/-restart/-status wrappers in ~/.local/bin — the apt 'bloodhound' package ships only start + first-run setup, no stop/status of its own."
TOOL_CHECK[bloodhound_ctl]="file:$HOME/.local/bin/bloodhound-status"
install_bloodhound_ctl() {
  is_installed_file "$HOME/.local/bin/bloodhound-status" && { skip "BloodHound Control Scripts"; return 0; }
  ensure_dir "$HOME/.local/bin"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would write bloodhound-stop/-restart/-status to $HOME/.local/bin"
    return 0
  fi
  cat > "$HOME/.local/bin/bloodhound-stop" <<'EOF'
#!/bin/bash
if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
echo " Stopping bhapi..."; pkill -f '/bhapi' && echo "  stopped" || echo "  not running"
echo " Stopping neo4j..."; neo4j stop || true
echo " Done. PostgreSQL left running (systemctl stop postgresql to stop it too)."
EOF
  cat > "$HOME/.local/bin/bloodhound-restart" <<'EOF'
#!/bin/bash
if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
pkill -f '/bhapi' 2>/dev/null; sleep 1
exec bloodhound
EOF
  cat > "$HOME/.local/bin/bloodhound-status" <<'EOF'
#!/bin/bash
if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
echo "== neo4j ==";    neo4j status 2>/dev/null || echo "  not running"
echo "== bhapi ==";    pgrep -af bhapi || echo "  not running"
echo "== postgres =="; systemctl is-active postgresql
printf "== UI :8080 == "; curl -s -o /dev/null -w "HTTP %{http_code}\n" http://127.0.0.1:8080/ui/login
ss -tlnp | grep -E ':8080|:7474|:7687|:5432'
EOF
  chmod +x "$HOME/.local/bin/bloodhound-stop" "$HOME/.local/bin/bloodhound-restart" "$HOME/.local/bin/bloodhound-status"
  info "Added: bloodhound-stop, bloodhound-restart, bloodhound-status (~/.local/bin)"
}

TOOL_NAME[adidnsdump]="adidnsdump"
TOOL_DESC[adidnsdump]="Dumps AD-integrated DNS zones over LDAP — finds internal hostnames DNS recon alone would miss."
TOOL_CHECK[adidnsdump]="pipx:adidnsdump cmd:adidnsdump"
install_adidnsdump() {
  is_installed_pipx adidnsdump && { skip "adidnsdump"; return 0; }
  is_installed_cmd adidnsdump && { skip "adidnsdump"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing adidnsdump via pipx" pipx install adidnsdump
  info "Run 'adidnsdump -u <domain>\\\\<user> -p <pass> <dc-ip>' to dump the zone."
}

TOOL_NAME[bloodhound_cli]="BloodHound CLI"
TOOL_DESC[bloodhound_cli]="Official CLI for managing a self-hosted BloodHound Community Edition deployment."
TOOL_CHECK[bloodhound_cli]="file:$TOOLS_DIR/bloodhound-cli/bloodhound-cli"
install_bloodhound_cli() {
  is_installed_file "$TOOLS_DIR/bloodhound-cli/bloodhound-cli" && { skip "BloodHound CLI"; return 0; }
  arch_need "BloodHound CLI" "use the bloodhound package / docker compose instead" amd64 arm64 || return 0
  ensure_dir "$TOOLS_DIR/bloodhound-cli"
  dry_or_run "Downloading bloodhound-cli" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/bloodhound-cli/bloodhound-cli-linux-${ARCH_DEB}.tar.gz' https://github.com/SpecterOps/bloodhound-cli/releases/latest/download/bloodhound-cli-linux-${ARCH_DEB}.tar.gz" || return 1
  dry_or_run "Extracting bloodhound-cli" bash -c \
    "tar -xzf '$TOOLS_DIR/bloodhound-cli/bloodhound-cli-linux-${ARCH_DEB}.tar.gz' -C '$TOOLS_DIR/bloodhound-cli' && chmod +x '$TOOLS_DIR/bloodhound-cli/bloodhound-cli'"
  info "Binary at: $TOOLS_DIR/bloodhound-cli/bloodhound-cli (symlink to /usr/local/bin if you want it on PATH)"
}

TOOL_NAME[bloodhound_py]="BloodHound.py (CE Ingestor)"
TOOL_DESC[bloodhound_py]="Python ingestor that collects AD data for BloodHound CE — adds 'bloodhound-ce-python' to PATH."
TOOL_CHECK[bloodhound_py]="pipx:bloodhound-ce"
install_bloodhound_py() {
  is_installed_pipx bloodhound-ce && { skip "BloodHound.py (CE Ingestor)"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bloodhound-ce ingestor via pipx" pipx install bloodhound-ce
}

TOOL_NAME[bloodbash]="BloodBash"
TOOL_DESC[bloodbash]="Serverless BloodHound alternative — ingests the same collector output BloodHound does for quick AD enumeration, with no database or web UI to stand up."
TOOL_CHECK[bloodbash]="pipx:bloodbash cmd:bloodbash"
install_bloodbash() {
  is_installed_pipx bloodbash && { skip "BloodBash"; return 0; }
  is_installed_cmd bloodbash && { skip "BloodBash"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing BloodBash via pipx" pipx install "$(rf_git_spec https://github.com/DotNetRussell/BloodBash)"
}

TOOL_NAME[bloodyad]="BloodyAD"
TOOL_DESC[bloodyad]="AD privilege escalation framework for DACL abuse (ACL-based attacks like write permissions on objects)."
TOOL_CHECK[bloodyad]="pipx:bloodyad"
install_bloodyad() {
  is_installed_pipx bloodyad && { skip "BloodyAD"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bloodyAD via pipx" pipx install bloodyad
}

TOOL_NAME[certipy_ad]="Certipy"
TOOL_DESC[certipy_ad]="AD CS (Active Directory Certificate Services) enumeration and abuse tool — finds and exploits ESC1-style misconfigurations."
TOOL_CHECK[certipy_ad]="pipx:certipy-ad"
install_certipy_ad() {
  is_installed_pipx certipy-ad && { skip "Certipy"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Certipy via pipx" pipx install certipy-ad
}

TOOL_NAME[asrepcatcher]="ASRepCatcher"
TOOL_DESC[asrepcatcher]="Listens for and captures AS-REP hashes on the fly by manipulating DNS/timing during password-spray-style AS-REQs."
TOOL_CHECK[asrepcatcher]="pipx:ASRepCatcher cmd:asrepcatcher"
install_asrepcatcher() {
  is_installed_pipx ASRepCatcher && { skip "ASRepCatcher"; return 0; }
  is_installed_cmd asrepcatcher && { skip "ASRepCatcher"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing ASRepCatcher via pipx" pipx install "$(rf_git_spec https://github.com/Yaxxine7/ASRepCatcher)"
}

TOOL_NAME[ldapdomaindump]="ldapdomaindump"
TOOL_DESC[ldapdomaindump]="Dumps an AD domain via LDAP into human-readable HTML/JSON/greppable reports (users, groups, computers, policy)."
TOOL_CHECK[ldapdomaindump]="pipx:ldapdomaindump"
install_ldapdomaindump() {
  is_installed_pipx ldapdomaindump && { skip "ldapdomaindump"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing ldapdomaindump via pipx" pipx install ldapdomaindump
}

TOOL_NAME[netexec]="NetExec"
TOOL_DESC[netexec]="Swiss-army-knife network protocol pentesting tool (SMB/WinRM/LDAP/SSH/etc.) — spiritual successor to CrackMapExec."
TOOL_CHECK[netexec]="pipx:netexec"
install_netexec() {
  is_installed_pipx netexec && { skip "NetExec"; return 0; }
  check_tool pipx pipx
  # NetExec is not on PyPI ('pipx install netexec' finds nothing) — install the pinned GitHub commit
  dry_or_run "Installing NetExec via pipx" pipx install "$(rf_git_spec https://github.com/Pennyw0rth/NetExec)"
}

TOOL_NAME[sccmsecrets]="SCCMSecrets.py"
TOOL_DESC[sccmsecrets]="Exploits misconfigured SCCM (Configuration Manager) Policies/Network Access Accounts to extract credentials."
TOOL_CHECK[sccmsecrets]="file:$TOOLS_DIR/SCCMSecrets/.venv"
install_sccmsecrets() {
  is_installed_file "$TOOLS_DIR/SCCMSecrets/.venv" && { skip "SCCMSecrets.py"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning SCCMSecrets.py" rf_clone --quiet https://github.com/synacktiv/SCCMSecrets.git "$TOOLS_DIR/SCCMSecrets" || return 1
  ensure_py_venv
  dry_or_run "Creating venv for SCCMSecrets.py" python3 -m venv "$TOOLS_DIR/SCCMSecrets/.venv"
  dry_or_run "Installing SCCMSecrets.py requirements" bash -c \
    "'$TOOLS_DIR/SCCMSecrets/.venv/bin/pip' install -q -r '$TOOLS_DIR/SCCMSecrets/requirements.txt'"
  info "Run via: $TOOLS_DIR/SCCMSecrets/.venv/bin/python $TOOLS_DIR/SCCMSecrets/sccmsecrets.py"
}

TOOL_NAME[pre2k]="Pre2k"
TOOL_DESC[pre2k]="Finds and exploits pre-Windows 2000 compatible computer accounts with predictable default passwords."
TOOL_CHECK[pre2k]="pipx:pre2k"
install_pre2k() {
  is_installed_pipx pre2k && { skip "Pre2k"; return 0; }
  check_tool git git
  check_tool pipx pipx
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Pre2k" rf_clone --quiet https://github.com/garrettfoster13/pre2k.git "$TOOLS_DIR/pre2k" || return 1
  dry_or_run "Installing Pre2k via pipx" bash -c "cd '$TOOLS_DIR/pre2k' && pipx install ."
}

TOOL_NAME[bofhound]="bofhound"
TOOL_DESC[bofhound]="Parses Beacon Object File (BOF) output from Cobalt Strike/Sliver AD collection into BloodHound-importable JSON — OPSEC-friendly ingestion."
TOOL_CHECK[bofhound]="pipx:bofhound"
install_bofhound() {
  is_installed_pipx bofhound && { skip "bofhound"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bofhound via pipx" pipx install bofhound
}

TOOL_NAME[pkinit_tools]="PKINITtools"
TOOL_DESC[pkinit_tools]="gettgtpkinit / getnthash / gets4uticket — Kerberos PKINIT abuse scripts (certificate-based auth attacks)."
TOOL_CHECK[pkinit_tools]="file:$HOME/.local/bin/gettgtpkinit.py"
install_pkinit_tools() {
  is_installed_file "$HOME/.local/bin/gettgtpkinit.py" && { skip "PKINITtools"; return 0; }
  ensure_dir "$HOME/.local/bin"
  for f in gettgtpkinit.py getnthash.py gets4uticket.py; do
    dry_or_run "Downloading ${f}" bash -c \
      "rf_wget -q -O '$HOME/.local/bin/${f}' https://raw.githubusercontent.com/dirkjanm/PKINITtools/refs/heads/master/${f} && chmod +x '$HOME/.local/bin/${f}'" || return 1
  done
}

TOOL_NAME[pywhisker]="pywhisker"
TOOL_DESC[pywhisker]="Abuses msDS-KeyCredentialLink for Shadow Credentials attacks (adds attacker-controlled certs to an account)."
TOOL_CHECK[pywhisker]="file:$HOME/.local/bin/pywhisker.py"
install_pywhisker() {
  is_installed_file "$HOME/.local/bin/pywhisker.py" && { skip "pywhisker"; return 0; }
  ensure_dir "$HOME/.local/bin"
  dry_or_run "Downloading pywhisker.py" bash -c \
    "rf_wget -q -O '$HOME/.local/bin/pywhisker.py' https://raw.githubusercontent.com/ShutdownRepo/pywhisker/refs/heads/main/pywhisker/pywhisker.py && chmod +x '$HOME/.local/bin/pywhisker.py'" || return 1
}

TOOL_NAME[targeted_kerberoast]="targetedKerberoast"
TOOL_DESC[targeted_kerberoast]="Kerberoasts accounts without needing an SPN-granting privilege — requests service tickets for accounts you specify."
TOOL_CHECK[targeted_kerberoast]="file:$HOME/.local/bin/targetedKerberoast.py"
install_targeted_kerberoast() {
  is_installed_file "$HOME/.local/bin/targetedKerberoast.py" && { skip "targetedKerberoast"; return 0; }
  ensure_dir "$HOME/.local/bin"
  dry_or_run "Downloading targetedKerberoast.py" bash -c \
    "rf_wget -q -O '$HOME/.local/bin/targetedKerberoast.py' https://raw.githubusercontent.com/ShutdownRepo/targetedKerberoast/refs/heads/main/targetedKerberoast.py && chmod +x '$HOME/.local/bin/targetedKerberoast.py'" || return 1
}

TOOL_NAME[inveigh]="Inveigh"
TOOL_DESC[inveigh]="Windows-side LLMNR/NBNS/mDNS spoofer and man-in-the-middle tool (C#/PowerShell, run on a Windows host/relay point)."
TOOL_CHECK[inveigh]="file:$TOOLS_DIR/Inveigh/.git"
install_inveigh() {
  is_installed_file "$TOOLS_DIR/Inveigh/.git" && { skip "Inveigh"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Inveigh" rf_clone --quiet https://github.com/Kevin-Robertson/Inveigh "$TOOLS_DIR/Inveigh" || return 1
  info "Inveigh is a Windows tool — copy the repo's compiled binary or .ps1 to your target/relay Windows host."
}

TOOL_NAME[domain_password_spray]="DomainPasswordSpray"
TOOL_DESC[domain_password_spray]="PowerShell script for password-spraying an AD domain (respects lockout policy)."
TOOL_CHECK[domain_password_spray]="file:$TOOLS_DIR/windows-scripts/DomainPasswordSpray.ps1"
install_domain_password_spray() {
  is_installed_file "$TOOLS_DIR/windows-scripts/DomainPasswordSpray.ps1" && { skip "DomainPasswordSpray"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-scripts"
  dry_or_run "Downloading DomainPasswordSpray.ps1" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/windows-scripts/DomainPasswordSpray.ps1' https://raw.githubusercontent.com/dafthack/DomainPasswordSpray/master/DomainPasswordSpray.ps1" || return 1
}

TOOL_NAME[coercer]="Coercer"
TOOL_DESC[coercer]="Automates authentication-coercion attacks (PetitPotam-style) against a list of targets to force them to auth to you."
TOOL_CHECK[coercer]="pipx:coercer"
install_coercer() {
  is_installed_pipx coercer && { skip "Coercer"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Coercer via pipx" pipx install coercer
}

TOOL_NAME[kerbrute]="Kerbrute"
TOOL_DESC[kerbrute]="Fast Kerberos pre-auth username enumeration and password spraying — no lockout-triggering LDAP/SMB binds."
TOOL_CHECK[kerbrute]="cmd:kerbrute file:$GO_BIN/kerbrute"
install_kerbrute() {
  if is_installed_cmd kerbrute || is_installed_file "$GO_BIN/kerbrute"; then
    skip "Kerbrute"
    return 0
  fi
  check_tool go golang-go
  dry_or_run "Installing kerbrute via go install" go install "$(rf_go_spec github.com/ropnop/kerbrute)"
  go_path_to_zshrc
}

TOOL_NAME[enum4linux_ng]="enum4linux-ng"
TOOL_DESC[enum4linux_ng]="Modernized SMB/AD enumeration (users, groups, shares, policy) — actively maintained successor to enum4linux."
TOOL_CHECK[enum4linux_ng]="apt:enum4linux-ng"
install_enum4linux_ng() {
  is_installed_apt enum4linux-ng && { skip "enum4linux-ng"; return 0; }
  apt_install enum4linux-ng "pipx install git+https://github.com/cddmp/enum4linux-ng  (not on PyPI)"
}

TOOL_NAME[sharphound]="SharpHound"
TOOL_DESC[sharphound]="Official native Windows BloodHound collector — an OPSEC-tunable alternative to the Python ingestor for on-host collection."
TOOL_CHECK[sharphound]="file:$TOOLS_DIR/windows-bins/SharpHound.zip"
install_sharphound() {
  is_installed_file "$TOOLS_DIR/windows-bins/SharpHound.zip" && { skip "SharpHound"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading SharpHound" bash -c \
    "u=\$(rf_gh_asset SpecterOps/SharpHound 'SharpHound_v[0-9.]*_windows_x86\\.zip') && [ -n \"\$u\" ] && rf_dl \"\$u\" '$TOOLS_DIR/windows-bins/SharpHound.zip'" || return 1
  info "Windows tool — copy SharpHound.exe/.ps1 from the zip to your target/relay Windows host."
}

TOOL_NAME[rubeus]="Rubeus"
TOOL_DESC[rubeus]="Kerberos ticket abuse toolkit (ticket requests/renewal, kerberoasting, ASREPRoasting, ticket harvesting) — .NET, standard Impacket companion."
TOOL_CHECK[rubeus]="file:$TOOLS_DIR/Rubeus/.git"
install_rubeus() {
  is_installed_file "$TOOLS_DIR/Rubeus/.git" && { skip "Rubeus"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Rubeus" rf_clone --quiet https://github.com/GhostPack/Rubeus "$TOOLS_DIR/Rubeus" || return 1
  info "GhostPack ships source only (by design, to avoid stale AV signatures on prebuilt binaries)."
  info "Build with Visual Studio or 'msbuild Rubeus.sln' on a Windows dev box, then transfer the compiled .exe."
}

TOOL_NAME[group3r]="Group3r"
TOOL_DESC[group3r]="Enumerates AD Group Policy Objects (GPOs) and flags misconfigurations — run from a domain-joined Windows host."
TOOL_CHECK[group3r]="file:$TOOLS_DIR/windows-bins/Group3r.exe"
install_group3r() {
  is_installed_file "$TOOLS_DIR/windows-bins/Group3r.exe" && { skip "Group3r"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading Group3r.exe" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/windows-bins/Group3r.exe' https://github.com/Group3r/Group3r/releases/latest/download/Group3r.exe" || return 1
  info "Windows tool — run from a domain-joined host, e.g. Group3r.exe -f out.log"
}

TOOL_NAME[adrecon]="ADRecon"
TOOL_DESC[adrecon]="One-pass PowerShell extraction of ACLs, GPOs, trusts, and CA templates into a single Excel report — run on a domain host."
TOOL_CHECK[adrecon]="file:$TOOLS_DIR/ADRecon/.git"
install_adrecon() {
  is_installed_file "$TOOLS_DIR/ADRecon/.git" && { skip "ADRecon"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning ADRecon" rf_clone --quiet https://github.com/adrecon/ADRecon "$TOOLS_DIR/ADRecon" || return 1
  info "Windows tool — copy ADRecon.ps1 to a domain-joined host and run it there."
}

TOOL_NAME[adpathfinder]="AD-PathFinder"
TOOL_DESC[adpathfinder]="Attack-path mapping across AD, ADCS, SCCM, and MSSQL on top of BloodHound CE + OpenGraph data — finds the choke points that collapse the most attack paths at once."
# Python package: installed into its own venv via 'pip install -e .',
# so the venv (not the bare clone) is the "installed" marker.
TOOL_CHECK[adpathfinder]="file:$TOOLS_DIR/AD-PathFinder/.venv"
install_adpathfinder() {
  is_installed_file "$TOOLS_DIR/AD-PathFinder/.venv" && { skip "AD-PathFinder"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning AD-PathFinder" rf_clone --quiet https://github.com/NetSPI/AD-PathFinder.git "$TOOLS_DIR/AD-PathFinder" || return 1
  ensure_py_venv
  dry_or_run "Creating venv for AD-PathFinder" python3 -m venv "$TOOLS_DIR/AD-PathFinder/.venv"
  dry_or_run "Installing AD-PathFinder (editable)" bash -c \
    "cd '$TOOLS_DIR/AD-PathFinder' && '$TOOLS_DIR/AD-PathFinder/.venv/bin/pip' install -q -e ."
  info "Run via: $TOOLS_DIR/AD-PathFinder/.venv/bin/adpathfinder --help (or activate the venv first)"
}

TOOL_NAME[invoke_pre2kspray]="Invoke-Pre2kSpray"
TOOL_DESC[invoke_pre2kspray]="Low-noise pre2k-style password spray (PowerShell) that skips actively-rotating (recently password-changed) computer accounts."
TOOL_CHECK[invoke_pre2kspray]="file:$TOOLS_DIR/windows-scripts/Pre2kSpray.ps1"
install_invoke_pre2kspray() {
  is_installed_file "$TOOLS_DIR/windows-scripts/Pre2kSpray.ps1" && { skip "Invoke-Pre2kSpray"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-scripts"
  dry_or_run "Downloading Pre2kSpray.ps1" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/windows-scripts/Pre2kSpray.ps1' https://raw.githubusercontent.com/eversinc33/Invoke-Pre2kSpray/main/Pre2kSpray.ps1" || return 1
}

TOOL_NAME[adexplorersnapshot]="ADExplorerSnapshot.py"
TOOL_DESC[adexplorersnapshot]="Converts a Microsoft-signed AD Explorer snapshot into BloodHound JSON — collect with a legitimate tool, avoid offensive-collector signatures."
TOOL_CHECK[adexplorersnapshot]="pipx:adexplorersnapshot cmd:adexplorersnapshot"
install_adexplorersnapshot() {
  is_installed_pipx adexplorersnapshot && { skip "ADExplorerSnapshot.py"; return 0; }
  is_installed_cmd adexplorersnapshot && { skip "ADExplorerSnapshot.py"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing ADExplorerSnapshot.py via pipx" pipx install "$(rf_git_spec https://github.com/c3c/ADExplorerSnapshot.py.git)"
}

TOOL_NAME[timeroast]="Timeroast"
TOOL_DESC[timeroast]="Retrieves unauthenticated MS-SNTP hashes for every machine account via NTP, for offline cracking — no domain creds needed."
TOOL_CHECK[timeroast]="file:$TOOLS_DIR/Timeroast/timeroast.py"
install_timeroast() {
  is_installed_file "$TOOLS_DIR/Timeroast/timeroast.py" && { skip "Timeroast"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Timeroast" rf_clone --quiet https://github.com/SecuraBV/Timeroast "$TOOLS_DIR/Timeroast" || return 1
  info "Linux tool — run: sudo python3 $TOOLS_DIR/Timeroast/timeroast.py <DC-IP>"
}

TOOL_NAME[rusthound]="RustHound-CE"
TOOL_DESC[rusthound]="Cross-platform (Rust) BloodHound Community Edition collector — runs from a Linux attack box, no Windows foothold needed."
TOOL_CHECK[rusthound]="cmd:rusthound-ce file:$TOOLS_DIR/rusthound-ce/rusthound-ce"
install_rusthound() {
  if is_installed_cmd rusthound-ce || is_installed_file "$TOOLS_DIR/rusthound-ce/rusthound-ce"; then
    skip "RustHound-CE"
    return 0
  fi
  arch_need "RustHound-CE" "build it: cargo install rusthound-ce" amd64 arm64 || return 0
  local rh_arch="x86_64"; [ "$ARCH_DEB" = arm64 ] && rh_arch="arm64"
  ensure_dir "$TOOLS_DIR/rusthound-ce"
  dry_or_run "Downloading RustHound-CE (Linux $rh_arch)" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/rusthound-ce/rusthound-ce-linux.tar.gz' https://github.com/g0h4n/RustHound-CE/releases/latest/download/rusthound-ce-Linux-gnu-${rh_arch}.tar.gz" || return 1
  dry_or_run "Extracting RustHound-CE" bash -c \
    "tar -xzf '$TOOLS_DIR/rusthound-ce/rusthound-ce-linux.tar.gz' -C '$TOOLS_DIR/rusthound-ce' && chmod +x '$TOOLS_DIR/rusthound-ce/rusthound-ce' 2>/dev/null || true"
  info "Linux collector — run: $TOOLS_DIR/rusthound-ce/rusthound-ce -d <domain> -u <user> -p <pass> -c All --zip"
}

TOOL_NAME[soaphound]="SOAPHound"
TOOL_DESC[soaphound]="Collects AD data via Active Directory Web Services (ADWS) instead of direct LDAP — a quieter network footprint. C#, run on Windows."
TOOL_CHECK[soaphound]="file:$TOOLS_DIR/SOAPHound/.git"
install_soaphound() {
  is_installed_file "$TOOLS_DIR/SOAPHound/.git" && { skip "SOAPHound"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning SOAPHound" rf_clone --quiet https://github.com/FalconForceTeam/SOAPHound "$TOOLS_DIR/SOAPHound" || return 1
  info "Source only — build with 'dotnet build -c Release', then transfer SOAPHound.exe to a domain host."
}

TOOL_NAME[soapy]="SOAPy"
TOOL_DESC[soapy]="Offensive Active Directory Web Services (ADWS) interaction over a SOCKS5 proxy — enumerate/act through ADWS from a pivot instead of direct LDAP."
# Entry-point command is 'SOAPy' (capitalized); the pipx package name
# can normalize either way, so check the command plus both casings.
TOOL_CHECK[soapy]="cmd:SOAPy pipx:SOAPy pipx:soapy"
install_soapy() {
  is_installed_cmd SOAPy && { skip "SOAPy"; return 0; }
  is_installed_pipx SOAPy && { skip "SOAPy"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing SOAPy via pipx" pipx install "$(rf_git_spec https://github.com/logangoins/SOAPy)"
  info "Run 'SOAPy -h' to get started (needs a SOCKS5 proxy to the target's ADWS)."
}

TOOL_NAME[adwsdomaindump]="adwsdomaindump"
TOOL_DESC[adwsdomaindump]="Dumps Active Directory information via ADWS (SOAP) rather than LDAP, for a quieter, more evasion-friendly collection footprint."
TOOL_CHECK[adwsdomaindump]="pipx:adwsdomaindump cmd:adwsdomaindump"
install_adwsdomaindump() {
  is_installed_pipx adwsdomaindump && { skip "adwsdomaindump"; return 0; }
  is_installed_cmd adwsdomaindump && { skip "adwsdomaindump"; return 0; }
  check_tool git git
  check_tool pipx pipx
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning adwsdomaindump" rf_clone --quiet https://github.com/mverschu/adwsdomaindump "$TOOLS_DIR/adwsdomaindump" || return 1
  dry_or_run "Installing adwsdomaindump via pipx" bash -c "cd '$TOOLS_DIR/adwsdomaindump' && pipx install ."
  info "Run 'adwsdomaindump -h' to get started."
}

# ── Command & Control / Shells ────────────────────────────────
TOOL_NAME[penelope]="Penelope"
TOOL_DESC[penelope]="Modern netcat replacement / shell handler for RCE post-exploitation — auto-upgrades shells, logging, more."
TOOL_CHECK[penelope]="pipx:penelope-shell-handler cmd:penelope"
install_penelope() {
  is_installed_pipx penelope-shell-handler && { skip "Penelope"; return 0; }
  is_installed_cmd penelope && { skip "Penelope"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Penelope via pipx" pipx install "$(rf_git_spec https://github.com/brightio/penelope)"
}

TOOL_NAME[sliver]="Sliver C2"
TOOL_DESC[sliver]="Full-featured, open-source C2 framework (Cobalt Strike-style implants, cross-platform)."
TOOL_CHECK[sliver]="cmd:sliver-server"
install_sliver() {
  is_installed_cmd sliver-server && { skip "Sliver C2"; return 0; }
  if apt_available sliver; then
    apt_install sliver || return 1
  else
    check_tool curl curl
    local script
    if [ "$DRY_RUN" = true ]; then
      echo -e "${DIM}[dry-run]${NC} 'sliver' isn't in this distro's apt repos — would download https://sliver.sh/install, show its sha256 and ask before running it as root (--allow-unverified skips the question)"
    else
      script="$(rf_remote_script https://sliver.sh/install)" || return 1
      dry_or_run "Installing Sliver C2 (vendor script)" sudo bash "$script"; local rc=$?
      rm -f "$script"; [ $rc -eq 0 ] || return $rc
    fi
  fi
  dry_or_run "Enabling Sliver service" sudo systemctl enable sliver
  apt_install mingw-w64 "https://www.mingw-w64.org/ (needed for Windows payload builds)"
}

TOOL_NAME[rlwrap]="rlwrap"
TOOL_DESC[rlwrap]="Readline wrapper — gives raw netcat shells command history and arrow-key line editing before you upgrade them."
TOOL_CHECK[rlwrap]="apt:rlwrap"
install_rlwrap() {
  is_installed_apt rlwrap && { skip "rlwrap"; return 0; }
  apt_install rlwrap "https://github.com/hanslub42/rlwrap (./configure && make && sudo make install)"
}

TOOL_NAME[php_reverse_shell]="PHP Reverse Shell"
TOOL_DESC[php_reverse_shell]="Single-file PHP reverse shell script for web app RCE / file upload exploitation."
TOOL_CHECK[php_reverse_shell]="file:$TOOLS_DIR/shells/php_reverse_shell.php"
install_php_reverse_shell() {
  is_installed_file "$TOOLS_DIR/shells/php_reverse_shell.php" && { skip "PHP Reverse Shell"; return 0; }
  ensure_dir "$TOOLS_DIR/shells"
  dry_or_run "Downloading php_reverse_shell.php" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/shells/php_reverse_shell.php' https://raw.githubusercontent.com/ivan-sincek/php-reverse-shell/refs/heads/master/src/reverse/php_reverse_shell.php" || return 1
}

TOOL_NAME[chisel]="Chisel"
TOOL_DESC[chisel]="Single-binary fast TCP/UDP tunneling over HTTP — pairs with Ligolo-ng for pivoting into hosts already reached via C2."
TOOL_CHECK[chisel]="file:$TOOLS_DIR/chisel"
install_chisel() {
  is_installed_file "$TOOLS_DIR/chisel" && { skip "Chisel"; return 0; }
  arch_need "Chisel" "go install github.com/jpillora/chisel@latest" amd64 arm64 || return 0
  ensure_dir "$TOOLS_DIR"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest Chisel release from the GitHub API and download+extract its linux_${ARCH_DEB} binary"
  else
    check_tool curl curl
    local url
    url="$(rf_gh_asset jpillora/chisel "linux_${ARCH_DEB}\\.gz")"
    if [ -z "$url" ]; then
      error "Couldn't resolve the latest Chisel linux_${ARCH_DEB} release asset from the GitHub API — check network/rate limits and try again."
      return 1
    fi
    run_step "Downloading Chisel" rf_wget -q -O "$TOOLS_DIR/chisel.gz" "$url" || return 1
    run_step "Extracting Chisel" gunzip -f "$TOOLS_DIR/chisel.gz"
    run_step "Making chisel executable" chmod +x "$TOOLS_DIR/chisel"
  fi
  info "Binary at $TOOLS_DIR/chisel — symlink to /usr/local/bin if you want it on PATH."
}

TOOL_NAME[donut]="Donut"
TOOL_DESC[donut]="Converts PE/.NET assemblies into position-independent shellcode — used to build custom Sliver stagers/loaders."
TOOL_CHECK[donut]="file:$TOOLS_DIR/donut/donut"
install_donut() {
  is_installed_file "$TOOLS_DIR/donut/donut" && { skip "Donut"; return 0; }
  check_tool git git
  check_tool make make
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Donut" rf_clone --quiet https://github.com/TheWover/donut.git "$TOOLS_DIR/donut" || return 1
  dry_or_run "Building Donut" bash -c "cd '$TOOLS_DIR/donut' && make"
  info "Binary at $TOOLS_DIR/donut/donut"
}

TOOL_NAME[evilginx]="Evilginx"
TOOL_DESC[evilginx]="Reverse-proxy phishing framework for session/token capture (bypasses simple MFA) — often the initial-access step feeding a C2 op."
TOOL_CHECK[evilginx]="file:$TOOLS_DIR/evilginx2/build/evilginx"
install_evilginx() {
  is_installed_file "$TOOLS_DIR/evilginx2/build/evilginx" && { skip "Evilginx"; return 0; }
  check_tool git git
  check_tool go golang-go
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Evilginx" rf_clone --quiet https://github.com/kgretzky/evilginx2.git "$TOOLS_DIR/evilginx2" || return 1
  dry_or_run "Building Evilginx" bash -c "cd '$TOOLS_DIR/evilginx2' && make"
  info "Binary + phishlets/redirectors at $TOOLS_DIR/evilginx2/build — run 'sudo ./evilginx' from that directory."
}

# ── Pivoting & Tunneling ───────────────────────────────────────
TOOL_NAME[ligolo_ng]="Ligolo-ng"
TOOL_DESC[ligolo_ng]="Tunneling/pivoting tool using TUN interfaces — reach internal networks through a compromised host."
TOOL_CHECK[ligolo_ng]="file:$TOOLS_DIR/ligolo-ng/ligolo-ng_proxy_linux_${ARCH_DEB}.tar.gz"
install_ligolo_ng() {
  is_installed_file "$TOOLS_DIR/ligolo-ng/ligolo-ng_proxy_linux_${ARCH_DEB}.tar.gz" && { skip "Ligolo-ng"; return 0; }
  arch_need "Ligolo-ng" "go install github.com/nicocha30/ligolo-ng/cmd/proxy@latest" amd64 arm64 || return 0
  ensure_dir "$TOOLS_DIR/ligolo-ng"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest Ligolo-ng release from the GitHub API and download its linux_${ARCH_DEB} proxy tarball + windows_amd64 agent zip"
  else
    check_tool curl curl
    # Resolve the latest release instead of pinning a version that goes
    # stale — one API call, then pull the proxy (Linux) and agent
    # (Windows) amd64 assets out of it.
    local proxy_url agent_url
    proxy_url="$(rf_gh_asset nicocha30/ligolo-ng "proxy_[^\"]*_linux_${ARCH_DEB}\\.tar\\.gz")"
    agent_url="$(rf_gh_asset nicocha30/ligolo-ng 'agent_[^"]*_windows_amd64\.zip')"
    if [ -z "$proxy_url" ] || [ -z "$agent_url" ]; then
      error "Couldn't resolve the latest Ligolo-ng release assets from the GitHub API — check network/rate limits and try again."
      return 1
    fi
    run_step "Downloading ligolo-ng proxy (Linux)" rf_wget -q -O "$TOOLS_DIR/ligolo-ng/ligolo-ng_proxy_linux_${ARCH_DEB}.tar.gz" "$proxy_url" || return 1
    run_step "Downloading ligolo-ng agent (Windows)" rf_wget -q -O "$TOOLS_DIR/ligolo-ng/ligolo-ng_agent_windows_amd64.zip" "$agent_url" || return 1
  fi
  info "Extract the proxy tarball locally; drop the agent zip's .exe on the target."
}

# ── Reconnaissance & Scanning ──────────────────────────────────
#
# NAABU — the worked "adding a new tool" example in the docs. Notice
# it checks TWO things: the go-installed binary itself (not on PATH
# until ~/.zshrc is re-sourced, so we check the file directly rather
# than `command -v`), separate from its apt dependency (libpcap-dev),
# which check_tool already handles on its own.
TOOL_NAME[naabu]="Naabu"
TOOL_DESC[naabu]="Fast Go-based port scanner from ProjectDiscovery — built for chaining into other recon tools."
TOOL_CHECK[naabu]="cmd:naabu file:$GO_BIN/naabu"
install_naabu() {
  if is_installed_cmd naabu || is_installed_file "$GO_BIN/naabu"; then
    skip "Naabu"
    return 0
  fi
  check_tool go golang-go
  apt_install libpcap-dev "the libpcap development headers (naabu won't build without them)"
  dry_or_run "Installing naabu via go install" go install -v "$(rf_go_spec github.com/projectdiscovery/naabu/v2/cmd/naabu)"
  go_path_to_zshrc
}

TOOL_NAME[gobuster]="Gobuster"
TOOL_DESC[gobuster]="Fast Go-based directory/DNS/vhost brute-forcer."
TOOL_CHECK[gobuster]="apt:gobuster"
install_gobuster() {
  is_installed_apt gobuster && { skip "Gobuster"; return 0; }
  apt_install gobuster "go install github.com/OJ/gobuster/v3@latest  (https://github.com/OJ/gobuster)"
}

TOOL_NAME[dirsearch]="Dirsearch"
TOOL_DESC[dirsearch]="Directory/file brute-forcer for web content discovery."
TOOL_CHECK[dirsearch]="apt:dirsearch"
install_dirsearch() {
  is_installed_apt dirsearch && { skip "Dirsearch"; return 0; }
  apt_install dirsearch "pipx install dirsearch  (https://github.com/maurosoria/dirsearch)"
}

TOOL_NAME[smb_killer]="SMB_Killer.py"
TOOL_DESC[smb_killer]="Forces SMB signing-off targets to respond, useful for relay-attack setup validation."
TOOL_CHECK[smb_killer]="file:$TOOLS_DIR/SMB_Killer.py"
install_smb_killer() {
  is_installed_file "$TOOLS_DIR/SMB_Killer.py" && { skip "SMB_Killer.py"; return 0; }
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Downloading SMB_Killer.py" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/SMB_Killer.py' https://raw.githubusercontent.com/overgrowncarrot1/SMB_Killer/refs/heads/main/SMB_Killer.py" || return 1
}

TOOL_NAME[udpz]="UDPz"
TOOL_DESC[udpz]="Docker-based UDP service scanner/prober — installs a native-feeling 'udpz' wrapper command backed by a container."
TOOL_CHECK[udpz]="file:/usr/local/bin/udpz"
install_udpz() {
  is_installed_file "/usr/local/bin/udpz" && { skip "UDPz"; return 0; }
  check_tool docker docker.io
  dry_or_run "Starting Docker service" sudo systemctl enable --now docker
  ensure_dir "$TOOLS_DIR/udpz"
  dry_or_run "Cloning UDPz" rf_clone --quiet https://github.com/FalconOpsLLC/udpz.git "$TOOLS_DIR/udpz" || return 1
  dry_or_run "Building UDPz Docker image" bash -c "cd '$TOOLS_DIR/udpz' && sudo docker build --tag=udpz --network=host ."
  dry_or_run "Adding user to docker group" sudo usermod -aG docker "$(whoami)"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would write wrapper script to /usr/local/bin/udpz"
  else
    sudo tee /usr/local/bin/udpz > /dev/null << 'WRAPPER_EOF'
#!/bin/bash
set -e
UDPZ_IMAGE="udpz"
if ! docker info >/dev/null 2>&1; then
  echo "Error: Cannot access Docker. Try: sudo systemctl start docker" >&2
  exit 1
fi
if [[ "$(docker images -q $UDPZ_IMAGE 2> /dev/null)" == "" ]]; then
  echo "Error: UDPz image not found. Rebuild via redforge." >&2
  exit 1
fi
docker run --rm --network="host" --name="udpz" --volume="$(pwd):/output" -it "$UDPZ_IMAGE" "$@"
WRAPPER_EOF
    sudo chmod +x /usr/local/bin/udpz
  fi
  info "udpz command installed to /usr/local/bin — log out/in for docker group to apply."
}

# ── Web & File Transfer ─────────────────────────────────────────
TOOL_NAME[updog]="Updog"
TOOL_DESC[updog]="SimpleHTTPServer replacement with upload support, ad hoc SSL, and basic auth — quick file transfer during engagements."
TOOL_CHECK[updog]="pipx:updog"
install_updog() {
  is_installed_pipx updog && { skip "Updog"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Updog via pipx" pipx install updog
}

# ── Windows Post-Exploitation Binaries ──────────────────────────
TOOL_NAME[mimikatz]="Mimikatz"
TOOL_DESC[mimikatz]="Credential extraction tool for Windows (LSASS dumping, Kerberos ticket abuse, etc.)."
TOOL_CHECK[mimikatz]="file:$TOOLS_DIR/windows-bins/mimikatz_trunk.zip"
install_mimikatz() {
  is_installed_file "$TOOLS_DIR/windows-bins/mimikatz_trunk.zip" && { skip "Mimikatz"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading mimikatz" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/windows-bins/mimikatz_trunk.zip' https://github.com/gentilkiwi/mimikatz/releases/download/2.2.0-20220919/mimikatz_trunk.zip" || return 1
}

TOOL_NAME[lazagne]="LaZagne"
TOOL_DESC[lazagne]="Retrieves passwords stored locally on a Windows host (browsers, WiFi, mail clients, etc.)."
TOOL_CHECK[lazagne]="file:$TOOLS_DIR/windows-bins/LaZagne.exe"
install_lazagne() {
  is_installed_file "$TOOLS_DIR/windows-bins/LaZagne.exe" && { skip "LaZagne"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading LaZagne.exe" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/windows-bins/LaZagne.exe' https://github.com/AlessandroZ/LaZagne/releases/download/v2.4.7/LaZagne.exe" || return 1
}

TOOL_NAME[sysinternals]="Sysinternals Suite"
TOOL_DESC[sysinternals]="Microsoft's official Windows admin/troubleshooting toolset — useful for living-off-the-land style operations."
TOOL_CHECK[sysinternals]="file:$TOOLS_DIR/windows-bins/SysinternalsSuite"
install_sysinternals() {
  is_installed_file "$TOOLS_DIR/windows-bins/SysinternalsSuite" && { skip "Sysinternals Suite"; return 0; }
  check_tool unzip unzip
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading Sysinternals Suite" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/windows-bins/SysinternalsSuite.zip' https://download.sysinternals.com/files/SysinternalsSuite.zip" || return 1
  dry_or_run "Extracting Sysinternals Suite" bash -c \
    "unzip -q -o '$TOOLS_DIR/windows-bins/SysinternalsSuite.zip' -d '$TOOLS_DIR/windows-bins/SysinternalsSuite/'"
}

# ── Privilege Escalation ─────────────────────────────────────────
TOOL_NAME[peass_ng]="PEASS-ng (linPEAS/winPEAS)"
TOOL_DESC[peass_ng]="The canonical automated priv-esc enumeration pair — linPEAS.sh runs as-is, winPEAS ships prebuilt .exe binaries in the same repo."
TOOL_CHECK[peass_ng]="file:$TOOLS_DIR/PEASS-ng/.git"
install_peass_ng() {
  is_installed_file "$TOOLS_DIR/PEASS-ng/.git" && { skip "PEASS-ng (linPEAS/winPEAS)"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning PEASS-ng" rf_clone --quiet https://github.com/peass-ng/PEASS-ng.git "$TOOLS_DIR/PEASS-ng" || return 1
  info "linPEAS: $TOOLS_DIR/PEASS-ng/linPEAS/linpeas.sh (run directly on a Linux target)"
  info "winPEAS: prebuilt exes under $TOOLS_DIR/PEASS-ng/winPEAS/winPEASexe/binaries/"
}

TOOL_NAME[pspy]="pspy"
TOOL_DESC[pspy]="Root-less Linux process/cron monitoring — catches scheduled-task and cron-based privesc paths without needing privileges to view them."
TOOL_CHECK[pspy]="file:$TOOLS_DIR/pspy64"
install_pspy() {
  is_installed_file "$TOOLS_DIR/pspy64" && { skip "pspy"; return 0; }
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Downloading pspy64" bash -c \
    "rf_wget -q -O '$TOOLS_DIR/pspy64' https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64 && chmod +x '$TOOLS_DIR/pspy64'" || return 1
  info "Static binary, no deps — copy $TOOLS_DIR/pspy64 to a Linux target and run it directly."
}

TOOL_NAME[linux_exploit_suggester]="linux-exploit-suggester"
TOOL_DESC[linux_exploit_suggester]="Suggests known local-privesc kernel/CVE exploits based on the target's kernel version and installed packages."
TOOL_CHECK[linux_exploit_suggester]="file:$TOOLS_DIR/linux-exploit-suggester/.git"
install_linux_exploit_suggester() {
  is_installed_file "$TOOLS_DIR/linux-exploit-suggester/.git" && { skip "linux-exploit-suggester"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning linux-exploit-suggester" rf_clone --quiet https://github.com/mzet-/linux-exploit-suggester.git "$TOOLS_DIR/linux-exploit-suggester" || return 1
  dry_or_run "Making les.sh executable" chmod +x "$TOOLS_DIR/linux-exploit-suggester/les.sh"
  info "Run directly on a Linux target: $TOOLS_DIR/linux-exploit-suggester/les.sh"
}

TOOL_NAME[seatbelt]="Seatbelt"
TOOL_DESC[seatbelt]=".NET Windows situational-awareness/privesc-check tool (GhostPack) — patch level, AV, autologon creds, tokens, etc."
TOOL_CHECK[seatbelt]="file:$TOOLS_DIR/Seatbelt/.git"
install_seatbelt() {
  is_installed_file "$TOOLS_DIR/Seatbelt/.git" && { skip "Seatbelt"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Seatbelt" rf_clone --quiet https://github.com/GhostPack/Seatbelt "$TOOLS_DIR/Seatbelt" || return 1
  info "GhostPack ships source only — build with Visual Studio or 'msbuild Seatbelt.sln' on Windows, then transfer the .exe."
}

TOOL_NAME[privesccheck]="PrivescCheck"
TOOL_DESC[privesccheck]="PowerShell equivalent of winPEAS/PowerUp — useful on hosts where dropping a .NET binary is too loud."
TOOL_CHECK[privesccheck]="file:$TOOLS_DIR/PrivescCheck/.git"
install_privesccheck() {
  is_installed_file "$TOOLS_DIR/PrivescCheck/.git" && { skip "PrivescCheck"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning PrivescCheck" rf_clone --quiet https://github.com/itm4n/PrivescCheck.git "$TOOLS_DIR/PrivescCheck" || return 1
  info "Windows tool — copy $TOOLS_DIR/PrivescCheck/PrivescCheck.ps1 to your target/relay Windows host."
}

# ── System & Quality of Life ────────────────────────────────────
TOOL_NAME[sublime_text]="Sublime Text"
TOOL_DESC[sublime_text]="Text editor, useful for quick script edits/report writing outside a full IDE."
TOOL_CHECK[sublime_text]="apt:sublime-text"
install_sublime_text() {
  is_installed_apt sublime-text && { skip "Sublime Text"; return 0; }
  # /etc/apt/keyrings is a root-owned system path, so it needs sudo —
  # the plain-user ensure_dir (mkdir -p without sudo) would fail on any
  # image where the directory doesn't already exist.
  dry_or_run "Creating /etc/apt/keyrings" sudo mkdir -p /etc/apt/keyrings
  dry_or_run "Adding Sublime Text GPG key" bash -c \
    "rf_apt_key https://download.sublimetext.com/sublimehq-pub.gpg /etc/apt/keyrings/sublimehq-pub.asc"
  dry_or_run "Adding Sublime Text apt source" bash -c \
    "echo -e 'Types: deb\nURIs: https://download.sublimetext.com/\nSuites: apt/stable/\nSigned-By: /etc/apt/keyrings/sublimehq-pub.asc' | sudo tee /etc/apt/sources.list.d/sublime-text.sources > /dev/null"
  # This 'apt update' is required here specifically because we just
  # added a brand-new apt source above — apt has no way to know
  # sublime-text exists until it re-indexes. This is different from
  # the general auto-refresh-before-every-install behavior removed
  # elsewhere in this script; it's a one-time consequence of adding
  # a repo, not a "keep everything fresh" habit.
  dry_or_run "Updating apt (to recognize the new Sublime Text repo)" sudo apt-get update -qq
  dry_or_run "Installing sublime-text" sudo apt-get install -y -qq sublime-text
}

TOOL_NAME[terminator]="Terminator"
TOOL_DESC[terminator]="Multi-pane terminal emulator — split/tile many tool sessions side by side in one window."
TOOL_CHECK[terminator]="apt:terminator"
install_terminator() {
  is_installed_apt terminator && { skip "Terminator"; return 0; }
  apt_install terminator "https://github.com/gnome-terminator/terminator (or 'pipx install terminator')"
}

TOOL_NAME[system_update]="System Update (reminder)"
TOOL_DESC[system_update]="Not automated on purpose — prints the commands to run yourself: apt update/upgrade + updatedb."
install_system_update() {
  info "Run these yourself when you're ready:"
  echo "    sudo apt update && sudo apt upgrade -y"
  echo "    sudo updatedb"
}

# ── OPSEC ─────────────────────────────────────────────────────
TOOL_NAME[proxychains_ng]="proxychains-ng"
TOOL_DESC[proxychains_ng]="Force any TCP client through a SOCKS/HTTP proxy chain — routes tools through your pivots/C2 egress."
TOOL_CHECK[proxychains_ng]="apt:proxychains4"
install_proxychains_ng() {
  is_installed_apt proxychains4 && { skip "proxychains-ng"; return 0; }
  apt_install proxychains4 "https://github.com/rofl0r/proxychains-ng (./configure && make && sudo make install)"
}

# ── Cloud (AWS) ──────────────────────────────────────────────
TOOL_NAME[aws_cli]="AWS CLI"
TOOL_DESC[aws_cli]="Official AWS command-line tool — credentials/session setup that Pacu and most AWS attack tooling build on top of."
TOOL_CHECK[aws_cli]="cmd:aws"
install_aws_cli() {
  is_installed_cmd aws && { skip "AWS CLI"; return 0; }
  arch_need "AWS CLI" "pip install awscli, or: sudo apt install awscli" amd64 arm64 || return 0
  check_tool curl curl
  check_tool unzip unzip
  ensure_dir "$TOOLS_DIR/aws-cli"
  dry_or_run "Downloading AWS CLI v2 installer" bash -c \
    "rf_dl 'https://awscli.amazonaws.com/awscli-exe-linux-${ARCH_UNAME}.zip' '$TOOLS_DIR/aws-cli/awscliv2.zip'" || return 1
  dry_or_run "Extracting AWS CLI v2 installer" bash -c \
    "unzip -q -o '$TOOLS_DIR/aws-cli/awscliv2.zip' -d '$TOOLS_DIR/aws-cli'"
  dry_or_run "Running AWS CLI v2 installer" sudo "$TOOLS_DIR/aws-cli/aws/install"
  info "Run 'aws configure' to set your access key/secret before using Pacu or any AWS tooling."
}

TOOL_NAME[pacu]="Pacu"
TOOL_DESC[pacu]="AWS exploitation framework (Rhino Security Labs) — enumeration, privesc, persistence, and exfil modules against an AWS account."
TOOL_CHECK[pacu]="pipx:pacu cmd:pacu"
install_pacu() {
  is_installed_pipx pacu && { skip "Pacu"; return 0; }
  check_tool pipx pipx
  # upstream dropped install.sh; Pacu is published on PyPI
  dry_or_run "Installing Pacu via pipx" pipx install pacu
  info "Requires the AWS CLI tool's credentials (or its own 'set_keys') — launch with: pacu"
}

# ── Phishing ──────────────────────────────────────────────────
TOOL_NAME[gophish]="GoPhish"
TOOL_DESC[gophish]="Open-source phishing campaign framework — templates, landing pages, tracking, and result dashboards."
TOOL_CHECK[gophish]="file:$TOOLS_DIR/gophish/gophish"
install_gophish() {
  is_installed_file "$TOOLS_DIR/gophish/gophish" && { skip "GoPhish"; return 0; }
  arch_need "GoPhish" "upstream publishes x86_64 only; build from source per the gophish docs" amd64 || return 0
  ensure_dir "$TOOLS_DIR/gophish"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest GoPhish release from the GitHub API and download+extract its linux-64bit zip"
  else
    check_tool curl curl
    check_tool unzip unzip
    local url
    url="$(rf_gh_asset gophish/gophish 'linux-64bit\.zip')"
    if [ -z "$url" ]; then
      error "Couldn't resolve the latest GoPhish linux-64bit release asset from the GitHub API — check network/rate limits and try again."
      return 1
    fi
    run_step "Downloading GoPhish" rf_wget -q -O "$TOOLS_DIR/gophish/gophish.zip" "$url" || return 1
    run_step "Extracting GoPhish" unzip -q -o "$TOOLS_DIR/gophish/gophish.zip" -d "$TOOLS_DIR/gophish"
    run_step "Making gophish binary executable" chmod +x "$TOOLS_DIR/gophish/gophish"
  fi
  info "Launch with: cd $TOOLS_DIR/gophish && sudo ./gophish — admin UI defaults to https://127.0.0.1:3333"
  info "First-run admin password is printed to the console/log on initial launch."
}

# ── System Optimization (VM/Bare-Metal) ─────────────────────────
# Hypervisor handling — detects the hypervisor and reinstalls the matching guest packages
# and power-management disabling (disable_power_gnome/xfce), scoped
# down to the VM/bare-metal-focused subset rather than its full
# tool-patch grab-bag.
TOOL_NAME[vm_guest_tools]="VM Guest Tools"
TOOL_DESC[vm_guest_tools]="Installs the guest-additions package matching the detected hypervisor (VMware/VirtualBox/QEMU-KVM). No-op on bare metal."
TOOL_CHECK[vm_guest_tools]="func:check_installed_vm_guest_tools"
# Bare metal / unrecognized hypervisor both return "not installed" here
# (nothing to check for) — install_vm_guest_tools() itself is what
# turns that into a clean no-op message rather than an attempted install.
check_installed_vm_guest_tools() {
  case "$VIRT_TYPE" in
    vmware)             is_installed_apt open-vm-tools-desktop ;;
    oracle|virtualbox)  is_installed_apt virtualbox-guest-x11 ;;
    kvm|qemu)            is_installed_apt spice-vdagent ;;
    *)                   return 1 ;;
  esac
}
install_vm_guest_tools() {
  if [ -z "$VIRT_TYPE" ]; then
    info "Bare-metal detected — no guest tools to install."
    return 0
  fi
  case "$VIRT_TYPE" in
    vmware)
      is_installed_apt open-vm-tools-desktop && { skip "VM Guest Tools (VMware)"; return 0; }
      apt_install open-vm-tools-desktop "https://github.com/vmware/open-vm-tools"
      ;;
    oracle|virtualbox)
      is_installed_apt virtualbox-guest-x11 && { skip "VM Guest Tools (VirtualBox)"; return 0; }
      apt_install_multi virtualbox-guest-x11 virtualbox-guest-utils
      ;;
    kvm|qemu)
      is_installed_apt spice-vdagent && { skip "VM Guest Tools (QEMU/KVM)"; return 0; }
      apt_install_multi spice-vdagent qemu-guest-agent
      ;;
    *)
      warn "Hypervisor '${VIRT_TYPE}' detected but no guest-tools mapping known — skipping."
      ;;
  esac
}

TOOL_NAME[disable_power_mgmt]="Disable Power Management"
TOOL_DESC[disable_power_mgmt]="Disables screen blanking/suspend/lock on GNOME or XFCE — keeps long-running engagement sessions from locking the screen."
install_disable_power_mgmt() {
  if is_bare_metal; then
    # Lid-close = do nothing + no screen lock is a lab-VM convenience; on a
    # physical machine it keeps a laptop running in a bag and leaves it unlocked.
    if [ "$HW_CHASSIS" = laptop ]; then
      warn "Laptop: this turns off sleep, the lid-close action AND the screen lock."
    else
      warn "Bare metal: this turns off screen blanking, sleep AND the screen lock."
    fi
    _ask_yn "Disable power management / screen lock on this physical machine?" n || { skipn "power-management changes (bare metal — left at the safe default)"; return 0; }
  fi
  local detect_xfce=0 detect_gnome=0 detect_mate=0 detected_env=""
  command -v ps >/dev/null 2>&1 && {
  detect_xfce=$(ps -e | grep -c -E '^.* xfce4-session$' || true)
  detect_gnome=$(ps -e | grep -c -E '^.* gnome-session-*' || true)
  # MATE is Parrot Security's default desktop, so detecting it is what
  # makes this tool actually do something on a stock Parrot install.
  detect_mate=$(ps -e | grep -c -E '^.* mate-session$' || true)
  }
  [ "$detect_gnome" -ne 0 ] && detected_env="GNOME"
  [ "$detect_xfce" -ne 0 ] && detected_env="XFCE"
  [ "$detect_mate" -ne 0 ] && detected_env="MATE"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would disable power management for detected DE: ${detected_env:-none detected}"
    return 0
  fi

  touch "$HOME/.hushlogin"

  case "$detected_env" in
    GNOME)
      step "GNOME detected — disabling power savings"
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-timeout 0
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type nothing
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-timeout 0
      gsettings set org.gnome.settings-daemon.plugins.power power-button-action nothing
      gsettings set org.gnome.settings-daemon.plugins.power idle-brightness 0
      gsettings set org.gnome.desktop.session idle-delay 0
      gsettings set org.gnome.desktop.screensaver lock-enabled false
      info "GNOME power management disabled."
      ;;
    XFCE)
      step "XFCE detected — disabling power management"
      local xfce_conf_dir="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
      local output_file="${xfce_conf_dir}/xfce4-power-manager.xml"
      mkdir -p "$xfce_conf_dir"
      cat > "$output_file" << 'XFCE_EOF'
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
      info "XFCE power management disabled."
      ;;
    MATE)
      step "MATE detected — disabling power savings (Parrot's default desktop)"
      # org.mate.* schemas; guarded per-key since which keys exist
      # varies a little across MATE versions, and a missing key
      # shouldn't abort the rest.
      gsettings set org.mate.screensaver idle-activation-enabled false 2>/dev/null || true
      gsettings set org.mate.screensaver lock-enabled false 2>/dev/null || true
      gsettings set org.mate.session idle-delay 0 2>/dev/null || true
      gsettings set org.mate.power-manager sleep-display-ac 0 2>/dev/null || true
      gsettings set org.mate.power-manager sleep-computer-ac 0 2>/dev/null || true
      gsettings set org.mate.power-manager sleep-display-battery 0 2>/dev/null || true
      gsettings set org.mate.power-manager sleep-computer-battery 0 2>/dev/null || true
      gsettings set org.mate.power-manager button-power nothing 2>/dev/null || true
      gsettings set org.mate.power-manager button-lid-ac nothing 2>/dev/null || true
      info "MATE power management disabled."
      ;;
    *)
      warn "Couldn't detect GNOME, XFCE, or MATE session — skipping power management changes."
      warn "(KDE and other desktops aren't handled here — adjust screen-blank/suspend/lock settings by hand.)"
      ;;
  esac
}

TOOL_NAME[silence_pcbeep]="Silence PC Speaker"
TOOL_DESC[silence_pcbeep]="Blacklists the pcspkr kernel module so terminal bells stop making noise."
TOOL_CHECK[silence_pcbeep]="file:/etc/modprobe.d/nobeep.conf"
install_silence_pcbeep() {
  is_installed_file "/etc/modprobe.d/nobeep.conf" && { skip "Silence PC Speaker"; return 0; }
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would write 'blacklist pcspkr' to /etc/modprobe.d/nobeep.conf"
  else
    echo "blacklist pcspkr" | sudo tee /etc/modprobe.d/nobeep.conf > /dev/null
    info "Terminal beep silenced (/etc/modprobe.d/nobeep.conf)"
  fi
}

# ── OSINT ─────────────────────────────────────────────────────
TOOL_NAME[theharvester]="theHarvester"
TOOL_DESC[theharvester]="Email/subdomain/employee-name recon aggregator across search engines and public APIs."
TOOL_CHECK[theharvester]="apt:theharvester"
install_theharvester() {
  is_installed_apt theharvester && { skip "theHarvester"; return 0; }
  apt_install theharvester "pipx install theHarvester  (https://github.com/laramies/theHarvester)"
}

TOOL_NAME[amass]="Amass"
TOOL_DESC[amass]="OWASP subdomain enumeration and external attack-surface mapping."
TOOL_CHECK[amass]="apt:amass"
install_amass() {
  is_installed_apt amass && { skip "Amass"; return 0; }
  apt_install amass "go install github.com/owasp-amass/amass/v4/...@master  (https://github.com/owasp-amass/amass)"
}

TOOL_NAME[sherlock]="Sherlock"
TOOL_DESC[sherlock]="Username enumeration across hundreds of social platforms."
TOOL_CHECK[sherlock]="pipx:sherlock-project cmd:sherlock"
install_sherlock() {
  is_installed_pipx sherlock-project && { skip "Sherlock"; return 0; }
  is_installed_cmd sherlock && { skip "Sherlock"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Sherlock via pipx" pipx install sherlock-project
}

TOOL_NAME[maigret]="Maigret"
TOOL_DESC[maigret]="Deeper username OSINT than Sherlock — 200+ sites plus profile-detail parsing/report generation."
TOOL_CHECK[maigret]="pipx:maigret"
install_maigret() {
  is_installed_pipx maigret && { skip "Maigret"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Maigret via pipx" pipx install maigret
}

TOOL_NAME[ghunt]="GHunt"
TOOL_DESC[ghunt]="Google account OSINT — Gaia ID resolution, Calendar, Maps reviews, and other exposed Google account artifacts."
TOOL_CHECK[ghunt]="pipx:ghunt"
install_ghunt() {
  is_installed_pipx ghunt && { skip "GHunt"; return 0; }
  check_tool pipx pipx
  # GHunt pins pillow 10.x, which has no wheel for new Pythons and compiles from source
  tc_apt_need build-essential python3-dev libjpeg-dev zlib1g-dev
  dry_or_run "Installing GHunt via pipx" pipx install ghunt
  info "Run 'ghunt login' once to authenticate before using its lookup commands."
}

TOOL_NAME[metagoofil]="Metagoofil"
TOOL_DESC[metagoofil]="Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata (authors, software, paths)."
TOOL_CHECK[metagoofil]="apt:metagoofil"
install_metagoofil() {
  is_installed_apt metagoofil && { skip "Metagoofil"; return 0; }
  apt_install metagoofil "git clone https://github.com/opsdisk/metagoofil && pip install -r metagoofil/requirements.txt  (not on PyPI)"
}

TOOL_NAME[holehe]="Holehe"
TOOL_DESC[holehe]="Checks an email address against 120+ sites' password-reset/signup flows to find where it's registered."
TOOL_CHECK[holehe]="pipx:holehe"
install_holehe() {
  is_installed_pipx holehe && { skip "Holehe"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Holehe via pipx" pipx install holehe
}

TOOL_NAME[shodan_cli]="Shodan CLI"
TOOL_DESC[shodan_cli]="Command-line client for Shodan's internet-wide device/service search — quick exposure checks by IP/org/query."
TOOL_CHECK[shodan_cli]="pipx:shodan"
install_shodan_cli() {
  is_installed_pipx shodan && { skip "Shodan CLI"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Shodan CLI via pipx" pipx install shodan
  info "Run 'shodan init <API_KEY>' once (free account at shodan.io) before using lookups."
}

# ── Web App Pentesting ───────────────────────────────────────────
TOOL_NAME[ffuf]="ffuf"
TOOL_DESC[ffuf]="Fast Go-based fuzzer — directories, parameters, headers, vhosts, not just paths."
TOOL_CHECK[ffuf]="apt:ffuf"
install_ffuf() {
  is_installed_apt ffuf && { skip "ffuf"; return 0; }
  apt_install ffuf "go install github.com/ffuf/ffuf/v2@latest  (https://github.com/ffuf/ffuf)"
}

TOOL_NAME[sqlmap]="sqlmap"
TOOL_DESC[sqlmap]="SQL injection detection and exploitation automation."
TOOL_CHECK[sqlmap]="apt:sqlmap"
install_sqlmap() {
  is_installed_apt sqlmap && { skip "sqlmap"; return 0; }
  apt_install sqlmap "git clone https://github.com/sqlmapproject/sqlmap (run sqlmap.py directly)"
}

TOOL_NAME[nuclei]="Nuclei"
TOOL_DESC[nuclei]="Template-driven vulnerability scanner (ProjectDiscovery) with a huge community template library."
TOOL_CHECK[nuclei]="apt:nuclei"
install_nuclei() {
  is_installed_apt nuclei && { skip "Nuclei"; return 0; }
  apt_install nuclei "go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest" || return 1
  dry_or_run "Updating nuclei templates" nuclei -update-templates
}

TOOL_NAME[httpx]="httpx (ProjectDiscovery)"
TOOL_DESC[httpx]="Fast HTTP probing (ProjectDiscovery) — tech detection, status/title/screenshot, chains into nuclei/katana."
# Kali/Parrot package the command as httpx-toolkit (the plain 'httpx' apt
# name collides with the Python httpx HTTP library) — both the binary name
# and the apt package differ from upstream, so check and install by hand.
TOOL_CHECK[httpx]="apt:httpx-toolkit cmd:httpx-toolkit file:$GO_BIN/httpx"
install_httpx() {
  if is_installed_cmd httpx-toolkit || is_installed_apt httpx-toolkit || [ -x "$GO_BIN/httpx" ]; then
    skip "httpx (ProjectDiscovery)"
    return 0
  fi
  apt_install httpx-toolkit "go install github.com/projectdiscovery/httpx/cmd/httpx@latest  (https://github.com/projectdiscovery/httpx)"
}

TOOL_NAME[katana]="katana"
TOOL_DESC[katana]="Fast, headless-capable web crawler (ProjectDiscovery) — feeds URLs into httpx/nuclei pipelines."
TOOL_CHECK[katana]="apt:katana cmd:katana"
install_katana() {
  if is_installed_apt katana || is_installed_cmd katana; then
    skip "katana"
    return 0
  fi
  apt_install katana "go install github.com/projectdiscovery/katana/cmd/katana@latest  (https://github.com/projectdiscovery/katana)"
}

TOOL_NAME[feroxbuster]="feroxbuster"
TOOL_DESC[feroxbuster]="Recursive content discovery, faster than dirsearch on large directory trees."
TOOL_CHECK[feroxbuster]="apt:feroxbuster"
install_feroxbuster() {
  is_installed_apt feroxbuster && { skip "feroxbuster"; return 0; }
  apt_install feroxbuster "https://github.com/epi052/feroxbuster (install script or 'cargo install feroxbuster')"
}

TOOL_NAME[wfuzz]="wfuzz"
TOOL_DESC[wfuzz]="Veteran web fuzzer — payload injection into any part of a request (URL, headers, POST body, cookies)."
TOOL_CHECK[wfuzz]="apt:wfuzz"
install_wfuzz() {
  is_installed_apt wfuzz && { skip "wfuzz"; return 0; }
  apt_install wfuzz "pipx install wfuzz  (https://github.com/xmendez/wfuzz)"
}

TOOL_NAME[testssl]="testssl.sh"
TOOL_DESC[testssl]="TLS/SSL configuration scanner — protocol/cipher weaknesses, cert issues, known vulns (Heartbleed, etc.)."
TOOL_CHECK[testssl]="apt:testssl.sh"
install_testssl() {
  is_installed_apt testssl.sh && { skip "testssl.sh"; return 0; }
  apt_install testssl.sh "git clone https://github.com/drwetter/testssl.sh (run ./testssl.sh)"
}

TOOL_NAME[arjun]="Arjun"
TOOL_DESC[arjun]="HTTP parameter discovery — finds hidden GET/POST/JSON parameters an app accepts but doesn't document."
TOOL_CHECK[arjun]="pipx:arjun"
install_arjun() {
  is_installed_pipx arjun && { skip "Arjun"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Arjun via pipx" pipx install arjun
}

TOOL_NAME[jwt_tool]="jwt_tool"
TOOL_DESC[jwt_tool]="JWT security testing — signature tampering, alg-confusion, known-key/weak-secret cracking, claim fuzzing."
TOOL_CHECK[jwt_tool]="file:$TOOLS_DIR/jwt_tool/venv"
install_jwt_tool() {
  is_installed_file "$TOOLS_DIR/jwt_tool/venv" && { skip "jwt_tool"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning jwt_tool" rf_clone --quiet https://github.com/ticarpi/jwt_tool.git "$TOOLS_DIR/jwt_tool" || return 1
  ensure_py_venv
  dry_or_run "Creating venv for jwt_tool" python3 -m venv "$TOOLS_DIR/jwt_tool/venv"
  dry_or_run "Installing jwt_tool requirements" bash -c \
    "'$TOOLS_DIR/jwt_tool/venv/bin/pip' install -q -r '$TOOLS_DIR/jwt_tool/requirements.txt'"
  dry_or_run "Making jwt_tool.py executable" chmod +x "$TOOLS_DIR/jwt_tool/jwt_tool.py"
  info "Run via: $TOOLS_DIR/jwt_tool/venv/bin/python $TOOLS_DIR/jwt_tool/jwt_tool.py"
}

TOOL_NAME[xsstrike]="XSStrike"
TOOL_DESC[xsstrike]="Advanced XSS detection — context-aware payload generation, DOM analysis, WAF fingerprinting/bypass."
TOOL_CHECK[xsstrike]="file:$TOOLS_DIR/XSStrike/venv"
install_xsstrike() {
  is_installed_file "$TOOLS_DIR/XSStrike/venv" && { skip "XSStrike"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning XSStrike" rf_clone --quiet https://github.com/s0md3v/XSStrike.git "$TOOLS_DIR/XSStrike" || return 1
  ensure_py_venv
  dry_or_run "Creating venv for XSStrike" python3 -m venv "$TOOLS_DIR/XSStrike/venv"
  dry_or_run "Installing XSStrike requirements" bash -c \
    "'$TOOLS_DIR/XSStrike/venv/bin/pip' install -q -r '$TOOLS_DIR/XSStrike/requirements.txt'"
  info "Run via: $TOOLS_DIR/XSStrike/venv/bin/python $TOOLS_DIR/XSStrike/xsstrike.py"
}

