# ═════════════════════════════════════════════════════════════════
# ENGAGEMENT TOOLS (shell extras "engage" and "safehist")
#
# engage    one command that sets the client's folder, target and domain in every open terminal,
#           and can record terminals. A small Python program (engage.py) does the file work; the
#           shells only read the result. State: /run/user/<uid>/redforge-engage (gone at logout),
#           saved values: <engagement folder>/engagement.conf (parsed, never executed).
# safehist  commands with a password, hash or token in them stay out of the history file.
# ═════════════════════════════════════════════════════════════════
shell_engage_on() { [[ " $SHELL_EXTRAS_ON " == *" engage "* ]]; }
shell_engage_file() { echo "${XDG_CONFIG_HOME:-$HOME/.config}/redforge/engage.py"; }
shell_engage_install() {
  local f; f="$(shell_engage_file)"
  if ! shell_engage_on; then rm -f "$f"; return 0; fi
  mkdir -p "$(dirname "$f")" && shell_engage_py > "$f.new" && mv -f "$f.new" "$f"
}

shell_engage_py() { cat <<'PYEOF'
#!/usr/bin/env python3
"""engage - RedForge's engagement helper. The shell function of the same name runs this file.
Written by RedForge (./redforge shell); changes here are overwritten."""
import datetime, difflib, os, re, sys, tempfile

BASE = os.path.expanduser(os.environ.get("ENGAGEMENTS_DIR") or "~/engagements")
TFILE = os.environ.get("RF_TFILE") or ""
STATE = TFILE[:-len("target")] + "engage" if TFILE.endswith("redforge-target") else ""
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}\Z")
TARGET = re.compile(r"[\]\[A-Za-z0-9_.:/][\]\[A-Za-z0-9_.:/%,-]*\Z")
DOMAIN = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,252}\Z")
RESERVED = {"off", "log", "list", "transcript", "help", "target"}
USAGE = """usage:
  engage                       what's active, and your engagements
  engage <name>                switch to it (creates ~/engagements/<name> the first time)
      [--target <ip|host|range|url>] [--domain <domain>]
  engage --domain <domain>     change the active one (same for --target; 'none' clears)
  engage log on|off            record terminals of this engagement (off unless you turn it on)
  engage transcript [name]     turn the recordings into one readable text file
  engage off                   leave: clears the target and domain in every terminal
In your commands: $TARGET  $DOMAIN  $ENGAGEMENT  $ENGDIR"""


def die(msg):
    sys.exit("engage: " + msg)


def short(p):
    h = os.path.expanduser("~")
    return "~" + p[len(h):] if p.startswith(h + "/") else p


def write(path, text):
    """Private and all-or-nothing."""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".rf-")   # mkstemp: 0600
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def folder(name):
    return os.path.join(BASE, name)


def load(name):
    c = {"TARGET": "", "DOMAIN": "", "LOG": "no"}
    try:
        with open(folder(name) + "/engagement.conf", errors="replace") as f:
            for line in f:
                k, _, v = line.strip().partition("=")
                if k in c:
                    c[k] = v
    except OSError:
        pass
    # the file may be edited by hand or come from someone else: drop anything odd
    if not TARGET.match(c["TARGET"]): c["TARGET"] = ""
    if not DOMAIN.match(c["DOMAIN"]): c["DOMAIN"] = ""
    if c["LOG"] != "yes": c["LOG"] = "no"
    return c


def save(name, c):
    write(folder(name) + "/engagement.conf",
          "# written by engage; safe to edit\n" + "".join(f"{k}={c[k]}\n" for k in ("TARGET", "DOMAIN", "LOG")))


def names():
    try:
        return sorted(n for n in os.listdir(BASE) if NAME.match(n) and os.path.isfile(folder(n) + "/engagement.conf"))
    except OSError:
        return []


def active():
    try:
        with open(STATE) as f:
            n = f.readline().rstrip("\n")
        return n if NAME.match(n) and os.path.isdir(folder(n)) else None
    except OSError:
        return None


def activate(name, c, target=True):
    write(STATE, f"{name}\n{folder(name)}\n{c['DOMAIN']}\n{c['LOG']}\n")
    if target:
        if c["TARGET"]:
            write(TFILE, c["TARGET"] + "\n")
        elif os.path.lexists(TFILE):
            os.unlink(TFILE)   # never carry one client's target into another


def show(name, c):
    print(f"{name}  {short(folder(name))}")
    print(f"  target  {c['TARGET'] or '(none yet: settarget <ip>)'}")
    print(f"  domain  {c['DOMAIN'] or '(none: engage --domain <domain>)'}")
    print(f"  record  {'on - terminals are saved in logs/' if c['LOG'] == 'yes' else 'off (engage log on)'}")


