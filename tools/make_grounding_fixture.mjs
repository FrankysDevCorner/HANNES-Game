// Generate a real Studio R16 chunked GLB with a diagonal, walkable plane.
// node tools/make_grounding_fixture.mjs /path/to/Studio-R16 /tmp/output-dir
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {writeFileSync,mkdirSync} from 'node:fs';
const {terrainGlb}=await import(pathToFileURL(resolve(process.argv[2],'src/editor/export/godot/glb.js')).href);
const destination=process.argv[3];
mkdirSync(destination,{recursive:true});
const n=65,size=120,amplitude=3;
const data=Float32Array.from({length:n*n},(_,i)=>.5+(.42*(i%n/(n-1)-.5)+.19*(Math.floor(i/n)/(n-1)-.5))/(.4*amplitude));
const glb=terrainGlb({width:n,height:n,data,metadata:{}},{size,amplitude,collision:true,chunkGrid:4});
const manifest={format:'hannes-game-world',version:2,geometry:'glb',name:'R39 Ground Contact Diagonal Slope',spawn:[.5,.5],spawn_yaw:0,buildings:[],bridges:[],vegetation_zones:{seed:3917,roads:[],zones:[{bounds:[0,0,1,1],width:2,height:2,weights:Buffer.alloc(4,255).toString('base64')}]}};
writeFileSync(resolve(destination,'terrain.glb'),glb);
writeFileSync(resolve(destination,'world.json'),JSON.stringify(manifest,null,2));
