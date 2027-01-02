// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// Idiomatic V bindings for the freestanding libverglas C99 ABI
// (verglas_core.o, verglas_pt.o, and verglas_denoise.o via build/verglas.o).

module verglas

#flag -I@VMODROOT/../../../include
#flag @VMODROOT/../../../build/verglas.o
#include "verglas.h"

pub enum Quality as u32 {
	native_aa         = 0
	ultra_quality     = 1
	quality           = 2
	balanced          = 3
	performance       = 4
	ultra_performance = 5
}

pub enum FrameGenState as u32 {
	disabled     = 0
	ready        = 1
	interpolated = 2
	reset_on_cut = 3
}

pub enum PtMode as u32 {
	off    = 0
	low    = 1
	medium = 2
	high   = 3
	ultra  = 4
}

// ── C99 ABI Struct Declarations (1:1 with include/verglas.h) ─────────────────

@[typedef]
pub struct C.VerglasExtent {
pub mut:
	width  u32
	height u32
}

@[typedef]
pub struct C.VerglasVec2 {
pub mut:
	x f32
	y f32
}

@[typedef]
pub struct C.VerglasVec3 {
pub mut:
	x f32
	y f32
	z f32
}

@[typedef]
pub struct C.VerglasMat4 {
pub mut:
	m [16]f32
}

@[typedef]
pub struct C.VerglasReprojectResult {
pub mut:
	prev_uv_x           f32
	prev_uv_y           f32
	velocity_x          f32
	velocity_y          f32
	expected_prev_depth f32
	valid               u32
}

@[typedef]
pub struct C.VerglasFrameGenContext {
pub mut:
	state                u32
	frame_index          u32
	prev_avg_luma        f32
	prev_motion_energy   f32
	cut_threshold_luma   f32
	cut_threshold_motion f32
	confidence           f32
	warmup_frames        u32
	interpolated_count   u32
	cut_count            u32
	pacing_interval_ms   f32
	enabled              u32
}

@[typedef]
pub struct C.VerglasColorClampResult {
pub mut:
	r            f32
	g            f32
	b            f32
	blend_weight f32
	disoccluded  u32
}

@[typedef]
pub struct C.VerglasPushConstants {
pub mut:
	render_width        u32
	render_height       u32
	output_width        u32
	output_height       u32
	jitter_x            f32
	jitter_y            f32
	prev_jitter_x       f32
	prev_jitter_y       f32
	sharpen_attenuation f32
	delta_time_ms       f32
	reset_history       u32
	frame_index         u32
	motion_scale_x      f32
	motion_scale_y      f32
	near_plane          f32
	far_plane           f32
	pre_exposure        f32
	prev_pre_exposure   f32
	velocity_factor     f32
	min_disocc_accum    f32
}

@[typedef]
pub struct C.VerglasSpatialPush {
pub mut:
	render_width  u32
	render_height u32
	output_width  u32
	output_height u32
	uv_max_x      f32
	uv_max_y      f32
	lobe_strength f32
	hdr_scale     f32
}

@[typedef]
pub struct C.VerglasSharpenPush {
pub mut:
	output_width      u32
	output_height     u32
	inv_output_width  f32
	inv_output_height f32
	sharpness_norm    f32
	peak_limit        f32
	noise_floor       f32
	pad0              f32
}

@[typedef]
pub struct C.VerglasFrameGenPush {
pub mut:
	output_width      u32
	output_height     u32
	inv_output_width  f32
	inv_output_height f32
	motion_scale_x    f32
	motion_scale_y    f32
	interp_t          f32
	near_plane        f32
	far_plane         f32
	global_confidence f32
	flags             u32
	pad0              u32
}

@[typedef]
pub struct C.VerglasLumaPrepPush {
pub mut:
	src_width      u32
	src_height     u32
	dst_width      u32
	dst_height     u32
	motion_scale_x f32
	motion_scale_y f32
	level          u32
	exposure_bias  f32
}

@[typedef]
pub struct C.VerglasPtTri {
pub mut:
	v0       [4]f32
	e1       [4]f32
	e2       [4]f32
	nrm_area [4]f32
}

@[typedef]
pub struct C.VerglasPtBvhNode {
pub mut:
	bmin_x     f32
	bmin_y     f32
	bmin_z     f32
	left_first u32
	bmax_x     f32
	bmax_y     f32
	bmax_z     f32
	prim_count u32
}

@[typedef]
pub struct C.VerglasPtInstance {
pub mut:
	inv_r0         [4]f32
	inv_r1         [4]f32
	inv_r2         [4]f32
	nrm_r0         [4]f32
	nrm_r1         [4]f32
	nrm_r2         [4]f32
	albedo_rough   [4]f32
	emissive_metal [4]f32
	aabb_min_id    [4]f32
	aabb_max_pad   [4]f32
}

@[typedef]
pub struct C.VerglasPtInstanceMeta {
pub mut:
	albedo_rough   [4]f32
	emissive_metal [4]f32
	tri_base       u32
	flags          u32
	entity_tag     u32
	pad0           u32
}

@[typedef]
pub struct C.VerglasPtSceneUbo {
pub mut:
	inv_view_proj  [16]f32
	view_proj      [16]f32
	cam_world_time [4]f32
	sun_dir_int    [4]f32
	sun_col_ang    [4]f32
	amb_col_fog    [4]f32
	fog_col_wet    [4]f32
	sky_zen_ambw   [4]f32
	sky_hor_fogs   [4]f32
	dims           [4]u32
	counts         [4]u32
	pt_cfg         [4]f32
	pt_flags       [4]u32
}

@[typedef]
pub struct C.VerglasPtProbe {
pub mut:
	sh_r [4]f32
	sh_g [4]f32
	sh_b [4]f32
	meta [4]f32
}

@[typedef]
pub struct C.VerglasPtProbeUbo {
pub mut:
	c0_origin      [4]i32
	c1_origin      [4]i32
	c0_prev_origin [4]i32
	c1_prev_origin [4]i32
	grid_dims      [4]u32
	spacings       [4]f32
	slice_cfg      [4]u32
	hyst_cfg       [4]f32
}

