// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// V unit tests verifying full V <-> freestanding libverglas C99 ABI parity.

module verglas

import math

fn approx(a f32, b f32, eps f32) bool {
	return math.abs(f64(a) - f64(b)) <= f64(eps)
}

fn identity_mat4() C.VerglasMat4 {
	mut m := C.VerglasMat4{}
	m.m[0] = 1.0
	m.m[5] = 1.0
	m.m[10] = 1.0
	m.m[15] = 1.0
	return m
}

fn make_trs_mat(tx f32, ty f32, tz f32, sx f32, sy f32, sz f32, rot_y_45 bool) [16]f32 {
	c := if rot_y_45 { f32(0.70710678) } else { f32(1.0) }
	s := if rot_y_45 { f32(0.70710678) } else { f32(0.0) }
	return [
		c * sx, 0.0, -s * sx, 0.0,
		0.0, sy, 0.0, 0.0,
		s * sz, 0.0, c * sz, 0.0,
		tx, ty, tz, 1.0,
	]!
}

fn test_c_struct_sizes() {
	assert sizeof(C.VerglasExtent) == 8
	assert sizeof(C.VerglasVec2) == 8
	assert sizeof(C.VerglasVec3) == 12
	assert sizeof(C.VerglasMat4) == 64
	assert sizeof(C.VerglasReprojectResult) == 24
	assert sizeof(C.VerglasFrameGenContext) == 48
	assert sizeof(C.VerglasColorClampResult) == 20
	assert sizeof(C.VerglasPushConstants) == 80
	assert sizeof(C.VerglasSpatialPush) == 32
	assert sizeof(C.VerglasSharpenPush) == 32
	assert sizeof(C.VerglasFrameGenPush) == 48
	assert sizeof(C.VerglasLumaPrepPush) == 32

	assert sizeof(C.VerglasPtTri) == 64
	assert sizeof(C.VerglasPtBvhNode) == 32
	assert sizeof(C.VerglasPtInstance) == 160
	assert sizeof(C.VerglasPtInstanceMeta) == 48
	assert sizeof(C.VerglasPtSceneUbo) == 304
	assert sizeof(C.VerglasPtProbe) == 64
	assert sizeof(C.VerglasPtProbeUbo) == 128
	assert sizeof(C.VerglasPtTemporalPush) == 48
	assert sizeof(C.VerglasPtAtrousPush) == 48
	assert sizeof(C.VerglasPtComposePush) == 48
	assert sizeof(C.VerglasPtQualityParams) == 28
	assert sizeof(C.VerglasRenderSettingsDecoded) == 36
	assert sizeof(C.VerglasPtPrimInfo) == 40
	assert sizeof(C.VerglasPtHitCpu) == 28

	assert sizeof(C.VerglasDenoisePush) == 80
}

fn test_abi_and_upscaling_presets() {
	assert abi_version() == 1
	assert approx(quality_scale_factor(.native_aa), 1.0, 0.0001)
	assert approx(quality_scale_factor(.quality), 1.5, 0.0001)
	assert approx(quality_scale_factor(.performance), 2.0, 0.0001)

	q1080 := scaled_extent(1920, 1080, .quality)
	assert q1080.width == 1280
	assert q1080.height == 720
	assert q1080.width % 2 == 0 && q1080.height % 2 == 0

	jit, phase := jitter_offset_scaled(3, 1280, 720, 1920, 1080)
	assert phase == jitter_phase_count(1280, 1920)
	assert jit.x >= -0.5 && jit.x <= 0.5
	assert jit.y >= -0.5 && jit.y <= 0.5

	jit_native, phase_native := jitter_offset(3, 1920, 1080)
	assert phase_native == 8
	assert jit_native.x >= -0.5 && jit_native.x <= 0.5

	ndc := jitter_ndc(3, 1280, 720, 1920, 1080)
	assert approx(ndc.x, jit.x * (2.0 / 1280.0), 0.00001)
	assert approx(ndc.y, jit.y * (2.0 / 720.0), 0.00001)

	mut proj := identity_mat4()
	apply_jitter_mat4_ndc(mut proj, 0.02, -0.03)
	assert approx(proj.m[12], 0.02, 0.00001)
	assert approx(proj.m[13], -0.03, 0.00001)

	mut proj2 := identity_mat4()
	apply_jitter_mat4(mut proj2, 0.5, -0.25, 100, 50)
	assert approx(proj2.m[12], 0.01, 0.00001)
	assert approx(proj2.m[13], -0.01, 0.00001)

	assert approx(sharpen_peak_limit(), 1.15, 0.0001)
	assert approx(sharpen_gain_from_percent(50.0), sharpen_gain(0.5), 0.0001)
}

