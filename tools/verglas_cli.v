// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors
//
// Cross-platform Verglas CLI written in V and linked directly against the
// freestanding H object (build/verglas.o) via include/verglas.h.
//
// Subcommands:
//   verglas-cli info                  Print live H ABI, upscaling & Fast-RT presets
//   verglas-cli build-shaders [out]   Emit verified Corbel IR (.cbir) compute shaders
//   verglas-cli inspect-cbir [dir]    Verify and list Corbel IR (.cbir) modules

module main

import crypto.blake3
import os

#flag -I@DIR/../include
#flag @DIR/../build/verglas.o
#include "verglas.h"

@[typedef]
struct C.VerglasExtent {
	width  u32
	height u32
}

@[typedef]
struct C.VerglasPtQualityParams {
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

fn C.verglas_abi_version() u32
fn C.verglas_quality_scale_factor(quality u32) f32
fn C.verglas_scaled_extent(out_w u32, out_h u32, quality u32) C.VerglasExtent
fn C.verglas_pt_probe_count() u32
fn C.verglas_pt_probe_c0_spacing() f32
fn C.verglas_pt_probe_c1_spacing() f32
fn C.verglas_pt_quality_params(pt_mode u32) C.VerglasPtQualityParams

// Corbel IR ("CBIR" v1) wire constants matching corbel/src/ir.hln & ir_verify.hln.
const cbir_magic = u32(0x52494243)
const cbir_version = u16(1)
const cbir_header_bytes = u64(32)
const cbir_seal_bytes = u64(32)
const cbir_min_bytes = cbir_header_bytes + cbir_seal_bytes
const cbir_max_bytes = u64(16 * 1024 * 1024)

const cbir_max_regs = u8(64)
const cbir_max_loop_depth = 4
const cbir_max_fuel_cap = u32(65536)
const cbir_max_buf_slots = u8(16)
const cbir_max_tex_slots = u8(8)
const cbir_max_stage_io = u16(32)
const cbir_max_params = u16(32)
const cbir_max_consts = u32(65536)

const cbir_stage_vertex = u16(1)
const cbir_stage_fragment = u16(2)
const cbir_stage_compute = u16(3)

const rk_uninit = u8(0)
const rk_f32 = u8(1)
const rk_u32 = u8(2)

const ir_nop = u8(0)
const ir_mov_f = u8(1)
const ir_mov_u = u8(2)
const ir_load_const_f = u8(3)
const ir_load_const_u = u8(4)
const ir_load_const_u_hi = u8(5)
const ir_add_f = u8(6)
const ir_sub_f = u8(7)
const ir_mul_f = u8(8)
const ir_div_f = u8(9)
const ir_fma_f = u8(10)
const ir_min_f = u8(11)
const ir_max_f = u8(12)
const ir_clamp_f = u8(13)
const ir_abs_f = u8(14)
const ir_neg_f = u8(15)
const ir_sqrt_f = u8(16)
const ir_rsqrt_f = u8(17)
const ir_floor_f = u8(18)
const ir_fract_f = u8(19)
const ir_add_u = u8(20)
const ir_sub_u = u8(21)
const ir_mul_u = u8(22)
const ir_and_u = u8(23)
const ir_or_u = u8(24)
const ir_xor_u = u8(25)
const ir_shl_u = u8(26)
const ir_shr_u = u8(27)
const ir_f2u = u8(28)
const ir_u2f = u8(29)
const ir_bitcast_f2u = u8(30)
const ir_bitcast_u2f = u8(31)
const ir_cmp_lt_f = u8(32)
const ir_cmp_le_f = u8(33)
const ir_cmp_gt_f = u8(34)
const ir_cmp_eq_f = u8(35)
const ir_cmp_lt_u = u8(36)
const ir_cmp_eq_u = u8(37)
const ir_select_f = u8(38)
const ir_select_u = u8(39)
const ir_load_in_f = u8(40)
const ir_load_in_u = u8(41)
const ir_store_out_f = u8(42)
const ir_load_buf_f = u8(43)
const ir_load_buf_u = u8(44)
const ir_store_buf_f = u8(45)
const ir_store_buf_u = u8(46)
const ir_sample_tex = u8(47)
const ir_load_param_f = u8(48)
const ir_load_param_u = u8(49)
const ir_loop_begin = u8(50)
const ir_loop_end = u8(51)
const ir_discard = u8(52)
const ir_end = u8(53)
const ir_exp2_f = u8(54)
const ir_log2_f = u8(55)
const ir_sample_hdr = u8(56)
const ir_load_hdr_i = u8(57)
const ir_store_hdr_i = u8(58)

struct CbirHeader {
	version      u16
	stage        u16
	insn_count   u32
	const_count  u32
	loop_fuel    u32
	input_count  u8
	output_count u8
	max_regs     u8
	flags        u8
	wg_x         u16
	wg_y         u16
	wg_z         u16
	reserved     u16
	max_steps    u32
}

fn read_u16_le(b []u8, off int) u16 {
	return u16(b[off]) | (u16(b[off + 1]) << 8)
}

fn read_u32_le(b []u8, off int) u32 {
	return u32(b[off]) | (u32(b[off + 1]) << 8) | (u32(b[off + 2]) << 16) | (u32(b[off + 3]) << 24)
}

fn check_reg_idx(r u8, max_regs u8) ! {
	if r >= max_regs {
		return error('register r${r} out of range (max_regs=${max_regs})')
	}
}

fn check_reg_type(reg_kind [64]u8, r u8, max_regs u8, want u8) ! {
	check_reg_idx(r, max_regs)!
	got := reg_kind[r]
	if got == rk_uninit {
		return error('read of uninitialized register r${r}')
	}
	if got != want {
		return error('register r${r} type mismatch')
	}
}

fn verify_cbir_seal(data []u8, body_end int) ! {
	actual := blake3.sum256(data[..body_end])
	if actual.len != int(cbir_seal_bytes) {
		return error('internal BLAKE3-256 digest length error')
	}
	mut diff := u8(0)
	for k in 0 .. int(cbir_seal_bytes) {
		diff |= data[body_end + k] ^ actual[k]
	}
	if diff != 0 {
		return error('BLAKE3-256 seal mismatch')
	}
}

// verify_cbir validates a Corbel IR v1 module matching corbel/src/ir_verify.hln:
// header bounds, exact length, trailing BLAKE3-256 seal, finite float constants,
// and full single-pass instruction, register-type, slot, stage, loop, and fuel checks.
fn verify_cbir(data []u8) !CbirHeader {
	if u64(data.len) < cbir_min_bytes {
		return error('file smaller than 64-byte CBIR header+seal (${data.len} bytes)')
	}
	if u64(data.len) > cbir_max_bytes {
		return error('file exceeds ${cbir_max_bytes}-byte CBIR size limit (${data.len} bytes)')
	}
	magic := read_u32_le(data, 0)
	if magic != cbir_magic {
		return error('invalid CBIR magic 0x${magic:08x}')
	}
	ver := read_u16_le(data, 4)
	if ver != cbir_version {
		return error('unsupported CBIR version=${ver}')
	}
	stage := read_u16_le(data, 6)
	if stage != cbir_stage_vertex && stage != cbir_stage_fragment && stage != cbir_stage_compute {
		return error('unsupported CBIR stage=${stage}')
	}
	insns := read_u32_le(data, 8)
	consts := read_u32_le(data, 12)
	fuel := read_u32_le(data, 16)
	input_count := data[20]
	output_count := data[21]
	max_regs := data[22]
	flags := data[23]
	wg_x := read_u16_le(data, 24)
	wg_y := read_u16_le(data, 26)
	wg_z := read_u16_le(data, 28)
	reserved := read_u16_le(data, 30)

	if max_regs == 0 || max_regs > cbir_max_regs {
		return error('invalid CBIR max_regs=${max_regs}')
	}
	if fuel == 0 || fuel > cbir_max_fuel_cap {
		return error('invalid CBIR loop_fuel=${fuel}')
	}
	if stage == cbir_stage_compute && (wg_x == 0 || wg_y == 0 || wg_z == 0) {
		return error('compute CBIR module has zero workgroup dimension')
	}
	if u16(input_count) > cbir_max_stage_io || u16(output_count) > cbir_max_stage_io {
		return error('invalid CBIR stage IO counts inputs=${input_count} outputs=${output_count}')
	}
	if consts > cbir_max_consts {
		return error('CBIR const_count=${consts} exceeds limit ${cbir_max_consts}')
	}

	body_len := cbir_header_bytes + u64(insns) * 8 + u64(consts) * 4
	if body_len + cbir_seal_bytes != u64(data.len) {
		return error('CBIR length mismatch: expected ${body_len + cbir_seal_bytes} bytes, got ${data.len}')
	}
	body_end := int(body_len)
	verify_cbir_seal(data, body_end)!

	// Reject NaN and +/-Inf literals in the constant pool.
	c_off := 32 + int(insns) * 8
	for ci in 0 .. int(consts) {
		cbits := read_u32_le(data, c_off + ci * 4)
		if (cbits & 0x7f800000) == 0x7f800000 {
			return error('non-finite float constant at index ${ci} (0x${cbits:08x})')
		}
	}

	// Single-pass bytecode verification matching corbel/src/ir_verify.hln.
	mut reg_kind := [64]u8{}
	mut loop_mult_stack := [4]u64{}
	mut loop_depth := 0
	mut cur_mult := u64(1)
	mut total_steps := u64(0)
	mut saw_end := false

	for i in 0 .. int(insns) {
		off := 32 + i * 8
		op := data[off]
		dst := data[off + 1]
		a := data[off + 2]
		b := data[off + 3]
		c := data[off + 4]
		ins_flags := data[off + 5]
		imm16 := read_u16_le(data, off + 6)

		total_steps += cur_mult
		if total_steps > u64(fuel) {
			return error('CBIR instruction ${i}: loop fuel ${fuel} exceeded')
		}

		match op {
			ir_nop {}
			ir_mov_f {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_mov_u {
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_load_const_f {
				if u32(imm16) >= consts {
					return error('CBIR instruction ${i}: const index ${imm16} out of range (${consts})')
				}
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_load_const_u {
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_load_const_u_hi {
				check_reg_type(reg_kind, dst, max_regs, rk_u32)!
			}
			ir_add_f, ir_sub_f, ir_mul_f, ir_div_f, ir_min_f, ir_max_f {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_type(reg_kind, b, max_regs, rk_f32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_fma_f, ir_clamp_f {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_type(reg_kind, b, max_regs, rk_f32)!
				check_reg_type(reg_kind, c, max_regs, rk_f32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_abs_f, ir_neg_f, ir_sqrt_f, ir_rsqrt_f, ir_floor_f, ir_fract_f, ir_exp2_f,
			ir_log2_f {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_add_u, ir_sub_u, ir_mul_u, ir_and_u, ir_or_u, ir_xor_u, ir_shl_u, ir_shr_u {
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_f2u, ir_bitcast_f2u {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_u2f, ir_bitcast_u2f {
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_cmp_lt_f, ir_cmp_le_f, ir_cmp_gt_f, ir_cmp_eq_f {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_type(reg_kind, b, max_regs, rk_f32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_cmp_lt_u, ir_cmp_eq_u {
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_select_f {
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_type(reg_kind, b, max_regs, rk_f32)!
				check_reg_type(reg_kind, c, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_select_u {
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_u32)!
				check_reg_type(reg_kind, c, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_load_in_f {
				if imm16 >= u16(input_count) || imm16 >= cbir_max_stage_io {
					return error('CBIR instruction ${i}: input slot ${imm16} out of range')
				}
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_load_in_u {
				if imm16 >= u16(input_count) || imm16 >= cbir_max_stage_io {
					return error('CBIR instruction ${i}: input slot ${imm16} out of range')
				}
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_store_out_f {
				if stage == cbir_stage_compute {
					return error('CBIR instruction ${i}: store_out_f disallowed in compute stage')
				}
				if imm16 >= u16(output_count) || imm16 >= cbir_max_stage_io {
					return error('CBIR instruction ${i}: output slot ${imm16} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
			}
			ir_load_param_f {
				if imm16 >= cbir_max_params {
					return error('CBIR instruction ${i}: param slot ${imm16} out of range')
				}
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_load_param_u {
				if imm16 >= cbir_max_params {
					return error('CBIR instruction ${i}: param slot ${imm16} out of range')
				}
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_load_buf_f {
				if ins_flags >= cbir_max_buf_slots {
					return error('CBIR instruction ${i}: buffer slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_f32
			}
			ir_load_buf_u {
				if ins_flags >= cbir_max_buf_slots {
					return error('CBIR instruction ${i}: buffer slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_idx(dst, max_regs)!
				reg_kind[dst] = rk_u32
			}
			ir_store_buf_f {
				if stage != cbir_stage_compute {
					return error('CBIR instruction ${i}: store_buf_f disallowed outside compute stage')
				}
				if ins_flags >= cbir_max_buf_slots {
					return error('CBIR instruction ${i}: buffer slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_f32)!
			}
			ir_store_buf_u {
				if stage != cbir_stage_compute {
					return error('CBIR instruction ${i}: store_buf_u disallowed outside compute stage')
				}
				if ins_flags >= cbir_max_buf_slots {
					return error('CBIR instruction ${i}: buffer slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_u32)!
			}
			ir_sample_tex, ir_sample_hdr {
				if ins_flags >= cbir_max_tex_slots {
					return error('CBIR instruction ${i}: texture slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_f32)!
				check_reg_type(reg_kind, b, max_regs, rk_f32)!
				if u32(dst) + 4 > u32(max_regs) {
					return error('CBIR instruction ${i}: vec4 dst r${dst} exceeds max_regs=${max_regs}')
				}
				reg_kind[dst + 0] = rk_f32
				reg_kind[dst + 1] = rk_f32
				reg_kind[dst + 2] = rk_f32
				reg_kind[dst + 3] = rk_f32
			}
			ir_load_hdr_i {
				if ins_flags >= cbir_max_tex_slots {
					return error('CBIR instruction ${i}: texture slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_u32)!
				if u32(dst) + 4 > u32(max_regs) {
					return error('CBIR instruction ${i}: vec4 dst r${dst} exceeds max_regs=${max_regs}')
				}
				reg_kind[dst + 0] = rk_f32
				reg_kind[dst + 1] = rk_f32
				reg_kind[dst + 2] = rk_f32
				reg_kind[dst + 3] = rk_f32
			}
			ir_store_hdr_i {
				if stage != cbir_stage_compute {
					return error('CBIR instruction ${i}: store_hdr_i disallowed outside compute stage')
				}
				if ins_flags >= cbir_max_tex_slots {
					return error('CBIR instruction ${i}: texture slot ${ins_flags} out of range')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
				check_reg_type(reg_kind, b, max_regs, rk_u32)!
				if u32(c) + 4 > u32(max_regs) {
					return error('CBIR instruction ${i}: vec4 src r${c} exceeds max_regs=${max_regs}')
				}
				check_reg_type(reg_kind, c + 0, max_regs, rk_f32)!
				check_reg_type(reg_kind, c + 1, max_regs, rk_f32)!
				check_reg_type(reg_kind, c + 2, max_regs, rk_f32)!
				check_reg_type(reg_kind, c + 3, max_regs, rk_f32)!
			}
			ir_loop_begin {
				if imm16 == 0 || loop_depth >= cbir_max_loop_depth {
					return error('CBIR instruction ${i}: invalid loop_begin (iters=${imm16}, depth=${loop_depth})')
				}
				next_mult := cur_mult * u64(imm16)
				if next_mult > u64(fuel) {
					return error('CBIR instruction ${i}: loop multiplier exceeds fuel ${fuel}')
				}
				loop_mult_stack[loop_depth] = cur_mult
				loop_depth++
				cur_mult = next_mult
			}
			ir_loop_end {
				if loop_depth == 0 {
					return error('CBIR instruction ${i}: unmatched loop_end')
				}
				loop_depth--
				cur_mult = loop_mult_stack[loop_depth]
			}
			ir_discard {
				if stage != cbir_stage_fragment {
					return error('CBIR instruction ${i}: discard disallowed outside fragment stage')
				}
				check_reg_type(reg_kind, a, max_regs, rk_u32)!
			}
			ir_end {
				if loop_depth != 0 {
					return error('CBIR instruction ${i}: end inside unclosed loop')
				}
				if u32(i) + 1 != insns {
					return error('CBIR instruction ${i}: trailing instructions after end')
				}
				saw_end = true
				break
			}
			else {
				return error('CBIR instruction ${i}: unknown opcode ${op}')
			}
		}
	}

	if loop_depth != 0 {
		return error('CBIR module has unclosed loop (depth=${loop_depth})')
	}
	if !saw_end {
		return error('CBIR module missing end instruction')
	}

	return CbirHeader{
		version:      ver
		stage:        stage
		insn_count:   insns
		const_count:  consts
		loop_fuel:    fuel
		input_count:  input_count
		output_count: output_count
		max_regs:     max_regs
		flags:        flags
		wg_x:         wg_x
		wg_y:         wg_y
		wg_z:         wg_z
		reserved:     reserved
		max_steps:    u32(total_steps)
	}
}

fn cmd_info() {
	println('Verglas freestanding H ABI v${C.verglas_abi_version()}')
	println('')
	println('Upscaling Presets (for 1920x1080 / 2560x1440 / 3840x2160):')
	names := ['NativeAA', 'UltraQuality', 'Quality', 'Balanced', 'Performance', 'UltraPerformance']
	for i, name in names {
		sf := C.verglas_quality_scale_factor(u32(i))
		e1080 := C.verglas_scaled_extent(1920, 1080, u32(i))
		e1440 := C.verglas_scaled_extent(2560, 1440, u32(i))
		e4k := C.verglas_scaled_extent(3840, 2160, u32(i))
		println('  ${name:-16} (${sf:4.2f}x): ${e1080.width}x${e1080.height} | ${e1440.width}x${e1440.height} | ${e4k.width}x${e4k.height}')
	}
	println('')
	println('Fast-RT Presets (Cascaded L1 SH probes: ${C.verglas_pt_probe_count()} total, C0=${C.verglas_pt_probe_c0_spacing():.2f}m, C1=${C.verglas_pt_probe_c1_spacing():.2f}m):')
	rt_names := ['Low', 'Medium', 'High', 'Ultra']
	for i, name in rt_names {
		p := C.verglas_pt_quality_params(u32(i + 1))
		res_str := if p.full_res != 0 { 'full-res' } else { 'half-res' }
		cb_str := if p.checkerboard != 0 { 'checkerboard' } else { 'full-trace  ' }
		println('  ${name:-8}: spp=${p.spp} bounces=${p.max_bounces} ${res_str} ${cb_str} atrous=${p.atrous_iters} hist=${p.max_hist_frames:.0f}f')
	}
}

fn resolve_build_shaders_script(exe_path string, cwd string) !string {
	exe_real_dir := os.dir(os.real_path(exe_path))
	exe_dir := os.dir(os.abs_path(exe_path))
	candidates := [
		os.norm_path(os.join_path(exe_real_dir, '..', 'scripts', 'build_shaders.sh')),
		os.norm_path(os.join_path(exe_real_dir, 'scripts', 'build_shaders.sh')),
		os.norm_path(os.join_path(exe_dir, '..', 'scripts', 'build_shaders.sh')),
		os.norm_path(os.join_path(exe_dir, 'scripts', 'build_shaders.sh')),
		os.norm_path(os.join_path(cwd, 'scripts', 'build_shaders.sh')),
	]
	for cand in candidates {
		if os.is_file(cand) {
			return cand
		}
	}
	return error('scripts/build_shaders.sh not found relative to executable (${exe_dir}) or working directory (${cwd})')
}

fn resolve_sh_binary() !string {
	if sh_path := os.find_abs_path_of_executable('sh') {
		return sh_path
	}
	if os.is_file('/bin/sh') {
		return '/bin/sh'
	}
	return error('POSIX sh executable not found in PATH or /bin/sh')
}

fn resolve_default_cbir_dir(exe_path string, cwd string) string {
	cwd_default := os.join_path(cwd, 'build', 'shaders')
	if os.is_dir(cwd_default) {
		return 'build/shaders'
	}
	exe_real_dir := os.dir(os.real_path(exe_path))
	exe_dir := os.dir(os.abs_path(exe_path))
	candidates := [
		os.norm_path(os.join_path(exe_real_dir, 'shaders')),
		os.norm_path(os.join_path(exe_real_dir, '..', 'build', 'shaders')),
		os.norm_path(os.join_path(exe_dir, 'shaders')),
		os.norm_path(os.join_path(exe_dir, '..', 'build', 'shaders')),
	]
	for cand in candidates {
		if os.is_dir(cand) {
			return cand
		}
	}
	return 'build/shaders'
}

fn cmd_build_shaders(out_dir string, has_out_dir bool) int {
	script := resolve_build_shaders_script(os.executable(), os.getwd()) or {
		eprintln('error: ${err}')
		return 1
	}
	sh_bin := resolve_sh_binary() or {
		eprintln('error: ${err}')
		return 1
	}
	mut proc := os.new_process(sh_bin)
	defer {
		proc.close()
	}
	if has_out_dir {
		proc.set_args([script, out_dir])
	} else {
		proc.set_args([script])
	}
	// Inherit parent stdio directly so child output streams without pipe deadlocks.
	proc.run()
	proc.wait()
	if proc.err.len > 0 {
		eprintln('error: failed to run ${sh_bin} ${script}: ${proc.err}')
		return if proc.code > 0 { proc.code } else { 1 }
	}
	return proc.code
}

fn cmd_inspect_cbir(dir string) int {
	entries := os.ls(dir) or {
		eprintln('error: cannot list ${dir}: ${err}')
		return 1
	}
	mut mods := entries.filter(it.ends_with('.cbir'))
	mods.sort()
	if mods.len == 0 {
		eprintln('error: no .cbir files found in ${dir}')
		return 1
	}
	println('${'Shader':-32} ${'Stage':-8} ${'Bytes':7} ${'Insns':6} ${'Const':6} ${'Regs':5} ${'Fuel':6} Workgroup')
	mut failed := 0
	for name in mods {
		path := os.join_path(dir, name)
		st := os.stat(path) or {
			eprintln('FAIL ${name}: cannot stat: ${err}')
			failed++
			continue
		}
		if st.get_filetype() != .regular {
			eprintln('FAIL ${name}: not a regular file')
			failed++
			continue
		}
		if st.size < cbir_min_bytes || st.size > cbir_max_bytes {
			eprintln('FAIL ${name}: file size ${st.size} bytes outside valid CBIR range [${cbir_min_bytes}..${cbir_max_bytes}]')
			failed++
			continue
		}
		data := os.read_bytes(path) or {
			eprintln('FAIL ${name}: ${err}')
			failed++
			continue
		}
		hdr := verify_cbir(data) or {
			eprintln('FAIL ${name}: ${err}')
			failed++
			continue
		}
		st_name := match hdr.stage {
			cbir_stage_vertex { 'vert' }
			cbir_stage_fragment { 'frag' }
			cbir_stage_compute { 'comp' }
			else { '?' }
		}
		wg := '${hdr.wg_x}x${hdr.wg_y}x${hdr.wg_z}'
		println('${name:-32} ${st_name:-8} ${data.len:7} ${hdr.insn_count:6} ${hdr.const_count:6} ${hdr.max_regs:5} ${hdr.loop_fuel:6} ${wg}')
	}
	if failed > 0 {
		eprintln('FAILED: ${failed} shader(s) failed CBIR verification')
		return 1
	}
	println('OK   verified ${mods.len} Corbel IR module(s) (BLAKE3-256 + IR v1)')
	return 0
}

enum CliAction {
	help
	info
	build_shaders
	inspect_cbir
	err
}

struct CliParsed {
	action  CliAction
	subcmd  string
	arg     string
	has_arg bool
	err_msg string
}

fn parse_subcmd_args(subcmd string, action CliAction, allow_one_pos bool, rest []string) CliParsed {
	mut pos := ''
	mut has_pos := false
	for a in rest {
		if a in ['-h', '--help'] {
			return CliParsed{
				action: .help
				subcmd: subcmd
			}
		}
		if a.starts_with('-') {
			return CliParsed{
				action:  .err
				subcmd:  subcmd
				err_msg: 'unknown flag for ${subcmd}: ${a}'
			}
		}
		if !allow_one_pos || has_pos {
			return CliParsed{
				action:  .err
				subcmd:  subcmd
				err_msg: 'unexpected argument for ${subcmd}: ${a}'
			}
		}
		if a.len == 0 {
			return CliParsed{
				action:  .err
				subcmd:  subcmd
				err_msg: 'empty path argument for ${subcmd}'
			}
		}
		pos = a
		has_pos = true
	}
	return CliParsed{
		action:  action
		subcmd:  subcmd
		arg:     pos
		has_arg: has_pos
	}
}

fn parse_cli(args []string) CliParsed {
	if args.len == 0 {
		return CliParsed{
			action: .help
		}
	}
	cmd := args[0]
	rest := args[1..]
	match cmd {
		'-h', '--help' {
			if rest.len > 0 {
				if rest[0].starts_with('-') {
					return CliParsed{
						action:  .err
						err_msg: 'unknown flag: ${rest[0]}'
					}
				}
				return CliParsed{
					action:  .err
					err_msg: 'unexpected argument: ${rest[0]}'
				}
			}
			return CliParsed{
				action: .help
			}
		}
		'help' {
			if rest.len == 0 {
				return CliParsed{
					action: .help
				}
			}
			if rest[0] in ['-h', '--help'] {
				return CliParsed{
					action: .help
				}
			}
			if rest[0].starts_with('-') {
				return CliParsed{
					action:  .err
					err_msg: 'unknown flag for help: ${rest[0]}'
				}
			}
			if rest.len > 1 {
				return CliParsed{
					action:  .err
					err_msg: 'unexpected argument for help: ${rest[1]}'
				}
			}
			if rest[0] in ['info', 'build-shaders', 'inspect-cbir'] {
				return CliParsed{
					action: .help
					subcmd: rest[0]
				}
			}
			return CliParsed{
				action:  .err
				err_msg: 'unknown command: ${rest[0]}'
			}
		}
		'info' {
			return parse_subcmd_args('info', .info, false, rest)
		}
		'build-shaders' {
			return parse_subcmd_args('build-shaders', .build_shaders, true, rest)
		}
		'inspect-cbir' {
			return parse_subcmd_args('inspect-cbir', .inspect_cbir, true, rest)
		}
		else {
			if cmd.starts_with('-') {
				return CliParsed{
					action:  .err
					err_msg: 'unknown flag: ${cmd}'
				}
			}
			return CliParsed{
				action:  .err
				err_msg: 'unknown command: ${cmd}'
			}
		}
	}
}

fn usage_text(subcmd string) string {
	match subcmd {
		'info' {
			return 'Usage: verglas-cli info [-h|--help]\n\nPrint live libverglas ABI version, upscaling presets, and Fast-RT presets.'
		}
		'build-shaders' {
			return 'Usage: verglas-cli build-shaders [-h|--help] [out]\n\nEmit verified Corbel IR (.cbir) compute shaders via scripts/build_shaders.sh.\nDefault output directory: <repo>/build/shaders.'
		}
		'inspect-cbir' {
			return 'Usage: verglas-cli inspect-cbir [-h|--help] [dir]\n\nVerify Corbel IR (.cbir) modules (size, header, BLAKE3-256 seal, finite\nconstants, and full IR v1 bytecode checks) and list headers.\nDefault directory: build/shaders.'
		}
		else {
			return 'verglas-cli — Verglas ABI inspection and Corbel IR shader utility\n\nUsage:\n  verglas-cli [-h|--help]\n  verglas-cli info                  Print live libverglas ABI and presets\n  verglas-cli build-shaders [out]   Emit Corbel IR (.cbir) shaders (default: build/shaders)\n  verglas-cli inspect-cbir [dir]    Verify and list Corbel IR modules (default: build/shaders)'
		}
	}
}

fn main() {
	parsed := parse_cli(os.args[1..])
	match parsed.action {
		.help {
			println(usage_text(parsed.subcmd))
			exit(0)
		}
		.err {
			eprintln('error: ${parsed.err_msg}')
			eprintln(usage_text(parsed.subcmd))
			exit(2)
		}
		.info {
			cmd_info()
		}
		.build_shaders {
			exit(cmd_build_shaders(parsed.arg, parsed.has_arg))
		}
		.inspect_cbir {
			dir := if parsed.has_arg {
				parsed.arg
			} else {
				resolve_default_cbir_dir(os.executable(), os.getwd())
			}
			exit(cmd_inspect_cbir(dir))
		}
	}
}
