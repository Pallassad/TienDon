# world.gd — Toàn bộ logic game + vẽ bản đồ.
# Cùng luật chơi với bản HTML: phân vai, xây trên lưới, ngày/đêm, zombie theo đợt.
extends Node2D

const Sprites = preload("res://scripts/sprites.gd")

signal logged(msg: String, kind: String)
signal roles_changed
signal game_over(nights: int, n_kills: int, n_best: int)

const COLS := 24
const ROWS := 16
const T := 16
const CX := 12
const CY := 8
const R := 6          # bán kính vùng được xây (tính theo ô)
const DAY := 50.0     # giây ban ngày (ở tốc độ 1x)
const NIGHT := 35.0
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const SAVE_PATH := "user://best.save"

const ROLES := {
	"idle": {"n": "Rảnh rỗi", "c": "#b3a88c", "d": "Đi lang thang quanh lều"},
	"wood": {"n": "Đốn gỗ", "c": "#a8642f", "d": "+0.3 gỗ/giây"},
	"stone": {"n": "Đào đá", "c": "#8a93a0", "d": "+0.2 đá/giây"},
	"food": {"n": "Nông dân", "c": "#79a843", "d": "Ruộng +0.35/s, hái lượm +0.1"},
	"guard": {"n": "Lính gác", "c": "#4b7fc0", "d": "Bắn zombie, lên tháp bắn xa"},
}
const BUILD := {
	"house": {"n": "Nhà", "cost": {"wood": 15}, "hp": 40.0, "d": "+3 chỗ ở"},
	"farm": {"n": "Ruộng", "cost": {"wood": 10, "stone": 2}, "hp": 25.0, "d": "2 nông dân"},
	"wall": {"n": "Tường", "cost": {"stone": 4}, "hp": 70.0, "d": "Chặn zombie"},
	"tower": {"n": "Tháp canh", "cost": {"wood": 12, "stone": 6}, "hp": 50.0, "d": "2 lính, bắn xa"},
}
const RES_N := {"wood": "gỗ", "stone": "đá", "food": "lương thực"}


# Dùng inner class (RefCounted) thay vì Dictionary để so sánh theo danh tính và có kiểu rõ ràng
class Surv:
	var id: int
	var x: float
	var y: float
	var role := "idle"
	var hp := 10.0
	var tgt = null          # Dictionary mục tiêu, hoặc null
	var inside := false
	var on_tower := false
	var working := false
	var cd := 0.0
	var anim := 0.0


class Zomb:
	var x: float
	var y: float
	var hp: float
	var max_hp: float
	var sp: float
	var ox: float
	var oy: float
	var anim := 0.0
	var face := 1
	var atk := false


# ---------- Trạng thái ----------
var grid: Array = []          # grid[y][x] = {k, amt, hp, v}
var surv: Array = []          # các Surv
var zomb: Array = []          # các Zomb
var shots: Array = []
var parts: Array = []
var res := {}
var day := 1
var phase := "day"
var t := 0.0
var core_hp := 100.0
var flow := PackedFloat32Array()
var wave := 0
var spawn_left := 0
var spawn_t := 0.0
var hunger := 0.0
var is_over := false
var kills := 0
var nid := 1
var best := 0

var running := false
var speed := 1.0
var sel := ""                 # "", "house", "farm", "wall", "tower", "demolish"
var hover := Vector2i(-1, -1)

var tex := {}
var canvas_mod: CanvasModulate
var fire_light: PointLight2D
var bld_lights: Array = []
var light_tex: GradientTexture2D


func _ready() -> void:
	_make_textures()
	light_tex = _make_light_tex()
	fire_light = _new_light(Vector2(CX * T + 13, CY * T + 13), 1.6, Color("#ffb070"))
	best = _load_best()


