// 可选离线烘焙。游戏运行只用入库的 PNG。用法：node tools/export_vfx.cjs ../vfx_generator
// 输出目录后加 --fields-only 只重建地面循环图集，--kit-only 只重建职业扩展图标和四组循环。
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
const cycle = Array.from({length: 12}, (_, i) => 2 * i);
const flight = [4, 5, 6, 7, 8, 7, 6, 5];
const effects = {
  // 星图师。四枚小弹和暗月随判定移动，雷环与余烬跟随区域的寿命。
  cinder: ["missile", 160, flight, {shape: 0, color: "#fa5030", angle: 0, seed: 8}],
  icicle: ["missile", 160, flight, {shape: 1, color: "#67dcff", angle: 0, seed: 3}],
  arcbolt: ["missile", 160, flight, {shape: 1, color: "#ffda52", angle: 0, seed: 6}],
  wisp: ["missile", 160, flight, {shape: 0, color: "#9e51e0", angle: 0, seed: 15}],
  winter: ["ice", 320, burst, {shape: 0, color: "#53bce7", angle: 0}],
  flare: ["explosion", 320, burst, {shape: 1, color: "#f35432", force: 81, angle: 0}],
  orbit: ["sigil-loop", 320, cycle, {shape: 0, color: "#f4b747", angle: 0}],
  eclipse: ["orb-loop", 256, cycle, {shape: 1, color: "#9340cb", force: 85, angle: 0}],
  storm: ["lightning", 256, burst, {shape: 1, color: "#ffce56", angle: 0}],
  gloam: ["hit", 192, spark, {shape: 2, color: "#b760ef", force: 73, angle: 0}],
  coal: ["flame-loop", 256, cycle, {shape: 0, color: "#e45937", angle: 0}],
  echo: ["ring", 320, burst, {shape: 1, color: "#bd71e9", angle: 0}],
  steam: ["ring", 320, burst, {shape: 0, color: "#8fdedc", angle: 0, force: 88}],
  noon: ["explosion", 320, burst, {shape: 2, color: "#ff933a", angle: 0, force: 89}],
  glacier: ["ice", 320, burst, {shape: 2, color: "#7cbef2", angle: 0}],
  midnight: ["ring", 320, burst, {shape: 2, color: "#7a65da", angle: 0}],
  plasma: ["lightning", 320, burst, {shape: 2, color: "#b983ff", angle: 0}],
  polaris: ["ring", 384, stroke, {shape: 1, color: "#ba7ddd", force: 92, angle: 0}],

  backswing: ["slash", 384, stroke, {color: "#f27337"}],
  reaping: ["slash", 384, stroke, {color: "#d72e26"}],
  hook: ["slash", 320, stroke, {shape: 0, angle: 19, color: "#c4353d", reverse: true, seed: 14, force: 73}],
  parting: ["slash", 320, stroke, {shape: 1, angle: 17, color: "#f37735", seed: 5}],
  earthfall: ["ring", 384, [3,4,5,6,7,8,9,10,11,12,14,16], {shape: 0, color: "#ed5e25", force: 95, angle: 0}],
  ram_axe: ["hit", 320, burst, {shape: 2, color: "#ee8d29", force: 62, angle: 0}],
  fault: ["rock", 320, burst, {color: "#cf5430", angle: 0, force: 92}],
  dusk: ["slash", 384, stroke, {shape: 1, angle: -31, color: "#ec3927", seed: 9, force: 98}],
  briar: ["nature", 320, burst, {color: "#3dab64", angle: 0}],
  feather: ["gunfire", 256, flash, {shape: 0, color: "#54be98", angle: 0, force: 55}],
  sun: ["gunfire", 320, burst, {shape: 2, color: "#ffd452", angle: 0, seed: 5, force: 96}],
  piston: ["hit", 256, burst, {shape: 2, angle: 0, color: "#ea752d", force: 90}],
  dynamo: ["lightning", 320, burst, {angle: 0, color: "#77c6ee", shape: 0}],
  salvo: ["gunfire", 256, flash, {shape: 1, color: "#ed6532", angle: 0, force: 62, seed: 1}],
  boiler: ["explosion", 384, burst, {shape: 0, angle: 0, color: "#f27724", force: 90}],
  // 循环画面随区域或飞行物销毁。箭雨每半秒重播一次。
  snare: ["wind-loop", 288, cycle, {angle: 0, color: "#4ad382", force: 68}],
  shower: ["wind-loop", 384, cycle, {angle: 0, color: "#8ae4b6", force: 40}],
  coil: ["vortex-loop", 288, cycle, {color: "#47aadb", angle: 0}],
  whistle: ["missile", 192, flight, {shape: 0, color: "#59ce9a", angle: 0}],
  ray: ["missile", 256, flight, {shape: 1, color: "#ffd448", angle: 0}],
  slug: ["missile", 160, flight, {shape: 0, color: "#e77730", angle: 0}],
  shell: ["missile", 256, flight, {shape: 0, color: "#ff9134", angle: 0}],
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
// 小图标沿用技能的高光与残影，用清晰的剪影区分同一色系的招式。
const icons = {
  moon_hook: ["hook", "M21 16 Q88 7 86 53 Q83 84 38 74 L35 88 L10 53 L54 51 L44 62 Q99 52 21 16"],
  parting_cut: ["parting", "M9 66 L43 39 L39 54 Q73 50 90 23 Q83 67 36 70 L35 84 Z"],
  bridge_breaker: ["fault", "M51 7 L74 8 L48 39 L68 36 L26 87 L40 53 L22 56 Z M10 78 L12 62 L28 65 Z M60 76 L81 50 L85 73 Z"],
  sundering_dusk: ["dusk", "M4 63 Q59 73 78 9 Q72 77 4 63 M18 77 Q70 77 89 32 Q76 84 18 77 M15 26 L80 56 L27 45 Z"],
  wind_snare: ["briar", "M51 87 Q3 69 19 21 L30 38 L46 34 L40 51 L55 67 Q73 50 63 13 Q99 49 51 87 M19 18 Q42 7 48 27 Q30 31 19 18"],
  whistling_arrow: ["whistle", "M16 76 L56 36 L43 29 L85 10 L67 55 L61 42 L22 83 L7 87 Z M12 53 L18 33 L27 42 Z M48 69 L67 63 L61 77 Z"],
  canopy_rain: ["shower", "M19 20 L26 56 L15 53 L34 74 L40 48 L32 53 Z M39 6 L50 65 L38 61 L57 90 L64 56 L56 62 Z M62 14 L72 44 L63 42 L81 64 L85 35 L78 41 Z"],
  sunshaft: ["ray", "M4 64 L61 33 L43 30 L92 15 L64 58 L65 41 L9 72 Z M26 12 L36 31 L25 27 Z M53 67 L65 89 L49 78 Z"],
  boiler_ram: ["piston", "M9 44 L38 30 L55 68 L27 81 Z M40 22 L60 13 L85 61 L63 73 Z M73 18 L89 28 L79 34 Z"],
  magnet_core: ["coil", "M11 37 L38 10 L50 24 L26 49 Q24 77 49 70 L72 45 L86 58 L60 85 Q8 96 11 37 M67 5 L48 43 L61 41 L51 63 L81 26 L68 28 Z"],
  rivet_salvo: ["salvo", "M6 44 L40 11 L55 9 L52 24 L17 55 Z M26 62 L60 28 L76 25 L72 40 L37 72 Z M47 78 L78 48 L91 44 L89 57 L58 89 Z"],
  pressure_cannon: ["boiler", "M6 62 L51 34 L66 60 L22 89 Z M47 23 L59 16 L83 59 L70 67 Z M71 17 L79 3 L80 22 Z M81 27 L95 25 L85 36 Z"],
  frost_step: ["winter", "M6 51 L36 24 L34 39 L57 34 L72 6 L76 34 L93 41 L67 49 L47 77 L46 53 L32 56 L30 72 Z M15 78 L33 72 L27 87 Z"],
  falling_sun: ["flare", "M9 71 Q16 46 32 46 L85 6 L56 57 L89 37 Q74 77 51 83 Q27 92 9 71 M21 71 Q41 83 47 66 Q46 52 33 57 Z"],
  thunder_orbit: ["orbit", "M50 4 L74 4 L52 36 L73 32 L28 91 L42 51 L24 55 Z M7 57 Q2 25 41 19 L33 29 Q14 33 7 57 M85 30 Q102 61 51 79 L64 65 Q81 58 85 30"],
  moon_eater: ["eclipse", "M62 8 Q14 55 81 68 Q39 106 15 60 Q2 22 62 8 M71 13 L75 33 L93 37 L75 41 L70 58 L66 41 L48 36 L66 32 Z"],
  iron_rush: ["ram_axe", "M11 13 Q68 13 89 45 L56 83 L36 87 L61 52 L8 46 L49 36 Z M10 67 L43 57 L31 70 Z"],
  // 重斧的每枚图标沿用动作图集的一帧。追加到旧图标后面，保留其它职业的裁区。
  flame_slash: ["cut", "M14 79 L52 40 L48 36 L61 23 L73 35 L60 48 L56 44 L20 85 Z M43 42 Q31 43 17 31 Q23 13 50 8 Q42 21 53 28 Z M67 47 L77 37 L85 45 L75 55 Z"],
  searing_ground: ["earthfall", "M17 65 L37 56 L22 40 L44 49 L47 20 L55 47 L80 30 L66 54 L89 59 L64 65 L55 87 L48 68 L26 79 L33 66 Z M12 52 L6 38 L20 43 Z M62 23 L71 9 L75 21 Z"],
  shoulder_check: ["impact", "M14 46 Q18 16 47 18 Q73 20 76 47 L65 63 L43 52 L36 39 Z M23 50 L34 46 L40 56 L63 69 L50 80 L31 68 Z M71 18 L87 44 L80 57 L79 38 Z M6 63 L21 58 L22 64 Z"],
  axe_wheel: ["edge", "M9 57 Q7 27 54 24 L47 14 L80 26 L51 43 L55 32 Q24 34 9 57 Z M87 39 Q90 69 42 72 L49 82 L16 70 L45 53 L41 64 Q72 62 87 39 Z"],
  plant_axe: ["shock", "M41 10 L55 10 L53 53 L59 61 L48 72 L37 61 L43 53 Z M32 46 Q0 60 39 70 L42 77 Q-12 63 32 46 Z M64 46 Q96 60 57 70 L54 77 Q108 63 64 46 Z M15 19 L35 35 L26 37 Z M81 19 L61 35 L70 37 Z"],
  sky_splitter: ["lift", "M12 77 Q61 73 63 26 L50 34 L71 5 L87 35 L75 27 Q79 75 12 77 Z M8 59 L39 36 L32 51 Z M47 86 L83 61 L71 79 Z"],
  mountain_fall: ["blaze", "M10 19 L16 12 L51 40 L59 32 L76 45 L61 59 L44 47 Z M39 50 Q48 64 58 63 Q72 62 81 46 Q89 77 56 86 Q34 84 23 64 Z M36 10 L60 23 L47 23 Z M9 34 L32 44 L21 50 Z"]
};

function icon(atlas, size, color, path, index = 3) {
  const c = document.createElement("canvas");
  c.width = c.height = 128;
  const ctx = c.getContext("2d");
  ctx.scale(128 / 96, 128 / 96);
  const bg = ctx.createRadialGradient(48, 50, 0, 50, 50, 63);
  bg.addColorStop(0, color);
  bg.addColorStop(1, "#0d0b1b");
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, 96, 96);
  ctx.globalAlpha = 0.58;
  ctx.drawImage(atlas, size * index, 0, size, size, -12, -12, 120, 120);
  ctx.globalAlpha = 1;
  const symbol = new Path2D(path);
  ctx.lineJoin = "round";
  ctx.lineWidth = 4;
  ctx.strokeStyle = "#28142ac0";
  ctx.stroke(symbol);
  const glint = ctx.createLinearGradient(0, 18, 0, 86);
  glint.addColorStop(0, "#fff0b9");
  glint.addColorStop(0.53, "#fffdf5");
  glint.addColorStop(1, color);
  ctx.fillStyle = glint;
  ctx.fill(symbol);
  ctx.lineWidth = 1.3;
  ctx.strokeStyle = "#fffdde";
  ctx.stroke(symbol);
  return c;
}

