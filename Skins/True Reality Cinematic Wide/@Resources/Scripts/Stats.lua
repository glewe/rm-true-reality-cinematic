-- TRUE REALITY // CINEMATIC - rolling statistics for Data Analysis
-- For each channel keeps a window of samples and publishes NOW / AVG / PEAK / MIN
-- as variables  <Name>Now  <Name>Avg  <Name>Peak  <Name>Min.

local ch = {}
local window = 120

function Initialize()
  window = tonumber(SELF:GetOption('Window', '120'))
  local list = SELF:GetOption('Channels', '')
  for spec in string.gmatch(list, '[^|]+') do
    local name, measure, kind = string.match(spec, '%s*(%w+)%s*:%s*([%w_]+)%s*:?%s*(%w*)')
    if name then table.insert(ch, { name = name, m = measure, kind = kind, buf = {}, i = 0 }) end
  end
end

local function fmt(kind, v)
  if kind == 'rate' then
    if v >= 1048576 then return string.format('%.1fM', v / 1048576) end
    if v >= 1024 then return string.format('%.0fK', v / 1024) end
    return string.format('%.0fB', v)
  elseif kind == 'temp' then
    return string.format('%.0f', v)
  end
  return string.format('%.0f', v)
end

function Update()
  local load = 0
  for _, c in ipairs(ch) do
    local ms = SKIN:GetMeasure(c.m)
    local v = ms and ms:GetValue() or 0
    c.i = c.i % window + 1
    c.buf[c.i] = v
    local sum, peak, min, n = 0, -1e18, 1e18, 0
    for _, x in pairs(c.buf) do
      sum = sum + x; n = n + 1
      if x > peak then peak = x end
      if x < min then min = x end
    end
    local avg = n > 0 and sum / n or 0
    SKIN:Bang('!SetVariable', c.name .. 'Now', fmt(c.kind, v))
    SKIN:Bang('!SetVariable', c.name .. 'Avg', fmt(c.kind, avg))
    SKIN:Bang('!SetVariable', c.name .. 'Peak', fmt(c.kind, peak))
    SKIN:Bang('!SetVariable', c.name .. 'Min', fmt(c.kind, min))
    SKIN:Bang('!SetVariable', c.name .. 'AvgRaw', string.format('%.2f', avg))
    SKIN:Bang('!SetVariable', c.name .. 'PeakRaw', string.format('%.2f', peak))
    if c.kind == '' then load = math.max(load, avg) end
  end
  SKIN:Bang('!SetVariable', 'Samples', tostring(math.min(window, #ch > 0 and #ch[1].buf or 0)))
  return load
end
