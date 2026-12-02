--Script Name : SpatRevo - Automation lane picker
--Description : Window listing the Spat Revolution Send plugin parameters.
--              Tick the parameters you want, then show / hide their automation lanes
--              on every selected track in one go.
--              Selected tracks can be the "... trN ToSpat" tracks, or the source tracks
--              (their Spat Send destination tracks are used automatically).
--              Window can be floating or docked (small Dock button, bottom right; it re-docks
--              where the window was docked last).
--v1.1.0 (Dreamscape) : Untick all clears every parameter, Reload removed, Dock button moved, dock position remembered

local SECTION = 'Dreamscape_SpatLanes'
local TITLE   = 'Spat Send Lanes'

local params    = {}   -- parameter names (display order)
local checked   = {}   -- name -> true
local filter    = ''
local scroll    = 0
local status    = ''
local statusT   = 0
local sourceGUID
local nTargets  = 0
local lastCheck = 0
local mouseDown = false
local clicked   = false
local scale     = 1
local lastDock  = 1

---------------------------------------------------------------------------
-- persistence
---------------------------------------------------------------------------
local function split(s)
  local t = {}
  for n in (s .. '|'):gmatch('(.-)|') do if n ~= '' then t[#t + 1] = n end end
  return t
end

local function loadState()
  params = split(reaper.GetExtState(SECTION, 'params'))
  for _, n in ipairs(split(reaper.GetExtState(SECTION, 'checked'))) do checked[n] = true end
end

local function saveChecked()
  local t = {}
  for n in pairs(checked) do t[#t + 1] = n end
  reaper.SetExtState(SECTION, 'checked', table.concat(t, '|'), true)
end

---------------------------------------------------------------------------
-- tracks / plugin
---------------------------------------------------------------------------
local function findSpatSend(tr)
  for fx = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, n = reaper.TrackFX_GetFXName(tr, fx, '')
    if n:find('Spat Revolution') and n:find('Send') then return fx end
  end
end

local function sendDest(tr, s)
  local dest
  if reaper.BR_GetMediaTrackSendInfo_Track then
    dest = reaper.BR_GetMediaTrackSendInfo_Track(tr, 0, s, 1)
  else
    dest = reaper.GetTrackSendInfo_Value(tr, 0, s, 'P_DESTTRACK')
  end
  if type(dest) == 'userdata' and reaper.ValidatePtr2(0, dest, 'MediaTrack*') then return dest end
end

-- selected Spat Send tracks, or the Spat Send tracks the selected tracks send to
local function collectTargets()
  local out, seen = {}, {}
  local function add(tr, fx)
    local g = reaper.GetTrackGUID(tr)
    if not seen[g] then seen[g] = true; out[#out + 1] = { tr = tr, fx = fx } end
  end
  for i = 0, reaper.CountSelectedTracks(0) - 1 do
    local tr = reaper.GetSelectedTrack(0, i)
    local fx = findSpatSend(tr)
    if fx then
      add(tr, fx)
    else
      for s = 0, reaper.GetTrackNumSends(tr, 0) - 1 do
        local dest = sendDest(tr, s)
        if dest then
          local dfx = findSpatSend(dest)
          if dfx then add(dest, dfx) end
        end
      end
    end
  end
  return out
end

local HIDDEN = { Bypass = true, Wet = true, Delta = true }

local function readParams(tr, fx)
  local list, n = {}, reaper.TrackFX_GetNumParams(tr, fx)
  for p = 0, n - 1 do
    local _, name = reaper.TrackFX_GetParamName(tr, fx, p, '')
    if not (p >= n - 3 and HIDDEN[name]) then list[#list + 1] = name end
  end
  return list
end

local function paramIndexMap(tr, fx)
  local m = {}
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, name = reaper.TrackFX_GetParamName(tr, fx, p, '')
    if m[name] == nil then m[name] = p end
  end
  return m
end

local function refreshSource(force)
  local t = collectTargets()
  if #t > 0 then
    local g = reaper.GetTrackGUID(t[1].tr)
    if force or g ~= sourceGUID or #params == 0 then
      sourceGUID = g
      params = readParams(t[1].tr, t[1].fx)
      reaper.SetExtState(SECTION, 'params', table.concat(params, '|'), true)
    end
  end
  return #t
end

---------------------------------------------------------------------------
-- envelopes
---------------------------------------------------------------------------
local function setLaneVisible(env, vis)
  local want = vis and '1' or '0'
  if reaper.GetSetEnvelopeInfo_String then
    reaper.GetSetEnvelopeInfo_String(env, 'VISIBLE', want, true)
    if vis then reaper.GetSetEnvelopeInfo_String(env, 'SHOWLANE', '1', true) end
  end
  -- make sure (works on any REAPER version)
  local ok, ch = reaper.GetEnvelopeStateChunk(env, '', false)
  if ok and ch then
    local v = ch:match('\nVIS (%d+)')
    if v and v ~= want then
      local nch = ch:gsub('\nVIS %d+ %d+', '\nVIS ' .. want .. ' 1', 1)
      reaper.SetEnvelopeStateChunk(env, nch, false)
    end
  end
end

local function setStatus(s) status = s; statusT = reaper.time_precise() end

-- mode: 'show' | 'hide' | 'only' (show ticked, hide every other Spat Send lane)
local function apply(mode)
  local targets = collectTargets()
  if #targets == 0 then setStatus('No Spat Send track selected'); return end
  local names = {}
  for _, n in ipairs(params) do if checked[n] then names[#names + 1] = n end end
  if #names == 0 and mode ~= 'only' then setStatus('Tick at least one parameter'); return end

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local count = 0
  for _, t in ipairs(targets) do
    local map = paramIndexMap(t.tr, t.fx)
    if mode == 'only' then
      for name, p in pairs(map) do
        if not checked[name] then
          local env = reaper.GetFXEnvelope(t.tr, t.fx, p, false)
          if env then setLaneVisible(env, false) end
        end
      end
    end
    for _, name in ipairs(names) do
      local p = map[name]
      if p then
        local env = reaper.GetFXEnvelope(t.tr, t.fx, p, mode ~= 'hide')
        if env then setLaneVisible(env, mode ~= 'hide'); count = count + 1 end
      end
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock('Spat Send automation lanes: ' .. mode, -1)
  setStatus(('%s: %d lane(s) on %d track(s)'):format(mode == 'hide' and 'Hidden' or 'Shown', count, #targets))
end

---------------------------------------------------------------------------
-- GUI helpers
---------------------------------------------------------------------------
local function S(v) return math.floor(v * scale + 0.5) end
local function col(r, g, b) gfx.set(r / 255, g / 255, b / 255, 1) end
local function inside(x, y, w, h)
  return gfx.mouse_x >= x and gfx.mouse_x < x + w and gfx.mouse_y >= y and gfx.mouse_y < y + h
end

local function text(s, x, y) gfx.x = x; gfx.y = y; gfx.drawstr(s) end

local function button(label, x, y, w, h, accent)
  local hot = inside(x, y, w, h)
  if accent then col(hot and 40 or 30, hot and 150 or 125, hot and 200 or 170)
  else col(hot and 80 or 62, hot and 80 or 62, hot and 88 or 70) end
  gfx.rect(x, y, w, h, 1)
  col(235, 235, 235)
  local tw, th = gfx.measurestr(label)
  text(label, x + (w - tw) / 2, y + (h - th) / 2)
  return hot and clicked
end

local function visibleItems()
  local out, f = {}, filter:lower()
  for _, n in ipairs(params) do
    if f == '' or n:lower():find(f, 1, true) then out[#out + 1] = n end
  end
  return out
end

local function checkedCount()
  local c = 0
  for _, n in ipairs(params) do if checked[n] then c = c + 1 end end
  return c
end

---------------------------------------------------------------------------
-- main loop
---------------------------------------------------------------------------
local function loop()
  local ch = gfx.getchar()
  if ch < 0 then return end -- window closed

  scale = math.max(1, gfx.ext_retina or 1)
  gfx.setfont(1, 'Arial', S(13))

  -- keyboard: typing filters the list
  if ch == 8 then filter = filter:sub(1, -2); scroll = 0
  elseif ch == 27 then filter = ''; scroll = 0
  elseif ch == 13 then apply('show')
  elseif ch >= 32 and ch < 127 then filter = filter .. string.char(ch); scroll = 0 end

  local down = (gfx.mouse_cap & 1) == 1
  clicked = down and not mouseDown
  mouseDown = down

  local now = reaper.time_precise()
  if now - lastCheck > 0.3 then lastCheck = now; nTargets = refreshSource(false) end

  local pad, rowH, gap = S(8), S(22), S(4)
  local W = gfx.w
  local y = pad

  -- header
  col(200, 200, 200)
  text(('Targets: %d Spat Send track(s)   Ticked: %d'):format(nTargets, checkedCount()), pad, y + S(3))
  y = y + rowH

  -- filter box
  col(20, 20, 22); gfx.rect(pad, y, W - pad * 2, rowH, 1)
  col(90, 90, 96); gfx.rect(pad, y, W - pad * 2, rowH, 0)
  if filter == '' then col(120, 120, 120); text('Type to filter (Esc: clear)', pad + S(6), y + S(4))
  else col(235, 235, 235); text(filter .. '_', pad + S(6), y + S(4)) end
  y = y + rowH + gap

  -- buttons
  local bw = math.floor((W - pad * 2 - gap * 2) / 3)
  if button('Show', pad, y, bw, rowH, true) then apply('show') end
  if button('Hide', pad + bw + gap, y, bw, rowH) then apply('hide') end
  if button('Show only', pad + (bw + gap) * 2, y, bw, rowH) then apply('only') end
  y = y + rowH + gap

  local items = visibleItems()
  local bw2 = math.floor((W - pad * 2 - gap) / 2)
  -- Tick all = the rows the filter shows; Untick all = every parameter, filtered or not.
  if button(filter == '' and 'Tick all' or 'Tick shown', pad, y, bw2, rowH) then
    for _, n in ipairs(items) do checked[n] = true end; saveChecked()
  end
  if button('Untick all', pad + bw2 + gap, y, bw2, rowH) then
    checked = {}; saveChecked(); setStatus('All parameters unticked')
  end
  y = y + rowH + gap * 2

  -- list
  local listTop, listBottom = y, gfx.h - rowH - pad
  local visibleRows = math.max(1, math.floor((listBottom - listTop) / rowH))
  if gfx.mouse_wheel ~= 0 then
    scroll = scroll - math.floor(gfx.mouse_wheel / 120 * 3 + (gfx.mouse_wheel > 0 and 0.5 or -0.5))
    gfx.mouse_wheel = 0
  end
  scroll = math.max(0, math.min(scroll, #items - visibleRows))

  if #params == 0 then
    col(150, 150, 150)
    text('Select a track with a Spat Revolution Send', pad, listTop + S(4))
    text('plugin (or its source track).', pad, listTop + S(4) + rowH)
  end

  for r = 1, visibleRows do
    local n = items[scroll + r]
    if not n then break end
    local ry = listTop + (r - 1) * rowH
    local hot = inside(pad, ry, W - pad * 2, rowH)
    if checked[n] then col(36, 70, 90) elseif hot then col(45, 45, 50) else col(32, 32, 35) end
    gfx.rect(pad, ry, W - pad * 2, rowH - 1, 1)
    -- checkbox
    local cb = S(12)
    local cx, cy = pad + S(6), ry + (rowH - cb) / 2
    col(160, 160, 160); gfx.rect(cx, cy, cb, cb, 0)
    if checked[n] then col(40, 190, 240); gfx.rect(cx + S(3), cy + S(3), cb - S(6), cb - S(6), 1) end
    col(230, 230, 230); text(n, cx + cb + S(8), ry + S(4))
    if hot and clicked then
      checked[n] = (not checked[n]) or nil
      saveChecked()
    end
  end

  -- scrollbar
  if #items > visibleRows then
    local trackH = listBottom - listTop
    local barH = math.max(S(20), trackH * visibleRows / #items)
    local barY = listTop + (trackH - barH) * scroll / (#items - visibleRows)
    col(70, 70, 76); gfx.rect(W - pad - S(4), barY, S(4), barH, 1)
  end

  -- status line + small Dock button (bottom right)
  local dockState = gfx.dock(-1)
  local docked = (dockState & 1) == 1
  if docked then lastDock = dockState end
  local dw = S(64)
  if button(docked and 'Undock' or 'Dock', W - pad - dw, gfx.h - rowH - S(4), dw, rowH - S(2)) then
    if docked then
      reaper.SetExtState(SECTION, 'last_dock', tostring(dockState), true)
      gfx.dock(0)
    else
      gfx.dock(lastDock)
    end
  end
  if status ~= '' and now - statusT < 4 then
    col(120, 200, 140); text(status, pad, gfx.h - rowH)
  else
    col(110, 110, 110); text('Enter = Show   |   Click = tick', pad, gfx.h - rowH)
  end

  gfx.update()
  reaper.defer(loop)
end

---------------------------------------------------------------------------
local _, _, sec, cmd = reaper.get_action_context()

local function onExit()
  local d = gfx.dock(-1)
  reaper.SetExtState(SECTION, 'dock', tostring(d), true)
  if (d & 1) == 1 then
    reaper.SetExtState(SECTION, 'last_dock', tostring(d), true)
  else
    reaper.SetExtState(SECTION, 'w', tostring(gfx.w / scale), true)
    reaper.SetExtState(SECTION, 'h', tostring(gfx.h / scale), true)
  end
  reaper.SetToggleCommandState(sec, cmd, 0); reaper.RefreshToolbar2(sec, cmd)
  gfx.quit()
end

-- Docker for the Dock button: the last docker this window was docked in;
-- first time, a docker attached on the right side of the main window if reaper.ini has one.
local function defaultDock()
  local f = reaper.get_ini_file and io.open(reaper.get_ini_file(), 'r')
  if f then
    for line in f:lines() do
      local n, mode = line:match('^dockermode(%d+)=(%d+)')
      if n and tonumber(mode) == 3 then f:close(); return 1 | (tonumber(n) << 8) end
    end
    f:close()
  end
  return 1
end

loadState()
local dock = tonumber(reaper.GetExtState(SECTION, 'dock')) or 0
lastDock = tonumber(reaper.GetExtState(SECTION, 'last_dock'))
  or ((dock & 1) == 1 and dock) or defaultDock()
local w = tonumber(reaper.GetExtState(SECTION, 'w')) or 340
local h = tonumber(reaper.GetExtState(SECTION, 'h')) or 560
gfx.ext_retina = 1
gfx.clear = 28 + 28 * 256 + 30 * 65536
gfx.init(TITLE, w, h, dock)
reaper.SetToggleCommandState(sec, cmd, 1); reaper.RefreshToolbar2(sec, cmd)
reaper.atexit(onExit)
nTargets = refreshSource(true)
loop()
