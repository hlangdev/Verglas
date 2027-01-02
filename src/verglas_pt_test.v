// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// Native V unit tests for freestanding src/verglas_pt.v (2-level SAH BVH,
// Cascaded L1 SH Probe Volume, R2 sampling, presets, settings codec, and CPU tracer).

module verglas_pt

import math

fn near_f(a f32, b f32, eps f32) bool {
	return math.abs(f64(a) - f64(b)) <= f64(eps)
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

fn test_verglas_pt_abi_and_presets() {
	assert sizeof(VerglasPtTri) == 64
	assert sizeof(VerglasPtBvhNode) == 32
	assert sizeof(VerglasPtInstance) == 160
	assert sizeof(VerglasPtInstanceMeta) == 48
	assert sizeof(VerglasPtSceneUbo) == 304
	assert sizeof(VerglasPtProbe) == 64
	assert sizeof(VerglasPtProbeUbo) == 128
	assert sizeof(VerglasPtTemporalPush) == 48
	assert sizeof(VerglasPtAtrousPush) == 48
	assert sizeof(VerglasPtComposePush) == 48
	assert sizeof(VerglasPtQualityParams) == 28
	assert sizeof(VerglasRenderSettingsDecoded) == 36
	assert sizeof(VerglasPtPrimInfo) == 40
	assert sizeof(VerglasPtHitCpu) == 28

	assert verglas_pt_rt_all() == (verglas_pt_rt_shadows() | verglas_pt_rt_reflections() | verglas_pt_rt_gi())
	assert verglas_pt_probe_count() == 20480
	assert near_f(verglas_pt_probe_c0_spacing(), 2.25, 0.0001)
	assert near_f(verglas_pt_probe_c1_spacing(), 6.75, 0.0001)

	q0 := verglas_pt_quality_params(0)
	assert q0.spp == 0 && q0.max_bounces == 0 && q0.checkerboard == 0

	q1 := verglas_pt_quality_params(1)
	assert q1.spp == 1 && q1.full_res == 0 && q1.checkerboard == 1 && q1.atrous_iters == 2

	q2 := verglas_pt_quality_params(2)
	assert q2.spp == 1 && q2.full_res == 0 && q2.checkerboard == 0 && q2.atrous_iters == 3

	q3 := verglas_pt_quality_params(3)
	assert q3.spp == 1 && q3.full_res == 1 && q3.checkerboard == 1 && q3.atrous_iters == 3

	q4 := verglas_pt_quality_params(4)
	assert q4.spp == 1 && q4.full_res == 1 && q4.checkerboard == 0 && q4.atrous_iters == 3
}

fn test_verglas_pt_r2_and_settings_codec() {
	mut q00 := u32(0)
	mut q10 := u32(0)
	mut q01 := u32(0)
	mut q11 := u32(0)
	for i := u32(0); i < 128; i++ {
		mut rx := f32(0.0)
		mut ry := f32(0.0)
		verglas_pt_r2_sample(i, &rx, &ry)
		assert rx >= 0.0 && rx < 1.0
		assert ry >= 0.0 && ry < 1.0
		if rx < 0.5 && ry < 0.5 {
			q00++
		} else if rx >= 0.5 && ry < 0.5 {
			q10++
		} else if rx < 0.5 && ry >= 0.5 {
			q01++
		} else {
			q11++
		}
	}
	assert q00 >= 28 && q10 >= 28 && q01 >= 28 && q11 >= 28

	packed := verglas_pt_pack_render_settings(2, 3, 80, 1, 5, 4, 3, verglas_pt_rt_shadows() | verglas_pt_rt_reflections(),
		1)
	dec := verglas_pt_decode_render_settings(packed)
	assert dec.scale_qual == 2
	assert dec.aa_backend == 3
	assert dec.sharpen_pct == 80
	assert dec.drs_enabled == 1
	assert dec.drs_target_fps == 120
	assert dec.gfx_preset == 4
	assert dec.rt_quality == 3
	assert dec.rt_flags == 3
	assert dec.rt_flags_explicit == 1

	// Legacy implicit RT flags (bit 19 == 0)
	leg_pt := (u32(4) << 24) | (u32(4) << 20) | (u32(3) << 16) | (u32(80) << 8) | u32(5)
	d_leg := verglas_pt_decode_render_settings(leg_pt)
	assert d_leg.rt_quality == 4
	assert d_leg.rt_flags == verglas_pt_rt_all()
}

fn test_verglas_pt_bvh_and_cpu_tracer() {
	mut verts := [
		f32(-0.5), -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5, -0.5, -0.5, 0.5, -0.5,
		-0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 0.5,
	]!
	mut indices := [
		u32(4), 5, 6, 4, 6, 7, 1, 0, 3, 1, 3, 2,
		5, 1, 2, 5, 2, 6, 0, 4, 7, 0, 7, 3,
		7, 6, 2, 7, 2, 3, 0, 1, 5, 0, 5, 4,
	]!

	mut bnodes := [32]VerglasPtBvhNode{}
	mut btris := [16]VerglasPtTri{}
	mut built_tris := u32(0)
	bn := verglas_pt_build_blas(unsafe { &u8(&verts[0]) }, 8, 12, unsafe { &indices[0] }, 36,
		unsafe { &bnodes[0] }, 32, unsafe { &btris[0] }, 16, &built_tris, unsafe { nil },
		unsafe { nil })
	assert bn >= 3 && built_tris == 12

	mut in_insts := [3]VerglasPtInstance{}
	mut out_insts := [3]VerglasPtInstance{}
	mut tnodes := [16]VerglasPtBvhNode{}

	mut m0 := make_trs_mat(0.0, 0.0, -4.0, 1.0, 1.0, 1.0, false)
	assert verglas_pt_fill_instance_xform(unsafe { &m0[0] }, -0.5, -0.5, -0.5, 0.5, 0.5, 0.5,
		unsafe { &in_insts[0] }) == 1
	in_insts[0].nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_cast_shadow())
	in_insts[0].aabb_min_id[3] = verglas_pt_u32_to_f32_bits(100)

	mut m1 := make_trs_mat(5.0, 0.0, -4.0, 1.0, 2.0, 1.0, true)
	assert verglas_pt_fill_instance_xform(unsafe { &m1[0] }, -0.5, -0.5, -0.5, 0.5, 0.5, 0.5,
		unsafe { &in_insts[1] }) == 1
	in_insts[1].nrm_r2[3] = verglas_pt_u32_to_f32_bits(0)
	in_insts[1].aabb_min_id[3] = verglas_pt_u32_to_f32_bits(200)

	tn := verglas_pt_build_tlas(unsafe { &in_insts[0] }, 2, unsafe { &tnodes[0] }, 16,
		unsafe { &out_insts[0] }, unsafe { nil })
	assert tn >= 1

	h0 := verglas_pt_trace_tlas_cpu(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0)
	assert h0.hit == 1
	assert near_f(h0.t, 3.5, 0.002)
	assert near_f(h0.nz, 1.0, 0.01)

	h_rot := verglas_pt_trace_tlas_cpu(5.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0)
	assert h_rot.hit == 1
	assert near_f(h_rot.t, 3.2929, 0.01)

	h_skip := verglas_pt_trace_tlas_cpu(5.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 1)
	assert h_skip.hit == 0

	h_occ := verglas_pt_trace_tlas_cpu(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 1)
	assert h_occ.hit == 1

	// Nil safety & degenerate triangle filtering
	assert verglas_pt_build_blas(unsafe { nil }, 0, 12, unsafe { nil }, 0, unsafe { nil }, 0,
		unsafe { nil }, 0, unsafe { nil }, unsafe { nil }, unsafe { nil }) == 0
	assert verglas_pt_build_tlas(unsafe { nil }, 0, unsafe { nil }, 0, unsafe { nil },
		unsafe { nil }) == 0
}

