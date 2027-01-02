/* SPDX-License-Identifier: Apache-2.0
 * Copyright 2026 The H Project Contributors
 *
 * Public C99 ABI header for libverglas.
 *
 * Module export boundary:
 *   Linked into verglas.o / libverglas.so / libverglas.a (C99 ABI exported):
 *     - src/verglas.hln          (verglas_core.o)    : verglas_* temporal upscaling,
 *                                                      sharpening, reprojection,
 *                                                      frame-gen pacing & push builders
 *     - src/verglas_pt.v         (verglas_pt.o)      : verglas_pt_* 2-level SAH BVH,
 *                                                      CPU tracer, L1 SH probes & presets
 *     - src/verglas_denoise.v    (verglas_denoise.o) : vdn_* half-res specular/SSR &
 *                                                      volumetric denoiser push/math ABI
 *
 *   H-only modules (NOT linked into libverglas; consumed directly from H via -I src):
 *     - src/verglas_drs.hln            (vdrs_* dynamic resolution scaling controller)
 *     - src/verglas_framegen_bridge.hln (vfg_* frame-gen cadence & luma-pyramid bridge)
 *     - src/verglas_cut_detect.hln     (scene-cut telemetry helpers)
 *     - src/verglas_masks.hln          (reactive, transparency & composition masks)
 *     - src/verglas_optflow.hln        (optical-flow pyramid helpers)
 *     - src/verglas_pacing.hln         (frame presentation pacing helpers)
 *     - src/verglas_cbir_2d.hln        (Corbel IR .cbir compute shader generators)
 */

#ifndef VERGLAS_H
#define VERGLAS_H

#ifndef __cplusplus
#include <stdbool.h>
#endif
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define VERGLAS_ABI_VERSION 1u

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
#define VERGLAS_STATIC_ASSERT(cond, msg) _Static_assert((cond), msg)
#elif defined(__cplusplus) && __cplusplus >= 201103L
#define VERGLAS_STATIC_ASSERT(cond, msg) static_assert((cond), msg)
#else
#define VERGLAS_STATIC_ASSERT_JOIN_(a, b) a##b
#define VERGLAS_STATIC_ASSERT_JOIN(a, b) VERGLAS_STATIC_ASSERT_JOIN_(a, b)
#define VERGLAS_STATIC_ASSERT(cond, msg) \
  typedef char VERGLAS_STATIC_ASSERT_JOIN(verglas_static_assert_line_, __LINE__)[(cond) ? 1 : -1]
#endif

/* Quality preset identifiers (exact uint32_t ABI representation). */
typedef uint32_t VerglasQuality;
enum {
  VERGLAS_QUALITY_NATIVE_AA         = 0u,
  VERGLAS_QUALITY_ULTRA_QUALITY     = 1u,
  VERGLAS_QUALITY_QUALITY           = 2u,
  VERGLAS_QUALITY_BALANCED          = 3u,
  VERGLAS_QUALITY_PERFORMANCE       = 4u,
  VERGLAS_QUALITY_ULTRA_PERFORMANCE = 5u
};

/* Frame-generation state machine values (exact uint32_t ABI representation). */
typedef uint32_t VerglasFrameGenState;
enum {
  VERGLAS_FG_STATE_DISABLED     = 0u,
  VERGLAS_FG_STATE_READY        = 1u,
  VERGLAS_FG_STATE_INTERPOLATED = 2u,
  VERGLAS_FG_STATE_RESET_ON_CUT = 3u
};

typedef struct VerglasExtent {
  uint32_t width;
  uint32_t height;
} VerglasExtent;

typedef struct VerglasVec2 {
  float x;
  float y;
} VerglasVec2;

typedef struct VerglasVec3 {
  float x;
  float y;
  float z;
} VerglasVec3;

typedef struct VerglasMat4 {
  float m[16];
} VerglasMat4;

typedef struct VerglasReprojectResult {
  float prev_uv_x;
  float prev_uv_y;
  float velocity_x;
  float velocity_y;
  float expected_prev_depth;
  uint32_t valid;
} VerglasReprojectResult;

typedef struct VerglasFrameGenContext {
  VerglasFrameGenState state;
  uint32_t frame_index;
  float prev_avg_luma;
  float prev_motion_energy;
  float cut_threshold_luma;
  float cut_threshold_motion;
  float confidence;
  uint32_t warmup_frames;
  uint32_t interpolated_count;
  uint32_t cut_count;
  float pacing_interval_ms;
  uint32_t enabled;
} VerglasFrameGenContext;

typedef struct VerglasColorClampResult {
  float r;
  float g;
  float b;
  float blend_weight;
  uint32_t disoccluded;
} VerglasColorClampResult;

typedef struct VerglasPushConstants {
  uint32_t render_width;
  uint32_t render_height;
  uint32_t output_width;
  uint32_t output_height;
  float jitter_x;
  float jitter_y;
  float prev_jitter_x;
  float prev_jitter_y;
  float sharpen_attenuation;
  float delta_time_ms;
  uint32_t reset_history;
  uint32_t frame_index;
  float motion_scale_x;
  float motion_scale_y;
  float near_plane;
  float far_plane;
  float pre_exposure;
  float prev_pre_exposure;
  float velocity_factor;
  float min_disocc_accum;
} VerglasPushConstants;

typedef struct VerglasSpatialPush {
  uint32_t render_width;
  uint32_t render_height;
  uint32_t output_width;
  uint32_t output_height;
  float uv_max_x;
  float uv_max_y;
  float lobe_strength;
  float hdr_scale;
} VerglasSpatialPush;

typedef struct VerglasSharpenPush {
  uint32_t output_width;
  uint32_t output_height;
  float inv_output_width;
  float inv_output_height;
  float sharpness_norm;
  float peak_limit;
  float noise_floor;
  float pad0;
} VerglasSharpenPush;

