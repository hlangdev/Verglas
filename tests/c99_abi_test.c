/* SPDX-License-Identifier: Apache-2.0
 * Copyright 2026 The H Project Contributors
 *
 * Comprehensive C99 ABI, edge-case, and BVH/TLAS round-trip test suite
 * linked directly against build/verglas.o.
 */

#include "verglas.h"

#include <float.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int g_failures = 0;

#define CHECK(cond)                                                          \
  do {                                                                       \
    if (!(cond)) {                                                           \
      fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond);        \
      g_failures++;                                                          \
    }                                                                        \
  } while (0)

static int approx_f32(float a, float b, float eps) {
  return isfinite(a) && isfinite(b) && fabsf(a - b) <= eps;
}

static void make_identity_mat4(VerglasMat4 *m) {
  memset(m, 0, sizeof(*m));
  m->m[0] = 1.0f;
  m->m[5] = 1.0f;
  m->m[10] = 1.0f;
  m->m[15] = 1.0f;
}

static void make_trs_mat(float out[16], float tx, float ty, float tz,
                         float sx, float sy, float sz, int rot_y_45) {
  const float c = rot_y_45 ? 0.70710678f : 1.0f;
  const float s = rot_y_45 ? 0.70710678f : 0.0f;
  out[0] = c * sx;
  out[1] = 0.0f;
  out[2] = -s * sx;
  out[3] = 0.0f;
  out[4] = 0.0f;
  out[5] = sy;
  out[6] = 0.0f;
  out[7] = 0.0f;
  out[8] = s * sz;
  out[9] = 0.0f;
  out[10] = c * sz;
  out[11] = 0.0f;
  out[12] = tx;
  out[13] = ty;
  out[14] = tz;
  out[15] = 1.0f;
}

