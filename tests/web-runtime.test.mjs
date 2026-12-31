import test from 'node:test';
import assert from 'node:assert/strict';

test('Web Play bridge accepts only its same-origin parent and validates exact bounded payloads',async()=>{
  const {readFile}=await import('node:fs/promises');
  const {runInNewContext}=await import('node:vm');
  const script=await readFile(new URL('../web-runtime/studio-bridge.js',import.meta.url),'utf8');
  const origin='http://localhost:8000',protocol='hannes-web-play-v2';
  const sent=[],callbacks=[],listeners={},parent={postMessage:(message,target)=>sent.push({message,target})};
  const window={parent,addEventListener:(type,fn)=>listeners[type]=fn};
  runInNewContext(script,{window,location:{origin,search:'?embedded=1'},URLSearchParams,ArrayBuffer,Uint8Array,atob});
  assert.equal(window.hannesStudioEmbedded,true);
  window.hannesStudioRegister((id,bytes)=>callbacks.push([id,bytes]),id=>callbacks.push(['export',id]));
  assert.equal(sent[0].message.type,'ready');assert.equal(sent[0].target,origin);
  const send=(data,source=parent,from=origin)=>listeners.message({data:{protocol,...data},source,origin:from});
  const payload=new Uint8Array([80,75,3,4]).buffer;
  send({type:'world',id:'1',bytes:payload},{},origin);
  send({type:'world',id:'1',bytes:payload},parent,'https://different.example');
  send({type:'world',id:'1',bytes:payload,protocol:'wrong'});
  assert.equal(callbacks.length,0);
  send({type:'world',id:'bad',bytes:new ArrayBuffer(0)});
  assert.equal(sent.at(-1).message.ok,false);assert.equal(callbacks.length,0);
  send({type:'world',id:'1',bytes:payload});
  assert.deepEqual(callbacks[0],['1',new Uint8Array(payload)]);
  send({type:'world',id:'2',bytes:payload});send({type:'export',id:'busy'});
  assert.equal(callbacks.length,1);
  window.hannesStudioComplete('wrong',true,'wrong',64,10);assert.equal(sent.length,2);
  window.hannesStudioComplete('1',true,'Now playing',64,10);
  assert.equal(sent.at(-1).message.ok,true);assert.equal(sent.at(-1).message.chunks,64);assert.equal(sent.at(-1).message.warnings,0);
  send({type:'export',id:'x'},parent,'https://different.example');assert.equal(callbacks.length,1);
  send({type:'export',id:'x'});assert.deepEqual(callbacks.at(-1),['export','x']);
  assert.equal(window.hannesStudioExportBegin('wrong',4),false);
  assert.equal(window.hannesStudioExportBegin('x',256*1024*1024+1),false);
  assert.equal(window.hannesStudioExportBegin('x',4),true);
  assert.equal(window.hannesStudioExportChunk('x','UEsDBA=='),true);
  assert.equal(window.hannesStudioExportChunk('x','AA=='),false);
  window.hannesStudioExportEnd('x',true,'done');assert.equal(sent.at(-1).message.type,'export-result');assert.equal(sent.at(-1).message.ok,true);
  assert.deepEqual(new Uint8Array(sent.at(-1).message.bytes),new Uint8Array(payload));
  send({type:'export',id:'partial'});assert.equal(window.hannesStudioExportBegin('partial',5),true);
  assert.equal(window.hannesStudioExportChunk('partial','UEsDBA=='),true);
  window.hannesStudioExportEnd('partial',true,'done');assert.equal(sent.at(-1).message.ok,false);
  send({type:'world',id:'2',bytes:payload});assert.equal(callbacks.at(-1)[0],'2');
  window.hannesStudioComplete('2',true,'Now playing · Placement warnings: No level centre deck',64,10,1);
  assert.equal(sent.at(-1).message.warnings,1);assert.match(sent.at(-1).message.message,/No level centre deck/);
  const standalone={addEventListener:()=>assert.fail('standalone should not register a host receiver')};standalone.parent=standalone;
  runInNewContext(script,{window:standalone,location:{origin,search:''},URLSearchParams});
  assert.equal(standalone.hannesStudioEmbedded,false);
});

