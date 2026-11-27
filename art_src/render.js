// 把 build/*.svg 渲染成 PNG（透明背景）。用法：node render.js <manifest.json>
// manifest: [{svg, png, w, h}]
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const items = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const it of items) {
    await page.setViewportSize({ width: it.w, height: it.h });
    const svg = fs.readFileSync(it.svg, 'utf8');
    await page.setContent(`<html><body style="margin:0;background:transparent">${svg}</body></html>`);
    await page.screenshot({ path: it.png, omitBackground: !it.opaque, clip: { x: 0, y: 0, width: it.w, height: it.h }, type: it.png.endsWith('.jpg') ? 'jpeg' : 'png', ...(it.png.endsWith('.jpg') ? { quality: 88 } : {}) });
  }
  await browser.close();
  console.log('rendered', items.length);
})();
