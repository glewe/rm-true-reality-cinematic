-- TRUE REALITY // CINEMATIC - transmission log
-- Records genuine state changes observed by the suite, newest first.
-- Meters: LT1..LTn (time), LC1..LCn (channel), LM1..LMn (message), LB1..LBn (severity bar)

local log = {}
local state = {}
local lines = 7
local tick = 0

local SEV = {}

function Initialize()
  lines = tonumber(SELF:GetOption('Lines', '7'))
  SEV.INFO = SKIN:GetVariable('cCyan')
  SEV.OK = SKIN:GetVariable('cTeal')
  SEV.NOTE = SKIN:GetVariable('cAmber')
  SEV.WARN = SKIN:GetVariable('cRed')
  SEV.MEDIA = SKIN:GetVariable('cMagenta')
  SEV.NAV = SKIN:GetVariable('cBlue')
  push('SYS', 'INFO', 'TRANSMISSION LOG ONLINE // MONITORING ' .. (SKIN:GetVariable('ModuleCount', '14')) .. ' MODULES')
end

function push(chan, sev, msg)
  table.insert(log, 1, { t = os.date('%H:%M:%S'), c = chan, s = sev, m = msg })
  while #log > lines do table.remove(log) end
  render()
end

function render()
  for i = 1, lines do
    local e = log[i]
    local a = math.floor(255 - (i - 1) * (150 / lines))
    if e then
      local col = SEV[e.s] or SEV.INFO
      SKIN:Bang('!SetOption', 'LT' .. i, 'Text', e.t)
      SKIN:Bang('!SetOption', 'LC' .. i, 'Text', e.c)
      SKIN:Bang('!SetOption', 'LC' .. i, 'FontColor', col .. ',' .. a)
      SKIN:Bang('!SetOption', 'LM' .. i, 'Text', e.m)
      SKIN:Bang('!SetOption', 'LM' .. i, 'FontColor', '236,244,250,' .. a)
      SKIN:Bang('!SetOption', 'LT' .. i, 'FontColor', '138,160,178,' .. a)
      SKIN:Bang('!SetOption', 'LB' .. i, 'Shape', 'Rectangle 0,0,4.444,13.333 | Fill Color ' .. col .. ',' .. a .. ' | StrokeWidth 0')
    else
      SKIN:Bang('!SetOption', 'LT' .. i, 'Text', '')
      SKIN:Bang('!SetOption', 'LC' .. i, 'Text', '')
      SKIN:Bang('!SetOption', 'LM' .. i, 'Text', '')
      SKIN:Bang('!SetOption', 'LB' .. i, 'Shape', 'Rectangle 0,0,4.444,13.333 | Fill Color 0,0,0,0 | StrokeWidth 0')
    end
  end
  SKIN:Bang('!UpdateMeterGroup', 'Log')
  SKIN:Bang('!Redraw')
end

local function num(m)
  local ms = SKIN:GetMeasure(m)
  if not ms then return nil end
  return ms:GetValue()
end

local function str(m)
  local ms = SKIN:GetMeasure(m)
  if not ms then return '' end
  return ms:GetStringValue()
end

-- sustained-threshold tracker: fires once after `hold` seconds above, once on recovery
local function watch(key, value, limit, hold, onHigh, onLow)
  state[key] = state[key] or { n = 0, hi = false }
  local s = state[key]
  if value >= limit then s.n = s.n + 1 else s.n = 0 end
  if not s.hi and s.n >= hold then s.hi = true; onHigh(value) end
  if s.hi and value < limit - 5 then s.hi = false; onLow(value) end
end

local function changed(key, v)
  if state[key] == nil then state[key] = v; return false end
  if state[key] ~= v then state[key] = v; return true end
  return false
end

local function fmtRate(b)
  if b >= 1048576 then return string.format('%.1f MB/s', b / 1048576) end
  return string.format('%.0f KB/s', b / 1024)
end

