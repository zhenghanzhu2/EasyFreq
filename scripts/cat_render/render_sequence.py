"""Render a validated Blender scene into a resumable, deterministic PNG sequence.
Run in Blender 3.6: blender -b --python render_sequence.py -- scene.blend output-directory
"""
import bpy,sys,json,time,hashlib
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:]
source=Path(args[0]).resolve();destination=Path(args[1]).resolve();destination.mkdir(parents=True,exist_ok=True)
source_hash=hashlib.sha256(source.read_bytes()).hexdigest()
contract_path=destination/'render-contract.json'
if contract_path.exists() and json.loads(contract_path.read_text())['sourceSHA256']!=source_hash:
 raise RuntimeError('Refusing to mix frames from different source scenes')
bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False,use_scripts=False)
scene=bpy.context.scene
prefs=bpy.context.preferences.addons['cycles'].preferences;prefs.compute_device_type='METAL';prefs.get_devices()
metal=[d for d in prefs.devices if d.type=='METAL']
if not metal:raise RuntimeError('No Metal Cycles device available')
for dev in prefs.devices:dev.use=dev.type=='METAL'
scene.cycles.device='GPU';scene.render.use_persistent_data=True
scene.render.film_transparent=True;scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA';scene.render.image_settings.color_depth='8'
scene.render.use_file_extension=True
# Auxiliary raw-beauty files belonged to the single-frame material comparison.
# Keep the validated composite, and emit only one RGBA result per frame.
if scene.use_nodes:
 for node in list(scene.node_tree.nodes):
  if node.bl_idname=='CompositorNodeOutputFile':scene.node_tree.nodes.remove(node)
contract={'source':str(source),'sourceSHA256':source_hash,'firstFrame':scene.frame_start,'lastFrame':scene.frame_end,'fps':scene.render.fps,'width':scene.render.resolution_x,'height':scene.render.resolution_y,'samples':scene.cycles.samples,'device':'Metal','transparent':True}
contract_path.write_text(json.dumps(contract,indent=2)+'\n')
times=[];started=time.monotonic()
for frame in range(scene.frame_start,scene.frame_end+1):
 output=destination/f'{frame:04d}.png'
 if output.exists():continue
 scene.frame_set(frame);scene.render.filepath=str(output)
 before=time.monotonic();bpy.ops.render.render(write_still=True);elapsed=time.monotonic()-before;times.append(elapsed)
 progress={'frame':frame,'total':scene.frame_end,'lastFrameSeconds':elapsed,'elapsedSeconds':time.monotonic()-started,'estimatedRemainingSeconds':sum(times[-8:])/len(times[-8:])*(scene.frame_end-frame)}
 (destination/'progress.json').write_text(json.dumps(progress,indent=2)+'\n')
 print('KITTEN_PROGRESS '+json.dumps(progress),flush=True)
print('KITTEN_RENDER_COMPLETE',flush=True)