@[typedef]
pub struct C.VerglasPtTemporalPush {
pub mut:
	pt_w            u32
	pt_h            u32
	ren_w           u32
	ren_h           u32
	near_z          f32
	far_z           f32
	max_hist_frames f32
	reset_history   u32
	frame_index     u32
	pt_mode         u32
	rt_flags        u32
	checkerboard    u32
}

@[typedef]
pub struct C.VerglasPtAtrousPush {
pub mut:
	pt_w       u32
	pt_h       u32
	ren_w      u32
	ren_h      u32
	step_size  i32
	iter_index i32
	near_z     f32
	far_z      f32
	phi_depth  f32
	phi_normal f32
	phi_rough  f32
	rt_flags   u32
}

@[typedef]
pub struct C.VerglasPtComposePush {
pub mut:
	ren_w        u32
	ren_h        u32
	pt_w         u32
	pt_h         u32
	near_z       f32
	far_z        f32
	ibl_gain     f32
	pt_mode      u32
	rain_wetness f32
	dusk_fac     f32
	night_fac    f32
	has_ibl      u32
}

@[typedef]
pub struct C.VerglasPtQualityParams {
pub mut:
	mode            u32
	spp             u32
	max_bounces     u32
	full_res        u8
	checkerboard    u8
	pad0            u8
	pad1            u8
	atrous_iters    u32
	max_hist_frames f32
	sun_ang_rad     f32
}

@[typedef]
pub struct C.VerglasRenderSettingsDecoded {
pub mut:
	scale_qual        u32
	aa_backend        u32
	gfx_preset        u32
	rt_quality        u32
	rt_flags          u32
	sharpen_pct       u32
	drs_fps_code      u32
	drs_target_fps    u32
	drs_enabled       u8
	rt_flags_explicit u8
	pad0              u8
	pad1              u8
}

@[typedef]
pub struct C.VerglasPtPrimInfo {
pub mut:
	bmin_x   f32
	bmin_y   f32
	bmin_z   f32
	cx       f32
	bmax_x   f32
	bmax_y   f32
	bmax_z   f32
	cy       f32
	cz       f32
	orig_idx u32
}

@[typedef]
pub struct C.VerglasPtHitCpu {
pub mut:
	inst_idx u32
	tri_idx  u32
	t        f32
	nx       f32
	ny       f32
	nz       f32
	hit      u8
	pad0     u8
	pad1     u8
	pad2     u8
}

@[typedef]
pub struct C.VerglasDenoisePush {
pub mut:
	signal_w          u32
	signal_h          u32
	full_w            u32
	full_h            u32
	motion_scale_x    f32
	motion_scale_y    f32
	mode              u32
	flags             u32
	frame_index       u32
	near_plane        f32
	far_plane         f32
	pre_exposure      f32
	prev_pre_exposure f32
	depth_reject_rel  f32
	normal_reject_pow f32
	max_hist_weight   f32
	spatial_sigma_z   f32
	spatial_sigma_n   f32
	variance_gamma    f32
	pan_reject_scale  f32
}

// ── C99 Function Declarations ────────────────────────────────────────────────

fn C.verglas_abi_version() u32
fn C.verglas_quality_scale_factor(quality u32) f32
fn C.verglas_scaled_extent(out_w u32, out_h u32, quality u32) C.VerglasExtent

fn C.verglas_halton(index u32, base u32) f32
fn C.verglas_jitter_phase_count(render_w u32, out_w u32) u32
fn C.verglas_jitter_offset_scaled(frame_idx u32, render_w u32, render_h u32, out_w u32, out_h u32, out_jx &f32, out_jy &f32) u32
fn C.verglas_jitter_offset(frame_idx u32, render_w u32, render_h u32, out_jx &f32, out_jy &f32) u32
fn C.verglas_jitter_ndc(frame_idx u32, render_w u32, render_h u32, out_w u32, out_h u32) C.VerglasVec2
fn C.verglas_apply_jitter_mat4_ndc(proj &C.VerglasMat4, jx_ndc f32, jy_ndc f32)
fn C.verglas_apply_jitter_mat4(proj &C.VerglasMat4, jitter_px_x f32, jitter_px_y f32, render_w u32, render_h u32)

fn C.verglas_sharpen_gain(sharpness_norm f32) f32
fn C.verglas_sharpen_gain_from_percent(percent f32) f32
fn C.verglas_sharpen_peak_limit() f32

fn C.verglas_linearize_depth(depth f32, near_plane f32, far_plane f32, reversed_z u32) f32
fn C.verglas_depth_delta_confidence(curr_lin_depth f32, prev_lin_depth f32, threshold_rel f32) f32
fn C.verglas_reproject_uv(uv_x f32, uv_y f32, vel_x f32, vel_y f32, motion_scale_x f32, motion_scale_y f32, curr_depth f32, prev_depth f32) C.VerglasReprojectResult
fn C.verglas_unproject_reproject(uv_x f32, uv_y f32, depth f32, inv_curr_vp &C.VerglasMat4, prev_vp &C.VerglasMat4) C.VerglasReprojectResult
fn C.verglas_rgb_to_ycocg(r f32, g f32, b f32) C.VerglasVec3
fn C.verglas_ycocg_to_rgb(y f32, co f32, cg f32) C.VerglasVec3
fn C.verglas_temporal_clamp_ycocg(hist_r f32, hist_g f32, hist_b f32, curr_samples &f32, sample_count u32, gamma f32, curr_lin_depth f32, prev_lin_depth f32, reactive f32, lock_val f32) C.VerglasColorClampResult

