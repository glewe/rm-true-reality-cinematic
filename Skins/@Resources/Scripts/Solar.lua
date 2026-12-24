-- TRUE REALITY // CINEMATIC - navigation solution
-- Real astronomy for the configured latitude/longitude:
--   sun azimuth/elevation (NOAA), sunrise/sunset, day length,
--   moon azimuth/elevation (low-precision Meeus), phase and illumination,
--   Julian date, GMST and local sidereal time.
-- Blips are placed on the radar: zenith at the centre, horizon at the rim.

local rad, deg = math.rad, math.deg
local sin, cos, tan, asin, acos = math.sin, math.cos, math.tan, math.asin, math.acos

local function norm360(a) a = a % 360; if a < 0 then a = a + 360 end; return a end

local function atan2c(y, x)
  if math.atan2 then return math.atan2(y, x) end
  return math.atan(y, x)
end

function Initialize()
  lat = tonumber(SKIN:GetVariable('Latitude', '0')) or 0
  lon = tonumber(SKIN:GetVariable('Longitude', '0')) or 0
  cx = tonumber(SELF:GetOption('CenterX', '130'))
  cy = tonumber(SELF:GetOption('CenterY', '150'))
  R = tonumber(SELF:GetOption('Radius', '110'))
end

local function julian(utc)
  return utc / 86400 + 2440587.5
end

local function utcNow()
  local t = os.time()
  -- os.time() is epoch seconds (UTC based); os.date('!*t') gives UTC fields
  return t
end

local function horizontal(ra, dec, lstDeg)
  local H = rad(norm360(lstDeg - ra))
  local phi = rad(lat)
  local d = rad(dec)
  local el = asin(sin(phi) * sin(d) + cos(phi) * cos(d) * cos(H))
  local az = atan2c(-sin(H) * cos(d), cos(phi) * sin(d) - sin(phi) * cos(d) * cos(H))
  return norm360(deg(az)), deg(el)
end

local function sunRaDec(jd)
  local n = jd - 2451545.0
  local L = norm360(280.460 + 0.9856474 * n)
  local g = rad(norm360(357.528 + 0.9856003 * n))
  local lam = rad(L + 1.915 * sin(g) + 0.020 * sin(2 * g))
  local eps = rad(23.439 - 0.0000004 * n)
  local ra = norm360(deg(atan2c(cos(eps) * sin(lam), cos(lam))))
  local dec = deg(asin(sin(eps) * sin(lam)))
  return ra, dec, deg(lam)
end

local function moonRaDec(jd)
  local T = (jd - 2451545.0) / 36525
  local Lp = norm360(218.3164477 + 481267.88123421 * T)
  local D = rad(norm360(297.8501921 + 445267.1114034 * T))
  local M = rad(norm360(357.5291092 + 35999.0502909 * T))
  local Mp = rad(norm360(134.9633964 + 477198.8675055 * T))
  local F = rad(norm360(93.2720950 + 483202.0175233 * T))
  local lonE = Lp + 6.289 * sin(Mp) + 1.274 * sin(2 * D - Mp) + 0.658 * sin(2 * D)
             + 0.214 * sin(2 * Mp) - 0.186 * sin(M) - 0.114 * sin(2 * F)
  local latE = 5.128 * sin(F) + 0.281 * sin(Mp + F) + 0.278 * sin(Mp - F) + 0.173 * sin(2 * D - F)
  local eps = rad(23.439)
  local l, b = rad(lonE), rad(latE)
  local ra = norm360(deg(atan2c(sin(l) * cos(eps) - tan(b) * sin(eps), cos(l))))
  local dec = deg(asin(sin(b) * cos(eps) + cos(b) * sin(eps) * sin(l)))
  return ra, dec, norm360(lonE)
end

local function gmst(jd)
  local T = (jd - 2451545.0) / 36525
  return norm360(280.46061837 + 360.98564736629 * (jd - 2451545.0) + 0.000387933 * T * T)
end

local function fmtHM(h)
  if h == nil then return '--:--' end
  h = h % 24
  local hh = math.floor(h)
  local mm = math.floor((h - hh) * 60 + 0.5)
  if mm == 60 then hh = (hh + 1) % 24; mm = 0 end
  return string.format('%02d:%02d', hh, mm)
end

local function dms(v, pos, neg)
  local s = v >= 0 and pos or neg
  v = math.abs(v)
  local d = math.floor(v)
  local m = math.floor((v - d) * 60)
  local sec = ((v - d) * 60 - m) * 60
  return string.format('%03d:%02d:%04.1f %s', d, m, sec, s)
end