fn test_verglas_pt_64_instance_tlas() {
	mut dv := [
		f32(0.0), 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
		-1.0, -1.0, 0.0, 1.0, -1.0, 0.0, 0.0, 1.0, 0.0,
	]!
	mut di := [u32(0), 1, 2, 3, 4, 5]!
	mut dn := [8]VerglasPtBvhNode{}
	mut dt := [4]VerglasPtTri{}
	mut dt_cnt := u32(0)
	dnc := verglas_pt_build_blas(unsafe { &u8(&dv[0]) }, 6, 12, unsafe { &di[0] }, 6,
		unsafe { &dn[0] }, 8, unsafe { &dt[0] }, 4, &dt_cnt, unsafe { nil }, unsafe { nil })
	assert dnc == 1 && dt_cnt == 1

	mut in64 := [64]VerglasPtInstance{}
	mut out64 := [64]VerglasPtInstance{}
	mut nodes64 := [128]VerglasPtBvhNode{}
	for gx := u32(0); gx < 8; gx++ {
		for gz := u32(0); gz < 8; gz++ {
			idx := gx * 8 + gz
			mut m := make_trs_mat(f32(gx) * 4.0, 0.0, -4.0 - f32(gz) * 4.0, 1.0, 1.0, 1.0, false)
			_ = verglas_pt_fill_instance_xform(unsafe { &m[0] }, -1.0, -1.0, -0.1, 1.0, 1.0, 0.1,
				unsafe { &in64[idx] })
			in64[idx].nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_cast_shadow())
			in64[idx].aabb_min_id[3] = verglas_pt_u32_to_f32_bits(idx)
		}
	}
	tn64 := verglas_pt_build_tlas(unsafe { &in64[0] }, 64, unsafe { &nodes64[0] }, 128,
		unsafe { &out64[0] }, unsafe { nil })
	assert tn64 >= 31

	h50 := verglas_pt_trace_tlas_cpu(20.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 200.0,
		unsafe { &nodes64[0] }, tn64, unsafe { &out64[0] }, unsafe { &dn[0] }, unsafe { &dt[0] },
		0)
	assert h50.hit == 1
	assert near_f(h50.t, 4.0, 0.01)
	assert verglas_pt_f32_to_u32_bits(out64[h50.inst_idx].aabb_min_id[3]) == 40
}

fn test_verglas_pt_l1_sh_probes() {
	idx_neg := verglas_pt_probe_toroidal_idx(0, -1, -1, -1)
	assert idx_neg == (9 * 32 + 31) * 32 + 31

	mut c0 := [4]i32{}
	mut c1 := [4]i32{}
	mut c0p := [4]i32{}
	mut c1p := [4]i32{}
	assert verglas_pt_update_probe_cascades(0.0, 2.0, 0.0, unsafe { &c0[0] }, unsafe { &c1[0] },
		unsafe { &c0p[0] }, unsafe { &c1p[0] }, 1) == 20480
	assert verglas_pt_update_probe_cascades(0.4, 2.0, 0.4, unsafe { &c0[0] }, unsafe { &c1[0] },
		unsafe { &c0p[0] }, unsafe { &c1p[0] }, 0) == 0
	assert verglas_pt_update_probe_cascades(2.75, 2.0, 0.4, unsafe { &c0[0] }, unsafe { &c1[0] },
		unsafe { &c0p[0] }, unsafe { &c1p[0] }, 0) == 320

	mut pr := VerglasPtProbe{
		meta: [f32(1.0), 10.0, 1.0, 0.0]!
	}
	n_dirs := u32(512)
	sw := f32((4.0 * 3.14159265) / f64(n_dirs))
	ga := f64(2.39996323)
	for di := u32(0); di < n_dirs; di++ {
		u := (f64(di) + 0.5) / f64(n_dirs)
		y := 1.0 - 2.0 * u
		r_xz := math.sqrt(1.0 - y * y)
		phi := ga * f64(di)
		if y > 0.0 {
			verglas_pt_sh_accum_dir(&pr, f32(r_xz * math.cos(phi)), f32(y),
				f32(r_xz * math.sin(phi)), 1.0, 1.0, 1.0, sw)
		}
	}
	mut rgb := [3]f32{}
	verglas_pt_sh_eval_irradiance(&pr, 0.0, 1.0, 0.0, unsafe { &rgb[0] })
	assert near_f(rgb[0], 1.0, 0.03)
	verglas_pt_sh_eval_irradiance(&pr, 1.0, 0.0, 0.0, unsafe { &rgb[0] })
	assert near_f(rgb[0], 0.5, 0.03)
	verglas_pt_sh_eval_irradiance(&pr, 0.0, -1.0, 0.0, unsafe { &rgb[0] })
	assert rgb[0] >= 0.0 && rgb[0] < 0.04
}

