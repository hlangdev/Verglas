// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// Native V unit tests for freestanding src/verglas_denoise.v covering
// push-constant ABI size, descriptor bindings, roughness-to-history
// monotonicity, depth/normal disocclusion rejection, volumetric camera-pan
// responsiveness, and NaN/Inf/HDR sanitization guards.

module verglas_denoise

fn bits_to_f32_test(u u32) f32 {
	b := VdnF32Bits{
		u: u
	}
	return unsafe { b.f }
}

fn test_push_constant_abi_and_descriptors() {
	assert sizeof(VerglasDenoisePush) == 80
	assert vdn_push_bytes() == 80
	assert vdn_workgroup_size() == 8
	assert vdn_descriptor_count() == 10
	assert vdn_bind_curr_signal() == 0
	assert vdn_bind_curr_depth() == 1
	assert vdn_bind_prev_depth() == 2
	assert vdn_bind_motion_vec() == 3
	assert vdn_bind_normal_roughness() == 4
	assert vdn_bind_prev_normal_roughness() == 5
	assert vdn_bind_history_signal() == 6
	assert vdn_bind_history_meta() == 7
	assert vdn_bind_out_signal() == 8
	assert vdn_bind_out_meta() == 9
	assert vdn_dispatch_groups(960) == 120
	assert vdn_dispatch_groups(541) == 68
	assert vdn_dispatch_groups(0) == 0
	assert vdn_dispatch_groups(u32(0xfffffff9)) == u32(0x20000000)
	assert vdn_dispatch_groups(u32(0xffffffff)) == u32(0x20000000)
}

fn test_push_builders_and_flags() {
	sp := vdn_build_specular_push(960, 540, 1920, 1080, f32(1.0), f32(1.0), f32(0.1), f32(500.0),
		f32(1.0), f32(1.0), 42, false, true, false, false)
	assert sp.mode == vdn_mode_specular()
	assert sp.flags == vdn_flag_reversed_z()
	assert sp.signal_w == 960 && sp.signal_h == 540 && sp.full_w == 1920 && sp.full_h == 1080
	assert sp.frame_index == 42
	assert sp.max_hist_weight > f32(0.85)
	assert sp.normal_reject_pow >= f32(8.0)

	vp := vdn_build_volumetric_push(960, 540, 1920, 1080, f32(1.0), f32(1.0), f32(0.1),
		f32(500.0), f32(0.0), f32(-2.0), 7, true, false, true, true)
	expected_flags := vdn_flag_reset_history() | vdn_flag_disable_perceptual() | vdn_flag_disable_spatial()
	assert vp.mode == vdn_mode_volumetric()
	assert vp.flags == expected_flags
	assert vp.pre_exposure == f32(1.0) && vp.prev_pre_exposure == f32(1.0)
	assert vp.pan_reject_scale > sp.pan_reject_scale
	assert vp.depth_reject_rel <= sp.depth_reject_rel
}

fn test_roughness_to_history_monotonicity() {
	cap := f32(0.92)
	mirror := vdn_roughness_hist_cap(f32(0.02), cap)
	glossy := vdn_roughness_hist_cap(f32(0.30), cap)
	rough := vdn_roughness_hist_cap(f32(0.65), cap)
	matte := vdn_roughness_hist_cap(f32(0.95), cap)

	assert mirror > f32(0.90)
	assert rough < f32(0.55)
	assert mirror > glossy && glossy > rough && rough >= matte

	mut prev_w := mirror
	for step := u32(0); step <= 100; step++ {
		r := f32(step) / f32(100.0)
		cur := vdn_roughness_hist_cap(r, cap)
		assert vdn_is_finite(cur)
		assert cur >= f32(0.0) && cur <= cap
		assert cur <= prev_w + f32(0.00001)
		prev_w = cur
	}

	w_mirror := vdn_specular_hist_weight(f32(0.02), f32(1.0), f32(0.0), f32(0.0), f32(1.0), cap)
	w_rough := vdn_specular_hist_weight(f32(0.65), f32(1.0), f32(0.0), f32(0.0), f32(1.0), cap)
	assert w_mirror > w_rough + f32(0.35)
}

