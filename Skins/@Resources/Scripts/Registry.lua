-- TRUE REALITY // CINEMATIC - module registry
-- Reads Rainmeter.ini and lights a lamp for every suite module that is loaded.
-- Lamps are meters R1..Rn; the module list comes from the Modules option.

local mods = {}
local path

function Initialize()
  path = SKIN:GetVariable('SETTINGSPATH') .. 'Rainmeter.ini'
  for name in string.gmatch(SELF:GetOption('Modules', ''), '[^|]+') do
    table.insert(mods, name)
  end
  cOn = SKIN:GetVariable('cTeal')
  cOff = SKIN:GetVariable('cDim')
end

function Update()
  local f = io.open(path, 'r')
  if not f then return 0 end
  local txt = f:read('*all')
  f:close()
  -- Rainmeter.ini is UTF-16 on some installs: strip NULs so ASCII matching works
  txt = txt:gsub('%z', '')
  local online = 0
  for i, name in ipairs(mods) do
    local sec = '[True Reality Cinematic Wide\\' .. name .. ']'
    local s, e = txt:find(sec, 1, true)
    local active = false
    if e then
      local block = txt:sub(e + 1, e + 400)
      local nextSec = block:find('\n%[')
      if nextSec then block = block:sub(1, nextSec) end
      active = block:find('Active=1', 1, true) ~= nil
    end
    if active then online = online + 1 end
    SKIN:Bang('!SetOption', 'R' .. i, 'FontColor', (active and cOn or cOff) .. ',255')
    SKIN:Bang('!SetOption', 'RL' .. i, 'Shape',
      'Rectangle 0,0,7.407,7.407 | Fill Color ' .. (active and cOn .. ',255' or cOff .. ',90') .. ' | StrokeWidth 0')
  end
  -- node key: stable short hash of the computer name (no serials exposed)
  local host = SKIN:GetMeasure('mHost') and SKIN:GetMeasure('mHost'):GetStringValue() or ''
  local user = SKIN:GetMeasure('mUser') and SKIN:GetMeasure('mUser'):GetStringValue() or ''
  local h = 5381
  for i = 1, #host do h = (h * 33 + host:byte(i)) % 4294967296 end
  local key = string.format('TR-%04X-%04X', math.floor(h / 65536) % 65536, h % 65536)
  SKIN:Bang('!SetVariable', 'NodeKey', key)
  if SKIN:GetVariable('Privacy', '0') == '1' then
    SKIN:Bang('!SetVariable', 'HostShown', 'NODE ' .. key:sub(4))
    SKIN:Bang('!SetVariable', 'UserShown', 'REDACTED')
  else
    SKIN:Bang('!SetVariable', 'HostShown', host)
    SKIN:Bang('!SetVariable', 'UserShown', user)
  end
  SKIN:Bang('!SetVariable', 'Online', tostring(online))
  SKIN:Bang('!SetVariable', 'ModTotal', tostring(#mods))
  SKIN:Bang('!UpdateMeterGroup', 'Reg')
  return online
end