static void test_core_presets_and_jitter(float nan32, float pinf32, float ninf32) {
  CHECK(verglas_abi_version() == VERGLAS_ABI_VERSION);
  CHECK(approx_f32(verglas_quality_scale_factor(VERGLAS_QUALITY_NATIVE_AA), 1.0f, 1e-5f));
  CHECK(approx_f32(verglas_quality_scale_factor(VERGLAS_QUALITY_ULTRA_QUALITY), 1.3f, 1e-5f));
  CHECK(approx_f32(verglas_quality_scale_factor(VERGLAS_QUALITY_QUALITY), 1.5f, 1e-5f));
  CHECK(approx_f32(verglas_quality_scale_factor(VERGLAS_QUALITY_BALANCED), 1.7f, 1e-5f));
  CHECK(approx_f32(verglas_quality_scale_factor(VERGLAS_QUALITY_PERFORMANCE), 2.0f, 1e-5f));
  CHECK(approx_f32(verglas_quality_scale_factor(VERGLAS_QUALITY_ULTRA_PERFORMANCE), 3.0f, 1e-5f));
  CHECK(approx_f32(verglas_quality_scale_factor(UINT32_MAX), 1.0f, 1e-5f));

  VerglasExtent e1080 = verglas_scaled_extent(1920u, 1080u, VERGLAS_QUALITY_QUALITY);
  CHECK(e1080.width == 1280u && e1080.height == 720u);

  /* Zero, tiny, and UINT32_MAX dimensions must clamp safely without wrapping. */
  VerglasExtent e0 = verglas_scaled_extent(0u, 0u, VERGLAS_QUALITY_PERFORMANCE);
  CHECK(e0.width == 64u && e0.height == 64u);

  VerglasExtent etiny = verglas_scaled_extent(1u, 63u, VERGLAS_QUALITY_NATIVE_AA);
  CHECK(etiny.width == 64u && etiny.height == 64u);

  VerglasExtent emax = verglas_scaled_extent(UINT32_MAX, UINT32_MAX, VERGLAS_QUALITY_NATIVE_AA);
  CHECK(emax.width == (UINT32_MAX & ~1u) && emax.height == (UINT32_MAX & ~1u));

  /* Halton edge cases: base 0, base 1, index 0, index UINT32_MAX */
  CHECK(verglas_halton(5u, 0u) == 0.0f);
  CHECK(verglas_halton(5u, 1u) == 0.0f);
  CHECK(verglas_halton(0u, 2u) == 0.0f);
  float hmax = verglas_halton(UINT32_MAX, 2u);
  CHECK(isfinite(hmax) && hmax >= 0.0f && hmax <= 1.0f);

  /* Jitter phase counts & NULL out-pointer safety */
  CHECK(verglas_jitter_phase_count(0u, 0u) == 8u);
  CHECK(verglas_jitter_phase_count(0u, 1920u) == 8u);
  CHECK(verglas_jitter_phase_count(1920u, 0u) == 8u);
  CHECK(verglas_jitter_phase_count(1u, 1000000u) == 128u);
  uint32_t ph_max = verglas_jitter_phase_count(1u, UINT32_MAX);
  CHECK(ph_max >= 8u && ph_max <= 128u);
  CHECK(verglas_jitter_phase_count(UINT32_MAX, 1u) == 8u);

  float jx = 99.0f;
  float jy = 99.0f;
  CHECK(verglas_jitter_offset_scaled(UINT32_MAX, 0u, 0u, 0u, 0u, NULL, NULL) == 8u);
  CHECK(verglas_jitter_offset_scaled(3u, 1280u, 720u, 1920u, 1080u, &jx, NULL) == 18u);
  CHECK(isfinite(jx) && jx >= -0.5f && jx <= 0.5f);
  CHECK(verglas_jitter_offset(UINT32_MAX, 1920u, 1080u, NULL, &jy) == 8u);
  CHECK(isfinite(jy) && jy >= -0.5f && jy <= 0.5f);

  VerglasVec2 jndc0 = verglas_jitter_ndc(0u, 0u, 0u, 1920u, 1080u);
  CHECK(jndc0.x == 0.0f && jndc0.y == 0.0f);
  VerglasVec2 jndc = verglas_jitter_ndc(UINT32_MAX, 1280u, 720u, 1920u, 1080u);
  CHECK(isfinite(jndc.x) && isfinite(jndc.y));

  /* Matrix jitter NULL / non-finite / zero-dim guards and valid transform */
  verglas_apply_jitter_mat4_ndc(NULL, 0.1f, -0.1f);
  verglas_apply_jitter_mat4(NULL, 0.25f, -0.25f, 1280u, 720u);

  VerglasMat4 proj;
  make_identity_mat4(&proj);
  verglas_apply_jitter_mat4_ndc(&proj, nan32, 0.1f);
  verglas_apply_jitter_mat4_ndc(&proj, 0.1f, pinf32);
  verglas_apply_jitter_mat4_ndc(&proj, ninf32, 0.1f);
  verglas_apply_jitter_mat4(&proj, 0.5f, 0.5f, 0u, 720u);
  verglas_apply_jitter_mat4(&proj, 0.5f, 0.5f, 1280u, 0u);
  CHECK(proj.m[12] == 0.0f && proj.m[13] == 0.0f);

  verglas_apply_jitter_mat4_ndc(&proj, 0.02f, -0.03f);
  CHECK(approx_f32(proj.m[12], 0.02f, 1e-6f));
  CHECK(approx_f32(proj.m[13], -0.03f, 1e-6f));

  /* Sharpening helpers */
  CHECK(approx_f32(verglas_sharpen_peak_limit(), 1.15f, 1e-5f));
  CHECK(verglas_sharpen_gain(nan32) == 0.0f);
  CHECK(verglas_sharpen_gain(pinf32) == 0.0f);
  CHECK(verglas_sharpen_gain(ninf32) == 0.0f);
  CHECK(verglas_sharpen_gain(-1.0f) == 0.0f);
  CHECK(approx_f32(verglas_sharpen_gain(2.0f), 1.15f, 1e-5f));
  CHECK(verglas_sharpen_gain_from_percent(nan32) == 0.0f);
  CHECK(approx_f32(verglas_sharpen_gain_from_percent(50.0f), 0.575f, 1e-4f));
}

