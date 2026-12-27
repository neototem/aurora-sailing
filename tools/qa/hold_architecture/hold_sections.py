"""Offline analysis of the baked Aurora mesh (meters). See accompanying design note."""
import argparse
import itertools
import json
import math
import re
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree

G = 9.81
BASE = "5182ddfc265f057a4709c63e8077a5dbbffb6322"

def shell_from_asset(baked, loft):
    """Identify only real shell plating, not a projecting rim, from baked triangles.
    Use source identities for the shell; use measured baked vertices for all engineering."""
    contour_text = loft.split("const contour=[",1)[1].split("const cols=",1)[0]
    contour = [[float(x) for x in a.split(",")] for a in re.findall(r'\[([^\[\]]+)\]', contour_text)]
    assert len(contour) == 23
    def point(f, idx, side):
        w,y,h,shift=contour[idx]
        z=-11.32+21.5*f; rise=abs(2*f-1)**3
        b=.052+2.879*max(0.,math.sin(math.pi*f**1.068*.849))**.803
        t=max(0.,min(1.,(z-2.)/6.))
        sheer=1.821+1.248*(f-.554)**2*3.69+.221*t*t*(3.-2.*t)
        return [side*b*max(.019,w)*(1-rise*max(0.,-y)*.235),
                sheer*h+y+rise*max(0.,-y)*.632,z+shift*(2*f-1)*(1+.67*(1-f))]
    expected=[]
    for side,j,i in itertools.product((-1,1),range(68),range(22)):
        a,b,c,d=point(j/68,i,side),point(j/68,i+1,side),point((j+1)/68,i+1,side),point((j+1)/68,i,side)
        expected.extend([[a,b,d],[b,c,d]])
    wanted=np.array(expected)
    tree=cKDTree(baked.mean(axis=1)); dist,ix=tree.query(wanted.mean(axis=1))
    matches=baked[ix]
    # Nearest vertices, independent of winding. Reject any misidentified or reused face.
    err=max(float(np.linalg.norm(matches[:,:,None,:]-wanted[:,None,:,:],axis=3).min(axis=1).max()),
            float(dist.max()))
    assert err < .001 and len(set(ix)) == len(ix), (err, len(set(ix)))
    return matches,err

def grid(tris,ys,zs):
    """Outermost signed-side ray crossing at each (y,z); default is starboard half-breadth."""
    out=np.zeros((len(ys),len(zs)))
    for a,b,c in tris:
        u=b-a;v=c-a;det=u[1]*v[2]-u[2]*v[1]
        if abs(det)<1e-12 or max(a[0],b[0],c[0]) <= 0:continue
        y0,y1=np.searchsorted(ys,[min(a[1],b[1],c[1])-1e-9,max(a[1],b[1],c[1])+1e-9])
        z0,z1=np.searchsorted(zs,[min(a[2],b[2],c[2])-1e-9,max(a[2],b[2],c[2])+1e-9])
        if y0==y1 or z0==z1:continue
        dy=ys[y0:y1,None]-a[1];dz=zs[None,z0:z1]-a[2]
        p=(dy*v[2]-dz*v[1])/det;q=(dz*u[1]-dy*u[2])/det
        sub=out[y0:y1,z0:z1]
        np.maximum(sub,np.where((p>=-1e-8)&(q>=-1e-8)&(p+q<=1+1e-8),a[0]+p*u[0]+q*v[0],0),out=sub)
    return out

def hydro(tris, level, n):
    dz=25/(4*n);dy=(level+3.2)/n
    ys=-3.2+dy*(np.arange(n)+.5);zs=-12.5+dz*(np.arange(4*n)+.5)
    tri=tris[(tris[:,:,1].min(axis=1)<=level)&(tris[:,:,0].max(axis=1)>0)]
    widths=2*grid(tri,np.append(ys,level),zs)
    cell=widths[:-1]*dy*dz; v=cell.sum();wp=widths[-1]
    A=wp.sum()*dz; I=np.sum(wp**3)*dz/12
    return dict(V=v,A=A,I=I,B=wp.max(),yB=(cell*ys[:,None]).sum()/v,zB=(cell*zs).sum()/v,
                zF=np.sum(wp*zs)*dz/A,BM=I/v, yM=(cell*ys[:,None]).sum()/v+I/v)

