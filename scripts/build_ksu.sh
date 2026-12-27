#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $# -gt 0 ]]; then
    KSU="$1"
    shift
else
    KSU="${KSU:-${KSU_VARIANT:-next}}"
fi
export KSU
exec bash "$ROOT/scripts/build_kernel.sh" "$@"
