extends RefCounted

## OCS v4.3 §13 留白清单的 GDScript 登记处，与 packages/series/src/naval/blanks.ts
## 的 NAVAL_BLANKS 同键、同说明。原文没有写明、且无法从中立结构唯一推出的条目在此显式登记；
## 判定函数以 blank 字段返回对应 id，供专规／剧本注入或用户裁定。

const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")

const NAVAL_BLANKS := {
	"sea-hex-definitions": "18.1c：全海域格／沿海格无定义，只有河口有说明",
	"ship-zoc": "18/4.5a：舰船是否受敌方 ZOC 影响，OCS 18 未提",
	"naval-facility-turn-limit": "18.3a-B：舰炮对设施是否同样受每回合一次限制未明说",
	"naval-ground-spotter": "18.3b：舰炮对地是否豁免 OCS 10.0b 的观察员 -3 列未提",
	"coastal-artillery-print": "18.3g：岸防火炮的印值与「岸防」类别未在通规定义",
	"ship-aa-stacking": "18.3f：同格多舰 AA 如何叠加未说明",
	"torpedo-vs-landingcraft": "18.3e 与 18.3c-D：鱼雷机能否打登陆艇未逐字说明",
	"alt-table": "18.5f：ALT 表值与 DRM 不在正文语料，需 OCS Charts v4.3 原件",
	"alt-hardest-terrain": "18.5f-A：「最难地形」排序未给",
	"dukw-ma-rounding": "18.4e：DUKW 形态切换的 MA 取整未说明",
	"lst-port-capture": "18.4f-B 与 9.14h：LST 港口被进入是摧毁还是夺取未明说",
	"beach-assault-advance": "18.6：滩头突击成功后是否必须推进未逐字说明",
	"beach-assault-defender-alt-loss": "18.6b：防御方改选 ALT 后攻击方损失如何处理未说明",
	"blockade": "19.0a/19.0f-F：通规无独立封港条款",
	"ttw-port-sources": "19.0e：TTW 专规未指定哪些港口是补给源",
	"port-capacity-side": "19.0a：港口容量按方还是共用、SP/T 单位与取整细则",
	"port-capture-reset": "9.14h：港口夺取后容量／命中／补给源资格是否重置未说",
	"port-source-restore": "19.0e：容量恢复后补给源资格是否恢复未说",
	"port-ratio-ocr": "19.0b：港口降容百分比为 OCR 文本，需 Charts 原件核对",
	"carrier-damage-capacity": "18.2：受损航母容量是否下降未提",
	"carrier-in-port": "18.1c：航母能否进入港口／河口未列",
	"sealift-interception": "19.0f：海运途中是否可被拦截，通规无条款",
}


static func blank_verdict(blank_id: String, rule: String) -> Dictionary:
	return Verdict.reject(rule, str(NAVAL_BLANKS.get(blank_id, "")), blank_id)
