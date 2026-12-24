# ═════════════════════════════════════════════════════════════════
# GROUP-A ADDITIONS
#
# Gap-fill of the installable standalone tools catalogued in the
# GhostOps "Pentest-Tools-Index.md" that this kit didn't already carry.
# Each follows one of the existing patterns above (apt / pipx / pipx-git
# / clone+venv / go-install / raw-file / Windows-bin / GitHub-API asset).
# OS/apt builtins, Impacket sub-wrappers and native Windows LotL from the
# index are intentionally NOT here — they aren't standalone installs.
# ═════════════════════════════════════════════════════════════════

# ── Password Cracking ──────────────────────────────────────────
# ── OSINT (additions) ──────────────────────────────────────────
TOOL_NAME[bbot]="bbot"
TOOL_DESC[bbot]="Recursive OSINT / attack-surface scanner (subdomains, ports, web, cloud buckets) from BlackLantern — modular, chainable recon."
TOOL_CHECK[bbot]="pipx:bbot cmd:bbot"
install_bbot() {
  is_installed_pipx bbot && { skip "bbot"; return 0; }
  is_installed_cmd bbot && { skip "bbot"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bbot via pipx" pipx install bbot
}

TOOL_NAME[subfinder]="subfinder"
TOOL_DESC[subfinder]="Fast passive subdomain enumeration from ProjectDiscovery — pulls from dozens of sources, chains into httpx/nuclei."
TOOL_CHECK[subfinder]="cmd:subfinder file:$GO_BIN/subfinder"
install_subfinder() {
  if is_installed_cmd subfinder || is_installed_file "$GO_BIN/subfinder"; then skip "subfinder"; return 0; fi
  check_tool go golang-go
  dry_or_run "Installing subfinder via go install" go install "$(rf_go_spec github.com/projectdiscovery/subfinder/v2/cmd/subfinder)"
  go_path_to_zshrc
}

# ── Web App Pentesting (additions) ─────────────────────────────
TOOL_NAME[webanalyze]="webanalyze"
TOOL_DESC[webanalyze]="Wappalyzer fingerprinting at scale (Go) — crawl and tech-ID many hosts quickly."
TOOL_CHECK[webanalyze]="cmd:webanalyze file:$GO_BIN/webanalyze"
install_webanalyze() {
  if is_installed_cmd webanalyze || is_installed_file "$GO_BIN/webanalyze"; then skip "webanalyze"; return 0; fi
  check_tool go golang-go
  dry_or_run "Installing webanalyze via go install" go install "$(rf_go_spec github.com/rverton/webanalyze/cmd/webanalyze)"
  go_path_to_zshrc
}

TOOL_NAME[sslyze]="SSLyze"
TOOL_DESC[sslyze]="Scriptable TLS/SSL configuration scanner (ciphers, protocols, cert chain, known TLS flaws)."
TOOL_CHECK[sslyze]="pipx:sslyze cmd:sslyze"
install_sslyze() {
  is_installed_pipx sslyze && { skip "SSLyze"; return 0; }
  is_installed_cmd sslyze && { skip "SSLyze"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing SSLyze via pipx" pipx install sslyze
}

# ── Pivoting & Tunneling (additions) ───────────────────────────
# ── RDP clients: Remmina (GUI) and FreeRDP 3 (xfreerdp3 CLI) ──
# Remmina's RDP plugin links the same FreeRDP 3 libraries xfreerdp3 uses.
# Versions come from dpkg (clean upstream number); xfreerdp3 falls back to
# its own --version output if it was installed some other way.
_apt_ver() {   # <pkg> -> upstream version, or nothing if not installed
  local v; v="$(dpkg-query -W -f='${db:Status-Abbrev} ${Version}\n' "$1" 2>/dev/null)"
  [[ "$v" == ii* ]] || return 0
  v="${v#ii}"; v="${v#"${v%%[![:space:]]*}"}"; v="${v#*:}"; v="${v%%[-+~]*}"; echo "$v"
}
rdp_ver_remmina() {
  local v; v="$(_apt_ver remmina)"
  if [ -z "$v" ] && command -v remmina >/dev/null 2>&1; then
    v="$(timeout 5 remmina --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)"
  fi
  echo "$v"
}
rdp_ver_xfreerdp3() {
  local v; v="$(_apt_ver freerdp3-x11)"
  if [ -z "$v" ] && command -v xfreerdp3 >/dev/null 2>&1; then
    v="$(timeout 5 xfreerdp3 --version 2>/dev/null | grep -oE 'version [0-9]+\.[0-9]+(\.[0-9]+)?' | head -1 | cut -d' ' -f2)"
  fi
  echo "$v"
}

TOOL_NAME[remmina]="Remmina"
TOOL_DESC[remmina]="GTK remote-desktop client with saved profiles — RDP (via FreeRDP), VNC, SSH and SPICE."
TOOL_CHECK[remmina]="apt:remmina cmd:remmina"
install_remmina() {
  if is_installed_apt remmina || is_installed_cmd remmina; then skip "Remmina"; return 0; fi
  apt_install_multi remmina remmina-plugin-rdp remmina-plugin-vnc remmina-plugin-secret
}

TOOL_NAME[xfreerdp3]="xfreerdp3 (FreeRDP 3)"
TOOL_DESC[xfreerdp3]="FreeRDP 3 command-line RDP client — scriptable, /pth pass-the-hash (Restricted Admin), drive redirection."
TOOL_CHECK[xfreerdp3]="apt:freerdp3-x11 cmd:xfreerdp3"
install_xfreerdp3() {
  if is_installed_apt freerdp3-x11 || is_installed_cmd xfreerdp3; then skip "xfreerdp3"; return 0; fi
  if apt_available freerdp3-x11; then apt_install freerdp3-x11
  else apt_install freerdp2-x11 "older FreeRDP 2 (provides 'xfreerdp', not 'xfreerdp3')"; fi
}

TOOL_NAME[rdp2tcp]="rdp2tcp"
TOOL_DESC[rdp2tcp]="Tunnels TCP forwards over an existing RDP virtual channel — pivot through a host you can only reach via RDP."
TOOL_CHECK[rdp2tcp]="file:$TOOLS_DIR/rdp2tcp/.git"
install_rdp2tcp() {
  is_installed_file "$TOOLS_DIR/rdp2tcp/.git" && { skip "rdp2tcp"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning rdp2tcp" rf_clone --quiet https://github.com/V-E-O/rdp2tcp "$TOOLS_DIR/rdp2tcp" || return 1
  info "Build the Linux client with 'make' in $TOOLS_DIR/rdp2tcp; transfer rdp2tcp.exe to the Windows RDP session."
}

# ── Command & Control / Shells (additions) ─────────────────────
TOOL_NAME[pypsrp]="pypsrp"
TOOL_DESC[pypsrp]="Python PowerShell Remoting Protocol client (WinRM over NTLM/Kerberos/CredSSP) — installed into its own venv since it is a library, not a CLI."
TOOL_CHECK[pypsrp]="file:$TOOLS_DIR/pypsrp/.venv"
install_pypsrp() {
  is_installed_file "$TOOLS_DIR/pypsrp/.venv" && { skip "pypsrp"; return 0; }
  ensure_dir "$TOOLS_DIR/pypsrp"
  ensure_py_venv
  dry_or_run "Creating venv for pypsrp" python3 -m venv "$TOOLS_DIR/pypsrp/.venv"
  dry_or_run "Installing pypsrp into venv" bash -c \
    "'$TOOLS_DIR/pypsrp/.venv/bin/pip' install -q pypsrp"
  info "Library venv at $TOOLS_DIR/pypsrp/.venv — 'source' it, then 'import psrp' in your scripts."
}

TOOL_NAME[hydra]="Hydra"
TOOL_DESC[hydra]="THC-Hydra parallel network login brute-forcer (RDP/WinRM/SSH/HTTP and many more)."
TOOL_CHECK[hydra]="apt:hydra cmd:hydra"
install_hydra() {
  if is_installed_apt hydra || is_installed_cmd hydra; then skip "Hydra"; return 0; fi
  apt_install hydra "https://github.com/vanhauser-thc/thc-hydra"
}

# ── Privilege Escalation (additions) ───────────────────────────
TOOL_NAME[set_userrights]="Set-UserRights.ps1"
TOOL_DESC[set_userrights]="PowerShell to enumerate/assign Windows user-rights assignments (e.g. grant SeBackup/SeImpersonate) for privesc."
TOOL_CHECK[set_userrights]="file:$TOOLS_DIR/windows-scripts/SCOM-Scripts-and-SQL/.git"
install_set_userrights() {
  is_installed_file "$TOOLS_DIR/windows-scripts/SCOM-Scripts-and-SQL/.git" && { skip "Set-UserRights.ps1"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR/windows-scripts"
  dry_or_run "Cloning SCOM-Scripts-and-SQL (for Set-UserRights.ps1)" rf_clone --quiet --depth 1 https://github.com/blakedrumm/SCOM-Scripts-and-SQL "$TOOLS_DIR/windows-scripts/SCOM-Scripts-and-SQL" || return 1
  info "Find Set-UserRights.ps1 under $TOOLS_DIR/windows-scripts/SCOM-Scripts-and-SQL and transfer it to the Windows target."
}

# ── Active Directory (additions) ───────────────────────────────
TOOL_NAME[smbmap]="smbmap"
TOOL_DESC[smbmap]="Enumerates SMB share access/permissions across hosts, and can read/write/exec over shares with creds."
TOOL_CHECK[smbmap]="pipx:smbmap cmd:smbmap"
install_smbmap() {
  is_installed_pipx smbmap && { skip "smbmap"; return 0; }
  is_installed_cmd smbmap && { skip "smbmap"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing smbmap via pipx" pipx install smbmap
}

TOOL_NAME[trevorspray]="TREVORspray"
TOOL_DESC[trevorspray]="Modular password sprayer (O365/external) with SSH-proxy IP rotation and lockout/MFA awareness."
TOOL_CHECK[trevorspray]="pipx:trevorspray cmd:trevorspray"
install_trevorspray() {
  is_installed_pipx trevorspray && { skip "TREVORspray"; return 0; }
  is_installed_cmd trevorspray && { skip "TREVORspray"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing TREVORspray via pipx" pipx install "$(rf_git_spec https://github.com/blacklanternsecurity/trevorspray)"
}

TOOL_NAME[pypykatz]="pypykatz"
TOOL_DESC[pypykatz]="Pure-Python Mimikatz — parses LSASS minidumps, SAM/SECURITY/SYSTEM hives, and DPAPI offline (no binary on target)."
TOOL_CHECK[pypykatz]="pipx:pypykatz cmd:pypykatz"
install_pypykatz() {
  is_installed_pipx pypykatz && { skip "pypykatz"; return 0; }
  is_installed_cmd pypykatz && { skip "pypykatz"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing pypykatz via pipx" pipx install pypykatz
}

TOOL_NAME[lsassy]="lsassy"
TOOL_DESC[lsassy]="Remotely dumps and parses LSASS across many hosts (also a NetExec module) to harvest credentials at scale."
TOOL_CHECK[lsassy]="pipx:lsassy cmd:lsassy"
install_lsassy() {
  is_installed_pipx lsassy && { skip "lsassy"; return 0; }
  is_installed_cmd lsassy && { skip "lsassy"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing lsassy via pipx" pipx install lsassy
}

TOOL_NAME[donpapi]="DonPAPI"
TOOL_DESC[donpapi]="Mass DPAPI secret harvesting across hosts (browser creds, saved RDP/WiFi, vaults) — needs local admin on targets."
TOOL_CHECK[donpapi]="pipx:donpapi cmd:donpapi"
install_donpapi() {
  is_installed_pipx donpapi && { skip "DonPAPI"; return 0; }
  is_installed_cmd donpapi && { skip "DonPAPI"; return 0; }
  check_tool pipx pipx
  # PyPI's donpapi 2.0.1 needs dploot<3 → lxml 4.9.3, which can't build on Python 3.13+;
  # the pinned GitHub commit uses dploot 3.x (prebuilt lxml wheels)
  dry_or_run "Installing DonPAPI via pipx" pipx install "$(rf_git_spec https://github.com/login-securite/DonPAPI)"
}

TOOL_NAME[hekatomb]="HEKATOMB"
TOOL_DESC[hekatomb]="Domain-wide DPAPI harvesting — pulls every machine/user DPAPI blob via the domain backup key and decrypts offline."
TOOL_CHECK[hekatomb]="pipx:hekatomb cmd:hekatomb"
install_hekatomb() {
  is_installed_pipx hekatomb && { skip "HEKATOMB"; return 0; }
  is_installed_cmd hekatomb && { skip "HEKATOMB"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing HEKATOMB via pipx" pipx install hekatomb
}

TOOL_NAME[pyldapsearch]="pyldapsearch"
TOOL_DESC[pyldapsearch]="Runs ad-hoc LDAP queries and logs them in a format BOFHound can convert to BloodHound JSON — the Linux companion to bofhound."
TOOL_CHECK[pyldapsearch]="pipx:pyldapsearch cmd:pyldapsearch"
install_pyldapsearch() {
  is_installed_pipx pyldapsearch && { skip "pyldapsearch"; return 0; }
  is_installed_cmd pyldapsearch && { skip "pyldapsearch"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing pyldapsearch via pipx" pipx install pyldapsearch
}

TOOL_NAME[petitpotam]="PetitPotam"
TOOL_DESC[petitpotam]="MS-EFSR authentication coercion (classic PetitPotam) — forces a DC/host to authenticate to you for relaying."
TOOL_CHECK[petitpotam]="file:$TOOLS_DIR/PetitPotam/.git"
install_petitpotam() {
  is_installed_file "$TOOLS_DIR/PetitPotam/.git" && { skip "PetitPotam"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning PetitPotam" rf_clone --quiet https://github.com/topotam/PetitPotam "$TOOLS_DIR/PetitPotam" || return 1
  info "Needs Impacket. Run via: python3 $TOOLS_DIR/PetitPotam/PetitPotam.py <ATTACKER_IP> <DC_IP>"
}

TOOL_NAME[krbrelayx]="krbrelayx"
TOOL_DESC[krbrelayx]="Kerberos relay / unconstrained-delegation TGT capture, plus addspn.py / dnstool.py / printerbug.py / dementor.py helpers."
TOOL_CHECK[krbrelayx]="file:$TOOLS_DIR/krbrelayx/.git"
install_krbrelayx() {
  is_installed_file "$TOOLS_DIR/krbrelayx/.git" && { skip "krbrelayx"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning krbrelayx" rf_clone --quiet https://github.com/dirkjanm/krbrelayx "$TOOLS_DIR/krbrelayx" || return 1
  info "Needs Impacket. Scripts (krbrelayx.py, printerbug.py, dnstool.py, addspn.py) in $TOOLS_DIR/krbrelayx"
}

TOOL_NAME[plumhound]="PlumHound"
TOOL_DESC[plumhound]="Turns a live BloodHound/Neo4j graph into HTML/CSV reports via canned queries — needs BloodHound + Neo4j running first."
TOOL_CHECK[plumhound]="file:$TOOLS_DIR/PlumHound/.venv"
install_plumhound() {
  is_installed_file "$TOOLS_DIR/PlumHound/.venv" && { skip "PlumHound"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning PlumHound" rf_clone --quiet https://github.com/PlumHound/PlumHound "$TOOLS_DIR/PlumHound" || return 1
  ensure_py_venv
  dry_or_run "Creating venv for PlumHound" python3 -m venv "$TOOLS_DIR/PlumHound/.venv"
  dry_or_run "Installing PlumHound requirements" bash -c \
    "'$TOOLS_DIR/PlumHound/.venv/bin/pip' install -q -r '$TOOLS_DIR/PlumHound/requirements.txt'"
  info "Run via: $TOOLS_DIR/PlumHound/.venv/bin/python $TOOLS_DIR/PlumHound/PlumHound.py --easy -p <NEO4J_PASS>"
}

TOOL_NAME[pingcastle]="PingCastle"
TOOL_DESC[pingcastle]="AD security maturity/health audit with a scored HTML report (Windows, run against the domain)."
TOOL_CHECK[pingcastle]="file:$TOOLS_DIR/windows-bins/PingCastle.zip"
install_pingcastle() {
  is_installed_file "$TOOLS_DIR/windows-bins/PingCastle.zip" && { skip "PingCastle"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest PingCastle release zip from the GitHub API and download it"
  else
    check_tool curl curl
    local url
    url="$(rf_gh_asset vletoux/pingcastle '\.zip')"
    if [ -z "$url" ]; then
      error "Couldn't resolve the latest PingCastle release zip from the GitHub API — download it by hand from https://github.com/vletoux/pingcastle/releases."
      return 1
    fi
    run_step "Downloading PingCastle" rf_wget -q -O "$TOOLS_DIR/windows-bins/PingCastle.zip" "$url" || return 1
  fi
  info "Windows tool — unzip on a domain host and run: PingCastle.exe --healthcheck --server <DOMAIN>"
}

TOOL_NAME[sharpldapmonitor]="SharpLDAPMonitor"
TOOL_DESC[sharpldapmonitor]="Real-time monitoring of LDAP object/attribute changes in a domain (C#, plus Python/PowerShell versions in the repo)."
TOOL_CHECK[sharpldapmonitor]="file:$TOOLS_DIR/LDAPmonitor/.git"
install_sharpldapmonitor() {
  is_installed_file "$TOOLS_DIR/LDAPmonitor/.git" && { skip "SharpLDAPMonitor"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning LDAPmonitor" rf_clone --quiet https://github.com/p0dalirius/LDAPmonitor "$TOOLS_DIR/LDAPmonitor" || return 1
  info "Python version runs now (python3 $TOOLS_DIR/LDAPmonitor/Python/pyLDAPmonitor.py ...); build the C# SharpLDAPMonitor for Windows."
}

TOOL_NAME[sccmhound]="SCCMHound"
TOOL_DESC[sccmhound]="Collects SCCM/MCM data (local-admin and session info) into BloodHound — uses a SharpHoundCommon submodule, so clone --recursive."
TOOL_CHECK[sccmhound]="file:$TOOLS_DIR/sccmhound/.git"
install_sccmhound() {
  is_installed_file "$TOOLS_DIR/sccmhound/.git" && { skip "SCCMHound"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning SCCMHound (recursive)" rf_clone --quiet --recursive https://github.com/CrowdStrike/sccmhound "$TOOLS_DIR/sccmhound" || return 1
  info "C# — build with 'dotnet build -c Release' and run against the SCCM server on Windows."
}

TOOL_NAME[sift]="Sift"
TOOL_DESC[sift]="Hunts secrets/sensitive data across filesystems, SMB, AD, and M365 (cross-platform Go CLI)."
TOOL_CHECK[sift]="file:$TOOLS_DIR/Sift/.git"
install_sift() {
  is_installed_file "$TOOLS_DIR/Sift/.git" && { skip "Sift"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Sift" rf_clone --quiet https://github.com/Stratus-Security/Sift "$TOOLS_DIR/Sift" || return 1
  info "Build with 'go build' in $TOOLS_DIR/Sift (or grab a release binary); then: sift domain -u <USER> -p <PASS> -d <DOMAIN>"
}

TOOL_NAME[certify]="Certify"
TOOL_DESC[certify]="GhostPack ADCS enumeration/abuse (find vulnerable templates, request/forge certs) — Windows (.NET)."
TOOL_CHECK[certify]="file:$TOOLS_DIR/Certify/.git"
install_certify() {
  is_installed_file "$TOOLS_DIR/Certify/.git" && { skip "Certify"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Certify" rf_clone --quiet https://github.com/GhostPack/Certify "$TOOLS_DIR/Certify" || return 1
  info "GhostPack ships source only — build in Visual Studio, then run on Windows: Certify.exe find /vulnerable"
}

TOOL_NAME[stifle]="Stifle"
TOOL_DESC[stifle]="Writes explicit certificate mappings to altSecurityIdentities (ESC14 abuse) — Windows (.NET)."
TOOL_CHECK[stifle]="file:$TOOLS_DIR/Stifle/.git"
install_stifle() {
  is_installed_file "$TOOLS_DIR/Stifle/.git" && { skip "Stifle"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Stifle" rf_clone --quiet https://github.com/logangoins/Stifle "$TOOLS_DIR/Stifle" || return 1
  info "Source only — build with 'dotnet build -c Release', then run on Windows."
}

TOOL_NAME[add_altsecidmapping]="Add-AltSecIDMapping.ps1"
TOOL_DESC[add_altsecidmapping]="SpecterOps ESC14 toolkit — writes an explicit X509 cert mapping to a victim's altSecurityIdentities attribute."
TOOL_CHECK[add_altsecidmapping]="file:$TOOLS_DIR/windows-scripts/JonasBK-Powershell/.git"
install_add_altsecidmapping() {
  is_installed_file "$TOOLS_DIR/windows-scripts/JonasBK-Powershell/.git" && { skip "Add-AltSecIDMapping.ps1"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR/windows-scripts"
  dry_or_run "Cloning JonasBK/Powershell (ESC14 toolkit)" rf_clone --quiet --depth 1 https://github.com/JonasBK/Powershell "$TOOLS_DIR/windows-scripts/JonasBK-Powershell" || return 1
  info "Add-/Get-/Remove-AltSecIDMapping.ps1 are in $TOOLS_DIR/windows-scripts/JonasBK-Powershell — transfer to the Windows host."
}

TOOL_NAME[whisker]="Whisker"
TOOL_DESC[whisker]="Windows-native Shadow Credentials (writes msDS-KeyCredentialLink) — the on-host counterpart to pywhisker."
TOOL_CHECK[whisker]="file:$TOOLS_DIR/Whisker/.git"
install_whisker() {
  is_installed_file "$TOOLS_DIR/Whisker/.git" && { skip "Whisker"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Whisker" rf_clone --quiet https://github.com/eladshamir/Whisker "$TOOLS_DIR/Whisker" || return 1
  info "Source only — build in Visual Studio, then run on Windows: Whisker.exe add /target:<VICTIM>"
}

TOOL_NAME[sharpsccm]="SharpSCCM"
TOOL_DESC[sharpsccm]="SCCM/MECM recon and abuse (NAA/credential extraction, client-push coercion) — Windows (.NET)."
TOOL_CHECK[sharpsccm]="file:$TOOLS_DIR/SharpSCCM/.git"
install_sharpsccm() {
  is_installed_file "$TOOLS_DIR/SharpSCCM/.git" && { skip "SharpSCCM"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning SharpSCCM" rf_clone --quiet https://github.com/Mayyhem/SharpSCCM "$TOOLS_DIR/SharpSCCM" || return 1
  info "Source only — build in Visual Studio, then run on Windows: SharpSCCM.exe local site-info"
}

TOOL_NAME[cmloot]="CMLoot"
TOOL_DESC[cmloot]="Mines SCCM distribution-point shares for files and credentials (Python port)."
TOOL_CHECK[cmloot]="file:$TOOLS_DIR/cmloot/.git"
install_cmloot() {
  is_installed_file "$TOOLS_DIR/cmloot/.git" && { skip "CMLoot"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning CMLoot (Python port)" rf_clone --quiet https://github.com/shelltrail/cmloot "$TOOLS_DIR/cmloot" || return 1
  info "Needs Impacket. Run via: python3 $TOOLS_DIR/cmloot/cmloot.py '<DOMAIN>/<USER>:<PASS>'@<DP_HOST>"
}

TOOL_NAME[dsinternals]="DSInternals"
TOOL_DESC[dsinternals]="Offline NTDS.dit parsing and AD credential/attribute analysis (PowerShell module, Windows)."
TOOL_CHECK[dsinternals]="file:$TOOLS_DIR/windows-bins/DSInternals.zip"
install_dsinternals() {
  is_installed_file "$TOOLS_DIR/windows-bins/DSInternals.zip" && { skip "DSInternals"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest DSInternals release zip from the GitHub API and download it"
  else
    check_tool curl curl
    local url
    url="$(rf_gh_asset MichaelGrafnetter/DSInternals '\.zip')"
    if [ -z "$url" ]; then
      error "Couldn't resolve the latest DSInternals release zip from the GitHub API — download it by hand from https://github.com/MichaelGrafnetter/DSInternals/releases (or 'Install-Module DSInternals' on Windows)."
      return 1
    fi
    run_step "Downloading DSInternals" rf_wget -q -O "$TOOLS_DIR/windows-bins/DSInternals.zip" "$url" || return 1
  fi
  info "Windows PowerShell module — unzip on Windows and 'Import-Module', or just 'Install-Module DSInternals' there."
}

TOOL_NAME[adcstemplate]="ADCSTemplate"
TOOL_DESC[adcstemplate]="PowerShell module to export/create AD CS certificate templates — handy for standing up (or studying) vulnerable templates in a lab."
TOOL_CHECK[adcstemplate]="file:$TOOLS_DIR/windows-scripts/ADCSTemplate/.git"
install_adcstemplate() {
  is_installed_file "$TOOLS_DIR/windows-scripts/ADCSTemplate/.git" && { skip "ADCSTemplate"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR/windows-scripts"
  dry_or_run "Cloning ADCSTemplate" rf_clone --quiet https://github.com/GoateePFE/ADCSTemplate "$TOOLS_DIR/windows-scripts/ADCSTemplate" || return 1
  info "Windows PowerShell module — Import-Module the .psm1 on a CA/admin host (or 'Install-Module ADCSTemplate')."
}

# ── Reconnaissance & Scanning (additions) ──────────────────────
TOOL_NAME[masscan]="masscan"
TOOL_DESC[masscan]="Internet-scale async TCP port scanner — scans whole ranges in minutes (needs root/raw sockets; keep --rate sane on a client network)."
TOOL_CHECK[masscan]="apt:masscan cmd:masscan"
install_masscan() {
  if is_installed_apt masscan || is_installed_cmd masscan; then skip "masscan"; return 0; fi
  apt_install masscan "https://github.com/robertdavidgraham/masscan (build from source: make)"
}

TOOL_NAME[rustscan]="RustScan"
TOOL_DESC[rustscan]="Ultra-fast Rust port scanner that pipes open ports straight into nmap for service/script scanning."
TOOL_CHECK[rustscan]="cmd:rustscan"
install_rustscan() {
  is_installed_cmd rustscan && { skip "RustScan"; return 0; }
  # apt carries it on some distro versions/arches; the upstream .deb is amd64-only
  if [ "$ARCH_DEB" != amd64 ] && [ "$DRY_RUN" != true ]; then
    if apt_available rustscan; then apt_install rustscan; return $?; fi
    arch_need "RustScan" "cargo install rustscan" amd64 || return 0
  fi
  ensure_dir "$TOOLS_DIR/rustscan"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest RustScan amd64 .deb from the GitHub API, download and 'dpkg -i' it"
  else
    check_tool curl curl
    local url
    if apt_available rustscan; then apt_install rustscan; return $?; fi
    check_tool unzip unzip
    url="$(rf_gh_asset RustScan/RustScan 'rustscan\.deb\.zip')"
    if [ -z "$url" ]; then
      error "Couldn't resolve the RustScan .deb from the GitHub API — grab it by hand from https://github.com/RustScan/RustScan/releases."
      return 1
    fi
    run_step "Downloading RustScan .deb" rf_wget -q -O "$TOOLS_DIR/rustscan/rustscan.deb.zip" "$url" || return 1
    run_step "Unpacking RustScan .deb" unzip -oq "$TOOLS_DIR/rustscan/rustscan.deb.zip" -d "$TOOLS_DIR/rustscan" || return 1
    run_step "Installing RustScan (.deb)" sudo dpkg -i "$TOOLS_DIR/rustscan/rustscan_"*"_amd64.deb"
    run_step "Fixing any missing dependencies" sudo apt-get -f install -y -qq
  fi
}

TOOL_NAME[nessus]="Nessus Essentials"
TOOL_DESC[nessus]="Tenable Nessus vulnerability scanner (web UI at https://localhost:8834) — best-effort install of the latest Debian amd64 build + nessusd service."
TOOL_CHECK[nessus]="file:/opt/nessus/sbin/nessusd"
install_nessus() {
  is_installed_file "/opt/nessus/sbin/nessusd" && { skip "Nessus Essentials"; return 0; }
  arch_need "Nessus Essentials" "get the arm64 package from tenable.com/downloads/nessus" amd64 || return 0
  ensure_dir "$TOOLS_DIR/nessus"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest Nessus Debian amd64 .deb from Tenable's downloads API, 'dpkg -i' it, and enable nessusd"
  else
    check_tool curl curl
    local url
    url="$(curl -fsSL https://www.tenable.com/downloads/api/v2/pages/nessus/files | grep -Po '"file_url":\s*"\K[^"]*debian[^"]*amd64\.deb' | head -1)"
    [ -z "$url" ] && url="$(curl -fsSL https://www.tenable.com/downloads/api/v2/pages/nessus/files | grep -Po '"file":\s*"\K[^"]*debian[^"]*amd64\.deb' | head -1)"
    if [ -z "$url" ]; then
      error "Couldn't resolve a Nessus Debian amd64 .deb from Tenable's API — download it manually from https://www.tenable.com/downloads/nessus (accept the licence) and 'sudo dpkg -i' it."
      return 1
    fi
    [[ "$url" == http* ]] || url="https://www.tenable.com${url}"
    run_step "Downloading Nessus .deb" rf_wget -q -O "$TOOLS_DIR/nessus/nessus.deb" "${url}?i_agree_to_tenable_license_agreement=true" || return 1
    run_step "Installing Nessus (.deb)" sudo dpkg -i "$TOOLS_DIR/nessus/nessus.deb"
    run_step "Enabling nessusd service" sudo systemctl enable --now nessusd
  fi
  info "Finish in the browser at https://localhost:8834 — create an account, pick Nessus Essentials, wait for plugins to compile."
}

