// 可选离线烘焙。游戏运行只用入库的 PNG。用法：node tools/export_vfx.cjs ../vfx_generator
// 需要 playwright-core 和 Chromium（可通过 BROWSER 指定），生成器版本 9d77d6f。
// 在空白页面只加载程序绘制模块，无网络、角色参考图、本机纹理或预览背景。
const { chromium } = require("playwright-core");
const fs = require("node:fs");
const path = require("node:path");
const source = path.resolve(process.argv[2]);
const dest = process.argv[3] || path.resolve(__dirname, "../assets/fx/arclight");
const modules = ["textures", "art-data", "ink", "slash", "impact", "energy", "elements",
  "field", "fluids", "water", "ice", "motion", "magic", "brush", "earth", "streaks", "fantasy", "engine"];
// 第一个有效判定到来时已经可见。尾帧稀疏采样，避开下一段连击。
const stroke = [1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16];
const burst = [2, 3, 4, 5, 6, 8, 10, 12, 14, 16];
const spark = [2, 3, 5, 7, 9, 11, 13, 16];
const flash = [1, 2, 3, 4, 6, 8, 11, 14];
// 预设、帧宽、采样帧和覆盖的配方。
const effects = {
  cut: ["slash", 320, stroke, {shape: 0, angle: 1, color: "#cb392d", force: 94}],
  lift: ["slash", 320, stroke, {shape: 0, angle: -3, reverse: true, color: "#e24e24", seed: 7}],
  blaze: ["slash", 384, stroke, {shape: 1, angle: -24, color: "#dd4021", reverse: true, force: 96}],
  edge: ["slash", 320, stroke, {shape: 0, angle: -12, color: "#edac45", reverse: true, seed: 5}],
  crescent: ["slash", 320, stroke, {shape: 0, angle: -8, color: "#816ed2", seed: 6}],
  gale: ["slash", 256, [3, 4, 5, 6, 7, 6, 5, 4], {shape: 0, angle: -11, reverse: true, color: "#28b092"}],
  string: ["ring", 192, flash, {shape: 0, color: "#45b781", force: 46}],
  muzzle: ["gunfire", 256, flash, {shape: 0, angle: 0}],
  cannon: ["gunfire", 320, burst, {shape: 1, angle: 0, force: 90}],
  impact: ["hit", 160, spark, {shape: 0, color: "#f4913b", force: 70}],
  critical: ["hit", 224, burst, {shape: 1, color: "#ea4c24", angle: -19, force: 94}],
  pierce: ["hit", 192, spark, {shape: 2, color: "#3db09b", angle: -12}],
  frost: ["ice", 256, burst, {shape: 1, color: "#5cbbdf"}],
  sigil: ["ring", 256, burst, {shape: 1, color: "#9c54c1"}],
  dust: ["smoke-loop", 224, [1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 15, 17], {sustain: false, force: 42, glow: 18, color: "#b79976"}],
  shock: ["ring", 320, burst, {shape: 0, color: "#db8034"}]
};
async function render() {
  const browser = await chromium.launch({headless: true, executablePath: process.env.BROWSER});
  try {
    const page = await browser.newPage({offline: true});
    for (const mod of modules) {
      await page.addScriptTag({path: path.join(source, "src", mod + ".js")});
    }
    fs.mkdirSync(dest, {recursive: true});
    for (const [name, [preset, size, frames, override]] of Object.entries(effects)) {
      const file = path.join(source, "examples", "fantasy-" + preset + ".json");
      const recipe = {...JSON.parse(fs.readFileSync(file, "utf8")).recipe, ...override};
      const png = await page.evaluate(({size, frames, recipe}) => {
        const frame = document.createElement("canvas");
        const atlas = document.createElement("canvas");
        frame.width = frame.height = size;
        atlas.width = size * (frames.length / 2);
        atlas.height = size * 2;
        const ctx = atlas.getContext("2d");
        frames.forEach((n, i) => {
          FX.draw(frame, {...FX.initial, ...recipe}, n);
          ctx.drawImage(frame, (i * size) % atlas.width, i >= frames.length / 2 ? size : 0);
        });
        return atlas.toDataURL("image/png").split(",")[1];
      }, {size, frames, recipe});
      fs.writeFileSync(path.join(dest, name + ".png"), Buffer.from(png, "base64"));
    }
  } finally {
    await browser.close();
  }
}
render().catch(error => { console.error(error); process.exitCode = 1; });
