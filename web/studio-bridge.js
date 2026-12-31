// R9.1: same-origin Studio host owns every action. Godot only plays and
// serializes worlds; no credentials, file pickers, or game-side menus.
(() => {
  'use strict';
  const protocol = 'hannes-web-play-v2';
  const maxBytes = 128 * 1024 * 1024;
  const maxSavedBytes = 200 * 1024 * 1024;
  const maxProjectBytes = 256 * 1024 * 1024;
  const maxChunk = 256 * 1024;
  const embedded = window.parent !== window && new URLSearchParams(location.search).get('embedded') === '1';
  window.hannesStudioEmbedded = embedded;
  // Explicit local file picker, invoked only from the Game asset editor.
  let packPickerOpen = false;
  window.hannesPickAssetPack = callback => {
    if (packPickerOpen) return callback(false, 'A file picker is already open.');
    packPickerOpen = true;
    const input = document.createElement('input');
    input.type = 'file'; input.accept = '.hannespack'; input.hidden = true;
    document.body.append(input);
    let done = false;
    const finish = (ok, data) => {
      if (done) return;
      done = true; input.remove(); packPickerOpen = false;
      callback(ok, data);
    };
    input.addEventListener('cancel', () => finish(false, 'Pack import cancelled.'), {once:true});
    input.addEventListener('change', async () => {
      const file = input.files?.[0];
      if (!file) return finish(false, 'Pack import cancelled.');
      if (/\.glb$/i.test(file.name || '')) return finish(false, 'Use Create pack… to add .glb models.');
      if (file.size > 12 * 1024 * 1024) return finish(false, 'Pack exceeds 12 MiB.');
      try { finish(true, new Uint8Array(await file.arrayBuffer())); }
      catch { finish(false, 'Could not read pack.'); }
    }, {once:true});
    try { input.click(); } catch { finish(false, 'File picker unavailable.'); }
  };
  // Model import in Asset Pack Studio. Files are read locally, one at a time.
  window.hannesPickPackModels = (callback, single = false) => {
    if (packPickerOpen) {
      callback('error', 'A file picker is already open.', null);
      callback('done', '', null);
      return;
    }
    packPickerOpen = true;
    const input = document.createElement('input');
    input.type = 'file'; input.accept = '.glb'; input.multiple = !single; input.hidden = true;
    document.body.append(input);
    let done = false;
    const finish = message => {
      if (done) return;
      done = true; input.remove(); packPickerOpen = false;
      if (message) callback('error', message, null);
      callback('done', '', null);
    };
    input.addEventListener('cancel', () => finish('Model import cancelled.'), {once:true});
    input.addEventListener('change', async () => {
      const files = Array.from(input.files || []);
      if (!files.length) return finish('Model import cancelled.');
      if (single && files.length !== 1) return finish('Choose one replacement GLB.');
      if (files.length > 128) return finish('Choose at most 128 models.');
      if (files.reduce((sum, file) => sum + file.size, 0) > 8 * 1024 * 1024) return finish('Selected files exceed the 8 MiB model budget.');
      try {
        for (const file of files) {
          if (!file.name.toLowerCase().endsWith('.glb') || !file.size || file.size > 4 * 1024 * 1024) {
            callback('error', String(file.name).slice(0,120) + ': choose a GLB up to 4 MiB.', null);
            continue;
          }
          try { callback('file', String(file.name).slice(0,255), new Uint8Array(await file.arrayBuffer())); }
          catch { callback('error', 'Could not read ' + String(file.name).slice(0,120), null); }
        }
        finish('');
      } catch { finish('Model import failed.'); }
    }, {once:true});
    try { input.click(); } catch { finish('File picker unavailable.'); }
  };
  // Audio Studio: one local, bounded WAV file. No network or host messages.
  window.hannesPickSound = callback => {
    if (packPickerOpen) {
      callback(false, 'A file picker is already open.', null);
      return;
    }
    packPickerOpen = true;
    const input = document.createElement('input');
    input.type = 'file'; input.accept = '.wav,audio/wav'; input.hidden = true;
    document.body.append(input);
    let done = false;
    const finish = (ok, name, bytes = null) => {
      if (done) return;
      done = true; input.remove(); packPickerOpen = false;
      callback(ok, name, bytes);
    };
    input.addEventListener('cancel', () => finish(false, 'Sound import cancelled.'), {once:true});
    input.addEventListener('change', async () => {
      const file = input.files?.[0];
      if (!file) return finish(false, 'Sound import cancelled.');
      const name = String(file.name);
      if (!name.toLowerCase().endsWith('.wav') || !file.size || file.size > 6 * 1024 * 1024)
        return finish(false, 'Choose a WAV up to 6 MiB.');
      try {
        const bytes = new Uint8Array(await file.arrayBuffer());
        if (!bytes.length || bytes.length > 6 * 1024 * 1024 || bytes.length !== file.size)
          return finish(false, 'Invalid WAV file size.');
        finish(true, name.slice(0,255), bytes);
      } catch { finish(false, 'Could not read sound.'); }
    }, {once:true});
    try { input.click(); } catch { finish(false, 'File picker unavailable.'); }
  };
  if (!embedded) return;
  let receive, exportProject, saveWorld, loadWorld, readState, session=null, active = null, committed = false, output = null, offset = 0;
  const send = (type, fields = {}, transfer = []) => window.parent.postMessage({protocol,type,...fields}, location.origin,transfer);
  // Only portable state identifiers cross the boundary. All filenames and
  // dialog text are rendered by Studio. Older hosts ignore session messages.
  window.hannesStudioState = (id,editor,draft,busy,revision,name,dimensions,source) => {
    if(typeof revision!=='string'||!/^[a-f0-9]{64}$/.test(revision)||typeof name!=='string')return;
    session={editor:!!editor,draft:!!draft,busy:!!busy,revision,name:name.slice(0,80)};
    if(typeof dimensions==='string' && dimensions.length<=96)session.dimensions=dimensions;
    if(typeof source==='string' && /^[a-f0-9]{64}$/.test(source))session.source=source;
    if(committed&&!active)send('session',{id,session});
  };
  window.hannesStudioRegister = (callback, exportCallback, saveCallback, loadCallback, stateCallback) => {
    readState=stateCallback;
    receive = callback;exportProject = exportCallback;saveWorld=saveCallback;loadWorld=loadCallback;send('ready');
  };
  window.hannesStudioComplete = (id, ok, message, chunks, trees, warnings = 0) => {
    if (active?.id !== id || !['world','saved-world'].includes(active.type)) return;
    active = null;committed ||= !!ok;
    send('result', {id, session, ok: !!ok, message: String(message).slice(0,2000), chunks, trees, warnings: Number.isSafeInteger(warnings) && warnings > 0 ? warnings : 0});
  };
  window.hannesStudioExportBegin = (id, size) => {
    if (active?.id !== id || !['export','save-world'].includes(active.type) || output || !Number.isSafeInteger(size) || size <= 0 || size > (active.type==='save-world'?maxSavedBytes:maxProjectBytes)) return false;
    try { output = new Uint8Array(size);offset = 0;return true; } catch { return false; }
  };
  window.hannesStudioExportChunk = (id, encoded) => {
    if (active?.id !== id || !['export','save-world'].includes(active.type) || !output || typeof encoded !== 'string' || encoded.length > Math.ceil(maxChunk/3)*4) return false;
    try {
      const decoded = atob(encoded);
      if (!decoded.length || decoded.length > maxChunk || offset + decoded.length > output.length) return false;
      for(let i=0;i<decoded.length;i++)output[offset+i]=decoded.charCodeAt(i);
      offset += decoded.length;return true;
    } catch {return false;}
  };
  window.hannesStudioExportEnd = (id, ok, message) => {
    if (active?.id !== id || !['export','save-world'].includes(active.type)) return;
    const type=active.type==='save-world'?'save-world-result':'export-result';
    const bytes=output?.buffer;
    const complete=!!ok && !!output && offset===output.length && output.length>=4 && output[0]===80 && output[1]===75 && output[2]===3 && output[3]===4;
    active=null;output=null;offset=0;
    if(complete)send(type,{id,ok:true,bytes,revision:session?.revision},[bytes]);
    else send(type,{id,ok:false,message:ok?'Incomplete or invalid project ZIP.':String(message).slice(0,2000)});
  };
  window.addEventListener('message', event => {
    if (event.source !== window.parent || event.origin !== location.origin) return;
    const m = event.data;
    if (!m || m.protocol !== protocol || typeof m.id !== 'string' || !m.id.length || m.id.length > 64 || active !== null) return;
    if (m.type === 'session-request') {
      if(committed && typeof readState==='function')readState(m.id);
      return;
    }
    if (m.type === 'export' || m.type === 'save-world') {
      const callback=m.type==='save-world'?saveWorld:exportProject;
      if(!committed||!callback){send(m.type+'-result',{id:m.id,ok:false,message:'No finished world.'});return;}
      active={id:m.id,type:m.type};
      try{callback(m.id);}catch(error){window.hannesStudioExportEnd(m.id,false,String(error));}
      return;
    }
    if (!['world','saved-world'].includes(m.type)) return;
    const callback=m.type==='saved-world'?loadWorld:receive;
    const limit=m.type==='saved-world'?maxSavedBytes:maxBytes;
    if (!callback || !(m.bytes instanceof ArrayBuffer) || !m.bytes.byteLength || m.bytes.byteLength > limit) {
      send('result', {id:m.id, ok:false, message:m.type==='world'?'World ZIP is empty or exceeds 128 MiB.':'Saved world file is unsupported, empty or exceeds 200 MiB.'});return;
    }
    active = {id:m.id,type:m.type};
    try { callback(m.id, new Uint8Array(m.bytes)); }
    catch (error) { window.hannesStudioComplete(m.id, false, 'Game could not accept world: ' + String(error)); }
  });
})();
