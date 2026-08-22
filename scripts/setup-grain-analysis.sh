#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -- "$SCRIPT_DIR/.." && git rev-parse --show-toplevel)"
ANALYSIS_DIR="$ROOT/Apps/Grain/Sources/Grain/Analysis"

PYTHON_VERSION="${GRAIN_PYTHON_VERSION:-3.11}"
RUNTIME_ROOT="${GRAIN_RUNTIME_ROOT:-$ANALYSIS_DIR/runtime}"
APPLICATION_SUPPORT="${HOME}/Library/Application Support/Grain"
MODEL_ROOT="${GRAIN_MODEL_ROOT:-$APPLICATION_SUPPORT/Models}"
ADAFACE_ROOT="${GRAIN_ADAFACE_ROOT:-$APPLICATION_SUPPORT/AdaFace}"
VENV="$ANALYSIS_DIR/.venv"

ADA_REPOSITORY="https://github.com/mk-minchul/AdaFace.git"
# This revision contains the inference API used by analysis_engine.py.
ADA_COMMIT="d8114b3ca8c54cd81ef59ac34c19eda1c548ca17"
ADA_WEIGHT_ID="1eUaSHG4pGlIZK7hBkqjyp2fc2epKoBvI"
ADA_WEIGHT_NAME="adaface_ir50_ms1mv2.ckpt"
ADA_CHECKPOINT="$ADAFACE_ROOT/pretrained/$ADA_WEIGHT_NAME"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--check]

Create Grain's pinned uv environment and local AdaFace runtime. The default
model cache and AdaFace checkout live under:
  $APPLICATION_SUPPORT

Set GRAIN_RUNTIME_ROOT, GRAIN_MODEL_ROOT, or GRAIN_ADAFACE_ROOT to place the
generated files elsewhere. --check performs an offline readiness check.
EOF
}

die() {
  printf 'setup-grain-analysis: %s\n' "$1" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"
}

require_layout() {
  [[ -f "$ANALYSIS_DIR/pyproject.toml" ]] || die "missing analysis pyproject: $ANALYSIS_DIR/pyproject.toml"
  [[ -f "$ANALYSIS_DIR/analysis_engine.py" ]] || die "missing analysis worker: $ANALYSIS_DIR/analysis_engine.py"
}

ensure_lock() {
  if [[ ! -f "$ANALYSIS_DIR/uv.lock" ]]; then
    printf 'No uv.lock found; resolving the analysis dependencies once.\n'
    uv lock --project "$ANALYSIS_DIR" --python "$PYTHON_VERSION"
  fi
}

ensure_environment() {
  ensure_lock
  printf 'Synchronizing uv environment (Python %s).\n' "$PYTHON_VERSION"
  uv sync \
    --project "$ANALYSIS_DIR" \
    --python "$PYTHON_VERSION" \
    --locked \
    --no-install-project \
    --extra full
}

ensure_adaface_checkout() {
  mkdir -p "$(dirname "$ADAFACE_ROOT")"

  if [[ -e "$ADAFACE_ROOT" && ! -d "$ADAFACE_ROOT/.git" ]]; then
    die "AdaFace path exists but is not a Git checkout: $ADAFACE_ROOT"
  fi

  if [[ ! -d "$ADAFACE_ROOT/.git" ]]; then
    printf 'Cloning official AdaFace source.\n'
    git clone --depth 1 "$ADA_REPOSITORY" "$ADAFACE_ROOT"
  fi

  local remote
  remote="$(git -C "$ADAFACE_ROOT" remote get-url origin 2>/dev/null || true)"
  [[ "$remote" == "$ADA_REPOSITORY" ]] || die "AdaFace checkout has an unexpected origin: $remote"
  if git -C "$ADAFACE_ROOT" rev-parse --verify HEAD >/dev/null 2>&1; then
    [[ -z "$(git -C "$ADAFACE_ROOT" status --porcelain)" ]] || die "AdaFace checkout has local changes: $ADAFACE_ROOT"
  fi

  if ! git -C "$ADAFACE_ROOT" cat-file -e "${ADA_COMMIT}^{commit}" 2>/dev/null; then
    git -C "$ADAFACE_ROOT" fetch --depth 1 origin "$ADA_COMMIT"
  fi
  git -C "$ADAFACE_ROOT" checkout --detach "$ADA_COMMIT"
  [[ -z "$(git -C "$ADAFACE_ROOT" status --porcelain)" ]] || die "AdaFace checkout is dirty after pinning: $ADAFACE_ROOT"

  [[ -f "$ADAFACE_ROOT/net.py" ]] || die "AdaFace checkout is missing net.py"
  [[ -f "$ADAFACE_ROOT/face_alignment/mtcnn.py" ]] || die "AdaFace checkout is missing its MTCNN implementation"
}

