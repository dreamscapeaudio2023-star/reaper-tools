-- @description Dreamscape Randomize - random automation item generator
-- @version 1.6.0
-- @author Dreamscape
-- @about Standalone Lua ReaScript. No SWS or ReaImGui required.
-- Track FX / pan / width / volume envelopes. See README.md.

local M = {VERSION = '1.6.0', MAX_POINTS = 150000, HISTORY_LIMIT = 10}
local function finite(x) return type(x) == 'number' and x == x and math.abs(x) < math.huge end
local function clamp(x, a, b) return math.max(a, math.min(b, x)) end
local function copy(t) local o = {}; for k,v in pairs(t) do o[k]=v end; return o end
function M.defaults()
  return {shape=1, timing=1, qn=1, bpm=120, ms=1000, hold=35, jitter=0,
    low=10, high=90, seed=147291}
end
function M.validate(c)
  if type(c)~='table' then return nil,'Invalid settings.' end
  for k,v in pairs(M.defaults()) do
    if not finite(c[k]) then return nil, 'Invalid setting: '..k end
  end
  if c.shape%1~=0 or c.shape<1 or c.shape>3 then return nil,'Invalid motion mode.' end
  if c.timing%1~=0 or c.timing<1 or c.timing>3 then return nil,'Invalid timing mode.' end
  if c.ms<1 or c.ms>100000 then return nil,'Milliseconds must be 1 to 100000.' end
  if c.bpm<1 or c.bpm>1000 then return nil,'BPM must be 1 to 1000.' end
  if c.qn<1/64 or c.qn>64 then return nil,'Beat interval is out of range.' end
  if c.low<0 or c.high>100 or c.low>c.high then return nil,'Use 0 <= minimum <= maximum <= 100.' end
  if c.hold<0 or c.hold>100 then return nil,'Hold must be 0 to 100%.' end
  if c.jitter<0 or c.jitter>90 then return nil,'Timing variation must be 0 to 90%.' end
  if c.seed%1~=0 or c.seed<1 or c.seed>2147483646 then return nil,'Seed must be an integer from 1 to 2147483646.' end
  return true
end
-- History stores all generator settings, not envelope pointers. Recalling a
-- record previews it on the CURRENT lane, range and tempo map without writing.
local config_keys={'shape','timing','qn','bpm','ms','hold','jitter','low','high','seed'}
function M.same_pattern(a,b)
  for _,key in ipairs(config_keys) do if a[key]~=b[key] then return false end end
  return true
end
function M.history_push(history,cfg,id,created,trackname)
  assert(M.validate(cfg))
  for i=#history,1,-1 do
    if M.same_pattern(history[i].cfg,cfg) then table.remove(history,i) end
  end
  local record={cfg=copy(cfg),id=id,created=created,trackname=trackname or 'Previous pattern'}
  table.insert(history,1,record)
  while #history>M.HISTORY_LIMIT do table.remove(history) end
  return record
