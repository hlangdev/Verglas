#!/usr/bin/env sh
# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 The H Project Contributors
#
# Builds Verglas Corbel IR (.cbir) compute shader modules using H and corbel.

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)
OUT_DIR="${1:-${REPO_ROOT}/build/shaders}"
HLC="${HLC:-hlc}"
CORBEL_DIR="${CORBEL_DIR:-${REPO_ROOT}/../corbel}"
GEN_BIN="${REPO_ROOT}/build/verglas-gen-shaders"

if [ ! -d "${CORBEL_DIR}/src" ]; then
  printf "ERROR: corbel source directory not found at %s/src\n" "${CORBEL_DIR}" >&2
  exit 1
fi

mkdir -p "${REPO_ROOT}/build" "${OUT_DIR}"
"${HLC}" --backend c -O2 -I "${REPO_ROOT}/src" -I "${CORBEL_DIR}/src" \
  "${REPO_ROOT}/tools/verglas_gen_shaders.hln" -o "${GEN_BIN}"
"${GEN_BIN}" "${OUT_DIR}"
