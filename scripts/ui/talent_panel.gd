class_name TalentPanel
extends Control
## 乡情天赋树：12 个节点、6 层（v0.4 加了 4 个和时代二、三有关的节点）。乡情每年除夕按送回家人数发放，永久保留（跨年不清）。
## 节点定义在 GS.TALENTS（col/row 决定位置，req 决定连线和解锁）。

const T = preload("res://scripts/ui/ui_theme.gd")
const CARD := Vector2(200, 92)
const GAP := Vector2(22, 20)

var box: PanelContainer
var tree: Control
var lbl_xq: Label
var nodes := {}     # id -> {card, lvl, btn, ic}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	box = PanelContainer.new()
	box.theme_type_variation = "StatsPanel"
	add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(UIIcon.new("xiangqing", 40))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	head.add_child(tv)
	var title := Label.new()
	title.theme_type_variation = "TitleLabel"
	title.text = "乡情天赋"
	tv.add_child(title)
	var sub := Label.new()
	sub.theme_type_variation = "CaptionLabel"
	sub.text = "每年除夕按送回家的人数发放乡情，永久保留"
	tv.add_child(sub)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	lbl_xq = Label.new()
	lbl_xq.theme_type_variation = "NumberLabel"
	lbl_xq.add_theme_color_override("font_color", T.RED)
	lbl_xq.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lbl_xq)
	var close := Button.new()
	close.theme_type_variation = "GhostButton"
	close.focus_mode = Control.FOCUS_NONE
	close.text = "关闭"
	close.custom_minimum_size = Vector2(80, 40)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func():
		Sfx.play("click")
		visible = false)
	head.add_child(close)
	tree = Control.new()
	var rows := 0
	for t in GS.TALENTS:
		rows = maxi(rows, int(t["row"]) + 1)
	tree.custom_minimum_size = Vector2(CARD.x * 3 + GAP.x * 2, CARD.y * rows + GAP.y * (rows - 1))
	tree.mouse_filter = Control.MOUSE_FILTER_PASS
	tree.draw.connect(_draw_links)
	v.add_child(tree)
	for t in GS.TALENTS:
		_make_node(t)
	refresh()


func _node_pos(t: Dictionary) -> Vector2:
	return Vector2(int(t["col"]) * (CARD.x + GAP.x), int(t["row"]) * (CARD.y + GAP.y))


func _make_node(t: Dictionary) -> void:
	var id: String = t["id"]
	var card := PanelContainer.new()
	card.theme_type_variation = "UpgradeCard"
	card.position = _node_pos(t)
	card.size = CARD
	card.custom_minimum_size = CARD
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	tree.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	card.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var ic := UIIcon.new(str(t["icon"]), 30, true)
	ic.badge_color = T.RED
	h.add_child(ic)
	var nm := Label.new()
	nm.theme_type_variation = "H2Label"
	nm.add_theme_font_size_override("font_size", 16)
	nm.text = t["name"]
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(nm)
	var lv := Label.new()
	lv.theme_type_variation = "CaptionLabel"
	lv.add_theme_color_override("font_color", T.GREEN)
	lv.add_theme_font_override("font", T.bold())
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(lv)
	var desc := Label.new()
	desc.theme_type_variation = "CaptionLabel"
	desc.text = t["desc"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(CARD.x - 24, 0)
	v.add_child(desc)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 28)
	btn.add_theme_font_size_override("font_size", 14)
	btn.pressed.connect(func():
		if GS.talent_buy(id):
			Sfx.play("buy")
			card.pivot_offset = card.size * 0.5
			card.scale = Vector2(1.06, 1.06)
			create_tween().tween_property(card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		else:
			Sfx.play("deny")
		refresh())
	v.add_child(btn)
	nodes[id] = {"card": card, "lvl": lv, "btn": btn, "ic": ic}


func refresh() -> void:
	if lbl_xq == null:
		return
	lbl_xq.text = "乡情 %d" % GS.xiangqing
	for t in GS.TALENTS:
		var id: String = t["id"]
		var n: Dictionary = nodes[id]
		var l := GS.tl(id)
		(n["lvl"] as Label).text = "%d/%d" % [l, int(t["max"])]
		var b: Button = n["btn"]
		var card: PanelContainer = n["card"]
		var ic: UIIcon = n["ic"]
		if GS.talent_maxed(id):
			b.text = "已点满"
			b.disabled = true
			card.theme_type_variation = "UpgradeCardMax"
		elif not GS.talent_unlocked(id):
			b.text = "先点亮上一层"
			b.disabled = true
			card.theme_type_variation = "UpgradeCard"
		else:
			b.text = "乡情 %d" % GS.talent_cost(id)
			b.disabled = not GS.talent_can_buy(id)
			card.theme_type_variation = "UpgradeCardHot" if GS.talent_can_buy(id) else "UpgradeCard"
		var dim := not GS.talent_unlocked(id)
		card.modulate = Color(1, 1, 1, 0.55) if dim else Color.WHITE
		if ic.dim != (l == 0):
			ic.dim = l == 0
			ic.queue_redraw()
	tree.queue_redraw()


func _draw_links() -> void:
	for t in GS.TALENTS:
		var to := _node_pos(t) + Vector2(CARD.x * 0.5, 0)
		for r in t["req"]:
			var from := _node_pos(GS.get_talent(r)) + Vector2(CARD.x * 0.5, CARD.y)
			var lit := GS.tl(r) > 0
			var c := T.RED if lit else Color(T.CREAM_DARK, 0.9)
			var mid := (from.y + to.y) * 0.5
			var pts := PackedVector2Array([from, Vector2(from.x, mid), Vector2(to.x, mid), to])
			tree.draw_polyline(pts, c, 4.0 if lit else 3.0, true)


func open(vp: Vector2) -> void:
	refresh()
	visible = true
	box.reset_size()
	var sz := box.get_combined_minimum_size()
	var k := minf(1.0, minf((vp.x - 16.0) / sz.x, (vp.y - 16.0) / sz.y))
	box.scale = Vector2(k, k)
	box.position = (vp - sz * k) * 0.5