// 将风圈压到地面，添一轮有先后落点的箭羽。
function rain(frame, progress) {
  const ctx = frame.getContext("2d");
  const ground = document.createElement("canvas");
  ground.width = ground.height = frame.width;
  ground.getContext("2d").drawImage(frame, 0, 0);
  ctx.clearRect(0, 0, frame.width, frame.height);
  ctx.drawImage(ground, 0, 244, 384, 132);
  for (let i = 0; i < 11; i++) {
    const t = (progress + (i * 0.39) % 0.76) % 1;
    const x = 72 + 25 * i;
    const y = 282 + (i * 31) % 61;
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(-0.17);
    ctx.translate(0, -348 * Math.max(0, 1 - t * 1.4));
    ctx.globalAlpha = Math.min(1, (1 - t) * 4);
    ctx.shadowBlur = 10;
    ctx.shadowColor = "#49fdb6";
    ctx.fillStyle = "#29b58d";
    ctx.fill(new Path2D("M0 0 L-10 -30 L-3 -26 L0 -175 L4 -26 L10 -31 Z"));
    ctx.fillStyle = "#ffffce";
    ctx.fill(new Path2D("M0 -5 L-6 -26 L-2 -22 L0 -138 L2 -22 L6 -26 Z"));
    ctx.restore();
  }
}

