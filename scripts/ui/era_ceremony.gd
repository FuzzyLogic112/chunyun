class_name EraCeremony
extends Control
## 时代过场（v0.4）：车站翻新扫过 → 旧站牌掉下、新站牌落下 → 新列车进站 → 时代标题卡 → “新时代新机制”介绍页。
## 全程可“跳过”（直接到介绍页）。介绍页点“开始”后发出 finished。
## 新列车进站画在车站世界里（station_view 的 showcase），这里通过 train_cue 信号通知 main。

signal finished
signal train_cue      # 该让新车进站了（main 负责世界里的列车 + 汽笛 + 震屏）
signal sweep_cue      # 翻新扫过开始（施工音效）

const T = preload("res://scripts/ui/ui_theme.gd")

const SWEEP_T0 := 0.35
const SWEEP_T1 := 2.15
const SIGN_T0 := 2.0
const TRAIN_T := 2.5
const CARD_T := 4.3
const AUTO_INTRO_T := 7.2

var era := 2
var year := 4
var old_tex: Texture2D          # 翻新前的车站画面（屏幕截图里车站那一块）
var station_rect := Rect2()     # 车站在屏幕上的位置
var t := 0.0
var phase := "cine"             # cine / intro
var _train_sent := false
var _sweep_sent := false
var _sparks: Array = []         # [pos, vel, age]
var skip_btn: Button
var intro: PanelContainer
var vp := Vector2(720, 1280)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	skip_btn = Button.new()
	skip_btn.theme_type_variation = "GhostButton"
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.text = "跳过 ▸▸"
	skip_btn.custom_minimum_size = Vector2(110, 44)
	skip_btn.pressed.connect(func():
		Sfx.play("click")
		show_intro())
	add_child(skip_btn)


func play(new_era: int, new_year: int, old: Texture2D, srect: Rect2, viewport_size: Vector2) -> void:
	era = new_era
	year = new_year
	old_tex = old
	station_rect = srect
	vp = viewport_size
	t = 0.0
	phase = "cine"
	_train_sent = false
	_sweep_sent = false
	_sparks.clear()
	if intro:
		intro.queue_free()
		intro = null
	visible = true
	skip_btn.visible = true
	_place_skip()
	modulate.a = 1.0


func relayout(viewport_size: Vector2, srect: Rect2) -> void:
	vp = viewport_size
	station_rect = srect
	_place_skip()
	if intro:
		_place_intro()


func _place_skip() -> void:
	if skip_btn:
		skip_btn.position = Vector2(vp.x - 126, vp.y - 64)


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	if phase == "cine":
		if not _sweep_sent and t >= SWEEP_T0:
			_sweep_sent = true
			sweep_cue.emit()
		if not _train_sent and t >= TRAIN_T:
			_train_sent = true
			train_cue.emit()
		# 施工火花
		if t > SWEEP_T0 and t < SWEEP_T1:
			var x := _sweep_x()
			for k in 3:
				_sparks.append([Vector2(x, randf_range(station_rect.position.y, station_rect.end.y)),
					Vector2(randf_range(-160, 60), randf_range(-220, -40)), 0.0])
		for s in _sparks:
			s[2] += delta
			s[1] += Vector2(0, 520) * delta
			s[0] += s[1] * delta
		_sparks = _sparks.filter(func(s): return s[2] < 0.7)
		if t >= AUTO_INTRO_T:
			show_intro()
	queue_redraw()