def cmd_show():
    a = active()
    if a:
        show(a, load(a))
    else:
        print("No engagement is active.")
    rest = [n for n in names() if n != a]
    if rest:
        print("\nOthers:" if a else "\nYour engagements:")
        w = max(map(len, rest))
        for n in rest:
            c = load(n)
            print(f"  {n:<{w}}  " + "  ".join(x for x in (c["TARGET"], c["DOMAIN"], "record on" if c["LOG"] == "yes" else "") if x))
    elif not a:
        print("Start one with: engage <name>")


def options(args):
    o = {}
    while args:
        k, eq, v = args.pop(0).partition("=")
        if k not in ("--target", "--domain"):
            die(f"unknown option {k!r}\n{USAGE}")
        if not eq:
            if not args:
                die(f"{k} needs a value")
            v = args.pop(0)
        v = "" if v == "none" else v
        if v and not (TARGET if k == "--target" else DOMAIN).match(v):
            die(f"{v!r} doesn't look like a {k[2:]}")
        o[k[2:].upper()] = v
    return o


def cmd_switch(name, args):
    if not NAME.match(name):
        die("use letters, digits, dots, dashes and underscores for the name")
    o = options(args)
    d = folder(name)
    new = name not in names()
    if new:
        near = difflib.get_close_matches(name, names(), 1, 0.75)
        if near and sys.stdin.isatty():
            try:
                a = input(f"There's no {name!r} yet, but there is {near[0]!r}. Create a new one called {name!r}? [y/N]: ")
            except (EOFError, KeyboardInterrupt):
                a = ""
            if a.strip().lower() not in ("y", "yes"):
                sys.exit("Nothing changed.")
        old = os.path.isdir(d)
        if not old:
            os.makedirs(BASE, exist_ok=True)
            os.mkdir(d, 0o700)
            for sub in ("scans", "loot"):
                os.mkdir(f"{d}/{sub}", 0o700)
            write(d + "/notes.md", f"# {name}\n\nStarted {datetime.date.today()}\n")
        print(f"{'Using your existing folder' if old else 'Created'} {short(d)}")
    c = dict(load(name), **o)
    save(name, c)
    activate(name, c)
    show(name, c)


def need():
    a = active()
    if not a:
        die("no engagement is active. Start one with: engage <name>")
    return a


def cmd_change(args):
    a, o = need(), options(args)
    c = dict(load(a), **o)
    save(a, c)
    activate(a, c, "TARGET" in o)
    show(a, c)


def cmd_target(args):   # called by settarget / unsettarget
    a = active()
    if a and len(args) == 1 and (args[0] == "" or TARGET.match(args[0])):
        c = load(a)
        if c["TARGET"] != args[0]:
            save(a, dict(c, TARGET=args[0]))


def cmd_off():
    for f in (STATE, TFILE):
        if os.path.lexists(f):
            os.unlink(f)
    print("Left the engagement: target and domain are cleared in every terminal.")


def cmd_log(args):
    a = need()
    c = load(a)
    logs = folder(a) + "/logs"
    if args in (["on"], ["off"]):
        c["LOG"] = "yes" if args == ["on"] else "no"
        if args == ["on"]:
            os.makedirs(logs, mode=0o700, exist_ok=True)
            os.chmod(logs, 0o700)
        save(a, c)
        activate(a, c, False)
        if args == ["on"]:
            print(f"Recording is on for {a}: this terminal and every new one, until 'engage log off'.")
            print(f"Everything shown on screen is saved in {short(logs)}, passwords and hashes included. Only you can read it.")
        else:
            print(f"Recording is off for {a}. What was recorded stays in {short(logs)}.")
    elif not args:
        raws = [e for e in os.scandir(logs) if e.name.endswith(".raw")] if os.path.isdir(logs) else []
        size = sum(e.stat().st_size for e in raws)
        print(f"Recording is {'on' if c['LOG'] == 'yes' else 'off'} for {a}. {len(raws)} recorded terminal(s), {size / 1048576:.1f} MB in {short(logs)}")
        if raws:
            print("Read them as text: engage transcript")
    else:
        die("use: engage log on|off")


# ---- transcript: recordings -> text ----
FULLSCREEN = re.compile(rb"\x1b\[\?(?:1049|1047|47)h.*?(?:\x1b\[\?(?:1049|1047|47)l|\Z)", re.S)
ZSH_EOL = re.compile(rb"(?:\x1b\[1m)?\x1b\[7m[%#]\x1b\[27m(?:\x1b\[1m)?\x1b\[0m *\r ?\r?(?:\x1b\[[0-9;?]*[A-Za-z]|\r)*\Z")
ESC = re.compile(r"\x1b(?:\[([0-9;?<=>!]*)[ -/]*([@-~])|[\]PX^_].*?(?:\x07|\x1b\\|\Z)|[()*+#%].|.|\Z)", re.S)