fn test_verglas_pt_edge_cases_and_hardening() {
	nan32 := verglas_pt_u32_to_f32_bits(u32(0x7fc00000))
	pinf32 := verglas_pt_u32_to_f32_bits(u32(0x7f800000))
	ninf32 := verglas_pt_u32_to_f32_bits(u32(0xff800000))

	// R2 sample at u32 max and nil pointers
	mut rx := f32(-1.0)
	mut ry := f32(-1.0)
	verglas_pt_r2_sample(u32(0xffffffff), &rx, &ry)
	assert rx >= 0.0 && rx < 1.0 && !math.is_nan(f64(rx))
	assert ry >= 0.0 && ry < 1.0 && !math.is_nan(f64(ry))
	verglas_pt_r2_sample(u32(0xfffffffe), &rx, &ry)
	assert rx >= 0.0 && rx < 1.0 && !math.is_nan(f64(rx))
	assert ry >= 0.0 && ry < 1.0 && !math.is_nan(f64(ry))
	verglas_pt_r2_sample(42, unsafe { nil }, unsafe { nil })

	// Render-settings codec overflow / wraparound & preset clamping
	qmax := verglas_pt_quality_params(u32(0xffffffff))
	assert qmax.mode == 4 && qmax.spp == 1 && qmax.full_res == 1

	p_ovf := verglas_pt_pack_render_settings(8, 3, u32(0xffffffff), 1, 9, 8, 8, u32(0xffffffff), 1)
	d_ovf := verglas_pt_decode_render_settings(p_ovf)
	assert d_ovf.scale_qual == 5
	assert d_ovf.aa_backend == 3
	assert d_ovf.sharpen_pct == 100
	assert d_ovf.drs_enabled == 1
	assert d_ovf.drs_fps_code == 0
	assert d_ovf.drs_target_fps == 60
	assert d_ovf.gfx_preset == 4
	assert d_ovf.rt_quality == 4
	assert d_ovf.rt_flags == verglas_pt_rt_all()
	assert d_ovf.rt_flags_explicit == 1

	p_explicit_zero := verglas_pt_pack_render_settings(6, 0, 101, 0, 7, 5, 5, 0, 1)
	d_ez := verglas_pt_decode_render_settings(p_explicit_zero)
	assert d_ez.scale_qual == 5
	assert d_ez.sharpen_pct == 100
	assert d_ez.drs_fps_code == 0
	assert d_ez.drs_target_fps == 60
	assert d_ez.gfx_preset == 4
	assert d_ez.rt_quality == 0
	assert d_ez.rt_flags == 0
	assert d_ez.rt_flags_explicit == 1

	// Decode clamps raw quality 6 and 7 to 5
	assert verglas_pt_decode_render_settings(6).scale_qual == 5
	assert verglas_pt_decode_render_settings(7).scale_qual == 5
	assert verglas_pt_decode_render_settings(0).sharpen_pct == 75

	// Degenerate, collinear, repeated-index, OOB-index, NaN/Inf, and centroid-overflow triangles
	mut bad_verts := [
		f32(0.0), 0.0, 0.0,
		1.0, 0.0, 0.0,
		2.0, 0.0, 0.0,
		nan32, 0.0, 0.0,
		pinf32, 1.0, 0.0,
		ninf32, 0.0, 1.0,
		f32(2.0e38), 0.0, 0.0,
		f32(2.0e38) + 1.0, 0.0, 0.0,
		f32(2.0e38), 1.0, 0.0,
	]!
	mut bad_indices := [
		u32(0), 1, 2,
		0, 0, 1,
		0, 3, 4,
		0, 5, 1,
		6, 7, 8,
		0, 1, 99,
	]!
	mut bnodes := [16]VerglasPtBvhNode{}
	mut btris := [8]VerglasPtTri{}
	mut built_tris := u32(77)
	assert verglas_pt_build_blas(unsafe { &u8(&bad_verts[0]) }, 9, 12, unsafe { &bad_indices[0] },
		18, unsafe { &bnodes[0] }, 16, unsafe { &btris[0] }, 8, &built_tris, unsafe { nil },
		unsafe { nil }) == 0
	assert built_tris == 0

	// Valid triangle with zero max_nodes / max_tris must return 0 and not write out_tri_count
	mut tri_v := [f32(0.0), 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]!
	mut tri_i := [u32(0), 1, 2]!
	built_tris = 99
	assert verglas_pt_build_blas(unsafe { &u8(&tri_v[0]) }, 3, 12, unsafe { &tri_i[0] }, 3,
		unsafe { &bnodes[0] }, 0, unsafe { &btris[0] }, 8, &built_tris, unsafe { nil },
		unsafe { nil }) == 0
	assert built_tris == 0
	assert verglas_pt_build_blas(unsafe { &u8(&tri_v[0]) }, 3, 12, unsafe { &tri_i[0] }, 3,
		unsafe { &bnodes[0] }, 16, unsafe { &btris[0] }, 0, &built_tris, unsafe { nil },
		unsafe { nil }) == 0
	assert built_tris == 0
	assert verglas_pt_build_blas(unsafe { &u8(&tri_v[0]) }, 3, 8, unsafe { &tri_i[0] }, 3,
		unsafe { &bnodes[0] }, 16, unsafe { &btris[0] }, 8, &built_tris, unsafe { nil },
		unsafe { nil }) == 0

	// Transform validation leaves dst untouched on singular, NaN/Inf, or inverted local AABB
	mut sentinel := VerglasPtInstance{}
	sentinel.aabb_min_id[3] = 42.0
	mut singular_m := [16]f32{}
	singular_m[15] = 1.0
	assert verglas_pt_fill_instance_xform(unsafe { &singular_m[0] }, -1.0, -1.0, -1.0, 1.0, 1.0,
		1.0, &sentinel) == 0
	assert near_f(sentinel.aabb_min_id[3], 42.0, 0.0)

	mut nan_m := make_trs_mat(0.0, 0.0, 0.0, 1.0, 1.0, 1.0, false)
	nan_m[0] = nan32
	assert verglas_pt_fill_instance_xform(unsafe { &nan_m[0] }, -1.0, -1.0, -1.0, 1.0, 1.0, 1.0,
		&sentinel) == 0
	mut inf_m := make_trs_mat(pinf32, 0.0, 0.0, 1.0, 1.0, 1.0, false)
	assert verglas_pt_fill_instance_xform(unsafe { &inf_m[0] }, -1.0, -1.0, -1.0, 1.0, 1.0, 1.0,
		&sentinel) == 0
	mut id_m := make_trs_mat(0.0, 0.0, -200.0, 1.0, 1.0, 1.0, false)
	assert verglas_pt_fill_instance_xform(unsafe { &id_m[0] }, 1.0, -1.0, -1.0, -1.0, 1.0, 1.0,
		&sentinel) == 0
	assert verglas_pt_fill_instance_xform(unsafe { &id_m[0] }, nan32, -1.0, -1.0, 1.0, 1.0, 1.0,
		&sentinel) == 0
	assert near_f(sentinel.aabb_min_id[3], 42.0, 0.0)

	// TLAS rejects NaN/Inf/inverted AABBs and >256 instances with nil scratch
	mut bad_inst := VerglasPtInstance{}
	bad_inst.aabb_min_id = [nan32, 0.0, 0.0, 0.0]!
	bad_inst.aabb_max_pad = [1.0, 1.0, 1.0, 0.0]!
	mut out_insts := [2]VerglasPtInstance{}
	mut tnodes := [8]VerglasPtBvhNode{}
	assert verglas_pt_build_tlas(&bad_inst, 1, unsafe { &tnodes[0] }, 8, unsafe { &out_insts[0] },
		unsafe { nil }) == 0
	bad_inst.aabb_min_id = [f32(2.0), 0.0, 0.0, 0.0]!
	assert verglas_pt_build_tlas(&bad_inst, 1, unsafe { &tnodes[0] }, 8, unsafe { &out_insts[0] },
		unsafe { nil }) == 0
	bad_inst.aabb_min_id = [f32(0.0), 0.0, 0.0, 0.0]!
	bad_inst.aabb_max_pad = [pinf32, 1.0, 1.0, 0.0]!
	assert verglas_pt_build_tlas(&bad_inst, 1, unsafe { &tnodes[0] }, 8, unsafe { &out_insts[0] },
		unsafe { nil }) == 0
	mut inst257 := [257]VerglasPtInstance{}
	assert verglas_pt_build_tlas(unsafe { &inst257[0] }, 257, unsafe { &tnodes[0] }, 8,
		unsafe { &out_insts[0] }, unsafe { nil }) == 0

	// Valid scene for grazing parallel-ray, huge tmax, and invalid-ray tests
	mut quad_v := [f32(0.0), -1.0, 0.0, 1.0, -1.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0]!
	mut quad_i := [u32(0), 1, 2, 0, 2, 3]!
	assert verglas_pt_build_blas(unsafe { &u8(&quad_v[0]) }, 4, 12, unsafe { &quad_i[0] }, 6,
		unsafe { &bnodes[0] }, 16, unsafe { &btris[0] }, 8, &built_tris, unsafe { nil },
		unsafe { nil }) >= 1
	assert built_tris == 2

	mut inst_ok := VerglasPtInstance{}
	assert verglas_pt_fill_instance_xform(unsafe { &id_m[0] }, 0.0, -1.0, -0.05, 1.0, 1.0, 0.05,
		&inst_ok) == 1
	inst_ok.nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_cast_shadow())
	tn := verglas_pt_build_tlas(&inst_ok, 1, unsafe { &tnodes[0] }, 8, unsafe { &out_insts[0] },
		unsafe { nil })
	assert tn == 1

	// Grazing parallel ray at x = 1.0 - 1e-6, z = -200 (fails under clamped 1e8 safe_inv)
	h_graze := verglas_pt_trace_tlas_cpu(f32(1.0) - f32(1.0e-6), 0.0, 0.0, 0.0, 0.0, -1.0, 0.001,
		f32(1.0e35), unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0)
	assert h_graze.hit == 1
	assert near_f(h_graze.t, 200.0, 0.01)

	// Invalid rays & empty scene
	assert verglas_pt_trace_tlas_cpu(0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.001, 500.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0).hit == 0
	assert verglas_pt_trace_tlas_cpu(nan32, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 500.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0).hit == 0
	assert verglas_pt_trace_tlas_cpu(0.5, 0.0, 0.0, pinf32, 0.0, -1.0, 0.001, 500.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0).hit == 0
	assert verglas_pt_trace_tlas_cpu(0.5, 0.0, 0.0, 0.0, 0.0, -1.0, 500.0, 100.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0).hit == 0
	assert verglas_pt_trace_tlas_cpu(0.5, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 500.0,
		unsafe { &tnodes[0] }, 0, unsafe { &out_insts[0] }, unsafe { &bnodes[0] },
		unsafe { &btris[0] }, 0).hit == 0
	assert verglas_pt_trace_tlas_cpu(0.5, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 500.0,
		unsafe { nil }, 1, unsafe { nil }, unsafe { nil }, unsafe { nil }, 0).hit == 0

	// Probe grid coordinate clamping & overflow safety
	i32_min := i32(-2147483647 - 1)
	i32_max := i32(2147483647)
	assert verglas_pt_probe_toroidal_idx(2, 0, 0, 0) < verglas_pt_probe_count()
	assert verglas_pt_probe_toroidal_idx(u32(0xffffffff), i32_min, i32_min, i32_min) < verglas_pt_probe_count()
	assert verglas_pt_probe_toroidal_idx(100, i32_max, i32_max, i32_max) < verglas_pt_probe_count()

	mut orig := [i32(7), 8, 9, 0]!
	verglas_pt_probe_snap_origin(0.0, 0.0, 0.0, nan32, unsafe { &orig[0] })
	assert orig[0] == 7 && orig[1] == 8 && orig[2] == 9
	verglas_pt_probe_snap_origin(0.0, 0.0, 0.0, pinf32, unsafe { &orig[0] })
	assert orig[0] == 7
	verglas_pt_probe_snap_origin(nan32, 0.0, 0.0, 2.25, unsafe { &orig[0] })
	assert orig[0] == 7
	verglas_pt_probe_snap_origin(1.0e20, -1.0e20, 0.0, 2.25, unsafe { &orig[0] })
	assert orig[0] == 2000000000 - 16
	assert orig[1] == -2000000000 - 4
	verglas_pt_probe_snap_origin(0.0, 0.0, 0.0, 2.25, unsafe { nil })

	mut c0 := [i32(i32_min + 16), 0, 0, 0]!
	mut c1 := [i32(i32_max - 16), 0, 0, 0]!
	mut c0p := [4]i32{}
	mut c1p := [4]i32{}
	assert verglas_pt_update_probe_cascades(nan32, 0.0, 0.0, unsafe { &c0[0] }, unsafe { &c1[0] },
		unsafe { &c0p[0] }, unsafe { &c1p[0] }, 0) == 0
	assert c0[0] == i32_min + 16 && c0p[0] == i32_min + 16
	assert verglas_pt_update_probe_cascades(1.0e20, 0.0, 0.0, unsafe { &c0[0] }, unsafe { &c1[0] },
		unsafe { &c0p[0] }, unsafe { &c1p[0] }, 0) == 20480
	assert verglas_pt_update_probe_cascades(0.0, 0.0, 0.0, unsafe { nil }, unsafe { nil },
		unsafe { nil }, unsafe { nil }, 0) == 0

	// SH normalization, zero/negative weight, and NaN isolation
	mut pr_unit := VerglasPtProbe{}
	mut pr_scaled := VerglasPtProbe{}
	verglas_pt_sh_accum_dir(&pr_unit, 0.0, 1.0, 0.0, 1.0, 0.5, 0.25, 1.0)
	verglas_pt_sh_accum_dir(&pr_scaled, 0.0, 3.0, 0.0, 1.0, 0.5, 0.25, 1.0)
	verglas_pt_sh_accum_dir(&pr_scaled, 0.0, 0.0, 0.0, 10.0, 10.0, 10.0, 1.0)
	verglas_pt_sh_accum_dir(&pr_scaled, nan32, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0)
	verglas_pt_sh_accum_dir(&pr_scaled, 0.0, 1.0, 0.0, pinf32, 1.0, 1.0, 1.0)
	verglas_pt_sh_accum_dir(&pr_scaled, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0, -1.0)
	mut rgb_u := [3]f32{}
	mut rgb_s := [3]f32{}
	verglas_pt_sh_eval_irradiance(&pr_unit, 0.0, 1.0, 0.0, unsafe { &rgb_u[0] })
	verglas_pt_sh_eval_irradiance(&pr_scaled, 0.0, 5.0, 0.0, unsafe { &rgb_s[0] })
	assert near_f(rgb_u[0], rgb_s[0], 0.0001)
	assert near_f(rgb_u[1], rgb_s[1], 0.0001)
	assert near_f(rgb_u[2], rgb_s[2], 0.0001)
	verglas_pt_sh_eval_irradiance(&pr_unit, 0.0, 0.0, 0.0, unsafe { &rgb_s[0] })
	assert rgb_s[0] == 0.0 && rgb_s[1] == 0.0 && rgb_s[2] == 0.0
	verglas_pt_sh_eval_irradiance(&pr_unit, nan32, 1.0, 0.0, unsafe { &rgb_s[0] })
	assert rgb_s[0] == 0.0 && rgb_s[1] == 0.0 && rgb_s[2] == 0.0

	// Negative radiance and f32 overflow must not poison the accumulated coefficients
	mut pr_neg := VerglasPtProbe{}
	verglas_pt_sh_accum_dir(&pr_neg, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0)
	neg_r := pr_neg.sh_r[0]
	neg_g := pr_neg.sh_g[0]
	neg_b := pr_neg.sh_b[0]
	verglas_pt_sh_accum_dir(&pr_neg, 0.0, 1.0, 0.0, -2.0, 1.0, 1.0, 1.0)
	assert pr_neg.sh_r[0] == neg_r
	assert pr_neg.sh_g[0] == neg_g
	assert pr_neg.sh_b[0] == neg_b

	mut pr_ovf := VerglasPtProbe{}
	verglas_pt_sh_accum_dir(&pr_ovf, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0)
	ovf_r := pr_ovf.sh_r[0]
	ovf_g := pr_ovf.sh_g[0]
	verglas_pt_sh_accum_dir(&pr_ovf, 0.0, 1.0, 0.0, f32(3.0e38), 0.0, 0.0, 10.0)
	assert pr_ovf.sh_r[0] == ovf_r
	assert pr_ovf.sh_g[0] == ovf_g
	mut rgb_o := [3]f32{}
	verglas_pt_sh_eval_irradiance(&pr_ovf, 0.0, 1.0, 0.0, unsafe { &rgb_o[0] })
	assert rgb_o[0] > 0.0 && !math.is_nan(f64(rgb_o[0]))

	mut pr_poison := VerglasPtProbe{
		sh_r: [nan32, 0.0, 0.0, 0.0]!
		sh_g: [pinf32, 0.0, 0.0, 0.0]!
		sh_b: [ninf32, 0.0, 0.0, 0.0]!
	}
	verglas_pt_sh_eval_irradiance(&pr_poison, 0.0, 1.0, 0.0, unsafe { &rgb_s[0] })
	assert rgb_s[0] == 0.0 && rgb_s[1] == 0.0 && rgb_s[2] == 0.0
}