func _sweep_x() -> float:
	var k := clampf((t - SWEEP_T0) / (SWEEP_T1 - SWEEP_T0), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return lerpf(station_rect.position.x - 30.0, station_rect.end.x + 30.0, k)


func _draw() -> void:
	if phase == "intro":
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.06, 0.04, 0.03, 0.82))
		return
	# 上下电影黑边
	var bar := clampf(t / 0.35, 0.0, 1.0) * vp.y * 0.07
	# 翻新前的旧车站：被扫过的部分露出新车站
	if old_tex and t < SWEEP_T1 + 0.1:
		var x := _sweep_x()
		var r := station_rect
		if x < r.end.x:
			var cut := clampf(x - r.position.x, 0.0, r.size.x)
			var src := Rect2(cut / r.size.x * old_tex.get_width(), 0, old_tex.get_width() * (1.0 - cut / r.size.x), old_tex.get_height())
			draw_texture_rect_region(old_tex, Rect2(r.position.x + cut, r.position.y, r.size.x - cut, r.size.y), src, Color(0.92, 0.9, 0.86))
	# 扫过的施工带：黄黑斜纹 + 脚手架
	if t > SWEEP_T0 and t < SWEEP_T1 + 0.05:
		var x2 := _sweep_x()
		var r2 := station_rect
		draw_rect(Rect2(x2 - 10, r2.position.y, 20, r2.size.y), Color("1b1b1b"))
		var y := r2.position.y
		while y < r2.end.y:
			draw_colored_polygon(PackedVector2Array([Vector2(x2 - 10, y), Vector2(x2 + 10, y + 12), Vector2(x2 + 10, y + 24), Vector2(x2 - 10, y + 12)]), T.GOLD)
			y += 24.0
		draw_rect(Rect2(x2 - 26, r2.position.y, 4, r2.size.y), Color("9aa0a6"))
		draw_rect(Rect2(x2 + 22, r2.position.y, 4, r2.size.y), Color("9aa0a6"))
		var yy := r2.position.y + 20
		while yy < r2.end.y:
			draw_line(Vector2(x2 - 24, yy), Vector2(x2 + 24, yy), Color("9aa0a6"), 2.0)
			yy += 60.0
		var glow := Color(1, 0.85, 0.4, 0.25)
		draw_rect(Rect2(x2 - 60, r2.position.y, 50, r2.size.y), glow)
	for s in _sparks:
		var a: float = 1.0 - s[2] / 0.7
		draw_circle(s[0], 2.4, Color(1, 0.85, 0.35, a))
	# 站牌更换
	if t > SIGN_T0 and t < CARD_T + 0.6:
		_draw_signs(t - SIGN_T0)
	# 字幕
	if t < CARD_T:
		var cap := "车站翻新中……" if t < SWEEP_T1 else ("换上新站牌" if t < TRAIN_T + 0.3 else "新车进站")
		_caption(Vector2(vp.x * 0.5, vp.y - bar - 34), cap, 22)
	if t >= CARD_T:
		_draw_title_card(t - CARD_T)
	draw_rect(Rect2(0, 0, vp.x, bar), Color.BLACK)
	draw_rect(Rect2(0, vp.y - bar, vp.x, bar), Color.BLACK)


