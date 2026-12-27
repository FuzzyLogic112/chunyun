class_name UITheme
extends RefCounted
## 《春运》统一视觉：调色板 + 字体层级 + Godot Theme 资源（全部在这一个文件里定义）。
## 美术方向：90 年代县城火车站——绿皮车深绿配奶油色腰线、红横幅黄字、白底蓝字搪瓷站牌、
## 水磨石地面、木长椅、暖黄灯光、黄昏到夜晚的天空，临近除夕挂红灯笼。
## 运行时由 hud.gd 调用 get_theme() 挂到界面根节点；`--export-theme` 会另存一份
## res://assets/theme/chunyun_theme.tres，方便在编辑器里预览/微调。

# ---------- 调色板 ----------
const GREEN := Color("1f5c3d")          # 绿皮车车身
const GREEN_DARK := Color("143e29")
const GREEN_LIGHT := Color("2f7a52")
const CREAM := Color("f2e6c6")          # 车身奶油色腰线 / 纸张
const CREAM_DARK := Color("dcc89a")
const PAPER := Color("fbf5e4")
const RED := Color("c1272d")            # 横幅红
const RED_DARK := Color("8c1a1f")
const RED_DEEP := Color("5e0f14")
const GOLD := Color("f7c948")           # 横幅黄字
const GOLD_DARK := Color("c9952b")
const ENAMEL_BLUE := Color("1d4f8f")    # 搪瓷站牌
const ENAMEL_WHITE := Color("f6f5ef")
const INK := Color("2d2219")            # 正文墨色
const INK_SOFT := Color("6e5c49")
const WOOD := Color("8b5a33")
const WOOD_DARK := Color("5c3a1f")
const TERRAZZO := Color("d8cfbd")
const CONCRETE := Color("b9b2a4")
const LAMP := Color("ffd88a")
const LED_BG := Color("130d0a")
const LED_TEXT := Color("ffb52e")
const DISABLED_BG := Color("cfc6b2")
const DISABLED_TEXT := Color("8f8574")
const SHADOW := Color(0.12, 0.07, 0.03, 0.35)
const BG_CLEAR := Color("1d1f1a")

## 旅客外套（90 年代冬装）
const COATS: Array[Color] = [
	Color("2b3a67"), Color("4b5a2f"), Color("7a2a2a"), Color("6b4a2f"),
	Color("3b3b40"), Color("b23a2e"), Color("b08a2e"), Color("4f7fa8"),
	Color("5a3a6a"), Color("7a7a78"), Color("2f5d5a"), Color("a07850"),
]

# ---------- 字号层级 ----------
const FS_DISPLAY := 40   # 结算大标题
const FS_TITLE := 26     # 面板标题
const FS_NUM := 24       # 顶栏数字
const FS_H2 := 19        # 卡片名
const FS_BODY := 16      # 正文
const FS_SMALL := 13     # 说明 / 标签

static var _theme: Theme
static var _font: Font
static var _bold: FontVariation


static func font() -> Font:
	if _font == null:
		_font = load("res://assets/fonts/NotoSansSC-Regular.otf")
	return _font


## 只有一个 Regular 字重，用 FontVariation 加粗做标题/数字
static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = font()
		_bold.variation_embolden = 0.85
	return _bold


static func sb(bg: Color, radius := 10, border := Color.TRANSPARENT, bw := 0, margin := 10.0, shadow := 0, shadow_off := Vector2(0, 3)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	if shadow > 0:
		s.shadow_color = SHADOW
		s.shadow_size = shadow
		s.shadow_offset = shadow_off
	s.anti_aliasing = true
	return s


static func _label_var(t: Theme, name: String, f: Font, size: int, color: Color, outline := 0, outline_color := Color.BLACK) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, f)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)
	if outline > 0:
		t.set_constant("outline_size", name, outline)
		t.set_color("font_outline_color", name, outline_color)


