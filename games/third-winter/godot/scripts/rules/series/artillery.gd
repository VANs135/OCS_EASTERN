extends RefCounted

## OCS v4.3 §13.4 — 炮兵通用资格（作品/剧本中立）。
## 只回答三件事：炮击面是否存在、模式矩阵是否允许炮击、防御战斗值是否为括号 1。
## 射程、弹种、RE 费用与反应/追击/移动阶段的时点限定留在作品层。

## 13.4 — 炮击面是作品数据里的 `artillery` 字典；没有炮击面或写法不对返回 null。
static func barrage_face(unit: Dictionary) -> Variant:
	var face: Variant = unit.get("artillery")
	return face if face is Dictionary else null


## 13.4a — 有炮击面且模式矩阵允许才可炮击；预备/战略模式由 modes.gd 判 false。
## 13.4 允许移动后同阶段炮击，因此本判定不看本阶段是否已移动。
static func can_barrage(unit: Dictionary, mode_effect: Dictionary) -> bool:
	return barrage_face(unit) != null and bool(mode_effect.get("canBarrage", true))


## 13.4b — 炮兵的防御战斗值按括号 1 计，与非炮兵区分开，供战斗层取用。
static func defense_strength(unit: Dictionary) -> float:
	return 1.0 if barrage_face(unit) != null else 0.0
