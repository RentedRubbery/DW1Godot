#include "register_types.h"
#include "mt32_device.h"
#include "windows_midi_device.h"
#include "achievements_device.h"
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

void initialize_tinsel_mt32(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
	GDREGISTER_CLASS(TinselMt32Device);
	GDREGISTER_CLASS(TinselWindowsMidiDevice);
	GDREGISTER_CLASS(TinselAchievementsDevice);
}

void uninitialize_tinsel_mt32(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
}

extern "C" {
GDExtensionBool GDE_EXPORT tinsel_mt32_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_tinsel_mt32);
	init_obj.register_terminator(uninitialize_tinsel_mt32);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