func _make_textures() -> void:
	tex.grass = []
	for v in 4:
		tex.grass.append(Sprites.tex(Sprites.grass(v)))
	tex.tree = Sprites.tex(Sprites.tree())
	tex.rock = Sprites.tex(Sprites.rock())
	tex.house = Sprites.tex(Sprites.house(false))
	tex.house_n = Sprites.tex(Sprites.house(true))
	tex.farm = Sprites.tex(Sprites.farm())
	tex.wall = Sprites.tex(Sprites.wall())
	tex.tower = Sprites.tex(Sprites.tower())
	tex.core = Sprites.tex(Sprites.core())
	tex.demolish = Sprites.tex(Sprites.demolish_icon())
	tex.units = {}
	for k in ROLES:
		tex.units[k] = [Sprites.tex(Sprites.unit(ROLES[k].c, k == "guard", 0)), Sprites.tex(Sprites.unit(ROLES[k].c, k == "guard", 1))]
	tex.zomb = []
	tex.zomb_l = []
	for f in 2:
		var img := Sprites.zombie(f)
		tex.zomb.append(Sprites.tex(img))
		var flipped := img.duplicate() as Image
		flipped.flip_x()
		tex.zomb_l.append(Sprites.tex(flipped))


func _make_light_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	return gt


func _new_light(pos: Vector2, scale_: float, col: Color) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = light_tex
	l.texture_scale = scale_
	l.color = col
	l.position = pos
	l.energy = 0.0
	add_child(l)
	return l


# ================= KHỞI TẠO =================
func new_game() -> void:
	day = 1; phase = "day"; t = 0.0; core_hp = 100.0
	res = {"wood": 20.0, "stone": 6.0, "food": 40.0}
	surv.clear(); zomb.clear(); shots.clear(); parts.clear()
	spawn_left = 0; hunger = 0.0; is_over = false; kills = 0; nid = 1
	grid = []
	for y in ROWS:
		var row := []
		for x in COLS:
			var d: int = max(abs(x - CX), abs(y - CY))
			var r := randf()
			var k := "grass"
			if d > 1:
				if r < (0.1 if d <= R else 0.27): k = "tree"
				elif r < (0.15 if d <= R else 0.34): k = "rock"
			var amt := 30.0 if k == "tree" else (40.0 if k == "rock" else 0.0)
			row.append({"k": k, "amt": amt, "hp": 0.0, "v": int(Sprites.hash01(x, y, 7) * 4)})
		grid.append(row)
	grid[CY][CX] = {"k": "core", "amt": 0.0, "hp": 100.0, "v": 0}
	_ensure("tree", 5)
	_ensure("rock", 3)
	for role in ["wood", "wood", "stone", "food", "guard"]:
		add_surv(role)
	calc_flow()
	refresh_lights()
	log_msg("Ngày 1. Hãy xây Ruộng sớm — lương thực chỉ đủ khoảng một ngày rưỡi.")
	roles_changed.emit()


func _ensure(k: String, n: int) -> void:
	var c := 0
	for y in range(CY - R, CY + R + 1):
		for x in range(CX - R, CX + R + 1):
			if grid[y][x].k == k: c += 1
	while c < n:
		var x := CX - R + randi() % (2 * R + 1)
		var y := CY - R + randi() % (2 * R + 1)
		var tl: Dictionary = grid[y][x]
		if tl.k == "grass" and max(abs(x - CX), abs(y - CY)) > 2:
			tl.k = k
			tl.amt = 30.0 if k == "tree" else 40.0
			c += 1


func add_surv(role := "idle") -> void:
	var s := Surv.new()
	var a := randf() * TAU
	s.id = nid; nid += 1
	s.x = CX + 0.5 + cos(a) * 0.9
	s.y = CY + 0.9 + sin(a) * 0.9
	s.role = role
	s.anim = randf()
	surv.append(s)


func log_msg(m: String, kind := "") -> void:
	logged.emit(m, kind)


# ================= TIỆN ÍCH =================
func tile(x: int, y: int):
	if x < 0 or y < 0 or x >= COLS or y >= ROWS: return null
	return grid[y][x]

func is_night() -> bool: return phase == "night"

func count(k: String) -> int:
	var c := 0
	for row in grid:
		for tl in row:
			if tl.k == k: c += 1
	return c

func cap() -> int: return 5 + 3 * count("house")

func dist(a: float, b: float, c: float, d: float) -> float:
	return sqrt((a - c) * (a - c) + (b - d) * (b - d))

func role_count(k: String) -> int:
	return surv.filter(func(s): return s.role == k).size()

func retarget() -> void:
	for s in surv: s.tgt = null