fn make_z_tri(z f32) VerglasPtTri {
	// CCW triangle in plane z facing +z: (-1,-1,z), (1,-1,z), (0,1,z)
	return VerglasPtTri{
		v0:       [f32(-1.0), -1.0, z, 0.0]!
		e1:       [f32(2.0), 0.0, 0.0, 0.0]!
		e2:       [f32(1.0), 2.0, 0.0, 0.0]!
		nrm_area: [f32(0.0), 0.0, 1.0, 2.0]!
	}
}

fn write_f32_le_bytes(mut buf []u8, offset int, val f32) {
	bits := verglas_pt_f32_to_u32_bits(val)
	buf[offset] = u8(bits & u32(0xff))
	buf[offset + 1] = u8((bits >> 8) & u32(0xff))
	buf[offset + 2] = u8((bits >> 16) & u32(0xff))
	buf[offset + 3] = u8((bits >> 24) & u32(0xff))
}

fn measure_bvh_stats(nodes &VerglasPtBvhNode, node_cnt u32) (u32, u32) {
	if node_cnt == 0 {
		return 0, 0
	}
	mut stack_idx := []u32{cap: int(node_cnt)}
	mut stack_dep := []u32{cap: int(node_cnt)}
	stack_idx << u32(0)
	stack_dep << u32(0)
	mut max_d := u32(0)
	mut leaf_prims := u32(0)
	for stack_idx.len > 0 {
		ni := stack_idx.pop()
		d := stack_dep.pop()
		if d > max_d {
			max_d = d
		}
		nd := unsafe { &nodes[ni] }
		if nd.prim_count == 0 {
			lc := nd.left_first
			rc := lc + 1
			assert lc < node_cnt && rc < node_cnt
			stack_idx << lc
			stack_dep << d + 1
			stack_idx << rc
			stack_dep << d + 1
		} else {
			leaf_prims += nd.prim_count
		}
	}
	return max_d, leaf_prims
}