typedef struct VerglasFrameGenPush {
  uint32_t output_width;
  uint32_t output_height;
  float inv_output_width;
  float inv_output_height;
  float motion_scale_x;
  float motion_scale_y;
  float interp_t;
  float near_plane;
  float far_plane;
  float global_confidence;
  uint32_t flags;
  uint32_t pad0;
} VerglasFrameGenPush;

typedef struct VerglasLumaPrepPush {
  uint32_t src_width;
  uint32_t src_height;
  uint32_t dst_width;
  uint32_t dst_height;
  float motion_scale_x;
  float motion_scale_y;
  uint32_t level;
  float exposure_bias;
} VerglasLumaPrepPush;

/* Core struct size and field-offset ABI checks */
VERGLAS_STATIC_ASSERT(sizeof(VerglasExtent) == 8u, "VerglasExtent must be 8 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasExtent, width) == 0u, "VerglasExtent.width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasExtent, height) == 4u, "VerglasExtent.height offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasVec2) == 8u, "VerglasVec2 must be 8 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasVec2, x) == 0u, "VerglasVec2.x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasVec2, y) == 4u, "VerglasVec2.y offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasVec3) == 12u, "VerglasVec3 must be 12 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasVec3, x) == 0u, "VerglasVec3.x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasVec3, y) == 4u, "VerglasVec3.y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasVec3, z) == 8u, "VerglasVec3.z offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasMat4) == 64u, "VerglasMat4 must be 64 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasMat4, m) == 0u, "VerglasMat4.m offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasReprojectResult) == 24u, "VerglasReprojectResult must be 24 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasReprojectResult, prev_uv_x) == 0u, "VerglasReprojectResult.prev_uv_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasReprojectResult, prev_uv_y) == 4u, "VerglasReprojectResult.prev_uv_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasReprojectResult, velocity_x) == 8u, "VerglasReprojectResult.velocity_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasReprojectResult, velocity_y) == 12u, "VerglasReprojectResult.velocity_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasReprojectResult, expected_prev_depth) == 16u, "VerglasReprojectResult.expected_prev_depth offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasReprojectResult, valid) == 20u, "VerglasReprojectResult.valid offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasFrameGenContext) == 48u, "VerglasFrameGenContext must be 48 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, state) == 0u, "VerglasFrameGenContext.state offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, frame_index) == 4u, "VerglasFrameGenContext.frame_index offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, prev_avg_luma) == 8u, "VerglasFrameGenContext.prev_avg_luma offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, prev_motion_energy) == 12u, "VerglasFrameGenContext.prev_motion_energy offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, cut_threshold_luma) == 16u, "VerglasFrameGenContext.cut_threshold_luma offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, cut_threshold_motion) == 20u, "VerglasFrameGenContext.cut_threshold_motion offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, confidence) == 24u, "VerglasFrameGenContext.confidence offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, warmup_frames) == 28u, "VerglasFrameGenContext.warmup_frames offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, interpolated_count) == 32u, "VerglasFrameGenContext.interpolated_count offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, cut_count) == 36u, "VerglasFrameGenContext.cut_count offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, pacing_interval_ms) == 40u, "VerglasFrameGenContext.pacing_interval_ms offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenContext, enabled) == 44u, "VerglasFrameGenContext.enabled offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasColorClampResult) == 20u, "VerglasColorClampResult must be 20 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasColorClampResult, r) == 0u, "VerglasColorClampResult.r offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasColorClampResult, g) == 4u, "VerglasColorClampResult.g offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasColorClampResult, b) == 8u, "VerglasColorClampResult.b offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasColorClampResult, blend_weight) == 12u, "VerglasColorClampResult.blend_weight offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasColorClampResult, disoccluded) == 16u, "VerglasColorClampResult.disoccluded offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPushConstants) == 80u, "VerglasPushConstants must be 80 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, render_width) == 0u, "VerglasPushConstants.render_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, render_height) == 4u, "VerglasPushConstants.render_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, output_width) == 8u, "VerglasPushConstants.output_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, output_height) == 12u, "VerglasPushConstants.output_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, jitter_x) == 16u, "VerglasPushConstants.jitter_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, jitter_y) == 20u, "VerglasPushConstants.jitter_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, prev_jitter_x) == 24u, "VerglasPushConstants.prev_jitter_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, prev_jitter_y) == 28u, "VerglasPushConstants.prev_jitter_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, sharpen_attenuation) == 32u, "VerglasPushConstants.sharpen_attenuation offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, delta_time_ms) == 36u, "VerglasPushConstants.delta_time_ms offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, reset_history) == 40u, "VerglasPushConstants.reset_history offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, frame_index) == 44u, "VerglasPushConstants.frame_index offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, motion_scale_x) == 48u, "VerglasPushConstants.motion_scale_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, motion_scale_y) == 52u, "VerglasPushConstants.motion_scale_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, near_plane) == 56u, "VerglasPushConstants.near_plane offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, far_plane) == 60u, "VerglasPushConstants.far_plane offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, pre_exposure) == 64u, "VerglasPushConstants.pre_exposure offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, prev_pre_exposure) == 68u, "VerglasPushConstants.prev_pre_exposure offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, velocity_factor) == 72u, "VerglasPushConstants.velocity_factor offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPushConstants, min_disocc_accum) == 76u, "VerglasPushConstants.min_disocc_accum offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasSpatialPush) == 32u, "VerglasSpatialPush must be 32 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, render_width) == 0u, "VerglasSpatialPush.render_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, render_height) == 4u, "VerglasSpatialPush.render_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, output_width) == 8u, "VerglasSpatialPush.output_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, output_height) == 12u, "VerglasSpatialPush.output_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, uv_max_x) == 16u, "VerglasSpatialPush.uv_max_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, uv_max_y) == 20u, "VerglasSpatialPush.uv_max_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, lobe_strength) == 24u, "VerglasSpatialPush.lobe_strength offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSpatialPush, hdr_scale) == 28u, "VerglasSpatialPush.hdr_scale offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasSharpenPush) == 32u, "VerglasSharpenPush must be 32 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, output_width) == 0u, "VerglasSharpenPush.output_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, output_height) == 4u, "VerglasSharpenPush.output_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, inv_output_width) == 8u, "VerglasSharpenPush.inv_output_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, inv_output_height) == 12u, "VerglasSharpenPush.inv_output_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, sharpness_norm) == 16u, "VerglasSharpenPush.sharpness_norm offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, peak_limit) == 20u, "VerglasSharpenPush.peak_limit offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, noise_floor) == 24u, "VerglasSharpenPush.noise_floor offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasSharpenPush, pad0) == 28u, "VerglasSharpenPush.pad0 offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasFrameGenPush) == 48u, "VerglasFrameGenPush must be 48 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, output_width) == 0u, "VerglasFrameGenPush.output_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, output_height) == 4u, "VerglasFrameGenPush.output_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, inv_output_width) == 8u, "VerglasFrameGenPush.inv_output_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, inv_output_height) == 12u, "VerglasFrameGenPush.inv_output_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, motion_scale_x) == 16u, "VerglasFrameGenPush.motion_scale_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, motion_scale_y) == 20u, "VerglasFrameGenPush.motion_scale_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, interp_t) == 24u, "VerglasFrameGenPush.interp_t offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, near_plane) == 28u, "VerglasFrameGenPush.near_plane offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, far_plane) == 32u, "VerglasFrameGenPush.far_plane offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, global_confidence) == 36u, "VerglasFrameGenPush.global_confidence offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, flags) == 40u, "VerglasFrameGenPush.flags offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasFrameGenPush, pad0) == 44u, "VerglasFrameGenPush.pad0 offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasLumaPrepPush) == 32u, "VerglasLumaPrepPush must be 32 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, src_width) == 0u, "VerglasLumaPrepPush.src_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, src_height) == 4u, "VerglasLumaPrepPush.src_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, dst_width) == 8u, "VerglasLumaPrepPush.dst_width offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, dst_height) == 12u, "VerglasLumaPrepPush.dst_height offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, motion_scale_x) == 16u, "VerglasLumaPrepPush.motion_scale_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, motion_scale_y) == 20u, "VerglasLumaPrepPush.motion_scale_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, level) == 24u, "VerglasLumaPrepPush.level offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasLumaPrepPush, exposure_bias) == 28u, "VerglasLumaPrepPush.exposure_bias offset");