fn test_reprojection_clamp_and_stability() {
	assert approx(linearize_depth(0.0, 0.1, 1000.0, false), 0.1, 0.0001)
	assert approx(depth_delta_confidence(10.0, 10.0, 0.05), 1.0, 0.0001)
	assert approx(depth_delta_confidence(10.0, 40.0, 0.05), 0.0, 0.0001)

	rep := reproject_uv(0.5, 0.5, 0.04, -0.02, 1.0, 1.0, 0.5, 0.5)
	assert rep.valid
	assert approx(rep.prev_uv_x, 0.54, 0.0001)
	assert approx(rep.prev_uv_y, 0.48, 0.0001)

	id := identity_mat4()
	unp := unproject_reproject(0.25, 0.75, 0.5, &id, &id)
	assert unp.valid
	assert approx(unp.prev_uv_x, 0.25, 0.0001)
	assert approx(unp.prev_uv_y, 0.75, 0.0001)

	ycocg := rgb_to_ycocg(0.75, 0.40, 0.20)
	rgb := ycocg_to_rgb(ycocg.x, ycocg.y, ycocg.z)
	assert approx(rgb.x, 0.75, 0.001)
	assert approx(rgb.y, 0.40, 0.001)
	assert approx(rgb.z, 0.20, 0.001)

	samples := [f32(0.4), 0.5, 0.6, 0.45, 0.55, 0.65, 0.35, 0.45, 0.55]
	clamped := temporal_clamp_ycocg(0.9, 0.9, 0.9, samples, 1.0, 10.0, 10.0, 0.0, 0.0)
	assert !clamped.disoccluded
	assert clamped.r >= 0.0 && clamped.r < 0.9
	assert clamped.blend_weight > 0.0 && clamped.blend_weight < 1.0

	assert approx(pre_exposure_ratio(2.0, 1.0), 2.0, 0.0001)
	assert approx(karis_weight(0.0, 0.0, 0.0), 1.0, 0.0001)
	assert karis_weight(4.0, 4.0, 4.0) < 0.3
	assert velocity_factor_weight(4.0, 0.8, 0.0) > 0.5
	assert approx(disocclusion_accum(0.01, 0.15, 0.9), 0.9, 0.0001)
	assert approx(disocclusion_accum(0.20, 0.15, 0.9), 0.0, 0.0001)
}

fn test_framegen_and_push_constants() {
	assert !detect_scene_cut(0.50, 0.51, 0.02, 0.35, 0.25)
	assert detect_scene_cut(0.10, 0.90, 0.02, 0.35, 0.25)

	mut fg := fg_init(true, 0.35, 0.25)
	s0 := fg_step(mut fg, 0.50, 0.05, 8.33, 0.92)
	s1 := fg_step(mut fg, 0.51, 0.05, 8.33, 0.92)
	s2 := fg_step(mut fg, 0.51, 0.05, 8.33, 0.92)
	assert s0 == .ready
	assert s1 == .interpolated
	assert s2 == .interpolated

	fg_force_reset(mut fg)
	assert fg.state == u32(FrameGenState.reset_on_cut)
	fg_set_enabled(mut fg, false)
	assert fg_step(mut fg, 0.51, 0.05, 8.33, 0.92) == .disabled

	pc := build_push_constants(1280, 720, 1920, 1080, 7, 0.6, 8.33, 0, 0.1, 1000.0)
	assert pc.render_width == 1280
	assert pc.output_width == 1920
	assert pc.frame_index == 7

	pce := build_temporal_push_ex(1280, 720, 1920, 1080, 8, 0.5, 8.33, 1, 0.1, 1000.0, 2.0,
		1.5, 0.75, 0.20)
	assert pce.reset_history == 1
	assert approx(pce.pre_exposure, 2.0, 0.0001)
	assert approx(pce.prev_pre_exposure, 1.5, 0.0001)
	assert approx(pce.velocity_factor, 0.75, 0.0001)
	assert approx(pce.min_disocc_accum, 0.20, 0.0001)
}