fn test_verglas_pt_skewed_bvh_traversal_nearer_child_preserved() {
	// Synthetic 129-level skewed BLAS tree: each internal level i (0..128) pairs
	// a far leaf at t = 100 + i with a nested child leading to a near leaf at t = 1.
	levels := u32(129)
	node_cnt := levels * 2 + 1 // 259 nodes
	tri_cnt := levels + 1 // 130 tris
	mut tris := []VerglasPtTri{len: int(tri_cnt)}
	for i := u32(0); i < levels; i++ {
		tris[i] = make_z_tri(-(f32(100.0) + f32(i)))
	}
	tris[levels] = make_z_tri(-1.0)

	// Case A: left child = far leaf, right child = nested near subtree
	mut bnodes_a := []VerglasPtBvhNode{len: int(node_cnt)}
	for i := u32(0); i < levels; i++ {
		internal_idx := i * 2
		far_leaf_idx := i * 2 + 1
		z_far := -(f32(100.0) + f32(i))
		bnodes_a[internal_idx] = VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -(f32(100.0) + f32(levels)) - 1.0
			left_first: far_leaf_idx
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -0.5
			prim_count: 0
		}
		bnodes_a[far_leaf_idx] = VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     z_far - 0.1
			left_first: i
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     z_far + 0.1
			prim_count: 1
		}
	}
	bnodes_a[levels * 2] = VerglasPtBvhNode{
		bmin_x:     -1.5
		bmin_y:     -1.5
		bmin_z:     -1.1
		left_first: levels
		bmax_x:     1.5
		bmax_y:     1.5
		bmax_z:     -0.9
		prim_count: 1
	}

	mut id_m := make_trs_mat(0.0, 0.0, 0.0, 1.0, 1.0, 1.0, false)
	mut inst := VerglasPtInstance{}
	assert verglas_pt_fill_instance_xform(unsafe { &id_m[0] }, -1.5, -1.5, -240.0, 1.5, 1.5, -0.5,
		&inst) == 1
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(0)
	inst.nrm_r1[3] = verglas_pt_u32_to_f32_bits(0)
	inst.nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_cast_shadow())
	mut tnodes := [2]VerglasPtBvhNode{}
	mut out_insts := [2]VerglasPtInstance{}
	tn := verglas_pt_build_tlas(&inst, 1, unsafe { &tnodes[0] }, 2, unsafe { &out_insts[0] },
		unsafe { nil })
	assert tn == 1

	ha_old := verglas_pt_trace_tlas_cpu(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 1000.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes_a[0] },
		unsafe { &tris[0] }, 0)
	assert ha_old.hit == 1
	assert ha_old.tri_idx == levels
	assert near_f(ha_old.t, 1.0, 0.001)
	assert near_f(ha_old.nz, 1.0, 0.001)

	ha_ex := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 1000.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes_a[0] }, node_cnt,
		unsafe { &tris[0] }, tri_cnt, 0)
	assert ha_ex.hit == 1
	assert ha_ex.tri_idx == levels
	assert near_f(ha_ex.t, 1.0, 0.001)
	assert near_f(ha_ex.nz, 1.0, 0.001)

	// Case B: mirrored order (left child = nested near subtree, right child = far leaf)
	mut bnodes_b := []VerglasPtBvhNode{len: int(node_cnt)}
	for i := u32(0); i < levels; i++ {
		internal_idx := if i == 0 { u32(0) } else { (i - 1) * 2 + 1 }
		near_child_idx := i * 2 + 1
		far_leaf_idx := i * 2 + 2
		z_far := -(f32(100.0) + f32(i))
		bnodes_b[internal_idx] = VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -(f32(100.0) + f32(levels)) - 1.0
			left_first: near_child_idx
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -0.5
			prim_count: 0
		}
		bnodes_b[far_leaf_idx] = VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     z_far - 0.1
			left_first: i
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     z_far + 0.1
			prim_count: 1
		}
	}
	bnodes_b[(levels - 1) * 2 + 1] = VerglasPtBvhNode{
		bmin_x:     -1.5
		bmin_y:     -1.5
		bmin_z:     -1.1
		left_first: levels
		bmax_x:     1.5
		bmax_y:     1.5
		bmax_z:     -0.9
		prim_count: 1
	}

	hb_ex := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 1000.0,
		unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes_b[0] }, node_cnt,
		unsafe { &tris[0] }, tri_cnt, 0)
	assert hb_ex.hit == 1
	assert hb_ex.tri_idx == levels
	assert near_f(hb_ex.t, 1.0, 0.001)

	// Case C: synthetic 129-level skewed TLAS tree (verifies tstack nearer-child preservation)
	mut single_tri := [make_z_tri(0.0)]!
	mut single_blas := [
		VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -0.1
			left_first: 0
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     0.1
			prim_count: 1
		},
	]!
	mut skew_insts := []VerglasPtInstance{len: int(tri_cnt)}
	for i := u32(0); i < levels; i++ {
		mut m := make_trs_mat(0.0, 0.0, -(f32(100.0) + f32(i)), 1.0, 1.0, 1.0, false)
		assert verglas_pt_fill_instance_xform(unsafe { &m[0] }, -1.5, -1.5, -0.1, 1.5, 1.5, 0.1,
			unsafe { &skew_insts[i] }) == 1
	}
	mut m_near := make_trs_mat(0.0, 0.0, -1.0, 1.0, 1.0, 1.0, false)
	assert verglas_pt_fill_instance_xform(unsafe { &m_near[0] }, -1.5, -1.5, -0.1, 1.5, 1.5, 0.1,
		unsafe { &skew_insts[levels] }) == 1

	mut skew_tnodes := []VerglasPtBvhNode{len: int(node_cnt)}
	for i := u32(0); i < levels; i++ {
		internal_idx := i * 2
		far_leaf_idx := i * 2 + 1
		z_far := -(f32(100.0) + f32(i))
		skew_tnodes[internal_idx] = VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -(f32(100.0) + f32(levels)) - 1.0
			left_first: far_leaf_idx
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -0.5
			prim_count: 0
		}
		skew_tnodes[far_leaf_idx] = VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     z_far - 0.15
			left_first: i
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     z_far + 0.15
			prim_count: 1
		}
	}
	skew_tnodes[levels * 2] = VerglasPtBvhNode{
		bmin_x:     -1.5
		bmin_y:     -1.5
		bmin_z:     -1.15
		left_first: levels
		bmax_x:     1.5
		bmax_y:     1.5
		bmax_z:     -0.85
		prim_count: 1
	}

	ht_ex := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 1000.0,
		unsafe { &skew_tnodes[0] }, node_cnt, unsafe { &skew_insts[0] },
		unsafe { &single_blas[0] }, 1, unsafe { &single_tri[0] }, 1, 0)
	assert ht_ex.hit == 1
	assert ht_ex.inst_idx == levels
	assert near_f(ht_ex.t, 1.0, 0.001)

	// Builder depth cap: skewed geometric BLAS stays within depth <= 126 with all tris preserved
	n_skew_tris := u32(140)
	mut sv := []f32{len: int(n_skew_tris * 9)}
	mut si := []u32{len: int(n_skew_tris * 3)}
	mut x_pos := f64(1.0)
	for i := u32(0); i < n_skew_tris; i++ {
		fx := f32(x_pos)
		w := f32(x_pos * 0.001)
		base := int(i * 9)
		sv[base + 0] = fx
		sv[base + 1] = -0.5
		sv[base + 2] = -5.0
		sv[base + 3] = fx + w
		sv[base + 4] = -0.5
		sv[base + 5] = -5.0
		sv[base + 6] = fx
		sv[base + 7] = 0.5
		sv[base + 8] = -5.0
		si[i * 3 + 0] = i * 3 + 0
		si[i * 3 + 1] = i * 3 + 1
		si[i * 3 + 2] = i * 3 + 2
		x_pos *= 1.2
	}
	mut s_nodes := []VerglasPtBvhNode{len: int(n_skew_tris * 2)}
	mut s_tris := []VerglasPtTri{len: int(n_skew_tris)}
	mut sc_prims := []VerglasPtPrimInfo{len: int(n_skew_tris)}
	mut sc_tris := []VerglasPtTri{len: int(n_skew_tris)}
	mut s_built := u32(0)
	s_nc := verglas_pt_build_blas(unsafe { &u8(&sv[0]) }, n_skew_tris * 3, 12,
		unsafe { &si[0] }, n_skew_tris * 3, unsafe { &s_nodes[0] }, n_skew_tris * 2,
		unsafe { &s_tris[0] }, n_skew_tris, &s_built, unsafe { &sc_prims[0] },
		unsafe { &sc_tris[0] })
	assert s_nc > 0 && s_built == n_skew_tris
	max_d, leaf_prims := measure_bvh_stats(unsafe { &s_nodes[0] }, s_nc)
	assert max_d > 0 && max_d <= 126
	assert leaf_prims == s_built
}

