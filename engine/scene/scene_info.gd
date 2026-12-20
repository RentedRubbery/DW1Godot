class_name TinselSceneInfo
extends RefCounted

## Everything statically readable about one scene file: the SCENE struct, its
## tables and (if findable) its background. No scripts are executed.

var file_index: int = 0
var name: String = ""
var scene: TinselStructs.SceneStruc
var polygons: Array[TinselSceneTables.Polygon] = []
var entrances: Array[TinselSceneTables.Entrance] = []
var tagged_actors: Array[TinselSceneTables.TaggedActor] = []
## Null when no BACKGROUND call could be found statically.
var background: TinselSceneLoader.Background
## Why the background could not be loaded, if it could not (empty when it
## simply has none, as in dw.scn-style files without a BACKGROUND call).
var background_errors: Array[String] = []

## Polygons containing a world point, in table order.
func polygons_at(x: int, y: int) -> Array[TinselSceneTables.Polygon]:
	var hits: Array[TinselSceneTables.Polygon] = []
	for p in polygons:
		if p.contains_point(x, y):
			hits.append(p)
	return hits
