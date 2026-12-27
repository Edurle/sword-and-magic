// 由 forge_icons.cjs 在空白画布上调用。金属、晶石和瓶身与既有道具共用画法。
module.exports = function forgeArtifacts({
  c,dark,light,ivory,gold,brass,copper,steel,iron,leather,ruby,aqua,jade,leaf,amber,violet,navy,
  grad,silk,alloy,group,line,fill,plate,ellipse,clip,gleam,stud,jewel,belt,wing,bottle,flame,star
}) {
  const pair = draw => { for(const s of [1,-1]) group(0,0,0,draw,s,1); };
  const radial = (count,draw) => {
    for(let i=0;i<count;i++) group(0,0,360*i/count,draw);
  };
  // 职业石共用晶体切面，以托架和轮廓区分同一职业的两种用法。
  function warEcho() {
    plate("M-24 -14L0 -44L24 -14L14 37H-14Z",silk(iron,-24,-31,21,26));
    pair(() => {
      plate("M-11 -24Q-34 -23 -39 -43Q-58 -11 -43 19L-31 30L-32 12Q-20 10 -11 14Z",
        alloy(steel,-36,-32,-41,27),gold[1]);
      plate("M-11 -20Q-27 -17 -39 -30Q-49 -1 -34 11L-13 8Z",alloy(copper,-39,-21,-17,12));
      fill("M-31 -18L-26 -15L-31 -11L-21 -6L-31 5L-28 -5L-38 -10Z",light);
      line("M-41 -34Q-54 -5 -39 21",ivory,1.2);
      plate("M-30 17L-8 27L0 44L-16 41Z",alloy(brass,-28,20,-8,42));
      stud(-38,0,3);
    });
    plate("M0 -42L20 -17L16 18L0 37L-16 18L-20 -17Z",alloy(gold,-14,-34,14,33));
    jewel(0,-3,19,29,ruby);
    gleam(-10,-24,8);
  }
  function warGuard() {
    const frame="M0 -48L46 -30L39 11Q32 32 0 52Q-34 32 -40 9L-46 -30Z";
    plate(frame,alloy(brass,-48,-28,42,19),gold[1],2.5);
    plate("M0 -40L37 -25L31 6Q25 27 0 43Q-26 25 -31 5L-37 -25Z",
      grad(-29,-31,18,36,ruby[1],ruby[2],ruby[3],ruby[4],copper[2]),gold[1]);
    pair(() => {
      plate("M-35 -22L-15 -11L-8 22L-30 -1L-19 1Z",alloy(gold,-28,-22,-14,13),gold[0],1.1);
      stud(-39,-26,3);
      stud(-34,8,2.4);
    });
    plate("M0 -39L9 -18L6 28L0 43L-6 28L-9 -18Z",alloy(steel,-11,-13,11,-13));
    jewel(0,-4,14,21,amber);
    gleam(-27,-35,8);
  }
  function huntEcho() {
    pair(() => {
      wing(2,0,-9,1.3,jade);
      plate("M9 9Q28 22 45 0L35 21L12 29Z",alloy(gold,28,1,26,29));
    });
    plate("M0 -36L18 -5L0 46L-18 -5Z",alloy(gold,-19,-34,19,40));
    fill("M0 41L3 18L10 14Z",brass[3]);
    jewel(0,-3,15,24,jade);
    gleam(-8,-17,7);
  }
  function huntGuard() {
    plate("M-54 0Q0 -63 54 0Q0 64 -54 0Z",alloy(gold,-21,-28,16,25));
    plate("M-43 0Q2 -43 43 0Q0 43 -43 0Z",silk(jade,-24,-19,20,18));
    fill("M-35 1Q-3 -25 35 0Q2 25 -35 1Z",jade[0]);
    jewel(0,1,20,22,leaf);
    fill("M0 -14L6 -1L0 15L-5 -1Z",jade[4]);
    fill("M-2 -8L0 -4L-3 0L-5 -3Z",ivory);
    pair(() => {
      plate("M-56 -33Q-34 -22 -13 -27L0 -17L-27 -12L-19 -8Q-39 -5 -56 -33Z",alloy(brass,-48,-30,-14,-7));
      plate("M0 30L26 22L8 39L0 47Z",alloy(gold,18,22,5,47));
    });
    gleam(-13,-8,7);
  }
  function steamEcho() {
    radial(10,()=>plate("M-10 -32L-7 -49H7L10 -32Z",alloy(brass,-11,-45,8,-31)));
    plate(ellipse(0,0,38),alloy(gold,-33,-27,25,31));
    plate(ellipse(0,0,31),silk(iron,-20,-28,20,29));
    radial(5,() => {
      plate("M-7 -9L-3 -29L6 -29L9 -8Z",alloy(copper,-6,-28,8,-11),gold[1],1);
      stud(0,-25,2.5,steel);
    });
    jewel(0,0,19,18,aqua);
    gleam(-15,-11,9);
  }
  function steamGuard() {
    group(0,0,14,() => {
      belt(0,-32,20,28,iron);
      belt(0,-44,60,14,copper);
      belt(1,-31,32,8,brass);
      belt(-23,-44,9,17,brass);
      belt(23,-44,9,17,brass);
      pair(() => {
        belt(36,7,26,24,iron);
        belt(46,7,9,42,steel);
        belt(31,7,9,36,copper);
      });
      belt(0,30,31,19,iron);
      belt(0,40,44,9,brass);
      plate("M-20 -25H20L35 -4L26 23L10 31H-10L-28 21L-35 -4Z",alloy(brass,-20,-23,19,28));
      plate(ellipse(0,3,24),alloy(iron,-32,-19,33,21));
      jewel(0,3,16,20,amber);
      gleam(-19,-18,8);
    });
  }
  function moonEcho() {
    group(0,0,12,() => {
      plate(ellipse(0,0,33),alloy(steel,-19,-26,24,30));
      fill(ellipse(0,0,29),silk(violet,-24,-23,20,23));
      star(53);
      jewel(0,0,19,23,violet,steel);
      gleam(-11,-14,10);
    });
  }
  function moonGuard() {
    plate("M18 -49C-51 -65 -73 27 -15 47Q35 57 48 -3Q31 20 6 13Q-23 -6 18 -49Z",
      alloy(steel,-37,-48,15,48),navy[1],2.4);
    plate("M-4 -42Q-54 -8 -14 38Q15 50 38 17Q-20 40 -21 -12Z",silk(navy,-32,-36,4,46),violet[1],1.1);
    line("M-32 -7Q-36 26 -9 37",ivory,1.2);
    group(15,-13,29,()=>jewel(0,0,19,27,navy,gold));
    jewel(-22,23,7,10,violet,steel);
    gleam(-34,-24,8);
    gleam(12,-34,6);
  }

  // 晨光组采用红珐琅、日轮和黄铜包边，暮色组采用蓝紫珐琅、月纹和白银包边。
  const dawn = {cloth:ruby,metal:gold,gem:amber};
  const dusk = {cloth:navy,metal:steel,gem:violet};
  function mark(x,y,r,set) {
    const {metal,gem}=set;
    group(x,y,0,() => {
      if(set===dawn) {
        radial(6,()=>plate("M-4 -6L0 -18L4 -6Z",metal[1],light,1));
        jewel(0,0,9,10,gem,metal);
      } else {
        plate("M6 -16C-14 -22 -25 14 -1 16Q14 16 17 1C8 14 -13 0 6 -16Z",alloy(metal,-16,-13,15,12));
        jewel(6,-4,6,9,gem,metal);
      }
    },r/18);
  }
  function mantle(set) {
    const {cloth,metal,gem}=set;
    group(1,-2,-11,() => {
      for(let i=2;i>=0;i--) group(i*4,i*14,0,() => {
        const p="M-47 11Q-39 -37 -18 -40Q37 -49 45 13Q12 4 -11 18Q-35 16 -47 11Z";
        plate(p,alloy(metal,-38,-27,41,17),metal[0],2);
        plate("M-41 7Q-27 -48 15 -31Q31 -26 38 7Q11 1 -11 12Q-27 11 -41 7Z",
          grad(-23,-35,18,17,cloth[1],cloth[2],cloth[3],cloth[4],gem[3]),metal[1],1);
        fill("M-41 7Q-25 -42 4 -32Q-22 -26 -18 9Z",silk(cloth,-37,-28,-8,14));
        line("M-17 -25Q-24 -4 -14 13",metal[1],1.8);
        stud(-32,3,3,metal);
        stud(30,2,3,metal);
      },1-i*.04);
      mark(5,-12,19,set);
      line("M-9 23Q7 17 26 19",metal[1],1.25);
      plate("M-43 4L-56 -29L-29 -15L-22 1L-32 -6Z",alloy(metal,-47,-28,-23,4));
      gleam(-10,-39,8);
    });
  }
  function boots(set) {
    const {cloth,metal}=set;
    const boot=()=>{
      plate("M-16 -46H22L13 13L18 32L16 45H3L0 38L-17 46H-44Q-48 31 -30 26L-13 13Z",
        grad(-26,-34,24,8,cloth[1],cloth[2],cloth[3],cloth[4],iron[4]),metal[1]);
      fill("M-12 16L6 -18L2 6L-2 14L13 8L-9 24L6 24L-20 32L-25 23Z",cloth[4]);
      plate("M-18 -48L4 -43L25 -49L20 -33L-7 -23L-15 -29Z",alloy(metal,-14,-46,19,-30));
      plate("M-45 37Q-28 39 -12 33L16 29V37L-3 35L-16 42H-45Z",alloy(metal,-36,27,14,38));
      plate("M-37 28L-24 19L-13 29L-24 25Z",metal[2],metal[1],1.2);
      line("M-11 6L13 14",metal[3],6);
      line("M-11 5L13 13",metal[1],3);
      line("M-10 -22L-11 -2",metal[0],1.7);
      mark(4,-13,12,set);
    };
    group(-12,-7,11,boot,.92);
    group(29,9,5,boot);
    gleam(17,-32,7);
  }
  function cuff(set) {
    const {cloth,metal,gem}=set;
    group(0,0,-16,() => {
      const band="M-49 -21C-48 -47 49 -47 49 -21V20C47 46 -48 46 -49 20Z";
      plate(band,alloy(metal,-50,0,47,2));
      plate("M-46 -12Q-2 7 46 -12V17C40 40 -41 40 -46 17Z",
        grad(-47,0,47,0,cloth[4],cloth[2],cloth[3],cloth[4],gem[3],cloth[4]),metal[1],1.3);
      plate(ellipse(0,-20,45,15),alloy(metal,-45,-28,46,-30),metal[1],1.3);
      fill(ellipse(0,-20,40,11),grad(-40,-18,36,-18,cloth[4],iron[4],cloth[3],cloth[4]));
      pair(()=>{
        plate("M-39 -4L-26 4L-16 2L-22 14L-10 23L-29 18Z",alloy(metal,-32,-3,-13,19));
        stud(-37,14,3,metal);
      });
      mark(0,12,22,set);
      gleam(-31,-32,9);
    });
  }

  // 地区补给。用器皿轮廓、果实切面与封口纹章指示来源。
  function tea() {
    plate("M-29 30H33Q28 46 0 46Q-31 44 -29 30Z",alloy(brass,-30,26,35,46));
    plate("M-46 -16H46Q43 43 0 37Q-41 38 -46 -16Z",grad(-41,7,38,30,leaf[1],leaf[2],leaf[3],leaf[4]));
    plate(ellipse(0,-15,46,15),alloy(gold,-45,-24,46,-7));
    fill(ellipse(0,-15,41,11),silk(leaf,-1,-24,4,-8));
    line("M-41 -2Q0 16 40 -2",gold[1],2);
    line("M-34 16Q-28 24 -15 27",leaf[0],2);
    group(-4,-16,-13,()=>{
      plate("M0 0Q-16 -29 -37 -30Q-32 0 0 0Z",silk(leaf,-26,-29,-14,0));
      plate("M0 0Q10 -38 48 -35Q36 -3 0 0Z",silk(jade,14,-33,28,3),leaf[1]);
      line("M-30 -24L0 -1L39 -31",leaf[0],1.5);
    });
    gleam(-32,-7,7);
    jewel(5,21,8,10,leaf);
  }
  function brew() {
    group(0,0,-13,() => {
      line("M17 -24Q58 -32 48 -2Q45 17 26 21",dark,14);
      line("M17 -24Q58 -32 48 -2Q45 17 26 21",alloy(brass,23,-22,51,20),9);
      plate("M-33 -31H33L30 36Q0 48 -30 36Z",alloy(copper,-31,-19,29,13));
      belt(0,-29,71,12,iron);
      belt(0,36,66,11,iron);
      plate("M-24 -19L-14 -24H14L24 -19L21 17L10 30H-10L-21 17Z",silk(iron,-20,-22,25,33));
      group(0,4,0,flame,.67);
      plate("M-34 -31Q-43 -47 -24 -47Q-14 -61 0 -50Q19 -57 24 -44Q43 -42 32 -29L22 -31Q14 -25 -5 -31L-12 -17Q-20 -9 -21 -23L-22 -30Z",grad(0,-48,1,-17,ivory,gold[1],brass[2]));
      gleam(-27,-41,7);
    });
  }
  function storm() {
    group(0,0,11,() => {
      bottle("M-14 -33V-17L-38 7L-20 45H20L38 7L14 -17V-33Z",navy,()=>{},-32);
      plate("M6 -23L-20 12L-3 10L-11 41L22 0L6 2L17 -23Z",grad(0,-16,0,34,light,amber[1],amber[2],ivory));
      pair(()=>stud(20,31,3,steel));
      gleam(-10,6,8);
    });
  }
  function fig() {
    plate("M-12 -44Q-12 -28 -33 -8Q-62 31 -15 46Q44 60 44 12Q44 -6 13 -32L6 -44Z",
      grad(-22,-38,17,45,aqua[0],aqua[1],navy[2],navy[4],aqua[3]),aqua[0],2);
    fill("M-30 -7L-10 -23L-20 9L-34 18Z M5 -32L29 -8L21 3L12 -13Z",aqua[1]);
    fill("M-39 8L-19 33L-7 43L-28 33Z M15 3L36 12L23 30L10 37Z",aqua[2]);
    group(-10,-36,8,()=>wing(0,0,14,.86,aqua));
    plate("M-13 -34Q-32 -36 -37 -53Q-18 -51 -13 -34Z",silk(aqua,-32,-51,-17,-34));
    group(0,11,0,()=>radial(6,()=>line("M0 0V-22M-6 -17L0 -11L6 -17",ivory,2.8)));
    jewel(0,12,7,8,aqua,steel);
    gleam(-19,-12,8);
  }
  function wine() {
    group(0,0,-14,() => {
      bottle("M-12 -46V-16Q-13 -7 -28 1Q-45 17 -25 49H25Q45 17 28 1Q13 -7 12 -16V-46Z",aqua,()=>{},-45);
      belt(0,44,53,8,steel);
      pair(()=>wing(4,13,0,.92,steel));
      jewel(0,12,10,14,aqua);
      gleam(-6,1,8);
    });
  }
  function ink() {
    group(0,0,8,() => {
      bottle("M-14 -31L-41 -5L-33 31L-19 42H19L33 31L41 -5L14 -31Z",violet,()=>{},-31);
      pair(()=>{
        plate("M-7 34Q-31 31 -33 13Q-31 0 -23 10Q-30 13 -20 18Q-18 26 -7 34Z",alloy(steel,-28,8,-8,33));
      });
      plate("M0 -21Q-30 21 -1 26Q25 24 0 -21Z",silk(violet,-3,-17,12,23),violet[1]);
      gleam(-5,4,8);
    });
  }
  function honey() {
    bottle("M-16 -30V-23L-37 -12L-43 16L-28 38Q-1 53 28 38L43 16L37 -12L16 -23V-30Z",amber,()=>{},-31);
    plate("M-24 -26Q0 -21 24 -26L39 -13L29 -14L33 -6L8 -12L-13 -7L-21 -14L-39 -9Z",alloy(leather,-34,-29,25,-11),gold[0]);
    belt(0,-24,50,6);
    fill("M17 -12Q11 1 20 1Q29 1 22 -12Z",amber[1]);
    gleam(18,-6,4);
    function cell(x,y) {
      group(x,y,0,()=>plate("M0 -11L10 -5V6L0 11L-10 6V-5Z",silk(amber,-7,-9,9,16),gold[0],1.2));
    }
    cell(-11,6);cell(10,6);cell(0,23);
    gleam(-16,1,7);
  }
  function seal() {
    group(0,0,-9,()=>{
      plate(ellipse(0,4,49,49),alloy(brass,-46,0,46,0));
      plate(ellipse(0,-2,49,47),alloy(gold,-44,-30,27,44));
      plate(ellipse(0,-2,42,40),alloy(brass,-31,-28,34,27));
      line(ellipse(0,-2,38,36),gold[1],1.8);
      fill(ellipse(0,-2,35,34),silk(jade,-19,-33,26,22));
      pair(()=>{
        plate("M-27 -27L-23 -12L-10 -6L-13 -23L-4 -15L-3 4L-28 -4L-33 -17Z",alloy(gold,-27,-20,-4,4));
      });
      plate("M-21 -3L0 2L21 -3L7 10L0 29L-7 10Z",alloy(gold,-15,-2,17,20));
      jewel(0,4,7,10,amber);
      gleam(-31,-35,9);
    });
  }

  // 技能是在同一方格内的独立底光、运动轨迹和前景剪影。图标缩小时保留象牙色高光与职业色。
  function field(a,b,angle) {
    const bg=c.createRadialGradient(0,0,0,0,0,77);
    bg.addColorStop(0,a[2]);
    bg.addColorStop(.56,b[3]);
    bg.addColorStop(1,"#0c0a1a");
    c.fillStyle=bg;
    c.fillRect(-62,-62,124,124);
    group(0,0,angle,() => {
      for(let i=0;i<21;i++) {
        group((i*27)%76-47,(i*11)%93-46,-3,() => {
          fill("M-26 0L9 -1L17 0L-12 1Z",i%3 ? "#fff7d728" : a[1]+"61");
          if(i%4===1) gleam(14,0,3+i%5);
        },.62+i%4*.17);
      }
    });
  }
  function glyph(p,a) {
    line(p,"#29142adf",5);
    fill(p,grad(0,-40,0,59,"#ffe494",ivory,"#fffbeb",a[1],a[2]));
    line(p,ivory,1.6);
  }
  function slash(a,b) {
    fill("M-51 17C-27 -67 51 -41 53 34C37 -16 -11 -43 -51 17Z",
      grad(-41,-5,41,-1,a[2]+"21",a[1],b[1]+"44"));
    line("M-47 19Q-10 -62 50 26",a[1],1.8);
  }
  function cleave() {
    field(ruby,copper,-40);
    group(3,2,-40,()=>slash(amber,ruby));
    glyph("M-48 29L-6 -4L-13 -16L-26 -11L-25 -29L-17 -42L-3 -35L-9 -28L6 -15L22 -30Q48 -14 38 22L30 34Q24 6 3 11L-38 44Z",ruby);
    fill("M5 -7L21 -24L33 -10L17 6Z",ruby[3]);
    group(19,-9,38,()=>{
      fill("M-9 6Q-6 2 -6 -3Q-6 -9 0 -9Q6 -9 6 -3Q6 2 9 6Z",ivory);
      fill(ellipse(0,8,2),gold[1]);
    },.79);
    gleam(33,-15,9);
  }
  function crash() {
    field(amber,ruby,4);
    radial(10,()=>fill("M-3 -23L1 -55L4 -24Z","#ffd8989a"));
    glyph("M-46 -19L-24 -32L-10 -12L-17 15L-42 8Z M-18 -35L3 -43L25 -26L17 -1L-10 20L-3 -13Z M24 6L47 -6L33 15L49 24L29 26L25 44L13 30L-10 41L0 22L14 17Z",amber);
    fill("M-37 -14L-22 -20L-17 -13L-29 -9L-26 2L-33 -3Z M-8 -24L4 -32L15 -25L5 -16Z",copper[3]);
    fill("M6 20L19 13L17 20L28 15L21 25L18 23L12 29Z",ruby[3]);
    gleam(22,22,7);
  }
  function nock() {
    field(jade,jade,-31);
    group(-3,-2,25,()=>slash(jade,leaf));
    glyph("M-48 7L-26 6L-16 11L13 -10L-11 -14L47 -36L24 18L20 -1L-12 20L-21 33L-46 41L-34 24L-22 19Z M-45 -8Q-24 -30 4 -30Q-22 -24 -45 -8Z M-9 39Q14 33 32 18Q21 35 -9 39Z",jade);
    fill("M-42 10L-23 10L-21 14Z M29 -14L39 -27L29 -3Z",jade[3]);
    gleam(38,-28,7);
  }
  function dive() {
    field(leaf,jade,38);
    group(0,0,-62,()=>slash(jade,jade));
    glyph("M-48 -43Q-24 -25 2 -24L21 -11L13 -9L39 1L25 5Q21 19 12 24L4 17L-7 24L-5 15L-27 4L-11 4L-36 -8L-18 -8L-46 -24L-21 -20Z M30 7Q51 8 39 34Q35 19 19 24Z M-43 4L-13 22L-4 42L-30 30L-19 29Z M9 -43L25 -36L35 -11L22 -21Z",leaf);
    fill("M-2 -5L25 3L17 10L11 7Z M-20 -17L3 -9L-7 -15Z",jade[4]);
    fill(ellipse(17,6,2.1),ruby[2]);
    gleam(16,4,2.4);
  }
  function shot() {
    field(aqua,aqua,-29);
    group(0,0,-28,() => {
      glyph("M-45 -21L-5 -19L-20 -10Z M-45 21L-18 11L-5 18Z M-52 0L-17 -6L-20 4Z",aqua);
      group(17,0,0,() => {
        line(ellipse(0,0,28),dark,7);
        line(ellipse(0,0,28),aqua[0],4);
        fill(ellipse(0,0,25),iron[3]);
        radial(5,()=>fill("M-2 -8Q15 -14 1 -23Q-8 -25 -13 -18Q-1 -20 -7 -5Z",ivory));
        fill(ellipse(0,0,7),amber[1]);
      });
    });
    gleam(34,-22,7);
  }
  function dump() {
    field(amber,copper,60);
    group(0,0,166,()=>slash(amber,ruby));
    glyph("M-24 -40H24L18 -27H-18Z M-10 -21H10V-3H-10Z M-21 2H21L31 17H-31Z M-46 -29L-24 -21L-20 -8L-33 -13L-31 -5Z M46 -29L24 -21L20 -8L33 -13L31 -5Z M-49 12L-20 23L-6 23L0 37L6 23L20 23L49 12L28 32L43 38L9 35L0 49L-9 35L-43 38L-28 32Z",amber);
    gleam(-21,18,10);
    gleam(27,21,7);
  }
  function seed() {
    field(violet,navy,-65);
    line(ellipse(0,0,37),violet[1],1.8);
    group(0,0,35,()=>line(ellipse(0,0,27,53),violet[1],1.2));
    glyph("M-8 -39L-3 -18L13 -12L-2 -6L-8 16L-15 -5L-31 -12L-15 -18Z M-44 5Q-12 2 0 26Q13 0 46 0Q37 25 9 32L1 46L-10 34Q-37 27 -44 5Z M23 -43L28 -31L40 -28L28 -24L23 -12L19 -24L7 -28L19 -31Z",violet);
    fill("M-34 11L-9 26L-22 21Z M9 24L36 7L28 19Z",violet[3]);
    gleam(-8,-11,9);
  }
  function collapse() {
    field(violet,violet,-20);
    radial(8,()=>fill("M-4 -54L-9 -32L-1 -47Z",violet[1]));
    radial(3,()=>glyph("M-31 -22Q-8 -56 32 -20L15 -19L19 -10Q-1 -30 -31 -22Z",violet));
    glyph("M0 -20L6 -5L22 0L6 6L0 20L-6 6L-21 0L-6 -6Z",violet);
    fill(ellipse(0,0,6),violet[4]);
    gleam(-35,-26,6);
  }

  const artifacts = [
    ["war_echo",warEcho], ["war_guard",warGuard], ["hunt_echo",huntEcho], ["hunt_guard",huntGuard],
    ["steam_echo",steamEcho], ["steam_guard",steamGuard], ["moon_echo",moonEcho], ["moon_guard",moonGuard],
    ["dawn_mantle",()=>mantle(dawn)], ["dawn_boots",()=>boots(dawn)], ["dawn_cuff",()=>cuff(dawn)],
    ["dusk_mantle",()=>mantle(dusk)], ["dusk_boots",()=>boots(dusk)], ["dusk_cuff",()=>cuff(dusk)],
    ["grove_tea",tea], ["forge_brew",brew], ["storm_drop",storm], ["frost_fig",fig],
    ["sky_wine",wine], ["abyss_ink",ink], ["dune_honey",honey], ["hunt_seal",seal]
  ];
  const arts = [
    ["bell_cleave",cleave], ["rampart_crash",crash], ["gale_nock",nock], ["talon_dive",dive],
    ["turbine_shot",shot], ["piston_dump",dump], ["astral_seed",seed], ["astral_collapse",collapse]
  ];
  // 散件只共享职业材质，轮廓按部位绘制。每个扣饰在小尺寸下仍有可辨认的负形。
  const metalKit = [steel, gold, copper, steel];
  const clothKit = [ruby, jade, leather, navy];
  const stones = [ruby, leaf, amber, violet];
  function clasp(i, x, y, scale) {
    const m = metalKit[i], g = stones[i];
    group(x, y, 0, () => {
      if (i === 0) {
        pair(() => plate("M2 -12L14 -6L22 -11L19 7L5 15Z", alloy(m,4,-11,18,13)));
        plate("M0 -24L10 -9L6 11L0 23L-7 11L-10 -9Z",alloy(gold,-9,-11,9,16));
      } else if (i === 1) {
        pair(() => wing(0,6,6,.6,jade));
        plate("M-10 0L0 -20L10 0L0 23Z", alloy(gold,-8,-10,8,16));
      } else if (i === 2) {
        radial(8,()=>belt(0,-16,10,10,m));
        plate(ellipse(0,0,17),alloy(brass,-12,-8,12,8));
        plate(ellipse(0,0,13),silk(iron,-6,-4,6,12),gold[1]);
      } else {
        plate("M-4 -21C-32 -10 -19 29 8 17L21 5Q7 11 -2 3Q-12 -8 -4 -21Z",alloy(gold,-18,-17,2,18));
        group(6,-5,8,()=>star(15));
      }
      jewel(i===3?5:0,i===3?-4:0,8,i===2?8:12,g);
    },scale);
  }
  function tunic(i) {
    const f=clothKit[i],m=metalKit[i];
    group(0,0,-9,()=>{
      plate("M-18 -45Q0 -40 18 -45L22 -34L46 -24L51 1L32 7L27 44L0 32L-27 44L-32 7L-51 1L-46 -24L-22 -34Z",silk(f,-32,-29,21,30));
      pair(()=>{
        plate("M0 9L23 -3L39 38L17 48L4 21Z",silk(f,7,12,37,29),m[1]);
        line("M10 16L23 38L34 33",gold[1],2);
        plate("M4 -21L27 -34L45 -26L51 -9L25 -6L24 12L4 1Z",alloy(i===1||i===3?f:m,35,-35,18,0));
        plate("M0 -20L21 -35L30 -31L17 -4L0 10Z",silk(iron,-12,-27,14,2),m[1]);
        if(i===0)plate("M21 -3L28 -16L45 -22L50 -17L46 1L29 3Z",alloy(steel,31,-21,43,2));
        if(i===1)wing(12,-15,-8,.82,leaf);
        if(i===2){belt(32,-19,12,30,brass);stud(32,-12,5,iron);}
        if(i===3)plate("M8 -24L35 -44L24 -8L13 1Z",silk(violet,6,-25,34,-20),gold[1]);
      });
      plate("M-17 -42Q0 -34 17 -42L0 -16Z",dark,m[1]);
      belt(0,13,53,12,leather);
      clasp(i,0,-6,.88);
      stud(0,15,5,m);
      gleam(-26,-27,8);
    });
  }
  function girdle(i) {
    const f=clothKit[i],m=metalKit[i];
    group(0,0,-18,()=>{
      plate(ellipse(0,-6,50,27),silk(leather,-26,-28,19,22),m[1]);
      fill(ellipse(0,-11,37,12),dark);
      plate("M-49 -12Q0 19 49 -12V14Q4 48 -49 14Z",silk(f,-4,-11,5,32),m[1]);
      line("M-46 8Q0 37 46 8",gold[1],2);
      pair(()=>{
        group(35,6,-19,()=>belt(0,0,10,33,m));
        stud(43,3,3.4,m);
        if(i===2)group(27,8,-16,()=>belt(0,0,8,25,iron));
      });
      plate(ellipse(0,16,21,20),alloy(m,-20,2,13,29),m[1]);
      clasp(i,0,15,1.1);
      if(i===1||i===3) {
        plate("M27 14Q24 34 33 46L44 39L33 12Z",silk(f,25,19,39,30),gold[1]);
        stud(30,16,4);
      }
      gleam(-14,2,7);
    });
  }
  function pendant(i) {
    group(-1,1,12,()=>{
      const m=metalKit[i],g=stones[i];
      plate(ellipse(0,-28,18,21),alloy(m,-14,-47,14,-12),gold[1]);
      fill(ellipse(0,-28,11,14),dark);
      stud(0,-44,6,g);
      if(i===1)pair(()=>wing(5,23,-6,.88,gold));
      if(i===0)pair(()=>plate("M12 0L35 -10L29 31L13 27Z",alloy(copper,20,-8,26,27)));
      if(i===2)belt(0,10,65,17,iron);
      if(i===3)pair(()=>jewel(21,16,7,15,aqua));
      clasp(i,0,7,1.25);
      jewel(0,38,8,13,g,m);
      gleam(-14,-35,7);
    });
  }
  function greaves() {
    group(0,0,8,()=>{
      pair(()=>{
        plate("M0 -39H31L37 4L31 45L11 48L0 -1Z",silk(iron,1,-33,35,20),steel[1]);
        plate("M4 -18L35 -26L38 -4L14 7Z",alloy(brass,14,-20,32,4));
        plate("M11 4L24 -2L39 1L29 33L16 35Z",alloy(steel,12,9,34,20));
        jewel(24,11,6,9,aqua);
        belt(21,38,21,7,gold);
      });
      belt(0,-36,68,13,leather);
      clasp(0,0,-32,.64);
    });
  }
  const singles = [];
  for (const [i,keys] of [
    ["gatebreaker","counterweight","sundial_stud"], ["kite_coat","reed_lariat","sun_disk"],
    ["valve_coat","relay_belt","hammer_pin"], ["winter_tide","meridian_sash","moon_shard"]
  ].entries()) {
    [tunic,girdle,pendant].forEach((fn,j)=>singles.push([keys[j],()=>fn(i)]));
  }
  singles.push(
    ["launch_boots",()=>{boots({cloth:jade,metal:gold,gem:leaf});wing(25,-9,-7,.76,steel);}],
    ["tidal_mantle",()=>{mantle({cloth:aqua,metal:brass,gem:jade});clasp(1,2,-15,.78);}],
    ["sky_chime",()=>{cuff({cloth:iron,metal:gold,gem:aqua});jewel(3,40,10,15,aqua);}],
    ["crowd_stride",greaves]
  );
  return {artifacts,arts,singles};
};
