"""Rounded 28 mm tile, +Z face, pivot at bottom centre. glTF 2.0."""
import json
import struct
from math import cos, sin, pi
import numpy as np


def ring(z, bevel):
    pts = []
    for k,(x,y) in enumerate([(9,26.5),(-9,26.5),(-9,1.5),(9,1.5)]):
        for j in range(4):
            a = k*pi/2+j*pi/6
            pts.append([x+(1.5-bevel)*cos(a), y+(1.5-bevel)*sin(a),z])
    return np.array(pts)


def uv(slot,u,v):
    return [(slot%8*128+4+120*u)/1024,(slot//8*168+4+160*v)/672]


def write_glb(out):
    parts = [[],[]]

    def polygon(points, tex, part=1):
        n = np.cross(points[1]-points[0],points[2]-points[0])
        n /= np.linalg.norm(n)
        for j in range(1,len(points)-1):
            for i in (0,j,j+1):
                parts[part].append([*(points[i]/1000),*n,*tex[i]])

    bands = [ring(z,b) for z,b in [(8.25,.85),(8.02,.28),(7.4,0),(-4.45,0),
                                    (-4.65,0),(-7.4,0),(-8.02,.28),(-8.25,.85)]]
    for pts,slot,part in [(bands[0],0,0),(bands[-1][::-1],29,1)]:
        polygon(pts,[uv(slot,x/21+.5,1-y/28) for x,y,z in pts],part)
    for k,(a,b) in enumerate(zip(bands,bands[1:])):
        for i in range(len(a)):
            j = (i+1)%len(a)
            pts = [a[i],b[i],b[j],a[j]]
            slot = 30 if k<3 else 31
            tex = [uv(slot,(8.25-z)/16.5 if k!=3 else .995,
                      1-y/28 if abs(a[i,1]-a[j,1])>1 else x/21+.5) for x,y,z in pts]
            polygon(pts,tex)

    raw = bytearray()
    views,accessors,prims = [],[],[]
    for part,values in enumerate(parts):
        data = np.asarray(values,dtype="<f4")
        attrs = {}
        for key,arr in zip(["POSITION","NORMAL","TEXCOORD_0"],[data[:,:3],data[:,3:6],data[:,6:]]):
            attrs[key] = len(accessors)
            accessors.append(dict(bufferView=len(views),componentType=5126,count=len(arr),
                                  type="VEC"+str(arr.shape[1]),min=arr.min(0).tolist(),max=arr.max(0).tolist()))
            views.append(dict(buffer=0,byteOffset=len(raw),byteLength=arr.nbytes,target=34962))
            raw.extend(arr.tobytes())
        prims.append(dict(attributes=attrs,material=part))
    doc = dict(asset=dict(version="2.0"),scene=0,scenes=[dict(nodes=[0])],
               nodes=[dict(mesh=0,name="Tile28")],meshes=[dict(primitives=prims)],
               images=[dict(uri="tile28.png")],textures=[dict(source=0)],
               materials=[dict(name=name,pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),
                          metallicFactor=0,roughnessFactor=r)) for name,r in [("Face",.48),("Body",.59)]],
               buffers=[dict(byteLength=len(raw))],bufferViews=views,accessors=accessors)
    js = json.dumps(doc,separators=(",",":")).encode()
    js += b" "*(-len(js)%4)
    (out/"tile28.glb").write_bytes(struct.pack("<4sIIII",b"glTF",2,28+len(js)+len(raw),len(js),0x4E4F534A)
                                  +js+struct.pack("<II",len(raw),0x004E4942)+raw)