download_adaface_checkpoint() {
  mkdir -p "$(dirname "$ADA_CHECKPOINT")"
  if [[ -s "$ADA_CHECKPOINT" ]]; then
    printf 'AdaFace checkpoint already present: %s\n' "$ADA_CHECKPOINT"
    return
  fi

  local temporary_root temporary_checkpoint
  temporary_root="$(mktemp -d "$RUNTIME_ROOT/.adaface-download.XXXXXX")"
  temporary_checkpoint="$temporary_root/$ADA_WEIGHT_NAME"
  cleanup_download() {
    rm -rf "$temporary_root"
  }
  trap cleanup_download EXIT

  printf 'Downloading official AdaFace R50/MS1MV2 checkpoint.\n'
  uv run \
    --project "$ANALYSIS_DIR" \
    --locked \
    gdown --id "$ADA_WEIGHT_ID" --output "$temporary_checkpoint"
  [[ -s "$temporary_checkpoint" ]] || die "AdaFace checkpoint download was empty"
  mv "$temporary_checkpoint" "$ADA_CHECKPOINT"

  trap - EXIT
  cleanup_download
}

check_python_version() {
  local actual
  actual="$("$VENV/bin/python" -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
  [[ "$actual" == "$PYTHON_VERSION" ]] || die "uv environment uses Python $actual, expected $PYTHON_VERSION"
}

check_runtime() {
  require_layout
  require_command git
  require_command uv
  [[ -f "$ANALYSIS_DIR/uv.lock" ]] || die "uv.lock is missing (run this script without --check)"

  [[ -x "$VENV/bin/python" ]] || die "uv environment is missing: $VENV (run this script without --check)"
  check_python_version
  [[ -d "$ADAFACE_ROOT/.git" ]] || die "AdaFace checkout is missing: $ADAFACE_ROOT"
  [[ "$(git -C "$ADAFACE_ROOT" rev-parse HEAD)" == "$ADA_COMMIT" ]] || die "AdaFace checkout is not pinned to $ADA_COMMIT"
  [[ -s "$ADA_CHECKPOINT" ]] || die "AdaFace checkpoint is missing or empty: $ADA_CHECKPOINT"

  printf 'Checking analysis imports.\n'
  "$VENV/bin/python" -c 'import cv2, dreamsim, id_sim, pyiqa, pytorch_lightning, torch; print("analysis imports: OK")'
  printf 'setup-grain-analysis: OK\n'
  printf '  python:   %s\n' "$VENV/bin/python"
  printf '  models:   %s\n' "$MODEL_ROOT"
  printf '  adaface:  %s\n' "$ADAFACE_ROOT"
}

setup_runtime() {
  require_layout
  require_command git
  require_command uv
  mkdir -p "$RUNTIME_ROOT" "$MODEL_ROOT"
  ensure_environment
  ensure_adaface_checkout
  download_adaface_checkpoint
  check_runtime
}

main() {
  case "${1:-}" in
    "") setup_runtime ;;
    --check) [[ $# -eq 1 ]] || { usage >&2; exit 2; }; check_runtime ;;
    --help|-h) [[ $# -eq 1 ]] || { usage >&2; exit 2; }; usage ;;
    *) usage >&2; exit 2 ;;
  esac
}

main "$@"