-- sunrise / sunset in local clock hours using the NOAA approximation
local function sunTimes(jdNoonLocal, tzHours)
  local n = math.floor(jdNoonLocal - 2451545.0 + 0.0008)
  local Jstar = n - lon / 360
  local M = norm360(357.5291 + 0.98560028 * Jstar)
  local C = 1.9148 * sin(rad(M)) + 0.02 * sin(rad(2 * M)) + 0.0003 * sin(rad(3 * M))
  local lam = norm360(M + C + 180 + 102.9372)
  local Jtransit = 2451545.0 + Jstar + 0.0053 * sin(rad(M)) - 0.0069 * sin(rad(2 * lam))
  local dec = asin(sin(rad(lam)) * sin(rad(23.44)))
  local cosw = (sin(rad(-0.833)) - sin(rad(lat)) * sin(dec)) / (cos(rad(lat)) * cos(dec))
  local function toLocal(j) return ((j - 2440587.5) * 86400 / 3600 + tzHours) % 24 end
  if cosw > 1 then return nil, nil, 0, toLocal(Jtransit) end
  if cosw < -1 then return nil, nil, 24, toLocal(Jtransit) end
  local w = deg(acos(cosw))
  local rise = Jtransit - w / 360
  local set = Jtransit + w / 360
  return toLocal(rise), toLocal(set), (w / 360) * 2 * 24, toLocal(Jtransit)
end

local function place(meter, az, el, radius, dx, dy, facing)
  local r
  if el >= 0 then r = (90 - el) / 90 * radius else r = radius + 8.889 end
  -- rotate the plot so ScreenFacing is at the top instead of North
  local rel = rad(norm360(az - facing))
  local x = cx + r * sin(rel)
  local y = cy - r * cos(rel)
  SKIN:Bang('!SetOption', meter, 'X', string.format('%.1f', x + (dx or 0)))
  SKIN:Bang('!SetOption', meter, 'Y', string.format('%.1f', y + (dy or 0)))
end

function Update()
  local t = utcNow()
  local jd = julian(t)
  local u = os.date('!*t', t)
  local l = os.date('*t', t)
  local utcAsLocal = os.time({ year = u.year, month = u.month, day = u.day, hour = u.hour, min = u.min, sec = u.sec, isdst = l.isdst })
  local tz = os.difftime(t, utcAsLocal) / 3600

  local g = gmst(jd)
  local lst = norm360(g + lon)

  local sra, sdec, slam = sunRaDec(jd)
  local saz, sel = horizontal(sra, sdec, lst)
  local mra, mdec, mlam = moonRaDec(jd)
  local maz, mel = horizontal(mra, mdec, lst)

  -- phase from elongation
  local elong = norm360(mlam - slam)
  local illum = (1 - cos(rad(elong))) / 2 * 100
  local names = { 'NEW MOON', 'WAXING CRESCENT', 'FIRST QUARTER', 'WAXING GIBBOUS', 'FULL MOON',
                  'WANING GIBBOUS', 'LAST QUARTER', 'WANING CRESCENT' }
  local phaseName = names[(math.floor((elong + 22.5) / 45) % 8) + 1]

  local noonLocal = os.time({ year = l.year, month = l.month, day = l.day, hour = 12 })
  local rise, sset, dayLen, transit = sunTimes(julian(noonLocal), tz)

  local lstH = lst / 15
  local function hms(h)
    local hh = math.floor(h); local mm = math.floor((h - hh) * 60); local ss = math.floor(((h - hh) * 60 - mm) * 60)
    return string.format('%02d:%02d:%02d', hh, mm, ss)
  end

  local function set(var, val) SKIN:Bang('!SetVariable', var, val) end
  set('NavLat', dms(lat, 'N', 'S'))
  set('NavLon', dms(lon, 'E', 'W'))
  set('NavJD', string.format('%.5f', jd))
  set('NavLST', hms(lstH))
  set('NavGMST', hms(g / 15))
  set('NavUTC', string.format('%02d:%02d:%02d', u.hour, u.min, u.sec))
  set('NavTZ', (string.format('UTC%+.1f', tz):gsub('%.0', '')))
  set('SunAz', string.format('%05.1f', saz))
  set('SunEl', string.format('%+05.1f', sel))
  set('MoonAz', string.format('%05.1f', maz))
  set('MoonEl', string.format('%+05.1f', mel))
  set('SunRise', fmtHM(rise))
  set('SunSet', fmtHM(sset))
  set('SunNoon', fmtHM(transit))
  set('DayLen', string.format('%02dh %02dm', math.floor(dayLen), math.floor((dayLen % 1) * 60)))
  set('MoonPhase', phaseName)
  set('MoonIllum', string.format('%d', math.floor(illum + 0.5)))
  set('SunState', sel > 0 and 'ABOVE HORIZON' or (sel > -6 and 'CIVIL TWILIGHT' or (sel > -18 and 'TWILIGHT' or 'NIGHT')))
  set('DayFrac', string.format('%.4f', (l.hour * 3600 + l.min * 60 + l.sec) / 86400))
  set('MoonIllumFrac', string.format('%.3f', illum / 100))
  set('SunUp', sel > 0 and '1' or '0')
  set('MoonUp', mel > 0 and '1' or '0')

  local facing = tonumber(SKIN:GetVariable('ScreenFacing', '0')) or 0
  place('SunBlip', saz, sel, R, -16.5, -16.5, facing)
  place('MoonBlip', maz, mel, R, -16.5, -16.5, facing)
  place('SunTag', saz, sel, R, 13.333, -17.778, facing)
  place('MoonTag', maz, mel, R, 13.333, -17.778, facing)
  SKIN:Bang('!UpdateMeterGroup', 'Nav')
  return sel
end