# ================= ĐƯỜNG ĐI CỦA ZOMBIE (Dijkstra) =================
# Công trình không chặn hẳn mà có "chi phí" theo máu:
# zombie đi vòng nếu đường vòng rẻ hơn, nếu không sẽ phá tường mà đi.
func calc_flow() -> void:
	var n := COLS * ROWS
	flow = PackedFloat32Array()
	flow.resize(n)
	flow.fill(1e9)
	var done := PackedByteArray()
	done.resize(n)
	done.fill(0)
	flow[CY * COLS + CX] = 0.0
	for _it in n:
		var u := -1
		var m := 1e9
		for i in n:
			if done[i] == 0 and flow[i] < m:
				m = flow[i]; u = i
		if u < 0: break
		done[u] = 1
		var ux := u % COLS
		var uy := u / COLS
		var tl: Dictionary = grid[uy][ux]
		var enter := 1.0
		if BUILD.has(tl.k): enter = 1.0 + tl.hp / 6.0
		elif tl.k == "tree" or tl.k == "rock": enter = 1.6
		for dv in DIRS:
			var nx: int = ux + dv.x
			var ny: int = uy + dv.y
			if nx < 0 or ny < 0 or nx >= COLS or ny >= ROWS: continue
			var v := ny * COLS + nx
			if flow[u] + enter < flow[v]: flow[v] = flow[u] + enter


# ================= MỤC TIÊU CỦA NGƯỜI SỐNG SÓT =================
func nearest(s: Surv, k: String):
	var best_p = null
	var bd := 1e9
	for y in ROWS:
		for x in COLS:
			var tl: Dictionary = grid[y][x]
			if tl.k != k or tl.amt <= 0.0: continue
			var crowd := surv.filter(func(o): return o.tgt != null and o.tgt.get("tx", -1) == x and o.tgt.get("ty", -1) == y).size()
			var d := dist(s.x, s.y, x + 0.5, y + 0.5) + crowd * 3
			if d < bd:
				bd = d; best_p = Vector2i(x, y)
	return best_p


func guard_post(s: Surv) -> Dictionary:
	var guards := surv.filter(func(o): return o.role == "guard")
	var i := guards.find(s)
	var towers := []
	for y in ROWS:
		for x in COLS:
			if grid[y][x].k == "tower": towers.append(Vector2i(x, y))
	if i < towers.size() * 2:
		var tw: Vector2i = towers[i / 2]
		return {"x": tw.x + 0.5 + (0.18 if i % 2 else -0.18), "y": tw.y + 0.3, "tx": tw.x, "ty": tw.y, "kind": "tower"}
	var rest: int = guards.size() - towers.size() * 2
	var j: int = i - towers.size() * 2
	var a: float = float(j) / max(rest, 1) * TAU + 0.4
	return {"x": CX + 0.5 + cos(a) * 1.35, "y": CY + 0.5 + sin(a) * 1.35, "kind": "post"}


func pick_target(s: Surv) -> Dictionary:
	if s.role == "guard": return guard_post(s)
	if is_night(): return {"x": CX + 0.5, "y": CY + 0.55, "kind": "home"}
	var side := -0.42 if s.id % 2 else 0.42
	if s.role == "wood" or s.role == "stone":
		var n = nearest(s, "tree" if s.role == "wood" else "rock")
		if n != null:
			return {"x": n.x + 0.5 + side, "y": n.y + 0.75, "tx": n.x, "ty": n.y, "kind": s.role}
	if s.role == "food":
		for y in ROWS:
			for x in COLS:
				if grid[y][x].k != "farm": continue
				var used := surv.filter(func(o): return o != s and o.tgt != null and o.tgt.kind == "farm" and o.tgt.tx == x and o.tgt.ty == y).size()
				if used < 2:
					return {"x": x + 0.5 + (0.22 if used else -0.22), "y": y + 0.55, "tx": x, "ty": y, "kind": "farm"}
		var n = nearest(s, "tree")
		if n != null:
			return {"x": n.x + 0.5 + side, "y": n.y + 0.75, "tx": n.x, "ty": n.y, "kind": "forage"}
	var a := randf() * TAU
	var r := 1.2 + randf() * 1.6
	return {"x": CX + 0.5 + cos(a) * r, "y": CY + 0.5 + sin(a) * r, "kind": "wander", "ttl": 3.0 + randf() * 3.0}


# ================= CẬP NHẬT =================
func _process(delta: float) -> void:
	if running and speed > 0.0:
		var dt: float = min(delta, 0.1) * speed
		while dt > 0.0:
			var s: float = min(dt, 0.05)
			step(s)
			dt -= s
			if is_over: break
	_update_night()
	queue_redraw()


