// 离线锻造图标。node tools/forge_icons.cjs [输出目录]，默认写入 assets/。
// 只依赖 playwright-core 和 Chromium（可用 BROWSER 指定）。不读本地图像或外部素材。
// 旧格单图为 40 像素道具、128 像素技能。每格 192 像素，四周各留 3 像素。
const fs = require("node:fs");
const path = require("node:path");
const {chromium} = require("playwright-core");

function paint() {
  const canvas = size => Object.assign(document.createElement("canvas"), {width: size, height: size});
  const master = canvas(768);
  const c = master.getContext("2d", {willReadFrequently: true});
  const dark = "#271422", light = "#fff7cf", ivory = "#fffce8";
  // 从迎光面到背光面。金属在阴面保留一条反光，以免轮廓融进深底。
  const gold = ["#fffde5","#ffe095","#e19844","#9c5029","#512333"];
  const brass = ["#ffefbd","#f7bb68","#b76129","#74372b","#351c29"];
  const copper = ["#fff0ca","#ffa371","#de5830","#813438","#431932"];
  const steel = ["#fffefe","#ece6e4","#a192a0","#5e526b","#2b243e"];
  const iron = ["#efe7db","#96a2b6","#515973","#322c46","#1b192d"];
  const leather = ["#fada96","#cb8653","#84432c","#492431","#2b1526"];
  const ruby = ["#ffffd9","#ff9475","#fb2b39","#a10b30","#460e29"];
  const aqua = ["#efffff","#84f7ff","#199cdb","#154486","#181737"];
  const jade = ["#efffc5","#77ffd4","#1ac6a4","#087264","#132f3b"];
  const leaf = ["#ffffdc","#ecff65","#8acf27","#228238","#104231"];
  const amber = ["#ffffda","#ffef61","#ff9922","#e33d11","#81192c"];
  const violet = ["#fff5fc","#f2bcff","#be53fc","#6326bb","#2a1550"];
  const navy = ["#f0ffff","#89caff","#4b6ff4","#342e97","#151443"];
  const grad = (x,y,u,v,...colors) => {
    const g = c.createLinearGradient(x,y,u,v);
    colors.forEach((col,i) => g.addColorStop(i/(colors.length-1),col));
    return g;
  };
  const silk = (a,x,y,u,v) => grad(x,y,u,v,a[1],a[2],a[3],a[4]);
  const alloy = (a,x,y,u,v) => grad(x,y,u,v,a[3],a[1],a[0],a[2],a[3],a[4],a[2]);
  const path = p => typeof p === "string" ? new Path2D(p) : p;
  function group(x,y,angle,fn,sx=1,sy=sx) {
    c.save();
    c.translate(x,y);
    c.rotate(Math.PI*angle/180);
    c.scale(sx,sy);
    fn();
    c.restore();
  }
  function line(p,color,width=1) {
    c.lineWidth = width;
    c.strokeStyle = color;
    c.stroke(path(p));
  }
  function fill(p,color) {
    c.fillStyle = color;
    c.fill(path(p),"evenodd");
  }
  function plate(p,color,rim=light,weight=1.7) {
    p = path(p);
    line(p,dark,weight*2.4);
    line(p,rim,weight);
    fill(p,color);
  }
  function ellipse(x,y,rx,ry=rx) {
    const p = new Path2D();
    p.ellipse(x,y,rx,ry,0,0,2*Math.PI);
    return p;
  }
  function clip(p,fn) {
    c.save();
    c.clip(path(p),"evenodd");
    fn();
    c.restore();
  }
  function gleam(x,y,r) {
    group(x,y,18,() => {
      const g = c.createRadialGradient(0,0,0,0,0,1);
      g.addColorStop(0,"#fff9cbcc");
      g.addColorStop(1,"#fff6af00");
      fill(ellipse(0,0,1),g);
      fill("M-1 0Q-.08 -.05 0 -1.22Q.06 -.08 1 0Q.06 .04 0 1.22Q-.06 .03 -1 0","#fff");
    },r);
  }
  function stud(x,y,r,a=gold) {
    plate(ellipse(x,y,r),grad(x-r*.5,y-r,x+r*.5,y+r,a[0],a[2],a[4],a[1]),a[1],Math.min(1.7,r*.28));
    if(r<12) fill(ellipse(x-r*.27,y-r*.46,r*.34,r*.22),ivory);
  }
  function jewel(x,y,w,h,a,bezel=gold) {
    group(x,y,0,() => {
      const stone = "M0 -10L7 -6L9 1L5 7L0 10L-7 5L-9 -3Z";
      if (bezel) {
        const edge = alloy(bezel,-11,-9,9,9);
        line(stone,dark,5.8);
        line(stone,edge,4.4);
        line(stone,bezel[4],1.2);
      }
      fill(stone,grad(-5,-8,6,8,a[1],a[3],a[4],a[2],a[1]));
      fill("M0 -10L-2 -5L-7 0L-9 -3Z",a[0]);
      fill("M-9 -3L-7 5L-3 2L-7 0Z",a[2]);
      fill("M0 -10L7 -6L3 -4L-2 -5Z",a[1]);
      fill("M7 -6L3 -4L4 1L-3 2L-7 5L0 10L1 5L9 1Z",grad(0,-5,3,8,a[3],a[2],a[0]));
      fill("M-2 -5L3 -4L4 1L1 5L-4 3L-6 -1Z",grad(2,-4,0,5,a[4],a[3],a[2]));
      fill("M-2 -5L-5 0L-3 -1L1 -5Z","#ffffffad");
      line("M-7 5L-3 3L1 5L9 1M1 5L0 10","#fff8e793",.42);
    },w/10,h/10);
  }
  function belt(x,y,w,h,a=gold) {
    group(x,y,0,() => {
      const p = new Path2D();
      p.roundRect(-w/2,-h/2,w,h,Math.min(h/3,2));
      plate(p,alloy(a,-w*.55,0,w*.55,0),a[1],1.3);
      line(`M${1-w/2} ${1-h/2}h${w-2}`,"#fff9d292",.85);
    });
  }
  function shaft(len,a) {
    const stick = `M-5 0L-4.1 ${len}H4.1L5 0Z`;
    plate(stick,alloy(a,-5,0,5,0),a[1]);
    for (let y=len-34;y<len-4;y+=6) {
      line(`M-4 ${y+2}l8 -4`,a[4],2);
      line(`M-4 ${y+3}l8 -4`,a[1],.8);
    }
    for (const y of [24,len-37,len-3]) belt(0,y,13,4.2);
    stud(0,len+1,5.5);
  }
  function wing(x,y,angle,scale,a=jade) {
    group(x,y,angle,() => {
      for (let i=2;i>=0;i--) {
        group(2*i,i*4,17*i,() => {
          plate("M0 1Q3 -14 22 -16Q35 -18 43 -29Q41 -5 16 -3Q7 -3 0 1Z",silk(a,14,-18,26,1),a[1],1.5);
          fill("M1 0Q8 -11 23 -12Q34 -13 40 -23Q30 -11 19 -10Q8 -7 1 0Z",a[0]);
        },1-i*.16);
      }
      stud(4,-2,4);
    },scale);
  }

  // 武器保持斜向动势。斧面镶铜钟，长弓两端反曲，拳套用分节护指和外置蒸汽管。
  function axe() {
    group(72,37,42,() => {
      shaft(87,leather);
      belt(0,14,14,9,brass);
      plate("M-9 -12Q-20 -9 -32 -18L-29 -3L-34 10Q-18 5 -9 8Z",alloy(iron,-30,-18,-17,9));
      fill("M-32 -18L-24 -8L-24 2L-34 10L-29 -3Z",alloy(steel,-30,-16,-30,12));
      plate("M3 -12Q25 -11 34 -33Q62 4 28 41Q28 22 3 13Z",alloy(steel,17,-31,43,32));
      plate("M4 -11Q27 -11 34 -29Q48 3 29 29Q25 16 4 12Z",silk(iron,3,-20,21,24),gold[1],1.4);
      fill("M15 -4Q31 -10 34 -22Q31 -6 23 -1L32 4L28 14Q24 6 14 3L25 4Z",alloy(gold,17,-15,28,13));
      line("M35 -30Q54 1 29 38",ivory,1.6);
      belt(0,-16,15,6);
      plate("M-14 -11L0 -18L14 -11L14 10L0 18L-14 10Z",alloy(brass,-12,-10,11,15));
      plate("M-12 -8L0 -14L11 -8L11 8L0 15L-12 8Z",silk(iron,-5,-8,10,9));
      stud(0,8,3,aqua);
      plate("M-9 6Q-6 3 -6 -3Q-6 -9 0 -9Q6 -9 6 -3Q6 3 9 6Z",alloy(gold,-10,0,10,0),gold[1],1.1);
      belt(0,5.5,17,2);
      stud(0,-10,2.5);
      gleam(40,-16,9);
    });
  }
  function bow() {
    group(59,61,-44,() => {
      line("M-22 -67L-30 0L-22 67",dark,2.8);
      line("M-22 -67L-30 0L-22 67",ivory,1.1);
      for (const s of [-1,1]) group(0,0,0,() => {
        plate("M6 -1Q6 -38 -17 -49Q-29 -54 -21 -69Q-26 -53 -1 -48Q29 -42 20 -1Z",alloy(gold,-19,-60,11,-10));
        plate("M9 -4Q10 -31 -11 -48Q3 -43 12 -33Q28 -20 18 -3Z",silk(jade,-2,-45,23,-12),gold[1],1);
        fill("M14 -6Q17 -24 0 -40Q18 -29 18 -13Z",jade[1]);
        wing(12,-9,-16,.64);
        stud(-20,-52,4);
      },1,s);
      belt(12,0,12,21,leather);
      line("M-41 0H66",dark,6);
      line("M-41 0H66",gold[1],2.7);
      plate("M-50 -11L-34 -10L-23 -1H-38Z M-50 11L-34 10L-23 1H-38Z",alloy(jade,-41,-12,-30,12),jade[1],1.2);
      plate("M43 -10L69 0L43 10L49 0Z",alloy(steel,43,-10,43,10));
      fill("M49 0H68L44 9Z",jade[3]);
      jewel(13,0,8,11,jade);
      gleam(2,-44,8);
    });
  }
  function gauntlet() {
    group(58,60,35,() => {
      belt(0,14,56,32,iron);
      for (const s of [-1,1]) group(0,0,0,() => {
        line("M22 23Q36 24 34 3V-12",dark,11);
        line("M22 23Q36 24 34 3V-12",alloy(brass,28,0,40,0),8);
        belt(34,1,11,6,steel);
      },s,1);
      plate("M-38 26L-28 16L26 16L38 26L34 48L21 55H-21L-35 48Z",alloy(brass,-36,35,36,28));
      belt(0,43,71,8);
      plate("M-18 21L-12 48H12L18 21Z",alloy(iron,-14,27,11,38));
      for(const x of [-7,0,7]) line(`M${x} 29v12`,aqua[1],2.5);
      plate("M-28 -32H31L28 8L17 26H-17L-30 11Z",silk(iron,-18,-30,15,25));
      plate("M-31 -28H30L26 -1L15 17H-14L-30 2Z",alloy(brass,-21,-21,18,16));
      for (let i=0;i<4;i++) group(-25+i*16,-38+Math.abs(i-1)*4,(i-1)*3,() => {
        belt(0,0,16,29,iron);
        plate("M-8 3V-10L-3 -16H5L8 -11V3L3 8H-4Z",alloy(gold,-5,-15,6,7));
        line("M-5 -5H6",brass[3],2);
        line("M-5 -4H6",light,.9);
        stud(0,1,2.5,steel);
      });
      group(-30,-7,-36,() => {
        belt(0,0,20,34,brass);
        belt(0,-10,21,15,gold);
        stud(1,5,5,steel);
      });
      stud(4,-6,17,gold);
      plate(ellipse(4,-6,13),alloy(iron,-7,-12,20,4));
      jewel(4,-6,8,10,aqua);
      gleam(-27,-44,9);
    });
  }
  function staff() {
    group(78,39,42,() => {
      shaft(90,navy);
      belt(0,28,12,8,brass);
      group(0,0,-18,() => {
        plate("M14 -33C-43 -43 -44 29 -3 31Q29 31 34 -10C18 16 -9 21 -16 0Q-20 -23 14 -33Z",alloy(gold,-23,-30,11,33));
        fill("M-10 -28Q-34 -13 -18 11Q-6 28 23 11Q-8 42 -24 7Q-34 -10 -10 -28Z",silk(brass,-15,-19,-7,22));
        line("M-24 -11Q-30 9 -12 19",light,1.3);
      });
      jewel(5,-11,14,23,violet);
      plate("M-20 7L0 19L22 7L8 31L0 37L-9 31Z",alloy(gold,-18,8,14,26));
      jewel(0,24,6,9,navy);
      gleam(2,-30,8);
      gleam(-28,3,7);
      gleam(25,-17,5);
    });
  }

  // 套装辅助件。戒面直接复用裂口、羽根、表盘等主形，避免只能靠颜色辨别套装。
  function anvil() {
    plate("M-32 21L-24 14H19L32 23L32 33H-32Z",alloy(copper,-30,3,25,18));
    belt(-1,32,70,7,brass);
    plate("M-27 -20Q-6 0 -29 23Q-1 29 27 23Q11 -3 34 -20Z",alloy(iron,-20,1,23,6));
    fill("M-22 18Q-9 10 -19 -6L0 0L-3 20Z",iron[2]);
    plate("M-56 -26Q-46 -8 -19 -8L20 -5L44 -13L45 -35L-25 -34V-27Z",alloy(copper,-44,-22,41,-13));
    plate("M-25 -31L-8 -41L55 -40L44 -30Z",alloy(steel,-28,-39,54,-30));
    plate("M44 -30L55 -40L53 -23L43 -14Z",silk(iron,44,-39,55,-12));
    line("M-52 -24L-25 -23",ivory,1.4);
    line("M5 -41L-1 -32L8 -24L-4 -19L7 -11L-3 0",dark,4);
    line("M5 -41L-1 -32L8 -24L-4 -19L7 -11L-3 0",amber[1],1.9);
    fill("M4 -23L17 -29L13 -24L24 -25L9 -21Z M0 -21L-8 -20L-15 -11L-5 -17Z",ruby[4]);
    line("M-14 17Q6 21 20 18",copper[1],1.4);
    for(const x of [-17,34]) stud(x,-20,3);
    gleam(-22,-32,10);
  }
  function banner() {
    group(-26,-1,12,() => {
      belt(0,4,7,98,brass);
      plate("M0 -60L7 -44L0 -37L-7 -44Z",alloy(gold,-6,-59,5,-39));
      stud(0,54,5);
      const cloth = "M2 -39C30 -56 51 -16 85 -38L65 -7L86 17Q73 15 59 24Q63 20 59 14C43 32 22 1 2 24Z";
      plate(cloth,grad(3,-8,77,-17,ruby[3],ruby[2],ruby[3],ruby[4],ruby[2],ruby[3]),gold[1],2.4);
      fill("M2 -38Q20 -46 33 -34L16 -35L4 -21ZM45 15Q59 -7 45 -30Q65 -23 83 -36Q61 -19 62 -2Z",ruby[2]);
      line("M5 -35C33 -49 54 -11 77 -30M6 17Q22 2 43 14Q53 21 65 9",gold[1],1.7);
      plate("M29 -30L34 -13L46 -7L33 -5L24 8L21 -6L10 -13L23 -14Z",alloy(gold,14,-26,35,4));
      for(const y of [-35,13]) belt(0,y,12,8);
      gleam(0,-48,7);
    });
  }
  function feather() {
    group(-1,1,37,() => {
      plate("M-6 37Q-33 21 -30 -2L-18 7Q-36 -24 0 -61Q19 -53 27 -31L18 -26L29 -28L29 -12L12 -3L28 -7Q26 19 -6 37Z",grad(-24,-28,24,11,jade[1],jade[2],jade[3],jade[2],jade[4]),jade[0],2);
      fill("M-5 32Q-1 0 0 -57Q7 -11 25 -13L10 -3L3 -7Q3 18 -5 32Z",jade[4]);
      fill("M-26 -15Q-23 -37 -2 -55L-8 -39L-1 -42Q-4 -29 -26 -15Z M3 -54L24 -33L8 -37L18 -29L4 -31Z",alloy(gold,-7,-48,14,-30));
      fill("M-17 -24L-4 -10L-22 -19ZM-25 -6L-5 8L-16 4ZM-24 10L-7 24L-20 19ZM6 5L20 1L7 12Z",jade[1]);
      line("M-10 60L-1 -50",dark,4);
      line("M-10 60L-1 -50",alloy(gold,-11,58,4,-50),2.3);
      line("M-10 60L-7 34",gold[1],1.1);
      fill("M-12 -25L-6 -13L-24 -28Z M-27 1L-8 10L-13 11Z M7 -22L18 -27L9 -18Z M6 13L23 -1L14 11Z",jade[0]);
      group(-8,31,6,() => {
        belt(0,3,14,16);
        jewel(0,0,6,7,jade);
        gleam(-4,-6,6);
      });
    });
  }
  function quiver() {
    group(0,1,27,() => {
      for(let i=-1;i<=1;i++) group(i*13,-20,i*15,() => {
        belt(0,0,5,48,leather);
        const a = i===0 ? gold : brass;
        plate("M-9 -11V-40L0 -32L9 -40V-15L0 -5Z",alloy(a,-8,-40,8,-11));
        line("M0 -38V-5",a[4],2.3);
        line("M-8 -24L0 -15L8 -24",a[4],2.1);
      });
      plate("M-27 -18L-20 53Q0 59 20 53L27 -18Z",alloy(leather,-23,3,24,3));
      for (let s of [-1,1]) group(0,0,0,() => {
        plate("M-25 -14L-19 53H-12L-17 -14Z",alloy(brass,-24,0,-13,0),gold[1],1.1);
      },s,1);
      belt(0,52,44,8);
      belt(0,-15,59,11);
      plate("M-16 6L0 20L16 6L14 17L0 32L-14 17Z",alloy(gold,-14,6,17,27));
      jewel(0,1,8,13,amber);
      gleam(-18,-17,8);
    });
  }
  function dial() {
    plate(ellipse(0,0,39),alloy(brass,-29,-29,25,34),gold[1]);
    for (let i=0;i<8;i++) group(0,0,i*45,()=>stud(0,-35,1.8));
    plate(ellipse(0,0,32),grad(-15,-32,16,34,aqua[3],aqua[4],aqua[3],aqua[2]),steel[1]);
    const band = new Path2D();
    band.arc(0,0,25,Math.PI*.85,Math.PI*2.3);
    line(band,aqua[1],2.6);
    const hot = new Path2D();
    hot.arc(0,0,25,Math.PI*1.7,Math.PI*2.13);
    line(hot,ruby[2],4.1);
    for(let i=-5;i<=5;i++) group(0,0,25*i,() => line("M0 -28V-22",light,2.1));
    group(0,0,54,() => plate("M0 -26L4 8L0 14L-4 8Z",silk(ruby,-3,-20,4,10),light,1.3));
    stud(0,0,6);
    fill("M-26 -3Q-13 -40 17 -16L-16 6Z","#e4ffff24");
    gleam(-21,-29,10);
  }
  function governor() {
    group(0,-2,-15,() => {
      for (const s of [-1,1]) group(0,0,0,() => {
        belt(44,0,17,16,brass);
        belt(49,0,6,24,gold);
        line("M6 36Q42 51 45 9",dark,9);
        line("M6 36Q42 51 45 9",alloy(copper,40,7,31,43),6);
      },s,1);
      belt(0,43,21,21,brass);
      belt(0,53,28,7);
      belt(0,-38,19,13,iron);
      belt(0,-46,34,10,copper);
      dial();
    });
  }
  function flame() {
    plate("M-4 32Q-31 24 -21 -9L-14 -1Q-14 -23 0 -34Q2 -20 11 -12L19 -21Q32 12 12 29Z",grad(0,-34,0,32,ruby[2],amber[3],amber[2],amber[1]),gold[1],1.6);
    fill("M2 29Q-16 21 -13 5L-5 11Q2 1 -2 -14Q22 6 9 21L16 17Q13 25 2 29Z",grad(-3,-11,-3,24,amber[2],amber[1],ivory));
  }
  function furnace() {
    group(0,0,8,() => {
      for(const s of [-1,1]) group(0,0,0,() => {
        for(let i=-1;i<=1;i++) belt(-37,i*19,20,14,brass);
        belt(-42,0,8,28,iron);
      },s,1);
      belt(0,0,55,101,iron);
      plate("M-24 -41L-34 -26V25L-21 42H21L34 25V-26L24 -41Z",grad(-32,-12,35,5,ruby[4],ruby[3],amber[3],ruby[4]),copper[1],3);
      line("M-29 21V-23L-16 -37H8",amber[1],2);
      flame();
      for (const s of [-1,1]) group(0,0,0,() => {
        belt(0,-40,61,11,copper);
        belt(0,-49,46,7);
        stud(-19,-40,3);
        stud(19,-40,3);
      },1,s);
      gleam(-18,-48,8);
    });
  }

  function star(r) {
    for (let i=0;i<8;i++) group(0,0,45*i,() => {
      plate("M-5 0L0 -27L5 0Z",gold[2],gold[1],1);
      fill("M-5 0L0 -27V0Z",ivory);
    },r/27*(i%2 ? .63 : 1));
    jewel(0,0,r*.23,r*.23,navy);
  }
  function orrery() {
    group(0,0,16,() => {
      plate(ellipse(0,0,41),alloy(gold,-32,-27,21,43),gold[1]);
      plate(ellipse(0,0,35),grad(-17,-25,19,27,navy[2],navy[4],navy[3]),gold[2]);
      for (let i=0;i<32;i++) group(0,0,i*11.25,() => line("M0 -34V-30",gold[1],i%4 ? 1 : 2));
      star(29);
      group(0,0,-41,() => {
        const arc = "M-59 0Q-55 -17 -31 -15M35 -14Q51 -13 58 0C59 21 -61 24 -59 0";
        line(arc,dark,7);
        line(arc,alloy(gold,-56,0,62,0),5);
        line(arc,"#ffefa191",1.5);
        stud(-40,13,7,steel);
        stud(48,10,5,amber);
      });
      for(const y of [-45,45]) stud(0,y,7);
      gleam(-33,6,8);
    });
  }

  function ink() {
    group(-6,10,-8,() => {
      plate("M-19 -25L-41 -8L-38 26L-21 39H22L41 25L43 -8L19 -25Z",alloy(iron,-42,-16,36,23),gold[1],2.4);
      plate("M-15 -20L-34 -4L-30 22L-18 30H19L32 22L35 -5L14 -20Z",grad(-22,-23,20,37,violet[2],violet[4],violet[3],violet[2]),gold[1]);
      fill("M-27 7L-31 -3L-13 -18L-16 -3Z",violet[1]);
      fill("M-26 18Q-11 30 28 19L17 28H-16Z",violet[2]);
      belt(0,-28,45,16,brass);
      belt(0,-37,51,8);
      plate(ellipse(0,-40,23,5),violet[4],gold[1],1.3);
      for(const s of [-1,1]) group(0,0,0,() => {
        line("M22 -17L19 30",gold[1],2);
        stud(23,21,4);
      },s,1);
      jewel(0,4,11,15,violet);
      gleam(-28,-6,8);
      group(3,-39,40,() => {
        plate("M-7 -15Q-24 -36 7 -66Q16 -48 9 -36L4 -31L10 -31Q7 -18 -7 -15Z",silk(violet,-16,-56,9,-20),gold[1]);
        line("M-11 0L3 -54",dark,4);
        line("M-11 0L3 -54",light,2.3);
      },.92);
    });
  }

  // 戒圈的内壁、前壁、肩台分绘。透空部分真透明，能看到槽位的底色。
  function ring(a,setting) {
    group(59,69,-23,() => {
      plate("M-54 -13C-55 -49 53 -49 54 -13L54 8C54 51 -54 51 -54 8ZM-45 8C-45 40 46 40 45 8C45 -24 -45 -24 -45 8Z",alloy(a,-47,-11,48,9),a[1],2);
      const inside = "M-46 9C-28 21 28 21 46 9C45 40 -45 40 -46 9Z";
      plate(inside,grad(-46,15,46,10,a[4],a[3],a[4],a[2],a[0],a[3],a[2]),a[1],1.5);
      line("M-40 18Q-31 36 15 30",a[1],1.3);
      fill("M4 18L11 17L19 29L12 30Z M15 17L17 16L25 27L23 28Z","#ffffdb59");
      // 内壁的侧边压在戒肩下。
      const hole = "M-45 8C-45 -19 45 -19 45 8C33 19 -33 19 -45 8Z";
      c.save();
      c.globalCompositeOperation="destination-out";
      fill(hole,"#000");
      c.restore();
      line(hole,a[4],1.2);
      for(const s of [-1,1]) group(0,0,0,() => {
        plate("M13 -36Q56 -29 54 9Q42 -12 15 -9Z",alloy(a,13,-38,42,-4),a[1],1.4);
        line("M21 -17Q44 -12 47 -5Q44 -21 22 -25",a[4],2);
        line("M22 -24Q43 -21 46 -10",a[0],1.2);
        line("M18 -32Q39 -30 47 -16",a[0],1.3);
        line("M42 22Q51 15 50 2",a[1],1.4);
        stud(34,-19,3.3,a);
      },s,1);
      group(0,-24,0,setting);
      gleam(-43,-17,7);
    });
  }
  function fault() {
    plate("M-24 -8L-17 -21H17L24 -9V12L8 20H-9L-24 11Z",alloy(copper,-26,-9,24,8));
    plate("M-18 -8L-12 -16H12L18 -8V8L5 15H-5L-18 8Z",silk(iron,-12,-14,9,11),copper[1]);
    line("M-1 -16L-6 -6L5 -2L-4 4L4 14",amber[2],5);
    line("M-1 -16L-6 -6L5 -2L-4 4L4 14",light,1.6);
  }
  function fervor() {
    plate("M-23 -24L0 -11L23 -24L21 6L0 24L-21 6Z",alloy(gold,-23,-23,21,15));
    jewel(0,-4,17,21,ruby);
    gleam(-11,-16,7);
  }
  function kestrel() {
    wing(7,-2,9,.85);
    group(0,0,0,() => wing(7,-2,9,.85),-1,1);
    jewel(0,0,12,19,jade);
  }
  function arrows() {
    for (const i of [-1,1,0]) group(13*i,Math.abs(i)*5,i*31,() => {
      plate("M-12 5L0 -25L12 5L5 1V13H-5V1Z",alloy(gold,-11,-12,15,3));
      fill("M0 -23L1 -2L10 3Z",brass[3]);
    });
    jewel(0,8,8,10,amber);
  }
  function ember() {
    plate("M-23 3L-20 -13L0 -27L22 -10L23 6L7 20L-11 20Z",alloy(brass,-20,-17,20,21));
    fill(ellipse(0,0,18),ruby[4]);
    group(0,-2,0,flame,.62);
  }
  function amethyst() {
    plate("M-24 -5L-12 -18L0 -12L12 -18L24 -5L21 12L0 19L-21 12Z",alloy(gold,-23,-13,18,19));
    jewel(0,-2,13,22,violet);
    for(const x of [-18,18]) stud(x,3,3,navy);
    gleam(-6,-20,7);
  }
  function sidereal() {
    plate(ellipse(0,-1,24),alloy(gold,-13,-20,12,20));
    fill(ellipse(0,-1,19),silk(navy,-16,-16,8,13));
    star(17);
    gleam(15,-15,7);
  }

  // 消耗品采用三种完全不同的瓶形，果实保留一对羽叶。
  function bottle(profile,a,liquid,neckY) {
    belt(0,neckY-6,23,26,leather);
    for (let i=-1;i<=1;i++) line(`M${i*5} ${neckY-14}l1 6`,leather[4],1.1);
    plate(ellipse(0,neckY-18,12,4),silk(leather,-1,neckY-21,4,neckY-15),leather[1]);
    plate(profile,grad(-32,16,36,9,steel[0],steel[3],iron[4],steel[2]),a[0],2.5);
    clip(profile,() => {
      fill("M-46 -5Q-26 -12 -4 -4Q13 2 44 -15V57H-46Z",grad(-10,-9,2,46,a[1],a[2],a[3],a[4],a[2]));
      line("M-38 -7Q-25 -11 -4 -4Q11 1 38 -14",a[0],2);
      fill("M-27 5Q-34 19 -18 29L-25 10Z M-16 35L3 40L-4 41Z M28 4L23 18L32 11Z","#ffdbb336");
      fill("M-38 8Q-33 41 2 41Q41 36 39 6Q42 54 -1 51Q-45 51 -38 8Z",a[2]);
      line("M-8 39Q14 43 26 24",a[1],2.6);
      liquid();
      fill("M-30 -17L-15 -17L-25 1L-35 11Z","#ffffffbb");
      fill(ellipse(-25,9,3,5),"#fff8de99");
      fill(ellipse(21,3,2,2),"#fff8dedd");
      fill(ellipse(13,12,1.3,1.3),"#fff8dedd");
    });
    belt(0,neckY,35,9,gold);
    belt(0,neckY+7,30,4,brass);
    line(`M-8 ${neckY-19}l9 -1`,leather[1],1.2);
    gleam(-10,neckY-2,7);
  }
  function root() {
    group(0,-2,10,() => {
      bottle("M-14 -33V-24Q-39 -14 -37 11Q-36 48 0 48Q36 48 37 11Q39 -14 14 -24V-33Z",ruby,() => {
        const roots = "M1 -4Q-6 18 -22 26M-6 12Q3 25 16 26M-13 21Q-6 25 -7 40M-3 10Q14 13 16 -7";
        line(roots,ruby[4],4);
        line(roots,amber[1],1.6);
        line("M-9 17L-18 13M-3 9L5 2M5 22L2 30M-11 28L-18 37M13 8L22 3",amber[1],1.2);
      },-32);
      line("M-11 -24Q-39 -16 -21 20M-6 -23Q23 -2 38 -8",leather[4],4);
      line("M-11 -24Q-39 -16 -21 20M-6 -23Q23 -2 38 -8",gold[2],2.4);
      line("M-13 -25Q-6 -16 14 -27",gold[0],1.5);
      jewel(-20,16,6,9,ruby);
    });
  }
  function fruit() {
    plate("M0 -4Q-23 -25 -38 -2Q-52 24 -19 46Q-9 53 0 48Q31 58 42 15Q46 -27 0 -4Z",grad(-28,-12,26,43,leaf[1],leaf[2],leaf[3],leaf[4],jade[2]),leaf[0]);
    line("M-15 41Q-35 28 -37 10",leaf[1],2);
    line("M35 12Q28 39 8 44",jade[1],2.7);
    fill("M-34 0Q-30 -12 -13 -7L-26 7Z",leaf[0]);
    fill(ellipse(-29,12,3),ivory);
    fill("M-21 34Q-37 25 -16 23L-5 18L-10 27L1 21L-8 37Z","#37b53896");
    line("M-21 -3L-6 4L-11 10L1 7L11 11L7 4L26 -4",leaf[4],3);
    line("M0 4Q4 -32 -16 -44",dark,7);
    line("M0 4Q4 -32 -16 -44",leaf[2],3);
    line("M18 42Q36 28 33 8",leaf[1],1.3);
    wing(0,-16,-7,1.18,jade);
    group(0,-12,0,()=>wing(0,0,-3,.86,leaf),-1,1);
    gleam(-30,2,9);
  }
  function salt() {
    group(0,-2,-14,() => {
      bottle("M-14 -34V-23L-34 -8V36L-26 46H26L34 36V-8L14 -23V-34Z",amber,() => {
        for(const i of [-1,1,0]) group(i*11,23,i*39,() => {
          jewel(0,0,11,i===0 ? 21 : 14,amber,null);
        });
        gleam(11,8,8);
        gleam(-15,27,5);
      },-33);
      belt(0,40,67,9,brass);
      for (const x of [-31,31]) belt(x,17,5,45);
    });
  }
  function dew() {
    group(0,0,13,() => {
      bottle("M-13 -37Q-9 -22 -24 -8C-52 19 -25 52 0 52C25 52 52 19 24 -8Q9 -22 13 -37Z",navy,() => {
        plate("M8 -3C-31 1 -16 51 14 28Q23 22 21 13Q13 27 2 19Q-8 11 8 -3Z",alloy(gold,-13,3,18,32));
        gleam(12,9,10);
      },-34);
      line("M-15 -25Q-3 -14 15 -25",light,2);
      jewel(0,-19,5,8,violet);
    });
  }

  // 三种通用项链。链节交错悬到吊环，坠身各用独立轮廓，缩小时也保留连星、回锋和震波。
  function chain(metal) {
    for(const s of [-1,1]) group(0,0,0,() => {
      for(let i=0;i<9;i++) {
        const t=i/8;
        group(44*(1-t),-55+42*t-11*t*t,44+20*t,() => {
          const link=ellipse(0,0,i%2 ? 1 : 3.5,6.8);
          line(link,dark,5.4);
          line(link,alloy(metal,-4,-5,3,6),3.6);
          line("M-1 -6Q0 -7 2 -5",metal[0],1.35);
        });
      }
    },s,1);
    const hook=ellipse(0,-20,7,11);
    line(hook,dark,8);
    line(hook,alloy(metal,-7,-26,6,-14),5.4);
    gleam(-6,-25,5);
  }

  function constellation() {
    chain(steel);
    group(0,16,0,() => {
      plate("M0 -34L18 -22L30 -3L21 19L0 39L-21 19L-30 -3L-18 -22Z",
        alloy(steel,-22,-24,16,26));
      plate("M0 -30L16 -18L25 -1L17 17L0 32L-17 17L-25 -1L-16 -18Z",
        grad(-17,-24,9,34,navy[1],navy[3],violet[4],navy[4],violet[2]),violet[1],1.2);
      fill("M0 -28L-3 -14L-22 -4L-15 -17Z M0 30L1 17L21 4L15 16Z",violet[2]);
      line("M-18 14Q0 23 16 10M-16 -12Q0 -26 19 -8",navy[1],1.2);
      line("M-37 14Q1 23 37 -14M-37 14Q-9 -20 37 -14",gold[1],2);
      function ray(x,y,r,a) {
        group(x,y,6,() => {
          plate("M0 -21L6 -6L20 0L6 6L0 21L-6 6L-20 0L-6 -6Z",
            alloy(gold,-15,-15,12,15),ivory,1.65);
          fill("M0 -21V0L-6 -6Z M-20 0H0L-6 6Z M20 0H0L6 -6Z M0 21V0L6 6Z",ivory);
          jewel(0,0,6,9,a,steel);
        },r/20);
      }
      ray(-33,12,13.5,navy);
      ray(33,-12,13.5,violet);
      ray(0,0,22,violet);
      jewel(0,34,5,8,violet,steel);
      gleam(-4,-7,6);
      gleam(29,-17,4);
    });
  }

  function riposte() {
    chain(gold);
    group(0,15,0,() => {
      for(const spin of [0,180]) group(0,0,spin,() => {
        plate("M-16 5C-33 -15 0 -41 43 -19C16 -55 -30 -47 -38 -12Q-42 4 -29 24L-28 10L-17 14Z",
          alloy(steel,-35,-38,-4,8),jade[0],1.8);
        plate("M-17 6C-32 -14 -5 -40 36 -23Q3 -45 -25 -24Q-38 -12 -30 8L-18 13Z",
          grad(-30,-31,1,-6,jade[0],jade[2],jade[3],jade[4]),gold[1],1.2);
        fill("M-24 1Q-32 -22 8 -31Q-21 -29 -29 -12Z",jade[1]);
        line("M-33 -21Q-12 -54 32 -28",ivory,1.3);
        plate("M-33 -2L-16 2L-6 -10L0 4L-16 19L-19 11Z",alloy(gold,-32,-1,-8,15));
        stud(-17,8,3,jade);
      });
      group(0,0,27,()=>jewel(0,0,13,20,jade));
      gleam(-7,-12,9);
      gleam(-27,-28,7);
    });
  }

  function tremor() {
    chain(copper);
    group(0,15,0,() => {
      for(const s of [-1,1]) group(0,0,0,() => {
        plate("M-31 -29Q-52 -7 -29 26Q-60 1 -31 -29Z",alloy(gold,-50,-21,-39,18),gold[1],1.2);
        plate("M-45 -23Q-59 -2 -43 19Q-68 0 -45 -23Z",silk(copper,-53,-16,-45,18),gold[1],1.2);
      },s,1);
      plate("M0 -36L26 -23L34 4L18 28L0 44L-20 27L-34 3L-27 -25Z",
        alloy(gold,-28,-24,24,28),gold[1],2.3);
      plate("M-1 -30L22 -19L28 3L15 21L0 34L-19 18L-28 0L-21 -19Z",
        grad(-9,-27,9,34,ruby[1],ruby[2],ruby[3],ruby[4],amber[3]),copper[1]);
      fill("M-20 -18L-12 -3L-25 0Z M6 -24L19 -17L13 -6Z M0 31L13 20L4 13Z",amber[2]);
      fill("M-15 -19L-6 -25L1 -17L-9 -8Z M-19 11L-24 2L-11 10Z",ruby[1]);
      fill("M8 -21L4 -8L14 -7L21 -17L26 0L16 10L12 1Z M-17 17L-11 9L-2 8L-6 24Z",ruby[4]);
      const crack="M-14 -23L-5 -14L0 -4L16 -20L8 -9L11 -9L5 -2L23 2L8 3L16 11L3 4L3 13L-2 24L0 13L-3 4L-19 14L-6 3L-22 -3L-5 -2L-10 -12L-7 -12Z";
      line(crack,ruby[4],3);
      line(crack,amber[2],1.7);
      fill(crack,ivory);
      fill("M1 10L4 13L8 12L4 22L5 14L1 15Z M-10 7L-15 8L-23 4L-15 6Z M9 -8L16 -7L20 -13L17 -5Z",amber[1]);
      gleam(-3,0,10);
      gleam(-21,-27,6);
    });
  }

  const pieces = [
    ["bell_axe",axe], ["grove_bow",bow], ["brass_gauntlet",gauntlet], ["moon_staff",staff],
    ["fault_focus",anvil], ["fault_ring",()=>ring(copper,fault)],
    ["fervor_focus",banner], ["fervor_ring",()=>ring(gold,fervor)],
    ["kestrel_focus",feather], ["kestrel_ring",()=>ring(steel,kestrel)],
    ["quiver_focus",quiver], ["quiver_ring",()=>ring(gold,arrows)],
    ["governor_focus",governor], ["governor_ring",()=>ring(brass,()=>group(0,0,0,dial,.61))],
    ["furnace_focus",furnace], ["furnace_ring",()=>ring(iron,ember)],
    ["inkwell_focus",ink], ["inkwell_ring",()=>ring(steel,amethyst)],
    ["orrery_focus",orrery], ["orrery_ring",()=>ring(gold,sidereal)],
    ["ironroot",root], ["windfruit",fruit], ["spark_salt",salt], ["moon_dew",dew]
  ];
  const chains = [
    ["constellation_chain",constellation], ["riposte_chain",riposte], ["tremor_chain",tremor]
  ];
  const {artifacts,arts,singles} = forgeArtifacts({
    c,dark,light,ivory,gold,brass,copper,steel,iron,leather,ruby,aqua,jade,leaf,amber,violet,navy,
    grad,silk,alloy,group,line,fill,plate,ellipse,clip,gleam,stud,jewel,belt,wing,bottle,flame,star
  });
  const png = img => img.toDataURL().split(",")[1];
  const icons = {};
  function tile(key,fn,i,skill,sheet,x0,y0) {
    c.clearRect(0,0,768,768);
    c.save();
    c.scale(4,4);
    c.lineJoin = "round";
    c.lineCap = "round";
    c.translate(36,36);
    if (i<4 || key.endsWith("_ring")) fn();
    else group(60,60,0,fn);
    c.restore();
    // 从透明轮廓统一居中，给最长的一边留出 4% 空白。两种尺寸都直接从母图采样。
    const image = c.getImageData(0,0,768,768);
    let l=768,r=0,t=768,b=0;
    let seed=i+7;
    for(let y=0;y<768;y++) for(let x=0;x<768;x++) {
      const n=(y*768+x)*4;
      if(!image.data[n+3]) continue;
      // 固定种子的细纹只落在原有形体内。取三层不同方向的笔触，给大面积金属减弱平涂感。
      seed=(Math.imul(1664525,seed)+1013904223)>>>0;
      const grain=(seed/4294967296-.5)*28;
      const stroke=Math.sin(x*.52+y*.34+Math.sin(y*.05)*2)*3+Math.cos(y*.21-x*.29)*2;
      for(let j=0;j<3;j++) image.data[n+j]+=stroke+grain;
      l=Math.min(l,x); r=Math.max(r,x+1);
      t=Math.min(t,y); b=Math.max(b,y+1);
    }
    c.putImageData(image,0,0);
    if(!l || !t || r>=768 || b>=768 || r<=l) throw new Error(key+" 的轮廓出界");
    const d=Math.ceil(Math.max(r-l,b-t)/.92);
    // 技能沿用战技栏的满幅彩底，不按透明轮廓缩放。
    const box=skill ? [144,144,480,480] : [(r+l-d)/2,(t+b-d)/2,d,d];
    sheet.drawImage(master,...box,x0,y0,192,192);
    const size=skill ? 128 : 40;
    const small = canvas(size);
    const s = small.getContext("2d");
    s.imageSmoothingQuality = "high";
    // 小图缩放时采样核比留白宽，锁定最外一圈为全透明。
    if (!skill) {
      s.rect(1,1,38,38);
      s.clip();
    }
    s.drawImage(master,...box,0,0,size,size);
    icons[key]=png(small);
  }
  function page(rows,cols,offset,skill=false) {
    const atlas=canvas(cols*198);
    atlas.height=Math.ceil(rows.length/cols)*198;
    const sheet=atlas.getContext("2d");
    sheet.imageSmoothingQuality="high";
    rows.forEach(([id,fn],k) => tile(id,fn,offset+k,skill,sheet,k%cols*198+3,Math.floor(k/cols)*198+3));
    return png(atlas);
  }
  // 每张图集独立编号，插入新图不影响其他图集的纹理种子。
  const sheets={
    loot_forge:page(pieces,6,0), loot_chains:page(chains,3,24),
    loot_artifacts:page(artifacts,6,100), battle_arts:page(arts,4,200,true),
    loot_singles:page(singles,4,300)
  };
  return {icons,sheets};
}

async function bake() {
  const root=process.argv[2] || path.join(__dirname,"..","assets");
  const browser=await chromium.launch({headless:true,executablePath:process.env.BROWSER});
  try {
    const page=await browser.newPage();
    await page.addScriptTag({content:require("./forge_artifacts.cjs").toString()});
    const {icons,sheets}=await page.evaluate(paint);
    const folder=path.join(root,"icons","forge");
    fs.mkdirSync(folder,{recursive:true});
    fs.mkdirSync(path.join(root,"atlas"),{recursive:true});
    for (const [id,data] of Object.entries(icons)) {
      fs.writeFileSync(path.join(folder,id+".png"),Buffer.from(data,"base64"));
    }
    for (const [id,data] of Object.entries(sheets)) {
      fs.writeFileSync(path.join(root,"atlas",id+".png"),Buffer.from(data,"base64"));
    }
  } finally {
    await browser.close();
  }
}

bake().catch(e=>{console.error(e);process.exitCode=1;});
