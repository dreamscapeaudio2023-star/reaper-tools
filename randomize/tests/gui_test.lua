-- Production GUI against a mocked REAPER/gfx host, including keyboard input.
local saved={}
local track_name='Object | 醫뚯륫'
reaper.TimeMap2_timeToQN=function(_,t)return t*2 end
reaper.TimeMap2_QNToTime=function(_,q)return q/2 end
reaper.GetExtState=function(_,k)return saved[k] or ''end
reaper.SetExtState=function(_,k,v)saved[k]=v end
reaper.time_precise=function()return 12346 end
reaper.EnumProjects=function()return 0 end
reaper.GetProjectStateChangeCount=function()return MOCK_PROJECT_REVISION end
reaper.GetTrackName=function()return true,track_name end
reaper.atexit=function()end
reaper.defer=function(fn)NEXT_FRAME=fn end
reaper.MB=function(message)error('Unexpected modal: '..message)end
reaper.GetUserInputs=function()error('Numeric values must never open a popup')end
local queue,labels={},{}
local logo_pixels,logo_blits=0,0
local generate_color
local closed=false
gfx={w=740,h=700,mouse_x=0,mouse_y=0,mouse_cap=0,mouse_wheel=0,dest=-1,mode=0}
gfx.init=function(title,w,h)assert(title=='Randomize' and w==740 and h==700)end
gfx.quit=function()closed=true end;gfx.update=function()end
gfx.getchar=function()return table.remove(queue,1) or 0 end
gfx.setfont=function(_,font,size)FONT_SIZE=size end
gfx.set=function(r,g,b,a)DRAW_COLOR={r,g,b,a or 1}end
gfx.setimgdim=function(_,w,h)assert(w==128 and h==128)end
gfx.blit=function(_,_,_,_,_,_,_,x,y,w,h)
  logo_blits=logo_blits+1
  assert(x+w/2==gfx.w/2 and y>gfx.h*0.85,'Logo must be at bottom center')
  CAPTURE('image',x,y,w,h,'logo',{})
end
gfx.rect=function(x,y,w,h,fill)
  if gfx.dest==1 then logo_pixels=logo_pixels+w*h;return end
  if x==0 and y==0 and w==gfx.w and h==gfx.h then
    assert(math.abs(DRAW_COLOR[1]-35/255)<1e-9 and math.abs(DRAW_COLOR[2]-33/255)<1e-9 and math.abs(DRAW_COLOR[3]-26/255)<1e-9)
    labels={}
  end
  if x==278 and y==251 and w==246 and h==34 then generate_color={table.unpack(DRAW_COLOR)} end
  CAPTURE('rect',x,y,w,h,fill or 0,DRAW_COLOR)
end
gfx.line=function(x,y,x2,y2)CAPTURE('line',x,y,x2,y2,0,DRAW_COLOR)end
gfx.drawstr=function(s)
  labels[tostring(s)]={x=gfx.x,y=gfx.y}
  CAPTURE('text',gfx.x,gfx.y,FONT_SIZE,0,tostring(s),DRAW_COLOR)
end
gfx.measurestr=function(s)return utf8.len(s)*(FONT_SIZE or 13)*0.54 end
gfx.showmenu=function()return 6 end
DREAMSCAPE_NO_UI=nil
assert(load(SOURCE))()
assert(type(NEXT_FRAME)=='function' and logo_pixels==16384 and logo_blits>0)
assert(not labels.DREAMSCAPE and labels['RECENT PATTERNS'].x==556)
assert(labels['New pattern'].y==labels['Generate automation item'].y)
assert(labels['New pattern'].y<labels['Step + hold'].y)
assert(labels.Min.x<labels['10'].x and labels.Max.x<labels['90'].x)
local function click(x,y)
  gfx.mouse_x=x;gfx.mouse_y=y;gfx.mouse_cap=1;NEXT_FRAME()
  gfx.mouse_cap=0;NEXT_FRAME();NEXT_FRAME()
