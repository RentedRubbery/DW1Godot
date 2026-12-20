#include "windows_midi_device.h"
#include <godot_cpp/core/class_db.hpp>

#ifdef _WIN32
#include <vector>

static godot::String winmm_error(MMRESULT code) {
	wchar_t buffer[MAXERRORLENGTH] = {};
	if (midiOutGetErrorTextW(code, buffer, MAXERRORLENGTH) == MMSYSERR_NOERROR) {
		int n = WideCharToMultiByte(CP_UTF8, 0, buffer, -1, nullptr, 0, nullptr, nullptr);
		if (n > 1) {
			std::vector<char> utf8(static_cast<size_t>(n));
			WideCharToMultiByte(CP_UTF8, 0, buffer, -1, utf8.data(), n, nullptr, nullptr);
			return godot::String::utf8(utf8.data());
		}
	}
	return godot::String("WinMM error ") + godot::String::num_int64(code);
}

static godot::String wide_to_godot(const wchar_t *value) {
	if (value == nullptr || value[0] == L'\\0') return godot::String();
	int n = WideCharToMultiByte(CP_UTF8, 0, value, -1, nullptr, 0, nullptr, nullptr);
	if (n <= 1) return godot::String();
	std::vector<char> utf8(static_cast<size_t>(n));
	WideCharToMultiByte(CP_UTF8, 0, value, -1, utf8.data(), n, nullptr, nullptr);
	return godot::String::utf8(utf8.data());
}
#endif

using namespace godot;

TinselWindowsMidiDevice::~TinselWindowsMidiDevice() {
	close_device();
}

Array TinselWindowsMidiDevice::get_output_devices() {
	Array result;
#ifdef _WIN32
	UINT count = midiOutGetNumDevs();
	for (UINT i = 0; i < count; ++i) {
		MIDIOUTCAPSW caps = {};
		if (midiOutGetDevCapsW(static_cast<UINT_PTR>(i), &caps, sizeof(caps)) != MMSYSERR_NOERROR) continue;
		Dictionary item;
		item["id"] = static_cast<int>(i);
		item["name"] = wide_to_godot(caps.szPname);
		item["manufacturer_id"] = static_cast<int>(caps.wMid);
		item["product_id"] = static_cast<int>(caps.wPid);
		item["technology"] = static_cast<int>(caps.wTechnology);
		result.append(item);
	}
#endif
	return result;
}

Dictionary TinselWindowsMidiDevice::open_device(int p_device_id) {
	close_device();
#ifdef _WIN32
	UINT count = midiOutGetNumDevs();
	if (p_device_id < 0 || static_cast<UINT>(p_device_id) >= count) {
		last_error = "The selected MIDI output device does not exist.";
		Dictionary out;
		out["ok"] = false;
		out["error"] = last_error;
		return out;
	}
	MIDIOUTCAPSW caps = {};
	MMRESULT cap_result = midiOutGetDevCapsW(static_cast<UINT_PTR>(p_device_id), &caps, sizeof(caps));
	if (cap_result != MMSYSERR_NOERROR) {
		last_error = winmm_error(cap_result);
		Dictionary out;
		out["ok"] = false;
		out["error"] = last_error;
		return out;
	}
	MMRESULT rc = midiOutOpen(&handle, static_cast<UINT>(p_device_id), 0, 0, CALLBACK_NULL);
	if (rc != MMSYSERR_NOERROR) {
		handle = nullptr;
		last_error = String("Could not open ") + wide_to_godot(caps.szPname) + ": " + winmm_error(rc);
		Dictionary out;
		out["ok"] = false;
		out["error"] = last_error;
		return out;
	}
	device_id = p_device_id;
	device_name = wide_to_godot(caps.szPname);
	last_error = String();
	Dictionary out;
	out["ok"] = true;
	out["error"] = String();
	out["id"] = device_id;
	out["name"] = device_name;
	return out;
#else
	last_error = "Windows MIDI output is only available on Windows.";
	Dictionary out;
	out["ok"] = false;
	out["error"] = last_error;
	return out;
#endif
}

void TinselWindowsMidiDevice::close_device() {
#ifdef _WIN32
	if (handle != nullptr) {
		midiOutReset(handle);
		midiOutClose(handle);
		handle = nullptr;
	}
#endif
	device_id = -1;
	device_name = String();
}

bool TinselWindowsMidiDevice::is_open() const {
#ifdef _WIN32
	return handle != nullptr;
#else
	return false;
#endif
}

bool TinselWindowsMidiDevice::send_message(int p_packed_message) {
#ifdef _WIN32
	if (handle == nullptr) return false;
	MMRESULT rc = midiOutShortMsg(handle, static_cast<DWORD>(p_packed_message));
	if (rc != MMSYSERR_NOERROR) {
		last_error = winmm_error(rc);
		return false;
	}
	return true;
#else
	return false;
#endif
}

void TinselWindowsMidiDevice::all_notes_off() {
	if (!is_open()) return;
	for (int ch = 0; ch < 16; ++ch) {
		send_message(0xB0 | ch | (123 << 8));
	}
}

void TinselWindowsMidiDevice::_bind_methods() {
	ClassDB::bind_static_method("TinselWindowsMidiDevice", D_METHOD("get_output_devices"), &TinselWindowsMidiDevice::get_output_devices);
	ClassDB::bind_method(D_METHOD("open_device", "device_id"), &TinselWindowsMidiDevice::open_device);
	ClassDB::bind_method(D_METHOD("close_device"), &TinselWindowsMidiDevice::close_device);
	ClassDB::bind_method(D_METHOD("is_open"), &TinselWindowsMidiDevice::is_open);
	ClassDB::bind_method(D_METHOD("send_message", "packed_message"), &TinselWindowsMidiDevice::send_message);
	ClassDB::bind_method(D_METHOD("all_notes_off"), &TinselWindowsMidiDevice::all_notes_off);
	ClassDB::bind_method(D_METHOD("get_device_name"), &TinselWindowsMidiDevice::get_device_name);
	ClassDB::bind_method(D_METHOD("get_last_error"), &TinselWindowsMidiDevice::get_last_error);
}
