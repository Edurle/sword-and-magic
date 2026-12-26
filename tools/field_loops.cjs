// 地面循环图集。离线渲染，运行时由 Art 缓存图集，所有尺寸以脚下判定为准。
// 设计坐标 512×288，原点 (256,180)，地面外沿半径 (230,92)。顶部留给直立的火舌、花瓣等。
// 同类轮廓不靠换颜色区分。敌方统一带向内的赤金尖齿，贴地画面中心给脚点留白。
const fs = require("node:fs");
const path = require("node:path");

const looks = {
  inferno:    ["#59202e", "#ff4e19", "#ffa421", "#fff3a2", "flame"],
  astrolabe:  ["#41144f", "#be46ff", "#ff9bef", "#ffffcf", "sigil"],
  voltage:    ["#46234e", "#fd9c1f", "#fff158", "#ffffee", "sigil"],
  stormwell:  ["#351350", "#854cef", "#7ce8ff", "#ffffff", "sigil"],
  briarwind:  ["#103733", "#00b68e", "#8dfa96", "#fffbc2", "wind"],
  induction:  ["#16205a", "#178df6", "#5ce5fb", "#fffac3", "vortex"],
  // 敌方
  sporebed:   ["#3d1c47", "#7b3c96", "#b0e746", "#feffac"],
  thicket:    ["#39203e", "#962849", "#ff6966", "#ffe990"],
  redpetals:  ["#511544", "#dd316d", "#ff84ab", "#fffada"],
  faultline:  ["#39242f", "#d44c21", "#fe9633", "#fff9a0"],
  windcage:   ["#183947", "#229fb0", "#78ffec", "#fffada"],
  toll:       ["#29134e", "#4f42ac", "#46e9d9", "#ffeaaa"],
  bog:        ["#371c36", "#864032", "#e3883c", "#fff6a8"],
  prismbed:   ["#4d1a4d", "#a449df", "#ff88c4", "#ffffc0"]
};

