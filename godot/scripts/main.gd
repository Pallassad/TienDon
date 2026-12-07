# main.gd — Dựng bản đồ + toàn bộ giao diện bằng code.
# Bản đồ (World) ở canvas layer 0 để CanvasModulate làm tối được,
# giao diện nằm trên CanvasLayer riêng nên không bị tối theo.
extends Node

const World = preload("res://scripts/world.gd")
const BKEYS := ["house", "farm", "wall", "tower"]

const C_PANEL := Color("#1f1d18")
const C_LINE := Color("#35322a")
const C_MUTE := Color("#a59d88")
const C_FIRE := Color("#f08a3c")
const C_BAD := Color("#f0a08f")
const C_GOOD := Color("#b9dc8f")

var world
var day_lbl: Label
var bar: ProgressBar
var res_lbl := {}
var roles_box: VBoxContainer
var bld_btns := {}
var speed_btns := []
var log_box: VBoxContainer
var log_items := []
var overlay: Control
var ov_title: Label
var ov_body: Label
var ov_btn: Button
var ui_t := 0.0


func _ready() -> void:
	var cm := CanvasModulate.new()
	add_child(cm)
	world = World.new()
	world.position = Vector2(16, 64)
	world.scale = Vector2(2.5, 2.5)        # 384x256 pixel -> 960x640 trên màn hình
	world.canvas_mod = cm
	add_child(world)
	_build_ui()
	world.logged.connect(_on_log)
	world.roles_changed.connect(_build_roles)
	world.game_over.connect(_on_over)
	world.new_game()
	_show_overlay("Tiền Đồn Cuối", "Ban ngày: phân công người sống sót đi đốn gỗ, đào đá, trồng trọt và xây dựng. Ban đêm: zombie kéo đến từ rìa bản đồ — lính gác phải giữ được căn lều trung tâm.\n\nPhím 1–4 chọn công trình, X phá dỡ, chuột phải/Esc hủy, Space tạm dừng.", "Bắt đầu")


# ================= DỰNG GIAO DIỆN =================
func _style(bg: Color, border := C_LINE, radius := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb


func _label(text: String, size := 15, col := Color("#ece6d6")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _section(parent: Node, title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(C_PANEL))
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pc.add_child(v)
	v.add_child(_label(title, 14, C_MUTE))
	return v


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE   # để chuột xuyên xuống bản đồ
	layer.add_child(root)

	# --- thanh trên ---
	var top := HBoxContainer.new()
	top.position = Vector2(16, 12)
	top.size = Vector2(960, 40)
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)
	var title := _label("Tiền Đồn Cuối", 24, C_FIRE)
	top.add_child(title)
	day_lbl = _label("Ngày 1 · Ban ngày", 17)
	day_lbl.custom_minimum_size.x = 250
	top.add_child(day_lbl)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 10
	top.add_child(bar)
	for sp in [0, 1, 2, 4]:
		var b := Button.new()
		b.text = "❚❚" if sp == 0 else "%dx" % sp
		b.custom_minimum_size = Vector2(44, 34)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = sp == 1
		b.pressed.connect(func(): _set_speed(sp))
		top.add_child(b)
		speed_btns.append([sp, b])

	# --- bảng chỉ huy bên phải ---
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(992, 12)
	scroll.size = Vector2(276, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 10)
	scroll.add_child(side)

	var rs := _section(side, "Tài nguyên")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	rs.add_child(grid)
	var icons := {"wood": world.tex.tree, "stone": world.tex.rock, "food": world.tex.farm, "pop": world.tex.units.idle[0]}
	for k in ["wood", "stone", "food", "pop"]:
		var h := HBoxContainer.new()
		var ic := TextureRect.new()
		ic.texture = icons[k]
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(28, 28)
		h.add_child(ic)
		var l := _label("0", 17)
		l.custom_minimum_size.x = 80
		h.add_child(l)
		res_lbl[k] = l
		grid.add_child(h)

	roles_box = _section(side, "Phân công")

	var bs := _section(side, "Xây dựng")
	var bg := GridContainer.new()
	bg.columns = 2
	bs.add_child(bg)
	for i in BKEYS.size():
		var k: String = BKEYS[i]
		var info: Dictionary = World.BUILD[k]
		var cost := ", ".join(PackedStringArray(info.cost.keys().map(func(r): return "%d %s" % [info.cost[r], World.RES_N[r]])))
		bg.add_child(_bld_button(k, world.tex[k], "%s [%d]\n%s" % [info.n, i + 1, cost]))
	bg.add_child(_bld_button("demolish", world.tex.demolish, "Phá dỡ [X]\nHoàn 50%"))

	log_box = _section(side, "Nhật ký")

	# --- màn hình mở đầu / thua ---
	overlay = ColorRect.new()
	overlay.color = Color(0.04, 0.035, 0.024, 0.8)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 14)
	ov.custom_minimum_size.x = 480
	cc.add_child(ov)
	ov_title = _label("", 38)
	ov_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(ov_title)
	ov_body = _label("", 16, C_MUTE)
	ov_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(ov_body)
	ov_btn = Button.new()
	ov_btn.custom_minimum_size = Vector2(180, 46)
	ov_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ov_btn.add_theme_font_size_override("font_size", 18)
	ov_btn.pressed.connect(_on_start)
	ov.add_child(ov_btn)


