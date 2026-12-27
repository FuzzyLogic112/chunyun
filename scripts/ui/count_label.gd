class_name CountLabel
extends Label
## 会“滚动”的数字：显示值平滑追向目标值；目标跳变较大时弹一下（加钱变金色、扣钱变红）。

var target := 0.0
var shown := 0.0
var suffix := ""
var base_color := UITheme.INK
var _tw: Tween
var _initialized := false


func set_value(v: float) -> void:
	if not _initialized:
		_initialized = true
		target = v
		shown = v
		_update_text()
		return
	var jump := v - target
	target = v
	if absf(jump) >= maxf(5.0, absf(v) * 0.04):
		_bump(jump > 0.0)


func _ready() -> void:
	pivot_offset = size * 0.5
	resized.connect(func(): pivot_offset = size * 0.5)


func _process(delta: float) -> void:
	if shown != target:
		shown = lerpf(shown, target, 1.0 - exp(-9.0 * delta))
		if absf(shown - target) < 0.5:
			shown = target
		_update_text()


func _update_text() -> void:
	text = Fmt.num(roundf(shown)) + suffix


func _bump(up: bool) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	scale = Vector2(1.18, 1.18)
	_tw.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var flash := UITheme.GOLD_DARK if up else UITheme.RED
	add_theme_color_override("font_color", flash)
	_tw.tween_method(func(c: Color): add_theme_color_override("font_color", c), flash, base_color, 0.6)
