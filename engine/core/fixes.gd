class_name TinselFixes
extends RefCounted

## The "fixed" half of the faithful-vs-fixed switch: places where this engine deliberately differs from what the original's
## scripts/engine do, because the original misbehaves (or because the data alone cannot say what the original did and the
## player-visible result is plainly wrong). Each is named so it can be switched off to get the data's own behaviour.
## F12-style toggles come later; for now `enabled` is the master switch and `off` lists single fixes to disable.

static var enabled := true
static var off: Dictionary = {} ## name -> true

static func on(fix_name: String) -> bool:
	return enabled and not off.has(fix_name)

const ACT4_CLEARS_ITEMS := "act4_clears_items" ## Act IV starts without the Act I-III story items (spell, moustache, swords, soot, Eye of Offler, birthmark)
const ACT4_ITEMS := [302, 264, 306, 307, 299, 300, 228, 192] ## Spell, Moustache, Sword (polink / ting), Soot (on the wall / used), Eye of Offler, Birthmark
const RAMKIN_PATH_FLASH := "ramkin_path_flash" ## RAMKIN: after Lady Ramkin's "come round the back" (text 2903) the Path exit's tag (exit 396) flashes four times so the player sees where to go
const CUP_SEE_THROUGH := "cup_see_through" ## the glass in Rincewind's hands under the drainpipe (film 1D010624 frames 10-23) is redrawn see-through (47 pixels)
const SOAPY_BRUSH_SWAP := "soapy_brush_swap" ## LIVERY: once the soapy brush (205) has scrubbed the bumper bar it is swapped for the plain brush (204) again; the original keeps the soapy one in the inventory
const FOOL_HOLDS_AFTER_STRETCH := "fool_holds_after_stretch" ## DUNGEON film 31839894 (the Fool on the rack): the last frame stays up instead of the sprite vanishing before the next film
const CUSTARD_SLOP := "custard_slop" ## TOILET: pouring the custard into the dunny can plays sample 6160 (a slop) instead of 6514 (a door), cut when the pouring film ends
const DEATH_KEEPS_BODY := "death_keeps_body" ## ALSHOP: while Death's head films talk, his body (the last picture of his fade-in) stays under them until a body film takes over
const ARCH_EMPTY_CHAIR := "arch_empty_chair" ## ARCH: after Act I the Chancellor's empty chair is drawn where he used to sit
const MATCHES_DEAD_OLD_TIMER := "matches_dead_old_timer" ## SQUARE/2/3: from Act II on, the Matches on the (dead) Old Timers make Rincewind say 3656 instead of bringing the green one back to life
const NET_RESPAWN := "net_respawn" ## R35: RECEPTIO hangs the butterfly net on the wall on every visit (global 56 is set once, never cleared)
const HELD_TO_INVENTORY := "held_to_inventory" ## R44: picking up an object while holding another one puts the first back (the window ladder)
const WALK_ENDS_LOOP_FILM := "walk_ends_loop_film" ## R78: a walk starting for a hidden mover ends the never-ending film that stood in for it (KITCHEN: Rincewind stayed sitting beside the standing one after the cook's pan)
const DEATH_CAPS := "death_caps" ## R29: Death's intro lines (string ids 5753..5759, "See you soon." .. "...a good curry.") are shown in block capitals
const DEATH_CAPS_FIRST := 5753
const DEATH_CAPS_LAST := 5759
const START_OFF := "start_off" ## R10/R13/R34/R36/R50/R55: every scene starts with player control off (ScummVM's CONTROL_STARTOFF idea). Inferred from the data: 192 of 275 entrance scripts end with CONTROL(1) and nearly all of the other 83 are cutscenes/endings, but unverified against the original binary
const TEXT_ON_SCREEN := "text_on_screen" ## R17: subtitles are clamped to the visible 320-pixel-wide screen (the original lets some run off the edge)
const CLICK_DELAY := "click_delay" ## R56/R68: a single left click acts only after the double-click window has passed (original AllowDclick); a double click acts at once and the first click never happens
const WAITKEY_NO_MOVE := "waitkey_no_move" ## R71: "press any key" ignores mouse movement (only keys and clicks count)
const INV_NO_ROLLOVER := "inv_no_rollover" ## R72: scene tags are not shown while an inventory window is open
const SCROLL_BALL_CENTRED := "scroll_ball_centred" ## R69: the scroll ball sits in the strip to the right of the groove line (side-by-side screenshot of the original), not on the line
const BUTTON_PRESSED := "button_pressed" ## R70: menu buttons show their pressed picture (reel+1) while the mouse is held and act on release
const ACTOR_HOTSPOT := "actor_hotspot" ## actors are pointed/clicked by a rectangle from their sprite box chosen by tag type (ScummVM pdisplay.cpp InHotSpot), not by every opaque pixel
const INV_PLACE := "inv_place" ## R73: with an item in hand a single click in a window puts it into the slot under the pointer (the others shift along); the window stays open while an item is picked from it
const ESCAPE_SKIP := "escape_skip" ## Escape/right click skips the escapable stretch of a script but lets the script carry on (ScummVM ESCON/g_escEvents), so the globals it sets still get set
const EMPTY_FRAME_Z := "empty_frame_z" ## R41/R48/R52: a reel whose first picture is empty still has a position, so MultiLowest gives that position instead of "nothing" (which sank the film behind everything and made later reels of the same film sort wrongly)
const BG_PALETTE_POKE := "bg_palette_poke" ## R51: t1PlayReel pokes the background palette into the first image of every reel it starts (play.cpp PokeInPalette), so films shared between scenes take the scene's colours
const INV_DOUBLE_USE := "inv_double_use" ## R56: double-clicking an item in an inventory window runs its ACTION script (use it) instead of just picking it up
const TOP_FIXED := "top_fixed" ## R53: TOPPLAY films are screen-fixed (status playfield, unscrolled) so Twoflower and the blackboard sit where the original puts them
const MENU_UNHOVER := "menu_unhover" ## R61: the pause menu's highlight follows the mouse off a box instead of sticking
const ORIGINAL_PANELS := "original_panels" ## R62/R60: menu and narration panels use the original's very dark translucent blue (fitted to screenshots: out = (0, L*0.02, L*0.33) of the scene luminance) and its flat row colours
const TOP_WINDOW := "top_window" ## R60: TOPWINDOW draws the framed panel behind the narrator (Twoflower) films. Size from the original screenshot: 173x151, centred (= 6x5 cells of 26 plus border/scroll column/title allowance, unverified)
const HAND_ANI_X := "hand_ani_x" ## R57: pointing-hand glyphs are centred on the tag position (their ani_x offset is not applied)
const PAUSE_PLAIN_CURSOR := "pause_plain_cursor" ## R64: the item in the cursor hand is not drawn while the pause menu is open (plain pointer instead)
const RESIZE_OUTLINE := "resize_outline" ## R67: dragging a window edge shows a rubber-band outline that follows the pointer; the window snaps to whole icons on release (the first version resized live, cell by cell, which is the "rigid" feel). Outline follows the pointer per pixel: unverified
const SCROLL_BALL := "scroll_ball" ## R66: the gold ball on the scroll groove when a window holds more than it shows (draggable)
const INV_STAYS_PUT := "inv_stays_put" ## R65: Rincewind's window is placed beside him when it opens and does not follow him afterwards
const ORIGINAL_CURSOR := "original_cursor" ## the shining cross with its sparkle trail from the DECCURSOR film instead of the stand-in cross
const SINGLE_SAMPLE_CHANNEL := "single_sample_channel" ## R27: DW1 plays every sample (effects and speech) on ONE channel (ScummVM sound.cpp playSample: kChannelTinsel1, stopHandle before the new one), so a new sample cuts the one before it. Without this, ALLEY's rising whistle ran on under the next sounds until the scene changed
const CONVERSE_CONTROL := "converse_control" ## R34: control stays off for the whole of a polygon's CONVERSE script (the apprentices' answers in UNIGARD), not just while Rincewind himself speaks. Take-control value for CONVERSE unverified
const GATE_SHUT := "gate_shut" ## R37: while RAMKIN's gate is shut (global 352 = 0) Rincewind cannot get into the gate polygon at all (the original only stops him once on entering, and a second click walks him through)
const SCROLL_ACTOR_HEIGHT := "scroll_actor_height" ## R37: scrolling up starts when the actor is UDISTANCE + its own height below the top edge (ScummVM scroll.cpp MonitorScroll), so the camera follows him up earlier than a fixed 20 pixels
const SAME_TICK_WAKE := "same_tick_wake" ## R23: a script waiting for a film that hid its actor carries on in the same tick the film ends, so the actor is never drawn for one frame at his old position (ROOFTOPS hops)
const MASKED_Z_FOLLOWS := "masked_z_follows" ## R41: a film of an actor with a positive masking value raises its z as its feet move down the screen (the original fixes it at the first frame, which left the falling assassin in ALLEY behind Rincewind). Unverified against the original: the data alone cannot say how it orders them
const RELEASE_TO_LUGGAGE := "release_to_luggage" ## S32: OBJECTHELD(-1) with an item in the hand puts that item into the Luggage (INV_1) instead of destroying it. ScummVM tinsel HoldItem (workaround commit ea524fa, "held items not in either inventory being lost") does this for Discworld 1; the string (305) used at ALSHOP and FISHMONG, item 286 at FISHMONG and 254 at REAR were being consumed. The original DOS engine is not known to do it: unverified
const SETACTOR_RESTORES := "setactor_restores" ## S34 (sheet R45): SETACTOR on an alive actor whose film was replaced by another actor's film restarts its script, so DINING's staff comes back after Windle waves it. Unverified against the DOS exe
const GOODBYE_LAST := "goodbye_last" ## S35 (sheet R74): the goodbye hand (object 331) is always the last conversation icon; topics added later (ADDTOPIC 334-343) go before it. Order in the original unverified
const LEAD_AUX_CARRIES := "lead_aux_carries" ## S36 (sheet R83): the lead keeps the reels a scene gave him with AUXSCALE (PASTINNR's sheet costume at scale 6) when he walks into the next scene (PASTENSU), as the original's persistent mover tables would. Unverified against the DOS exe
const PUB_DOOR_BEHIND := "pub_door_behind" ## S37 (sheet R84): PASTPUB's door (actor 332) keeps the z of its first frame, so it never rises in front of the bouncer (actor 310) during the fight film. How the original orders them is unverified
const REMEMBER_REEL_POS := "remember_reel_pos" ## S38 (sheet R85): a film played with the position embedded in its reel remembers that position for the actor, so its later films with a (0,0) reel stay where it stands (ROOFTOPS: chimney sweep at tag 487). Unverified against the DOS exe
const HERO_CALC_ENDS_CONVERSATION := "hero_calc_ends_conversation" ## S40 (sheet R89): CITYGATE guard (tags 373/374): once the hero calculator (global 128 = 148) has run, the conversation ends instead of showing the topic window, whose icons ran the calculator again and trapped the player. The original's behaviour is unverified
const BG_PALETTE_FOLLOWS := "bg_palette_follows" ## S41 (sheet R90): SETPALETTE also recolours the sprites that took the background palette (and later reels take the new one), as a shared palette slot would in the original (SPIRE bungee jump artifacts). Unverified against the DOS exe
const WHISTLE_CLEARS_POUCH := "whistle_clears_pouch" ## S43 (sheet R92): when the Whistle (322) is added to Rincewind's box, every item in it except 247, 264 and 284 moves to the Luggage
const RESIZE_POUCH_ONCE := "resize_pouch_once" ## S43 (sheet R92): SETINVSIZE on Rincewind's own box (SQUARE, SQUARE2, SQUARE3) takes effect only the first time, so the size is never reset again. Read from the sheet; which event the sheet ties it to (item 247) is unverified
const WALK_BACK_INTO_PATH := "walk_back_into_path" ## S44: WALKTAG from a spot outside every path (the lead is mid exit-walk off the screen edge) walks straight to the tag instead of failing to find a route. PASTMONK exit 2 clicked twice: the lead froze with control off. How the original copes is unverified
const OBJECT_PALETTE_FROM_FIRST := "object_palette_from_first" ## S45 (sheet R90): a reel that took the background palette (BG_PALETTE_POKE) shows every frame in it, not only its first image, as an original object keeps the palette of its first image. SPIRE: the amazon and the donkey had frames in the wrong colours. Recalled from the original engine's object code, unverified
const DOOR_SOUNDS := "door_sounds" ## S47 (bug 14): RINCEROO's door plays the creak (6007) as it opens and the thud (6514) as it shuts, like every other door; the exit script had them swapped
const RECEPTIONIST_FILMS := "receptionist_films" ## S48 (bug 10): HOLRECEP, "next": the receptionist plays films 45814AD8 and 45814A5C instead of 45814C38 and 45814CA8, which belong to another scene (the sheet names the replacements)
const BARKEEP_BOTTLES := "barkeep_bottles" ## S49 (bug 11): BAR, while the barkeep takes a bottle (cactus juice, hay) down, the shelf copy is removed and put back afterwards
const NAIL_CONTROL := "nail_control" ## S50 (bug 3): DRAGCAGE, control is off while Rincewind takes the nail
const COBWEB_ONCE := "cobweb_once" ## S51 (bug 4): MYSTWOOD, the cobweb trigger does not come back (entrance 1 no longer resets global 104). The sheet adds "maybe return after a new act": not done
const BUMPER_BUBBLES := "bumper_bubbles" ## S52 (bug 2, X2, X2A): LIVERY, cleaning the bumper: the bubble reel is placed where it says, and removed when the scrubbing ends
const FILM_Z_RULES := "film_z_rules" ## S53 (bugs 1, 16, 17): a few films are kept in front of or behind others (TinselFilmZRules)
const OVEREDGE_TEXT_COLOUR := "overedge_text_colour" ## S54 (bug 7): actor 323 (Rincewind on the handkerchief) talks in Rincewind's (actor 7's) colour
const TROLL_HOLDS_SCARED := "troll_holds_scared" ## S55 (bug 5): CUTPUB, the troll's reel stops on its last frame instead of cycling through its faces
const CACTUS_NO_WORM := "cactus_no_worm" ## S60 (X11): BAR, after the barman has taken the cactus juice down, the bottle goes back on the shelf drawn without its black worm (repainted at runtime)
const CACTUS_PINK_WORM := "cactus_pink_worm" ## S60 (X11): BAR, the cactus bottle before use has its worm pink, as in the barman's frame
const FOREGROUND_FLOOR := "foreground_floor" ## S56 (bug 6): BAR, a bit of floor and rail at the cellar entrance is drawn in front of Rincewind (TinselForegroundOverlays)
const SHADES_NO_SILHOUETTE := "shades_no_silhouette" ## S57 (bug 8): SHADES, film 16838924 (the dark silhouette) is never shown
const SWORD_JINGLE := "sword_jingle" ## DUNGEON, picking up the sword: Rincewind waits for the whole 2.29 s fanfare before "ploink"
const STRANGE_MAN_NOTE := "strange_man_note" ## SQUARE, SQUARE2, SQUARE3: the Strange Man keeps the note in his hands after line 3382 until the librarian hits him
const SAFE_PAPER_HOLD := "safe_paper_hold" ## PASTINNR jewellery box: film 3582BC98 holds the reading picture (frame 75) until line 4908, and its last picture until the hammer film starts
const WINDLE_STAFF_IDLE := "windle_staff_idle" ## DINING: after swapping Windle's staff, his idle film follows the new staff (the snake no longer shows the broom handle)
const CLOSEUP_ESC := "closeup_esc" ## CLOSEUP (the screensaver): Esc leaves it like any other key, without opening the pause menu
const SAFE_BOX_EARLY := "safe_box_early" ## PASTINNR: when Rincewind does not know what to do with the hammer, the safe (3582B4D4) and box (3582B46C) come back half a second earlier
const LADDER_JINGLE := "ladder_jingle" ## S58 (bug 12): CUTALLEY, Luggage catching the ladder: the scene is restored only after the whole 2.29 s fanfare
const BAR_WRONG_PHOTO_FRAME := "bar_wrong_photo_frame" ## S59 (bug 9): BAR, film 20837674 plays while the barman refuses a second photo
const PASTHIDE_JUMP_FRAME := "pasthide_jump_frame" ## PASTHIDE, film 1D010590 reel 1 (Rincewind going into the hideout): frame 9 (1D00F378) has its picture offset 764 up instead of 76, so he vanishes for one frame
const ALT_VOICE_CLIPS := "alt_voice_clips" ## S60 (bugs 15, 18): clips 111 and 5049 are replaced by the files in data/DISCWLD/alternate_voice_clips (if present)
