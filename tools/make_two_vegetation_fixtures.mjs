/** Recreate R19.1 regression fixtures with the actual Studio R16 exporter.
 * node tools/make_two_vegetation_fixtures.mjs /path/to/Studio-R16
 */
import {resolve,dirname} from 'node:path';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {writeFile} from 'node:fs/promises';
const studio=process.argv[2];if(!studio)throw Error('Studio R16 directory required');
const {planNodeExport}=await import(pathToFileURL(resolve(studio,'src/editor/export/packages/node-export-evaluation.js')));
const {evaluateWorld,buildWorldZip}=await import(pathToFileURL(resolve(studio,'src/editor/export/world/world-package.js')));
const here=dirname(fileURLToPath(import.meta.url));
for(const overlap of [false,true]){
 const veg=(id,x)=>({id,type:'vegetation',parameters:{startArea:overlap?'Entire terrain':'Empty',density:100,strokes:overlap?[]:[{x,y:.5,radius:.24,strength:1,mode:'paint'}]}});
 const nodes=[{id:'base',type:'math-expression',parameters:{expression:'0.5',resolution:128}},veg('grass',.25),veg('trees',.75),{id:'out',type:'output',parameters:{}}];
 const graph={nodes,connections:nodes.slice(1).map((n,i)=>({from:{node:nodes[i].id,output:'heightmap'},to:{node:n.id,input:'heightmap'}}))};
 const opts={size:120,name:'Two Vegetation Nodes '+(overlap?'Overlap':'Separate'),trees:true,chunkGrid:4,amplitude:1};
 const result=evaluateWorld(planNodeExport(graph,[],'out'),opts);
 if(result.warnings.length||result.manifest.vegetation_zones?.zones.length!==2)throw Error('Studio did not export both zones');
 const output=resolve(here,'../fixtures/studio-two-vegetation-'+(overlap?'overlap':'separate')+'.zip');
 await writeFile(output,new Uint8Array(await (await buildWorldZip(result,opts)).arrayBuffer()));
 console.log(output);
}
