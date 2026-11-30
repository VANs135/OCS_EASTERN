extends RefCounted

## 剧本 07「胡贝口袋」作品层：开局包、初设收口、首回合冻结、全程进攻方面军与无随机事件。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Rules := preload("res://works/third-winter/scenarios/07-hubes-pocket/hube_rules.gd")

const PACK := "../../../dist/godot/07-opening-data.json"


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
	expect.call(ok, "07 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "07-hubes-pocket", "07 包标识")
	expect.call((data.get("hexIds", []) as Array).size() == 2232, "07 包覆盖 A 图 2232 格")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 281, "07 导出 281 枚地面算子")
	expect.call((data.opening.get("pieces", []) as Array).is_empty(), "07 无在盘飞机")
	expect.call((data.opening.get("pool", []) as Array).size() == 31, "07 保留 31 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 15, "07 机场标记 15 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 1, "07 工事标记 1 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 6, "07 铁路端点 6 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 66, "07 盘面补给点共 66 SP")
	expect.call(int(data.opening.get("turns", 0)) == 8, "07 回合数 8")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "freeze", "07 首回合冻结")
	expect.call(str(data.opening.get("weather", {}).get("flight", "")) == "limited", "07 首回合有限飞行")
	expect.call(str(data.opening.get("first", "")) == "soviet", "07 苏军先手")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 2, "07 两个苏军方面军")
	expect.call(int(campaign.fronts[0].get("front", 0)) == 1, "07 第 1 方面军在场")
	expect.call(bool(campaign.fronts[0].get("alwaysOffensive", false)), "07 第 1 方面军全程进攻")
	expect.call(int(campaign.fronts[1].get("front", 0)) == 2, "07 第 2 方面军在场")
	expect.call(bool(campaign.fronts[1].get("alwaysOffensive", false)), "07 第 2 方面军全程进攻")
	expect.call((campaign.get("barrageMarkers", []) as Array).is_empty(), "07 不使用炮兵弹幕标记")
	expect.call(int(campaign.get("vp", {}).get("start", -1)) == 0, "07 不以 VP 开局")
	var scenario: Dictionary = data.view.scenario
	expect.call(str(scenario.get("first", "")) == "soviet", "07 视图声明苏军先手")
	expect.call(bool(scenario.get("randomEvents", true)) == false, "07 视图声明不用随机事件")
	expect.call(bool(scenario.get("firstTurnSkips", {}).get("supply", false)), "07 首回合不收 SP")
	expect.call(bool(scenario.get("noReplacements", false)), "07 视图声明无补员")
	expect.call(bool(scenario.get("noRvGK", false)), "07 视图声明无 RVGK")
	expect.call(bool(scenario.get("noRailCap", false)), "07 视图声明无铁路运力")
	expect.call(int(scenario.get("movementBounds", {}).get("northOfRow", 0)) == 25, "07 禁止进入 xx.25 以北")
	expect.call((scenario.get("movementBounds", {}).get("dnestr", []) as Array).size() == 2, "07 登记 Dnestr 南界")
	expect.call(int(scenario.get("victory", {}).get("startQualifyingUnits", 0)) == 76, "07 胜利基线 76 个合格单位")
	expect.call((scenario.get("fortresses", []) as Array) == ["A14.22"], "07 仅 Tarnopol 要塞")
	expect.call((scenario.get("offMapAir", {}).get("hexes", []) as Array).size() == 2, "07 两个地图外空军基地")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 27.0)
	expect.call(opened.ok, "07 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "07 开局停在初设")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "07 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "07 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "07 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "07 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "freeze", "07 首回合地面冻结")
	expect.call(str(state.weather.get("flight", "")) == "limited", "07 首回合有限飞行")
	expect.call(str(state.cursor.get("phase", "")) == "aircraft-refit", "07 无随机事件直接进入整备")
	expect.call(int(state.get("totalTurns", 0)) == 8, "07 状态机回合上限 8")
	expect.call(str(state.when.get("scenarioId", "")) == "07-hubes-pocket", "07 状态机场景号")
	expect.call(DnieperCampaign.first_turn_skip(data, {"turn": 1}, "supply"), "07 首回合跳过补给表")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "07-hubes-pocket", "07 专规模块场景号")
	expect.call(int(Rules.TURNS) == 8, "07 专规 8 回合")
	expect.call(str(Rules.FIRST) == "soviet", "07 专规苏军先手")
	expect.call(str(Rules.FIRST_TURN_WEATHER.ground) == "freeze", "07 专规首回合冻结")
	expect.call(bool(Rules.BARRAGE) == false, "07 专规无弹幕")
	expect.call(bool(Rules.RANDOM_EVENTS) == false, "07 专规不用随机事件")
	expect.call((Rules.POSTURES as Array).size() == 2, "07 专规两个方面军")
	expect.call(bool(Rules.POSTURES[0].alwaysOffensive), "07 专规第 1 方面军全程进攻")
	expect.call(bool(Rules.POSTURES[1].alwaysOffensive), "07 专规第 2 方面军全程进攻")
	expect.call(int(Rules.MOVEMENT_BOUNDS.northOfRow) == 25, "07 专规北界 xx.25")
	expect.call((Rules.MOVEMENT_BOUNDS.dnestr as Array).size() == 2, "07 专规 Dnestr 南界")
	expect.call(int(Rules.VICTORY.startQualifyingUnits) == 76, "07 专规胜利基线 76")
	expect.call(int(Rules.VICTORY.perUnits) == 4, "07 专规每 4 单位 1 VP")
	expect.call(int(Rules.VICTORY.major) == 10, "07 专规大胜 10 VP")
	expect.call(int(Rules.VICTORY.tarnopolPoints) == 3, "07 专规 Tarnopol +3")
	expect.call(bool(Rules.NO_RAIL_CAP), "07 专规无铁路运力")
	expect.call(bool(Rules.NO_REPLACEMENTS), "07 专规无补员")
	expect.call(bool(Rules.NO_RVGK), "07 专规无 RVGK")
	expect.call(int(Rules.SUPPLY_AWARDS.sovietSPPerTurn) == 6, "07 苏军每回合 6 SP")
	expect.call(int(Rules.SUPPLY_AWARDS.axisSPPerTurn) == 9, "07 轴心每回合 9 SP")
	expect.call(int(Rules.FRONT_BOUNDARIES.multiUnitFormationsPerFront) == 8, "07 每方面军 8 个多单位编制")
	expect.call((Rules.OFF_MAP_AIR.hexes as Array).size() == 2, "07 两个地图外空军基地")
	expect.call(bool(Rules.OFF_MAP_AIR.luftflotte4Immobile), "07 Luftflotte 4 不得移动")
	var raw := FileAccess.get_file_as_string("res://../scenarios/07-hubes-pocket/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "07 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "07 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "panels", "07 清单 play-area 为分图")
		expect.call((manifest.playArea.get("panels", []) as Array) == ["A"], "07 清单只声明 A 图")
		expect.call((manifest.provides as Array).has("reinforcements"), "07 清单提供增援")
