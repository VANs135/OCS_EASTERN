extends RefCounted

## OCS v4.3 §13.8b — 普通河流的架桥资格（作品/剧本中立）。
## 工程能力归属、架桥单位、Volga 级、渡口与跨河取费留在作品/专规层。


## 13.8b — 只有 minor/major 普通河流且没有印刷通道时，才需要由架桥/浮桥跨越。
## 已有道路/铁路通道、无河流格边与 Volga 级格边都不走普通架桥。
static func admits_bridge(barrier: String, routes: Array) -> bool:
	return (barrier == "minor" or barrier == "major") and routes.is_empty()
