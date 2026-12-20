#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

#ifdef _WIN32
#include <windows.h>
#include <mmsystem.h>
#endif

namespace godot {

// Thin WinMM output wrapper. It sends timestamped sequencer messages as they arrive;
// timing remains owned by TinselMidiSynth's XMIDI clock.
class TinselWindowsMidiDevice : public RefCounted {
	GDCLASS(TinselWindowsMidiDevice, RefCounted)

#ifdef _WIN32
	HMIDIOUT handle = nullptr;
#endif
	int device_id = -1;
	String device_name;
	String last_error;

protected:
	static void _bind_methods();

public:
	TinselWindowsMidiDevice() = default;
	~TinselWindowsMidiDevice();

	static Array get_output_devices();

	// Opens the exact WinMM output device id returned by get_output_devices().
	Dictionary open_device(int p_device_id);
	void close_device();
	bool is_open() const;
	bool send_message(int p_packed_message);
	void all_notes_off();
	String get_device_name() const { return device_name; }
	String get_last_error() const { return last_error; }
};

} // namespace godot