test('Saved Game World transport remains separate from Godot export and terrain import',async()=>{
  const {readFile}=await import('node:fs/promises');
  const {runInNewContext}=await import('node:vm');
  const script=await readFile(new URL('../web-runtime/studio-bridge.js',import.meta.url),'utf8');
  const origin='http://localhost:8000',protocol='hannes-web-play-v2';
  const sent=[],calls=[],listeners={},parent={postMessage:m=>sent.push(m)};
  const window={parent,addEventListener:(type,fn)=>listeners[type]=fn};
  runInNewContext(script,{window,location:{origin,search:'?embedded=1'},URLSearchParams,ArrayBuffer,Uint8Array,atob});
  window.hannesStudioRegister(()=>assert.fail('wrong terrain callback'),()=>assert.fail('wrong export callback'),id=>calls.push(['save',id]),(id,bytes)=>calls.push(['load',id,bytes]));
  const send=(data,source=parent,from=origin)=>listeners.message({data:{protocol,...data},source,origin:from});
  const payload=new Uint8Array([80,75,3,4]).buffer;
  send({type:'save-world',id:'unready'});assert.equal(sent.at(-1).ok,false);
  send({type:'saved-world',id:'bad',bytes:payload},{},origin);assert.equal(calls.length,0);
  send({type:'saved-world',id:'open',bytes:payload});assert.equal(calls[0][0],'load');assert.equal(calls[0][1],'open');
  send({type:'save-world',id:'busy'});assert.equal(calls.length,1);
  window.hannesStudioComplete('open',true,'Loaded',8,20);assert.equal(sent.at(-1).type,'result');
  send({type:'save-world',id:'save'});assert.deepEqual(calls.at(-1),['save','save']);
  assert.equal(window.hannesStudioExportBegin('save',200*1024*1024+1),false);
  assert.equal(window.hannesStudioExportBegin('save',4),true);
  assert.equal(window.hannesStudioExportChunk('save','UEsDBA=='),true);
  window.hannesStudioExportEnd('save',true,'Saved');assert.equal(sent.at(-1).type,'save-world-result');assert.equal(sent.at(-1).ok,true);
  assert.deepEqual(new Uint8Array(sent.at(-1).bytes),new Uint8Array(payload));
});

test('Game supplies a real Godot WebAssembly runtime with matching archive sizes and license notices',async()=>{
  const {readFile}=await import('node:fs/promises');
  const load=name=>readFile(new URL('../web-runtime/'+name,import.meta.url));
  const html=await load('index.html'),wasm=await load('index.wasm'),pck=await load('index.pck');
  const config=JSON.parse(html.toString().match(/const GODOT_CONFIG = (\{[^\n]+\});/)[1]);
  assert.equal(config.fileSizes['index.wasm'],wasm.length);assert.equal(config.fileSizes['index.pck'],pck.length);
  assert.equal(wasm.subarray(0,4).toString('hex'),'0061736d');assert.ok(WebAssembly.validate(wasm));
  assert.equal(pck.subarray(0,4).toString(),'GDPC');
  assert.match(html.toString(),/studio-bridge\.js/);
  assert.match((await load('licenses/GODOT-LICENSE.txt')).toString(),/Permission is hereby granted/);
  assert.ok((await load('licenses/GODOT-COPYRIGHT.txt')).length>10000);
});

test('Game manifest and source bridge match the independently built runtime',async()=>{
  const {readFile}=await import('node:fs/promises');
  const read=name=>readFile(new URL('../'+name,import.meta.url),'utf8');
  const manifest=JSON.parse(await read('web-runtime/runtime.json'));
  const version=(await read('project.godot')).match(/^config\/version="([^"]+)"$/m)[1];
  assert.deepEqual(manifest,{id:'hannes-game',version,protocol:'hannes-web-play-v2',worldFormat:2,entry:'index.html',features:['asset-placement-v1','asset-anchors-v1','game-asset-library-v1','world-edit-v1','vegetation-mix-v1','custom-glb-assets-v1','custom-building-models-v1','custom-bridge-models-v1','terrain-grass-chunks-v1','terrain-vegetation-chunks-v1','survival-horror-v1','asset-packs-v1','asset-pack-studio-v1','action-fps-v1','survival-v1','exploration-v1','signal-ridge-v1','signal-ridge-shuttle-v1','game-mode-studio-v1','studio-navigation-v1','environment-studio-v1','mode-atmospheres-v1','audio-studio-v1','spatial-water-audio-v1','footsteps-v1','event-audio-v1','sound-library-v1','vegetation-grounding-v1','auto-performance-v1','world-size-v1','world-height-v1','area-vegetation-v1','dynamic-chase-navigation-v1','saved-world-v1','terrain-chunk-textures-v1','graphics-settings-v1','portable-project-validation-v1','editor-session-v1']});
  assert.ok((await read('project.godot')).includes('config/version="'+manifest.version+'"'));
  assert.equal(await read('web-runtime/studio-bridge.js'),await read('web/studio-bridge.js'));
});

