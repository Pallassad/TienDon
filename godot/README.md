# Tiền Đồn Cuối — bản Godot 4

Game base-builder sinh tồn mini, cùng luật chơi với bản HTML.

## Mở project
1. Cài Godot **4.3** trở lên (bản Standard, không cần .NET).
2. Trong Project Manager bấm **Import**, chọn file `project.godot` trong thư mục này.
3. Bấm **Run** (F5).

## Cấu trúc
```
project.godot        cấu hình: 1280x720, lọc texture "Nearest" cho pixel art
main.tscn            scene gốc, chỉ có 1 node gắn main.gd
scripts/
  sprites.gd         vẽ toàn bộ pixel art bằng code (Image.set_pixel)
  world.gd           logic game + vẽ bản đồ (_draw), ánh sáng ban đêm
  main.gd            dựng giao diện bằng code, nối signal với world
```

## Bản HTML và bản Godot khác nhau ở đâu
| HTML (JavaScript) | Godot (GDScript) |
|---|---|
| `<canvas>` + `ctx.drawImage` | `_draw()` + `draw_texture` |
| Lớp phủ tối + `destination-out` để làm sáng | `CanvasModulate` + `PointLight2D` |
| `requestAnimationFrame` | `_process(delta)` |
| Object `{x, y, role}` | inner class `Surv`, `Zomb` |
| Nút HTML, `addEventListener` | `Button` + `pressed.connect(...)` |
| `localStorage` lưu kỷ lục | `FileAccess` ghi vào `user://best.save` |

## Hướng nâng cấp tiếp
- Tách `Surv`/`Zomb` thành scene riêng (`CharacterBody2D` + `AnimatedSprite2D`) khi muốn có animation phức tạp hơn.
- Dùng `TileMapLayer` cho mặt đất thay vì vẽ từng ô trong `_draw()`.
- Thêm âm thanh bằng `AudioStreamPlayer`.
