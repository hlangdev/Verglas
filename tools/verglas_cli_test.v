// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 The H Project Contributors

module main

import crypto.blake3
import os

fn put_u16_le(mut buf []u8, off int, v u16) {
	buf[off] = u8(v & 0xff)
	buf[off + 1] = u8((v >> 8) & 0xff)
}

fn put_u32_le(mut buf []u8, off int, v u32) {
	buf[off] = u8(v & 0xff)
	buf[off + 1] = u8((v >> 8) & 0xff)
	buf[off + 2] = u8((v >> 16) & 0xff)
	buf[off + 3] = u8((v >> 24) & 0xff)
}

struct TestInsn {
	op    u8
	dst   u8
	a     u8
	b     u8
	c     u8
	flags u8
	imm16 u16
}

fn build_sealed_cbir(stage u16, insns []TestInsn, consts []u32, fuel u32, inputs u8, outputs u8, max_regs u8, wg_x u16, wg_y u16, wg_z u16) []u8 {
	body_len := 32 + insns.len * 8 + consts.len * 4
	mut buf := []u8{len: body_len + 32}
	put_u32_le(mut buf, 0, cbir_magic)
	put_u16_le(mut buf, 4, cbir_version)
	put_u16_le(mut buf, 6, stage)
	put_u32_le(mut buf, 8, u32(insns.len))
	put_u32_le(mut buf, 12, u32(consts.len))
	put_u32_le(mut buf, 16, fuel)
	buf[20] = inputs
	buf[21] = outputs
	buf[22] = max_regs
	buf[23] = 0
	put_u16_le(mut buf, 24, wg_x)
	put_u16_le(mut buf, 26, wg_y)
	put_u16_le(mut buf, 28, wg_z)
	put_u16_le(mut buf, 30, 0)
	for i, ins in insns {
		off := 32 + i * 8
		buf[off + 0] = ins.op
		buf[off + 1] = ins.dst
		buf[off + 2] = ins.a
		buf[off + 3] = ins.b
		buf[off + 4] = ins.c
		buf[off + 5] = ins.flags
		put_u16_le(mut buf, off + 6, ins.imm16)
	}
	c_off := 32 + insns.len * 8
	for i, cbits in consts {
		put_u32_le(mut buf, c_off + i * 4, cbits)
	}
	digest := blake3.sum256(buf[..body_len])
	for k in 0 .. 32 {
		buf[body_len + k] = digest[k]
	}
	return buf
}

fn minimal_valid_cbir() []u8 {
	insns := [
		TestInsn{
			op:    ir_load_const_f
			dst:   0
			imm16: 0
		},
		TestInsn{
			op: ir_end
		},
	]
	consts := [u32(0x3f800000)] // 1.0f
	return build_sealed_cbir(cbir_stage_compute, insns, consts, 64, 0, 0, 8, 8, 8, 1)
}

fn test_verify_cbir_valid_and_multichunk() {
	valid := minimal_valid_cbir()
	hdr := verify_cbir(valid) or { panic('expected valid CBIR: ${err}') }
	assert hdr.stage == cbir_stage_compute
	assert hdr.insn_count == 2
	assert hdr.const_count == 1
	assert hdr.max_steps == 2

	// Multi-chunk module (> 1024 bytes) to exercise BLAKE3 Merkle tree hashing.
	mut big_insns := []TestInsn{cap: 201}
	for _ in 0 .. 200 {
		big_insns << TestInsn{
			op: ir_nop
		}
	}
	big_insns << TestInsn{
		op: ir_end
	}
	big := build_sealed_cbir(cbir_stage_compute, big_insns, [], 256, 0, 0, 8, 8, 8, 1)
	assert big.len > 1024
	big_hdr := verify_cbir(big) or { panic('expected valid multi-chunk CBIR: ${err}') }
	assert big_hdr.insn_count == 201
}

fn test_verify_cbir_rejects_tamper_body_and_seal() {
	mut body_flip := minimal_valid_cbir()
	body_flip[36] ^= 1
	if _ := verify_cbir(body_flip) {
		assert false, 'expected failure when body byte at offset 36 is flipped'
	}

	mut seal_flip := minimal_valid_cbir()
	seal_flip[seal_flip.len - 1] ^= 1
	if _ := verify_cbir(seal_flip) {
		assert false, 'expected failure when trailing BLAKE3 seal byte is flipped'
	}

	mut seal_first_flip := minimal_valid_cbir()
	seal_first_flip[seal_first_flip.len - 32] ^= 0x80
	if _ := verify_cbir(seal_first_flip) {
		assert false, 'expected failure when first BLAKE3 seal byte is flipped'
	}
}

