class_name TinselHintsData
extends RefCounted

## Addition 4 (hint sheet): the puzzles the hint page can help with. Text and conditions are ours; nothing here comes from the game files.
##
## One entry per puzzle:
##   id      unique name (the revealed levels are remembered under it)
##   title   the heading in the hint page
##   scenes  scene files the puzzle happens in (the ones for the room you stand in are listed first)
##   when    the puzzle is shown while ALL of these hold; each is [global, op, value] with op one of == != >= <= > <,
##           or ["or", cond, cond, ...] / ["and", cond, ...] for the odd case
##   done    the puzzle is dropped from the page as soon as ALL of these hold (an entry with no "done" never goes)
##   hints   from vaguest to the plain answer; the player asks for one more at a time, and every hint asked for stays on the page
##   stages  (instead of hints) for a puzzle with several steps: a list of {id, when, hints}. `when` is the situation of that step (globals,
##           and ["has", item id...] / ["not", cond] for the inventory). The stages open one after another: "More help" gives the next hint
##           of the first current stage that has any left. A hint can be {"text": "...", "if": [conds]} to apply only in some situations.
## The globals are the game's own (see docs/GLOBALS.md and the sheet's All Globals tab); "unverified" notes say what was not checked.
const ENTRIES := [
	{
		"id": "imp", "title": "The imp for the detector", "scenes": ["ALSHOP.SCN", "CAMERA.SCN", "ALLEY.SCN", "SQUARE.SCN"],
		"when": [[281, "==", 1], [348, "==", 1], [3, "!=", 106]], "done": [[3, "==", 106]],
		"stages": [
			{"id": "find", "when": [[3, "==", 447]], "hints": [
				"Imps are usually in cameras. Who might have a camera?",
				"There's a camera in the alchemist shop on the Street.",
			]},
			{"id": "camera", "when": [[3, "==", 447]], "hints": [
				"The alchemist won't let you take the camera. How can you get that imp?",
				{"text": "Maybe just try looking at it.", "if": [[45, "==", 0]]},
				"The plunger will probably eject that imp.",
			]},
			{"id": "distract", "when": [[3, "==", 172]], "hints": [
				"The alchemist won't let us just take the imp. How can he be distracted?",
				"He has a flask of boiling oil. Maybe something can go in there to distract him.",
				"The livery has some corn. Maybe you can throw that in there.",
			]},
			{"id": "escaped", "when": [[3, "==", 171]], "hints": [
				"Damn! The imp escaped. You need to lure him out.",
			]},
			{"id": "worm_have", "when": [[3, "==", 171], ["has", 323, 324, 325]], "hints": [
				"Imps quite like the taste of worms.",
			]},
			{"id": "worm_need", "when": [[3, "==", 171], ["not", "has", 323, 324, 325]], "hints": [
				"Imps quite like the taste of worms.",
				"Worms usually hang around rotten fruits.",
				"I think there's a tomato stand in the Square. If you check enough of them, I'm sure one might appear.",
			]},
			{"id": "string", "when": [[3, "==", 171], ["has", 323, 324, 325], ["not", "has", 305]], "hints": [
				"That didn't work. You need a way to draw him out.",
				"Maybe you can make a little leash for the worm.",
				"Try tying some string to the worm first.",
			]},
		],
	},
	{
		"id": "detector_parts", "title": "The dragon detector", "scenes": ["ARCH.SCN"],
		"when": [[281, "==", 1], [348, "==", 1]], "done": [[338, ">=", 5]],
		"hints": [
			"The Arch-Chancellor cannot finish his dragon detector alone.",
			"He needs five things brought to him.",
			"A hair roller, an imp, some dragon breath, a pan and a staff. (Handing one over counts it; he is done at five.)",
		],
	},
	{
		"id": "magic_book", "title": "The magic book", "scenes": ["LIBRARY.SCN"],
		"when": [[281, "==", 3], [150, "==", 0]], "done": [[150, "==", 1]],
		"hints": [
			"There is something worth taking in the Library.",
			"It is a small magic book on a shelf at the far right of the Library. It is easy to miss: look for the sparkles.",
			"Walk to the \"Magic Book\" on the right-hand shelf and use your empty hand on it. Put away whatever you are holding first.",
		],
	},
	{
		"id": "worm", "title": "The worm in the square", "scenes": ["SQUARE.SCN", "SQUARE2.SCN", "SQUARE3.SCN"],
		"when": [[168, "==", 115]], "done": [[168, "==", 106]],
		"hints": [
			"The fuss at the tomato stall has left something behind.",
			"Look at the pavement in front of the stall, near the bottom of the screen.",
			"Pick up the little worm lying on the pavement.",
		],
	},
]