function renderField({name, colors, recipe}) {
  const {sin, cos, PI, floor, pow} = Math;
  const tau = PI * 2;
  const [ink, deep, main, light] = colors;
  const enemy = !recipe;
  const scale = enemy ? 0.75 : 1;
  const make = (w, h) => Object.assign(document.createElement("canvas"), {width: w, height: h});
  const tile = make(512 * scale, 288 * scale);
  const atlas = make(tile.width * 8, tile.height * 2);
  const c = tile.getContext("2d");
  c.scale(scale, scale);
  c.translate(256, 180);
  c.lineCap = "round";
  c.lineJoin = "round";
  const sources = [];
  for (let k = 0; recipe && k < 16; k++) {
    const src = make(320, 320);
    FX.draw(src, {...FX.initial, ...recipe}, Math.round(k * 1.5));
    sources.push(src);
  }
  const rand = i => (Math.imul(i + 5, 1103515245) >>> 0) / 4294967296;
  const wave = (t, k) => (t + k) % 1;
  const p = (a, r = 1) => [230 * cos(a) * r, 92 * sin(a) * r];
  function path(d, fill, stroke, w = 1) {
    const shape = typeof d === "string" ? new Path2D(d) : d;
    if (stroke) { c.lineWidth = w; c.strokeStyle = stroke; c.stroke(shape); }
    if (fill) { c.fillStyle = fill; c.fill(shape); }
  }
  function at(x, y, angle, sx, sy, draw) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.scale(sx, sy);
    draw();
    c.restore();
  }
  function oval(x, y, rx, ry, fill, edge, width) {
    const shape = new Path2D();
    shape.ellipse(x, y, rx, ry, 0, 0, tau);
    path(shape, fill, edge, width);
  }
  function arc(r, a, length, width, edge) {
    const shape = new Path2D();
    shape.ellipse(0, 0, r*230, r*92, 0, a, a+length);
    path(shape, null, edge, width);
  }
  function spark(x,y,k,tint) {
    at(x,y,0,k,k,() => path("M0 -13 Q1 -1 8 0 Q1 1 0 13 Q-1 1 -8 0 Q-1 -1 0 -13", tint));
  }
  function pool(t) {
    const glow = c.createRadialGradient(0,0,0,0,0,230);
    glow.addColorStop(0, ink + "5c");
    glow.addColorStop(0.67, deep + "69");
    glow.addColorStop(0.95, ink + "bb");
    glow.addColorStop(1, deep + "87");
    at(0,0,0,1,0.4,() => oval(0,0,230,230,glow,ink+"ce",6));
    const rim = enemy ? "#ff7961" : main;
    oval(0,0,229,91,null,rim,2.6);
    for(let k=0; k<8; ++k) {
      const a = k*PI/4;
      arc(0.945, a+0.05, 0.67, 1.5, rim+"db");
      arc(0.99, a+t*PI/4, 0.23, 1.8, light);
      if (enemy) {
        const [x,y] = p(a,0.93);
        at(x,y,Math.atan2(230*sin(a),92*cos(a)),1,1,() => {
          path("M-14 0 L8 -8 L5 0 L8 8 Z","#ff4438","#631f2c",3);
          path("M-10 0 L6 -6 L1 0 Z","#fff1b7");
        });
      }
    }
  }
  function cracks(t) {
    for (let k=0; k<13; k++) {
      const a = tau*(k+rand(k*9)*0.45)/13;
      const shape = new Path2D();
      shape.moveTo(...p(a,0.16+0.18*rand(k*23)));
      for(let j=1;j<=6;j++) shape.lineTo(...p(a+(rand(k*117+j*51)-0.5)*0.46,0.12+j*0.138));
      path(shape,null,ink+"bf",6);
      path(shape,null,deep,4);
      path(shape,null,main,1.6+sin(t*tau+k*2));
      const [x,y] = p(a,0.68);
      spark(x,y,0.36+0.28*sin(t*tau+k),light);
    }
  }
  function blaze(frame,t) {
    cracks(t);
    // 沿外圈卷起的火浪。两层互相错开，留下能看见砖面的间隙。
    for (let ring=0;ring<2;ring++) {
      for (let j=0;j<9;j++) {
        const a = tau*(j+t+ring*0.5)/9;
        const r = 0.91-ring*0.31;
        const tongue = new Path2D();
        tongue.moveTo(...p(a,r));
        for(let i=1;i<=18;i++) tongue.lineTo(...p(a+0.038*i,r));
        for(let i=17;i>0;i--){
          const [x,y]=p(a+0.038*i,r);
          const h = sin(i*PI/18)*(14+6*sin(4*i+t*tau*2)+6*sin(5*a+t*tau*2));
          tongue.lineTo(x+0.6*h,y-h);
        }
        path(tongue,deep+"90",main+"be",1.6);
        arc(r,a+0.11,0.38,2.2,light);
      }
    }
    // 同一股火按不同相位沿着地表裂隙窜起，后沿更高。
    const points = [[-51,-65,91],[48,-57,89],[125,-43,87],[-143,-39,114],[-10,-25,80],
      [180,-8,103],[-184,3,93],[68,5,87],[-95,23,97],[152,35,68],[-139,44,71],[33,48,91],[-47,61,62]];
    points.forEach(([x,y,h],i) => {
      const f = sources[(frame + i*7)%16];
      h *= 1 + 0.22*sin(i*11+t*tau);
      const size = Math.min(h*1.43, (y+176)/0.865);
      const heat = c.createRadialGradient(0,0,0,0,0,60);
      heat.addColorStop(0, light+"ce");
      heat.addColorStop(0.4, main+"ac");
      heat.addColorStop(1, deep+"00");
      at(x,y,0,1,0.4,()=>oval(0,0,60,60,heat));
      c.drawImage(f,x-size*0.5,y-size*0.865,size,size);
    });
    for(let i=0;i<39;i++) {
      const u = wave(t,rand(i*19));
      const [x,y] = p(i*2.41,0.4+rand(i*75)*0.5);
      const h = sin(u*PI);
      at(x+u*21,y-u*87,-0.3,h,h,()=>path("M-3 4 Q-1 0 2 -8 L2 3 Z",light,deep,2));
    }
  }
  function bolt(x,y,dx,dy,phase) {
    const wire = new Path2D();
    wire.moveTo(x,y);
    for(let j=1;j<=7;j++) {
      const offset = j===7 ? 0 : sin(j*7.5+phase)*11;
      wire.lineTo(x+dx*j/7+offset, y+dy*j/7-offset*0.58);
    }
    path(wire,null,deep+"94",9);
    path(wire,null,main,4.5);
    path(wire,null,light,1.9);
  }
  function rune(frame,t) {
    const spin = t*tau;
    c.save();
    c.globalAlpha=0.84;
    c.drawImage(sources[frame],-254,-102,508,204);
    c.restore();
    for(let i=0;i<6;i++) {
      const a = spin/6+i*tau/6;
      const [x,y] = p(a,0.8);
      const [ex,ey] = p(a+tau/3,0.8);
      path("M"+x+" "+y+" L"+ex+" "+ey,null,light+"9a",1.3);
      arc(0.86,a+0.15,0.74,2,main);
      const h = 1+0.17*sin(2*spin+2*a);
      oval(x,y,19,7,ink+"d5",light,1.4);
      at(x,y-13*h,0,h,h,() => {
        path("M0 -19 L8 0 L0 13 L-8 0 Z",deep,ink,3);
        path("M0 -19 L8 0 L0 13 L-8 0 Z",null,light,1.7);
        path("M0 -13 L4 0 L0 8 Z",light);
        spark(0,-17,0.7,light);
      });
      if (name!=="astrolabe" && i%2===0) {
        const [tx,ty] = p(a+0.71,0.44);
        bolt(x,y-14,tx-x,ty-y+14,frame*2+i);
      }
    }
    if(name==="astrolabe") {
      for(let j=0;j<8;j++){
        const [x,y]=p(j*PI/4-spin/8,0.59);
        spark(x,y-11,0.9,light);
      }
    } else {
      const [x,y]=p(-spin,0.28);
      bolt(x-19,y-88,19,88,frame*4);
      spark(x,y,1.4,light);
    }
  }
  function swirl(t, petals) {
    for(let k=0;k<3;k++) {
      const a = t*tau/3+k*tau/3;
      const ribbon = new Path2D();
      ribbon.moveTo(...p(a,0.48));
      for(let j=0;j<=20;j++) ribbon.lineTo(...p(a+1.6*j/20,0.48+j*0.023));
      for(let j=20;j>=0;j--) ribbon.lineTo(...p(a+1.6*j/20,0.48+j*0.023-0.105*sin(PI*j/20)));
      path(ribbon,main+"ad",light,1.4);
    }
    for(let i=0;i<18;i++){
      const u = wave(t,rand(i*23));
      const a = i*2.41 + u*2.6;
      const [x,y] = p(a,0.54+rand(i*57)*0.43);
      const size = sin(PI*u)*(0.9+0.5*rand(i*13));
      at(x,y-u*88,a+u*4,size,size,() => {
        path(petals ? "M-12 0 Q2 -16 12 -6 L8 -1 L13 3 Q5 14 -12 0" : "M-16 0 Q0 -11 16 -4 Q5 9 -16 0",main,ink,2);
        path("M-12 0 L7 -3 L-3 1",light);
      });
    }
  }
  function drift(frame,t) {
    c.drawImage(sources[frame],-256,-105,512,210);
    if (name==="briarwind") {
      swirl(t,false);
      return;
    }
    for(let i=0;i<4;i++){
      const a = i*PI/2-t*PI/2;
      const [x,y] = p(a,0.84);
      bolt(x,y,-x*0.72,-y*0.72,frame*3);
      arc(0.84,a,0.55,3,light);
      spark(x,y,1.3,light);
    }
  }
  function bubbles(t) {
    for(let i=0;i<20;i++) {
      const u = wave(t,rand(i*19));
      const [x,y] = p(i*2.41,0.29+rand(i*49)*0.55);
      const k = 0.5+rand(i*39)*0.58;
      oval(x,y,k*31,k*11,deep+"bd",main,1.9);
      const radius = k*17*pow(sin(u*PI),0.6);
      const h = (name==="bog" ? sin(u*PI)*24 : 76*u) * k;
      oval(x,y-h,radius,radius*0.9,deep+"db",main,2);
      oval(x-radius*0.28,y-h-radius*0.34,radius*0.3,radius*0.18,light);
      if (u>0.73) {
        const r = (u-0.73)*80;
        for(let j=-1;j<=1;j++) oval(x+r*j,y-h-r*(2-j*j),3*k,3*k,main);
      }
    }
  }
  function hazard(t) {
    if (name==="sporebed" || name==="bog") return bubbles(t);
    if (name==="redpetals" || name==="windcage") return swirl(t,name==="redpetals");
    if (name==="faultline") cracks(t);
    if (name==="toll") {
      for(let i=0;i<3;i++) {
        const r = (t+i)/3;
        oval(0,-23*r,r*219,r*86,null,main,6*(1-r));
        oval(0,-32*r,r*219,r*86,null,light,2*(1-r));
      }
    }
    for(let i=0;i<14;i++){
      const a = i*2.41;
      const [x,y] = p(a,0.79+0.09*sin(i*9));
      const u = wave(t,rand(i*19));
      const k = 0.4+0.75*sin(PI*u);
      if (name==="toll") {
        spark(x,y-64*u,k*sin(PI*u),light);
        continue;
      }
      oval(x,y,k*24,k*7,ink+"b9",main,1.6);
      at(x,y,0.31*cos(a),i%2?k:-k,k,() => {
        if (name==="thicket") {
          path("M-19 0 Q10 -19 -24 -83 Q4 -65 7 -38 L20 -47 L11 -24 Q17 -10 9 0 Z",deep,ink,4);
          path("M8 0 Q16 -41 -21 -79 Q6 -40 0 -18 L-13 -26 L-3 -14 L-9 0 Z",main);
          path("M-21 -79 Q1 -55 4 -27 Q-3 -57 -21 -79",light);
        } else if (name==="prismbed") {
          path("M-12 2 L-19 -39 L0 -78 L16 -44 L10 -2 Z",deep,ink,3);
          path("M0 -78 L15 -43 L-3 0 L-1 -44 L-18 -39 Z",main);
          path("M0 -78 L4 -46 L-18 -39 Z",light);
          spark(0,-73,0.8,light);
        } else {
          at(0,-40*sin(u*PI),u*PI,sin(u*PI),sin(u*PI),()=>{
            path("M-17 -8 L-8 -20 L13 -11 L21 4 L-8 16 Z",ink,deep,4);
            path("M-17 -8 L-8 -20 L13 -11 L-4 -5 Z",main);
            path("M-4 -5 L13 -11 L21 4 L-8 16 Z",deep);
          });
        }
      });
    }
  }
  for(let frame=0;frame<16;frame++) {
    const t=frame/16;
    c.clearRect(-256,-180,512,288);
    pool(t);
    if (name==="inferno") blaze(frame,t);
    else if (colors[4]==="sigil") rune(frame,t);
    else if (!enemy) drift(frame,t);
    else hazard(t);
    atlas.getContext("2d").drawImage(tile,frame%8*tile.width,floor(frame/8)*tile.height);
  }
  return atlas.toDataURL().split(",")[1];
}