fn test_verify_cbir_header_limits() {
	// Truncated below 64 bytes
	if _ := verify_cbir([]u8{len: 63}) {
		assert false, 'expected truncated CBIR rejection'
	}

	// input_count > 32
	bad_in := build_sealed_cbir(cbir_stage_compute, [TestInsn{
		op: ir_end
	}], [], 16, 33, 0, 8, 1, 1, 1)
	if _ := verify_cbir(bad_in) {
		assert false, 'expected input_count=33 rejection'
	}

	// output_count > 32
	bad_out := build_sealed_cbir(cbir_stage_compute, [TestInsn{
		op: ir_end
	}], [], 16, 0, 33, 8, 1, 1, 1)
	if _ := verify_cbir(bad_out) {
		assert false, 'expected output_count=33 rejection'
	}

	// const_count > 65536
	mut bad_consts_hdr := minimal_valid_cbir()
	put_u32_le(mut bad_consts_hdr, 12, 65537)
	if _ := verify_cbir(bad_consts_hdr) {
		assert false, 'expected const_count=65537 rejection'
	}

	// max_regs == 0 and > 64
	bad_regs0 := build_sealed_cbir(cbir_stage_compute, [TestInsn{
		op: ir_end
	}], [], 16, 0, 0, 0, 1, 1, 1)
	if _ := verify_cbir(bad_regs0) {
		assert false, 'expected max_regs=0 rejection'
	}
	bad_regs65 := build_sealed_cbir(cbir_stage_compute, [TestInsn{
		op: ir_end
	}], [], 16, 0, 0, 65, 1, 1, 1)
	if _ := verify_cbir(bad_regs65) {
		assert false, 'expected max_regs=65 rejection'
	}
}

fn test_verify_cbir_rejects_nonfinite_float_constants() {
	nonfinite := [
		u32(0x7fc00000), // quiet NaN
		u32(0x7f800001), // signaling NaN
		u32(0x7f800000), // +Inf
		u32(0xff800000), // -Inf
	]
	for bits in nonfinite {
		mod := build_sealed_cbir(cbir_stage_compute, [
			TestInsn{
				op:    ir_load_const_f
				dst:   0
				imm16: 0
			},
			TestInsn{
				op: ir_end
			},
		], [bits], 16, 0, 0, 8, 1, 1, 1)
		if _ := verify_cbir(mod) {
			assert false, 'expected non-finite constant 0x${bits:08x} rejection'
		}
	}
}

fn test_verify_cbir_bytecode_rules() {
	// Uninitialized register read
	uninit := build_sealed_cbir(cbir_stage_compute, [
		TestInsn{
			op:  ir_mov_f
			dst: 1
			a:   0
		},
		TestInsn{
			op: ir_end
		},
	], [], 16, 0, 0, 8, 1, 1, 1)
	if _ := verify_cbir(uninit) {
		assert false, 'expected uninitialized register rejection'
	}

	// Type mismatch (u32 passed to add_f)
	bad_type := build_sealed_cbir(cbir_stage_compute, [
		TestInsn{
			op:    ir_load_const_u
			dst:   0
			imm16: 1
		},
		TestInsn{
			op:  ir_add_f
			dst: 1
			a:   0
			b:   0
		},
		TestInsn{
			op: ir_end
		},
	], [], 16, 0, 0, 8, 1, 1, 1)
	if _ := verify_cbir(bad_type) {
		assert false, 'expected type mismatch rejection'
	}

	// Missing ir_end
	no_end := build_sealed_cbir(cbir_stage_compute, [
		TestInsn{
			op: ir_nop
		},
	], [], 16, 0, 0, 8, 1, 1, 1)
	if _ := verify_cbir(no_end) {
		assert false, 'expected missing end rejection'
	}

	// Disallowed store_out_f in compute stage
	bad_stage_op := build_sealed_cbir(cbir_stage_compute, [
		TestInsn{
			op:    ir_load_const_f
			dst:   0
			imm16: 0
		},
		TestInsn{
			op:    ir_store_out_f
			a:     0
			imm16: 0
		},
		TestInsn{
			op: ir_end
		},
	], [u32(0x3f800000)], 16, 0, 1, 8, 1, 1, 1)
	if _ := verify_cbir(bad_stage_op) {
		assert false, 'expected store_out_f in compute stage rejection'
	}

	// Fuel exceeded inside loop
	over_fuel := build_sealed_cbir(cbir_stage_compute, [
		TestInsn{
			op:    ir_loop_begin
			imm16: 10
		},
		TestInsn{
			op: ir_nop
		},
		TestInsn{
			op: ir_loop_end
		},
		TestInsn{
			op: ir_end
		},
	], [], 15, 0, 0, 8, 1, 1, 1)
	if _ := verify_cbir(over_fuel) {
		assert false, 'expected loop fuel exceeded rejection'
	}
}

