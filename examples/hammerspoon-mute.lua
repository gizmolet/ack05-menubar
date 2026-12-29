-- Mutes the music while you dictate, for Hammerspoon (https://www.hammerspoon.org).
-- One press: the sound goes off and dictation starts. The next press: dictation stops and the sound comes back.
--
-- 1. Copy this file to ~/.hammerspoon/ and add to ~/.hammerspoon/init.lua:  require("hammerspoon-mute")
-- 2. Fill in the three settings below and choose Reload Config in the Hammerspoon menu.
-- 3. Give the REC button the same shortcut in buttons.json:  "K9": { "label": "REC", "keys": "ctrl+opt+6" }

-- A Sonos speaker in your network, for example "192.168.x.x" (Sonos app, About My System).
-- nil mutes the sound of the Mac instead. A speaker that was muted before comes back on after the dictation.
local SONOS_IP = nil

-- What starts and stops your dictation app. Either a command ...
local COMMAND = { "/Applications/Handy.app/Contents/MacOS/handy", "--toggle-transcription" }
-- ... or, with COMMAND = nil, the shortcut of the app. It must differ from the hotkey below.
local SHORTCUT = { { "alt" }, "space" }

-- The hotkey for the remote: Control + Option + 6. 22 is the key code of 6, so it works in every keyboard layout.
local HOTKEY = { { "ctrl", "alt" }, 22 }

local GRACE = 2        -- seconds the dictation app has to switch the microphone on
local KEY_ESCAPE = 53

local quiet, since = false, 0
local device           -- the Mac output that this script muted

local function sonos(mute)
  local service = "urn:schemas-upnp-org:service:RenderingControl:1"
  local body = '<?xml version="1.0"?>'
    .. '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"'
    .. ' s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
    .. '<u:SetMute xmlns:u="' .. service .. '"><InstanceID>0</InstanceID><Channel>Master</Channel>'
    .. '<DesiredMute>' .. (mute and 1 or 0) .. '</DesiredMute></u:SetMute></s:Body></s:Envelope>'
  hs.http.asyncPost("http://" .. SONOS_IP .. ":1400/MediaRenderer/RenderingControl/Control", body, {
    ["Content-Type"] = 'text/xml; charset="utf-8"',
    ["SOAPACTION"] = '"' .. service .. '#SetMute"',
  }, function(status)
    if status ~= 200 then hs.alert.show("Sonos does not answer (" .. tostring(status) .. ")") end
  end)
end

local function setQuiet(on)
  if on == quiet then return end
  if SONOS_IP then
    sonos(on)
  elseif on then
    device = hs.audiodevice.defaultOutputDevice()
    if not device or device:muted() then return end  -- already silent: leave it that way afterwards
    if not device:setMuted(true) then
      hs.alert.show("This output has no mute of its own")
      return
    end
  elseif device then
    device:setMuted(false)
  end
  quiet, since = on, hs.timer.secondsSinceEpoch()
end

local function toggleDictation()
  setQuiet(not quiet)
  if COMMAND then
    local task = hs.task.new(COMMAND[1], nil, { table.unpack(COMMAND, 2) })
    if not (task and task:start()) then
      setQuiet(false)
      hs.alert.show("Cannot start " .. COMMAND[1])
    end
  else
    hs.eventtap.keyStroke(SHORTCUT[1], SHORTCUT[2])
  end
end
hs.hotkey.bind(HOTKEY[1], HOTKEY[2], toggleDictation)

local function micInUse()
  for _, input in ipairs(hs.audiodevice.allInputDevices()) do
    if input:inUse() then return true end
  end
  return false
end

-- Both are global on purpose: Lua removes local ones after a while and they stop working.
-- Escape cancels a recording, so the sound comes back. The key press itself goes on to the app.
dictationTap = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(event)
  if quiet and event:getKeyCode() == KEY_ESCAPE then setQuiet(false) end
  return false
end)
dictationTap:start()

-- Safety net: nobody listens to the microphone any more, but the sound is still off.
dictationTimer = hs.timer.doEvery(1, function()
  if quiet and hs.timer.secondsSinceEpoch() - since > GRACE and not micInUse() then setQuiet(false) end
end)
