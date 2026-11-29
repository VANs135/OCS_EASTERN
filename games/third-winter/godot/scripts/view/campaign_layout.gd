extends RefCounted

## 战役图（A–D 合版）的格心表。01 导出器把资料库判读出的 center_px 落盘，
## 与 S08 的 HexLayout 分开：08 用印刷网格公式，战役图用实测坐标。
## 合版图底边的半格行格心落在图外（实测 y=7639，图高 7590），
## 与 08 的裁边行一样收进图内并缩小算子，命中判定也走同一个锚点。

const EDGE_INSET := 10.0
const EDGE_SCALE := 0.35


static func layout(table: Dictionary, hex: String) -> Dictionary:
	return _anchor(table, hex)


## 点击命中：半径内最近的格心。表只有 8680 条，逐条距离足够。
static func hex_at(table: Dictionary, x: float, y: float) -> String:
	var centers: Dictionary = table.get("hexes", {})
	var radius := float(table.get("radius", 0.0))
	if radius <= 0.0 or centers.is_empty():
		return ""
	var best := ""
	var best_distance := radius * radius
	for hex: String in centers:
		var point: Dictionary = _anchor(table, hex)
		if point.is_empty():
			continue
		var dx := x - float(point.x)
		var dy := y - float(point.y)
		var distance := dx * dx + dy * dy
		if distance <= best_distance:
			best_distance = distance
			best = hex
	return best


static func _anchor(table: Dictionary, hex: String) -> Dictionary:
	var centers: Dictionary = table.get("hexes", {})
	var point: Variant = centers.get(hex)
	if not point is Array or (point as Array).size() < 2:
		return {}
	var x := float(point[0])
	var y := float(point[1])
	var scale := float(table.get("scale", 1.0))
	var width := float(table.get("width", 0.0))
	var height := float(table.get("height", 0.0))
	if width > 0.0:
		x = clampf(x, EDGE_INSET, width - EDGE_INSET)
	if height > 0.0 and y > height - 4.0:
		y = height - EDGE_INSET
		scale *= EDGE_SCALE
	return {"x": x, "y": y, "scale": scale}
