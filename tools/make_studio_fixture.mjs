// Optional reproducibility: node tools/make_studio_fixture.mjs /path/to/HANNES-1.9.4-Developer
// Never needed by HANNES Game runtime. Uses the real Studio node exporter.
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {writeFileSync} from 'node:fs';
const root = resolve(process.argv[2] ?? '');
const imp = path => import(pathToFileURL(resolve(root,path)).href);
const {buildNodePackage} = await imp('src/editor/export/packages/typed-node-package.js');
const {buildingPad} = await imp('src/engine/nodes/game-design/building-pad/implementation.js');
const {definition} = await imp('src/engine/nodes/game-design/building-pad/definition.js');
const w=256,h=256;
const field={width:w,height:h,data:Float32Array.from({length:w*h},(_,i)=>.4+.12*Math.sin((i%w)*.031)*Math.cos(Math.floor(i/w)*.025)),metadata:{}};
const result=buildingPad(field,{placed:true,x:.3,y:.4,width:12,length:8});
const pack=buildNodePackage({node:{id:'r0-studio',type:definition.type},definition,outputs:new Map(Object.entries(result))});
writeFileSync(new URL('../fixtures/studio-node.zip',import.meta.url),Buffer.from(await pack.bytes.arrayBuffer()));