static void test_core_reprojection_clamp_and_fg(float nan32, float pinf32, float ninf32) {
  /* Depth linearization edge cases */
  CHECK(verglas_linearize_depth(nan32, 0.1f, 1000.0f, 0u) == 0.0f);
  CHECK(verglas_linearize_depth(0.5f, nan32, 1000.0f, 0u) == 0.0f);
  CHECK(verglas_linearize_depth(0.5f, 0.1f, pinf32, 0u) == 0.0f);
  CHECK(verglas_linearize_depth(0.5f, 0.0f, 1000.0f, 0u) == 0.0f);
  CHECK(verglas_linearize_depth(0.5f, 10.0f, 5.0f, 0u) == 0.0f);
  CHECK(approx_f32(verglas_linearize_depth(0.0f, 0.1f, 1000.0f, 0u), 0.1f, 1e-4f));
  CHECK(approx_f32(verglas_linearize_depth(1.0f, 0.1f, 1000.0f, 0u), 1000.0f, 1e-2f));
  CHECK(approx_f32(verglas_linearize_depth(1.0f, 0.1f, 1000.0f, UINT32_MAX), 0.1f, 1e-4f));
  float huge_lin = verglas_linearize_depth(0.5f, 1.0e20f, 1.0e30f, 0u);
  CHECK(isfinite(huge_lin) && huge_lin > 0.0f);

  /* Depth confidence */
  CHECK(verglas_depth_delta_confidence(nan32, 1.0f, 0.05f) == 0.0f);
  CHECK(verglas_depth_delta_confidence(1.0f, ninf32, 0.05f) == 0.0f);
  CHECK(verglas_depth_delta_confidence(0.0f, 1.0f, 0.05f) == 0.0f);
  CHECK(approx_f32(verglas_depth_delta_confidence(10.0f, 10.0f, 0.0f), 1.0f, 1e-5f));
  CHECK(verglas_depth_delta_confidence(10.0f, 50.0f, 0.05f) == 0.0f);

  /* Reproject UV & Unproject Reproject */
  VerglasReprojectResult r_ok = verglas_reproject_uv(0.5f, 0.5f, 0.05f, -0.05f, 1.0f, 1.0f, 0.5f, 0.5f);
  CHECK(r_ok.valid == 1u);
  CHECK(approx_f32(r_ok.prev_uv_x, 0.55f, 1e-5f));
  CHECK(approx_f32(r_ok.prev_uv_y, 0.45f, 1e-5f));

  VerglasReprojectResult r_nan = verglas_reproject_uv(0.5f, 0.5f, nan32, 0.0f, 1.0f, 1.0f, 0.5f, 0.5f);
  CHECK(r_nan.valid == 0u);
  VerglasReprojectResult r_oob = verglas_reproject_uv(0.5f, 0.5f, 2.0f, 0.0f, 1.0f, 1.0f, 0.5f, 0.5f);
  CHECK(r_oob.valid == 0u);

  VerglasReprojectResult u_null = verglas_unproject_reproject(0.5f, 0.5f, 0.5f, NULL, NULL);
  CHECK(u_null.valid == 0u);

  VerglasMat4 id;
  make_identity_mat4(&id);
  VerglasReprojectResult u_id = verglas_unproject_reproject(0.25f, 0.75f, 0.5f, &id, &id);
  CHECK(u_id.valid == 1u);
  CHECK(approx_f32(u_id.prev_uv_x, 0.25f, 1e-5f));
  CHECK(approx_f32(u_id.prev_uv_y, 0.75f, 1e-5f));
  CHECK(approx_f32(u_id.velocity_x, 0.0f, 1e-5f));

  VerglasMat4 zero_m;
  memset(&zero_m, 0, sizeof(zero_m));
  CHECK(verglas_unproject_reproject(0.5f, 0.5f, 0.5f, &zero_m, &id).valid == 0u);

  /* YCoCg round-trip & temporal clamp edge cases */
  VerglasVec3 ycc = verglas_rgb_to_ycocg(0.8f, 0.3f, 0.1f);
  VerglasVec3 rgb = verglas_ycocg_to_rgb(ycc.x, ycc.y, ycc.z);
  CHECK(approx_f32(rgb.x, 0.8f, 1e-4f));
  CHECK(approx_f32(rgb.y, 0.3f, 1e-4f));
  CHECK(approx_f32(rgb.z, 0.1f, 1e-4f));

  VerglasColorClampResult c_null = verglas_temporal_clamp_ycocg(0.5f, 0.5f, 0.5f, NULL, 0u, 1.0f, 5.0f, 5.0f, 0.0f, 0.0f);
  CHECK(c_null.blend_weight == 0.0f && c_null.disoccluded == 0u);

  float bad_samples[9] = {0.4f, 0.5f, 0.6f, nan32, pinf32, ninf32, FLT_MAX, FLT_MAX, FLT_MAX};
  VerglasColorClampResult c_bad = verglas_temporal_clamp_ycocg(nan32, pinf32, ninf32, bad_samples, 3u, 1.25f, 10.0f, 10.0f, 0.1f, 0.5f);
  CHECK(isfinite(c_bad.r) && isfinite(c_bad.g) && isfinite(c_bad.b));
  CHECK(c_bad.r >= 0.0f && c_bad.g >= 0.0f && c_bad.b >= 0.0f);
  CHECK(isfinite(c_bad.blend_weight));

  float clean_samples[9] = {0.2f, 0.4f, 0.6f, 0.25f, 0.45f, 0.65f, 0.15f, 0.35f, 0.55f};
  VerglasColorClampResult c_dis = verglas_temporal_clamp_ycocg(0.9f, 0.9f, 0.9f, clean_samples, 3u, 1.0f, 2.0f, 20.0f, 0.0f, 0.0f);
  CHECK(c_dis.disoccluded == 1u);
  CHECK(approx_f32(c_dis.blend_weight, 1.0f, 1e-5f));

  /* Scene cut & FrameGen state machine */
  CHECK(verglas_detect_scene_cut(nan32, 0.5f, 0.0f, 0.4f, 0.3f) == 1u);
  CHECK(verglas_detect_scene_cut(0.5f, pinf32, 0.0f, 0.4f, 0.3f) == 1u);
  CHECK(verglas_detect_scene_cut(0.5f, 0.51f, 0.02f, 0.4f, 0.3f) == 0u);
  CHECK(verglas_detect_scene_cut(0.1f, 0.9f, 0.02f, 0.4f, 0.3f) == 1u);

  verglas_fg_init(NULL, 1u, 0.35f, 0.25f);
  verglas_fg_set_enabled(NULL, 1u);
  verglas_fg_force_reset(NULL);
  CHECK(verglas_fg_step(NULL, 0.5f, 0.05f, 8.33f, 0.9f) == VERGLAS_FG_STATE_DISABLED);

  VerglasFrameGenContext fg;
  verglas_fg_init(&fg, 1u, nan32, ninf32);
  CHECK(fg.enabled == 1u && isfinite(fg.cut_threshold_luma) && isfinite(fg.cut_threshold_motion));
  CHECK(verglas_fg_step(&fg, 0.5f, 0.05f, 8.33f, 0.9f) == VERGLAS_FG_STATE_READY);
  CHECK(verglas_fg_step(&fg, 0.5f, 0.05f, 8.33f, 0.9f) == VERGLAS_FG_STATE_INTERPOLATED);
  CHECK(verglas_fg_step(&fg, nan32, 0.05f, nan32, pinf32) == VERGLAS_FG_STATE_RESET_ON_CUT);
  CHECK(isfinite(fg.pacing_interval_ms));
  verglas_fg_force_reset(&fg);
  CHECK(fg.state == VERGLAS_FG_STATE_RESET_ON_CUT);
  verglas_fg_set_enabled(&fg, 0u);
  CHECK(verglas_fg_step(&fg, 0.5f, 0.05f, 8.33f, 0.9f) == VERGLAS_FG_STATE_DISABLED);

  /* Temporal stability helpers & push builders */
  CHECK(approx_f32(verglas_pre_exposure_ratio(nan32, 0.0f), 1.0f, 1e-5f));
  CHECK(approx_f32(verglas_pre_exposure_ratio(1000.0f, 1.0f), 16.0f, 1e-5f));
  CHECK(approx_f32(verglas_karis_weight(nan32, pinf32, ninf32), 1.0f, 1e-5f));
  CHECK(verglas_velocity_factor_weight(nan32, 0.5f, 0.2f) == 0.0f);
  CHECK(verglas_disocclusion_accum(nan32, 0.15f, 0.9f) == 0.0f);
  CHECK(verglas_disocclusion_accum(0.25f, 0.15f, 0.9f) == 0.0f);
  CHECK(approx_f32(verglas_disocclusion_accum(0.01f, 0.15f, 0.9f), 0.9f, 1e-5f));

  VerglasPushConstants pc = verglas_build_temporal_push_ex(
    0u, 0u, 0u, 0u, UINT32_MAX, nan32, 8.33f, UINT32_MAX, 0.1f, 1000.0f,
    nan32, ninf32, pinf32, nan32
  );
  CHECK(pc.sharpen_attenuation == 0.0f);
  CHECK(approx_f32(pc.pre_exposure, 1.0f, 1e-5f));
  CHECK(approx_f32(pc.prev_pre_exposure, 1.0f, 1e-5f));
  CHECK(approx_f32(pc.velocity_factor, 0.5f, 1e-5f));
  CHECK(approx_f32(pc.min_disocc_accum, 0.15f, 1e-5f));

  VerglasPushConstants pc2 = verglas_build_push_constants(
    1280u, 720u, 1920u, 1080u, 7u, 0.5f, 8.33f, 2u, 0.1f, 1000.0f
  );
  CHECK(pc2.reset_history == 1u && pc2.frame_index == 7u);
}