static func _button_states(t: Theme, type: String, base: Color, text: Color, border: Color, radius := 10, margin := 8.0) -> void:
	var normal := sb(base, radius, border, 2, margin, 3, Vector2(0, 2))
	var hover := sb(base.lightened(0.12), radius, border.lightened(0.15), 2, margin, 4, Vector2(0, 3))
	var pressed := sb(base.darkened(0.18), radius, border, 2, margin)
	pressed.content_margin_top = margin + 2
	pressed.content_margin_bottom = margin - 2
	var disabled := sb(DISABLED_BG, radius, DISABLED_BG.darkened(0.12), 2, margin)
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, pressed)
	t.set_stylebox("disabled", type, disabled)
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("font_color", type, text)
	t.set_color("font_hover_color", type, text)
	t.set_color("font_pressed_color", type, text.darkened(0.08))
	t.set_color("font_hover_pressed_color", type, text)
	t.set_color("font_focus_color", type, text)
	t.set_color("font_disabled_color", type, DISABLED_TEXT)
	t.set_font("font", type, bold())


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = FS_BODY

	# 文字层级
	t.set_color("font_color", "Label", INK)
	_label_var(t, "DisplayLabel", bold(), FS_DISPLAY, GOLD, 8, RED_DEEP)
	_label_var(t, "TitleLabel", bold(), FS_TITLE, INK)
	_label_var(t, "H2Label", bold(), FS_H2, INK)
	_label_var(t, "NumberLabel", bold(), FS_NUM, INK)
	_label_var(t, "BodyLabel", font(), FS_BODY, INK)
	_label_var(t, "CaptionLabel", font(), FS_SMALL, INK_SOFT)
	_label_var(t, "HudCaption", font(), FS_SMALL, CREAM)
	_label_var(t, "HudTitle", bold(), FS_H2, CREAM)
	_label_var(t, "LightBody", font(), 18, CREAM)
	_label_var(t, "LightNumber", bold(), 30, GOLD)

	# 面板
	t.set_stylebox("panel", "PanelContainer", sb(PAPER, 12, CREAM_DARK, 2, 10.0, 6))
	t.set_stylebox("panel", "Panel", sb(PAPER, 12, CREAM_DARK, 2, 10.0, 6))
	t.set_type_variation("HudBar", "PanelContainer")      # 顶栏：绿皮车车身 + 奶油腰线
	var hud := sb(GREEN, 14, CREAM, 0, 8.0, 8)
	hud.border_color = CREAM
	hud.border_width_bottom = 5
	t.set_stylebox("panel", "HudBar", hud)
	t.set_type_variation("StatCard", "PanelContainer")
	t.set_stylebox("panel", "StatCard", sb(PAPER, 10, CREAM_DARK, 1, 6.0))
	t.set_type_variation("UpgradeCard", "PanelContainer")
	t.set_stylebox("panel", "UpgradeCard", sb(ENAMEL_WHITE, 10, CREAM_DARK, 2, 8.0, 2, Vector2(0, 2)))
	t.set_type_variation("UpgradeCardHot", "PanelContainer")   # 可升级：金边 + 暖底
	t.set_stylebox("panel", "UpgradeCardHot", sb(Color("fff3d1"), 10, GOLD_DARK, 3, 7.0, 4, Vector2(0, 2)))
	t.set_type_variation("UpgradeCardMax", "PanelContainer")
	t.set_stylebox("panel", "UpgradeCardMax", sb(Color("e9e4d6"), 10, CREAM_DARK, 2, 8.0))
	t.set_type_variation("MenuPanel", "PanelContainer")
	t.set_stylebox("panel", "MenuPanel", sb(PAPER, 10, GREEN, 2, 10.0, 8))
	t.set_type_variation("TutorialCard", "PanelContainer")
	t.set_stylebox("panel", "TutorialCard", sb(PAPER, 14, GOLD_DARK, 3, 14.0, 12))
	t.set_type_variation("StatsPanel", "PanelContainer")
	t.set_stylebox("panel", "StatsPanel", sb(Color(PAPER, 0.97), 14, GOLD_DARK, 3, 16.0, 10))

	# 按钮：默认 = 红底金字（横幅色）
	_button_states(t, "Button", RED, GOLD, RED_DARK)
	t.set_font_size("font_size", "Button", FS_BODY)
	t.set_type_variation("GhostButton", "Button")       # 奶油底绿字
	_button_states(t, "GhostButton", CREAM, GREEN_DARK, GREEN, 8, 6.0)
	t.set_type_variation("ToolButton", "Button")        # 绿底奶油字（工具/菜单）
	_button_states(t, "ToolButton", GREEN, CREAM, GREEN_DARK, 8, 6.0)
	t.set_font_size("font_size", "ToolButton", FS_SMALL + 1)
	t.set_font_size("font_size", "GhostButton", FS_SMALL + 1)
	t.set_type_variation("BigButton", "Button")
	_button_states(t, "BigButton", GOLD, RED_DEEP, GOLD_DARK, 14, 12.0)
	t.set_font_size("font_size", "BigButton", 24)

	# 悬停提示：深墨底 + 金边 + 奶油字
	t.set_stylebox("panel", "TooltipPanel", sb(Color("2d2219"), 8, GOLD_DARK, 2, 10.0, 6))
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_font("font", "TooltipLabel", font())

	# 滑块（音量）
	var track2 := sb(CREAM_DARK, 4, Color.TRANSPARENT, 0, 0.0)
	track2.content_margin_top = 4
	track2.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track2)
	var filled := sb(GREEN_LIGHT, 4, Color.TRANSPARENT, 0, 0.0)
	filled.content_margin_top = 4
	filled.content_margin_bottom = 4
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", _dot_icon(GOLD, RED_DARK))
	t.set_icon("grabber_highlight", "HSlider", _dot_icon(GOLD.lightened(0.2), RED_DARK))

	# 滚动条：细的绿色
	for bar in ["VScrollBar", "HScrollBar"]:
		var track := sb(Color(CREAM_DARK, 0.45), 4, Color.TRANSPARENT, 0, 0.0)
		track.content_margin_left = 3
		track.content_margin_right = 3
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("grabber", bar, sb(GREEN_LIGHT, 4, Color.TRANSPARENT, 0, 3.0))
		t.set_stylebox("grabber_highlight", bar, sb(GREEN, 4, Color.TRANSPARENT, 0, 3.0))
		t.set_stylebox("grabber_pressed", bar, sb(GREEN_DARK, 4, Color.TRANSPARENT, 0, 3.0))
	_theme = t
	return t


static func _dot_icon(fill: Color, ring: Color) -> Texture2D:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	for y in 22:
		for x in 22:
			var d := Vector2(x - 10.5, y - 10.5).length()
			if d <= 10.0:
				img.set_pixel(x, y, ring if d > 7.5 else fill)
	return ImageTexture.create_from_image(img)


static func export_tres(path := "res://assets/theme/chunyun_theme.tres") -> int:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	return ResourceSaver.save(get_theme(), path)
