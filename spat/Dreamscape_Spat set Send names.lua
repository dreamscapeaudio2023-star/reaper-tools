--Script Name : SpatRevo - Set Send plugin name from track name
--Description : For every selected track that hosts a "Spat Revolution - Send" plugin,
--              writes the part of the track name before " tr<N>" into the plugin's Name field.
--              e.g. track "claudetest tr1 ToSpat"  ->  plugin Name "claudetest"
--Requires    : REAPER 7.x (TrackFX_Get/SetNamedConfigParm "vst_chunk")
--v1.0.0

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

---------------------------------------------------------------------------
-- Name rule: "claudetest tr1 ToSpat" -> "claudetest"
---------------------------------------------------------------------------
local function baseName(trName)
  return trName:match('^(.*) tr%d+ ToSpat$') or trName:match('^(.*) tr%d+')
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

---------------------------------------------------------------------------
function main()
  local cnt = reaper.CountSelectedTracks(0)
  if cnt == 0 then
    reaper.MB('Select the "... trN ToSpat" tracks first.', 'Spat Send name', 0)
    return
  end

  local done, problems = 0, {}
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)

  for i = 0, cnt - 1 do
    local tr = reaper.GetSelectedTrack(0, i)
    local _, trName = reaper.GetTrackName(tr)
    local name = baseName(trName)
    local found = false

    for fx = 0, reaper.TrackFX_GetCount(tr) - 1 do
      local _, fxName = reaper.TrackFX_GetFXName(tr, fx, '')
      if fxName:find('Spat Revolution') and fxName:find('Send') then
        found = true
        if not name or name == '' then
          problems[#problems + 1] = trName .. ' : no " trN" in track name, skipped'
        else
          local ok, err = setSendName(tr, fx, name)
          if ok then done = done + 1
          else problems[#problems + 1] = trName .. ' : ' .. err end
        end
      end
    end
    if not found then
      problems[#problems + 1] = trName .. ' : no Spat Revolution Send plugin, skipped'
    end
  end

  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock('Set Spat Send plugin names from track names', -1)

  if #problems > 0 then
    reaper.MB(done .. ' plugin(s) renamed.\n\n' .. table.concat(problems, '\n'), 'Spat Send name', 0)
  end
end

main()
