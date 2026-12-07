// Smoke test cho bản HTML: node tests/smoke.js
// Mở html/index.html bằng Chromium headless, tua nhanh game qua hook window.__tdc
// và kiểm tra các luật cơ bản. Thoát với mã 1 nếu có lỗi.
const { chromium } = require('playwright');
const path = require('path');

const URL = 'file://' + path.resolve(__dirname, '../html/index.html');
const fails = [];
const check = (ok, msg) => { console.log((ok ? '  ✓ ' : '  ✗ ') + msg); if (!ok) fails.push(msg); };

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto(URL);
  await page.click('#ovB');

  // Chạy n giây game theo bước 0.05s (giống vòng lặp thật)
  const run = secs => page.evaluate(s => { for (let i = 0; i < s / 0.05; i++) window.__tdc.step(0.05); }, secs);
  const G = expr => page.evaluate(`(G => ${expr})(window.__tdc.G)`);

  console.log('Khởi tạo');
  check(await G('G.day === 1 && G.phase === "day"'), 'bắt đầu ở ngày 1, ban ngày');
  check(await G('G.surv.length === 5'), 'có 5 người sống sót');
  check(await G('G.grid[8][12].k === "core"'), 'lều trung tâm ở ô (12, 8)');

  console.log('Xây dựng');
  const built = await page.evaluate(() => {
    const t = window.__tdc, G = t.G, wood = G.res.wood;
    t.setSel('farm');
    for (let y = 3; y <= 13; y++) for (let x = 7; x <= 17; x++)
      if (G.grid[y][x].k === 'grass') { t.place(x, y); t.setSel(null); return { k: G.grid[y][x].k, spent: wood - G.res.wood }; }
    return null;
  });
  check(built && built.k === 'farm', 'đặt được Ruộng trong vùng xây');
  check(built && built.spent === 10, 'Ruộng trừ đúng 10 gỗ');
  const outside = await page.evaluate(() => { const t = window.__tdc; t.setSel('wall'); t.G.res.stone = 99; t.place(0, 0); t.setSel(null); return t.G.grid[0][0].k; });
  check(outside !== 'wall', 'không xây được ngoài vùng sáng');

  console.log('Ngày → đêm → ngày');
  await run(51);
  check(await G('G.phase === "night"'), 'sau 50s chuyển sang ban đêm');
  await run(10);
  check(await G('G.zomb.length > 0 || G.kills > 0'), 'zombie xuất hiện trong đêm');
  await run(26);
  check(await G('G.day === 2 && G.phase === "day"'), 'sau 35s đêm sang ngày 2');
  check(await G('G.zomb.length === 0'), 'bình minh xóa hết zombie');

  console.log('Chạy dài');
  await run(85 * 3);
  check(await G('Number.isFinite(G.res.food) && G.res.food >= 0'), 'lương thực không âm, không NaN');

  check(errors.length === 0, 'không có lỗi JavaScript' + (errors.length ? ': ' + errors.join(' | ') : ''));
  await browser.close();
  console.log(fails.length ? `\nTHẤT BẠI: ${fails.length} kiểm tra` : '\nTất cả đều qua');
  process.exit(fails.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
