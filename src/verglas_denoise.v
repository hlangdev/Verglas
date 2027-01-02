// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// verglas_denoise: freestanding zero-GC push-constant ABI, descriptor constants,
// and reference math for the dual-mode half-resolution temporal specular/SSR and
// volumetric light shaft denoiser compute kernel (verglas_denoise_spec.cbir).
// Zero heap allocations, zero libc/libm dependencies (-gc none -no-builtin).

module verglas_denoise

// ── Push-constant ABI (matches DenoisePush byte-for-byte, 80 bytes) ──────────

pub struct VerglasDenoisePush {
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

// ── Mode, flag, workgroup, and descriptor binding constants ──────────────────

const vdn_workgroup_size_const = u32(8)
const vdn_push_bytes_const = u32(80)
const vdn_descriptor_count_const = u32(10)

const vdn_mode_specular_const = u32(0)
const vdn_mode_volumetric_const = u32(1)

const vdn_flag_reset_history_const = u32(1)
const vdn_flag_reversed_z_const = u32(2)
const vdn_flag_disable_perceptual_const = u32(4)
const vdn_flag_disable_spatial_const = u32(8)

const vdn_bind_curr_signal_const = u32(0)
const vdn_bind_curr_depth_const = u32(1)
const vdn_bind_prev_depth_const = u32(2)
const vdn_bind_motion_vec_const = u32(3)
const vdn_bind_normal_roughness_const = u32(4)
const vdn_bind_prev_normal_roughness_const = u32(5)
const vdn_bind_history_signal_const = u32(6)
const vdn_bind_history_meta_const = u32(7)
const vdn_bind_out_signal_const = u32(8)
const vdn_bind_out_meta_const = u32(9)

union VdnF32Bits {
	f f32
	u u32
}

@[inline]
fn vdn_f32_to_bits(x f32) u32 {
	b := VdnF32Bits{
		f: x
	}
	return unsafe { b.u }
}

// ── Constant getters ─────────────────────────────────────────────────────────

@[export: 'vdn_workgroup_size']
pub fn vdn_workgroup_size() u32 {
	return vdn_workgroup_size_const
}

@[export: 'vdn_push_bytes']
pub fn vdn_push_bytes() u32 {
	return vdn_push_bytes_const
}

@[export: 'vdn_descriptor_count']
pub fn vdn_descriptor_count() u32 {
	return vdn_descriptor_count_const
}

@[export: 'vdn_mode_specular']
pub fn vdn_mode_specular() u32 {
	return vdn_mode_specular_const
}

@[export: 'vdn_mode_volumetric']
pub fn vdn_mode_volumetric() u32 {
	return vdn_mode_volumetric_const
}

@[export: 'vdn_flag_reset_history']
pub fn vdn_flag_reset_history() u32 {
	return vdn_flag_reset_history_const
}

@[export: 'vdn_flag_reversed_z']
pub fn vdn_flag_reversed_z() u32 {
	return vdn_flag_reversed_z_const
}

@[export: 'vdn_flag_disable_perceptual']
pub fn vdn_flag_disable_perceptual() u32 {
	return vdn_flag_disable_perceptual_const
}

@[export: 'vdn_flag_disable_spatial']
pub fn vdn_flag_disable_spatial() u32 {
	return vdn_flag_disable_spatial_const
}

@[export: 'vdn_bind_curr_signal']
pub fn vdn_bind_curr_signal() u32 {
	return vdn_bind_curr_signal_const
}

@[export: 'vdn_bind_curr_depth']
pub fn vdn_bind_curr_depth() u32 {
	return vdn_bind_curr_depth_const
}

@[export: 'vdn_bind_prev_depth']
pub fn vdn_bind_prev_depth() u32 {
	return vdn_bind_prev_depth_const
}

@[export: 'vdn_bind_motion_vec']
pub fn vdn_bind_motion_vec() u32 {
	return vdn_bind_motion_vec_const
}

@[export: 'vdn_bind_normal_roughness']
pub fn vdn_bind_normal_roughness() u32 {
	return vdn_bind_normal_roughness_const
}

@[export: 'vdn_bind_prev_normal_roughness']
pub fn vdn_bind_prev_normal_roughness() u32 {
	return vdn_bind_prev_normal_roughness_const
}

@[export: 'vdn_bind_history_signal']
pub fn vdn_bind_history_signal() u32 {
	return vdn_bind_history_signal_const
}

@[export: 'vdn_bind_history_meta']
pub fn vdn_bind_history_meta() u32 {
	return vdn_bind_history_meta_const
}

@[export: 'vdn_bind_out_signal']
pub fn vdn_bind_out_signal() u32 {
	return vdn_bind_out_signal_const
}

@[export: 'vdn_bind_out_meta']
pub fn vdn_bind_out_meta() u32 {
	return vdn_bind_out_meta_const
}

@[export: 'vdn_spatial_disocc_threshold']
pub fn vdn_spatial_disocc_threshold() f32 {
	return f32(0.25)
}

// ── Freestanding scalar & math helpers (zero libc / zero heap) ───────────────

@[export: 'vdn_is_finite']
pub fn vdn_is_finite(x f32) bool {
	return (vdn_f32_to_bits(x) & u32(0x7f800000)) != u32(0x7f800000)
}

@[export: 'vdn_sanitize_f32']
pub fn vdn_sanitize_f32(x f32) f32 {
	if vdn_is_finite(x) {
		return x
	}
	return f32(0.0)
}

@[export: 'vdn_clamp']
pub fn vdn_clamp(x f32, lo f32, hi f32) f32 {
	v := vdn_sanitize_f32(x)
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

@[export: 'vdn_max_f32']
pub fn vdn_max_f32(a f32, b f32) f32 {
	if a >= b {
		return a
	}
	return b
}

@[export: 'vdn_min_f32']
pub fn vdn_min_f32(a f32, b f32) f32 {
	if a <= b {
		return a
	}
	return b
}

@[export: 'vdn_abs_f32']
pub fn vdn_abs_f32(x f32) f32 {
	if x < f32(0.0) {
		return -x
	}
	return x
}

@[export: 'vdn_mix']
pub fn vdn_mix(a f32, b f32, t f32) f32 {
	return a + (b - a) * t
}

@[export: 'vdn_sanitize_hdr']
pub fn vdn_sanitize_hdr(x f32) f32 {
	return vdn_clamp(x, f32(0.0), f32(65504.0))
}

@[export: 'vdn_safe_smoothstep']
pub fn vdn_safe_smoothstep(e0 f32, e1 f32, x f32) f32 {
	e0_s := vdn_sanitize_f32(e0)
	e1_s := vdn_sanitize_f32(e1)
	span := vdn_max_f32(e1_s - e0_s, f32(0.000001))
	t := vdn_clamp((vdn_sanitize_f32(x) - e0_s) / span, f32(0.0), f32(1.0))
	return t * t * (f32(3.0) - f32(2.0) * t)
}

@[export: 'vdn_sqrt_pos']
pub fn vdn_sqrt_pos(x f32) f32 {
	s := vdn_sanitize_f32(x)
	if s <= f32(0.0) {
		return f32(0.0)
	}
	// Range-reduce into [0.5, 2.0) then run 4 Newton-Raphson iterations.
	mut v := s
	mut scale := f32(1.0)
	mut iters := u32(0)
	for v > f32(2.0) && iters < 64 {
		v *= f32(0.25)
		scale *= f32(2.0)
		iters++
	}
	for v < f32(0.5) && iters < 128 {
		v *= f32(4.0)
		scale *= f32(0.5)
		iters++
	}
	mut g := f32(0.5) * (v + f32(1.0))
	g = f32(0.5) * (g + v / g)
	g = f32(0.5) * (g + v / g)
	g = f32(0.5) * (g + v / g)
	g = f32(0.5) * (g + v / g)
	return g * scale
}

@[export: 'vdn_ln_unit']
pub fn vdn_ln_unit(x f32) f32 {
	mut v := vdn_clamp(x, f32(0.000001), f32(1.0))
	mut k := u32(0)
	for v < f32(0.70710678) && k < 24 {
		v *= f32(2.0)
		k++
	}
	t := (v - f32(1.0)) / (v + f32(1.0))
	t2 := t * t
	t4 := t2 * t2
	t6 := t4 * t2
	t8 := t4 * t4
	poly := f32(1.0) + t2 / f32(3.0) + t4 / f32(5.0) + t6 / f32(7.0) + t8 / f32(9.0)
	return f32(2.0) * t * poly - f32(k) * f32(0.69314718)
}

@[export: 'vdn_exp_neg']
pub fn vdn_exp_neg(y_in f32) f32 {
	y := vdn_sanitize_f32(y_in)
	if y <= f32(0.0) {
		return f32(1.0)
	}
	if y >= f32(40.0) {
		return f32(0.0)
	}
	ln2 := f32(0.69314718)
	inv_ln2 := f32(1.44269504)
	k := u32(y * inv_ln2)
	r := vdn_max_f32(y - f32(k) * ln2, f32(0.0))
	r2 := r * r
	r3 := r2 * r
	r4 := r2 * r2
	r5 := r4 * r
	r6 := r3 * r3
	exp_r := f32(1.0) - r + r2 * f32(0.5) - r3 / f32(6.0) + r4 / f32(24.0) - r5 / f32(120.0) +
		r6 / f32(720.0)
	mut scale := f32(1.0)
	for i := u32(0); i < k && i < 60; i++ {
		scale *= f32(0.5)
	}
	return vdn_clamp(exp_r * scale, f32(0.0), f32(1.0))
}

@[export: 'vdn_pow_unit']
pub fn vdn_pow_unit(base_v f32, exp_v f32) f32 {
	if !vdn_is_finite(base_v) || base_v <= f32(0.0) {
		return f32(0.0)
	}
	if base_v >= f32(1.0) {
		return f32(1.0)
	}
	p := vdn_clamp(exp_v, f32(1.0), f32(128.0))
	return vdn_exp_neg(p * (-vdn_ln_unit(base_v)))
}

// ── Shared denoiser math mirroring verglas_denoise_spec.cbir ─────────────────

@[export: 'vdn_linearize_depth']
pub fn vdn_linearize_depth(raw_depth f32, near_plane f32, far_plane f32, reversed_z bool) f32 {
	n := vdn_max_f32(vdn_sanitize_f32(near_plane), f32(0.0001))
	f := vdn_max_f32(vdn_sanitize_f32(far_plane), n + f32(0.001))
	d := vdn_clamp(raw_depth, f32(0.0), f32(1.0))
	mut z := d
	if reversed_z {
		z = f32(1.0) - d
	}
	n64 := f64(n)
	f64_v := f64(f)
	z64 := f64(z)
	denom64 := n64 + (1.0 - z64) * (f64_v - n64)
	denom := if denom64 > 0.000001 { denom64 } else { 0.000001 }
	return vdn_sanitize_f32(f32((n64 * f64_v) / denom))
}

@[export: 'vdn_roughness_hist_cap']
pub fn vdn_roughness_hist_cap(roughness f32, max_cap f32) f32 {
	r := vdn_clamp(roughness, f32(0.0), f32(1.0))
	cap := vdn_clamp(max_cap, f32(0.0), f32(0.96))
	curve := f32(1.0) - vdn_safe_smoothstep(f32(0.02), f32(0.85), r)
	factor := vdn_mix(f32(0.45), f32(1.0), curve * curve * f32(0.35) + curve * f32(0.65))
	return vdn_clamp(cap * factor, f32(0.0), cap)
}

@[export: 'vdn_depth_disocc_factor']
pub fn vdn_depth_disocc_factor(curr_lin f32, prev_lin f32, depth_reject_rel f32) f32 {
	c := vdn_max_f32(vdn_sanitize_f32(curr_lin), f32(0.0))
	p := vdn_max_f32(vdn_sanitize_f32(prev_lin), f32(0.0))
	thr := vdn_max_f32(vdn_sanitize_f32(depth_reject_rel), f32(0.01))
	denom := vdn_max_f32(vdn_max_f32(c, p), f32(0.01))
	rel := vdn_abs_f32(c - p) / denom
	return vdn_safe_smoothstep(thr * f32(0.45), thr * f32(1.85), rel)
}

@[export: 'vdn_disocc_weight']
pub fn vdn_disocc_weight(curr_raw_depth f32, prev_raw_depth f32, near_plane f32, far_plane f32, reversed_z bool, depth_reject_rel f32, curr_nx f32, curr_ny f32, curr_nz f32, prev_nx f32, prev_ny f32, prev_nz f32, normal_reject_pow f32, curr_roughness f32, prev_roughness f32, in_bounds bool, reset_history bool) f32 {
	if reset_history || !in_bounds {
		return f32(1.0)
	}
	curr_lin := vdn_linearize_depth(curr_raw_depth, near_plane, far_plane, reversed_z)
	prev_lin := vdn_linearize_depth(prev_raw_depth, near_plane, far_plane, reversed_z)
	mut disocc := vdn_depth_disocc_factor(curr_lin, prev_lin, depth_reject_rel)

	cnx := vdn_sanitize_f32(curr_nx)
	cny := vdn_sanitize_f32(curr_ny)
	cnz := vdn_sanitize_f32(curr_nz)
	pnx := vdn_sanitize_f32(prev_nx)
	pny := vdn_sanitize_f32(prev_ny)
	pnz := vdn_sanitize_f32(prev_nz)
	cl2 := cnx * cnx + cny * cny + cnz * cnz
	pl2 := pnx * pnx + pny * pny + pnz * pnz
	cr := vdn_clamp(curr_roughness, f32(0.0), f32(1.0))
	pr := vdn_clamp(prev_roughness, f32(0.0), f32(1.0))

	if vdn_is_finite(cl2) && vdn_is_finite(pl2) && cl2 > f32(0.0001) && pl2 > f32(0.0001) {
		inv_cl := f32(1.0) / vdn_sqrt_pos(cl2)
		inv_pl := f32(1.0) / vdn_sqrt_pos(pl2)
		ndot := vdn_clamp((cnx * pnx + cny * pny + cnz * pnz) * inv_cl * inv_pl, f32(0.0),
			f32(1.0))
		eff_pow := vdn_max_f32(vdn_sanitize_f32(normal_reject_pow) * vdn_mix(f32(1.0), f32(0.45),
			cr), f32(1.0))
		n_disocc := f32(1.0) - vdn_pow_unit(ndot, eff_pow)
		disocc = vdn_max_f32(disocc, n_disocc)

		r_disocc := vdn_safe_smoothstep(f32(0.15), f32(0.45), vdn_abs_f32(cr - pr)) * f32(0.75)
		disocc = vdn_max_f32(disocc, r_disocc)
	}

	return vdn_clamp(disocc, f32(0.0), f32(1.0))
}

@[export: 'vdn_specular_hist_weight']
pub fn vdn_specular_hist_weight(roughness f32, prev_age f32, disocc f32, vel_px f32, pan_reject_scale f32, max_cap f32) f32 {
	cap := vdn_roughness_hist_cap(roughness, max_cap)
	age := vdn_clamp(prev_age, f32(0.0), f32(1.0))
	base_w := vdn_mix(vdn_min_f32(f32(0.45), cap), cap, age)
	pan_atten := f32(1.0) / (f32(1.0) +
		vdn_max_f32(vdn_sanitize_f32(vel_px), f32(0.0)) * f32(0.025) * vdn_max_f32(vdn_sanitize_f32(pan_reject_scale), f32(0.0)))
	d := vdn_clamp(disocc, f32(0.0), f32(1.0))
	if d >= f32(0.999) {
		return f32(0.0)
	}
	return vdn_clamp(base_w * (f32(1.0) - d) * pan_atten, f32(0.0), cap)
}

@[export: 'vdn_volumetric_hist_weight']
pub fn vdn_volumetric_hist_weight(prev_age f32, disocc f32, vel_px f32, pan_reject_scale f32, max_cap f32, luma_diff f32) f32 {
	cap := vdn_clamp(max_cap, f32(0.0), f32(0.90))
	age := vdn_clamp(prev_age, f32(0.0), f32(1.0))
	base_w := vdn_mix(vdn_min_f32(f32(0.42), cap), cap, age)
	pan := vdn_clamp(vdn_max_f32(vdn_sanitize_f32(vel_px), f32(0.0)) * f32(0.045) * vdn_max_f32(vdn_sanitize_f32(pan_reject_scale),
		f32(0.0)), f32(0.0), f32(1.0))
	pan_atten := f32(1.0) - pan * f32(0.78)
	d := vdn_clamp(disocc, f32(0.0), f32(1.0))
	flux := vdn_safe_smoothstep(f32(0.22), f32(0.65), vdn_max_f32(vdn_sanitize_f32(luma_diff),
		f32(0.0))) * f32(0.72)
	if d >= f32(0.999) {
		return f32(0.0)
	}
	return vdn_clamp(base_w * (f32(1.0) - d) * pan_atten * (f32(1.0) - flux), f32(0.0), cap)
}

@[export: 'vdn_should_run_spatial']
pub fn vdn_should_run_spatial(disocc f32, disable_spatial bool) bool {
	if disable_spatial {
		return false
	}
	return vdn_clamp(disocc, f32(0.0), f32(1.0)) > vdn_spatial_disocc_threshold()
}

@[export: 'vdn_pack_flags']
pub fn vdn_pack_flags(reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) u32 {
	mut bits := u32(0)
	if reset_history {
		bits |= vdn_flag_reset_history_const
	}
	if reversed_z {
		bits |= vdn_flag_reversed_z_const
	}
	if disable_perceptual {
		bits |= vdn_flag_disable_perceptual_const
	}
	if disable_spatial {
		bits |= vdn_flag_disable_spatial_const
	}
	return bits
}

@[export: 'vdn_dispatch_groups']
pub fn vdn_dispatch_groups(dim u32) u32 {
	if dim == 0 {
		return 0
	}
	// Overflow-safe equivalent of (dim + 7) / 8: dim + 7 wraps for dim > 0xFFFFFFF8.
	return ((dim - 1) / vdn_workgroup_size_const) + 1
}

// ── Push-constant builders ───────────────────────────────────────────────────

@[export: 'vdn_build_specular_push']
pub fn vdn_build_specular_push(signal_w u32, signal_h u32, full_w u32, full_h u32, motion_scale_x f32, motion_scale_y f32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, frame_index u32, reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) VerglasDenoisePush {
	n := vdn_max_f32(vdn_sanitize_f32(near_plane), f32(0.0001))
	f := vdn_max_f32(vdn_sanitize_f32(far_plane), n + f32(0.001))
	mut pe := vdn_sanitize_f32(pre_exposure)
	if pe <= f32(0.00001) {
		pe = f32(1.0)
	}
	mut ppe := vdn_sanitize_f32(prev_pre_exposure)
	if ppe <= f32(0.00001) {
		ppe = f32(1.0)
	}
	return VerglasDenoisePush{
		signal_w:          signal_w
		signal_h:          signal_h
		full_w:            full_w
		full_h:            full_h
		motion_scale_x:    vdn_sanitize_f32(motion_scale_x)
		motion_scale_y:    vdn_sanitize_f32(motion_scale_y)
		mode:              vdn_mode_specular_const
		flags:             vdn_pack_flags(reset_history, reversed_z, disable_perceptual, disable_spatial)
		frame_index:       frame_index
		near_plane:        n
		far_plane:         f
		pre_exposure:      pe
		prev_pre_exposure: ppe
		depth_reject_rel:  f32(0.08)
		normal_reject_pow: f32(16.0)
		max_hist_weight:   f32(0.92)
		spatial_sigma_z:   f32(0.05)
		spatial_sigma_n:   f32(32.0)
		variance_gamma:    f32(1.25)
		pan_reject_scale:  f32(1.0)
	}
}

@[export: 'vdn_build_volumetric_push']
pub fn vdn_build_volumetric_push(signal_w u32, signal_h u32, full_w u32, full_h u32, motion_scale_x f32, motion_scale_y f32, near_plane f32, far_plane f32, pre_exposure f32, prev_pre_exposure f32, frame_index u32, reset_history bool, reversed_z bool, disable_perceptual bool, disable_spatial bool) VerglasDenoisePush {
	n := vdn_max_f32(vdn_sanitize_f32(near_plane), f32(0.0001))
	f := vdn_max_f32(vdn_sanitize_f32(far_plane), n + f32(0.001))
	mut pe := vdn_sanitize_f32(pre_exposure)
	if pe <= f32(0.00001) {
		pe = f32(1.0)
	}
	mut ppe := vdn_sanitize_f32(prev_pre_exposure)
	if ppe <= f32(0.00001) {
		ppe = f32(1.0)
	}
	return VerglasDenoisePush{
		signal_w:          signal_w
		signal_h:          signal_h
		full_w:            full_w
		full_h:            full_h
		motion_scale_x:    vdn_sanitize_f32(motion_scale_x)
		motion_scale_y:    vdn_sanitize_f32(motion_scale_y)
		mode:              vdn_mode_volumetric_const
		flags:             vdn_pack_flags(reset_history, reversed_z, disable_perceptual, disable_spatial)
		frame_index:       frame_index
		near_plane:        n
		far_plane:         f
		pre_exposure:      pe
		prev_pre_exposure: ppe
		depth_reject_rel:  f32(0.06)
		normal_reject_pow: f32(1.0)
		max_hist_weight:   f32(0.84)
		spatial_sigma_z:   f32(0.04)
		spatial_sigma_n:   f32(1.0)
		variance_gamma:    f32(1.45)
		pan_reject_scale:  f32(2.2)
	}
}
