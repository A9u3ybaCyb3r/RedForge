#!/usr/bin/env bash
# Offline sanity checks for redforge + redforge.pins (no network, safe to run anywhere).
#  1. every pins line is well-formed (type, field count, 64-hex sha256, 40-hex commit)
#  2. no placeholder '-' left unresolved
#  3. every URL the script downloads through rf_wget / rf_dl / _fetch_tmp has a dl pin or a rolling entry
#  4. every rf_gh_asset <repo> '<regex>' and every git/pipx/go source has a matching pin
#  5. no raw `curl|bash`, `wget|bash` or unverified `wget -O` left in the script
set -u
cd "$(dirname "$0")/.." || exit 2
S=redforge; P=redforge.pins; rc=0
bad() { echo "FAIL: $*"; rc=1; }

# 1+2 ─ format
while read -r t a b c d _; do
  case "$t" in ''|'#'*) continue ;; esac
  case "$t" in
    dl)      [[ "$b" =~ ^https:// || "$b" =~ ^http:// ]] && [[ "$c" =~ ^[0-9a-f]{64}$ ]] || bad "dl needs <alias> <url> <sha256>: $a" ;;
    gh)      [[ "$c" =~ ^https:// ]] && [[ "$d" =~ ^[0-9a-f]{64}$ ]] || bad "gh needs <repo> <regex> <url> <sha256>: $a $b" ;;
    git)     [[ "$b" =~ ^[0-9a-f]{40}$ ]] || bad "git needs a 40-hex commit: $a" ;;
    go)      [[ "$b" =~ ^v[0-9] ]] || bad "go needs a version: $a" ;;
    key)     [[ "$b" =~ ^[0-9A-F]{40}$ ]] || bad "key needs a 40-hex fingerprint: $a" ;;
    rolling) ;;
    *)       bad "unknown pin type '$t'" ;;
  esac
done < "$P"
dups="$(awk '$1!~/^#/ && NF{print $1" "$2" "($1=="gh"?$3:"")}' "$P" | sort | uniq -d)"
[ -z "$dups" ] || bad "duplicate pins: $dups"

# 3 ─ URLs fetched with a literal URL must be pinned or rolling
urls="$(grep -ohE "(rf_wget -q -O ['\"][^'\"]+['\"]|rf_dl|_fetch_tmp) +['\"]?https://[^ '\")]+" "$S" | grep -oE 'https://[^ '"'"'")]+' | sort -u)"
for u in $urls; do
  case "$u" in *'$'*) continue ;; esac   # templated URLs are checked explicitly below
  grep -qE "^(dl|rolling) +$(printf '%s' "$u" | sed 's/[][\.*^$/]/\\&/g')( |$)" "$P" || bad "download has no pin or rolling entry: $u"
done
# templated URLs: one pin per concrete file
grep -q 'kali.org/kali/pool/main/s/spike/spike_2.9-1kali6_amd64.deb ' "$P" || bad "spike .deb not pinned"
for f in clamav-exec.nse http-shellshock.nse; do grep -q "nmap/master/scripts/$f " "$P" || bad "nmap script $f not pinned"; done
# the per-file PKINITtools loop uses ${f}
for f in gettgtpkinit.py getnthash.py gets4uticket.py; do
  grep -q "PKINITtools/.*/$f " "$P" || bad "PKINITtools/$f not pinned"
done

# 4 ─ gh assets, git sources, go packages
while read -r repo rx; do
  grep -qE "^gh +$repo +" "$P" || bad "rf_gh_asset $repo has no gh pin"
done < <(grep -ohE "rf_gh_asset [A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+ '[^']*'" "$S" | sed -E "s/rf_gh_asset +([^ ]+) +'(.*)'/\1 \2/" | sort -u)
for g in $(grep -ohE '(rf_clone +(--[a-z]+ +[0-9]* *)*|rf_git_spec +)https://[^ ")]+' "$S" | grep -oE 'https://[^ ")]+' | sed -E 's#/$##; s#\.git$##' | sort -u); do
  grep -qE "^git +$g(\.git)? " "$P" || bad "git source not pinned: $g"
done
for m in $(grep -ohE 'rf_go_spec +[a-z0-9-]+\.[a-z]+/[A-Za-z0-9./_-]+' "$S" | awk '{print $2}' | sort -u); do
  grep -qE "^go +$m " "$P" || bad "go package not pinned: $m"
done
# sys_apt_or_go callers pass the module as the 3rd argument
for m in $(grep -E '^\s+sys_apt_or_go ' "$S" | awk '{print $4}' | sort -u); do
  grep -qE "^go +$m " "$P" || bad "go module (sys_apt_or_go) not pinned: $m"
done

# 4b ─ every amd64 release pin that has an arm64 build upstream needs its arm64 twin (selected by ARCH_DEB)
for pair in "bloodhound-cli-linux-amd64:bloodhound-cli-linux-arm64" "rusthound-ce-Linux-gnu-x86_64:rusthound-ce-Linux-gnu-arm64" "chisel linux_amd64:chisel linux_arm64" "proxy_\[^\"\]\*_linux_amd64:proxy_\[^\"\]\*_linux_arm64"; do
  grep -qE "${pair%%:*}" "$P" && { grep -qE "${pair##*:}" "$P" || bad "missing arm64 pin: ${pair##*:}"; }
done
grep -q 'awscli-exe-linux-aarch64.zip' "$P" || bad "AWS CLI aarch64 URL not listed (rolling)"

# 5 ─ patterns that bypass verification
if grep -nE '(curl|wget)[^|#]*\|[[:space:]]*(sudo +)?(ba)?sh' "$S" | grep -v '^\s*#'; then bad "piping a download into a shell"; fi
if grep -nE '^[^#]*\bwget +-q[ O]' "$S" | grep -vE 'rf_wget|TOOL_DESC'; then bad "bare wget download (use rf_wget)"; fi
if grep -nE '^[^#]*\bgit clone ' "$S" | grep -vE 'apt_install|_pin_note|echo|git clone "\$\{(full|opts)\[@\]\}"'; then bad "bare git clone (use rf_clone)"; fi
if grep -nE '^[^#]*@latest' "$S" | grep -vE 'rf_go_spec|arch_need|apt_install|_pin_note|proxy\.golang\.org|echo'; then bad "go install @latest outside rf_go_spec"; fi

[ $rc -eq 0 ] && echo "pins-lint: OK ($(grep -cvE '^(#|$)' "$P") pins)"
exit $rc