fn C.verglas_detect_scene_cut(prev_luma f32, curr_luma f32, motion_energy f32, luma_thresh f32, motion_thresh f32) u32
fn C.verglas_fg_init(ctx &C.VerglasFrameGenContext, enabled u32, cut_luma_thresh f32, cut_motion_thresh f32)
fn C.verglas_fg_set_enabled(ctx &C.VerglasFrameGenContext, enabled u32)
fn C.verglas_fg_force_reset(ctx &C.VerglasFrameGenContext)
fn C.verglas_fg_step(ctx &C.VerglasFrameGenContext, curr_avg_luma f32, motion_energy f32, base_frame_time_ms f32, optical_flow_confidence f32) u32

fn C.verglas_pre_exposure_ratio(curr_pre_exp f32, prev_pre_exp f32) f32
fn C.verglas_karis_weight(r f32, g f32, b f32) f32
fn C.verglas_velocity_factor_weight(vel_px f32, velocity_factor f32, luma_diff_norm f32) f32
fn C.verglas_disocclusion_accum(rel_depth_delta f32, min_disocc_accum f32, base_hist_weight f32) f32

fn C.verglas_build_temporal_push_ex(render_w u32, render_h u32, output_w u32, output_h u32, frame_idx u32, sharpness_norm f32, delta_time_ms f32, flags u32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, velocity_factor f32, min_disocc_accum f32) C.VerglasPushConstants
fn C.verglas_build_push_constants(render_w u32, render_h u32, output_w u32, output_h u32, frame_idx u32, sharpness_norm f32, delta_time_ms f32, reset_history u32, near_plane f32, far_plane f32) C.VerglasPushConstants

fn C.verglas_pt_flag_double_sided() u32
fn C.verglas_pt_flag_cast_shadow() u32
fn C.verglas_pt_flag_emissive() u32
fn C.verglas_pt_rt_shadows() u32
fn C.verglas_pt_rt_reflections() u32
fn C.verglas_pt_rt_gi() u32
fn C.verglas_pt_rt_all() u32
fn C.verglas_pt_probe_count() u32
fn C.verglas_pt_probe_c0_spacing() f32
fn C.verglas_pt_probe_c1_spacing() f32

fn C.verglas_pt_quality_params(pt_mode u32) C.VerglasPtQualityParams
fn C.verglas_pt_drs_target_fps_for_code(code u32) u32
fn C.verglas_pt_pack_render_settings(scale_qual u32, aa_backend u32, sharpen_pct u32, drs_enabled u32, drs_fps_code u32, gfx_preset u32, rt_quality u32, rt_flags u32, rt_explicit u32) u32
fn C.verglas_pt_decode_render_settings(reserved u32) C.VerglasRenderSettingsDecoded
fn C.verglas_pt_u32_to_f32_bits(u u32) f32
fn C.verglas_pt_f32_to_u32_bits(f f32) u32
fn C.verglas_pt_r2_sample(index u32, out_x &f32, out_y &f32)

fn C.verglas_pt_build_blas(verts_bytes &u8, vert_count u32, vert_stride uint, indices &u32, index_count u32, out_nodes &C.VerglasPtBvhNode, max_nodes u32, out_tris &C.VerglasPtTri, max_tris u32, out_tri_count &u32, scratch_prims &C.VerglasPtPrimInfo, scratch_tris &C.VerglasPtTri) u32
fn C.verglas_pt_build_tlas(in_insts &C.VerglasPtInstance, inst_count u32, out_nodes &C.VerglasPtBvhNode, max_nodes u32, out_insts &C.VerglasPtInstance, scratch_prims &C.VerglasPtPrimInfo) u32
fn C.verglas_pt_fill_instance_xform(model_m &f32, lmin_x f32, lmin_y f32, lmin_z f32, lmax_x f32, lmax_y f32, lmax_z f32, dst &C.VerglasPtInstance) u32
fn C.verglas_pt_trace_tlas_cpu(ox f32, oy f32, oz f32, dx f32, dy f32, dz f32, tmin f32, tmax_in f32, tlas_nodes &C.VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts &C.VerglasPtInstance, blas_nodes &C.VerglasPtBvhNode, blas_tris &C.VerglasPtTri, any_hit u32) C.VerglasPtHitCpu
fn C.verglas_pt_trace_tlas_cpu_ex(ox f32, oy f32, oz f32, dx f32, dy f32, dz f32, tmin f32, tmax_in f32, tlas_nodes &C.VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts &C.VerglasPtInstance, blas_nodes &C.VerglasPtBvhNode, blas_node_cnt u32, blas_tris &C.VerglasPtTri, blas_tri_cnt u32, any_hit u32) C.VerglasPtHitCpu

fn C.verglas_pt_probe_toroidal_idx(cascade u32, gx i32, gy i32, gz i32) u32
fn C.verglas_pt_probe_snap_origin(cam_x f32, cam_y f32, cam_z f32, spacing f32, out_origin &i32)
fn C.verglas_pt_update_probe_cascades(cam_x f32, cam_y f32, cam_z f32, io_c0_origin &i32, io_c1_origin &i32, out_c0_prev &i32, out_c1_prev &i32, reset_all u32) u32
fn C.verglas_pt_sh_accum_dir(probe &C.VerglasPtProbe, dx f32, dy f32, dz f32, rad_r f32, rad_g f32, rad_b f32, solid_angle_w f32)
fn C.verglas_pt_sh_eval_irradiance(probe &C.VerglasPtProbe, nx f32, ny f32, nz f32, out_rgb &f32)

