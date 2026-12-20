#include "mt32_device.h"
#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

using namespace godot;

#define TINSEL_MT32_EXT_VERSION "0.1.0"

static const char *rc_name(mt32emu_return_code rc) {
	switch (rc) {
		case MT32EMU_RC_OK: return "ok";
		case MT32EMU_RC_ROM_NOT_IDENTIFIED: return "rom_not_identified";
		case MT32EMU_RC_FILE_NOT_FOUND: return "file_not_found";
		case MT32EMU_RC_FILE_NOT_LOADED: return "file_not_loaded";
		case MT32EMU_RC_MISSING_ROMS: return "missing_roms";
		case MT32EMU_RC_NOT_OPENED: return "not_opened";
		case MT32EMU_RC_QUEUE_FULL: return "queue_full";
		case MT32EMU_RC_ROMS_NOT_PAIRABLE: return "roms_not_pairable";
		case MT32EMU_RC_MACHINE_NOT_IDENTIFIED: return "machine_not_identified";
		default: return "failed";
	}
}

static Dictionary fail(const String &code, const String &msg) {
	Dictionary d;
	d["ok"] = false;
	d["code"] = code;
	d["error"] = msg;
	return d;
}

TinselMt32Device::~TinselMt32Device() { drop_context(); }

void TinselMt32Device::ensure_context() {
	if (ctx == nullptr) ctx = mt32emu_create_context(mt32emu_report_handler_i{}, nullptr);
}

void TinselMt32Device::drop_context() {
	if (ctx != nullptr) {
		if (mt32emu_is_open(ctx)) mt32emu_close_synth(ctx);
		mt32emu_free_context(ctx);
		ctx = nullptr;
	}
	control_ok = pcm_ok = false;
	output_rate = 0;
}

String TinselMt32Device::get_library_version() { return String(mt32emu_get_library_version_string()); }
String TinselMt32Device::get_extension_version() { return String(TINSEL_MT32_EXT_VERSION); }

Dictionary TinselMt32Device::rom_entry(const char *id, const char *desc, const char *sha1) const {
	Dictionary d;
	d["id"] = id ? String(id) : String();
	d["description"] = desc ? String(desc) : String();
	d["sha1"] = sha1 ? String(sha1) : String();
	return d;
}

Dictionary TinselMt32Device::load_roms(const String &p_control_path, const String &p_pcm_path) {
	drop_context();
	control_path = p_control_path;
	pcm_path = p_pcm_path;
	struct Item { const String &path; const char *label; bool want_control; } items[2] = {
		{ p_control_path, "control ROM (MT32_CONTROL.ROM)", true },
		{ p_pcm_path, "PCM ROM (MT32_PCM.ROM)", false },
	};
	mt32emu_rom_info seen[2] = {};
	for (int i = 0; i < 2; i++) {
		const String &path = items[i].path;
		if (path.is_empty() || !FileAccess::file_exists(path)) {
			return fail("file_not_found", String("The ") + items[i].label + " was not found: " + path);
		}
		CharString utf8 = path.utf8();
		mt32emu_return_code rc = mt32emu_identify_rom_file(&seen[i], utf8.get_data(), nullptr);
		if (rc == MT32EMU_RC_FILE_NOT_FOUND || rc == MT32EMU_RC_FILE_NOT_LOADED) {
			return fail("file_not_loaded", String("Could not read the ") + items[i].label + ": " + path);
		}
		bool is_ctrl = seen[i].control_rom_id != nullptr;
		bool is_pcm = seen[i].pcm_rom_id != nullptr;
		if (rc != MT32EMU_RC_OK || (!is_ctrl && !is_pcm)) {
			return fail("not_a_rom", String("The ") + items[i].label + " is not a ROM image Munt recognises (checksum mismatch, wrong size, or a different file): " + path);
		}
		if (items[i].want_control && !is_ctrl) {
			return fail("wrong_kind", String("The file given as the control ROM is a PCM ROM (") + String(seen[i].pcm_rom_description) + "). Files may be swapped: " + path);
		}
		if (!items[i].want_control && !is_pcm) {
			return fail("wrong_kind", String("The file given as the PCM ROM is a control ROM (") + String(seen[i].control_rom_description) + "). Files may be swapped: " + path);
		}
	}
	// Both identified. Check they belong to the same machine family (MT-32 vs CM-32L).
	String cid = seen[0].control_rom_id, pid = seen[1].pcm_rom_id;
	bool c_mt32 = cid.contains("mt32"), p_mt32 = pid.contains("mt32");
	if (c_mt32 != p_mt32) {
		return fail("roms_not_pairable", String("The control ROM (") + String(seen[0].control_rom_description) + ") and PCM ROM (" + String(seen[1].pcm_rom_description) + ") are from different machines.");
	}
	ensure_context();
	for (int i = 0; i < 2; i++) {
		CharString utf8 = items[i].path.utf8();
		mt32emu_return_code rc = mt32emu_add_rom_file(ctx, utf8.get_data());
		if (rc <= 0) {
			String msg = String("Munt refused the ") + items[i].label + " (" + rc_name(rc) + ").";
			drop_context();
			return fail(rc_name(rc), msg);
		}
	}
	control_ok = pcm_ok = true;
	Dictionary d;
	d["ok"] = true;
	d["code"] = "ok";
	d["error"] = "";
	d["control"] = rom_entry(seen[0].control_rom_id, seen[0].control_rom_description, seen[0].control_rom_sha1_digest);
	d["pcm"] = rom_entry(seen[1].pcm_rom_id, seen[1].pcm_rom_description, seen[1].pcm_rom_sha1_digest);
	d["machine"] = c_mt32 ? "MT-32" : "CM-32L";
	return d;
}

