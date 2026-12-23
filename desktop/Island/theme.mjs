// A small, original, vector stationery set for the two desktop clients.
// Paths use move (0), line (1), cubic (2), close (3) in top-left layout units.
// Only geometry and sRGB colours are emitted. No game input or external images.
import {writeFileSync} from 'node:fs'
const scenes = {}
let active, tx=[1,0,0,1,0,0]
const scene=(name,f)=>{active=scenes[name]=[]; f()}
function local(x,y,angle,scale,f,sy=scale){
  const old=tx,[a,b,c,d,e,h]=tx,r=angle*Math.PI/180,cs=Math.cos(r),sn=Math.sin(r)
  tx=[(a*cs+c*sn)*scale,(b*cs+d*sn)*scale,(c*cs-a*sn)*sy,(d*cs-b*sn)*sy,a*x+c*y+e,b*x+d*y+h]
  f(); tx=old
}
function pen(c,w,p){
  const [a,b,h,d,x,y]=tx
  const out=[], round=n=>Math.round(100*n)/100
  for(let i=0;i<p.length;){
    const op=p[i++]
    if(![0,1,2,3].includes(op))throw Error("Broken vector path at "+p.slice(i-6,i+6))
    out.push(op)
    for(let j=0;j<(op===2?3:op===3?0:1);j++){
      let X=p[i++],Y=p[i++]; out.push(round(X*a+Y*h+x),round(X*b+Y*d+y))
    }
  }
  if(!out.every(Number.isFinite))throw Error("Path data")
  active.push({c,w:round(w*Math.hypot(a,b)),p:out})
}
const fill=(c,...p)=>pen(c,0,[0,...p,3])
const line=(c,w,...p)=>pen(c,w,[0,...p])
function poly(c,...a){fill(c,...a.slice(0,2),...a.slice(2).flatMap((n,i)=>i%2?[n]:[1,n]))}
function rect(c,x,y,w,h,r=0){
  const u=x+w,v=y+h,t=r*.447715
  if(!r)return poly(c,x,y,u,y,u,v,x,v)
  fill(c,x+r,y,1,u-r,y,2,u-t,y,u,y+t,u,y+r,1,u,v-r,2,u,v-t,u-t,v,u-r,v,1,x+r,v,2,x+t,v,x,v-t,x,v-r,1,x,y+r,2,x,y+t,x+t,y,x+r,y)
}
function dot(c,x,y,rx,ry=rx){
  let a=rx*.552285,b=ry*.552285
  fill(c,x-rx,y,2,x-rx,y-b,x-a,y-ry,x,y-ry,2,x+a,y-ry,x+rx,y-b,x+rx,y,2,x+rx,y+b,x+a,y+ry,x,y+ry,2,x-a,y+ry,x-rx,y+b,x-rx,y)
}
function glint(x,y,s,c='fffdeb'){
  local(x,y,0,s,()=>fill(c,0,-1,2,.18,-.26,.25,-.2,.83,0,2,.26,.17,.18,.3,0,1,2,-.18,.3,-.25,.18,-.83,0,2,-.25,-.18,-.18,-.26,0,-1))
}
function petal(x,y,r,angle,color){
  local(x,y,angle,r,()=>fill(color,0,0,2,-.43,-.5,-.34,-1,.05,-1.07,2,.33,-.71,.39,-.29,0,0))
}
function flower(x,y,r,c='fffef0',core='ffb53d'){
  for(let i=0;i<5;i++)local(x,y,i*72+15,r,()=>dot(c,0,-.54,.4,.51))
  dot(core,x,y,r*.4)
}
function sprout(x,y,s,a=0,light='93cc54',dark='58ac55'){
  local(x,y,a,s,()=>{
    line(dark,3.4,1,7,2,1,1,0,-4,-6,-8)
    fill(dark,0,0,2,-13,0,-17,-8,-17,-14,2,-7,-15,-.5,-10,0,0)
    fill(light,-1,-1,2,0,-12,8,-18,19,-17,2,18,-6,12,0,-1,-1)
    line('ffffff85',1.7,2,-4,2,4,-8,9,-11,13,-13)
  })
}
function cloud(x,y,s,shade='fffdeed9'){
  local(x,y,0,s,()=>{
    fill(shade,-42,0,2,-45,-6,-35,-11,-29,-10,2,-28,-17,-21,-21,-14,-19,2,-11,-33,12,-35,15,-19,2,25,-21,30,-16,31,-10,2,41,-10,47,-4,42,0,2,31,3,-36,3,-42,0)
    dot('ffffff96',-48,0,2.8,2)
  })
}
function postbox(x,y,s){
  local(x,y,0,s,()=>{
    dot('c69b53',0,20,8,2); rect('8c6841',-2,3,4,17,1);rect('b8844f',-1,3,2,17,.8)
    rect('d46243',-11,-4,22,13,3);rect('ff8761',-11,-7,22,13,6)
    rect('b84f3f',-10,-5,10,12,3.7);line('ffdac2',1.6,-8,-.5,1,-3,-.5)
    line('a74a3b',2,4,1,1,4,-12,1,8,-12);rect('fe5946',3,-13,7,5,1);dot('ffe7a6',4,1,1.4)
  })
}
function palm(x,y,s,tilt){
  local(x,y,tilt,s,()=>{
    fill('91573a',-6,0,2,-7,-17,-5,-30,-16,-59,1,-9,-61,2,0,-48,7,-26,6,0)
    fill('c98c51',-5,-2,2,-6,-21,-5,-32,-15,-58,1,-10,-58,2,-2,-36,2,-19,3,-3)
    for(let i=0;i<5;i++)local(-1-i*i*.29,-9-i*10,-8-i*2,1-i*.055,()=>{
      line('92583b',2,-4,0,2,-2,2,1,2.4,5,0)
      line('e8b96b',1.4,-4,2,1,-1,3)
    })
    local(-13,-56,0,1,()=>{
      for(let [a,s,l,d]of [[-104,1,'30a169','238965'],[-75,1.05,'68c153','2b9e5c'],[-32,.84,'8acf55','49ae54'],[36,1,'6ccf58','3eae59'],[81,1,'41bb65','279760'],[121,.84,'69bd4b','309554'],[-141,.82,'5fba50','239457']]){
        local(0,0,a,s,()=>{
          fill(d,0,3,2,-11,-10,-9,-25,10,-36,2,6,-28,11,-25,10,-20,1,6,-21,1,10,-17,2,9,-8,4,-1,0,3)
          fill(l,0,2,2,-13,-9,-9,-28,10,-36,2,3,-27,1,-14,0,2)
          line('e0f5939c',1.3,-3,-10,2,-5,-16,-1,-23,3,-26)
        })
      }
      for(let [x,y] of [[-7,5],[5,5],[-1,12]]){
        dot('7c5332',x,y,5.2,5.7);dot('aa7233',x-1,y-1.8,4.3,4.3);dot('e7b25e',x-2,y-3,1.5,1)
      }
    })
  })
}
function cottage(x,y,s){
  local(x,y,0,s,()=>{
    dot('b89652',0,37,56,7)
    rect('b65e3e',16,-41,12,24,2);rect('85452f',13,-44,18,6,2)
    line('fff8def2',4,23,-49,2,34,-52,20,-59,38,-57)
    dot('fff8de',42,-59,1.8)
    rect('9b6239',-40,-3,80,40,6)
    rect('ffe09a',-38,-8,76,41,4)
    rect('f7c076',-38,-2,76,8,3)
    for(let k=0;k<3;k++)line('ffefbe',1.7,-37,11+k*8,1,37,11+k*8)
    rect('d48746',-38,29,76,5,1.5)
    fill('b75134',-50,0,1,-38,-24,2,-35,-35,-19,-37,10,-35,2,29,-36,35,-31,40,-22,1,50,0,2,49,7,-47,8,-50,0)
    fill('ef7956',-49,-2,1,-37,-26,2,-34,-37,33,-38,37,-26,1,49,-2,2,40,3,-39,3,-49,-2)
    for(let j=0;j<3;j++)for(let i=0;i<7;i++){
      const X=(i-3)*(10+j*1.5),Y=-25+j*10
      line(j%2?'dc5740':'e96247',3,X-5,Y,2,X-3,Y+6,X+4,Y+6,X+5,Y)
      if((i+j)%3===0)line('ffae79',1.7,X-3,Y-2,1,X,Y-2)
    }
    fill('ffefb7',-24,3,1,-1,-28,1,23,3,1,18,8,1,-18,8)
    line('ad4b32',9,-25,4,1,0,-27,1,25,4)
    line('ff9c60',7,-25,1,1,0,-29,1,25,1)
    dot('965b38',0,-9,6.7);dot('6fc5be',0,-9,4.7)
    line('fff3c9',1.3,-4,-9,1,4,-9);line('fff3c9',1.3,0,-13,1,0,-5)
    for(let k of [-1,1]){
      let X=25*k
      rect('b67a43',X-9,7,18,18,4);rect('fff6cf',X-8,7,16,16,4)
      rect('7bc4c7',X-6,9,12,12,2);rect('ace4d4',X-5,10,4.5,4,1)
      line('fff5c9',2,X,8,1,X,22);line('fff5c9',2,X-6,15,1,X+6,15)
      rect('a66d39',X-10,22,20,3,1.5)
    }
    rect('a96a3a',-12,3,24,32,10);rect('965733',-12,18,24,17,1)
    rect('32968c',-9,6,18,27,8);rect('32968c',-9,15,18,18,1)
    for(let k of [-5,0,5])line('248078',1.1,k,17,1,k,31)
    dot('fff4b9',0,13,4.4);dot('86c6b9',0,13,2.8);dot('ffcf4a',6,23,2)
    rect('c3864c',-16,33,32,5,2);rect('ffd89b',-15,32,30,3,1);rect('db975d',-19,37,38,4,1)
    rect('ffe5ac',-18,36,36,2,1)
  })
}
function bush(x,y,r){
  local(x,y,0,r,()=>{
    dot('65ac4f',0,0,18,6)
    for(let [X,Y,a,c] of [[-5,-1,-55,'419c54'],[-3,0,-21,'73bf4a'],[5,2,53,'409e50'],[5,0,14,'86cc4f'],[0,5,34,'a5d94e'],[1,5,-44,'59b64e']])petal(X,Y,15,a,c)
    dot('d5ee71',5,-10,2.8,1.5)
  })
}
function island(){
  // Flat, layered sea foam, a distant headland, then the main sandbar.
  fill('6acdc2',298,119,2,330,107,342,118,362,106,2,377,95,397,115,409,112,2,421,99,440,108,454,119)
  dot('8be0cb',662,115,58,8)
  dot('75d4c3',680,113,17,12);dot('75d4c3',704,118,26,23)
  rect('50cac1/4bc7b8',0,118,704,50)
  rect('7fdfcf',0,118,704,3)
  for(let [x,y,w]of [[14,125,53],[102,137,29],[179,145,74],[309,124,23],[338,142,26],[403,145,17],[662,130,29],[687,143,9],[626,121,19]])rect('defdedbb',x,y,w,2,1)
  // A little sail on the horizon.
  local(371,118,0,.83,()=>{
    fill('fffceb',-11,-2,1,2,-23,1,1,-2)
    fill('ffcc4b',5,-20,1,13,-2,1,4,-2)
    fill('c97645',-15,1,1,15,1,1,10,6,1,-8,6)
    line('fff9e4',2.6,-19,7,1,15,7)
  })
  dot('a9f5de',536,139,125,18);dot('f5ffdd',534,137,119,19)
  dot('eab25d',535,134,114,19);dot('ffd985',533,130,115,20)
  dot('ffe39f',570,137,55,8)
  for(let [x,y,r]of [[512,143,1.8],[462,133,1.4],[469,131,1.7],[594,139,1.4],[591,142,1.1],[557,146,1.4],[609,130,2.4],[475,144,1.6],[503,140,1.3]])dot('dfa55c',x,y,r,1)
  // Rounded trees behind the house.
  for(let [X,Y,s] of [[483,104,.88],[594,101,.96],[608,112,.75]]) {
    local(X,Y,0,s,()=>{
      rect('965d32',-4,-8,8,22,2);dot('66a744',0,-14,24,21)
      dot('79c84d',-11,-20,15,16);dot('79c84d',10,-22,15,17);dot('98d358',-3,-33,15,16)
      dot('bfe670',-8,-40,5,2.8);dot('cfed6a',-4,-35,2);dot('55ad48',8,-9,5,3)
      flower(15,-22,4.5,'ffbd67','ff835b')
    })
  }
  fill('a4d361',431,118,2,445,100,480,108,508,105,2,563,99,633,108,631,119,2,606,136,449,132,431,118)
  fill('77bc4d',440,120,2,482,131,584,130,620,120,2,613,135,455,136,440,120)
  fill('ffda89',523,115,1,547,115,2,548,127,548,127,571,135,1,539,140,2,519,133,536,126,523,115)
  cottage(536,84,.96)
  palm(457,123,.94,-8);palm(614,121,.75,23)
  for(let x of [580,589,598,607])rect('fee7b2',x,107,6,16,2)
  rect('f9d08e',578,112,33,3,1)
  bush(482,119,.98);bush(592,120,.8);bush(630,123,.7);bush(444,122,.65)
  postbox(570,105,1.04)
  for(let [x,y,c]of [[475,111,'ff8556'],[484,117,'fffde7'],[495,112,'fff1f1'],[505,121,'ff8356'],[601,118,'fffef3'],[592,111,'ff8f6a'],[620,122,'ffffe6'],[451,122,'ffe7d1']])flower(x,y,3.9,c)
  for(let [x,y]of [[436,130],[503,143],[585,134],[638,132]])dot('fff4c6',x,y,2.4,1.4)
  local(486,138,18,1,()=>{
    for(let k=0;k<5;k++)local(0,0,k*72,1,()=>line('f08051',3,0,0,1,0,-5))
    dot('ffbf7c',0,0,2.3)
  })
}


