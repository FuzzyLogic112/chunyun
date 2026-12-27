class_name CalendarCard
extends Control
## 手撕日历：红色月份头 + 大号日子 + 时钟。换日时旧的一页翻落。

const T = preload("res://scripts/ui/ui_theme.gd")

var month := "腊月"
var day := "十五"
var note := ""
var clock := "06:00"
var year := 1
var _old_day := ""
var _old_note := ""
var _tear := 1.0      # 0..1 翻页动画进度


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_day(day_name: String, clock_text: String, y: int) -> void:
	var m := "腊月"
	var d := day_name
	var n := ""
	if d.begins_with("腊月"):
		d = d.substr(2)
	if d.contains("·"):
		var parts := d.split("·")
		d = parts[0]
		n = parts[1]
	if d == "除夕":
		n = "团圆夜"
	if d != day and day != "":
		_old_day = day
		_old_note = note
		_tear = 0.0
	month = m
	day = d
	note = n
	clock = clock_text
	year = y
	queue_redraw()


func _process(delta: float) -> void:
	if _tear < 1.0:
		_tear = minf(1.0, _tear + delta * 1.4)
		queue_redraw()


func _page(r: Rect2, d: String, n: String, alpha := 1.0) -> void:
	var f := T.bold()
	var paper := Color(T.PAPER, alpha)
	draw_rect(r, paper)
	var big := 34 if d.length() <= 2 else 28
	var col := T.RED if (d == "除夕" or n != "") else T.INK
	draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.52 + big * 0.35), d, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, big, Color(col, alpha))
	if n != "":
		draw_string(T.font(), Vector2(r.position.x, r.end.y - 6), n, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color(T.RED_DARK, alpha))


func _draw() -> void:
	var w := size.x
	var h := size.y
	var head_h := 26.0
	var foot_h := 20.0
	# 阴影 + 纸叠
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0.3)
	shadow.set_corner_radius_all(8)
	draw_style_box(shadow, Rect2(2, 4, w, h))
	var body := StyleBoxFlat.new()
	body.bg_color = T.CREAM_DARK
	body.set_corner_radius_all(8)
	body.anti_aliasing = true
	draw_style_box(body, Rect2(0, 2, w, h - 2))
	# 红头
	var head := StyleBoxFlat.new()
	head.bg_color = T.RED
	head.corner_radius_top_left = 8
	head.corner_radius_top_right = 8
	head.anti_aliasing = true
	draw_style_box(head, Rect2(0, 0, w, head_h))
	draw_string(T.bold(), Vector2(0, 19), month, HORIZONTAL_ALIGNMENT_CENTER, w, 15, T.GOLD)
	# 订书环
	for x in [w * 0.28, w * 0.72]:
		draw_circle(Vector2(x, 3), 3.5, T.INK)
		draw_circle(Vector2(x, 3), 2.0, T.CONCRETE)
	var page := Rect2(2, head_h, w - 4, h - head_h - foot_h - 2)
	_page(page, day, note)
	# 撕下的旧页翻落
	if _tear < 1.0 and _old_day != "":
		var k := _tear
		var off := Vector2(k * 30.0, k * k * 60.0)
		draw_set_transform(page.position + Vector2(0, 0) + off, k * 0.6, Vector2.ONE)
		_page(Rect2(Vector2.ZERO, page.size), _old_day, _old_note, 1.0 - k)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 撕口锯齿
	var zz := PackedVector2Array()
	var y0 := head_h
	var n := int(w / 6.0)
	for i in n + 1:
		zz.append(Vector2(i * w / n, y0 + (2.0 if i % 2 == 0 else 0.0)))
	draw_polyline(zz, T.RED_DARK, 1.2)
	# 底部时钟条
	draw_rect(Rect2(2, h - foot_h - 2, w - 4, foot_h), T.GREEN_DARK)
	draw_string(T.bold(), Vector2(0, h - 7), "第%d年 %s" % [year, clock], HORIZONTAL_ALIGNMENT_CENTER, w, 12, T.CREAM)