fn test_fast_rt_presets_settings_bvh_and_probes() {
	assert pt_flag_double_sided() == 1
	assert pt_flag_cast_shadow() == 2
	assert pt_flag_emissive() == 4
	assert pt_rt_all() == (pt_rt_shadows() | pt_rt_reflections() | pt_rt_gi())
	assert pt_probe_count() == 20480
	assert approx(pt_probe_c0_spacing(), 2.25, 0.001)
	assert approx(pt_probe_c1_spacing(), 6.75, 0.001)

	high := pt_quality_preset(.high)
	assert high.mode == .high
	assert high.full_res
	assert high.checkerboard
	assert high.atrous_iters == 3

	ultra := pt_quality_preset(.ultra)
	assert ultra.mode == .ultra
	assert ultra.full_res
	assert !ultra.checkerboard
	assert ultra.atrous_iters == 3

	packed := pt_pack_render_settings(2, 1, 65, true, 5, 3, 4, pt_rt_shadows() | pt_rt_gi(), true)
	dec := pt_decode_render_settings(packed)
	assert dec.scale_qual == 2
	assert dec.aa_backend == 1
	assert dec.sharpen_pct == 65
	assert dec.drs_enabled
	assert dec.drs_target_fps == 120
	assert dec.gfx_preset == 3
	assert dec.rt_quality == 4
	assert dec.rt_flags == (pt_rt_shadows() | pt_rt_gi())
	assert dec.rt_flags_explicit

	assert pt_f32_to_u32_bits(pt_u32_to_f32_bits(0x3f800000)) == 0x3f800000

	r2 := pt_r2_sample(17)
	assert r2.x >= 0.0 && r2.x < 1.0
	assert r2.y >= 0.0 && r2.y < 1.0

	// Full BLAS + TLAS + CPU trace round-trip through V wrappers
	verts_f32 := [
		f32(-0.5), -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5, -0.5, -0.5, 0.5, -0.5,
		-0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 0.5,
	]
	mut vert_bytes := []u8{len: verts_f32.len * 4}
	unsafe { vmemcpy(&vert_bytes[0], &verts_f32[0], vert_bytes.len) }
	indices := [
		u32(4), 5, 6, 4, 6, 7, 1, 0, 3, 1, 3, 2,
		5, 1, 2, 5, 2, 6, 0, 4, 7, 0, 7, 3,
		7, 6, 2, 7, 2, 3, 0, 1, 5, 0, 5, 4,
	]
	mut bnodes := []C.VerglasPtBvhNode{len: 32}
	mut btris := []C.VerglasPtTri{len: 16}
	mut sp := []C.VerglasPtPrimInfo{}
	mut st := []C.VerglasPtTri{}
	bn, tri_cnt := pt_build_blas(vert_bytes, 8, 12, indices, mut bnodes, mut btris, mut sp, mut st)
	assert bn >= 3 && tri_cnt == 12

	mut in_insts := []C.VerglasPtInstance{len: 2}
	mut out_insts := []C.VerglasPtInstance{len: 2}
	mut tnodes := []C.VerglasPtBvhNode{len: 16}

	m0 := make_trs_mat(0.0, 0.0, -4.0, 1.0, 1.0, 1.0, false)
	assert pt_fill_instance_xform(m0, Vec3{-0.5, -0.5, -0.5}, Vec3{0.5, 0.5, 0.5}, mut in_insts[0])
	in_insts[0].nrm_r2[3] = pt_u32_to_f32_bits(pt_flag_cast_shadow())
	in_insts[0].aabb_min_id[3] = pt_u32_to_f32_bits(10)

	m1 := make_trs_mat(5.0, 0.0, -4.0, 1.0, 2.0, 1.0, true)
	assert pt_fill_instance_xform(m1, Vec3{-0.5, -0.5, -0.5}, Vec3{0.5, 0.5, 0.5}, mut in_insts[1])
	in_insts[1].nrm_r2[3] = pt_u32_to_f32_bits(0)
	in_insts[1].aabb_min_id[3] = pt_u32_to_f32_bits(20)

	tn := pt_build_tlas(in_insts, mut tnodes, mut out_insts, mut sp)
	assert tn >= 1

	h0 := pt_trace_tlas_cpu(Vec3{0, 0, 0}, Vec3{0, 0, -1}, 0.001, 100.0, tnodes, tn, out_insts,
		bnodes, btris, false)
	assert h0.hit
	assert approx(h0.t, 3.5, 0.002)
	assert approx(h0.nz, 1.0, 0.01)

	h_skip := pt_trace_tlas_cpu(Vec3{5, 0, 0}, Vec3{0, 0, -1}, 0.001, 100.0, tnodes, tn, out_insts,
		bnodes, btris, true)
	assert !h_skip.hit

	// Probe cascade snapping & updates
	snap := pt_probe_snap_origin(Vec3{0.0, 2.0, 0.0}, pt_probe_c0_spacing())
	assert snap[0] == -16 && snap[1] == -4 && snap[2] == -16

	mut c0 := [4]i32{}
	mut c1 := [4]i32{}
	mut c0p := [4]i32{}
	mut c1p := [4]i32{}
	assert pt_update_probe_cascades(Vec3{0.0, 2.0, 0.0}, mut c0, mut c1, mut c0p, mut c1p, true) == 20480
	assert pt_update_probe_cascades(Vec3{0.4, 2.0, 0.4}, mut c0, mut c1, mut c0p, mut c1p, false) == 0
	assert pt_update_probe_cascades(Vec3{2.75, 2.0, 0.4}, mut c0, mut c1, mut c0p, mut c1p, false) == 320

	// Constant radiance L = (1, 1, 1) over sphere -> normalized Lambertian E(n)/pi = 1.0.
	mut probe := C.VerglasPtProbe{}
	w := f32((4.0 * math.pi) / 6.0)
	pt_sh_accum_dir(mut probe, 1, 0, 0, 1, 1, 1, w)
	pt_sh_accum_dir(mut probe, -1, 0, 0, 1, 1, 1, w)
	pt_sh_accum_dir(mut probe, 0, 1, 0, 1, 1, 1, w)
	pt_sh_accum_dir(mut probe, 0, -1, 0, 1, 1, 1, w)
	pt_sh_accum_dir(mut probe, 0, 0, 1, 1, 1, 1, w)
	pt_sh_accum_dir(mut probe, 0, 0, -1, 1, 1, 1, w)
	irr := pt_sh_eval_irradiance(&probe, 0, 1, 0)
	assert approx(irr.x, 1.0, 0.02)
	assert approx(irr.y, 1.0, 0.02)
	assert approx(irr.z, 1.0, 0.02)
}

fn test_denoise_wrappers() {
	assert denoise_workgroup_size() == 8
	assert denoise_push_bytes() == 80
	assert denoise_descriptor_count() == 10
	assert denoise_dispatch_groups(1920) == 240
	assert denoise_pack_flags(true, true, false, false) == (denoise_flag_reset_history() | denoise_flag_reversed_z())

	sp := denoise_build_specular_push(960, 540, 1920, 1080, 1.0, 1.0, 0.1, 1000.0, 1.0, 1.0,
		12, true, false, false, false)
	assert sp.signal_w == 960 && sp.mode == denoise_mode_specular()
	assert sp.flags == denoise_flag_reset_history()

	vp := denoise_build_volumetric_push(960, 540, 1920, 1080, 1.0, 1.0, 0.1, 1000.0, 1.0, 1.0,
		12, false, true, false, true)
	assert vp.mode == denoise_mode_volumetric()
	assert vp.flags == (denoise_flag_reversed_z() | denoise_flag_disable_spatial())
}
