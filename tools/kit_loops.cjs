// 职业扩展图集。与旧图标共用描边、金色顶光和格距，改动本组不会让旧图标移位。
// 每条依次是生成器底纹、主色、独立剪影。剪影设计坐标为 96×96。
const fs = require("node:fs");
const path = require("node:path");
const symbols = {
  reed_step: ["wind-loop", "#30ae8c", "M7 52 L36 28 L33 44 L64 40 L48 50 L63 56 L33 57 L39 72 Z M45 9 Q67 10 71 29 L87 42 L81 53 L75 53 Q70 80 46 86 Q81 54 45 9Z M41 25 L41 12 L57 34 Z M55 63 L42 84 L43 67 Z"],
  pin_feather: ["gunfire", "#4bcc93", "M6 58 L32 45 L52 38 L38 29 L91 23 L57 66 L57 47 L32 56 L20 72 L7 77 L16 61 Z M6 34 L25 30 L41 38 L24 43 Z M42 64 L54 59 L44 73 L29 78 Z"],
  twin_fang: ["nature", "#51bd77", "M8 70 Q34 50 44 26 L33 24 L58 7 L52 40 L48 34 Q34 60 8 70Z M13 83 Q50 65 70 45 L59 42 L89 31 L73 64 L72 53 Q47 79 13 83 Z"],
  hawk_rise: ["wind-loop", "#239f92", "M9 19 Q31 33 53 29 L41 21 L51 10 L71 12 L83 25 L67 21 Q75 37 63 50 L47 65 L67 62 L28 87 L37 65 L20 68 L43 49 Q23 49 14 39 L30 39 Q11 31 9 19Z M67 53 Q80 43 85 32 Q88 53 67 53Z"],
  wind_hunt: ["ring", "#22b992", "M34 7 L44 15 L49 34 L54 15 L64 7 L59 33 L53 40 L53 52 L68 42 L49 81 L29 42 L44 52 L44 40 L38 34 Z M27 61 Q-1 74 41 79 L44 86 Q-15 80 27 61 Z M70 61 Q98 74 57 79 L54 86 Q111 80 70 61 Z"],
  wild_hunt: ["missile", "#d5a02f", "M10 77 L60 28 L46 29 L88 7 L68 49 L68 35 L18 85 Z M7 53 L34 19 L26 18 L53 8 L39 35 L39 25 Z M38 88 L71 57 L61 57 L88 43 L78 70 L76 62 Z M16 12 L20 22 L15 26 L9 23 Z"],
  stoke: ["hit", "#da692d", "M8 60 L24 43 L54 74 L39 89 Z M27 36 L36 21 L46 26 L53 43 L66 43 L70 54 L57 68 Z M41 16 L51 9 L65 34 L55 38 Z M57 9 L68 13 L79 34 L71 42 Z M76 18 L85 24 L89 38 L81 42 Z"],
  bleed_step: ["smoke-loop", "#4295bd", "M6 48 L36 21 L30 39 L45 35 L45 60 L30 57 L36 75 Z M50 29 L61 33 L61 63 L50 68 Z M66 34 L87 17 L83 31 L69 40 Z M66 45 L92 41 L83 52 L66 51 Z M67 56 L89 67 L84 79 L68 65 Z"],
  arc_welder: ["lightning", "#258cda", "M10 70 L31 46 L49 63 L24 86 Z M31 39 L37 32 L63 58 L55 64 Z M44 34 L54 25 L60 27 L69 38 L60 49 Z M62 22 L73 5 L71 20 L89 14 L79 26 L90 32 L75 33 Z M16 22 L31 24 L22 34 Z M68 68 L85 69 L74 78 Z"],
  piston_lift: ["gunfire", "#e38335", "M14 22 L48 6 L82 22 L74 35 L22 35 Z M37 41 L59 41 L59 63 L37 63 Z M23 69 L73 69 L68 84 L28 84 Z M10 64 L20 42 L30 59 L20 54 Z M66 59 L76 42 L86 64 L76 54 Z"],
  flywheel: ["vortex-loop", "#269fb5", "M42 17 L64 6 L62 21 L84 19 L77 36 L91 42 L76 54 L87 70 L68 68 L64 88 L49 76 L30 90 L30 73 L11 76 L19 57 L5 50 L21 39 L10 24 L31 26 L32 10 Z M48 27 A21 21 0 1 0 48 69 A21 21 0 1 0 48 27 Z M48 35 L61 48 L48 61 L35 48 Z"],
  emergency_brake: ["explosion", "#cf5928", "M12 65 A40 40 0 1 1 84 65 L73 60 A28 28 0 1 0 23 60 Z M38 50 A10 10 0 0 0 58 54 L72 25 L42 44 Z M42 68 L54 68 L54 77 L67 77 L64 87 L31 87 L28 77 L42 77 Z M35 34 L39 41 L27 39 L26 32 Z M43 24 L53 24 L48 35 Z"],
  rune_lance: ["sigil-loop", "#974bda", "M11 77 L35 51 L18 43 L32 39 L42 45 L48 36 L45 26 L85 9 L69 49 L59 46 L51 54 L57 66 L51 79 L44 60 L18 85 Z M57 38 L69 25 L57 31 Z M21 9 L25 20 L36 24 L24 26 L21 37 L18 26 L7 24 L18 20 Z M79 58 L82 68 L92 70 L83 74 L79 84 L75 73 L66 70 L76 67Z"],
  ink_skip: ["shadow-loop", "#7e45be", "M5 48 L46 14 L41 31 Q69 23 85 36 Q54 35 47 42 Q65 40 73 53 Q49 47 36 59 L48 76 Z M68 55 Q77 77 62 75 Q52 72 68 55 Z M80 47 Q92 41 88 53 Q81 60 80 47Z M46 73 Q56 88 43 86 Q38 84 46 73Z"],
  rimefire: ["ice", "#7958ce", "M27 68 Q6 63 12 41 Q15 29 32 10 L29 31 L42 20 Q51 39 38 48 L38 37 Q19 54 27 68Z M61 26 L65 48 L83 39 L74 55 L91 60 L74 65 L83 82 L65 73 L59 90 L54 73 L36 81 L46 64 L31 59 L47 55 L42 46 L55 48 Z"],
  eclipse_pair: ["orb-loop", "#a142ae", "M52 12 A32 32 0 0 0 18 64 Q16 18 65 40 Q74 25 52 12 Z M44 84 A32 32 0 0 0 78 32 Q80 78 31 56 Q22 71 44 84 Z M48 37 L52 44 L59 48 L52 52 L48 59 L44 52 L37 48 L44 44 Z M73 7 L76 15 L84 18 L76 21 L73 29 L70 21 L62 18 L70 15Z M21 66 L24 74 L32 77 L24 80 L21 88 L18 80 L10 77 L18 74Z"]
};