fn test_cli_arg_parsing() {
	assert parse_cli([]).action == .help
	assert parse_cli(['-h']).action == .help
	assert parse_cli(['--help']).action == .help
	assert parse_cli(['help']).action == .help
	assert parse_cli(['help', 'info']).action == .help
	assert parse_cli(['help', 'info']).subcmd == 'info'
	assert parse_cli(['help', 'build-shaders']).subcmd == 'build-shaders'
	assert parse_cli(['help', 'inspect-cbir']).subcmd == 'inspect-cbir'

	assert parse_cli(['--bogus']).action == .err
	assert parse_cli(['unknown']).action == .err
	assert parse_cli(['--help', 'extra']).action == .err
	assert parse_cli(['help', '--bad']).action == .err
	assert parse_cli(['help', 'nope']).action == .err
	assert parse_cli(['help', 'info', 'extra']).action == .err

	// info
	assert parse_cli(['info']).action == .info
	assert parse_cli(['info', '-h']).action == .help
	assert parse_cli(['info', '--help']).action == .help
	assert parse_cli(['info', '--bogus']).action == .err
	assert parse_cli(['info', 'extra']).action == .err

	// build-shaders
	bs_def := parse_cli(['build-shaders'])
	assert bs_def.action == .build_shaders && !bs_def.has_arg
	bs_dir := parse_cli(['build-shaders', '/tmp/out'])
	assert bs_dir.action == .build_shaders && bs_dir.has_arg && bs_dir.arg == '/tmp/out'
	assert parse_cli(['build-shaders', '-h']).action == .help
	assert parse_cli(['build-shaders', '--help']).action == .help
	assert parse_cli(['build-shaders', '--bad']).action == .err
	assert parse_cli(['build-shaders', '-']).action == .err
	assert parse_cli(['build-shaders', 'a', 'b']).action == .err
	assert parse_cli(['build-shaders', '']).action == .err

	// inspect-cbir
	ic_def := parse_cli(['inspect-cbir'])
	assert ic_def.action == .inspect_cbir && !ic_def.has_arg
	ic_dir := parse_cli(['inspect-cbir', 'build/shaders'])
	assert ic_dir.action == .inspect_cbir && ic_dir.has_arg && ic_dir.arg == 'build/shaders'
	assert parse_cli(['inspect-cbir', '-h']).action == .help
	assert parse_cli(['inspect-cbir', '--help']).action == .help
	assert parse_cli(['inspect-cbir', '--bad']).action == .err
	assert parse_cli(['inspect-cbir', 'a', 'b']).action == .err
	assert parse_cli(['inspect-cbir', '']).action == .err
}

fn test_resolve_build_shaders_script() {
	tmp := os.join_path(os.temp_dir(), 'verglas_cli_resolve_test_${os.getpid()}')
	os.mkdir_all(os.join_path(tmp, 'scripts'))!
	os.mkdir_all(os.join_path(tmp, 'build'))!
	defer {
		os.rmdir_all(tmp) or {}
	}
	script := os.join_path(tmp, 'scripts', 'build_shaders.sh')
	os.write_file(script, '#!/bin/sh\nexit 0\n')!
	fake_exe := os.join_path(tmp, 'build', 'verglas-cli')

	// Resolve relative to executable even when CWD is unrelated.
	found := resolve_build_shaders_script(fake_exe, '/tmp')!
	assert found == os.norm_path(script)

	// Resolve relative to CWD when executable is unrelated.
	found_cwd := resolve_build_shaders_script('/tmp/nonexistent-bin', tmp)!
	assert found_cwd == os.norm_path(script)

	// Missing in both locations returns error.
	if _ := resolve_build_shaders_script('/tmp/nonexistent-bin', '/tmp') {
		assert false, 'expected error when script does not exist'
	}

	sh_bin := resolve_sh_binary()!
	assert sh_bin.len > 0 && os.is_file(sh_bin)
}

fn test_inspect_cbir_size_cap_before_read() {
	tmp := os.join_path(os.temp_dir(), 'verglas_cli_sizecap_test_${os.getpid()}')
	os.mkdir_all(tmp)!
	defer {
		os.rmdir_all(tmp) or {}
	}
	// Create a sparse >16 MiB file (uses negligible disk blocks).
	oversized := os.join_path(tmp, 'huge.cbir')
	mut f := os.create(oversized)!
	f.seek(i64(cbir_max_bytes), .start)!
	f.write([u8(0)])!
	f.close()
	st := os.stat(oversized)!
	assert st.size == cbir_max_bytes + 1
	assert cmd_inspect_cbir(tmp) == 1
}
