extends RefCounted

## OCS v4.3 空战表与任务损失表（packages/series/src/tables/air.ts）。
## 两个纯函数：空战判定与 Flak 任务损失候选；掷骰顺序由调用方（air_operations.gd）掌握。


## 14.3e：`total = 2d6 + 攻击值 - 防御值`；≤7 攻方中止，≥7 守方中止；损失骰 ≥5 追加一步损失。
static func air_combat_result(combat_dice: Array, loss_die: int, attack: int, defense: int) -> Dictionary:
	var total := int(combat_dice[0]) + int(combat_dice[1]) + attack - defense
	return {
		"combatDice": [int(combat_dice[0]), int(combat_dice[1])],
		"total": total,
		"lossDie": loss_die,
		"attackerAborts": total <= 7,
		"defenderAborts": total >= 7,
		"stepLoss": loss_die >= 5,
	}


## 14.4f：任务损失表的候选下标。评级按声明时的堆叠顺序给出（轰炸值）。
static func flak_loss_candidates(ratings: Array, die: int) -> Array:
	var count := ratings.size()
	if count == 1:
		return [0]
	if count == 2:
		return [0] if die <= 3 else [1]
	if count == 3:
		return [int(floor(float(die - 1) / 2.0))]
	if die <= 4:
		return [die - 1]
	var target := 0.0
	# 骰面 5 取最弱评级，6 取最强评级；同评级全部命中。
	var weakest := float(ratings[0])
	var strongest := float(ratings[0])
	for rating: Variant in ratings:
		weakest = minf(weakest, float(rating))
		strongest = maxf(strongest, float(rating))
	target = weakest if die == 5 else strongest
	var candidates: Array = []
	for index: int in count:
		if is_equal_approx(float(ratings[index]), target):
			candidates.append(index)
	return candidates
