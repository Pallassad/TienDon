// Kiểm tra bản Godot không có lỗi script: node tests/godot-check.js
// Cần Godot 4.3+. Nếu lệnh "godot" không có trong PATH, đặt biến GODOT trỏ tới file chạy, ví dụ:
//   PowerShell: $env:GODOT="C:\Tools\Godot_v4.3-stable_win64_console.exe"; node tests/godot-check.js
// Trên Windows nên dùng bản *_console.exe để thấy được output.
const { spawnSync } = require('child_process');
const path = require('path');

const GODOT = process.env.GODOT || 'godot';
const PROJECT = path.resolve(__dirname, '../godot');
const BAD = /SCRIPT ERROR|Parse Error|Compile Error|Failed to load script|Invalid call|Invalid access|ERROR:/;

function run(label, args) {
  console.log(`> ${label}`);
  const r = spawnSync(GODOT, ['--headless', '--path', PROJECT, ...args], { encoding: 'utf8', timeout: 120000 });
  if (r.error) { console.error(`Không chạy được "${GODOT}": ${r.error.message}`); process.exit(2); }
  const out = (r.stdout || '') + (r.stderr || '');
  const bad = out.split('\n').filter(l => BAD.test(l));
  bad.forEach(l => console.log('  ✗ ' + l.trim()));
  return bad.length;
}

// 1) import để Godot quét script và tài nguyên, 2) chạy game ~2 giây (120 frame) rồi thoát
const n = run('import', ['--import']) + run('chạy 120 frame', ['--quit-after', '120']);
console.log(n ? `\nTHẤT BẠI: ${n} dòng lỗi` : '\nKhông có lỗi script');
process.exit(n ? 1 : 0);