def polyclip(poly, axis, bound, side):
    """Clip convex polygon to side*(coord-bound)>=0; (y,z) pairs."""
    out=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        da,db=side*(a[axis]-bound),side*(b[axis]-bound)
        if da>=0: out.append(a)
        if (da>0 and db<0) or (da<0 and db>0):
            out.append(a+da/(da-db)*(b-a))
    return out

def clearance(shell, z, b, invert, chine, roof):
    """Continuous, both sides. Polygon clipping + extremum of bilinear clearance over each polygon.
    Shared-edge closed coverage and one orientation rule out triangle overlaps hiding holes."""
    full_area=(z[-1]-z[0])*(roof-invert)
    out=[]
    for side in [-1.,1.]:
        tris=shell[(side*shell[:,:,0]).min(axis=1)>0].copy()
        tris[:,:,0]*=side
        edges={}; area=0.; best=(float('inf'),0,0); count=0;det_sign=None
        for tri in tris:
            for v,w in zip(tri,np.roll(tri,1,axis=0)):
                k=tuple(sorted([tuple(v),tuple(w)]))
                edges[k]=edges.get(k,0)+1
            lo,hi=tri.min(axis=0),tri.max(axis=0)
            if hi[2]<z[0] or lo[2]>z[-1] or hi[1]<invert or lo[1]>roof:continue
            u,v=tri[1]-tri[0],tri[2]-tri[0]; det=u[1]*v[2]-u[2]*v[1]
            if abs(det)<1e-13:continue
            ay=(u[0]*v[2]-v[0]*u[2])/det
            az=(u[1]*v[0]-v[1]*u[0])/det
            a0=tri[0,0]-ay*tri[0,1]-az*tri[0,2]
            for j in range(len(z)-1):
                if hi[2]<z[j] or lo[2]>z[j+1]:continue
                for y0,y1 in [(invert,chine),(chine,roof)]:
                    poly=list(tri[:,1:3])
                    for ax,bd,sg in [(1,z[j],1),(1,z[j+1],-1),(0,y0,1),(0,y1,-1)]:
                        poly=polyclip(poly,ax,bd,sg)
                    if len(poly)<3:continue
                    ar=abs(sum((p[0]-q[0])*(p[1]+q[1]) for p,q in zip(poly,poly[1:]+poly[:1])))/2
                    if ar<1e-13:continue
                    area+=ar; count+=1
                    if det_sign is None:det_sign=np.sign(det)
                    assert np.sign(det)==det_sign
                    def gap(pt):
                        yy,zz=pt
                        hw=b[j]+(b[j+1]-b[j])*(zz-z[j])/(z[j+1]-z[j])
                        return a0+ay*yy+az*zz-hw*min(1.,(yy-invert)/(chine-invert))
                    for p,q in zip(poly,poly[1:]+poly[:1]):
                        g0,g1,gm=gap(p),gap(q),gap((p+q)/2)
                        qa=2*(g0+g1-2*gm);qb=g1-g0-qa # edge parameter 0..1
                        for f in [0.,1.]+([-qb/(2*qa)] if qa>1e-12 and 0<-qb/(2*qa)<1 else []):
                            pt=p+f*(q-p);best=min(best,(gap(pt),*pt))
        # External boundary of connected triangle sheet must not cross test rectangle.
        # Intersection of a segment with the open rectangle, via parametric clipping.
        for (p,q),n in edges.items():
            assert n in (1,2)
            if n!=1:continue
            pt=np.array(p[1:]); ds=np.array(q[1:])-pt
            a,t=0.,1.
            for k,(mi,ma) in enumerate([(invert,roof),(z[0],z[-1])]):
                if abs(ds[k])<1e-12:
                    if not mi<=pt[k]<=ma:t=-1;break
                else:
                    h,l=sorted(((mi-pt[k])/ds[k],(ma-pt[k])/ds[k]))
                    a=max(a,h);t=min(t,l)
            assert a>t,("outer boundary enters hold projection",p,q)
        assert abs(area-full_area)<1e-7 and best[0]>.09,(side,area,full_area,best)
        out.append(dict(side=side,yz_area_m2=area,min_lateral_clearance_m=best[0],at_y=best[1],at_z=best[2],patches=count))
    return out