test('Asset pack chooser opens only on request, sends bounded local bytes and handles cancellation',async()=>{
  const {runInNewContext}=await import('node:vm');
  const {readFile}=await import('node:fs/promises');
  const script=await readFile(new URL('../web/studio-bridge.js',import.meta.url),'utf8');
  let input;
  const window={};window.parent=window;
  const document={
    body:{append:node=>{input=node;}},
    createElement:()=>({
      listeners:{}, addEventListener(name,fn){this.listeners[name]=fn;},
      click(){this.clicked=true;},remove(){this.removed=true;}
    })
  };
  runInNewContext(script,{window,document,location:{origin:'http://localhost',search:''},URLSearchParams});
  assert.equal(input,undefined);
  const responses=[];
  const callback=(ok,data)=>responses.push({ok,data});
  window.hannesPickAssetPack(callback);
  assert.equal(input.accept,'.hannespack');assert.equal(input.clicked,true);
  const first=input;
  window.hannesPickAssetPack(callback);
  assert.equal(first,input);assert.equal(responses.at(-1).ok,false);
  input.files=[{size:3,arrayBuffer:async()=>new Uint8Array([1,2,3]).buffer}];
  await input.listeners.change();
  assert.equal(responses.at(-1).ok,true);assert.deepEqual(Array.from(responses.at(-1).data),[1,2,3]);
  assert.equal(input.removed,true);
  window.hannesPickAssetPack(callback);
  input.files=[{size:12*1024*1024+1,arrayBuffer:()=>assert.fail('oversize file read')}];
  await input.listeners.change();
  assert.equal(responses.at(-1).ok,false);
  window.hannesPickAssetPack(callback);
  input.files=[{name:'custom.GLB',size:3,arrayBuffer:()=>assert.fail('wrong format read')}];
  await input.listeners.change();
  assert.equal(responses.at(-1).ok,false);assert.match(responses.at(-1).data,/Create pack/);
  window.hannesPickAssetPack(callback);input.listeners.cancel();
  assert.equal(responses.at(-1).ok,false);
});

test('Pack Studio multi-GLB chooser reads local files sequentially and enforces limits',async()=>{
  const {runInNewContext}=await import('node:vm');
  const {readFile}=await import('node:fs/promises');
  const script=await readFile(new URL('../web/studio-bridge.js',import.meta.url),'utf8');
  let input;
  const window={};window.parent=window;
  const document={
    body:{append:node=>{input=node;}},
    createElement:()=>({
      listeners:{}, addEventListener(name,fn){this.listeners[name]=fn;},
      click(){this.clicked=true;},remove(){this.removed=true;}
    })
  };
  runInNewContext(script,{window,document,location:{origin:'http://localhost',search:''},URLSearchParams});
  assert.equal(input,undefined);
  const responses=[];
  const cb=(type,name,bytes)=>responses.push({type,name,bytes});
  window.hannesPickPackModels(cb);
  assert.equal(input.accept,'.glb');assert.equal(input.multiple,true);assert.equal(input.clicked,true);
  input.files=[
    {name:'a.glb',size:3,arrayBuffer:async()=>new Uint8Array([1,2,3]).buffer},
    {name:'b.glb',size:2,arrayBuffer:async()=>new Uint8Array([4,5]).buffer},
    {name:'bad.fbx',size:1,arrayBuffer:()=>assert.fail('wrong extension read')}
  ];
  await input.listeners.change();
  assert.deepEqual(responses.map(r=>r.type),['file','file','error','done']);
  assert.deepEqual(Array.from(responses[0].bytes),[1,2,3]);
  assert.deepEqual(Array.from(responses[1].bytes),[4,5]);
  assert.equal(input.removed,true);
  responses.length=0;
  window.hannesPickPackModels(cb);
  input.files=[{name:'large.glb',size:9*1024*1024,arrayBuffer:()=>assert.fail('oversize file read')}];
  await input.listeners.change();
  assert.deepEqual(responses.map(r=>r.type),['error','done']);
  responses.length=0;
  window.hannesPickPackModels(cb);
  input.files=Array.from({length:128},()=>({name:'a.glb',size:1,arrayBuffer:async()=>new Uint8Array([5]).buffer}));
  await input.listeners.change();
  assert.deepEqual(responses.map(r=>r.type),[...Array(128).fill('file'),'done']);
  responses.length=0;
  window.hannesPickPackModels(cb);
  input.files=Array.from({length:129},()=>({name:'a.glb',size:1,arrayBuffer:()=>assert.fail('excessive file count read')}));
  await input.listeners.change();
  assert.deepEqual(responses.map(r=>r.type),['error','done']);
  responses.length=0;
  window.hannesPickPackModels(cb,true);
  assert.equal(input.multiple,false);
  input.files=[{name:'a.glb'},{name:'b.glb'}];
  await input.listeners.change();
  assert.deepEqual(responses.map(r=>r.type),['error','done']);
  responses.length=0;
  window.hannesPickPackModels(cb);input.listeners.cancel();
  assert.deepEqual(responses.map(r=>r.type),['error','done']);
});