/* ABI & quality preset scaling */
uint32_t verglas_abi_version(void);
float verglas_quality_scale_factor(uint32_t quality);
VerglasExtent verglas_scaled_extent(uint32_t out_w, uint32_t out_h, uint32_t quality);

/* Halton(2, 3) camera jitter sequence & projection matrix offset */
float verglas_halton(uint32_t index, uint32_t base);
uint32_t verglas_jitter_phase_count(uint32_t render_w, uint32_t out_w);
uint32_t verglas_jitter_offset_scaled(
  uint32_t frame_idx,
  uint32_t render_w,
  uint32_t render_h,
  uint32_t out_w,
  uint32_t out_h,
  float *out_jx,
  float *out_jy
);
uint32_t verglas_jitter_offset(
  uint32_t frame_idx,
  uint32_t render_w,
  uint32_t render_h,
  float *out_jx,
  float *out_jy
);
VerglasVec2 verglas_jitter_ndc(
  uint32_t frame_idx,
  uint32_t render_w,
  uint32_t render_h,
  uint32_t out_w,
  uint32_t out_h
);
void verglas_apply_jitter_mat4_ndc(VerglasMat4 *proj, float jx_ndc, float jy_ndc);
void verglas_apply_jitter_mat4(
  VerglasMat4 *proj,
  float jitter_px_x,
  float jitter_px_y,
  uint32_t render_w,
  uint32_t render_h
);

/* Perceptual Laplacian sharpening gain helpers */
float verglas_sharpen_gain(float sharpness_norm);
float verglas_sharpen_gain_from_percent(float percent);
float verglas_sharpen_peak_limit(void);

/* Depth linearization, motion-vector reprojection & YCoCg variance clamping */
float verglas_linearize_depth(
  float depth,
  float near_plane,
  float far_plane,
  uint32_t reversed_z
);
float verglas_depth_delta_confidence(
  float curr_lin_depth,
  float prev_lin_depth,
  float threshold_rel
);
VerglasReprojectResult verglas_reproject_uv(
  float uv_x,
  float uv_y,
  float vel_x,
  float vel_y,
  float motion_scale_x,
  float motion_scale_y,
  float curr_depth,
  float prev_depth
);
VerglasReprojectResult verglas_unproject_reproject(
  float uv_x,
  float uv_y,
  float depth,
  VerglasMat4 *inv_curr_vp,
  VerglasMat4 *prev_vp
);
VerglasVec3 verglas_rgb_to_ycocg(float r, float g, float b);
VerglasVec3 verglas_ycocg_to_rgb(float y, float co, float cg);
VerglasColorClampResult verglas_temporal_clamp_ycocg(
  float hist_r,
  float hist_g,
  float hist_b,
  float *curr_samples,
  uint32_t sample_count,
  float gamma,
  float curr_lin_depth,
  float prev_lin_depth,
  float reactive,
  float lock_val
);

/* Frame-generation pacing & optical-flow confidence state machine */
uint32_t verglas_detect_scene_cut(
  float prev_luma,
  float curr_luma,
  float motion_energy,
  float luma_thresh,
  float motion_thresh
);
void verglas_fg_init(
  VerglasFrameGenContext *ctx,
  uint32_t enabled,
  float cut_luma_thresh,
  float cut_motion_thresh
);
void verglas_fg_set_enabled(VerglasFrameGenContext *ctx, uint32_t enabled);
void verglas_fg_force_reset(VerglasFrameGenContext *ctx);
VerglasFrameGenState verglas_fg_step(
  VerglasFrameGenContext *ctx,
  float curr_avg_luma,
  float motion_energy,
  float base_frame_time_ms,
  float optical_flow_confidence
);

