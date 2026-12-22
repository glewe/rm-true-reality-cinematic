-- =====================================================================
--  TRUE REALITY // CINEMATIC HUD SUITE - media route (TR-08)
--  Picks the active source: AIMP (read natively through Rainmeter's
--  NowPlaying measure) when AIMP has a track loaded/playing, otherwise
--  the Windows GSMTC bridge cache (MediaBridge.ps1). Drives the text,
--  cover art, transport icon, disc spin state and button commands.
-- =====================================================================

local NOART     = '#@#Images\\media_noart.png'
local IMG_PLAY  = '#Img#ui_play.png'
local IMG_PAUSE = '#Img#ui_pause.png'
local last      = {}
local cmdFile   = nil
local resolved  = {}

local function resolve(s)
  if not s or s == '' then return s end
  local v = resolved[s]
  if not v then
    v = SKIN:ReplaceVariables(s)
    resolved[s] = v
  end
  return v
end

local function clean(s)
  if not s then return '' end
  s = tostring(s)
  s = s:gsub('[\r\n]+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
  return s
end

local function mval(name)
  local m = SKIN:GetMeasure(name)
  if not m then return 0 end
  return tonumber(m:GetValue()) or 0
end

local function mstr(name)
  local m = SKIN:GetMeasure(name)
  if not m then return '' end
  return m:GetStringValue() or ''
end

local function setOpt(meter, opt, value, dirty)
  local key = meter .. '.' .. opt
  if last[key] == value then return end
  last[key] = value
  SKIN:SetOption(meter, opt, value)
  dirty[meter] = true
end

function Initialize()
  last = {}
  cmdFile = nil
  resolved = {}
end

function Update()
  local dirty = {}
  local aimpStatus = mval('mAimpStatus')
  local aimpState  = mval('mAimpState')
  local bridgeStatus = clean(mstr('mStatus'))
  local bridgeActive = (bridgeStatus == 'PLAYING' or bridgeStatus == 'PAUSED')

  -- AIMP wins while it has a loaded/active/paused track, or when it is open
  -- and no other Windows media session is playing.
  local useAimp = (aimpStatus == 1 and aimpState > 0)
    or (aimpStatus == 1 and not bridgeActive)
  local mode = useAimp and 1 or 0
  if last.mode ~= mode then
    last.mode = mode
    SKIN:SetVariable('AimpMode', tostring(mode))
  end

  local app, status, title, artist, album, cover, playing
  if useAimp then
    app = 'AIMP'
    if aimpState == 1 then status = 'PLAYING'
    elseif aimpState == 2 then status = 'PAUSED'
    else status = 'STOPPED' end
    title  = clean(mstr('mAimpMain'))
    artist = clean(mstr('mAimpArtist'))
    album  = clean(mstr('mAimpAlbum'))
    cover  = clean(mstr('mAimpCover'))
    playing = (aimpState == 1)
  else
    app = clean(mstr('mApp')); if app == '' then app = '--' end
    status = bridgeStatus; if status == '' then status = 'NONE' end
    title  = clean(mstr('mTitle'))
    artist = clean(mstr('mArtist'))
    album  = clean(mstr('mAlbum'))
    cover  = clean(mstr('mCover'))
    playing = (status == 'PLAYING')
  end

  if title == '' then title = 'NO ACTIVE MEDIA SESSION' end
  if artist == '' then artist = 'Start playback in AIMP or any app that reports to Windows media controls' end
  if cover == '' or cover == NOART or cover == resolve(NOART) then
    cover = NOART
  end
  cover = resolve(cover)

  setOpt('Source', 'Text', 'SOURCE  ' .. app .. '   //   ' .. status, dirty)
  setOpt('TrackTitle', 'Text', title, dirty)
  setOpt('Artist', 'Text', artist, dirty)
  setOpt('Album', 'Text', album, dirty)

  -- AIMP rewrites the same temp file for embedded art, so force a cover
  -- refresh whenever the track identity changes.  Setting the identical
  -- path again does not make Rainmeter reload the bitmap, so step through
  -- the placeholder image first, then load the new file.
  local trackKey = app .. '|' .. title .. '|' .. artist .. '|' .. album
  if last.trackKey ~= trackKey then
    local prevCover = last['Cover.ImageName']
    last.trackKey = trackKey
    last['Cover.ImageName'] = nil
    if prevCover == cover then
      SKIN:SetOption('Cover', 'ImageName', resolve(NOART))
      SKIN:Bang('!UpdateMeter', 'Cover')
    end
  end
  setOpt('Cover', 'ImageName', cover, dirty)

  local p = playing and 1 or 0
  if last.playing ~= p then
    last.playing = p
    SKIN:SetVariable('Playing', tostring(p))
    SKIN:SetOption('Play', 'ImageName', resolve(p == 1 and IMG_PAUSE or IMG_PLAY))
    SKIN:SetOption('Disc', 'ImageAlpha', p == 1 and '255' or '110')
    dirty.Play = true
    dirty.Disc = true
  end

  local any = false
  for meter in pairs(dirty) do
    any = true
    SKIN:Bang('!UpdateMeter', meter)
  end
  if any then SKIN:Bang('!Redraw') end
  return mode
end

-- !CommandMeasure mRoute "Send toggle|next|prev|stop"
function Send(arg)
  local cmd = tostring(arg or ''):match('^%s*(%w+)')
  if not cmd then return end
  cmd = cmd:lower()
  if SKIN:GetVariable('AimpMode', '0') == '1' then
    local verbs = { toggle = 'PlayPause', next = 'Next', prev = 'Previous', stop = 'Stop' }
    SKIN:Bang('!CommandMeasure', 'mAimpMain', verbs[cmd] or cmd)
  else
    if not cmdFile then
      cmdFile = SKIN:ReplaceVariables('#CmdFile#')
      if not cmdFile or cmdFile == '' then cmdFile = SKIN:GetVariable('CmdFile', '') end
    end
    SKIN:WriteTextFile(cmdFile, '[Bridge]\nCmd=' .. cmd .. '\n', 'UTF-8')
  end
end