fn C.vdn_workgroup_size() u32
fn C.vdn_push_bytes() u32
fn C.vdn_descriptor_count() u32
fn C.vdn_mode_specular() u32
fn C.vdn_mode_volumetric() u32
fn C.vdn_flag_reset_history() u32
fn C.vdn_flag_reversed_z() u32
fn C.vdn_flag_disable_perceptual() u32
fn C.vdn_flag_disable_spatial() u32
fn C.vdn_bind_curr_signal() u32
fn C.vdn_bind_curr_depth() u32
fn C.vdn_bind_prev_depth() u32
fn C.vdn_bind_motion_vec() u32
fn C.vdn_bind_normal_roughness() u32
fn C.vdn_bind_prev_normal_roughness() u32
fn C.vdn_bind_history_signal() u32
fn C.vdn_bind_history_meta() u32
fn C.vdn_bind_out_signal() u32
fn C.vdn_bind_out_meta() u32
fn C.vdn_spatial_disocc_threshold() f32
fn C.vdn_is_finite(x f32) bool
fn C.vdn_sanitize_f32(x f32) f32
fn C.vdn_clamp(x f32, lo f32, hi f32) f32
fn C.vdn_max_f32(a f32, b f32) f32
fn C.vdn_min_f32(a f32, b f32) f32
fn C.vdn_abs_f32(x f32) f32
fn C.vdn_mix(a f32, b f32, t f32) f32
fn C.vdn_sanitize_hdr(x f32) f32
fn C.vdn_safe_smoothstep(e0 f32, e1 f32, x f32) f32
fn C.vdn_sqrt_pos(x f32) f32
fn C.vdn_ln_unit(x f32) f32
fn C.vdn_exp_neg(y_in f32) f32
fn C.vdn_pow_unit(base_v f32, exp_v f32) f32
fn C.vdn_linearize_depth(raw_depth f32, near_plane f32, far_plane f32, reversed_z bool) f32
fn C.vdn_roughness_hist_cap(roughness f32, max_cap f32) f32
fn C.vdn_depth_disocc_factor(curr_lin f32, prev_lin f32, depth_reject_rel f32) f32
fn C.vdn_disocc_weight(curr_raw_depth f32, prev_raw_depth f32, near_plane f32, far_plane f32, reversed_z bool, depth_reject_rel f32, curr_nx f32, curr_ny f32, curr_nz f32, prev_nx f32, prev_ny f32, prev_nz f32, normal_reject_pow f32, curr_roughness f32, prev_roughness f32, in_bounds bool, reset_history bool) f32
fn C.vdn_specular_hist_weight(roughness f32, prev_age f32, disocc f32, vel_px f32, pan_reject_scale f32, max_cap f32) f32
fn C.vdn_volumetric_hist_weight(prev_age f32, disocc f32, vel_px f32, pan_reject_scale f32, max_cap f32, luma_diff f32) f32
fn C.vdn_should_run_spatial(disocc f32, disable_spatial bool) bool
fn C.vdn_pack_flags(reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) u32
fn C.vdn_dispatch_groups(dim u32) u32
fn C.vdn_build_specular_push(signal_w u32, signal_h u32, full_w u32, full_h u32, motion_scale_x f32, motion_scale_y f32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, frame_index u32, reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) C.VerglasDenoisePush
fn C.vdn_build_volumetric_push(signal_w u32, signal_h u32, full_w u32, full_h u32, motion_scale_x f32, motion_scale_y f32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, frame_index u32, reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) C.VerglasDenoisePush

// ── Idiomatic V Result Types ─────────────────────────────────────────────────

pub struct Extent {
pub:
	width  u32
	height u32
}

pub struct Vec2 {
pub:
	x f32
	y f32
}

pub struct Vec3 {
pub:
	x f32
	y f32
	z f32
}

pub struct ReprojectResult {
pub:
	prev_uv_x           f32
	prev_uv_y           f32
	velocity_x          f32
	velocity_y          f32
	expected_prev_depth f32
	valid               bool
}

pub struct ColorClampResult {
pub:
	r            f32
	g            f32
	b            f32
	blend_weight f32
	disoccluded  bool
}

pub struct PtPreset {
pub:
	mode            PtMode
	spp             u32
	max_bounces     u32
	full_res        bool
	checkerboard    bool
	atrous_iters    u32
	max_hist_frames f32
	sun_ang_rad     f32
}

pub struct RenderSettings {
pub:
	scale_qual        u32
	aa_backend        u32
	gfx_preset        u32
	rt_quality        u32
	rt_flags          u32
	sharpen_pct       u32
	drs_fps_code      u32
	drs_target_fps    u32
	drs_enabled       bool
	rt_flags_explicit bool
}

pub struct PtHitCpu {
pub:
	inst_idx u32
	tri_idx  u32
	t        f32
	nx       f32
	ny       f32
	nz       f32
	hit      bool
}

// ── Core Upscaling, Jitter, Reprojection & Frame-Gen Wrappers ────────────────

pub fn abi_version() u32 {
	return C.verglas_abi_version()
}

pub fn quality_scale_factor(q Quality) f32 {
	return C.verglas_quality_scale_factor(u32(q))
}

pub fn scaled_extent(out_w u32, out_h u32, q Quality) Extent {
	ext := C.verglas_scaled_extent(out_w, out_h, u32(q))
	return Extent{
		width:  ext.width
		height: ext.height
	}
}

pub fn halton(index u32, base u32) f32 {
	return C.verglas_halton(index, base)
}

pub fn jitter_phase_count(render_w u32, out_w u32) u32 {
	return C.verglas_jitter_phase_count(render_w, out_w)
}

pub fn jitter_offset_scaled(frame_idx u32, render_w u32, render_h u32, out_w u32, out_h u32) (Vec2, u32) {
	mut jx := f32(0)
	mut jy := f32(0)
	phase := C.verglas_jitter_offset_scaled(frame_idx, render_w, render_h, out_w, out_h, &jx,
		&jy)
	return Vec2{
		x: jx
		y: jy
	}, phase
}

pub fn jitter_offset(frame_idx u32, render_w u32, render_h u32) (Vec2, u32) {
	mut jx := f32(0)
	mut jy := f32(0)
	phase := C.verglas_jitter_offset(frame_idx, render_w, render_h, &jx, &jy)
	return Vec2{
		x: jx
		y: jy
	}, phase
}

pub fn jitter_ndc(frame_idx u32, render_w u32, render_h u32, out_w u32, out_h u32) Vec2 {
	v := C.verglas_jitter_ndc(frame_idx, render_w, render_h, out_w, out_h)
	return Vec2{
		x: v.x
		y: v.y
	}
}

