const fs = require('node:fs');
const path = require('node:path');
let LuaFactory;
try { ({LuaFactory}=require('wasmoon')); }
catch { console.error('Run npm install --no-save wasmoon in the tests folder.'); process.exit(1); }
(async () => {
  const lua = await new LuaFactory().createEngine();
  const sourcePath=fs.existsSync(path.join(__dirname,'Dreamscape_Randomize.lua'))
    ? path.join(__dirname,'Dreamscape_Randomize.lua') : path.join(__dirname,'..','Dreamscape_Randomize.lua');
  const source = fs.readFileSync(sourcePath,'utf8');
  lua.global.set('SOURCE', source);
  await lua.doString('M = assert(load(SOURCE))()');
  const count = await lua.doString(fs.readFileSync(path.join(__dirname,'tests.lua'),'utf8'));
  let draws=[];
  lua.global.set('CAPTURE',(type,x,y,w,h,s,color)=>{
    if(type==='rect' && x===0 && y===0 && w>=300 && h>=300)draws=[];
    draws.push({type,x,y,w,h,s,color});
  });
  await lua.doString(fs.readFileSync(path.join(__dirname,'gui_test.lua'),'utf8'));
  fs.writeFileSync(path.join(__dirname,'test_result.json'), JSON.stringify({version:await lua.doString('return M.VERSION'),passed:count,gui:'Compact layout, embedded logo, inline input/commit/cancel/tab/validation, drag/fine drag/wheel, item replacement, track-name history, replay, persistence, auto-next and button states passed (mock host)',runtime:'Lua 5.4 / Wasmoon',date:new Date().toISOString()},null,2));
  fs.writeFileSync(path.join(__dirname,'gui_draws.json'),JSON.stringify(draws));
  lua.global.close();
})().catch(e => { console.error(e); process.exitCode=1; });