static void test_fast_rt_bvh_tlas_and_probes(float nan32, float pinf32, float ninf32) {
  /* Constants, presets, render-settings codec, R2 */
  CHECK(verglas_pt_rt_all() == (verglas_pt_rt_shadows() | verglas_pt_rt_reflections() | verglas_pt_rt_gi()));
  CHECK(verglas_pt_probe_count() == 20480u);
  CHECK(approx_f32(verglas_pt_probe_c0_spacing(), 2.25f, 1e-4f));
  CHECK(approx_f32(verglas_pt_probe_c1_spacing(), 6.75f, 1e-4f));

  VerglasPtQualityParams qmax = verglas_pt_quality_params(UINT32_MAX);
  CHECK(qmax.mode == 4u && qmax.full_res == 1u && qmax.checkerboard == 0u);
  CHECK(verglas_pt_drs_target_fps_for_code(5u) == 120u);
  CHECK(verglas_pt_drs_target_fps_for_code(UINT32_MAX) == 60u);

  uint32_t packed = verglas_pt_pack_render_settings(
    UINT32_MAX, 3u, UINT32_MAX, 1u, UINT32_MAX, UINT32_MAX, UINT32_MAX, UINT32_MAX, 1u
  );
  VerglasRenderSettingsDecoded dec = verglas_pt_decode_render_settings(packed);
  CHECK(dec.scale_qual == 5u && dec.sharpen_pct == 100u && dec.gfx_preset == 4u);
  CHECK(dec.rt_quality == 4u && dec.rt_flags == verglas_pt_rt_all() && dec.rt_flags_explicit == 1u);

  float r2x = -1.0f, r2y = -1.0f;
  verglas_pt_r2_sample(UINT32_MAX, &r2x, &r2y);
  CHECK(isfinite(r2x) && r2x >= 0.0f && r2x < 1.0f);
  CHECK(isfinite(r2y) && r2y >= 0.0f && r2y < 1.0f);
  verglas_pt_r2_sample(0u, NULL, NULL);

  /* Null / degenerate / NaN BVH & TLAS guards */
  CHECK(verglas_pt_build_blas(NULL, 0u, 12u, NULL, 0u, NULL, 0u, NULL, 0u, NULL, NULL, NULL) == 0u);
  CHECK(verglas_pt_build_tlas(NULL, 0u, NULL, 0u, NULL, NULL) == 0u);
  CHECK(verglas_pt_fill_instance_xform(NULL, 0.0f, 0.0f, 0.0f, 1.0f, 1.0f, 1.0f, NULL) == 0u);

  /* Full cube BLAS + 2-instance TLAS + CPU trace round-trip */
  static const float cube_verts[24] = {
    -0.5f, -0.5f, -0.5f,  0.5f, -0.5f, -0.5f,  0.5f,  0.5f, -0.5f, -0.5f,  0.5f, -0.5f,
    -0.5f, -0.5f,  0.5f,  0.5f, -0.5f,  0.5f,  0.5f,  0.5f,  0.5f, -0.5f,  0.5f,  0.5f
  };
  static const uint32_t cube_indices[36] = {
    4u, 5u, 6u, 4u, 6u, 7u, 1u, 0u, 3u, 1u, 3u, 2u,
    5u, 1u, 2u, 5u, 2u, 6u, 0u, 4u, 7u, 0u, 7u, 3u,
    7u, 6u, 2u, 7u, 2u, 3u, 0u, 1u, 5u, 0u, 5u, 4u
  };

  VerglasPtBvhNode blas_nodes[32];
  VerglasPtTri blas_tris[16];
  VerglasPtPrimInfo scratch_prims[16];
  VerglasPtTri scratch_tris[16];
  uint32_t built_tris = 0u;

  uint32_t bn = verglas_pt_build_blas(
    (const uint8_t *)cube_verts, 8u, 12u,
    cube_indices, 36u,
    blas_nodes, 32u,
    blas_tris, 16u,
    &built_tris,
    scratch_prims, scratch_tris
  );
  CHECK(bn >= 3u && built_tris == 12u);

  /* Invalid stride and singular/NaN transform must fail cleanly */
  CHECK(verglas_pt_build_blas((const uint8_t *)cube_verts, 8u, 8u, cube_indices, 36u,
                              blas_nodes, 32u, blas_tris, 16u, &built_tris, NULL, NULL) == 0u);
  CHECK(built_tris == 0u);

  VerglasPtInstance in_insts[2];
  VerglasPtInstance out_insts[2];
  VerglasPtBvhNode tlas_nodes[16];
  memset(in_insts, 0, sizeof(in_insts));

  float singular[16];
  memset(singular, 0, sizeof(singular));
  singular[15] = 1.0f;
  CHECK(verglas_pt_fill_instance_xform(singular, -0.5f, -0.5f, -0.5f, 0.5f, 0.5f, 0.5f, &in_insts[0]) == 0u);

  float m0[16], m1[16];
  make_trs_mat(m0, 0.0f, 0.0f, -4.0f, 1.0f, 1.0f, 1.0f, 0);
  CHECK(verglas_pt_fill_instance_xform(m0, -0.5f, -0.5f, -0.5f, 0.5f, 0.5f, 0.5f, &in_insts[0]) == 1u);
  in_insts[0].nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_cast_shadow());
  in_insts[0].aabb_min_id[3] = verglas_pt_u32_to_f32_bits(101u);

  make_trs_mat(m1, 5.0f, 0.0f, -4.0f, 1.0f, 2.0f, 1.0f, 1);
  CHECK(verglas_pt_fill_instance_xform(m1, -0.5f, -0.5f, -0.5f, 0.5f, 0.5f, 0.5f, &in_insts[1]) == 1u);
  in_insts[1].nrm_r2[3] = verglas_pt_u32_to_f32_bits(0u);
  in_insts[1].aabb_min_id[3] = verglas_pt_u32_to_f32_bits(202u);

  uint32_t tn = verglas_pt_build_tlas(in_insts, 2u, tlas_nodes, 16u, out_insts, scratch_prims);
  CHECK(tn >= 1u);

  /* Primary ray hits cube 0 at z = -3.5 with normal (0, 0, +1) */
  VerglasPtHitCpu h0 = verglas_pt_trace_tlas_cpu(
    0.0f, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 0.001f, 100.0f,
    tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 0u
  );
  CHECK(h0.hit == 1u);
  CHECK(approx_f32(h0.t, 3.5f, 0.002f));
  CHECK(approx_f32(h0.nz, 1.0f, 0.01f));
  CHECK(verglas_pt_f32_to_u32_bits(out_insts[h0.inst_idx].aabb_min_id[3]) == 101u);

  /* Primary ray hits rotated cube 1 at x = 5, z ~= -3.2929 */
  VerglasPtHitCpu h1 = verglas_pt_trace_tlas_cpu(
    5.0f, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 0.001f, 100.0f,
    tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 0u
  );
  CHECK(h1.hit == 1u);
  CHECK(approx_f32(h1.t, 3.2929f, 0.01f));
  CHECK(verglas_pt_f32_to_u32_bits(out_insts[h1.inst_idx].aabb_min_id[3]) == 202u);

  /* Shadow ray (any_hit=1) skips cube 1 (no cast_shadow flag) and hits cube 0 */
  VerglasPtHitCpu hs1 = verglas_pt_trace_tlas_cpu(
    5.0f, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 0.001f, 100.0f,
    tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 1u
  );
  CHECK(hs1.hit == 0u);
  VerglasPtHitCpu hs0 = verglas_pt_trace_tlas_cpu(
    0.0f, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 0.001f, 100.0f,
    tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 1u
  );
  CHECK(hs0.hit == 1u);

  /* Ray edge cases: NULL pointers, NaN/Inf ray, zero dir, inverted tmin/tmax */
  CHECK(verglas_pt_trace_tlas_cpu(0.0f, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 0.001f, 100.0f,
                                  NULL, tn, out_insts, blas_nodes, blas_tris, 0u).hit == 0u);
  CHECK(verglas_pt_trace_tlas_cpu(nan32, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 0.001f, 100.0f,
                                  tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 0u).hit == 0u);
  CHECK(verglas_pt_trace_tlas_cpu(0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.001f, 100.0f,
                                  tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 0u).hit == 0u);
  CHECK(verglas_pt_trace_tlas_cpu(0.0f, 0.0f, 0.0f, 0.0f, 0.0f, -1.0f, 10.0f, 1.0f,
                                  tlas_nodes, tn, out_insts, blas_nodes, blas_tris, 0u).hit == 0u);

  /* Probe volume & SH edge cases + round-trip */
  CHECK(verglas_pt_probe_toroidal_idx(UINT32_MAX, -1, -1, -1) < verglas_pt_probe_count());
  verglas_pt_probe_snap_origin(0.0f, 0.0f, 0.0f, 2.25f, NULL);
  int32_t c0[4] = {0}, c1[4] = {0}, c0p[4] = {0}, c1p[4] = {0};
  verglas_pt_probe_snap_origin(nan32, pinf32, ninf32, 0.0f, c0);
  CHECK(verglas_pt_update_probe_cascades(0.0f, 2.0f, 0.0f, NULL, c1, c0p, c1p, 1u) == 0u);
  CHECK(verglas_pt_update_probe_cascades(0.0f, 2.0f, 0.0f, c0, c1, c0p, c1p, 1u) == 20480u);
  CHECK(verglas_pt_update_probe_cascades(nan32, 2.0f, 0.0f, c0, c1, c0p, c1p, 0u) == 0u);
  CHECK(verglas_pt_update_probe_cascades(2.75f, 2.0f, 0.0f, c0, c1, c0p, c1p, 0u) == 320u);

  VerglasPtProbe probe;
  memset(&probe, 0, sizeof(probe));
  verglas_pt_sh_accum_dir(NULL, 0.0f, 1.0f, 0.0f, 1.0f, 1.0f, 1.0f, 1.0f);
  verglas_pt_sh_accum_dir(&probe, nan32, 1.0f, 0.0f, 1.0f, 1.0f, 1.0f, 1.0f);
  verglas_pt_sh_accum_dir(&probe, 0.0f, 1.0f, 0.0f, -1.0f, 1.0f, 1.0f, 1.0f);
  const float w6 = (float)((4.0 * 3.14159265358979323846) / 6.0);
  verglas_pt_sh_accum_dir(&probe,  1.0f,  0.0f,  0.0f, 1.0f, 1.0f, 1.0f, w6);
  verglas_pt_sh_accum_dir(&probe, -1.0f,  0.0f,  0.0f, 1.0f, 1.0f, 1.0f, w6);
  verglas_pt_sh_accum_dir(&probe,  0.0f,  1.0f,  0.0f, 1.0f, 1.0f, 1.0f, w6);
  verglas_pt_sh_accum_dir(&probe,  0.0f, -1.0f,  0.0f, 1.0f, 1.0f, 1.0f, w6);
  verglas_pt_sh_accum_dir(&probe,  0.0f,  0.0f,  1.0f, 1.0f, 1.0f, 1.0f, w6);
  verglas_pt_sh_accum_dir(&probe,  0.0f,  0.0f, -1.0f, 1.0f, 1.0f, 1.0f, w6);
  float irr[3] = {0.0f, 0.0f, 0.0f};
  verglas_pt_sh_eval_irradiance(NULL, 0.0f, 1.0f, 0.0f, irr);
  verglas_pt_sh_eval_irradiance(&probe, 0.0f, 1.0f, 0.0f, NULL);
  verglas_pt_sh_eval_irradiance(&probe, 0.0f, 1.0f, 0.0f, irr);
  CHECK(approx_f32(irr[0], 1.0f, 0.02f));
  CHECK(approx_f32(irr[1], 1.0f, 0.02f));
  CHECK(approx_f32(irr[2], 1.0f, 0.02f));
}