func step(dt: float) -> void:
	t += dt
	res.food -= surv.size() * 0.06 * dt
	if res.food <= 0.0:
		res.food = 0.0
		hunger += dt
		if hunger > 12.0 and surv.size() > 0:
			hunger = 0.0
			var idle := surv.filter(func(s): return s.role == "idle")
			kill(idle[0] if idle.size() else surv[0], "chết đói")
	else:
		hunger = 0.0

	if not is_night() and t >= DAY: start_night()
	elif is_night() and t >= NIGHT: start_day()

	if is_night() and spawn_left > 0:
		spawn_t -= dt
		if spawn_t <= 0.0:
			spawn_zombie()
			spawn_left -= 1
			spawn_t = 14.0 / max(wave, 1) + randf() * 0.6

	for s in surv.duplicate(): upd_surv(s, dt)
	for z in zomb: upd_zomb(z, dt)
	# đẩy zombie ra khỏi nhau để không chồng lên một điểm
	for i in zomb.size():
		for j in range(i + 1, zomb.size()):
			var a: Zomb = zomb[i]
			var b: Zomb = zomb[j]
			var d := dist(a.x, a.y, b.x, b.y)
			if d < 0.32 and d > 0.0:
				var p := (0.32 - d) / 2.0
				var ux := (a.x - b.x) / d
				var uy := (a.y - b.y) / d
				a.x += ux * p; a.y += uy * p; b.x -= ux * p; b.y -= uy * p
	zomb = zomb.filter(func(z): return z.hp > 0.0)
	for sh in shots: sh.life -= dt
	shots = shots.filter(func(sh): return sh.life > 0.0)
	for p in parts:
		p.x += p.vx * dt
		p.y += p.vy * dt
		p.vy += 40.0 * dt
		p.life -= dt
	parts = parts.filter(func(p): return p.life > 0.0)
	# ban ngày tự sửa công trình
	if not is_night():
		for row in grid:
			for tl in row:
				if BUILD.has(tl.k) and tl.hp < BUILD[tl.k].hp:
					tl.hp = min(BUILD[tl.k].hp, tl.hp + 2.0 * dt)

	if not is_over and (surv.is_empty() or core_hp <= 0.0): end_game()


func _target_valid(tg: Dictionary) -> bool:
	if not tg.has("tx"): return true
	var tl: Dictionary = grid[tg.ty][tg.tx]
	match tg.kind:
		"wood": return tl.k == "tree" and tl.amt > 0.0
		"stone": return tl.k == "rock" and tl.amt > 0.0
		"farm": return tl.k == "farm"
		"forage": return tl.k == "tree"
		"tower": return tl.k == "tower"
	return true


func upd_surv(s: Surv, dt: float) -> void:
	s.anim += dt
	if s.tgt != null and s.tgt.has("ttl"):
		s.tgt.ttl -= dt
		if s.tgt.ttl < 0.0: s.tgt = null
	if s.tgt == null: s.tgt = pick_target(s)
	var tg: Dictionary = s.tgt
	if not _target_valid(tg):
		s.tgt = null
		return
	var d := dist(s.x, s.y, tg.x, tg.y)
	var sp := 2.2 * dt
	s.working = false
	if d > 0.06:
		var m: float = min(sp, d)
		s.x += (tg.x - s.x) / d * m
		s.y += (tg.y - s.y) / d * m
		s.inside = false
		s.on_tower = false
		return
	s.on_tower = tg.kind == "tower"
	if tg.kind == "home":
		s.inside = true
		return
	if s.hp < 10.0: s.hp = min(10.0, s.hp + 0.3 * dt)
	match tg.kind:
		"wood", "stone":
			var tl: Dictionary = grid[tg.ty][tg.tx]
			var g: float = min((0.3 if tg.kind == "wood" else 0.2) * dt, tl.amt)
			tl.amt -= g
			res[tg.kind] += g
			s.working = true
			_chip(s, Color("#8a5a30") if tg.kind == "wood" else Color("#aaa79d"))
			if tl.amt <= 0.0:
				tl.k = "grass"
				calc_flow()
				retarget()
		"farm":
			res.food += 0.35 * dt
			s.working = true
		"forage":
			res.food += 0.1 * dt
			s.working = true
		_:
			if s.role == "guard": _guard_shoot(s, dt)


