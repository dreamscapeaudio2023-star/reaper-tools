local count=0
local function test(name,fn) fn(); count=count+1; print('PASS '..name) end
local function near(a,b,e) assert(math.abs(a-b)<(e or 1e-8),tostring(a)..' ~= '..tostring(b)) end
local map={to_qn=function(t)return t*2 end,to_time=function(q)return q/2 end}
local function config(values) local c=M.defaults(); for k,v in pairs(values or {}) do c[k]=v end; return c end
local function gen(c,a,b,mp) local p,e=M.generate(c,a or 0,b or 10,mp or map); assert(p,e); return p end

test('History keeps the latest ten distinct patterns with independent settings',function()
  local history={};local c=config{}
  for i=1,12 do c.seed=i;M.history_push(history,c,i,1000+i) end
  c.seed=99;assert(#history==10 and history[1].cfg.seed==12 and history[10].cfg.seed==3)
  local recall=history[4].cfg
  M.history_push(history,recall,13,1013)
  assert(#history==10 and history[1].cfg.seed==9 and history[2].cfg.seed==12)
  recall.hold=99;assert(history[1].cfg.hold==35)
end)

test('History round-trip preserves every setting and reproduces the original points',function()
  local c=config{shape=3,timing=2,qn=2/3,bpm=98.5,ms=823.75,hold=42.3,jitter=17,low=13,high=72,seed=153920}
  local history={};local original=M.history_push(history,c,26,1795330000)
  local restored=M.history_decode(M.history_encode(original))
  assert(restored and restored.id==26 and restored.created==1795330000 and M.same_pattern(c,restored.cfg))
  local a,b=gen(c,2,10),gen(restored.cfg,2,10)
  assert(#a==#b)
  for i,p in ipairs(a) do near(p.t,b[i].t);near(p.v,b[i].v);assert(p.shape==b[i].shape) end
end)

test('Malformed or obsolete history records are ignored safely',function()
  assert(not M.history_decode(''))
  assert(not M.history_decode('os.execute("anything")'))
  local s=M.history_encode{cfg=config{},id=1,created=1000}
  assert(not M.history_decode('9'..s:sub(2)))
  assert(not M.history_decode(s..'|extra'))
  assert(not M.history_decode(s:gsub('|147291|','|0|')))
  assert(not M.history_decode(s:gsub('^2|1|','2|nan|')))
end)

test('History preserves UTF-8 track names and reads pre-track-name records',function()
  local h={};local name='Object | 醫뚯륫 / 遙섅걬'
  local r=M.history_push(h,config{},4,1000,name)
  local encoded=M.history_encode(r);local restored=M.history_decode(encoded)
  assert(restored.trackname==name and M.same_pattern(r.cfg,restored.cfg))
  local legacy=encoded:gsub('^2|','1|'):gsub('|[^|]*$','')
  local old=M.history_decode(legacy)
  assert(old and old.trackname=='Previous pattern' and M.same_pattern(old.cfg,r.cfg))
end)

test('Inline editing supports selection, replacement, cursor movement and deletion',function()
  local e={text='1000',cursor=4,anchor=0}
  M.edit_key(e,string.byte('5'));assert(e.text=='5' and e.cursor==1)
  M.edit_key(e,string.byte('0'));M.edit_key(e,string.byte('0'));assert(e.text=='500')
  M.edit_key(e,0x6c656674);M.edit_key(e,8);assert(e.text=='50' and e.cursor==1)
  M.edit_key(e,0x64656c);assert(e.text=='5')
  M.edit_key(e,1);M.edit_key(e,string.byte('2'));M.edit_key(e,string.byte('.'));M.edit_key(e,string.byte('5'))
  M.edit_key(e,0x686f6d65);M.edit_key(e,0x72676874,true);M.edit_key(e,string.byte('7'));assert(e.text=='7.5')
  assert(M.edit_key(e,13)=='commit' and M.edit_key(e,27)=='cancel' and M.edit_key(e,9)=='tab')
end)

test('Inline values are validated without clamping or losing the previous settings',function()
  local c=config{}
  for _,value in ipairs({'','.', '1e999','-1','100001'}) do assert(not M.input_value(c,'ms',value)) end
  assert(not M.input_value(c,'seed','1.5'));assert(not M.input_value(c,'low','99'))
  local next_cfg=M.input_value(c,'ms','100000');assert(next_cfg and next_cfg.ms==100000 and c.ms==1000)
  assert(M.input_value(c,'bpm','97.5').bpm==97.5)
  assert(M.input_value(c,'ms','1').ms==1)
end)
test('Step values hold at exact intervals',function()
  local p=gen(config{timing=3,ms=1000},2,6)
  assert(#p==5); for i,v in ipairs(p) do near(v.t,i+1); assert(v.shape==1) end
  near(p[#p].v,p[#p-1].v); near(M.sample(p,2.999),p[1].v)
end)
test('Linear dwell and transition match the requested ratio',function()
  local p=gen(config{shape=2,timing=3,ms=1000,hold=40},0,2)
  near(p[2].t,0.4); near(p[1].v,p[2].v); near(p[3].t,1)
  near(M.sample(p,0.7),(p[2].v+p[3].v)/2)
end)
test('Smooth path is bounded and slower near endpoints',function()
  local p=gen(config{shape=3,timing=3,ms=1000,hold=0},0,1)
  assert(#p==17); local a,b=p[1].v,p[#p].v
  near(p[9].v,(a+b)/2)
  assert(math.abs(p[2].v-a)<math.abs(p[9].v-p[8].v))
  for _,v in ipairs(p) do assert(v.v>=math.min(a,b)-1e-12 and v.v<=math.max(a,b)+1e-12) end
end)
test('Custom BPM and note lengths',function()
  local p=gen(config{timing=2,bpm=120,qn=0.5},0,1); assert(#p==5); near(p[2].t,0.25)
end)
test('Project BPM follows a tempo change',function()
  local tempo={to_qn=function(t)return t<=2 and t*2 or 4+(t-2) end,
    to_time=function(q)return q<=4 and q/2 or 2+(q-4) end}
  local p=gen(config{timing=1,qn=1},0,4,tempo)
  assert(#p==7); near(p[5].t,2); near(p[6].t,3); near(p[7].t,4)
end)
test('Project BPM follows a continuous tempo ramp',function()
  local ramp={to_qn=function(t)return t+t*t/2 end,to_time=function(q)return -1+math.sqrt(1+2*q) end}
  local p=gen(config{timing=1,qn=1},0,3,ramp)
  for i=1,#p-1 do near(ramp.to_qn(p[i].t),i-1) end
end)
test('Milliseconds support both extremes',function()
  local p=gen(config{timing=3,ms=1},0,0.01); assert(#p==11)
  local q=gen(config{timing=3,ms=100000},0,250); assert(#q==4); near(q[3].t,200); near(q[4].t,250)
end)
test('Random variation stays within its interval bounds',function()
  local p=gen(config{timing=3,ms=1000,jitter=30},0,100)
  local seen=false
  for i=2,#p-1 do local d=p[i].t-p[i-1].t; assert(d>=0.7 and d<=1.3); if math.abs(d-1)>0.01 then seen=true end end
  assert(seen)
end)
test('Same seed reproduces, new seed changes',function()
  local a=gen(config{seed=1234}); local b=gen(config{seed=1234}); local c=gen(config{seed=5678})
  for i,v in ipairs(a) do near(v.v,b[i].v); near(v.t,b[i].t) end
  assert(math.abs(a[1].v-c[1].v)>1e-6)
end)
test('Value range is honored with and without movement',function()
  for shape=1,3 do
    local p=gen(config{shape=shape,low=42,high=43,jitter=50})
    for _,v in ipairs(p) do assert(v.v>=0.42 and v.v<=0.43) end
    local q=gen(config{shape=shape,low=57,high=57}); for _,v in ipairs(q) do near(v.v,0.57) end
  end
end)
test('100 percent hold has step behavior',function()
  local p=gen(config{shape=3,hold=100,timing=3,ms=1000},0,2)
  assert(#p==3); assert(p[1].shape==1)
end)
test('Partial final cycle is interpolated, not stretched',function()
  local p=gen(config{shape=2,hold=0,timing=3,ms=1000},0,0.5)
  local q=gen(config{shape=2,hold=0,timing=3,ms=1000},0,1)
  near(p[#p].v,(q[1].v+q[2].v)/2); near(p[#p].t,0.5)
end)
test('Media extent excludes empty items and includes muted media',function()
  local a,b=M.media_range{{pos=5,len=8,has_take=true},{pos=10,len=7,has_take=true},{pos=50,len=5,has_take=false}}
  assert(a==0 and b==17); assert(not M.media_range{})
end)
test('Invalid and huge requests fail before writes',function()
  assert(not M.generate(config{ms=0},0,1,map)); assert(not M.generate(config{low=99,high=2},0,1,map))
  assert(not M.generate(config{},1,1,map)); assert(not M.generate(config{seed=0/0},0,1,map))
  local p,e=M.generate(config{timing=3,ms=1},0,1000,map); assert(not p and e:match('Too many'))
end)
test('Mixed settings always produce ordered finite bounded points',function()
  for seed=1,70 do for shape=1,3 do
    local p=gen(config{seed=seed,shape=shape,timing=3,ms=97+seed,hold=seed,jitter=seed%50},12.345,14.678)
    near(p[1].t,12.345); near(p[#p].t,14.678)
    for i,v in ipairs(p) do assert(v.v==v.v and v.v>=0.1-1e-12 and v.v<=0.9+1e-12); if i>1 then assert(v.t>p[i-1].t) end end
  end end
end)

local function deepcopy(t) local n={}; for k,v in pairs(t) do n[k]=type(v)=='table' and deepcopy(v) or v end; return n end
local pts,snapshot,refresh,undos,fail_insert,recording,items,selection,tag,undo_snapshot,mock_version
MOCK_PROJECT_REVISION=0
local function existing_item(pos,len)
  return {D_POSITION=pos,D_LENGTH=len,D_STARTOFFS=0,D_PLAYRATE=1,D_BASELINE=0.5,
    D_AMPLITUDE=1,D_LOOPSRC=1,D_UISEL=0,D_POOL_ID=100,points={{t=pos,v=0.2,shape=0}}}
end
local function reset()
  pts={{t=-1,v=0.1,shape=0},{t=0,v=0.3,shape=0},{t=1,v=0.7,shape=0},{t=2,v=0.2,shape=2},{t=3,v=0.5,shape=0}}
  refresh=0; undos=0; fail_insert=false; recording=0; items={}; selection={0,2}; tag='PANENV2'
  mock_version='7.86/x64';chunk_skew=nil
end
local function item_points(index)
  assert(index>=0,'Randomize must never write directly to the underlying envelope')
  return assert(items[(index&0x0fffffff)+1]).points
end
local function mock_undo()
  assert(undo_snapshot)
  pts=deepcopy(undo_snapshot.pts);items=deepcopy(undo_snapshot.items)
  MOCK_PROJECT_REVISION=MOCK_PROJECT_REVISION+1
end
RANDOMIZE_MOCK_UNDO=mock_undo
RANDOMIZE_MOCK_ITEMS=function()return items end
chunk_states={}
reaper={
  GetAppVersion=function()return mock_version end,
  ValidatePtr2=function()return true end,GetPlayStateEx=function()return recording end,
  -- The chunk lists automation items as POOLEDENVINST lines in index order,
  -- like REAPER. Setting a chunk with item lines removed deletes those items.
  GetEnvelopeStateChunk=function()
    local lines={'<'..tag}
    for _,it in ipairs(items) do
      lines[#lines+1]=('POOLEDENVINST %d %.14f %.14f 0 1 0 0 0 0'):format(it.D_POOL_ID,it.D_POSITION+(chunk_skew or 0),it.D_LENGTH)
    end
    for _,pt in ipairs(pts) do lines[#lines+1]=('PT %.14f %.14f %d'):format(pt.t,pt.v,pt.shape) end
    lines[#lines+1]='>'
    local text=table.concat(lines,'\n')
    chunk_states[text]={pts=deepcopy(pts),items=deepcopy(items)}
    return true,text
  end,
  SetEnvelopeStateChunk=function(_,text)
    local state=chunk_states[text]
    if state then pts=deepcopy(state.pts);items=deepcopy(state.items);return true end
    local keep={}
    for pos,len in text:gmatch('POOLEDENVINST %d+ (%S+) (%S+)') do keep[#keep+1]={tonumber(pos),tonumber(len)} end
    local kept,k={},1
    for _,it in ipairs(items) do
      local w=keep[k]
      if w and math.abs(w[1]-it.D_POSITION)<1e-9 and math.abs(w[2]-it.D_LENGTH)<1e-9 then kept[#kept+1]=it;k=k+1 end
    end
    assert(k==#keep+1,'Mock: chunk item lines do not match the items')
    items=kept;return true
  end,
  -- Deliberately nonlinear: a linear mock would hide amplitude/display bugs.
  ScaleToEnvelopeMode=function(mode,v)return mode==1 and math.sqrt(v)*100 or v end,
  get_config_var_string=function()return true,'0'end,
  CountEnvelopePointsEx=function(_,index)return #item_points(index)end,
  DeleteEnvelopePointEx=function(_,index,i)
    local modern=mock_version=='7.46/x64' or mock_version=='7.86/x64'
    assert(((index&0x10000000)~=0)==modern,'Incorrect full-source deletion mode for REAPER version')
    table.remove(item_points(index),i+1);return true
  end,
  InsertEnvelopePointEx=function(_,index,t,v,shape,tension,selected)
    if fail_insert then return false end
    local p=item_points(index);p[#p+1]={t=t,v=v,shape=shape,tension=tension,selected=selected};return true
  end,
  Envelope_SortPointsEx=function(_,index)table.sort(item_points(index),function(a,b)return a.t<b.t end);return true end,
  InsertAutomationItem=function(_,pool,pos,len)
    assert(pool==-1,'Each generation must allocate a new independent source')
    local item=existing_item(pos,len);item.points={};item.D_POOL_ID=101+#items
    for i=#pts,1,-1 do if pts[i].t>=pos and pts[i].t<=pos+len then
      table.insert(item.points,1,table.remove(pts,i))
    end end
    items[#items+1]=item;table.sort(items,function(a,b)return a.D_POSITION<b.D_POSITION end)
    for i,v in ipairs(items)do if v==item then return i-1 end end
  end,
  Undo_BeginBlock2=function()undos=undos+1;undo_snapshot={pts=deepcopy(pts),items=deepcopy(items)}end,
  Undo_EndBlock2=function()undos=undos+1;MOCK_PROJECT_REVISION=MOCK_PROJECT_REVISION+1 end,
  PreventUIRefresh=function(n)refresh=refresh+n end,UpdateArrange=function()end,
  GetSelectedEnvelope=function()return 'env'end,Envelope_GetParentTake=function()return nil end,
  Envelope_GetParentTrack=function()return 'track',-1,-1 end,
  GetEnvelopeName=function()return true,'Pan'end,GetTrackName=function()return true,'Test'end,
  GetSet_LoopTimeRange2=function()return selection[1],selection[2]end,
  CountAutomationItems=function()return #items end,
  GetSetAutomationItemInfo=function(_,index,key,value,set)
    local item=assert(items[index+1]);if set then item[key]=value end;return item[key]
  end,
  GetSetAutomationItemInfo_String=function(_,index,key,value,set)
    assert(key=='P_POOL_NAME');if set then items[index+1].name=value end;return true,items[index+1].name
  end,
  GetEnvelopeScalingMode=function()return 0 end,
  CountMediaItems=function()return 1 end,GetMediaItem=function()return 'item'end,
  GetMediaItemInfo_Value=function(_,key)return key=='D_POSITION' and 4 or 6 end,
  GetActiveTake=function()return 'take'end,
}
-- Reload the same production file with the API mock and without its GUI.
DREAMSCAPE_NO_UI=true
M=assert(load(SOURCE))()
local function context()return {env='env',proj=0,a=0,b=2,minimum=-1,maximum=1,scaling=0}end
test('Apply creates one independent looped item with neutral transforms and one Undo',function()
  reset();local p=gen(config{timing=3,ms=500},0,2);local n,e,index=M.apply(context(),p);assert(n,e)
  assert(n==#p and index==0 and #items==1 and refresh==0 and undos==2)
  local item=items[1];near(item.D_POSITION,0);near(item.D_LENGTH,2)
  assert(item.D_LOOPSRC==1 and item.D_STARTOFFS==0 and item.D_PLAYRATE==1)
  near(item.D_BASELINE,0.5);near(item.D_AMPLITUDE,1);assert(item.D_UISEL==1 and item.name=='Randomize')
  assert(#pts==2);near(pts[1].t,-1);near(pts[1].v,0.1);near(pts[2].t,3);near(pts[2].v,0.5)
  assert(#item.points==#p)
  for i,v in ipairs(p)do near(item.points[i].t,v.t);near(item.points[i].v,v.v*2-1);assert(item.points[i].shape==v.shape)end
  mock_undo();assert(#items==0 and #pts==5)
end)

test('Source clearing supports the pre-7.46 reversed deletion flag',function()
  for _,version in ipairs({'6.83/x64','7.45/x64','7.46/x64','7.86/x64'})do
    reset();mock_version=version
    local p=gen(config{timing=3,ms=500},0,2);local n,e=M.apply(context(),p);assert(n,e)
    assert(#items[1].points==#p)
  end
end)

test('Nonzero timeline uses project seconds and exact item endpoints',function()
  reset();local c=context();c.a=12.5;c.b=15.5
  local p=gen(config{shape=2,timing=3,ms=500},c.a,c.b)
  assert(M.apply(c,p));near(items[1].D_POSITION,12.5);near(items[1].D_LENGTH,3)
  near(items[1].points[1].t,12.5);near(items[1].points[#items[1].points].t,15.5);assert(#pts==5)
end)

test('Failed insertion rolls back and balances undo/UI refresh',function()
  reset();fail_insert=true;local before=deepcopy(pts);local ok,e=M.apply(context(),gen(config{},0,2));assert(not ok and e:match('restored'))
  assert(#items==0 and #pts==#before and refresh==0 and undos==2);for i,p in ipairs(pts)do near(p.v,before[i].v);near(p.t,before[i].t)end
end)
test('Recording/playback is rejected without changing points',function()
  reset();recording=5;assert(not M.apply(context(),gen(config{},0,2)));assert(undos==0 and #pts==5)
end)
test('Context resolves selected time and automatic media extent',function()
  reset();local c,e=M.context(0);assert(c,e);assert(c.a==0 and c.b==2 and c.minimum==-1)
  selection={0,0};c,e=M.context(0);assert(c,e);assert(c.a==0 and c.b==10)
end)
test('Overlapping automation items are replaced in one Undo; unsupported envelopes are rejected',function()
  reset();items={existing_item(0.5,1)};local c,e=M.context(0)
  assert(c and not c.blocker and c.replace:match('replaces 1 automation item') and not c.replace:match('outside'),e)
  local n,err,index,replaced=M.apply(c,gen(config{},0,2));assert(n,err)
  assert(replaced==1 and index==0 and #items==1 and items[1].name=='Randomize' and items[1].D_POOL_ID~=100 and undos==2)
  near(items[1].D_POSITION,0);near(items[1].D_LENGTH,2)
  mock_undo();assert(#items==1 and items[1].D_POOL_ID==100)
  reset();tag='TEMPOENVEX';c,e=M.context(0);assert(not c and e:match('not supported'))
end)
test('Items extending outside the range are removed completely and announced',function()
  reset();items={existing_item(-1,2),existing_item(1.5,2),existing_item(5,1)}
  local c=M.context(0);assert(c.replace:match('replaces 2 automation items') and c.replace:match('outside'))
  local n,err,index,replaced=M.apply(c,gen(config{},0,2));assert(n,err)
  assert(replaced==2 and #items==2 and items[1].name=='Randomize');near(items[2].D_POSITION,5)
end)
test('Items that only touch the range boundary are kept',function()
  reset();items={existing_item(-1,1),existing_item(2,1)}
  local c=M.context(0);assert(not c.replace)
  local n,err,_,replaced=M.apply(c,gen(config{},0,2));assert(n,err);assert(replaced==0 and #items==3)
end)
test('A chunk that does not match the items is never written',function()
  reset();items={existing_item(0.5,1)};chunk_skew=0.25
  local c=M.context(0);local n,e=M.apply(c,gen(config{},0,2))
  assert(not n and e:match('restored') and e:match('match'));assert(#items==1 and items[1].D_POOL_ID==100 and refresh==0 and undos==2)
end)
test('Failure after replacing restores the replaced items',function()
  reset();items={existing_item(0.5,1)};fail_insert=true
  local n,e=M.apply(M.context(0),gen(config{},0,2))
  assert(not n and e:match('restored'));assert(#items==1 and items[1].D_POOL_ID==100 and #pts==5)
end)
test('Drag values follow the start value, fine mode lowers sensitivity, limits hold',function()
  local c=config{ms=500,bpm=120,hold=35,low=20,high=80,seed=10}
  assert(M.drag_value(c,'ms',500,20)==610 and M.drag_value(c,'ms',500,20*M.FINE)==510)
  assert(M.drag_value(c,'ms',500,-2000)==1 and M.drag_value(c,'ms',500,5000)==100000)
  assert(M.drag_value(c,'hold',35,10)==40 and M.drag_value(c,'hold',35,10*M.FINE)==36)
  assert(M.drag_value(c,'bpm',120,3)==121.5 and M.drag_value(c,'bpm',120,1*M.FINE)==120.1)
  assert(M.drag_value(c,'low',20,400)==80 and M.drag_value(c,'high',80,-400)==20,'Min must stay <= Max')
  assert(M.drag_value(c,'jitter',0,400)==90 and M.drag_value(c,'seed',10,-100)==1)
  for _,key in ipairs({'ms','bpm','hold','jitter','low','high','seed'}) do
    local v=M.drag_value(c,key,c[key],7.3);assert(M.input_value(c,key,tostring(v)),key)
  end
end)
test('Mouse wheel steps, fine steps and limits',function()
  local c=config{ms=500,bpm=120,hold=35,low=20,high=80,seed=10}
  assert(M.wheel_value(c,'ms',1)==550 and M.wheel_value(c,'ms',1,true)==505 and M.wheel_value(c,'ms',-1)==455)
  assert(M.wheel_value(config{ms=1},'ms',1,true)==2,'Every notch must change the value')
  assert(M.wheel_value(c,'hold',1)==40 and M.wheel_value(c,'hold',-1,true)==34)
  assert(M.wheel_value(c,'bpm',2)==122 and M.wheel_value(c,'bpm',1,true)==120.1)
  assert(M.wheel_value(c,'seed',-1)==9 and M.wheel_value(config{seed=1},'seed',-1)==1)
  assert(M.wheel_value(config{low=78,high=80},'low',1)==80)
end)
test('Fader volume percentages interpolate in display space',function()
  reset();local c=context();c.minimum=0;c.maximum=4;c.scaling=1;c.volume=true
  local n,e=M.apply(c,gen(config{low=50,high=50},0,2));assert(n,e);near(items[1].points[1].v,100)
  near(M.envelope_value(c,0),0);near(M.envelope_value(c,1),200)
  near(M.envelope_value(c,0.25),50);near(M.envelope_value(c,0.75),150)
end)

test('Volume range follows every REAPER range/default-scaling combination',function()
  reset();tag='VOLENV2';local original=reaper.get_config_var_string
  for setting,mx in pairs({[0]=2,1,2,1,4,16,4,16}) do
    reaper.get_config_var_string=function()return true,tostring(setting)end
    local c,e=M.context(0);assert(c,e);assert(c.volume and c.maximum==mx)
  end
  reaper.get_config_var_string=original
end)

test('Amplitude volume matches the visible lane center and endpoints',function()
  for _,mx in ipairs({1,2,4,16}) do
    local c={volume=true,scaling=0,maximum=mx}
    local center=mx==1 and 0.5 or 1
    near(M.envelope_value(c,0),0);near(M.envelope_value(c,1),mx)
    near(M.envelope_value(c,0.5),center)
    near(M.envelope_value(c,0.25),center/2)
    near(M.envelope_value(c,0.75),(center+mx)/2)
  end
end)

test('Full-range randomness covers the fader lane uniformly',function()
  local c={volume=true,scaling=1,maximum=4}
  local p=gen(config{timing=3,ms=1,low=0,high=100,seed=56320},0,10)
  local bins={0,0,0,0};local low,high=1,0
  for _,point in ipairs(p) do
    local fraction=M.envelope_value(c,point.v)/200
    near(fraction,point.v);low=math.min(low,fraction);high=math.max(high,fraction)
    local i=math.min(4,math.floor(fraction*4)+1);bins[i]=bins[i]+1
  end
  assert(low<0.001 and high>0.999)
  for _,n in ipairs(bins) do assert(n>2200 and n<2800) end
end)

test('Restricted volume ranges stay within displayed percentage bounds',function()
  local c={volume=true,scaling=1,maximum=16}
  for _,point in ipairs(gen(config{timing=3,ms=10,low=25,high=75},0,10)) do
    local v=M.envelope_value(c,point.v)/400;assert(v>=0.25 and v<=0.75)
  end
end)

test('Amplitude ramps crossing unity preserve the preview slope',function()
  reset();local c=context();c.volume=true;c.minimum=0;c.maximum=4
  assert(M.apply(c,{{t=0,v=0.25,shape=0},{t=2,v=0.75,shape=0}}))
  local found=false
  for _,p in ipairs(items[1].points)do if p.t==1 then near(p.v,1);found=true end end
  assert(found)
end)

test('Older REAPER reads volume range from its INI with section isolation',function()
  local live,ini,open=reaper.get_config_var_string,reaper.get_ini_file,io.open
  reaper.get_config_var_string=nil;reaper.get_ini_file=function()return 'mock.ini'end
  local closed=false
  io.open=function(path)
    assert(path=='mock.ini')
    return {lines=function()local i=0;local lines={'[other]','volenvrange=1','[REAPER]','volenvrange=7'}
      return function()i=i+1;return lines[i]end end,close=function()closed=true end}
  end
  near(M.volume_maximum(),16);assert(closed)
  io.open=open;reaper.get_config_var_string=live;reaper.get_ini_file=ini
end)

test('Missing settings and missing tempo maps are rejected',function()
  assert(not M.validate(nil));assert(not M.generate(nil,0,1,map))
  assert(not M.generate(config{},0,1,nil))
  assert(not M.generate(config{},0,1,{to_qn=function()return 0/0 end,to_time=function(q)return q end}))
end)
test('Malformed point arrays never begin a transaction',function()
  for _,bad in ipairs({{},{{t=0,v=0/0,shape=0},{t=2,v=0.5,shape=0}},
    {{t=0,v=0.5,shape=0},{t=0,v=0.5,shape=0}},
    {{t=0,v=0.5,shape=0},{t=3,v=0.5,shape=0}},
    {{t=0,v=0.5,shape=0},{t=2,v=2,shape=0}}}) do
    reset();assert(not M.apply(context(),bad));assert(undos==0 and refresh==0 and #pts==5)
  end
end)
test('Failed restoration still releases UI and closes Undo',function()
  reset();fail_insert=true;local old=reaper.SetEnvelopeStateChunk
  reaper.SetEnvelopeStateChunk=function()error('Injected rollback failure')end
  local ok,e=M.apply(context(),gen(config{},0,2))
  reaper.SetEnvelopeStateChunk=old
  assert(not ok and e:match('Use REAPER Undo') and refresh==0 and undos==2)
end)
test('Thrown deletion and sort errors restore the original envelope',function()
  for _,api in ipairs({'DeleteEnvelopePointEx','Envelope_SortPointsEx'}) do
    reset();local old=reaper[api];local before=deepcopy(pts)
    reaper[api]=function()error('Injected '..api..' failure')end
    local ok,e=M.apply(context(),gen(config{},0,2));reaper[api]=old
    assert(not ok and e:match('restored') and refresh==0 and undos==2 and #pts==#before and #items==0)
    for i,p in ipairs(pts)do near(p.t,before[i].t);near(p.v,before[i].v)end
  end
end)
test('Failed item allocation and transform initialization restore the original state',function()
  for _,api in ipairs({'InsertAutomationItem','GetSetAutomationItemInfo'})do
    reset();local old=reaper[api]
    reaper[api]=function()return -1 end
    local ok,e=M.apply(context(),gen(config{},0,2));reaper[api]=old
    assert(not ok and e:match('restored') and #items==0 and #pts==5 and refresh==0 and undos==2)
  end
end)

test('Invalid scaled values prevent all writes',function()
  reset();local old=reaper.ScaleToEnvelopeMode;reaper.ScaleToEnvelopeMode=function()return 0/0 end
  assert(not M.apply(context(),gen(config{},0,2)));reaper.ScaleToEnvelopeMode=old
  assert(undos==0 and refresh==0 and #pts==5)
end)
test('Stale targets and mismatched ranges are rejected before Undo',function()
  reset();local old=reaper.ValidatePtr2;reaper.ValidatePtr2=function()return false end
  assert(not M.apply(context(),gen(config{},0,2)));reaper.ValidatePtr2=old
  assert(not M.apply(context(),gen(config{},0.1,2)));assert(undos==0)
end)
test('Adjacent items keep their source and transforms when creating a new item',function()
  reset();items={existing_item(-2,2),existing_item(2,1)}
  items[1].D_AMPLITUDE=0.3;items[2].D_STARTOFFS=0.4
  local left,right=deepcopy(items[1]),deepcopy(items[2])
  local c,e=M.context(0);assert(c and not c.blocker,e)
  local n,err,index=M.apply(c,gen(config{},0,2));assert(n,err);assert(index==1 and #items==3)
  near(items[1].D_AMPLITUDE,left.D_AMPLITUDE);near(items[3].D_STARTOFFS,right.D_STARTOFFS)
  near(items[1].points[1].v,left.points[1].v);near(items[3].points[1].v,right.points[1].v)
  assert(items[2].D_POOL_ID~=items[1].D_POOL_ID and items[2].D_POOL_ID~=items[3].D_POOL_ID)
end)

test('An item added after the preview is still replaced at apply time',function()
  reset();local c=M.context(0);assert(not c.replace);items={existing_item(1,2)}
  local n,e,_,replaced=M.apply(c,gen(config{},0,2));assert(n,e);assert(replaced==1 and #items==1 and items[1].name=='Randomize')
end)

test('Bypassed envelope is blocked with an operational explanation',function()
  reset();local old=reaper.GetEnvelopeStateChunk
  reaper.GetEnvelopeStateChunk=function()return true,'<PANENV2\nACT 0 -1\n>'end
  local c,e=M.context(0);assert(not c and e:match('bypassed'));reaper.GetEnvelopeStateChunk=old
end)
test('Preview remains available on an occupied range without changing the existing item',function()
  reset();assert(M.apply(context(),gen(config{},0,2)))
  local c,e=M.context(0);assert(c and c.replace and not c.blocker and not e)
  assert(M.generate(config{},c.a,c.b,map));assert(#items==1)
end)

reset()
print('ALL '..count..' TESTS PASSED')
return count
