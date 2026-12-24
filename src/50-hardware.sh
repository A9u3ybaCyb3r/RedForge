# ═════════════════════════════════════════════════════════════════
# BARE-METAL SUPPORT — hardware detection + a hardware setup step that
# replaces the VM guest-additions step on a physical machine. Works on
# both Kali and Parrot, x86 and ARM. Everything that is a security or
# comfort trade-off (CPU mitigations, power/lock settings, GPU/Wi-Fi
# drivers, snapshots) is asked about, defaulting to NO, and is skipped
# when there is no terminal.
#   REDFORGE_VIRT=none|vmware|…  overrides hypervisor detection
# ═════════════════════════════════════════════════════════════════
HW_CHASSIS=""; HW_MODEL=""; HW_CPU_VENDOR=""; HW_GPUS=""; HW_WIFI=""; HW_BOOT=""; HW_SB=""; HW_NVME=false
is_bare_metal() { [ -z "$VIRT_TYPE" ]; }
_hw()     { printf '%s' "${RF_SYSROOT:-}$1"; }     # RF_SYSROOT: test hook for a fake /sys,/proc
_hwread() { local f; f="$(_hw "$1")"; [ -r "$f" ] && tr -d '\000\n' < "$f"; }

detect_hardware() {
  is_bare_metal || return 0
  local ct v f d id seen=""
  ct="$(_hwread /sys/class/dmi/id/chassis_type)"
  case "$ct" in
    8|9|10|11|14|30|31|32) HW_CHASSIS=laptop ;;
    17|23|25|28|29)        HW_CHASSIS=server ;;
    "")                    ;;
    *)                     HW_CHASSIS=desktop ;;
  esac
  # A battery means portable, whatever the DMI table claims (and covers SBCs/ARM with no DMI).
  if compgen -G "$(_hw /sys/class/power_supply/)BAT*" >/dev/null; then HW_CHASSIS=laptop; fi
  v="$(_hwread /sys/class/dmi/id/sys_vendor)"; f="$(_hwread /sys/class/dmi/id/product_name)"
  [ -z "$v$f" ] && v="$(tr -d '\000' < "$(_hw /proc/device-tree/model)" 2>/dev/null)"   # Raspberry Pi etc.
  HW_MODEL="${v}${f:+ $f}"
  case "$(grep -m1 '^vendor_id' "$(_hw /proc/cpuinfo)" 2>/dev/null)" in
    *GenuineIntel*) HW_CPU_VENDOR=intel ;;
    *AuthenticAMD*) HW_CPU_VENDOR=amd ;;
    *)              HW_CPU_VENDOR=other ;;
  esac
  for f in "$(_hw /sys/class/drm)"/card[0-9]*/device/vendor; do
    [ -r "$f" ] || continue
    case "$(tr -d '\n' < "$f")" in
      0x10de) id=nvidia ;; 0x1002) id=amd ;; 0x8086) id=intel ;; *) id=other ;;
    esac
    case " $seen " in *" $id "*) ;; *) seen+="$id "; HW_GPUS+="${HW_GPUS:+ }$id" ;; esac
  done
  seen=""
  for d in "$(_hw /sys/class/net)"/*/wireless; do
    [ -d "$d" ] || continue
    case "$(tr -d '\n' < "${d%/wireless}/device/vendor" 2>/dev/null)" in
      0x8086) id=intel ;; 0x10ec) id=realtek ;; 0x168c|0x1969) id=atheros ;; 0x14e4) id=broadcom ;;
      0x14c3|0x1814) id=mediatek ;; *) id=other ;;
    esac
    case " $seen " in *" $id "*) ;; *) seen+="$id "; HW_WIFI+="${HW_WIFI:+ }$id" ;; esac
  done
  if [ -d "$(_hw /sys/firmware/efi)" ]; then
    HW_BOOT=UEFI
    f="$(ls "$(_hw /sys/firmware/efi/efivars)"/SecureBoot-* 2>/dev/null | head -1)"
    if [ -n "$f" ] && [ -r "$f" ]; then
      [ "$(od -An -t u1 "$f" 2>/dev/null | awk '{print $NF}')" = "1" ] && HW_SB=on || HW_SB=off
    else HW_SB=unknown; fi
  else
    HW_BOOT=BIOS
  fi
  compgen -G "$(_hw /sys/class/nvme/)nvme*" >/dev/null && HW_NVME=true
  return 0
}

hw_summary() {
  local s="${HW_MODEL:-unknown hardware}"
  [ -n "$HW_CHASSIS" ] && s+=" · $HW_CHASSIS"
  [ -n "$HW_CPU_VENDOR" ] && s+=" · cpu:$HW_CPU_VENDOR"
  [ -n "$HW_GPUS" ] && s+=" · gpu:${HW_GPUS// /+}"
  s+=" · ${HW_BOOT:-?}"
  [ "$HW_BOOT" = UEFI ] && s+=" (Secure Boot ${HW_SB:-?})"
  echo "$s"
}

# _ask_yn "question" [y|n]  — default answer when you just press Enter.
# No terminal → the default is used silently; --dry-run only shows the question.
_ask_yn() {
  local def="${2:-n}" a
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would ask: $1"; return 1; fi
  [ "$ASSUME_YES" = true ] && { [ "$def" = y ]; return; }   # --yes: take the default answer
  [ -t 0 ] || { [ "$def" = y ]; return; }
  read -rp "$(echo -e "${CYAN}?${NC} $1 [$([ "$def" = y ] && echo Y/n || echo y/N)]: ")" a
  case "$a" in [Yy]*) return 0 ;; [Nn]*) return 1 ;; *) [ "$def" = y ] ;; esac
}

_sb_note() {
  [ "$HW_SB" = on ] || return 0
  warn "Secure Boot is ON: out-of-tree kernel modules (NVIDIA, Wi-Fi DKMS) must be signed. DKMS will ask you to set a one-time password and enroll a key (MOK) on the next reboot — or disable Secure Boot in firmware."
  is_parrot && warn "Parrot is not documented as Secure Boot-signed (community reports say to disable it); if you can boot at all, expect extra trouble with DKMS modules."
  return 0
}

sys_baremetal_setup() {
  if ! is_bare_metal; then
    info "Virtual machine ($(virt_label)) — hardware setup not needed. Guest additions: ./${APP_CMD} fix vm"
    return 0
  fi
  ensure_sudo
  step "Hardware setup — $(hw_summary)"

  # 1) CPU microcode — security/stability fixes the firmware doesn't ship
  case "$HW_CPU_VENDOR" in
    intel) sys_apt_ensure intel-microcode ;;
    amd)   sys_apt_ensure amd64-microcode ;;
    *)     skipn "CPU microcode (no Intel/AMD x86 CPU detected)" ;;
  esac

  # 2) Firmware — generic set, then Wi-Fi/GPU firmware for what's actually fitted
  sys_apt_ensure firmware-linux-free firmware-linux-nonfree firmware-misc-nonfree
  local w
  for w in $HW_WIFI; do
    case "$w" in
      intel)    sys_apt_ensure firmware-iwlwifi ;;
      realtek)  sys_apt_ensure firmware-realtek ;;
      atheros)  sys_apt_ensure firmware-atheros ;;
      broadcom) sys_apt_ensure firmware-brcm80211 ;;
      mediatek) sys_apt_ensure firmware-misc-nonfree ;;
    esac
  done
  case " $HW_GPUS " in *" amd "*) sys_apt_ensure firmware-amd-graphics ;; esac

  # 3) Disk health + firmware updates
  sys_apt_ensure smartmontools fwupd
  $HW_NVME && sys_apt_ensure nvme-cli

  # 4) GPU compute for hashcat/john (only asked about if a GPU was found)
  case " $HW_GPUS " in
    *" nvidia "*)
      # Parrot's repo pins an older driver (check: apt-cache policy nvidia-driver) that is built by DKMS
      # against the running kernel; forum reports of login loops/black screens after installing it are common.
      is_parrot && warn "Parrot: the repo's NVIDIA driver is built against your running kernel ($(uname -r)) and replaces the GL stack. If it fails you may land on a black screen/login loop — have a snapshot and know how to reach a TTY (Ctrl+Alt+F3)."
      if _ask_yn "NVIDIA GPU found — install the proprietary driver + OpenCL runtime (for hashcat)?"; then
        _sb_note; sys_apt_ensure nvidia-driver nvidia-opencl-icd nvidia-smi
        warn "Reboot, then check with: nvidia-smi   and   hashcat -I"
      fi ;;
  esac
  case " $HW_GPUS " in
    *" amd "*)
      _ask_yn "AMD GPU found — install OpenCL support for hashcat (mesa-opencl-icd)?" && \
        { sys_apt_ensure mesa-opencl-icd; info "For best hashcat speed on AMD you may want ROCm — see the hashcat docs. Check with: hashcat -I"; } ;;
  esac
  case " $HW_GPUS " in
    *" intel "*)
      _ask_yn "Intel GPU found — install OpenCL (intel-opencl-icd) for hashcat?" && sys_apt_ensure intel-opencl-icd ;;
  esac
  [ -n "$HW_GPUS" ] || true
  _ask_yn "Install the CPU OpenCL runtime (pocl) so hashcat can use the CPU?" && sys_apt_ensure pocl-opencl-icd

  # 5) Laptop battery
  if [ "$HW_CHASSIS" = laptop ]; then
    _ask_yn "Laptop detected — install TLP (battery/thermal tuning)?" && sys_apt_ensure tlp
  fi

  # 6) External Wi-Fi adapters for monitor mode / injection
  if _ask_yn "Install drivers/tools for external Wi-Fi monitor-mode adapters (aircrack-ng, realtek-rtl88xxau-dkms)?"; then
    _sb_note; sys_apt_ensure aircrack-ng iw wireless-tools realtek-rtl88xxau-dkms
  fi

  # 7) Snapshots — the bare-metal stand-in for a VM snapshot
  _ask_yn "Install Timeshift for system snapshots (recommended before account/identity changes)?" && sys_apt_ensure timeshift

  info "Hardware setup complete — a reboot is recommended."
}

# One entry point used by new-VM setup and the 'G' menu / vm-tools command.
sys_platform_setup() { if is_bare_metal; then sys_baremetal_setup; else sys_check_vm; fi; }