static void test_denoise_abi(float nan32, float pinf32, float ninf32) {
  CHECK(vdn_workgroup_size() == 8u);
  CHECK(vdn_push_bytes() == (uint32_t)sizeof(VerglasDenoisePush));
  CHECK(vdn_descriptor_count() == 10u);
  CHECK(vdn_mode_specular() == 0u && vdn_mode_volumetric() == 1u);
  CHECK(vdn_dispatch_groups(0u) == 0u);
  CHECK(vdn_dispatch_groups(1u) == 1u);
  CHECK(vdn_dispatch_groups(8u) == 1u);
  CHECK(vdn_dispatch_groups(9u) == 2u);
  CHECK(vdn_dispatch_groups(UINT32_MAX) == 536870912u);

  CHECK(vdn_is_finite(1.0f) == true);
  CHECK(vdn_is_finite(nan32) == false);
  CHECK(vdn_is_finite(pinf32) == false);
  CHECK(vdn_is_finite(ninf32) == false);
  CHECK(vdn_sanitize_f32(nan32) == 0.0f);
  CHECK(vdn_sanitize_hdr(pinf32) == 0.0f);
  CHECK(vdn_sqrt_pos(nan32) == 0.0f);
  CHECK(approx_f32(vdn_sqrt_pos(9.0f), 3.0f, 1e-4f));
  CHECK(approx_f32(vdn_linearize_depth(0.0f, 0.1f, 1000.0f, false), 0.1f, 1e-4f));

  float dis = vdn_disocc_weight(
    0.5f, 0.5f, 0.1f, 1000.0f, false, 0.08f,
    0.0f, 1.0f, 0.0f, 0.0f, 1.0f, 0.0f, 16.0f,
    0.2f, 0.2f, true, false
  );
  CHECK(approx_f32(dis, 0.0f, 1e-4f));
  CHECK(vdn_should_run_spatial(dis, false) == false);
  CHECK(vdn_should_run_spatial(0.5f, false) == true);
  CHECK(vdn_should_run_spatial(0.5f, true) == false);

  uint32_t flags = vdn_pack_flags(true, true, false, true);
  CHECK(flags == (vdn_flag_reset_history() | vdn_flag_reversed_z() | vdn_flag_disable_spatial()));

  VerglasDenoisePush sp = vdn_build_specular_push(
    960u, 540u, 1920u, 1080u, nan32, pinf32, 0.0f, 0.0f, nan32, -1.0f,
    42u, true, false, false, false
  );
  CHECK(sp.signal_w == 960u && sp.full_w == 1920u && sp.mode == vdn_mode_specular());
  CHECK(sp.motion_scale_x == 0.0f && sp.motion_scale_y == 0.0f);
  CHECK(isfinite(sp.near_plane) && sp.far_plane > sp.near_plane);
  CHECK(approx_f32(sp.pre_exposure, 1.0f, 1e-5f) && approx_f32(sp.prev_pre_exposure, 1.0f, 1e-5f));

  VerglasDenoisePush vp = vdn_build_volumetric_push(
    960u, 540u, 1920u, 1080u, 1.0f, 1.0f, 0.1f, 1000.0f, 2.0f, 1.5f,
    7u, false, true, true, false
  );
  CHECK(vp.mode == vdn_mode_volumetric());
  CHECK(vp.flags == (vdn_flag_reversed_z() | vdn_flag_disable_perceptual()));
}

int main(void) {
  const float nan32 = verglas_pt_u32_to_f32_bits(0x7fc00000u);
  const float pinf32 = verglas_pt_u32_to_f32_bits(0x7f800000u);
  const float ninf32 = verglas_pt_u32_to_f32_bits(0xff800000u);

  test_core_presets_and_jitter(nan32, pinf32, ninf32);
  test_core_reprojection_clamp_and_fg(nan32, pinf32, ninf32);
  test_fast_rt_bvh_tlas_and_probes(nan32, pinf32, ninf32);
  test_denoise_abi(nan32, pinf32, ninf32);

  if (g_failures != 0) {
    fprintf(stderr, "c99_abi_test: %d failure(s)\n", g_failures);
    return 1;
  }
  printf("OK   c99_abi_test passed all C99 ABI, edge-case, and BVH/TLAS checks\n");
  return 0;
}