def longitudinal(z,b):
    # Gauss pair: exact for cubics on each linear width station interval.
    dz=np.diff(z);zs=[];bs=[];ws=[]
    for f in ((1-1/math.sqrt(3))/2,(1+1/math.sqrt(3))/2):
        zs.extend(z[:-1]+f*dz);bs.extend(b[:-1]+f*np.diff(b));ws.extend(dz/2)
    pts,hw,weight=map(np.asarray,(zs,bs,ws));A=sum(weight*2*hw)
    return dict(area=A,it=sum(weight*(2*hw)**3/12),zc=sum(weight*2*hw*pts)/A)

def masses(parts, ym):
    m,y,sx,sy,z=parts.T;mass=m.sum();yg=m@y/mass
    k2=m@(sx**2+sy**2+(y-yg)**2)/mass
    return dict(m=mass,yg=yg,kg=2.66+yg,zg=m@z/mass,GM=ym-yg,k2=k2,k=math.sqrt(k2),
                I_t_m2=mass*k2,T=2*math.pi*math.sqrt(k2/(G*(ym-yg))))

def wet_height(volume,area,lip,invert,chine):
    if volume<=lip:
        h=(chine-invert)*math.sqrt(volume/lip)
        return invert+h,invert+2*h/3
    h=(volume-lip)/area
    return chine+h,(lip*(invert+2*(chine-invert)/3)+(volume-lip)*(chine+h/2))/volume

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("triangles",type=Path);p.add_argument("loft",type=Path)
    p.add_argument("--svg",type=Path,help="optional original explanatory section diagram")
    args=p.parse_args();t=np.fromfile(args.triangles,dtype="<f4").reshape(-1,3,3).astype(float)
    spec=json.loads(Path(__file__).with_name("hold_reference.json").read_text())
    assert spec['baseline']==BASE
    z=np.array(spec['z_m']); sf=spec['half_breadth_factor']; b=np.array(spec['unscaled_chine_half_breadth_m'])*sf['numerator']/sf['denominator']
    inv,chine,roof=(spec[k] for k in ('y_invert_m','y_chine_m','y_roof_m'))
    shell,err=shell_from_asset(t,args.loft.read_text())
    def report(name, d):print(name, ' '.join(f"{k}={v:.6f}" for k,v in d.items()))
    print("matched baked plating triangles",len(shell),"max vertex error (m)",err)
    for r in clearance(shell,z,b,inv,chine,roof):report("continuous shell fit",r)
    plan=longitudinal(z,b);A=plan['area']; I=plan['it'];lip=A*(chine-inv)/2
    report("hold",dict(**plan,lip=lip,capacity=lip+(roof-chine)*A))
    assert abs(A-53)<1e-10 and abs(lip-18.55)<1e-10
    dry=None
    for n in [96,192,384]:
        h=hydro(t,0.,n);report(f"DWL {n}x{4*n}",h)
        if dry is not None:assert abs(h['I']-dry['I'])<.10 and abs(h['V']-dry['V'])<.025
        dry=h
    parts=np.array([x[1:] for x in spec['dry_reference_parts']])
    nominal=masses(parts,dry['yM'])
    for name,delta_low,delta_rig in [('heavy low',-4.,-.45),('nominal',0.,0.),('heavy high',4.,.45)]:
        # Move existing weight at same longitudinal coordinate; preserve displacement & trim.
        modified=parts.copy()
        # Store longitudinal first moments separately during transfers.
        moments=modified[:,0]*modified[:,4]
        for idx,change,zz in [(2,delta_low,.70),(3,delta_rig,-2.)]:
            modified[0,0]-=change;modified[idx,0]+=change
            moments[0]-=change*zz;moments[idx]+=change*zz
        modified[:,4]=moments/modified[:,0]
        finding=masses(modified,dry['yM']);report("dry "+name,finding)
        assert abs(finding['m']-119.597)<1e-7 and abs(finding['zg']-dry['zB'])<.03
        assert finding['T']>math.tau/1.94
    # Equilibrium upright external height by volume iteration, not constant-A draft.
    for v in [1.,18.55,38.,76.]:
        h0=v/84.96; target=116.68+v
        for i in range(4):
            h=hydro(t,h0,192)
            if abs(h['V']-target)<.002: break
            h0+=(target-h['V'])/h['A']
        assert abs(h['V']-target)<.02
        yy,cy=wet_height(v,A,lip,inv,chine);scale=min(1.,(v/lip)**1.5)
        syg=(116.68*nominal['yg']+v*cy)/target
        dg=I*scale/target
        report("loaded",dict(v=v,internal_y=yy,water_cg_y=cy,external_waterline=h0,V=h['V'],ym=h['yM'],zg=(116.68*nominal['zg']+v*plan['zc'])/target,zb=h['zB'],GMs=h['yM']-syg,GMfree=h['yM']-syg-dg,loss=dg))
    # Room for 50 tonnes of permanent iron (6.76 m³ at assumed 7.4 t/m³).
    zs=np.linspace(-4+9.4/400,5.4-9.4/400,200);ys=np.linspace(-2.10+.60/160,-1.5-.6/160,80)
    widths=2*np.maximum(0,grid(shell,ys,zs)-.15)
    ballast_room=widths.sum()*.6/80*9.4/200
    print("below-invert structural bay envelope m3",round(ballast_room,4));assert ballast_room>50/7.4
    cargo=spec["optional_cargo_example"]; dx,dy,dz=cargo["dimensions_xyz_m"]
    for x,y,p in cargo["centres_m"]:
        assert chine < y-dy/2 < y+dy/2 < roof
        stations=[p-dz/2,p+dz/2]+[v for v in z if p-dz/2<v<p+dz/2]
        assert min(np.interp(stations,z,b))>abs(x)+dx/2
    volume=dx*dy*dz*len(cargo["centres_m"])
    print(f"optional secured cargo: displacement {volume:.3f} m3, mass {volume*cargo['density_t_per_m3']:.3f} t, clear cell capacity {lip+(roof-chine)*A-volume:.3f} m3")
    coarse=list(finite_righting(shell,nominal["yg"],nominal["GM"],208))
    fine=list(finite_righting(shell,nominal["yg"],nominal["GM"],416))
    assert max(abs(a-b) for a,b in zip(coarse,fine))<.004
    if args.svg:draw_diagram(args.svg,shell,z,b,inv,chine,roof,plan,dry)

