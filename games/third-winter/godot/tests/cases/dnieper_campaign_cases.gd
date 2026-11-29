extends RefCounted

## 剧本 01 首回合预回合原生用例：1.4b 天气、1.9 随机事件、光标推进与拒绝原子性。
## 对照 TS scenario-01-first-turn-flow.test.mjs 的前两步（seed 2 无事件）。
## 飞机整备之后仍未迁移，本模块只验预回合边界。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_weather(expect)
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 预回合数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_no_event(expect, data)
	_check_event(expect, data)


static func _check_weather(expect: Callable) -> void:
	var never := func(_check: String) -> int: return 1
	var prescribed := CampaignWeather.resolve({"month": 9, "day": 26}, CampaignWeather.initial_history(),
		never, {"ground": "dry", "flight": "normal"})
	expect.call(prescribed.get("ok") == true and prescribed.weather.ground == "dry"
		and prescribed.weather.flight == "normal", "9/26 按剧本值 dry/normal，不掷骰")

	var dry := _resolve([1, 1, 1], {"month": 10, "day": 15})
	expect.call(dry.get("ok") == true and dry.weather.ground == "dry"
		and dry.weather.flight == "normal", "10/15 地骰 1、飞骰 2 为 dry/normal")
	var mud := _resolve([4, 4, 4], {"month": 10, "day": 15})
	expect.call(mud.weather.ground == "mud" and mud.weather.flight == "limited",
		"10/15 地骰 4、飞骰 8 为 mud/limited")
	var freeze := _resolve([5, 5, 5], {"month": 11, "day": 15})
	expect.call(freeze.weather.ground == "freeze" and freeze.weather.flight == "none",
		"11/15 地骰 5、飞骰 10 为 freeze/none")
	var thaw_state := {"calls": 0}
	var thaw := CampaignWeather.resolve({"month": 10, "day": 15}, CampaignWeather.initial_history(),
		func(_check: String) -> int:
			thaw_state.calls += 1
			return 7)
	expect.call(thaw.get("ok") == true and thaw.weather.ground == "thaw"
		and thaw.weather.flight == "none" and thaw_state.calls == 3,
		"融雪仍掷两枚飞行骰，但结果固定 none")

	var april_previous := CampaignWeather.initial_history()
	april_previous.aprilMudRun = 2
	var april := CampaignWeather.resolve({"month": 4, "day": 10}, april_previous,
		func(_check: String) -> int: return 3)
	expect.call(april.get("ok") == true and april.endGame == true
		and april.weather.ground == "mud" and april.weather.flight == null
		and april.state.aprilMudRun == 3, "四月第三次泥泞触发终局")

	var thaw_previous := CampaignWeather.initial_history()
	thaw_previous.iceNextTurn = true
	thaw_previous.thawRun = 2
	var missing := CampaignWeather.resolve({"month": 10, "day": 15}, thaw_previous,
		func(_check: String) -> int: return 7)
	expect.call(missing.get("ok") == false and missing.get("reason") == "thaw-timing-required",
		"第三次融雪必须给出发生时机")
	var during := CampaignWeather.resolve({"month": 10, "day": 15}, thaw_previous,
		func(_check: String) -> int: return 7, {}, "during-third-turn")
	expect.call(during.get("ok") == true and during.state.ice == false,
		"融雪发生在第三回合时当回合解除冰面")


static func _resolve(sequence: Array, date: Dictionary) -> Dictionary:
	var cursor := {"index": 0}
	return CampaignWeather.resolve(date, CampaignWeather.initial_history(),
		func(_check: String) -> int:
			var value: int = sequence[cursor.index]
			cursor.index += 1
			return value)


