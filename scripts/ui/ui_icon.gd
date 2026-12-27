class_name UIIcon
extends Control
## 代码绘制的小图标（32×32 坐标系，按控件尺寸缩放）。kind 见 _draw 里的 match。
## badge=true 时画一个搪瓷圆章底（升级卡片用）。

@export var kind := "money"
@export var badge := false
var badge_color := UITheme.GREEN
var dim := false

const T = preload("res://scripts/ui/ui_theme.gd")


func _init(k := "money", sz := 32.0, with_badge := false) -> void:
	kind = k
	badge = with_badge
	custom_minimum_size = Vector2(sz, sz)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_kind(k: String) -> void:
	kind = k
	queue_redraw()


func _p(x: float, y: float) -> Vector2:
	return Vector2(x, y)


func _poly(pts: Array, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array(pts), c)


func _rect(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c)


func _round(x: float, y: float, w: float, h: float, r: float, c: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(int(r))
	s.anti_aliasing = true
	draw_style_box(s, Rect2(x, y, w, h))


func _draw() -> void:
	var s := minf(size.x, size.y) / 32.0
	draw_set_transform(Vector2((size.x - 32.0 * s) * 0.5, (size.y - 32.0 * s) * 0.5), 0.0, Vector2(s, s))
	if badge:
		var bc := badge_color.darkened(0.0) if not dim else T.DISABLED_BG
		draw_circle(_p(16, 16), 15.5, bc.darkened(0.3))
		draw_circle(_p(16, 16), 14.0, bc)
		draw_arc(_p(16, 16), 12.5, 0, TAU, 32, Color(1, 1, 1, 0.25), 1.0)
		draw_set_transform(Vector2((size.x - 32.0 * s) * 0.5, (size.y - 32.0 * s) * 0.5) + Vector2(6, 6) * s, 0.0, Vector2(s, s) * 0.625)
	var fg := T.CREAM if badge else T.INK
	match kind:
		"money":
			draw_circle(_p(16, 16), 13, T.GOLD_DARK)
			draw_circle(_p(16, 16), 11, T.GOLD)
			draw_arc(_p(16, 16), 8.5, 0, TAU, 24, T.GOLD_DARK, 1.2)
			# ¥
			draw_line(_p(11.5, 9), _p(16, 15), T.RED_DARK, 2.2)
			draw_line(_p(20.5, 9), _p(16, 15), T.RED_DARK, 2.2)
			draw_line(_p(16, 15), _p(16, 23), T.RED_DARK, 2.2)
			draw_line(_p(12, 16), _p(20, 16), T.RED_DARK, 1.8)
			draw_line(_p(12, 19.5), _p(20, 19.5), T.RED_DARK, 1.8)
		"rep":
			# 锦旗
			draw_line(_p(6, 5), _p(26, 5), T.WOOD_DARK, 2.0)
			_poly([_p(8, 6), _p(24, 6), _p(24, 22), _p(16, 28), _p(8, 22)], T.RED)
			_poly([_p(10, 8), _p(22, 8), _p(22, 21), _p(16, 25.5), _p(10, 21)], T.RED_DARK)
			draw_string(UITheme.bold(), _p(9.5, 20), "赞", HORIZONTAL_ALIGNMENT_CENTER, 13, 12, T.GOLD)
			draw_line(_p(8, 6), _p(6, 12), T.GOLD, 1.5)
			draw_line(_p(24, 6), _p(26, 12), T.GOLD, 1.5)
		"home":
			_poly([_p(4, 15), _p(16, 5), _p(28, 15)], T.RED)
			_rect(7, 14, 18, 13, T.CREAM_DARK)
			_rect(7, 14, 18, 13, Color(0, 0, 0, 0))
			_rect(13.5, 18, 5, 9, T.WOOD)
			_rect(8.5, 17, 4, 4, T.LAMP)
			_rect(19.5, 17, 4, 4, T.LAMP)
			draw_rect(Rect2(7, 14, 18, 13), T.INK, false, 1.2)
			draw_polyline(PackedVector2Array([_p(3, 16), _p(16, 5), _p(29, 16)]), T.RED_DARK, 2.0)
		"gear":
			var c := T.CREAM
			for k in 8:
				var a := TAU * k / 8.0
				var d := Vector2(cos(a), sin(a))
				var pp := d.orthogonal()
				_poly([_p(16, 16) + d * 9 + pp * 2.6, _p(16, 16) + d * 13.5 + pp * 2.0, _p(16, 16) + d * 13.5 - pp * 2.0, _p(16, 16) + d * 9 - pp * 2.6], c)
			draw_circle(_p(16, 16), 9.5, c)
			draw_circle(_p(16, 16), 4.0, T.GREEN)
		"chev_d", "chev_u", "chev_l", "chev_r":
			var c2 := T.CREAM
			var pts := {"chev_d": [_p(8, 12), _p(16, 21), _p(24, 12)], "chev_u": [_p(8, 20), _p(16, 11), _p(24, 20)],
				"chev_l": [_p(20, 8), _p(11, 16), _p(20, 24)], "chev_r": [_p(12, 8), _p(21, 16), _p(12, 24)]}
			var pl: Array = pts[kind]
			draw_polyline(PackedVector2Array(pl), c2, 3.4, true)
		"speaker":
			var c3 := T.CREAM if not badge else T.CREAM
			_poly([_p(5, 12), _p(11, 12), _p(18, 6), _p(18, 26), _p(11, 20), _p(5, 20)], c3)
			draw_arc(_p(19, 16), 5.5, -0.9, 0.9, 10, c3, 2.0)
			draw_arc(_p(19, 16), 10.0, -0.9, 0.9, 12, c3, 2.0)
		"xiangqing":  # 乡情：红色中国结
			var cr := T.RED
			draw_line(_p(16, 2), _p(16, 7), T.GOLD, 1.6)
			_poly([_p(16, 6), _p(25, 15), _p(16, 24), _p(7, 15)], cr)
			_poly([_p(16, 9.5), _p(21.5, 15), _p(16, 20.5), _p(10.5, 15)], T.RED_DARK)
			draw_line(_p(11, 15), _p(21, 15), T.GOLD, 1.2)
			draw_line(_p(16, 10), _p(16, 20), T.GOLD, 1.2)
			draw_line(_p(14, 24), _p(12, 30), cr, 2.0)
			draw_line(_p(16, 24), _p(16, 31), cr, 2.0)
			draw_line(_p(18, 24), _p(20, 30), cr, 2.0)
		"windows":   # 售票窗口
			_rect(4, 6, 24, 6, fg)
			_rect(5, 12, 22, 15, fg if badge else T.WOOD)
			_round(10, 14, 12, 9, 4, T.ENAMEL_BLUE.lightened(0.5))
			_rect(8, 24, 16, 3, fg.darkened(0.2) if badge else T.WOOD_DARK)
			draw_string(UITheme.bold(), _p(4, 11.5), "售票", HORIZONTAL_ALIGNMENT_CENTER, 24, 6, T.RED if badge else T.GOLD)
		"clerk":     # 印章
			_round(11, 4, 10, 12, 3, fg)
			_rect(8, 16, 16, 5, fg)
			_round(6, 21, 20, 6, 2, T.RED)
			_rect(13, 2, 6, 3, fg)
		"gates":     # 三杆闸机
			_round(5, 8, 7, 19, 2, fg)
			_round(20, 8, 7, 19, 2, fg)
			draw_line(_p(12, 15), _p(20, 13), T.GOLD, 2.5)
			draw_line(_p(12, 15), _p(18, 20), T.GOLD, 2.5)
			draw_circle(_p(12, 15), 2.0, T.GOLD)
			_rect(6.5, 10, 4, 3, T.LAMP)
		"autogate":
			_round(5, 8, 7, 19, 2, fg)
			_round(20, 8, 7, 19, 2, fg)
			_poly([_p(17, 6), _p(12, 17), _p(16, 17), _p(14, 27), _p(21, 14), _p(17, 14), _p(19, 6)], T.GOLD)
		"hall":      # 木长椅
			_rect(4, 10, 24, 5, fg if badge else T.WOOD)
			_rect(4, 17, 24, 5, fg if badge else T.WOOD)
			_rect(5, 22, 3, 6, fg.darkened(0.25) if badge else T.WOOD_DARK)
			_rect(24, 22, 3, 6, fg.darkened(0.25) if badge else T.WOOD_DARK)
			_rect(3, 8, 3, 15, fg.darkened(0.15) if badge else T.WOOD_DARK)
			_rect(26, 8, 3, 15, fg.darkened(0.15) if badge else T.WOOD_DARK)
		"cars":      # 车厢 +
			_round(2, 9, 22, 15, 3, T.GREEN_LIGHT if badge else T.GREEN)
			_rect(2, 18, 22, 2.5, T.CREAM)
			for k in 3:
				_rect(4.5 + k * 6.5, 11.5, 5, 4.5, T.LAMP)
			draw_circle(_p(7, 25), 2.2, T.INK)
			draw_circle(_p(19, 25), 2.2, T.INK)
			_rect(24, 15, 7, 2.6, T.GOLD)
			_rect(26.2, 12.7, 2.6, 7, T.GOLD)
		"extra_train":  # 车头
			_round(5, 6, 22, 20, 6, T.GREEN_LIGHT if badge else T.GREEN)
			_round(9, 9, 14, 7, 2, T.ENAMEL_BLUE.lightened(0.45))
			_rect(5, 18, 22, 2.5, T.CREAM)
			draw_circle(_p(10, 23), 2.0, T.LAMP)
			draw_circle(_p(22, 23), 2.0, T.LAMP)
			_rect(7, 27, 18, 2, T.INK)
		"staff":     # 铁路大檐帽
			_poly([_p(4, 19), _p(28, 19), _p(25, 23), _p(7, 23)], T.INK if not badge else T.CREAM.darkened(0.3))
			_round(7, 9, 18, 11, 5, fg if badge else T.ENAMEL_BLUE)
			_rect(7, 16, 18, 3, T.GOLD)
			draw_circle(_p(16, 12.5), 2.6, T.RED)
		"broadcast": # 大喇叭
			_poly([_p(5, 13), _p(11, 13), _p(22, 6), _p(22, 26), _p(11, 19), _p(5, 19)], fg if badge else T.CONCRETE.darkened(0.3))
			_rect(3, 12, 3, 8, fg.darkened(0.2) if badge else T.INK_SOFT)
			draw_arc(_p(22, 16), 5.0, -0.9, 0.9, 10, T.GOLD, 2.0)
			draw_arc(_p(22, 16), 9.0, -0.8, 0.8, 12, T.GOLD, 2.0)
		"police":    # 警徽盾
			_poly([_p(16, 3), _p(27, 7), _p(25, 20), _p(16, 29), _p(7, 20), _p(5, 7)], T.ENAMEL_BLUE if not badge else T.CREAM)
			_poly([_p(16, 6), _p(24.5, 9), _p(23, 19), _p(16, 26), _p(9, 19), _p(7.5, 9)], T.ENAMEL_BLUE.lightened(0.15) if not badge else T.ENAMEL_BLUE)
			_star(Vector2(16, 15.5), 6.0, T.GOLD)
		"railing":
			_rect(3, 10, 26, 2.5, T.GOLD)
			_rect(3, 19, 26, 2.5, T.GOLD)
			for k in 4:
				_rect(4 + k * 7.5, 7, 3, 20, T.CREAM)
		"undo":
			draw_arc(_p(16, 18), 8.0, PI * 1.05, PI * 2.2, 16, T.CREAM, 3.0)
			_poly([_p(4, 18), _p(12, 14), _p(11, 22)], T.CREAM)
		"ticket":
			_round(3, 8, 26, 16, 3, Color("e9c9a8"))
			draw_circle(_p(3, 16), 3.0, T.PAPER)
			_rect(7, 12, 12, 2, T.RED_DARK)
			_rect(7, 16, 17, 1.5, T.INK_SOFT)
			_rect(7, 19, 14, 1.5, T.INK_SOFT)
		"train":
			_round(2, 7, 28, 17, 5, T.GREEN)
			_rect(2, 17, 28, 2.5, T.CREAM)
			for k in 4:
				_rect(5 + k * 6.3, 10, 4.5, 5, T.LAMP)
			draw_circle(_p(8, 26), 2.6, T.INK)
			draw_circle(_p(24, 26), 2.6, T.INK)
		"lantern":
			draw_line(_p(16, 1), _p(16, 6), T.GOLD_DARK, 1.5)
			_rect(12, 5, 8, 3, T.GOLD_DARK)
			draw_circle(_p(16, 16), 10, T.RED)
			for k in [-5.0, 0.0, 5.0]:
				draw_line(_p(16 + k, 7.5), _p(16 + k, 24.5), Color(T.RED_DARK, 0.6), 1.0)
			_rect(12, 24.5, 8, 3, T.GOLD_DARK)
			draw_line(_p(16, 27), _p(16, 31), T.GOLD, 1.5)
		# ---------- v0.4：时代二 / 三 ----------
		"hall2":     # 两层楼 + 扶梯
			_rect(4, 6, 24, 22, fg if badge else T.CONCRETE)
			_rect(4, 16, 24, 2, T.ENAMEL_BLUE if not badge else T.GOLD)
			for k in 3:
				_rect(6 + k * 7, 9, 5, 5, T.LAMP)
				_rect(6 + k * 7, 20, 5, 5, T.LAMP)
			draw_line(_p(20, 27), _p(28, 18), T.GOLD, 2.2)
		"green":     # 绿色通道：心形 + 箭头
			draw_circle(_p(12, 12), 5, Color("2f8a55") if not badge else T.CREAM)
			draw_circle(_p(20, 12), 5, Color("2f8a55") if not badge else T.CREAM)
			_poly([_p(7.2, 14), _p(24.8, 14), _p(16, 24)], Color("2f8a55") if not badge else T.CREAM)
			draw_line(_p(16, 25), _p(16, 30), T.GOLD, 2.0)
		"mother":    # 奶瓶
			_round(11, 9, 10, 18, 4, fg if badge else Color("f2b8c4"))
			_rect(12, 6, 8, 4, T.GOLD)
			_round(14, 2, 4, 5, 2, Color("e07a92"))
			for k in 3:
				_rect(13, 14 + k * 4, 4, 1.2, Color("e07a92"))
		"dispatch":  # 调度电话
			_round(5, 15, 22, 12, 4, fg if badge else T.RED)
			_round(4, 8, 24, 6, 3, fg.darkened(0.15) if badge else T.RED_DARK)
			for k in 3:
				for j in 2:
					draw_circle(_p(11 + k * 5, 19 + j * 4), 1.3, T.GOLD)
		"baggage":   # 托运吊牌 + 箱子
			_round(6, 10, 18, 16, 3, fg if badge else T.WOOD)
			_rect(12, 6, 6, 5, fg.darkened(0.3) if badge else T.WOOD_DARK)
			_rect(6, 16, 18, 2, T.GOLD)
			draw_line(_p(24, 12), _p(28, 20), T.GOLD, 1.5)
			_round(25, 19, 5, 7, 1, T.GOLD)
		"aircar":    # 雪花（空调）
			for k in 3:
				var a := PI * k / 3.0
				draw_line(_p(16, 16) + Vector2(cos(a), sin(a)) * 11, _p(16, 16) - Vector2(cos(a), sin(a)) * 11, fg if badge else T.ENAMEL_BLUE, 2.4)
			draw_circle(_p(16, 16), 3, T.GOLD)
		"lianfang":  # 红袖标
			_round(6, 11, 20, 11, 2, T.RED)
			draw_string(UITheme.bold(), _p(6, 20), "联防", HORIZONTAL_ALIGNMENT_CENTER, 20, 8, T.GOLD)
			draw_line(_p(6, 9), _p(26, 9), fg if badge else T.INK_SOFT, 1.5)
		"netsell":   # 显示器
			_round(4, 5, 24, 16, 2, fg if badge else T.INK)
			_rect(6, 7, 20, 12, T.ENAMEL_BLUE.lightened(0.3))
			_rect(14, 21, 4, 4, fg if badge else T.INK)
			_rect(9, 25, 14, 2.5, fg if badge else T.INK)
		"xunren":    # 放大镜 + 小孩
			draw_circle(_p(13, 13), 8, fg if badge else T.INK)
			draw_circle(_p(13, 13), 6, T.LAMP)
			draw_circle(_p(13, 11), 2, T.RED)
			_rect(11.5, 13, 3, 4, T.RED)
			draw_line(_p(19, 19), _p(27, 27), fg if badge else T.INK, 3.0)
		"phone":     # 老式电话听筒
			draw_arc(_p(16, 18), 10, PI * 1.1, PI * 1.9, 12, fg if badge else T.INK, 4.0)
			_round(3, 18, 8, 7, 3, fg if badge else T.INK)
			_round(21, 18, 8, 7, 3, fg if badge else T.INK)
		"online":    # 地球 / 网络
			draw_circle(_p(16, 16), 11, fg if badge else T.ENAMEL_BLUE)
			draw_arc(_p(16, 16), 11, 0, TAU, 24, T.GOLD, 1.2)
			draw_line(_p(5, 16), _p(27, 16), T.GOLD, 1.2)
			draw_arc(_p(16, 16), 5.5, -PI * 0.5, PI * 0.5, 10, T.GOLD, 1.2)
			draw_arc(_p(16, 16), 5.5, PI * 0.5, PI * 1.5, 10, T.GOLD, 1.2)
		"machine":   # 自助取票机
			_round(8, 3, 16, 26, 3, fg if badge else Color("f4f6f8"))
			_rect(10, 6, 12, 9, Color("1e5fb0"))
			_rect(11, 18, 10, 2, T.INK)
			_rect(10, 23, 12, 4, Color("1e5fb0"))
		"server":    # 机柜
			_round(8, 3, 16, 26, 2, fg if badge else Color("23272d"))
			for k in 4:
				_rect(10, 6 + k * 6, 12, 4, Color("3a4149"))
				draw_circle(_p(19.5, 8 + k * 6), 1.0, Color("3ad17a") if k % 2 == 0 else Color("ffb52e"))
		"houbu":     # 候补：车票 + 循环箭头
			_round(4, 10, 18, 12, 2, Color("e9c9a8"))
			_rect(7, 14, 9, 1.5, T.RED_DARK)
			draw_arc(_p(22, 20), 6, -PI * 0.2, PI * 1.3, 12, fg if badge else T.GREEN, 2.2)
			_poly([_p(26, 18), _p(30, 22), _p(25, 23)], fg if badge else T.GREEN)
		"platform":  # 站台加宽
			_rect(2, 18, 28, 8, fg if badge else T.CONCRETE)
			_rect(2, 18, 28, 2, T.GOLD)
			draw_line(_p(6, 12), _p(26, 12), fg if badge else T.INK_SOFT, 2.0)
			_poly([_p(3, 12), _p(8, 9), _p(8, 15)], fg if badge else T.INK_SOFT)
			_poly([_p(29, 12), _p(24, 9), _p(24, 15)], fg if badge else T.INK_SOFT)
		"smartscreen", "direction":  # 方向大屏：北上蓝 / 南下橙
			_round(3, 6, 26, 20, 3, Color("15181c"))
			_poly([_p(6, 16), _p(13, 10), _p(13, 22)], Color(0.36, 0.66, 1.0))
			_poly([_p(26, 16), _p(19, 10), _p(19, 22)], Color(1.0, 0.45, 0.3))
		"magcard":   # 磁卡票
			_round(4, 9, 24, 15, 3, Color("6f93c8"))
			_rect(4, 13, 24, 3, T.INK)
			_rect(7, 19, 10, 1.5, T.CREAM)
		"longplat":  # 长编组：三节车厢
			for k in 3:
				_round(1 + k * 10.3, 11, 9.5, 11, 2, fg if badge else Color("eef1f4"))
				_rect(1 + k * 10.3, 14, 9.5, 3, Color("1f4f9a"))
			draw_circle(_p(6, 24), 1.8, T.INK)
			draw_circle(_p(26, 24), 1.8, T.INK)
		"elder":     # 拐杖老人
			draw_circle(_p(14, 7), 4, Color("dcdcd8"))
			_round(9, 11, 10, 13, 3, fg if badge else T.WOOD)
			draw_line(_p(22, 14), _p(23, 29), T.GOLD, 2.2)
			draw_arc(_p(20, 14), 2.5, PI, TAU, 8, T.GOLD, 2.2)
			_rect(10, 24, 3, 5, fg.darkened(0.3) if badge else T.INK)
			_rect(15, 24, 3, 5, fg.darkened(0.3) if badge else T.INK)
		"child":
			draw_circle(_p(16, 10), 5, Color("f0cfa6"))
			_rect(11, 4, 10, 3.5, Color("f2c230"))
			_round(10, 15, 12, 11, 3, Color("d63a2e"))
			_star(Vector2(26, 7), 4.0, T.GOLD)
		"refund":    # 退 / 改
			_round(2, 7, 13, 18, 3, fg if badge else Color("f4f6f8"))
			_round(17, 7, 13, 18, 3, fg if badge else Color("f4f6f8"))
			draw_string(UITheme.bold(), _p(2, 21), "退", HORIZONTAL_ALIGNMENT_CENTER, 13, 11, T.RED)
			draw_string(UITheme.bold(), _p(17, 21), "改", HORIZONTAL_ALIGNMENT_CENTER, 13, 11, T.ENAMEL_BLUE)
		_:
			draw_circle(_p(16, 16), 10, fg)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + TAU * k / 10.0
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)