def render(raw):
    """What was left on the screen: applies carriage returns, backspaces and cursor moves."""
    raw = ZSH_EOL.sub(b"", raw)
    raw = FULLSCREEN.sub("\r\n[full-screen program]\r\n".encode(), raw)
    s = raw.decode("utf-8", "replace").replace("\r\n", "\n")
    if not re.search("[\x00-\x08\x0b-\x1f\x7f]", s):
        return s.strip("\n")
    rows, r, c, i, n = [[]], 0, 0, 0, len(s)
    while i < n:
        ch = s[i]
        if ch == "\x1b":
            m = ESC.match(s, i)
            i = m.end()
            p, f = m.group(1), m.group(2)
            if not f or p[:1] in ("?", ">", "<", "=", "!"):
                continue
            a = [int(x) if x else 0 for x in p.split(";")]
            k = min(max(a[0], 1), 5000)
            row = rows[r]
            if f == "A": r = max(0, r - k)
            elif f == "B": r = min(len(rows) - 1, r + k)
            elif f == "C": c += k
            elif f == "D": c = max(0, c - k)
            elif f == "G": c = k - 1
            elif f == "K":
                if a[0] == 0: del row[c:]
                elif a[0] == 1: row[:c + 1] = [" "] * min(c + 1, len(row))
                else: row.clear()
            elif f == "J":
                if a[0] == 0:
                    del row[c:]
                    del rows[r + 1:]
                elif a[0] >= 2 and any(rows[-1]):   # cleared screen: keep what was there, go on below
                    rows.append([])
                    r, c = len(rows) - 1, 0
            elif f == "H" and a[0] <= 1:
                r, c = len(rows) - 1, 0
            elif f == "P": del row[c:c + k]
            elif f == "X": row[c:c + k] = [" "] * len(row[c:c + k])
            elif f == "@" and c <= len(row): row[c:c] = [" "] * k
            continue
        i += 1
        if ch == "\n":
            r, c = r + 1, 0
            if r == len(rows): rows.append([])
        elif ch == "\r": c = 0
        elif ch == "\b": c = max(0, c - 1)
        elif ch == "\t":
            row = rows[r]
            e = c + 8 - c % 8
            if c >= len(row): row.extend(" " * (e - len(row)))
            c = e
        elif ch >= " " and ch != "\x7f":
            row = rows[r]
            if c > len(row): row.extend(" " * (c - len(row)))
            row[c:c + 1] = [ch]
            c += 1
    return "\n".join("".join(x).rstrip() for x in rows).strip("\n")


def session(path, name):
    """[(start, text)] for one recorded terminal"""
    with open(path, "rb") as f:
        raw = f.read()
    with open(path[:-4] + ".cmds", "rb") as f:
        q = [x.decode("utf-8", "replace") for x in f.read().split(b"\0")][:-1]
    if len(q) < 3 or q[0] != "RF1" or not re.match(r"[0-9a-f]{16}\Z", q[1]):
        return []
    # the random id keeps anything a remote host prints from posing as one of our marks
    marks, starts, ends, i = {}, {}, {}, 3
    for m in re.finditer(rb"\x1b\]7757;" + q[1].encode() + rb";([SE]);(\d+)\x07", raw):
        marks.setdefault((m[1].decode(), int(m[2])), m.span())
    while i < len(q):
        if q[i] == "S" and i + 6 <= len(q):
            starts[int(q[i + 1])] = q[i + 2:i + 6]
            i += 6
        elif q[i] == "E" and i + 4 <= len(q):
            ends[int(q[i + 1])] = q[i + 2:i + 4]
            i += 4
        else:
            break
    out = []
    for n, (t, eng, cwd, cmd) in starts.items():
        if eng != name or ("S", n) not in marks:
            continue
        b = marks[("S", n)][1]
        e = marks[("E", n)][0] if ("E", n) in marks else len(raw)
        body = render(raw[b:e])
        t = float(t.replace(",", "."))
        end = []
        if n in ends:
            took, rc = int(float(ends[n][0].replace(",", ".")) - t), ends[n][1]
            if rc != "0": end.append("exit code " + rc)
            if took >= 2: end.append(f"took {datetime.timedelta(seconds=took)}")
        else:
            end.append("no end recorded: still running, or the terminal was closed")
        when = datetime.datetime.fromtimestamp(t).strftime("%Y-%m-%d %H:%M:%S")
        out.append((t, f"[{when}] {short(cwd)} $ {cmd.strip()}\n" + (body + "\n" if body else "") + (f"({', '.join(end)})\n" if end else "")))
    return out