test('Sound Library WAV picker is local, bounded, and shares the picker lock',async()=>{
  const {runInNewContext}=await import('node:vm');
  const {readFile}=await import('node:fs/promises');
  const script=await readFile(new URL('../web/studio-bridge.js',import.meta.url),'utf8');
  let input;
  const window={};window.parent=window;
  const document={body:{append:node=>{input=node;}},createElement:()=>({
    listeners:{},addEventListener(name,fn){this.listeners[name]=fn;},
    click(){this.clicked=true;},remove(){this.removed=true;}
  })};
  runInNewContext(script,{window,document,location:{origin:'http://localhost',search:''},URLSearchParams});
  assert.equal(input,undefined);
  const responses=[];
  const cb=(ok,name,bytes)=>responses.push({ok,name,bytes});
  window.hannesPickSound(cb);
  assert.equal(input.accept,'.wav,audio/wav');assert.equal(input.clicked,true);
  window.hannesPickSound(cb);
  assert.equal(responses.at(-1).ok,false);
  input.files=[{name:'custom.WAV',size:3,arrayBuffer:async()=>new Uint8Array([1,2,3]).buffer}];
  await input.listeners.change();
  assert.equal(responses.at(-1).ok,true);assert.equal(responses.at(-1).name,'custom.WAV');
  assert.deepEqual(Array.from(responses.at(-1).bytes),[1,2,3]);assert.equal(input.removed,true);
  for(const file of [{name:'x.mp3',size:3},{name:'x.wav',size:0},{name:'x.wav',size:6*1024*1024+1}]){
    window.hannesPickSound(cb);
    input.files=[{...file,arrayBuffer:()=>assert.fail('invalid file read')}];
    await input.listeners.change();assert.equal(responses.at(-1).ok,false);assert.equal(input.removed,true);
  }
  window.hannesPickSound(cb);
  input.files=[{name:'x.wav',size:5,arrayBuffer:async()=>new Uint8Array([1,2,3]).buffer}];
  await input.listeners.change();assert.equal(responses.at(-1).ok,false);
  window.hannesPickSound(cb);input.listeners.cancel();assert.equal(responses.at(-1).ok,false);
  window.hannesPickPackModels(()=>{});
  window.hannesPickSound(cb);assert.equal(responses.at(-1).ok,false);input.listeners.cancel();
  window.hannesPickSound(cb);assert.equal(input.clicked,true);input.listeners.cancel();
});

test('Editor session only answers its parent after a committed import and identifies downloads',async()=>{
  const {readFile}=await import('node:fs/promises');
  const {runInNewContext}=await import('node:vm');
  const script=await readFile(new URL('../web-runtime/studio-bridge.js',import.meta.url),'utf8');
  const origin='http://localhost:8000',protocol='hannes-web-play-v2';
  const sent=[],listeners={},parent={postMessage:m=>sent.push(m)};
  const window={parent,addEventListener:(type,fn)=>listeners[type]=fn};
  runInNewContext(script,{window,location:{origin,search:'?embedded=1'},URLSearchParams,ArrayBuffer,Uint8Array,atob});
  const send=(data,source=parent,from=origin)=>listeners.message({data:{protocol,...data},source,origin:from});
  const revision='c'.repeat(64);
  const read=id=>window.hannesStudioState(id,true,true,false,revision,'World');
  const query={type:'session-request',id:'check-1'};
  window.hannesStudioRegister(()=>{},()=>{},()=>{},()=>{},read);
  send(query);assert.equal(sent.length,1);
  send({type:'world',id:'1',bytes:new Uint8Array([80,75,3,4]).buffer});
  const dimensions='100 × 100 m · 34.42 m relief · 64 chunks',source='f'.repeat(64);
  window.hannesStudioState('',false,false,false,revision,'World',dimensions,source);
  window.hannesStudioComplete('1',true,'Ready',64,10);
  assert.equal(sent.at(-1).session.dimensions,dimensions);
  assert.equal(sent.at(-1).session.source,source);
  assert.equal(sent.at(-1).session.revision,revision);
  send(query,{});send(query,parent,'https://foreign.example');send({...query,id:''});
  assert.equal(sent.length,2);
  send(query);assert.equal(sent.at(-1).id,query.id);assert.equal(sent.at(-1).session.draft,true);
  window.hannesStudioState('',false,false,false,revision,'World');
  assert.equal(sent.at(-1).session.editor,false);
  send({type:'save-world',id:'save-2'});send(query);assert.equal(sent.length,4);
  window.hannesStudioExportBegin('save-2',4);
  window.hannesStudioExportChunk('save-2','UEsDBA==');
  window.hannesStudioExportEnd('save-2',true,'Ready');
  assert.equal(sent.at(-1).revision,revision);
});
