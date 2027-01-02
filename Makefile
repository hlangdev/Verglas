# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 The H Project Contributors

HLC        ?= hlc
HVC        ?= hvc
V          ?= v
CC         ?= cc
LD         ?= ld
AR         ?= ar
CORBEL_DIR ?= ../corbel
HV_HOME    ?= $(shell dirname "$$(dirname "$$(command -v $(HVC))")")/share/hv-lang

BUILD_DIR   := build
CORE_OBJ    := $(BUILD_DIR)/verglas_core.o
PT_C        := $(BUILD_DIR)/verglas_pt.c
PT_OBJ      := $(BUILD_DIR)/verglas_pt.o
DENOISE_C   := $(BUILD_DIR)/verglas_denoise.c
DENOISE_OBJ := $(BUILD_DIR)/verglas_denoise.o
OBJ_FREE    := $(BUILD_DIR)/verglas.o
LIB_SO      := $(BUILD_DIR)/libverglas.so
LIB_A       := $(BUILD_DIR)/libverglas.a
BENCH_BIN   := $(BUILD_DIR)/verglas_bench
CLI_BIN     := $(BUILD_DIR)/verglas-cli
VERIFY_BIN  := $(BUILD_DIR)/verglas-verify
GUEST_HVGM  := $(BUILD_DIR)/verglas_guest_policy.hvgm

V_PT_CFLAGS := -O2 -fPIC -ffreestanding -fno-builtin -fno-stack-protector \
	-ffunction-sections -fdata-sections \
	-D_vcleanup=_verglas_pt_vcleanup \
	-D_vcleanup_caller=_verglas_pt_vcleanup_caller \
	-D_vinit_caller=_verglas_pt_vinit_caller

V_DENOISE_CFLAGS := -O2 -fPIC -ffreestanding -fno-builtin -fno-stack-protector \
	-ffunction-sections -fdata-sections \
	-D_vcleanup=_verglas_denoise_vcleanup \
	-D_vcleanup_caller=_verglas_denoise_vcleanup_caller \
	-D_vinit_caller=_verglas_denoise_vinit_caller

.PHONY: all lib static freestanding core-obj pt-obj denoise-obj shaders bench v-tools hv-verify test test-h test-guest-policy test-corbel test-v check-c check-freestanding check-tamper clean

all: lib static freestanding shaders v-tools hv-verify

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

core-obj: $(BUILD_DIR)
	$(HLC) --freestanding --pic -c -O2 -I src src/verglas.hln -o $(CORE_OBJ)

pt-obj: $(BUILD_DIR)
	$(V) -prod -gc none -shared -no-builtin -o $(PT_C) src/verglas_pt.v
	$(CC) $(V_PT_CFLAGS) -c $(PT_C) -o $(PT_OBJ)

denoise-obj: $(BUILD_DIR)
	$(V) -prod -gc none -shared -no-builtin -o $(DENOISE_C) src/verglas_denoise.v
	$(CC) $(V_DENOISE_CFLAGS) -c $(DENOISE_C) -o $(DENOISE_OBJ)

freestanding: core-obj pt-obj denoise-obj
	$(LD) -r $(CORE_OBJ) $(PT_OBJ) $(DENOISE_OBJ) -o $(OBJ_FREE)

lib: core-obj pt-obj denoise-obj scripts/verglas.map
	$(CC) -shared -Wl,--gc-sections -Wl,--version-script=scripts/verglas.map $(CORE_OBJ) $(PT_OBJ) $(DENOISE_OBJ) -o $(LIB_SO)

static: core-obj pt-obj denoise-obj
	rm -f $(LIB_A)
	$(AR) rcs $(LIB_A) $(CORE_OBJ) $(PT_OBJ) $(DENOISE_OBJ)

shaders:
	CORBEL_DIR=$(CORBEL_DIR) HLC=$(HLC) ./scripts/build_shaders.sh

