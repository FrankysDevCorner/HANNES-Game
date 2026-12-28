// Optional stress fixture; node tools/make_large_glb.mjs /path/to/Studio-Developer /tmp/large.glb
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {writeFileSync} from 'node:fs';
const {terrainGlb}=await import(pathToFileURL(resolve(process.argv[2],'src/editor/export/godot/glb.js')).href);
const w=2048,data=Float32Array.from({length:w*w},(_,i)=>.5+.11*Math.sin((i%w)*.003)*Math.cos(Math.floor(i/w)*.003));
writeFileSync(process.argv[3],terrainGlb({width:w,height:w,data,metadata:{}},{size:400,amplitude:1,chunkGrid:8,collision:true}));