// 裂地震用独立的地表和起手两层。中心留出脚点，碎石从裂口弹起，每半秒落回原处。
// 两张图的尺寸、原点与玩家区域一致。起手只播一次，地面一轮 16 帧，32 fps 对齐伤害。
function renderQuake(opening) {
  const make = (width, height) => Object.assign(document.createElement("canvas"), {width, height});
  const frames = opening ? 12 : 16;
  const atlas = make(512 * frames / 2, 576);
  const tile = make(512, 288);
  const c = tile.getContext("2d");
  c.translate(256, 180);
  c.lineJoin = "round";
  const tau = Math.PI * 2;
  const random = n => (Math.imul(n ^ (n << 9), 0x9e3779b1) >>> 0) / 4294967296;
  function paint(d, color, stroke, width = 1) {
    const shape = new Path2D(d);
    if (stroke) { c.lineWidth = width; c.strokeStyle = stroke; c.stroke(shape); }
    c.fillStyle = color;
    c.fill(shape);
  }
  function place(x, y, angle, sx, sy, draw) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.scale(sx, sy);
    draw();
    c.restore();
  }
  // 主断层贯穿落点。细叉在远端收尖，石面向光一侧留一条断续的浅色切面。
  function split() {
    const cracks = [
      "M-132 24 L-142 41 -159 45 -148 42 -143 53 -150 40 -144 41 -136 25 M-63 31 L-35 28 -23 19 -8 17 -22 21 -31 30 -62 33 M-166 -27 L-137 -25 -126 -17 -147 -25 -166 -25 M14 -28 L-1 -35 -34 -36 -20 -37 -8 -46 -16 -37 2 -38 17 -31 M11 44 L-9 51 -2 73 -14 54 -29 55 -10 49 8 42 M31 27 L62 30 64 44 88 55 59 45 59 32 33 27 M144 -7 L184 -18 219 -20 187 -16 153 -6 M132 43 L108 49 109 72 105 50 93 47 110 46 126 39",
      "M-1 3 L-38 -14 -88 -19 -104 -30 -134 -33 -102 -34 -84 -22 -50 -18 -98 -52 -21 -12 M30 2 L82 0 112 -13 105 -22 117 -12 87 3 107 9 80 3Z",
      "M-230 2 L-172 -10 -164 -5 -116 -11 -95 -3 -33 -9 5 -3 56 -15 76 -12 130 -32 145 -29 190 -48 149 -22 136 -24 93 -6 61 -5 28 4 -16 12 -52 3 -97 6 -118 -5 -161 -1 -174 -6Z",
      "M-30 0 L-67 -20 -62 -26 -119 -50 -133 -49 -163 -65 -129 -54 -111 -55 -50 -27 -54 -21 -8 -4Z",
      "M-2 2 L19 -28 48 -35 43 -57 81 -78 94 -70 120 -76 94 -66 82 -73 51 -55 57 -31 28 -24 11 1Z",
      "M19 0 L80 17 106 10 159 24 178 17 217 31 180 22 158 31 110 18 81 25 50 19 12 10Z",
      "M10 1 L38 30 17 42 71 59 64 68 102 82 55 70 61 61 3 45 21 30 -8 8Z",
      "M-11 6 L-71 35 -68 47 -112 60 -131 74 -118 57 -78 43 -82 32 -38 6Z",
      "M-86 1 L-118 25 -161 26 -195 47 -164 22 -120 19 -107 0Z",
      "M-63 -23 L-47 -48 -68 -61 -62 -77 -92 -83 -58 -79 -62 -63 -40 -49 -55 -22Z",
      "M108 14 L135 42 160 45 149 52 166 63 144 51 152 46 130 45 100 17Z",
      "M-147 -4 L-171 -29 -203 -35 -168 -32 -141 -5 M-76 40 L-37 58 -44 75 -26 90 -49 76 -42 60 -74 48 M51 -34 L112 -42 156 -65 115 -40 48 -29 M136 -26 L163 -8 230 1 161 -5 130 -23"
    ];
    place(0, 2, 0, 1, 1, () => {
      for (const d of cracks) paint(d, "#f4e9cf", "#f4e9cfb8", 1.1);
    });
    for (const d of cracks) paint(d, "#312c38", "#594b4b9c", 1.8);
    paint("M-211 0 L-170 -9 -163 -3 -116 -9 -96 -1 -32 -6 -4 1 -38 0 -96 4 -116 -6 -162 -1 -172 -6Z M21 1 L79 -9 126 -24 93 -7 64 -6Z M-12 7 L-72 35 -75 45 -78 33Z M34 5 L79 18 110 13 153 25 107 17 82 23Z M-4 5 L30 30 11 44 22 29Z", "#756464");
    paint("M-44 2 L-6 -8 41 -4 11 10 -8 16 -28 7Z", "#211e2b");
  }
  function stone() {
    paint("M-14 2 -9 -7 5 -10 13 -4 10 6 -4 9Z", "#514856", "#302b38", 2);
    paint("M-14 2 -9 -7 5 -10 13 -4 2 -1 -6 2Z", "#c5b6a1");
    paint("M-14 2 -6 2 2 -1 -4 9Z", "#897b74");
    paint("M-12 0 -9 -7 5 -10 -7 -5Z", "#fff5dc");
  }
  function dust() {
    paint("M-30 4 Q-18 2 -15 -5 Q-11 -13 -4 -9 Q7 -20 17 -9 Q20 -5 26 -5 Q38 -1 29 4 Q3 12 -30 4", "#9c887a");
    paint("M-27 3 Q-15 1 -14 -6 Q-11 -12 -4 -9 Q6 -20 17 -9 Q20 -5 25 -5 Q34 -4 31 2 L13 0 17 3 Q-5 8 -27 3", "#deceb7");
    paint("M-15 -4 Q-11 -12 -4 -9 Q6 -20 17 -9 Q9 -12 6 -10 L9 -7 Q0 -10 -7 -4 L-5 -7Z", "#fff5df");
  }
  function aftershock(t) {
    const shade = c.createRadialGradient(0, 0, 0, 0, 0, 230);
    shade.addColorStop(0, "#302735aa");
    shade.addColorStop(0.76, "#403b4948");
    shade.addColorStop(1, "#43334900");
    place(0, 0, 0, 1, 0.4, () => { c.fillStyle = shade; c.fillRect(-230, -230, 460, 460); });
    split();
    // 大块石板只翘动，细石受冲击飞离裂隙。所有落点固定，避免循环时地面跟着漂移。
    const lips = [[-191,-7,0.6],[-140,20,0.83],[-108,-11,0.71],[-82,34,1],[-45,-26,0.64],
      [43,-51,0.88],[89,-13,1.1],[155,24,1.03],[38,49,0.73],[130,-25,0.56],[4,6,0.8]];
    lips.forEach(([x,y,size],i) => {
      const lift = Math.sin(Math.PI * Math.min(1,t*2)) * size * 3;
      place(x,y-lift,-0.25 + random(i*32)*0.65,size*(0.8+random(i*49)*0.92),size*0.68,stone);
    });
    for(let i=0; i<24; i++) {
      const a = i * 2.4;
      const r = 0.65 + 0.3 * random(i*7);
      const x = 230 * r * Math.cos(a), y = 92 * r * Math.sin(a);
      const u = Math.max(0, Math.min(1, (t - 0.12 * random(i*13)) * 1.36));
      const h = 4*u*(1-u);
      const size = 0.14 + 0.45 * random(i*29);
      place(x, y, 0, size, size, () => {
        paint("M-14 0 Q-7 -6 14 1 Q6 5 -14 0", "#31243188");
      });
      if (i%3===0 && h>0) {
        c.globalAlpha = h * 0.72;
        place(x*(1+0.12*u),y-5*h,0,size+0.48,h*0.75,dust);
        c.globalAlpha = 1;
      }
      place(x + 8*h*Math.cos(a),y-(10+random(i*53)*32)*h, a+u*tau, size, size, stone);
    }
  }
  function impact(t) {
    // 斧落一瞬压扁尘浪，碎块沿扇面抛出。外层随落地淡去。
    const r = 1-(1-t)**3;
    const h = 4*t*(1-t);
    for(let side of [-1,1]) {
      if (t<0.45) {
        c.globalAlpha = (1-t/0.45)**2;
        place(0,0,0,side*(0.65+r*0.5),1, () => {
          paint("M-10 1 L-44 -120 0 -21 39 -83 19 -11 155 -55 41 -4 213 1 25 10 99 27 14 16 -7 28Z","#fff9e5", "#a08c79", 3);
        });
      }
      for (let j=0;j<10;j++) {
        const key = j*31 + side*13;
        const a = j*0.274 - 1.22 + 0.32 * (random(key) - 0.5);
        const size = 0.38 + 1.11 * random(key*37);
        const distance = (0.75+0.25*random(key*59)) * (0.29+0.71*r);
        c.globalAlpha = (1-t*t)*0.88;
        const x = side*Math.cos(a)*202*distance, y = Math.sin(a)*78*distance - 13*h*random(key*19);
        place(x, y, side*a*0.21, side*size*(0.56+r*0.55), size*(0.15+h*1.17),dust);
        if (j%3!==0) {
          place(x*0.83, y+6, side*a*0.28, side*size*0.94, size*h*0.65,dust);
          place(x*1.04, y-17*h, side*a*0.14, side*size*0.36, size*h*0.34,dust);
        }
      }
    }
    for(let i=0;i<28;i++) {
      const a = i*2.4;
      const distance = (0.64+0.36*random(i*91))*r;
      const size = 0.12+random(i*71)**2*0.97;
      const height = h*(35+random(i*27)*74);
      c.globalAlpha = Math.min(1, 4*(1-t));
      place(213*distance*Math.cos(a), 57*distance*Math.sin(a)-height,a+4*t,size,size,stone);
    }
    c.globalAlpha = 1;
  }
  for (let k=0; k<frames; k++) {
    c.clearRect(-256,-180,512,288);
    if (opening) impact(k/frames);
    else aftershock(k/frames);
    atlas.getContext("2d").drawImage(tile,k%(frames/2)*512,Math.floor(k*2/frames)*288);
  }
  return atlas.toDataURL().split(",")[1];
}

module.exports = async function exportFields(page, source, dest) {
  for (const name of ["quake", "quake_impact"]) {
    const png = await page.evaluate(renderQuake, name === "quake_impact");
    fs.writeFileSync(path.join(dest,name+".png"), Buffer.from(png,"base64"));
  }
  for (const [name,colors] of Object.entries(looks)) {
    let recipe = null;
    if (colors[4]) {
      const file = path.join(source,"examples","fantasy-"+colors[4]+"-loop.json");
      recipe = {...JSON.parse(fs.readFileSync(file,"utf8")).recipe,color:colors[1],shape:0,angle:0};
    }
    const png = await page.evaluate(renderField,{name,colors,recipe});
    fs.writeFileSync(path.join(dest,name+".png"),Buffer.from(png,"base64"));
  }
};