func _guard_shoot(s: Surv, dt: float) -> void:
	s.cd -= dt
	if s.cd > 0.0: return
	var rng := 5.0 if s.on_tower else 3.0
	var tgz: Zomb = null
	var bd := rng
	for z in zomb:
		var dd := dist(s.x, s.y, z.x, z.y)
		if dd < bd:
			bd = dd; tgz = z
	if tgz == null: return
	tgz.hp -= 4.0 if s.on_tower else 3.0
	s.cd = 0.9
	shots.append({"a": Vector2(s.x, s.y - 0.3), "b": Vector2(tgz.x, tgz.y - 0.25), "life": 0.1})
	if tgz.hp <= 0.0:
		kills += 1
		_splat(tgz.x, tgz.y, Color("#6b8a4a"))


func _chip(s: Surv, c: Color) -> void:
	if randf() < 0.04:
		var dir := 0.25 if s.tgt.x < s.tgt.tx + 0.5 else -0.25
		parts.append({"x": (s.x + dir) * T, "y": (s.y - 0.3) * T, "vx": randf_range(-10, 10), "vy": -18.0, "life": 0.45, "c": c})


func _splat(x: float, y: float, c: Color) -> void:
	for i in 7:
		parts.append({"x": x * T, "y": (y - 0.2) * T, "vx": randf_range(-25, 25), "vy": -randf() * 40.0, "life": 0.5, "c": c})


func kill(s: Surv, why: String) -> void:
	surv.erase(s)
	_splat(s.x, s.y, Color("#b03a2e"))
	log_msg("Một %s đã %s." % [ROLES[s.role].n.to_lower(), why], "bad")
	retarget()
	roles_changed.emit()


func spawn_zombie() -> void:
	var z := Zomb.new()
	var e := randi() % 4
	if e < 2:
		z.x = randf() * COLS; z.y = ROWS - 0.5 if e == 1 else 0.5
	else:
		z.y = randf() * ROWS; z.x = 0.5 if e == 2 else COLS - 0.5
	z.hp = 5.0 + day * 2.5
	z.max_hp = z.hp
	z.sp = 0.75 + randf() * 0.25 + day * 0.02
	z.ox = randf_range(-0.2, 0.2)
	z.oy = randf_range(-0.2, 0.2)
	z.anim = randf()
	zomb.append(z)


func upd_zomb(z: Zomb, dt: float) -> void:
	z.anim += dt
	# 1) cắn người đang ở ngoài
	for s in surv:
		if not s.inside and not s.on_tower and dist(s.x, s.y, z.x, z.y) < 0.45:
			s.hp -= 4.0 * dt
			z.atk = true
			if s.hp <= 0.0: kill(s, "bị zombie cắn chết")
			return
	z.atk = false
	# 2) đã tới lều trung tâm
	if dist(z.x, z.y, CX + 0.5, CY + 0.5) < 1.1:
		core_hp -= 2.0 * dt
		z.atk = true
		if randf() < 0.04 * dt:
			var ins := surv.filter(func(s): return s.inside)
			if ins.size(): kill(ins[randi() % ins.size()], "bị kéo ra khỏi lều")
		return
	# 3) đi theo bản đồ khoảng cách, phá công trình chắn đường
	var tx := clampi(int(floor(z.x)), 0, COLS - 1)
	var ty := clampi(int(floor(z.y)), 0, ROWS - 1)
	var bd: float = flow[ty * COLS + tx]
	var nb := Vector2i(-1, -1)
	for dv in DIRS:
		var nx: int = tx + dv.x
		var ny: int = ty + dv.y
		if nx < 0 or ny < 0 or nx >= COLS or ny >= ROWS: continue
		var d: float = flow[ny * COLS + nx]
		if d < bd:
			bd = d; nb = Vector2i(nx, ny)
	var gx := CX + 0.5
	var gy := CY + 0.5
	if nb.x >= 0:
		var tl: Dictionary = grid[nb.y][nb.x]
		if BUILD.has(tl.k) and dist(z.x, z.y, nb.x + 0.5, nb.y + 0.5) < 1.2:
			tl.hp -= 5.0 * dt
			z.atk = true
			if tl.hp <= 0.0:
				log_msg("Zombie đã phá hủy %s!" % BUILD[tl.k].n.to_lower(), "bad")
				_splat(nb.x + 0.5, nb.y + 0.5, Color("#7a5a3a"))
				tl.k = "grass"
				calc_flow(); retarget(); refresh_lights(); roles_changed.emit()
			return
		gx = nb.x + 0.5 + z.ox
		gy = nb.y + 0.5 + z.oy
	var d2 := dist(z.x, z.y, gx, gy)
	if d2 < 0.0001: return
	z.face = -1 if gx < z.x else 1
	var m: float = min(z.sp * dt, d2)
	z.x += (gx - z.x) / d2 * m
	z.y += (gy - z.y) / d2 * m