// 星图的八道光尖从同一落点张开，保持地面和施法者清晰可见。
function star(frame, index, count) {
  const c = frame.getContext("2d");
  const t = index / count;
  c.save();
  c.translate(frame.width / 2, frame.height / 2);
  const r = (0.26 + 0.71 * Math.sin(Math.min(1, t * 3) * Math.PI / 2)) * frame.width / 2;
  c.globalAlpha = Math.min(1, (1 - t) * 1.45);
  c.shadowColor = "#f2a8ff";
  c.shadowBlur = 9;
  c.lineJoin = "round";
  for (let i = 0; i < 8; i++) {
    const l = i % 2 ? 0.67 * r : r;
    c.beginPath();
    c.moveTo(0, -l * 0.31);
    c.lineTo(-l * 0.074, -l * 0.54);
    c.lineTo(0, -l);
    c.lineTo(l * 0.074, -l * 0.54);
    c.closePath();
    c.fillStyle = i % 2 ? "#feffef" : "#ffe2a6";
    c.fill();
    c.strokeStyle = "#bc64c9";
    c.lineWidth = 1.6;
    c.stroke();
    c.rotate(Math.PI / 4);
  }
  c.restore();
}

// 女战士的斧刃。震地的触点固定，冲肩的金边随向前的惯性展开；两条动作共用线条和高光。
function axe(frame, name, i, count) {
  const source = document.createElement("canvas");
  const size = source.width = source.height = frame.width;
  source.getContext("2d").drawImage(frame, 0, 0);
  const c = frame.getContext("2d");
  c.clearRect(0, 0, size, size);
  c.save();
  c.scale(size / 384, size / 384);
  const t = i / (count - 1);
  const envelope = Math.min(1, (1 - t) * 2.3);
  const fill = (shape, ink, weight, line = "#581c29") => {
    const path = new Path2D(shape);
    if (weight) {
      c.strokeStyle = line;
      c.lineWidth = weight;
      c.stroke(path);
    }
    c.fillStyle = ink;
    c.fill(path);
  };
  c.lineJoin = "round";
  if (name === "earthfall") {
    // 先落斧，后铺开地裂环。外圈始终贴地，末帧只剩碎星。
    c.drawImage(source, -22, 192, 428, 203);
    c.save();
    c.translate(182, 294);
    c.globalAlpha = envelope;
    for (let k = 0; k < 12; ++k) {
      const dir = k % 2 ? 1 : -1;
      const r = 26 + ((k * 77) % 120);
      const h = 30 + ((k * 53) % 90);
      const x = dir * r * (0.4 + t * 0.74);
      const y = -h * (0.2 + 2.4 * t - 2.9 * t * t);
      c.save();
      c.translate(x, y);
      c.rotate(dir * (1.7 * t + 0.33));
      c.scale(1.1 - 0.7 * t, 1.1 - 0.7 * t);
      fill("M-3 4 L0 -14 L4 -3 L1 9Z", k % 3 ? "#ffe794" : "#ff8550", 1.8);
      c.restore();
    }
    if (i < 7) {
      c.scale(1 - t * 1.18, (i ? 1.0 : 0.85) * (1 - t * 1.45));
      c.shadowColor = "#ff6329";
      c.shadowBlur = 10;
      fill("M-110 -272 Q15 -192 12 -52 L63 -118 L30 -28 L116 -58 L58 -5 L-71 4 L-136 -63 L-49 -30 L-83 -114 L-40 -84 Q-37 -174 -110 -272", "#e94420df", 4);
      c.shadowBlur = 0;
      fill("M-90 -242 Q5 -147 1 -45 L40 -79 L17 -22 L90 -43 L33 -5 L-42 -2 L-113 -51 L-25 -19 L-61 -85 L-24 -62 Q-29 -166 -90 -242", "#ffbd44");
      fill("M-65 -192 Q-10 -112 -6 -44 L14 -53 L4 -21 L56 -33 L2 0 L-60 -30 L-15 -20 Q-28 -140 -65 -192", "#fffce0");
    }
    c.restore();
  } else {
    c.globalAlpha = envelope;
    c.save();
    c.translate(213 + 48 * t, 189);
    c.scale(0.71 + 0.29 * Math.min(1, i / 2), 0.74 + 0.28 * Math.sin(Math.PI * t));
    c.shadowColor = "#ff912c";
    c.shadowBlur = 9;
    fill("M-136 -134 Q26 -126 87 -19 L119 0 L82 15 Q41 103 -100 133 Q-23 95 9 48 L-172 68 L-13 18 L-192 -6 L-18 -29 L-148 -86 L4 -62 Q-44 -107 -136 -134", "#e864248c", 3);
    c.shadowBlur = 0;
    fill("M-122 -129 Q43 -100 86 -12 L110 0 L77 11 Q35 110 -98 131 Q8 88 43 13 L-191 -6 L33 -18 Q13 -80 -122 -129", "#ffa133", 1.5);
    fill("M-88 -114 Q49 -74 76 -6 L102 0 L70 7 Q28 94 -72 120 Q20 78 54 8 L-155 -5 L57 -10 Q23 -79 -88 -114", "#fff5bd");
    fill("M-130 -85 L-12 -53 L27 -28 L-1 -33 Z M-178 70 L31 25 L-23 54 Z", "#ffec84");
    fill("M20 -77 L83 0 L20 68 L47 3 Z", "#fffce5", 2, "#ffbf40");
    c.restore();
    c.drawImage(source, 162 + t * 36, 78, 218, 218);
  }
  c.restore();
}

