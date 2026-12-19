"""Render docs/manual/tools/tool-reference.md: for every tool RedForge installs — how to check it's
installed, the install commands, and what to do when it breaks.

Called by ci/gen-manual-tools.py with --reference (it parses the transcript and builds the install
commands; this file only lays them out). The check comes from the script's TOOL_CHECK entry — the
same test RedForge's menus use — written out as plain shell.
"""
import re

TOOLS_DIR = "$HOME/Desktop/Tools"
GO_BIN = "$HOME/go/bin"


def _anchor(text):
    return re.sub(r"[^a-z0-9 -]", "", text.lower()).replace(" ", "-")


def _shellpath(v):
    v = v.replace("$TOOLS_DIR", TOOLS_DIR).replace("$GO_BIN", GO_BIN)
    return v


def _pipx_name(v):
    return re.sub(r"[._-]+", "-", v.lower())


def check_cmd(spec, key):
    """TOOL_CHECK spec ('apt:x cmd:y file:z …', OR'd) → one shell line printing installed / NOT installed."""
    if not spec:
        return None
    parts = []
    for p in spec.split():
        kind, _, val = p.partition(":")
        if kind == "apt":
            parts.append(f"dpkg -s {val} >/dev/null 2>&1")
        elif kind == "pipx":
            parts.append(f"pipx list --short 2>/dev/null | grep -qiE '^{_pipx_name(val)} '")
        elif kind == "cmd":
            parts.append(f"command -v {val} >/dev/null")
        elif kind == "file":
            parts.append(f'test -e "{_shellpath(val)}"')
        elif kind == "func" and val == "check_installed_bloodhound":
            parts += ["dpkg -s bloodhound >/dev/null 2>&1", f'test -e "{TOOLS_DIR}/bloodhound-ce/docker-compose.yml"']
        elif kind == "func" and val == "check_installed_vm_guest_tools":
            return ("case \"$(systemd-detect-virt)\" in\n"
                    "  vmware)          dpkg -s open-vm-tools-desktop >/dev/null 2>&1 ;;\n"
                    "  oracle)          dpkg -s virtualbox-guest-x11 >/dev/null 2>&1 ;;\n"
                    "  kvm|qemu)        dpkg -s spice-vdagent >/dev/null 2>&1 ;;\n"
                    "  *)               false ;;\n"
                    "esac && echo \"installed\" || echo \"NOT installed (or bare metal — nothing to install)\"")
    if not parts:
        return None
    cond = parts[0] if len(parts) == 1 else "{ " + " || ".join(parts) + "; }"
    return f'{cond} && echo "installed" || echo "NOT installed"'


def check_explain(spec):
    out = []
    for p in (spec or "").split():
        kind, _, val = p.partition(":")
        out.append({"apt": f"apt package `{val}`", "pipx": f"pipx app `{_pipx_name(val)}`",
                    "cmd": f"command `{val}` on your PATH", "file": f"`{_shellpath(val)}` exists",
                    }.get(kind, "see the check"))
    return " **or** ".join(out)


