<p align="center">
  <img src="assets/verglas-logo.png" width="136" alt="Verglas Logo" />
</p>

<h1 align="center">Verglas</h1>

<p align="center">
  <a href="LICENSE"><img alt="License: Apache-2.0" src="https://img.shields.io/badge/License-Apache--2.0-blue.svg" /></a>
</p>

> **Experimental:** Verglas is early, experimental software. APIs, shaders, and backends are still evolving and should not be treated as production-ready.

Temporal upscaling, frame generation, and hybrid ray tracing written in **H**, **V**, **HV**, and **Corbel IR** (`.cbir`).

## Architecture

- **H core (`src/*.hln`, `include/verglas.h`):** Freestanding `@[nogc]` library (`verglas_core.o`) with zero libc, libm, or GC dependencies. Covers quality presets, Halton(2, 3) jitter, dynamic resolution scaling, scene-cut detection, reactive masks, HDR color conversions (`verglas_color.hln`), optical flow math, and frame pacing.
- **V Fast-RT & denoiser core, bindings, and CLI (`src/verglas_pt.v`, `src/verglas_denoise.v`, `bindings/v/verglas/`, `tools/verglas_cli.v`):** Freestanding zero-GC (`-gc none -no-builtin`) 2-level SAH BVH builder, CPU reference tracer, cascaded L1 spherical-harmonics probe volume (`20,480` probes across two `32x10x32` cascades), R2 sampling, temporal + cross-bilateral denoiser, and 32-bit render-settings codec. Links with `verglas_core.o` into `libverglas.so`, `libverglas.a`, and zero-libc `verglas.o`.
- **Corbel IR shaders (`src/verglas_cbir_scalar.hln`, `src/verglas_cbir_2d.hln`, `tools/verglas_gen_shaders.hln`, `scripts/build_shaders.sh`):** Emits 18 BLAKE3-256-sealed `"CBIR"` v1 compute kernels (`.cbir`) using [corbel](https://github.com/hlangdev/corbel) (`../corbel/src`) — 14 scalar stage kernels plus 4 multi-tap 2D HDR compute kernels (`depth_dilate_2d`, `sharpen_2d`, `temporal_2d`, `framegen_2d`) — with zero dependency on external shader compilers or graphics APIs. Remaining stages and GPU BVH traversal are not full 2D shaders yet.
- **HV verifier (`tools/verglas_verify.hlv`, `tools/verglas_guest_policy.hlv`):** Runs inside HV's sandboxed Target process (`--policy=strict`, `Cap.fs_read` scoped to `build/shaders/`) to check `.cbir` modules with full BLAKE3-256 seal verification and `corbel`'s `ir_verify` checks (types, register/fuel bounds, balanced loops, and workgroup dimensions). `verglas_guest_policy.hlv` compiles to an `HVGM` v1 render-policy module checking output dimensions, probe counts, and bounce limits.

## Build & Test

Requires **H** (`hlc`), **HV** (`hvc`), **V** (`v`), a C compiler, and a sibling checkout of `corbel` (override with `CORBEL_DIR=/path/to/corbel`).

```sh
make test
```

Common commands:

```sh
# H core tests and freestanding object
hlc test -I src tests
hlc test --backend c -I src -I ../corbel/src tests/corbel/verglas_corbel_test.hln

# Emit and inspect Corbel IR compute modules
./scripts/build_shaders.sh
./build/verglas-cli info
./build/verglas-cli inspect-cbir build/shaders

# HV sandboxed verifier and HVGM guest policy
hvc check --policy=strict -I ../corbel/src tools/verglas_verify.hlv
hvc build --backend=c11 --policy=strict -I ../corbel/src tools/verglas_verify.hlv -o build/verglas-verify
./build/verglas-verify
hvc build-guest tools/verglas_guest_policy.hlv -o build/verglas_guest_policy.hvgm
hvc inspect-guest build/verglas_guest_policy.hvgm
```

## License

Apache License 2.0 (`Apache-2.0`). See [LICENSE](LICENSE), [NOTICE](NOTICE), and [CHANGELOG.md](CHANGELOG.md).
