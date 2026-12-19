#!/usr/bin/env bash
# shellcheck disable=SC1090,SC2034
# Runs the real sys_new_vm_setup with every install step stubbed, to test the wallpaper question.
# Usage: bash ci/helpers/newvm-wallpaper-question.sh <path-to-redforge>  (needs a terminal: run under `script`)
RF="$1"
source <(sed -n '/^sys_new_vm_setup() {/,/^}/p' "$RF")
DRY_RUN=false; ASSUME_YES=false; CYAN=; NC=; DIM=; YELLOW=; MY_TOOLSET="a b"; APP_CMD=redforge
distro_label() { echo Kali; }; is_bare_metal() { return 1; }; is_kali() { return 1; }
report_begin() { :; }; run_report() { :; }; id_next_stage() { echo 'done'; }
sys_fix_missing() { echo "STEP fix-missing"; }; sys_my_toolset() { echo "STEP toolset"; }
wp_shipped() { echo /x/Sith-Darkside-Hacker.png; }
cmd_wallpaper() { echo "STEP wallpaper $1"; return 1; }
info() { echo "INFO $1"; }; warn() { echo "WARN $1"; }; note() { echo "NOTE $1"; }
sys_new_vm_setup