# ── what each install method needs when it breaks (one section each, linked from every tool) ─────
METHODS = [
    ("apt", "apt packages", [
        ("`E: Unable to locate package` / `has no installation candidate`",
         "sudo apt update\napt-cache policy PACKAGE        # empty = not in your repos (check /etc/apt/sources.list.d/)"),
        ("`dpkg was interrupted` / `held broken packages`",
         "sudo dpkg --configure -a\nsudo apt --fix-broken install -y"),
        ("Files missing or a command crashes after an upgrade",
         "sudo apt install --reinstall -y PACKAGE"),
        ("`NO_PUBKEY` / `The following signatures were invalid` on `apt update`",
         "./redforge fix signkey       # or by hand: ../installation/01-new-vm-setup.md#1-kali-archive-signing-key"),
    ]),
    ("pipx", "pipx (Python apps)", [
        ("`command not found` right after installing",
         "echo \"$PATH\" | tr ':' '\\n' | grep -x \"$HOME/.local/bin\" || pipx ensurepath\nexec zsh                     # or open a new terminal"),
        ("Worked before, now `bad interpreter` / `No module named …` / `python3.X: No such file` "
         "(the system Python was upgraded — common on rolling Kali/Parrot)",
         "pipx reinstall NAME\npipx reinstall-all            # every pipx app at once"),
        ("`'NAME' already seems to be installed` but it's broken",
         "pipx install --force SPEC     # SPEC = what the install block passes to pipx install"),
        ("The install fails while building a dependency (`gssapi`, `krb5-config`, `Python.h`, `openssl` …)",
         "sudo apt install -y build-essential python3-dev libssl-dev libffi-dev libkrb5-dev\n# then run the pipx install line again"),
    ]),
    ("git", "git clones (and their virtualenvs)", [
        ("`destination path '…' already exists`",
         "git -C DIR status             # leftovers from an earlier try?\nrm -rf DIR                    # then run the tool's install block again"),
        ("`pathspec '<commit>' did not match` on checkout",
         "git -C DIR fetch --all --tags\ngit -C DIR checkout COMMIT"),
        ("`venv/bin/python: No such file` / imports fail after a Python upgrade",
         "rm -rf DIR/venv               # then the tool's python3 -m venv + pip install lines again"),
        ("`Permission denied` running the script", "chmod +x DIR/SCRIPT.py"),
    ]),
    ("go", "go install (Go tools)", [
        ("`go: command not found`", "sudo apt install -y golang-go"),
        ("`requires go >= 1.xx` (the distro's Go is older than the tool needs)",
         "GOTOOLCHAIN=auto go install MODULE@VERSION     # Go fetches the toolchain it needs"),
        ("Installed but `command not found`",
         "ls \"$(go env GOPATH)/bin\"      # the binary is here — add it to PATH:\n# ../installation/02-dev-toolchains.md#the-path-block"),
        ("Odd build errors after a Go upgrade", "go clean -cache -modcache\n# then the go install line again"),
    ]),
    ("download", "downloads (curl + sha256sum)", [
        ("`sha256sum` prints **FAILED**",
         "rm -f FILE                    # delete it — never run a file that fails the check\n"
         "# download again; if it still fails, the publisher changed the file since RedForge reviewed it:\n"
         "# update RedForge, or (accepting an unreviewed file) ./redforge --latest install CATEGORY TOOL"),
        ("`curl: (22) … 404`", "# the release was removed upstream — ./redforge --latest install CATEGORY TOOL fetches the newest"),
        ("`unzip`/`tar`/`gunzip`: unexpected end of file", "rm -f FILE                    # half-finished download — run the curl line again"),
    ]),
    ("docker", "Docker / Podman stacks", [
        ("`permission denied … /var/run/docker.sock`",
         "sudo usermod -aG docker \"$USER\"    # then log out and back in (or: newgrp docker)"),
        ("`Cannot connect to the Docker daemon`", "sudo systemctl enable --now docker"),
        ("A web UI doesn't open / port already in use", "ss -ltnp | grep -E ':(8080|7474|7687)\\b'"),
        ("See what a container is doing", "docker ps -a\ndocker logs CONTAINER --tail 50"),
    ]),
]
METHOD_TITLE = {k: t for k, t, _ in METHODS}


def methods_of(body):
    text = "\n".join(body)
    m = []
    if re.search(r"^sudo apt(-get)? (install|upgrade|update)", text, re.M):
        m.append("apt")
    if re.search(r"^pipx install", text, re.M):
        m.append("pipx")
    if re.search(r"^git clone", text, re.M):
        m.append("git")
    if re.search(r"^(GOTOOLCHAIN=\S+ )?go install", text, re.M):
        m.append("go")
    if re.search(r"^curl -fL -o", text, re.M):
        m.append("download")
    if re.search(r"docker|compose", text):
        m.append("docker")
    return m


def tool_fixes(body, spec):
    """Concrete first-aid lines for this tool, from its own install commands."""
    out = []
    text = "\n".join(body)
    pk = []
    for line in body:
        m = re.match(r"sudo apt(?:-get)? install (?:--reinstall )?(?:-y )?(.+)$", line.split(" #")[0].strip())
        if m:
            pk += [w for w in m.group(1).split() if not w.startswith("-") and not w.startswith("/") and not w.startswith("./")]
    if pk:
        out.append(("Reinstall the package" + ("s" if len(pk) > 1 else ""),
                    "sudo apt update && sudo apt install --reinstall -y " + " ".join(dict.fromkeys(pk))))
    px = [_pipx_name(p.partition(":")[2]) for p in (spec or "").split() if p.startswith("pipx:")]
    if not px:
        px = [re.sub(r"^git\+https?://[^/]+/[^/]+/([^.@/]+).*$", r"\1", m.group(1)).lower()
              for m in re.finditer(r"^pipx install (?:--\S+ )*(\S+)", text, re.M)]
    if px and re.search(r"^pipx install", text, re.M):
        out.append(("Rebuild its pipx environment", "pipx reinstall " + px[0]))
    for m in re.finditer(r'^git clone (?:--\S+ )*\S+ "?([^"\n]+?)"?$', text, re.M):
        d = m.group(1)
        venv = re.search(r'python3 -m venv "?(' + re.escape(d) + r'/[^"\s]+)"?', text)
        if venv:
            out.append(("Rebuild its virtualenv", f'rm -rf "{venv.group(1)}"\n# then run the python3 -m venv and pip lines from the install block again'))
        out.append(("Start over (fresh clone)", f'rm -rf "{d}"\n# then run the whole install block again'))
    for m in re.finditer(r"^(?:GOTOOLCHAIN=\S+ )?go install (\S+)", text, re.M):
        out.append(("Rebuild it with the Go version it asks for", f"GOTOOLCHAIN=auto go install {m.group(1)}"))
    for m in re.finditer(r'^curl -fL -o "?([^"\s]+)"?', text, re.M):
        out.append(("Download it again", f'rm -f "{m.group(1)}"\n# then the curl + sha256sum lines again'))
    # identical suggestions from repeated lines
    seen, res = set(), []
    for t, c in out:
        if (t, c) not in seen:
            seen.add((t, c))
            res.append((t, c))
    return res