fn test_verglas_pt_trace_tlas_cpu_ex_bounds_and_culling() {
	// Single CCW triangle at z = -2 facing +z
	mut tris := [make_z_tri(-2.0)]!
	mut bnodes := [
		VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -2.1
			left_first: 0
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -1.9
			prim_count: 1
		},
	]!
	mut id_m := make_trs_mat(0.0, 0.0, 0.0, 1.0, 1.0, 1.0, false)
	mut inst := VerglasPtInstance{}
	assert verglas_pt_fill_instance_xform(unsafe { &id_m[0] }, -1.5, -1.5, -2.1, 1.5, 1.5, -1.9,
		&inst) == 1
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(0)
	inst.nrm_r1[3] = verglas_pt_u32_to_f32_bits(0)
	inst.nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_cast_shadow())

	mut tnodes := [
		VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -2.1
			left_first: 0
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -1.9
			prim_count: 1
		},
	]!

	// Single-sided: front ray hits, back ray is culled
	hf_ss := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 0)
	assert hf_ss.hit == 1
	assert near_f(hf_ss.t, 2.0, 0.001)
	assert near_f(hf_ss.nz, 1.0, 0.001)

	hb_ss := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, -4.0, 0.0, 0.0, 1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 0)
	assert hb_ss.hit == 0

	hb_ss_any := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, -4.0, 0.0, 0.0, 1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 1)
	assert hb_ss_any.hit == 0

	// Double-sided: front ray hits with +z normal, back ray hits with flipped -z normal
	inst.nrm_r2[3] = verglas_pt_u32_to_f32_bits(verglas_pt_flag_double_sided() | verglas_pt_flag_cast_shadow())
	hf_ds := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 0)
	assert hf_ds.hit == 1
	assert near_f(hf_ds.t, 2.0, 0.001)
	assert near_f(hf_ds.nz, 1.0, 0.001)

	hb_ds := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, -4.0, 0.0, 0.0, 1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 0)
	assert hb_ds.hit == 1
	assert near_f(hb_ds.t, 2.0, 0.001)
	assert near_f(hb_ds.nx, 0.0, 0.001)
	assert near_f(hb_ds.ny, 0.0, 0.001)
	assert near_f(hb_ds.nz, -1.0, 0.001)

	hb_ds_any := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, -4.0, 0.0, 0.0, 1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 1)
	assert hb_ds_any.hit == 1
	assert near_f(hb_ds_any.nz, -1.0, 0.001)

	// Zero counts fail closed
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 0, unsafe { &tris[0] }, 1, 0).hit == 0
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 0, 0).hit == 0

	// OOB broot fails closed
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(1)
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 0).hit == 0
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(u32(0xffffffff))
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bnodes[0] }, 1, unsafe { &tris[0] }, 1, 0).hit == 0
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(0)

	// OOB lc and OOB rc (including rc = blas_node_cnt and u32 wraparound) fail closed
	mut bad_internal := [
		VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -2.1
			left_first: 2 // lc=2 >= 2 (OOB)
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -1.9
			prim_count: 0
		},
		bnodes[0],
	]!
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bad_internal[0] }, 2, unsafe { &tris[0] }, 1,
		0).hit == 0

	// lc=1 (in-bounds), rc=2 (OOB for blas_node_cnt=2) -> fails closed
	bad_internal[0].left_first = 1
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &bad_internal[0] }, 2, unsafe { &tris[0] }, 1,
		0).hit == 0

	// u32 wraparound: broot=1, left_first=0xffffffff -> lc wraps to 0 in u32 but is OOB in u64
	mut wrap_nodes := [
		bnodes[0],
		VerglasPtBvhNode{
			bmin_x:     -1.5
			bmin_y:     -1.5
			bmin_z:     -2.1
			left_first: u32(0xffffffff)
			bmax_x:     1.5
			bmax_y:     1.5
			bmax_z:     -1.9
			prim_count: 0
		},
	]!
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(1)
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &wrap_nodes[0] }, 2, unsafe { &tris[0] }, 1, 0).hit == 0
	inst.nrm_r0[3] = verglas_pt_u32_to_f32_bits(0)

	// OOB tri_id (direct OOB, u32 wraparound, and partially OOB prim_count)
	mut oob_tri_node := [bnodes[0]]!
	oob_tri_node[0].left_first = 1
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &oob_tri_node[0] }, 1, unsafe { &tris[0] }, 1,
		0).hit == 0

	oob_tri_node[0].left_first = 1
	inst.nrm_r1[3] = verglas_pt_u32_to_f32_bits(u32(0xffffffff)) // 0xffffffff + 1 wraps to 0 in u32
	assert verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &oob_tri_node[0] }, 1, unsafe { &tris[0] }, 1,
		0).hit == 0
	inst.nrm_r1[3] = verglas_pt_u32_to_f32_bits(0)

	// Partially OOB leaf: tri 0 is valid, remaining 99 are OOB -> hits tri 0 safely
	oob_tri_node[0].left_first = 0
	oob_tri_node[0].prim_count = 100
	h_partial := verglas_pt_trace_tlas_cpu_ex(0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tnodes[0] }, 1, &inst, unsafe { &oob_tri_node[0] }, 1, unsafe { &tris[0] }, 1, 0)
	assert h_partial.hit == 1 && h_partial.tri_idx == 0 && near_f(h_partial.t, 2.0, 0.001)
}

