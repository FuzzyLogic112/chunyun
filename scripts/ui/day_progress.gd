class_name DayProgress
extends Control
## 到除夕的进度条：铁轨一样的刻度，小火车往“除夕”灯笼开。

const T = preload("res://scripts/ui/ui_theme.gd")

var fraction := 0.0
var days_left := 14
var days := 15


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(120, 24)


func set_progress(f: float, left: int) -> void:
	f = clampf(f, 0.0, 1.0)
	if absf(f - fraction) > 0.0005 or left != days_left:
		fraction = f
		days_left = left
		queue_redraw()


func _draw() -> void:
	var f := T.font()
	var h := size.y
	var left_w := 40.0
	var right_w := 92.0
	var x0 := left_w
	var x1 := size.x - right_w
	var cy := h * 0.55
	draw_string(f, Vector2(0, cy + 5), "十五", HORIZONTAL_ALIGNMENT_LEFT, left_w, 13, T.CREAM_DARK)
	# 轨道
	var track := StyleBoxFlat.new()
	track.bg_color = T.GREEN_DARK
	track.set_corner_radius_all(5)
	track.border_color = Color(T.CREAM, 0.5)
	track.set_border_width_all(1)
	draw_style_box(track, Rect2(x0, cy - 5, x1 - x0, 10))
	var fill := StyleBoxFlat.new()
	fill.bg_color = T.RED
	fill.set_corner_radius_all(5)
	var fw := maxf(10.0, (x1 - x0) * fraction)
	draw_style_box(fill, Rect2(x0, cy - 5, fw, 10))
	draw_rect(Rect2(x0 + 3, cy - 4, fw - 6, 2), Color(1, 1, 1, 0.25))
	# 每天一个刻度（枕木）
	for d in range(1, days):
		var x := x0 + (x1 - x0) * float(d) / days
		draw_line(Vector2(x, cy - 3), Vector2(x, cy + 3), Color(T.CREAM, 0.35), 1.0)
	# 小火车
	var tx := x0 + (x1 - x0) * fraction
	var body := StyleBoxFlat.new()
	body.bg_color = T.GREEN_LIGHT
	body.set_corner_radius_all(3)
	body.border_color = T.CREAM
	body.set_border_width_all(1)
	draw_style_box(body, Rect2(tx - 11, cy - 9, 18, 12))
	draw_rect(Rect2(tx - 9, cy - 7, 4, 3), T.LAMP)
	draw_rect(Rect2(tx - 3, cy - 7, 4, 3), T.LAMP)
	draw_rect(Rect2(tx - 11, cy - 1, 18, 1.5), T.CREAM)
	draw_circle(Vector2(tx + 7, cy - 3), 1.6, T.GOLD)
	# 灯笼 + 除夕
	var lx := x1 + 12
	draw_line(Vector2(lx, cy - 11), Vector2(lx, cy - 7), T.GOLD_DARK, 1.0)
	draw_circle(Vector2(lx, cy), 7.0, T.RED)
	draw_rect(Rect2(lx - 3, cy - 8, 6, 2), T.GOLD_DARK)
	draw_rect(Rect2(lx - 3, cy + 6, 6, 2), T.GOLD_DARK)
	draw_line(Vector2(lx, cy + 8), Vector2(lx, cy + 12), T.GOLD, 1.0)
	var txt := "除夕" if days_left <= 0 else "除夕·%d天" % days_left
	draw_string(T.bold(), Vector2(lx + 11, cy + 5), txt, HORIZONTAL_ALIGNMENT_LEFT, right_w - 22, 13, T.GOLD)
