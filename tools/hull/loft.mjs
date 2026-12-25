// Aurora, design waterline length 21.5 m. Generates mesh streams for import.gd.
// Run with Node.js 20+ before the Godot headless importer.
import fs from 'node:fs'
import {Batch,TAU,PI,sin,cos,sqrt,pow,min,max,exp,abs,V,clamp,mix,rand,smooth} from './math.mjs'

const mahogany=0x804225,teak=0xb97d4e,oak=0x986039,cedar=0xcb9665,walnut=0x482619,
 dark=0x171e21,brass=0xe6b261,bronze=0xad783b,white=0xf6e6c9,rope=0x432d20,hemp=0xa88454,
 ink=0x132b3a,rust=0x8f4027,glass=0x243943
const up=V(0,1,0)
const stern=10.18,bow=-11.32,length=stern-bow
const fraction=z=>clamp((z-bow)/length)
const beam=z=>{
 let t=fraction(z)
 return .052+2.879*pow(max(0,sin(PI*pow(t,1.068)*.849)),.803)
}
const sheer=z=>1.821+1.248*(fraction(z)-.554)**2*3.69+.221*smooth(2,8,z)
const deck=(z,x=0)=>sheer(z)-.266+.086*(1-x*x/9)
const rail=(z,side)=>V(side*beam(z),sheer(z),z)
function link(b,p,q,r,c,n=7){b.line(p,q,r,c,n)}
function tubular(b,pts,r,c,n=6){
 for(let i=1;i<pts.length;i++)link(b,pts[i-1],pts[i],r,c,n)
}
function sag(b,p,q,r,c,drop=.12,n=6){
 let prev=p
 for(let i=1;i<=n;i++){
  let a=p.clone().lerp(q,i/n);a.y-=drop*4*i/n*(1-i/n)
  link(b,prev,a,r,c,4);prev=a
 }
}
function ring(b,p,r,thick,col,normal=up,n=18){
 const d=normal.clone().normalize(),ax=V().crossVectors(d,abs(d.y)>.84?V(1,0,0):up).normalize(),ay=V().crossVectors(d,ax)
 const pts=Array.from({length:n+1},(_,i)=>p.clone().addScaledVector(ax,r*cos(i/n*TAU)).addScaledVector(ay,r*sin(i/n*TAU)))
 tubular(b,pts,thick,col,6)
}
function hull(b,m){
 const rd=rand(289)
 const contour=[
  [-.028,-2.66,0,-.89],[.24,-2.29,0,-.68],[.587,-1.412,0,-.50],[.821,-.74,0,-.384],
  [.896,-.376,0,-.341],[.959,.052,0,-.30],[.968,.115,0,-.291],[.97,.158,0,-.285],
  [.972,.209,0,-.278],[.975,.229,0,-.276],[.982,.012,.177,-.257],
  [1,0,.294,-.222],[1.009,0,.47,-.173],[1.012,0,.607,-.132],[1.015,0,.715,-.096],
  [1.028,0,.733,-.075],[1.028,0,.763,-.071],[1.013,0,.779,-.068],[1.012,0,.813,-.059],
  [1.01,0,.83,-.054],[1.006,0,.882,-.034],[1.001,0,.921,-.016],[1,0,1.,0]]
 const cols=[rust,rust,0x813624,0x572622,dark,white,ink,white,dark,ink,0x172e3b,0x1b3340,0x162838,0x1a2f3e,dark,bronze,dark,ink,brass,ink,walnut,mahogany]
 const at=(z,i,s)=>{
  const [w,y,h,shift]=contour[i]
  let f=fraction(z),rise=pow(abs(2*f-1),3)
  return V(s*beam(z)*max(.019,w)*(1-rise*max(0,-y)*.235),sheer(z)*h+y+rise*max(0,-y)*.632,z+shift*(2*f-1)*(1+.67*(1-f)))
 }
 for(let side of [-1,1]){
  for(let j=0;j<68;j++){
   let z=bow+length*j/68,l=bow+length*(j+1)/68
   for(let i=0;i<cols.length;i++){
    const a=at(z,i,side),p=at(z,i+1,side),c=at(l,i+1,side),d=at(l,i,side)
    b.quad(a,p,c,d,cols[i],rd(.978,1.016))
    if(i>7&&i<15)link(b,a,d,.0115,dark,4)
   }
   for(let [h,r,col] of [[-.08,.065,walnut],[.011,.082,mahogany],[.056,.033,cedar]]){
    const a=rail(z,side),p=rail(l,side);a.y+=h;p.y+=h
    link(b,a,p,r,col,6)
   }
  }
  if(side>0)for(let i=0;i<cols.length;i++){
   for(let z of [bow,stern])b.quad(at(z,i,1),at(z,i+1,1),at(z,i+1,-1),at(z,i,-1),cols[i])
  }
  // Through-hull ports, scuppers and brass rims
  for(let j=0;j<12;j++){
   let z=-7.15+1.38*j,r=.124
   let x=beam(z)*1.022*side,y=sheer(z)*.563
   let n=V(side,0,-(beam(z+.1)-beam(z-.1))/.2).normalize(),p=V(x,y,z)
   link(b,p.clone().addScaledVector(n,-.123),p,r*1.14,walnut,16)
   link(m,p,p.clone().addScaledVector(n,.021),r,glass,16)
   ring(m,p.clone().addScaledVector(n,.02),r,.023,brass,n,14)
   link(b,V(x,sheer(z)*.854,z-.166),V(x,sheer(z)*.854,z+.166),.032,dark)
  }
  // Stanchions and the lower lifeline
  let prev=null
  for(let j=0;j<=24;j++){
   let z=mix(bow+.55,stern,j/24),p=rail(z,side),q=p.clone().addScaledVector(up,.641)
   link(m,p,q,j%4?.024:.038,j%4?bronze:brass)
   link(m,p,p.clone().addScaledVector(up,.114),.063,bronze)
   if(prev){
    link(b,prev,q,.045,mahogany)
    sag(b,prev.clone().addScaledVector(up,-.31),q.clone().addScaledVector(up,-.31),.012,hemp,.042,3)
   }
   prev=q
  }
  for(let z of [-7.73,-2.1,5.36,8.27]){
   let x=side*(beam(z)-.24),y=sheer(z)
   b.round(x,y-.33,z,.089,.082,.61,dark)
   m.round(x,y+.249,z,.119,.117,.049,bronze)
   link(b,V(x,y+.15,z-.23),V(x,y+.15,z+.23),.037,mahogany)
  }
 }

 const planks=.172
 for(let i=-17;i<17;i++){
  let colour=rd(.843,1.094)
  for(let j=0;j<53;j++){
   let z0=mix(bow,stern,j/53),z1=mix(bow,stern,(j+1)/53)
   function vertex(i,z){
    let width=beam(z),half=max(.006,width-.074)
    const x=clamp(i*planks,-half,half)
    return V(x,deck(z,x)+.008,z)
   }
   let p=vertex(i,z0),q=vertex(i,z1),r=vertex(i+1,z1),a=vertex(i+1,z0)
   if(abs(p.x-a.x)<1e-5 && abs(q.x-r.x)<1e-5)continue
   b.quad(p,q,r,a,cedar,colour)
   if(abs(q.x-p.x)<.0001 && q.x>-.99*beam(z1))link(b,p,q,.0034,walnut,4)
   if((j+i*5+1000)%10===0 && abs(a.x-p.x)>.15 && j>0){
    link(b,p,a,.0031,walnut,4)
    for(let f of [.217,.783]){
     const v=p.clone().lerp(a,f);m.round(v.x,v.y-.004,v.z,.006,.006,.011,oak,6)
    }
   }
  }
 }
 for(let side of [-1,1])for(let j=0;j<53;j++){
  let a=mix(bow,stern,j/53),d=mix(bow,stern,(j+1)/53)
  function margin(z,offset){
   const x=side*max(.006,beam(z)-offset)
   return V(x,deck(z,x)+.008,z)
  }
  let A=margin(a,0.),B=margin(d,0.),C=margin(d,.074),D=margin(a,.074)
  b.quad(A,B,C,D,oak)
  link(b,D,C,.004,walnut,4)
 }
 for(let y of [0,.34,.64]){
  let p=V(beam(stern),sheer(stern)+y,stern),q=V(-p.x,p.y,p.z)
  link(b,p,q,y===.34?.017:.063,y===.34?hemp:mahogany)
 }
 for(let x of [-1.064,-.515,0,.515,1.064])m.round(x,sheer(stern),stern,.029,.029,.65,brass)
 // Transom knees, brass scroll work and flagstaff.
 for(let s of [-1,1]){
  for(let j=0;j<24;j++){
   let a=j/24,t=(j+1)/24,P=f=>V(s*(1.014+f*.645),1.312+f*.43+sin(f*TAU)*.084,stern-.092+.069*f)
   link(m,P(a),P(t),.021,brass)
  }
  for(let y of [2.08,2.37])link(m,V(0,y,stern+.022),V(s*beam(stern),y,stern+.022),.026,brass)
 }
 b.box(0,-.571,9.643,.209,2.82,.52,walnut)
 link(b,V(0,2.176,9.85),V(0,5.217,10.88),.043,teak)
 m.round(0,5.209,10.88,.076,.038,.097,brass)
}
function fittings(b,m){
 // Deck houses, doghouses, companionway and skylights.
 for(let [z,l,w,h] of [[4.82,4.18,2.83,.855],[-1.86,3.22,2.618,.61],[-7.349,1.377,1.46,.312]]){
  let y=deck(z)
  b.box(0,y+.111,z,w+.19,.271,l+.126,walnut)
  b.box(0,y+h*.5,z,w,h,l,mahogany)
  b.box(0,y+h,z,w+.14,.159,l+.19,teak)
  for(let i=-7;i<=7;i++)b.box(i*w/15,y+h+.085,z,w/15-.011,.064,l+.087,white)
  for(let s of [-1,1]){
   for(let j=-1;j<=1;j++){
    let n=z+j*l*.277
    b.box(s*w*.492,y+h*.553,n,.106,h*.611,l*.227,teak)
    m.box(s*w*.506,y+h*.553,n,.055,h*.48,l*.192,glass)
    m.box(s*w*.515,y+h*.553,n,.021,h*.48,.024,brass)
    if(j!==0)m.round(s*w*.409,y+h+.076,n,.028,.028,.152,bronze)
   }
   link(m,V(w*.409*s,y+h+.24,z-.341*l),V(w*.409*s,y+h+.24,z+.341*l),.026,brass)
  }
  if(l>2){
   let q=z+l*.51
   b.box(0,y+.408,q,.936,.851,.086,walnut)
   for(let i=-2;i<=2;i++)b.box(i*.17,y+.415,q+.045,.159,.807,.033,teak)
   m.round(.27,y+.52,q+.103,.042,.042,.08,brass)
   b.box(0,y+h+.19,z,1.45,.306,l*.55,mahogany)
   for(let i=-2;i<=2;i++)for(let s of [-1,1])m.box(s*.341,y+h+.35,z+i*l*.104,.62,.04,l*.09,glass)
  }
 }
 // Pedestal and winches. The moving wheel and compass are in fittings.glb.
 let z=7.895,y=deck(z)
 b.round(0,y,z,.245,.137,1.197,mahogany,28)

 let hub=V(0,y+1.02,z+.22)
 link(m,V(0,hub.y,z-.07),V(0,hub.y,z+.273),.096,brass)
 for(let s of [-1,1]){
  for(let z of [-8,-4.61,-.7,2.67,6.05,8.53]){
   let x=s*(beam(z)-.652),y=deck(z,x)
   for(let [h,r,t,c] of [[0,.205,.084,walnut],[.084,.169,.218,bronze],[.3,.193,.05,dark],[.35,.121,.061,brass]])m.round(x,y+h,z,r,r,t,c,12)
   for(let i=0;i<5;i++)ring(b,V(x,y+.125+i*.028,z),.185,.017,hemp,up,12)
  }

 }
}
function rig(b,m){
 for(let [z,H,top] of [[1.72,21.92,14.75],[-5.35,18.82,12.93]]){
  let head=V(0,H,z),hounds=V(0,top,z)
  b.line(V(0,1.42,z),hounds,.211,oak,36,.139)
  b.line(hounds.clone().addScaledVector(up,-.4),head,.121,teak,26,.052)
  for(let j=0;j<14;j++){
   let y=2.09+(top-2.15)*j/13,r=.222-j*.0051
   m.round(0,y,z,r,r,.072,j%4===1?bronze:dark,12)
  }
  for(let y of [top,top+.35,H-.61,H-.225]){
   b.round(0,y,z,y>top+.5?.093:.184,y>top+.5?.093:.184,.111,dark,12)
  }
  m.round(0,H,z,.091,.054,.139,brass)
  link(b,V(-1.22,top-.19,z),V(1.22,top-.19,z),.082,teak)
  b.box(0,top-.138,z,1.324,.12,.714,walnut)
  for(let side of [-1,1]){
   let spread=V(1.153*side,top-.19,z)
   link(b,head,spread,.021,rope)
   link(b,spread,V(beam(z)*side,sheer(z),z),.026,dark)
   let points=[]
   for(let j=0;j<4;j++){
    const l=z-.201+j*.492,anchor=V(side*beam(l)*1.035,sheer(l)-.35,l)
    const q=hounds.clone().add(V(.1*side,0,0))
    const p=anchor.clone().lerp(q,.044)
    points.push(p)
    link(b,anchor,p,.042,dark);link(b,p,q,.0225,dark)
    for(let u of [0,.038]){
     let eye=p.clone().lerp(q,u)
     link(b,eye,eye.clone().lerp(q,.015),.091,walnut)
    }
    for(let d of [-.048,.048]){
     let a=p.clone().add(V(0,0,d));link(b,a,a.clone().lerp(q,.049),.014,hemp)
    }
   }
   for(let j=0;j<31;j++){
    let k=.068+j*.0285
    link(b,points[0].clone().lerp(hounds,k),points[3].clone().lerp(hounds,k),.011,rope,4)
   }

  }
 }
 const tip=V(0,4.18,-16.614)
 b.line(V(0,1.96,-8.58),tip,.171,oak,28,.071)
 for(let i=0;i<8;i++){
  let a=V(0,1.96,-8.58).lerp(tip,.348+.088*i)
  link(b,a,a.clone().lerp(tip,.033),.151-.009*i,dark)
 }
 for(let s of [-1,1]){
  for(let z of [-8.86,-10.14])link(b,rail(z,s),tip,.021,rope)
  let a=V(0,.052,-11.4)
  link(m,a,tip,.032,dark)
  link(b,V(s*.07,-.61,-10.828),V(0,3.69,-11.65),.102,walnut)
 }
 for(let u of [0,.51,1]){
  link(b,V(0,18.72-5.95*u,-5.35),V(0,4.18-1.39*u,-16.61+5.024*u),.022,rope)
 }
 link(b,V(0,21.86,1.72),V(0,18.72,-5.35),.023,dark)
 link(b,V(0,21.83,1.72),V(0,13.016,-5.35),.018,rope)
 link(b,V(0,14.62,1.72),V(0,12.52,-5.35),.022,dark)
}
const data=new Map()
class Part extends Batch{
 constructor(part){super();this.part=part}
 tri(a,b,c,color,f=1){
  let n=V().subVectors(b,a).cross(V().subVectors(c,a))
  if(n.lengthSq()<1e-16)return
  n.normalize()
  let k=0,uv
  if([brass,bronze].includes(color))k=1
  else if([glass].includes(color))k=2
  else if([rope,hemp].includes(color))k=3
  else if(color===dark)k=4
  else if([0x813624,0x572622,rust].includes(color))k=6
  else if([ink,0x1b3340,0x172e3b,0x162838,0x1a2f3e].includes(color))k=5
  else if(color===0xffd274)k=7
  else if(color===white)k=8
  else if(color===cedar&&a.y<3.5)k=9
  let name=this.part
  if(!data.has(name))data.set(name,[])
  const arr=data.get(name)
  if(!arr[k])arr[k]=[]
  for(let v of [a,c,b]){
   const {x,y,z}=v
   if(abs(n.y)>.707)uv=[x*.824,z*.403]
   else if(abs(n.z)>.72)uv=[x*.74,y*.611]
   else uv=[z*.503,y*.92]
   if(k===5)uv=[z/6.391,y*.735]
   if(k===9)uv=[x*.873,z*.332]
   if(this.axis){
    let [ori,ax,side,rad]=this.axis,q=v.clone().sub(ori)
    uv=[q.dot(side)*1.47+q.dot(ax)*.035,q.dot(ax)*.51]
    if(k===3)uv=[q.dot(side)/(rad*3.3),q.dot(ax)/(.27+rad*2)]
   }
   const rough= f*(.993+.007*sin(11.1*x+2.83*y+3.1*z))
   arr[k].push(x,y,z,n.x,n.y,n.z,...uv,((color>>16)&255)/255*rough,((color>>8)&255)/255*rough,(color&255)/255*rough)
  }
 }
 line(a,b,r,c,n=8,rd=r){
  const axis=b.clone().sub(a).normalize()
  const side=V().crossVectors(axis,abs(axis.y)>.92?V(1,0,0):up).normalize()
  this.axis=[a,axis,side,r]
  super.line(a,b,r,c,Math.max(n,r>.10?20:r>.04?10:5),rd)
  this.axis=null
 }
}
const b=new Part('ship')
hull(b,b);fittings(b,b);rig(b,b)
// Thimbles, chainplates and eyes under the shrouds, windlass and anchors.
for(let s of [-1,1]){
 for(let z0 of [-5.35,1.72]){
  for(let i=0;i<4;i++){
   let z=z0-.201+i*.492,x=s*beam(z)*1.038,h=sheer(z)
   link(b,V(x,h-.61,z),V(x,h+.143,z),.041,dark)
   ring(b,V(x,h+.1,z),.105,.023,bronze,V(1,0,0),12)
   for(let j=0;j<3;j++){
    let v=V(x,h-.516+j*.159,z)
    link(b,v,v.clone().add(V(.057*s,0,0)),.029,brass)
   }
  }
  // Belaying rack, pins and coiled running rigging.
  const z=z0+.448,x=s*(beam(z)-.333),y=sheer(z)+.128
  b.box(x,y,z,.32,.092,1.947,teak)
  for(let i=0;i<8;i++){
   const zz=z-.791+i*.225
   b.round(x,y-.22,zz,.023,.031,.42,oak)
   b.round(x,y+.11,zz,.045,.026,.172,teak)
   if(i%2==0){
    for(let j=0;j<4;j++){
     let ps=Array.from({length:17},(_,l)=>V(x-s*(.033+j*.028),y-.14+.216*cos(l*PI/8),zz+.091*sin(l*PI/8)))
     tubular(b,ps,.014,hemp,5)
    }
   }
  }
  for(let d of [-.85,.83])link(b,V(x,y-.36,z+d),V(x,y,z+d),.05,oak)
 }
 // Anchor secured to the cathead.
 const center=V(s*1.827,1.904,-8.94)
 link(b,center.clone().add(V(-s*.849,.51,.31)),center.clone().add(V(s*.3,.435,-.11)),.115,walnut)
 const point=(y,z)=>center.clone().add(V(.045*s*y,y,z))
 link(b,point(-1.12,.264),point(.31,-.061),.062,dark)
 link(b,point(.068,-.54),point(.068,.59),.092,walnut)
 ring(b,point(.338,-.078),.131,.032,dark,V(1,0,0))
 for(let dir of [-1,1]){
  link(b,point(-1.10,.265),point(-.951,.265+dir*.412),.067,dark)
  link(b,point(-.951,.265+dir*.412),point(-.71,.265+dir*.575),.056,dark)
  b.line(point(-.82,.265+dir*.55),point(-.498,.265+dir*.57),.116,dark,5,.01)
 }
 for(let i=0;i<11;i++)ring(b,point(.374-.076*i,.111+i*.086),.07,.017,dark,i%2?V(1,0,0):V(0,1,.87),9)
 // Lanterns on the quarter. Guard cage, chimney, reflector, carrying ring.
 let x=1.56*s,y=sheer(stern)+.68,z=9.843
 b.round(x,y-.251,z,.072,.081,.311,bronze,12)
 b.round(x,y,z,.165,.16,.101,walnut,10)
 b.round(x,y+.101,z,.128,.128,.292,0xffd274,10)
 for(let i=0;i<6;i++)b.round(x+.144*sin(i*PI/3),y+.103,z+.144*cos(i*PI/3),.013,.013,.293,bronze)
 b.round(x,y+.393,z,.171,.081,.132,brass,12)
 b.round(x,y+.516,z,.062,.062,.070,bronze,10)
 ring(b,V(x,y+.618,z),.058,.013,bronze,V(0,0,1),12)
 // Coaming, gratings and steps behind the companionway.
 for(let i=0;i<3;i++)b.box(s*.52,2.477-i*.172,7.003+i*.12,.621,.066,.188,oak)
 for(let i=0;i<4;i++){
  let z=-2.836+.543*i
  b.box(s*1.447,1.977,z,.125,.105,.421,bronze)
 }
}
const win=V(0,2.547,-8.963)
link(b,win.clone().add(V(-.76,0,0)),win.clone().add(V(.76,0,0)),.164,dark,22)
for(let x of [-.61,-.39,.39,.61]){
 ring(b,win.clone().add(V(x,0,0)),.188,.042,bronze,V(1,0,0))
}
for(let idx=0;idx<2;idx++){
 const part=new Part('spars'+idx),[y,rise,len]=idx===0?[3.95,1.06,9.71]:[3.14,.55,6.34]
 part.line(V(0,y-.099,0),V(0,y+rise-.08,len+.46),.127,teak,16,.08)
 for(let f of [.022,.117,.734,.81,.883,.98]){
  let a=V(0,y-.09+f*rise,f*len)
  link(part,a,a.clone().add(V(0,.014,.128)),.136,bronze)
 }
}
const out=fs.openSync(new URL('aurora.meshdata',import.meta.url),'w')
const uint=n=>fs.writeSync(out,Buffer.from(new Uint32Array([n]).buffer))
uint(data.size)
for(let [part,batches] of data){
 uint(part.length);fs.writeSync(out,part);uint(batches.filter(Boolean).length)
 console.log(part,batches.map(a=>a.length/33))
 for(let k=0;k<batches.length;k++){
  const arr=batches[k];if(!arr)continue
  uint(k);uint(arr.length/11)
  fs.writeSync(out,Buffer.from(new Float32Array(arr).buffer))
 }
}
fs.closeSync(out)
