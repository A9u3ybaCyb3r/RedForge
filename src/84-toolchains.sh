# ═════════════════════════════════════════════════════════════════
# DEV TOOLCHAINS — pipx · Go · Rust · Nim
# Per-user installs (nothing in /usr/local), pinned downloads, and a
# real test build after install so "installed" means "it compiles".
# ═════════════════════════════════════════════════════════════════
RUSTUP_INIT_URL="https://static.rust-lang.org/rustup/dist/${ARCH_UNAME}-unknown-linux-gnu/rustup-init"
RUST_WIN_TARGET="x86_64-pc-windows-gnu"
NIM_VERSION="2.4.4"
# Package sets — override with REDFORGE_NIM_WINDOWS / REDFORGE_NIM_LINUX (space-separated nimble names)
NIM_PKGS_WINDOWS="${REDFORGE_NIM_WINDOWS:-winim ptr_math nimcrypto zippy puppy}"
NIM_PKGS_LINUX="${REDFORGE_NIM_LINUX:-cligen jsony regex nimcrypto zippy puppy}"
declare -A NIM_PKG_DESC=(
  [winim]="Windows API bindings (Win32, COM, CLR hosting) — the base of most Nim tooling for Windows"
  [ptr_math]="Pointer arithmetic — needed when walking raw Windows structures and buffers"
  [nimcrypto]="Hashes and ciphers in pure Nim (SHA-2, AES, HMAC, …)"
  [zippy]="zlib / gzip / zip compression in pure Nim"
  [puppy]="HTTP client — WinHTTP on Windows, libcurl on Linux"
  [cligen]="Turns a proc into a complete command-line interface (flags, help)"
  [jsony]="Fast JSON serialisation / parsing"
  [regex]="Pure-Nim regular expressions (no PCRE needed)"
)