pub fn apply_jitter_mat4_ndc(mut proj C.VerglasMat4, jx_ndc f32, jy_ndc f32) {
	C.verglas_apply_jitter_mat4_ndc(proj, jx_ndc, jy_ndc)
}

pub fn apply_jitter_mat4(mut proj C.VerglasMat4, jitter_px_x f32, jitter_px_y f32, render_w u32, render_h u32) {
	C.verglas_apply_jitter_mat4(proj, jitter_px_x, jitter_px_y, render_w, render_h)
}

pub fn sharpen_gain(sharpness_norm f32) f32 {
	return C.verglas_sharpen_gain(sharpness_norm)
}

pub fn sharpen_gain_from_percent(percent f32) f32 {
	return C.verglas_sharpen_gain_from_percent(percent)
}

pub fn sharpen_peak_limit() f32 {
	return C.verglas_sharpen_peak_limit()
}

pub fn linearize_depth(depth f32, near_plane f32, far_plane f32, reversed_z bool) f32 {
	rz := if reversed_z { u32(1) } else { u32(0) }
	return C.verglas_linearize_depth(depth, near_plane, far_plane, rz)
}

pub fn depth_delta_confidence(curr_lin_depth f32, prev_lin_depth f32, threshold_rel f32) f32 {
	return C.verglas_depth_delta_confidence(curr_lin_depth, prev_lin_depth, threshold_rel)
}

pub fn reproject_uv(uv_x f32, uv_y f32, vel_x f32, vel_y f32, motion_scale_x f32, motion_scale_y f32, curr_depth f32, prev_depth f32) ReprojectResult {
	r := C.verglas_reproject_uv(uv_x, uv_y, vel_x, vel_y, motion_scale_x, motion_scale_y,
		curr_depth, prev_depth)
	return ReprojectResult{
		prev_uv_x:           r.prev_uv_x
		prev_uv_y:           r.prev_uv_y
		velocity_x:          r.velocity_x
		velocity_y:          r.velocity_y
		expected_prev_depth: r.expected_prev_depth
		valid:               r.valid != 0
	}
}

pub fn unproject_reproject(uv_x f32, uv_y f32, depth f32, inv_curr_vp &C.VerglasMat4, prev_vp &C.VerglasMat4) ReprojectResult {
	r := C.verglas_unproject_reproject(uv_x, uv_y, depth, inv_curr_vp, prev_vp)
	return ReprojectResult{
		prev_uv_x:           r.prev_uv_x
		prev_uv_y:           r.prev_uv_y
		velocity_x:          r.velocity_x
		velocity_y:          r.velocity_y
		expected_prev_depth: r.expected_prev_depth
		valid:               r.valid != 0
	}
}

pub fn rgb_to_ycocg(r f32, g f32, b f32) Vec3 {
	v := C.verglas_rgb_to_ycocg(r, g, b)
	return Vec3{
		x: v.x
		y: v.y
		z: v.z
	}
}

pub fn ycocg_to_rgb(y f32, co f32, cg f32) Vec3 {
	v := C.verglas_ycocg_to_rgb(y, co, cg)
	return Vec3{
		x: v.x
		y: v.y
		z: v.z
	}
}

pub fn temporal_clamp_ycocg(hist_r f32, hist_g f32, hist_b f32, curr_samples []f32, gamma f32, curr_lin_depth f32, prev_lin_depth f32, reactive f32, lock_val f32) ColorClampResult {
	sample_count := u32(curr_samples.len / 3)
	ptr := if sample_count > 0 { &curr_samples[0] } else { unsafe { &f32(nil) } }
	r := C.verglas_temporal_clamp_ycocg(hist_r, hist_g, hist_b, ptr, sample_count, gamma,
		curr_lin_depth, prev_lin_depth, reactive, lock_val)
	return ColorClampResult{
		r:            r.r
		g:            r.g
		b:            r.b
		blend_weight: r.blend_weight
		disoccluded:  r.disoccluded != 0
	}
}

pub fn detect_scene_cut(prev_luma f32, curr_luma f32, motion_energy f32, luma_thresh f32, motion_thresh f32) bool {
	return C.verglas_detect_scene_cut(prev_luma, curr_luma, motion_energy, luma_thresh,
		motion_thresh) != 0
}

pub fn fg_init(enabled bool, cut_luma_thresh f32, cut_motion_thresh f32) C.VerglasFrameGenContext {
	mut ctx := C.VerglasFrameGenContext{}
	en := if enabled { u32(1) } else { u32(0) }
	C.verglas_fg_init(&ctx, en, cut_luma_thresh, cut_motion_thresh)
	return ctx
}

pub fn fg_set_enabled(mut ctx C.VerglasFrameGenContext, enabled bool) {
	en := if enabled { u32(1) } else { u32(0) }
	C.verglas_fg_set_enabled(ctx, en)
}

pub fn fg_force_reset(mut ctx C.VerglasFrameGenContext) {
	C.verglas_fg_force_reset(ctx)
}

pub fn fg_step(mut ctx C.VerglasFrameGenContext, curr_avg_luma f32, motion_energy f32, base_frame_time_ms f32, optical_flow_confidence f32) FrameGenState {
	st := C.verglas_fg_step(ctx, curr_avg_luma, motion_energy, base_frame_time_ms, optical_flow_confidence)
	return unsafe { FrameGenState(st) }
}

pub fn pre_exposure_ratio(curr_pre_exp f32, prev_pre_exp f32) f32 {
	return C.verglas_pre_exposure_ratio(curr_pre_exp, prev_pre_exp)
}

pub fn karis_weight(r f32, g f32, b f32) f32 {
	return C.verglas_karis_weight(r, g, b)
}

pub fn velocity_factor_weight(vel_px f32, velocity_factor f32, luma_diff_norm f32) f32 {
	return C.verglas_velocity_factor_weight(vel_px, velocity_factor, luma_diff_norm)
}

