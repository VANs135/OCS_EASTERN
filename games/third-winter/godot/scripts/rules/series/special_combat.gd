extends RefCounted

## OCS v4.3 §9.14b/d/e/f — 进格特殊战斗的中立判定。
## 补给站按夺取表分账；延补队必须崩溃且落点须在特殊拖取距离内并有追溯补给；
## 环形工事被夺取；空军基地被夺取后逐机掷损失骰，幸存机转移到 2 倍航程内的友方机场并变为非激活。
## 格号、骰序、控制记录、停机位置与作品例外（TTW 1.1b/2.2h）留在作品层。

const SeriesCapture := preload("res://scripts/rules/series/capture.gd")

## 9.14f：空军基地夺取表的损失阈值为 6；激活机与战后各 +2。
const AIR_BASE_CAPTURE_LOSS_MAX := 6
const AIR_BASE_CAPTURE_ACTIVE_SHIFT := 2
const AIR_BASE_CAPTURE_AFTER_COMBAT_SHIFT := 2
## 9.14f：幸存飞机可转移到 2 倍印刷航程内的友方空军基地。
const AIR_BASE_DISPLACEMENT_FACTOR := 2


## 4.4c/9.14：进入有敌方非战斗单位、停机飞机或舰船的格，需要一枚可攻击单位。
static func requires_attack_capable_entry(objects: Dictionary) -> bool:
	if objects.get("dump") != null:
		return true
	if not (objects.get("transports", []) as Array).is_empty():
		return true
	if objects.get("hedgehog") != null:
		return true
	if objects.get("airBase", false) == true:
		return true
	if not (objects.get("aircraft", []) as Array).is_empty():
		return true
	return false


## 9.14b：补给站按夺取表结算，未被夺取的部分销毁。
static func dump_capture(tokens: int, die: int) -> Dictionary:
	return SeriesCapture.dump_settlement(tokens, die)


## 9.14d：可攻击单位进入延补队所在格时，延补队必须崩溃。
static func extender_collapses_on_entry() -> bool:
	return true


## 9.14d：崩溃落点须在特殊拖取距离内、拥有追溯补给，且不能停留在原格。
static func extender_destination_allowed(input: Dictionary) -> bool:
	if input.get("sameHex", false) == true:
		return false
	if float(input.get("distance", 0)) > float(input.get("reach", 0)):
		return false
	return input.get("hasTrace", false) == true


## 9.14e：通规下工事被夺取后保持原级；reduction 为作品层叠加的降级（TTW 1.1b 取 1）。
static func hedgehog_after_capture(level: int, reduction: int = 0) -> Dictionary:
	var remaining: int = maxi(0, level - reduction)
	return {"level": remaining, "captured": remaining > 0}


## 9.14f：空军基地夺取表。骰面 +（激活 2）+（战后 2）≤ 6 即该机损失一点。
static func air_base_capture_loss(die: int, active: bool, after_combat: bool) -> bool:
	return die + (AIR_BASE_CAPTURE_ACTIVE_SHIFT if active else 0) \
		+ (AIR_BASE_CAPTURE_AFTER_COMBAT_SHIFT if after_combat else 0) <= AIR_BASE_CAPTURE_LOSS_MAX


## 9.14f：幸存飞机只能转移到 2 倍印刷航程内的友方空军基地，不能留在被夺取格。
static func aircraft_can_displace_to(input: Dictionary) -> bool:
	if input.get("sameHex", false) == true:
		return false
	if input.get("friendlyBase", false) != true:
		return false
	return float(input.get("distance", 0)) \
		<= float(input.get("printedRange", 0)) * float(AIR_BASE_DISPLACEMENT_FACTOR)


## 9.14f：被夺取机场的飞机一律变为非激活；掷出损失的再减编一点。
static func aircraft_after_capture(piece: Dictionary, loss: bool) -> Dictionary:
	var next: Dictionary = piece.duplicate(true)
	next["active"] = false
	next["reduced"] = piece.get("reduced", false) == true or loss
	return next
