extends RefCounted

## OCS v4.3 §13.2f; packages/series/src/ground-logistics.ts.
static func transport_handling_cost(printed_allowance: float) -> int:
	return int(floor(printed_allowance / 10.0 + 0.5))


## JSON command boundary: a positive whole token count, within exact interoperable integer range.
static func whole_tokens(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) >= 1.0 and float(value) <= 9007199254740991.0 and floor(float(value)) == float(value)
