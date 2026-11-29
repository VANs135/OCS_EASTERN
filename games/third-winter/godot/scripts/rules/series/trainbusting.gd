extends RefCounted

## OCS v4.3 §14.8b-c — Trainbusting markers only impede the opposing side.
## A marker affects its own hex for leg movement, and its own plus adjacent hexes for
## truck/mechanised/rail movement. `neighbors` is the map-library adjacency dictionary.


static func in_zone(markers: Variant, side: String, hex: String, neighbors: Dictionary,
		mobility: String) -> bool:
	if not markers is Array:
		return false
	for marker: Variant in markers:
		if not marker is Dictionary:
			continue
		if str(marker.get("side", "")) == side:
			continue
		var marker_hex := str(marker.get("hex", ""))
		if marker_hex == hex:
			return true
		if mobility != "leg" and (neighbors.get(marker_hex, []) as Array).has(hex):
			return true
	return false


## OCS 14.8d — when `actor` performs Cleanup, markers placed by its opponent are removed.
static func keep_after_cleanup(markers: Variant, actor: String) -> Array:
	var kept: Array = []
	if not markers is Array:
		return kept
	for marker: Variant in markers:
		if marker is Dictionary and str(marker.get("side", "")) == actor:
			kept.append((marker as Dictionary).duplicate(true))
	return kept
