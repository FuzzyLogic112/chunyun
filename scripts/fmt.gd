class_name Fmt
extends RefCounted
## 数字显示：中文习惯用 万 / 亿；更大的数交给复用的 NumberFormatter（idle-number-kit-lite, MIT）。

static func num(v: float) -> String:
	var a := absf(v)
	var s := "-" if v < 0 else ""
	if a < 10000.0:
		return s + str(int(floor(a)))
	if a < 1e8:
		return s + _trim(a / 1e4) + "万"
	if a < 1e12:
		return s + _trim(a / 1e8) + "亿"
	return NumberFormatter.format(BigNumber.from_float(v), NumberFormatter.Style.SHORT, 2)


static func _trim(x: float) -> String:
	var t := String.num(x, 2 if x < 10.0 else 1)
	if t.contains("."):
		t = t.rstrip("0").rstrip(".")
	return t