def render(cats, build_body, name2key, desc, script, home):
    check = dict(re.findall(r'^TOOL_CHECK\[([a-z0-9_]+)\]="([^"]*)"', script, re.M))
    key2cat = {}
    m = re.search(r"declare -A CATEGORY_TOOLS=\((.*?)\n\)", script, re.S)
    for ck, tools in re.findall(r'\[([a-z0-9_]+)\]="([^"]*)"', m.group(1)):
        for k in tools.split():
            key2cat.setdefault(k, ck)
    out = []
    w = out.append
    total = sum(len(c["tools"]) for c in cats)
    w("# Tool reference — install, check, fix")
    w("")
    w(f"Every tool RedForge installs ({total}), each with:")
    w("")
    w("- **Is it installed?** — the same check RedForge's menus use, as one line you can paste.")
    w("- **Install** — the exact commands the script runs (pinned versions, checksums).")
    w("- **If it breaks** — first aid for this tool, then the common fixes for how it was installed.")
    w("")
    w("> Generated from the script (`python3 ci/gen-manual-tools.py <transcript> --reference`), so it")
    w("> matches what RedForge does. The same install commands, grouped for reading straight through, are in")
    w("> [../installation/03-tools-by-category.md](../installation/03-tools-by-category.md).")
    w("")
    w("## With RedForge")
    w("")
    w("```bash")
    w("./redforge list                          # every tool with ✓ installed / ✗ missing")
    w("./redforge install CATEGORY TOOL         # install one tool (skips it if it's already there)")
    w("./redforge uninstall TOOL && ./redforge install CATEGORY TOOL   # clean reinstall")
    w("./redforge outdated TOOL                 # newer version available?")
    w("./redforge update TOOL                   # update it")
    w("./redforge fix-missing                   # re-check the base setup (headers, go/pipx, PATH …)")
    w("./redforge doctor                        # distro, containers, toolchains, key dependencies")
    w("```")
    w("")
    w("`TOOL` is the key shown under each tool's name below; `CATEGORY` is the one next to it.")
    w("")
    w("## Common fixes by install method")
    w("")
    for k, title, items in METHODS:
        w(f"### {title}")
        w("")
        for prob, fix in items:
            w(f"**{prob}**")
            w("")
            w("```bash")
            w(fix)
            w("```")
            w("")
    w("## Tools")
    w("")
    for c in cats:
        w(f"- [{c['name']}](#{_anchor(c['name'])}) — " + ", ".join(
            f"[{t['name']}](#{_anchor(t['name'])})" for t in c["tools"]))
    w("")
    for c in cats:
        w(f"## {c['name']}")
        w("")
        for t in c["tools"]:
            key = name2key.get(t["name"], "")
            body = build_body(t)
            spec = check.get(key, "")
            w(f"### {t['name']}")
            w("")
            meta = f"`{key}` · category `{key2cat.get(key, '?')}`"
            w(f"{desc.get(key, '')}  \n{meta}" if desc.get(key) else meta)
            w("")
            w("**Is it installed?**" + (f" — {check_explain(spec)}" if spec and "func:" not in spec else ""))
            w("")
            cc = check_cmd(spec, key)
            if cc:
                w("```bash")
                w(cc)
                w("```")
            else:
                w("This is a one-off action, not an install — there's nothing to check afterwards.")
            w("")
            w("**Install**")
            w("")
            if body:
                w("```bash")
                w("\n".join(body))
                w("```")
            else:
                w("RedForge has nothing to run for this one on a fresh Kali (see the notes).")
            notes = [n for n in t["notes"] if not n.startswith("Run these yourself")]
            if notes:
                w("")
                for n in notes:
                    w(f"- {home(n)}")
            w("")
            w("**If it breaks**")
            w("")
            fixes = tool_fixes(body, spec)
            for title, cmd in fixes:
                w(f"- {title}:")
                w("")
                w("  ```bash")
                w("\n".join("  " + x for x in cmd.splitlines()))
                w("  ```")
            ms = methods_of(body)
            if ms:
                w("- More: " + " · ".join(f"[{METHOD_TITLE[x]}](#{_anchor(METHOD_TITLE[x])})" for x in ms))
            if spec:
                w(f"- With RedForge: `./redforge uninstall {key} && ./redforge install {key2cat.get(key, 'CATEGORY')} {key}`")
            else:
                w(f"- With RedForge: run it again — `./redforge install {key2cat.get(key, 'CATEGORY')} {key}`")
            w("")
    print("\n".join(out).rstrip() + "\n")