// 斧刃的两次水平扫击。第一段从身后起弧，第二段回到身前，拖尾逐渐收尖。
function sweep(frame, progress, rear) {
  const g = frame.getContext("2d");
  const u = progress;
  const extent = Math.min(1, 0.48 + u * 1.6) * (1 - Math.pow(u, 4));
  g.clearRect(0, 0, frame.width, frame.height);
  g.save();
  g.translate(192, 192);
  if (rear) g.scale(-1, 1);
  g.rotate(rear ? 0.2 : -0.12);
  const end = (rear ? -0.17 : 0.02) + Math.PI * (0.05 + 0.95 * (1 - (1-u)**2));
  function sliver(radius, offset, width, color, length, lag) {
    g.beginPath();
    for (const side of [-1, 1]) {
      for (let j = 0; j <= 72; ++j) {
        const t = (side < 0 ? j : 72 - j) / 72;
        const a = end - length * extent * t - lag;
        const w = width * Math.sin(Math.PI * t ** 0.63) * (1 - u*u);
        const r = radius + side * w;
        g.lineTo(Math.cos(a) * r, Math.sin(a) * (radius * 0.37 + side * w) + offset);
      }
    }
    g.closePath();
    g.fillStyle = color;
    g.fill();
  }
  g.globalAlpha = 1 - u**3;
  const len = rear ? 2.75 : 4.75;
  sliver(143, -5, 28, "#e1332544", len, 0.14);
  sliver(155, 0, 16, "#a71932", len, 0.06);
  sliver(157, 2, 13, "#f15032", len, 0.03);
  sliver(168, 5, 7, "#ffad43", len, 0);
  sliver(169, 6, 4, "#fff9ca", len * 0.93, 0.04);
  sliver(122, -5, 4, "#ffe992", len * 0.64, 0.25);
  sliver(183, 4, 1.6, "#fff195", len * 0.6, 0.6);
  g.restore();
}

