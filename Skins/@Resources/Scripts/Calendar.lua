-- TRUE REALITY // CINEMATIC - month grid (ISO weeks, Monday first)
-- Meters D1..D42 (day numbers), W1..W6 (ISO week numbers).

local lastKey = ''

function Initialize()
  cToday = SELF:GetOption('Today', '255,255,255')
  cDay = SELF:GetOption('Day', '200,220,235')
  cWeekend = SELF:GetOption('Weekend', '240,178,72')
  cOther = SELF:GetOption('Other', '84,110,130,120')
end

local function isoWeek(t)
  local wd = tonumber(os.date('%w', t)); if wd == 0 then wd = 7 end
  local thursday = t + (4 - wd) * 86400
  local yday = tonumber(os.date('%j', thursday))
  return math.floor((yday - 1) / 7) + 1
end

function Update()
  local now = os.date('*t')
  local key = now.year .. '-' .. now.month .. '-' .. now.day
  if key == lastKey then return 0 end
  lastKey = key

  local first = os.time({ year = now.year, month = now.month, day = 1, hour = 12 })
  local wd = tonumber(os.date('%w', first)); if wd == 0 then wd = 7 end
  local start = first - (wd - 1) * 86400

  for i = 1, 42 do
    local t = start + (i - 1) * 86400
    local d = os.date('*t', t)
    local col
    if d.month ~= now.month then col = cOther
    elseif d.day == now.day then col = cToday
    elseif d.wday == 1 or d.wday == 7 then col = cWeekend
    else col = cDay end
    SKIN:Bang('!SetOption', 'D' .. i, 'Text', tostring(d.day))
    SKIN:Bang('!SetOption', 'D' .. i, 'FontColor', col)
    if d.month == now.month and d.day == now.day then
      local col_i = (i - 1) % 7
      local row_i = math.floor((i - 1) / 7)
      SKIN:Bang('!SetVariable', 'TodayCol', tostring(col_i))
      SKIN:Bang('!SetVariable', 'TodayRow', tostring(row_i))
    end
    if (i - 1) % 7 == 0 then
      SKIN:Bang('!SetOption', 'W' .. (math.floor((i - 1) / 7) + 1), 'Text', string.format('%02d', isoWeek(t)))
    end
  end
  SKIN:Bang('!SetOption', 'MonthTitle', 'Text', string.upper(os.date('%B %Y', first)))
  SKIN:Bang('!UpdateMeterGroup', 'Cal')
  return 1
end