/* Temporal stability helpers */
float verglas_pre_exposure_ratio(float curr_pre_exp, float prev_pre_exp);
float verglas_karis_weight(float r, float g, float b);
float verglas_velocity_factor_weight(
  float vel_px,
  float velocity_factor,
  float luma_diff_norm
);
float verglas_disocclusion_accum(
  float rel_depth_delta,
  float min_disocc_accum,
  float base_hist_weight
);

/* GPU push-constant builders */
VerglasPushConstants verglas_build_temporal_push_ex(
  uint32_t render_w,
  uint32_t render_h,
  uint32_t output_w,
  uint32_t output_h,
  uint32_t frame_idx,
  float sharpness_norm,
  float delta_time_ms,
  uint32_t flags,
  float near_plane,
  float far_plane,
  float pre_exposure,
  float prev_pre_exposure,
  float velocity_factor,
  float min_disocc_accum
);
VerglasPushConstants verglas_build_push_constants(
  uint32_t render_w,
  uint32_t render_h,
  uint32_t output_w,
  uint32_t output_h,
  uint32_t frame_idx,
  float sharpness_norm,
  float delta_time_ms,
  uint32_t reset_history,
  float near_plane,
  float far_plane
);

/* ---------------------------------------------------------------------------
 * Verglas Fast-RT: 2-level SAH BVH, Cascaded L1 SH Probe Volume & RT Presets
 * (compiled from src/verglas_pt.v into verglas_pt.o)
 * --------------------------------------------------------------------------- */

typedef struct VerglasPtTri {
  float v0[4];
  float e1[4];
  float e2[4];
  float nrm_area[4];
} VerglasPtTri;

typedef struct VerglasPtBvhNode {
  float bmin_x;
  float bmin_y;
  float bmin_z;
  uint32_t left_first;
  float bmax_x;
  float bmax_y;
  float bmax_z;
  uint32_t prim_count;
} VerglasPtBvhNode;

typedef struct VerglasPtInstance {
  float inv_r0[4];
  float inv_r1[4];
  float inv_r2[4];
  float nrm_r0[4];
  float nrm_r1[4];
  float nrm_r2[4];
  float albedo_rough[4];
  float emissive_metal[4];
  float aabb_min_id[4];
  float aabb_max_pad[4];
} VerglasPtInstance;

typedef struct VerglasPtInstanceMeta {
  float albedo_rough[4];
  float emissive_metal[4];
  uint32_t tri_base;
  uint32_t flags;
  uint32_t entity_tag;
  uint32_t pad0;
} VerglasPtInstanceMeta;

typedef struct VerglasPtSceneUbo {
  float inv_view_proj[16];
  float view_proj[16];
  float cam_world_time[4];
  float sun_dir_int[4];
  float sun_col_ang[4];
  float amb_col_fog[4];
  float fog_col_wet[4];
  float sky_zen_ambw[4];
  float sky_hor_fogs[4];
  uint32_t dims[4];
  uint32_t counts[4];
  float pt_cfg[4];
  uint32_t pt_flags[4];
} VerglasPtSceneUbo;

typedef struct VerglasPtProbe {
  float sh_r[4];
  float sh_g[4];
  float sh_b[4];
  float meta[4];
} VerglasPtProbe;

typedef struct VerglasPtProbeUbo {
  int32_t c0_origin[4];
  int32_t c1_origin[4];
  int32_t c0_prev_origin[4];
  int32_t c1_prev_origin[4];
  uint32_t grid_dims[4];
  float spacings[4];
  uint32_t slice_cfg[4];
  float hyst_cfg[4];
} VerglasPtProbeUbo;

typedef struct VerglasPtTemporalPush {
  uint32_t pt_w;
  uint32_t pt_h;
  uint32_t ren_w;
  uint32_t ren_h;
  float near_z;
  float far_z;
  float max_hist_frames;
  uint32_t reset_history;
  uint32_t frame_index;
  uint32_t pt_mode;
  uint32_t rt_flags;
  uint32_t checkerboard;
} VerglasPtTemporalPush;

typedef struct VerglasPtAtrousPush {
  uint32_t pt_w;
  uint32_t pt_h;
  uint32_t ren_w;
  uint32_t ren_h;
  int32_t step_size;
  int32_t iter_index;
  float near_z;
  float far_z;
  float phi_depth;
  float phi_normal;
  float phi_rough;
  uint32_t rt_flags;
} VerglasPtAtrousPush;

typedef struct VerglasPtComposePush {
  uint32_t ren_w;
  uint32_t ren_h;
  uint32_t pt_w;
  uint32_t pt_h;
  float near_z;
  float far_z;
  float ibl_gain;
  uint32_t pt_mode;
  float rain_wetness;
  float dusk_fac;
  float night_fac;
  uint32_t has_ibl;
} VerglasPtComposePush;

typedef struct VerglasPtQualityParams {
  uint32_t mode;
  uint32_t spp;
  uint32_t max_bounces;
  uint8_t full_res;
  uint8_t checkerboard;
  uint8_t pad0;
  uint8_t pad1;
  uint32_t atrous_iters;
  float max_hist_frames;
  float sun_ang_rad;
} VerglasPtQualityParams;

typedef struct VerglasRenderSettingsDecoded {
  uint32_t scale_qual;
  uint32_t aa_backend;
  uint32_t gfx_preset;
  uint32_t rt_quality;
  uint32_t rt_flags;
  uint32_t sharpen_pct;
  uint32_t drs_fps_code;
  uint32_t drs_target_fps;
  uint8_t drs_enabled;
  uint8_t rt_flags_explicit;
  uint8_t pad0;
  uint8_t pad1;
} VerglasRenderSettingsDecoded;

