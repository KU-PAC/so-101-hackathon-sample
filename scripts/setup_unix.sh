#!/usr/bin/env bash
# Shared implementation; invoke setup_linux.sh or setup_macos.sh.
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "$script_dir/.." && pwd)"
cd "$project_dir"
venv_dir="${LEROBOT_VENV_DIR:-$project_dir/.venv-lerobot}"
source_dir="${LEROBOT_SOURCE_DIR:-$project_dir/lerobot}"
lerobot_extras="${LEROBOT_EXTRAS:-core_scripts,feetech}"
check_only=false
case "${1:-}" in
    --check-only) check_only=true ;;
    -h|--help)
        echo 'Usage: bash scripts/setup_{linux,macos}.sh [--check-only]'
        echo 'Optional environment: LEROBOT_SOURCE_DIR, LEROBOT_VENV_DIR, LEROBOT_EXTRAS'
        exit 0 ;;
    '') ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
esac
if [[ $# -gt 1 ]]; then echo 'Too many arguments.' >&2; exit 2; fi

if ! command -v ffmpeg >/dev/null 2>&1; then
    echo 'FFmpeg is required. Install it, then run this script again:' >&2
    echo '  Ubuntu/Debian: sudo apt update && sudo apt install ffmpeg' >&2
    echo '  Fedora: enable your distribution multimedia repository, then install ffmpeg' >&2
    echo '  macOS: brew install ffmpeg' >&2
    exit 1
fi

if ! $check_only; then
    if [[ "$(uname -s)" == Linux ]] && ! command -v cc >/dev/null 2>&1; then
        echo 'A C compiler is required for Linux hardware dependencies (evdev).' >&2
        echo 'Ubuntu/Debian: sudo apt install build-essential pkg-config libevdev-dev' >&2
        exit 1
    fi
    if [[ "$(uname -s)" == Darwin ]]; then
        if [[ "$(uname -m)" != arm64 ]]; then
            echo 'Current LeRobot/PyTorch requires Apple Silicon. Use a native arm64 terminal (not Rosetta).' >&2
            exit 1
        fi
        if [[ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]]; then
            echo 'macOS 14 or later is required (MPS acceleration: macOS 15+).' >&2
            exit 1
        fi
    fi
    if command -v uv >/dev/null 2>&1; then
        uv_bin="$(command -v uv)"
    elif [[ -x "$project_dir/.tools/uv/uv" ]]; then
        uv_bin="$project_dir/.tools/uv/uv"
    else
        command -v curl >/dev/null 2>&1 || { echo 'Install curl first.' >&2; exit 1; }
        mkdir -p "$project_dir/.tools/uv"
        installer="$(mktemp)"
        trap 'rm -f "$installer"' EXIT
        curl --fail --location --silent --show-error https://astral.sh/uv/install.sh -o "$installer"
        UV_UNMANAGED_INSTALL="$project_dir/.tools/uv" sh "$installer"
        rm -f "$installer"
        trap - EXIT
        uv_bin="$project_dir/.tools/uv/uv"
    fi
    "$uv_bin" --version
    if [[ ! -e "$source_dir" ]]; then
        command -v git >/dev/null 2>&1 || { echo 'Install Git first.' >&2; exit 1; }
        git clone --depth 1 https://github.com/huggingface/lerobot.git "$source_dir"
    fi
    [[ -f "$source_dir/pyproject.toml" ]] || { echo "Not a LeRobot source directory: $source_dir" >&2; exit 1; }
    "$uv_bin" python install --no-bin 3.12
    if [[ ! -e "$venv_dir" ]]; then
        "$uv_bin" venv --python 3.12 "$venv_dir"
    fi
    python_bin="$venv_dir/bin/python"
    "$python_bin" -c 'import sys; assert sys.version_info[:2] == (3, 12), "Use a Python 3.12 venv or a new LEROBOT_VENV_DIR"'
    # Let uv select the GPU/driver-compatible PyTorch index, or CPU when no
    # supported GPU is detected. Reinstall so a previous CPU build is replaced.
    "$uv_bin" --no-config pip install --python "$python_bin" --torch-backend=auto \
        --reinstall-package torch --reinstall-package torchvision \
        'torch>=2.11,<2.16' 'torchvision>=0.26,<0.30'
    # Video decoding stays on CPU independently of the training backend.
    # Keep the array non-empty: Bash 3.2 (macOS) treats empty arrays as unset
    # when expanded with nounset enabled.
    codec_args=(--no-config pip install --python "$python_bin")
    if [[ "$(uname -s)" == Linux ]]; then
        codec_args+=(--index-url https://download.pytorch.org/whl/cpu)
    fi
    "$uv_bin" "${codec_args[@]}" \
        --reinstall-package torchcodec 'torchcodec>=0.12,<0.18'
    "$uv_bin" --no-config pip install --python "$python_bin" \
        -e "$source_dir[$lerobot_extras]" 'torch>=2.11,<2.16' 'torchcodec>=0.12,<0.18'
    "$uv_bin" --no-config pip check --python "$python_bin"
fi

python_bin="$venv_dir/bin/python"
[[ -x "$python_bin" ]] || { echo "Python not found: $python_bin" >&2; exit 1; }
"$python_bin" "$script_dir/check_lerobot.py"
printf '\nReady. Activate with:\n  source "%s/bin/activate"\n' "$venv_dir"