end
local function keys(...)
  for _,v in ipairs({...})do
    if type(v)=='string' then for i=1,#v do queue[#queue+1]=v:byte(i) end
    else queue[#queue+1]=v end
  end
  NEXT_FRAME();NEXT_FRAME()
end
local function input(x,y,value,last)
  click(x,y);keys(1,value,last or 13)
end
click(400,310) -- Smooth
click(400,376) -- milliseconds
input(40,419,'500');assert(saved.ms=='500')
input(40,419,'777',27);assert(saved.ms=='500' and not closed,'Esc cancels input, not the window')
input(40,419,'250',9);keys('42.5',13)
assert(saved.ms=='250' and saved.hold=='42.5','Tab must commit and select the next field')
input(290,486,'21');input(60,555,'20');input(220,555,'80');input(425,555,'123456789')
assert(saved.jitter=='21' and saved.low=='20' and saved.high=='80' and saved.seed=='123456789')

local writes,generated_points=0,{}
local insert=reaper.InsertEnvelopePointEx
reaper.InsertEnvelopePointEx=function(env,ai,t,v,shape,tension,selected,nosort)
  writes=writes+1
  if ai>=0 then generated_points[#generated_points+1]={t=t,v=v,shape=shape} end
  return insert(env,ai,t,v,shape,tension,selected,nosort)
end
input(40,419,'0')
assert(saved.ms=='250')
click(300,265);assert(writes==0 and not saved.history_1,'Invalid input must block Generate')
keys(1,'500',13);assert(saved.ms=='500')
click(40,419);keys(1,'750');click(40,265)
assert(saved.ms=='750','Clicking another control commits a valid input')
click(220,376);input(310,419,'97.5');assert(saved.bpm=='97.5')
click(40,419);assert(saved.qn=='0.5')
click(40,376);assert(saved.timing=='1')
click(400,376);input(40,419,'500')
gfx.mouse_x=0;gfx.mouse_y=0;NEXT_FRAME()
local idle_color=table.concat(generate_color,',');local applied_seed=tonumber(saved.seed)
gfx.mouse_x=300;gfx.mouse_y=265;NEXT_FRAME()
local hover_color=table.concat(generate_color,',')
gfx.mouse_cap=1;NEXT_FRAME()
local pressed_color=table.concat(generate_color,',')
assert(idle_color~=hover_color and hover_color~=pressed_color and idle_color~=pressed_color)
assert(writes==0);NEXT_FRAME();assert(writes==0,'Holding must not generate repeatedly')
gfx.mouse_cap=0;NEXT_FRAME();NEXT_FRAME()
assert(writes>0)
local first=M.history_decode(saved.history_1)
assert(first.trackname==track_name and first.cfg.seed==applied_seed)
assert(first.cfg.seed~=tonumber(saved.seed),'Generate must prepare the next pattern')
assert(labels[track_name] and not labels['Seed '..first.cfg.seed],'History must show track name only')
local original_points=generated_points;generated_points={}
local before=writes
click(570,97);assert(writes==before,'Recall must only load a preview')
for key,value in pairs(first.cfg)do assert(tonumber(saved[key])==value)end
click(300,265);assert(writes>before,'Generate must replace the existing item in the range')
assert(#RANDOMIZE_MOCK_ITEMS()==1 and RANDOMIZE_MOCK_ITEMS()[1].name=='Randomize')
assert(#original_points==#generated_points)
for i,p in ipairs(original_points)do local q=generated_points[i];assert(p.t==q.t and p.v==q.v and p.shape==q.shape)end
assert(saved.history_2=='')
RANDOMIZE_MOCK_UNDO();NEXT_FRAME()

local old_history,old_seed=saved.history_1,saved.seed
local playstate=reaper.GetPlayStateEx
reaper.GetPlayStateEx=function()return 1 end
before=writes;click(300,265)
assert(writes==before and saved.history_1==old_history and saved.seed==old_seed)
reaper.GetPlayStateEx=playstate
gfx.mouse_x=300;gfx.mouse_y=265;gfx.mouse_cap=1;NEXT_FRAME()
gfx.mouse_x=700;gfx.mouse_y=690;gfx.mouse_cap=0;NEXT_FRAME()
assert(writes==before)

for i=1,12 do RANDOMIZE_MOCK_UNDO();NEXT_FRAME();track_name='Object '..i;click(300,265)end
assert(M.history_decode(saved.history_10) and not saved.history_11)
assert(M.history_decode(saved.history_1).trackname=='Object 12')
local seeds={}
for i=1,10 do local h=M.history_decode(saved['history_'..i]);assert(h and not seeds[h.cfg.seed]);seeds[h.cfg.seed]=true end
click(570,83+9*48+12)
local tenth=M.history_decode(saved.history_10)
for key,value in pairs(tenth.cfg)do assert(tonumber(saved[key])==value)end
before=writes;click(40,265)
assert(saved.history_10==M.history_encode(tenth) and writes==before)
local persisted=saved.history_1
gfx.mouse_x=0;gfx.mouse_y=0;gfx.mouse_cap=0
assert(load(SOURCE))()
click(570,97)
local reopened=M.history_decode(persisted)
for key,value in pairs(reopened.cfg)do assert(tonumber(saved[key])==value)end
assert(saved.history_1==persisted and writes==before and logo_pixels==32768)

-- Input hit regions and keyboard editing also work when resized.
gfx.w=592;gfx.h=560;NEXT_FRAME()
click(400*0.8,376*0.8);input(40*0.8,419*0.8,'100000');assert(saved.ms=='100000')
gfx.w=740;gfx.h=700;NEXT_FRAME();input(40,419,'500')
-- Drag (up = more), fine drag with Cmd/Ctrl, mouse wheel, and click-without-move still types.
local function drag(x,y,dy,cap)
  gfx.mouse_x=x;gfx.mouse_y=y;gfx.mouse_cap=1|(cap or 0);NEXT_FRAME()
  gfx.mouse_y=y-4;NEXT_FRAME()          -- passes the 3 px threshold, value unchanged
  gfx.mouse_y=y-4-dy;NEXT_FRAME()
  gfx.mouse_cap=0;NEXT_FRAME();NEXT_FRAME()
end
assert(saved.ms=='500')
drag(60,425,20);assert(saved.ms=='610','Dragging up must raise the value')
drag(60,425,20,4);assert(saved.ms=='622','Cmd/Ctrl drag must be ten times finer')
drag(60,425,-20);assert(saved.ms=='510')
keys(string.byte('9'));assert(saved.ms=='510','A drag must not open the text editor')
gfx.mouse_x=60;gfx.mouse_y=556;gfx.mouse_wheel=120;NEXT_FRAME();assert(saved.low=='25')
gfx.mouse_wheel=-120;gfx.mouse_cap=4;NEXT_FRAME();assert(saved.low=='24')
gfx.mouse_wheel=40;gfx.mouse_cap=0;NEXT_FRAME();gfx.mouse_wheel=40;NEXT_FRAME();assert(saved.low=='24')
gfx.mouse_wheel=40;NEXT_FRAME();assert(saved.low=='29','Small trackpad steps must accumulate')
input(40,419,'800');assert(saved.ms=='800','A click without movement still edits the text')
reaper.InsertEnvelopePointEx=insert
gfx.mouse_x=0;gfx.mouse_y=0;gfx.mouse_wheel=0;NEXT_FRAME()
print('PASS GUI compact layout, embedded logo, inline edit/commit/cancel/tab/validation, drag/fine drag/wheel, item replacement, track-name history, replay, persistence, auto-next and button states')
