// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// verglas_pt: freestanding zero-GC Verglas Fast-RT core & C99 ABI in V.
// Zero heap allocations, zero libc/libm dependencies (-gc none -no-builtin).
//
// Textbook, patent-free algorithms for real-time ray tracing & path tracing:
// - 8-bin Surface Area Heuristic (SAH) 2-level BLAS & TLAS builders (Kay & Kajiya 1986,
//   Goldsmith & Salmon 1987, Wald 2007) with iterative zero-recursion subdivision
// - Compact 32-byte cache-aligned BVH nodes & 64-byte Moller-Trumbore triangles (1997)
// - Cascaded World-Space L1 Spherical-Harmonics Irradiance Probe Volume (Greger 1998,
//   Ramamoorthi & Hanrahan 2001, Sloan 2002, Kaplanyan 2009)
// - R2 Weyl quasirandom low-discrepancy sampling (Weyl 1916 / Roberts 2018)
// - Exact CPU reference tracer for deterministic cross-platform verification

module verglas_pt

const vpt_sah_bins = u32(8)
const vpt_leaf_max_tris = u32(4)
const vpt_leaf_max_insts = u32(2)
const vpt_big_f32 = f32(1.0e30)
const vpt_inst_flag_double_sided = u32(1)
const vpt_inst_flag_cast_shadow = u32(2)
const vpt_inst_flag_emissive = u32(4)

const vpt_rt_shadows_bit = u32(1)
const vpt_rt_reflections_bit = u32(2)
const vpt_rt_gi_bit = u32(4)
const vpt_rt_all_bits = u32(7)

const vpt_probe_grid_x = u32(32)
const vpt_probe_grid_y = u32(10)
const vpt_probe_grid_z = u32(32)
const vpt_probe_cascades = u32(2)
const vpt_probe_per_cascade = u32(10240)
const vpt_probe_total_count = u32(20480)
const vpt_probe_spacing_c0 = f32(2.25)
const vpt_probe_spacing_c1 = f32(6.75)

// ── Pure IEEE-754 Math Helpers (Zero libm Dependency) ────────────────────────

union VptF32Bits {
	f f32
	u u32
}

union VptF64Bits {
	f f64
	u u64
}

@[inline]
fn f32_to_bits(x f32) u32 {
	b := VptF32Bits{
		f: x
	}
	return unsafe { b.u }
}

@[inline]
fn bits_to_f32(u u32) f32 {
	b := VptF32Bits{
		u: u
	}
	return unsafe { b.f }
}

@[inline]
fn f64_to_bits(x f64) u64 {
	b := VptF64Bits{
		f: x
	}
	return unsafe { b.u }
}

@[inline]
fn bits_to_f64(u u64) f64 {
	b := VptF64Bits{
		u: u
	}
	return unsafe { b.f }
}

@[inline]
fn vpt_abs_f32(x f32) f32 {
	return bits_to_f32(f32_to_bits(x) & u32(0x7fffffff))
}

@[inline]
fn vpt_min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

@[inline]
fn vpt_max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

@[inline]
fn vpt_isfinite_f32(x f32) bool {
	return (f32_to_bits(x) & u32(0x7f800000)) != u32(0x7f800000)
}

fn vpt_floor_f64(x f64) f64 {
	if !(x > -4503599627370496.0 && x < 4503599627370496.0) {
		return x
	}
	i := i64(x)
	f := f64(i)
	if f > x {
		return f - 1.0
	}
	return f
}

fn vpt_floor_f32(x f32) f32 {
	if !vpt_isfinite_f32(x) {
		return 0.0
	}
	return f32(vpt_floor_f64(f64(x)))
}

fn vpt_sqrt_f32(x f32) f32 {
	if !vpt_isfinite_f32(x) || x <= 0.0 {
		return 0.0
	}
	xd := f64(x)
	bits := f64_to_bits(xd)
	init_bits := (bits >> 1) + u64(0x1ff8000000000000)
	mut g := bits_to_f64(init_bits)
	g = 0.5 * (g + xd / g)
	g = 0.5 * (g + xd / g)
	g = 0.5 * (g + xd / g)
	g = 0.5 * (g + xd / g)
	return f32(g)
}

// ── C-ABI Host Structs (byte-for-byte matched with verglas.h) ────────────────

pub struct VerglasPtTri {
pub mut:
	v0       [4]f32
	e1       [4]f32
	e2       [4]f32
	nrm_area [4]f32
}