function renderIcons(items) {
  const frame = document.createElement("canvas");
  frame.width = frame.height = 256;
  const grid = document.createElement("canvas");
  grid.width = grid.height = 528;
  for (const {recipe, shape, x, y} of items) {
    FX.draw(frame, {...FX.initial, ...recipe}, 5);
    grid.getContext("2d").drawImage(icon(frame, frame.width, recipe.color, shape, 0), x, y);
  }
  return grid.toDataURL().split(",")[1];
}

// 各层都按归一化相位采样，最后一帧不重复首帧。箭尖、铆钉和锯齿的转向独立于游戏的朝向翻转。
function renderLoop({name, w, h, frames}) {
  const {PI, sin, cos} = Math;
  const tau = 2 * PI;
  const make = (width, height) => Object.assign(document.createElement("canvas"), {width, height});
  const tile = make(w * 2, h * 2);
  const atlas = make(w * frames / 2, h * 2);
  const c = tile.getContext("2d");
  c.scale(2, 2);
  c.translate(w/2, name === "saw_orbit" ? 180 : h/2);
  c.lineJoin = "round";
  c.lineCap = "round";

  function paint(shape, color, edge, line = 1) {
    const path = typeof shape === "string" ? new Path2D(shape) : shape;
    if (edge) {
      c.strokeStyle = edge;
      c.lineWidth = line;
      c.stroke(path);
    }
    if (color) {
      c.fillStyle = color;
      c.fill(path);
    }
  }
  function at(x, y, angle, sx, sy, render) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.scale(sx, sy);
    render();
    c.restore();
  }
  function oval(x, y, rx, ry, color, edge, line) {
    const p = new Path2D();
    p.ellipse(x, y, rx, ry, 0, 0, tau);
    paint(p, color, edge, line);
  }
  function glow(x, y, rx, ry, color) {
    at(x, y, 0, rx, ry, () => {
      const g = c.createRadialGradient(0, 0, 0, 0, 0, 1);
      g.addColorStop(0, color);
      g.addColorStop(1, color.slice(0, 7) + "00");
      c.fillStyle = g;
      c.fillRect(-1, -1, 2, 2);
    });
  }
  function gleam(x, y, size, color, angle = 0) {
    at(x, y, angle, size, size, () => paint("M0 -15 Q1 -1 10 0 Q1 1 0 15 Q-1 1 -10 0 Q-1 -1 0 -15Z", color));
  }
  function trail(t, x, length, height, color) {
    for (let j = 0; j < 15; ++j) {
      const u = (t + j * 0.618) % 1;
      const f = sin(PI * u);
      const y = (j % 2 ? -1 : 1) * height * (0.33 + 0.6 * f) * (0.72 + 0.21 * sin(j*17 + u*3));
      at(x - length*u, y, 0.1*cos(4*j + u*6), f, f, () => {
        if (j % 3) paint("M-16 0 L0 -1.4 L3 0 L-3 1.2 Z", color);
        else gleam(0, 0, 0.45 + 0.16 * sin(j), color);
      });
    }
  }

  // 羽箭。前端的金色翼尖与轴心保持固定，翎羽向后掠动，风带擦过主刃。
  function arrow(t) {
    const phase = t * tau;
    const ink = "#123641", jade = "#25d7b7", mint = "#b1ffdc", gold = "#ffce60";
    glow(-3, 0, 118, 55 + sin(phase)*6, "#18debba0");
    trail(t, 59, 164, 45, "#f5ffc5");
    for (const side of [-1, 1]) {
      const lift = 4 * sin(phase + side);
      at(0, 0, 0, 1, side, () => {
        paint(`M44 -6 Q12 -39 -106 ${-28 + lift} Q-29 -26 3 -8 L-78 -17 Q-19 1 27 4 Z`, "#4bffdb88");
        paint(`M65 -8 Q16 -43 -92 ${-27 + lift} Q-3 -36 36 -10 Z`, "#cffff7");
        at(-28, -7, 0, 1, 1 + 0.12 * sin(phase + side), () => {
          paint("M16 1 L-17 1 Q-52 -1 -80 -36 L-46 -26 L-55 -36 Q-18 -29 2 -8 Z", "#168f87", ink, 3);
          paint("M-76 -34 Q-29 -17 4 -4 C-22 -23 -49 -24 -76 -34 M-49 -33 Q-23 -29 -1 -11 Q-34 -20 -49 -33", mint);
          paint("M-72 -29 Q-54 -17 -30 -10 L-45 -10 Z", gold);
        });
        paint("M-30 -7 Q4 -12 26 -31 L13 -16 L31 -21 L18 -4 Z", jade, ink, 2.6);
        paint("M-23 -7 Q7 -15 26 -31 L3 -10 Z", "#efffff");
      });
    }
    paint("M-116 0 L0 -6 L37 0 L0 6Z", mint, ink, 3);
    paint("M-117 0 H9 L-10 3Z", "#ffffff");
    paint("M90 0 L4 -32 L14 -13 L-11 -8 L-21 0 L-11 8 L14 13 L4 32Z", gold, ink, 4);
    paint("M86 0 L8 -28 L23 -6 L-4 0 L23 6 L8 28 Z", "#10726d");
    paint("M100 0 L21 -17 L33 -5 L-1 0 L33 5 L21 17Z", jade, ink, 3);
    paint("M100 0 L21 -17 L33 -5 L-1 0 Z M100 0 L21 17 L42 7 Z", "#fdfff5");
    paint("M17 0 L0 -10 L-15 0 L0 10 Z", "#ffe394", ink, 2);
    paint("M10 0 L0 -6 L-9 0 L0 6 Z", "#0c8b81");
    gleam(0, 0, 0.72 + 0.19 * sin(phase), "#ffffef");
    gleam(42 + 20 * cos(phase), -9 + 4 * cos(phase), 0.7 + 0.3 * sin(phase), "#ffffe3", 0.21);
  }

  // 纹章枪使用低饱和银白，保留明暗层次给运行时的属性染色。纹章环在枪尾侧立自转。
  function spear(t) {
    const phase = tau * t;
    const ink = "#27223e", mid = "#9e9cb1", edge = "#edefff", white = "#ffffff";
    glow(-2, 0, 121, 66, "#edddffaa");
    trail(t, 10, 116, 44, edge);
    paint("M-117 0 L-5 -13 L39 0 L-5 13Z M-96 -23 L-11 -10 L14 -4 Z M-97 20 L-6 7 L2 3Z", "#dfdbff90");
    const ring = (front) => {
      const start = front ? -PI/2 : PI/2;
      for (const r of [0.78, 1]) {
        const path = new Path2D();
        path.ellipse(-23, 0, 17*r, 55*r, 0, start, start + PI);
        paint(path, null, ink, 3.5);
        paint(path, null, white, 1.8);
      }
      for (let i = 0; i < 12; ++i) {
        const a = phase/3 + i*tau/12;
        if ((cos(a) >= 0) !== front) continue;
        const x = 15*cos(a), y = 49*sin(a);
        at(-23 + x, y, Math.atan2(15*sin(a), 49*cos(a)), 1, 1, () => {
          if (i % 2) paint("M-3 0 L0 -5 L3 0 L0 5 Z", white, ink, 1.2);
          else paint("M-4 5 L0 -5 L4 5", null, white, 1.7);
        });
      }
    };
    ring(false);
    paint("M-112 0 L-43 -6 L29 -7 L47 0 L29 7 L-43 6Z", mid, ink, 3);
    paint("M-112 0 L-43 -6 H29 L44 0 Z", white);
    paint("M-83 0 L-66 -8 L-49 0 L-66 8 Z", white, ink, 2);
    paint("M-75 0 L-66 -4 L-57 0 L-66 4 Z", ink);
    ring(true);
    // 卫锷与尖端之间留一块深色负形，飞快掠过时也能辨出枪尖。
    paint("M-16 0 L-2 -11 L-11 -35 L17 -13 L27 -9 L27 9 L17 13 L-11 35 L-2 11 Z", mid, ink, 3);
    paint("M-11 -35 L17 -13 L23 -9 L3 -13 Z M-11 35 L17 13 L23 9 L3 13 Z", white);
    paint("M-4 0 L25 -22 L97 0 L25 22Z", edge, ink, 4);
    paint("M-4 0 L25 -22 L36 -4 L97 0 L25 22Z", mid);
    paint("M0 0 L26 -14 L78 0 L26 14Z", ink);
    paint("M8 0 L26 -9 L95 0 L26 9Z", white);
    paint("M17 0 L26 -5 L48 0 L26 5Z", mid);
    gleam(26, 0, 1.15 + 0.3 * sin(phase), white);
    gleam(-23, -54, 0.78 + 0.2 * cos(phase), white, 0.1);
    gleam(-23, 54, 0.63 - 0.2 * sin(phase), white, 0.1);
  }

  // 铆钉：烧红的钉头、铜箍、短尾焰。放电在铜箍和焊点间折跳，不随机重抽整条线。
  function rivet(t) {
    const phase = tau * t;
    const ink = "#401d33", copper = "#c45226", hot = "#ff9227", white = "#fffdd7";
    glow(-4, 0, 84, 58, "#ff5427ac");
    trail(t, 33, 104, 38, "#ffc548");
    for (const side of [-1, 1]) {
      at(0, 0, 0, 1, side, () => {
        const k = 9 * sin(2*phase + side * 2);
        paint(`M6 1 L-89 0 L-54 ${-8+k*0.23} L${-70+k} -16 L-41 -15 L-55 -27 L-11 -16 Z`, "#e43518", "#802539", 1.8);
        paint(`M-9 1 L${-83+Math.abs(k)} 0 L-26 -7 L-59 ${-18-k*0.3} L-16 -10 Z`, hot);
        paint("M-15 0 L-60 0 L-14 -6 Z", white);
      });
    }
    paint("M-25 -16 L21 -15 L46 -7 L54 0 L46 7 L21 15 L-25 16Z", copper, ink, 5);
    paint("M-19 -14 H22 L45 -7 L52 0 L14 7 L-19 4Z", hot);
    paint("M-12 -9 H29 L45 -6 L52 0 L21 -3 L-12 -4Z", white);
    for (const x of [-29, -11]) {
      at(x, 0, 0, 1, x === -29 ? 1 : 0.84, () => {
        paint("M-7 -13 L-2 -21 L7 -21 L11 -13 V13 L7 21 H-2 L-7 13 Z", "#91442d", ink, 3);
        paint("M-7 -12 L-2 -20 H6 L11 -12Z M-6 9 H10 L7 14 H-4Z", "#ffac48");
        paint("M-6 -11 H10 V-6 H-6Z", white);
      });
    }
    glow(39, 0, 42, 35, "#ffbb22cf");
    paint("M13 -2 L53 -5 L72 0 L52 5 L13 2 Z", hot);
    paint("M20 0 L48 -3 L71 0 L48 3 Z", white);
    for (const side of [-1, 1]) {
      at(0, 0, 0, 1, side, () => {
        const k = 7 * sin(phase * 2 + side), l = 9 * cos(phase + side * 2);
        const d = `M-26 -17 L${-35+k} ${-27+l} L-8 -24 L${-4+k} ${-39+l} L21 -21 L${25+l} ${-29-k} L48 -7 L56 0`;
        paint(d, null, "#008eef80", 7);
        paint(d, null, "#46dcff", 3.3);
        paint(d, null, "#f2ffff", 1.45);
        gleam(-4+k, -39+l, 0.45 + 0.12 * sin(phase), white, 0.5);
      });
    }
    gleam(51, 0, 1.1 + 0.3 * cos(phase * 2), white, 0.22);
  }

  // 齿轨贴地，三个轮子沿椭圆依次擦过。每轮仅走一段 120°，首尾由下一个轮子接续。
  function saw(t) {
    const ink = "#122940", steel = "#5484a5", cyan = "#4df4f6", edge = "#eaffff", gold = "#ffbc54";
    const phase = t * tau;
    function band(rx, ry, angle, span, width, color) {
      const arc = new Path2D();
      arc.ellipse(0, 0, rx, ry, 0, angle, angle+span);
      paint(arc, null, color, width);
    }
    // 两层镂空齿轨，中心给脚点和阴影留白。
    oval(0, 0, 204, 79, null, "#08182a60", 18);
    oval(0, 0, 228, 91, null, ink, 3.8);
    oval(0, 0, 228, 91, null, cyan, 1.6);
    for (let j = 0; j < 12; ++j) {
      const a = j * tau/12 - phase/12;
      band(214, 84, a, 0.44, 7, "#1e5770d1");
      band(214, 84, a, 0.44, 2, "#7ed6e7");
      band(168, 59, a + 0.18, 0.34, 2.4, "#46eaf9bb");
      const x = 217 * cos(a), y = 86 * sin(a);
      at(x, y, 0, 1, 0.4, () => at(0, 0, a, 1, 1, () => {
        paint("M-10 -9 L9 -12 L14 -5 V5 L9 12 L-10 9 Z", steel, ink, 3);
        paint("M-8 -7 L8 -10 L13 -5 L-8 3Z", edge);
        oval(2, 0, 4, 4, gold, ink, 2);
      }));
    }
    for (let j = 0; j < 3; ++j) {
      const a = (phase + j*tau) / 3;
      for (let k = 0; k < 7; ++k) {
        const tail = a - (k + 1)*0.17;
        band(185, 70, tail, 0.18, 21-2.7*k, "#00baff5c");
        band(185, 70, tail, 0.18, 7-k, cyan);
        band(197, 73, tail, 0.18, 3.8-0.5*k, edge);
      }
      const x = 185*cos(a), y = 70*sin(a);
      glow(x, y-3, 57, 36, "#18cffac0");
      at(x, y-8, 0, 1, 0.61, () => {
        const cut = new Path2D();
        for (let i = 0; i < 9; ++i) {
          const theta = tau/9*i + phase*2/9;
          cut.lineTo(cos(theta)*34, sin(theta)*34);
          cut.lineTo(cos(theta+0.42)*45, sin(theta+0.42)*45);
          cut.lineTo(cos(theta+0.37)*32, sin(theta+0.37)*32);
        }
        cut.closePath();
        at(0, 7, 0, 1, 1, () => paint(cut, "#376581", ink, 5));
        paint(cut, edge, ink, 4.8);
        for (let i = 0; i < 9; ++i) {
          const theta = tau/9*i + phase*2/9;
          at(0, 0, theta, 1, 1, () => {
            paint("M32 0 L33 11 L23 9Z", steel);
            paint("M36 2 L45 18 L37 12Z", "#88ebf1");
          });
        }
        oval(0, 0, 28, 28, "#22647e", ink, 4);
        oval(0, 0, 24, 24, null, cyan, 3.3);
        for (let i = 0; i < 6; ++i) {
          at(0, 0, i*tau/6 + phase/3, 1, 1, () => paint("M6 -5 L21 -4 L21 3 L6 5Z", steel, ink, 2.6));
        }
        oval(0, 0, 13, 13, "#b9652c", ink, 4);
        oval(-1, -3, 11, 10, gold);
        oval(-1, -3, 6, 5, ink);
        gleam(2, -13, 0.8, "#fff6bc");
      });
      // 金属擦过外轨。火星沿切线向后，不遮住角色。
      for (let i = 0; i < 7; ++i) {
        const u = (t + i * 0.357) % 1;
        const r = 1 + 0.12 * sin(PI*u);
        const theta = a - u * 0.45;
        const k = sin(PI*u);
        const px = 197*r*cos(theta), py = 74*r*sin(theta) - (29 + 13*cos(3*i))*k - 9;
        at(px, py, 0.39*cos(theta) + i, k, k, () => {
          paint("M-3 0 L0 -11 L3 0 L0 4Z", gold, "#83361d", 1.5);
          paint("M-1 0 L0 -9 L1 0 L0 3Z", "#fffbe1");
        });
      }
    }
  }

  const draw = {hunt_arrow: arrow, rune_spear: spear, rivet_arc: rivet, saw_orbit: saw}[name];
  for (let k = 0; k < frames; ++k) {
    c.clearRect(-w, -h, w*2, h*2);
    draw(k / frames);
    atlas.getContext("2d").drawImage(tile, k % (frames/2)*w, Math.floor(k*2/frames)*h, w, h);
  }
  return atlas.toDataURL().split(",")[1];
}

module.exports = async function exportKit(page, source, dest, writeIcon) {
  const items = Object.entries(symbols).map(([id, [preset, color, shape]], i) => {
    const file = path.join(source, "examples", "fantasy-" + preset + ".json");
    const recipe = {...JSON.parse(fs.readFileSync(file, "utf8")).recipe, color, seed: i + 5};
    return {id, recipe, shape, x: 2 + i % 4 * 132, y: 2 + Math.floor(i / 4) * 132};
  });
  const png = await page.evaluate(renderIcons, items);
  fs.writeFileSync(path.join(dest, "kit.png"), Buffer.from(png, "base64"));
  for (const {id, x, y} of items) writeIcon(id, "kit", x, y);
  for (const [name, w, h, frames] of [
    ["hunt_arrow", 256, 256, 12], ["rune_spear", 256, 256, 12],
    ["rivet_arc", 192, 192, 12], ["saw_orbit", 512, 288, 16]
  ]) {
    const data = await page.evaluate(renderLoop, {name, w, h, frames});
    fs.writeFileSync(path.join(dest, name + ".png"), Buffer.from(data, "base64"));
  }
};