function lettering(){
  // Soft hand-lettered mark. Draw one joined paper edge before inking each letter.
  const paths=[
    [1,35,1,13,2,2,14,-1,18,-1,19,2,1,31,35,0,7,23,1,25,23],
    [44,35,1,43,13,0,44,24,2,49,6,64,8,64,22,1,64,35],
    [78,14,1,78,35,0,78,1,1,78,1.6],
    [92,35,1,91,13,0,92,22,2,97,7,110,9,110,21,1,110,35,0,110,22,2,115,7,128,9,128,21,1,128,35],
    [163,14,1,163.7,35,0,163,21,2,158,7,140,10,141,25,2,142,40,159,40,163,27],
    [178,-1,1,178,30,2,178,34,179,35,181,35],
    [196,1,1,196,35,2,229,40,230,-4,196,1],
    [233,13,1,233,26,2,233,41,250,40,253,25,0,253,13,1,254,35],
    [277,12,2,261,12,261,36,277,36,2,293,36,293,12,277,12]
  ]
  for(let [offset,weight,one,two]of [[4,19.7,'41988466','41988466'],[0,19.5,'fffceb','fffceb'],[1.9,10,'a97848','17695e'],[0,9.6,'765035','218770']]){
    paths.forEach((p,k)=>local(50,45+offset+([1,0,0,-1,0,-1,0,1,1][k]),0,1,()=>line(k<6?one:two,weight,...p)))
  }
  local(129,37,3,.85,()=>{
    fill('fffceb',-22,-17,2,-22,-23,-6,-21,-1,-14,2,3,-22,22,-25,24,-19,2,26,-10,19,2,2,5,1,-4,5,2,-19,2,-23,-11,-22,-17)
    sprout(0,0,1,0,'96c74e','4da359')
  })
  dot('74503b',128,45,5.3)
}
function backdrop(mac=false){
  rect('87dedd/b4eee1',0,0,704,147)
  if(!mac)for(let j=0;j<6;j++)for(let i=0;i<26;i++)dot('fffef636',6+i*28+j%2*14,5+j*21,1.7)
  dot('fff8c14d',649,48,40);dot('fff4b8',649,48,31);dot('ffdc68',649,48,28)
  dot('ffe67c',642,41,18)
  cloud(660,66,.91,'ffffef');cloud(351,98,.67,'faffefbc');cloud(17,92,.89,'ffffefe0')
  cloud(271,18,.56,'f7fff3ad');cloud(491,35,.53,'fffef0c7')
  for(let [x,y,s]of [[376,45,1.05],[399,31,.68],[602,31,.63]]){
    local(x,y,-12,s,()=>line('428a88',3.3,-10,-4,2,-4,-5,-1,-2,0,1,2,2,-3,6,-5,11,-4))
  }
  rect('4cc8b9/32b29e',0,142,704,436)
  // Dappled water motif behind the stationery.
  if(!mac)for(let j=0;j<16;j++)for(let i=0;i<15;i++){
    const x=-8+i*53+(j%2)*26.5,y=158+j*29
    local(x,y,0,1,()=>{
      if((i+3*j)%4===0) {
        petal(-1,0,10,-50,'c6f3bb53');petal(1,1,13,36,'c6f3bb53')
      }else if(i%2===0)dot('f6ffe257',0,0,2.2)
      else line('c5fce841',2,-10,0,2,-8,2,-4,3,0,0,2,3,3,7,2,10,0)
    })
  }
  island()
  if(mac){
    local(13,8,0,.84,lettering)
  }else{
    lettering()
    glint(348,45,7,'fffef7');glint(31,47,6);glint(333,25,4.7,'fff284');glint(656,97,6)
    rect('168b8061',47,100,285,31,15.5)
    rect('fff9df',47,98,285,30,15)
    for(let x of [145,263])dot('bdae8b',x,113,2)
  }
  // Rounded paper with a slight irregularity, a thick ivory edge and a soft bottom shadow.
  rect('1686746a',26,163,652,397,42)
  rect('e3cfa0',26,158,652,397,42)
  rect('fffef1',26,154,652,396,42)
  rect('fff9e9',30,158,644,388,38)
  if(!mac)for(let i=0;i<2;i++){
    let y=243+i*71
    for(let x=116;x<639;x+=10)line('e4dac0',2,x,y,1,x+3.4,y)
  }
}
function folder(){
  local(29,30,-7,1,()=>{
    rect('cb8945',-24,-18,22,17,5);rect('e8a547',-24,-19,21,17,4.6)
    rect('cd8041',-24,-14,47,34,5)
    rect('f2b24e',-24,-15,47,33,4.6)
    local(1,-4,11,1,()=>{
      rect('cbb783',-18,-11,36,21,2.4)
      rect('fffef5',-18,-12,36,21,2.4)
      rect('acd7bc',-14,-9,22,2.6,1.3)
    })
    fill('db9342',-24,-3,2,-24,-6,-22,-7,-19,-7,1,22,-7,2,26,-7,27,-6,26,-2,1,23,17,2,23,20,20,21,16,21,1,-19,21,2,-23,21,-24,20,-24,17)
    fill('ffd569',-24,-4,2,-24,-7,-22,-8,-19,-8,1,22,-8,2,26,-8,27,-7,26,-3,1,22,16,2,22,19,19,19,16,19,1,-19,19,2,-23,19,-24,18,-24,15)
    fill('ffc358',-24,10,2,-18,15,15,15,24,4,1,22,16,2,22,19,19,19,16,19,1,-19,19,2,-23,19,-24,18,-24,15)
    line('ffe999',2.4,-18,-5,1,19,-5)
    dot('fffbe6',2,6,9.6);sprout(2,8,.37,-5,'9dcd4d','499951')
  })
}
function key(){
  local(28,29,40,1,()=>{
    rect('bd793b',-3,-4,8,27,3)
    rect('bd793b',-3,12,16,6,2);rect('bd793b',-3,20,15,6,2)
    rect('ffd057',-4,-4,8,27,3)
    rect('ffce54',-3,10,15,6,2);rect('ffce54',-3,18,14,6,2)
    line('fff0a3',2.5,-1,6,1,-1,20)
    dot('bf783d',0,-9,14);dot('ffce4e',-1,-11,14);dot('ffe279',-1,-12,11.8)
    dot('b97941',-1,-11,7.8);dot('fffae9',-1,-10,6.3)
    line('fff6b9',2.5,-12,-11,2,-12,-17,-7,-21,-3,-21)
    fill('26998d',0,4,2,-9,-7,-21,1,-15,9,2,-12,13,-5,10,0,6)
    fill('54c7a7',-1,4,2,-6,-3,-17,0,-15,5,2,-14,9,-6,9,-1,4)
    fill('36ae9a',1,4,2,12,-6,19,0,16,6,2,15,12,5,9,1,5)
    dot('147869',0,5,4.2); dot('54c6a7',-.6,4.3,3.9)
  })
  glint(49,23,5.3,'ffb843')
}
function gift(){
  local(29,29,6,1,()=>{
    rect('c18f56',-20,-6,40,29,5)
    rect('edb871',-20,-8,40,28,4)
    rect('ffda99',-20,-8,36,28,4)
    rect('d89750',-20,-6,40,8,2)
    rect('f47356',-4,-7,9,27)
    rect('ff9474',-3,-6,2,24)
    for(let a of [-1,1]) {
      local(0,-11,0,a,()=>{
        fill('d85443',0,3,2,-2,-5,7,-18,14,-12,2,23,-3,12,3,0,3)
        fill('ff8b67',0,1,2,3,-8,9,-16,15,-10,2,21,-3,10,1,0,1)
        fill('c54937',4,-2,2,8,-10,15,-9,13,-6,2,12,-3,8,-2,4,-2)
      },1)
    }
    rect('bd8549',-23,-10,46,11,3)
    rect('ffe4a9',-23,-12,46,10,3)
    rect('fa7358',-5,-12,10,10)
    dot('ff9471',0,-12,5.3,4.6)
    line('ffe598',2,-17,-9,1,-9,-9)
    flower(12,11,4.1,'fffdef','efa84a')
  })
}
function magnifier(){
  local(14,14,-40,1,()=>{
    rect('72533f',-2,2,4.4,12,1.8)
    dot('644b38',0,-4,8.6);dot('faffe5',0,-4,6.1);dot('93d8c9',0,-4,5.2)
    line('fffdef',2.2,-3,-5,2,-2,-7,1,-8,2,-7)
  })
}
function plane(){
  local(15,15,-8,1,()=>{
    fill('885731',-14,-2,1,13,-11,1,5,13,1,-3,6,1,-7,10,1,-7,3)
    poly('fff6cf',-14,-4,13,-12,4,10,-3,4,-7,8,-7,1)
    poly('eabc75',-7,1,13,-12,-2,4,-6,8)
    poly('fffef2',-2,3,13,-12,4,10)
  })
}
function note(){
  dot('e5ac5c',13,13.5,10);dot('ffdc77',13,12.5,10)
  dot('976038',13,8,1.4);line('976038',2.6,13,12,1,13,17)
}
scene('backdrop',backdrop)
scene('macBackdrop',()=>backdrop(true))
scene('folder',folder);scene('key',key);scene('parcel',gift)
scene('glass',magnifier);scene('plane',plane);scene('note',note)
scene('warning',()=>{dot('d76048',13,13,10.6);dot('fffbec',13,18.5,1.45);line('fffbec',2.8,13,7,1,13,13.5)})
scene('ok',()=>{dot('299f7b',13,13,10.6);line('fffdf3',2.7,8,13,1,11.6,16.5,1,18,9.2)})
scene('shoot',()=>sprout(14,17,.63,8,'8bc956','388e5a'))
scene('chevron',()=>line('267563',2.4,2,2,1,6,6,1,2,10))
// Footer illustrations follow the colors and curved forms of the island.
scene('signature',()=>{
  dot('ecd699',16,25.2,12,2.5)
  dot('c79951',16,24,7.2,2.2)
  dot('d9b161',11,24,3.9,1.7)
  sprout(15,18,.73,6,'8fca52','409d5e')
  glint(26,6,3.4,'ffb245')
  dot('ffcb57',6,6,1.5)
})
scene('repository',()=>{
  // Three nodes of a branch on a sea-green enamel pin.
  dot('166859',11,11.6,9.7)
  dot('268677',11,10.5,9.7)
  line('f5ffeb',1.8,7.7,6.4,1,7.7,15.4)
  line('f5ffeb',1.8,7.7,13,2,9.1,10.2,14.5,12,14.5,8)
  for(let [x,y] of [[7.7,6.4],[7.7,15.3],[14.5,7.1]]){
    dot('f5ffeb',x,y,2.3);dot('268677',x,y,.92)
  }
})
scene('journal',()=>{
  local(11,11,-9,1,()=>{
    rect('b9483a',-8,-8.8,16,18.4,3)
    rect('ffedbd',-7,-6,13.7,14.2,2)
    rect('f8715c/e55147',-8,-9.7,16,15.8,2.8)
    rect('ce493d',-6,-9.35,1.55,15.3,.8)
    poly('f6b531',2.1,5.7,5.7,5.7,5.7,10.5,3.9,9,2.1,10.5)
    flower(1.3,-1.8,4.1,'fffefa','ffc34d')
  })
})

scene('app',()=>{
  rect('51d8b6/1baa99',4,4,120,120,27)
  for(let x=18;x<119;x+=15)for(let y=18;y<116;y+=15)dot('f4ffdb44',x,y,1.6)
  dot('1d8d8394',65,98,41,7)
  local(11,16,0,1.8,folder)
  glint(101,31,9);glint(28,24,6,'fff29f')
})
writeFileSync(new URL('theme.json',import.meta.url),JSON.stringify(scenes)+'\n')