func _caption(c: Vector2, s: String, sz: int) -> void:
	var f := T.bold()
	draw_string_outline(f, c - Vector2(300, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 600, sz, 6, Color(0, 0, 0, 0.8))
	draw_string(f, c - Vector2(300, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 600, sz, T.CREAM)


## 旧站牌掉下去（旋转），新站牌从上面落下来弹一下
func _draw_signs(k: float) -> void:
	var c := Vector2(vp.x * 0.5, station_rect.position.y + minf(140.0, station_rect.size.y * 0.16))
	var sc := clampf(station_rect.size.x / 720.0, 0.6, 1.4)
	# 旧
	if k < 1.3:
		var fall := k * k * 520.0
		draw_set_transform(c + Vector2(k * 40.0, fall), k * 1.1, Vector2(sc, sc))
		_sign(era - 1, 1.0 - clampf((k - 0.8) / 0.5, 0.0, 1.0))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 新
	if k > 0.45:
		var kk := clampf((k - 0.45) / 0.55, 0.0, 1.0)
		var y := lerpf(-260.0, 0.0, 1.0 - pow(1.0 - kk, 3.0))
		var bounce := sin(clampf((k - 1.0) / 0.4, 0.0, 1.0) * PI) * 10.0
		var fade := 1.0 - clampf((k - (CARD_T - SIGN_T0)) / 0.5, 0.0, 1.0)
		draw_set_transform(c + Vector2(0, y - bounce), 0.0, Vector2(sc, sc))
		_sign(era, fade)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 站牌：时代一白底蓝字搪瓷；时代二屋顶红字灯箱；时代三深灰 LED 条
func _sign(e: int, a: float) -> void:
	var f := T.bold()
	match e:
		1:
			_rbox(Rect2(-130, -34, 260, 68), Color("143e29", a), 4)
			_rbox(Rect2(-124, -28, 248, 56), Color(T.ENAMEL_WHITE, a), 4, Color(T.ENAMEL_BLUE, a), 4)
			draw_string(f, Vector2(-124, 10), "县 城 站", HORIZONTAL_ALIGNMENT_CENTER, 248, 32, Color(T.ENAMEL_BLUE, a))
		2:
			_rbox(Rect2(-150, -38, 300, 76), Color("e9e6df", a), 6, Color("9b9b9b", a), 3)
			draw_string(f, Vector2(-150, 16), "县城火车站", HORIZONTAL_ALIGNMENT_CENTER, 300, 40, Color(T.RED, a))
			draw_string(T.font(), Vector2(-150, 32), "XIANCHENG RAILWAY STATION", HORIZONTAL_ALIGNMENT_CENTER, 300, 10, Color(T.RED_DARK, a))
		_:
			_rbox(Rect2(-160, -36, 320, 72), Color("23272d", a), 8, Color("6d7480", a), 2)
			draw_string(f, Vector2(-160, 12), "县 城 站", HORIZONTAL_ALIGNMENT_CENTER, 210, 34, Color("f4f6f8", a))
			draw_rect(Rect2(52, -24, 2, 48), Color("6d7480", a))
			draw_string(f, Vector2(56, -2), "08:00", HORIZONTAL_ALIGNMENT_CENTER, 100, 22, Color("ffb52e", a))
			draw_string(T.font(), Vector2(56, 20), "XIANCHENG", HORIZONTAL_ALIGNMENT_CENTER, 100, 11, Color("9fc6ff", a))


func _rbox(r: Rect2, c: Color, rad: int, border := Color.TRANSPARENT, bw := 0) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(rad)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.anti_aliasing = true
	draw_style_box(s, r)


## 时代标题卡：“时代二” 大字 + 副标题 + 年份范围
func _draw_title_card(k: float) -> void:
	var a := clampf(k / 0.35, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.06, 0.03, 0.02, 0.55 * a))
	var pop := 1.0 + 0.25 * exp(-k * 7.0) * cos(k * 16.0)
	var w := minf(vp.x - 40.0, 620.0)
	var h := 300.0
	var c := vp * 0.5 + Vector2(0, -30)
	draw_set_transform(c, 0.0, Vector2(pop, pop) * a)
	_rbox(Rect2(-w * 0.5, -h * 0.5, w, h), Color(T.RED_DEEP, 0.96), 16, T.GOLD, 4)
	_rbox(Rect2(-w * 0.5 + 10, -h * 0.5 + 10, w - 20, h - 20), Color(0, 0, 0, 0), 12, Color(T.GOLD_DARK, 0.7), 2)
	var f := T.bold()
	draw_string(T.font(), Vector2(-w * 0.5, -h * 0.5 + 50), "第 %d 年 · 新时代" % year, HORIZONTAL_ALIGNMENT_CENTER, w, 20, T.CREAM)
	var title := "时代%s" % Balance.ERA_NUM[era]
	draw_string_outline(f, Vector2(-w * 0.5, -10), title, HORIZONTAL_ALIGNMENT_CENTER, w, 72, 10, T.RED_DARK)
	draw_string(f, Vector2(-w * 0.5, -10), title, HORIZONTAL_ALIGNMENT_CENTER, w, 72, T.GOLD)
	draw_string(f, Vector2(-w * 0.5, 50), "「%s」" % Balance.ERA_NAMES[era], HORIZONTAL_ALIGNMENT_CENTER, w, 40, T.CREAM)
	var y0 := Balance.era_first_year(era)
	draw_string(T.font(), Vector2(-w * 0.5, 100), "%s · 第 %d–%d 年" % [Balance.ERA_PERIOD[era], y0, y0 + Balance.YEARS_PER_ERA - 1], HORIZONTAL_ALIGNMENT_CENTER, w, 20, T.GOLD)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if k > 1.2:
		var b := 0.6 + 0.4 * sin(k * 5.0)
		_caption(Vector2(vp.x * 0.5, c.y + h * 0.5 + 40), "点任意处继续", 18)
		draw_circle(Vector2(vp.x * 0.5 + 92, c.y + h * 0.5 + 33), 4, Color(T.GOLD, b))


func _gui_input(event: InputEvent) -> void:
	if phase == "cine" and t > CARD_T + 0.8 and event is InputEventMouseButton and event.pressed:
		Sfx.play("click")
		show_intro()


# ---------- 新时代新机制 ----------
func show_intro() -> void:
	if phase == "intro":
		return
	phase = "intro"
	skip_btn.visible = false
	if not _train_sent:
		_train_sent = true
		train_cue.emit()
	intro = PanelContainer.new()
	intro.theme_type_variation = "StatsPanel"
	add_child(intro)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	intro.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(UIIcon.new("train", 46))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", -2)
	head.add_child(hv)
	var tl := Label.new()
	tl.theme_type_variation = "TitleLabel"
	tl.text = "新时代 · 新机制"
	hv.add_child(tl)
	var sub := Label.new()
	sub.theme_type_variation = "CaptionLabel"
	sub.text = "时代%s「%s」· %s · 第 %d–%d 年" % [Balance.ERA_NUM[era], Balance.ERA_NAMES[era], Balance.ERA_PERIOD[era], Balance.era_first_year(era), Balance.era_first_year(era) + 2]
	hv.add_child(sub)
	v.add_child(HSeparator.new())
	for m in GS.ERA_MECHANICS.get(era, []):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		v.add_child(row)
		var ic := UIIcon.new(str(m[0]), 40, true)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(ic)
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 0)
		rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rv)
		var nm := Label.new()
		nm.theme_type_variation = "H2Label"
		nm.add_theme_font_size_override("font_size", 17)
		nm.text = str(m[1])
		rv.add_child(nm)
		var d := Label.new()
		d.theme_type_variation = "CaptionLabel"
		d.add_theme_font_size_override("font_size", 14)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(420, 0)
		d.text = str(m[2])
		rv.add_child(d)
	v.add_child(HSeparator.new())
	var n_new := 0
	for u in GS.UPGRADES:
		if int(u.get("era", 1)) == era:
			n_new += 1
	var foot := Label.new()
	foot.theme_type_variation = "BodyLabel"
	foot.add_theme_color_override("font_color", T.RED_DARK)
	foot.add_theme_font_override("font", T.bold())
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size = Vector2(460, 0)
	foot.text = "解锁 %d 项新升级（升级面板里标“新”）· 翻新拨款 +¥%s · 老时代的升级照样保留" % [n_new, Fmt.num(Balance.ERA_BONUS[era])]
	v.add_child(foot)
	var go := Button.new()
	go.theme_type_variation = "BigButton"
	go.focus_mode = Control.FOCUS_NONE
	go.text = "开始第 %d 年春运" % year
	go.custom_minimum_size = Vector2(0, 58)
	go.pressed.connect(func():
		Sfx.play("click")
		visible = false
		finished.emit())
	v.add_child(go)
	_place_intro()
	queue_redraw()


func _place_intro() -> void:
	intro.reset_size()
	var sz := intro.get_combined_minimum_size()
	var k := minf(1.0, minf((vp.x - 24.0) / sz.x, (vp.y - 24.0) / sz.y))
	intro.scale = Vector2(k, k)
	intro.position = (vp - sz * k) * 0.5
