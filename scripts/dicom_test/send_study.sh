#!/usr/bin/env bash
# Thin wrapper around DCMTK's echoscu/storescu, targeting the sudarad-mobile
# DICOM listener (DicomListenerPlugin.kt). AE title and port are fixed to
# match what the app hardcodes (DicomService.defaultAeTitle/defaultPort) -
# the listener accepts any calling AE title unconditionally, so the calling
# AE below is arbitrary. See README.md for full usage instructions.
set -euo pipefail

CALLED_AE="SUDARAD_TABLET"
PORT="11112"
CALLING_AE="TESTSCU"

usage() {
  cat >&2 <<EOF
Usage:
  $(basename "$0") echo <tablet-ip> [extra echoscu args...]
  $(basename "$0") send <tablet-ip> <dcm-file-or-dir> [extra storescu args...]

Examples:
  $(basename "$0") echo 192.168.42.50
  $(basename "$0") send 192.168.42.50 studies/matched
  $(basename "$0") send 192.168.42.50 studies/multi_instance --max-pdu 4096
EOF
  exit 1
}

[ $# -ge 2 ] || usage
mode="$1"; host="$2"; shift 2

case "$mode" in
  echo)
    exec echoscu -aec "$CALLED_AE" -aet "$CALLING_AE" "$@" "$host" "$PORT"
    ;;
  send)
    [ $# -ge 1 ] || usage
    target="$1"; shift
    if [ -d "$target" ]; then
      exec storescu -aec "$CALLED_AE" -aet "$CALLING_AE" +sd "$@" "$host" "$PORT" "$target"
    else
      exec storescu -aec "$CALLED_AE" -aet "$CALLING_AE" "$@" "$host" "$PORT" "$target"
    fi
    ;;
  *)
    usage
    ;;
esac
