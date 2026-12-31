# Changelog

All notable changes to `verglas` are documented in this file.

## [Unreleased]

## [0.0.1] - 2026-12-31

### Added
- Added `CONTRIBUTING.md` (with local testing guidance for AI-generated pull requests), `SECURITY.md`, and an experimental-status notice in `README.md`.
- Added four multi-tap 2D HDR Corbel IR compute kernels in `src/verglas_cbir_2d.hln` (emitted via `tools/verglas_gen_shaders.hln` and verified by `verglas-verify`, bringing the verified set to 18 `.cbir` modules): `verglas_depth_dilate_2d.cbir` (cross-5 foreground-nearest velocity dilation with `NaN` far-plane fallback), `verglas_sharpen_2d.cbir` (5-tap contrast-damped perceptual Laplacian sharpener in `sqrt` HDR space), `verglas_temporal_2d.cbir` (Karis-weighted Malvar-Sullivan YCoCg cross-5 variance clipping with pre-exposure normalization and reactive mask reset), and `verglas_framegen_2d.cbir` (bidirectional motion-compensated interpolation with forward-backward consistency gating, OOB hole filling, and UI passthrough).
- Added multi-frame `48x48` HDR quality suite `tests/corbel/verglas_hdr_pipeline_test.hln` (40 checks) running the 2D kernels on `corbel-sw` against 4x4 supersampled ground-truth frames (wired into `make test-corbel`), and updated `scripts/build_shaders.sh` to pass `-I src`.
- Standalone `@[nogc]` H core (`src/verglas.hln`) with C99 ABI declarations (`include/verglas.h`), `--shared --no-gc --emit-c-header` and `--freestanding` object builds, zero libc/libm/GC dependencies, quality presets (`VerglasQuality`), even-clamped extent computation (`verglas_scaled_extent`), Halton(2, 3) sub-pixel jitter with projection matrix offsets, depth linearization, velocity/matrix reprojection, perceptual Laplacian sharpening gain helpers (`verglas_sharpen_gain`, `verglas_sharpen_gain_from_percent`, `verglas_sharpen_peak_limit`), YCoCg variance clamping, temporal stability helpers (`verglas_pre_exposure_ratio`, `verglas_karis_weight`, `verglas_velocity_factor_weight`, `verglas_disocclusion_accum`, `verglas_build_temporal_push_ex`), and byte-verified push-constant structs (`VerglasSpatialPush`, `VerglasSharpenPush`, `VerglasPushConstants`, `VerglasFrameGenPush`, `VerglasLumaPrepPush`).
- Zero-GC freestanding V Fast-RT core (`src/verglas_pt.v`, `-gc none -no-builtin`, linked with `verglas_core.o` into `libverglas.so`, `libverglas.a`, and `verglas.o`) with unit tests (`src/verglas_pt_test.v`): 2-level SAH BVH construction (BLAS + TLAS), CPU reference tracer, cascaded toroidal L1 spherical-harmonics probe volume (`20,480` probes), R2 quasi-random sampling, RT quality presets, and 32-bit render-settings codec (`sharpen_pct`), hardened against `NaN`/`Inf`, overflow, singular matrices, and degenerate geometry.
- Fourteen BLAKE3-256-sealed Corbel IR (`.cbir`) compute kernels emitted by `tools/verglas_gen_shaders.hln` and `scripts/build_shaders.sh` via sibling `corbel` (`BSD-3-Clause`), including multi-buffer `verglas_sharpen.cbir`, 3-buffer `verglas_temporal.cbir`, bounded-loop bilateral `verglas_pt_atrous.cbir`, and 3-buffer `verglas_pt_compose.cbir`, hardened with `NaN`-safe min/max clamping, Reinhard (2002) compression in `luma_prep`, far-plane `NaN` depth fallback, and zero-flow `NaN` fallback.
- Sandboxed HV (`--policy=strict`) `.cbir` verifier (`tools/verglas_verify.hlv`) scoped to `build/shaders/` with full BLAKE3-256 seal checks and `corbel` `ir_verify` validation, plus `HVGM` v1 render-policy module (`tools/verglas_guest_policy.hlv`) with pixel-count and aspect-ratio bounds and tampered-`.cbir` negative verification in `Makefile`.
- Native V bindings (`bindings/v/verglas/`), unit tests, and cross-platform CLI (`tools/verglas_cli.v` supporting `info`, `build-shaders`, and `inspect-cbir`).
- Supporting freestanding H modules and unit tests: 3-channel reactive and thin-geometry stability masks (`src/verglas_masks.hln`), dual-mode half-resolution temporal + cross-bilateral denoiser (`src/verglas_denoise.hln`), automatic camera-cut/state detector (`src/verglas_cut_detect.hln`), asymmetric dynamic resolution scaling controller (`src/verglas_drs.hln` with `sharpen_strength` and `vdrs_recommend_sharpen`), optical-flow pyramid/depth-dilation/Horn-Schunck helpers (`src/verglas_optflow.hln`), frame-generation pacing and luminance-pyramid bridge (`src/verglas_framegen_bridge.hln`), and visual-quality regression harness (`tests/verglas_quality_harness_test.hln`).
- `tests/corbel/verglas_corbel_test.hln` verifying, tamper-testing, `gfx1100`-lowering, and `corbel-sw`-executing all 14 `.cbir` kernels with exact builder parity against `tools/verglas_gen_shaders.hln`.
- `.github/workflows/ci.yml` checking out sibling `hlangdev/corbel`, verifying pinned H `v0.5.4` and HV `v0.1.2` Linux `x86_64` archives with SHA-256, and running core tests, shader generation, Corbel tests, HV verification, and the tampered-`.cbir` check.
- `Apache-2.0` license and `NOTICE` documenting original authorship, companion `corbel` (`BSD-3-Clause`), and published graphics/numerical literature references (including Weyl 1916 and Arvo 1990).

