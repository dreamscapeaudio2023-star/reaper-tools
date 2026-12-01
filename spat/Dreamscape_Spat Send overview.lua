--Script Name : SpatRevo - Spat Send overview
--Description : Window listing every Spat Revolution Send plugin in the project:
--              colour, Index, track, plugin Name, position (Azi/Dist/Elev), LAP, Thru, stream/plugin channels,
--              outputs (hardware / master) and problems: duplicate Index, missing / wrong Name, no source track,
--              source muted / solo, muted, plugin bypassed / offline, channel mismatch, LAP off.
--              Fix names acts on the selected rows, or on all rows if none is selected.
--v1.2.1 (Dreamscape) : odd stream + 1 plugin channel is not a mismatch
--v1.3.0 (Dreamscape) : no auto refresh and no Fix names while playing / recording
--v1.4.0 (Dreamscape) : pre-show report export

-- [Dreamscape] Spat Send plugin Name auto-fill helpers ---------------------
---------------------------------------------------------------------------
-- Base64
---------------------------------------------------------------------------
local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local DEC = {}
for i = 1, 64 do DEC[B64:byte(i)] = i - 1 end

local function b64dec(s)
  s = s:gsub('[^%w%+/]', '')
  local out, n = {}, #s
  for i = 1, n, 4 do
    local a, b, c, d = s:byte(i, i + 3)
    local v = (DEC[a] << 18) | (DEC[b] << 12) | ((c and DEC[c] or 0) << 6) | (d and DEC[d] or 0)
    local rem = n - i + 1
    local bytes = string.char((v >> 16) & 255, (v >> 8) & 255, v & 255)
    out[#out + 1] = (rem >= 4) and bytes or bytes:sub(1, rem - 1)
  end
  return table.concat(out)
end

local function b64enc(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local v = (a << 16) | ((b or 0) << 8) | (c or 0)
    local e = {
      B64:sub(((v >> 18) & 63) + 1, ((v >> 18) & 63) + 1),
      B64:sub(((v >> 12) & 63) + 1, ((v >> 12) & 63) + 1),
      b and B64:sub(((v >> 6) & 63) + 1, ((v >> 6) & 63) + 1) or '=',
      c and B64:sub((v & 63) + 1, (v & 63) + 1) or '=',
    }
    out[#out + 1] = table.concat(e)
  end
  return table.concat(out)
end

---------------------------------------------------------------------------
-- UTF-8 -> UTF-16LE (returns bytes, number of UTF-16 code units)
---------------------------------------------------------------------------
local function toUTF16LE(s)
  local t, units = {}, 0
  for _, cp in utf8.codes(s) do
    if cp >= 0x10000 then
      cp = cp - 0x10000
      t[#t + 1] = string.pack('<I2I2', 0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF))
      units = units + 2
    else
      t[#t + 1] = string.pack('<I2', cp)
      units = units + 1
    end
  end
  return table.concat(t), units
end

---------------------------------------------------------------------------
-- Locate the Name field inside the plugin state.
-- Layout near the end of the state:
--   [len:int32 LE][name:UTF-16LE x len][0x10 00 00 00][16-byte id][48 bytes]
-- Returns start position of the length prefix and the marker position (1-based).
---------------------------------------------------------------------------
local MARKER = '\16\0\0\0'

local function validString(d, start, L)
  if start < 1 then return false end
  if string.unpack('<I4', d, start) ~= L then return false end
  for k = 0, L - 1 do -- no NUL code units inside the name
    if d:sub(start + 4 + 2 * k, start + 5 + 2 * k) == '\0\0' then return false end
  end
  return true
end

local function findNameField(d)
  local n = #d
  -- 1) exact layout seen in SPAT Send (marker 68 bytes before end)
  local p = n - 68 + 1
  if p > 4 and d:sub(p, p + 3) == MARKER then
    for L = 0, 512 do
      local start = p - 4 - 2 * L
      if start < 1 then break end
      if validString(d, start, L) then return start, p end
    end
  end
  -- 2) fallback: scan backwards for the last length-prefixed string followed by the marker
  local pos = n - 3
  while pos > 4 do
    if d:sub(pos, pos + 3) == MARKER then
      for L = 1, 512 do
        local start = pos - 4 - 2 * L
        if start < 1 then break end
        if validString(d, start, L) then return start, pos end
      end
    end
    pos = pos - 1
  end
  return nil
end

local function setSendName(tr, fx, newName)
  local ok, chunk = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk')
  if not ok or chunk == '' then return false, 'could not read plugin state' end
  local d = b64dec(chunk)
  local start, marker = findNameField(d)
  if not start then return false, 'Name field not found in plugin state' end

  local utf16, units = toUTF16LE(newName)
  local newState = d:sub(1, start - 1) .. string.pack('<I4', units) .. utf16 .. d:sub(marker)
  if newState == d then return true end

  reaper.TrackFX_SetNamedConfigParm(tr, fx, 'vst_chunk', b64enc(newState))

  local ok2, check = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk')
  if not ok2 or not b64dec(check):find(string.pack('<I4', units) .. utf16, 1, true) then
    return false, 'plugin did not accept the new state'
  end
  return true
end


-- Plugin colour = last 4 bytes of the state, ARGB uint32 little-endian (B G R A)
local function setSendColor(tr, fx, r, g, b)
  local ok, chunk = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk')
  if not ok or chunk == '' then return false, 'could not read plugin state' end
  local d = b64dec(chunk)
  if #d < 4 or d:byte(#d) ~= 255 then return false, 'colour field not found in plugin state' end
  local col = string.char(b, g, r, 255)
  if d:sub(-4) == col then return true end
  reaper.TrackFX_SetNamedConfigParm(tr, fx, 'vst_chunk', b64enc(d:sub(1, -5) .. col))
  local ok2, check = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk')
  if not ok2 or b64dec(check):sub(-4) ~= col then return false, 'plugin did not accept the colour' end
  return true
end

-- copy the source track colour to the ToSpat track and its Send plugin (skipped if the source has no colour)
local function applySourceColor(srcTr, sendTr, fx)
  local c = reaper.GetMediaTrackInfo_Value(srcTr, 'I_CUSTOMCOLOR')
  if c == 0 then return true end
  reaper.SetMediaTrackInfo_Value(sendTr, 'I_CUSTOMCOLOR', c)
  local r, g, b = reaper.ColorFromNative(math.floor(c) & 0xFFFFFF)
  return setSendColor(sendTr, fx, r, g, b)
end

---------------------------------------------------------------------------
-- read helpers
---------------------------------------------------------------------------
local function fromUTF16LE(s)
  local out, i = {}, 1
  while i + 1 <= #s do
    local u = string.unpack('<I2', s, i); i = i + 2
    if u >= 0xD800 and u <= 0xDBFF and i + 1 <= #s then
      local lo = string.unpack('<I2', s, i); i = i + 2
      u = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)
    end
    out[#out + 1] = utf8.char(u)
  end
  return table.concat(out)
end

local function readState(tr, fx)
  local ok, chunk = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk')
  if not ok or chunk == '' then return nil end
  local d = b64dec(chunk)
  local name
  local start, marker = findNameField(d)
  if start then name = fromUTF16LE(d:sub(start + 4, marker - 1)) end
  local col
  if #d >= 4 and d:byte(#d) == 255 then
    local b, g, r = d:byte(#d - 3, #d - 1)
    col = { r, g, b }
  end
  return name, col
end

local function findSpatSend(tr)
  for fx = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, n = reaper.TrackFX_GetFXName(tr, fx, '')
    if n:find('Spat Revolution') and n:find('Send') then return fx end
  end
end

local function sourceTrack(tr)
  for r = 0, reaper.GetTrackNumSends(tr, -1) - 1 do
    local t
    if reaper.BR_GetMediaTrackSendInfo_Track then
      t = reaper.BR_GetMediaTrackSendInfo_Track(tr, -1, r, 0)
    else
      t = reaper.GetTrackSendInfo_Value(tr, -1, r, 'P_SRCTRACK')
    end
    if type(t) == 'userdata' and reaper.ValidatePtr2(0, t, 'MediaTrack*') then return t end
  end
end

-- parameter lookup by name (first predicate that matches wins), ReaVolution index as fallback
local function paramIndex(names, preds, fallbackIdx)
  for _, pred in ipairs(preds) do
    for p = 0, #names - 1 do
      if pred(names[p]) then return p end
    end
  end
  if fallbackIdx and fallbackIdx < #names then return fallbackIdx end
end

local function paramNames(tr, fx)
  local names, n = {}, reaper.TrackFX_GetNumParams(tr, fx)
  for p = 0, n - 1 do
    local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, '')
    names[p] = pn:lower():gsub('[%s_]', '')
  end
  return setmetatable(names, { __len = function() return n end })
end

local function fmt(tr, fx, p)
  if not p then return nil end
  local _, v = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, '')
  return v, reaper.TrackFX_GetParamNormalized(tr, fx, p)
end

local function num(v) return v and tonumber(v:match('%-?%d+%.?%d*')) end

local function eq(x) return function(s) return s == x end end
local function has(...)
  local words = { ... }
  return function(s)
    for _, w in ipairs(words) do if not s:find(w, 1, true) then return false end end
    return true
  end
end
local function posPred(word)
  return { eq('position' .. word), eq(word), function(s)
    return s:find(word, 1, true) and not s:find('max', 1, true) and not s:find('exponent', 1, true)
      and not s:find('speaker', 1, true) and not s:find('relative', 1, true)
  end }
end

local STREAMS = { [0] = 'ch', 'MS', 'A-Fmt', 'B-Fmt', 'UHJ', 'HOA2D', 'HOA3D', 'Binaural', 'Transaural' }

local function audioStream(tr)
  for fx = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, n = reaper.TrackFX_GetFXName(tr, fx, '')
    if n:find('Audio Stream', 1, true) then
      local st = math.floor(reaper.TrackFX_GetParam(tr, fx, 0) + 0.5)
      local ch = math.floor(reaper.TrackFX_GetParam(tr, fx, 1) + 0.5)
      local label = STREAMS[st] or ('type ' .. st)
      if st == 0 then label = (ch == 1 and 'mono') or (ch == 2 and 'stereo') or (ch .. 'ch') end
      return label, ch
    end
  end
end

local function outputs(tr)
  local parts = {}
  local nhw = reaper.GetTrackNumSends(tr, 1)
  if nhw > 0 then
    local d = math.floor(reaper.GetTrackSendInfo_Value(tr, 1, 0, 'I_DSTCHAN'))
    parts[#parts + 1] = 'HW' .. ((d & 1023) + 1) .. (nhw > 1 and '+' or '')
  end
  if reaper.GetMediaTrackInfo_Value(tr, 'B_MAINSEND') == 1 then parts[#parts + 1] = 'Mst' end
  return #parts > 0 and table.concat(parts, ' ') or '-'
end

local function nativeToRGB(c)
  if not c or c == 0 then return nil end
  local r, g, b = reaper.ColorFromNative(math.floor(c) & 0xFFFFFF)
  return { r, g, b }
end

local function sameRGB(a, b) return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end

---------------------------------------------------------------------------
-- model
---------------------------------------------------------------------------
local rows = {}

local function scan()
  rows = {}
  local idxCount = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local fx = findSpatSend(tr)
    if fx then
      local _, trName = reaper.GetTrackName(tr)
      local src = sourceTrack(tr)
      local expected
      if src then expected = select(2, reaper.GetTrackName(src)) end
      expected = expected or trName:match('^(.*) tr%d+')
      local name, col = readState(tr, fx)
      local names = paramNames(tr, fx)

      local idx = fmt(tr, fx, paramIndex(names, { eq('index'), eq('sourceindex') }))
      idx = idx and (idx:match('%d+') or idx) or '?'
      local _, lapN = fmt(tr, fx, paramIndex(names, { eq('lap'), eq('lapmode'), has('lap') }, 52))
      local _, thruN = fmt(tr, fx, paramIndex(names, { eq('thru'), has('thru') }, 53))
      local plugCh = num(fmt(tr, fx, paramIndex(names, { eq('numberofchannel'), eq('numberofchannels'), has('numberofchannel') }, 58)))
      local azi = num(fmt(tr, fx, paramIndex(names, posPred('azimuth'))))
      local dist = num(fmt(tr, fx, paramIndex(names, posPred('distance'))))
      local elev = num(fmt(tr, fx, paramIndex(names, posPred('elevation'))))

      local stream, streamCh = audioStream(tr)
      local trCh = math.floor(reaper.GetMediaTrackInfo_Value(tr, 'I_NCHAN'))

      local row = {
        tr = tr, fx = fx, src = src, trName = trName, name = name or '?', expected = expected,
        idx = idx, lap = lapN and lapN >= 0.5, thru = thruN and thruN >= 0.5, col = col, flags = {},
        azi = azi and ('%.0f'):format(azi) or '?', dist = dist and ('%.1f'):format(dist) or '?',
        elev = elev and ('%.0f'):format(elev) or '?',
        ch = (stream or '?') .. ' ' .. (plugCh and math.floor(plugCh) or '?'),
        out = outputs(tr),
      }

      local f = row.flags
      if not src then f[#f + 1] = 'No source'
      else
        if reaper.GetMediaTrackInfo_Value(src, 'B_MUTE') == 1 then f[#f + 1] = 'Source muted' end
        if reaper.GetMediaTrackInfo_Value(src, 'I_SOLO') > 0 then f[#f + 1] = 'Source solo' end
      end
      if reaper.GetMediaTrackInfo_Value(tr, 'B_MUTE') == 1 then f[#f + 1] = 'Muted' end
      if not reaper.TrackFX_GetEnabled(tr, fx) then f[#f + 1] = 'Bypassed' end
      if reaper.TrackFX_GetOffline(tr, fx) then f[#f + 1] = 'Offline' end
      -- odd streams live on an even REAPER track, the plugin then reports stream+1 channels (SPAT still sees the stream count)
      local pc = plugCh and math.floor(plugCh)
      if pc and streamCh and pc ~= streamCh and not (streamCh % 2 == 1 and pc == streamCh + 1) then
        f[#f + 1] = ('Ch mismatch (stream %d, plugin %d)'):format(streamCh, math.floor(plugCh))
      end
      if plugCh and trCh < plugCh then f[#f + 1] = ('Track ch %d < plugin %d'):format(trCh, math.floor(plugCh)) end
      if lapN and lapN < 0.5 then f[#f + 1] = 'LAP off' end

      idxCount[idx] = (idxCount[idx] or 0) + 1
      rows[#rows + 1] = row
    end
  end
  for _, r in ipairs(rows) do
    if r.idx ~= '?' and idxCount[r.idx] > 1 then table.insert(r.flags, 1, 'Index dup') end
    r.nameIssue = r.expected and r.expected ~= '' and r.name ~= r.expected
    if r.name == '' or r.name == 'Track Name' then table.insert(r.flags, 1, 'No name')
    elseif r.nameIssue then table.insert(r.flags, 1, 'Name != source') end
  end
end

-- rows to act on: selected ones if any list track is selected, otherwise all
local function actionRows()
  local sel = {}
  for _, r in ipairs(rows) do if reaper.IsTrackSelected(r.tr) then sel[#sel + 1] = r end end
  if #sel > 0 then return sel, true end
  return rows, false
end

local status, statusT = '', 0
local function setStatus(s) status = s; statusT = reaper.time_precise() end

local function fixNames()
  local list = actionRows()
  local n, bad = 0, 0
  reaper.Undo_BeginBlock()
  for _, r in ipairs(list) do
    if r.nameIssue then
      local ok = setSendName(r.tr, r.fx, r.expected)
      if ok then n = n + 1 else bad = bad + 1 end
    end
  end
  reaper.Undo_EndBlock('Spat Send overview: fix names', -1)
  setStatus(('Names fixed: %d%s'):format(n, bad > 0 and ('  failed: ' .. bad) or ''))
  scan()
end


---------------------------------------------------------------------------
-- Pre-show report
---------------------------------------------------------------------------
local function padR(str, w)
  local len = utf8.len(str) or #str
  if len >= w then return str end
  return str .. string.rep(' ', w - len)
end

local function exportReport()
  scan()
  local _, projFn = reaper.EnumProjects(-1, '')
  local dir, projName
  if projFn and projFn ~= '' then
    dir = projFn:match('^(.*)[/\\]'); projName = projFn:match('([^/\\]+)$')
  else
    dir = (os.getenv('HOME') or '') .. '/Desktop'; projName = '(unsaved project)'
  end
  local path = dir .. '/SpatSend_check_' .. os.date('%Y%m%d_%H%M') .. '.txt'

  local issues = {}
  for _, r in ipairs(rows) do if #r.flags > 0 then issues[#issues + 1] = r end end

  local L = {}
  L[#L + 1] = 'SPAT Send pre-show check'
  L[#L + 1] = 'Project : ' .. projName
  L[#L + 1] = 'Date    : ' .. os.date('%Y-%m-%d %H:%M')
  L[#L + 1] = ('Sends   : %d    with issues: %d'):format(#rows, #issues)
  L[#L + 1] = ''
  L[#L + 1] = '== ISSUES =='
  if #issues == 0 then L[#L + 1] = 'None' end
  for _, r in ipairs(issues) do
    L[#L + 1] = ('[ ] Idx %-4s %s  ->  %s'):format(r.idx, r.trName, table.concat(r.flags, ', '))
  end
  L[#L + 1] = ''
  L[#L + 1] = '== ALL SENDS =='
  L[#L + 1] = padR('Idx', 5) .. padR('Track', 26) .. padR('Name', 20) .. padR('Azi', 7) .. padR('Dist', 7) ..
    padR('Elev', 7) .. padR('LAP', 5) .. padR('Thru', 6) .. padR('Stream Ch', 13) .. padR('Out', 10) .. 'Status'
  for _, r in ipairs(rows) do
    L[#L + 1] = padR(r.idx, 5) .. padR(r.trName, 26) .. padR(r.name, 20) .. padR(r.azi, 7) .. padR(r.dist, 7) ..
      padR(r.elev, 7) .. padR(r.lap and 'On' or 'Off', 5) .. padR(r.thru and 'On' or 'Off', 6) ..
      padR(r.ch, 13) .. padR(r.out, 10) .. (#r.flags > 0 and table.concat(r.flags, ', ') or 'OK')
  end

  local f = io.open(path, 'w')
  if not f then reaper.MB('Could not write:\n' .. path, 'Spat Send report', 0); return end
  f:write(table.concat(L, '\n') .. '\n'); f:close()
  if reaper.CF_ShellExecute then reaper.CF_ShellExecute(path) end
  setStatus('Report saved: ' .. path)
end

---------------------------------------------------------------------------
-- GUI
---------------------------------------------------------------------------
local SECTION = 'Dreamscape_SpatOverview'
local TITLE = 'Spat Send Overview'
local scale, scroll, mouseDown, clicked = 1, 0, false, false
local lastClickT, lastClickRow = 0, nil
local lastChange, lastScanT = -1, 0

local function S(v) return math.floor(v * scale + 0.5) end
local function col(r, g, b) gfx.set(r / 255, g / 255, b / 255, 1) end
local function inside(x, y, w, h)
  return gfx.mouse_x >= x and gfx.mouse_x < x + w and gfx.mouse_y >= y and gfx.mouse_y < y + h
end
local function text(s, x, y) gfx.x = x; gfx.y = y; gfx.drawstr(s) end

local function clip(s, w)
  if gfx.measurestr(s) <= w then return s end
  while #s > 0 and gfx.measurestr(s .. '..') > w do
    s = s:sub(1, utf8.offset(s, -1) - 1)
  end
  return s .. '..'
end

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

local function loop()
  local ch = gfx.getchar()
  if ch < 0 then return end
  scale = math.max(1, gfx.ext_retina or 1)
  gfx.setfont(1, 'Arial', S(13))

  local down = (gfx.mouse_cap & 1) == 1
  clicked = down and not mouseDown
  mouseDown = down

  local now = reaper.time_precise()
  local change = reaper.GetProjectStateChangeCount(0)
  local playing = (reaper.GetPlayState() & 5) ~= 0 -- playing or recording
  if not playing and change ~= lastChange and now - lastScanT > 0.5 then
    lastChange = change; lastScanT = now; scan()
  end

  local pad, rowH, gap = S(8), S(22), S(4)
  local W = gfx.w
  local y = pad

  -- header / buttons
  local _, anySel = actionRows()
  local scope = anySel and ' (selected)' or ' (all)'
  local issues = 0
  for _, r in ipairs(rows) do if #r.flags > 0 then issues = issues + 1 end end
  col(200, 200, 200)
  text(('%d Spat Send(s)   %d with issues%s'):format(#rows, issues,
    playing and '   (auto refresh paused during playback)' or ''), pad, y + S(3))
  y = y + rowH
  local bw = math.floor((W - pad * 2 - gap * 2) / 3)
  if button('Fix names' .. scope, pad, y, bw, rowH, true) then
    if playing then setStatus('Stop playback first: Fix names reloads the plugin state')
    else fixNames() end
  end
  if button('Export report', pad + bw + gap, y, bw, rowH) then exportReport() end
  if button('Refresh', pad + (bw + gap) * 2, y, bw, rowH) then scan(); setStatus('Refreshed') end
  y = y + rowH + gap * 2

  -- columns
  local cw = W - pad * 2
  local fixed = { S(18), S(32), 0, 0, S(44), S(44), S(44), S(34), S(38), S(78), S(70), 0 }
  local used = 0
  for _, w in ipairs(fixed) do used = used + w end
  local rest = math.max(S(120), cw - used)
  fixed[3] = math.floor(rest * 0.22); fixed[4] = math.floor(rest * 0.20)
  fixed[12] = rest - fixed[3] - fixed[4]
  local xs = { pad }
  for k = 1, #fixed - 1 do xs[k + 1] = xs[k] + fixed[k] end
  local heads = { '', 'Idx', 'Track', 'Name', 'Azi', 'Dist', 'Elev', 'LAP', 'Thru', 'Stream Ch', 'Out', 'Status' }
  col(140, 140, 150)
  for k = 2, #heads do text(heads[k], xs[k] + S(3), y) end
  y = y + rowH

  -- list
  local listTop, listBottom = y, gfx.h - rowH - pad
  local visibleRows = math.max(1, math.floor((listBottom - listTop) / rowH))
  if gfx.mouse_wheel ~= 0 then
    scroll = scroll - math.floor(gfx.mouse_wheel / 120 * 3 + (gfx.mouse_wheel > 0 and 0.5 or -0.5))
    gfx.mouse_wheel = 0
  end
  scroll = math.max(0, math.min(scroll, #rows - visibleRows))

  if #rows == 0 then
    col(150, 150, 150); text('No Spat Revolution Send plugin in this project.', pad, listTop + S(4))
  end

  local cellY = 0
  local function cell(k, s, r, g, b)
    col(r or 230, g or 230, b or 230)
    text(clip(s, fixed[k] - S(6)), xs[k] + S(3), cellY)
  end

  for i = 1, visibleRows do
    local ri = scroll + i
    local r = rows[ri]
    if not r then break end
    if not reaper.ValidatePtr2(0, r.tr, 'MediaTrack*') then break end
    local ry = listTop + (i - 1) * rowH
    local hot = inside(pad, ry, cw, rowH)
    local sel = reaper.IsTrackSelected(r.tr)
    if sel then col(36, 70, 90) elseif hot then col(45, 45, 50) else col(32, 32, 35) end
    gfx.rect(pad, ry, cw, rowH - 1, 1)
    if r.col then col(r.col[1], r.col[2], r.col[3]) else col(90, 90, 90) end
    gfx.rect(xs[1] + S(3), ry + S(5), fixed[1] - S(6), rowH - S(11), 1)
    cellY = ry + S(4)
    cell(2, r.idx)
    cell(3, r.trName)
    if r.nameIssue then cell(4, r.name, 240, 170, 80) else cell(4, r.name) end
    cell(5, r.azi); cell(6, r.dist); cell(7, r.elev)
    if r.lap then cell(8, 'On', 80, 200, 120) else cell(8, 'Off', 220, 90, 90) end
    if r.thru then cell(9, 'On') else cell(9, 'Off', 150, 150, 150) end
    cell(10, r.ch)
    cell(11, r.out)
    if #r.flags > 0 then cell(12, table.concat(r.flags, ', '), 240, 120, 100)
    else cell(12, 'OK', 90, 170, 110) end

    if hot and clicked then
      local mods = gfx.mouse_cap
      if (mods & 4) == 4 or (mods & 8) == 8 then -- Cmd/Ctrl or Shift: toggle
        reaper.SetTrackSelected(r.tr, not sel)
      else
        reaper.SetOnlyTrackSelected(r.tr)
      end
      reaper.Main_OnCommand(40913, 0) -- scroll selected tracks into view
      if lastClickRow == ri and now - lastClickT < 0.35 then
        reaper.TrackFX_Show(r.tr, r.fx, 3) -- double click: open plugin window
      end
      lastClickRow, lastClickT = ri, now
    end
  end

  if #rows > visibleRows then
    local trackH = listBottom - listTop
    local barH = math.max(S(20), trackH * visibleRows / #rows)
    local barY = listTop + (trackH - barH) * scroll / (#rows - visibleRows)
    col(70, 70, 76); gfx.rect(W - pad - S(3), barY, S(3), barH, 1)
  end

  if status ~= '' and now - statusT < 4 then
    col(120, 200, 140); text(status, pad, gfx.h - rowH)
  else
    col(110, 110, 110); text('Click: select   Cmd/Shift+click: add   Double-click: open plugin', pad, gfx.h - rowH)
  end

  gfx.update()
  reaper.defer(loop)
end

---------------------------------------------------------------------------
local _, _, sec, cmd = reaper.get_action_context()
reaper.atexit(function()
  reaper.SetExtState(SECTION, 'dock', tostring(gfx.dock(-1)), true)
  reaper.SetExtState(SECTION, 'w', tostring(gfx.w / scale), true)
  reaper.SetExtState(SECTION, 'h', tostring(gfx.h / scale), true)
  reaper.SetToggleCommandState(sec, cmd, 0); reaper.RefreshToolbar2(sec, cmd)
  gfx.quit()
end)

gfx.ext_retina = 1
gfx.clear = 28 + 28 * 256 + 30 * 65536
gfx.init(TITLE, tonumber(reaper.GetExtState(SECTION, 'w')) or 1300, tonumber(reaper.GetExtState(SECTION, 'h')) or 480,
  tonumber(reaper.GetExtState(SECTION, 'dock')) or 0)
reaper.SetToggleCommandState(sec, cmd, 1); reaper.RefreshToolbar2(sec, cmd)
scan()
loop()
