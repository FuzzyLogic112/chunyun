class_name TicketCard
extends PanelContainer
## 返乡故事卡：做成老式“硬板火车票”的样子（米粉色卡纸、底纹、红色票号、检票剪口）。

const T = preload("res://scripts/ui/ui_theme.gd")
const DESTS := ["回家", "老家", "团圆", "故乡"]
const PAPER_TONES := [Color("efd5bd"), Color("d9e6cf"), Color("e7dcc0")]

var story := ""
var tone := Color("efd5bd")
var car_no := 1 + randi() % 12
var seat_no := 1 + randi() % 118


static func make(text: String, idx: int) -> TicketCard:
	var c := TicketCard.new()
	c.story = text
	c.tone = PAPER_TONES[idx % PAPER_TONES.size()]
	return c


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var bg := _Bg.new()
	bg.card = self
	add_child(bg)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_right", 66)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	m.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var route := Label.new()
	route.text = "县城站  →  %s" % DESTS[randi() % DESTS.size()]
	route.add_theme_font_override("font", T.bold())
	route.add_theme_font_size_override("font_size", 17)
	route.add_theme_color_override("font_color", T.INK)
	route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(route)
	var no := Label.new()
	no.text = "No.%07d" % (randi() % 9999999)
	no.add_theme_font_size_override("font_size", 13)
	no.add_theme_color_override("font_color", T.RED)
	top.add_child(no)
	var body := Label.new()
	body.text = story
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 15)
	body.add_theme_color_override("font_color", Color("3b2c20"))
	body.custom_minimum_size = Vector2(240, 0)
	v.add_child(body)
	var foot := Label.new()
	foot.text = "硬座 · 普快 · 限乘当日当次车"
	foot.add_theme_font_size_override("font_size", 12)
	foot.add_theme_color_override("font_color", T.INK_SOFT)
	v.add_child(foot)


class _Bg extends Control:
	var card: TicketCard

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var sh := StyleBoxFlat.new()
		sh.bg_color = Color(0, 0, 0, 0.35)
		sh.set_corner_radius_all(6)
		draw_style_box(sh, Rect2(3, 4, w, h))
		var s := StyleBoxFlat.new()
		s.bg_color = card.tone
		s.set_corner_radius_all(6)
		s.border_color = card.tone.darkened(0.25)
		s.set_border_width_all(1)
		s.anti_aliasing = true
		draw_style_box(s, Rect2(0, 0, w, h))
		# 底纹：细波浪线
		var line_c := Color(card.tone.darkened(0.12), 0.55)
		var yy := 8.0
		while yy < h - 4:
			var pts := PackedVector2Array()
			var xx := 4.0
			while xx < w - 4:
				pts.append(Vector2(xx, yy + sin(xx * 0.09 + yy) * 1.6))
				xx += 8.0
			draw_polyline(pts, line_c, 1.0)
			yy += 7.0
		# 左侧红色竖条（票种色带）
		draw_rect(Rect2(0, 6, 8, h - 12), Color(T.RED, 0.85))
		# 检票剪口（上边缘一个半圆缺口）
		draw_circle(Vector2(w - 34, 0), 6.0, T.RED_DEEP)
		# 票根：车厢号 / 座号
		var f := UITheme.bold()
		draw_string(f, Vector2(w - 52, h * 0.5 - 4), "%02d车" % card.car_no, HORIZONTAL_ALIGNMENT_CENTER, 48, 15, T.INK)
		draw_string(UITheme.font(), Vector2(w - 52, h * 0.5 + 16), "%03d号" % card.seat_no, HORIZONTAL_ALIGNMENT_CENTER, 48, 13, T.INK_SOFT)
		# 打孔虚线
		var x := w - 56.0
		var y := 10.0
		while y < h - 8:
			draw_circle(Vector2(x, y), 1.1, Color(card.tone.darkened(0.3), 0.7))
			y += 6.0