def finite_righting(shell,yg,gm,n):
    # Integrate x exactly in each yz midpoint prism; only intact plating, not ornament.
    dy=5.2/n;dz=25/(4*n);ys=-3.2+(np.arange(n)+.5)*dy;zs=-12.5+(np.arange(4*n)+.5)*dz
    hw=grid(shell,ys,zs); y=ys[:,None]
    # Match dry volume of this same discrete plating envelope to avoid spurious trim/heave.
    v0=(2*hw*(y<0)).sum()*dy*dz
    for ang in [5,10,20]:
        a=math.radians(ang);c,s=math.cos(a),math.sin(a)
        lo,hi=-.5,.5
        for i in range(39):
            h=(lo+hi)/2;r=np.clip((h-y*c)/s,-hw,hw);w=r+hw;v=w.sum()*dy*dz
            if v<v0:lo=h
            else:hi=h
        xb=(.5*(r**2-hw**2)).sum()*dy*dz/v;yb=(w*y).sum()*dy*dz/v
        gz=-xb*c+(yb-yg)*s;stock=gm*a*(1+1.45*a*a)
        # Waterplane must not reach highest y row, avoiding deck immersion assumptions.
        assert np.all(w[-1]==0) and gz>0
        print(f"dry righting mesh {n}x{4*n} {ang}deg GZ={gz:.5f}m, cubic scale to same initial GM={stock:.5f}m")
        yield gz