typedef struct VerglasPtPrimInfo {
  float bmin_x;
  float bmin_y;
  float bmin_z;
  float cx;
  float bmax_x;
  float bmax_y;
  float bmax_z;
  float cy;
  float cz;
  uint32_t orig_idx;
} VerglasPtPrimInfo;

typedef struct VerglasPtHitCpu {
  uint32_t inst_idx;
  uint32_t tri_idx;
  float t;
  float nx;
  float ny;
  float nz;
  uint8_t hit;
  uint8_t pad0;
  uint8_t pad1;
  uint8_t pad2;
} VerglasPtHitCpu;

/* Fast-RT struct size and field-offset ABI checks */
VERGLAS_STATIC_ASSERT(sizeof(VerglasPtTri) == 64u, "VerglasPtTri must be 64 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTri, v0) == 0u, "VerglasPtTri.v0 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTri, e1) == 16u, "VerglasPtTri.e1 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTri, e2) == 32u, "VerglasPtTri.e2 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTri, nrm_area) == 48u, "VerglasPtTri.nrm_area offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtBvhNode) == 32u, "VerglasPtBvhNode must be 32 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, bmin_x) == 0u, "VerglasPtBvhNode.bmin_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, bmin_y) == 4u, "VerglasPtBvhNode.bmin_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, bmin_z) == 8u, "VerglasPtBvhNode.bmin_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, left_first) == 12u, "VerglasPtBvhNode.left_first offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, bmax_x) == 16u, "VerglasPtBvhNode.bmax_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, bmax_y) == 20u, "VerglasPtBvhNode.bmax_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, bmax_z) == 24u, "VerglasPtBvhNode.bmax_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtBvhNode, prim_count) == 28u, "VerglasPtBvhNode.prim_count offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtInstance) == 160u, "VerglasPtInstance must be 160 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, inv_r0) == 0u, "VerglasPtInstance.inv_r0 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, inv_r1) == 16u, "VerglasPtInstance.inv_r1 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, inv_r2) == 32u, "VerglasPtInstance.inv_r2 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, nrm_r0) == 48u, "VerglasPtInstance.nrm_r0 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, nrm_r1) == 64u, "VerglasPtInstance.nrm_r1 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, nrm_r2) == 80u, "VerglasPtInstance.nrm_r2 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, albedo_rough) == 96u, "VerglasPtInstance.albedo_rough offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, emissive_metal) == 112u, "VerglasPtInstance.emissive_metal offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, aabb_min_id) == 128u, "VerglasPtInstance.aabb_min_id offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstance, aabb_max_pad) == 144u, "VerglasPtInstance.aabb_max_pad offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtInstanceMeta) == 48u, "VerglasPtInstanceMeta must be 48 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstanceMeta, albedo_rough) == 0u, "VerglasPtInstanceMeta.albedo_rough offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstanceMeta, emissive_metal) == 16u, "VerglasPtInstanceMeta.emissive_metal offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstanceMeta, tri_base) == 32u, "VerglasPtInstanceMeta.tri_base offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstanceMeta, flags) == 36u, "VerglasPtInstanceMeta.flags offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstanceMeta, entity_tag) == 40u, "VerglasPtInstanceMeta.entity_tag offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtInstanceMeta, pad0) == 44u, "VerglasPtInstanceMeta.pad0 offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtSceneUbo) == 304u, "VerglasPtSceneUbo must be 304 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, inv_view_proj) == 0u, "VerglasPtSceneUbo.inv_view_proj offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, view_proj) == 64u, "VerglasPtSceneUbo.view_proj offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, cam_world_time) == 128u, "VerglasPtSceneUbo.cam_world_time offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, sun_dir_int) == 144u, "VerglasPtSceneUbo.sun_dir_int offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, sun_col_ang) == 160u, "VerglasPtSceneUbo.sun_col_ang offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, amb_col_fog) == 176u, "VerglasPtSceneUbo.amb_col_fog offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, fog_col_wet) == 192u, "VerglasPtSceneUbo.fog_col_wet offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, sky_zen_ambw) == 208u, "VerglasPtSceneUbo.sky_zen_ambw offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, sky_hor_fogs) == 224u, "VerglasPtSceneUbo.sky_hor_fogs offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, dims) == 240u, "VerglasPtSceneUbo.dims offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, counts) == 256u, "VerglasPtSceneUbo.counts offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, pt_cfg) == 272u, "VerglasPtSceneUbo.pt_cfg offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtSceneUbo, pt_flags) == 288u, "VerglasPtSceneUbo.pt_flags offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtProbe) == 64u, "VerglasPtProbe must be 64 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbe, sh_r) == 0u, "VerglasPtProbe.sh_r offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbe, sh_g) == 16u, "VerglasPtProbe.sh_g offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbe, sh_b) == 32u, "VerglasPtProbe.sh_b offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbe, meta) == 48u, "VerglasPtProbe.meta offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtProbeUbo) == 128u, "VerglasPtProbeUbo must be 128 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, c0_origin) == 0u, "VerglasPtProbeUbo.c0_origin offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, c1_origin) == 16u, "VerglasPtProbeUbo.c1_origin offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, c0_prev_origin) == 32u, "VerglasPtProbeUbo.c0_prev_origin offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, c1_prev_origin) == 48u, "VerglasPtProbeUbo.c1_prev_origin offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, grid_dims) == 64u, "VerglasPtProbeUbo.grid_dims offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, spacings) == 80u, "VerglasPtProbeUbo.spacings offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, slice_cfg) == 96u, "VerglasPtProbeUbo.slice_cfg offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtProbeUbo, hyst_cfg) == 112u, "VerglasPtProbeUbo.hyst_cfg offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtTemporalPush) == 48u, "VerglasPtTemporalPush must be 48 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, pt_w) == 0u, "VerglasPtTemporalPush.pt_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, pt_h) == 4u, "VerglasPtTemporalPush.pt_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, ren_w) == 8u, "VerglasPtTemporalPush.ren_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, ren_h) == 12u, "VerglasPtTemporalPush.ren_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, near_z) == 16u, "VerglasPtTemporalPush.near_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, far_z) == 20u, "VerglasPtTemporalPush.far_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, max_hist_frames) == 24u, "VerglasPtTemporalPush.max_hist_frames offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, reset_history) == 28u, "VerglasPtTemporalPush.reset_history offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, frame_index) == 32u, "VerglasPtTemporalPush.frame_index offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, pt_mode) == 36u, "VerglasPtTemporalPush.pt_mode offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, rt_flags) == 40u, "VerglasPtTemporalPush.rt_flags offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtTemporalPush, checkerboard) == 44u, "VerglasPtTemporalPush.checkerboard offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtAtrousPush) == 48u, "VerglasPtAtrousPush must be 48 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, pt_w) == 0u, "VerglasPtAtrousPush.pt_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, pt_h) == 4u, "VerglasPtAtrousPush.pt_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, ren_w) == 8u, "VerglasPtAtrousPush.ren_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, ren_h) == 12u, "VerglasPtAtrousPush.ren_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, step_size) == 16u, "VerglasPtAtrousPush.step_size offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, iter_index) == 20u, "VerglasPtAtrousPush.iter_index offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, near_z) == 24u, "VerglasPtAtrousPush.near_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, far_z) == 28u, "VerglasPtAtrousPush.far_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, phi_depth) == 32u, "VerglasPtAtrousPush.phi_depth offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, phi_normal) == 36u, "VerglasPtAtrousPush.phi_normal offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, phi_rough) == 40u, "VerglasPtAtrousPush.phi_rough offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtAtrousPush, rt_flags) == 44u, "VerglasPtAtrousPush.rt_flags offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtComposePush) == 48u, "VerglasPtComposePush must be 48 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, ren_w) == 0u, "VerglasPtComposePush.ren_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, ren_h) == 4u, "VerglasPtComposePush.ren_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, pt_w) == 8u, "VerglasPtComposePush.pt_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, pt_h) == 12u, "VerglasPtComposePush.pt_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, near_z) == 16u, "VerglasPtComposePush.near_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, far_z) == 20u, "VerglasPtComposePush.far_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, ibl_gain) == 24u, "VerglasPtComposePush.ibl_gain offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, pt_mode) == 28u, "VerglasPtComposePush.pt_mode offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, rain_wetness) == 32u, "VerglasPtComposePush.rain_wetness offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, dusk_fac) == 36u, "VerglasPtComposePush.dusk_fac offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, night_fac) == 40u, "VerglasPtComposePush.night_fac offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtComposePush, has_ibl) == 44u, "VerglasPtComposePush.has_ibl offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtQualityParams) == 28u, "VerglasPtQualityParams must be 28 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, mode) == 0u, "VerglasPtQualityParams.mode offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, spp) == 4u, "VerglasPtQualityParams.spp offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, max_bounces) == 8u, "VerglasPtQualityParams.max_bounces offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, full_res) == 12u, "VerglasPtQualityParams.full_res offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, checkerboard) == 13u, "VerglasPtQualityParams.checkerboard offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, pad0) == 14u, "VerglasPtQualityParams.pad0 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, pad1) == 15u, "VerglasPtQualityParams.pad1 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, atrous_iters) == 16u, "VerglasPtQualityParams.atrous_iters offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, max_hist_frames) == 20u, "VerglasPtQualityParams.max_hist_frames offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtQualityParams, sun_ang_rad) == 24u, "VerglasPtQualityParams.sun_ang_rad offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasRenderSettingsDecoded) == 36u, "VerglasRenderSettingsDecoded must be 36 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, scale_qual) == 0u, "VerglasRenderSettingsDecoded.scale_qual offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, aa_backend) == 4u, "VerglasRenderSettingsDecoded.aa_backend offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, gfx_preset) == 8u, "VerglasRenderSettingsDecoded.gfx_preset offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, rt_quality) == 12u, "VerglasRenderSettingsDecoded.rt_quality offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, rt_flags) == 16u, "VerglasRenderSettingsDecoded.rt_flags offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, sharpen_pct) == 20u, "VerglasRenderSettingsDecoded.sharpen_pct offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, drs_fps_code) == 24u, "VerglasRenderSettingsDecoded.drs_fps_code offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, drs_target_fps) == 28u, "VerglasRenderSettingsDecoded.drs_target_fps offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, drs_enabled) == 32u, "VerglasRenderSettingsDecoded.drs_enabled offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, rt_flags_explicit) == 33u, "VerglasRenderSettingsDecoded.rt_flags_explicit offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, pad0) == 34u, "VerglasRenderSettingsDecoded.pad0 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasRenderSettingsDecoded, pad1) == 35u, "VerglasRenderSettingsDecoded.pad1 offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtPrimInfo) == 40u, "VerglasPtPrimInfo must be 40 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, bmin_x) == 0u, "VerglasPtPrimInfo.bmin_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, bmin_y) == 4u, "VerglasPtPrimInfo.bmin_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, bmin_z) == 8u, "VerglasPtPrimInfo.bmin_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, cx) == 12u, "VerglasPtPrimInfo.cx offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, bmax_x) == 16u, "VerglasPtPrimInfo.bmax_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, bmax_y) == 20u, "VerglasPtPrimInfo.bmax_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, bmax_z) == 24u, "VerglasPtPrimInfo.bmax_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, cy) == 28u, "VerglasPtPrimInfo.cy offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, cz) == 32u, "VerglasPtPrimInfo.cz offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtPrimInfo, orig_idx) == 36u, "VerglasPtPrimInfo.orig_idx offset");