static func _check_no_event(expect: Callable, data: Dictionary) -> void:
	var opened := LocalSession.open(data, 2.0)
	expect.call(opened.ok, opened.get("errorMessage", "01 预回合会话可开局"))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var view: Dictionary = session.view()
	expect.call(str(view.get("phaseId", "")) == "pre-turn/weather", "开局停在预回合天气")
	expect.call((view.get("actions", []) as Array).size() == 1, "天气步骤给一个入口")

	var weather: Dictionary = session.dispatch({"kind": "apply",
		"key": str(view.actions[0].get("key", ""))})
	expect.call(weather.ok, weather.get("errorMessage", "天气命令可提交"))
	if not weather.ok:
		return
	view = session.view()
	var state: Dictionary = session.state()
	expect.call(str(view.get("phaseId", "")) == "pre-turn/random-event", "天气后进入随机事件")
	expect.call(str(state.weather.ground) == "dry" and str(state.weather.flight) == "normal",
		"首回合天气按初设 dry/normal")
	expect.call(int(state.rng.drawCount) == 0, "剧本天气不消耗骰")
	expect.call((state.preTurnRolls as Array).is_empty(), "天气步骤不写掷骰记录")

	var stale: Dictionary = DnieperCampaign.submit(session.record(), "soviet",
		{"id": "stale", "expectedRevision": 99, "action": {"type": "roll-campaign-event"}})
	expect.call(not stale.ok and str(stale.get("errorCode", "")) == "stale_revision",
		"过期修订被拒绝")

	var event: Dictionary = session.dispatch({"kind": "apply",
		"key": str(view.actions[0].get("key", ""))})
	expect.call(event.ok, event.get("errorMessage", "事件命令可提交"))
	if not event.ok:
		return
	view = session.view()
	state = session.state()
	expect.call(str(view.get("phaseId", "")) == "aircraft-refit", "无事件后进入飞机整备")
	expect.call(state.cursor == {"first": "soviet", "phasing": "soviet", "phase": "aircraft-refit"},
		"seed 2 事件骰为 6，首位为苏军")
	expect.call((view.get("actions", []) as Array).size() == 1, "飞机整备给一个结束入口")
	expect.call(int(state.rng.drawCount) == 1, "无事件只消耗分类骰")
	expect.call((state.preTurnRolls as Array).size() == 1
		and state.preTurnRolls[0].dice.faces == [6], "记录事件分类骰面 6")
	expect.call(int(session.revision()) == 2, "天气与事件各推进一次修订")
	var before_refit: Dictionary = session.record().duplicate(true)

	var wrong_side: Dictionary = DnieperCampaign.submit(before_refit, "axis",
		{"id": "axis-refit", "expectedRevision": 2, "action": {"type": "complete-campaign-refit"}})
	expect.call(not wrong_side.ok and str(wrong_side.get("errorCode", "")) == "campaign_refit_wrong_side",
		"非行动方不能结束飞机整备")

	var refit: Dictionary = session.dispatch({"kind": "apply",
		"key": str(view.actions[0].get("key", ""))})
	expect.call(refit.ok, refit.get("errorMessage", "飞机整备可以结束"))
	if not refit.ok:
		return
	view = session.view()
	state = session.state()
	expect.call(state.cursor.phase == "reinforcement" and state.reinforcement.stage == "opening",
		"整备结束后进入增援开局")
	expect.call(str(view.get("phaseId", "")) == "reinforcement", "视图进入增援阶段")
	expect.call((view.get("actions", []) as Array).size() == 1, "增援开局给一个结束入口")
	expect.call(int(session.revision()) == 3, "整备结束推进第三次修订")
	var before_opening: Dictionary = session.record().duplicate(true)
	var wrong_opening: Dictionary = DnieperCampaign.submit(before_opening, "axis",
		{"id": "axis-opening", "expectedRevision": 3,
			"action": {"type": "complete-campaign-reinforcement-opening"}})
	expect.call(not wrong_opening.ok
		and str(wrong_opening.get("errorCode", "")) == "campaign_reinforcement_wrong_side",
		"非行动方不能关闭增援开局")

	var opening: Dictionary = session.dispatch({"kind": "apply",
		"key": str(view.actions[0].get("key", ""))})
	expect.call(opening.ok, opening.get("errorMessage", "增援开局可以关闭"))
	if not opening.ok:
		return
	view = session.view()
	state = session.state()
	expect.call(state.reinforcement.stage == "ordinary"
		and state.reinforcement.window.segment == "scheduled",
		"关闭开局后进入常规增援日程段")
	expect.call((view.get("actions", []) as Array).is_empty(), "日程段尚未迁移，不给操作")
	expect.call(int(session.revision()) == 4, "增援开局推进第四次修订")
	var repeat: Dictionary = DnieperCampaign.submit(session.record(), "soviet",
		{"id": "repeat-opening", "expectedRevision": 4,
			"action": {"type": "complete-campaign-reinforcement-opening"}})
	expect.call(not repeat.ok and str(repeat.get("errorCode", "")) == "campaign_reinforcement_opening_closed",
		"增援开局不能重复关闭")

	var late: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(not late.ok and str(late.get("errorCode", "")) == "campaign_action_unavailable",
		"增援阶段天气命令不可用")


static func _check_event(expect: Callable, data: Dictionary) -> void:
	var opened := LocalSession.open(data, 3.0)
	expect.call(opened.ok, opened.get("errorMessage", "seed 3 可开局"))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var view: Dictionary = session.view()
	var weather: Dictionary = session.dispatch({"kind": "apply",
		"key": str(view.actions[0].get("key", ""))})
	expect.call(weather.ok, weather.get("errorMessage", "seed 3 天气可提交"))
	view = session.view()
	var event: Dictionary = session.dispatch({"kind": "apply",
		"key": str(view.actions[0].get("key", ""))})
	expect.call(event.ok, event.get("errorMessage", "seed 3 事件可提交"))
	if not event.ok:
		return
	var state: Dictionary = session.state()
	expect.call(state.cursor.get("event", {}).get("table") == "rare"
		and int(state.cursor.get("event", {}).get("code", 0)) == 43,
		"seed 3 抽出 rare-43")
	expect.call(int(state.rng.drawCount) == 3, "事件分类 + 两位代码共消耗三骰")
	expect.call((state.preTurnRolls as Array).size() == 2
		and state.preTurnRolls[0].check == "event-category"
		and state.preTurnRolls[1].dice.faces == [4, 3],
		"两次同类代码骰合并成一条记录")
	view = session.view()
	expect.call(str(view.get("phaseId", "")) == "pre-turn/random-event",
		"抽到事件后停在预回合")
	expect.call((view.get("actions", []) as Array).is_empty(), "事件效果未迁移，不给后续操作")
