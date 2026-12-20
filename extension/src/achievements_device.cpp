#include "achievements_device.h"
#include <godot_cpp/core/class_db.hpp>
extern "C" {
#include <rl_achievements.h>
}

using namespace godot;

void TinselAchievementsDevice::_bind_methods() {
	ClassDB::bind_method(D_METHOD("start", "game_id", "version"), &TinselAchievementsDevice::start);
	ClassDB::bind_method(D_METHOD("frame"), &TinselAchievementsDevice::frame);
	ClassDB::bind_method(D_METHOD("event", "name"), &TinselAchievementsDevice::event);
	ClassDB::bind_method(D_METHOD("event_earlier", "name"), &TinselAchievementsDevice::event_earlier);
	ClassDB::bind_method(D_METHOD("save_loaded"), &TinselAchievementsDevice::save_loaded);
	ClassDB::bind_method(D_METHOD("casual", "reason"), &TinselAchievementsDevice::casual);
	ClassDB::bind_method(D_METHOD("presence", "text"), &TinselAchievementsDevice::presence);
	ClassDB::bind_method(D_METHOD("is_connected_to_launcher"), &TinselAchievementsDevice::is_connected_to_launcher);
	ClassDB::bind_method(D_METHOD("shutdown"), &TinselAchievementsDevice::shutdown);
}

void TinselAchievementsDevice::start(const String &game_id, const String &version) {
	rl_ach_set_info(game_id.utf8().get_data(), version.utf8().get_data());
	rl_ach_init("", nullptr, nullptr); // an events list: no console memory
}
void TinselAchievementsDevice::frame() { rl_ach_frame(); }
void TinselAchievementsDevice::event(const String &name) { rl_ach_event(name.utf8().get_data()); }
void TinselAchievementsDevice::event_earlier(const String &name) { rl_ach_event_earlier(name.utf8().get_data()); }
void TinselAchievementsDevice::save_loaded() { rl_ach_save_loaded(); }
void TinselAchievementsDevice::casual(const String &reason) { rl_ach_casual(reason.utf8().get_data()); }
void TinselAchievementsDevice::presence(const String &text) { rl_ach_presence(text.utf8().get_data()); }
bool TinselAchievementsDevice::is_connected_to_launcher() const { return rl_ach_connected() != 0; }
void TinselAchievementsDevice::shutdown() { rl_ach_shutdown(); }
