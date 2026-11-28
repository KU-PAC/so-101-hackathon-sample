#!/usr/bin/env bash
# Reuse the Linux setup with LeRobot's training dependencies for ACT.
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export LEROBOT_EXTRAS=core_scripts,feetech,training
bash "$script_dir/setup_linux.sh" "$@"

case "${1:-}" in -h|--help) exit 0 ;; esac
project_dir="$(cd -- "$script_dir/.." && pwd)"
cd "$project_dir"
python_bin="${LEROBOT_VENV_DIR:-$project_dir/.venv-lerobot}/bin/python"
"$python_bin" - <<'PY'
from accelerate import Accelerator
from lerobot.policies.act.modeling_act import ACTPolicy
from lerobot.utils.device_utils import auto_select_torch_device

device = auto_select_torch_device()
print(f"[OK] ACT / Accelerate imports; training device: {device}")
PY