end
function M.history_encode(record)
  local fields={'2',tostring(record.id),tostring(record.created)}
  for _,key in ipairs(config_keys) do fields[#fields+1]=string.format('%.17g',record.cfg[key]) end
  fields[#fields+1]=(record.trackname or 'Previous pattern'):gsub('.',function(c)return string.format('%02X',c:byte())end)
  return table.concat(fields,'|')
end
function M.history_decode(s)
  if type(s)~='string' or #s>16384 then return nil end
  local fields={}
  for token in (s..'|'):gmatch('(.-)|') do fields[#fields+1]=token end
  local legacy=fields[1]=='1'
  if (not legacy and fields[1]~='2') or #fields~=#config_keys+(legacy and 3 or 4) then return nil end
  local record={id=tonumber(fields[2]),created=tonumber(fields[3]),cfg={}}
  record.trackname='Previous pattern'
  if not legacy then
    local encoded=fields[#fields]
    if #encoded%2~=0 or encoded:find('[^%x]') then return nil end
    record.trackname=encoded:gsub('%x%x',function(h)return string.char(tonumber(h,16))end):gsub('[%c]',' ')
    if record.trackname=='' then record.trackname='Unnamed track' end
  end
  if not finite(record.id) or record.id<1 or record.id%1~=0 or record.id>1e12
    or not finite(record.created) or record.created<0 or record.created>1e12 then return nil end
  for i,key in ipairs(config_keys) do record.cfg[key]=tonumber(fields[i+3]) end
  if not M.validate(record.cfg) then return nil end
  return record
end
-- A small numeric text editor shared by every inline field. Positions are
-- ASCII byte offsets because numeric input only admits numeric characters.
function M.edit_key(e,key,shift)
  if key==13 then return 'commit' elseif key==27 then return 'cancel' elseif key==9 then return 'tab' end
  local a,b=math.min(e.cursor,e.anchor),math.max(e.cursor,e.anchor)
  local function replace(s)
    local value=e.text:sub(1,a)..s..e.text:sub(b+1)
    if #value>24 then return end
    e.text=value; e.cursor=a+#s; e.anchor=e.cursor
  end
  if key==1 then e.anchor=0;e.cursor=#e.text
  elseif key==8 then if a==b then a=math.max(0,a-1) end;replace('')
  elseif key==0x64656c then if a==b then b=math.min(#e.text,b+1) end;replace('')
  elseif key==0x6c656674 or key==0x72676874 or key==0x686f6d65 or key==0x656e64 then
    if key==0x686f6d65 then e.cursor=0
    elseif key==0x656e64 then e.cursor=#e.text
    elseif key==0x6c656674 then e.cursor=not shift and a~=b and a or math.max(0,e.cursor-1)
    else e.cursor=not shift and a~=b and b or math.min(#e.text,e.cursor+1) end
    if not shift then e.anchor=e.cursor end
  elseif key>=32 and key<=126 then
    local char=string.char(key)
    if char:match('[%d%.%+%-eE]') then replace(char) end
  end
end
function M.input_value(cfg,key,value)
  if M.defaults()[key]==nil then return nil,'Unknown input field.' end
  local n=tonumber(value)
  if not finite(n) then return nil,'Enter a valid number.' end
  local next_cfg=copy(cfg);next_cfg[key]=n
  local ok,err=M.validate(next_cfg)
  if not ok then return nil,err end
  return next_cfg
end
-- Drag / mouse-wheel adjustment of the numeric fields. Drag values are
-- computed from the value at the start of the drag, so FINE mode (Cmd on
-- macOS, Ctrl on Windows) only lowers the sensitivity; values keep the same
-- resolution. Milliseconds change proportionally because they span 1-100,000.
M.FINE=0.1
local NUDGE={ms={exp=1.01,wheel=1.1,fine_wheel=1.01,dec=0},
  bpm={step=0.5,wheel=1,fine_wheel=0.1,dec=1},
  hold={step=0.5,wheel=5,fine_wheel=1,dec=0},jitter={step=0.5,wheel=5,fine_wheel=1,dec=0},
  low={step=0.5,wheel=5,fine_wheel=1,dec=0},high={step=0.5,wheel=5,fine_wheel=1,dec=0},
  seed={step=0.5,wheel=1,fine_wheel=1,dec=0}}
local LIMITS={ms={1,100000},bpm={1,1000},hold={0,100},jitter={0,90},low={0,100},high={0,100},seed={1,2147483646}}
local function round_to(v,dec) local m=10^dec;return math.floor(v*m+0.5)/m end
function M.bound(cfg,key,v)
  local lim=LIMITS[key];if not lim or not finite(v) then return nil end
  v=clamp(v,lim[1],lim[2])
  if key=='low' then v=math.min(v,cfg.high) elseif key=='high' then v=math.max(v,cfg.low) end
  if NUDGE[key].dec==0 then v=math.floor(v+0.5) end
  return v
end
-- pixels: upward drag distance in GUI units, already multiplied by M.FINE in fine mode.
function M.drag_value(cfg,key,base,pixels)
  local n=NUDGE[key];if not n or not finite(base) or not finite(pixels) then return nil end
  local v=n.exp and base*(n.exp^pixels) or base+pixels*n.step
  return M.bound(cfg,key,round_to(v,n.dec))
end
-- notches: whole wheel steps, positive = up.
function M.wheel_value(cfg,key,notches,fine)
  local n=NUDGE[key];local base=cfg[key];if not n or not finite(base) then return nil end
  local v
  if n.exp then
    v=round_to(base*((fine and n.fine_wheel or n.wheel)^notches),0)
    if v==base then v=base+(notches>0 and 1 or -1) end
  else
    v=round_to(base+notches*(fine and n.fine_wheel or n.wheel),n.dec)
  end
  return M.bound(cfg,key,v)
end
-- Independent value/timing streams: changing the timing variation does not
-- change the sequence of destination values. Park-Miller using exact doubles.
function M.rng(seed)
  local state = ((math.floor(seed)-1)%2147483646)+1
  return function() state=(state*16807.0)%2147483647; return (state-1)/2147483646 end
end
function M.media_range(items)
  local finish=0
  for _,i in ipairs(items) do if i.has_take then finish=math.max(finish,i.pos+i.len) end end
  if finish<=0 then return nil,'No media found. Make a time selection first.' end
  return 0,finish
end
-- Points use normalized values [0,1]. Smooth uses a sampled smoothstep curve;
-- the preview and the written result share the same points/interpolation.
function M.generate(c,a,b,map)
  local ok,err=M.validate(c); if not ok then return nil,err end
  if not finite(a) or not finite(b) or b<=a then return nil,'The range must have a positive duration.' end
  if c.timing==1 and (type(map)~='table' or type(map.to_qn)~='function' or type(map.to_time)~='function') then return nil,'The project tempo map is unavailable.' end
  local vr=M.rng(c.seed); local tr=M.rng((c.seed+104729)%2147483646+1)
  local function value() return (c.low+(c.high-c.low)*vr())/100 end
  local out={}; local failure
  local function add(t,v,shape)
    if #out>=M.MAX_POINTS then failure='Too many points (limit 150000). Shorten the range or increase the interval.'; return false end
    if #out>0 and t<=out[#out].t then return true end
    out[#out+1]={t=t,v=v,shape=shape or 0}; return true
  end
  local step=c.shape==1 or c.hold==100
  local t=a; local current=value(); local coord=c.timing==1 and map.to_qn(a) or a
  if not finite(coord) then return nil,'The tempo map returned an invalid time.' end
  local period=c.timing==3 and c.ms/1000 or (c.timing==2 and 60/c.bpm*c.qn or c.qn)
  add(t,current,step and 1 or 0)
  while t<b do
    local span=period*(1+(tr()*2-1)*c.jitter/100)
    if c.timing==3 then span=clamp(span,0.001,100) end
    coord=coord+span
    local next_t=c.timing==1 and map.to_time(coord) or coord
    if not finite(next_t) or next_t<=t+1e-12 then return nil,'The interval is too small for this timeline.' end
    if step then
      if next_t>=b-1e-10 then add(b,current,1); break end
      current=value(); add(next_t,current,1)
    else
      local target=value(); local hold_end=t+(next_t-t)*c.hold/100
      if hold_end>=b then add(b,current,0); break end
      if hold_end>t then add(hold_end,current,0) end
      if c.shape==2 then
        local stop=math.min(b,next_t); local u=(stop-hold_end)/(next_t-hold_end)
        add(stop,current+(target-current)*u,0)
      else
        -- 16 segments, maximum normalized interpolation error < 0.003.
        for j=1,16 do
          local pt=hold_end+(next_t-hold_end)*j/16
          local stop=math.min(b,pt); local u=(stop-hold_end)/(next_t-hold_end)
          local ease=u*u*(3-2*u)
          add(stop,current+(target-current)*ease,0)
          if pt>=b then break end
        end
      end
      current=target
      if next_t>=b-1e-10 then break end
    end
    if failure then return nil,failure end
    t=next_t
  end
  if failure then return nil,failure end
  return out
end
function M.sample(points,t)
  if t<=points[1].t then return points[1].v end
  local lo,hi=1,#points
  while lo<hi do local mid=math.floor((lo+hi+1)/2); if points[mid].t<=t then lo=mid else hi=mid-1 end end
  local p,q=points[lo],points[lo+1]
  if not q or p.shape==1 then return p.v end
  return p.v+(q.v-p.v)*(t-p.t)/(q.t-p.t)
end

local R=reaper
if not R then return M end

local required={'GetAppVersion','GetSelectedEnvelope','ValidatePtr2','Envelope_GetParentTrack','Envelope_GetParentTake',
  'CountAutomationItems','InsertAutomationItem','GetSetAutomationItemInfo','GetSetAutomationItemInfo_String',
  'CountEnvelopePointsEx','DeleteEnvelopePointEx','InsertEnvelopePointEx','Envelope_SortPointsEx',
  'TimeMap2_timeToQN','TimeMap2_QNToTime'}
if not _G.DREAMSCAPE_NO_UI then
  for _,name in ipairs(required) do
    if type(R[name])~='function' then
      R.MB('This REAPER installation is missing '..name..'. Please update REAPER.','Randomize',0)
      return M
    end
  end
end

-- REAPER stores the visible volume range in volenvrange. Prefer the live
-- setting; older REAPER builds can read the same setting from reaper.ini.
function M.volume_maximum()
  local setting
  if R.get_config_var_string then
    local ok,s=R.get_config_var_string('volenvrange')
    if ok then setting=tonumber(s) end
  end
  if not setting and R.SNM_GetIntConfigVar then
    local n=R.SNM_GetIntConfigVar('volenvrange',-1)
    if n>=0 then setting=n end
  end
  if not setting and R.get_ini_file then
    local file=io.open(R.get_ini_file(),'r')
    if file then
      local section=''
      setting=0 -- REAPER default when the key is absent.
      for line in file:lines() do
        section=line:match('^%s*%[([^%]]+)%]') or section
        if section:upper()=='REAPER' then
          local s=line:match('^%s*volenvrange%s*=%s*(%d+)')
          if s then setting=tonumber(s); break end
        end
      end
      file:close()
    end
  end
  if not finite(setting) then return nil,'Could not read the REAPER volume lane range.' end
  -- Bit 2 selects the default scaling, not the maximum. An existing lane's
  -- actual scaling is obtained separately with GetEnvelopeScalingMode.
  local maxima={[0]=2,[1]=1,[4]=4,[5]=16}
  return maxima[math.floor(setting)&5]
end

-- Percentages represent VERTICAL LANE POSITION, not linear audio amplitude.
-- Fader-scaled point values are already in the display domain. In amplitude
-- mode REAPER places unity at the center (except the 0 dB maximum setting).
function M.envelope_value(ctx,v)
  v=clamp(v,0,1)
  if ctx.volume then
    if ctx.scaling==1 then
      return v*R.ScaleToEnvelopeMode(1,ctx.maximum)
    end
    local center=ctx.maximum==1 and 0.5 or 1
    if v<=0.5 then return v*2*center end
    return center+(v*2-1)*(ctx.maximum-center)
  end
  return R.ScaleToEnvelopeMode(ctx.scaling,ctx.minimum+v*(ctx.maximum-ctx.minimum))
end

-- Items that intersect the range with a positive duration are replaced by
-- Generate. Adjacent items (touching only at a boundary) are kept.
-- Returns the overlapping item indices and whether any of them extends
-- outside the range (that item is removed completely), or nil,error.
function M.automation_overlaps(env,a,b)
  local list,partial={},false
  for i=0,R.CountAutomationItems(env)-1 do
    local pos=R.GetSetAutomationItemInfo(env,i,'D_POSITION',0,false)
    local len=R.GetSetAutomationItemInfo(env,i,'D_LENGTH',0,false)
    if not finite(pos) or not finite(len) or len<0 or not finite(pos+len) then
      return nil,'Could not read an existing automation item.'
    end
    if len>0 and pos<b and pos+len>a then
      list[#list+1]=i
      if pos<a-1e-9 or pos+len>b+1e-9 then partial=true end
    end
  end
  return list,partial
end
function M.replace_notice(list,partial)
  if not list or #list==0 then return nil end
  local s=#list==1 and 'Generate replaces 1 automation item in this range.'
    or ('Generate replaces '..#list..' automation items in this range.')
  if partial then s=s..' An item extending outside the range is removed completely.' end
  return s
end
-- ReaScript has no call that deletes an automation item. Remove the item's
-- POOLEDENVINST line from the envelope chunk instead. Lines follow the item
-- index order; each removed line is checked against the item's position and
-- length first, so a chunk that does not match is never written.
function M.delete_automation_items(env,indices)
  if #indices==0 then return true end
  local before=R.CountAutomationItems(env)
  local ok,chunk=R.GetEnvelopeStateChunk(env,'',false)
  if not ok or type(chunk)~='string' then return nil,'Could not read the envelope.' end
  local remove={};for _,i in ipairs(indices) do remove[i]=true end
  local nl=chunk:find('\r\n',1,true) and '\r\n' or '\n'
  local out,index={},0
  for line in (chunk..'\n'):gmatch('(.-)\r?\n') do
    local pos,len=line:match('^%s*POOLEDENVINST%s+%S+%s+(%S+)%s+(%S+)')
    if pos then
      pos,len=tonumber(pos),tonumber(len)
      local p=R.GetSetAutomationItemInfo(env,index,'D_POSITION',0,false)
      local l=R.GetSetAutomationItemInfo(env,index,'D_LENGTH',0,false)
      if not finite(pos) or not finite(len) or not finite(p) or not finite(l)
        or math.abs(pos-p)>1e-6 or math.abs(len-l)>1e-6 then
        return nil,'Could not match the existing automation items; nothing was changed.'
      end
      if not remove[index] then out[#out+1]=line end
      index=index+1
    else out[#out+1]=line end
  end
  if index~=before then return nil,'Could not match the existing automation items; nothing was changed.' end
  if not R.SetEnvelopeStateChunk(env,table.concat(out,nl),false) then return nil,'Could not remove the existing automation items.' end
  if R.CountAutomationItems(env)~=before-#indices then return nil,'Could not remove the existing automation items.' end
  return true
end

function M.context(proj)
  local env=R.GetSelectedEnvelope(proj)
  if not env or not R.ValidatePtr2(proj,env,'TrackEnvelope*') then return nil,'Select an automation envelope lane in REAPER.' end
  local take=R.Envelope_GetParentTake(env)
  if take then return nil,'Select a track envelope. Take/item envelopes are not supported in v1.' end
  local track,fx,param=R.Envelope_GetParentTrack(env)
  if not track then return nil,'Select a track FX, pan, width or volume envelope.' end
  local ok,chunk=R.GetEnvelopeStateChunk(env,'',false)
  if not ok then return nil,'Could not read the envelope.' end
  local tag=chunk:match('^<([^%s]+)') or ''
  if chunk:match('[\r\n]ACT%s+0[%s\r\n]') then return nil,'This envelope is bypassed. Enable it before generating.' end
  local minimum,maximum,label,volume
  if fx and fx>=0 and param and param>=0 then
    local _,mn,mx=R.TrackFX_GetParam(track,fx,param)
    minimum,maximum,label=mn,mx,'FX parameter range'
  elseif tag:match('^PANENV') or tag:match('^WIDTHENV') then
    minimum,maximum,label=-1,1,'Pan / width range'
  elseif tag:match('^VOLENV') then
    local err
    maximum,err=M.volume_maximum()
    if not maximum then return nil,err end
    minimum,volume=0,true
    local db=({[1]='0',[2]='+6',[4]='+12',[16]='+24'})[maximum]
    label='Volume lane: 0% = silence; 100% = '..db..' dB'
  else return nil,'This envelope type is not supported. Use a continuous track FX, pan, width or volume lane.' end
  if not finite(minimum) or not finite(maximum) or maximum<=minimum then return nil,'The parameter has no usable continuous range.' end
  local _,name=R.GetEnvelopeName(env)
  local _,trackname=R.GetTrackName(track)
  local a,b=R.GetSet_LoopTimeRange2(proj,false,false,0,0,false)
  local source='Time selection'
  if b<=a then
    local items={}
    for i=0,R.CountMediaItems(proj)-1 do
      local item=R.GetMediaItem(proj,i)
      items[#items+1]={pos=R.GetMediaItemInfo_Value(item,'D_POSITION'),len=R.GetMediaItemInfo_Value(item,'D_LENGTH'),has_take=R.GetActiveTake(item)~=nil}
    end
    a,b=M.media_range(items); source='Project start -> last media item'
    if not a then return nil,b end
  end
  if not finite(a) or not finite(b) then return nil,'The selected range is invalid.' end
  if b-a<0.00001 then return nil,'Select a range of at least 0.01 ms.' end
  local overlaps,partial=M.automation_overlaps(env,a,b)
  return {proj=proj,env=env,track=track,name=name,trackname=trackname,a=a,b=b,source=source,
    minimum=minimum,maximum=maximum,label=label,volume=volume,scaling=R.GetEnvelopeScalingMode(env),
    blocker=not overlaps and partial or nil,replace=overlaps and M.replace_notice(overlaps,partial) or nil}
end
function M.map(proj)
  return {to_qn=function(t) return R.TimeMap2_timeToQN(proj,t) end,
    to_time=function(qn) return R.TimeMap2_QNToTime(proj,qn) end}
end
function M.apply(ctx,points)
  if type(ctx)~='table' then return nil,'No valid target envelope.' end
  local env,proj,a,b=ctx.env,ctx.proj,ctx.a,ctx.b
  if not R.ValidatePtr2(proj,env,'TrackEnvelope*') then return nil,'The target envelope no longer exists.' end
  if R.GetPlayStateEx(proj)~=0 then return nil,'Stop playback/recording before generating.' end
  if not finite(a) or not finite(b) or b-a<0.00001 then return nil,'Invalid time range.' end
  if not finite(ctx.minimum) or not finite(ctx.maximum) or ctx.maximum<=ctx.minimum or not finite(ctx.scaling) then return nil,'Invalid envelope scaling.' end
  if type(points)~='table' or #points<2 or #points>M.MAX_POINTS then return nil,'Invalid point count.' end
  local previous_t
  for _,p in ipairs(points) do
    if type(p)~='table' or not finite(p.t) or not finite(p.v) or p.v<0 or p.v>1
      or (p.shape~=0 and p.shape~=1) or p.t<a or p.t>b or (previous_t and p.t<=previous_t) then
      return nil,'Invalid generated points; the envelope was not changed.'
    end
    previous_t=p.t
  end
  if points[1].t~=a or math.abs(points[#points].t-b)>1e-9 then return nil,'The preview no longer matches the selected range.' end
  local major,minor=R.GetAppVersion():match('^(%d+)%.(%d+)')
  if not major then return nil,'Could not read the REAPER version.' end
  major,minor=tonumber(major),tonumber(minor)
  -- DeleteEnvelopePointEx interpreted its full-source flag backwards before
  -- REAPER 7.46. CountEnvelopePointsEx does not share that compatibility bug.
  local legacy_delete=major<7 or (major==7 and minor<46)
  local overlaps,overlap_error=M.automation_overlaps(env,a,b)
  if not overlaps then return nil,overlap_error end
  local ok,snapshot=R.GetEnvelopeStateChunk(env,'',false)
  if not ok or type(snapshot)~='string' or snapshot=='' then return nil,'Could not create an undo snapshot.' end
  if snapshot:match('[\r\n]ACT%s+0[%s\r\n]') then return nil,'This envelope is bypassed. Enable it before generating.' end
  -- The item contains only the random pattern, including its real endpoints.
  -- Do not put the old envelope boundary values into the loop: they would move
  -- with Start offset and introduce unrelated spikes into the random pattern.
  local writes={}
  local function write_point(t,v,shape)
    if #writes==0 or t>writes[#writes].t then
      local value=M.envelope_value(ctx,v)
      assert(finite(value),'Invalid scaled envelope value.')
      writes[#writes+1]={t=t,v=value,shape=shape}
    end
  end
  local built,build_error=pcall(function()
  for i,p in ipairs(points) do
    local previous=points[i-1]
    -- Split ramps at the amplitude lane's center so the preview and the
    -- written line agree even when the upper/lower halves use different gains.
    if ctx.volume and ctx.scaling==0 and ctx.maximum>2 and previous and previous.shape==0
      and (previous.v-0.5)*(p.v-0.5)<0 then
      local fraction=(0.5-previous.v)/(p.v-previous.v)
      write_point(previous.t+(p.t-previous.t)*fraction,0.5,0)
    end
    write_point(p.t,p.v,p.shape)
  end
  end)
  if not built then return nil,'Could not prepare points: '..tostring(build_error) end
  if #writes>M.MAX_POINTS then return nil,'Too many envelope points after scaling. Shorten the range or increase the interval.' end
  local old_count
  local item
  local undo_open,refresh_locked,modified=false,false,false
  local success,err=xpcall(function()
    R.Undo_BeginBlock2(proj);undo_open=true
    R.PreventUIRefresh(1);refresh_locked=true
    modified=true
    -- Replace automation items that overlap the range (see delete_automation_items).
    if #overlaps>0 then
      local deleted,delete_error=M.delete_automation_items(env,overlaps)
      assert(deleted,delete_error)
    end
    old_count=R.CountAutomationItems(env)
    -- A negative pool ID asks REAPER to allocate a fresh, independent source
    -- and collect the underlying points in the range. Replace those collected
    -- points, never an existing pooled item or any other item's source.
    item=R.InsertAutomationItem(env,-1,a,b-a)
    assert(finite(item) and item>=0 and item%1==0 and item<R.CountAutomationItems(env)
      and R.CountAutomationItems(env)==old_count+1,'Could not create an automation item.')
    local function set_item(key,value)
      R.GetSetAutomationItemInfo(env,item,key,value,true)
      local actual=R.GetSetAutomationItemInfo(env,item,key,0,false)
      assert(finite(actual) and math.abs(actual-value)<1e-9,'Could not set automation item '..key..'.')
    end
    -- Neutral transforms: REAPER displays baseline 0 and amplitude 100%.
    -- Disable looping while editing so point indices refer to one source.
    set_item('D_LOOPSRC',0)
    set_item('D_PLAYRATE',1)
    set_item('D_STARTOFFS',0)
    set_item('D_BASELINE',0.5)
    set_item('D_AMPLITUDE',1)
    local source_item=item|0x10000000
    local delete_item=legacy_delete and item or source_item
    local count=R.CountEnvelopePointsEx(env,source_item)
    assert(finite(count) and count>=0 and count%1==0,'Could not read automation item points.')
    for i=count-1,0,-1 do
      assert(R.DeleteEnvelopePointEx(env,delete_item,i),'Could not clear the new automation item.')
    end
    assert(R.CountEnvelopePointsEx(env,source_item)==0,'The new automation item still contains old points.')
    for _,p in ipairs(writes) do
      assert(R.InsertEnvelopePointEx(env,item,p.t,p.v,p.shape,0,false,true),'Could not insert an automation item point.')
    end
    assert(R.Envelope_SortPointsEx(env,item),'Could not sort automation item points.')
    -- Keep REAPER's source duration from InsertAutomationItem. Looping allows
    -- Start offset to phase-shift the pattern without shortening the item.
    set_item('D_LOOPSRC',1)
    assert(R.GetSetAutomationItemInfo_String(env,item,'P_POOL_NAME','Randomize',true),'Could not name the automation item.')
    for i=0,R.CountAutomationItems(env)-1 do
      if i~=item then R.GetSetAutomationItemInfo(env,i,'D_UISEL',0,true) end
    end
    set_item('D_UISEL',1)
  end,debug.traceback)
  local rollback=true
  if not success and modified then
    local called,restored=pcall(R.SetEnvelopeStateChunk,env,snapshot,false)
    rollback=called and restored
  end
  -- Release both guards even when restoration itself raises an exception.
  local cleanup={}
  if refresh_locked then local good,e=pcall(R.PreventUIRefresh,-1);if not good then cleanup[#cleanup+1]=tostring(e) end end
  if undo_open then local good,e=pcall(R.Undo_EndBlock2,proj,success and 'Randomize: Create automation item' or 'Randomize: Generation failed',-1);if not good then cleanup[#cleanup+1]=tostring(e) end end
  local arranged,e=pcall(R.UpdateArrange);if not arranged then cleanup[#cleanup+1]=tostring(e) end
  if not success then return nil,(rollback and 'Generation failed; original envelope restored.\n' or 'Generation failed. Use REAPER Undo to restore.\n')..tostring(err) end
  return #writes,#cleanup>0 and ('Created automation item; REAPER reported a cleanup error: '..table.concat(cleanup,'; ')) or nil,item,#overlaps
end

if _G.DREAMSCAPE_NO_UI then return M end
local G=gfx
local W,H=740,700
local namespace='Dreamscape_Random_Motion_v1'
local cfg=M.defaults()
for k in pairs(cfg) do local n=tonumber(R.GetExtState(namespace,k));if n then cfg[k]=n end end
if not M.validate(cfg) then cfg=M.defaults() end
local history,history_serial={},0
for i=1,M.HISTORY_LIMIT do
  local record=M.history_decode(R.GetExtState(namespace,'history_'..i))
  if record then history[#history+1]=record;history_serial=math.max(history_serial,record.id) end
end
local function save_history()
  for i=1,M.HISTORY_LIMIT do R.SetExtState(namespace,'history_'..i,history[i] and M.history_encode(history[i]) or '',true) end
end
local function save() for k,v in pairs(cfg) do R.SetExtState(namespace,k,tostring(v),true) end end
local function newseed()
  local n=math.floor((R.time_precise()*1000000+os.time()*173)%2147483646)+1
  local used={[cfg.seed]=true}
  for _,record in ipairs(history) do used[record.cfg.seed]=true end
  while used[n] do n=n%2147483646+1 end
  cfg.seed=n
end
newseed()
-- Exact brand background: #23211A (RGB 35,33,26).
local palette={bg={35/255,33/255,26/255},panel={44/255,42/255,35/255},edge={0.34,0.33,0.29},pressed={0.23,0.24,0.20},
  text={0.88,0.92,0.95},muted={0.52,0.61,0.69},accent={0.26,0.83,0.68},selection={0.16,0.36,0.32},
  accent_hover={0.38,0.93,0.79},accent_down={0.16,0.61,0.49},warn={1,0.65,0.36}}
local ctx,points,problem,cachekey,status
local dirty=true;local lastpoll=0;local laststate=-1;local lastenv;local lastproj
local down,click,released=false,false,false
local armed,drag,editor,input_error
local press,wheel_acc,wheel_key=nil,0,nil
local blocked_gesture=false
local scale,tip=1,''
local function color(c) G.set(table.unpack(palette[c] or c)) end
local function box(x,y,w,h,c,fill) color(c);G.rect(x*scale,y*scale,w*scale,h*scale,fill==nil and 1 or fill) end
local function text(x,y,s,c,size)
  G.setfont(1,'Arial',math.floor((size or 13)*scale));color(c or 'text');G.x=x*scale;G.y=y*scale;G.drawstr(tostring(s))
end
local function fit(s,width,size)
  G.setfont(1,'Arial',math.floor((size or 13)*scale))
  while #s>0 and G.measurestr(s)>width*scale do
    local ok,start=pcall(utf8.offset,s,-1);s=s:sub(1,(ok and start or #s)-1)
  end
  return s
end
local function wrapped(x,y,s,width,c,size)
  local first=fit(s,width,size)
  text(x,y,first,c,size)
  if #first<#s then text(x,y+15,fit(s:sub(#first+1):gsub('^%s+',''),width,size),c,size) end
end
local function inside(x,y,w,h) return G.mouse_x>=x*scale and G.mouse_x<(x+w)*scale and G.mouse_y>=y*scale and G.mouse_y<(y+h)*scale end
local function button(x,y,w,h,label,active,help,disabled)
  local hover=inside(x,y,w,h);local key=x..':'..y
  if click and hover and not disabled then armed=key end
  local pressed=down and armed==key and hover and not disabled
  local fill='panel'
  if not disabled then
    if active then fill=pressed and 'accent_down' or (hover and 'accent_hover' or 'accent')
    else fill=pressed and 'pressed' or (hover and 'edge' or 'panel') end
  end
  box(x,y,w,h,fill)
  if pressed then box(x,y,w,2,'bg') end
  local offset=pressed and 1 or 0
  text(x+10+offset,y+(h-14)/2+offset,fit(label,w-20,13),disabled and 'muted' or (active and 'bg' or 'text'),13)
  if hover and help then tip=help end
  return released and armed==key and hover and not disabled
end
local function changed() dirty=true;status=nil;input_error=nil;if not drag then save() end end
local function fields_for()
  local fields={}
  local function add(key,x,y,w,h,disabled) fields[#fields+1]={key=key,x=x,y=y,w=w,h=h,disabled=disabled} end
  if cfg.timing==3 then add('ms',20,405,110,30)
  elseif cfg.timing==2 then add('bpm',296,405,96,30) end
  add('hold',20,474,62,28,cfg.shape==1);add('jitter',278,474,62,28)
  add('low',52,542,64,30);add('high',210,542,64,30);add('seed',414,542,110,30)
  return fields
end
local function start_edit(field)
  local s=tostring(cfg[field.key]):gsub('%.0$','')
  editor={key=field.key,text=s,cursor=#s,anchor=0,view_start=0}
  input_error=nil
end
local function commit_edit()
  if not editor then return true end
  local next_cfg,err=M.input_value(cfg,editor.key,editor.text)
  if not next_cfg then input_error=err;return false end
  cfg=next_cfg;editor=nil;changed();return true
end
local function field_text_width(s)
  G.setfont(1,'Arial',math.floor(13*scale));return G.measurestr(s)/scale
end
local function handle_input(char)
  local fields=fields_for();local target
  if click then
    for _,f in ipairs(fields) do if not f.disabled and inside(f.x,f.y,f.w,f.h) then target=f;break end end
    if editor and (not target or target.key~=editor.key) and not commit_edit() then
      blocked_gesture=true;armed=nil
    end
    if target and not blocked_gesture then
      if not editor or editor.key~=target.key then
        -- Decide on release: no movement opens the text editor, a drag changes the value.
        press={field=target,y=G.mouse_y,base=cfg[target.key],moved=false,fine=(G.mouse_cap&4)~=0}
      else
        local offset=math.max(0,G.mouse_x/scale-target.x-8)
        local start=editor.view_start or 0;local pos=start
        for i=start+1,#editor.text do
          if offset<field_text_width(editor.text:sub(start+1,i))-field_text_width(editor.text:sub(i,i))/2 then break end
          pos=i
        end
        editor.cursor=pos;editor.anchor=pos
      end
      armed=nil;click=false
    end
  end
  if blocked_gesture then click=false;released=false end
  local read=0
  while char>0 and read<64 do
    if editor then
      local old_key=editor.key
      local shift=(G.mouse_cap&8)~=0
      local action=M.edit_key(editor,char,shift)
      if action=='cancel' then editor=nil;input_error=nil
      elseif action=='commit' then commit_edit()
      elseif action=='tab' then
        if commit_edit() then
          local enabled={};local index=1
          for _,f in ipairs(fields) do if not f.disabled then enabled[#enabled+1]=f;if f.key==old_key then index=#enabled end end end
          if #enabled>0 then start_edit(enabled[(index-1+(shift and -1 or 1))%#enabled+1]) end
        end
      else input_error=nil end
    elseif char==27 then save();G.quit();return false end
    read=read+1;char=G.getchar()
    if char<0 then save();G.quit();return false end
  end
  return true
end
local function field_gestures()
  local fine=(G.mouse_cap&4)~=0
  if press then
    if down then
      local key=press.field.key
      if fine~=press.fine then press.base=cfg[key];press.y=G.mouse_y;press.fine=fine end
      local dy=(press.y-G.mouse_y)/scale
      if not press.moved and math.abs(dy)>=3 then press.moved=true;press.y=G.mouse_y;dy=0;drag='field' end
      if press.moved then
        local v=M.drag_value(cfg,key,press.base,dy*(fine and M.FINE or 1))
        if v and v~=cfg[key] then cfg[key]=v;changed() end
      end
    else
      if not press.moved then start_edit(press.field) end
      press=nil
    end
  end
  local wheel=G.mouse_wheel or 0
  if wheel~=0 then
    G.mouse_wheel=0
    if press or down then return end
    for _,f in ipairs(fields_for()) do
      if not f.disabled and inside(f.x,f.y,f.w,f.h) and not (editor and editor.key==f.key) then
        if wheel_key~=f.key then wheel_key=f.key;wheel_acc=0 end
        wheel_acc=wheel_acc+wheel
        local notches=wheel_acc>0 and math.floor(wheel_acc/120) or -math.floor(-wheel_acc/120)
        if notches~=0 then
          wheel_acc=wheel_acc-notches*120
          local v=M.wheel_value(cfg,f.key,notches,fine)
          if v and v~=cfg[f.key] then cfg[f.key]=v;changed() end
        end
        break
      end
    end
  end
end
local function number_field(f)
  local focused=editor and editor.key==f.key
  box(f.x,f.y,f.w,f.h,focused and (input_error and 'warn' or 'accent') or 'edge')
  box(f.x+1,f.y+1,f.w-2,f.h-2,'panel')
  local s=focused and editor.text or tostring(cfg[f.key]):gsub('%.0$','')
  local start=0
  if focused then
    start=math.min(editor.view_start or 0,editor.cursor)
    while start<editor.cursor and field_text_width(s:sub(start+1,editor.cursor))>f.w-18 do start=start+1 end
    editor.view_start=start
  end
  local visible=fit(s:sub(start+1),f.w-16,13)
  if focused then
    local a,b=math.min(editor.cursor,editor.anchor),math.max(editor.cursor,editor.anchor)
    a=clamp(a-start,0,#visible);b=clamp(b-start,0,#visible)
    if b>a then
      local left=field_text_width(visible:sub(1,a));local width=field_text_width(visible:sub(a+1,b))
      box(f.x+8+left,f.y+5,width,f.h-10,'selection')
    end
  end
  text(f.x+8,f.y+(f.h-14)/2,visible,f.disabled and 'muted' or 'text',13)
  if focused and math.floor(R.time_precise()*2)%2==0 then
    local offset=field_text_width(s:sub(start+1,editor.cursor))
    box(f.x+8+offset,f.y+6,1,f.h-12,'accent')
  end
  if inside(f.x,f.y,f.w,f.h) and not f.disabled then
    tip=focused and 'Enter: apply  /  Esc: cancel  /  Tab: next field.'
      or 'Drag up/down or scroll to change (hold Cmd/Ctrl for fine). Click to type.'
  end
end
local function slider(key,x,y,w)
  local max=key=='jitter' and 90 or 100
  local f=cfg[key]/max
  box(x,y+6,w,3,'edge');box(x,y+6,w*f,3,'accent');box(x+w*f-3,y,6,15,'accent')
  if click and inside(x-4,y-5,w+8,25) then drag=key end
  if drag==key and down then
    local n=math.floor(clamp((G.mouse_x/scale-x)/w,0,1)*max+0.5)
    if cfg[key]~=n then cfg[key]=n;changed() end
  end
end
local divisions={{'4 whole notes',16},{'2 whole notes',8},{'1/1 note',4},{'1/2 note',2},{'1/4 note',1},
  {'1/8 note',0.5},{'1/16 note',0.25},{'1/32 note',0.125},{'1/64 note',0.0625},
  {'1/4 dotted',1.5},{'1/8 dotted',0.75},{'1/16 dotted',0.375},
  {'1/4 triplet',2/3},{'1/8 triplet',1/3},{'1/16 triplet',1/6}}
local function division_name()
  for _,d in ipairs(divisions) do if math.abs(cfg.qn-d[2])<1e-8 then return d[1] end end
  return cfg.qn..' quarter notes'
end
local function refresh()
  local proj=R.EnumProjects(-1,'')
  local state=R.GetProjectStateChangeCount(proj);local env=R.GetSelectedEnvelope(proj)
  local a,b=R.GetSet_LoopTimeRange2(proj,false,false,0,0,false)
  local scale_key,volume_key='',''
  if env and R.ValidatePtr2(proj,env,'TrackEnvelope*') then
    scale_key=tostring(R.GetEnvelopeScalingMode(env))
    if ctx and ctx.env==env and ctx.volume then volume_key=tostring(M.volume_maximum()) end
  end
  local key=tostring(a)..':'..tostring(b)..':'..scale_key..':'..volume_key
  if dirty or state~=laststate or env~=lastenv or proj~=lastproj or key~=cachekey then
    ctx,problem=M.context(proj);points=nil
    if ctx then points,problem=M.generate(cfg,ctx.a,ctx.b,M.map(proj)) end
    laststate,lastenv,lastproj,cachekey=state,env,proj,key;dirty=false
  end
end
local function plot()
  local x,y,w,h=20,123,504,118
  box(x,y,w,h,'panel')
  for i=1,3 do box(x,y+h*i/4,w,1,'edge') end
  for i=1,7 do box(x+w*i/8,y,1,h,'edge') end
  if not points then text(x+14,y+51,ctx and 'Preview unavailable. Check the message below.' or 'Select an envelope lane to preview.','muted',13);return end
  local a,b=ctx.a,ctx.b;color('accent')
  if #points<=4000 then
    local p=points[1];local px,py=x,y+h*(1-p.v)
    for i=2,#points do
      local q=points[i];local qx,qy=x+w*(q.t-a)/(b-a),y+h*(1-q.v)
      if p.shape==1 then G.line(px*scale,py*scale,qx*scale,py*scale);G.line(qx*scale,py*scale,qx*scale,qy*scale)
      else G.line(px*scale,py*scale,qx*scale,qy*scale) end
      px,py,p=qx,qy,q
    end
  else
    local previous=M.sample(points,a)
    for i=1,w do local v=M.sample(points,a+(b-a)*i/w);G.line((x+i-1)*scale,(y+h*(1-previous))*scale,(x+i)*scale,(y+h*(1-v))*scale);previous=v end
  end
  text(x+7,y+5,'100%','muted',10);text(x+7,y+h-16,'0%','muted',10)
end
local function generate()
  dirty=true;refresh()
  if not ctx or not points then status=problem or 'Select a target envelope.';return end
  local n,err,_,replaced=M.apply(ctx,points)
  if not n then input_error=err;return end
  history_serial=history_serial%1000000000000+1
  local name=(ctx.trackname or ''):gsub('[%c]',' ')
  if name=='' then name='Unnamed track' end
  M.history_push(history,cfg,history_serial,os.time(),name)
  save_history();newseed();changed();refresh()
  status=err or ((replaced or 0)>0 and ('Replaced '..replaced..' automation item'..(replaced>1 and 's' or '')..'. Undo restores the previous item.')
    or 'Created automation item. Edit Amplitude / Start offset in its properties.')
end
local function history_panel()
  box(540,20,1,553,'edge')
  text(556,26,'RECENT PATTERNS','text',13)
  text(556,51,'Click to recall','muted',11);text(687,51,#history..'/10','muted',10)
  if #history==0 then text(556,97,'No history yet.','muted',12) end
  for i,record in ipairs(history) do
    local name=record.trackname or 'Previous pattern'
    if button(556,83+(i-1)*48,164,42,name,M.same_pattern(cfg,record.cfg),name) then
      cfg=copy(record.cfg);changed();refresh()
      status='Recalled: '..name..'. Press Generate to apply.'
    end
  end
end
-- Exact RGBA pixels from the user's brand-logo-v3 dark-backed PNG (128px).
-- Embedding pixels keeps deployment to a single Lua file; no image is edited.
local LOGO_RLE=[=[CCCCCC42:1 CCCCCC8D:1 CBCBCB80:1 CCCCCC82:54 CDCDCD82:68 CFCFCF80:1 C8C8C88D:1 9A9A9A42:1 E1E1E182:1 F3F3F3FF:1 E1E1E1FA:1 E1E1E1FF:14 E2E2E2FF:40 E3E3E3FF:1 E2E2E2FF:1 E3E3E3FF:25 E4E4E4FF:18 E5E5E5FF:3 E4E4E4FF:1 E5E5E5FF:19 E7E7E7FA:1 F0F0EFFF:1 A8A8A682:1 D0D0D07F:1 DEDEDEFF:1 D1D1D1F5:1 D1D1D1FA:1 D0D0D0FA:1 D1D0D0FA:1 D1D1D0FA:4 D0D0D0FA:6 D1D1D1FA:43 D2D2D2FA:25 D3D3D3FA:21 D4D4D4FA:18 D5D5D5FA:2 D7D7D7F5:1 DADADAFF:1 9C9C9A7F:1 CFCFCF82:1 E2E2E2FF:1 D1D1D1FA:1 D2D2D2FF:1 D4D4D5FF:6 D5D5D5FF:6 D6D6D6FF:41 D6D6D7FF:1 D7D7D7FF:25 D8D8D8FF:21 D8D9D9FF:10 D9D9D9FF:9 D6D6D6FF:1 D4D4D4FF:1 D7D7D7FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D3D3D3FA:1 C5C5C5FF:1 797875FF:1 6B6A65FF:1 6F6E69FF:1 6E6D68FF:3 6E6D69FF:5 6E6E69FF:32 6F6E6AFF:56 6F6F6AFF:11 706F6BFF:8 6E6D69FF:1 B2B1B0FF:1 D9D9D9FF:1 D6D6D6FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D4D5D5FA:1 BCBBBBFF:1 33312BFF:1 17150EFF:1 1D1B14FF:1 1C1A13FF:115 1B1912FF:1 959492FF:1 DCDCDCFF:1 D5D5D5FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D4FA:1 BDBDBCFF:1 3B3A34FF:1 201E17FF:1 25231CFF:1 24221BFF:8 24221CFF:107 25241DFF:1 9A9996FF:1 DBDBDCFF:1 D5D5D5FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D4FA:1 BDBDBCFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999896FF:1 DBDCDCFF:1 D5D5D5FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D4FA:1 BDBDBCFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999896FF:1 DCDCDCFF:1 D5D5D5FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D4FA:1 BDBDBCFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DCDCDDFF:1 D5D5D5FA:1 DFDEDEFF:1 9C9A9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D4FA:1 BDBDBCFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DCDCDDFF:1 D5D5D5FA:1 DFDFDEFF:1 9C9C9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DCDCDCFF:1 D6D6D6FA:1 E0DFDFFF:1 9C9C9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 CFCFCF82:1 E1E1E1FF:1 D4D4D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 D1D1D182:1 E1E1E1FF:1 D4D4D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 DFDFDFFF:1 9C9C9982:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0DFDFFF:1 9C9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0DFDFFF:1 9C9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BDBDBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0DFDFFF:1 9C9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0DFDFFF:1 9C9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 999996FF:1 DDDDDDFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DDDDDEFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DDDDDEFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DDDDDEFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DDDDDEFF:1 D6D6D6FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DDDDDEFF:1 D7D7D7FA:1 E1E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E0E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E0E0FF:1 9E9C9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E1E0FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E1E0FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9997FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E1E0FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E1E0FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E1E0FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDEFF:1 D7D7D7FA:1 E1E1E0FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDFFF:1 D7D7D7FA:1 E1E1E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDFFF:1 D7D7D7FA:1 E1E1E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDFFF:1 D7D7D7FA:1 E1E1E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDEDFFF:1 D8D8D8FA:1 E1E1E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E1E1E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 BEBEBDFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D6FA:1 BEBEBEFF:1 3A3832FF:1 1F1C15FF:1 24221BFF:1 23211AFF:115 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D6FA:1 BEBEBEFF:1 3A3832FF:1 1E1C15FF:1 25231CFF:1 24221BFF:4 23211AFF:6 23211BFF:1 24221BFF:4 23211AFF:100 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D6FA:1 BEBEBEFF:1 3B3933FF:1 1F1C15FF:1 22201AFF:1 201D16FF:1 1F1D16FF:1 201D16FF:1 201E17FF:1 211F18FF:1 222019FF:1 23211AFF:1 25231CFF:1 23211AFF:1 222019FF:1 211E17FF:1 201E17FF:1 1F1D16FF:1 201E16FF:1 211F18FF:1 23211AFF:1 24221BFF:1 23211AFF:98 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D6FA:1 BEBEBDFF:1 36352FFF:1 1E1C15FF:1 2F2D26FF:1 373630FF:1 43413CFF:1 51504BFF:1 5D5B57FF:1 64625EFF:1 676662FF:1 696864FF:1 6C6B67FF:1 696764FF:1 676662FF:1 63625DFF:1 595752FF:1 494742FF:1 3A3731FF:1 2C2A23FF:1 211F18FF:1 1F1D16FF:1 222019FF:1 24221BFF:1 23211BFF:1 23211AFF:95 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E2E2E2FF:1 D5D5D5FA:1 C2C2C1FF:1 63625EFF:1 65645FFF:1 7A7976FF:1 868683FF:1 8B8986FF:1 8D8C89FF:1 8F8E8CFF:1 908F8DFF:2 8F8F8CFF:1 8F8E8CFF:1 8F8F8CFF:1 90908DFF:1 90908EFF:1 8E8D8BFF:1 8C8B88FF:1 868683FF:1 787773FF:1 62605CFF:1 43413BFF:1 292720FF:1 1F1D16FF:1 222019FF:1 24221BFF:1 23211AFF:94 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E3E3E3FF:1 D4D4D5FA:1 CBCBCBFF:1 969593FF:1 8E8D8AFF:1 8D8C8AFF:1 8B8A88FF:1 8A8986FF:1 888785FF:2 888684FF:1 888785FF:4 888684FF:1 878684FF:1 888785FF:1 898886FF:1 8B8A88FF:1 8D8C8AFF:1 8F8F8CFF:1 8A8986FF:1 74736FFF:1 4B4A44FF:1 28261FFF:1 1F1D16FF:1 24221BFF:2 23211AFF:92 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 91908DFF:1 858582FF:1 888785FF:2 888885FF:2 888886FF:8 888885FF:2 888785FF:1 878785FF:1 878784FF:1 898886FF:1 8D8C8AFF:1 8C8B88FF:1 71706CFF:1 3F3D37FF:1 211F18FF:1 222019FF:1 24221BFF:1 23211AFF:91 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 908F8DFF:1 868683FF:1 888885FF:17 888784FF:1 878683FF:1 888784FF:1 8D8C89FF:1 878683FF:1 5B5A55FF:1 292720FF:1 201E17FF:1 24221BFF:1 23211AFF:90 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E1FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 908F8CFF:1 858481FF:1 878683FF:20 868582FF:1 888784FF:1 8D8C89FF:1 706F6BFF:1 33322BFF:1 1F1D16FF:1 24221BFF:1 23211AFF:89 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 8F8E8CFF:1 858381FF:1 878783FF:1 878683FF:20 868582FF:2 8D8C89FF:1 7B7A77FF:1 3A3732FF:1 1F1D16FF:1 24221BFF:1 23211AFF:88 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 8F8E8CFF:1 858381FF:1 878783FF:1 878683FF:22 858481FF:1 8B8A87FF:1 7E7C7AFF:1 383630FF:1 1F1D16FF:1 24221BFF:1 23211AFF:87 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 8F8E8BFF:1 848380FF:1 868582FF:24 848380FF:1 8A8986FF:1 797774FF:1 312F28FF:1 211F17FF:1 24221BFF:1 23211AFF:86 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 8E8D8BFF:1 83827FFF:1 858481FF:25 83827FFF:1 8B8A88FF:1 6B6A66FF:1 25231DFF:1 222019FF:1 23211AFF:86 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8D8C8AFF:1 82817EFF:1 848380FF:26 83827FFF:1 8A8986FF:1 52514BFF:1 1F1D16FF:1 24221BFF:1 23211AFF:85 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8D8C8AFF:1 81807DFF:1 83827FFF:26 82817EFF:1 868582FF:1 7F7E7CFF:1 34332DFF:1 201E17FF:1 24221BFF:1 23211AFF:84 23221AFF:1 9A9A97FF:1 DEDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 CACACAFF:1 8D8C89FF:1 81807DFF:1 83827FFF:27 82817EFF:1 8A8885FF:1 605F5AFF:1 211F18FF:1 23211AFF:85 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8C8B88FF:1 81807DFF:1 83827FFF:27 82827EFF:1 848380FF:1 817F7CFF:1 383630FF:1 201E17FF:1 24221BFF:1 23211AFF:83 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8B8A88FF:1 807F7CFF:1 82817EFF:28 81807DFF:1 888784FF:1 5C5B56FF:1 201E17FF:1 24221BFF:1 23211AFF:83 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E2E2E2FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8B8A87FF:1 807F7CFF:1 82817FFF:1 82817EFF:27 81807DFF:1 858481FF:1 797874FF:1 2F2D26FF:1 211F18FF:1 24221BFF:1 23211AFF:82 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E3E2E2FF:1 9E9E9C82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8A8986FF:1 7F7E7BFF:1 81807EFF:1 81807DFF:28 807F7CFF:1 858481FF:1 494843FF:1 1E1C15FF:1 24221BFF:1 23211AFF:82 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E3E2E2FF:1 9E9E9C82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 8A8986FF:1 7E7D79FF:1 807F7DFF:1 807F7CFF:28 7F7E7AFF:1 858481FF:1 676561FF:1 23211AFF:84 23221AFF:1 9A9A97FF:1 DFDFDFFF:1 D8D8D8FA:1 E3E2E2FF:1 9E9E9C82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 898885FF:1 7E7D79FF:1 81807DFF:1 807F7CFF:28 7F7E7BFF:1 82817EFF:1 7B7976FF:1 32302AFF:1 201E17FF:1 24221BFF:1 23211AFF:17 23221BFF:4 23211AFF:60 23221AFF:1 9B9B98FF:1 DFDFE0FF:1 D9D9D9FA:1 E3E2E2FF:1 9E9E9C82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 898885FF:1 7E7D79FF:1 81807DFF:1 807F7CFF:29 7F7E7BFF:1 848280FF:1 484641FF:1 1F1D15FF:1 24221BFF:1 23211AFF:9 24221BFF:4 23211AFF:2 222019FF:2 211F18FF:4 222019FF:2 23211AFF:1 24221BFF:5 23211AFF:52 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E2E2FF:1 9E9E9C82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 898885FF:1 7D7C79FF:1 7F7F7CFF:1 7F7E7BFF:29 7E7D7AFF:1 848380FF:1 62605CFF:1 222018FF:1 23211AFF:6 24221BFF:3 222019FF:1 201E17FF:1 1F1D16FF:1 1E1C14FF:2 211F18FF:1 25221BFF:1 26251EFF:1 292720FF:1 2A2821FF:4 282620FF:1 26241DFF:1 23211AFF:1 201E17FF:1 1D1B14FF:1 1E1C15FF:1 201E16FF:1 211F18FF:1 23211AFF:1 24221BFF:3 23211AFF:48 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D1D1D182:1 E4E4E4FF:1 D5D5D5FA:1 C9C9C9FF:1 888885FF:1 7C7B77FF:1 7F7F7BFF:1 7E7E7AFF:29 7D7D79FF:1 80807CFF:1 767571FF:1 2D2C25FF:1 211F18FF:1 23211BFF:1 24221BFF:3 222019FF:1 201E16FF:1 1E1C15FF:1 201E17FF:1 28261FFF:1 312F29FF:1 3F3E38FF:1 4D4C46FF:1 5A5953FF:1 64635EFF:1 6D6C68FF:1 73726FFF:1 7A7975FF:1 7C7B77FF:4 777673FF:1 72706DFF:1 6A6965FF:1 605F5BFF:1 55544FFF:1 484741FF:1 393730FF:1 2B2A23FF:1 23211BFF:1 1E1C15FF:1 1F1D16FF:1 211F18FF:1 23211AFF:1 24221BFF:2 23211AFF:45 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D1D1D182:1 E3E3E3FF:1 D5D5D5FA:1 C9CAC9FF:1 878784FF:1 7C7B76FF:1 7F7E7AFF:1 7E7D79FF:31 817F7CFF:1 43413BFF:1 201E17FF:1 24221BFF:1 211F18FF:1 1E1C15FF:1 1F1D16FF:1 28261FFF:1 393730FF:1 4E4D48FF:1 62615CFF:1 757470FF:1 83827FFF:1 8A8986FF:1 8E8E8BFF:1 91908EFF:1 908F8DFF:1 8F8E8CFF:1 8F8E8BFF:1 8E8D8BFF:6 8F8E8BFF:1 8F8F8CFF:1 91908DFF:1 908F8DFF:1 8D8B88FF:1 878683FF:1 7D7C79FF:1 6C6B66FF:1 585651FF:1 413F39FF:1 2D2B24FF:1 222018FF:1 1E1C15FF:1 211F18FF:1 24221BFF:14 23211BFF:1 23211AFF:30 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D1D1D182:1 E3E3E3FF:1 D5D5D5FA:1 CAC9C9FF:1 888784FF:1 7C7B76FF:1 7F7E7AFF:1 7E7D79FF:27 7E7C79FF:2 7E7D79FF:1 7D7C78FF:1 83827EFF:1 5D5B56FF:1 1C1A13FF:1 211F18FF:1 2D2B24FF:1 44423DFF:1 5F5E59FF:1 767571FF:1 868683FF:1 8E8C8AFF:1 908F8DFF:1 8D8D8BFF:1 8B8A88FF:1 8A8987FF:1 898885FF:1 888785FF:14 898885FF:1 8B8A88FF:1 8D8C8AFF:1 8F8E8CFF:2 8A8987FF:1 7D7C79FF:1 666561FF:1 4A4842FF:1 2F2D26FF:1 1F1D16FF:1 1D1B14FF:1 1F1D15FF:1 1F1D16FF:8 1E1C15FF:2 1F1D16FF:1 211F18FF:1 23211AFF:1 24221BFF:1 23211AFF:28 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D1D1D182:1 E4E3E3FF:1 D5D5D5FA:1 CACACAFF:1 878683FF:1 7A7975FF:1 7E7D79FF:1 7D7C78FF:27 7E7D79FF:2 7C7B77FF:1 7A7975FF:1 7D7C79FF:1 787774FF:1 4D4B45FF:1 61605BFF:1 7D7C79FF:1 8B8A87FF:1 8F8E8CFF:1 8C8C89FF:1 8A8987FF:1 888785FF:1 878684FF:1 888784FF:1 888785FF:2 898885FF:15 888785FF:3 888784FF:1 888785FF:1 898986FF:1 8A8987FF:1 8C8B89FF:1 898986FF:1 7E7D7AFF:1 64635FFF:1 474540FF:1 42403AFF:1 4D4B46FF:1 585651FF:1 5E5D59FF:1 63625EFF:3 62615CFF:1 5D5B56FF:1 52504BFF:1 44423CFF:1 36342EFF:1 2A2821FF:1 211E17FF:1 1E1C15FF:1 211F18FF:1 24221BFF:2 23211AFF:25 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D3D3D382:1 E4E4E4FF:1 D5D5D5FA:1 CACAC9FF:1 868583FF:1 7A7976FF:1 7E7D7AFF:1 7D7C79FF:25 7D7D7AFF:1 7D7B78FF:1 7A7976FF:1 797875FF:1 7E7C79FF:1 898885FF:1 989795FF:1 A8A7A6FF:1 989896FF:1 8B8A88FF:2 878784FF:1 868582FF:1 878683FF:3 888784FF:2 888783FF:17 888784FF:3 868582FF:1 858481FF:1 868582FF:1 8C8A88FF:1 949391FF:1 A09E9DFF:1 AAA9A9FF:1 B3B3B2FF:1 B2B1B0FF:1 A7A6A5FF:1 969693FF:1 8D8D8AFF:1 8F8E8CFF:1 91908EFF:1 908F8DFF:2 918F8EFF:1 908F8DFF:1 8E8E8BFF:1 8D8C89FF:1 868582FF:1 777673FF:1 63625EFF:1 484640FF:1 2F2D26FF:1 201E17FF:1 1F1D16FF:1 23211AFF:1 24221BFF:1 23211AFF:23 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D3D3D382:1 E4E4E4FF:1 D5D5D5FA:1 CAC9C9FF:1 868582FF:1 797875FF:1 7D7C79FF:1 7C7B78FF:22 7D7C79FF:2 7B7A77FF:1 7A7976FF:1 7B7976FF:1 83827FFF:1 92918FFF:1 A2A19FFF:1 ACACAAFF:1 AEAEACFF:1 AFAFADFF:1 A2A09FFF:1 858481FF:1 868582FF:1 878683FF:25 858481FF:1 858380FF:1 8B8A87FF:1 979794FF:1 A4A4A2FF:1 ADADABFF:1 B3B2B1FF:1 B4B3B1FF:1 B3B2B1FF:1 B1B1AFFF:1 B2B2B0FF:1 B4B4B2FF:1 B1B0AEFF:1 9F9F9DFF:1 8B8A87FF:1 868582FF:1 888785FF:4 898886FF:1 8A8987FF:1 8B8A88FF:1 8E8D8BFF:1 908F8DFF:1 8D8C89FF:1 7E7D79FF:1 61605BFF:1 3D3C36FF:1 23211AFF:1 1F1D16FF:1 23211AFF:1 24221BFF:1 23211AFF:21 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 9E9E9A82:1 D3D3D382:1 E4E4E4FF:1 D5D5D5FA:1 CAC9C9FF:1 868582FF:1 797875FF:1 7D7C79FF:1 7C7B78FF:19 7C7B79FF:2 7B7A77FF:1 797875FF:1 787774FF:1 7E7D7AFF:1 8A8987FF:1 9B9A98FF:1 A9A9A7FF:1 AEAEACFF:1 ADADABFF:1 ABABA9FF:1 AAAAA8FF:1 ABABA9FF:1 AAA9A7FF:1 8C8B88FF:1 848380FF:1 868582FF:21 878683FF:2 848380FF:2 8E8C8AFF:1 9E9C9BFF:1 ACABABFF:1 B2B2B0FF:1 B3B3B2FF:1 B1B1B0FF:1 B0B0AEFF:1 AFAFAEFF:1 B0AFAEFF:3 AFAFAEFF:1 B0B0AFFF:1 B3B2B1FF:1 ABAAA9FF:1 949491FF:1 868582FF:1 888785FF:1 888885FF:4 888785FF:1 878784FF:2 888785FF:1 8B8B88FF:1 8E8E8BFF:1 888784FF:1 6C6A66FF:1 403E39FF:1 22201AFF:1 201E17FF:1 24221BFF:1 23211AFF:20 23221AFF:1 9B9B98FF:1 E0E0E0FF:1 D9D9D9FA:1 E3E3E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D6D6D6FA:1 C9C9C9FF:1 83827FFF:1 787773FF:1 7C7B78FF:1 7B7A77FF:2 7A7977FF:1 7A7976FF:10 7B7A77FF:4 7A7976FF:2 797874FF:1 787774FF:1 7B7A77FF:1 858481FF:1 959492FF:1 A4A3A1FF:1 ABABA9FF:1 ADADABFF:1 ABABABFF:1 AAAAA8FF:2 AAAAA9FF:1 ABAAA9FF:2 ADACABFF:1 979694FF:1 82817EFF:1 858481FF:21 83827FFF:2 8D8C8AFF:1 A09F9DFF:1 AEAEADFF:1 B2B2B1FF:1 B1B1B0FF:1 AFAFAEFF:3 B0B0AFFF:6 AFAFAEFF:2 B1B1B0FF:1 B0B0AFFF:1 9C9A98FF:1 878683FF:2 888784FF:6 878784FF:1 878683FF:1 868683FF:1 888784FF:1 8C8C89FF:1 888784FF:1 676661FF:1 37352EFF:1 1F1D16FF:1 222019FF:1 24221BFF:1 23211AFF:18 23221AFF:1 9B9A98FF:1 E0E0E0FF:1 D9D9D9FA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D6D6D6FA:1 CBCBCAFF:1 878683FF:1 767571FF:1 777773FF:1 787673FF:1 797875FF:2 7A7976FF:3 7A7977FF:1 7A7A77FF:2 7A7976FF:4 797875FF:2 787774FF:1 767572FF:1 787774FF:1 7B7A77FF:1 848381FF:1 91908EFF:1 9F9F9CFF:1 A9A9A7FF:1 ADACABFF:1 ABAAA9FF:1 AAA9A8FF:1 A9A8A7FF:2 AAA9A8FF:4 AAA8A7FF:1 ACABAAFF:1 A1A19FFF:1 848380FF:1 83827FFF:19 82817EFF:1 81817DFF:1 8A8986FF:1 9E9D9CFF:1 ADADACFF:1 B1B1AFFF:1 AFAFADFF:1 AEAEADFF:1 AEAEACFF:1 AFAEADFF:11 AEAEADFF:1 AFAEADFF:1 B1B1B0FF:1 A1A09EFF:1 888784FF:1 868482FF:1 878683FF:1 878583FF:8 868482FF:1 878683FF:1 8D8B89FF:1 82817EFF:1 55534EFF:1 27251FFF:1 201D16FF:1 24221BFF:1 23211AFF:17 23221AFF:1 9B9A98FF:1 E0E0E0FF:1 D9D9D9FA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 A9A8A6FF:1 979694FF:1 8D8C89FF:1 848380FF:1 7D7C79FF:1 797875FF:1 787774FF:1 787773FF:1 777672FF:2 777572FF:2 777672FF:2 787774FF:1 797874FF:1 7A7975FF:1 7E7C79FF:1 83827FFF:1 8C8B88FF:1 979593FF:1 A1A09EFF:1 A9A8A6FF:1 ADACAAFF:1 ACABAAFF:1 A9A9A8FF:1 A9A8A7FF:2 AAA9A8FF:9 A9A9A8FF:1 8D8D89FF:1 81807DFF:1 83827FFF:17 81807DFF:1 848481FF:1 989795FF:1 ABABAAFF:1 B1B0AFFF:1 AEAEADFF:1 ADACABFF:1 AEADACFF:17 B2B1B1FF:1 A3A2A1FF:1 888783FF:1 858481FF:1 868582FF:9 868482FF:1 858481FF:1 878684FF:1 8B8A88FF:1 6E6E6AFF:1 36352EFF:1 1F1D15FF:1 24221BFF:2 23211AFF:15 23221AFF:1 9B9A98FF:1 E0E0E0FF:1 D9D9D9FA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CECECEFF:1 AFAEADFF:1 ABAAA9FF:1 ACABAAFF:1 A7A6A5FF:1 A4A3A1FF:1 9F9E9CFF:1 989895FF:1 949391FF:1 92908EFF:1 908F8DFF:1 8E8D8AFF:1 8E8D8BFF:1 908F8EFF:1 93928FFF:1 969593FF:1 9B9A98FF:1 A09E9DFF:1 A3A3A1FF:1 A7A6A5FF:1 ABABAAFF:1 ACAAA9FF:1 ABAAA9FF:1 AAA9A8FF:1 A8A7A6FF:2 A9A7A7FF:1 A9A8A7FF:10 A9A7A6FF:1 ABAAA9FF:1 999896FF:1 81807DFF:1 83827FFF:15 82817EFF:1 817F7DFF:1 8D8C8AFF:1 A5A4A2FF:1 B0AFAEFF:1 AEADADFF:1 ACABAAFF:1 ADACABFF:19 ACABAAFF:1 B1B0AFFF:1 A1A09EFF:1 858480FF:1 838380FF:1 848380FF:10 83827FFF:2 898885FF:1 7F7E7BFF:1 494842FF:1 211E17FF:1 222019FF:1 24221BFF:1 23211AFF:14 23221AFF:1 9B9A98FF:1 E0E0E0FF:1 D9D9D9FA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CECECEFF:1 ACABAAFF:1 A7A6A5FF:1 A8A8A6FF:1 A9A8A7FF:1 AAAAA8FF:1 ABAAA9FF:2 ABABA9FF:3 ABACAAFF:1 ABABAAFF:1 ABAAA9FF:1 ABABA9FF:1 ABAAA9FF:1 ABABA9FF:1 ABAAA9FF:1 AAAAA8FF:1 A9A8A7FF:1 A8A8A6FF:1 A8A7A6FF:2 A8A8A6FF:1 A9A8A7FF:14 AAA9A8FF:1 A4A3A2FF:1 858481FF:1 807F7CFF:1 81807DFF:11 82817EFF:2 7F7E7BFF:1 838280FF:1 9A9997FF:1 ADACABFF:1 AFAEADFF:1 ACACAAFF:2 ADADABFF:20 ADACABFF:1 ACACAAFF:1 B0AFAEFF:1 9E9D9BFF:1 83827FFF:13 81807DFF:1 858481FF:1 878583FF:1 595753FF:1 25231CFF:1 211F18FF:1 24221BFF:1 23211AFF:13 23221AFF:1 9B9A98FF:1 E0E0E0FF:1 D9D9D9FA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CECECEFF:1 ACABAAFF:1 A6A6A4FF:1 A7A7A5FF:5 A6A7A5FF:3 A7A7A5FF:1 A7A7A4FF:1 A7A7A5FF:1 A6A7A5FF:3 A7A7A5FF:21 A6A7A4FF:1 A9A9A7FF:1 91908EFF:1 7D7C79FF:1 81807DFF:11 807F7CFF:1 7E7D7AFF:1 8B8B88FF:1 A5A4A3FF:1 AFAFADFF:1 ADADABFF:1 ACACAAFF:1 ADADABFF:24 ACACAAFF:1 AFAEAEFF:1 979795FF:1 80807CFF:1 83827FFF:12 81807DFF:1 82817EFF:1 898885FF:1 64635EFF:1 292721FF:1 211F18FF:1 24221BFF:1 23211AFF:12 23221AFF:1 9B9A98FF:1 E0E0E0FF:1 D9D9D9FA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 ACABAAFF:1 A4A4A2FF:1 A6A5A3FF:35 A5A4A2FF:1 A8A8A6FF:1 A09F9EFF:1 81817DFF:1 7F7E7BFF:1 807F7CFF:8 81807DFF:1 7D7C79FF:1 80807CFF:1 969693FF:1 ABABA9FF:1 ADADABFF:1 AAABA8FF:1 ABABA9FF:27 ACACAAFF:2 8E8E8BFF:1 807F7BFF:1 82817EFF:12 81807DFF:2 888784FF:1 6B6A66FF:1 2E2C25FF:1 201E17FF:1 24221BFF:1 23211AFF:11 23221AFF:1 9B9A98FF:1 E0E0E1FF:1 DADADAFA:1 E4E4E3FF:1 A0A09C82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 ACABAAFF:1 A5A4A2FF:1 A6A5A3FF:37 A7A7A5FF:1 8D8C8AFF:1 7D7C79FF:1 807F7CFF:1 7F7E7BFF:7 7C7C78FF:1 888784FF:1 A1A09EFF:1 ADADABFF:1 ABABAAFF:1 AAAAA9FF:1 ABABAAFF:28 AAAAAAFF:1 ADADABFF:1 A7A6A4FF:1 868482FF:1 807F7CFF:1 81807DFF:13 7F7E7BFF:1 878683FF:1 6E6D69FF:1 2E2C26FF:1 201E17FF:1 24221BFF:1 23211AFF:10 23221AFF:1 9B9A98FF:1 E0E1E1FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 ACABAAFF:1 A5A4A2FF:1 A6A5A3FF:36 A6A4A2FF:1 A8A7A5FF:1 9D9C9BFF:1 7E7E7AFF:1 7E7D79FF:1 7F7E7AFF:4 7F7E7BFF:1 7D7C79FF:1 7E7D79FF:1 91918EFF:1 A9A8A7FF:1 ACACABFF:1 AAA9A8FF:1 AAAAA9FF:1 ABAAA9FF:30 AAA9A8FF:1 ADADABFF:1 9C9B99FF:1 7F7E7BFF:15 7E7D7AFF:1 858481FF:1 6D6C68FF:1 2E2C26FF:1 201F17FF:1 24221BFF:1 23211AFF:9 23221AFF:1 9B9A98FF:1 E0E1E1FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 AAAAA8FF:1 A5A3A2FF:1 A6A5A3FF:37 A5A4A3FF:1 A6A6A4FF:1 8B8B88FF:1 7B7A76FF:1 7E7D78FF:1 7D7C78FF:1 7E7D79FF:1 7D7C79FF:1 7B7A76FF:1 848380FF:1 9C9B99FF:1 ABAAAAFF:1 AAA9A8FF:1 A9A8A7FF:35 AAAAA8FF:1 8D8C8AFF:1 7D7C79FF:1 7F7E7BFF:14 7E7D7AFF:1 858481FF:1 6A6965FF:1 2B2922FF:1 211F18FF:1 24221BFF:1 23211AFF:8 23221AFF:1 9B9A98FF:1 E0E1E1FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 AAAAA8FF:1 A2A1A1FF:1 A4A3A3FF:37 A3A2A3FF:1 A6A5A4FF:1 9E9D9BFF:1 7F7E7BFF:1 7C7B78FF:1 7D7D79FF:1 7C7A77FF:1 7C7B77FF:1 8E8D8AFF:1 A5A4A3FF:1 ABAAA9FF:1 A9A7A6FF:1 A9A8A6FF:35 A8A7A5FF:1 ABAAA8FF:1 A3A2A0FF:1 81807CFF:1 7E7D7AFF:1 7F7E7BFF:13 7E7E7AFF:1 7D7D79FF:1 848380FF:1 64635FFF:1 27251EFF:1 222019FF:1 23211AFF:8 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCEFF:1 A9A9A7FF:1 A3A2A1FF:1 A4A3A2FF:39 A6A6A4FF:1 92908EFF:1 7A7976FF:2 81807EFF:1 999897FF:1 AAA9A8FF:1 AAA9A7FF:1 A8A8A6FF:2 A9A8A6FF:36 A8A7A6FF:1 ABAAA9FF:1 91918FFF:1 7C7B78FF:1 7E7F7AFF:1 7E7E7AFF:14 7D7D79FF:1 84827FFF:1 5B5A54FF:1 23211AFF:9 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCEFF:1 A8A8A7FF:1 A1A19FFF:1 A2A2A0FF:39 A3A3A1FF:1 A1A09EFF:1 83817FFF:1 8B8987FF:1 A4A3A2FF:1 AAAAA8FF:1 A8A7A6FF:1 A7A7A5FF:1 A8A8A6FF:39 A8A9A6FF:1 A3A3A2FF:1 81807EFF:1 7C7B77FF:1 7D7C78FF:14 7D7C77FF:2 81807DFF:1 4F4E48FF:1 211F17FF:1 23221AFF:1 23211AFF:6 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 A8A8A6FF:1 A1A19FFF:1 A2A2A0FF:38 A1A19FFF:1 A1A09EFF:1 A8A8A7FF:1 ADACABFF:1 A8A7A5FF:1 A7A7A5FF:1 A4A5A2FF:1 A5A5A3FF:41 A4A4A2FF:1 A8A8A6FF:1 91908EFF:1 7A7975FF:1 7D7C79FF:1 7C7B78FF:13 7C7C78FF:1 7C7B77FF:1 7E7D7AFF:1 7C7B78FF:1 403E39FF:1 201D16FF:1 24221BFF:1 23211AFF:5 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CECECEFF:1 A7A7A5FF:1 A1A19FFF:1 A2A2A0FF:37 A0A09EFF:1 A3A3A2FF:1 ADADACFF:1 B9B7B6FF:1 BDBBBBFF:1 AFAFADFF:1 A5A4A2FF:1 A6A5A3FF:43 A7A6A4FF:1 A0A09EFF:1 7D7D7AFF:1 7B7A77FF:16 7A7976FF:1 7F7D7AFF:1 74736FFF:1 32312AFF:1 201E17FF:1 24221BFF:1 23211AFF:4 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 A7A6A4FF:1 9F9F9DFF:1 A1A19FFF:35 A09F9EFF:1 A1A19FFF:1 A9A8A7FF:1 B5B4B3FF:1 BAB8B9FF:1 B9B8B7FF:1 B8B7B6FF:1 B8B7B7FF:1 ABAAA8FF:1 A5A3A1FF:1 A6A5A3FF:43 A7A7A5FF:1 8B8A88FF:1 787773FF:1 7A7976FF:16 797875FF:1 807F7CFF:1 656560FF:1 27251EFF:1 222019FF:1 23211AFF:4 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DADADAFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 A7A6A4FF:1 9F9E9CFF:1 A1A09EFF:32 A09F9DFF:1 A09E9DFF:1 A19F9EFF:1 A7A6A5FF:1 B2B2B1FF:1 B9B8B7FF:1 B9B8B8FF:1 B8B7B7FF:1 B8B8B7FF:2 B9B7B7FF:1 B6B5B4FF:1 A7A6A5FF:1 A4A3A2FF:1 A5A3A3FF:1 A4A3A2FF:40 A3A2A1FF:1 A6A5A4FF:1 9B9A98FF:1 7A7A76FF:1 7A7976FF:17 797875FF:1 807F7CFF:1 53514CFF:1 211F18FF:1 23211AFF:4 23221AFF:1 9C9B98FF:1 E1E1E2FF:1 DBDBDBFA:1 E5E5E4FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCFCFFF:1 A6A5A4FF:1 9F9E9CFF:1 A1A09EFF:30 A09F9DFF:1 9F9E9CFF:1 A09E9DFF:1 A6A5A4FF:1 B0AFAEFF:1 B8B7B6FF:1 B9B8B8FF:1 B8B8B7FF:6 B9B9B8FF:1 B3B2B1FF:1 A4A3A2FF:1 A2A2A1FF:1 A3A2A1FF:42 A4A3A2FF:1 84827FFF:1 787772FF:1 7A7976FF:1 7A7975FF:15 7A7974FF:1 7B7A76FF:1 7A7975FF:1 3D3B35FF:1 201E16FF:1 24221BFF:1 23211AFF:2 23221AFF:1 9C9B98FF:1 E2E2E2FF:1 DBDBDBFA:1 E5E5E5FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CFCECEFF:1 A6A5A4FF:1 9F9E9CFF:1 A0A09EFF:1 A09F9DFF:22 A1A09EFF:4 A09F9DFF:1 9F9E9CFF:2 A1A19FFF:1 A7A7A5FF:1 AFAFAEFF:1 B7B7B6FF:1 B8B8B7FF:1 B7B7B6FF:9 B8B8B7FF:1 B0B0AFFF:1 A2A2A0FF:42 A1A19FFF:1 A6A5A3FF:1 91908DFF:1 767571FF:1 797874FF:17 787773FF:1 7C7B78FF:1 6C6B67FF:1 2C2A23FF:1 211F18FF:1 24221BFF:1 23211AFF:1 23221AFF:1 9C9B98FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D5D5D5FA:1 CECECDFF:1 A4A4A2FF:1 9D9C9AFF:1 9F9E9CFF:24 9E9D9BFF:3 9F9E9CFF:1 A4A4A2FF:1 ABABA9FF:1 B3B3B1FF:1 B8B8B6FF:1 B8B8B7FF:1 B7B7B6FF:12 B9B9B7FF:1 AFAFADFF:1 A2A2A0FF:41 A2A29FFF:1 A4A4A2FF:1 9C9B99FF:1 7A7875FF:1 767571FF:1 777672FF:17 767571FF:1 7D7C79FF:1 55544FFF:1 222019FF:1 24221BFF:1 23211AFF:1 23221AFF:1 9C9B98FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E5E5E5FF:1 D6D6D6FA:1 CFCECEFF:1 A6A5A3FF:1 9D9C9AFF:2 9C9B99FF:1 9C9C9AFF:2 9D9C9AFF:1 9D9D9BFF:2 9E9D9BFF:5 9E9E9CFF:1 9E9D9BFF:3 9D9D9BFF:2 9D9C9AFF:1 9C9C9AFF:3 9D9C9AFF:1 9E9D9BFF:1 A1A19FFF:1 A5A5A3FF:1 ABABA9FF:1 B1B0AFFF:1 B6B5B4FF:1 B7B7B6FF:3 B6B6B5FF:2 B7B7B6FF:11 B6B6B5FF:1 B7B7B6FF:1 ACACABFF:1 A0A09EFF:1 A1A09FFF:1 A1A19FFF:40 A2A2A0FF:1 82817EFF:1 757370FF:1 777672FF:19 787773FF:1 3D3B35FF:1 201E17FF:1 24221BFF:1 23221AFF:1 9C9B98FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D1D1D1FF:1 B7B6B5FF:1 AFAFADFF:1 ABABAAFF:1 A7A7A5FF:1 A4A4A2FF:1 A1A19FFF:1 9F9E9CFF:1 9E9E9CFF:1 9D9D9CFF:1 9C9C9AFF:2 9D9C9AFF:1 9C9C9AFF:1 9B9B99FF:2 9C9B99FF:1 9C9C9AFF:1 9D9C9AFF:1 9D9D9BFF:1 9E9E9CFF:1 9F9E9CFF:1 A1A09EFF:1 A3A3A1FF:1 A8A7A5FF:1 ABABA9FF:1 B0B0AFFF:1 B4B3B2FF:1 B6B6B5FF:3 B5B5B4FF:1 B4B4B3FF:2 B5B5B4FF:14 B4B5B4FF:2 B6B6B5FF:1 ADADABFF:1 A09F9EFF:1 A09F9DFF:1 A1A09EFF:1 A19F9EFF:37 A19E9DFF:1 A3A2A1FF:1 8D8D8AFF:1 73726EFF:1 767573FF:1 767572FF:17 757471FF:1 7A7975FF:1 676662FF:1 292720FF:1 222019FF:1 24221BFF:1 9B9B98FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D1D1D1FF:1 B9B8B7FF:1 B6B5B4FF:1 B6B6B5FF:1 B5B5B4FF:2 B3B3B2FF:1 B2B1B0FF:1 B1B1AFFF:1 AFAFADFF:1 AEADACFF:1 ACABAAFF:1 ABAAA9FF:1 AAAAA8FF:2 AAA9A8FF:1 AAAAA8FF:1 ABAAA9FF:1 ADADABFF:1 AEAEACFF:1 AFAFADFF:1 B2B1B0FF:1 B2B2B1FF:1 B4B4B3FF:1 B5B5B4FF:1 B6B5B4FF:1 B7B6B5FF:1 B5B5B4FF:1 B4B4B3FF:1 B4B3B2FF:2 B4B4B3FF:20 B5B5B4FF:1 ADADABFF:1 A09F9EFF:1 A09E9DFF:1 A19F9EFF:37 A19E9EFF:1 A3A1A0FF:1 979794FF:1 757470FF:1 757471FF:19 747270FF:1 7A7976FF:1 4D4B46FF:1 201E17FF:1 24221BFF:1 9C9B99FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D1D1D1FF:1 B8B8B6FF:1 B4B3B2FF:1 B5B4B3FF:4 B5B5B4FF:1 B6B5B4FF:5 B5B5B4FF:4 B6B5B4FF:5 B5B4B3FF:3 B5B4B2FF:1 B5B4B3FF:26 B5B5B4FF:1 AEAEADFF:1 A0A09DFF:1 9E9E9BFF:1 9F9F9DFF:1 9F9E9CFF:37 9E9D9CFF:1 7C7A77FF:1 73716EFF:1 757370FF:18 74726FFF:1 767572FF:1 71706CFF:1 323029FF:1 211F18FF:1 9C9C99FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B7B7B6FF:1 B4B3B2FF:1 B5B4B3FF:3 B5B3B3FF:4 B5B3B2FF:1 B5B3B3FF:12 B5B4B3FF:29 B5B3B3FF:1 B6B5B4FF:1 B0AFAFFF:1 A2A29FFF:1 9C9C9AFF:1 9E9E9CFF:1 9D9D9BFF:36 9F9F9DFF:1 848380FF:1 71706CFF:1 757470FF:1 74736FFF:18 73726EFF:1 7A7975FF:1 585752FF:1 222019FF:1 9C9C99FF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B7B6B6FF:1 B3B3B1FF:1 B4B4B2FF:50 B4B3B2FF:1 B5B5B3FF:1 B3B2B1FF:1 A5A4A3FF:1 9C9C9AFF:2 9D9D9BFF:34 9D9D9AFF:1 9F9F9DFF:1 8D8C89FF:1 706F6BFF:1 73726EFF:20 74736FFF:2 36342EFF:1 989794FF:1 E3E3E3FF:1 DBDBDBFA:1 E6E6E6FF:1 A2A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B5B6B4FF:1 B2B2B0FF:1 B3B3B1FF:52 B4B3B2FF:2 AAA9A8FF:1 9D9C9BFF:1 9B9B99FF:1 9D9D9BFF:1 9D9C9AFF:33 9E9E9CFF:1 949391FF:1 73726EFF:1 71706CFF:1 72716DFF:19 71706CFF:1 777672FF:1 5A5954FF:1 9D9C9AFF:1 E2E2E2FF:1 DBDBDBFA:1 E6E5E5FF:1 A0A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B5B5B4FF:1 B0B0AFFF:1 B1B1B0FF:54 B4B4B2FF:1 AEAEACFF:1 A19F9EFF:1 9A9997FF:1 9C9B99FF:1 9D9C9AFF:1 9C9B99FF:31 9D9C9AFF:1 9A9997FF:1 777672FF:1 6F6E6AFF:1 71706CFF:21 6E6D6AFF:1 B1B1B0FF:1 DFDFDFFF:1 DCDCDCFA:1 E6E6E6FF:1 A2A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B5B5B4FF:1 AFAFAEFF:1 B0B0AFFF:55 B1B1B0FF:1 B0B0AFFF:1 A6A5A4FF:1 9B9A99FF:1 999996FF:1 9A9A97FF:1 9B9A98FF:31 9C9B99FF:1 7D7C78FF:1 6E6D69FF:1 706F6BFF:21 6E6D69FF:1 B6B6B5FF:1 DFDFDFFF:1 DCDCDCFA:1 E6E6E6FF:1 A2A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B5B4B3FF:1 AFAFAEFF:1 B0B0AFFF:55 B0AFAFFF:1 B0B0AFFF:1 B1B1B0FF:1 ACABAAFF:1 A09F9DFF:1 989895FF:1 999896FF:1 9A9997FF:30 9C9B99FF:1 84827FFF:1 6C6B67FF:1 706F6BFF:1 6F6E6AFF:20 6D6B67FF:1 B5B5B4FF:1 DFDFDFFF:1 DCDCDCFA:1 E6E6E6FF:1 A2A09E82:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B5B4B3FF:1 AFAFAEFF:1 B0B0AFFF:58 B1B1B0FF:1 B0B0AEFF:1 A7A6A5FF:1 9C9C99FF:1 989795FF:2 999896FF:27 989795FF:1 9B9A99FF:1 888785FF:1 6D6C68FF:1 71706CFF:1 706F6BFF:20 6D6B67FF:1 B5B5B3FF:1 DFDFDFFF:1 DCDCDCFA:1 E6E6E6FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D1FF:1 B4B3B3FF:1 B0AFAEFF:1 B1B0AFFF:59 B0B0AFFF:1 B2B1B0FF:1 AEAEACFF:1 A3A2A1FF:1 999996FF:1 979694FF:1 989795FF:1 989895FF:25 989894FF:1 9A9A97FF:1 8E8D8AFF:1 6F6E6AFF:1 6E6D69FF:21 6C6A66FF:1 B5B5B3FF:1 DFDFDFFF:1 DCDCDCFA:1 E6E6E6FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B3B2B1FF:1 AEADACFF:1 AFAEADFF:61 B0AFAEFF:1 B1B0B0FF:1 ACABAAFF:1 9F9F9DFF:1 979694FF:1 969593FF:1 979694FF:25 989795FF:1 91918EFF:1 706F6BFF:1 6C6B67FF:1 6D6B68FF:20 6B6A65FF:1 B5B4B3FF:1 E0E0E0FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B2B2B0FF:1 ACACAAFF:1 ADADABFF:61 ADACABFF:1 AEADACFF:1 AFAFADFF:1 AFAEADFF:1 A8A8A7FF:1 9E9D9BFF:1 979594FF:1 969493FF:1 979594FF:1 989695FF:1 979694FF:22 959392FF:1 71706CFF:1 6B6966FF:1 6C6B68FF:20 6A6964FF:1 B4B3B2FF:1 E0E0E0FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B2B2B0FF:1 ACACAAFF:1 ADADABFF:65 AFAEADFF:1 AEADACFF:1 A7A6A5FF:1 9D9D9BFF:1 969593FF:1 959391FF:1 959592FF:1 969593FF:21 969493FF:1 747370FF:1 6A6965FF:1 6C6B67FF:20 696864FF:1 B4B3B2FF:1 E0E0E1FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0CFFF:1 B1B1B0FF:1 ACACAAFF:1 ADADABFF:67 AEADACFF:1 ADADABFF:1 A7A6A4FF:1 9D9D9AFF:1 959592FF:1 939290FF:1 949391FF:1 959492FF:19 969593FF:1 787673FF:1 696763FF:1 6B6965FF:20 686763FF:1 B4B3B2FF:1 E1E1E1FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D0D0D0FF:1 B1B1B0FF:1 ACACAAFF:1 ADAEABFF:21 ADAEACFF:20 ADAEABFF:2 ADAEACFF:5 ADAEABFF:18 ADADABFF:2 ADAEABFF:1 AEAFADFF:1 AEAEACFF:1 A9A8A6FF:1 9F9F9DFF:1 979694FF:1 939290FF:1 939390FF:1 949391FF:1 949491FF:16 969593FF:1 7D7C78FF:1 696864FF:1 6C6A66FF:20 696864FF:1 B4B3B2FF:1 E0E1E1FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 CFD0CFFF:1 AEAEADFF:1 A9A8A7FF:1 AAAAA8FF:71 ABABA9FF:2 A7A7A6FF:1 9F9F9DFF:1 969692FF:1 90908DFF:1 8F8F8CFF:1 908F8CFF:3 8F8F8CFF:11 8E8F8CFF:1 91918EFF:1 787774FF:1 61605CFF:1 666460FF:1 65635FFF:13 65635EFF:6 61605CFF:1 B1B1B0FF:1 E1E1E1FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D6D6D6FA:1 D1D1D1FF:1 B9B9B8FF:1 B4B3B2FF:1 B5B4B3FF:21 B5B4B4FF:2 B5B5B4FF:18 B5B5B5FF:1 B5B5B4FF:5 B5B4B4FF:1 B5B4B3FF:3 B5B4B5FF:8 B5B5B5FF:5 B7B5B5FF:3 B7B6B5FF:1 B6B6B5FF:1 B7B6B5FF:1 B7B5B5FF:1 B7B6B5FF:1 B6B6B5FF:1 B7B6B5FF:1 B8B7B6FF:1 B5B5B4FF:1 AEADACFF:1 A6A6A4FF:1 A4A3A2FF:3 A4A4A2FF:12 A6A5A3FF:1 949491FF:1 82817EFF:1 858481FF:13 858581FF:1 858582FF:1 858482FF:1 868581FF:2 868582FF:2 83827FFF:1 BEBEBCFF:1 E0E0E0FF:1 DDDDDDFA:1 E7E7E7FF:1 A2A2A082:1 D3D3D382:1 E6E6E6FF:1 D5D5D5FA:1 D5D5D5FF:1 D3D3D3FF:6 D4D4D4FF:1 D4D3D4FF:1 D4D4D4FF:20 D5D5D5FF:21 D6D5D5FF:1 D6D5D6FF:11 D6D6D6FF:9 D7D6D7FF:1 D7D7D7FF:4 D6D6D6FF:2 D7D7D7FF:1 D8D8D8FF:1 D7D7D7FF:1 D6D6D6FF:3 D7D7D7FF:10 D8D8D7FF:2 D7D7D7FF:2 D6D6D6FF:11 D7D7D7FF:7 D8D8D8FF:4 DBDBDBFF:1 DCDCDCFF:1 DEDEDEFA:1 E7E7E7FF:1 A2A2A082:1 D4D4D47F:1 E2E2E2FF:1 D5D5D5F5:1 D5D5D5FA:1 D6D6D6FA:8 D7D7D7FA:23 D8D8D8FA:15 D9D9D9FA:25 DADADAFA:7 D9DADAFA:1 DADADAFA:8 DBDBDBFA:10 DCDCDCFA:15 DDDDDDFA:7 DCDCDCFA:2 DEDEDEF5:1 E3E3E3FF:1 A4A2A07F:1 E3E3E382:1 F8F8F8FF:1 E5E5E5FA:1 E5E5E5FF:1 E5E5E4FF:7 E6E6E6FF:23 E7E7E6FF:1 E6E6E6FF:1 E7E7E6FF:13 E8E8E7FF:1 E7E7E7FF:1 E8E8E7FF:5 E8E8E8FF:18 E9E9E9FF:17 EAEAEAFF:9 EBEBEAFF:1 EAEAEAFF:1 EBEBEBFF:14 ECECECFF:9 EDEDEEFA:1 F9F8F8FF:1 B0B0AC82:1 C8C8C542:1 C6C6C58D:1 C7C7C580:1 C8C8C682:7 C8C8C882:46 CACAC882:13 CACACA82:8 CCCCCA82:15 CCCCCC82:7 CDCDCD82:8 CFCFCD82:18 D1D1CF80:1 CACAC68D:1 9E9E9A42:1]=]
local function prepare_logo()
  local previous_dest,previous_mode=G.dest,G.mode
  G.setimgdim(1,128,128);G.dest=1;G.mode=0
  local position=0
  for hex,n in LOGO_RLE:gmatch('(%x+):(%d+)') do
    local rgba=tonumber(hex,16);local count=tonumber(n)
    -- Composite transparent edge pixels over this GUI's background, then write
    -- opaque runs. Newly allocated gfx image contents are otherwise undefined.
    local alpha=(rgba&255)/255
    G.set(((rgba>>24)&255)/255*alpha+palette.bg[1]*(1-alpha),
      ((rgba>>16)&255)/255*alpha+palette.bg[2]*(1-alpha),
      ((rgba>>8)&255)/255*alpha+palette.bg[3]*(1-alpha),1)
    while count>0 do
      local x,y=position%128,math.floor(position/128)
      local width=math.min(count,128-x)
      G.rect(x,y,width,1,1);position=position+width;count=count-width
    end
  end
  G.dest=previous_dest or -1;G.mode=previous_mode or 0;G.a=1
end
local function frame()
  local char=G.getchar();if char<0 then save();G.quit();return end
  local nowdown=(G.mouse_cap&1)==1
  click=nowdown and not down;released=down and not nowdown;down=nowdown
  if not down and drag then drag=nil;save() end
  scale=math.max(0.5,math.min(G.w/W,G.h/H))
  if not handle_input(char) then return end
  field_gestures()
  tip='Click a value to type, or drag / scroll it. Cmd/Ctrl: fine.'
  if dirty or R.time_precise()-lastpoll>0.25 then refresh();lastpoll=R.time_precise() end
  box(0,0,G.w/scale,G.h/scale,'bg')
  text(20,20,'Randomize','text',25);text(460,28,'v'..M.VERSION,'muted',11)
  if ctx then
    text(20,62,fit(ctx.trackname..'  /  '..ctx.name,504,14),'text',14)
    text(20,83,fit(string.format('%s  |  %.3f - %.3f s',ctx.source,ctx.a,ctx.b),504,11),'muted',11)
    text(20,102,fit(ctx.label,504,11),'muted',11)
  else wrapped(20,67,problem or '',504,'warn',12) end
  plot()
  if button(20,251,246,34,'New pattern',false,'Prepare a different preview without writing automation.') then newseed();changed() end
  local playing=ctx and R.GetPlayStateEx(ctx.proj)~=0
  local blocked=ctx and ctx.blocker
  local replace=ctx and ctx.replace
  if button(278,251,246,34,'Generate automation item',true,playing and 'Stop playback/recording before generating.' or blocked or replace or 'Create one independent automation item from the preview.',not points or playing or blocked) then generate() end
  for i,s in ipairs({'Step + hold','Linear + hold','Smooth + hold'}) do
    if button(20+(i-1)*172,295,160,32,s,cfg.shape==i,'Choose how each random destination is reached.') then cfg.shape=i;changed() end
  end
  text(20,345,'CLOCK','muted',10)
  for i,s in ipairs({'Project BPM','Custom BPM','Milliseconds'}) do
    if button(20+(i-1)*172,363,160,30,s,cfg.timing==i,'Choose the time reference for each cycle.') then cfg.timing=i;changed() end
  end
  if cfg.timing==3 then
    text(139,413,'ms','muted',13);text(188,414,'1 - 100,000 ms','muted',11)
  else
    if button(20,405,212,30,division_name()..'  / select',false,'Choose a note length.') then
      local menu={};for _,d in ipairs(divisions) do menu[#menu+1]=(math.abs(cfg.qn-d[2])<1e-8 and '!' or '')..d[1] end
      G.x=20*scale;G.y=435*scale;local choice=G.showmenu(table.concat(menu,'|'))
      if choice>0 then cfg.qn=divisions[choice][2];changed() end
    end
    if cfg.timing==2 then
      text(257,413,'BPM','muted',12)
      text(409,414,string.format('%.1f ms',60000/cfg.bpm*cfg.qn),'muted',11)
    else text(252,414,'Follows the project tempo map.','muted',11) end
  end
  text(20,454,'HOLD BEFORE MOVING','muted',10);text(278,454,'TIMING VARIATION','muted',10)
  text(89,481,'%','muted',13);text(347,481,'%','muted',13)
  if cfg.shape~=1 then slider('hold',116,480,136)
  else text(116,482,'Held until next step','muted',10) end
  slider('jitter',374,480,150)
  text(20,522,'VALUE RANGE / LANE HEIGHT','muted',10)
  text(20,550,'Min','text',13);text(124,550,'%','muted',13)
  text(174,550,'Max','text',13);text(282,550,'%','muted',13)
  text(370,550,'Seed','muted',13)
  for _,field in ipairs(fields_for()) do number_field(field) end
  wrapped(20,588,input_error or problem or status or blocked or replace or 'Generate creates one looped automation item in the selected range.',504,(input_error or problem or (not status and (blocked or replace))) and 'warn' or 'muted',11)
  history_panel()
  text(20,619,fit(tip,700,10),'muted',10)
  G.a=1;G.mode=0;G.blit(1,1,0,0,0,128,128,346*scale,635*scale,48*scale,48*scale)
  if not down then armed=nil;blocked_gesture=false end
  G.update();R.defer(M.safe_frame)
end
function M.safe_frame()
  local ok,err=xpcall(frame,debug.traceback)
  if not ok then
    pcall(save);pcall(G.quit)
    R.MB('Randomize stopped after an unexpected error. Any completed generation can be undone in REAPER.\n\n'..tostring(err),'Randomize',0)
  end
end
G.init('Randomize',W,H,0)
prepare_logo()
R.atexit(function() pcall(save) end)
M.safe_frame()