VERGLAS_STATIC_ASSERT(sizeof(VerglasPtHitCpu) == 28u, "VerglasPtHitCpu must be 28 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, inst_idx) == 0u, "VerglasPtHitCpu.inst_idx offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, tri_idx) == 4u, "VerglasPtHitCpu.tri_idx offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, t) == 8u, "VerglasPtHitCpu.t offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, nx) == 12u, "VerglasPtHitCpu.nx offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, ny) == 16u, "VerglasPtHitCpu.ny offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, nz) == 20u, "VerglasPtHitCpu.nz offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, hit) == 24u, "VerglasPtHitCpu.hit offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, pad0) == 25u, "VerglasPtHitCpu.pad0 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, pad1) == 26u, "VerglasPtHitCpu.pad1 offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasPtHitCpu, pad2) == 27u, "VerglasPtHitCpu.pad2 offset");

uint32_t verglas_pt_flag_double_sided(void);
uint32_t verglas_pt_flag_cast_shadow(void);
uint32_t verglas_pt_flag_emissive(void);
uint32_t verglas_pt_rt_shadows(void);
uint32_t verglas_pt_rt_reflections(void);
uint32_t verglas_pt_rt_gi(void);
uint32_t verglas_pt_rt_all(void);
uint32_t verglas_pt_probe_count(void);
float verglas_pt_probe_c0_spacing(void);
float verglas_pt_probe_c1_spacing(void);