def cmd_transcript(args):
    if len(args) > 1:
        die("use: engage transcript [name]")
    name = args[0] if args else need()
    if name not in names():
        die(f"there's no engagement called {name!r}")
    logs, items, bad = folder(name) + "/logs", [], 0
    for f in sorted(os.listdir(logs)) if os.path.isdir(logs) else []:
        if f.endswith(".raw"):
            try:
                items += session(f"{logs}/{f}", name)
            except (OSError, ValueError):
                bad += 1
    if bad:
        print(f"engage: {bad} recording(s) couldn't be read and were left out", file=sys.stderr)
    if not items:
        die("nothing recorded yet. Turn it on with: engage log on")
    items.sort(key=lambda x: x[0])
    out = folder(name) + "/transcript.txt"
    zone = datetime.datetime.now().astimezone().strftime("%Z, UTC%z")
    write(out, f"{name}: {len(items)} commands. Times are {zone}.\n"
               "May contain passwords and hashes: check it before you share it.\n\n" + "\n".join(t for _, t in items))
    print(f"{len(items)} commands written to {short(out)}")
    print("It may contain passwords and hashes: check it before you share it.")


def main():
    args = sys.argv[1:]
    if not STATE:
        die("run it from a shell set up by RedForge")
    os.umask(0o077)
    if not args: cmd_show()
    elif args[0] in ("help", "-h", "--help"): print(USAGE)
    elif args[0] == "names": print("\n".join(names()))
    elif args[0].startswith("-"): cmd_change(args)
    elif args[0] == "off" and len(args) == 1: cmd_off()
    elif args[0] == "log": cmd_log(args[1:])
    elif args[0] == "transcript": cmd_transcript(args[1:])
    elif args[0] == "target": cmd_target(args[1:])
    elif args[0] == "list" and len(args) == 1: cmd_show()
    elif args[0] in RESERVED: die(f"{args[0]!r} can't be used like that\n{USAGE}")
    else: cmd_switch(args[0], args[1:])


try:
    main()
except OSError as e:
    die(f"{e.strerror}: {e.filename}")
PYEOF
}

