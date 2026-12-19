# Dev toolchains by hand — pipx, Go, Rust, Nim

What `./redforge toolchain all` (menu **DEV TOOLCHAINS → pipx · Go · Rust · Nim**) does, as plain
commands. Run as your normal user. Rust and Nim go into your home folder, not system-wide.

## Contents

- [pipx — Python apps in their own virtualenvs](#pipx--python-apps-in-their-own-virtualenvs)
- [Go](#go)
- [Rust — rustup + stable toolchain](#rust--rustup--stable-toolchain)
- [Rust — Windows target](#rust--windows-target)
- [Nim 2.4.4 — compiler, nimble, Windows cross-compiler](#nim-244--compiler-nimble-windows-cross-compiler)
- [Nim packages](#nim-packages)
- [The PATH block](#the-path-block)
- [Check everything](#check-everything)

## pipx — Python apps in their own virtualenvs

```bash
sudo apt install -y pipx python3-venv python3-argcomplete
```

Then add [the PATH block](#the-path-block) so `~/.local/bin` (where pipx puts commands) is on your
`PATH` and `pipx <Tab>` completes.

## Go

```bash
sudo apt install -y golang-go
go version
```

`go install` puts binaries in `$(go env GOPATH)/bin` — normally `~/go/bin`. The PATH block adds it.

## Rust — rustup + stable toolchain

Downloads the pinned `rustup-init` (checksum checked), installs Rust stable into `~/.cargo`
(about 300 MB) without letting rustup edit your shell files — the PATH block handles that.

```bash
mkdir -p /tmp/rustup && cd /tmp/rustup
curl -fL -o rustup-init https://static.rust-lang.org/rustup/archive/1.29.4/x86_64-unknown-linux-gnu/rustup-init
echo "dd881cd289f588cae10e098b675fe77e2dc66cba7246a2ef2381f33a0f363c13  rustup-init" | sha256sum -c -
chmod +x rustup-init
./rustup-init -y --no-modify-path --profile default --default-toolchain stable    # the file must be named exactly 'rustup-init'
cd ~ && rm -rf /tmp/rustup
. "$HOME/.cargo/env"
rustc --version && cargo --version
```

(arm64: `…/1.29.4/aarch64-unknown-linux-gnu/rustup-init`, sha256
`62688ed6e38d7331725d3d7d6029811188350be85d74f07f6edf22929a8a9125`.)

## Rust — Windows target

Lets `cargo build --target x86_64-pc-windows-gnu` produce `.exe` files.

```bash
sudo apt install -y mingw-w64
~/.cargo/bin/rustup target add x86_64-pc-windows-gnu
```

Test it:

```bash
cargo new /tmp/hello-win && cd /tmp/hello-win
cargo build --release --target x86_64-pc-windows-gnu
ls target/x86_64-pc-windows-gnu/release/hello-win.exe
cd ~ && rm -rf /tmp/hello-win
```

## Nim 2.4.4 — compiler, nimble, Windows cross-compiler

`gcc` builds Linux binaries; `mingw-w64` is what `nim c -d:mingw` uses for Windows ones. The
official build is unpacked to `~/.local/share/nim/nim-2.4.4` and `~/.local/share/nim/current` points
at it, so a later version can sit next to it.

```bash
sudo apt install -y build-essential git mingw-w64
curl -fL -o /tmp/nim.tar.xz https://nim-lang.org/download/nim-2.4.4-linux_x64.tar.xz
echo "8b6b8f7c633d2dd90051dbf22ab3b7cbac24a59d33dcf9a6426dceac2ac4ecd2  /tmp/nim.tar.xz" | sha256sum -c -
mkdir -p ~/.local/share/nim
tar -xJf /tmp/nim.tar.xz -C ~/.local/share/nim
ln -sfnT nim-2.4.4 ~/.local/share/nim/current
rm /tmp/nim.tar.xz
~/.local/share/nim/current/bin/nim --version
```

(arm64: `nim-2.4.4-linux_arm64.tar.xz`, sha256
`b951de829180147c75f53cc253b0e10129a538d986de26d11096412612df879b`. On other CPUs:
`sudo apt install -y nim`.)

## Nim packages

After the PATH block is loaded (`nimble` on your `PATH`):

```bash
nimble refresh -y
# for Windows tooling
nimble install -y winim ptr_math nimcrypto zippy puppy
# for Linux tooling
nimble install -y cligen jsony regex nimcrypto zippy puppy
```

Test a Windows build:

```bash
echo 'echo "hello from nim"' > /tmp/hello.nim
nim c -d:mingw --cpu:amd64 -o:/tmp/hello.exe /tmp/hello.nim && ls -la /tmp/hello.exe
```

## The PATH block

RedForge appends this block to the end of `~/.zshrc` and `~/.bashrc` (after backing each one up as
`~/.zshrc.bak.<timestamp>`). Paste it yourself the same way — once per file:

```bash
cp -p ~/.zshrc ~/.zshrc.bak.$(date +%s)
cat >> ~/.zshrc <<'EOF'

# >>> redforge paths >>>
_rf_add()   { case ":$PATH:" in *":$1:"*) ;; *) PATH="$PATH:$1" ;; esac; }   # after system dirs
_rf_first() { case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac; }   # before system dirs
_rf_add   "$HOME/.local/bin"                 # pipx apps
_rf_add   "$HOME/go/bin"                     # go install
_rf_first "$HOME/.local/share/nim/current/bin"  # Nim compiler (RedForge's pinned build)
_rf_first "$HOME/.nimble/bin"                # nimble packages
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"   # Rust via rustup (ahead of apt's rustc)
unset -f _rf_add _rf_first; export PATH
if command -v register-python-argcomplete >/dev/null 2>&1; then   # pipx <Tab> completion
  if [ -n "${ZSH_VERSION:-}" ]; then
    typeset -f compdef >/dev/null 2>&1 && autoload -U bashcompinit && bashcompinit && eval "$(register-python-argcomplete pipx)"
  elif [ -n "${BASH_VERSION:-}" ]; then
    eval "$(register-python-argcomplete pipx)"
  fi
fi
true   # always end with success, so 'source ~/.zshrc && …' keeps working
# <<< redforge paths <<<
EOF
source ~/.zshrc
```

Do the same with `~/.bashrc` in place of `~/.zshrc`. If you set a custom `GOBIN` or `GOPATH`, use
that `bin` folder instead of `$HOME/go/bin` (`go env GOBIN GOPATH` shows them).

Keep the `# >>> redforge paths >>>` / `# <<< redforge paths <<<` lines: if you later run RedForge it
recognises the block and replaces it instead of adding a second copy.

## Check everything

```bash
pipx --version
go version
rustc --version; rustup target list --installed
nim --version | head -1; nimble --version | head -1
echo "$PATH" | tr ':' '\n' | grep -E 'local/bin|go/bin|cargo|nim'
```