fn test_verglas_pt_unaligned_vertex_strides_and_scratch() {
	quad_coords := [
		[f32(-1.0), -1.0, 0.0]!,
		[f32(1.0), -1.0, 0.0]!,
		[f32(1.0), 1.0, 0.0]!,
		[f32(-1.0), 1.0, 0.0]!,
	]!
	mut quad_i := [u32(0), 1, 2, 0, 2, 3]!

	// Test non-4-byte-aligned strides (13 and 14) and unaligned base pointer offsets (+1, +2)
	strides := [uint(13), uint(14), uint(12), uint(12)]!
	base_offsets := [0, 0, 1, 2]!
	for case_i := 0; case_i < 4; case_i++ {
		stride := int(strides[case_i])
		base_off := base_offsets[case_i]
		mut raw_buf := []u8{len: base_off + 4 * stride + 4, init: u8(0xa5)}
		for vi := 0; vi < 4; vi++ {
			off := base_off + vi * stride
			write_f32_le_bytes(mut raw_buf, off + 0, quad_coords[vi][0])
			write_f32_le_bytes(mut raw_buf, off + 4, quad_coords[vi][1])
			write_f32_le_bytes(mut raw_buf, off + 8, quad_coords[vi][2])
		}
		mut bnodes := [8]VerglasPtBvhNode{}
		mut btris := [4]VerglasPtTri{}
		mut built := u32(0)
		bn := verglas_pt_build_blas(unsafe { &raw_buf[base_off] }, 4, strides[case_i],
			unsafe { &quad_i[0] }, 6, unsafe { &bnodes[0] }, 8, unsafe { &btris[0] }, 4, &built,
			unsafe { nil }, unsafe { nil })
		assert bn >= 1 && built == 2

		mut m := make_trs_mat(0.0, 0.0, -3.0, 1.0, 1.0, 1.0, false)
		mut inst := VerglasPtInstance{}
		assert verglas_pt_fill_instance_xform(unsafe { &m[0] }, -1.0, -1.0, -0.05, 1.0, 1.0, 0.05,
			&inst) == 1
		mut tnodes := [4]VerglasPtBvhNode{}
		mut out_insts := [2]VerglasPtInstance{}
		tn := verglas_pt_build_tlas(&inst, 1, unsafe { &tnodes[0] }, 4, unsafe { &out_insts[0] },
			unsafe { nil })
		assert tn == 1

		h := verglas_pt_trace_tlas_cpu_ex(0.25, 0.25, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
			unsafe { &tnodes[0] }, tn, unsafe { &out_insts[0] }, unsafe { &bnodes[0] }, bn,
			unsafe { &btris[0] }, built, 0)
		assert h.hit == 1
		assert near_f(h.t, 3.0, 0.001)
		assert near_f(h.nz, 1.0, 0.001)
	}

	// Verify all scratch pointer combinations in verglas_pt_build_blas and caller-scratch > 256 TLAS
	mut v := [f32(-1.0), -1.0, 0.0, 1.0, -1.0, 0.0, 0.0, 1.0, 0.0]!
	mut idx := [u32(0), 1, 2]!
	mut bn_buf := [8]VerglasPtBvhNode{}
	mut bt_buf := [4]VerglasPtTri{}
	mut sp_buf := [4]VerglasPtPrimInfo{}
	mut st_buf := [4]VerglasPtTri{}
	mut cnt := u32(0)

	assert verglas_pt_build_blas(unsafe { &u8(&v[0]) }, 3, 12, unsafe { &idx[0] }, 3,
		unsafe { &bn_buf[0] }, 8, unsafe { &bt_buf[0] }, 4, &cnt, unsafe { &sp_buf[0] },
		unsafe { nil }) == 1 && cnt == 1
	assert verglas_pt_build_blas(unsafe { &u8(&v[0]) }, 3, 12, unsafe { &idx[0] }, 3,
		unsafe { &bn_buf[0] }, 8, unsafe { &bt_buf[0] }, 4, &cnt, unsafe { nil },
		unsafe { &st_buf[0] }) == 1 && cnt == 1
	assert verglas_pt_build_blas(unsafe { &u8(&v[0]) }, 3, 12, unsafe { &idx[0] }, 3,
		unsafe { &bn_buf[0] }, 8, unsafe { &bt_buf[0] }, 4, &cnt, unsafe { &sp_buf[0] },
		unsafe { &st_buf[0] }) == 1 && cnt == 1

	// Partial nil scratch must still reject > 256 tris
	mut idx257 := []u32{len: 257 * 3}
	for k := 0; k < 257; k++ {
		idx257[k * 3 + 0] = 0
		idx257[k * 3 + 1] = 1
		idx257[k * 3 + 2] = 2
	}
	mut bn512 := []VerglasPtBvhNode{len: 514}
	mut bt257 := []VerglasPtTri{len: 257}
	mut sp257 := []VerglasPtPrimInfo{len: 257}
	mut st257 := []VerglasPtTri{len: 257}
	assert verglas_pt_build_blas(unsafe { &u8(&v[0]) }, 3, 12, unsafe { &idx257[0] }, 257 * 3,
		unsafe { &bn512[0] }, 514, unsafe { &bt257[0] }, 257, &cnt, unsafe { &sp257[0] },
		unsafe { nil }) == 0
	assert verglas_pt_build_blas(unsafe { &u8(&v[0]) }, 3, 12, unsafe { &idx257[0] }, 257 * 3,
		unsafe { &bn512[0] }, 514, unsafe { &bt257[0] }, 257, &cnt, unsafe { nil },
		unsafe { &st257[0] }) == 0
	assert verglas_pt_build_blas(unsafe { &u8(&v[0]) }, 3, 12, unsafe { &idx257[0] }, 257 * 3,
		unsafe { &bn512[0] }, 514, unsafe { &bt257[0] }, 257, &cnt, unsafe { &sp257[0] },
		unsafe { &st257[0] }) >= 1 && cnt == 257

	// Caller-provided scratch TLAS with 300 instances (> 256)
	mut in300 := []VerglasPtInstance{len: 300}
	mut out300 := []VerglasPtInstance{len: 300}
	mut tn600 := []VerglasPtBvhNode{len: 600}
	mut sp300 := []VerglasPtPrimInfo{len: 300}
	for k := u32(0); k < 300; k++ {
		mut mk := make_trs_mat(f32(k) * 3.0, 0.0, -5.0, 1.0, 1.0, 1.0, false)
		assert verglas_pt_fill_instance_xform(unsafe { &mk[0] }, -1.0, -1.0, -0.1, 1.0, 1.0, 0.1,
			unsafe { &in300[k] }) == 1
		in300[k].aabb_min_id[3] = verglas_pt_u32_to_f32_bits(k)
	}
	tn300 := verglas_pt_build_tlas(unsafe { &in300[0] }, 300, unsafe { &tn600[0] }, 600,
		unsafe { &out300[0] }, unsafe { &sp300[0] })
	assert tn300 >= 150
	h300 := verglas_pt_trace_tlas_cpu_ex(f32(299) * 3.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.001, 100.0,
		unsafe { &tn600[0] }, tn300, unsafe { &out300[0] }, unsafe { &bn_buf[0] }, 1,
		unsafe { &bt_buf[0] }, 1, 0)
	assert h300.hit == 1
	assert near_f(h300.t, 5.0, 0.001)
	assert verglas_pt_f32_to_u32_bits(out300[h300.inst_idx].aabb_min_id[3]) == 299
}