bench: $(BUILD_DIR)
	$(HLC) -O3 --no-gc -I src tools/verglas_bench.hln -o $(BENCH_BIN)

v-tools: freestanding
	$(V) -prod tools/verglas_cli.v -o $(CLI_BIN)

$(GUEST_HVGM): $(BUILD_DIR) tools/verglas_guest_policy.hlv
	$(HVC) build-guest tools/verglas_guest_policy.hlv -o $(GUEST_HVGM)
	$(HVC) inspect-guest $(GUEST_HVGM)

hv-verify: $(GUEST_HVGM)
	$(HVC) check --policy=strict -I $(CORBEL_DIR)/src tools/verglas_verify.hlv
	$(HVC) build --backend=c11 --policy=strict -I $(CORBEL_DIR)/src tools/verglas_verify.hlv -o $(VERIFY_BIN)

check-c: freestanding
	$(CC) -std=c99 -Wall -Wextra -Werror -I include tests/c99_abi_test.c $(OBJ_FREE) -lm -o $(BUILD_DIR)/c99_abi_check
	./$(BUILD_DIR)/c99_abi_check

test-h: $(GUEST_HVGM)
	$(HLC) test -I src -I $(HV_HOME) tests

test-guest-policy: $(GUEST_HVGM)
	$(HLC) test -I $(HV_HOME) tests/verglas_guest_policy_test.hln

test-corbel:
	$(HLC) test --backend c -I src -I $(CORBEL_DIR)/src tests/corbel/verglas_corbel_test.hln
	$(HLC) test --backend c -I src -I $(CORBEL_DIR)/src tests/corbel/verglas_hdr_pipeline_test.hln

test-v: freestanding
	$(V) test src/
	$(V) test tools/
	$(V) test bindings/v/verglas/

# All freestanding objects (H core, V Fast-RT, and V denoiser) must import zero libc symbols.
check-freestanding: freestanding
	@undef=$$(nm -u $(OBJ_FREE) | awk '$$1 == "U" { print $$2 }' || true); \
	if [ -n "$$undef" ]; then \
	  echo "FAIL: unexpected undefined symbols in $(OBJ_FREE):"; \
	  echo "$$undef"; \
	  exit 1; \
	fi
	@undef_core=$$(nm -u $(CORE_OBJ) | awk '$$1 == "U" { print $$2 }' || true); \
	if [ -n "$$undef_core" ]; then \
	  echo "FAIL: $(CORE_OBJ) is not freestanding:"; \
	  echo "$$undef_core"; \
	  exit 1; \
	fi
	@echo "OK   $(OBJ_FREE) is strictly freestanding (zero undefined symbols)"

# Flip one bit in a generated .cbir shader and require the HV verifier to reject
# it. The temporary copy is removed even when the run is interrupted.
check-tamper: shaders hv-verify
	@set -eu; \
	TAMPER=$(BUILD_DIR)/shaders/_tamper_tmp.cbir; \
	trap 'rm -f "$$TAMPER"' EXIT INT TERM; \
	cp $(BUILD_DIR)/shaders/verglas_sharpen.cbir "$$TAMPER"; \
	byte=$$(od -An -tu1 -j 36 -N 1 "$$TAMPER" | tr -d ' \n'); \
	printf "\\$$(printf '%03o' $$((byte ^ 1)))" | dd of="$$TAMPER" bs=1 seek=36 count=1 conv=notrunc status=none; \
	if ./$(VERIFY_BIN) >/dev/null 2>&1; then \
	  echo "FAIL: HV verifier accepted tampered .cbir shader" >&2; \
	  exit 1; \
	fi; \
	echo "OK   HV rejected tampered .cbir shader"

test: test-h test-corbel lib static check-c check-freestanding shaders test-v v-tools hv-verify check-tamper
	./$(CLI_BIN) info
	./$(CLI_BIN) inspect-cbir $(BUILD_DIR)/shaders
	./$(VERIFY_BIN)

clean:
	rm -rf $(BUILD_DIR)