cargo_dir() { echo "${CARGO_HOME:-$HOME/.cargo}/bin"; }
rust_installed() { [ -x "$(cargo_dir)/rustup" ]; }
# run a command with rustup's toolchain ahead of apt's /usr/bin/rustc (otherwise cargo picks apt's rustc,
# which has no extra targets) — the same order ~/.cargo/env gives new shells
rust_env() { PATH="$(cargo_dir):$PATH" "$@"; }
rust_ver() { "$(cargo_dir)/rustc" --version 2>/dev/null | awk '{print $2}'; }
rust_has_win() { rust_installed && "$(cargo_dir)/rustup" target list --installed 2>/dev/null | grep -qx "$RUST_WIN_TARGET"; }
nim_arch() { case "$ARCH_DEB" in amd64) echo x64 ;; arm64) echo arm64 ;; *) return 1 ;; esac; }
nim_url() { echo "https://nim-lang.org/download/nim-${NIM_VERSION}-linux_$(nim_arch).tar.xz"; }
nim_cmd() { if [ -x "$NIM_HOME/current/bin/$1" ]; then echo "$NIM_HOME/current/bin/$1"; else command -v "$1"; fi; }
nim_ver() { local n; n="$(nim_cmd nim)" && [ -n "$n" ] && "$n" -v 2>/dev/null | head -1 | awk '{print $4}'; }
nim_pkg_installed() { compgen -G "${NIMBLE_DIR:-$HOME/.nimble}/pkgs2/${1}-*" >/dev/null || compgen -G "${NIMBLE_DIR:-$HOME/.nimble}/pkgs/${1}-*" >/dev/null; }
pipx_ver() { pipx --version 2>/dev/null; }
# count venvs, not 'pipx list' — pipx hides apps whose Python broke
pipx_count() { local d; d="$(pipx environment --value PIPX_LOCAL_VENVS 2>/dev/null)"; find "$d" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | grep -c . ; }
# pipx apps whose venv Python no longer runs (typical after Python 3.x → 3.y on a rolling distro)
pipx_broken() {
  local d v
  d="$(pipx environment --value PIPX_LOCAL_VENVS 2>/dev/null)"; [ -d "$d" ] || return 0
  for v in "$d"/*/; do
    [ -d "$v" ] || continue
    "${v}bin/python" -c '' >/dev/null 2>&1 || basename "$v"
  done
}

# tc_apt_need <pkg>…  — install only the missing ones; sudo is only asked for when something is missing.
# mingw-w64 counts as present when its x86_64 compiler is (Kali's fix-missing installs just that half).
tc_apt_need() {
  local p miss=()
  for p in "$@"; do
    case "$p" in   # any provider of the command counts (e.g. netcat-traditional's nc)
      mingw-w64)      command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1 && continue ;;
      netcat-openbsd) command -v nc >/dev/null 2>&1 && continue ;;
      bat)            command -v batcat >/dev/null 2>&1 || command -v bat >/dev/null 2>&1 && continue ;;
      zoxide|eza|atuin|starship|rlwrap) command -v "$p" >/dev/null 2>&1 && continue ;;
    esac
    is_installed_apt "$p" || miss+=("$p")
  done
  [ "${#miss[@]}" -gt 0 ] || return 0
  ensure_sudo
  sys_apt_ensure "${miss[@]}"
}

# tc_check_bin <file> <ELF|PE32+> <label>  — confirm a test build produced the right kind of binary
tc_check_bin() {
  if [ -f "$1" ] && file -b "$1" 2>/dev/null | grep -q "^$2"; then info "$3 ${DIM}($(file -b "$1" | cut -d, -f1-2))${NC}"; return 0; fi
  error "$3 — the test build did not produce a $2 binary"; return 1
}

# ── pipx ─────────────────────────────────────────────────────────
tc_pipx_setup() {
  section "pipx — Python apps in their own virtualenvs"
  tc_apt_need pipx python3-venv python3-argcomplete
  shell_paths_install
  command -v pipx >/dev/null 2>&1 && info "pipx $(pipx_ver) · $(pipx_count) app(s) · binaries in ~/.local/bin"
  return 0
}
tc_pipx_upgrade() {
  section "pipx — upgrade every app"
  command -v pipx >/dev/null 2>&1 || { error "pipx isn't installed — run: ./${APP_CMD} toolchain pipx"; return 1; }
  dry_or_run "Upgrading $(pipx_count) pipx app(s)" pipx upgrade-all
  pipx_cache_clear
}
tc_pipx_repair() {
  local quiet="${1:-}" b=() x
  command -v pipx >/dev/null 2>&1 || return 0
  mapfile -t b < <(pipx_broken)
  if [ "${#b[@]}" -eq 0 ]; then [ -z "$quiet" ] && info "Every pipx app has a working Python ($(python3 --version 2>&1))"; return 0; fi
  warn "${#b[@]} pipx app(s) point at a Python that no longer runs: ${b[*]}"
  note "That happens when the distro moves to a new Python. Reinstalling them on $(python3 --version 2>&1)…"
  for x in "${b[@]}"; do dry_or_run "Reinstalling $x" pipx reinstall --python python3 "$x"; done
  pipx_cache_clear
}
tc_pipx_install() {
  local spec="$1"
  command -v pipx >/dev/null 2>&1 || tc_pipx_setup
  dry_or_run "pipx install $spec" pipx install "$spec"
  pipx_cache_clear
}

# ── Go ───────────────────────────────────────────────────────────
tc_go_setup() {
  section "Go"
  tc_apt_need golang-go
  GO_BIN="$(go_bin_dir)"
  shell_paths_install
  command -v go >/dev/null 2>&1 && info "$(go version | awk '{print $3}') · go install → $(home_rel "$GO_BIN")"
  return 0
}

# ── Rust ─────────────────────────────────────────────────────────
tc_rust_setup() {
  section "Rust — rustup + stable toolchain"
  arch_need "Rust (rustup)" "sudo apt install rustc cargo" amd64 arm64 || return 1
  if rust_installed; then
    skip "rustup $("$(cargo_dir)/rustup" --version 2>/dev/null | awk '{print $2}') · rustc $(rust_ver)"
  else
    if dpkg -s rustc >/dev/null 2>&1; then
      note "apt's rustc $(rustc --version 2>/dev/null | awk '{print $2}') stays installed; rustup's toolchain comes first in new shells."
    fi
    check_tool curl curl
    if [ "$DRY_RUN" = true ]; then
      echo -e "${DIM}[dry-run]${NC} would download rustup-init (sha256-pinned in redforge.pins) and run: rustup-init -y --no-modify-path --profile default --default-toolchain stable"
    else
      # rustup decides what to do from its own file name, so it must be called exactly 'rustup-init'
      local td; td="$(mktemp -d)"
      rf_dl "$RUSTUP_INIT_URL" "$td/rustup-init" || { error "rustup-init download failed or didn't match its pin — nothing installed."; rm -rf "$td"; return 1; }
      chmod +x "$td/rustup-init"
      run_step "Installing Rust stable into ~/.cargo (~300 MB)" "$td/rustup-init" -y --no-modify-path --profile default --default-toolchain stable
      local rc=$?; rm -rf "$td"; [ "$rc" -eq 0 ] || return 1
    fi
  fi
  shell_paths_install
  [ "$DRY_RUN" = true ] || tc_rust_verify linux
}
tc_rust_windows() {
  section "Rust — Windows target ($RUST_WIN_TARGET)"
  rust_installed || [ "$DRY_RUN" = true ] || { error "Install Rust first: ./${APP_CMD} toolchain rust"; return 1; }
  tc_apt_need mingw-w64
  if rust_has_win; then skip "Rust target $RUST_WIN_TARGET"
  else dry_or_run "Adding the $RUST_WIN_TARGET target" "$(cargo_dir)/rustup" target add "$RUST_WIN_TARGET"; fi
  [ "$DRY_RUN" = true ] || tc_rust_verify windows
}
tc_rust_update() {
  section "Rust — update"
  rust_installed || { error "rustup isn't installed — run: ./${APP_CMD} toolchain rust"; return 1; }
  local before; before="$(rust_ver)"
  dry_or_run "rustup self update" "$(cargo_dir)/rustup" self update
  dry_or_run "rustup update (every installed toolchain)" "$(cargo_dir)/rustup" update
  [ "$DRY_RUN" = true ] || info "rustc $before → $(rust_ver)"
}
# tc_rust_verify [linux|windows|all]  — build a hello-world (no network, no crates) and check the binary type
tc_rust_verify() {
  local what="${1:-all}" tdir fails=0
  rust_installed || { error "rustup isn't installed"; return 1; }
  tdir="$(mktemp -d)"
  ( cd "$tdir" && rust_env "$(cargo_dir)/cargo" new --quiet rf_hello >/dev/null 2>&1 ) || { error "cargo new failed"; rm -rf "$tdir"; return 1; }
  if [ "$what" != windows ]; then
    ( cd "$tdir/rf_hello" && rust_env "$(cargo_dir)/cargo" build --quiet --release >/dev/null 2>&1 )
    tc_check_bin "$tdir/rf_hello/target/release/rf_hello" ELF "Rust builds Linux binaries" || fails=1
  fi
  if [ "$what" != linux ] && rust_has_win; then
    ( cd "$tdir/rf_hello" && rust_env "$(cargo_dir)/cargo" build --quiet --release --target "$RUST_WIN_TARGET" >/dev/null 2>&1 )
    tc_check_bin "$tdir/rf_hello/target/$RUST_WIN_TARGET/release/rf_hello.exe" PE32+ "Rust cross-compiles Windows .exe files" || fails=1
  fi
  rm -rf "$tdir"; return $fails
}

# ── Nim ──────────────────────────────────────────────────────────
tc_nim_setup() {
  section "Nim $NIM_VERSION — compiler, nimble, Windows cross-compiler"
  # gcc builds Linux binaries; mingw-w64 is what 'nim c -d:mingw' uses for Windows ones
  tc_apt_need build-essential git mingw-w64
  if ! nim_arch >/dev/null; then
    warn "No upstream Nim build for $ARCH_DEB — using the distro package instead."
    tc_apt_need nim
  elif [ "$(nim_ver)" = "$NIM_VERSION" ] && [ -x "$NIM_HOME/current/bin/nim" ]; then
    skip "Nim $NIM_VERSION ($(home_rel "$NIM_HOME")/current)"
  elif [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would download $(nim_url) (sha256-pinned), unpack it to $(home_rel "$NIM_HOME")/nim-$NIM_VERSION and point $(home_rel "$NIM_HOME")/current at it"
  else
    local t; t="$(mktemp)"
    rf_dl "$(nim_url)" "$t" || { error "Nim download failed or didn't match its pin — nothing installed."; rm -f "$t"; return 1; }
    mkdir -p "$NIM_HOME"
    run_step "Unpacking Nim $NIM_VERSION" tar -xJf "$t" -C "$NIM_HOME" || { rm -f "$t"; return 1; }
    rm -f "$t"
    if [ -e "$NIM_HOME/current" ] && [ ! -L "$NIM_HOME/current" ]; then
      mv "$NIM_HOME/current" "$NIM_HOME/current.moved-aside.$(date +%s)"
      warn "$(home_rel "$NIM_HOME")/current was a real folder, not RedForge's link — moved it aside."
    fi
    ln -sfnT "nim-$NIM_VERSION" "$NIM_HOME/current" || { error "Couldn't point $(home_rel "$NIM_HOME")/current at nim-$NIM_VERSION"; return 1; }
    info "Nim $(nim_ver) · nimble $("$NIM_HOME/current/bin/nimble" --version 2>/dev/null | head -1 | awk '{print $2}') in $(home_rel "$NIM_HOME")/current"
    local old; for old in "$NIM_HOME"/nim-*; do
      [ "$old" != "$NIM_HOME/nim-$NIM_VERSION" ] && [ -d "$old" ] && note "Older Nim still on disk (safe to delete): $(home_rel "$old")"
    done
  fi
  shell_paths_install
}
# tc_nim_packages <windows|linux|custom> [pkg…]
tc_nim_packages() {
  local set="$1"; shift
  local pkgs=() p nimble
  case "$set" in
    windows) read -ra pkgs <<<"$NIM_PKGS_WINDOWS"; section "Nim packages for Windows" ;;
    linux)   read -ra pkgs <<<"$NIM_PKGS_LINUX";   section "Nim packages for Linux" ;;
    *)       pkgs=("$@"); section "Nim packages" ;;
  esac
  [ "${#pkgs[@]}" -gt 0 ] || { warn "No packages given."; return 1; }
  nimble="$(nim_cmd nimble)"
  if [ -z "$nimble" ] && [ "$DRY_RUN" != true ]; then error "Nim isn't installed — run: ./${APP_CMD} toolchain nim"; return 1; fi
  nimble="${nimble:-nimble}"
  local todo=() rc=0
  for p in "${pkgs[@]}"; do
    [[ "$p" =~ ^[A-Za-z0-9_.@#/:+-]+$ ]] || { error "Not a valid nimble package name: $p"; rc=1; continue; }
    if nim_pkg_installed "$p"; then skip "nimble $p"; else todo+=("$p"); fi
  done
  [ "${#todo[@]}" -gt 0 ] || return $rc
  dry_or_run "Refreshing the nimble package list" "$nimble" refresh -y
  for p in "${todo[@]}"; do dry_or_run "nimble install $p" "$nimble" install -y "$p" || rc=1; done
  return $rc
}
# Test builds: a Linux binary, and (with winim present) a Windows .exe that calls the Win32 API.
tc_nim_verify() {
  section "Nim — test builds"
  local nim tdir fails=0; nim="$(nim_cmd nim)"
  [ -n "$nim" ] || { error "Nim isn't installed"; return 1; }
  tdir="$(mktemp -d)"
  printf 'import std/[os, strutils]\necho "redforge ", paramCount(), " ", "ok".toUpperAscii\n' > "$tdir/lin.nim"
  ( cd "$tdir" && "$nim" c -d:release --hints:off --verbosity:0 -o:"$tdir/lin" lin.nim >/dev/null 2>&1 )
  tc_check_bin "$tdir/lin" ELF "Nim builds Linux binaries" || fails=1
  if nim_pkg_installed winim; then
    printf 'import winim/lean\necho "pid ", GetCurrentProcessId()\n' > "$tdir/win.nim"
    ( cd "$tdir" && "$nim" c -d:mingw --cpu:amd64 -d:release --hints:off --verbosity:0 -o:"$tdir/win.exe" win.nim >/dev/null 2>&1 )
    tc_check_bin "$tdir/win.exe" PE32+ "Nim cross-compiles Windows .exe files with winim" || fails=1
  else
    note "winim isn't installed — skipped the Windows test build (./${APP_CMD} toolchain nim windows)."
  fi
  rm -rf "$tdir"; return $fails
}
tc_nim_update() {
  local p list=()
  if [ "$(nim_ver)" != "$NIM_VERSION" ]; then tc_nim_setup || return 1
  else section "Nim"; info "Nim $NIM_VERSION is the pinned version"; fi
  for p in $NIM_PKGS_WINDOWS $NIM_PKGS_LINUX; do nim_pkg_installed "$p" && [[ " ${list[*]} " != *" $p "* ]] && list+=("$p"); done
  [ "${#list[@]}" -gt 0 ] || return 0
  section "Nim packages — update"
  dry_or_run "Refreshing the nimble package list" "$(nim_cmd nimble)" refresh -y
  for p in "${list[@]}"; do dry_or_run "nimble install $p (newest release)" "$(nim_cmd nimble)" install -y "$p"; done
}

# ── status + dispatcher ──────────────────────────────────────────
tc_status() {
  section "Dev toolchains"
  local b n w l p
  if command -v pipx >/dev/null 2>&1; then
    mapfile -t b < <(pipx_broken)
    if [ "${#b[@]}" -gt 0 ]; then kv warn pipx "$(pipx_ver) · $(pipx_count) apps · ${YELLOW}${#b[@]} broken${NC} (./${APP_CMD} toolchain pipx repair)"
    else kv ok pipx "$(pipx_ver) · $(pipx_count) apps · all healthy"; fi
  else kv bad pipx "not installed  (./${APP_CMD} toolchain pipx)"; fi
  if command -v go >/dev/null 2>&1; then kv ok Go "$(go version | awk '{print $3}') · go install → $(home_rel "$GO_BIN")"
  else kv bad Go "not installed  (./${APP_CMD} toolchain go)"; fi
  if rust_installed; then
    kv ok Rust "rustc $(rust_ver) via rustup · Windows target: $(rust_has_win && echo yes || echo "no (./${APP_CMD} toolchain rust windows)")"
  elif command -v rustc >/dev/null 2>&1; then kv warn Rust "apt rustc $(rustc --version | awk '{print $2}') only — no rustup, so no extra targets  (./${APP_CMD} toolchain rust)"
  else kv bad Rust "not installed  (./${APP_CMD} toolchain rust)"; fi
  if [ -n "$(nim_ver)" ]; then
    w=0; for p in $NIM_PKGS_WINDOWS; do nim_pkg_installed "$p" && w=$((w + 1)); done
    l=0; for p in $NIM_PKGS_LINUX; do nim_pkg_installed "$p" && l=$((l + 1)); done
    n="$(wc -w <<<"$NIM_PKGS_WINDOWS")"
    kv "$([ "$(nim_ver)" = "$NIM_VERSION" ] && echo ok || echo warn)" Nim "$(nim_ver)$([ "$(nim_ver)" != "$NIM_VERSION" ] && echo " (pinned: $NIM_VERSION)") · Windows pkgs ${w}/${n} · Linux pkgs ${l}/$(wc -w <<<"$NIM_PKGS_LINUX")"
  else kv bad Nim "not installed  (./${APP_CMD} toolchain nim)"; fi
  if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then kv ok MinGW "x86_64-w64-mingw32-gcc $(x86_64-w64-mingw32-gcc -dumpversion 2>/dev/null) — Windows cross-compiler"
  else kv warn MinGW "not installed — needed to build Windows binaries (installed with Rust's Windows target or Nim)"; fi
  p="$(shell_block_state)"
  if [ -n "$p" ]; then kv ok Shell "PATH block in ${p//+/ and } rc"; else kv warn Shell "no RedForge PATH block yet  (./${APP_CMD} toolchain shell)"; fi
  echo ""
}

cmd_toolchain_help() {
  cat <<EOF
${CYAN}DEV TOOLCHAINS${NC}  ./${APP_CMD} toolchain <name> [action]
  status                     Versions, health and shell integration of every toolchain (default)
  all                        pipx + Go + Rust (+ Windows target) + Nim with both package sets
  pipx [setup|upgrade|repair|install <app>…]
                             setup: pipx, argcomplete, PATH · upgrade: pipx upgrade-all
                             repair: reinstall apps broken by a Python upgrade · install: any PyPI name or git+URL
  go                         golang-go + go-install directory on PATH
  rust [setup|windows|update|verify]
                             rustup + stable (pinned rustup-init) · windows: $RUST_WIN_TARGET + mingw-w64
  nim [setup|windows|linux|add <pkg>…|update|verify]
                             setup: Nim $NIM_VERSION + both package sets + test builds
                             windows: $NIM_PKGS_WINDOWS
                             linux:   $NIM_PKGS_LINUX
  shell                      Write/refresh the PATH block in ~/.zshrc and ~/.bashrc
EOF
}

cmd_toolchain() {
  local what="${1:-status}" act="${2:-}"
  case "$what" in
    status|"") tc_status ;;
    all)
      report_begin
      tc_pipx_setup; tc_go_setup; tc_rust_setup && tc_rust_windows
      tc_nim_setup && tc_nim_packages windows; tc_nim_packages linux; [ "$DRY_RUN" = true ] || tc_nim_verify
      run_report; tc_status ;;
    pipx)
      case "${act:-setup}" in
        setup) tc_pipx_setup ;;
        upgrade|update) tc_pipx_upgrade ;;
        repair|fix) section "pipx — repair"; tc_pipx_repair ;;
        install) shift 2; [ $# -gt 0 ] || { error "Usage: ./${APP_CMD} toolchain pipx install <app|git+url>…"; return 1; }
                 local s; for s in "$@"; do tc_pipx_install "$s"; done ;;
        *) cmd_toolchain_help; return 1 ;;
      esac ;;
    go|golang) tc_go_setup ;;
    rust|rustup|cargo)
      case "${act:-setup}" in
        setup|install) tc_rust_setup ;;
        windows|win) tc_rust_windows ;;
        update|upgrade) tc_rust_update ;;
        verify|test) section "Rust — test builds"; tc_rust_verify all ;;
        *) cmd_toolchain_help; return 1 ;;
      esac ;;
    nim|nimble)
      case "${act:-setup}" in
        setup|install|all) tc_nim_setup && { tc_nim_packages windows; tc_nim_packages linux; [ "$DRY_RUN" = true ] || tc_nim_verify; } ;;
        windows|win) tc_nim_packages windows ;;
        linux) tc_nim_packages linux ;;
        add) shift 2; [ $# -gt 0 ] || { error "Usage: ./${APP_CMD} toolchain nim add <nimble-package>…"; return 1; }; tc_nim_packages custom "$@" ;;
        update|upgrade) tc_nim_update ;;
        verify|test) tc_nim_verify ;;
        *) cmd_toolchain_help; return 1 ;;
      esac ;;
    shell|path|paths) section "Shell PATH block"; shell_paths_install force ;;
    help|-h|--help) cmd_toolchain_help ;;
    *) error "Unknown toolchain: $what"; cmd_toolchain_help; return 1 ;;
  esac
}

