# Tiền Đồn Cuối

Game base-builder sinh tồn mini (lấy cảm hứng từ Final Outpost), có 2 bản dùng chung luật chơi:
- `html/index.html` — HTML + JavaScript, canvas, pixel art vẽ bằng code.
- `godot/` — Godot 4.3+, GDScript. Mở bằng cách Import `godot/project.godot`.

## Quy trình làm việc với subagent
Phiên chính là "người điều phối": subagent không gọi được nhau, nên phiên chính chuyển kết quả từ agent này sang agent kia.

1. **planner** (Opus): lên kế hoạch cho tính năng mới hoặc lỗi khó → trả kế hoạch.
2. **coder** (Sonnet): làm theo kế hoạch, sửa cả hai bản.
3. **reporter** (Haiku): tóm tắt diff, đọc log lỗi, báo kết quả test.
4. Lỗi coder sửa hỏng 2 lần → quay lại planner.

Việc nhỏ, rõ ràng (đổi một con số, sửa typo) thì phiên chính tự làm hoặc giao thẳng coder, không cần planner.

## Quy ước
- Đổi luật chơi/chỉ số ở bản này thì phải đổi ở bản kia.
- Chỉ số hiện tại: ngày 50s, đêm 35s; lương thực tiêu hao 0.06/người/giây; ruộng 0.35/s;
  số zombie mỗi đêm = 2 + floor(day*1.3 + day²*0.06); máu zombie = 5 + day*2.5.
- Trả lời bằng tiếng Việt.
