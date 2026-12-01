extends RefCounted

## 剧本 06「罗马尼亚终局」作品层：开局包、初设收口、首回合泥泞、第 2/3 方面军姿态与无随机事件。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Rules := preload("res://works/third-winter/scenarios/06-rumanian-finish/rumanian_rules.gd")

const PACK := "../../../dist/godot/06-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _pack(expect)
	if data.is_empty():
		return
	_test_pack(data, expect)
	_test_setup_and_weather(data, expect)
	_test_rules(data, expect)


static func _pack(expect: Callable) -> Dictionary:
	var text := FileAccess.get_file_as_string(PACK)
	var parsed: Variant = JSON.parse_string(text)
	var ok := parsed is Dictionary
	expect.call(ok, "06 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "06-rumanian-finish", "06 包标识")
	expect.call((data.get("hexIds", []) as Array).size() == 2108, "06 包覆盖 C 图 2108 格")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 382, "06 导出 382 枚地面算子")
	expect.call((data.opening.get("pieces", []) as Array).size() == 2, "06 在盘飞机 2 架")
	expect.call((data.opening.get("pool", []) as Array).size() == 43, "06 保留 43 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 13, "06 机场标记 13 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 6, "06 工事标记 6 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 4, "06 铁路端点 4 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 30, "06 盘面补给点共 30 SP")
	expect.call(int(data.opening.get("turns", 0)) == 6, "06 回合数 6")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "mud", "06 首回合泥泞")
	expect.call(str(data.opening.get("weather", {}).get("flight", "")) == "limited", "06 首回合有限飞行")
	expect.call(str(data.opening.get("first", "")) == "axis", "06 轴心先手")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 2, "06 两个苏军方面军")
	expect.call(int(campaign.fronts[0].get("front", 0)) == 2, "06 第 2 方面军在场")
	expect.call(campaign.fronts[0].get("hqId") == null, "06 第 2 方面军 HQ 缺格，hqId 为空")
	expect.call(str(campaign.fronts[0].get("posture", "")) == "offensive", "06 第 2 方面军进攻")
	expect.call(int(campaign.fronts[0].get("turnsInPosture", 0)) == 5, "06 第 2 方面军进攻第 5 回合")
	expect.call(int(campaign.fronts[1].get("front", 0)) == 3, "06 第 3 方面军在场")
	expect.call(str(campaign.fronts[1].get("posture", "")) == "offensive", "06 第 3 方面军进攻")
	expect.call(int(campaign.fronts[1].get("turnsInPosture", 0)) == 5, "06 第 3 方面军进攻第 5 回合")
	expect.call((campaign.get("barrageMarkers", []) as Array).is_empty(), "06 不使用炮兵弹幕标记")
	expect.call(int(campaign.get("vp", {}).get("start", -1)) == 0, "06 不以 VP 开局")
	var scenario: Dictionary = data.view.scenario
	expect.call(str(scenario.get("first", "")) == "axis", "06 视图声明轴心先手")
	expect.call(bool(scenario.get("randomEvents", true)) == false, "06 视图声明不用随机事件")
	expect.call(bool(scenario.get("rvgkMinimum", true)) == false, "06 视图声明豁免 RVGK 最低量")
	expect.call(bool(scenario.get("missionHexRestriction", true)) == false, "06 视图声明无任务格限制")
	expect.call((scenario.get("fortresses", []) as Array).size() == 2, "06 视图登记两座要塞")
	expect.call(int(scenario.get("offMapAir", {}).get("bases", 0)) == 2, "06 地图外两个空军基地")
	expect.call(int(scenario.get("offMapAir", {}).get("level", 0)) == 3, "06 地图外基地为 3 级")
	expect.call(int(scenario.get("offMapAir", {}).get("distanceFromEastEdge", 0)) == 10, "06 地图外基地距东缘 10 格")
	expect.call((scenario.get("railGauge", {}).get("soviet", []) as Array).size() == 4, "06 四段苏制轨距")
	expect.call((scenario.get("railGauge", {}).get("wrong", []) as Array).size() == 3, "06 三枚 Wrong Gauge")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 26.0)
	expect.call(opened.ok, "06 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "06 开局停在初设")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "06 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "06 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "06 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "06 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "mud", "06 首回合地面泥泞")
	expect.call(str(state.weather.get("flight", "")) == "limited", "06 首回合有限飞行")
	expect.call(str(state.cursor.get("phase", "")) == "aircraft-refit", "06 无随机事件直接进入整备")
	expect.call(int(state.get("totalTurns", 0)) == 6, "06 状态机回合上限 6")
	expect.call(str(state.when.get("scenarioId", "")) == "06-rumanian-finish", "06 状态机场景号")
	expect.call(not DnieperCampaign.first_turn_skip(data, {"turn": 1}, "supply"), "06 不做首回合跳表")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "06-rumanian-finish", "06 专规模块场景号")
	expect.call(int(Rules.TURNS) == 6, "06 专规 6 回合")
	expect.call(str(Rules.FIRST) == "axis", "06 专规轴心先手")
	expect.call(str(Rules.FIRST_TURN_WEATHER.ground) == "mud", "06 专规首回合泥泞")
	expect.call(bool(Rules.BARRAGE) == false, "06 专规无弹幕")
	expect.call(bool(Rules.RANDOM_EVENTS) == false, "06 专规不用随机事件")
	expect.call((Rules.POSTURES as Array).size() == 2, "06 专规两个进攻方面军")
	expect.call(int(Rules.POSTURES[0].front) == 2, "06 专规第 2 方面军")
	expect.call((Rules.FORTRESSES as Array).has("C26.20"), "06 要塞含 Iasi")
	expect.call((Rules.FORTRESSES as Array).has("C55.04"), "06 要塞含 Odessa")
	expect.call(str(Rules.VICTORY.type) == "rumanian-collapse", "06 胜利为罗马尼亚崩溃")
	expect.call(str(Rules.VICTORY.vp) == "none", "06 不用 VP 累计")
	expect.call(int(Rules.VARIABLE_REPLACEMENTS.divisor) == 2, "06 补员表结果除 2")
	expect.call(str(Rules.VARIABLE_REPLACEMENTS.round) == "up", "06 补员表向上取整")
	expect.call(bool(Rules.RVGK_MINIMUM_EXEMPT), "06 苏军豁免 RVGK 最低量")
	expect.call(bool(Rules.LUFTFLOTTE_4) == false, "06 无 Luftflotte 4")
	expect.call(int(Rules.OFF_MAP_AIR.bases) == 2, "06 两个地图外空军基地")
	expect.call(int(Rules.OFF_MAP_AIR.level) == 3, "06 地图外基地 3 级")
	expect.call(bool(Rules.OFF_MAP_AIR.immuneToAxisAir), "06 地图外基地免疫轴心空袭")
	expect.call(float(Rules.RAIL_CAPACITY.soviet) == 4.0, "06 苏军铁路运力 4")
	expect.call(float(Rules.RAIL_CAPACITY.axis) == 5.0, "06 轴心铁路运力 5")
	expect.call((Rules.RAIL_GAUGE.wrong as Array).size() == 3, "06 三枚 Wrong Gauge")
	var raw := FileAccess.get_file_as_string("res://../scenarios/06-rumanian-finish/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "06 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "06 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "panels", "06 清单 play-area 为分图")
		expect.call((manifest.playArea.get("panels", []) as Array) == ["C"], "06 清单只声明 C 图")
		expect.call((manifest.provides as Array).has("reinforcements"), "06 清单提供增援")
