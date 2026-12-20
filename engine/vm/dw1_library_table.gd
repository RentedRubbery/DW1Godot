class_name TinselDw1Library
extends RefCounted

## Discworld 1 library call names, indexed by the LIBCALL operand.
##
## Source: ScummVM engines/tinsel/tinlib.cpp, the DW1_CODES[] table
## (line order is the operand value; BACKGROUND is 11, CONTROL is 14).
## Generated from that table, not typed by hand. Stack effects are further
## down (ARGS / EFFECT / RETURNS).

const NAMES: PackedStringArray = [
	"ACTORATTR", "ACTORDIRECTION", "ACTORREF", "ACTORSCALE", "ACTORXPOS",
	"ACTORYPOS", "ADDTOPIC", "ADDINV1", "ADDINV2", "ADDOPENINV",
	"AUXSCALE", "BACKGROUND", "CAMERA", "CLOSEINVENTORY", "CONTROL",
	"CONVERSATION", "CONVTOPIC", "CURSORXPOS", "CURSORYPOS", "DECCONVW",
	"DECCURSOR", "DECINV1", "DECINV2", "DECINVW", "DECLEAD",
	"DECTAGFONT", "DECTALKFONT", "DELICON", "DELINV", "EFFECTACTOR",
	"ESCAPE", "EVENT", "GETINVLIMIT", "HELDOBJECT", "HIDEACTOR",
	"ININVENTORY", "INVDEPICT", "INVENTORY", "KILLACTOR", "KILLBLOCK",
	"KILLEXIT", "KILLTAG", "SCREENXPOS", "MOVECURSOR", "NEWSCENE",
	"NOSCROLL", "OBJECTHELD", "OFFSET", "PAUSE", "PLAY",
	"PLAYMIDI", "PLAYSAMPLE", "PREPARESCENE", "PRINT", "PRINTOBJ",
	"PRINTTAG", "RANDOM", "RESTORESCENE", "SAVESCENE", "SCALINGREELS",
	"SCANICON", "SCROLL", "SETACTOR", "SETBLOCK", "SETEXIT",
	"SETINVLIMIT", "SETPALETTE", "SETTAG", "SETTIMER", "SHOWPOS",
	"SHOWSTRING", "SPLAY", "STAND", "STANDTAG", "STOPWALK",
	"SWALK", "TAGACTOR", "TALK", "TALKATTR", "TIMER",
	"SCREENYPOS", "TOPPLAY", "TOPWINDOW", "UNTAGACTOR", "VIBRATE",
	"WAITKEY", "WAITTIME", "WALK", "WALKED", "WALKINGACTOR",
	"WALKPOLY", "WALKTAG", "WHICHINVENTORY", "ACTORSON", "CUTSCENE",
	"HOOKSCENE", "IDLETIME", "RESETIDLETIME", "TALKAT", "UNHOOKSCENE",
	"WAITFRAME", "DECCSTRINGS", "STOPMIDI", "STOPSAMPLE", "TALKATS",
	"DECFLAGS", "FADEMIDI", "CLEARHOOKSCENE", "SETINVSIZE", "INWHICHINV",
	"NOBLOCKING", "SAMPLEPLAYING", "TRYPLAYSAMPLE", "ENABLEMENU", "RESTARTGAME",
	"QUITGAME", "FRAMEGRAB", "PLAYRTF", "CDPLAY", "CDLOAD",
	"HASRESTARTED", "RESTORE_CUT", "RUNMODE", "SUBTITLES", "SETLANGUAGE",
]

static func name_of(index: int) -> String:
	if index < 0 or index >= NAMES.size():
		return "UNKNOWN_LIB_%d" % index
	return NAMES[index]

static func index_of(lib_name: String) -> int:
	return NAMES.find(lib_name)

## Tinsel 1 (PC) stack behaviour of each call, derived from tinlib.cpp's
## CallLibraryRoutine (the TinselVersion <= 1 branches) and checked: for a
## value-returning call args + effect is 0 or 1, otherwise args == -effect.
## ARGS[i]    number of values the call consumes from the top of the stack
##            (pp[0] is the one pushed FIRST: pp -= ARGS-1 in the source)
## EFFECT[i]  net change of the stack pointer after the call
## RETURNS[i] 1 if the call writes a result (at the new top of stack)
## UNSUPPORTED: ScummVM raises an error for these in Tinsel 1.
const ARGS: PackedInt32Array = [4, 1, 0, 1, 1, 1, 1, 1, 1, 1, 14, 1, 1, 0, 1, 1, 1, 1, 1, 8, 1, 8, 8, 1, 62, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 2, 3, 4, 1, 2, 0, 6, 3, 2, 1, 6, 1, 1, 3, 0, 0, 7, 1, 4, 1, 1, 1, 2, 1, 1, 4, 0, 0, 7, 4, 1, 1, 6, 3, 2, 3, 1, 1, 6, 1, 1, 0, 0, 2, 5, 4, 41, 3, 3, 1, 0, 0, 3, 1, 0, 4, 0, 2, 20, 0, 0, 5, 1, 1, 0, 7, 1, 0, 1, 2, 0, 0, 0, 1, 0, 0, 2, 1, 0, 1, 1, 1]
const EFFECT: PackedInt32Array = [-4, 0, 0, 0, 0, 0, -1, -1, -1, -1, -14, -1, -1, 0, -1, -1, -1, 0, 0, -8, -1, -8, -8, -1, -62, -1, -1, -1, -1, 0, 0, 0, 0, 0, -1, 0, -2, -1, -1, -1, -1, -1, 0, -2, -3, -4, -1, -2, 0, -6, -3, -2, -1, -6, -1, -1, -2, 0, 0, -7, 0, -4, -1, -1, -1, -2, -1, -1, -4, 0, 0, -7, -4, -1, -1, -6, -3, -2, -3, 0, 0, -6, -1, -1, 0, 0, -2, -5, -3, -41, -3, -3, 0, 0, 0, -3, 0, 0, -4, 0, -2, -20, 0, 0, -5, -1, -1, 0, -7, 0, 0, 0, -2, 0, 0, 0, -1, 0, 0, -2, 0, 0, 0, -1, -1]
const RETURNS: PackedInt32Array = [0, 1, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0]
const UNSUPPORTED: PackedStringArray = ["ESCAPE", "CUTSCENE", "PLAYRTF", "CDPLAY"]

static func args_of(index: int) -> int:
	return ARGS[index] if index >= 0 and index < ARGS.size() else 0

static func effect_of(index: int) -> int:
	return EFFECT[index] if index >= 0 and index < EFFECT.size() else 0

static func returns_value(index: int) -> bool:
	return index >= 0 and index < RETURNS.size() and RETURNS[index] == 1
