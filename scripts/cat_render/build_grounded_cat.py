"""Blender 5: preserve source meshes/materials; correct Sneak morphs into planted walking.
Run: blender --background --python build_grounded_cat.py -- --output-dir /path/to/staging
Optional --source-dir overrides the repository's Cat3D source directory.
Originals stay read only; generated assets and audit arrays go only to the staging directory.
"""
import bpy, numpy as np, json, math, hashlib, shutil, heapq, argparse, sys
from pathlib import Path
from mathutils import Matrix
parser=argparse.ArgumentParser()
parser.add_argument('--source-dir', type=Path,
                    default=Path(__file__).resolve().parents[2] / '轻松频率/CatCompanion/Assets/Cat3D',
                    help='Original cat_Idle.usdz, cat_Sneak.usdz and cat_Walk.usdz directory (read only).')
parser.add_argument('--output-dir', type=Path, required=True,
                    help='Separate staging directory; generated candidates may be replaced on a rerun.')
parser.add_argument('--run-stride',type=float,default=.72,
                    help='Authored run stride in source scene units; pooled measured fit is recorded separately.')
args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
W=args.output_dir.resolve();SRC=args.source_dir.resolve()
if W == SRC:
 parser.error('--output-dir must differ from the read-only source directory')
if not math.isfinite(args.run_stride) or args.run_stride<=0:parser.error('--run-stride must be finite and positive')
for name in ['cat_Idle.usdz', 'cat_Sneak.usdz', 'cat_Walk.usdz']:
 if not (SRC/name).is_file():parser.error('Missing source asset: '+str(SRC/name))
W.mkdir(parents=True,exist_ok=True)
FPS=24;N=28;STRIDE=.32
# Muchkin1_001 is the rear/tail auxiliary mesh, not a separate eyeball mesh.
BODY='Muchkin1';DETAILS='Muchkin1_001'
TOPOLOGY={}
def capture(path,frames):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.wm.usd_import(filepath=str(path));s=bpy.context.scene
 out={n:[] for n in [BODY,DETAILS]}
 for n in out:
  mesh=bpy.data.objects[n].data
  signatures=(len(mesh.vertices),tuple(tuple(poly.vertices) for poly in mesh.polygons),tuple(tuple(uv.uv) for uv in mesh.uv_layers.active.data))
  if n in TOPOLOGY and signatures!=TOPOLOGY[n]:raise RuntimeError('Idle/Sneak topology or UV/index order mismatch: '+n)
  TOPOLOGY[n]=signatures
 for f in frames:
  s.frame_set(f);dg=bpy.context.evaluated_depsgraph_get()
  for n in out:
   e=bpy.data.objects[n].evaluated_get(dg);m=e.to_mesh();out[n].append(np.array([e.matrix_world@v.co for v in m.vertices],dtype=np.float64));e.to_mesh_clear()
 return {n:np.array(a) for n,a in out.items()}
idle=capture(SRC/'cat_Idle.usdz',[1,24])
# The original 16-frame fast cycle has a repeated hold: f15=f0 and f16=f0.
# Use its 15 distinct poses plus an explicit closing endpoint, without that pause.
RUN_N=15
runSource=capture(SRC/'cat_Walk.usdz',range(1,RUN_N+1))
source=capture(SRC/'cat_Sneak.usdz',range(1,N+1));p=source[BODY];avg=p.mean(0)
edges=np.array([e.vertices[:] for e in bpy.data.objects[BODY].data.edges],dtype=np.int32)
# Contact starts and durations, zero-based source frames. RH extends to phase 0
# so cycle phase 0 is a stable four-paw start/stop pose.
CONFIG={'RF':(-1,-1,12,19),'LF':(1,-1,26,19),'RH':(-1,1,8,20),'LH':(1,1,21,19)}
def smooth(t):
 t=np.clip(t,0,1);return t*t*(3-2*t)
