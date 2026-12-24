-- TRUE REALITY // CINEMATIC - Settings skin controller
-- Validates the Navigation form, writes changes to @Resources\Settings.inc
-- and refreshes the TRCinematic group so every module picks them up.

local WINDOW_WIDTH = 1120
local WINDOW_HEIGHT = 640

local colors = {}
local settingsFile = ''
local configName = 'True Reality Cinematic Wide\\Settings'

local function trim(s)
  return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function utf8len(s)
  local _, n = s:gsub('[%z\1-\127\194-\244][\128-\191]*', '')
  return n
end

-- Accepts '.' or ',' as the decimal separator and returns a canonical string.
local function normalizeDecimal(s)
  s = s:gsub(',', '.')
  if not (s:match('^[+-]?%d+%.?%d*$') or s:match('^[+-]?%.%d+$')) then
    return nil
  end
  local sign = ''
  local first = s:sub(1, 1)
  if first == '+' or first == '-' then
    sign = first
    s = s:sub(2)
  end
  if s:sub(1, 1) == '.' then s = '0' .. s end
  s = s:gsub('%.$', '')
  if s == '' then return nil end
  if sign == '+' then sign = '' end
  if sign == '-' and tonumber(s) == 0 then sign = '' end
  return sign .. s
end

local FIELDS = {
  Latitude = {
    label = 'LATITUDE',
    validate = function(v)
      if #v > 32 then return nil, 'LATITUDE IS TOO LONG' end
      local n = normalizeDecimal(v)
      if not n then return nil, 'LATITUDE MUST BE A NUMBER' end
      local x = tonumber(n)
      if not x or x < -90 or x > 90 then
        return nil, 'LATITUDE MUST BE BETWEEN -90 AND 90'
      end
      return n
    end,
  },
  Longitude = {
    label = 'LONGITUDE',
    validate = function(v)
      if #v > 32 then return nil, 'LONGITUDE IS TOO LONG' end
      local n = normalizeDecimal(v)
      if not n then return nil, 'LONGITUDE MUST BE A NUMBER' end
      local x = tonumber(n)
      if not x or x < -180 or x > 180 then
        return nil, 'LONGITUDE MUST BE BETWEEN -180 AND 180'
      end
      return n
    end,
  },
  LocationName = {
    label = 'LOCATION NAME',
    validate = function(v)
      v = trim(v)
      if v == '' then return nil, 'LOCATION NAME IS REQUIRED' end
      if utf8len(v) > 32 then return nil, 'LOCATION NAME: 32 CHARACTERS MAX' end
      if v:find('%c') then return nil, 'LOCATION NAME HAS INVALID CHARACTERS' end
      if v:find('#', 1, true) or v:find('"', 1, true) then
        return nil, 'LOCATION NAME CANNOT CONTAIN " OR #'
      end
      return v
    end,
  },
  ScreenFacing = {
    label = 'SCREEN FACING',
    validate = function(v)
      if #v > 8 or not v:match('^%d+$') then
        return nil, 'SCREEN FACING MUST BE A WHOLE NUMBER FROM 0 TO 359'
      end
      local n = tonumber(v)
      if not n or n < 0 or n > 359 then
        return nil, 'SCREEN FACING MUST BE A WHOLE NUMBER FROM 0 TO 359'
      end
      return tostring(n)
    end,
  },
}

local function setStatus(message, colorKey)
  SKIN:Bang('!SetVariable', 'StatusMsg', message)
  SKIN:Bang('!SetVariable', 'StatusColor', colors[colorKey] or colors.grey)
  SKIN:Bang('!UpdateMeter', 'Status')
  SKIN:Bang('!UpdateMeter', 'StatusLamp')
  SKIN:Bang('!Redraw')
end

function Center()
  local sx = tonumber(SKIN:GetVariable('SCREENAREAX', '0')) or 0
  local sy = tonumber(SKIN:GetVariable('SCREENAREAY', '0')) or 0
  local sw = tonumber(SKIN:GetVariable('SCREENAREAWIDTH', '3840')) or 3840
  local sh = tonumber(SKIN:GetVariable('SCREENAREAHEIGHT', '1600')) or 1600
  local x = math.floor(sx + (sw - WINDOW_WIDTH) / 2)
  local y = math.floor(sy + (sh - WINDOW_HEIGHT) / 2)
  SKIN:Bang('!Move', tostring(x), tostring(y))
end

function Initialize()
  colors.grey = SKIN:GetVariable('cGrey', '138,160,178')
  colors.teal = SKIN:GetVariable('cTeal', '52,212,184')
  colors.red = SKIN:GetVariable('cRed', '240,74,74')
  colors.cyan = SKIN:GetVariable('cCyan', '64,214,236')

  local root = SKIN:GetVariable('ROOTCONFIGPATH', '')
  if root ~= '' and root:sub(-1) ~= '\\' then root = root .. '\\' end
  settingsFile = root .. '@Resources\\Settings.inc'

  local rootConfig = SKIN:GetVariable('ROOTCONFIG', '')
  if rootConfig ~= '' then configName = rootConfig .. '\\Settings' end

  Center()
end

function Update()
  return 0
end

function Save(field)
  local spec = FIELDS[field]
  if not spec then return end

  local raw = SKIN:GetVariable('_in', '')
  local value, err = spec.validate(raw)
  if not value then
    setStatus(err, 'red')
    return
  end

  SKIN:Bang('!WriteKeyValue', 'Variables', field, value, settingsFile)
  SKIN:Bang('!SetVariable', field, value)
  SKIN:Bang('!UpdateMeasure', 'mInput')
  SKIN:Bang('!UpdateMeasure', 'mFacing')
  SKIN:Bang('!UpdateMeterGroup', 'Form')
  SKIN:Bang('!UpdateMeterGroup', 'Preview')
  SKIN:Bang('!RefreshGroup', 'TRCinematic')
  SKIN:Bang('!Redraw')
  setStatus(spec.label .. ' SAVED // UPDATING MODULES', 'teal')
end

function RefreshAll()
  SKIN:Bang('!RefreshGroup', 'TRCinematic')
  setStatus('ALL MODULES REFRESHED', 'teal')
end

function Close()
  SKIN:Bang('!DeactivateConfig', configName)
end