VerglasPtQualityParams verglas_pt_quality_params(uint32_t pt_mode);
uint32_t verglas_pt_drs_target_fps_for_code(uint32_t code);
uint32_t verglas_pt_pack_render_settings(
  uint32_t scale_qual,
  uint32_t aa_backend,
  uint32_t sharpen_pct,
  uint32_t drs_enabled,
  uint32_t drs_fps_code,
  uint32_t gfx_preset,
  uint32_t rt_quality,
  uint32_t rt_flags,
  uint32_t rt_explicit
);
VerglasRenderSettingsDecoded verglas_pt_decode_render_settings(uint32_t reserved);
float verglas_pt_u32_to_f32_bits(uint32_t u);
uint32_t verglas_pt_f32_to_u32_bits(float f);
void verglas_pt_r2_sample(uint32_t index, float *out_x, float *out_y);

uint32_t verglas_pt_build_blas(
  const uint8_t *verts_bytes,
  uint32_t vert_count,
  uintptr_t vert_stride,
  const uint32_t *indices,
  uint32_t index_count,
  VerglasPtBvhNode *out_nodes,
  uint32_t max_nodes,
  VerglasPtTri *out_tris,
  uint32_t max_tris,
  uint32_t *out_tri_count,
  VerglasPtPrimInfo *scratch_prims,
  VerglasPtTri *scratch_tris
);
uint32_t verglas_pt_build_tlas(
  const VerglasPtInstance *in_insts,
  uint32_t inst_count,
  VerglasPtBvhNode *out_nodes,
  uint32_t max_nodes,
  VerglasPtInstance *out_insts,
  VerglasPtPrimInfo *scratch_prims
);
uint32_t verglas_pt_fill_instance_xform(
  const float *model_m,
  float lmin_x, float lmin_y, float lmin_z,
  float lmax_x, float lmax_y, float lmax_z,
  VerglasPtInstance *dst
);
VerglasPtHitCpu verglas_pt_trace_tlas_cpu(
  float ox, float oy, float oz,
  float dx, float dy, float dz,
  float tmin, float tmax_in,
  const VerglasPtBvhNode *tlas_nodes,
  uint32_t tlas_node_cnt,
  const VerglasPtInstance *tlas_insts,
  const VerglasPtBvhNode *blas_nodes,
  const VerglasPtTri *blas_tris,
  uint32_t any_hit
);
VerglasPtHitCpu verglas_pt_trace_tlas_cpu_ex(
  float ox, float oy, float oz,
  float dx, float dy, float dz,
  float tmin, float tmax_in,
  const VerglasPtBvhNode *tlas_nodes,
  uint32_t tlas_node_cnt,
  const VerglasPtInstance *tlas_insts,
  const VerglasPtBvhNode *blas_nodes,
  uint32_t blas_node_cnt,
  const VerglasPtTri *blas_tris,
  uint32_t blas_tri_cnt,
  uint32_t any_hit
);

uint32_t verglas_pt_probe_toroidal_idx(uint32_t cascade, int32_t gx, int32_t gy, int32_t gz);
void verglas_pt_probe_snap_origin(float cam_x, float cam_y, float cam_z, float spacing, int32_t *out_origin);
uint32_t verglas_pt_update_probe_cascades(
  float cam_x, float cam_y, float cam_z,
  int32_t *io_c0_origin,
  int32_t *io_c1_origin,
  int32_t *out_c0_prev,
  int32_t *out_c1_prev,
  uint32_t reset_all
);
void verglas_pt_sh_accum_dir(
  VerglasPtProbe *probe,
  float dx, float dy, float dz,
  float rad_r, float rad_g, float rad_b,
  float solid_angle_w
);
void verglas_pt_sh_eval_irradiance(
  const VerglasPtProbe *probe,
  float nx, float ny, float nz,
  float *out_rgb
);

/* ---------------------------------------------------------------------------
 * Verglas Denoiser: Half-Resolution Temporal Specular/SSR & Volumetric ABI
 * (compiled from src/verglas_denoise.v into verglas_denoise.o)
 * --------------------------------------------------------------------------- */

typedef struct VerglasDenoisePush {
  uint32_t signal_w;
  uint32_t signal_h;
  uint32_t full_w;
  uint32_t full_h;
  float motion_scale_x;
  float motion_scale_y;
  uint32_t mode;
  uint32_t flags;
  uint32_t frame_index;
  float near_plane;
  float far_plane;
  float pre_exposure;
  float prev_pre_exposure;
  float depth_reject_rel;
  float normal_reject_pow;
  float max_hist_weight;
  float spatial_sigma_z;
  float spatial_sigma_n;
  float variance_gamma;
  float pan_reject_scale;
} VerglasDenoisePush;