func start_night() -> void:
	phase = "night"; t = 0.0
	wave = 2 + int(floor(day * 1.3 + day * day * 0.06))
	spawn_left = wave
	spawn_t = 1.5
	log_msg("Màn đêm buông xuống — %d zombie đang kéo đến!" % wave, "bad")
	retarget()


func start_day() -> void:
	phase = "day"; t = 0.0; day += 1
	for z in zomb: _splat(z.x, z.y, Color("#e0803a"))
	if zomb.size(): log_msg("Bình minh thiêu rụi %d zombie còn sót lại." % zomb.size())
	zomb.clear()
	core_hp = min(100.0, core_hp + 20.0)
	for s in surv:
		s.hp = 10.0; s.inside = false
	var free := cap() - surv.size()
	if free > 0 and res.food >= surv.size() * 4:
		var n: int = min(free, 1 + (1 if randf() < 0.45 else 0))
		for i in n: add_surv()
		log_msg("Ngày %d. %d người sống sót tìm đến tiền đồn." % [day, n], "good")
	else:
		log_msg("Ngày %d. %s" % [day, "Không còn chỗ ở — hãy xây thêm Nhà." if free <= 0 else "Không ai đến vì thiếu lương thực."])
	retarget()
	roles_changed.emit()


func end_game() -> void:
	is_over = true
	running = false
	var nights := day - 1
	if nights > best:
		best = nights
		_save_best()
	game_over.emit(nights, kills, best)


func _load_best() -> int:
	if not FileAccess.file_exists(SAVE_PATH): return 0
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	return f.get_32() if f else 0


func _save_best() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f: f.store_32(best)


# ================= XÂY DỰNG =================
func afford(k: String) -> bool:
	for r in BUILD[k].cost:
		if res[r] < BUILD[k].cost[r]: return false
	return true


func can_build(x: int, y: int, k: String) -> bool:
	var tl = tile(x, y)
	if tl == null: return false
	if k == "demolish": return BUILD.has(tl.k)
	if max(abs(x - CX), abs(y - CY)) > R or tl.k != "grass" or not afford(k): return false
	for z in zomb:
		if int(z.x) == x and int(z.y) == y: return false
	return true


func place(x: int, y: int) -> void:
	if sel == "" or not can_build(x, y, sel): return
	var tl: Dictionary = grid[y][x]
	if sel == "demolish":
		for r in BUILD[tl.k].cost: res[r] += floor(BUILD[tl.k].cost[r] / 2.0)
		log_msg("Đã phá dỡ %s, hoàn lại một nửa vật liệu." % BUILD[tl.k].n.to_lower())
		tl.k = "grass"
	else:
		for r in BUILD[sel].cost: res[r] -= BUILD[sel].cost[r]
		tl.k = sel
		tl.hp = BUILD[sel].hp
	calc_flow(); retarget(); refresh_lights(); roles_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var p := get_local_mouse_position() / T
		hover = Vector2i(int(floor(p.x)), int(floor(p.y)))
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and running: place(hover.x, hover.y)
		elif event.button_index == MOUSE_BUTTON_RIGHT: sel = ""


# ================= ÁNH SÁNG BAN ĐÊM =================
# CanvasModulate làm tối cả bản đồ, PointLight2D "đục lỗ" sáng quanh lửa trại, tháp, nhà.
func refresh_lights() -> void:
	for l in bld_lights: l.queue_free()
	bld_lights.clear()
	for y in ROWS:
		for x in COLS:
			var k: String = grid[y][x].k
			if k == "tower": bld_lights.append(_new_light(Vector2(x * T + 8, y * T + 5), 0.9, Color("#ffcf8a")))
			elif k == "house": bld_lights.append(_new_light(Vector2(x * T + 8, y * T + 10), 0.4, Color("#ffd36b")))


func darkness() -> float:
	if is_night(): return clampf((NIGHT - t) / 5.0, 0.0, 1.0)
	return clampf((t - (DAY - 6.0)) / 6.0, 0.0, 1.0)


