extends RefCounted

## OCS v4.3 §18.3 海军战斗与舰炮支援；OCS 10.0c–e、10.3 为目标分类与无补给轰炸。
## TypeScript 对照：packages/series/src/naval/combat.ts。

const FireTiming := preload("res://scripts/rules/series/fire_timing.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const Blanks := preload("res://scripts/rules/series/naval_blanks.gd")


## OCS 18.3a：舰船每个友方轰炸环节最多轰炸一次。
## OCS 18.3a-B：每游戏回合舰船只能对敌方地面目标轰炸一次。
## OCS 18.3g-A/B：岸防火炮对舰不耗补、不得与对地同阶段兼做；对地走正常火炮规则。
## OCS 10.0e-C/E：海军轰炸只在移动／反应／进击的轰炸环节，战斗阶段禁止。
static func can_naval_bombard(input: Dictionary) -> Dictionary:
	if input.get("usedBarrageThisPhase") == true:
		return Verdict.reject("18.3a", "该舰本阶段已轰炸过")
	var phase := str(input.get("phase", ""))
	var source := str(input.get("source", ""))
	var target := str(input.get("target", ""))
	if source == "ship":
		if not FireTiming.allows_barrage_source(phase, "naval"):
			return Verdict.reject("10.0e", "海军轰炸只允许在移动／反应／进击阶段")
		if target == "groundUnit":
			if input.get("usedGroundBarrageThisTurn") == true:
				return Verdict.reject("18.3a-B", "该舰本回合已对地面单位轰炸过")
			return Verdict.accept("18.3a")
		# 设施是否属于「地面目标」原文未明说，暂不套用 18.3a-B，登记留白。
		if target == "facility":
			return Verdict.accept("18.3b", "naval-facility-turn-limit")
		return Verdict.accept("18.3a")
	if target == "ship":
		if not FireTiming.allows_barrage_source(phase, "naval"):
			return Verdict.reject("10.0e", "海军轰炸只允许在移动／反应／进击阶段")
		if input.get("usedGroundBarrageThisTurn") == true:
			return Verdict.reject("18.3g-A", "岸防火炮本回合已轰炸地面目标，不能再炸舰")
		return Verdict.accept("18.3g-A")
	if not FireTiming.allows_barrage_source(phase, "artillery"):
		return Verdict.reject("10.0e", "岸防火炮对地轰炸按正常火炮阶段限制")
	if input.get("usedAgainstShipsThisPhase") == true:
		return Verdict.reject("18.3g-B", "同一阶段内不得既炸舰又炸地")
	return Verdict.accept("18.3g-B")


## OCS 18.3b + Charts 对地减损行：舰船对地面单位 1/2（含 [1/2]）改 DG、1 改 1/2、2 改 1。
## 对设施不降效。
static func naval_ground_barrage_result(code: String, target: String) -> Dictionary:
	if target == "facility":
		return {"code": code, "converted": false}
	if code == "1/2" or code == "[1/2]":
		return {"code": "DG", "converted": true}
	if code == "1":
		return {"code": "1/2", "converted": true}
	if code == "2":
		return {"code": "1", "converted": true}
	return {"code": code, "converted": false}


## OCS 18.3c-B/C：攻击飞机轰炸值 ×2；所有攻击单位轰炸值合计后除以目标防护值（未印 = 1）。
## 不拆分单个轰炸单位的战斗值由调用方保证。
static func anti_ship_volley_strength(attackers: Array, defense: float = 1.0) -> float:
	if defense <= 0.0:
		push_error("Ship defense must be positive")
		return 0.0
	var total := 0.0
	for attacker: Dictionary in attackers:
		var bombardment := float(attacker.get("bombardment", 0))
		total += bombardment * (2.0 if str(attacker.get("source", "")) == "air" else 1.0)
	return total / defense


## OCS 18.3c：舰船目标由攻击方选择；OCS 18.3c-D：登陆艇随机，且整堆合并视为一个单独舰船。
static func anti_ship_target_rule(input: Dictionary) -> Dictionary:
	var kind := str(input.get("kind", ""))
	if kind == "ship" or kind == "carrier":
		return {"selectBy": "attacker"}
	return {"selectBy": "random", "consolidatedAsOneShip": true}


## OCS 18.3e：鱼雷机只能炸舰、永远不能炸陆地目标。
static func torpedo_bomber_target_allowed(input: Dictionary) -> Dictionary:
	var target := str(input.get("target", ""))
	if target == "groundUnit" or target == "facility":
		return Verdict.reject("18.3e", "鱼雷轰炸机永远不能对陆地目标轰炸")
	if target == "ship" or target == "carrier":
		return Verdict.accept("18.3e")
	if input.get("landingCraftCountsAsShip") == true:
		return Verdict.accept("18.3c-D")
	return Blanks.blank_verdict("torpedo-vs-landingcraft", "18.3e")


## OCS 18.3c：同一阶段内每艘舰船最多被一次轰炸选为目标；同格任务次数不限。
static func can_target_ship_this_phase(input: Dictionary) -> Dictionary:
	if input.get("targetedThisPhase") == true:
		return Verdict.reject("18.3c", "该舰本阶段已被选为轰炸目标")
	return Verdict.accept("18.3c")


## OCS 18.3f：舰船防空值计入对该格的所有空军轰炸任务，不只是以该舰为目标的任务。
## 同格多舰的叠加方式原文未说明，必须由调用方注入聚合函数。
static func hex_ship_aa(values: Array, aggregate: Callable = Callable()) -> Dictionary:
	if values.is_empty():
		return {"ok": true, "value": 0}
	if values.size() == 1:
		return {"ok": true, "value": values[0]}
	if not aggregate.is_valid():
		return Blanks.blank_verdict("ship-aa-stacking", "18.3f")
	return {"ok": true, "value": aggregate.call(values)}


## OCS 18.3g-C：舰船轰炸岸防火炮时始终视为「有观察员」；
## 军力损失结果直接摧毁岸防火炮单位，DG 结果忽略。
static func resolve_ship_bombard_vs_coastal_artillery(input: Dictionary) -> Dictionary:
	return {"destroyed": int(input.get("stepLoss", 0)) > 0, "dgIgnored": input.get("dg") == true}