fn test_depth_and_normal_disocclusion_rejection() {
	// Standard Z linear depth check
	near_lin := vdn_linearize_depth(f32(0.0), f32(0.1), f32(100.0), false)
	far_lin := vdn_linearize_depth(f32(1.0), f32(0.1), f32(100.0), false)
	assert vdn_abs_f32(near_lin - f32(0.1)) < f32(0.001)
	assert vdn_abs_f32(far_lin - f32(100.0)) < f32(0.1)

	// Reversed Z linear depth check
	rev_near := vdn_linearize_depth(f32(1.0), f32(0.1), f32(100.0), true)
	rev_far := vdn_linearize_depth(f32(0.0), f32(0.1), f32(100.0), true)
	assert vdn_abs_f32(rev_near - f32(0.1)) < f32(0.001)
	assert vdn_abs_f32(rev_far - f32(100.0)) < f32(0.1)

	// Matched surface (zero disocclusion)
	d_match := vdn_disocc_weight(f32(0.90), f32(0.90), f32(0.1), f32(100.0), false, f32(0.08),
		f32(0.0), f32(1.0), f32(0.0), f32(0.0), f32(1.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), true, false)
	assert d_match < f32(0.001)
	assert !vdn_should_run_spatial(d_match, false)

	// Sharp depth step (moving prop / newly revealed background)
	d_step := vdn_disocc_weight(f32(0.90), f32(0.98), f32(0.1), f32(100.0), false, f32(0.08),
		f32(0.0), f32(1.0), f32(0.0), f32(0.0), f32(1.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), true, false)
	assert d_step > f32(0.99)
	assert vdn_should_run_spatial(d_step, false)
	assert !vdn_should_run_spatial(d_step, true)

	// Reversed-Z depth step
	d_step_rev := vdn_disocc_weight(f32(0.10), f32(0.02), f32(0.1), f32(100.0), true, f32(0.08),
		f32(0.0), f32(1.0), f32(0.0), f32(0.0), f32(1.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), true, false)
	assert d_step_rev > f32(0.99)

	// Perpendicular normal rejection at same depth
	d_norm := vdn_disocc_weight(f32(0.90), f32(0.90), f32(0.1), f32(100.0), false, f32(0.08),
		f32(0.0), f32(1.0), f32(0.0), f32(1.0), f32(0.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), true, false)
	assert d_norm > f32(0.99)

	// Out-of-bounds and reset history always return full disocclusion
	d_oob := vdn_disocc_weight(f32(0.90), f32(0.90), f32(0.1), f32(100.0), false, f32(0.08),
		f32(0.0), f32(1.0), f32(0.0), f32(0.0), f32(1.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), false, false)
	d_rst := vdn_disocc_weight(f32(0.90), f32(0.90), f32(0.1), f32(100.0), false, f32(0.08),
		f32(0.0), f32(1.0), f32(0.0), f32(0.0), f32(1.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), true, true)
	assert d_oob == f32(1.0) && d_rst == f32(1.0)

	// Full disocclusion zeroes specular history weight
	assert vdn_specular_hist_weight(f32(0.02), f32(1.0), d_step, f32(0.0), f32(1.0), f32(0.92)) == f32(0.0)
}

fn test_volumetric_pan_and_ghost_responsiveness() {
	cap := f32(0.84)
	pan_s := f32(2.2)
	w_static := vdn_volumetric_hist_weight(f32(1.0), f32(0.0), f32(0.0), pan_s, cap, f32(0.05))
	w_mid := vdn_volumetric_hist_weight(f32(1.0), f32(0.0), f32(4.0), pan_s, cap, f32(0.05))
	w_fast := vdn_volumetric_hist_weight(f32(1.0), f32(0.0), f32(16.0), pan_s, cap, f32(0.05))
	w_flux := vdn_volumetric_hist_weight(f32(1.0), f32(0.0), f32(0.0), pan_s, cap, f32(0.70))
	w_pole := vdn_volumetric_hist_weight(f32(1.0), f32(1.0), f32(1.0), pan_s, cap, f32(0.05))

	assert w_static > f32(0.80)
	assert w_mid < w_static && w_fast < w_mid
	assert w_fast < f32(0.25)
	assert w_flux < f32(0.30)
	assert w_pole == f32(0.0)
}