# Written so zsh and bash both understand it. $1 = zsh|bash
shell_engage_code() {
  cat <<'EOF'
# engagements: folder, target, domain and optional recording for one client at a time ('engage help')
RF_ENG_PY="${XDG_CONFIG_HOME:-$HOME/.config}/redforge/engage.py"
RF_ENG_FILE="${RF_TFILE%target}engage" RF_ENG_LOG=''
rf_engage_sync() {   # RF_ENG, RF_ENG_DOMAIN = what this shell took from the shared file last
  local n='' d='' o='' l='' re='^[A-Za-z0-9][A-Za-z0-9._-]*$'
  if [[ -f $RF_ENG_FILE && -r $RF_ENG_FILE ]]; then { IFS= read -r n; IFS= read -r d; IFS= read -r o; IFS= read -r l; } < "$RF_ENG_FILE"; fi
  [[ "$n|$d|$o|$l" == "${RF_ENG_SEEN-x}" ]] && return 0   # nothing new (and your last =~ match stays intact)
  RF_ENG_SEEN="$n|$d|$o|$l"
  if [[ ! $n =~ $re || $d != /* ]]; then
    RF_ENG_LOG=''
    [[ -n ${RF_ENG:-} ]] && unset ENGAGEMENT ENGDIR RF_ENG
    o=''
  else
    RF_ENG_LOG="$l"; export ENGAGEMENT="$n" ENGDIR="$d" RF_ENG="$n"
    [[ $o =~ $re ]] || o=''
  fi
  if [[ -n $o ]]; then [[ $o == "${RF_ENG_DOMAIN:-}" ]] || export DOMAIN="$o" RF_ENG_DOMAIN="$o"
  elif [[ -n ${RF_ENG_DOMAIN:-} ]]; then
    [[ ${DOMAIN:-} == "$RF_ENG_DOMAIN" ]] && unset DOMAIN
    unset RF_ENG_DOMAIN
  fi
  return 0
}
rf_engage_target() { [[ -z ${ENGAGEMENT:-} ]] || RF_TFILE="$RF_TFILE" python3 -I "$RF_ENG_PY" target "$1"; }
engage() {
  if [[ $UID -eq 0 && -n ${SUDO_UID:-} ]]; then
    echo "engage: run it as your own user; this root shell follows along (now: ${ENGAGEMENT:-none})" >&2; return 1
  fi
  RF_TFILE="$RF_TFILE" python3 -I "$RF_ENG_PY" "$@" || return
  case "${1:-}" in ''|list|help|-h|--help|transcript) return 0 ;; log) ;; *) unset RF_TARGET_HERE ;; esac
  rf_engage_sync; rf_target_sync
  [[ -n ${ENGAGEMENT:-} && ${1:-} == "$ENGAGEMENT" ]] && cd -- "$ENGDIR"
  rf_rec_start
}

# Recording: the terminal runs inside 'script', and an invisible mark before and after each command
# lets 'engage transcript' tell commands and output apart.
rf_rec_inside() { [[ ${RF_REC_IN:-} == "${TMUX_PANE:-tty}" ]]; }
rf_rec_wanted() { [[ -n ${ENGAGEMENT:-} && $RF_ENG_LOG == yes ]]; }
rf_rec_start() {   # comes back only if recording ends while the terminal stays open
  local f d rc id
  rf_rec_inside && return 0
  [[ -t 0 && -t 1 && $TERM != dumb && -z ${ZSH_EXECUTION_STRING-}${BASH_EXECUTION_STRING-} ]] || return 0
  [[ $UID -eq 0 && -n ${SUDO_UID:-} ]] && return 0
  while rf_rec_wanted; do
    id="$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
    f="$ENGDIR/logs/$(date +%Y-%m-%d_%H%M%S)_$$_${id:0:4}"
    if ! command -v script >/dev/null 2>&1 || ! ( umask 077; mkdir -p "$ENGDIR/logs" && : > "$f.raw" && printf '%s\0' RF1 "$id" "$RF_SHELL" > "$f.cmds" ) 2>/dev/null; then
      echo "This terminal is NOT being recorded: can't write to $ENGDIR/logs, or 'script' is missing." >&2; return 1
    fi
    echo "● Recording this terminal for $ENGAGEMENT (stop: engage log off)"
    RF_REC_IN="${TMUX_PANE:-tty}" RF_REC_NEW="$ENGAGEMENT" RF_REC_FILE="$f" RF_REC_ID="$id" script -qefc "exec $RF_SHELL" "$f.raw"; rc=$?
    if [[ -f $f.back ]]; then
      IFS= read -r d < "$f.back"; rm -f "$f.back"
      [[ -d $d ]] && cd -- "$d"
      rf_engage_sync; rf_target_sync
      echo "○ Recording stopped in this terminal."
    elif [[ ! -s $f.raw ]]; then
      rm -f "$f.raw" "$f.cmds"; echo "This terminal is NOT being recorded: 'script' couldn't start." >&2; return 1
    else [[ -z $(jobs -r; jobs -s) ]] && exit "$rc"; return 0; fi
  done
}
if [[ -n ${RF_REC_NEW:-} ]]; then RF_REC_ENG="$RF_REC_NEW" RF_REC_ON=1; unset RF_REC_NEW; fi   # not inherited by shells started from this one
: "${RF_REC_N:=0}" "${RF_REC_TOLD:=}"
rf_rec_begin() {   # <command as typed>
  printf '%s\0' S "$RF_REC_N" "$EPOCHREALTIME" "${ENGAGEMENT:-}" "$PWD" "$1" >> "$RF_REC_FILE.cmds"
  printf '\e]7757;%s;S;%s\a' "$RF_REC_ID" "$RF_REC_N"
}
rf_rec_end() {   # <exit code>
  [[ $RF_REC_N != "${RF_REC_DONE:-0}" ]] || return 0
  RF_REC_DONE=$RF_REC_N
  printf '\e]7757;%s;E;%s\a' "$RF_REC_ID" "$RF_REC_N"
  printf '%s\0' E "$RF_REC_N" "$EPOCHREALTIME" "$1" >> "$RF_REC_FILE.cmds"
}
rf_rec_check() {   # before each prompt: is this terminal still recorded for the right client?
  if [[ -z ${RF_REC_ON:-} ]]; then
    if rf_rec_wanted && ! rf_rec_inside && [[ $RF_REC_TOLD != "$ENGAGEMENT" && -z ${SUDO_UID:-} ]]; then
      RF_REC_TOLD="$ENGAGEMENT"; echo "Recording is on for $ENGAGEMENT, but not in this terminal. To include it: engage log on"
    fi
    return 0
  fi
  rf_rec_wanted && [[ $ENGAGEMENT == "$RF_REC_ENG" ]] && { RF_REC_TOLD=''; return 0; }
  if [[ -n $(jobs -r; jobs -s) ]]; then
    [[ -n $RF_REC_TOLD ]] || echo "Still recording for $RF_REC_ENG here: it stops when this terminal's background jobs are done."
    RF_REC_TOLD=1; return 0
  fi
  printf '%s\n' "$PWD" > "$RF_REC_FILE.back"; exit 0 2>/dev/null
}
EOF
  if [ "$1" = zsh ]; then cat <<'EOF'
RF_SHELL=zsh
rf_eng_precmd() { local rc=$?; [[ -n ${RF_REC_ON:-} ]] && rf_rec_end "$rc"; rf_engage_sync; rf_rec_check; }
rf_eng_preexec() { [[ -n ${RF_REC_ON:-} ]] || return 0; (( ++RF_REC_N )); rf_rec_begin "${1:-$3}"; }
add-zsh-hook precmd rf_eng_precmd
add-zsh-hook preexec rf_eng_preexec
_rf_engage() { local -a n; n=(${(f)"$(RF_TFILE="$RF_TFILE" python3 -I "$RF_ENG_PY" names)"} log transcript off help); compadd -a n; }
(( $+functions[compdef] )) && compdef _rf_engage engage
EOF
  else cat <<'EOF'
RF_SHELL=bash
_rf_engage() { local IFS=$'\n'; COMPREPLY=($(compgen -W "$(RF_TFILE="$RF_TFILE" python3 -I "$RF_ENG_PY" names)"$'\nlog\ntranscript\noff\nhelp' -- "${COMP_WORDS[COMP_CWORD]}")); }
complete -F _rf_engage engage
EOF
  fi
}
# Last lines of the block: a recorded terminal starts here, once everything else is defined
shell_engage_tail() {
  echo 'rf_engage_sync'
  [ "$1" = bash ] && cat <<'EOF'
[[ -z ${RF_REC_ON:-} || $PS0 == *rf_rec_begin* ]] || PS0+='${RF_REC_N:$((RF_REC_N+=1,0)):0}$(rf_rec_begin "$(rf_hist_last)")'   # after the Enter time
EOF
  echo 'rf_rec_start'
}

# ── safehist ──
# Extended regexes that work in zsh, bash and .NET alike (so no [[:space:]], no lookahead).
# A value that is a $VARIABLE or empty isn't a secret; a .txt/.lst file isn't either.
shell_secret_res() {
  local v="(\"[^\"\$]|'[^']|[^] \"'\$<|;&-])" b='(^|[ /|;&(])' s=' +'
  local tools='(nxc|netexec|crackmapexec|cme|evil-winrm|hydra|medusa|ncrack|certipy|certipy-ad|bloody[aA][dD]|bloodhound-python|bloodhound-ce-python|smbmap|coercer|ldapdomaindump|lsassy|donpapi|dploot|enum4linux-ng|enum4linux|adidnsdump|windapsearch|pywhisker|targetedKerberoast|gMSADumper|dfscoerce|petitpotam|PetitPotam|pygpoabuse|mssqlclient|smtp-user-enum|snmpwalk)(\.py|\.rb)?'
  local imp='(impacket-[A-Za-z0-9-]+|(GetUserSPNs|GetNPUsers|GetADUsers|GetADComputers|GetLAPSPassword|getTGT|getST|ticketer|addcomputer|rbcd|dacledit|owneredit|findDelegation|lookupsid|secretsdump|psexec|smbexec|wmiexec|atexec|dcomexec|smbclient|mssqlclient|changepasswd|reg|services|samrdump|rpcdump|net|describeTicket)\.py)'
  printf '%s\n' \
    "${b}${tools} (.* )?-p${s}${v}" \
    "(^| )(-u|-user|--user|--username) +[^ ]+ (.* )?-p +(\"[^\"\$0-9]|'[^'0-9]|[^] \"'\$<|;&0-9-])" \
    "${b}sshpass (.* )?-p ?${v}" \
    "${b}(mysql|mariadb|mysqldump|mysqladmin) (.* )?-p${v}" \
    "(^| )--?(password|passwd|pass|passphrase|new-?pass|new-?password|old-?pass|pw|api-?key|api-?token|access-?token|auth-?token|token|secret|client-secret|secret-key)[ =]+${v}" \
    "(^| )(-H|-hashes|--hash|--hashes|-aesKey|--aesKey|-aes|--?nthash|--?nt-hash|--?rc4|--?aes128|--?aes256|-pth|--?pth)[ =]*[\"']?[^ \"']*[0-9a-fA-F]{32}" \
    "[0-9a-fA-F]{32}:[0-9a-fA-F]{32}" \
    "(^|[ \"'/])[^ :/@\"']+:([^] :/@\$\"'<{0-9][^ ]*|[0-9]+([^ 0-9/@][^ ]*)?)@[A-Za-z0-9]" \
    "${b}${imp} (.* )?[\"']?[^ :/\"']+/[^ :/@\"']+:[^] :/@\$\"'<]" \
    "(^| )(-U|--user|--username)[ =]?[\"']?[^ %\"']+%[^ \$\"']" \
    "${b}curl (.* )?(-u|--user|--proxy-user)[ =]?[\"']?[^ :\"'\$]+:[^ \$\"']" \
    "[Aa]uthorization: *([Bb]asic|[Bb]earer|[Tt]oken) +[^ \$\"'<]" \
    "([Xx]-[Aa][Pp][Ii]-[Kk][Ee][Yy]|PRIVATE-TOKEN|X-Auth-Token): *[^ \$\"'<]" \
    " /(p|pth|password|gp):${v}" \
    "(^|[ ;&])[A-Za-z0-9_]*(PASS|PASSWD|PASSWORD|pass|passwd|password|SECRET|secret|TOKEN|token|API_?KEY|api_?key|ACCESS_KEY|NTHASH|nthash)[A-Za-z0-9_]*=${v}" \
    "(echo|printf) .*\\| *(sudo +(-[A-Za-z]+ +)*-S|(sudo +)?(chpasswd|passwd|kinit))"
}
# Harmless parts, cut out before the rules above look: mysql's bare -p, password lists, image digests
RF_SECRET_NOT='(mysql|mariadb)[a-z]* (.* )?-p( |$)|( -p|--?pass(word|wd)?)[ =]+["'"'"']?[^ ]+\.(txt|lst|list|dic|dict)["'"'"']?( |$)|@sha256:'
shell_safehist_code() {  # zsh|bash
  local re q="'\\''"
  echo "# commands with a password, hash or token typed into them stay out of the history file"
  echo "RF_SECRET=("
  while IFS= read -r re; do printf "  '%s'\n" "${re//\'/$q}"; done < <(shell_secret_res)
  echo ")"
  printf "RF_SECRET_NOT='%s'\n" "${RF_SECRET_NOT//\'/$q}"
  cat <<'EOF'
rf_secret() {
  local re m s="${1%$'\n'}"
  while [[ $s =~ $RF_SECRET_NOT ]]; do
    m="${BASH_REMATCH[0]:-$MATCH}"; re="$s"; s=${s/"$m"/ }
    [[ $s == "$re" ]] && break
  done
  for re in "${RF_SECRET[@]}"; do [[ $s =~ $re ]] && return 0; done
  return 1
}
EOF
  if [ "$1" = zsh ]; then cat <<'EOF'
# 2 = keep it for this terminal's Up key, don't write it to the file
rf_hist_guard() {
  local MATCH MBEGIN MEND; local -a match mbegin mend
  rf_secret "$1" || return 0
  [[ -n ${RF_HIST_TOLD:-} ]] || { typeset -g RF_HIST_TOLD=1; print -P -- "%F{8}(looks like it has a password, hash or token in it: not saved to your history file)%f"; }
  return 2
}
autoload -Uz add-zsh-hook
add-zsh-hook zshaddhistory rf_hist_guard
EOF
  fi
}
# bash decides what to save before we can look, so the entry is taken out again before 'history -a'
shell_hist_bash_code() {
  local safe=false; [[ " $SHELL_EXTRAS_ON " == *" safehist "* ]] && safe=true
  cat <<'EOF'
rf_hist_last() { local h; h="$(HISTTIMEFORMAT='' history 1)"; [[ $h =~ ^\ *[0-9]+\*?\ \ (.*)$ ]] && printf '%s' "${BASH_REMATCH[1]}"; }
rf_hist_tidy() {
  local n l; read -r n l <<<"$(HISTTIMEFORMAT='' history 1)"; n="${n%\*}"
  [[ -n $n ]] || { RF_HIST_N=0; return 0; }   # empty history
  [[ $n != "${RF_HIST_N:-}" ]] || return 0
  l="$(rf_hist_last)"
EOF
  [ "$safe" = true ] && cat <<'EOF'
  if [[ -n ${RF_HIST_N+x} ]] && ( rf_secret "$l" ); then
    history -d "$n"
    [[ -n ${RF_HIST_TOLD:-} ]] || { RF_HIST_TOLD=1; printf '\e[90m(that looked like it had a password, hash or token in it: not saved to your history)\e[0m\n'; }
    return 0
  fi
EOF
  cat <<'EOF'
  # recorded terminals log every command, so bash's own "ignore spaces and repeats" is done here
  if [[ -n ${RF_REC_ON:-} && -n ${RF_HIST_N+x} ]] && [[ $l == ' '* || $l == "${RF_HIST_L:-}" ]]; then history -d "$n"; return 0; fi
  RF_HIST_N="$n" RF_HIST_L="$l"
}
[[ -n ${RF_REC_ON:-} ]] && HISTCONTROL=''
EOF
  if shell_engage_on; then echo 'rf_eng_prompt() { local rc=$?; [[ -n ${RF_REC_ON:-} ]] && rf_rec_end "$rc"; rf_hist_tidy; rf_engage_sync; rf_rec_check; return "$rc"; }'
  else echo 'rf_eng_prompt() { local rc=$?; rf_hist_tidy; return "$rc"; }'; fi
  echo '[[ " ${PROMPT_COMMAND[*]-} " == *" rf_eng_prompt "* ]] || PROMPT_COMMAND+=(rf_eng_prompt)'
}

# ── PowerShell ──
shell_engage_pwsh_code() { cat <<'EOF'
# engagements ('engage help'). Recording starts in zsh or Bash; PowerShell opened from there is included.
$global:RF_EngPy = "$(if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { "$HOME/.config" })/redforge/engage.py"
$global:RF_EngOn = $true
$global:RF_EngFile = $RF_TFile -replace 'target$', 'engage'
function global:rf_engage_sync {
  $n = $d = $o = ''
  try { $n, $d, $o, $null = [IO.File]::ReadAllLines($global:RF_EngFile) } catch { }
  $re = '^[A-Za-z0-9][A-Za-z0-9._-]*\z'
  if ("$n" -notmatch $re -or -not "$d".StartsWith('/')) {
    if ($env:RF_ENG) { Remove-Item Env:ENGAGEMENT, Env:ENGDIR, Env:RF_ENG -ErrorAction Ignore }
    $o = ''
  } else { $env:ENGAGEMENT = $n; $env:ENGDIR = $d; $env:RF_ENG = $n; if ("$o" -notmatch $re) { $o = '' } }
  if ($o) { if ($o -cne $env:RF_ENG_DOMAIN) { $env:DOMAIN = $o; $env:RF_ENG_DOMAIN = $o } }
  elseif ($env:RF_ENG_DOMAIN) {
    if ($env:DOMAIN -ceq $env:RF_ENG_DOMAIN) { Remove-Item Env:DOMAIN -ErrorAction Ignore }
    Remove-Item Env:RF_ENG_DOMAIN -ErrorAction Ignore
  }
  $global:ENGAGEMENT = $env:ENGAGEMENT; $global:ENGDIR = $env:ENGDIR; $global:DOMAIN = $env:DOMAIN
}
function global:rf_engage_py { $env:RF_TFILE = $global:RF_TFile; try { & python3 -I $global:RF_EngPy @args } finally { Remove-Item Env:RF_TFILE -ErrorAction Ignore } }
function global:rf_engage_target([string]$t) { if ($env:ENGAGEMENT) { rf_engage_py target $t } }
function global:engage {
  if ((& id -u) -eq 0 -and $env:SUDO_UID) { Write-Error "engage: run it as your own user"; return }
  rf_engage_py @args
  if ($LASTEXITCODE -or -not $args -or $args[0] -in 'list', 'help', '-h', '--help', 'transcript') { return }
  if ($args[0] -ne 'log') { $global:RF_THere = $false }
  rf_engage_sync; rf_target_sync
  if ($env:ENGAGEMENT -and $args[0] -ceq $env:ENGAGEMENT) { Set-Location -LiteralPath $env:ENGDIR }
}
rf_engage_sync
EOF
}
shell_safehist_pwsh_code() {
  local re
  echo "# commands with a password, hash or token typed into them stay out of the history file"
  echo '$global:RF_Secret = @('
  while IFS= read -r re; do printf "  '%s'\n" "${re//\'/\'\'}"; done < <(shell_secret_res)
  echo ')'
  printf "\$global:RF_SecretNot = '%s'\n" "${RF_SECRET_NOT//\'/\'\'}"
  cat <<'EOF'
function global:rf_secret([string]$s) {
  $s = $s -creplace $global:RF_SecretNot, ' '
  foreach ($re in $global:RF_Secret) { if ($s -cmatch $re) { return $true } }
  $false
}
if (Get-Module PSReadLine) {
  Set-PSReadLineOption -AddToHistoryHandler {
    param([string]$line)
    if (rf_secret $line) { return [Microsoft.PowerShell.AddToHistoryOption]::MemoryOnly }
    [Microsoft.PowerShell.PSConsoleReadLine]::GetDefaultAddToHistoryOption($line)
  }
}
EOF
}
