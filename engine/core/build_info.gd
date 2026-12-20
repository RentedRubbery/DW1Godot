class_name TinselBuild
extends RefCounted

## What this build is, and whether the developer tools are on.
##
## The developer tools are the F-keys, the number keys that jump to a scene, Space to freeze, the globals panel, the info strip and the
## scene hopper. They are ON when the game runs from the Godot editor or from a debug export, and OFF in a release export, so the
## player's build needs no switch to flip. To see the player's version from the editor, run with the user argument --no-debug-tools
## (Project > Tools > Run Instances > Customize, or the "Run Instance" arguments); --debug-tools turns them on in a release build.

const NAME := "DW1Godot"
const VERSION := "1.0.1"

## Tests set this to 0 / 1 to force the tools off / on; -1 = decide from how the game was started.
static var force := -1

static func debug_tools() -> bool:
	if force >= 0:
		return force == 1
	var args := OS.get_cmdline_user_args()
	if args.has("--no-debug-tools"):
		return false
	if args.has("--debug-tools"):
		return true
	return OS.has_feature("editor") or OS.has_feature("debug")
