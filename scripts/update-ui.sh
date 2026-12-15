#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
if [[ ${1:-} == --plan ]]; then
 echo 'Yalnız Voice Bridge arayüzü ve makbuz AppSHA256 güncellenir. Kesilen işlemler bir sonraki çalıştırmada kurtarılır; helper/ağ/eski Native korunur.';exit 0
fi
[[ $# == 0 && $EUID == 0 ]] || exit 1
exec /usr/bin/python3 "$ROOT/scripts/update_ui.py" "$ROOT/build/Voice Bridge.app"