pub struct VerglasPtBvhNode {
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

pub struct VerglasPtInstance {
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

pub struct VerglasPtInstanceMeta {
pub mut:
	albedo_rough   [4]f32
	emissive_metal [4]f32
	tri_base       u32
	flags          u32
	entity_tag     u32
	pad0           u32
}

pub struct VerglasPtSceneUbo {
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

pub struct VerglasPtProbe {
pub mut:
	sh_r [4]f32
	sh_g [4]f32
	sh_b [4]f32
	meta [4]f32
}

pub struct VerglasPtProbeUbo {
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

pub struct VerglasPtTemporalPush {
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

pub struct VerglasPtAtrousPush {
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

pub struct VerglasPtComposePush {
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

pub struct VerglasPtQualityParams {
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

pub struct VerglasRenderSettingsDecoded {
pub mut:
	scale_qual         u32
	aa_backend         u32
	gfx_preset         u32
	rt_quality         u32
	rt_flags           u32
	sharpen_pct        u32
	drs_fps_code       u32
	drs_target_fps     u32
	drs_enabled        u8
	rt_flags_explicit  u8
	pad0               u8
	pad1               u8
}

pub struct VerglasPtPrimInfo {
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

pub struct VerglasPtHitCpu {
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

struct VptSahBin {
mut:
	bmin_x f32
	bmin_y f32
	bmin_z f32
	bmax_x f32
	bmax_y f32
	bmax_z f32
	count  u32
}

struct VptBuildJob {
mut:
	node_idx u32
	first    u32
	count    u32
	depth    u8
}

struct VptSahBins8 {
mut:
	d [8]VptSahBin
}

struct VptF32x7 {
mut:
	d [7]f32
}

struct VptU32x7 {
mut:
	d [7]u32
}

struct VptI32x4 {
mut:
	d [4]i32
}

fn C.__builtin_alloca(n uint) voidptr

@[inline]
fn vpt_read_f32_le(p &u8) f32 {
	unsafe {
		b0 := u32(p[0])
		b1 := u32(p[1])
		b2 := u32(p[2])
		b3 := u32(p[3])
		return bits_to_f32(b0 | (b1 << 8) | (b2 << 16) | (b3 << 24))
	}
}

// ── Constant Getters & Preset Helpers ────────────────────────────────────────

@[export: 'verglas_pt_flag_double_sided']
pub fn verglas_pt_flag_double_sided() u32 {
	return vpt_inst_flag_double_sided
}

@[export: 'verglas_pt_flag_cast_shadow']
pub fn verglas_pt_flag_cast_shadow() u32 {
	return vpt_inst_flag_cast_shadow
}

@[export: 'verglas_pt_flag_emissive']
pub fn verglas_pt_flag_emissive() u32 {
	return vpt_inst_flag_emissive
}

@[export: 'verglas_pt_rt_shadows']
pub fn verglas_pt_rt_shadows() u32 {
	return vpt_rt_shadows_bit
}

@[export: 'verglas_pt_rt_reflections']
pub fn verglas_pt_rt_reflections() u32 {
	return vpt_rt_reflections_bit
}

@[export: 'verglas_pt_rt_gi']
pub fn verglas_pt_rt_gi() u32 {
	return vpt_rt_gi_bit
}

@[export: 'verglas_pt_rt_all']
pub fn verglas_pt_rt_all() u32 {
	return vpt_rt_all_bits
}

@[export: 'verglas_pt_probe_count']
pub fn verglas_pt_probe_count() u32 {
	return vpt_probe_total_count
}

@[export: 'verglas_pt_probe_c0_spacing']
pub fn verglas_pt_probe_c0_spacing() f32 {
	return vpt_probe_spacing_c0
}

@[export: 'verglas_pt_probe_c1_spacing']
pub fn verglas_pt_probe_c1_spacing() f32 {
	return vpt_probe_spacing_c1
}

@[export: 'verglas_pt_quality_params']
pub fn verglas_pt_quality_params(pt_mode u32) VerglasPtQualityParams {
	if pt_mode == 1 {
		return VerglasPtQualityParams{
			mode:            1
			spp:             1
			max_bounces:     1
			full_res:        0
			checkerboard:    1
			atrous_iters:    2
			max_hist_frames: 20.0
			sun_ang_rad:     0.028
		}
	} else if pt_mode == 2 {
		return VerglasPtQualityParams{
			mode:            2
			spp:             1
			max_bounces:     1
			full_res:        0
			checkerboard:    0
			atrous_iters:    3
			max_hist_frames: 24.0
			sun_ang_rad:     0.028
		}
	} else if pt_mode == 3 {
		return VerglasPtQualityParams{
			mode:            3
			spp:             1
			max_bounces:     1
			full_res:        1
			checkerboard:    1
			atrous_iters:    3
			max_hist_frames: 28.0
			sun_ang_rad:     0.026
		}
	} else if pt_mode >= 4 {
		return VerglasPtQualityParams{
			mode:            4
			spp:             1
			max_bounces:     1
			full_res:        1
			checkerboard:    0
			atrous_iters:    3
			max_hist_frames: 32.0
			sun_ang_rad:     0.026
		}
	}
	return VerglasPtQualityParams{
		mode:            0
		spp:             0
		max_bounces:     0
		full_res:        0
		checkerboard:    0
		atrous_iters:    0
		max_hist_frames: 1.0
		sun_ang_rad:     0.026
	}
}

@[export: 'verglas_pt_drs_target_fps_for_code']
pub fn verglas_pt_drs_target_fps_for_code(code u32) u32 {
	match code {
		1 { return 30 }
		2 { return 45 }
		3 { return 60 }
		4 { return 90 }
		5 { return 120 }
		6 { return 144 }
		else { return 60 }
	}
}

@[export: 'verglas_pt_pack_render_settings']
pub fn verglas_pt_pack_render_settings(scale_qual u32, aa_backend u32, sharpen_pct u32, drs_enabled u32, drs_fps_code u32, gfx_preset u32, rt_quality u32, rt_flags u32, rt_explicit u32) u32 {
	mut sq := scale_qual
	if sq > 5 {
		sq = 5
	}
	ab := aa_backend & 7
	mut rp := sharpen_pct
	if rp > 100 {
		rp = 100
	}
	drs_b := if drs_enabled != 0 { u32(1) } else { u32(0) }
	dfps := if drs_fps_code > 6 { u32(0) } else { drs_fps_code }
	mut gp := gfx_preset
	if gp > 4 {
		gp = 4
	}
	mut rtq := rt_quality
	if rtq > 4 {
		rtq = 4
	}
	rtf := rt_flags & 7
	rte := if rt_explicit != 0 { u32(1) } else { u32(0) }
	return sq | (drs_b << 3) | (dfps << 4) | (u32(1) << 7) | (rp << 8) | (ab << 16) | (rte << 19) | (gp << 20) | (rtq << 24) | (rtf << 27)
}

@[export: 'verglas_pt_decode_render_settings']
pub fn verglas_pt_decode_render_settings(reserved u32) VerglasRenderSettingsDecoded {
	mut raw_q := reserved & 7
	if raw_q > 5 {
		raw_q = 5
	}
	drs_en := if ((reserved >> 3) & 1) != 0 { u8(1) } else { u8(0) }
	fps_code := (reserved >> 4) & 7
	target_fps := verglas_pt_drs_target_fps_for_code(fps_code)

	sharp_explicit := ((reserved >> 7) & 1) != 0
	mut sharpen_pct := u32(75)
	if sharp_explicit || (reserved & 7) != 0 || ((reserved >> 8) & 0xff) != 0 {
		sharpen_pct = (reserved >> 8) & 0xff
		if sharpen_pct > 100 {
			sharpen_pct = 100
		}
	}

	aa_b := (reserved >> 16) & 7
	rt_exp := if ((reserved >> 19) & 1) != 0 { u8(1) } else { u8(0) }

	mut gp := (reserved >> 20) & 7
	if gp > 4 {
		gp = 4
	}

	mut raw_rt_q := (reserved >> 24) & 7
	if raw_rt_q > 4 {
		raw_rt_q = 4
	}

	mut eff_rt_q := u32(0)
	mut eff_rt_f := u32(0)
	if rt_exp != 0 {
		raw_rt_f := (reserved >> 27) & 7
		if raw_rt_f != 0 {
			eff_rt_f = raw_rt_f
			eff_rt_q = if raw_rt_q > 0 { raw_rt_q } else { u32(2) }
		}
	} else if raw_rt_q > 0 {
		eff_rt_q = raw_rt_q
		eff_rt_f = vpt_rt_all_bits
	}

	return VerglasRenderSettingsDecoded{
		scale_qual:         raw_q
		aa_backend:         aa_b
		gfx_preset:         gp
		rt_quality:         eff_rt_q
		rt_flags:           eff_rt_f
		sharpen_pct:        sharpen_pct
		drs_fps_code:       fps_code
		drs_target_fps:     target_fps
		drs_enabled:        drs_en
		rt_flags_explicit:  rt_exp
	}
}

@[export: 'verglas_pt_u32_to_f32_bits']
pub fn verglas_pt_u32_to_f32_bits(u u32) f32 {
	return bits_to_f32(u)
}

@[export: 'verglas_pt_f32_to_u32_bits']
pub fn verglas_pt_f32_to_u32_bits(f f32) u32 {
	return f32_to_bits(f)
}

// R2 Weyl quasirandom sequence (plastic constant g = 1.32471795724474602596).
@[export: 'verglas_pt_r2_sample']
pub fn verglas_pt_r2_sample(index u32, out_x &f32, out_y &f32) {
	a1 := 0.7548776662466927
	a2 := 0.5698402909980532
	n := f64(index) + 1.0
	mut x := 0.5 + a1 * n
	mut y := 0.5 + a2 * n
	x -= vpt_floor_f64(x)
	y -= vpt_floor_f64(y)
	if x < 0.0 {
		x += 1.0
	}
	if y < 0.0 {
		y += 1.0
	}
	mut fx := f32(x)
	mut fy := f32(y)
	if !vpt_isfinite_f32(fx) || fx < 0.0 || fx >= 1.0 {
		fx = 0.0
	}
	if !vpt_isfinite_f32(fy) || fy < 0.0 || fy >= 1.0 {
		fy = 0.0
	}
	unsafe {
		if out_x != nil {
			*out_x = fx
		}
		if out_y != nil {
			*out_y = fy
		}
	}
}

// ── Generic Iterative 8-Bin SAH BVH Builder (Zero Heap Allocation) ───────────

@[inline]
fn vpt_aabb_area(mx f32, my f32, mz f32, xx f32, xy f32, xz f32) f32 {
	dx := xx - mx
	dy := xy - my
	dz := xz - mz
	if !vpt_isfinite_f32(dx) || !vpt_isfinite_f32(dy) || !vpt_isfinite_f32(dz) || dx < 0.0 || dy < 0.0 || dz < 0.0 {
		return 0.0
	}
	return 2.0 * (dx * dy + dy * dz + dz * dx)
}

@[direct_array_access]
fn vpt_build_bvh_core(prims &VerglasPtPrimInfo, prim_count u32, leaf_max u32, out_nodes &VerglasPtBvhNode, max_nodes u32) u32 {
	if prim_count == 0 || max_nodes == 0 {
		return 0
	}

	mut rmin_x := vpt_big_f32
	mut rmin_y := vpt_big_f32
	mut rmin_z := vpt_big_f32
	mut rmax_x := -vpt_big_f32
	mut rmax_y := -vpt_big_f32
	mut rmax_z := -vpt_big_f32

	for i := u32(0); i < prim_count; i++ {
		p := unsafe { &prims[i] }
		rmin_x = vpt_min_f32(rmin_x, p.bmin_x)
		rmin_y = vpt_min_f32(rmin_y, p.bmin_y)
		rmin_z = vpt_min_f32(rmin_z, p.bmin_z)
		rmax_x = vpt_max_f32(rmax_x, p.bmax_x)
		rmax_y = vpt_max_f32(rmax_y, p.bmax_y)
		rmax_z = vpt_max_f32(rmax_z, p.bmax_z)
	}

	unsafe {
		out_nodes[0] = VerglasPtBvhNode{
			bmin_x:     rmin_x
			bmin_y:     rmin_y
			bmin_z:     rmin_z
			left_first: 0
			bmax_x:     rmax_x
			bmax_y:     rmax_y
			bmax_z:     rmax_z
			prim_count: prim_count
		}
	}
	mut node_count := u32(1)

	stack := unsafe { &VptBuildJob(C.__builtin_alloca(sizeof(VptBuildJob) * 128)) }
	mut sp := u32(1)
	unsafe {
		stack[0] = VptBuildJob{
			node_idx: 0
			first:    0
			count:    prim_count
			depth:    0
		}
	}

	mut bins_buf := VptSahBins8{}
	mut left_area_buf := VptF32x7{}
	mut left_cnt_buf := VptU32x7{}
	mut right_area_buf := VptF32x7{}
	mut right_cnt_buf := VptU32x7{}

	for sp > 0 {
		sp--
		job := unsafe { stack[sp] }
		n_idx := job.node_idx
		first := job.first
		cnt := job.count
		depth := job.depth

		if cnt > leaf_max && depth < 126 && max_nodes >= 2 && node_count <= max_nodes - 2
			&& sp + 2 <= 128 {
			mut cmin_x := vpt_big_f32
			mut cmin_y := vpt_big_f32
			mut cmin_z := vpt_big_f32
			mut cmax_x := -vpt_big_f32
			mut cmax_y := -vpt_big_f32
			mut cmax_z := -vpt_big_f32
			end_k := first + cnt

			for k := first; k < end_k; k++ {
				p := unsafe { &prims[k] }
				cmin_x = vpt_min_f32(cmin_x, p.cx)
				cmin_y = vpt_min_f32(cmin_y, p.cy)
				cmin_z = vpt_min_f32(cmin_z, p.cz)
				cmax_x = vpt_max_f32(cmax_x, p.cx)
				cmax_y = vpt_max_f32(cmax_y, p.cy)
				cmax_z = vpt_max_f32(cmax_z, p.cz)
			}

			parent_nd := unsafe { &out_nodes[n_idx] }
			parent_area := vpt_aabb_area(parent_nd.bmin_x, parent_nd.bmin_y, parent_nd.bmin_z,
				parent_nd.bmax_x, parent_nd.bmax_y, parent_nd.bmax_z)
			mut best_cost := f32(cnt) * parent_area
			mut best_axis := i32(-1)
			mut best_pos := f32(0.0)

			for axis := u32(0); axis < 3; axis++ {
				mut amin := cmin_x
				mut amax := cmax_x
				if axis == 1 {
					amin = cmin_y
					amax = cmax_y
				} else if axis == 2 {
					amin = cmin_z
					amax = cmax_z
				}
				extent := amax - amin
				if extent > 0.00001 && vpt_isfinite_f32(extent) {
					for b := u32(0); b < vpt_sah_bins; b++ {
						bins_buf.d[b] = VptSahBin{
							bmin_x: vpt_big_f32
							bmin_y: vpt_big_f32
							bmin_z: vpt_big_f32
							bmax_x: -vpt_big_f32
							bmax_y: -vpt_big_f32
							bmax_z: -vpt_big_f32
							count:  0
						}
					}

					inv_ext := f32(vpt_sah_bins) / extent
					for k := first; k < end_k; k++ {
						p := unsafe { &prims[k] }
						mut cv := p.cx
						if axis == 1 {
							cv = p.cy
						} else if axis == 2 {
							cv = p.cz
						}
						bi_f := (cv - amin) * inv_ext
						mut bi := u32(0)
						if bi_f >= f32(vpt_sah_bins) {
							bi = vpt_sah_bins - 1
						} else if bi_f > 0.0 {
							bi = u32(bi_f)
						}
						bins_buf.d[bi].count++
						bins_buf.d[bi].bmin_x = vpt_min_f32(bins_buf.d[bi].bmin_x, p.bmin_x)
						bins_buf.d[bi].bmin_y = vpt_min_f32(bins_buf.d[bi].bmin_y, p.bmin_y)
						bins_buf.d[bi].bmin_z = vpt_min_f32(bins_buf.d[bi].bmin_z, p.bmin_z)
						bins_buf.d[bi].bmax_x = vpt_max_f32(bins_buf.d[bi].bmax_x, p.bmax_x)
						bins_buf.d[bi].bmax_y = vpt_max_f32(bins_buf.d[bi].bmax_y, p.bmax_y)
						bins_buf.d[bi].bmax_z = vpt_max_f32(bins_buf.d[bi].bmax_z, p.bmax_z)
					}

					mut lmx := vpt_big_f32
					mut lmy := vpt_big_f32
					mut lmz := vpt_big_f32
					mut lxx := -vpt_big_f32
					mut lxy := -vpt_big_f32
					mut lxz := -vpt_big_f32
					mut lsum := u32(0)
					mut rmx := vpt_big_f32
					mut rmy := vpt_big_f32
					mut rmz := vpt_big_f32
					mut rxx := -vpt_big_f32
					mut rxy := -vpt_big_f32
					mut rxz := -vpt_big_f32
					mut rsum := u32(0)

					for s := u32(0); s < 7; s++ {
						lb := bins_buf.d[s]
						lsum += lb.count
						if lb.count > 0 {
							lmx = vpt_min_f32(lmx, lb.bmin_x)
							lmy = vpt_min_f32(lmy, lb.bmin_y)
							lmz = vpt_min_f32(lmz, lb.bmin_z)
							lxx = vpt_max_f32(lxx, lb.bmax_x)
							lxy = vpt_max_f32(lxy, lb.bmax_y)
							lxz = vpt_max_f32(lxz, lb.bmax_z)
						}
						left_cnt_buf.d[s] = lsum
						left_area_buf.d[s] = vpt_aabb_area(lmx, lmy, lmz, lxx, lxy, lxz)

						rb := bins_buf.d[7 - s]
						rsum += rb.count
						if rb.count > 0 {
							rmx = vpt_min_f32(rmx, rb.bmin_x)
							rmy = vpt_min_f32(rmy, rb.bmin_y)
							rmz = vpt_min_f32(rmz, rb.bmin_z)
							rxx = vpt_max_f32(rxx, rb.bmax_x)
							rxy = vpt_max_f32(rxy, rb.bmax_y)
							rxz = vpt_max_f32(rxz, rb.bmax_z)
						}
						right_cnt_buf.d[6 - s] = rsum
						right_area_buf.d[6 - s] = vpt_aabb_area(rmx, rmy, rmz, rxx, rxy, rxz)
					}

					bin_w := extent / f32(vpt_sah_bins)
					for s := u32(0); s < 7; s++ {
						lc := left_cnt_buf.d[s]
						rc := right_cnt_buf.d[s]
						if lc > 0 && rc > 0 {
							cost := f32(lc) * left_area_buf.d[s] + f32(rc) * right_area_buf.d[s]
							if cost < best_cost {
								best_cost = cost
								best_axis = i32(axis)
								best_pos = amin + f32(s + 1) * bin_w
							}
						}
					}
				}
			}

			mut mid := first
			if best_axis >= 0 {
				mut lo := first
				mut hi := i64(end_k) - 1
				for i64(lo) <= hi {
					p := unsafe { &prims[lo] }
					mut cv := p.cx
					if best_axis == 1 {
						cv = p.cy
					} else if best_axis == 2 {
						cv = p.cz
					}
					if cv < best_pos {
						lo++
					} else {
						unsafe {
							tmp := prims[lo]
							prims[lo] = prims[u32(hi)]
							prims[u32(hi)] = tmp
						}
						hi--
					}
				}
				mid = lo
			}

			mut do_split := true
			if mid <= first || mid >= end_k {
				if cnt <= leaf_max * 2 {
					do_split = false
				} else {
					mid = first + (cnt / 2)
				}
			}

			if do_split {
				left_cnt_f := mid - first
				right_cnt_f := end_k - mid

				mut lmn_x := vpt_big_f32
				mut lmn_y := vpt_big_f32
				mut lmn_z := vpt_big_f32
				mut lmx_x := -vpt_big_f32
				mut lmx_y := -vpt_big_f32
				mut lmx_z := -vpt_big_f32
				for k := first; k < mid; k++ {
					p := unsafe { &prims[k] }
					lmn_x = vpt_min_f32(lmn_x, p.bmin_x)
					lmn_y = vpt_min_f32(lmn_y, p.bmin_y)
					lmn_z = vpt_min_f32(lmn_z, p.bmin_z)
					lmx_x = vpt_max_f32(lmx_x, p.bmax_x)
					lmx_y = vpt_max_f32(lmx_y, p.bmax_y)
					lmx_z = vpt_max_f32(lmx_z, p.bmax_z)
				}

				mut rmn_x := vpt_big_f32
				mut rmn_y := vpt_big_f32
				mut rmn_z := vpt_big_f32
				mut rmx_x := -vpt_big_f32
				mut rmx_y := -vpt_big_f32
				mut rmx_z := -vpt_big_f32
				for k := mid; k < end_k; k++ {
					p := unsafe { &prims[k] }
					rmn_x = vpt_min_f32(rmn_x, p.bmin_x)
					rmn_y = vpt_min_f32(rmn_y, p.bmin_y)
					rmn_z = vpt_min_f32(rmn_z, p.bmin_z)
					rmx_x = vpt_max_f32(rmx_x, p.bmax_x)
					rmx_y = vpt_max_f32(rmx_y, p.bmax_y)
					rmx_z = vpt_max_f32(rmx_z, p.bmax_z)
				}

				left_idx := node_count
				right_idx := node_count + 1
				node_count += 2

				unsafe {
					out_nodes[n_idx].left_first = left_idx
					out_nodes[n_idx].prim_count = 0

					out_nodes[left_idx] = VerglasPtBvhNode{
						bmin_x:     lmn_x
						bmin_y:     lmn_y
						bmin_z:     lmn_z
						left_first: first
						bmax_x:     lmx_x
						bmax_y:     lmx_y
						bmax_z:     lmx_z
						prim_count: left_cnt_f
					}
					out_nodes[right_idx] = VerglasPtBvhNode{
						bmin_x:     rmn_x
						bmin_y:     rmn_y
						bmin_z:     rmn_z
						left_first: mid
						bmax_x:     rmx_x
						bmax_y:     rmx_y
						bmax_z:     rmx_z
						prim_count: right_cnt_f
					}
				}

				next_depth := depth + 1
				if left_cnt_f >= right_cnt_f {
					unsafe {
						stack[sp] = VptBuildJob{
							node_idx: left_idx
							first:    first
							count:    left_cnt_f
							depth:    next_depth
						}
						stack[sp + 1] = VptBuildJob{
							node_idx: right_idx
							first:    mid
							count:    right_cnt_f
							depth:    next_depth
						}
					}
				} else {
					unsafe {
						stack[sp] = VptBuildJob{
							node_idx: right_idx
							first:    mid
							count:    right_cnt_f
							depth:    next_depth
						}
						stack[sp + 1] = VptBuildJob{
							node_idx: left_idx
							first:    first
							count:    left_cnt_f
							depth:    next_depth
						}
					}
				}
				sp += 2
			}
		}
	}

	return node_count
}

@[direct_array_access]
fn vpt_build_blas_impl(verts_bytes &u8, vert_count u32, vert_stride uint, indices &u32, raw_tri_cnt u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_tris &VerglasPtTri, out_tri_count &u32, prims &VerglasPtPrimInfo, raw_tris &VerglasPtTri) u32 {
	aligned_verts := (vert_stride & uint(3)) == 0 && (uint(verts_bytes) & uint(3)) == 0
	mut valid_cnt := u32(0)
	for t := u32(0); t < raw_tri_cnt; t++ {
		i0 := unsafe { indices[t * 3] }
		i1 := unsafe { indices[t * 3 + 1] }
		i2 := unsafe { indices[t * 3 + 2] }
		if i0 < vert_count && i1 < vert_count && i2 < vert_count {
			mut x0 := f32(0.0)
			mut y0 := f32(0.0)
			mut z0 := f32(0.0)
			mut x1 := f32(0.0)
			mut y1 := f32(0.0)
			mut z1 := f32(0.0)
			mut x2 := f32(0.0)
			mut y2 := f32(0.0)
			mut z2 := f32(0.0)
			if aligned_verts {
				p0 := unsafe { &f32(&verts_bytes[uint(i0) * vert_stride]) }
				p1 := unsafe { &f32(&verts_bytes[uint(i1) * vert_stride]) }
				p2 := unsafe { &f32(&verts_bytes[uint(i2) * vert_stride]) }
				x0 = unsafe { p0[0] }
				y0 = unsafe { p0[1] }
				z0 = unsafe { p0[2] }
				x1 = unsafe { p1[0] }
				y1 = unsafe { p1[1] }
				z1 = unsafe { p1[2] }
				x2 = unsafe { p2[0] }
				y2 = unsafe { p2[1] }
				z2 = unsafe { p2[2] }
			} else {
				b0 := unsafe { &verts_bytes[uint(i0) * vert_stride] }
				b1 := unsafe { &verts_bytes[uint(i1) * vert_stride] }
				b2 := unsafe { &verts_bytes[uint(i2) * vert_stride] }
				x0 = vpt_read_f32_le(b0)
				y0 = vpt_read_f32_le(unsafe { b0 + 4 })
				z0 = vpt_read_f32_le(unsafe { b0 + 8 })
				x1 = vpt_read_f32_le(b1)
				y1 = vpt_read_f32_le(unsafe { b1 + 4 })
				z1 = vpt_read_f32_le(unsafe { b1 + 8 })
				x2 = vpt_read_f32_le(b2)
				y2 = vpt_read_f32_le(unsafe { b2 + 4 })
				z2 = vpt_read_f32_le(unsafe { b2 + 8 })
			}
			if !vpt_isfinite_f32(x0) || !vpt_isfinite_f32(y0) || !vpt_isfinite_f32(z0)
				|| !vpt_isfinite_f32(x1) || !vpt_isfinite_f32(y1) || !vpt_isfinite_f32(z1)
				|| !vpt_isfinite_f32(x2) || !vpt_isfinite_f32(y2) || !vpt_isfinite_f32(z2) {
				continue
			}
			e1x := x1 - x0
			e1y := y1 - y0
			e1z := z1 - z0
			e2x := x2 - x0
			e2y := y2 - y0
			e2z := z2 - z0
			if !vpt_isfinite_f32(e1x) || !vpt_isfinite_f32(e1y) || !vpt_isfinite_f32(e1z)
				|| !vpt_isfinite_f32(e2x) || !vpt_isfinite_f32(e2y) || !vpt_isfinite_f32(e2z) {
				continue
			}
			nx := e1y * e2z - e1z * e2y
			ny := e1z * e2x - e1x * e2z
			nz := e1x * e2y - e1y * e2x
			nlen := vpt_sqrt_f32(nx * nx + ny * ny + nz * nz)
			third := f32(1.0) / f32(3.0)
			cx := x0 * third + x1 * third + x2 * third
			cy := y0 * third + y1 * third + y2 * third
			cz := z0 * third + z1 * third + z2 * third
			if vpt_isfinite_f32(nlen) && nlen > 0.0000001 && vpt_isfinite_f32(cx)
				&& vpt_isfinite_f32(cy) && vpt_isfinite_f32(cz) {
				inv_l := f32(1.0) / nlen
				unsafe {
					raw_tris[valid_cnt].v0[0] = x0
					raw_tris[valid_cnt].v0[1] = y0
					raw_tris[valid_cnt].v0[2] = z0
					raw_tris[valid_cnt].v0[3] = 0.0
					raw_tris[valid_cnt].e1[0] = e1x
					raw_tris[valid_cnt].e1[1] = e1y
					raw_tris[valid_cnt].e1[2] = e1z
					raw_tris[valid_cnt].e1[3] = 0.0
					raw_tris[valid_cnt].e2[0] = e2x
					raw_tris[valid_cnt].e2[1] = e2y
					raw_tris[valid_cnt].e2[2] = e2z
					raw_tris[valid_cnt].e2[3] = 0.0
					raw_tris[valid_cnt].nrm_area[0] = nx * inv_l
					raw_tris[valid_cnt].nrm_area[1] = ny * inv_l
					raw_tris[valid_cnt].nrm_area[2] = nz * inv_l
					raw_tris[valid_cnt].nrm_area[3] = f32(0.5) * nlen
					prims[valid_cnt] = VerglasPtPrimInfo{
						bmin_x:   vpt_min_f32(x0, vpt_min_f32(x1, x2))
						bmin_y:   vpt_min_f32(y0, vpt_min_f32(y1, y2))
						bmin_z:   vpt_min_f32(z0, vpt_min_f32(z1, z2))
						cx:       cx
						bmax_x:   vpt_max_f32(x0, vpt_max_f32(x1, x2))
						bmax_y:   vpt_max_f32(y0, vpt_max_f32(y1, y2))
						bmax_z:   vpt_max_f32(z0, vpt_max_f32(z1, z2))
						cy:       cy
						cz:       cz
						orig_idx: valid_cnt
					}
				}
				valid_cnt++
			}
		}
	}

	if valid_cnt == 0 {
		return 0
	}

	nc := vpt_build_bvh_core(prims, valid_cnt, vpt_leaf_max_tris, out_nodes, max_nodes)
	if nc == 0 {
		return 0
	}

	for k := u32(0); k < valid_cnt; k++ {
		unsafe {
			oi := prims[k].orig_idx
			out_tris[k] = raw_tris[oi]
		}
	}

	unsafe {
		if out_tri_count != nil {
			*out_tri_count = valid_cnt
		}
	}
	return nc
}

@[noinline]
fn vpt_build_blas_stack_both(verts_bytes &u8, vert_count u32, vert_stride uint, indices &u32, raw_tri_cnt u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_tris &VerglasPtTri, out_tri_count &u32) u32 {
	prims := unsafe { &VerglasPtPrimInfo(C.__builtin_alloca(sizeof(VerglasPtPrimInfo) * 256)) }
	raw_tris := unsafe { &VerglasPtTri(C.__builtin_alloca(sizeof(VerglasPtTri) * 256)) }
	return vpt_build_blas_impl(verts_bytes, vert_count, vert_stride, indices, raw_tri_cnt,
		out_nodes, max_nodes, out_tris, out_tri_count, prims, raw_tris)
}

@[noinline]
fn vpt_build_blas_stack_prims(verts_bytes &u8, vert_count u32, vert_stride uint, indices &u32, raw_tri_cnt u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_tris &VerglasPtTri, out_tri_count &u32, scratch_tris &VerglasPtTri) u32 {
	prims := unsafe { &VerglasPtPrimInfo(C.__builtin_alloca(sizeof(VerglasPtPrimInfo) * 256)) }
	return vpt_build_blas_impl(verts_bytes, vert_count, vert_stride, indices, raw_tri_cnt,
		out_nodes, max_nodes, out_tris, out_tri_count, prims, scratch_tris)
}

@[noinline]
fn vpt_build_blas_stack_tris(verts_bytes &u8, vert_count u32, vert_stride uint, indices &u32, raw_tri_cnt u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_tris &VerglasPtTri, out_tri_count &u32, scratch_prims &VerglasPtPrimInfo) u32 {
	raw_tris := unsafe { &VerglasPtTri(C.__builtin_alloca(sizeof(VerglasPtTri) * 256)) }
	return vpt_build_blas_impl(verts_bytes, vert_count, vert_stride, indices, raw_tri_cnt,
		out_nodes, max_nodes, out_tris, out_tri_count, scratch_prims, raw_tris)
}

// Freestanding BLAS builder: caller supplies scratch_prims & scratch_tris (or nil for <= 256 tris).
@[direct_array_access]
@[export: 'verglas_pt_build_blas']
pub fn verglas_pt_build_blas(verts_bytes &u8, vert_count u32, vert_stride uint, indices &u32, index_count u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_tris &VerglasPtTri, max_tris u32, out_tri_count &u32, scratch_prims &VerglasPtPrimInfo, scratch_tris &VerglasPtTri) u32 {
	unsafe {
		if out_tri_count != nil {
			*out_tri_count = 0
		}
		if verts_bytes == nil || indices == nil || out_nodes == nil || out_tris == nil {
			return 0
		}
	}
	if vert_count < 3 || index_count < 3 || vert_stride < 12 || max_nodes == 0 || max_tris == 0 {
		return 0
	}

	mut raw_tri_cnt := index_count / 3
	if raw_tri_cnt > max_tris {
		raw_tri_cnt = max_tris
	}
	if raw_tri_cnt == 0 {
		return 0
	}

	has_prims := unsafe { scratch_prims != nil }
	has_tris := unsafe { scratch_tris != nil }
	if has_prims && has_tris {
		return vpt_build_blas_impl(verts_bytes, vert_count, vert_stride, indices, raw_tri_cnt,
			out_nodes, max_nodes, out_tris, out_tri_count, scratch_prims, scratch_tris)
	}
	if raw_tri_cnt > 256 {
		return 0
	}
	if !has_prims && !has_tris {
		return vpt_build_blas_stack_both(verts_bytes, vert_count, vert_stride, indices,
			raw_tri_cnt, out_nodes, max_nodes, out_tris, out_tri_count)
	}
	if !has_prims {
		return vpt_build_blas_stack_prims(verts_bytes, vert_count, vert_stride, indices,
			raw_tri_cnt, out_nodes, max_nodes, out_tris, out_tri_count, scratch_tris)
	}
	return vpt_build_blas_stack_tris(verts_bytes, vert_count, vert_stride, indices, raw_tri_cnt,
		out_nodes, max_nodes, out_tris, out_tri_count, scratch_prims)
}

@[inline]
@[direct_array_access]
fn vpt_copy_instance(dst &VerglasPtInstance, src &VerglasPtInstance) {
	for j := u32(0); j < 4; j++ {
		unsafe {
			dst.inv_r0[j] = bits_to_f32(f32_to_bits(src.inv_r0[j]))
			dst.inv_r1[j] = bits_to_f32(f32_to_bits(src.inv_r1[j]))
			dst.inv_r2[j] = bits_to_f32(f32_to_bits(src.inv_r2[j]))
			dst.nrm_r0[j] = bits_to_f32(f32_to_bits(src.nrm_r0[j]))
			dst.nrm_r1[j] = bits_to_f32(f32_to_bits(src.nrm_r1[j]))
			dst.nrm_r2[j] = bits_to_f32(f32_to_bits(src.nrm_r2[j]))
			dst.albedo_rough[j] = bits_to_f32(f32_to_bits(src.albedo_rough[j]))
			dst.emissive_metal[j] = bits_to_f32(f32_to_bits(src.emissive_metal[j]))
			dst.aabb_min_id[j] = bits_to_f32(f32_to_bits(src.aabb_min_id[j]))
			dst.aabb_max_pad[j] = bits_to_f32(f32_to_bits(src.aabb_max_pad[j]))
		}
	}
}

@[direct_array_access]
fn vpt_build_tlas_impl(in_insts &VerglasPtInstance, inst_count u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_insts &VerglasPtInstance, prims &VerglasPtPrimInfo) u32 {
	for i := u32(0); i < inst_count; i++ {
		ins := unsafe { &in_insts[i] }
		mnx := ins.aabb_min_id[0]
		mny := ins.aabb_min_id[1]
		mnz := ins.aabb_min_id[2]
		mxx := ins.aabb_max_pad[0]
		mxy := ins.aabb_max_pad[1]
		mxz := ins.aabb_max_pad[2]
		if !vpt_isfinite_f32(mnx) || !vpt_isfinite_f32(mny) || !vpt_isfinite_f32(mnz)
			|| !vpt_isfinite_f32(mxx) || !vpt_isfinite_f32(mxy) || !vpt_isfinite_f32(mxz)
			|| mnx > mxx || mny > mxy || mnz > mxz {
			return 0
		}
		unsafe {
			prims[i] = VerglasPtPrimInfo{
				bmin_x:   mnx
				bmin_y:   mny
				bmin_z:   mnz
				cx:       f32(0.5) * mnx + f32(0.5) * mxx
				bmax_x:   mxx
				bmax_y:   mxy
				bmax_z:   mxz
				cy:       f32(0.5) * mny + f32(0.5) * mxy
				cz:       f32(0.5) * mnz + f32(0.5) * mxz
				orig_idx: i
			}
		}
	}

	nc := vpt_build_bvh_core(prims, inst_count, vpt_leaf_max_insts, out_nodes, max_nodes)

	for i := u32(0); i < inst_count; i++ {
		unsafe {
			oi := prims[i].orig_idx
			vpt_copy_instance(&out_insts[i], &in_insts[oi])
		}
	}
	return nc
}

@[noinline]
fn vpt_build_tlas_stack_prims(in_insts &VerglasPtInstance, inst_count u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_insts &VerglasPtInstance) u32 {
	prims := unsafe { &VerglasPtPrimInfo(C.__builtin_alloca(sizeof(VerglasPtPrimInfo) * 256)) }
	return vpt_build_tlas_impl(in_insts, inst_count, out_nodes, max_nodes, out_insts, prims)
}

// Freestanding TLAS builder: caller supplies scratch_prims (or nil for <= 256 instances).
@[direct_array_access]
@[export: 'verglas_pt_build_tlas']
pub fn verglas_pt_build_tlas(in_insts &VerglasPtInstance, inst_count u32, out_nodes &VerglasPtBvhNode, max_nodes u32, out_insts &VerglasPtInstance, scratch_prims &VerglasPtPrimInfo) u32 {
	unsafe {
		if in_insts == nil || out_nodes == nil || out_insts == nil {
			return 0
		}
	}
	if inst_count == 0 || max_nodes == 0 {
		return 0
	}

	if unsafe { scratch_prims != nil } {
		return vpt_build_tlas_impl(in_insts, inst_count, out_nodes, max_nodes, out_insts,
			scratch_prims)
	}
	if inst_count > 256 {
		return 0
	}
	return vpt_build_tlas_stack_prims(in_insts, inst_count, out_nodes, max_nodes, out_insts)
}

// Invert 3x4 affine column-major matrix & compute exact Arvo (1990) world AABB.
@[export: 'verglas_pt_fill_instance_xform']
pub fn verglas_pt_fill_instance_xform(model_m &f32, lmin_x f32, lmin_y f32, lmin_z f32, lmax_x f32, lmax_y f32, lmax_z f32, dst &VerglasPtInstance) u32 {
	unsafe {
		if model_m == nil || dst == nil {
			return 0
		}
	}
	a00 := unsafe { model_m[0] }
	a01 := unsafe { model_m[4] }
	a02 := unsafe { model_m[8] }
	tx := unsafe { model_m[12] }
	a10 := unsafe { model_m[1] }
	a11 := unsafe { model_m[5] }
	a12 := unsafe { model_m[9] }
	ty := unsafe { model_m[13] }
	a20 := unsafe { model_m[2] }
	a21 := unsafe { model_m[6] }
	a22 := unsafe { model_m[10] }
	tz := unsafe { model_m[14] }

	if !vpt_isfinite_f32(a00) || !vpt_isfinite_f32(a01) || !vpt_isfinite_f32(a02)
		|| !vpt_isfinite_f32(tx) || !vpt_isfinite_f32(a10) || !vpt_isfinite_f32(a11)
		|| !vpt_isfinite_f32(a12) || !vpt_isfinite_f32(ty) || !vpt_isfinite_f32(a20)
		|| !vpt_isfinite_f32(a21) || !vpt_isfinite_f32(a22) || !vpt_isfinite_f32(tz)
		|| !vpt_isfinite_f32(lmin_x) || !vpt_isfinite_f32(lmin_y) || !vpt_isfinite_f32(lmin_z)
		|| !vpt_isfinite_f32(lmax_x) || !vpt_isfinite_f32(lmax_y) || !vpt_isfinite_f32(lmax_z)
		|| lmin_x > lmax_x || lmin_y > lmax_y || lmin_z > lmax_z {
		return 0
	}

	c00 := a11 * a22 - a12 * a21
	c01 := a12 * a20 - a10 * a22
	c02 := a10 * a21 - a11 * a20
	det := a00 * c00 + a01 * c01 + a02 * c02
	if !vpt_isfinite_f32(det) || vpt_abs_f32(det) < 0.0000000001 {
		return 0
	}
	inv_det := f32(1.0) / det

	i00 := c00 * inv_det
	i01 := (a02 * a21 - a01 * a22) * inv_det
	i02 := (a01 * a12 - a02 * a11) * inv_det

	i10 := c01 * inv_det
	i11 := (a00 * a22 - a02 * a20) * inv_det
	i12 := (a02 * a10 - a00 * a12) * inv_det

	i20 := c02 * inv_det
	i21 := (a01 * a20 - a00 * a21) * inv_det
	i22 := (a00 * a11 - a01 * a10) * inv_det

	itx := -(i00 * tx + i01 * ty + i02 * tz)
	ity := -(i10 * tx + i11 * ty + i12 * tz)
	itz := -(i20 * tx + i21 * ty + i22 * tz)

	cx := f32(0.5) * lmin_x + f32(0.5) * lmax_x
	cy := f32(0.5) * lmin_y + f32(0.5) * lmax_y
	cz := f32(0.5) * lmin_z + f32(0.5) * lmax_z
	ex := f32(0.5) * lmax_x - f32(0.5) * lmin_x
	ey := f32(0.5) * lmax_y - f32(0.5) * lmin_y
	ez := f32(0.5) * lmax_z - f32(0.5) * lmin_z
	wcx := a00 * cx + a01 * cy + a02 * cz + tx
	wcy := a10 * cx + a11 * cy + a12 * cz + ty
	wcz := a20 * cx + a21 * cy + a22 * cz + tz
	wex := vpt_abs_f32(a00) * ex + vpt_abs_f32(a01) * ey + vpt_abs_f32(a02) * ez + f32(0.002)
	wey := vpt_abs_f32(a10) * ex + vpt_abs_f32(a11) * ey + vpt_abs_f32(a12) * ez + f32(0.002)
	wez := vpt_abs_f32(a20) * ex + vpt_abs_f32(a21) * ey + vpt_abs_f32(a22) * ez + f32(0.002)
	wmin_x := wcx - wex
	wmin_y := wcy - wey
	wmin_z := wcz - wez
	wmax_x := wcx + wex
	wmax_y := wcy + wey
	wmax_z := wcz + wez
	if !vpt_isfinite_f32(i00) || !vpt_isfinite_f32(i01) || !vpt_isfinite_f32(i02)
		|| !vpt_isfinite_f32(i10) || !vpt_isfinite_f32(i11) || !vpt_isfinite_f32(i12)
		|| !vpt_isfinite_f32(i20) || !vpt_isfinite_f32(i21) || !vpt_isfinite_f32(i22)
		|| !vpt_isfinite_f32(itx) || !vpt_isfinite_f32(ity) || !vpt_isfinite_f32(itz)
		|| !vpt_isfinite_f32(wmin_x) || !vpt_isfinite_f32(wmin_y) || !vpt_isfinite_f32(wmin_z)
		|| !vpt_isfinite_f32(wmax_x) || !vpt_isfinite_f32(wmax_y) || !vpt_isfinite_f32(wmax_z) {
		return 0
	}

	unsafe {
		dst.inv_r0[0] = i00
		dst.inv_r0[1] = i01
		dst.inv_r0[2] = i02
		dst.inv_r0[3] = itx
		dst.inv_r1[0] = i10
		dst.inv_r1[1] = i11
		dst.inv_r1[2] = i12
		dst.inv_r1[3] = ity
		dst.inv_r2[0] = i20
		dst.inv_r2[1] = i21
		dst.inv_r2[2] = i22
		dst.inv_r2[3] = itz

		dst.nrm_r0[0] = i00
		dst.nrm_r0[1] = i10
		dst.nrm_r0[2] = i20
		dst.nrm_r1[0] = i01
		dst.nrm_r1[1] = i11
		dst.nrm_r1[2] = i21
		dst.nrm_r2[0] = i02
		dst.nrm_r2[1] = i12
		dst.nrm_r2[2] = i22

		dst.aabb_min_id[0] = wmin_x
		dst.aabb_min_id[1] = wmin_y
		dst.aabb_min_id[2] = wmin_z
		dst.aabb_max_pad[0] = wmax_x
		dst.aabb_max_pad[1] = wmax_y
		dst.aabb_max_pad[2] = wmax_z
	}
	return 1
}

// ── CPU Reference 2-Level BVH Tracer ─────────────────────────────────────────

@[inline]
fn vpt_ray_aabb_cpu(ox f32, oy f32, oz f32, dx f32, dy f32, dz f32, n &VerglasPtBvhNode, tmin f32, tmax f32) f32 {
	inf := bits_to_f32(u32(0x7f800000))
	if !vpt_isfinite_f32(n.bmin_x) || !vpt_isfinite_f32(n.bmin_y) || !vpt_isfinite_f32(n.bmin_z)
		|| !vpt_isfinite_f32(n.bmax_x) || !vpt_isfinite_f32(n.bmax_y) || !vpt_isfinite_f32(n.bmax_z)
		|| n.bmin_x > n.bmax_x || n.bmin_y > n.bmax_y || n.bmin_z > n.bmax_z {
		return inf
	}
	mut tn := tmin
	mut tf := tmax
	if vpt_abs_f32(dx) < f32(1.0e-30) {
		if ox < n.bmin_x || ox > n.bmax_x {
			return inf
		}
	} else {
		inv_dx := f32(1.0) / dx
		mut t0x := (n.bmin_x - ox) * inv_dx
		mut t1x := (n.bmax_x - ox) * inv_dx
		if t0x > t1x {
			tmp := t0x
			t0x = t1x
			t1x = tmp
		}
		if t0x > tn {
			tn = t0x
		}
		if t1x < tf {
			tf = t1x
		}
		if tf < tn {
			return inf
		}
	}
	if vpt_abs_f32(dy) < f32(1.0e-30) {
		if oy < n.bmin_y || oy > n.bmax_y {
			return inf
		}
	} else {
		inv_dy := f32(1.0) / dy
		mut t0y := (n.bmin_y - oy) * inv_dy
		mut t1y := (n.bmax_y - oy) * inv_dy
		if t0y > t1y {
			tmp := t0y
			t0y = t1y
			t1y = tmp
		}
		if t0y > tn {
			tn = t0y
		}
		if t1y < tf {
			tf = t1y
		}
		if tf < tn {
			return inf
		}
	}
	if vpt_abs_f32(dz) < f32(1.0e-30) {
		if oz < n.bmin_z || oz > n.bmax_z {
			return inf
		}
	} else {
		inv_dz := f32(1.0) / dz
		mut t0z := (n.bmin_z - oz) * inv_dz
		mut t1z := (n.bmax_z - oz) * inv_dz
		if t0z > t1z {
			tmp := t0z
			t0z = t1z
			t1z = tmp
		}
		if t0z > tn {
			tn = t0z
		}
		if t1z < tf {
			tf = t1z
		}
		if tf < tn {
			return inf
		}
	}
	if tf >= tn && vpt_isfinite_f32(tn) {
		return tn
	}
	return inf
}

@[direct_array_access]
fn vpt_trace_tlas_cpu_impl(ox f32, oy f32, oz f32, dx f32, dy f32, dz f32, tmin f32, tmax_in f32, tlas_nodes &VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts &VerglasPtInstance, blas_nodes &VerglasPtBvhNode, blas_node_cnt u32, blas_tris &VerglasPtTri, blas_tri_cnt u32, any_hit u32, check_blas_bounds bool) VerglasPtHitCpu {
	mut res := VerglasPtHitCpu{
		t:  tmax_in
		ny: 1.0
	}
	unsafe {
		if tlas_nodes == nil || tlas_insts == nil || blas_nodes == nil || blas_tris == nil {
			return res
		}
	}
	if tlas_node_cnt == 0 || (check_blas_bounds && (blas_node_cnt == 0 || blas_tri_cnt == 0))
		|| !vpt_isfinite_f32(ox) || !vpt_isfinite_f32(oy) || !vpt_isfinite_f32(oz)
		|| !vpt_isfinite_f32(dx) || !vpt_isfinite_f32(dy) || !vpt_isfinite_f32(dz)
		|| !vpt_isfinite_f32(tmin) || !vpt_isfinite_f32(tmax_in) || tmax_in <= tmin
		|| (dx == 0.0 && dy == 0.0 && dz == 0.0) {
		return res
	}

	if !vpt_isfinite_f32(vpt_ray_aabb_cpu(ox, oy, oz, dx, dy, dz, unsafe { &tlas_nodes[0] },
		tmin, res.t)) {
		return res
	}

	tstack := unsafe { &u32(C.__builtin_alloca(sizeof(u32) * 128)) }
	bstack := unsafe { &u32(C.__builtin_alloca(sizeof(u32) * 128)) }
	mut tsp := u32(1)
	unsafe {
		tstack[0] = 0
	}

	for tsp > 0 {
		tsp--
		ni := unsafe { tstack[tsp] }
		nd := unsafe { &tlas_nodes[ni] }
		if nd.prim_count > 0 {
			for ii := u32(0); ii < nd.prim_count; ii++ {
				inst_id := nd.left_first + ii
				ins := unsafe { &tlas_insts[inst_id] }
				ifl := f32_to_bits(ins.nrm_r2[3])
				if any_hit == 0 || (ifl & vpt_inst_flag_cast_shadow) != 0 {
					double_sided := (ifl & vpt_inst_flag_double_sided) != 0
					broot := f32_to_bits(ins.nrm_r0[3])
					if check_blas_bounds && broot >= blas_node_cnt {
						continue
					}
					btri_base := f32_to_bits(ins.nrm_r1[3])
					lox := ins.inv_r0[0] * ox + ins.inv_r0[1] * oy + ins.inv_r0[2] * oz + ins.inv_r0[3]
					loy := ins.inv_r1[0] * ox + ins.inv_r1[1] * oy + ins.inv_r1[2] * oz + ins.inv_r1[3]
					loz := ins.inv_r2[0] * ox + ins.inv_r2[1] * oy + ins.inv_r2[2] * oz + ins.inv_r2[3]
					ldx := ins.inv_r0[0] * dx + ins.inv_r0[1] * dy + ins.inv_r0[2] * dz
					ldy := ins.inv_r1[0] * dx + ins.inv_r1[1] * dy + ins.inv_r1[2] * dz
					ldz := ins.inv_r2[0] * dx + ins.inv_r2[1] * dy + ins.inv_r2[2] * dz
					if !vpt_isfinite_f32(lox) || !vpt_isfinite_f32(loy) || !vpt_isfinite_f32(loz)
						|| !vpt_isfinite_f32(ldx) || !vpt_isfinite_f32(ldy) || !vpt_isfinite_f32(ldz)
						|| (ldx == 0.0 && ldy == 0.0 && ldz == 0.0) {
						continue
					}
					if vpt_isfinite_f32(vpt_ray_aabb_cpu(lox, loy, loz, ldx, ldy, ldz, unsafe { &blas_nodes[broot] },
						tmin, res.t)) {
						mut bsp := u32(1)
						unsafe {
							bstack[0] = broot
						}
						for bsp > 0 {
							bsp--
							bni := unsafe { bstack[bsp] }
							bnd := unsafe { &blas_nodes[bni] }
							if bnd.prim_count > 0 {
								tri_base_64 := u64(btri_base) + u64(bnd.left_first)
								for ti := u32(0); ti < bnd.prim_count; ti++ {
									tri_id_64 := tri_base_64 + u64(ti)
									if check_blas_bounds && tri_id_64 >= u64(blas_tri_cnt) {
										break
									}
									tri_id := u32(tri_id_64)
									tr := unsafe { &blas_tris[tri_id] }
									px := ldy * tr.e2[2] - ldz * tr.e2[1]
									py := ldz * tr.e2[0] - ldx * tr.e2[2]
									pz := ldx * tr.e2[1] - ldy * tr.e2[0]
									det := tr.e1[0] * px + tr.e1[1] * py + tr.e1[2] * pz
									det_ok := if double_sided {
										vpt_isfinite_f32(det) && vpt_abs_f32(det) > 0.0000001
									} else {
										vpt_isfinite_f32(det) && det > 0.0000001
									}
									if det_ok {
										inv_d := f32(1.0) / det
										tx := lox - tr.v0[0]
										ty := loy - tr.v0[1]
										tz := loz - tr.v0[2]
										u := (tx * px + ty * py + tz * pz) * inv_d
										if vpt_isfinite_f32(u) && u >= 0.0 && u <= 1.0 {
											qx := ty * tr.e1[2] - tz * tr.e1[1]
											qy := tz * tr.e1[0] - tx * tr.e1[2]
											qz := tx * tr.e1[1] - ty * tr.e1[0]
											v := (ldx * qx + ldy * qy + ldz * qz) * inv_d
											if vpt_isfinite_f32(v) && v >= 0.0 && u + v <= 1.0 {
												th := (tr.e2[0] * qx + tr.e2[1] * qy +
													tr.e2[2] * qz) * inv_d
												if vpt_isfinite_f32(th) && th > tmin && th < res.t {
													res.hit = 1
													res.t = th
													res.inst_idx = inst_id
													res.tri_idx = tri_id
													mut wnx := ins.nrm_r0[0] * tr.nrm_area[0] +
														ins.nrm_r0[1] * tr.nrm_area[1] +
														ins.nrm_r0[2] * tr.nrm_area[2]
													mut wny := ins.nrm_r1[0] * tr.nrm_area[0] +
														ins.nrm_r1[1] * tr.nrm_area[1] +
														ins.nrm_r1[2] * tr.nrm_area[2]
													mut wnz := ins.nrm_r2[0] * tr.nrm_area[0] +
														ins.nrm_r2[1] * tr.nrm_area[1] +
														ins.nrm_r2[2] * tr.nrm_area[2]
													wl := vpt_sqrt_f32(wnx * wnx + wny * wny +
														wnz * wnz)
													if vpt_isfinite_f32(wl) && wl > 0.000001 {
														inv_wl := f32(1.0) / wl
														wnx *= inv_wl
														wny *= inv_wl
														wnz *= inv_wl
													} else {
														wnx = 0.0
														wny = 1.0
														wnz = 0.0
													}
													if double_sided
														&& (wnx * dx + wny * dy + wnz * dz) > 0.0 {
														wnx = -wnx
														wny = -wny
														wnz = -wnz
													}
													res.nx = wnx
													res.ny = wny
													res.nz = wnz
													if any_hit != 0 {
														return res
													}
												}
											}
										}
									}
								}
							} else {
								lc_64 := u64(broot) + u64(bnd.left_first)
								rc_64 := lc_64 + 1
								if check_blas_bounds
									&& (lc_64 >= u64(blas_node_cnt) || rc_64 >= u64(blas_node_cnt)) {
									continue
								}
								lc := u32(lc_64)
								rc := u32(rc_64)
								tl := vpt_ray_aabb_cpu(lox, loy, loz, ldx, ldy, ldz,
									unsafe { &blas_nodes[lc] }, tmin, res.t)
								tr_t := vpt_ray_aabb_cpu(lox, loy, loz, ldx, ldy, ldz,
									unsafe { &blas_nodes[rc] }, tmin, res.t)
								hit_l := vpt_isfinite_f32(tl)
								hit_r := vpt_isfinite_f32(tr_t)
								if hit_l && hit_r {
									mut near_c := lc
									mut far_c := rc
									if tr_t < tl {
										near_c = rc
										far_c = lc
									}
									if bsp + 1 < 128 {
										unsafe {
											bstack[bsp] = far_c
										}
										bsp++
									}
									if bsp < 128 {
										unsafe {
											bstack[bsp] = near_c
										}
										bsp++
									}
								} else if hit_l {
									if bsp < 128 {
										unsafe {
											bstack[bsp] = lc
										}
										bsp++
									}
								} else if hit_r {
									if bsp < 128 {
										unsafe {
											bstack[bsp] = rc
										}
										bsp++
									}
								}
							}
						}
					}
				}
			}
		} else {
			lc := nd.left_first
			if lc >= tlas_node_cnt - 1 {
				continue
			}
			rc := lc + 1
			tl := vpt_ray_aabb_cpu(ox, oy, oz, dx, dy, dz, unsafe { &tlas_nodes[lc] },
				tmin, res.t)
			tr_t := vpt_ray_aabb_cpu(ox, oy, oz, dx, dy, dz, unsafe { &tlas_nodes[rc] },
				tmin, res.t)
			hit_l := vpt_isfinite_f32(tl)
			hit_r := vpt_isfinite_f32(tr_t)
			if hit_l && hit_r {
				mut near_c := lc
				mut far_c := rc
				if tr_t < tl {
					near_c = rc
					far_c = lc
				}
				if tsp + 1 < 128 {
					unsafe {
						tstack[tsp] = far_c
					}
					tsp++
				}
				if tsp < 128 {
					unsafe {
						tstack[tsp] = near_c
					}
					tsp++
				}
			} else if hit_l {
				if tsp < 128 {
					unsafe {
						tstack[tsp] = lc
					}
					tsp++
				}
			} else if hit_r {
				if tsp < 128 {
					unsafe {
						tstack[tsp] = rc
					}
					tsp++
				}
			}
		}
	}
	return res
}

@[direct_array_access]
@[export: 'verglas_pt_trace_tlas_cpu']
pub fn verglas_pt_trace_tlas_cpu(ox f32, oy f32, oz f32, dx f32, dy f32, dz f32, tmin f32, tmax_in f32, tlas_nodes &VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts &VerglasPtInstance, blas_nodes &VerglasPtBvhNode, blas_tris &VerglasPtTri, any_hit u32) VerglasPtHitCpu {
	return vpt_trace_tlas_cpu_impl(ox, oy, oz, dx, dy, dz, tmin, tmax_in, tlas_nodes,
		tlas_node_cnt, tlas_insts, blas_nodes, u32(0xffffffff), blas_tris, u32(0xffffffff),
		any_hit, false)
}

@[direct_array_access]
@[export: 'verglas_pt_trace_tlas_cpu_ex']
pub fn verglas_pt_trace_tlas_cpu_ex(ox f32, oy f32, oz f32, dx f32, dy f32, dz f32, tmin f32, tmax_in f32, tlas_nodes &VerglasPtBvhNode, tlas_node_cnt u32, tlas_insts &VerglasPtInstance, blas_nodes &VerglasPtBvhNode, blas_node_cnt u32, blas_tris &VerglasPtTri, blas_tri_cnt u32, any_hit u32) VerglasPtHitCpu {
	return vpt_trace_tlas_cpu_impl(ox, oy, oz, dx, dy, dz, tmin, tmax_in, tlas_nodes,
		tlas_node_cnt, tlas_insts, blas_nodes, blas_node_cnt, blas_tris, blas_tri_cnt,
		any_hit, true)
}

// ── Cascaded World-Space L1 SH Irradiance Probe Helpers ──────────────────────

@[export: 'verglas_pt_probe_toroidal_idx']
pub fn verglas_pt_probe_toroidal_idx(cascade u32, gx i32, gy i32, gz i32) u32 {
	mut c := cascade
	if c >= vpt_probe_cascades {
		c = vpt_probe_cascades - 1
	}
	tx := u32((gx % 32) + 32) & 31
	ty := u32(((gy % 10) + 10) % 10)
	tz := u32((gz % 32) + 32) & 31
	return c * vpt_probe_per_cascade + (ty * 32 + tz) * 32 + tx
}

fn vpt_clamp_grid_i32(v f64) i32 {
	lim := f64(2000000000.0)
	if v > lim {
		return i32(2000000000)
	}
	if v < -lim {
		return i32(-2000000000)
	}
	return i32(v)
}

@[export: 'verglas_pt_probe_snap_origin']
pub fn verglas_pt_probe_snap_origin(cam_x f32, cam_y f32, cam_z f32, spacing f32, out_origin &i32) {
	if unsafe { out_origin == nil } || !vpt_isfinite_f32(spacing) || spacing <= 0.0001
		|| !vpt_isfinite_f32(cam_x) || !vpt_isfinite_f32(cam_y) || !vpt_isfinite_f32(cam_z) {
		return
	}
	sd := f64(spacing)
	gx := vpt_clamp_grid_i32(vpt_floor_f64(f64(cam_x) / sd))
	gy := vpt_clamp_grid_i32(vpt_floor_f64(f64(cam_y) / sd))
	gz := vpt_clamp_grid_i32(vpt_floor_f64(f64(cam_z) / sd))
	unsafe {
		out_origin[0] = gx - 16
		out_origin[1] = gy - 4
		out_origin[2] = gz - 16
		out_origin[3] = 0
	}
}

@[direct_array_access]
@[export: 'verglas_pt_update_probe_cascades']
pub fn verglas_pt_update_probe_cascades(cam_x f32, cam_y f32, cam_z f32, io_c0_origin &i32, io_c1_origin &i32, out_c0_prev &i32, out_c1_prev &i32, reset_all u32) u32 {
	unsafe {
		if io_c0_origin == nil || io_c1_origin == nil || out_c0_prev == nil || out_c1_prev == nil {
			return 0
		}
	}
	if !vpt_isfinite_f32(cam_x) || !vpt_isfinite_f32(cam_y) || !vpt_isfinite_f32(cam_z) {
		if reset_all == 0 {
			for i := 0; i < 4; i++ {
				unsafe {
					out_c0_prev[i] = io_c0_origin[i]
					out_c1_prev[i] = io_c1_origin[i]
				}
			}
		}
		return 0
	}
	mut new_c0 := VptI32x4{}
	mut new_c1 := VptI32x4{}
	verglas_pt_probe_snap_origin(cam_x, cam_y, cam_z, vpt_probe_spacing_c0, unsafe { &new_c0.d[0] })
	verglas_pt_probe_snap_origin(cam_x, cam_y, cam_z, vpt_probe_spacing_c1, unsafe { &new_c1.d[0] })

	if reset_all != 0 {
		for i := 0; i < 4; i++ {
			unsafe {
				io_c0_origin[i] = new_c0.d[i]
				io_c1_origin[i] = new_c1.d[i]
				out_c0_prev[i] = new_c0.d[i]
				out_c1_prev[i] = new_c1.d[i]
			}
		}
		return vpt_probe_total_count
	}

	for i := 0; i < 4; i++ {
		unsafe {
			out_c0_prev[i] = io_c0_origin[i]
			out_c1_prev[i] = io_c1_origin[i]
			io_c0_origin[i] = new_c0.d[i]
			io_c1_origin[i] = new_c1.d[i]
		}
	}

	mut inval := u32(0)
	for c := u32(0); c < 2; c++ {
		mut dx := i64(0)
		mut dy := i64(0)
		mut dz := i64(0)
		if c == 0 {
			unsafe {
				dx = i64(io_c0_origin[0]) - i64(out_c0_prev[0])
				dy = i64(io_c0_origin[1]) - i64(out_c0_prev[1])
				dz = i64(io_c0_origin[2]) - i64(out_c0_prev[2])
			}
		} else {
			unsafe {
				dx = i64(io_c1_origin[0]) - i64(out_c1_prev[0])
				dy = i64(io_c1_origin[1]) - i64(out_c1_prev[1])
				dz = i64(io_c1_origin[2]) - i64(out_c1_prev[2])
			}
		}
		if dx < 0 {
			dx = -dx
		}
		if dy < 0 {
			dy = -dy
		}
		if dz < 0 {
			dz = -dz
		}
		if dx >= 32 || dy >= 10 || dz >= 32 {
			inval += vpt_probe_per_cascade
		} else {
			kept := u32(32 - dx) * u32(10 - dy) * u32(32 - dz)
			inval += vpt_probe_per_cascade - kept
		}
	}
	return inval
}

@[export: 'verglas_pt_sh_accum_dir']
pub fn verglas_pt_sh_accum_dir(probe &VerglasPtProbe, dx f32, dy f32, dz f32, rad_r f32, rad_g f32, rad_b f32, solid_angle_w f32) {
	if unsafe { probe == nil } {
		return
	}
	if !vpt_isfinite_f32(dx) || !vpt_isfinite_f32(dy) || !vpt_isfinite_f32(dz)
		|| !vpt_isfinite_f32(rad_r) || !vpt_isfinite_f32(rad_g) || !vpt_isfinite_f32(rad_b)
		|| !vpt_isfinite_f32(solid_angle_w) || solid_angle_w <= 0.0 {
		return
	}
	// Negative radiance would let later contributions cancel out earlier ones,
	// and an unchecked f32 overflow would turn the whole channel into NaN.
	if rad_r < 0.0 || rad_g < 0.0 || rad_b < 0.0 {
		return
	}
	dlen := vpt_sqrt_f32(dx * dx + dy * dy + dz * dz)
	if !vpt_isfinite_f32(dlen) || dlen <= 0.000001 {
		return
	}
	inv_d := f32(1.0) / dlen
	ndx := dx * inv_d
	ndy := dy * inv_d
	ndz := dz * inv_d
	y0 := f32(0.28209479) * solid_angle_w
	y1 := f32(0.48860251) * ndy * solid_angle_w
	y2 := f32(0.48860251) * ndz * solid_angle_w
	y3 := f32(0.48860251) * ndx * solid_angle_w
	if !vpt_isfinite_f32(y0) || !vpt_isfinite_f32(y1) || !vpt_isfinite_f32(y2)
		|| !vpt_isfinite_f32(y3) {
		return
	}
	c_r0 := rad_r * y0
	c_r1 := rad_r * y1
	c_r2 := rad_r * y2
	c_r3 := rad_r * y3
	c_g0 := rad_g * y0
	c_g1 := rad_g * y1
	c_g2 := rad_g * y2
	c_g3 := rad_g * y3
	c_b0 := rad_b * y0
	c_b1 := rad_b * y1
	c_b2 := rad_b * y2
	c_b3 := rad_b * y3
	if !vpt_isfinite_f32(c_r0) || !vpt_isfinite_f32(c_r1) || !vpt_isfinite_f32(c_r2)
		|| !vpt_isfinite_f32(c_r3) || !vpt_isfinite_f32(c_g0) || !vpt_isfinite_f32(c_g1)
		|| !vpt_isfinite_f32(c_g2) || !vpt_isfinite_f32(c_g3) || !vpt_isfinite_f32(c_b0)
		|| !vpt_isfinite_f32(c_b1) || !vpt_isfinite_f32(c_b2) || !vpt_isfinite_f32(c_b3) {
		return
	}

	mut s_r0 := f32(0.0)
	mut s_r1 := f32(0.0)
	mut s_r2 := f32(0.0)
	mut s_r3 := f32(0.0)
	mut s_g0 := f32(0.0)
	mut s_g1 := f32(0.0)
	mut s_g2 := f32(0.0)
	mut s_g3 := f32(0.0)
	mut s_b0 := f32(0.0)
	mut s_b1 := f32(0.0)
	mut s_b2 := f32(0.0)
	mut s_b3 := f32(0.0)
	unsafe {
		s_r0 = probe.sh_r[0] + c_r0
		s_r1 = probe.sh_r[1] + c_r1
		s_r2 = probe.sh_r[2] + c_r2
		s_r3 = probe.sh_r[3] + c_r3
		s_g0 = probe.sh_g[0] + c_g0
		s_g1 = probe.sh_g[1] + c_g1
		s_g2 = probe.sh_g[2] + c_g2
		s_g3 = probe.sh_g[3] + c_g3
		s_b0 = probe.sh_b[0] + c_b0
		s_b1 = probe.sh_b[1] + c_b1
		s_b2 = probe.sh_b[2] + c_b2
		s_b3 = probe.sh_b[3] + c_b3
	}
	// Reject the whole contribution if any coefficient would leave the f32 range
	// or become non-finite, leaving the probe unchanged.
	if !vpt_isfinite_f32(s_r0) || !vpt_isfinite_f32(s_r1) || !vpt_isfinite_f32(s_r2)
		|| !vpt_isfinite_f32(s_r3) || !vpt_isfinite_f32(s_g0) || !vpt_isfinite_f32(s_g1)
		|| !vpt_isfinite_f32(s_g2) || !vpt_isfinite_f32(s_g3) || !vpt_isfinite_f32(s_b0)
		|| !vpt_isfinite_f32(s_b1) || !vpt_isfinite_f32(s_b2) || !vpt_isfinite_f32(s_b3) {
		return
	}
	unsafe {
		probe.sh_r[0] = s_r0
		probe.sh_r[1] = s_r1
		probe.sh_r[2] = s_r2
		probe.sh_r[3] = s_r3
		probe.sh_g[0] = s_g0
		probe.sh_g[1] = s_g1
		probe.sh_g[2] = s_g2
		probe.sh_g[3] = s_g3
		probe.sh_b[0] = s_b0
		probe.sh_b[1] = s_b1
		probe.sh_b[2] = s_b2
		probe.sh_b[3] = s_b3
	}
}

@[export: 'verglas_pt_sh_eval_irradiance']
pub fn verglas_pt_sh_eval_irradiance(probe &VerglasPtProbe, nx f32, ny f32, nz f32, out_rgb &f32) {
	unsafe {
		if probe == nil || out_rgb == nil {
			return
		}
	}
	if !vpt_isfinite_f32(nx) || !vpt_isfinite_f32(ny) || !vpt_isfinite_f32(nz) {
		unsafe {
			out_rgb[0] = 0.0
			out_rgb[1] = 0.0
			out_rgb[2] = 0.0
		}
		return
	}
	nlen := vpt_sqrt_f32(nx * nx + ny * ny + nz * nz)
	if !vpt_isfinite_f32(nlen) || nlen <= 0.000001 {
		unsafe {
			out_rgb[0] = 0.0
			out_rgb[1] = 0.0
			out_rgb[2] = 0.0
		}
		return
	}
	inv_n := f32(1.0) / nlen
	nnx := nx * inv_n
	nny := ny * inv_n
	nnz := nz * inv_n
	b0 := f32(0.28209479)
	b1 := f32(0.32573501) * nny
	b2 := f32(0.32573501) * nnz
	b3 := f32(0.32573501) * nnx

	mut r := probe.sh_r[0] * b0 + probe.sh_r[1] * b1 + probe.sh_r[2] * b2 + probe.sh_r[3] * b3
	mut g := probe.sh_g[0] * b0 + probe.sh_g[1] * b1 + probe.sh_g[2] * b2 + probe.sh_g[3] * b3
	mut b := probe.sh_b[0] * b0 + probe.sh_b[1] * b1 + probe.sh_b[2] * b2 + probe.sh_b[3] * b3

	if !vpt_isfinite_f32(r) || r < 0.0 {
		r = 0.0
	}
	if !vpt_isfinite_f32(g) || g < 0.0 {
		g = 0.0
	}
	if !vpt_isfinite_f32(b) || b < 0.0 {
		b = 0.0
	}
	unsafe {
		out_rgb[0] = r
		out_rgb[1] = g
		out_rgb[2] = b
	}
}
