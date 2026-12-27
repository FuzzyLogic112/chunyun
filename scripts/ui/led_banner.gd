class_name LedBanner
extends Control
## 车站广播 LED 屏：黑底琥珀色点阵字。短消息居中停留，长消息从右往左滚动；空闲时滚动标语。

const T = preload("res://scripts/ui/ui_theme.gd")
const FONT_SIZE := 18
const SCROLL_SPEED := 120.0
## 空闲时滚动的标语，按时代换
const IDLE_BY_ERA := {
	1: [
		"旅客同志们：春运期间请看管好随身物品，祝您一路平安",
		"欢度春节 · 平安回家 · 请到正规窗口排队购票",
		"请勿轻信站外倒票人员，凭票有序进站候车",
	],
	2: [
		"新候车楼投入使用，二楼候车请走自动扶梯，注意脚下安全",
		"老弱病残孕及怀抱婴儿的旅客请走绿色通道，优先进站上车",
		"严厉打击倒票团伙，发现黄牛请向车站派出所举报",
		"空调列车已开行，请勿在车厢内吸烟，祝您旅途愉快",
	],
	3: [
		"电话、网上订票的旅客请到自助取票机取票，人工窗口办理现场购票和退改签",
		"每天 8:00 放票，抢票高峰请耐心等待，切勿相信“加价抢票”",
		"北上旅客请在蓝色区域候车，南下旅客请在橙色区域候车，换乘旅客请看大屏",
		"车站免费无线网络已开通，祝您回家路上一路平安",
	],
}
var IDLE: Array:
	get: return IDLE_BY_ERA.get(GS.era(), IDLE_BY_ERA[1])

var queue: Array[String] = []
var text := ""
var x := 0.0
var hold := 0.0
var scrolling := false
var urgent := false
var idle_i := 0
var flash := 0.0
var _label_w := 92.0
var _need_start := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size = Vector2(200, 36)
	resized.connect(func():
		_label_w = 48.0 if size.x < 380 else 92.0
		_need_start = not text.is_empty())


func push(msg: String) -> void:
	# 新消息打断空闲标语；排队最多 3 条
	if not urgent:
		_start(msg, true)
		return
	queue.append(msg)
	while queue.size() > 3:
		queue.pop_front()


func _start(msg: String, is_urgent: bool) -> void:
	text = msg
	urgent = is_urgent
	if size.x < 120.0:
		_need_start = true
		return
	flash = 0.5 if is_urgent else 0.0
	var tw := _text_w()
	var area := size.x - _label_w - 16.0
	scrolling = tw > area
	# 长通知先停在句首，尤其是横屏小窗，不用等整行从右侧移入。
	x = 0.0 if scrolling else (area - tw) * 0.5
	hold = 4.5 if not scrolling else 0.0
	if scrolling and urgent:
		hold = 0.8


func _text_w() -> float:
	return T.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


func _process(delta: float) -> void:
	if size.x < 120.0:
		return
	if _need_start:
		_need_start = false
		_start(text, urgent)
	if text == "":
		_next()
	flash = maxf(0.0, flash - delta)
	if scrolling:
		if hold > 0.0:
			hold -= delta
		else:
			x -= SCROLL_SPEED * delta
		if x < -_text_w() - 20.0:
			_next()
	else:
		hold -= delta
		if hold <= 0.0:
			_next()
	queue_redraw()


func _next() -> void:
	if not queue.is_empty():
		_start(queue.pop_front(), true)
	else:
		var idle: Array = IDLE
		idle_i = (idle_i + 1) % idle.size()
		_start(idle[idle_i], false)
		scrolling = true
		x = size.x - _label_w - 16.0


func _draw() -> void:
	var w := size.x
	var h := size.y
	var frame := StyleBoxFlat.new()
	frame.bg_color = T.LED_BG
	frame.set_corner_radius_all(6)
	frame.border_color = Color("3a2a1f")
	frame.set_border_width_all(3)
	frame.shadow_color = T.SHADOW
	frame.shadow_size = 4
	frame.shadow_offset = Vector2(0, 2)
	draw_style_box(frame, Rect2(0, 0, w, h))
	# 左侧红色“车站广播”铭牌
	var tag := StyleBoxFlat.new()
	tag.bg_color = T.RED
	tag.corner_radius_top_left = 5
	tag.corner_radius_bottom_left = 5
	# 文字区（裁剪靠手工：超出部分被右侧边框盖住）
	var x0 := _label_w + 10.0
	var col := T.LED_TEXT if urgent else Color(T.LED_TEXT, 0.82)
	if flash > 0.0 and int(flash * 10.0) % 2 == 0:
		col = Color("ffe08a")
	var base_y := h * 0.5 + FONT_SIZE * 0.36
	var tx := x0 + x
	draw_string(T.bold(), Vector2(tx, base_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(col, 0.25))
	draw_string(T.bold(), Vector2(tx + 0.5, base_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, col)
	# 点阵网格，做出 LED 颗粒感
	var g := Color(T.LED_BG, 0.55)
	var gx := x0
	while gx < w:
		draw_line(Vector2(gx, 4), Vector2(gx, h - 4), g, 1.0)
		gx += 3.0
	var gy := 5.0
	while gy < h - 4:
		draw_line(Vector2(x0, gy), Vector2(w - 4, gy), g, 1.0)
		gy += 3.0
	# 盖住左侧溢出
	draw_style_box(tag, Rect2(3, 3, _label_w, h - 6))
	draw_string(T.bold(), Vector2(3, h * 0.5 + 6), "广播" if _label_w < 60 else "车站广播", HORIZONTAL_ALIGNMENT_CENTER, _label_w, 15, T.GOLD)
	draw_rect(Rect2(_label_w + 3, 3, 5, h - 6), T.LED_BG)
	draw_rect(Rect2(w - 4, 0, 4, h), Color("3a2a1f"))
