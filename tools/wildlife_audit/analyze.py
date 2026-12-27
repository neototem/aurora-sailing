"""Run in Blender background Python. Reads Godot float32 geometry in ship axes."""
import json, sys
from pathlib import Path
import numpy as np
from mathutils.bvhtree import BVHTree

def mesh(path):
    coords = np.fromfile(path, dtype="<f4").reshape(-1,3)
    return BVHTree.FromPolygons(coords.tolist(), np.arange(len(coords)).reshape(-1,3).tolist(), all_triangles=True)
def dist(tree, p):
    return tree.find_nearest(tuple(p))[3]

def sm(a,b,v):
    k=np.clip((v-a)/(b-a),0,1)
    return k*k*(3-2*k)
def pair(a,b,angle,r=0,s=0):
    co,si=np.cos(angle),np.sin(angle)
    return r+co*(a-r)-si*(b-s),s+si*(a-r)+co*(b-s)
def pose(orig,uv,sp,po):
    x,y,z=orig.T
    fin=1-uv[:,1]; side=np.sign(x)
    x,y=pair(x,y,fin*(po[1]+side*po[2])*side,.219*side,-.127)
    z1,x=pair(z,x,-side*po[3]*fin*.28,-.413,.219*side)
    tip=sm(.055,.38,np.abs(x))*sm(1.07,1.35,z)
    z1,y=pair(z1,y,sp[2]*sm(1.103,1.298,z)*(1-.13*tip),1.227,-.032)
    z1,y=pair(z1,y,sp[1]*sm(.536,1.038,z),.762,-.01)
    z1,y=pair(z1,y,sp[0]*sm(-.116,.637,z))
    z1,x=pair(z1,x,po[0]*(.897*sm(-.128,1.16,z)-.241*(1-sm(-.98,-.31,z))))
    co=np.cos(-sp[3]*z);si=np.sin(-sp[3]*z)
    return np.column_stack((x,si*z*.5+co*y,z1+(co-1)*z*.334-si*y))

def whale_pose(orig,uv,extra):
    feather=extra[:2]; bones=np.asarray(extra[2:]).reshape(16,7)
    p=orig.copy(); s=np.sign(p[:,0]); z=p[:,2].copy()
    m=uv[:,0]>.0001
    axis=s*1.216
    fold=sm(0,.241,uv[:,0])*m
    p[:,0],p[:,1]=pair(p[:,0],p[:,1],s*np.where(s<0,feather[0],feather[1])*fold,axis,-.254)
    z=z*(1-fold)-1.886*fold
    k=np.clip(np.floor(z+7).astype(int),0,14)
    f=(z+7-k)[:,None]
    p[:,2]-=z
    b0=bones[k,:3]; b1=bones[k+1,:3]
    q0=bones[k,3:]; q1=bones[k+1,3:]
    q=q0*(1-f)+q1*f;q/=np.linalg.norm(q,axis=1)[:,None]
    def spin(q,p):
        return p+2*np.cross(q[:,:3],np.cross(q[:,:3],p)+q[:,3:4]*p)
    s=f*f*(3-2*f)
    center=b0*(1-s)+b1*s+f*(1-f)*((1-f)*spin(q0,[0,0,1])-f*spin(q1,[0,0,1]))
    return center+spin(q,p)

def prepare(base,kind):
    points=np.fromfile(base/(kind+'_0.bin'),dtype='<f4').astype(np.float64).reshape(-1,3)
    uv=np.fromfile(base/(kind+'_4.bin'),dtype='<f4').astype(np.float64).reshape(-1,2)
    faces=np.fromfile(base/(kind+'_12.bin'),dtype='<i4').reshape(-1,3)
    # Each leaf sphere must cover triangles, not just a set of vertices.
    mid=points[faces].mean(axis=1)
    groups={}
    for key in np.unique(np.floor(mid[:,2]*4).astype(int)):
        cluster=np.flatnonzero(np.floor(mid[:,2]*4).astype(int)==key)
        groups[int(key)]=np.unique(faces[cluster])
    return points,uv,faces,groups

