extends RefCounted

## TTW 1.7a–b 补员表与特殊补员表，数据对照 src/ttw/campaign/reinforcement-tables.ts。
## 表只产出抽象奖励；花费、重建与放置由后续重建段处理。

static func valid_total(total: int) -> bool:
	return total >= 2 and total <= 12


## 轴心/苏军主补员表。返回 {pax, eq, air, ally, special} 或空字典。
static func replacements(side: String, total: int) -> Dictionary:
	if not valid_total(total):
		return {}
	if side == "axis":
		if total <= 4:
			return {"pax": 0, "eq": [], "air": 0, "ally": 0, "special": false}
		return {"pax": 2 if total >= 10 else 1, "eq": [4 if total <= 7 else 5],
			"air": 1, "ally": 1 if total >= 10 else 0, "special": true}
	if side == "soviet":
		if total <= 3:
			return {"pax": 1, "eq": [], "air": 1, "ally": 0, "special": false}
		if total <= 5:
			return {"pax": 1, "eq": [2], "air": 1, "ally": 0, "special": false}
		if total <= 7:
			return {"pax": 1, "eq": [2, 3], "air": 1, "ally": 0, "special": false}
		return {"pax": 3 if total >= 11 else 2,
			"eq": [4, 4, 5] if total >= 11 else [3, 3, 4], "air": 2, "ally": 0, "special": true}
	return {}


## 特殊补员表只掷 1d6；返回类别数组或空数组。
static func special(side: String, face: int) -> Array:
	if face < 1 or face > 6:
		return []
	if side == "axis":
		if face == 1:
			return ["artillery", "tiger"]
		if face == 2:
			return ["flak", "tiger"]
		if face == 3:
			return ["hq"]
		return ["hedgehog", "alert"]
	if side == "soviet":
		return [["hedgehog"], ["artillery"], ["aa"], ["hq"], ["pontoon"], ["assault"]][face - 1]
	return []