pub fn disocclusion_accum(rel_depth_delta f32, min_disocc_accum f32, base_hist_weight f32) f32 {
	return C.verglas_disocclusion_accum(rel_depth_delta, min_disocc_accum, base_hist_weight)
}

pub fn build_temporal_push_ex(render_w u32, render_h u32, output_w u32, output_h u32, frame_idx u32, sharpness_norm f32, delta_time_ms f32, flags u32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, velocity_factor f32, min_disocc_accum f32) C.VerglasPushConstants {
	return C.verglas_build_temporal_push_ex(render_w, render_h, output_w, output_h, frame_idx,
		sharpness_norm, delta_time_ms, flags, near_plane, far_plane, pre_exposure, prev_pre_exposure,
		velocity_factor, min_disocc_accum)
}

pub fn build_push_constants(render_w u32, render_h u32, output_w u32, output_h u32, frame_idx u32, sharpness_norm f32, delta_time_ms f32, reset_history u32, near_plane f32, far_plane f32) C.VerglasPushConstants {
	return C.verglas_build_push_constants(render_w, render_h, output_w, output_h, frame_idx,
		sharpness_norm, delta_time_ms, reset_history, near_plane, far_plane)
}

// ── Fast-RT BVH, CPU Tracer, Probe Volume & Presets ──────────────────────────

pub fn pt_flag_double_sided() u32 {
	return C.verglas_pt_flag_double_sided()
}

pub fn pt_flag_cast_shadow() u32 {
	return C.verglas_pt_flag_cast_shadow()
}

pub fn pt_flag_emissive() u32 {
	return C.verglas_pt_flag_emissive()
}

pub fn pt_rt_shadows() u32 {
	return C.verglas_pt_rt_shadows()
}

pub fn pt_rt_reflections() u32 {
	return C.verglas_pt_rt_reflections()
}

pub fn pt_rt_gi() u32 {
	return C.verglas_pt_rt_gi()
}

pub fn pt_rt_all() u32 {
	return C.verglas_pt_rt_all()
}

pub fn pt_probe_count() u32 {
	return C.verglas_pt_probe_count()
}

pub fn pt_probe_c0_spacing() f32 {
	return C.verglas_pt_probe_c0_spacing()
}

pub fn pt_probe_c1_spacing() f32 {
	return C.verglas_pt_probe_c1_spacing()
}

pub fn pt_quality_preset(mode PtMode) PtPreset {
	p := C.verglas_pt_quality_params(u32(mode))
	return PtPreset{
		mode:            unsafe { PtMode(p.mode) }
		spp:             p.spp
		max_bounces:     p.max_bounces
		full_res:        p.full_res != 0
		checkerboard:    p.checkerboard != 0
		atrous_iters:    p.atrous_iters
		max_hist_frames: p.max_hist_frames
		sun_ang_rad:     p.sun_ang_rad
	}
}

pub fn pt_drs_target_fps(code u32) u32 {
	return C.verglas_pt_drs_target_fps_for_code(code)
}

pub fn pt_pack_render_settings(scale_qual u32, aa_backend u32, sharpen_pct u32, drs_enabled bool, drs_fps_code u32, gfx_preset u32, rt_quality u32, rt_flags u32, rt_explicit bool) u32 {
	drs := if drs_enabled { u32(1) } else { u32(0) }
	exp := if rt_explicit { u32(1) } else { u32(0) }
	return C.verglas_pt_pack_render_settings(scale_qual, aa_backend, sharpen_pct, drs, drs_fps_code,
		gfx_preset, rt_quality, rt_flags, exp)
}

pub fn pt_decode_render_settings(reserved u32) RenderSettings {
	d := C.verglas_pt_decode_render_settings(reserved)
	return RenderSettings{
		scale_qual:        d.scale_qual
		aa_backend:        d.aa_backend
		gfx_preset:        d.gfx_preset
		rt_quality:        d.rt_quality
		rt_flags:          d.rt_flags
		sharpen_pct:       d.sharpen_pct
		drs_fps_code:      d.drs_fps_code
		drs_target_fps:    d.drs_target_fps
		drs_enabled:       d.drs_enabled != 0
		rt_flags_explicit: d.rt_flags_explicit != 0
	}
}

pub fn pt_u32_to_f32_bits(u u32) f32 {
	return C.verglas_pt_u32_to_f32_bits(u)
}

pub fn pt_f32_to_u32_bits(f f32) u32 {
	return C.verglas_pt_f32_to_u32_bits(f)
}

pub fn pt_r2_sample(index u32) Vec2 {
	mut x := f32(0)
	mut y := f32(0)
	C.verglas_pt_r2_sample(index, &x, &y)
	return Vec2{
		x: x
		y: y
	}
}

pub fn pt_build_blas(verts_bytes []u8, vert_count u32, vert_stride uint, indices []u32, mut out_nodes []C.VerglasPtBvhNode, mut out_tris []C.VerglasPtTri, mut scratch_prims []C.VerglasPtPrimInfo, mut scratch_tris []C.VerglasPtTri) (u32, u32) {
	if verts_bytes.len == 0 || indices.len == 0 || out_nodes.len == 0 || out_tris.len == 0 {
		return u32(0), u32(0)
	}
	raw_tris := u32(indices.len / 3)
	eff_tris := if raw_tris > u32(out_tris.len) { u32(out_tris.len) } else { raw_tris }
	sp_ptr := if scratch_prims.len >= int(eff_tris) && scratch_prims.len > 0 {
		unsafe { &scratch_prims[0] }
	} else {
		unsafe { &C.VerglasPtPrimInfo(nil) }
	}
	st_ptr := if scratch_tris.len >= int(eff_tris) && scratch_tris.len > 0 {
		unsafe { &scratch_tris[0] }
	} else {
		unsafe { &C.VerglasPtTri(nil) }
	}
	mut tri_cnt := u32(0)
	node_cnt := unsafe {
		C.verglas_pt_build_blas(&verts_bytes[0], vert_count, vert_stride, &indices[0],
			u32(indices.len), &out_nodes[0], u32(out_nodes.len), &out_tris[0], u32(out_tris.len),
			&tri_cnt, sp_ptr, st_ptr)
	}
	return node_cnt, tri_cnt
}

