# Tiền Đồn Cuối

Game base-builder sinh tồn mini (lấy cảm hứng từ Final Outpost), có 2 bản dùng chung luật chơi:
- `html/index.html` — HTML + JavaScript, canvas, pixel art vẽ bằng code.
- `godot/` — Godot 4.3+, GDScript. Mở bằng cách Import `godot/project.godot`.

## Quy trình làm việc với subagent
Phiên chính là "người điều phối": subagent không gọi được nhau, nên phiên chính chuyển kết quả từ agent này sang agent kia.

1. **planner** (Opus): lên kế hoạch cho tính năng mới hoặc lỗi khó → trả kế hoạch.
2. **coder** (Sonnet): làm theo kế hoạch, sửa cả hai bản, chạy test.
3. **reporter** (Haiku): chạy test, tóm tắt diff, đọc log lỗi.
4. Lỗi mà coder sửa hỏng 2 lần → quay lại planner.

Việc nhỏ, rõ ràng (đổi một con số, sửa typo) thì phiên chính tự làm hoặc giao thẳng coder, không cần planner.

## Cách test
Lần đầu: `npm install` rồi `npx playwright install chromium`.

| Lệnh | Kiểm tra gì |
|---|---|
| `npm test` | Bản HTML: mở `html/index.html` bằng Chromium headless, tua game qua hook `window.__tdc`, kiểm tra khởi tạo, xây dựng, chuyển ngày/đêm, lương thực không âm, không có lỗi JS |
| `npm run test:godot` | Bản Godot: chạy `godot --headless --import` rồi `--quit-after 120`, báo các dòng `SCRIPT ERROR`/`Parse Error`/`ERROR:`. Nếu `godot` không có trong PATH thì đặt biến `GODOT` (xem đầu `tests/godot-check.js`) |

Sửa code xong phải chạy test của bản đã sửa. Thêm luật chơi mới thì thêm một `check(...)` vào `tests/smoke.js`.

## Quyền hạn
`.claude/settings.json` chặn `rm`, `git checkout/restore/reset/clean/push` cho **mọi** agent, kể cả phiên chính. Muốn xóa file hay hoàn tác git thì người dùng tự làm. Lệnh test và `git status/diff/log` được chạy không cần hỏi.

## Bảng chỉ số
**Quy tắc: đổi bất kỳ con số nào dưới đây ở code thì phải sửa ở CẢ 2 bản VÀ cập nhật bảng này trong cùng lần sửa.**
Vị trí ghi theo tên biến/hàm (không dùng số dòng vì sẽ lệch). Godot dùng tên snake_case tương ứng.

### Thời gian và khởi đầu
| Chỉ số | Giá trị | HTML | Godot |
|---|---|---|---|
| Ngày / đêm | 50s / 35s | `DAY`, `NIGHT` | `DAY`, `NIGHT` |
| Bản đồ, vùng xây | 24×16 ô, lều ở (12,8), bán kính xây 6 ô | `COLS`, `ROWS`, `CX`, `CY`, `R` | như HTML |
| Tài nguyên đầu | 20 gỗ, 6 đá, 40 lương thực | `newGame()` | `new_game()` |
| Dân đầu | 5 người: 2 gỗ, 1 đá, 1 nông dân, 1 lính | `newGame()` | `new_game()` |
| Sức chứa | 5 + 3 × số Nhà | `cap()` | `cap()` |
| Máu lều | 100, hồi +20 mỗi bình minh | `newGame()`, `startDay()` | `new_game()`, `start_day()` |

### Công trình (`B` ở HTML, `BUILD` ở Godot)
| Công trình | Giá | Máu | Tác dụng |
|---|---|---|---|
| Nhà | 15 gỗ | 40 | +3 sức chứa |
| Ruộng | 10 gỗ, 2 đá | 25 | 2 chỗ cho nông dân |
| Tường | 4 đá | 70 | Chặn zombie (zombie đi vòng hoặc phá) |
| Tháp canh | 12 gỗ, 6 đá | 50 | 2 chỗ cho lính, tầm 5, sát thương 4 |

Phá dỡ hoàn 50% (làm tròn xuống). Ban ngày công trình tự hồi 2 máu/giây.

### Kinh tế (HTML `updSurv()`, `step()` · Godot `upd_surv()`, `step()`)
| Chỉ số | Giá trị |
|---|---|
| Đốn gỗ | 0.3 gỗ/giây; mỗi cây 30 gỗ, cạn thì mất cây |
| Đào đá | 0.2 đá/giây; mỗi tảng 40 đá |
| Nông dân ở ruộng / hái lượm | 0.35 / 0.1 lương thực/giây |
| Tiêu hao | 0.06 lương thực/người/giây (cả ngày lẫn đêm) |
| Đói | lương thực = 0 quá 12 giây → chết 1 người (ưu tiên người rảnh) |
| Người mới (bình minh) | 1–2 người (45% ra 2) nếu còn chỗ và lương thực ≥ 4 × dân số |

### Chiến đấu (HTML `updSurv()`, `spawnZombie()`, `updZomb()`, `startNight()` · Godot `_guard_shoot()`, `spawn_zombie()`, `upd_zomb()`, `start_night()`)
| Chỉ số | Giá trị |
|---|---|
| Số zombie mỗi đêm | 2 + floor(day×1.3 + day²×0.06), rải đều trong ~14 giây đầu |
| Máu zombie | 5 + day×2.5 |
| Tốc độ zombie | 0.75–1.0 + day×0.02 ô/giây |
| Lính dưới đất | tầm 3 ô, 3 sát thương, hồi chiêu 0.9s |
| Lính trên tháp | tầm 5 ô, 4 sát thương, không bị cắn |
| Zombie cắn người | 4 máu/giây (người có 10 máu) |
| Zombie phá công trình | 5 máu/giây |
| Zombie ở lều | −2 máu lều/giây, mỗi giây 4% kéo 1 người trong lều ra giết |
| Bình minh | zombie còn sót bị thiêu hết |

## Quy ước
- Đổi luật chơi/chỉ số ở bản này thì phải đổi ở bản kia (và bảng trên).
- Trả lời bằng tiếng Việt.