feet={};weights={};soles={};patches={};canonical={};centers={};meta=[]
for name,(sx,sy,a,S) in CONFIG.items():
 ids=np.where((sx*avg[:,0]>.015)&(sy*avg[:,1]>.03))[0];low=ids[np.argsort(avg[ids,2])[:30]]
 q=np.median(p[:,low,:],axis=1);anchor=q.mean(0)
 radial=np.linalg.norm(avg[:,:2]-anchor[:2],axis=1)
 w=smooth((.205-avg[:,2])/(.205-.065)) * smooth((.125-radial)/(.125-.080))
 # Prevent the opposite leg from sharing a correction while keeping derivatives smooth.
 w*=smooth((sx*avg[:,0]-.002)/.013)
 w*=smooth((sy*avg[:,1]-.005)/.035)
 patch=np.where(w>1-1e-10)[0];ref=(a+S//2)%N;tpl=p[ref].copy()
 bottom=patch[np.argsort(tpl[patch,2])[:24]]
 z0=float(tpl[bottom,2].min());c=np.median(tpl[bottom,:2],axis=0)
 local=tpl.copy();local[:,0]-=c[0];local[:,1]-=c[1];local[:,2]-=z0
 # A small sole patch is a genuinely planar footprint; toe/fur above it stay intact.
 sole=patch[local[patch,2]<.004]
 if len(sole)<8:sole=bottom[:8]
 local[sole,2]=0
 # Set target stance center by least-squares agreement with the original planted path.
 phases=np.array([(f-a)%N for f in range(N)])
 mask=phases<=S
 slope=STRIDE/N
 startY=float(np.mean(q[mask,1]-slope*phases[mask]));centerX=float(np.mean(q[mask,0]))
 centers[name]=(centerX,startY)
 feet[name]={'start':a,'duration':S,'phase':phases,'q':q,'template':local,'reference':ref,'low':low}
 weights[name]=w;soles[name]=sole;patches[name]=patch;canonical[name]=local
 print('FOOT',name,'fullPatch',len(patch),'sole',len(sole),'start',a,'stance',S,'origin',centerX,startY)
# Topology-based continuous weights: no coordinate-sign cut across an inner shin.
vCount=len(avg);lengths=np.linalg.norm(avg[edges[:,0]]-avg[edges[:,1]],axis=1)
adj=[[] for _ in range(vCount)]
for (a,b),length in zip(edges,lengths):
 adj[a].append((b,float(length)));adj[b].append((a,float(length)))
def geodesic(seeds):
 d=np.full(vCount,np.inf);heap=[]
 for i in seeds:d[i]=0.;heapq.heappush(heap,(0.,int(i)))
 while heap:
  dist,i=heapq.heappop(heap)
  if dist>d[i]:continue
  for j,ln in adj[i]:
   nd=dist+ln
   if nd<d[j]:d[j]=nd;heapq.heappush(heap,(nd,j))
 return d
D={name:geodesic(soles[name]) for name in feet}
cores={name:np.where(d<=.045)[0] for name,d in D.items()}
ea,eb=edges[:,0],edges[:,1];conductance=1/np.maximum(lengths,.002)
degree=np.bincount(ea,conductance,minlength=vCount)+np.bincount(eb,conductance,minlength=vCount)
def neighbor_sum(v):
 return np.bincount(ea,conductance*v[eb],minlength=vCount)+np.bincount(eb,conductance*v[ea],minlength=vCount)
for name in feet:
 fixed=(avg[:,2]>=.235)|(D[name]>=.29)|(degree==0)
 for other in feet:
  if other!=name:fixed[cores[other]]=True
 fixed[cores[name]]=True
 boundary=np.zeros(vCount);boundary[cores[name]]=1.
 free=np.where(~fixed)[0];diag=degree[free];rhs=neighbor_sum(boundary)[free]
 def A(x):
  allx=np.zeros(vCount);allx[free]=x
  return diag*x-neighbor_sum(allx)[free]
 x=np.zeros(len(free));r=rhs.copy();z=r/diag;direction=z.copy();rz=float(r@z)
 for iteration in range(1200):
  ad=A(direction);den=float(direction@ad)
  if den<1e-30:break
  alpha=rz/den;x+=alpha*direction;r-=alpha*ad
  if np.linalg.norm(r)<1e-9:break
  z=r/diag;nextRz=float(r@z);direction=z+(nextRz/rz)*direction;rz=nextRz
 w=boundary;w[free]=np.clip(x,0,1);weights[name]=w;patches[name]=cores[name]
 # Rebuild canonical sole from the now-complete paw, not an arbitrary X half-space.
 ref=feet[name]['reference'];tpl=p[ref].copy();patch=cores[name]
 z0=float(tpl[patch,2].min());bottom=patch[np.argsort(tpl[patch,2])[:30]];c=np.median(tpl[bottom,:2],axis=0)
 tpl-=np.array([c[0],c[1],z0]);sole=patch[tpl[patch,2]<.004]
 tpl[sole,2]=0.;canonical[name]=tpl;soles[name]=sole
 print('HARMONIC',name,'core',len(patch),'sole',len(sole),'iterations',iteration,'maxNeighborDelta',float(abs(w[ea]-w[eb]).max()))
corrected=[];canonicalWalk=[]
for f in range(N):
 frame=p[f].copy();canonicalFrame=p[f].copy();fm={}
 for name,foot in feet.items():
  S=foot['duration'];phase=float(foot['phase'][f]);cx,y0=centers[name];w=weights[name];tpl=canonical[name]
  contact=phase<=S
  if contact:
   center=np.array([cx,y0+STRIDE*phase/N,0.]);desired=tpl+center
   swing=0.
  else:
   swing=(phase-S)/(N-S)
   # Match the linear stance velocity at lift/touchdown, then return the foot smoothly.
   h=smooth(swing)
   yy=y0+STRIDE*phase/N-STRIDE*h
   clearance=.038*math.sin(math.pi*swing)**2
   center=np.array([cx,yy,clearance])
   # Original swing anatomy blended out at both endpoints; planted patch remains exact.
   q=foot['q'][f];orig=p[f].copy()-np.array([q[0],q[1],float(p[f][soles[name],2].min())])
   blend=math.sin(math.pi*swing)**2
   desired=tpl*(1-blend)+orig*blend+center
  frame += w[:,None]*(desired-p[f])
  canonicalFrame += w[:,None]*(tpl+center-p[f])
  fm[name]={'center':center.tolist(),'contact':1 if contact else 0,'swingProgress':swing,'stancePhase':phase}
 for name in feet:
  fm[name]['minHeight']=float(frame[patches[name],2].min())
  fm[name]['minHeightOffset']=fm[name]['minHeight']-fm[name]['center'][2]
 corrected.append(frame);canonicalWalk.append(canonicalFrame);meta.append({'frame':f,'time':f/FPS,'rootDistance':STRIDE*f/N,'feet':fm})
corrected=np.array(corrected);corrected=np.concatenate([corrected,corrected[:1]])
canonicalWalk=np.array(canonicalWalk);canonicalWalk=np.concatenate([canonicalWalk,canonicalWalk[:1]])
# Auxiliary tail detail retains source geometry/UV/materials and the original Sneak cycle.
detailPoints=np.concatenate([source[DETAILS],source[DETAILS][:1]])
meta.append({'frame':N,'time':N/FPS,'rootDistance':STRIDE,'feet':meta[0]['feet']})
# Independently grounded run: original flight and torso bounce remain in the source.
# All-phase rigid paw templates make run/walk transition contacts safe to lock.
runRaw=runSource[BODY]
runConfig={'LF':(5,3),'RF':(7,3),'RH':(12,3),'LH':(13,4)}
runCenters={};numerator=0.;denominator=0.;runFits={}
for name,(start,duration) in runConfig.items():
 q=np.median(runRaw[:,soles[name],:],axis=1)-np.median(canonical[name][soles[name]],axis=0)
 phases=np.array([(f-start)%RUN_N for f in range(RUN_N)])
 stance=phases<=duration;x=phases[stance];y=q[stance,1]
 dx=x-x.mean();dy=y-y.mean();numerator+=float(dx@dy);denominator+=float(dx@dx)
 runCenters[name]=q
 runFits[name]={'sourceStride':float((dx@dy)/(dx@dx)*RUN_N),'sourceFrames':np.where(stance)[0].tolist()}
runMeasuredStride=numerator/denominator*RUN_N
runStride=args.run_stride
runPoints=[];runMeta=[]
for f in range(RUN_N):
 frame=runRaw[f].copy();fm={}
 for name,(start,duration) in runConfig.items():
  phases=np.array([(j-start)%RUN_N for j in range(RUN_N)])
  phase=float(phases[f]);stance=phases<=duration;q=runCenters[name]
  cx=float(q[stance,0].mean());y0=float((q[stance,1]-runStride*phases[stance]/RUN_N).mean())
  contact=phase<=duration
  if contact:
   center=np.array([cx,y0+runStride*phase/RUN_N,0.]);swing=0.
  else:
   swing=(phase-duration)/(RUN_N-duration)
   # Preserve measured swing trajectory; ease the stance-endpoint corrections to zero.
   end=(start+duration)%RUN_N
   touchdown=start
   endTarget=np.array([cx,y0+runStride*duration/RUN_N,0.])
   startTarget=np.array([cx,y0,0.])
   center=q[f].copy()
   h=smooth(swing)
   center[:2]+=(endTarget-q[end])[:2]*(1-h)+(startTarget-q[touchdown])[:2]*h
   # The whole canonical paw's lowest point is zero. Retain source clearance/flight.
   center[2]=max(.001*math.sin(math.pi*swing)**2,float(runRaw[f,patches[name],2].min()))
  frame+=weights[name][:,None]*(canonical[name]+center-runRaw[f])
  fm[name]={'center':center.tolist(),'contact':int(contact),'swingProgress':swing,'stancePhase':phase}
 for name in feet:
  fm[name]['minHeight']=float(frame[patches[name],2].min());fm[name]['minHeightOffset']=fm[name]['minHeight']-fm[name]['center'][2]
 runPoints.append(frame)
 runMeta.append({'frame':f,'time':f/FPS,'rootDistance':runStride*f/RUN_N,'feet':fm,'flight':not any(v['contact'] for v in fm.values())})
runPoints=np.array(runPoints);runPoints=np.concatenate([runPoints,runPoints[:1]])
runDetails=np.concatenate([runSource[DETAILS],runSource[DETAILS][:1]])
runMeta.append({'frame':RUN_N,'time':RUN_N/FPS,'rootDistance':runStride,'feet':runMeta[0]['feet'],'flight':runMeta[0]['flight']})
np.savez_compressed(W/'run-geometry.npz',points=runPoints,referencePoints=np.concatenate([runRaw,runRaw[:1]]),
                    canonicalWalkPoints=canonicalWalk,auxiliary=runDetails,edges=edges)
# Rest pose uses the original Idle upper body, but feet match the stable phase-0 stance.
rest=idle[BODY][0].copy()
for name in feet:
 w=weights[name];center=np.array(meta[0]['feet'][name]['center']);desired=canonical[name]+center
 rest += w[:,None]*(desired-idle[BODY][0])
restDetails=idle[DETAILS][0].copy()
# Keep leg corrections out of breathing; matching Idle source delta supplies natural micro-motion.
upper=1-np.clip(sum(weights.values()),0,1)
breath=(idle[BODY][1]-idle[BODY][0])*upper[:,None]
breathDetails=idle[DETAILS][1]-idle[DETAILS][0]
# Acceleration is a small upper-body weight response, not a rotation of the host.
# Both meshes share the same source-space pivot. Positive source-X leans toward -Y.
# The existing harmonic leg fields provide a continuous transition to planted paws.
leanPivot=np.array([0.,0.,.10])
leanWeight=upper.copy()
for patch in patches.values():leanWeight[patch]=0.
leanAngles={'ground_lean_forward':3.,'ground_lean_back':-2.}
def lean_delta(points,weight,degrees):
 theta=math.radians(degrees);c=math.cos(theta);s=math.sin(theta)
 rotation=np.array([[1.,0.,0.],[0.,c,-s],[0.,s,c]])
 local=points-leanPivot
 return (local@rotation.T-local)*weight[:,None]
leanDeltas={BODY:{key:lean_delta(corrected[0],leanWeight,deg) for key,deg in leanAngles.items()},
            DETAILS:{key:lean_delta(detailPoints[0],np.ones(len(detailPoints[0])),deg) for key,deg in leanAngles.items()}}
for delta in leanDeltas[BODY].values():
 for patch in patches.values():
  assert np.count_nonzero(delta[patch])==0,'Acceleration response must not move any paw patch vertex'
np.savez_compressed(W/'acceleration-shapes.npz',
                    **{key:delta for key,delta in leanDeltas[BODY].items()},
                    # Preserve legacy audit-array field names for existing validators.
                    **{'eyes_'+key:delta for key,delta in leanDeltas[DETAILS].items()},
                    bodyWeights=leanWeight,pivot=leanPivot)
# Small head-first turn: a continuous topological field, with fixed head, shoulder,
# waist and paw regions. This does not rotate the host or alter any foot template.
turnHead=(rest[:,1]<-.19)&(rest[:,2]>.20)
turnShoulder=(rest[:,1]>-.09)&(rest[:,1]<-.03)&(rest[:,2]>.18)
turnZero=(rest[:,1]>=.03)|(degree==0)
for patch in patches.values():turnZero[patch]=True
turnFixed=turnHead|turnShoulder|turnZero
turnBoundary=np.zeros(vCount);turnBoundary[turnHead]=1.;turnBoundary[turnShoulder]=.3;turnBoundary[turnZero]=0.
turnFree=np.where(~turnFixed)[0];turnDiag=degree[turnFree]
turnRhs=neighbor_sum(turnBoundary)[turnFree]
def turn_A(x):
 v=np.zeros(vCount);v[turnFree]=x
 return turnDiag*x-neighbor_sum(v)[turnFree]
tx=np.zeros(len(turnFree));tr=turnRhs.copy();tz=tr/turnDiag;td=tz.copy();trz=float(tr@tz)
for turnIteration in range(1200):
 tad=turn_A(td);tden=float(td@tad)
 if tden<1e-30:break
 talpha=trz/tden;tx+=talpha*td;tr-=talpha*tad
 if np.linalg.norm(tr)<1e-9:break
 tz=tr/turnDiag;nextTrz=float(tr@tz);td=tz+(nextTrz/trz)*td;trz=nextTrz
turnWeight=turnBoundary.copy();turnWeight[turnFree]=np.clip(tx,0,1)
turnPivot=np.array([0.,-.15,.24]);turnMaxDegrees=8.
def turn_delta(points,direction):
 theta=np.radians(turnMaxDegrees*direction*turnWeight);c=np.cos(theta);sine=np.sin(theta)
 local=points-turnPivot
 rotated=np.stack([local[:,0]*c-local[:,1]*sine,local[:,0]*sine+local[:,1]*c,local[:,2]],axis=1)
 delta=rotated-local;delta[turnZero]=0.
 return delta
turnDeltas={BODY:{'turn_lead_left':turn_delta(corrected[0],1.),'turn_lead_right':turn_delta(corrected[0],-1.)},
            DETAILS:{key:np.zeros_like(detailPoints[0]) for key in ['turn_lead_left','turn_lead_right']}}
assert all(np.count_nonzero(delta[turnZero])==0 for delta in turnDeltas[BODY].values())
np.savez_compressed(W/'turn-shapes.npz',**turnDeltas[BODY],
                    **{'auxiliary_'+key:delta for key,delta in turnDeltas[DETAILS].items()},
                    weights=turnWeight,pivot=turnPivot,headIndices=np.where(turnHead)[0],
                    shoulderIndices=np.where(turnShoulder)[0],fixedZeroIndices=np.where(turnZero)[0])
print('TURN_FIELD','head',int(turnHead.sum()),'shoulder',int(turnShoulder.sum()),'iterations',turnIteration,
      'maxNeighborDelta',float(abs(turnWeight[ea]-turnWeight[eb]).max()))
# Dedicated 90-degree turn cycles. Paw positions follow the authored root rotation;
# paw shapes stay unrotated canonical, with nominal yaw supplied only as metadata.
AGILE_N=24;AGILE_FPS=30;AGILE_ANGLE=math.pi/2
def quintic(t):
 t=float(np.clip(t,0,1));return t*t*t*(10+t*(-15+6*t))
def zrot(v,angle):
 c=math.cos(angle);sine=math.sin(angle)
 out=np.array(v,copy=True);out[...,0]=v[...,0]*c-v[...,1]*sine;out[...,1]=v[...,0]*sine+v[...,1]*c
 return out
def agile_yaw(u,direction):
 cycle=math.floor(u);phase=u-cycle;half=0 if phase<.5 else 1
 return direction*(cycle*AGILE_ANGLE+half*AGILE_ANGLE/2+AGILE_ANGLE/2*quintic(phase*2-half))
def field_yaw(points,pivot,angles):
 local=points-pivot;c=np.cos(angles);sine=np.sin(angles)
 out=local.copy();out[:,0]=local[:,0]*c-local[:,1]*sine;out[:,1]=local[:,0]*sine+local[:,1]*c
 return out+pivot
idleFootCenters={name:np.median(idle[BODY][0][soles[name]],axis=0)-np.median(canonical[name][soles[name]],axis=0) for name in feet}
frontY=float(np.mean([idleFootCenters[n][1] for n in ['LF','RF']]))
hindY=float(np.mean([idleFootCenters[n][1] for n in ['LH','RH']]))
# Keep a native-width stance. A small fore/aft stagger leaves whole-paw room
# during diagonal exchange without widening the hips or crossing the feet.
agileNeutral={name:np.array([(.060 if name[0]=='L' else -.060),
 (frontY+(.020 if name[0]=='L' else -.020)) if name[1]=='F' else
 (hindY+(-.020 if name[0]=='L' else .020)),0.]) for name in feet}
print('AGILE_NEUTRAL','frontY',frontY,'hindY',hindY,'rawIdleFeet',{n:q.tolist() for n,q in idleFootCenters.items()})
def agile_body(u,direction,name):
 raw=idle[name][0].copy();pulse=math.sin(2*math.pi*u)**2
 if name==BODY:
  raw=field_yaw(raw,turnPivot,np.radians(direction*(8+4*pulse)*turnWeight))
  shoulder=np.exp(-((idle[name][0][:,1]+.055)/.095)**2)*upper
  raw=field_yaw(raw,np.array([0.,-.055,.20]),np.radians(direction*3*math.sin(2*math.pi*u+.25)**2*shoulder))
 hip=np.exp(-((idle[name][0][:,1]-.13)/.16)**2)
 if name==BODY:hip*=upper
 raw=field_yaw(raw,np.array([0.,.13,.18]),np.radians(-direction*4*math.sin(2*math.pi*u-.40)**2*hip))
 if name==BODY:raw[:,2]-=.003*math.sin(2*math.pi*u)**2*upper
 return raw
agileCycles={};agilePoints={};agileDetails={};agileReferences={}
for side,direction in [('Left',1.),('Right',-1.)]:
 firstPair=['LF','RH'] if direction>0 else ['RF','LH']
 windows={name:(2/AGILE_N,10/AGILE_N) if name in firstPair else (14/AGILE_N,22/AGILE_N) for name in feet}
 poses=[];details=[];references=[];frames=[]
 for f in range(AGILE_N):
  u=f/AGILE_N;rootYaw=agile_yaw(u,direction);reference=agile_body(u,direction,BODY);pose=reference.copy();fm={}
  for name,(lift,land) in windows.items():
   stanceYaw=agile_yaw(lift+1,direction)-agile_yaw(land,direction)
   leadYaw=stanceYaw*.5
   # Foot center and toe heading have different purposes: center lands in the
   # cycle's final stance, toe preorientation shares the stance's yaw travel.
   # Using toe lead for both folds opposing paws into the same landing area.
   landingLocal=zrot(agileNeutral[name],direction*AGILE_ANGLE-agile_yaw(land,direction))
   contact=u<=lift or u>=land
   if contact:
    lastLand=land if u>=land else land-1
    center=zrot(landingLocal,agile_yaw(lastLand,direction)-rootYaw)
    nominalYaw=leadYaw-(rootYaw-agile_yaw(lastLand,direction));swing=0.
   else:
    swing=(u-lift)/(land-lift);h=quintic(swing)
    worldLift=zrot(landingLocal,agile_yaw(land-1,direction))
    worldLand=zrot(landingLocal,agile_yaw(land,direction))
    world=worldLift*(1-h)+worldLand*h
    radial=(worldLift+worldLand)*.5;radial[2]=0.;radial/=max(np.linalg.norm(radial),.001)
    world+=radial*.012*math.sin(math.pi*swing)**2
    center=zrot(world,-rootYaw);center[2]=.026*math.sin(math.pi*swing)**2
    nominalYaw=-leadYaw*(1-h)+leadYaw*h
   pose+=weights[name][:,None]*(canonical[name]+center-reference)
   fm[name]={'center':center.tolist(),'contact':int(contact),'swingProgress':swing,'yawRadians':nominalYaw,
             'minHeight':float(center[2]),'minHeightOffset':0.}
  for name in feet:
   fm[name]['minHeight']=float(pose[patches[name],2].min());fm[name]['minHeightOffset']=fm[name]['minHeight']-fm[name]['center'][2]
  poses.append(pose);details.append(agile_body(u,direction,DETAILS));references.append(reference)
  frames.append({'frame':f,'time':f/AGILE_FPS,'rootDistance':0.,'rootYawRadians':rootYaw,'rootOffset':[0.,0.,0.],'feet':fm})
 poses=np.array(poses);poses=np.concatenate([poses,poses[:1]])
 details=np.array(details);details=np.concatenate([details,details[:1]])
 references=np.array(references);references=np.concatenate([references,references[:1]])
 frames.append({**frames[0],'frame':AGILE_N,'time':AGILE_N/AGILE_FPS,'rootYawRadians':direction*AGILE_ANGLE})
 prefix='turn_'+side.lower()+'_'
 agileCycles['turn'+side]={'frameKeys':[f'{prefix}{f:03d}' for f in range(AGILE_N+1)],'frames':frames,
  'cycleFrames':AGILE_N,'fps':AGILE_FPS,'sourceCycleSeconds':AGILE_N/AGILE_FPS,'sourceYawRadians':direction*AGILE_ANGLE,
  'entryPhases':[0.,.5],'exitPhases':[0.,.5,1.],'includesHeadLead':True,
  'pawYawIsBaked':False,'pawShape':'unrotated_canonical_at_all_phases',
  'swingWindows':{name:[a,b] for name,(a,b) in windows.items()}}
 agilePoints[side]=poses;agileDetails[side]=details;agileReferences[side]=references
np.savez_compressed(W/'turn-gait-geometry.npz',leftPoints=agilePoints['Left'],rightPoints=agilePoints['Right'],
 leftAuxiliary=agileDetails['Left'],rightAuxiliary=agileDetails['Right'],leftReference=agileReferences['Left'],
 rightReference=agileReferences['Right'],edges=edges)
# Validation arrays, independent of the exported USD rig wrapper.
npz={'points':corrected,'referencePoints':np.concatenate([p,p[:1]]),'edges':edges,'restPoints':rest,'eyes':detailPoints}
for name in feet:
 npz['sole'+name]=soles[name];npz['patch'+name]=patches[name];npz['weights'+name]=weights[name];npz['canonical'+name]=canonical[name]
np.savez_compressed(W/'grounded-geometry.npz',**npz)
correctiveDeltas={}
# Existing meshes have identical indices across source actions. Preserve their topology and UVs.
for name,points,restPts,breathDelta in [(BODY,corrected,rest,breath),(DETAILS,detailPoints,restDetails,breathDetails)]:
 o=bpy.data.objects[name];o.shape_key_clear();o.animation_data_clear()
 for mod in list(o.modifiers):o.modifiers.remove(mod)
 o.parent=None;o.matrix_world=Matrix.Identity(4)
 o.data.vertices.foreach_set('co',points[0].astype(np.float32).ravel())
 o.shape_key_add(name='Basis')
 for f,vertices in enumerate(points):
  k=o.shape_key_add(name=f'grounded_{f:03d}');k.data.foreach_set('co',vertices.astype(np.float32).ravel())
  for keyframe in range(1,N+2):
   k.value=1. if keyframe==f+1 else 0.;k.keyframe_insert('value',frame=keyframe)
  k.value=0
 k=o.shape_key_add(name='ground_rest');k.data.foreach_set('co',restPts.astype(np.float32).ravel())
 k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 k=o.shape_key_add(name='ground_breathe');k.data.foreach_set('co',(points[0]+breathDelta).astype(np.float32).ravel())
 k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 if name==BODY:
  for foot in feet:
   w=weights[foot][:,None];local=canonical[foot]
   # Corrective axis names use RealityKit Y-up: source (x,y,z)->RK(x,z,-y).
   offsets={'XPos':np.tile([1.,0,0],(len(w),1)),'XNeg':np.tile([-1.,0,0],(len(w),1)),
            'YPos':np.tile([0.,0,1],(len(w),1)),'YNeg':np.tile([0.,0,-1],(len(w),1)),
            'ZPos':np.tile([0.,-1,0],(len(w),1)),'ZNeg':np.tile([0.,1,0],(len(w),1)),
            'SinPos':np.stack([-local[:,1],local[:,0],np.zeros(len(w))],axis=1),
            'SinNeg':np.stack([local[:,1],-local[:,0],np.zeros(len(w))],axis=1),
            'CosMinusOne':np.stack([-local[:,0],-local[:,1],np.zeros(len(w))],axis=1)}
   for suffix,delta in offsets.items():
    correctiveDeltas[f'ground_{foot}_{suffix}']=delta*w
    k=o.shape_key_add(name=f'ground_{foot}_{suffix}')
    k.data.foreach_set('co',(points[0]+delta*w).astype(np.float32).ravel());k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 # Append rather than reorder keys: all pre-existing gait/rest/foot-corrective keys stay identical.
 for key,delta in leanDeltas[name].items():
  k=o.shape_key_add(name=key)
  k.data.foreach_set('co',(points[0]+delta).astype(np.float32).ravel())
  k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 # Optional transition variants keep every paw canonical even during swing.
 # Existing normal-walk keys above are deliberately untouched.
 for prefix,poses in [('canonical_walk_',canonicalWalk if name==BODY else detailPoints),
                      ('run_',runPoints if name==BODY else runDetails)]:
  for f,vertices in enumerate(poses):
   k=o.shape_key_add(name=f'{prefix}{f:03d}');k.data.foreach_set('co',vertices.astype(np.float32).ravel())
   k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 # Keep all previous 114/78 keys in their existing order; append the two turn leads.
 for key,delta in turnDeltas[name].items():
  k=o.shape_key_add(name=key);k.data.foreach_set('co',(points[0]+delta).astype(np.float32).ravel())
  k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 for side in ['Left','Right']:
  poses=agilePoints[side] if name==BODY else agileDetails[side]
  for f,vertices in enumerate(poses):
   k=o.shape_key_add(name=f'turn_{side.lower()}_{f:03d}');k.data.foreach_set('co',vertices.astype(np.float32).ravel())
   k.value=0;k.keyframe_insert('value',frame=1);k.keyframe_insert('value',frame=N+1)
 # Blender 5 layered action channels; avoid Bezier overshoot between one-hot sample frames.
 action=o.data.shape_keys.animation_data.action
 for layer in action.layers:
  for strip in layer.strips:
   for bag in strip.channelbags:
    for curve in bag.fcurves:
     for key in curve.keyframe_points:key.interpolation='LINEAR'
# Only the two textured meshes remain; exporter synthesizes its own blend-shape wrapper.
for o in list(bpy.data.objects):
 if o.name not in [BODY,DETAILS]:bpy.data.objects.remove(o,do_unlink=True)
s=bpy.context.scene;s.render.fps=FPS;s.frame_start=1;s.frame_end=N+1;s.frame_set(1)
for o in bpy.context.selected_objects:o.select_set(False)
for name in [BODY,DETAILS]:bpy.data.objects[name].select_set(True)
bpy.context.view_layer.objects.active=bpy.data.objects[BODY]
for path in [SRC/'cat_Idle.usdz', SRC/'cat_Sneak.usdz', SRC/'cat_Walk.usdz']:
 dst=W/'originals'/path.name;dst.parent.mkdir(exist_ok=True)
 if not dst.exists():shutil.copy2(path,dst)
minimum=np.minimum(corrected[0].min(0),detailPoints[0].min(0));maximum=np.maximum(corrected[0].max(0),detailPoints[0].max(0))
keys=[f'grounded_{f:03d}' for f in range(N+1)]
metadata={'version':1,'source':'cat_Sneak.usdz','sourceSHA256':hashlib.sha256((SRC/'cat_Sneak.usdz').read_bytes()).hexdigest(),
 'sourceHashes':{name:hashlib.sha256((SRC/name).read_bytes()).hexdigest() for name in ['cat_Idle.usdz','cat_Sneak.usdz','cat_Walk.usdz']},
 'sourceCoordinateSystem':'Z_UP_FORWARD_NEGATIVE_Y','runtimeCoordinateTransform':'(x,z,-y)', 'sourceGround':0.,
 'fps':FPS,'cycleFrames':N,'sourceCycleSeconds':N/FPS,'sourceStride':STRIDE,'referenceHeight':float(maximum[2]),
 'referenceBounds':{'min':minimum.tolist(),'max':maximum.tolist()},'bodyMesh':BODY,'frameKeys':keys,'frames':meta,
 'restFrameIndex':0,'restKey':'ground_rest','restFeet':meta[0]['feet'],'breathKey':'ground_breathe','idleMorphTarget':'ground_breathe','idlePeriodSeconds':4.0,'breathAmplitude':.18,
 'accelerationForwardKey':'ground_lean_forward','accelerationBrakeKey':'ground_lean_back',
 'accelerationLeanDegrees':leanAngles,'accelerationPivot':leanPivot.tolist(),
 'turnLeftKey':'turn_lead_left','turnRightKey':'turn_lead_right','turnLeadAngleDegrees':turnMaxDegrees,
 'turnLeadCoordinateNotes':'Positive source Z / RealityKit root Y yaw uses turn_lead_left; hips and complete paw patches remain unchanged.',
 'canonicalWalkFrameKeys':[f'canonical_walk_{f:03d}' for f in range(N+1)],
 'canonicalWalkFrames':[{**f,'feet':{name:{**foot,'minHeight':float(canonicalWalk[f['frame'],patches[name],2].min()),
    'minHeightOffset':float(canonicalWalk[f['frame'],patches[name],2].min())-foot['center'][2]} for name,foot in f['feet'].items()}} for f in meta],
 'run':{'frameKeys':[f'run_{f:03d}' for f in range(RUN_N+1)],'frames':runMeta,
        'sourceStride':runStride,'sourceCycleSeconds':RUN_N/FPS,'cycleFrames':RUN_N,'fps':FPS,
        'measuredSourceStride':runMeasuredStride,
        'source':'cat_Walk.usdz','sourcePhaseCountBeforeHoldRemoval':16,'stanceFits':runFits,
        'transitionSupportFeet':['LH','RH'],'entryPhases':[0.,13/RUN_N,14/RUN_N],
        'walkStablePhases':[0.,12/N,26/N],
        'pawShape':'canonical_at_all_phases','sourceFlightFrames':[f['frame'] for f in runMeta[:-1] if f['flight']]},
 'correctiveAxes':'Names X/Y/Z are runtime Y-up; 1 weight = 1 source length unit. yawSin weights=±sin(deltaYaw), yawCosMinusOne=1-cos(deltaYaw).',
 'correctiveNames':{name:{field:f'ground_{name}_{suffix}' for field,suffix in [('xPos','XPos'),('xNeg','XNeg'),('yPos','YPos'),('yNeg','YNeg'),('zPos','ZPos'),('zNeg','ZNeg'),('yawSinPos','SinPos'),('yawSinNeg','SinNeg'),('yawCosMinusOne','CosMinusOne')]} for name in feet},
 'soleIndices':{name:soles[name].tolist() for name in feet},'patchIndices':{name:patches[name].tolist() for name in feet}}
metadata.update(agileCycles)
np.savez_compressed(W/'correctives.npz',**correctiveDeltas)
(W/'grounded_cat_motion.json').write_text(json.dumps(metadata,indent=2))
bpy.ops.file.pack_all();bpy.ops.wm.save_as_mainfile(filepath=str(W/'grounded-cat.blend'))
bpy.ops.wm.usd_export(filepath=str(W/'cat_GroundedWalk.usdz'),selected_objects_only=True,export_animation=True,export_materials=True,export_textures_mode="NEW",export_shapekeys=True,export_armatures=False)
print('CANDIDATE',W/'cat_GroundedWalk.usdz','HEIGHT',metadata['referenceHeight'])