pub fn pt_build_tlas(in_insts []C.VerglasPtInstance, mut out_nodes []C.VerglasPtBvhNode, mut out_insts []C.VerglasPtInstance, mut scratch_prims []C.VerglasPtPrimInfo) u32 {
	if in_insts.len == 0 || out_nodes.len == 0 || out_insts.len < in_insts.len {
		return u32(0)
	}
	sp_ptr := if scratch_prims.len >= in_insts.len {
		unsafe { &scratch_prims[0] }
	} else {
		unsafe { &C.VerglasPtPrimInfo(nil) }
	}
	return unsafe {
		C.verglas_pt_build_tlas(&in_insts[0], u32(in_insts.len), &out_nodes[0], u32(out_nodes.len),
			&out_insts[0], sp_ptr)
	}
}

pub fn pt_fill_instance_xform(model_m [16]f32, lmin Vec3, lmax Vec3, mut dst C.VerglasPtInstance) bool {
	return C.verglas_pt_fill_instance_xform(&model_m[0], lmin.x, lmin.y, lmin.z, lmax.x, lmax.y,
		lmax.z, dst) != 0
}

pub fn pt_trace_tlas_cpu(origin Vec3, dir Vec3, tmin f32, tmax_in f32, tlas_nodes []C.VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts []C.VerglasPtInstance, blas_nodes []C.VerglasPtBvhNode, blas_tris []C.VerglasPtTri, any_hit bool) PtHitCpu {
	if tlas_node_cnt == 0 || int(tlas_node_cnt) > tlas_nodes.len || tlas_insts.len == 0
		|| blas_nodes.len == 0 || blas_tris.len == 0 {
		return PtHitCpu{
			t:  tmax_in
			ny: 1.0
		}
	}
	ah := if any_hit { u32(1) } else { u32(0) }
	h := C.verglas_pt_trace_tlas_cpu(origin.x, origin.y, origin.z, dir.x, dir.y, dir.z, tmin,
		tmax_in, &tlas_nodes[0], tlas_node_cnt, &tlas_insts[0], &blas_nodes[0], &blas_tris[0], ah)
	return PtHitCpu{
		inst_idx: h.inst_idx
		tri_idx:  h.tri_idx
		t:        h.t
		nx:       h.nx
		ny:       h.ny
		nz:       h.nz
		hit:      h.hit != 0
	}
}

pub fn pt_trace_tlas_cpu_ex(origin Vec3, dir Vec3, tmin f32, tmax_in f32, tlas_nodes []C.VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts []C.VerglasPtInstance, blas_nodes []C.VerglasPtBvhNode, blas_node_cnt u32, blas_tris []C.VerglasPtTri, blas_tri_cnt u32, any_hit bool) PtHitCpu {
	if tlas_node_cnt == 0 || int(tlas_node_cnt) > tlas_nodes.len || tlas_insts.len == 0
		|| blas_node_cnt == 0 || int(blas_node_cnt) > blas_nodes.len
		|| blas_tri_cnt == 0 || int(blas_tri_cnt) > blas_tris.len {
		return PtHitCpu{
			t:  tmax_in
			ny: 1.0
		}
	}
	ah := if any_hit { u32(1) } else { u32(0) }
	h := C.verglas_pt_trace_tlas_cpu_ex(origin.x, origin.y, origin.z, dir.x, dir.y, dir.z, tmin,
		tmax_in, &tlas_nodes[0], tlas_node_cnt, &tlas_insts[0], &blas_nodes[0], blas_node_cnt,
		&blas_tris[0], blas_tri_cnt, ah)
	return PtHitCpu{
		inst_idx: h.inst_idx
		tri_idx:  h.tri_idx
		t:        h.t
		nx:       h.nx
		ny:       h.ny
		nz:       h.nz
		hit:      h.hit != 0
	}
}

pub fn pt_probe_toroidal_idx(cascade u32, gx i32, gy i32, gz i32) u32 {
	return C.verglas_pt_probe_toroidal_idx(cascade, gx, gy, gz)
}

pub fn pt_probe_snap_origin(cam Vec3, spacing f32) [4]i32 {
	mut out := [4]i32{}
	C.verglas_pt_probe_snap_origin(cam.x, cam.y, cam.z, spacing, &out[0])
	return out
}

pub fn pt_update_probe_cascades(cam Vec3, mut io_c0_origin [4]i32, mut io_c1_origin [4]i32, mut out_c0_prev [4]i32, mut out_c1_prev [4]i32, reset_all bool) u32 {
	rst := if reset_all { u32(1) } else { u32(0) }
	return C.verglas_pt_update_probe_cascades(cam.x, cam.y, cam.z, &io_c0_origin[0],
		&io_c1_origin[0], &out_c0_prev[0], &out_c1_prev[0], rst)
}

pub fn pt_sh_accum_dir(mut probe C.VerglasPtProbe, dx f32, dy f32, dz f32, rad_r f32, rad_g f32, rad_b f32, solid_angle_w f32) {
	C.verglas_pt_sh_accum_dir(probe, dx, dy, dz, rad_r, rad_g, rad_b, solid_angle_w)
}

pub fn pt_sh_eval_irradiance(probe &C.VerglasPtProbe, nx f32, ny f32, nz f32) Vec3 {
	mut rgb := [3]f32{}
	C.verglas_pt_sh_eval_irradiance(probe, nx, ny, nz, &rgb[0])
	return Vec3{
		x: rgb[0]
		y: rgb[1]
		z: rgb[2]
	}
}

// ── Half-Resolution Temporal Specular/SSR & Volumetric Denoiser Wrappers ─────

pub fn denoise_workgroup_size() u32 {
	return C.vdn_workgroup_size()
}

pub fn denoise_push_bytes() u32 {
	return C.vdn_push_bytes()
}

pub fn denoise_descriptor_count() u32 {
	return C.vdn_descriptor_count()
}

