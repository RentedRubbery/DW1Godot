#pragma once
// Thin Godot wrapper around the Recomp Achievements C library (rl_achievements.h).
// Started without RecompLauncher the library does nothing, so this is safe in every build.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class TinselAchievementsDevice : public RefCounted {
	GDCLASS(TinselAchievementsDevice, RefCounted)

protected:
	static void _bind_methods();

public:
	void start(const String &game_id, const String &version);
	void frame();
	void event(const String &name);
	void event_earlier(const String &name);
	void save_loaded();
	void casual(const String &reason);
	void presence(const String &text);
	bool is_connected_to_launcher() const;
	void shutdown();
};

} // namespace godot