def draw_diagram(path,shell,z,b,inv,chine,roof,plan,dry):
    # No pretend game render: genuine section polylines from indexed plating rays.
    import html
    ink='#18354b'; teal='#007d78'; muted='#496779'; gold='#bf700c'
    svg=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 980 598">',
         '<title>Aurora authored hold compared with the baked schooner plating</title>',
         '<rect width="980" height="598" fill="#f7faf9"/>']
    def text(x,y,t,size=16,col=ink,bold=False):
        svg.append(f'<text x="{x}" y="{y}" fill="{col}" font-family="sans-serif" font-size="{size}" font-weight="{700 if bold else 400}">{html.escape(t)}</text>')
    def pathline(coords,col,lw=2,fill="none",closed=False,dash=""):
        pts=' '.join(f'{x:.2f},{y:.2f}' for x,y in coords)
        typ='polygon' if closed else 'polyline'
        svg.append(f'<{typ} points="{pts}" stroke="{col}" stroke-width="{lw}" fill="{fill}" stroke-dasharray="{dash}"/>')
    text(38,47,'Aurora  /  Inside the schooner',29,bold=True)
    text(39,76,'Geometry study • solid outline: sliced baked plating • green: new floodable space',17,muted)
    for i,pos in enumerate([-6.,0.,6.]):
        xc=174.+315*i; yy=234.;scale=47.
        tr=lambda x,y:(xc+scale*x,yy-scale*y)
        y=np.linspace(-2.66,1.5,280);w=grid(shell,y,np.array([pos]))[:,0]
        ys=y[w>0];ww=w[w>0]
        shell_pts=[tr(-x,p) for p,x in zip(ys[::-1],ww[::-1])]+[tr(x,p) for p,x in zip(ys,ww)]
        pathline(shell_pts,ink,2.5)
        hb=np.interp(pos,z,b)
        pig=[tr(0,inv),tr(hb,chine),tr(hb,roof),tr(-hb,roof),tr(-hb,chine)]
        pathline(pig,teal,2,'#d5ebe3',True)
        fillpoly=[tr(0,inv),tr(hb,chine),tr(hb,-.33302),tr(-hb,-.33302),tr(-hb,chine)]
        pathline(fillpoly,teal,1.2,'#7ec8c3',True)
        pathline([tr(-3.,0),tr(3.,0)],muted,1,dash='4 4')
        text(xc-97,123,f'{["Forward", "Midships", "After"][i]}   z = {pos:+.0f} m',17,bold=True)
    text(39,365,'Cross sections • equal horizontal/vertical scale • dashed: design waterline • shaded: 38 m³ upright',15,muted)
    text(38,409,'Plan at the chine',18,bold=True)
    # Equal pixel scale in x and z; wider aspect than sections.
    ax,ay,S=68.,502.,32.; w=2*np.interp(np.linspace(z[0],z[-1],200),z,b)
    zz=np.linspace(z[0],z[-1],200);tri_w=grid(shell,np.array([chine]),zz)[0]
    for hh,color,fc in [(tri_w,ink,'#edf2f3'),(w/2,teal,'#bfe1d7')]:
        poly=[(ax+(v-z[0])*S,ay-h*S) for v,h in zip(zz,hh)]+[(ax+(v-z[0])*S,ay+h*S) for v,h in zip(zz[::-1],hh[::-1])]
        pathline(poly,color,2,fc,True)
    pathline([(ax,ay),(ax+(z[-1]-z[0])*S,ay)],muted,1,dash='4 4')
    text(647,455,'One communicating hold',17,bold=True)
    text(647,482,'16.8 m long  /  53.0 m² plan',16)
    text(647,508,'18.55 m³ below the bow seam',16)
    text(647,534,'76 m³ limit ≠ physically full',16,gold,True)
    text(38,587,'Not a historical lines plan. No interior mesh, cargo placement or gameplay behavior is added by this study.',14,muted)
    path.write_text('\n'.join(svg+['</svg>'])+'\n')
if __name__=='__main__': main()