VERGLAS_STATIC_ASSERT(sizeof(VerglasDenoisePush) == 80u, "VerglasDenoisePush must be 80 bytes");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, signal_w) == 0u, "VerglasDenoisePush.signal_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, signal_h) == 4u, "VerglasDenoisePush.signal_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, full_w) == 8u, "VerglasDenoisePush.full_w offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, full_h) == 12u, "VerglasDenoisePush.full_h offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, motion_scale_x) == 16u, "VerglasDenoisePush.motion_scale_x offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, motion_scale_y) == 20u, "VerglasDenoisePush.motion_scale_y offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, mode) == 24u, "VerglasDenoisePush.mode offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, flags) == 28u, "VerglasDenoisePush.flags offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, frame_index) == 32u, "VerglasDenoisePush.frame_index offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, near_plane) == 36u, "VerglasDenoisePush.near_plane offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, far_plane) == 40u, "VerglasDenoisePush.far_plane offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, pre_exposure) == 44u, "VerglasDenoisePush.pre_exposure offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, prev_pre_exposure) == 48u, "VerglasDenoisePush.prev_pre_exposure offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, depth_reject_rel) == 52u, "VerglasDenoisePush.depth_reject_rel offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, normal_reject_pow) == 56u, "VerglasDenoisePush.normal_reject_pow offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, max_hist_weight) == 60u, "VerglasDenoisePush.max_hist_weight offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, spatial_sigma_z) == 64u, "VerglasDenoisePush.spatial_sigma_z offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, spatial_sigma_n) == 68u, "VerglasDenoisePush.spatial_sigma_n offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, variance_gamma) == 72u, "VerglasDenoisePush.variance_gamma offset");
VERGLAS_STATIC_ASSERT(offsetof(VerglasDenoisePush, pan_reject_scale) == 76u, "VerglasDenoisePush.pan_reject_scale offset");

uint32_t vdn_workgroup_size(void);
uint32_t vdn_push_bytes(void);
uint32_t vdn_descriptor_count(void);
uint32_t vdn_mode_specular(void);
uint32_t vdn_mode_volumetric(void);
uint32_t vdn_flag_reset_history(void);
uint32_t vdn_flag_reversed_z(void);
uint32_t vdn_flag_disable_perceptual(void);
uint32_t vdn_flag_disable_spatial(void);
uint32_t vdn_bind_curr_signal(void);
uint32_t vdn_bind_curr_depth(void);
uint32_t vdn_bind_prev_depth(void);
uint32_t vdn_bind_motion_vec(void);
uint32_t vdn_bind_normal_roughness(void);
uint32_t vdn_bind_prev_normal_roughness(void);
uint32_t vdn_bind_history_signal(void);
uint32_t vdn_bind_history_meta(void);
uint32_t vdn_bind_out_signal(void);
uint32_t vdn_bind_out_meta(void);
float vdn_spatial_disocc_threshold(void);

bool vdn_is_finite(float x);
float vdn_sanitize_f32(float x);
float vdn_clamp(float x, float lo, float hi);
float vdn_max_f32(float a, float b);
float vdn_min_f32(float a, float b);
float vdn_abs_f32(float x);
float vdn_mix(float a, float b, float t);
float vdn_sanitize_hdr(float x);
float vdn_safe_smoothstep(float e0, float e1, float x);
float vdn_sqrt_pos(float x);
float vdn_ln_unit(float x);
float vdn_exp_neg(float y_in);
float vdn_pow_unit(float base_v, float exp_v);

float vdn_linearize_depth(float raw_depth, float near_plane, float far_plane, bool reversed_z);
float vdn_roughness_hist_cap(float roughness, float max_cap);
float vdn_depth_disocc_factor(float curr_lin, float prev_lin, float depth_reject_rel);
float vdn_disocc_weight(
  float curr_raw_depth,
  float prev_raw_depth,
  float near_plane,
  float far_plane,
  bool reversed_z,
  float depth_reject_rel,
  float curr_nx, float curr_ny, float curr_nz,
  float prev_nx, float prev_ny, float prev_nz,
  float normal_reject_pow,
  float curr_roughness,
  float prev_roughness,
  bool in_bounds,
  bool reset_history
);
float vdn_specular_hist_weight(
  float roughness,
  float prev_age,
  float disocc,
  float vel_px,
  float pan_reject_scale,
  float max_cap
);
float vdn_volumetric_hist_weight(
  float prev_age,
  float disocc,
  float vel_px,
  float pan_reject_scale,
  float max_cap,
  float luma_diff
);
bool vdn_should_run_spatial(float disocc, bool disable_spatial);
uint32_t vdn_pack_flags(
  bool reset_history,
  bool reversed_z,
  bool disable_perceptual,
  bool disable_spatial
);
uint32_t vdn_dispatch_groups(uint32_t dim);

VerglasDenoisePush vdn_build_specular_push(
  uint32_t signal_w,
  uint32_t signal_h,
  uint32_t full_w,
  uint32_t full_h,
  float motion_scale_x,
  float motion_scale_y,
  float near_plane,
  float far_plane,
  float pre_exposure,
  float prev_pre_exposure,
  uint32_t frame_index,
  bool reset_history,
  bool reversed_z,
  bool disable_perceptual,
  bool disable_spatial
);
VerglasDenoisePush vdn_build_volumetric_push(
  uint32_t signal_w,
  uint32_t signal_h,
  uint32_t full_w,
  uint32_t full_h,
  float motion_scale_x,
  float motion_scale_y,
  float near_plane,
  float far_plane,
  float pre_exposure,
  float prev_pre_exposure,
  uint32_t frame_index,
  bool reset_history,
  bool reversed_z,
  bool disable_perceptual,
  bool disable_spatial
);

#ifdef __cplusplus
}
#endif

#endif /* VERGLAS_H */
