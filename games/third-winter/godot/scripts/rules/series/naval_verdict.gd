extends RefCounted

## OCS v4.3 18–19 海军／港口判定的结果形状，与 TypeScript NavalVerdict 同键：
## 通过 {ok:true, rule, blank}；拒绝 {ok:false, rule, reason, blank}。
## series 层只产生判定；to_result 供 match／作品层转成 Godot Result 后再写入状态。

const Result := preload("res://scripts/core/result.gd")


static func accept(rule := "", blank := "") -> Dictionary:
	return {"ok": true, "rule": rule, "blank": blank}


static func reject(rule: String, reason: String, blank := "") -> Dictionary:
	return {"ok": false, "rule": rule, "reason": reason, "blank": blank}


## 判定 → Godot Result：成功值保留 rule／blank；拒绝码统一加 naval: 前缀并保留留白。
static func to_result(verdict: Dictionary) -> Dictionary:
	if verdict.get("ok") == true:
		return Result.success({"rule": str(verdict.get("rule", "")),
			"blank": str(verdict.get("blank", ""))})
	var outcome := Result.failure("naval:" + str(verdict.get("rule", "")),
		str(verdict.get("reason", "")))
	outcome["blank"] = str(verdict.get("blank", ""))
	return outcome