function Update()
  tick = tick + 1
  local cpuWarn = tonumber(SKIN:GetVariable('CpuWarn', '85'))
  local ramWarn = tonumber(SKIN:GetVariable('RamWarn', '88'))
  local tWarn = tonumber(SKIN:GetVariable('TempWarn', '85'))
  local tCrit = tonumber(SKIN:GetVariable('TempCrit', '95'))
  local bWarn = tonumber(SKIN:GetVariable('BatteryWarn', '20'))
  local dWarn = tonumber(SKIN:GetVariable('DiskWarn', '90'))

  local cpu = num('mCpu') or 0
  watch('cpu', cpu, cpuWarn, 5,
    function(v) push('CPU', 'NOTE', string.format('SUSTAINED PROCESSOR LOAD %d%% // STATE ELEVATED', v)) end,
    function(v) push('CPU', 'OK', string.format('PROCESSOR LOAD NORMALISED // %d%%', v)) end)

  local ram = num('mRamPct') or 0
  watch('ram', ram, ramWarn, 5,
    function(v) push('MEM', 'NOTE', string.format('MEMORY PRESSURE %d%% OF PHYSICAL CAPACITY', v)) end,
    function(v) push('MEM', 'OK', string.format('MEMORY PRESSURE RELIEVED // %d%%', v)) end)

  local temp = num('mCpuTemp') or 0
  if temp > 0 then
    watch('temp', temp, tWarn, 3,
      function(v) push('THM', 'WARN', string.format('THERMAL ZONE %.0f C // ABOVE %d C LIMIT', v, tWarn)) end,
      function(v) push('THM', 'OK', string.format('THERMAL ZONE STABILISED // %.0f C', v)) end)
    watch('tcrit', temp, tCrit, 2,
      function(v) push('THM', 'WARN', string.format('CRITICAL THERMAL STATE %.0f C', v)) end,
      function(v) end)
  end

  local ac = num('mAC')
  if ac and changed('ac', ac) then
    if ac == 1 then push('PWR', 'OK', 'EXTERNAL POWER CONNECTED // CHARGING CIRCUIT ACTIVE')
    else push('PWR', 'NOTE', 'EXTERNAL POWER LOST // RUNNING ON BATTERY CELL') end
  end
  local bat = num('mBattery') or 100
  watch('bat', 100 - bat, 100 - bWarn, 1,
    function(v) push('PWR', 'WARN', string.format('BATTERY RESERVE LOW // %d%% REMAINING', 100 - v)) end,
    function(v) push('PWR', 'OK', 'BATTERY RESERVE RECOVERED') end)

  local ip = str('mIP')
  if changed('ip', ip) then
    if ip == '' or ip == '0.0.0.0' then push('NET', 'WARN', 'NETWORK LINK LOST // NO ROUTE')
    else push('NET', 'OK', 'NETWORK LINK ESTABLISHED // ' .. ip) end
  end
  local ssid = str('mSSID')
  if ssid ~= '' and changed('ssid', ssid) then push('NET', 'INFO', 'WIRELESS CARRIER // ' .. ssid) end

  local rx = num('mNetIn') or 0
  watch('rx', rx / 1048576, 20, 3,
    function(v) push('NET', 'INFO', 'INBOUND SURGE // ' .. fmtRate(rx)) end,
    function(v) end)

  local d1 = num('mDiskUsed1') or 0
  watch('d1', d1, dWarn, 1,
    function(v) push('STO', 'WARN', string.format('VOLUME %s AT %d%% CAPACITY', SKIN:GetVariable('Drive1'), v)) end,
    function(v) end)

  local title = str('mMediaTitle')
  local artist = str('mMediaArtist')
  local key = title .. '|' .. artist
  if title ~= '' and changed('track', key) then
    push('MED', 'MEDIA', 'NOW PLAYING // ' .. string.upper(title) .. (artist ~= '' and (' - ' .. string.upper(artist)) or ''))
  end

  local tm = os.date('*t')
  local hourKey = tm.hour
  if changed('hour', hourKey) and tm.min == 0 then
    push('CHR', 'NAV', string.format('TIME MARK %02d:00 // CHRONOMETER SYNCHRONISED', tm.hour))
  end

  if tick == 3 then
    push('SYS', 'OK', string.format('SELF-TEST COMPLETE // CPU %d%%  MEM %d%%  %s', cpu, ram,
      ac == 1 and 'AC LINE' or 'BATTERY'))
  end
  return #log
end
