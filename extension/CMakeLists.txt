cmake_minimum_required(VERSION 3.21)
project(tinsel_mt32 LANGUAGES C CXX)

# Third-party sources are fetched by fetch_deps.sh (pinned commits), not committed.
set(TP "${CMAKE_CURRENT_SOURCE_DIR}/third_party")
if(NOT EXISTS "${TP}/godot-cpp/CMakeLists.txt" OR NOT EXISTS "${TP}/munt/mt32emu/CMakeLists.txt" OR NOT EXISTS "${TP}/recomp-achievements/sdk/src/rl_achievements.c")
  message(FATAL_ERROR "Run extension/fetch_deps.sh first.")
endif()

# godot-cpp (sets the MSVC runtime to static /MT by default; Munt below inherits it).
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(GODOTCPP_TARGET template_release CACHE STRING "")
add_subdirectory("${TP}/godot-cpp" godot-cpp)

# Munt: static library, C interface only, built-in resampler.
set(libmt32emu_SHARED OFF CACHE BOOL "" FORCE)
set(libmt32emu_C_INTERFACE ON CACHE BOOL "" FORCE)
set(libmt32emu_CPP_INTERFACE OFF CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(mt32emu_BUILD_TESTING OFF CACHE BOOL "" FORCE)
add_subdirectory("${TP}/munt/mt32emu" mt32emu EXCLUDE_FROM_ALL)

# Recomp Achievements: the launcher's C library, compiled into the same library (GPL game, so used under the GPL; see NOTICE).
set(RA "${TP}/recomp-achievements/sdk")
file(GLOB RC_SRC "${RA}/third_party/rcheevos/src/runtime/*.c" "${RA}/third_party/rcheevos/src/util/*.c")
add_library(rl_achievements STATIC "${RA}/src/rl_achievements.c" "${RA}/src/rl_ra.c" "${RA}/src/rl_ra_http.c" "${RA}/third_party/cjson/cJSON.c" ${RC_SRC})
target_include_directories(rl_achievements PUBLIC "${RA}/include" PRIVATE "${RA}/third_party/rcheevos/include" "${RA}/third_party/rcheevos/src" "${RA}/third_party/cjson")
target_compile_definitions(rl_achievements PRIVATE RC_DISABLE_LUA)
set_target_properties(rl_achievements PROPERTIES POSITION_INDEPENDENT_CODE ON C_VISIBILITY_PRESET hidden)
if(NOT WIN32)
  find_package(Threads REQUIRED)
  target_link_libraries(rl_achievements PUBLIC Threads::Threads m)
endif()

get_target_property(GODOTCPP_SUFFIX godot-cpp GODOTCPP_SUFFIX)
add_library(tinsel_mt32 SHARED src/register_types.cpp src/mt32_device.cpp src/windows_midi_device.cpp src/achievements_device.cpp)
set_target_properties(tinsel_mt32 PROPERTIES
  CXX_STANDARD 17 CXX_EXTENSIONS OFF POSITION_INDEPENDENT_CODE ON
  CXX_VISIBILITY_PRESET hidden
  PREFIX "lib" OUTPUT_NAME "tinsel_mt32${GODOTCPP_SUFFIX}"
  LIBRARY_OUTPUT_DIRECTORY "$<1:${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/bin>"
  RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/bin>")
target_link_libraries(tinsel_mt32 PRIVATE godot-cpp mt32emu rl_achievements)
if(WIN32)
  target_link_libraries(tinsel_mt32 PRIVATE winmm)
endif()
target_include_directories(tinsel_mt32 PRIVATE "${TP}/munt/mt32emu/src" "${CMAKE_BINARY_DIR}/mt32emu")

# License texts travel with the binary (Munt is LGPL-2.1+, godot-cpp is MIT).
file(MAKE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/licenses")
file(COPY_FILE "${TP}/munt/mt32emu/COPYING.LESSER.txt" "${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/licenses/Munt-COPYING.LESSER.txt")
file(COPY_FILE "${TP}/godot-cpp/LICENSE.md" "${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/licenses/godot-cpp-LICENSE.md")
file(COPY_FILE "${RA}/../LICENSE" "${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/licenses/RecompAchievements-LICENSE.txt")
file(COPY_FILE "${RA}/third_party/rcheevos/LICENSE" "${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/licenses/rcheevos-LICENSE.txt")
file(COPY_FILE "${RA}/third_party/cjson/LICENSE" "${CMAKE_CURRENT_SOURCE_DIR}/../addons/tinsel_mt32/licenses/cJSON-LICENSE.txt")
