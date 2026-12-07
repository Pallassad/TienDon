# sprites.gd — Toàn bộ pixel art được vẽ bằng code (không cần file ảnh).
# Mỗi hàm tạo một Image 16x16 (hoặc 6x8 cho nhân vật) rồi đổi thành ImageTexture.
extends RefCounted


static func hash01(x: int, y: int, k: int = 0) -> float:
	# Hàm băm cố định: cùng (x, y, k) luôn ra cùng một số trong [0, 1)
	var n: int = (x * 374761393 + y * 668265263 + k * 1442695041) & 0xFFFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
	n = n ^ (n >> 16)
	return float(n & 0xFFFFFF) / 16777216.0


static func new_img(w: int = 16, h: int = 16) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)


static func px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


static func rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			px(img, xx, yy, c)


static func disc(img: Image, cx: float, cy: float, r: float, c: Color, ry: float = -1.0) -> void:
	if ry < 0.0:
		ry = r
	for y in range(int(floor(cy - ry)), int(cy + ry) + 1):
		for x in range(int(floor(cx - r)), int(cx + r) + 1):
			var dx := (x + 0.5 - cx) / r
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				px(img, x, y, c)


static func from_rows(rs: Array, pal: Dictionary) -> Image:
	var img := new_img(rs[0].length(), rs.size())
	for y in rs.size():
		var line: String = rs[y]
		for x in line.length():
			var ch := line[x]
			if pal.has(ch):
				px(img, x, y, Color(pal[ch]))
	return img


static func tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


# ---------- Từng loại sprite ----------

static func grass(v: int) -> Image:
	var img := new_img()
	img.fill(Color("#4a5a2e"))
	for i in 256:
		var x := i % 16
		var y := i / 16
		var r := hash01(x, y, v + 1)
		if r < 0.08: px(img, x, y, Color("#5b6d37"))
		elif r < 0.14: px(img, x, y, Color("#3e4c26"))
		elif r < 0.16: px(img, x, y, Color("#6e7c42"))
		elif v == 3 and r < 0.24: px(img, x, y, Color("#5a5233"))
	return img


static func tree() -> Image:
	var img := new_img()
	disc(img, 8, 14.5, 5, Color(0, 0, 0, 0.28), 1.5)
	for y in range(10, 15):
		px(img, 7, y, Color("#4a3020"))
		px(img, 8, y, Color("#5e3d27"))
	disc(img, 8, 7, 6, Color("#1f3a22"), 5.5)
	disc(img, 7.2, 6.2, 4.6, Color("#2d5230"), 4.2)
	disc(img, 6.4, 5, 2.6, Color("#3f6b3a"), 2.2)
	for i in 9:
		px(img, 3 + int(hash01(i, 1) * 10), 2 + int(hash01(i, 2) * 9), Color("#4d7f45"))
	return img


static func rock() -> Image:
	var img := new_img()
	disc(img, 8, 13.8, 6.5, Color(0, 0, 0, 0.28), 1.5)
	disc(img, 8, 10, 6, Color("#5d5d5a"), 4.2)
	disc(img, 7.3, 9, 4.8, Color("#7a7a74"), 3.2)
	disc(img, 6.5, 8, 2.4, Color("#99978e"), 1.4)
	for p in [Vector2i(10, 10), Vector2i(11, 11), Vector2i(10, 12)]:
		px(img, p.x, p.y, Color("#4a4a47"))
	return img


static func house(lit: bool) -> Image:
	var img := new_img()
	rect(img, 2, 14, 13, 2, Color(0, 0, 0, 0.28))
	rect(img, 2, 7, 12, 8, Color("#7c5a3a"))
	for y in range(8, 15, 2):
		rect(img, 2, y, 12, 1, Color("#6a4b30"))
	rect(img, 2, 7, 1, 8, Color("#8f6b47"))
	for y in range(1, 8):
		rect(img, 7 - y, y, 2 * y + 2, 1, Color("#6e3326"))
		rect(img, 7 - y, y, y + 1, 1, Color("#8b4535"))
	rect(img, 7, 10, 3, 5, Color("#2a1c12"))
	var win := Color("#ffd36b") if lit else Color("#2b2620")
	rect(img, 4, 9, 2, 2, win)
	rect(img, 11, 9, 2, 2, win)
	return img