pub fn denoise_mode_specular() u32 {
	return C.vdn_mode_specular()
}

pub fn denoise_mode_volumetric() u32 {
	return C.vdn_mode_volumetric()
}

pub fn denoise_flag_reset_history() u32 {
	return C.vdn_flag_reset_history()
}

pub fn denoise_flag_reversed_z() u32 {
	return C.vdn_flag_reversed_z()
}

pub fn denoise_flag_disable_perceptual() u32 {
	return C.vdn_flag_disable_perceptual()
}

pub fn denoise_flag_disable_spatial() u32 {
	return C.vdn_flag_disable_spatial()
}

pub fn denoise_bind_curr_signal() u32 {
	return C.vdn_bind_curr_signal()
}

pub fn denoise_bind_curr_depth() u32 {
	return C.vdn_bind_curr_depth()
}

pub fn denoise_bind_prev_depth() u32 {
	return C.vdn_bind_prev_depth()
}

pub fn denoise_bind_motion_vec() u32 {
	return C.vdn_bind_motion_vec()
}

pub fn denoise_bind_normal_roughness() u32 {
	return C.vdn_bind_normal_roughness()
}

pub fn denoise_bind_prev_normal_roughness() u32 {
	return C.vdn_bind_prev_normal_roughness()
}

pub fn denoise_bind_history_signal() u32 {
	return C.vdn_bind_history_signal()
}

pub fn denoise_bind_history_meta() u32 {
	return C.vdn_bind_history_meta()
}

pub fn denoise_bind_out_signal() u32 {
	return C.vdn_bind_out_signal()
}

pub fn denoise_bind_out_meta() u32 {
	return C.vdn_bind_out_meta()
}

pub fn denoise_spatial_disocc_threshold() f32 {
	return C.vdn_spatial_disocc_threshold()
}

pub fn denoise_is_finite(x f32) bool {
	return C.vdn_is_finite(x)
}

pub fn denoise_sanitize_f32(x f32) f32 {
	return C.vdn_sanitize_f32(x)
}

pub fn denoise_clamp(x f32, lo f32, hi f32) f32 {
	return C.vdn_clamp(x, lo, hi)
}

pub fn denoise_sanitize_hdr(x f32) f32 {
	return C.vdn_sanitize_hdr(x)
}

pub fn denoise_safe_smoothstep(e0 f32, e1 f32, x f32) f32 {
	return C.vdn_safe_smoothstep(e0, e1, x)
}

pub fn denoise_sqrt_pos(x f32) f32 {
	return C.vdn_sqrt_pos(x)
}

pub fn denoise_linearize_depth(raw_depth f32, near_plane f32, far_plane f32, reversed_z bool) f32 {
	return C.vdn_linearize_depth(raw_depth, near_plane, far_plane, reversed_z)
}

pub fn denoise_roughness_hist_cap(roughness f32, max_cap f32) f32 {
	return C.vdn_roughness_hist_cap(roughness, max_cap)
}

pub fn denoise_depth_disocc_factor(curr_lin f32, prev_lin f32, depth_reject_rel f32) f32 {
	return C.vdn_depth_disocc_factor(curr_lin, prev_lin, depth_reject_rel)
}

pub fn denoise_disocc_weight(curr_raw_depth f32, prev_raw_depth f32, near_plane f32, far_plane f32, reversed_z bool, depth_reject_rel f32, curr_n Vec3, prev_n Vec3, normal_reject_pow f32, curr_roughness f32, prev_roughness f32, in_bounds bool, reset_history bool) f32 {
	return C.vdn_disocc_weight(curr_raw_depth, prev_raw_depth, near_plane, far_plane, reversed_z,
		depth_reject_rel, curr_n.x, curr_n.y, curr_n.z, prev_n.x, prev_n.y, prev_n.z,
		normal_reject_pow, curr_roughness, prev_roughness, in_bounds, reset_history)
}

pub fn denoise_specular_hist_weight(roughness f32, prev_age f32, disocc f32, vel_px f32, pan_reject_scale f32, max_cap f32) f32 {
	return C.vdn_specular_hist_weight(roughness, prev_age, disocc, vel_px, pan_reject_scale,
		max_cap)
}

pub fn denoise_volumetric_hist_weight(prev_age f32, disocc f32, vel_px f32, pan_reject_scale f32, max_cap f32, luma_diff f32) f32 {
	return C.vdn_volumetric_hist_weight(prev_age, disocc, vel_px, pan_reject_scale, max_cap,
		luma_diff)
}

pub fn denoise_should_run_spatial(disocc f32, disable_spatial bool) bool {
	return C.vdn_should_run_spatial(disocc, disable_spatial)
}

pub fn denoise_pack_flags(reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) u32 {
	return C.vdn_pack_flags(reset_history, reversed_z, disable_perceptual, disable_spatial)
}

pub fn denoise_dispatch_groups(dim u32) u32 {
	return C.vdn_dispatch_groups(dim)
}

pub fn denoise_build_specular_push(signal_w u32, signal_h u32, full_w u32, full_h u32, motion_scale_x f32, motion_scale_y f32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, frame_index u32, reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) C.VerglasDenoisePush {
	return C.vdn_build_specular_push(signal_w, signal_h, full_w, full_h, motion_scale_x,
		motion_scale_y, near_plane, far_plane, pre_exposure, prev_pre_exposure, frame_index,
		reset_history, reversed_z, disable_perceptual, disable_spatial)
}

pub fn denoise_build_volumetric_push(signal_w u32, signal_h u32, full_w u32, full_h u32, motion_scale_x f32, motion_scale_y f32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, frame_index u32, reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) C.VerglasDenoisePush {
	return C.vdn_build_volumetric_push(signal_w, signal_h, full_w, full_h, motion_scale_x,
		motion_scale_y, near_plane, far_plane, pre_exposure, prev_pre_exposure, frame_index,
		reset_history, reversed_z, disable_perceptual, disable_spatial)
}
