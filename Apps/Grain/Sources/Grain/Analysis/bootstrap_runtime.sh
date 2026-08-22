#!/bin/bash

set -euo pipefail

ANALYSIS_DIR="${GRAIN_ANALYSIS_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
SUPPORT_ROOT="${GRAIN_SUPPORT_ROOT:-${HOME}/Library/Application Support/Grain}"
RUNTIME_ROOT="${GRAIN_RUNTIME_ROOT:-$SUPPORT_ROOT/Runtime}"
MODEL_ROOT="${GRAIN_MODEL_ROOT:-$SUPPORT_ROOT/Models}"
ADAFACE_ROOT="${GRAIN_ADAFACE_ROOT:-$SUPPORT_ROOT/AdaFace}"
VENV="${GRAIN_VENV_ROOT:-$RUNTIME_ROOT/.venv}"
UV="${GRAIN_UV:-$ANALYSIS_DIR/uv}"
ANALYSIS_TIER="${GRAIN_ANALYSIS_TIER:-full}"

phase() { printf 'GRAIN_PHASE\t%s\n' "$1"; }
die() { printf 'setup failed: %s\n' "$1" >&2; exit 1; }

case "$ANALYSIS_TIER" in
  essential|balanced|full) ;;
  *) die "GRAIN_ANALYSIS_TIER must be essential, balanced, or full" ;;
esac

# Keep every model cache in the user-selected model directory, never in a
# global Torch or Hugging Face cache shared with unrelated applications.
export GRAIN_MODEL_ROOT="$MODEL_ROOT"
export TORCH_HOME="$MODEL_ROOT/torch"
export XDG_CACHE_HOME="$MODEL_ROOT/xdg-cache"
export HF_HOME="$MODEL_ROOT/huggingface"
export HUGGINGFACE_HUB_CACHE="$MODEL_ROOT/huggingface/hub"
export TRANSFORMERS_CACHE="$MODEL_ROOT/huggingface/transformers"

ADA_COMMIT="d8114b3ca8c54cd81ef59ac34c19eda1c548ca17"
ADA_WEIGHT_ID="1eUaSHG4pGlIZK7hBkqjyp2fc2epKoBvI"
ADA_WEIGHT_NAME="adaface_ir50_ms1mv2.ckpt"
ADA_CHECKPOINT="$ADAFACE_ROOT/pretrained/$ADA_WEIGHT_NAME"

check_runtime() {
  [[ -x "$VENV/bin/python" ]] || return 1
  local imports='import cv2, pyiqa, pytorch_lightning, torch'
  if [[ "$ANALYSIS_TIER" == full ]]; then
    imports+='; import dreamsim'
  fi
  if [[ "$ANALYSIS_TIER" != essential ]]; then
    [[ -f "$ADAFACE_ROOT/net.py" ]] || return 1
    [[ -s "$ADA_CHECKPOINT" ]] || return 1
  fi
  if [[ "$ANALYSIS_TIER" == full ]]; then
    imports+='; import id_sim'
  fi
  "$VENV/bin/python" -c "$imports" >/dev/null
}

install_adaface() {
  if [[ -d "$ADAFACE_ROOT/.git" ]]; then
    [[ "$(git -C "$ADAFACE_ROOT" rev-parse HEAD)" == "$ADA_COMMIT" ]] ||
      die "the existing AdaFace checkout is not the pinned revision"
    [[ -z "$(git -C "$ADAFACE_ROOT" status --porcelain)" ]] ||
      die "the existing AdaFace checkout has local changes"
    return
  fi
  if [[ -f "$ADAFACE_ROOT/.grain-commit" ]]; then
    [[ "$(cat "$ADAFACE_ROOT/.grain-commit")" == "$ADA_COMMIT" ]] ||
      die "the installed AdaFace source is not the pinned revision"
    return
  fi
  [[ ! -e "$ADAFACE_ROOT" ]] || die "the AdaFace destination already exists"

  phase "Downloading the face-comparison model source…"
  local archive extracted temporary
  temporary="$(mktemp -d "$RUNTIME_ROOT/.adaface.XXXXXX")"
  archive="$temporary/adaface.zip"
  extracted="$temporary/AdaFace-$ADA_COMMIT"
  trap 'rm -rf "$temporary"' RETURN
  /usr/bin/curl --fail --location --silent --show-error \
    "https://github.com/mk-minchul/AdaFace/archive/$ADA_COMMIT.zip" \
    --output "$archive"
  /usr/bin/ditto -x -k "$archive" "$temporary"
  [[ -f "$extracted/net.py" ]] || die "the AdaFace archive was incomplete"
  printf '%s\n' "$ADA_COMMIT" > "$extracted/.grain-commit"
  mv "$extracted" "$ADAFACE_ROOT"
  rm -rf "$temporary"
  trap - RETURN
}

install_runtime() {
  [[ -f "$ANALYSIS_DIR/pyproject.toml" && -f "$ANALYSIS_DIR/uv.lock" ]] ||
    die "the app is missing its locked analysis environment"
  mkdir -p "$RUNTIME_ROOT" "$MODEL_ROOT"

  if check_runtime; then
    phase "Image analysis is ready."
    return
  fi

  [[ -x "$UV" ]] || die "the app is missing its bundled uv runtime"

  phase "Installing the private Python runtime…"
  sync_options=()
  if [[ "$ANALYSIS_TIER" == full ]]; then
    sync_options+=(--extra full)
  fi
  UV_PROJECT_ENVIRONMENT="$VENV" UV_CACHE_DIR="$RUNTIME_ROOT/cache" \
    "$UV" sync --project "$ANALYSIS_DIR" --python 3.11 --locked --no-install-project \
      "${sync_options[@]}"

  if [[ "$ANALYSIS_TIER" != essential ]]; then
    install_adaface
    mkdir -p "$(dirname "$ADA_CHECKPOINT")"
    if [[ ! -s "$ADA_CHECKPOINT" ]]; then
      phase "Downloading the face-comparison checkpoint…"
      "$VENV/bin/python" -m gdown "$ADA_WEIGHT_ID" --output "$ADA_CHECKPOINT"
    fi
  fi

  phase "Checking the installed models…"
  check_runtime || die "the installed analysis environment did not pass its readiness check"
  phase "Image analysis is ready."
}

case "${1:-}" in
  "") install_runtime ;;
  --check) check_runtime || die "the image-analysis runtime is not installed" ;;
  *) die "usage: bootstrap_runtime.sh [--check]" ;;
esac