static func farm() -> Image:
	var img := new_img()
	rect(img, 1, 2, 14, 13, Color("#5a3f26"))
	for y in range(4, 15, 3):
		rect(img, 1, y + 1, 14, 1, Color("#4a321e"))
		rect(img, 1, y, 14, 1, Color("#6b4d30"))
		for x in range(2, 15, 3):
			px(img, x, y - 1, Color("#8fb052"))
			px(img, x, y, Color("#5c8236"))
	var fence := Color("#8a6a45")
	rect(img, 0, 1, 16, 1, fence)
	rect(img, 0, 1, 1, 15, fence)
	rect(img, 15, 1, 1, 15, fence)
	rect(img, 0, 15, 16, 1, fence)
	return img


static func wall() -> Image:
	var img := new_img()
	rect(img, 0, 14, 16, 2, Color(0, 0, 0, 0.3))
	rect(img, 0, 3, 16, 12, Color("#6f6c64"))
	var mortar := Color("#4b4943")
	for y in range(3, 15, 4):
		rect(img, 0, y + 3, 16, 1, mortar)
		var o := 0 if ((y - 3) / 4) % 2 == 1 else 4
		for x in range(o, 16, 8):
			rect(img, x, y, 1, 3, mortar)
	rect(img, 0, 3, 16, 1, Color("#8d8a80"))
	return img


static func tower() -> Image:
	var img := new_img()
	rect(img, 2, 14, 13, 2, Color(0, 0, 0, 0.3))
	rect(img, 3, 6, 2, 9, Color("#4e3520"))
	rect(img, 11, 6, 2, 9, Color("#4e3520"))
	for i in 6:
		px(img, 5 + i, 8 + i, Color("#5e4029"))
		px(img, 10 - i, 8 + i, Color("#5e4029"))
	rect(img, 1, 4, 14, 3, Color("#7a5636"))
	rect(img, 1, 4, 14, 1, Color("#916a44"))
	for x in range(1, 15, 3):
		rect(img, x, 2, 2, 2, Color("#5a3c24"))
	return img


static func core() -> Image:
	var img := new_img()
	rect(img, 1, 13, 14, 3, Color(0, 0, 0, 0.3))
	for y in range(2, 14):
		var w := int(round((y - 2) * 0.6)) + 1
		rect(img, 8 - w, y, w, 1, Color("#b8a57e"))
		rect(img, 8, y, w, 1, Color("#9a8762"))
	for y in range(8, 14):
		var w := int(round((y - 8) * 0.45))
		rect(img, 8 - w, y, w * 2 + 1, 1, Color("#3a2a1a"))
	px(img, 8, 0, Color("#5e4029")); px(img, 8, 1, Color("#5e4029"))
	px(img, 9, 0, Color("#c4523a")); px(img, 10, 0, Color("#c4523a")); px(img, 9, 1, Color("#c4523a"))
	return img


static func unit(role_color: String, guard: bool, frame: int) -> Image:
	var legs := ["..pp..", "..pp.."] if frame == 1 else [".p..p.", ".p..p."]
	var rs := ["..hh..", "..ss..", ".cccc.", "s.cc.s", "..cc..", "..pp..", legs[0], legs[1]]
	return from_rows(rs, {"h": "#9aa3ab" if guard else "#3a2a1e", "s": "#d6a77a", "c": role_color, "p": "#3b3a40"})


static func zombie(frame: int) -> Image:
	var rs := ["..gg..", "..gr..", ".tttgg", ".ttt..", "..tt..", "..dd..",
		"..dd.." if frame == 1 else ".d..d.", "..dd.." if frame == 1 else ".d...d"]
	return from_rows(rs, {"g": "#7d9a5a", "r": "#e0402c", "t": "#4f4a5c", "d": "#2f2d33"})


static func demolish_icon() -> Image:
	var img := new_img()
	for i in range(3, 13):
		rect(img, i, i, 2, 2, Color("#e0563f"))
		rect(img, 15 - i, i, 2, 2, Color("#e0563f"))
	return img
