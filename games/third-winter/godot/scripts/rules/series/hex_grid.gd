extends RefCounted

## 与 src/import/hex-id.ts 同口径的蝎式格号与轴向格距。
## 空军的航程、巡逻区与返航选项都按印刷格距计算，因此单独抽成系列级工具。


## `scorpionHexId`：接受 `s14.3` 一类印刷格号，输出 `s14.03`；非法输入返回空串。
static func hex_id(source: String) -> String:
	var text := source.strip_edges()
	if text.length() < 3:
		return ""
	var head := text.substr(0, 1).to_lower()
	if head != "s":
		return ""
	var body := text.substr(1)
	var parts := body.split(".")
	if parts.size() != 2:
		return ""
	var column_text := parts[0]
	var row_text := parts[1]
	if not column_text.is_valid_int() or not row_text.is_valid_int():
		return ""
	if column_text.length() > 3 or row_text.length() > 2:
		return ""
	var column := int(column_text)
	var row := int(row_text)
	if column < 1 or row < 1 or row > 99:
		return ""
	return "s%d.%02d" % [column, row]


## 印刷格号的列值（苏军 Air Army 分区按列划分：2 集团军 ≤8 列，5 集团军 ≥9 列）。
static func column(hex: String) -> int:
	var normalized := hex_id(hex)
	if normalized == "":
		return -1
	return int(normalized.substr(1).split(".")[0])


## `scorpionHexDistance`：轴向坐标的立方格距。非法格号返回 999（与旧炮击层同口径）。
static func distance(from: String, to: String) -> int:
	var from_id := hex_id(from)
	var to_id := hex_id(to)
	if from_id == "" or to_id == "":
		return 999
	var from_parts := from_id.substr(1).split(".")
	var to_parts := to_id.substr(1).split(".")
	var from_col := int(from_parts[0])
	var from_row := int(from_parts[1])
	var to_col := int(to_parts[0])
	var to_row := int(to_parts[1])
	var aq := from_col
	var ar := from_row - int(floor(float(from_col - 1) / 2.0))
	var bq := to_col
	var br := to_row - int(floor(float(to_col - 1) / 2.0))
	var q := aq - bq
	var r := ar - br
	return maxi(maxi(absi(q), absi(r)), absi(q + r))
