// Offline lofting. All design dimensions are in metres, Z increases aft.
export const TAU = 2*Math.PI
export const {sin,cos,PI,abs,sqrt,pow,exp,max,min} = Math
export const V = (x=0,y=0,z=0) => new Triple(x,y,z)
export const clamp = (x,a=0,b=1) => max(a,min(b,x))
export const mix = (a,b,f) => a+(b-a)*f
export const smooth = (a,b,x) => {const f=clamp((x-a)/(b-a));return f*f*(3-2*f)}
export function rand(seed) {
  return (a=0,b=1) => {
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    return a+(b-a)*(seed/4294967296)
  }
}
class Triple {
  constructor(x,y,z){ this.set(x,y,z) }
  set(x,y,z){ this.x=x;this.y=y;this.z=z;return this }
  clone(){ return V(this.x,this.y,this.z) }
  dot(q){ return this.x*q.x+this.y*q.y+this.z*q.z }
  lengthSq(){ return this.dot(this) }
  multiplyScalar(t){ return this.set(this.x*t,this.y*t,this.z*t) }
  normalize(){ return this.multiplyScalar(1/(Math.sqrt(this.lengthSq()) || 1)) }
  cross(q){ return this.crossVectors(this,q) }
  crossVectors(p,q){ return this.set(p.y*q.z-p.z*q.y,p.z*q.x-p.x*q.z,p.x*q.y-p.y*q.x) }
  addScaledVector(v,t){ return this.set(this.x+t*v.x,this.y+t*v.y,this.z+t*v.z) }
  add(v){ return this.addScaledVector(v,1) }
  sub(v){ return this.subVectors(this,v) }
  subVectors(p,q){ return this.set(p.x-q.x,p.y-q.y,p.z-q.z) }
  lerp(p,t){ return this.set(mix(this.x,p.x,t),mix(this.y,p.y,t),mix(this.z,p.z,t)) }
}

// Parameterised solids built from longitudinal rings, fed to Part.tri().
export class Batch{
 quad(a,b,c,d,col,k=1){this.tri(a,b,d,col,k);this.tri(b,c,d,col,k)}
 // bottom-to-top stack of rings, oriented in x,z
 rings(rows,colors,tint=1,close=true){
  let count=rows[0].length
  for(let r=1;r<rows.length;r++){
   let a=rows[r-1],b=rows[r]
   for(let i=0;i<count;i++){
    let j=(i+1)%count
    let color=typeof colors==='function'?colors(r-1,i):Array.isArray(colors)?colors[r-1]:colors
    this.quad(a[i],b[i],b[j],a[j],color,typeof tint==='function'?tint(r-1,i):tint)
   }
  }
  if(close){
   let a=rows[0],b=rows.at(-1), m=colors
   if(Array.isArray(colors))m=colors.at(-1)
   if(typeof colors==='function')m=colors(rows.length-2,0)
   for(let i=1;i<count-1;i++){
    this.tri(b[0],b[i+1],b[i],m)
    this.tri(a[0],a[i],a[i+1],m)
   }
  }
 }
 round(x,y,z,r1,r2,h,col,n=8,rot=0,aspect=1,k=1){
  let rows=[[],[]]
  for(let i=0;i<n;i++){
   let a=i*TAU/n+rot,dx=cos(a),dz=sin(a)*aspect
   rows[0].push(V(x+r1*dx,y,z+r1*dz))
   rows[1].push(V(x+r2*dx,y+h,z+r2*dz))
  }
  this.rings(rows,col,k)
 }
 box(x,y,z,w,h,d,col,rot=0,k=1){
  let r=[[],[]]
  for(let i=0;i<4;i++){
   let u=i===0||i===3?w*.5:-w*.5,v=i<2?d*.5:-d*.5
   for(let j of [0,1])r[j].push(V(x+u*cos(rot)+v*sin(rot),y+(j-.5)*h,z+v*cos(rot)-u*sin(rot)))
  }
  this.rings(r,col,k)
 }
 line(a,b,r,col,n=5,end=r){
  const dir=V().subVectors(b,a).normalize(),side=V().crossVectors(dir,abs(dir.y)<.85?V(0,1,0):V(1,0,0)).normalize()
  const ortho=V().crossVectors(side,dir),rows=[[],[]]
  for(let i=0;i<n;i++){
   let v=side.clone().multiplyScalar(cos(i*TAU/n)).addScaledVector(ortho,sin(i*TAU/n))
   rows[0].push(a.clone().addScaledVector(v,r));rows[1].push(b.clone().addScaledVector(v,end))
  }
  this.rings(rows,col)
 }
}