// 两套图标都给技能表生成独立的 AtlasTexture，裁区与 realm_art.json 对齐。
function writeIcon(name, sheet, x, y) {
  const region = [
    '[gd_resource type="AtlasTexture" load_steps=2 format=3]', '',
    '[ext_resource type="Texture2D" path="res://assets/fx/arclight/' + sheet + '.png" id="1_sheet"]', '',
    '[resource]', 'atlas = ExtResource("1_sheet")',
    'region = Rect2(' + x + ', ' + y + ', 128, 128)', 'filter_clip = true', ''
  ];
  fs.writeFileSync(path.join(dest, "icons", name + ".tres"), region.join("\n"));
}

async function render() {
  const browser = await chromium.launch({headless: true, executablePath: process.env.BROWSER});
  try {
    const page = await browser.newPage({offline: true});
    for (const mod of modules) {
      await page.addScriptTag({path: path.join(source, "src", mod + ".js")});
    }
    fs.mkdirSync(dest, {recursive: true});
    const kitOnly = process.argv.includes("--kit-only");
    if (!kitOnly) {
      await require("./field_loops.cjs")(page, source, dest);
      if (process.argv.includes("--fields-only")) return;
    }
    await page.addScriptTag({content: icon.toString() + "\n" + rain.toString() + "\n" + star.toString() + "\n" + axe.toString() + "\n" + sweep.toString()});
    // 图标四列，每边留两像素间距。技能原图引用同一张图集的裁区。
    fs.mkdirSync(path.join(dest, "icons"), {recursive: true});
    await require("./kit_loops.cjs")(page, source, dest, writeIcon);
    if (kitOnly) return;
    const grid = await page.evaluateHandle(rows => {
      const canvas = document.createElement("canvas");
      canvas.width = 132 * 4;
      canvas.height = 132 * rows;
      return canvas;
    }, Math.ceil(Object.keys(icons).length / 4));
    for (const [name, [preset, size, frames, override]] of Object.entries(effects)) {
      const file = path.join(source, "examples", "fantasy-" + preset + ".json");
      const recipe = {...JSON.parse(fs.readFileSync(file, "utf8")).recipe, ...override};
      const match = Object.entries(icons).find(([, [sheet]]) => sheet === name);
      const i = match ? Object.keys(icons).indexOf(match[0]) : -1;
      const x = 2 + (i % 4) * 132, y = 2 + Math.floor(i / 4) * 132;
      const png = await page.evaluate(({size, frames, recipe, name, path, grid, x, y}) => {
        const frame = document.createElement("canvas");
        const atlas = document.createElement("canvas");
        frame.width = frame.height = size;
        atlas.width = size * (frames.length / 2);
        atlas.height = size * 2;
        const ctx = atlas.getContext("2d");
        frames.forEach((n, i) => {
          if (name === "backswing" || name === "reaping") sweep(frame, i/(frames.length-1), name === "backswing");
          else FX.draw(frame, {...FX.initial, ...recipe}, n);
          if (name === "earthfall" || name === "ram_axe") axe(frame, name, i, frames.length);
          if (name === "shower") rain(frame, i / frames.length);
          if (["polaris", "steam", "echo", "midnight"].includes(name)) {
            // 地面法阵留出中心，避免遮住脚点。
            const layer = frame.getContext("2d");
            const mask = layer.createRadialGradient(size/2, size/2, size*0.06, size/2, size/2, size*0.34);
            mask.addColorStop(0, "#0000");
            mask.addColorStop(1, "#000f");
            layer.save();
            layer.globalCompositeOperation = "destination-in";
            layer.fillStyle = mask;
            layer.fillRect(0, 0, size, size);
            layer.restore();
          }
          if (name === "polaris") star(frame, i, frames.length);
          ctx.drawImage(frame, (i * size) % atlas.width, i >= frames.length / 2 ? size : 0);
        });
        if (path) grid.getContext("2d").drawImage(icon(atlas, size, recipe.color, path), x, y);
        return atlas.toDataURL().split(",")[1];
      }, {size, frames, recipe, name, path: match?.[1][1], grid, x, y});
      fs.writeFileSync(path.join(dest, name + ".png"), Buffer.from(png, "base64"));
      if (match) writeIcon(match[0], "techniques", x, y);
    }
    const png = await grid.evaluate(c => c.toDataURL().split(",")[1]);
    fs.writeFileSync(path.join(dest, "techniques.png"), Buffer.from(png, "base64"));
  } finally {
    await browser.close();
  }
}
render().catch(error => { console.error(error); process.exitCode = 1; });