### Changed
- Expanded `.github/workflows/ci.yml` and `Makefile` to install pinned V `0.5.3` (SHA-256 verified), pin the companion `corbel` checkout (`2fa139b`), run V core tests and CLI `.cbir` inspection, add `check-freestanding` (enforcing zero undefined symbols on `verglas_core.o` and allowlisting `memset` and `__stack_chk_fail` on `verglas.o`), and harden `check-tamper` with bit-flip and temp-file cleanup (#36).
- Reset the projection matrix on every warmup and timed iteration of `verglas_apply_jitter_mat4` in `tools/verglas_bench.hln` and corrected the banner from `-O2` to `-O3` to match `Makefile`.

### Fixed
- **Depth, Temporal & Mask Numerics (`src/verglas.hln`, `src/verglas_masks.hln`, `tests/verglas_test.hln`, `tests/verglas_masks_test.hln`):**
  - Rejected non-finite `near_plane`/`far_plane` inputs in `verglas_linearize_depth` and moved the denominator and division to `F64` to avoid intermediate `F32` overflow for large finite planes (#26).
  - Sanitized non-finite/negative HDR samples, clamped non-finite history and blend outputs back to current, and accumulated temporal moments and square roots (`vg_sqrt_f64`) in `F64` before narrowing to `F32` in `verglas_temporal_clamp_ycocg` (#30).
  - Saturated `+Inf` scalars to `vmask_scalar_max` (`65504.0`) in `vmask_safe_scalar`, returned `0.0` for `NaN` in `vmask_smoothstep`, and clamped smoothstep edges and HDR/luma/depth thresholds to stay finite (#27).
- **2D Corbel IR Kernels (`src/verglas_cbir_2d.hln`, `tests/corbel/verglas_hdr_pipeline_test.hln`):**
  - Returned the unwarped current texel with zero motion-compensated confidence when both forward and backward framegen warps miss (#32).
  - Added `cb2d_prev_coord` to clamp decremented border neighbor coordinates to `0u` instead of wrapping `U32` across `depth_dilate_2d`, `sharpen_2d`, and `temporal_2d` (#33).
  - Clamped motion vectors in `build_temporal_2d` to `[-512, 512]` px to match `depth_dilate_2d` and `framegen_2d`, with regression test coverage (#31).
- **Overflow Guards, SH Accumulation & HV Verifier (`src/verglas{,_denoise,_drs,_optflow}.hln`, `src/verglas_pt.v`, `tools/verglas_verify.hlv`):**
  - Switched denoise and optflow dispatch helpers to `((dim - 1) / wg) + 1` after zero guards and clamped even render dimensions in `I64` before narrowing to `U32` (#34).
  - Rejected negative radiance inputs and verified SH basis terms, products, and candidate sums are finite before mutating `VerglasPtProbe` in `verglas_pt_sh_accum_dir` (#35).
  - Bounded `.cbir` pre-read `st.size` to `[64, 65536]`, required `ir_stage_compute`, raised `max_ops` to `256`, and logged `raw.len` in `tools/verglas_verify.hlv` (#28).