Dictionary TinselMt32Device::open(int p_sample_rate) {
	if (ctx == nullptr || !control_ok || !pcm_ok) {
		last_error = "ROMs are not loaded; call load_roms() first.";
		return fail("missing_roms", last_error);
	}
	if (mt32emu_is_open(ctx)) mt32emu_close_synth(ctx);
	mt32emu_set_stereo_output_samplerate(ctx, p_sample_rate > 0 ? (double)p_sample_rate : 0.0);
	mt32emu_return_code rc = mt32emu_open_synth(ctx);
	if (rc != MT32EMU_RC_OK) {
		last_error = String("Munt could not open the synth (") + rc_name(rc) + ").";
		return fail(rc_name(rc), last_error);
	}
	output_rate = (int)mt32emu_get_actual_stereo_output_samplerate(ctx);
	Dictionary d;
	d["ok"] = true;
	d["code"] = "ok";
	d["error"] = "";
	d["rate"] = output_rate;
	return d;
}

void TinselMt32Device::close() {
	if (ctx != nullptr && mt32emu_is_open(ctx)) mt32emu_close_synth(ctx);
	output_rate = 0;
}

bool TinselMt32Device::is_open() const { return ctx != nullptr && mt32emu_is_open(ctx); }

void TinselMt32Device::play_msg(int p_message) {
	if (!is_open()) return;
	mt32emu_play_msg(ctx, (mt32emu_bit32u)p_message);
}

int TinselMt32Device::play_sysex(const PackedByteArray &p_sysex) {
	if (!is_open() || p_sysex.is_empty()) return MT32EMU_RC_NOT_OPENED;
	mt32emu_return_code rc = mt32emu_play_sysex(ctx, p_sysex.ptr(), (mt32emu_bit32u)p_sysex.size());
	return rc == MT32EMU_RC_OK ? 0 : (int)rc;
}

PackedVector2Array TinselMt32Device::render(int p_frames) {
	PackedVector2Array out;
	if (p_frames <= 0) return out;
	out.resize(p_frames);
	if (!is_open()) return out; // silence
	scratch.resize((size_t)p_frames * 2);
	mt32emu_render_float(ctx, scratch.data(), (mt32emu_bit32u)p_frames);
	Vector2 *w = out.ptrw();
	for (int i = 0; i < p_frames; i++) w[i] = Vector2(scratch[2 * i], scratch[2 * i + 1]);
	return out;
}

void TinselMt32Device::set_output_gain(float p_gain) {
	if (ctx != nullptr) mt32emu_set_output_gain(ctx, p_gain);
}

void TinselMt32Device::_bind_methods() {
	ClassDB::bind_static_method("TinselMt32Device", D_METHOD("get_library_version"), &TinselMt32Device::get_library_version);
	ClassDB::bind_static_method("TinselMt32Device", D_METHOD("get_extension_version"), &TinselMt32Device::get_extension_version);
	ClassDB::bind_method(D_METHOD("load_roms", "control_path", "pcm_path"), &TinselMt32Device::load_roms);
	ClassDB::bind_method(D_METHOD("open", "sample_rate"), &TinselMt32Device::open, DEFVAL(0));
	ClassDB::bind_method(D_METHOD("close"), &TinselMt32Device::close);
	ClassDB::bind_method(D_METHOD("is_open"), &TinselMt32Device::is_open);
	ClassDB::bind_method(D_METHOD("get_output_rate"), &TinselMt32Device::get_output_rate);
	ClassDB::bind_method(D_METHOD("play_msg", "message"), &TinselMt32Device::play_msg);
	ClassDB::bind_method(D_METHOD("play_sysex", "sysex"), &TinselMt32Device::play_sysex);
	ClassDB::bind_method(D_METHOD("render", "frames"), &TinselMt32Device::render);
	ClassDB::bind_method(D_METHOD("set_output_gain", "gain"), &TinselMt32Device::set_output_gain);
	ClassDB::bind_method(D_METHOD("get_last_error"), &TinselMt32Device::get_last_error);
}