func _bld_button(k: String, icon: Texture2D, text: String) -> Button:
	var b := Button.new()
	b.icon = icon
	b.expand_icon = false
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(124, 52)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_constant_override("icon_max_width", 32)
	b.pressed.connect(func(): _set_sel("" if world.sel == k else k))
	bld_btns[k] = b
	return b


func _build_roles() -> void:
	for c in roles_box.get_children().slice(1):   # giữ lại tiêu đề
		c.queue_free()
	var has_idle: bool = world.role_count("idle") > 0
	for k in World.ROLES:
		var r: Dictionary = World.ROLES[k]
		var n: int = world.role_count(k)
		var row := HBoxContainer.new()
		var dot := ColorRect.new()
		dot.color = Color(r.c)
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var txt := VBoxContainer.new()
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.add_theme_constant_override("separation", 0)
		txt.add_child(_label(r.n, 15))
		var extra := ""
		if k == "food": extra = " · ruộng %d chỗ" % (world.count("farm") * 2)
		if k == "guard": extra = " · tháp %d chỗ" % (world.count("tower") * 2)
		var d := _label(r.d + extra, 11, C_MUTE)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.add_child(d)
		row.add_child(txt)
		if k != "idle":
			var minus := Button.new()
			minus.text = "−"
			minus.custom_minimum_size = Vector2(32, 32)
			minus.disabled = n == 0
			minus.focus_mode = Control.FOCUS_NONE
			minus.pressed.connect(func(): _assign(k, -1))
			row.add_child(minus)
		var cnt := _label(str(n), 16)
		cnt.custom_minimum_size.x = 22
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(cnt)
		if k != "idle":
			var plus := Button.new()
			plus.text = "+"
			plus.custom_minimum_size = Vector2(32, 32)
			plus.disabled = not has_idle
			plus.focus_mode = Control.FOCUS_NONE
			plus.pressed.connect(func(): _assign(k, 1))
			row.add_child(plus)
		roles_box.add_child(row)


# ================= XỬ LÝ =================
func _assign(k: String, d: int) -> void:
	var pick = null
	if d > 0:
		for s in world.surv:
			if s.role == "idle":
				pick = s
				break
	else:
		for i in range(world.surv.size() - 1, -1, -1):
			if world.surv[i].role == k:
				pick = world.surv[i]
				break
	if pick:
		pick.role = k if d > 0 else "idle"
		world.retarget()
		_build_roles()


func _set_sel(k: String) -> void:
	world.sel = k
	for key in bld_btns: bld_btns[key].set_pressed_no_signal(key == k)


func _set_speed(sp: int) -> void:
	if not world.running: return
	world.speed = sp
	for e in speed_btns: e[1].set_pressed_no_signal(e[0] == sp)


func _on_log(msg: String, kind: String) -> void:
	var l := _label(msg, 12, C_BAD if kind == "bad" else (C_GOOD if kind == "good" else C_MUTE))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 240
	log_box.add_child(l)
	log_box.move_child(l, 1)          # mới nhất lên đầu, ngay dưới tiêu đề
	log_items.push_front(l)
	while log_items.size() > 6:
		log_items.pop_back().queue_free()


func _on_over(nights: int, kills: int, best: int) -> void:
	_show_overlay("Tiền đồn đã thất thủ", "Bạn trụ được %d đêm và hạ %d zombie. Kỷ lục: %d đêm." % [nights, kills, best], "Chơi lại")


func _show_overlay(t: String, body: String, btn: String) -> void:
	ov_title.text = t
	ov_body.text = body
	ov_btn.text = btn
	overlay.visible = true


func _on_start() -> void:
	if world.is_over:
		for l in log_items: l.queue_free()
		log_items.clear()
		world.new_game()
	overlay.visible = false
	world.running = true
	_set_speed(1)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	match event.keycode:
		KEY_SPACE: _set_speed(0 if world.speed > 0 else 1)
		KEY_ESCAPE: _set_sel("")
		KEY_1, KEY_2, KEY_3, KEY_4: _set_sel(BKEYS[event.keycode - KEY_1])
		KEY_X: _set_sel("demolish")


func _process(delta: float) -> void:
	# chuột phải trong World cũng có thể bỏ chọn -> đồng bộ lại nút
	for key in bld_btns: bld_btns[key].set_pressed_no_signal(key == world.sel)
	ui_t -= delta
	if ui_t > 0.0: return
	ui_t = 0.1
	for k in ["wood", "stone", "food"]:
		res_lbl[k].text = str(int(world.res[k]))
	res_lbl.food.add_theme_color_override("font_color", Color("#e0563f") if world.res.food < world.surv.size() * 3 else Color("#ece6d6"))
	res_lbl.pop.text = "%d/%d" % [world.surv.size(), world.cap()]
	var n: bool = world.is_night()
	var zc: int = world.zomb.size() + world.spawn_left
	day_lbl.text = "Ngày %d · %s%s" % [world.day, "Ban đêm" if n else "Ban ngày", (" · %d zombie" % zc) if n and zc > 0 else ""]
	bar.max_value = World.NIGHT if n else World.DAY
	bar.value = world.t
	bar.modulate = Color("#8aa0ff") if n else Color("#b6e08a")
	for k in BKEYS:
		bld_btns[k].modulate = Color.WHITE if world.afford(k) else Color(1, 0.6, 0.55, 0.7)
