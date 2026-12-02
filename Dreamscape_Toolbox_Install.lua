-- @description Dreamscape REAPER Toolbox - installer
-- @version 1.1.0
-- @author Dreamscape
-- Run once from REAPER (Actions > Load ReaScript). Installs the toolbox scripts and toolbar icons, registers
-- the actions, patches the ReaVolution routing script and adds toolbar buttons with icons.

local PATCH = {
  { [=====[
Pecquais
--Description : This script send the selected tracks to Spat Revolution.
--v1.0.0]=====], [=====[

--v1.1.0 (Dreamscape) : Send plugin Name is filled with the source track name automatically
--v1.2.0 (Dreamscape) : source track colour is copied to the ToSpat track and the Send plugin Color]=====] },
  { [=====[
uide", "Library not found", 0)
    return
end

loadfile(libPath .. "reaVolutionLib.lua")()]=====], [=====[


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
-- [Dreamscape] end helpers ---------------------------------------------------]=====] },
  { [=====[
er(reaper.GetExtState( "ReaVolution", "Send_No master send" ))

  local noMoreHardware = 0]=====], [=====[

  local nameErrors = {} -- [Dreamscape]]=====] },
  { [=====[
tSendFX, parameterNumberOfChannel, (childNumCh-1)*denormalize_NumberOfSpeaker)

          ]=====], [=====[
  -- [Dreamscape] write source track name into the Send plugin Name field
            if spatSendFX and spatSendFX >= 0 then
              local okName, errName = setSendName(trSend, spatSendFX, trName)
              if not okName then nameErrors[#nameErrors+1] = trName .. ' : ' .. errName end
              local colSrc = (reaper.GetMediaTrackInfo_Value(childArr[j+1], 'I_CUSTOMCOLOR') ~= 0) and childArr[j+1] or tr
              local okCol, errCol = applySourceColor(colSrc, trSend, spatSendFX)
              if not okCol then nameErrors[#nameErrors+1] = trName .. ' : ' .. errCol end
            end

          ]=====] },
  { [=====[
ed(trSend, spatSendFX, parameterNumberOfChannel, (trNumCh-1)*denormalize_NumberOfSpeaker)
]=====], [=====[

        -- [Dreamscape] write source track name into the Send plugin Name field
        if spatSendFX and spatSendFX >= 0 then
          local okName, errName = setSendName(trSend, spatSendFX, trName)
          if not okName then nameErrors[#nameErrors+1] = trName .. ' : ' .. errName end
          local okCol, errCol = applySourceColor(tr, trSend, spatSendFX)
          if not okCol then nameErrors[#nameErrors+1] = trName .. ' : ' .. errCol end
        end
]=====] },
  { [=====[
per.PreventUIRefresh(frames)
  reaper.Undo_EndBlock("Send tracks to Spat Revolution", -1)
]=====], [=====[
  if #nameErrors > 0 then -- [Dreamscape]
    reaper.MB('Send plugin Name/Color could not be set:\n\n' .. table.concat(nameErrors, '\n'), 'Spat Send name', 0)
  end
]=====] },
}

local TOOLBOX   = 'Dreamscape REAPER Toolbox'
local VERSION   = '1.1.0'
local SEP       = package.config:sub(1, 1)

-- files shipped next to this installer  ->  installed under <REAPER resource>/Scripts/Dreamscape REAPER Toolbox/
local FILES = {
  { src = 'randomize/Dreamscape_Randomize.lua',        toolbar = 'Randomize',     icon = 'dreamscape_randomize.png' },
  { src = 'spat/Dreamscape_Spat Send overview.lua',    toolbar = 'Spat Overview', icon = 'dreamscape_spat_overview.png' },
  { src = 'spat/Dreamscape_Spat automation lanes.lua', toolbar = 'Spat Lanes',    icon = 'dreamscape_spat_lanes.png' },
  { src = 'spat/Dreamscape_Spat set Send names.lua' },
}

-- toolbar icons -> <resource>/Data/toolbar_icons (+ 150 / 200 % folders)
local ICONS = { 'dreamscape_randomize.png', 'dreamscape_spat_overview.png',
                'dreamscape_spat_lanes.png', 'dreamscape_spat_names.png' }

local REAVOLUTION_ROUTING = 'Routing/jlp_Send Track Channels to Spat Revolution.lua'
local REAVOLUTION_MUTE    = 'Menuing/jlp_Mute toggle.lua'
local REAVOLUTION_SOLO    = 'Menuing/jlp_Solo toggle.lua'

---------------------------------------------------------------------------
local log = {}
local function say(s) log[#log + 1] = s end

local function readFile(path)
  local f = io.open(path, 'rb'); if not f then return nil end
  local d = f:read('*a'); f:close(); return d
end

local function writeFile(path, data)
  local f = io.open(path, 'wb'); if not f then return false end
  f:write(data); f:close(); return true
end

local function exists(path) local f = io.open(path, 'rb'); if f then f:close(); return true end end

local function canWrite(dir)
  local probe = dir .. SEP .. '.dreamscape_write_test'
  if writeFile(probe, 'x') then os.remove(probe); return true end
  return false
end

local function count(hay, needle)
  local n, i = 0, 1
  while true do
    local a, b = hay:find(needle, i, true)
    if not a then return n end
    n = n + 1; i = b + 1
  end
end

---------------------------------------------------------------------------
-- 1. copy + register scripts
---------------------------------------------------------------------------
local function installScripts(pkgDir, res)
  local dest = res .. SEP .. 'Scripts' .. SEP .. TOOLBOX
  reaper.RecursiveCreateDirectory(dest, 0)
  local ids = {}
  for i, f in ipairs(FILES) do
    local data = readFile(pkgDir .. SEP .. f.src)
    if not data then
      say('! Missing in package: ' .. f.src)
    else
      local name = f.src:match('([^/]+)$')
      local target = dest .. SEP .. name
      if writeFile(target, data) then
        local id = reaper.AddRemoveReaScript(true, 0, target, true)
        ids[#ids + 1] = { id = id, label = f.toolbar, icon = f.icon, name = name }
        say(('+ %s (action %s)'):format(name, id ~= 0 and 'registered' or 'NOT registered'))
      else
        say('! Could not write ' .. target)
      end
    end
  end
  return ids
end

---------------------------------------------------------------------------
-- 1b. toolbar icons (also usable from REAPER's own icon picker)
---------------------------------------------------------------------------
local function installIcons(pkgDir, res)
  local n = 0
  for _, sub in ipairs({ '', '150', '200' }) do
    local srcDir = pkgDir .. SEP .. 'icons' .. SEP .. 'toolbar_icons' .. (sub ~= '' and (SEP .. sub) or '')
    local dstDir = res .. SEP .. 'Data' .. SEP .. 'toolbar_icons' .. (sub ~= '' and (SEP .. sub) or '')
    reaper.RecursiveCreateDirectory(dstDir, 0)
    for _, name in ipairs(ICONS) do
      local data = readFile(srcDir .. SEP .. name)
      if data and writeFile(dstDir .. SEP .. name, data) then n = n + 1 end
    end
  end
  if n == #ICONS * 3 then say('+ ' .. #ICONS .. ' toolbar icons installed (Data/toolbar_icons)')
  else say(('! Only %d of %d icon files installed'):format(n, #ICONS * 3)) end
end

---------------------------------------------------------------------------
-- 2. patch ReaVolution routing script (Name + colour on "Route selected tracks to Spat Revolution")
---------------------------------------------------------------------------
local function reavolutionRoot()
  local lib = reaper.GetExtState('Reaper Evolution', 'libPath')
  if lib == '' then return nil end
  return (lib:gsub('[/\\]?Library[/\\]?$', ''))
end

local function patchReaVolution()
  local root = reavolutionRoot()
  if not root then say('- ReaVolution not found: routing patch skipped'); return end
  local path = root .. SEP .. REAVOLUTION_ROUTING:gsub('/', SEP)
  local c = readFile(path)
  if not c then say('- ReaVolution routing script not found: patch skipped'); return end
  if c:find('(Dreamscape) : source track colour', 1, true) then
    say('= ReaVolution routing script already patched'); return
  end
  local crlf = c:find('\r\n', 1, true) ~= nil
  local cn = c:gsub('\r\n', '\n')
  for _, p in ipairs(PATCH) do
    if count(cn, p[1]) ~= 1 then
      say('! ReaVolution routing script is a different version: patch skipped (file unchanged)')
      return
    end
  end
  local out = cn
  for _, p in ipairs(PATCH) do
    local _, b = out:find(p[1], 1, true)
    out = out:sub(1, b) .. p[2] .. out:sub(b + 1)
  end
  if crlf then out = out:gsub('\n', '\r\n') end
  local bak = path .. '.bak'
  if not exists(bak) and not writeFile(bak, c) then say('! Could not write backup, patch skipped'); return end
  if writeFile(path, out) then say('+ ReaVolution routing patched (Name + colour). Backup: ' .. bak)
  else say('! Could not write ReaVolution routing script (permissions?)') end
end

---------------------------------------------------------------------------
-- 3. toolbar buttons
---------------------------------------------------------------------------
local function cmdString(id)
  local s = reaper.ReverseNamedCommandLookup(id)
  return s and ('_' .. s) or tostring(id)
end

local function parseIni(text)
  local sections, order, cur = {}, {}, nil
  for line in (text .. '\n'):gmatch('(.-)\r?\n') do
    local name = line:match('^%[(.-)%]%s*$')
    if name then
      cur = { name = name, lines = {} }; sections[name] = cur; order[#order + 1] = cur
    elseif cur then
      cur.lines[#cur.lines + 1] = line
    else
      order[#order + 1] = { raw = line }
    end
  end
  return sections, order
end

local function iniText(order)
  local out = {}
  for _, s in ipairs(order) do
    if s.raw then out[#out + 1] = s.raw
    else
      out[#out + 1] = '[' .. s.name .. ']'
      for _, l in ipairs(s.lines) do out[#out + 1] = l end
    end
  end
  while out[#out] == '' do out[#out] = nil end
  return table.concat(out, '\n') .. '\n'
end

local function findToolbar(sections, order)
  -- the toolbar that holds the ReaVolution M / S buttons
  local root = reavolutionRoot()
  local wanted = {}
  if root then
    for _, rel in ipairs({ REAVOLUTION_MUTE, REAVOLUTION_SOLO }) do
      local p = root .. SEP .. rel:gsub('/', SEP)
      if exists(p) then
        local id = reaper.AddRemoveReaScript(true, 0, p, false)
        if id ~= 0 then wanted[#wanted + 1] = cmdString(id) end
      end
    end
  end
  for _, s in ipairs(order) do
    if s.name and s.name:lower():find('toolbar') then
      for _, l in ipairs(s.lines) do
        for _, w in ipairs(wanted) do
          if l:match('^item_%d+=' .. w:gsub('%p', '%%%0') .. '[%s]') or l:match('^item_%d+=' .. w:gsub('%p', '%%%0') .. '$') then
            return s
          end
        end
      end
    end
  end
  return sections['Main toolbar']
end

local function addToolbarButtons(res, ids)
  local iniPath = res .. SEP .. 'reaper-menu.ini'
  local text = readFile(iniPath)
  if not text then say('- reaper-menu.ini not found: toolbar buttons skipped'); return false end
  local sections, order = parseIni(text)
  local tb = findToolbar(sections, order)
  if not tb then
    say('- Customised toolbar not found: add the buttons by hand (right-click toolbar > Customize)')
    return false
  end
  local maxIdx, have, hasIcon = -1, {}, {}
  for _, l in ipairs(tb.lines) do
    local n, cmd = l:match('^item_(%d+)=(%S+)')
    if n then maxIdx = math.max(maxIdx, tonumber(n)); have[cmd] = tonumber(n) end
    local i = l:match('^icon_(%d+)=')
    if i then hasIcon[tonumber(i)] = true end
  end
  local insertAt = #tb.lines
  while insertAt > 0 and tb.lines[insertAt] == '' do insertAt = insertAt - 1 end
  local added, iconed = 0, 0
  for _, t in ipairs(ids) do
    if t.label and t.id ~= 0 then
      local cmd = cmdString(t.id)
      local idx = have[cmd]
      if not idx then
        maxIdx = maxIdx + 1; idx = maxIdx
        insertAt = insertAt + 1
        table.insert(tb.lines, insertAt, ('item_%d=%s %s'):format(idx, cmd, t.label))
        added = added + 1
      end
      -- give our buttons their icon; an icon the user picked is never replaced
      if t.icon and not hasIcon[idx] then
        insertAt = insertAt + 1
        table.insert(tb.lines, insertAt, ('icon_%d=%s'):format(idx, t.icon))
        hasIcon[idx] = true
        iconed = iconed + 1
      end
    end
  end
  if added == 0 and iconed == 0 then say('= Toolbar "' .. tb.name .. '" already has the buttons and icons'); return false end
  if not exists(iniPath .. '.dreamscape-backup') then writeFile(iniPath .. '.dreamscape-backup', text) end
  if writeFile(iniPath, iniText(order)) then
    say(('+ Toolbar "%s": %d button(s) added, %d icon(s) set'):format(tb.name, added, iconed))
    return true
  end
  say('! Could not write reaper-menu.ini (permissions?)')
  return false
end

---------------------------------------------------------------------------
local function main()
  local pkgDir = ({ reaper.get_action_context() })[2]:match('^(.*)[/\\]')
  local res = reaper.GetResourcePath()

  if not canWrite(res) or not canWrite(res .. SEP .. 'Scripts') then
    reaper.MB('REAPER cannot write to its own folder:\n' .. res .. '\n\n' ..
      'Fix the permission once in Terminal, then run this installer again:\n\n' ..
      'sudo chown -R $(whoami) "' .. res .. '"', TOOLBOX, 0)
    return
  end

  local ok = reaper.MB(TOOLBOX .. ' ' .. VERSION .. ' will:\n\n' ..
    '1. install Randomize and the SPAT tools in Scripts/' .. TOOLBOX .. '\n' ..
    '2. patch the ReaVolution "Route selected tracks to Spat Revolution" script\n' ..
    '    (Send Name + colour; original kept as .bak)\n' ..
    '3. install the Dreamscape toolbar icons and add Randomize / Spat Overview / Spat Lanes\n' ..
    '    buttons (with icons) next to the ReaVolution M / S toolbar buttons\n\n' ..
    'Close the Randomize / Spat windows if they are open. Continue?', TOOLBOX, 1)
  if ok ~= 1 then return end

  local ids = installScripts(pkgDir, res)
  installIcons(pkgDir, res)
  patchReaVolution()
  local tbChanged = addToolbarButtons(res, ids)
  reaper.SetExtState('Dreamscape Toolbox', 'version', VERSION, true)

  reaper.MB(table.concat(log, '\n') ..
    (tbChanged and '\n\nRestart REAPER now to see the new toolbar buttons.\n(Do not edit toolbars before restarting.)' or ''),
    TOOLBOX .. ' - done', 0)
end

main()