func _update_night() -> void:
	var L := darkness()
	if canvas_mod: canvas_mod.color = Color.WHITE.lerp(Color(0.3, 0.36, 0.55), L)
	fire_light.energy = L * (1.0 + sin(Time.get_ticks_msec() / 90.0) * 0.06)
	for l in bld_lights: l.energy = L * 0.9


# ================= VẼ =================
func _draw() -> void:
	var L := darkness()
	for y in ROWS:
		for x in COLS:
			draw_texture(tex.grass[grid[y][x].v], Vector2(x * T, y * T))
	if sel != "":
		var area := Rect2((CX - R) * T, (CY - R) * T, (2 * R + 1) * T, (2 * R + 1) * T)
		draw_rect(area, Color(1, 0.9, 0.67, 0.09))
		draw_rect(area, Color(1, 0.86, 0.6, 0.35), false, 1.0)
	for y in ROWS:
		for x in COLS:
			var tl: Dictionary = grid[y][x]
			var s = null
			match tl.k:
				"tree": s = tex.tree
				"rock": s = tex.rock
				"core": s = tex.core
				"house": s = tex.house_n if L > 0.4 else tex.house
				"farm", "wall", "tower": s = tex[tl.k]
			if s: draw_texture(s, Vector2(x * T, y * T))
			if BUILD.has(tl.k) and tl.hp < BUILD[tl.k].hp:
				_hp_bar(x * T + 2, y * T + 1, 12, tl.hp / BUILD[tl.k].hp, Color("#d9c27a"))
	# lửa trại
	var fx := CX * T + 12
	var fy := CY * T + 11
	var ft := Time.get_ticks_msec() / 120
	draw_rect(Rect2(fx - 1, fy + 3, 5, 1), Color("#4a3020"))
	for i in 6:
		var h := Sprites.hash01(i, ft)
		var c := Color("#ffe08a") if i < 2 else (Color("#f08a3c") if i < 4 else Color("#c4402a"))
		draw_rect(Rect2(fx + i % 3, fy + 3 - (1 + int(h * 3)), 1, 1 + int(h * 2)), c)
	if core_hp < 100.0: _hp_bar(CX * T + 2, CY * T - 2, 12, core_hp / 100.0, Color("#f08a3c"))
	# nhân vật: sắp xếp theo y để người phía dưới che người phía trên
	var ents := []
	for s in surv:
		if not s.inside: ents.append(s)
	ents.append_array(zomb)
	ents.sort_custom(func(a, b): return a.y < b.y)
	for e in ents:
		var pos := Vector2(round(e.x * T - 3), round(e.y * T - 8))
		if e is Surv:
			var f := int(e.anim * (4 if e.working else 6)) % 2
			var bob := 1 if e.working and f == 1 else 0
			draw_texture(tex.units[e.role][0 if e.working else f], pos + Vector2(0, bob))
			if e.hp < 10.0: _hp_bar(pos.x, pos.y - 2, 6, e.hp / 10.0, Color("#8fbf5a"))
		else:
			var f := int(e.anim * (8 if e.atk else 4)) % 2
			draw_texture((tex.zomb_l if e.face < 0 else tex.zomb)[f], pos)
			if e.hp < e.max_hp: _hp_bar(pos.x, pos.y - 2, 6, e.hp / e.max_hp, Color("#e0563f"))
	for sh in shots:
		draw_line(sh.a * T, sh.b * T, Color("#ffe08a"), 1.0)
	for p in parts:
		draw_rect(Rect2(int(p.x), int(p.y), 1, 1), p.c)
	# bóng mờ khi đặt công trình
	if sel != "" and hover.x >= 0 and hover.x < COLS and hover.y >= 0 and hover.y < ROWS:
		var ok := can_build(hover.x, hover.y, sel)
		if sel != "demolish":
			draw_texture(tex[sel], Vector2(hover.x * T, hover.y * T), Color(1, 1, 1, 0.6))
		draw_rect(Rect2(hover.x * T + 0.5, hover.y * T + 0.5, T - 1, T - 1), Color("#8fbf5a") if ok else Color("#e0563f"), false, 1.0)


func _hp_bar(x: float, y: float, w: float, f: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, 2), Color("#1a1712"))
	draw_rect(Rect2(x, y, max(1.0, round(w * f)), 2), c)