fn test_zero_nan_guards_on_dark_and_hdr_inputs() {
	nan_v := bits_to_f32_test(u32(0x7fc00000))
	pos_inf := bits_to_f32_test(u32(0x7f800000))
	neg_inf := bits_to_f32_test(u32(0xff800000))
	zero_f := f32(0.0)

	assert !vdn_is_finite(nan_v)
	assert !vdn_is_finite(pos_inf)
	assert !vdn_is_finite(neg_inf)
	assert vdn_is_finite(zero_f)
	assert vdn_is_finite(f32(-42.5))

	assert vdn_sanitize_hdr(nan_v) == f32(0.0)
	assert vdn_sanitize_hdr(pos_inf) == f32(0.0)
	assert vdn_sanitize_hdr(neg_inf) == f32(0.0)
	assert vdn_sanitize_hdr(f32(-5.0)) == f32(0.0)
	assert vdn_sanitize_hdr(f32(0.0)) == f32(0.0)
	assert vdn_sanitize_hdr(f32(120000.0)) == f32(65504.0)

	assert vdn_is_finite(vdn_roughness_hist_cap(nan_v, pos_inf))
	assert vdn_is_finite(vdn_pow_unit(f32(0.0), nan_v))
	assert vdn_is_finite(vdn_sqrt_pos(neg_inf))
	assert vdn_is_finite(vdn_linearize_depth(nan_v, neg_inf, pos_inf, true))
	assert vdn_is_finite(vdn_linearize_depth(f32(0.5), f32(1.0e20), f32(2.0e20), false))

	d_nan := vdn_disocc_weight(nan_v, pos_inf, zero_f, neg_inf, false, nan_v, nan_v, zero_f,
		zero_f, zero_f, zero_f, zero_f, nan_v, nan_v, pos_inf, true, false)
	assert vdn_is_finite(d_nan) && d_nan >= f32(0.0) && d_nan <= f32(1.0)

	// Huge finite normals that would overflow length-squared stay finite and bounded
	d_huge_n := vdn_disocc_weight(f32(0.5), f32(0.5), f32(0.1), f32(100.0), false, f32(0.08),
		f32(1.0e25), f32(0.0), f32(0.0), f32(1.0e25), f32(0.0), f32(0.0), f32(16.0), f32(0.10),
		f32(0.10), true, false)
	assert vdn_is_finite(d_huge_n) && d_huge_n >= f32(0.0) && d_huge_n <= f32(1.0)

	w_sp_nan := vdn_specular_hist_weight(nan_v, pos_inf, nan_v, pos_inf, neg_inf, nan_v)
	w_vl_nan := vdn_volumetric_hist_weight(neg_inf, nan_v, pos_inf, nan_v, pos_inf, nan_v)
	assert vdn_is_finite(w_sp_nan) && w_sp_nan >= f32(0.0) && w_sp_nan <= f32(1.0)
	assert vdn_is_finite(w_vl_nan) && w_vl_nan >= f32(0.0) && w_vl_nan <= f32(1.0)
}

fn test_scalar_math_helpers() {
	assert vdn_abs_f32(vdn_sqrt_pos(f32(9.0)) - f32(3.0)) < f32(0.0001)
	assert vdn_abs_f32(vdn_sqrt_pos(f32(0.25)) - f32(0.5)) < f32(0.0001)
	assert vdn_sqrt_pos(f32(-4.0)) == f32(0.0)
	assert vdn_sqrt_pos(f32(0.0)) == f32(0.0)

	assert vdn_abs_f32(vdn_ln_unit(f32(1.0))) < f32(0.0001)
	assert vdn_abs_f32(vdn_ln_unit(f32(0.5)) + f32(0.69314718)) < f32(0.001)

	assert vdn_exp_neg(f32(0.0)) == f32(1.0)
	assert vdn_exp_neg(f32(-1.0)) == f32(1.0)
	assert vdn_exp_neg(f32(45.0)) == f32(0.0)
	assert vdn_abs_f32(vdn_exp_neg(f32(0.69314718)) - f32(0.5)) < f32(0.001)

	assert vdn_pow_unit(f32(0.5), f32(2.0)) > f32(0.249) && vdn_pow_unit(f32(0.5), f32(2.0)) < f32(0.251)
	assert vdn_pow_unit(f32(1.0), f32(16.0)) == f32(1.0)
	assert vdn_pow_unit(f32(0.0), f32(16.0)) == f32(0.0)

	assert vdn_mix(f32(2.0), f32(6.0), f32(0.25)) == f32(3.0)
	assert vdn_min_f32(f32(2.0), f32(5.0)) == f32(2.0)
	assert vdn_max_f32(f32(2.0), f32(5.0)) == f32(5.0)
	assert vdn_spatial_disocc_threshold() == f32(0.25)
}
