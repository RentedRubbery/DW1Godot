#pragma once
// Thin Godot wrapper around libmt32emu (Munt). Game/driver behaviour (init SysEx, controller
// filtering) lives in GDScript (engine/audio/mt32_driver.gd); this class only provides
// ROM loading/validation, MIDI input and audio rendering.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <mt32emu/c_interface/c_interface.h>
#include <string>
#include <vector>

namespace godot {

class TinselMt32Device : public RefCounted {
	GDCLASS(TinselMt32Device, RefCounted)

	mt32emu_context ctx = nullptr;
	String control_path, pcm_path;
	bool control_ok = false, pcm_ok = false;
	String last_error;
	int output_rate = 0;
	std::vector<float> scratch;

	void ensure_context();
	void drop_context();
	Dictionary rom_entry(const char *id, const char *desc, const char *sha1) const;

protected:
	static void _bind_methods();

public:
	TinselMt32Device() = default;
	~TinselMt32Device();

	static String get_library_version();
	static String get_extension_version();

	// Validates both files WITHOUT needing a working synth. Never throws; returns a report.
	// Keys: ok(bool), code(String), error(String), control{id,description,sha1}, pcm{...}
	Dictionary load_roms(const String &p_control_path, const String &p_pcm_path);

	// Opens the synth. rate 0 = Munt's native rate. Keys: ok, code, error, rate(int)
	Dictionary open(int p_sample_rate);
	void close();
	bool is_open() const;
	int get_output_rate() const { return output_rate; }

	void play_msg(int p_message);                      // packed short message: status | d1<<8 | d2<<16
	int play_sysex(const PackedByteArray &p_sysex);    // 0 = queued, else Munt return code
	PackedVector2Array render(int p_frames);           // stereo float frames
	void set_output_gain(float p_gain);
	String get_last_error() const { return last_error; }
};

} // namespace godot
