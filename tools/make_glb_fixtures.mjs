// Optional development fixture generator with real Studio exporter.
// node tools/make_glb_fixtures.mjs /path/to/Studio-Developer
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {writeFileSync} from 'node:fs';
import {deflateSync} from 'node:zlib';
const {terrainGlb} = await import(pathToFileURL(resolve(process.argv[2],'src/editor/export/godot/glb.js')).href);
const n=65;
const pad=[{center:[.22,.35],width:12,depth:10,rotation:0},{center:[.78,.65],width:10,depth:8,rotation:0}];
const bridge={a:[.43,.5],b:[.57,.5],width:3.5};
function raw(u,v) {
 const d=Math.abs(u-.5-.025*Math.sin((v-.5)*8));
 return 6*(1-Math.exp(-((d/.06)**4)))+7*(1-Math.exp(-((d/.26)**2)))*(.6+.4*Math.cos(v*5+.9)**2)+1.3*Math.sin(v*7)*Math.min(1,d/.15);
}
function height(u,v){
 let h=raw(u,v);
 for(const p of pad){
  const [x,z]=p.center,d=Math.max(Math.abs(u-x)*200-p.width/2-2,Math.abs(v-z)*200-p.depth/2-2,0);
  let a=Math.min(1,d/7);a=a*a*(3-2*a);h=raw(x,z)*(1-a)+h*a;
 }
 for(const [x,z] of [bridge.a,bridge.b]){
  const d=Math.max(Math.abs(u-x)*200-4,Math.abs(v-z)*200-4,0);
  let a=Math.min(1,d/5);a=a*a*(3-2*a);h=6*(1-a)+h*a;
 }
 return h;
}
function crc32(buf){let c=0xffffffff;for(const b of buf){c^=b;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0);}return (c^0xffffffff)>>>0;}
function pngChunk(type,bytes){const name=Buffer.from(type);const b=Buffer.alloc(12+bytes.length);b.writeUInt32BE(bytes.length,0);name.copy(b,4);bytes.copy(b,8);b.writeUInt32BE(crc32(Buffer.concat([name,bytes])),8+bytes.length);return b;}
function png(w,h,color){const header=Buffer.alloc(13);header.writeUInt32BE(w);header.writeUInt32BE(h,4);header[8]=8;header[9]=2;const raw=Buffer.alloc((w*3+1)*h);for(let y=0;y<h;y++)for(let x=0;x<w;x++){const c=color(x,y);for(let i=0;i<3;i++)raw[y*(w*3+1)+1+x*3+i]=c[i];}return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),pngChunk('IHDR',header),pngChunk('IDAT',deflateSync(raw)),pngChunk('IEND',Buffer.alloc(0))]);}
const albedo=png(32,32,(x,y)=>[(x+y)%8<4?82:104,128,63]);
const normal=png(4,4,()=>[128,128,255]);const metallicRoughness=png(4,4,()=>[255,191,0]);
for(const grid of [1,2,4,8,16]){
 const terrain={width:n,height:n,data:Float32Array.from({length:n*n},(_,i)=>.5+height(i%n/(n-1),Math.floor(i/n)/(n-1))/80),metadata:{}};
 const bytes=terrainGlb(terrain,{size:200,amplitude:1,collision:grid!==4,chunkGrid:grid,images:{albedo,normal,metallicRoughness}});
 writeFileSync(new URL('../fixtures/studio-'+grid+'.glb.bin',import.meta.url),bytes);
}
const fine=256;
const terrain={width:fine,height:fine,data:Float32Array.from({length:fine*fine},(_,i)=>.5+height(i%fine/(fine-1),Math.floor(i/fine)/(fine-1))/80),metadata:{}};
writeFileSync(new URL('../fixtures/river-glb.bin',import.meta.url),terrainGlb(terrain,{size:200,amplitude:1,collision:true,chunkGrid:8,images:{albedo,normal,metallicRoughness}}));
writeFileSync(new URL('../fixtures/glb-world.json',import.meta.url),JSON.stringify({format:'hannes-game-world',version:2,geometry:'glb',name:'Chunked GLB Valley',spawn:[.3,.5],spawn_yaw:-90,buildings:pad,bridges:[bridge]},null,2));
const slopeN=17;
writeFileSync(new URL('../fixtures/steep.glb.bin',import.meta.url),terrainGlb({width:slopeN,height:slopeN,data:Float32Array.from({length:slopeN*slopeN},(_,i)=>(i%slopeN)/(slopeN-1)),metadata:{}},{size:100,amplitude:5,chunkGrid:2}));