def run(folder):
    base=Path(folder)
    t=mesh(base/'ship_faces.f32')
    r=mesh(base/'rudder0_faces.f32')
    datasets={'bottlenose':prepare(base,'dolphin'),'humpback':prepare(base,'whale')}
    seen={}; opts={}; gear={}; nclose={k:0 for k in datasets}; overlaps=[]; unknown=[]
    meta=json.loads((base/'route.json').read_text())
    ids=set(); control=None
    with (base/'trace.jsonl').open() as f:
        for line in f:
            frame,entries,bounds,rx=json.loads(line)
            if frame in ids: raise ValueError('duplicate trace frame')
            ids.add(frame)
            if not entries:continue
            ro=np.array(rx[:3]); R=np.array(rx[3:]).reshape(3,3)
            for k,j,d,part in bounds:
                if k not in gear or gear[k][0]>d: gear[k]=[d,frame,j,part]
            for k,j,v in entries:
                seen[k]=seen.get(k,0)+1
                origin=np.array(v[:3]); radius=v[3]
                def dship(x):
                    return min(dist(t,x),dist(r,(x-ro)@R.T))
                d=dship(origin)-radius
                if k in datasets and d<(2.0 if k=='bottlenose' else 8.0):
                    nclose[k]+=1
                    orig,uv,faces,groups=datasets[k]
                    local=(pose(orig,uv,v[13:17],v[17:21]) if k=='bottlenose' else whale_pose(orig,uv,v[13:]))
                    posed=local@np.array(v[4:13]).reshape(3,3)+origin
                    if control is None and k=='bottlenose':
                        # Positive and negative controls use a COPY of the observed skin.
                        # Bring the thorax to an actual hull triangle, then move it clear.
                        on_hull=np.asarray(t.find_nearest((0.,-.8,-7.))[0])
                        test=posed-posed.mean(axis=0)+on_hull
                        def hits(vs):
                            return len(t.overlap(BVHTree.FromPolygons(vs.tolist(),faces.tolist(),all_triangles=True)))
                        control=[hits(test),hits(test+[300.,0.,0.])]
                        if control[0]<=0 or control[1]!=0:raise ValueError('failed mesh overlap controls')
                    ds=[]
                    for g in groups.values():
                        patch=posed[g]
                        c=(patch.min(axis=0)+patch.max(axis=0))*.5
                        rr=np.linalg.norm(patch-c,axis=1).max()
                        ds.append(dship(c)-rr)
                    d=max(d,min(ds))
                    if d<=.001:
                        animal=BVHTree.FromPolygons(posed.tolist(),faces.tolist(),all_triangles=True)
                        rudder_p=(posed-ro)@R.T
                        ra=BVHTree.FromPolygons(rudder_p.tolist(),faces.tolist(),all_triangles=True)
                        hits=animal.overlap(t)+ra.overlap(r)
                        if hits:overlaps.append([k,frame,j,len(hits),hits[:2]])
                        else:unknown.append([k,frame,j,d])
                if k not in opts or opts[k][0]>d:opts[k]=[float(d),frame,j]
    expected={'bottlenose','humpback','albatross','kittiwake'}
    if (ids!=set(range(2940)) or any(meta['visits'][i]<1 for i in range(3))
            or not expected<=seen.keys() or set(gear)!={'albatross','kittiwake'} or control is None):
        raise ValueError('missing frames, visits, species or geometry control')
    return {'trace':base.name,'route':meta['route'],'triangle_test_control_hits':control,'sample_counts':seen,'lower_bound_vs_baked_ship_and_rudder_m':opts,
            'bird_bound_vs_visible_dynamic_meshes_m':gear,'full_vertex_poses':nclose,
            'triangle_overlap_examples':overlaps[:10],'overlap_samples':len(overlaps),'unresolved_positive_gap_samples':unknown[:5]}

if __name__=='__main__':
    rows=[run(f) for f in sys.argv[sys.argv.index('--')+1:]]
    print('WILDLIFE_GEOMETRY '+json.dumps(rows))
    if {r['route'] for r in rows}!={0,1,2}:raise ValueError('run all three routes')
    for r in rows:
        bounds=list(r['lower_bound_vs_baked_ship_and_rudder_m'].values())+list(r['bird_bound_vs_visible_dynamic_meshes_m'].values())
        if (r['overlap_samples'] or r['unresolved_positive_gap_samples']
                or not all(np.isfinite(b[0]) and b[0]>.001 for b in bounds)):
            raise ValueError('confirmed overlap or inconclusive bounds; inspect before changing gameplay')
