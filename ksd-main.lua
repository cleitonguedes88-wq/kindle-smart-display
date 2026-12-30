-- Kindle Smart Display — V1.10.21 (base V1.10.20; signed OTA return recovery, stage 2C).
-- Digital Clock plugin for KOReader, adapted for a monochrome flip-card clock.
-- Based on DucNg/digitalclock.koplugin (AGPL-3.0).
-- Preserves KOReader's localized date, Kindle power management, battery
-- warning, and UIManager refresh lifecycle; changes the clock presentation.

local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Dispatcher = require("dispatcher")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local Input = Device.input
local InputContainer = require("ui/widget/container/inputcontainer")
local InfoMessage = require("ui/widget/infomessage")
local logger = require("logger")
local PluginShare = require("pluginshare")
local Screen = Device.screen
local ffiUtil = require("ffi/util")
local T = ffiUtil.template
local TextWidget = require("ui/widget/textwidget")
local Widget = require("ui/widget/widget")
local UIManager = require("ui/uimanager")

local BATTERY_CHECK_INTERVAL = 15 * 60 -- Check for unexpected loss of power.


-- City-level forecast; change these three values together for another city.
local WEATHER_CITY = "São Paulo"
local WEATHER_LAT = "-23.55"
local WEATHER_LON = "-46.63"
local WEATHER_INTERVAL = 30 * 60
local WEATHER_RETRY = 5 * 60
local WEATHER_URL = "https://api.open-meteo.com/v1/forecast?latitude=" .. WEATHER_LAT
    .. "&longitude=" .. WEATHER_LON
    .. "&current=temperature_2m,weather_code,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,is_day"
    .. "&hourly=temperature_2m,weather_code,is_day&daily=temperature_2m_min,temperature_2m_max,weather_code,precipitation_probability_max&timezone=America%2FSao_Paulo&forecast_days=7"

local function weatherDescription(code)
    if code == 0 then return "Céu limpo" end
    if code == 1 or code == 2 then return "Parcialmente nublado" end
    if code == 3 then return "Nublado" end
    if code == 45 or code == 48 then return "Nevoeiro" end
    if code >= 51 and code <= 57 then return "Garoa" end
    if code >= 61 and code <= 67 then return "Chuva" end
    if code >= 71 and code <= 77 then return "Neve" end
    if code >= 80 and code <= 82 then return "Pancadas de chuva" end
    if code == 85 or code == 86 then return "Pancadas de neve" end
    if code >= 95 and code <= 99 then return "Trovoadas" end
    return "Condição indefinida"
end

local ICONS = {
    ksd_wol_gear = {26,2,12,25,3,14,25,4,14,25,5,14,25,6,3,36,6,3,14,7,3,24,7,4,36,7,4,47,7,3,13,8,6,24,8,4,36,8,4,45,8,6,12,9,8,24,9,4,36,9,4,44,9,8,11,10,17,36,10,17,10,11,5,17,11,10,37,11,10,49,11,5,9,12,5,18,12,9,37,12,9,50,12,5,8,13,5,20,13,4,40,13,4,51,13,5,7,14,5,52,14,5,7,15,4,53,15,4,7,16,4,53,16,4,8,17,4,52,17,4,8,18,5,51,18,5,9,19,4,51,19,4,10,20,4,28,20,8,50,20,4,10,21,4,26,21,12,50,21,4,10,22,4,24,22,16,50,22,4,10,23,4,23,23,7,34,23,7,50,23,4,7,24,6,22,24,6,36,24,6,51,24,6,3,25,10,22,25,4,38,25,4,51,25,10,2,26,11,21,26,4,39,26,4,51,26,11,2,27,9,21,27,4,39,27,4,53,27,9,2,28,4,20,28,4,40,28,4,58,28,4,2,29,4,20,29,4,40,29,4,58,29,4,2,30,4,20,30,3,41,30,3,58,30,4,2,31,4,20,31,3,41,31,3,58,31,4,2,32,4,20,32,3,41,32,3,58,32,4,2,33,4,20,33,3,41,33,3,58,33,4,2,34,4,20,34,4,40,34,4,58,34,4,2,35,4,20,35,4,40,35,4,58,35,4,2,36,9,21,36,4,39,36,4,53,36,9,2,37,11,21,37,4,39,37,4,51,37,11,3,38,10,22,38,4,38,38,4,51,38,10,7,39,6,22,39,6,36,39,6,51,39,6,10,40,4,23,40,7,34,40,7,50,40,4,10,41,4,24,41,16,50,41,4,10,42,4,26,42,12,50,42,4,10,43,4,28,43,8,50,43,4,9,44,4,51,44,4,8,45,5,51,45,5,8,46,4,52,46,4,7,47,4,53,47,4,7,48,4,53,48,4,7,49,5,52,49,5,8,50,5,20,50,4,40,50,4,51,50,5,9,51,5,18,51,9,37,51,9,50,51,5,10,52,5,17,52,10,37,52,10,49,52,5,11,53,17,36,53,17,12,54,8,24,54,4,36,54,4,44,54,8,13,55,6,24,55,4,36,55,4,45,55,6,14,56,3,24,56,4,36,56,4,47,56,3,25,57,3,36,57,3,25,58,14,25,59,14,25,60,14,26,61,12},
    ksd_refresh = {25,2,3,25,3,3,13,4,6,25,4,3,10,5,12,25,5,3,9,6,14,25,6,3,8,7,5,19,7,5,25,7,3,7,8,4,21,8,2,25,8,3,6,9,4,25,9,3,5,10,4,25,10,3,5,11,3,16,11,12,5,12,3,16,12,12,4,13,3,16,13,11,4,14,3,4,15,3,4,16,3,4,17,3,4,18,3,5,19,3,24,19,2,5,20,3,24,20,3,5,21,4,23,21,4,6,22,4,22,22,4,7,23,4,21,23,4,8,24,5,19,24,5,9,25,14,10,26,12,13,27,6},
    ksd_bulb = {13,1,6,11,2,10,10,3,3,19,3,3,9,4,2,21,4,2,8,5,2,22,5,2,7,6,2,23,6,2,7,7,2,23,7,2,6,8,2,24,8,2,6,9,2,24,9,2,6,10,2,24,10,2,6,11,2,24,11,2,6,12,2,24,12,2,6,13,2,24,13,2,7,14,2,23,14,2,7,15,2,23,15,2,8,16,2,22,16,2,8,17,3,21,17,3,9,18,4,19,18,4,9,19,2,21,19,2,10,20,2,20,20,2,10,21,2,20,21,2,11,22,10,11,23,10,11,25,10,11,26,10,13,28,6,13,29,6},
    ksd_group = {14,1,4,13,2,6,12,3,2,18,3,2,11,4,2,19,4,2,11,5,2,19,5,2,11,6,2,19,6,2,11,7,2,19,7,2,12,8,2,18,8,2,13,9,6,13,10,6,12,11,2,18,11,2,11,12,2,19,12,2,11,13,2,19,13,2,10,14,2,20,14,2,9,15,2,21,15,2,9,16,2,21,16,2,8,17,2,22,17,2,4,18,5,23,18,5,3,19,6,23,19,6,2,20,2,8,20,2,22,20,2,28,20,2,1,21,2,9,21,2,21,21,2,29,21,2,1,22,2,9,22,14,29,22,2,1,23,2,9,23,14,29,23,2,1,24,2,9,24,2,21,24,2,29,24,2,2,25,2,8,25,2,22,25,2,28,25,2,3,26,6,23,26,6,4,27,4,24,27,4},
    ksd_grid = {3,3,10,19,3,10,3,4,10,19,4,10,3,5,2,11,5,2,19,5,2,27,5,2,3,6,2,11,6,2,19,6,2,27,6,2,3,7,2,11,7,2,19,7,2,27,7,2,3,8,2,11,8,2,19,8,2,27,8,2,3,9,2,11,9,2,19,9,2,27,9,2,3,10,2,11,10,2,19,10,2,27,10,2,3,11,10,19,11,10,3,12,10,19,12,10,3,19,10,19,19,10,3,20,10,19,20,10,3,21,2,11,21,2,19,21,2,27,21,2,3,22,2,11,22,2,19,22,2,27,22,2,3,23,2,11,23,2,19,23,2,27,23,2,3,24,2,11,24,2,19,24,2,27,24,2,3,25,2,11,25,2,19,25,2,27,25,2,3,26,2,11,26,2,19,26,2,27,26,2,3,27,10,19,27,10,3,28,10,19,28,10},
    ksd_bed = {5,7,22,5,8,22,5,9,2,25,9,2,5,10,2,25,10,2,5,11,2,8,11,7,17,11,7,25,11,2,5,12,2,8,12,7,17,12,7,25,12,2,5,13,2,8,13,2,13,13,2,17,13,2,22,13,2,25,13,2,5,14,2,8,14,7,17,14,7,25,14,2,5,15,2,8,15,7,17,15,7,25,15,2,2,16,28,2,17,28,2,18,2,5,18,2,25,18,2,28,18,2,2,19,2,5,19,2,25,19,2,28,19,2,2,20,2,5,20,22,28,20,2,2,21,2,5,21,22,28,21,2,2,22,2,28,22,2,2,23,28,2,24,28,2,25,2,28,25,2,2,26,2,28,26,2,2,27,2,28,27,2,2,28,2,28,28,2,2,29,2,28,29,2},
    ksd_chevron = {15,9,2,14,10,4,13,11,6,12,12,3,17,12,3,11,13,3,18,13,3,10,14,3,19,14,3,9,15,3,20,15,3,8,16,3,21,16,3,7,17,3,22,17,3,6,18,3,23,18,3,5,19,3,24,19,3,5,20,2,25,20,2},
    power = {15,2,2,15,3,2,15,4,2,15,5,2,7,6,3,15,6,2,22,6,3,6,7,3,15,7,2,23,7,3,5,8,3,15,8,2,24,8,3,5,9,2,15,9,2,25,9,2,4,10,2,15,10,2,26,10,2,3,11,3,15,11,2,26,11,3,3,12,2,15,12,2,27,12,2,3,13,2,15,13,2,27,13,2,2,14,3,15,14,2,27,14,2,2,15,2,15,15,2,27,15,3,2,16,2,15,16,2,28,16,2,2,17,2,28,17,2,2,18,2,27,18,3,3,19,2,27,19,2,3,20,2,27,20,2,3,21,2,27,21,2,3,22,3,26,22,3,4,23,2,26,23,2,5,24,2,25,24,2,5,25,3,24,25,3,6,26,3,23,26,3,7,27,4,21,27,4,9,28,6,17,28,6,10,29,12,14,30,4},
    strip = {13,2,7,9,3,15,7,4,7,19,4,7,6,5,4,23,5,4,5,6,3,25,6,3,5,7,2,26,7,3,4,8,3,27,8,2,4,9,3,27,9,2,4,10,4,26,10,3,4,11,5,24,11,5,4,12,8,21,12,8,4,13,2,8,13,17,27,13,2,4,14,2,12,14,10,27,14,2,4,15,2,17,15,3,27,15,2,4,16,2,15,16,4,27,16,2,5,17,1,13,17,5,23,17,6,8,18,8,23,18,6,3,19,10,19,19,3,26,19,3,2,20,7,19,20,3,25,20,3,2,21,2,13,21,3,24,21,3,2,22,2,6,22,4,13,22,3,22,22,4,2,23,2,7,23,3,20,23,5,2,24,2,17,24,6,2,25,2,13,25,8,2,26,2,7,26,11,2,27,12,3,28,5},
    lotus = {15,2,2,14,3,4,14,4,4,13,5,2,17,5,2,12,6,3,17,6,3,11,7,3,18,7,3,11,8,2,19,8,2,3,9,3,10,9,3,19,9,3,26,9,3,2,10,6,10,10,2,20,10,2,24,10,6,2,11,2,5,11,7,20,11,7,28,11,2,2,12,2,8,12,3,21,12,3,28,12,2,2,13,2,9,13,3,20,13,3,28,13,2,2,14,2,9,14,4,19,14,4,28,14,2,2,15,2,9,15,5,18,15,5,28,15,2,2,16,3,9,16,2,12,16,2,18,16,2,21,16,2,27,16,3,3,17,2,9,17,2,12,17,3,17,17,3,21,17,2,27,17,2,3,18,2,9,18,2,13,18,2,17,18,2,21,18,2,27,18,2,4,19,2,10,19,2,13,19,6,20,19,2,26,19,2,4,20,3,10,20,2,14,20,4,20,20,2,25,20,3,5,21,3,10,21,3,14,21,4,19,21,3,24,21,3,6,22,3,11,22,10,23,22,3,7,23,4,12,23,8,21,23,4,8,24,16,10,25,12,13,26,6},
    book = {3,4,8,21,4,8,1,5,13,18,5,13,1,6,2,10,6,5,17,6,5,29,6,2,1,7,2,13,7,6,29,7,2,1,8,2,15,8,2,29,8,2,1,9,2,15,9,2,29,9,2,1,10,2,15,10,2,29,10,2,1,11,2,15,11,2,29,11,2,1,12,2,15,12,2,29,12,2,1,13,2,15,13,2,29,13,2,1,14,2,15,14,2,29,14,2,1,15,2,15,15,2,29,15,2,1,16,2,15,16,2,29,16,2,1,17,2,15,17,2,29,17,2,1,18,2,15,18,2,29,18,2,1,19,2,15,19,2,29,19,2,1,20,2,15,20,2,29,20,2,1,21,2,15,21,2,29,21,2,1,22,2,15,22,2,29,22,2,1,23,2,15,23,2,29,23,2,1,24,10,15,24,2,21,24,10,1,25,12,15,25,2,19,25,12,1,26,3,10,26,12,28,26,3,12,27,8,14,28,4,15,29,2},
    film = {22,0,6,17,1,11,10,2,13,26,2,2,6,3,11,19,3,3,26,3,3,2,4,10,20,4,3,27,4,2,1,5,6,10,5,3,21,5,2,27,5,2,1,6,2,11,6,2,21,6,9,1,7,3,12,7,2,18,7,11,2,8,2,12,8,13,2,9,2,7,9,12,2,10,26,2,11,27,2,12,3,27,12,3,2,13,2,28,13,2,2,14,2,12,14,1,28,14,2,2,15,2,12,15,3,28,15,2,2,16,2,12,16,5,28,16,2,2,17,2,12,17,6,28,17,2,2,18,2,12,18,2,16,18,4,28,18,2,2,19,2,12,19,2,18,19,3,28,19,2,2,20,2,12,20,2,18,20,3,28,20,2,2,21,2,12,21,2,16,21,4,28,21,2,2,22,2,12,22,6,28,22,2,2,23,2,12,23,5,28,23,2,2,24,2,12,24,3,28,24,2,2,25,2,12,25,1,28,25,2,2,26,2,28,26,2,2,27,3,27,27,3,3,28,26,4,29,24},
    moon = {12,2,8,10,3,9,9,4,4,17,4,2,8,5,3,16,5,2,7,6,3,16,6,2,6,7,2,16,7,2,5,8,3,16,8,2,5,9,2,16,9,2,4,10,2,16,10,2,4,11,2,16,11,2,3,12,3,16,12,2,3,13,2,16,13,3,3,14,2,17,14,2,3,15,2,17,15,3,3,16,2,18,16,2,3,17,2,18,17,3,3,18,2,19,18,3,4,19,2,20,19,4,4,20,2,22,20,4,4,21,3,23,21,7,5,22,2,26,22,4,5,23,3,27,23,3,6,24,3,26,24,3,7,25,3,25,25,3,8,26,3,24,26,3,9,27,4,22,27,4,10,28,14,13,29,9},
    pin = {14,0,4,11,1,10,9,2,6,17,2,6,8,3,3,21,3,3,7,4,3,22,4,3,6,5,3,23,5,3,5,6,3,24,6,3,5,7,2,25,7,2,4,8,3,15,8,2,25,8,3,4,9,2,13,9,6,26,9,2,4,10,2,12,10,3,17,10,3,26,10,2,4,11,2,12,11,2,18,11,2,26,11,2,4,12,2,12,12,2,18,12,2,26,12,2,4,13,2,12,13,2,18,13,2,26,13,2,4,14,2,12,14,3,17,14,3,26,14,2,4,15,3,13,15,6,25,15,3,5,16,2,14,16,4,25,16,2,5,17,3,24,17,3,6,18,3,23,18,3,7,19,2,23,19,2,8,20,2,22,20,2,8,21,3,21,21,3,9,22,3,20,22,3,10,23,3,19,23,3,11,24,3,18,24,3,12,25,2,18,25,2,13,26,2,17,26,2,13,27,6,14,28,4,15,29,2},
    drop = {15,2,2,14,3,4,14,4,4,13,5,6,13,6,2,17,6,2,12,7,2,18,7,2,11,8,3,18,8,3,11,9,2,19,9,2,10,10,2,20,10,2,9,11,3,20,11,3,8,12,3,21,12,3,8,13,2,22,13,2,7,14,3,22,14,3,6,15,3,23,15,3,6,16,2,24,16,2,5,17,3,24,17,3,5,18,2,25,18,2,5,19,2,25,19,2,4,20,2,26,20,2,4,21,2,26,21,2,4,22,2,26,22,2,4,23,3,25,23,3,5,24,2,25,24,2,5,25,2,25,25,2,5,26,3,24,26,2,6,27,3,23,27,3,7,28,3,22,28,3,8,29,3,21,29,3,9,30,4,19,30,4,10,31,12},
    wind = {22,2,4,22,3,5,25,4,3,26,5,2,26,6,2,26,7,2,25,8,2,22,9,5,1,10,25,2,11,21,1,16,28,2,17,29,29,18,2,29,19,3,30,20,2,30,21,2,1,22,15,29,22,2,2,23,14,28,23,3,25,24,5,26,25,2},
    thermo = {14,1,4,12,2,8,12,3,2,18,3,2,11,4,2,19,4,2,11,5,2,19,5,2,11,6,2,19,6,2,11,7,2,19,7,2,11,8,2,19,8,2,11,9,2,15,9,2,19,9,2,11,10,2,15,10,2,19,10,2,11,11,2,15,11,2,19,11,2,11,12,2,15,12,2,19,12,2,11,13,2,15,13,2,19,13,2,11,14,2,15,14,2,19,14,2,11,15,2,15,15,2,19,15,2,11,16,2,15,16,2,19,16,2,11,17,2,15,17,2,19,17,2,11,18,2,15,18,2,19,18,2,10,19,3,15,19,2,19,19,3,9,20,2,15,20,2,21,20,2,8,21,3,14,21,4,21,21,3,8,22,2,13,22,6,22,22,2,8,23,2,13,23,6,22,23,2,8,24,2,13,24,6,22,24,2,8,25,2,13,25,6,22,25,2,8,26,2,14,26,4,22,26,2,8,27,2,22,27,2,8,28,3,21,28,3,9,29,3,20,29,3,10,30,3,19,30,3,11,31,10},
    wifi = {11,3,10,8,4,16,6,5,5,21,5,5,5,6,4,23,6,4,3,7,4,25,7,4,2,8,4,27,8,3,1,9,3,28,9,3,1,10,2,13,10,6,29,10,2,10,11,12,9,12,4,19,12,4,7,13,4,21,13,4,6,14,3,23,14,3,6,15,2,24,15,2,14,18,4,12,19,8,11,20,3,18,20,3,10,21,3,19,21,3,15,24,2,14,25,4,14,26,4,14,27,4,15,28,2},
    leaf = {20,2,8,16,3,13,13,4,8,27,4,2,11,5,5,27,5,2,10,6,4,27,6,2,9,7,3,27,7,2,8,8,3,27,8,2,7,9,3,20,9,2,27,9,2,6,10,3,19,10,3,27,10,2,6,11,2,19,11,2,27,11,2,6,12,2,18,12,2,27,12,2,5,13,2,17,13,2,26,13,2,5,14,2,16,14,3,26,14,2,5,15,2,15,15,3,26,15,2,5,16,2,14,16,3,25,16,3,5,17,2,13,17,3,25,17,2,5,18,2,12,18,3,24,18,3,5,19,3,11,19,3,24,19,2,6,20,2,10,20,3,23,20,3,6,21,2,9,21,3,22,21,3,7,22,4,21,22,3,7,23,3,20,23,3,6,24,6,19,24,3,5,25,3,9,25,12,5,26,2,11,26,8,4,27,2,3,28,3,2,29,3},
    clock = {11,2,10,9,3,14,7,4,5,20,4,5,6,5,4,22,5,4,5,6,3,24,6,3,4,7,3,15,7,2,25,7,3,4,8,2,15,8,2,26,8,2,3,9,3,15,9,2,26,9,3,3,10,2,15,10,2,27,10,2,2,11,3,15,11,2,27,11,3,2,12,2,15,12,2,28,12,2,2,13,2,15,13,2,28,13,2,2,14,2,15,14,2,28,14,2,2,15,2,15,15,2,28,15,2,2,16,2,15,16,4,28,16,2,2,17,2,17,17,4,28,17,2,2,18,2,18,18,5,28,18,2,2,19,2,20,19,4,28,19,2,2,20,3,22,20,2,27,20,3,3,21,2,27,21,2,3,22,3,26,22,3,4,23,2,26,23,2,4,24,3,25,24,3,5,25,3,24,25,3,6,26,4,22,26,4,7,27,5,20,27,5,9,28,14,11,29,10},
    alert = {15,2,2,14,3,4,14,4,4,13,5,6,13,6,2,17,6,2,12,7,3,17,7,3,12,8,2,18,8,2,11,9,2,19,9,2,10,10,3,15,10,2,19,10,3,10,11,2,15,11,2,20,11,2,9,12,3,15,12,2,20,12,3,9,13,2,15,13,2,21,13,2,8,14,3,15,14,2,21,14,3,8,15,2,15,15,2,22,15,2,7,16,3,15,16,2,22,16,3,7,17,2,15,17,2,23,17,2,6,18,2,15,18,2,24,18,2,6,19,2,15,19,2,24,19,2,5,20,2,25,20,2,4,21,3,15,21,2,25,21,3,4,22,2,14,22,4,26,22,2,3,23,3,14,23,4,26,23,3,3,24,2,14,24,4,27,24,2,2,25,3,27,25,3,2,26,2,28,26,2,1,27,30,1,28,30},
    gear = {11,1,10,11,2,10,10,3,3,19,3,3,10,4,2,20,4,2,10,5,2,20,5,2,8,6,4,20,6,4,6,7,5,21,7,5,5,8,4,23,8,4,4,9,3,25,9,3,3,10,3,13,10,6,26,10,3,2,11,3,11,11,10,27,11,3,1,12,3,11,12,2,19,12,2,28,12,3,1,13,2,10,13,2,20,13,2,29,13,2,1,14,2,10,14,2,20,14,2,29,14,2,1,15,2,10,15,2,20,15,2,29,15,2,1,16,2,10,16,2,20,16,2,29,16,2,1,17,2,10,17,2,20,17,2,29,17,2,1,18,2,10,18,2,20,18,2,29,18,2,1,19,3,11,19,2,19,19,2,28,19,3,2,20,3,11,20,10,27,20,3,3,21,3,13,21,6,26,21,3,4,22,3,25,22,3,5,23,4,23,23,4,6,24,5,21,24,5,8,25,4,20,25,4,10,26,2,20,26,2,10,27,2,20,27,2,10,28,3,19,28,3,11,29,10,11,30,10},
    sun = {14,1,2,14,2,2,14,3,2,5,4,1,14,4,2,4,5,3,24,5,1,5,6,3,23,6,3,6,7,1,13,7,5,22,7,3,11,8,9,23,8,1,10,9,3,18,9,3,9,10,2,20,10,2,8,11,2,21,11,2,8,12,2,21,12,2,7,13,2,22,13,2,1,14,4,7,14,2,22,14,2,1,15,4,7,15,2,22,15,2,26,15,4,7,16,2,22,16,2,26,16,4,7,17,2,22,17,2,8,18,2,21,18,2,8,19,2,21,19,2,9,20,2,20,20,2,10,21,3,18,21,3,7,22,1,11,22,9,6,23,3,13,23,5,24,23,1,5,24,3,23,24,3,6,25,1,24,25,3,15,26,2,25,26,1,15,27,2,15,28,2,15,29,2},
    partly = {19,0,2,12,1,1,19,1,2,11,2,3,19,2,2,27,2,1,12,3,3,26,3,3,13,4,1,25,4,3,18,5,5,26,5,1,17,6,7,16,7,3,22,7,3,15,8,3,23,8,3,9,9,4,15,9,2,24,9,2,9,10,4,15,10,2,24,10,2,28,10,4,12,11,6,24,11,2,28,11,4,11,12,8,23,12,3,10,13,3,17,13,3,22,13,3,9,14,2,19,14,5,8,15,2,20,15,3,8,16,2,20,16,6,27,16,1,7,17,2,21,17,8,6,18,3,21,18,1,25,18,5,5,19,4,27,19,2,4,20,3,28,20,2,3,21,3,28,21,2,3,22,2,28,22,2,3,23,2,28,23,2,3,24,2,28,24,2,3,25,3,27,25,3,4,26,3,26,26,3,5,27,23,6,28,21},
    cloud = {12,8,6,11,9,8,10,10,3,17,10,3,9,11,2,19,11,2,8,12,2,20,12,2,8,13,2,20,13,6,7,14,2,21,14,7,6,15,3,21,15,1,25,15,4,5,16,4,27,16,2,4,17,3,28,17,2,3,18,3,28,18,2,3,19,2,28,19,2,3,20,2,28,20,2,3,21,2,28,21,2,3,22,3,27,22,3,4,23,3,26,23,3,5,24,23,6,25,21},
    fog = {12,4,6,11,5,8,10,6,3,17,6,3,9,7,2,19,7,2,8,8,2,20,8,2,8,9,2,20,9,6,7,10,2,21,10,7,6,11,3,21,11,1,25,11,4,5,12,4,27,12,2,4,13,3,28,13,2,3,14,3,28,14,2,3,15,2,28,15,2,3,16,2,28,16,2,3,17,2,28,17,2,3,18,3,27,18,3,4,19,3,26,19,3,5,20,23,6,21,21,5,25,23,5,26,23,5,29,23,5,30,23},
    rain = {12,4,6,11,5,8,10,6,3,17,6,3,9,7,2,19,7,2,8,8,2,20,8,2,8,9,2,20,9,6,7,10,2,21,10,7,6,11,3,21,11,1,25,11,4,5,12,4,27,12,2,4,13,3,28,13,2,3,14,3,28,14,2,3,15,2,28,15,2,3,16,2,28,16,2,3,17,2,28,17,2,3,18,3,27,18,3,4,19,3,26,19,3,5,20,23,6,21,21,8,23,1,16,23,1,24,23,1,7,24,3,15,24,3,23,24,3,7,25,2,15,25,2,23,25,2,6,26,3,14,26,3,22,26,3,6,27,2,14,27,2,22,27,2,5,28,3,13,28,3,21,28,3,6,29,1,14,29,1,22,29,1},
    snow = {12,4,6,11,5,8,10,6,3,17,6,3,9,7,2,19,7,2,8,8,2,20,8,2,8,9,2,20,9,6,7,10,2,21,10,7,6,11,3,21,11,1,25,11,4,5,12,4,27,12,2,4,13,3,28,13,2,3,14,3,28,14,2,3,15,2,28,15,2,3,16,2,28,16,2,3,17,2,28,17,2,3,18,3,27,18,3,4,19,3,26,19,3,5,20,23,6,21,21,8,24,1,16,24,1,24,24,1,8,25,1,16,25,1,24,25,1,6,26,5,14,26,5,22,26,5,8,27,1,16,27,1,24,27,1,8,28,1,16,28,1,24,28,1},
    storm = {12,4,6,11,5,8,10,6,3,17,6,3,9,7,2,19,7,2,8,8,2,20,8,2,8,9,2,20,9,6,7,10,2,21,10,7,6,11,3,21,11,1,25,11,4,5,12,4,27,12,2,4,13,3,28,13,2,3,14,3,28,14,2,3,15,2,28,15,2,3,16,2,28,16,2,3,17,2,28,17,2,3,18,3,27,18,3,4,19,3,26,19,3,5,20,23,6,21,21,15,22,4,15,23,9,14,24,9,13,25,9,12,26,9,16,27,3,16,28,2,15,29,2,15,30,1,14,31,1},
    unknown = {13,3,6,10,4,12,9,5,4,19,5,4,7,6,3,22,6,3,6,7,3,14,7,5,23,7,3,6,8,2,13,8,7,24,8,2,5,9,2,12,9,2,19,9,2,25,9,2,4,10,2,11,10,2,20,10,2,26,10,2,4,11,2,10,11,2,21,11,2,26,11,2,4,12,2,10,12,2,21,12,2,26,12,2,3,13,2,10,13,2,21,13,2,27,13,2,3,14,2,21,14,2,27,14,2,3,15,2,21,15,2,27,15,2,3,16,2,20,16,2,27,16,2,3,17,2,19,17,2,27,17,2,3,18,2,16,18,2,19,18,1,27,18,2,4,19,2,16,19,2,26,19,2,4,20,2,16,20,2,26,20,2,4,21,2,16,21,2,26,21,2,5,22,2,16,22,2,25,22,2,6,23,2,24,23,2,6,24,3,23,24,3,7,25,3,15,25,3,22,25,3,9,26,4,15,26,3,19,26,4,10,27,12,13,28,6},
    calendar = {9,2,1,22,2,1,8,3,3,21,3,3,8,4,3,21,4,3,5,5,22,4,6,24,3,7,2,8,7,3,21,7,3,27,7,2,3,8,2,8,8,3,21,8,3,27,8,2,3,9,2,9,9,1,22,9,1,27,9,2,3,10,2,27,10,2,3,11,2,27,11,2,3,12,26,3,13,26,3,14,2,27,14,2,3,15,2,27,15,2,3,16,2,27,16,2,3,17,2,9,17,3,15,17,3,21,17,3,27,17,2,3,18,2,9,18,3,15,18,3,21,18,3,27,18,2,3,19,2,9,19,3,15,19,3,21,19,3,27,19,2,3,20,2,27,20,2,3,21,2,27,21,2,3,22,2,27,22,2,3,23,2,9,23,3,15,23,3,21,23,3,27,23,2,3,24,2,9,24,3,15,24,3,21,24,3,27,24,2,3,25,2,9,25,3,15,25,3,21,25,3,27,25,2,3,26,2,27,26,2,3,27,2,27,27,2,4,28,24,5,29,22},
    holiday = {9,2,1,22,2,1,8,3,3,21,3,3,8,4,3,21,4,3,5,5,22,4,6,24,3,7,2,8,7,3,21,7,3,27,7,2,3,8,2,8,8,3,21,8,3,27,8,2,3,9,2,9,9,1,22,9,1,27,9,2,3,10,2,27,10,2,3,11,2,27,11,2,3,12,26,3,13,26,3,14,2,27,14,2,3,15,2,16,15,1,27,15,2,3,16,2,16,16,1,27,16,2,3,17,2,15,17,3,27,17,2,3,18,2,15,18,3,27,18,2,3,19,2,10,19,13,27,19,2,3,20,2,11,20,11,27,20,2,3,21,2,13,21,7,27,21,2,3,22,2,14,22,5,27,22,2,3,23,2,14,23,5,27,23,2,3,24,2,13,24,7,27,24,2,3,25,2,13,25,2,18,25,2,27,25,2,3,26,2,12,26,1,20,26,1,27,26,2,3,27,2,27,27,2,4,28,24,5,29,22},
}

local function weatherIcon(code)
    if code == 0 then return "sun" end
    if code == 1 or code == 2 then return "partly" end
    if code == 3 then return "cloud" end
    if code == 45 or code == 48 then return "fog" end
    if code and code >= 95 then return "storm" end
    if code and ((code >= 71 and code <= 77) or code == 85 or code == 86) then return "snow" end
    if code and code >= 51 and code <= 82 then return "rain" end
    return "unknown"
end

-- National holiday calendar, following the federal calendar convention.
-- Carnival and Corpus Christi are not treated as national holidays.
local HOLIDAYS = {
    ["01-01"] = "Confraternização Universal",
    ["04-21"] = "Tiradentes",
    ["05-01"] = "Dia do Trabalho",
    ["09-07"] = "Independência do Brasil",
    ["10-12"] = "Nossa Senhora Aparecida",
    ["11-02"] = "Finados",
    ["11-15"] = "Proclamação da República",
    ["11-20"] = "Consciência Negra",
    ["12-25"] = "Natal",
}
local WEEKDAYS = {"domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado"}
local MONTHS = {"janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"}
local function holidayName(now)
    local fixed = HOLIDAYS[string.format("%02d-%02d", now.month, now.day)]
    if fixed then return fixed end
    -- Gregorian Easter (Meeus/Jones/Butcher); normalize the Friday date with os.time.
    local y, f = now.year, math.floor
    local a, b, c = y % 19, f(y/100), y % 100
    local d, e = f(b/4), b % 4
    local h = (19*a+b-d-f((b-f((b+8)/25)+1)/3)+15) % 30
    local l = (32+2*e+2*f(c/4)-h-c%4) % 7
    local m = f((a+11*h+22*l)/451)
    local n = h+l-7*m+114
    local friday = os.date("*t", os.time{year=y, month=f(n/31), day=n%31+1-2, hour=12})
    if now.month == friday.month and now.day == friday.day then return "Paixão de Cristo" end
end

-- Executed only in a child process, not in the clock's UI loop.
-- Fixed, locally authored URLs only. Same verified HTTPS curl pattern as OTA.
-- Runs in the bounded read worker, never on the UI thread. No redirects,
-- proxy/user config, certificate bypass or arbitrary command arguments.
local function fetchClimateBody(url,limit)
    if type(url)~="string" or not url:match("^https://[%w%.%-/%%?&=_%,]+$") then return nil end
    if limit~=256*1024 and limit~=4*1024*1024 then return nil end
    local cmd="curl -q --noproxy '*' --proto '=https' --tlsv1.2 --connect-timeout 5 --max-time 15 --max-filesize "..limit..
        " --fail --silent --show-error --output - --write-out '\nKSD_HTTP:%{http_code}\n' '"..url.."' 2>/dev/null; printf 'KSD_EXIT:%s\\n' $?"
    local pipe=io.popen(cmd,"r")
    if not pipe then return nil end
    local data=pipe:read(limit+101) or ""
    pipe:close()
    if #data>limit+100 then return nil end
    local body,http,status=data:match("^(.*)\nKSD_HTTP:(%d%d%d)\nKSD_EXIT:(%d+)\n$")
    if not body or #body==0 or #body>limit or http~="200" or status~="0" then return nil end
    return body
end

local function fetchWeather()
    local JSON = require("json")
    local body=fetchClimateBody(WEATHER_URL,256*1024)
    if not body then return nil end
    local result = JSON.decode(body, JSON.decode.simple)
    if type(result) ~= "table" then return nil end
    local current, daily = result.current, result.daily
    if type(current) ~= "table" or type(daily) ~= "table"
        or type(daily.temperature_2m_min) ~= "table"
        or type(daily.temperature_2m_max) ~= "table" then return nil end
    local temp = tonumber(current.temperature_2m)
    local code = tonumber(current.weather_code)
    local low = tonumber(daily.temperature_2m_min[1])
    local high = tonumber(daily.temperature_2m_max[1])
    if not (temp and code and low and high) then return nil end
    local lines = {string.format("%d\t%s %.0f°C | %s | Mín %.0f°C Máx %.0f°C",
        code, WEATHER_CITY, temp, weatherDescription(code), low, high)}
    local function num(v) return tonumber(v) and tostring(math.floor(tonumber(v)+0.5)) or "?" end
    lines[#lines+1] = table.concat({"C",num(temp),num(code),num(low),num(high),num(current.apparent_temperature),num(current.relative_humidity_2m),num(current.wind_speed_10m),num(current.wind_direction_10m),num(current.is_day)}, "|")
    local hourly = result.hourly or {}
    for i=1,math.min(48,#(hourly.time or {})) do
        lines[#lines+1]=table.concat({"H",hourly.time[i],num((hourly.temperature_2m or {})[i]),num((hourly.weather_code or {})[i]),num((hourly.is_day or {})[i])},"|")
    end
    for i=1,math.min(7,#(daily.time or {})) do
        lines[#lines+1]=table.concat({"D",daily.time[i],num(daily.temperature_2m_min[i]),num(daily.temperature_2m_max[i]),num((daily.weather_code or {})[i]),num((daily.precipitation_probability_max or {})[i])},"|")
    end
    return table.concat(lines,"\n")
end

-- INMET experimental JSON endpoint. The dates are calendar dates and the
-- separate hours are interpreted in Sao Paulo local time, like the forecast.
local ALERT_URL = "https://apiprevmet3.inmet.gov.br/avisos/ativos"
local ALERT_IBGE = "3550308"
local function alertTime(date, hour)
    local y,m,d = tostring(date or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    local h,n = tostring(hour or ""):match("^(%d%d?):(%d%d)")
    if not (y and h) or tonumber(h)>23 or tonumber(n)>59 or tonumber(m)<1 or tonumber(m)>12 or tonumber(d)<1 or tonumber(d)>31 then return nil end
    return string.format("%s%s%s%02d%s",y,m,d,tonumber(h),n)
end
local function localAlertMatch(v)
    if type(v)=="table" then
        for _,item in pairs(v) do if localAlertMatch(item) then return true end end
    elseif type(v)=="string" or type(v)=="number" then
        for code in tostring(v):gmatch("%d+") do if code==ALERT_IBGE then return true end end
    end
    return false
end
local function alertText(v,limit)
    if type(v)=="table" then
        local t={} for _,item in ipairs(v) do if type(item)=="string" then t[#t+1]=item end end
        v=table.concat(t,"; ")
    end
    if type(v)~="string" then return "" end
    v=v:gsub("[%c]"," "):gsub("%s+"," ")
    if #v>limit then
        local i=limit
        while i>1 and v:byte(i+1)>=128 and v:byte(i+1)<192 do i=i-1 end
        v=v:sub(1,i).."..."
    end
    return v
end
local function alertRank(v)
    v=v:lower()
    if v:find("grande perigo",1,true) then return 3 end
    if v:find("potencial",1,true) then return 1 end
    if v:find("perigo",1,true) then return 2 end
    return 0
end
local function parseINMET(body,now)
    if type(body)~="table" or type(body.hoje)~="table" or type(body.futuro)~="table" then return nil end
    local latest={}
    for _,block in ipairs({body.hoje,body.futuro}) do
        for _,a in ipairs(block) do
            if type(a)~="table" then return nil end
            local id=a.id_aviso or a.id
            if id==nil then return nil end
            id=tostring(id)
            if not latest[id] or (tonumber(a.id_sequencia) or 0)>=(tonumber(latest[id].id_sequencia) or 0) then latest[id]=a end
        end
    end
    local found={}
    for _,a in pairs(latest) do
        if a.geocodes==nil and a.municipios==nil then return nil end
        if localAlertMatch(a.geocodes) or localAlertMatch(a.municipios) then
            if not (a.encerrado==true or a.encerrado==1 or a.encerrado=="1" or a.encerrado=="true") then
                local first,last=alertTime(a.data_inicio,a.hora_inicio),alertTime(a.data_fim,a.hora_fim)
                if not first or not last or first>=last then return nil end
                if first<=now and now<last then
                    local event,level=alertText(a.descricao,120),alertText(a.severidade,80)
                    if event=="" or level=="" then return nil end
                    found[#found+1]={first,last,event,level,alertText(a.riscos,430),alertText(a.instrucoes,550)}
                end
            end
        end
    end
    table.sort(found,function(a,b) local ar,br=alertRank(a[4]),alertRank(b[4]); if ar~=br then return ar>br end; return a[2]<b[2] end)
    local lines={"OK\t"..#found}
    for i=1,math.min(3,#found) do lines[#lines+1]=table.concat(found[i],"\t") end
    return table.concat(lines,"\n")
end
local function fetchAlerts()
    local JSON=require("json")
    local body=fetchClimateBody(ALERT_URL,4*1024*1024)
    if not body then return nil end
    return parseINMET(JSON.decode(body,JSON.decode.simple),os.date("%Y%m%d%H%M"))
end

local DigitalClock = InputContainer:new{
    name = "DigitalClock",
    is_doc_only = false,
    dimen = Screen:getSize(),
}

-- One startup decision per KOReader Lua session, not per reader/file-browser instance.
local startup_decided = false

function DigitalClock:_scheduleStartup()
    if startup_decided then return end
    UIManager:nextTick(function()
        if startup_decided or self.panel_open then return end
        -- Only open from the current, visible host; do not cover startup dialogs.
        if not self.ui or not UIManager:isWidgetShown(self.ui) then return end
        startup_decided = true
        if UIManager:getTopmostVisibleWidget() ~= self.ui then return end
        self:_loadPanelPreferences()
        if not self.persistence or not self.preview.startup then return end
        local size = Screen:getSize()
        -- Preserve the approved landscape requirement rather than rotating a book.
        if size.w <= size.h then
            logger.info("Kindle Smart Display: automatic startup skipped in portrait")
            return
        end
        self:showClock()
    end)
end

function DigitalClock:onDispatcherRegisterActions()
    Dispatcher:registerAction("digital_clock", {
        category = "none",
        event = "ShowDigitalClock",
        title = _("Digital clock"),
        general = true,
    })
end

function DigitalClock:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    if Device:hasKeys() then
        self.key_events.AnyKeyPressed = { { Input.group.Any } }
    end
    if Device:isTouchDevice() then
        self.ges_events.TapClose = {
            GestureRange:new{
                ges = "tap",
                range = Geom:new{
                    x = 0,
                    y = 0,
                    w = Screen:getWidth(),
                    h = Screen:getHeight(),
                }
            }
        }
    end
    self:_scheduleStartup()
end

function DigitalClock:_getDateString()
    local now = os.date("*t")
    local holiday = holidayName(now)
    local text = string.format("%s, %d de %s de %d", WEEKDAYS[now.wday], now.day, MONTHS[now.month], now.year)
    if holiday then text = text .. "\nFeriado: " .. holiday end
    return text, holiday and "holiday" or "calendar"
end

function DigitalClock:_pauseAutoSuspend()
    if not self.suspend_prior then
        self.suspend_prior={pause=PluginShare.pause_auto_suspend,keepalive=PluginShare.keepalive}
    end
    if Device:isCervantes() or Device:isKobo() then
        PluginShare.pause_auto_suspend = true
    elseif Device:isKindle() then
        PluginShare.pause_auto_suspend = true
        PluginShare.keepalive = true
        os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver 1")
    else
        logger.warn("pause suspend not supported on this device")
    end
end

function DigitalClock:_startAutoSuspend()
    local prior=self.suspend_prior
    self.suspend_prior=nil
    if not prior then return end
    if Device:isCervantes() or Device:isKobo() then
        if PluginShare.pause_auto_suspend==true then PluginShare.pause_auto_suspend=prior.pause end
    elseif Device:isKindle() then
        if PluginShare.pause_auto_suspend==true then PluginShare.pause_auto_suspend=prior.pause end
        if PluginShare.keepalive==true then PluginShare.keepalive=prior.keepalive end
        if not prior.pause and not prior.keepalive then os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver 0") end
    else
        logger.warn("pause suspend not supported on this device")
    end
end

function DigitalClock:_getNextDateRefreshInSeconds()
    -- Schedule just after the next local midnight (not merely after the
    -- remaining whole hours, which would drift by the current minutes).
    local now = os.date("*t")
    local next_midnight = os.time{
        year = now.year,
        month = now.month,
        day = now.day + 1,
        hour = 0,
        min = 0,
        sec = 5,
    }
    return math.max(1, os.difftime(next_midnight, os.time()))
end

-- One-time, manually invoked maintenance carried inside the authenticated main.
-- Not called from startup or an update worker. The OS/network settings are not
-- changed until the owner confirms the corresponding local menu action.
function DigitalClock:_maintenance1103(action)
    local stage2c=action=="ota4"
    local stage2b=action=="ota3" or stage2c
    if stage2b then action="ota2" end
    local ConfirmBox=require("ui/widget/confirmbox")
    local function message(text) UIManager:show(InfoMessage:new{text=text}) end
    local function validPairing(value)
        local ip,code=value:match("^%s*(%d+%.%d+%.%d+%.%d+)%s+([0-9a-fA-F]+)%s*$")
        if not ip or #code~=16 or #ip>15 then return nil end
        local a,b,c,d=ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
        a,b,c,d=tonumber(a),tonumber(b),tonumber(c),tonumber(d)
        if a>255 or b>255 or c>255 or d<1 or d>254 or
            not (a==10 or (a==192 and b==168) or (a==172 and b>=16 and b<=31)) then return nil end
        local canonical=string.format("%d.%d.%d.%d",a,b,c,d)
        if ip~=canonical then return nil end
        return ip,code:lower()
    end
    local function receiveKey(ip,code,hash)
        local sock=assert(require("socket").tcp())
        local ok,data=pcall(function()
            assert(sock:settimeout(3))
            assert(sock:settimeout(3,"t"))
            assert(sock:connect(ip,8765),"Notebook não respondeu na porta 8765")
            -- A single bounded raw response, no requests containing credentials.
            local full,err,partial=sock:receive(513)
            assert(not full and err=="closed" and type(partial)=="string" and #partial<=512,"Resposta incompleta ou excessiva")
            assert(partial:match("^ecdsa%-sha2%-nistp256 [A-Za-z0-9+/=]+ ksd%-kindle\n$"),"Formato de chave inválido")
            assert(hash(partial):sub(1,16)==code,"Código de pareamento não corresponde")
            return partial
        end)
        sock:close()
        assert(ok,data)
        return data
    end
    local function perform(pairValue)
        local ffi=require("ffi")
        local lfs=require("libs/libkoreader-lfs")
        require("ffi/crypto")
        ffi.cdef[[unsigned char *SHA256(const unsigned char *d, size_t n, unsigned char *md);]]
        local crypto=ffi.loadlib("crypto","57")
        local function hash(bytes)
            local digest=ffi.new("unsigned char[32]")
            assert(crypto.SHA256(ffi.cast("const unsigned char *",bytes),#bytes,digest)~=nil,"SHA256 indisponível")
            local hex={}
            for i=0,31 do hex[#hex+1]=string.format("%02x",tonumber(digest[i])) end
            return table.concat(hex)
        end
        local function safeDir(path)
            local prefix=""
            for part in path:gmatch("[^/]+") do
                prefix=prefix.."/"..part
                assert(lfs.symlinkattributes(prefix,"mode")=="directory","Pasta inválida: "..prefix)
            end
        end
        local function readFile(path,limit,optional)
            local a,_,errno=lfs.symlinkattributes(path)
            if not a and optional then assert(errno==2,"Arquivo indisponível");return nil end
            assert(a and a.mode=="file" and a.nlink==1 and a.size<=limit,"Arquivo inválido: "..path)
            local f=assert(io.open(path,"rb"))
            local data=f:read(limit+1) or ""
            assert(f:close() and #data<=limit and #data==a.size,"Leitura inválida")
            return data
        end
        local root="/mnt/us/koreader"
        local state=root.."/settings/ksd-ota-release-v1"
        local inbox="/mnt/us/ksd-inbox"
        assert(Device:isKindle() and DataStorage:getFullDataDir()==root,"Dispositivo não reconhecido")
        safeDir(state)
        if action=="clipboard" then
            safeDir(inbox)
            local text=readFile(inbox.."/clipboard.txt",16384)
            assert(#text>0 and not text:find("[%z\1-\8\11\12\14-\31\127]"),"Texto contém caracteres de controle")
            text=text:gsub("\r\n","\n"):gsub("\r","\n"):gsub("\n+$","")
            assert(#text>0 and type(Device.input.setClipboardText)=="function" and Device:hasClipboard(),"Área de transferência indisponível")
            -- Never run commands, paste into a terminal or insert a trailing newline.
            UIManager:show(ConfirmBox:new{text="Copiar "..#text.." bytes? Confira o arquivo no notebook. Texto com várias linhas pode executar comandos ao colar no terminal. Nenhum comando será executado agora.",
                ok_text="Copiar",cancel_text="Cancelar",ok_callback=function()
                    Device.input.setClipboardText(text)
                    message("Texto copiado para a área de transferência do KOReader.")
                end})
            return nil
        end
        local key
        if action=="ssh" then
            local ip,code=validPairing(pairValue or "")
            assert(ip,"Informe IPv4 privado e código de 16 caracteres")
            key=receiveKey(ip,code,hash)
        end
        assert(Device:getPowerDevice():getCapacity()>=30,"Bateria insuficiente")
        local service=package.loaded.ksd_ota_service_v1
        assert(type(service)=="table" and type(service.inspectStartup)=="function","Atualizador indisponível")
        local NativeLock=(function()
-- Experimental Linux cooperative lock. Supports ARM32 and x86_64 ABI.
-- Requires a pre-provisioned persistent regular file in a trusted directory.
-- Never creates, truncates, renames, unlinks or writes the file. Not a proof
-- of exclusion of non-cooperative legacy processes.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local nofollow=({arm=32768,x64=131072})[ffi.arch]
assert(nofollow,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int close(int fd);
int flock(int fd,int operation);
int fcntl(int fd,int cmd,...);
]]
local C=ffi.C
local M={}
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode=="file" and b.mode=="file" and
        type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0 and
        a.dev==b.dev and a.ino==b.ino and a.nlink==1 and b.nlink==1
end
function M.new(path,lfs)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+") do assert(part~="." and part~="..","bad path") end
    local function lookup()
        local parent=assert(path:match("^(.*)/[^/]+$"))
        local current=""
        for part in parent:gmatch("[^/]+") do
            current=current.."/"..part
            assert(lfs.symlinkattributes(current,"mode")=="directory","unsafe ancestor")
        end
        local a=lfs.symlinkattributes(path)
        assert(same(a,a),"unsafe lock file")
        return a
    end
    local function fdIdentity(fd)
        return lfs.attributes("/proc/self/fd/"..tonumber(fd))
    end
    local initial=lookup()
    local live
    local function held()
        if not live then return false end
        local ok,value=pcall(function()
            return same(initial,lookup()) and same(initial,fdIdentity(live)) and C.fcntl(live,1)==1
        end)
        return ok and value==true
    end
    local function acquire()
        assert(not live,"lock already held")
        assert(same(initial,lookup()),"lock inode changed")
        -- O_RDWR | O_NOFOLLOW | O_CLOEXEC. No O_CREAT and no O_TRUNC.
        local fd=C.open(path,2+nofollow+524288)
        if fd<0 then return false,"open failed" end
        local ok,err=pcall(function()
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"file identity changed")
            assert(C.fcntl(fd,1)==1,"close-on-exec missing")
            assert(C.flock(fd,2+4)==0,"lock unavailable") -- LOCK_EX|LOCK_NB
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"lock inode changed")
        end)
        if not ok then
            assert(C.close(fd)==0,"close failed after rejection")
            return false,tostring(err)
        end
        live=fd
        return true
    end
    local function release()
        assert(live~=nil,"no lock held")
        local fd=live;live=nil
        assert(C.close(fd)==0,"close failed")
    end
    return {
        acquire=acquire,held=held,release=release,
        withLock=function(fn)
            assert(acquire(),"cannot acquire exclusive cooperative lock")
            local ok,res=pcall(fn)
            local intact=held()
            release()
            assert(intact,"lock identity lost")
            if not ok then error(res,0)end
            return res
        end,
    }
end
return M
end)()
local NativePut=(function()
-- Experimental Linux file replacement; not an installed OTA adapter.
-- Caller supplies a trusted, canonical directory and a live cooperative lock.
-- Only callers handling authenticated, disposable staging may quarantine an
-- abandoned native temp. Never touch legacy .ksd-tmp files or pending state.
-- Failure after rename means uncertain durability, not rollback.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local flags=({arm={dir=16384,nofollow=32768},x64={dir=65536,nofollow=131072}})[ffi.arch]
assert(flags,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int openat(int dirfd,const char *pathname,int flags,...);
int close(int fd);
int fsync(int fd);
long read(int fd,void *buf,size_t count);
long write(int fd,const void *buf,size_t count);
int renameat(int olddirfd,const char *oldpath,int newdirfd,const char *newpath);
]]
local C=ffi.C
local CLOEXEC=524288
local MAX=1048576
local M={}
local function canonical(path)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+")do assert(part~="." and part~="..","bad path")end
end
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode==b.mode
        and type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0
        and a.dev==b.dev and a.ino==b.ino
end
local function regular(a)
    return type(a)=="table" and a.mode=="file" and a.nlink==1 and same(a,a)
end
function M.put(path,data,lfs,held,quarantine)
    canonical(path)
    assert(type(data)=="string" and #data>0 and #data<=MAX,"invalid bytes")
    assert(type(held)=="function","lock required")
    local dir,name=path:match("^(.*)/([^/]+)$")
    assert(dir and #dir>0 and #name<=180 and name:match("^[A-Za-z0-9_.%-]+$"),"bad leaf")
    local tmp=name..".ksd-141-tmp"
    local function guard()
        assert(held()==true,"lock lost")
    end
    local function ancestors()
        local prefix=""
        for part in dir:gmatch("[^/]+")do
            prefix=prefix.."/"..part
            assert(lfs.symlinkattributes(prefix,"mode")=="directory","unsafe ancestor")
        end
        return assert(lfs.symlinkattributes(dir))
    end
    guard()
    local priorDir=ancestors()
    local d=C.open(dir,flags.dir+flags.nofollow+CLOEXEC)
    assert(d>=0,"directory open failed")
    local t
    local function closeTemp()
        if t~=nil then local fd=t;t=nil;assert(C.close(fd)==0,"temporary close failed")end
    end
    local prefix="/proc/self/fd/"..tonumber(d)
    local function stat(leaf)
        local a,err,errno=lfs.symlinkattributes(prefix.."/"..leaf)
        if not a then assert(errno==2,"path unavailable: "..tostring(err));return nil end
        assert(regular(a),"unsafe file")
        return a
    end
    local function directoryStillSame()
        guard()
        assert(same(priorDir,ancestors()) and same(priorDir,lfs.attributes(prefix)),"directory changed")
    end
    local function readExact(leaf,expected)
        local fd=C.openat(d,leaf,flags.nofollow+CLOEXEC)
        assert(fd>=0,"readback open failed")
        local ok,err=pcall(function()
            local a=lfs.attributes("/proc/self/fd/"..tonumber(fd))
            assert(regular(a) and same(a,stat(leaf)),"readback identity mismatch")
            local chunks,n={},0
            local buf=ffi.new("uint8_t[8192]")
            while true do
                local r=tonumber(C.read(fd,buf,math.min(8192,#expected+1-n)))
                assert(r>=0,"readback failed")
                if r==0 then break end
                n=n+r
                assert(n<=#expected,"readback too long")
                chunks[#chunks+1]=ffi.string(buf,r)
            end
            assert(table.concat(chunks)==expected,"readback mismatch")
        end)
        assert(C.close(fd)==0,"readback close failed")
        if not ok then error(err,0)end
    end
    local ok,err=pcall(function()
        directoryStillSame()
        local before=stat(name)
        local stale=stat(tmp)
        if stale then
            assert(quarantine==true,"interrupted temporary exists; stop")
            -- Preserve evidence; never overwrite a recovery file. The persistent
            -- operation lock is held before any mutation and through fsync.
            local archive
            for i=1,16 do
                local candidate=tmp..".recovery-"..i
                if stat(candidate)==nil then archive=candidate;break end
            end
            assert(archive,"temporary recovery slots exhausted")
            assert(C.fsync(d)==0,"directory fsync unsupported")
            directoryStillSame()
            assert(same(stale,stat(tmp)) and stat(archive)==nil,"temporary changed")
            assert(C.renameat(d,tmp,d,archive)==0,"temporary quarantine failed")
            assert(C.fsync(d)==0,"temporary quarantine durability uncertain")
            directoryStillSame()
            assert(stat(tmp)==nil and same(stale,stat(archive)),"temporary quarantine identity mismatch")
        end
        -- Check directory fsync support before creating or replacing anything.
        assert(C.fsync(d)==0,"directory fsync unsupported")
        directoryStillSame()
        -- O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC.
        t=C.openat(d,tmp,1+64+128+flags.nofollow+CLOEXEC,ffi.new("int",384))
        if t<0 then t=nil;error("temporary create failed")end
        local created=lfs.attributes("/proc/self/fd/"..tonumber(t))
        assert(regular(created) and same(created,stat(tmp)),"temporary identity mismatch")
        local offset=0
        local ptr=ffi.cast("const uint8_t *",data)
        while offset<#data do
            guard()
            local n=tonumber(C.write(t,ptr+offset,#data-offset))
            assert(n>0 and n<=#data-offset,"write failed")
            offset=offset+n
        end
        assert(C.fsync(t)==0,"file fsync failed")
        closeTemp()
        readExact(tmp,data)
        directoryStillSame()
        local current=stat(name)
        assert((before==nil and current==nil) or same(before,current),"destination changed")
        assert(same(created,stat(tmp)),"temporary changed")
        -- Persist temporary directory entry before committing replacement.
        assert(C.fsync(d)==0,"temporary directory fsync failed")
        directoryStillSame()
        assert(C.renameat(d,tmp,d,name)==0,"rename failed")
        -- On failure here never pretend that the old destination still exists.
        assert(C.fsync(d)==0,"replacement durability uncertain")
        directoryStillSame()
        assert(same(created,stat(name)) and stat(tmp)==nil,"replacement identity mismatch")
        readExact(name,data)
    end)
    local closed,closeErr=pcall(closeTemp)
    local dirClosed=C.close(d)==0
    assert(closed and dirClosed,closeErr or "directory close failed")
    if not ok then error(err,0)end
    return true
end
return M
end)()

        local lock=NativeLock.new(state.."/transition-141.lock",lfs)
        return lock.withLock(function()
            local info=service.inspectStartup()
            assert(info.component=="KSD-OTA-141-NATIVE-V1" and info.highest>=37 and info.pending=="-","Estado OTA não confirmado")
            if action=="ota" then
                local path=root.."/plugins/ksd_ota_validacao.koplugin/service.lua"
                safeDir(root.."/plugins/ksd_ota_validacao.koplugin")
                local original=readFile(path,1048576)
                local bytes=[====[-- KSD OTA 5: manual signed updates, independent local recovery.
if package.loaded.ksd_ota_service_v1 then return package.loaded.ksd_ota_service_v1 end
local UIManager=require("ui/uimanager")
local InfoMessage=require("ui/widget/infomessage")
local ConfirmBox=require("ui/widget/confirmbox")
local util=require("ffi/util")
local lfs=require("libs/libkoreader-lfs")
local DataStorage=require("datastorage")
local NativeLock=(function()
-- Experimental Linux cooperative lock. Supports ARM32 and x86_64 ABI.
-- Requires a pre-provisioned persistent regular file in a trusted directory.
-- Never creates, truncates, renames, unlinks or writes the file. Not a proof
-- of exclusion of non-cooperative legacy processes.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local nofollow=({arm=32768,x64=131072})[ffi.arch]
assert(nofollow,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int close(int fd);
int flock(int fd,int operation);
int fcntl(int fd,int cmd,...);
]]
local C=ffi.C
local M={}
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode=="file" and b.mode=="file" and
        type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0 and
        a.dev==b.dev and a.ino==b.ino and a.nlink==1 and b.nlink==1
end
function M.new(path,lfs)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+") do assert(part~="." and part~="..","bad path") end
    local function lookup()
        local parent=assert(path:match("^(.*)/[^/]+$"))
        local current=""
        for part in parent:gmatch("[^/]+") do
            current=current.."/"..part
            assert(lfs.symlinkattributes(current,"mode")=="directory","unsafe ancestor")
        end
        local a=lfs.symlinkattributes(path)
        assert(same(a,a),"unsafe lock file")
        return a
    end
    local function fdIdentity(fd)
        return lfs.attributes("/proc/self/fd/"..tonumber(fd))
    end
    local initial=lookup()
    local live
    local function held()
        if not live then return false end
        local ok,value=pcall(function()
            return same(initial,lookup()) and same(initial,fdIdentity(live)) and C.fcntl(live,1)==1
        end)
        return ok and value==true
    end
    local function acquire()
        assert(not live,"lock already held")
        assert(same(initial,lookup()),"lock inode changed")
        -- O_RDWR | O_NOFOLLOW | O_CLOEXEC. No O_CREAT and no O_TRUNC.
        local fd=C.open(path,2+nofollow+524288)
        if fd<0 then return false,"open failed" end
        local ok,err=pcall(function()
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"file identity changed")
            assert(C.fcntl(fd,1)==1,"close-on-exec missing")
            assert(C.flock(fd,2+4)==0,"lock unavailable") -- LOCK_EX|LOCK_NB
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"lock inode changed")
        end)
        if not ok then
            assert(C.close(fd)==0,"close failed after rejection")
            return false,tostring(err)
        end
        live=fd
        return true
    end
    local function release()
        assert(live~=nil,"no lock held")
        local fd=live;live=nil
        assert(C.close(fd)==0,"close failed")
    end
    return {
        acquire=acquire,held=held,release=release,
        withLock=function(fn)
            assert(acquire(),"cannot acquire exclusive cooperative lock")
            local ok,res=pcall(fn)
            local intact=held()
            release()
            assert(intact,"lock identity lost")
            if not ok then error(res,0)end
            return res
        end,
    }
end
return M
end)()
local NativePut=(function()
-- Experimental Linux file replacement; not an installed OTA adapter.
-- Caller supplies a trusted, canonical directory and a live cooperative lock.
-- Only callers handling authenticated, disposable staging may quarantine an
-- abandoned native temp. Never touch legacy .ksd-tmp files or pending state.
-- Failure after rename means uncertain durability, not rollback.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local flags=({arm={dir=16384,nofollow=32768},x64={dir=65536,nofollow=131072}})[ffi.arch]
assert(flags,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int openat(int dirfd,const char *pathname,int flags,...);
int close(int fd);
int fsync(int fd);
long read(int fd,void *buf,size_t count);
long write(int fd,const void *buf,size_t count);
int renameat(int olddirfd,const char *oldpath,int newdirfd,const char *newpath);
]]
local C=ffi.C
local CLOEXEC=524288
local MAX=1048576
local M={}
local function canonical(path)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+")do assert(part~="." and part~="..","bad path")end
end
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode==b.mode
        and type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0
        and a.dev==b.dev and a.ino==b.ino
end
local function regular(a)
    return type(a)=="table" and a.mode=="file" and a.nlink==1 and same(a,a)
end
function M.put(path,data,lfs,held,quarantine)
    canonical(path)
    assert(type(data)=="string" and #data>0 and #data<=MAX,"invalid bytes")
    assert(type(held)=="function","lock required")
    local dir,name=path:match("^(.*)/([^/]+)$")
    assert(dir and #dir>0 and #name<=180 and name:match("^[A-Za-z0-9_.%-]+$"),"bad leaf")
    local tmp=name..".ksd-141-tmp"
    local function guard()
        assert(held()==true,"lock lost")
    end
    local function ancestors()
        local prefix=""
        for part in dir:gmatch("[^/]+")do
            prefix=prefix.."/"..part
            assert(lfs.symlinkattributes(prefix,"mode")=="directory","unsafe ancestor")
        end
        return assert(lfs.symlinkattributes(dir))
    end
    guard()
    local priorDir=ancestors()
    local d=C.open(dir,flags.dir+flags.nofollow+CLOEXEC)
    assert(d>=0,"directory open failed")
    local t
    local function closeTemp()
        if t~=nil then local fd=t;t=nil;assert(C.close(fd)==0,"temporary close failed")end
    end
    local prefix="/proc/self/fd/"..tonumber(d)
    local function stat(leaf)
        local a,err,errno=lfs.symlinkattributes(prefix.."/"..leaf)
        if not a then assert(errno==2,"path unavailable: "..tostring(err));return nil end
        assert(regular(a),"unsafe file")
        return a
    end
    local function directoryStillSame()
        guard()
        assert(same(priorDir,ancestors()) and same(priorDir,lfs.attributes(prefix)),"directory changed")
    end
    local function readExact(leaf,expected)
        local fd=C.openat(d,leaf,flags.nofollow+CLOEXEC)
        assert(fd>=0,"readback open failed")
        local ok,err=pcall(function()
            local a=lfs.attributes("/proc/self/fd/"..tonumber(fd))
            assert(regular(a) and same(a,stat(leaf)),"readback identity mismatch")
            local chunks,n={},0
            local buf=ffi.new("uint8_t[8192]")
            while true do
                local r=tonumber(C.read(fd,buf,math.min(8192,#expected+1-n)))
                assert(r>=0,"readback failed")
                if r==0 then break end
                n=n+r
                assert(n<=#expected,"readback too long")
                chunks[#chunks+1]=ffi.string(buf,r)
            end
            assert(table.concat(chunks)==expected,"readback mismatch")
        end)
        assert(C.close(fd)==0,"readback close failed")
        if not ok then error(err,0)end
    end
    local ok,err=pcall(function()
        directoryStillSame()
        local before=stat(name)
        local stale=stat(tmp)
        if stale then
            assert(quarantine==true,"interrupted temporary exists; stop")
            -- Preserve evidence; never overwrite a recovery file. The persistent
            -- operation lock is held before any mutation and through fsync.
            local archive
            for i=1,16 do
                local candidate=tmp..".recovery-"..i
                if stat(candidate)==nil then archive=candidate;break end
            end
            assert(archive,"temporary recovery slots exhausted")
            assert(C.fsync(d)==0,"directory fsync unsupported")
            directoryStillSame()
            assert(same(stale,stat(tmp)) and stat(archive)==nil,"temporary changed")
            assert(C.renameat(d,tmp,d,archive)==0,"temporary quarantine failed")
            assert(C.fsync(d)==0,"temporary quarantine durability uncertain")
            directoryStillSame()
            assert(stat(tmp)==nil and same(stale,stat(archive)),"temporary quarantine identity mismatch")
        end
        -- Check directory fsync support before creating or replacing anything.
        assert(C.fsync(d)==0,"directory fsync unsupported")
        directoryStillSame()
        -- O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC.
        t=C.openat(d,tmp,1+64+128+flags.nofollow+CLOEXEC,ffi.new("int",384))
        if t<0 then t=nil;error("temporary create failed")end
        local created=lfs.attributes("/proc/self/fd/"..tonumber(t))
        assert(regular(created) and same(created,stat(tmp)),"temporary identity mismatch")
        local offset=0
        local ptr=ffi.cast("const uint8_t *",data)
        while offset<#data do
            guard()
            local n=tonumber(C.write(t,ptr+offset,#data-offset))
            assert(n>0 and n<=#data-offset,"write failed")
            offset=offset+n
        end
        assert(C.fsync(t)==0,"file fsync failed")
        closeTemp()
        readExact(tmp,data)
        directoryStillSame()
        local current=stat(name)
        assert((before==nil and current==nil) or same(before,current),"destination changed")
        assert(same(created,stat(tmp)),"temporary changed")
        -- Persist temporary directory entry before committing replacement.
        assert(C.fsync(d)==0,"temporary directory fsync failed")
        directoryStillSame()
        assert(C.renameat(d,tmp,d,name)==0,"rename failed")
        -- On failure here never pretend that the old destination still exists.
        assert(C.fsync(d)==0,"replacement durability uncertain")
        directoryStillSame()
        assert(same(created,stat(name)) and stat(tmp)==nil,"replacement identity mismatch")
        readExact(name,data)
    end)
    local closed,closeErr=pcall(closeTemp)
    local dirClosed=C.close(d)==0
    assert(closed and dirClosed,closeErr or "directory close failed")
    if not ok then error(err,0)end
    return true
end
return M
end)()
local function unhex(s)
    return (s:gsub("%x%x",function(b) return string.char(tonumber(b,16)) end))
end
-- Production public key supplied by the owner, embedded locally, never fetched.
local pub=unhex("308201a2300d06092a864886f70d01010105000382018f003082018a0282018100a41352c86fef00048ad05b129afae719c0347dd39ab5d841a95f33895bb8c3b4f45fbc330058498a8cd55cffb85189a5f8905319f684de67f91f9579e68622bded4c81b1f77f47966fc1f5bdcb6a52a9ca99a6ca66d9eda9d9a22c85dd60bc028abd43042868c1172042fa3607a81136208a40ad7ba76bc27a4f51604d152c0056267d131e8ca1d5261f9028b4754724a081ed12e36678ac5e24559dcbfb06972d53397500a41083d72e37c0bc9211c59c2c1f6143cb7a6cb414f5ba81c416cd295ab97c3398357cf81cf41d3183e3752ee9086f7cbd393506cd13bb2c37131897ea6206f52136d2df7f40e4a14ef45219ba75ea19c70c0a6274fb4b3adc573f82bfe84cdf8a16d499748b6c92d7693defefcaa3329495f16591438edcd1a669a1f417a190085badf21d42ee811fe805603ee9e157ed48251b5cd1c62991a3f4f17fcb8629c94bc85aa47f66db2eddd79f13b8e591b2bb8e9c2184dfaad857f63219c88b763ebd943b66972e17cb45d45ca635b5aaea3b4e7ffc2023c22f8f110203010001")
local base="https://raw.githubusercontent.com/cleitonguedes88-wq/kindle-smart-display/main/"
local function cryptoTest(msg,sig,payload)
    local ffi=require("ffi")
    require("ffi/crypto")
    ffi.cdef[[
        struct evp_pkey_st;
        struct evp_md_ctx_st;
        struct evp_pkey_ctx_st;
        struct evp_md_st;
        struct engine_st;
        struct evp_pkey_st *d2i_PUBKEY(struct evp_pkey_st **a, const unsigned char **pp, long length);
        void EVP_PKEY_free(struct evp_pkey_st *pkey);
        struct evp_md_ctx_st *EVP_MD_CTX_new(void);
        void EVP_MD_CTX_free(struct evp_md_ctx_st *ctx);
        const struct evp_md_st *EVP_sha256(void);
        int EVP_DigestVerifyInit(struct evp_md_ctx_st *ctx, struct evp_pkey_ctx_st **pctx, const struct evp_md_st *type, struct engine_st *e, struct evp_pkey_st *pkey);
        int EVP_DigestUpdate(struct evp_md_ctx_st *ctx, const void *d, size_t cnt);
        unsigned char *SHA256(const unsigned char *d, size_t n, unsigned char *md);
        int EVP_DigestVerifyFinal(struct evp_md_ctx_st *ctx, const unsigned char *sig, size_t siglen);
    ]]
    local c=ffi.loadlib("crypto","57")
    local buf=ffi.new("unsigned char[?]",#pub)
    ffi.copy(buf,pub,#pub)
    local pp=ffi.new("const unsigned char *[1]")
    pp[0]=ffi.cast("const unsigned char *",buf)
    local key=c.d2i_PUBKEY(nil,pp,#pub)
    assert(key~=nil,"chave publica nao carregada")
    ffi.gc(key,c.EVP_PKEY_free)
    local function verify(data,signature)
        local ctx=c.EVP_MD_CTX_new()
        assert(ctx~=nil,"contexto indisponivel")
        ffi.gc(ctx,c.EVP_MD_CTX_free)
        assert(c.EVP_DigestVerifyInit(ctx,nil,c.EVP_sha256(),nil,key)==1,"init")
        assert(c.EVP_DigestUpdate(ctx,data,#data)==1,"update")
        return tonumber(c.EVP_DigestVerifyFinal(ctx,ffi.cast("const unsigned char *",signature),#signature))
    end
    local function sha256(data)
        local digest=ffi.new("unsigned char[32]")
        assert(c.SHA256(ffi.cast("const unsigned char *",data),#data,digest)~=nil,"SHA256")
        local hex={}
        for i=0,31 do hex[#hex+1]=string.format("%02x",tonumber(digest[i])) end
        return table.concat(hex)
    end
    if not msg then return sha256(payload) end
    return verify(msg,sig),sha256(payload)
end
-- Only these exact HTTPS endpoints are allowed. No redirects, no credentials,
-- no curl config, no proxy, no certificate bypass. Bounded reads even on old curl.
local function download(name,limit)
    assert(name=="ksd-manifest.txt" or name=="ksd-manifest.sig" or name=="ksd-main.lua","nome invalido")
    local cmd="curl -q --noproxy '*' --proto '=https' --tlsv1.2 --connect-timeout 8 --max-time 20 --max-filesize "..limit.." --fail --silent --show-error --output - --write-out '\nKSD_HTTP:%{http_code}\n' '"..base..name.."' 2>/dev/null; printf 'KSD_EXIT:%s\\n' $?"
    local f=io.popen(cmd,"r")
    if not f then return nil,"curl indisponivel" end
    local data=f:read(limit+101) or ""
    f:close()
    if #data>limit+100 then return nil,"limite de tamanho excedido" end
    local body,http,status=data:match("^(.*)\nKSD_HTTP:(%d%d%d)\nKSD_EXIT:(%d+)\n$")
    if not body then return nil,"resposta incompleta" end
    if status~="0" or http~="200" then return nil,"HTTP "..http.." / curl "..status end
    if #body==0 or #body>limit then return nil,"tamanho invalido" end
    return body
end


local BASE_HASH="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
local TARGET_DIR="/mnt/us/koreader/plugins/digitalclock.koplugin"
local TARGET=TARGET_DIR.."/main.lua"
local BASELINE="/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/baseline.txt"
local MAX=1024*1024
local MIN_TIME=1797033600
local function mode(p) return lfs.symlinkattributes(p,"mode") end
local function hash(s) return cryptoTest(nil,nil,s) end
local function read(p,limit)
    assert(mode(p)=="file","Arquivo ausente/invalido: "..p)
    local f=assert(io.open(p,"rb")); local s=f:read(limit+1) or ""; local ok=f:close()
    assert(ok and #s>0 and #s<=limit,"Leitura invalida")
    return s
end
-- All migrated operations share the same persistent lock; no fork under lock.
local ROOT="/mnt/us/koreader"
local activeLock
local function directory(create)
    assert(not create,"Ativacao inicial nao permitida neste servico migrado")
    local settings=DataStorage:getSettingsDir()
    if settings=="./settings" then
        assert(lfs.currentdir()==ROOT,"Diretorio KOReader invalido")
        settings=ROOT.."/settings"
    end
    assert(settings==ROOT.."/settings" and DataStorage:getFullDataDir()==ROOT,"Diretorio settings invalido")
    local d=settings.."/ksd-ota-release-v1"
    for _,p in ipairs({"/mnt","/mnt/us",ROOT,ROOT.."/plugins",TARGET_DIR,ROOT.."/plugins/ksd_ota_validacao.koplugin",settings,d}) do
        assert(mode(p)=="directory","Pasta invalida: "..p)
    end
    return d
end
local function withOperation(fn)
    assert(not activeLock,"Operacao OTA aninhada")
    local lock=NativeLock.new(directory().."/transition-141.lock",lfs)
    return lock.withLock(function()
        activeLock=lock
        local ok,r=pcall(fn)
        activeLock=nil
        if not ok then error(r,0) end
        return r
    end)
end
local function put(p,s,staging)
    assert(activeLock and activeLock.held(),"Gravacao sem bloqueio")
    local a,_,errno=lfs.symlinkattributes(p..".ksd-tmp")
    assert(not a and errno==2,"Temporario legado presente ou indeterminado; bloqueado")
    if staging then
        local d=directory()
        assert(p==d.."/manifest.txt" or p==d.."/manifest.sig" or p==d.."/payload.txt","recovery only for OTA staging")
    end
    return NativePut.put(p,s,lfs,activeLock.held,staging==true)
end
local function validhash(s) return type(s)=="string" and #s==64 and not s:find("[^0-9a-f]") end
local function seqnum(s)
    assert(type(s)=="string" and #s<=9 and s:match("^[1-9]%d*$"),"Sequencia invalida")
    local n=tonumber(s); assert(n and n<=999999999,"Sequencia invalida"); return n
end
local function decodeState(raw)
    local seq,active,backup,pending=raw:match("^KSD%-STATE%-V1\nhighest=(%d+)\nactive=([0-9a-f]+)\nbackup=([0-9a-f%-]+)\npending=([0-9a-f%-]+)\n$")
    assert(seq and validhash(active) and (backup=="-" or validhash(backup)) and (pending=="-" or validhash(pending)),"Estado local invalido; nao reinstale por cima")
    local n=seqnum(seq); assert(n>=3,"Estado local invalido")
    return {highest=n,active=active,backup=backup,pending=pending}
end
local function loadState(d)
    assert(read(d.."/activated.txt",64)=="KSD-OTA-ACTIVATED-V1\n","Marcador de ativacao invalido")
    return decodeState(read(d.."/state.txt",512))
end
local function saveState(d,s)
    local raw=string.format("KSD-STATE-V1\nhighest=%d\nactive=%s\nbackup=%s\npending=%s\n",s.highest,s.active,s.backup,s.pending)
    decodeState(raw); put(d.."/state.txt",raw)
end
local function baselineBytes()
    local b=read(BASELINE,MAX); assert(hash(b)==BASE_HASH,"Base de recuperacao alterada"); return b
end
local function activate()
    error("Servico migrado: ativacao inicial bloqueada; preserve o estado OTA existente",0)
end
local function parseManifest(msg,now,st)
    local seq,version,expiry,size,sha,basehash=msg:match("^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$")
    assert(seq and #version<=24 and validhash(sha) and validhash(basehash),"Manifesto fora do formato autorizado")
    local n=seqnum(seq)
    assert(n>st.highest,"Versao antiga/igual ou ja reservada")
    assert(#expiry<=10 and #size<=7,"Campos numericos invalidos")
    local exp,bytes=tonumber(expiry),tonumber(size)
    assert(now>=MIN_TIME and exp>now and exp-now<=45*86400,"Data invalida ou manifesto expirado/longa validade")
    assert(bytes>0 and bytes<=MAX,"Tamanho fora do limite")
    assert(basehash==st.active,"Atualizacao nao corresponde a base instalada")
    assert(sha~=st.active,"Pacote igual ao instalado")
    return {seq=n,version=version,expiry=exp,size=bytes,sha=sha,base=basehash}
end
-- Two backup slots, preserving the legacy path and V1 state format.
-- The recorded digest selects the valid slot; the other may be staged.
local function backupPaths(d)
    return d.."/backup-main.txt", d.."/backup-main-alt.txt"
end
local function findBackup(d,expected)
    if not validhash(expected) then return nil end
    local a,b=backupPaths(d)
    for _,path in ipairs({a,b}) do
        if mode(path)=="file" then
            local ok,bytes=pcall(read,path,MAX)
            if ok and hash(bytes)==expected then return path,bytes end
        end
    end
end
local function stageBackup(d,st,bytes,repair)
    local expected=hash(bytes)
    local a,b=backupPaths(d)
    local current=findBackup(d,st.backup)
    assert(current or st.backup=="-" or repair==true,"Backup divergente; restaure a base V1.1")
    -- If the referenced slot already contains these bytes, no write needed.
    if current and st.backup==expected then return expected end
    local path=current==a and b or a
    -- No valid reference exists during explicit base repair. Prefer the
    -- alternate slot, preserving the old legacy file for inspection.
    if not current and st.backup~="-" then path=b end
    put(path,bytes)
    assert(hash(read(path,MAX))==expected,"Backup invalido")
    return expected
end
local function ready(d)
    local st=loadState(d)
    assert(st.pending=="-","Instalacao anterior incompleta; restaure o backup primeiro")
    assert(hash(read(TARGET,MAX))==st.active,"Arquivo atual nao corresponde ao estado; use recuperacao")
    assert(st.backup=="-" or findBackup(d,st.backup),"Backup divergente; restaure a base V1.1")
    return st
end
local function authenticate(msg,sig,st)
    assert(#sig==384,"Assinatura de tamanho incorreto")
    local ok=cryptoTest(msg,sig,"")
    assert(ok==1,"Assinatura nao autorizada")
    return parseManifest(msg,os.time(),st)
end
local function verifyPayload(payload,m)
    assert(#payload==m.size and hash(payload)==m.sha,"Pacote incompleto ou adulterado")
    assert(payload:byte(1)~=27,"Bytecode proibido")
    local chunk,err=(loadstring or load)(payload,"@KSD-OTA-release")
    assert(chunk,"Sintaxe Lua invalida: "..tostring(err))
end
local function prepare()
    local d=directory(); local st=ready(d)
    local msg=assert(download("ksd-manifest.txt",2048))
    local sig=assert(download("ksd-manifest.sig",384))
    local m=authenticate(msg,sig,st)
    local payload=assert(download("ksd-main.lua",m.size))
    verifyPayload(payload,m)
    -- All incoming bytes have passed the signed release policy and syntax check.
    put(d.."/manifest.txt",msg,true); put(d.."/manifest.sig",sig,true); put(d.."/payload.txt",payload,true)
    return "OK|"..m.seq.."|"..m.version.."|"..hash(msg)
end
local function install(expected)
    local d=directory(); local st=ready(d)
    local msg=read(d.."/manifest.txt",2048)
    assert(hash(msg)==expected,"Manifesto mudou depois da confirmacao")
    local m=authenticate(msg,read(d.."/manifest.sig",384),st)
    local payload=read(d.."/payload.txt",MAX); verifyPayload(payload,m)
    local original=read(TARGET,MAX); assert(hash(original)==st.active,"Base mudou")
    baselineBytes()
    assert(stageBackup(d,st,original,false)==st.active,"Backup invalido")
    -- Reserve sequence first. Recovery never lowers it, even on partial failure.
    st.highest=m.seq; st.backup=st.active; st.pending=m.sha
    saveState(d,st)
    assert(read(TARGET,MAX)==original,"Base mudou antes da instalacao")
    put(TARGET,payload)
    assert(hash(read(TARGET,MAX))==m.sha,"Verificacao final falhou")
    st.active=m.sha; st.pending="-"; saveState(d,st)
end
local function recover(base)
    local d=directory(); local st=loadState(d)
    local b
    if base then
        b=baselineBytes()
        if st.backup~="-" and not findBackup(d,st.backup) then
            st.backup=stageBackup(d,st,b,true)
        end
    else
        assert(validhash(st.backup),"Nenhum backup anterior registrado")
        local path
        path,b=findBackup(d,st.backup)
        assert(path and b,"Backup alterado; use a base V1.1")
    end
    -- Keep highest and backup reference. No network and no downloaded execution.
    st.pending=hash(b); saveState(d,st)
    put(TARGET,b)
    st.active=hash(b); st.pending="-"; saveState(d,st)
end
local function info(t) UIManager:show(InfoMessage:new{text=t}) end
local function errtext(e) return tostring(e):gsub("[%c]"," "):sub(1,230) end
local function call(fn,success)
    local ok,e=pcall(fn); info(ok and success or ("Bloqueado: "..errtext(e)))
end
local Service={}
-- Session-only state: one operation or dialog at a time. A write attempt
-- requires a full restart even if it fails, since disk state may be pending.
local phase="idle"
local generation=0
local function begin(nextphase)
    if phase~="idle" then info("OTA ocupado ou reinicio necessario."); return nil end
    generation=generation+1; phase=nextphase; return generation
end
local function matches(token,expected)
    return token==generation and phase==expected
end
local function reset(token,expected)
    if matches(token,expected) then generation=generation+1; phase="idle"; return true end
    return false
end
local function confirm(token,text,action,fn,success)
    UIManager:show(ConfirmBox:new{text=text,ok_text=action,cancel_text="Cancelar",
        dismissable=false,flush_events_on_show=true,
        cancel_callback=function() reset(token,"confirm") end,
        ok_callback=function()
            if not matches(token,"confirm") then return end
            phase="restart"; generation=generation+1
            local ok,e=pcall(withOperation,fn)
            info(ok and success or ("Bloqueado: "..errtext(e)..". Reinicie e verifique estado."))
        end})
end
function Service.setup()
    local t=begin("confirm"); if not t then return end
    reset(t,"confirm"); info("Servico migrado: ativacao inicial bloqueada. Estado OTA preservado.")
end
function Service.status()
    if phase~="idle" and phase~="restart" then info("OTA ocupado."); return end
    local ok,t=pcall(withOperation,function()
        local d=directory(); local st=loadState(d)
        local current=mode(TARGET)=="file" and hash(read(TARGET,MAX)) or "-"
        local good=st.backup~="-" and findBackup(d,st.backup)~=nil
        return "KSD OTA — estado\nSequencia maxima: "..st.highest.."\nArquivo atual: "..(current==st.active and "OK" or "divergente").."\nInstalacao: "..(st.pending=="-" and "sem pendencia" or "incompleta").."\nBackup anterior: "..(good and "OK" or "nao confirmado").."\nBase V1.1: "..(hash(baselineBytes())==BASE_HASH and "OK" or "invalida").."\nSessao: "..(phase=="restart" and "reinicio necessario" or "pronta")
    end)
    info(ok and t or errtext(t))
end
local function requestRestore(base)
    local t=begin("confirm"); if not t then return end
    confirm(t,(base and "Restaurar base V1.1?" or "Restaurar backup anterior?").." A sequencia nao sera reduzida. Reinicie depois.","Restaurar",function()recover(base)end,"Restauracao concluida no disco. Reinicie o KOReader.")
end
function Service.restore() requestRestore(false) end
function Service.baseline() requestRestore(true) end
local function seamlessPrepare(localSource)
    local d=directory(); local st=ready(d)
    local function fetch(name,limit)
        if not localSource then return download(name,limit) end
        assert(name=="ksd-manifest.txt" or name=="ksd-manifest.sig" or name=="ksd-main.lua","nome invalido")
        local inbox="/mnt/us/ksd-inbox"
        assert(mode("/mnt")=="directory" and mode("/mnt/us")=="directory" and mode(inbox)=="directory","Pasta de recebimento invalida")
        return read(inbox.."/"..name,limit)
    end
    local msg=assert(fetch("ksd-manifest.txt",2048))
    local sig=assert(fetch("ksd-manifest.sig",384))
    local policy=dofile(ROOT.."/plugins/ksd_ota_validacao.koplugin/release_query.lua")
    local r=policy.inspect{
        held=activeLock.held,
        snapshot=function() local x=ready(d); x.size=#read(TARGET,MAX); return x end,
        download=function(n) if n=="ksd-manifest.txt" then return msg elseif n=="ksd-manifest.sig" then return sig end end,
        verify=function(m,s) return #s==384 and cryptoTest(m,s,"")==1 end,
        now=os.time,authenticate=authenticate,
    }
    if r.status=="current" then return "CURRENT|"..r.sequence.."|"..r.version end
    local m=authenticate(msg,sig,st)
    local payload=assert(fetch("ksd-main.lua",m.size))
    verifyPayload(payload,m)
    -- All incoming bytes have passed the signed release policy and syntax check.
    put(d.."/manifest.txt",msg,true); put(d.."/manifest.sig",sig,true); put(d.."/payload.txt",payload,true)
    return "READY|"..m.seq.."|"..m.version.."|"..hash(msg).."|"..m.sha.."|"..m.base
end
local function seamlessCommitted(r)
    local d=directory(); local st=ready(d)
    assert(st.highest==r.sequence and st.active==r.payload and st.backup==r.base and findBackup(d,r.base),"Estado final ou backup divergente")
    baselineBytes()
    local msg=read(d.."/manifest.txt",2048); local sig=read(d.."/manifest.sig",384)
    assert(hash(msg)==r.manifest and #sig==384 and cryptoTest(msg,sig,"")==1,"Manifesto final invalido")
    -- Already committed: verify original policy against its prior base, without reapplying expiration after installation.
    local seq,version,expiry,size,sha,basehash=msg:match("^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$")
    assert(tonumber(seq)==r.sequence and version==r.version and sha==r.payload and basehash==r.base and tonumber(size)==#read(TARGET,MAX),"Manifesto final divergente")
    return true
end
local seamless
local localQuery=false
local function seamlessAdapter()
    if not seamless then
        seamless=dofile(ROOT.."/plugins/ksd_ota_validacao.koplugin/seamless.lua").new{
            prepare=function()return withOperation(function() return seamlessPrepare(localQuery) end)end,
            install=function(r)return withOperation(function()install(r.manifest); return true end)end,
            verify=function(r)return withOperation(function()return seamlessCommitted(r)end)end,
            phase=function(v)phase=v;generation=generation+1 end,
            idle=function()return phase=="idle" end,
        }
    end
    return seamless
end
local function checkSource(useLocal)
    if phase~="idle" then info("OTA ocupado ou reinicio necessario.");return end
    localQuery=useLocal==true
    local ok,e=pcall(function()seamlessAdapter().check()end)
    if not ok then info("KSD: interface indisponivel: "..errtext(e)) end
end
function Service.check() checkSource(false) end
function Service.checkLocal() checkSource(true) end
function Service.attachHost(host)
    local ok,e=pcall(function()seamlessAdapter().attach(host)end)
    if not ok then info("KSD: retorno indisponivel: "..errtext(e))end
end
-- Read-only evidence for the transition review; never loads another service.
function Service.inspectStartup()
    assert(phase=="idle","OTA session not idle")
    local d=directory()
    local st=ready(d)
    assert(validhash(st.backup) and findBackup(d,st.backup),"backup not verified")
    assert(hash(baselineBytes())==BASE_HASH,"baseline invalid")
    return {component="KSD-OTA-141-NATIVE-V1",highest=st.highest,
        active=st.active,backup=st.backup,pending=st.pending,
        service=hash(read("/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/service.lua",MAX))}
end
package.loaded.ksd_ota_service_v1=Service
return Service
]====]
                assert(hash(bytes)=="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327","Correção divergente")
                local oldsha="a5d17ba82adf079692ca74a51d8af544fbf59d97eb5803f1399273898835ea78"
                if hash(original)=="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327" then return "Correção OTA já gravada. Reinicie o KOReader caso ainda não o tenha feito." end
                assert(hash(original)==oldsha and info.service==oldsha,"Versão do serviço diferente da revisada; nenhuma substituição")
                local compiled,err=(loadstring or load)(bytes,"@KSD-OTA-recovery-1103")
                assert(compiled,"Sintaxe inválida: "..tostring(err))
                local backup=state.."/service-before-recovery-1103.lua"
                local saved=readFile(backup,1048576,true)
                if saved then assert(hash(saved)==oldsha,"Backup do serviço divergente")
                else NativePut.put(backup,original,lfs,lock.held,true) end
                assert(hash(readFile(backup,1048576))==oldsha and readFile(path,1048576)==original,"Base ou backup alterado")
                NativePut.put(path,bytes,lfs,lock.held,true)
                assert(hash(readFile(path,1048576))=="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327","Verificação final da correção falhou")
                return "Correção OTA gravada e backup preservado. Reinicie o KOReader antes da próxima consulta."
            elseif action=="ota2" then
                local folder=root.."/plugins/ksd_ota_validacao.koplugin"
                safeDir(folder)
                -- Only a known, fully initialized updater on a verified active installation.
                assert(info.highest>=52 and info.pending=="-", "Instalação OTA não finalizada")
                local marker,_,markerErr=lfs.symlinkattributes("/tmp/ksd-seamless-production-v1","mode")
                assert(not marker and markerErr==2,"Retorno OTA pendente; nenhuma substituição")
                local launcher,_,launcherErr=lfs.symlinkattributes(root.."/ota/koreader.updated.tar","mode")
                safeDir(root.."/ota")
                assert(not launcher and launcherErr==2,"Atualização do KOReader pendente")
                local size=Screen:getSize()
                assert(size.w>size.h and not Device.screen_saver_mode and type(UIManager.restartKOReader)=="function","Sessão não preparada")
                local expected={
                    ["clock_guard.lua"]="1ae7dbd1ade25ccb8538d7c7a72bf701ecf77a82a0291880306a3d13e0b78e4f",
                    ["main.lua"]="3197aba189982a2cdd3a11146344773f2d885cdaffaa11554774113797fa4e03",
                    ["probe_backend.lua"]="8492d4e7bba7951d17dfaea342ee1906cd4345b0b536b7a094bd9d263376c2dd",
                    ["probe_launcher.lua"]="1ae81bb643e24d8b20b4487360aef59094c94097449545d4db30dc522f4007d5",
                    ["probe_renderer.lua"]="e65ec21a7f2ca7126a51c9132b64fe9f1232cd133b4cdf2cef0901a4182a6aba",
                    ["probe_screen.lua"]="88675e5af247263b6b92fd262b08234eb5fe0f183b5348dcc9e7a51c57696024",
                    ["record.lua"]="fd5cc5e187d8772fd93e6b75751b4f1e7d2eefdf3d65ea4eb2ea762c670ded27",
                    ["release_query.lua"]="d1fffe0df0c5905df1f54199f1f5e251e7f98b1b8cf4db292884ab6625015e68",
                    ["seamless.lua"]="7c8976a3f06262149f776861c13ae8b6e72582f59441af8925027400a848682d",
                    ["session_identity.lua"]="48928477664c741be51e970283d6d8ee30a180be8cadcc328d36b34a99804705",
                    ["worker.lua"]="72b8599ab6f64bc1a48128e76a059e597a3d84bdbc47b32dd126a528f7042dcb",
                }
                for name,expectedHash in pairs(expected) do
                    assert(hash(readFile(folder.."/"..name,131072))==expectedHash,"Componente OTA não reconhecido: "..name)
                end
                local path=folder.."/service.lua"
                local original=readFile(path,131072)
                local originalHash=hash(original)
                local revised=[=====[-- KSD OTA 5: manual signed updates, independent local recovery.
if package.loaded.ksd_ota_service_v1 then return package.loaded.ksd_ota_service_v1 end
local UIManager=require("ui/uimanager")
local InfoMessage=require("ui/widget/infomessage")
local ConfirmBox=require("ui/widget/confirmbox")
local util=require("ffi/util")
local lfs=require("libs/libkoreader-lfs")
local DataStorage=require("datastorage")
local NativeLock=(function()
-- Experimental Linux cooperative lock. Supports ARM32 and x86_64 ABI.
-- Requires a pre-provisioned persistent regular file in a trusted directory.
-- Never creates, truncates, renames, unlinks or writes the file. Not a proof
-- of exclusion of non-cooperative legacy processes.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local nofollow=({arm=32768,x64=131072})[ffi.arch]
assert(nofollow,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int close(int fd);
int flock(int fd,int operation);
int fcntl(int fd,int cmd,...);
]]
local C=ffi.C
local M={}
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode=="file" and b.mode=="file" and
        type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0 and
        a.dev==b.dev and a.ino==b.ino and a.nlink==1 and b.nlink==1
end
function M.new(path,lfs)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+") do assert(part~="." and part~="..","bad path") end
    local function lookup()
        local parent=assert(path:match("^(.*)/[^/]+$"))
        local current=""
        for part in parent:gmatch("[^/]+") do
            current=current.."/"..part
            assert(lfs.symlinkattributes(current,"mode")=="directory","unsafe ancestor")
        end
        local a=lfs.symlinkattributes(path)
        assert(same(a,a),"unsafe lock file")
        return a
    end
    local function fdIdentity(fd)
        return lfs.attributes("/proc/self/fd/"..tonumber(fd))
    end
    local initial=lookup()
    local live
    local function held()
        if not live then return false end
        local ok,value=pcall(function()
            return same(initial,lookup()) and same(initial,fdIdentity(live)) and C.fcntl(live,1)==1
        end)
        return ok and value==true
    end
    local function acquire()
        assert(not live,"lock already held")
        assert(same(initial,lookup()),"lock inode changed")
        -- O_RDWR | O_NOFOLLOW | O_CLOEXEC. No O_CREAT and no O_TRUNC.
        local fd=C.open(path,2+nofollow+524288)
        if fd<0 then return false,"open failed" end
        local ok,err=pcall(function()
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"file identity changed")
            assert(C.fcntl(fd,1)==1,"close-on-exec missing")
            assert(C.flock(fd,2+4)==0,"lock unavailable") -- LOCK_EX|LOCK_NB
            assert(same(initial,fdIdentity(fd)) and same(initial,lookup()),"lock inode changed")
        end)
        if not ok then
            assert(C.close(fd)==0,"close failed after rejection")
            return false,tostring(err)
        end
        live=fd
        return true
    end
    local function release()
        assert(live~=nil,"no lock held")
        local fd=live;live=nil
        assert(C.close(fd)==0,"close failed")
    end
    return {
        acquire=acquire,held=held,release=release,
        withLock=function(fn)
            assert(acquire(),"cannot acquire exclusive cooperative lock")
            local ok,res=pcall(fn)
            local intact=held()
            release()
            assert(intact,"lock identity lost")
            if not ok then error(res,0)end
            return res
        end,
    }
end
return M
end)()
local NativePut=(function()
-- Experimental Linux file replacement; not an installed OTA adapter.
-- Caller supplies a trusted, canonical directory and a live cooperative lock.
-- Only callers handling authenticated, disposable staging may quarantine an
-- abandoned native temp. Never touch legacy .ksd-tmp files or pending state.
-- Failure after rename means uncertain durability, not rollback.
local ffi=require("ffi")
assert(ffi.os=="Linux","unsupported OS")
local flags=({arm={dir=16384,nofollow=32768},x64={dir=65536,nofollow=131072}})[ffi.arch]
assert(flags,"unsupported architecture")
ffi.cdef[[
int open(const char *pathname,int flags,...);
int openat(int dirfd,const char *pathname,int flags,...);
int close(int fd);
int fsync(int fd);
long read(int fd,void *buf,size_t count);
long write(int fd,const void *buf,size_t count);
int renameat(int olddirfd,const char *oldpath,int newdirfd,const char *newpath);
]]
local C=ffi.C
local CLOEXEC=524288
local MAX=1048576
local M={}
local function canonical(path)
    assert(type(path)=="string" and path:sub(1,1)=="/" and path:sub(-1)~="/" and not path:find("//",1,true) and not path:find("%c"),"bad path")
    for part in path:gmatch("[^/]+")do assert(part~="." and part~="..","bad path")end
end
local function same(a,b)
    return type(a)=="table" and type(b)=="table" and a.mode==b.mode
        and type(a.dev)=="number" and type(a.ino)=="number" and a.ino>0
        and a.dev==b.dev and a.ino==b.ino
end
local function regular(a)
    return type(a)=="table" and a.mode=="file" and a.nlink==1 and same(a,a)
end
function M.put(path,data,lfs,held,quarantine)
    canonical(path)
    assert(type(data)=="string" and #data>0 and #data<=MAX,"invalid bytes")
    assert(type(held)=="function","lock required")
    local dir,name=path:match("^(.*)/([^/]+)$")
    assert(dir and #dir>0 and #name<=180 and name:match("^[A-Za-z0-9_.%-]+$"),"bad leaf")
    local tmp=name..".ksd-141-tmp"
    local function guard()
        assert(held()==true,"lock lost")
    end
    local function ancestors()
        local prefix=""
        for part in dir:gmatch("[^/]+")do
            prefix=prefix.."/"..part
            assert(lfs.symlinkattributes(prefix,"mode")=="directory","unsafe ancestor")
        end
        return assert(lfs.symlinkattributes(dir))
    end
    guard()
    local priorDir=ancestors()
    local d=C.open(dir,flags.dir+flags.nofollow+CLOEXEC)
    assert(d>=0,"directory open failed")
    local t
    local function closeTemp()
        if t~=nil then local fd=t;t=nil;assert(C.close(fd)==0,"temporary close failed")end
    end
    local prefix="/proc/self/fd/"..tonumber(d)
    local function stat(leaf)
        local a,err,errno=lfs.symlinkattributes(prefix.."/"..leaf)
        if not a then assert(errno==2,"path unavailable: "..tostring(err));return nil end
        assert(regular(a),"unsafe file")
        return a
    end
    local function directoryStillSame()
        guard()
        assert(same(priorDir,ancestors()) and same(priorDir,lfs.attributes(prefix)),"directory changed")
    end
    local function readExact(leaf,expected)
        local fd=C.openat(d,leaf,flags.nofollow+CLOEXEC)
        assert(fd>=0,"readback open failed")
        local ok,err=pcall(function()
            local a=lfs.attributes("/proc/self/fd/"..tonumber(fd))
            assert(regular(a) and same(a,stat(leaf)),"readback identity mismatch")
            local chunks,n={},0
            local buf=ffi.new("uint8_t[8192]")
            while true do
                local r=tonumber(C.read(fd,buf,math.min(8192,#expected+1-n)))
                assert(r>=0,"readback failed")
                if r==0 then break end
                n=n+r
                assert(n<=#expected,"readback too long")
                chunks[#chunks+1]=ffi.string(buf,r)
            end
            assert(table.concat(chunks)==expected,"readback mismatch")
        end)
        assert(C.close(fd)==0,"readback close failed")
        if not ok then error(err,0)end
    end
    local ok,err=pcall(function()
        directoryStillSame()
        local before=stat(name)
        local stale=stat(tmp)
        if stale then
            assert(quarantine==true,"interrupted temporary exists; stop")
            -- Preserve evidence; never overwrite a recovery file. The persistent
            -- operation lock is held before any mutation and through fsync.
            local archive
            for i=1,16 do
                local candidate=tmp..".recovery-"..i
                if stat(candidate)==nil then archive=candidate;break end
            end
            assert(archive,"temporary recovery slots exhausted")
            assert(C.fsync(d)==0,"directory fsync unsupported")
            directoryStillSame()
            assert(same(stale,stat(tmp)) and stat(archive)==nil,"temporary changed")
            assert(C.renameat(d,tmp,d,archive)==0,"temporary quarantine failed")
            assert(C.fsync(d)==0,"temporary quarantine durability uncertain")
            directoryStillSame()
            assert(stat(tmp)==nil and same(stale,stat(archive)),"temporary quarantine identity mismatch")
        end
        -- Check directory fsync support before creating or replacing anything.
        assert(C.fsync(d)==0,"directory fsync unsupported")
        directoryStillSame()
        -- O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC.
        t=C.openat(d,tmp,1+64+128+flags.nofollow+CLOEXEC,ffi.new("int",384))
        if t<0 then t=nil;error("temporary create failed")end
        local created=lfs.attributes("/proc/self/fd/"..tonumber(t))
        assert(regular(created) and same(created,stat(tmp)),"temporary identity mismatch")
        local offset=0
        local ptr=ffi.cast("const uint8_t *",data)
        while offset<#data do
            guard()
            local n=tonumber(C.write(t,ptr+offset,#data-offset))
            assert(n>0 and n<=#data-offset,"write failed")
            offset=offset+n
        end
        assert(C.fsync(t)==0,"file fsync failed")
        closeTemp()
        readExact(tmp,data)
        directoryStillSame()
        local current=stat(name)
        assert((before==nil and current==nil) or same(before,current),"destination changed")
        assert(same(created,stat(tmp)),"temporary changed")
        -- Persist temporary directory entry before committing replacement.
        assert(C.fsync(d)==0,"temporary directory fsync failed")
        directoryStillSame()
        assert(C.renameat(d,tmp,d,name)==0,"rename failed")
        -- On failure here never pretend that the old destination still exists.
        assert(C.fsync(d)==0,"replacement durability uncertain")
        directoryStillSame()
        assert(same(created,stat(name)) and stat(tmp)==nil,"replacement identity mismatch")
        readExact(name,data)
    end)
    local closed,closeErr=pcall(closeTemp)
    local dirClosed=C.close(d)==0
    assert(closed and dirClosed,closeErr or "directory close failed")
    if not ok then error(err,0)end
    return true
end
return M
end)()
local function unhex(s)
    return (s:gsub("%x%x",function(b) return string.char(tonumber(b,16)) end))
end
-- Production public key supplied by the owner, embedded locally, never fetched.
local pub=unhex("308201a2300d06092a864886f70d01010105000382018f003082018a0282018100a41352c86fef00048ad05b129afae719c0347dd39ab5d841a95f33895bb8c3b4f45fbc330058498a8cd55cffb85189a5f8905319f684de67f91f9579e68622bded4c81b1f77f47966fc1f5bdcb6a52a9ca99a6ca66d9eda9d9a22c85dd60bc028abd43042868c1172042fa3607a81136208a40ad7ba76bc27a4f51604d152c0056267d131e8ca1d5261f9028b4754724a081ed12e36678ac5e24559dcbfb06972d53397500a41083d72e37c0bc9211c59c2c1f6143cb7a6cb414f5ba81c416cd295ab97c3398357cf81cf41d3183e3752ee9086f7cbd393506cd13bb2c37131897ea6206f52136d2df7f40e4a14ef45219ba75ea19c70c0a6274fb4b3adc573f82bfe84cdf8a16d499748b6c92d7693defefcaa3329495f16591438edcd1a669a1f417a190085badf21d42ee811fe805603ee9e157ed48251b5cd1c62991a3f4f17fcb8629c94bc85aa47f66db2eddd79f13b8e591b2bb8e9c2184dfaad857f63219c88b763ebd943b66972e17cb45d45ca635b5aaea3b4e7ffc2023c22f8f110203010001")
local base="https://raw.githubusercontent.com/cleitonguedes88-wq/kindle-smart-display/main/"
local function cryptoTest(msg,sig,payload)
    local ffi=require("ffi")
    require("ffi/crypto")
    ffi.cdef[[
        struct evp_pkey_st;
        struct evp_md_ctx_st;
        struct evp_pkey_ctx_st;
        struct evp_md_st;
        struct engine_st;
        struct evp_pkey_st *d2i_PUBKEY(struct evp_pkey_st **a, const unsigned char **pp, long length);
        void EVP_PKEY_free(struct evp_pkey_st *pkey);
        struct evp_md_ctx_st *EVP_MD_CTX_new(void);
        void EVP_MD_CTX_free(struct evp_md_ctx_st *ctx);
        const struct evp_md_st *EVP_sha256(void);
        int EVP_DigestVerifyInit(struct evp_md_ctx_st *ctx, struct evp_pkey_ctx_st **pctx, const struct evp_md_st *type, struct engine_st *e, struct evp_pkey_st *pkey);
        int EVP_DigestUpdate(struct evp_md_ctx_st *ctx, const void *d, size_t cnt);
        unsigned char *SHA256(const unsigned char *d, size_t n, unsigned char *md);
        int EVP_DigestVerifyFinal(struct evp_md_ctx_st *ctx, const unsigned char *sig, size_t siglen);
    ]]
    local c=ffi.loadlib("crypto","57")
    local buf=ffi.new("unsigned char[?]",#pub)
    ffi.copy(buf,pub,#pub)
    local pp=ffi.new("const unsigned char *[1]")
    pp[0]=ffi.cast("const unsigned char *",buf)
    local key=c.d2i_PUBKEY(nil,pp,#pub)
    assert(key~=nil,"chave publica nao carregada")
    ffi.gc(key,c.EVP_PKEY_free)
    local function verify(data,signature)
        local ctx=c.EVP_MD_CTX_new()
        assert(ctx~=nil,"contexto indisponivel")
        ffi.gc(ctx,c.EVP_MD_CTX_free)
        assert(c.EVP_DigestVerifyInit(ctx,nil,c.EVP_sha256(),nil,key)==1,"init")
        assert(c.EVP_DigestUpdate(ctx,data,#data)==1,"update")
        return tonumber(c.EVP_DigestVerifyFinal(ctx,ffi.cast("const unsigned char *",signature),#signature))
    end
    local function sha256(data)
        local digest=ffi.new("unsigned char[32]")
        assert(c.SHA256(ffi.cast("const unsigned char *",data),#data,digest)~=nil,"SHA256")
        local hex={}
        for i=0,31 do hex[#hex+1]=string.format("%02x",tonumber(digest[i])) end
        return table.concat(hex)
    end
    if not msg then return sha256(payload) end
    return verify(msg,sig),sha256(payload)
end
-- Only these exact HTTPS endpoints are allowed. No redirects, no credentials,
-- no curl config, no proxy, no certificate bypass. Bounded reads even on old curl.
local function download(name,limit)
    assert(name=="ksd-manifest.txt" or name=="ksd-manifest.sig" or name=="ksd-main.lua","nome invalido")
    local cmd="curl -q --noproxy '*' --proto '=https' --tlsv1.2 --connect-timeout 8 --max-time 20 --max-filesize "..limit.." --fail --silent --show-error --output - --write-out '\nKSD_HTTP:%{http_code}\n' '"..base..name.."' 2>/dev/null; printf 'KSD_EXIT:%s\\n' $?"
    local f=io.popen(cmd,"r")
    if not f then return nil,"curl indisponivel" end
    local data=f:read(limit+101) or ""
    f:close()
    if #data>limit+100 then return nil,"limite de tamanho excedido" end
    local body,http,status=data:match("^(.*)\nKSD_HTTP:(%d%d%d)\nKSD_EXIT:(%d+)\n$")
    if not body then return nil,"resposta incompleta" end
    if status~="0" or http~="200" then return nil,"HTTP "..http.." / curl "..status end
    if #body==0 or #body>limit then return nil,"tamanho invalido" end
    return body
end


local BASE_HASH="ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
local TARGET_DIR="/mnt/us/koreader/plugins/digitalclock.koplugin"
local TARGET=TARGET_DIR.."/main.lua"
local BASELINE="/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/baseline.txt"
local MAX=1024*1024
local MIN_TIME=1797033600
local function mode(p) return lfs.symlinkattributes(p,"mode") end
local function hash(s) return cryptoTest(nil,nil,s) end
local function read(p,limit)
    assert(mode(p)=="file","Arquivo ausente/invalido: "..p)
    local f=assert(io.open(p,"rb")); local s=f:read(limit+1) or ""; local ok=f:close()
    assert(ok and #s>0 and #s<=limit,"Leitura invalida")
    return s
end
-- All migrated operations share the same persistent lock; no fork under lock.
local ROOT="/mnt/us/koreader"
local activeLock
local function directory(create)
    assert(not create,"Ativacao inicial nao permitida neste servico migrado")
    local settings=DataStorage:getSettingsDir()
    if settings=="./settings" then
        assert(lfs.currentdir()==ROOT,"Diretorio KOReader invalido")
        settings=ROOT.."/settings"
    end
    assert(settings==ROOT.."/settings" and DataStorage:getFullDataDir()==ROOT,"Diretorio settings invalido")
    local d=settings.."/ksd-ota-release-v1"
    for _,p in ipairs({"/mnt","/mnt/us",ROOT,ROOT.."/plugins",TARGET_DIR,ROOT.."/plugins/ksd_ota_validacao.koplugin",settings,d}) do
        assert(mode(p)=="directory","Pasta invalida: "..p)
    end
    return d
end
local function withOperation(fn)
    assert(not activeLock,"Operacao OTA aninhada")
    local lock=NativeLock.new(directory().."/transition-141.lock",lfs)
    return lock.withLock(function()
        activeLock=lock
        local ok,r=pcall(fn)
        activeLock=nil
        if not ok then error(r,0) end
        return r
    end)
end
local function put(p,s,staging)
    assert(activeLock and activeLock.held(),"Gravacao sem bloqueio")
    local a,_,errno=lfs.symlinkattributes(p..".ksd-tmp")
    assert(not a and errno==2,"Temporario legado presente ou indeterminado; bloqueado")
    if staging then
        local d=directory()
        assert(p==d.."/manifest.txt" or p==d.."/manifest.sig" or p==d.."/payload.txt","recovery only for OTA staging")
    end
    return NativePut.put(p,s,lfs,activeLock.held,staging==true)
end
local function validhash(s) return type(s)=="string" and #s==64 and not s:find("[^0-9a-f]") end
local function seqnum(s)
    assert(type(s)=="string" and #s<=9 and s:match("^[1-9]%d*$"),"Sequencia invalida")
    local n=tonumber(s); assert(n and n<=999999999,"Sequencia invalida"); return n
end
local function decodeState(raw)
    local seq,active,backup,pending=raw:match("^KSD%-STATE%-V1\nhighest=(%d+)\nactive=([0-9a-f]+)\nbackup=([0-9a-f%-]+)\npending=([0-9a-f%-]+)\n$")
    assert(seq and validhash(active) and (backup=="-" or validhash(backup)) and (pending=="-" or validhash(pending)),"Estado local invalido; nao reinstale por cima")
    local n=seqnum(seq); assert(n>=3,"Estado local invalido")
    return {highest=n,active=active,backup=backup,pending=pending}
end
local function loadState(d)
    assert(read(d.."/activated.txt",64)=="KSD-OTA-ACTIVATED-V1\n","Marcador de ativacao invalido")
    return decodeState(read(d.."/state.txt",512))
end
local function saveState(d,s)
    local raw=string.format("KSD-STATE-V1\nhighest=%d\nactive=%s\nbackup=%s\npending=%s\n",s.highest,s.active,s.backup,s.pending)
    decodeState(raw); put(d.."/state.txt",raw)
end
local function baselineBytes()
    local b=read(BASELINE,MAX); assert(hash(b)==BASE_HASH,"Base de recuperacao alterada"); return b
end
local function activate()
    error("Servico migrado: ativacao inicial bloqueada; preserve o estado OTA existente",0)
end
local function parseManifest(msg,now,st)
    local seq,version,expiry,size,sha,basehash=msg:match("^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$")
    assert(seq and #version<=24 and validhash(sha) and validhash(basehash),"Manifesto fora do formato autorizado")
    local n=seqnum(seq)
    assert(n>st.highest,"Versao antiga/igual ou ja reservada")
    assert(#expiry<=10 and #size<=7,"Campos numericos invalidos")
    local exp,bytes=tonumber(expiry),tonumber(size)
    assert(now>=MIN_TIME and exp>now and exp-now<=45*86400,"Data invalida ou manifesto expirado/longa validade")
    assert(bytes>0 and bytes<=MAX,"Tamanho fora do limite")
    assert(basehash==st.active,"Atualizacao nao corresponde a base instalada")
    assert(sha~=st.active,"Pacote igual ao instalado")
    return {seq=n,version=version,expiry=exp,size=bytes,sha=sha,base=basehash}
end
-- Two backup slots, preserving the legacy path and V1 state format.
-- The recorded digest selects the valid slot; the other may be staged.
local function backupPaths(d)
    return d.."/backup-main.txt", d.."/backup-main-alt.txt"
end
local function findBackup(d,expected)
    if not validhash(expected) then return nil end
    local a,b=backupPaths(d)
    for _,path in ipairs({a,b}) do
        if mode(path)=="file" then
            local ok,bytes=pcall(read,path,MAX)
            if ok and hash(bytes)==expected then return path,bytes end
        end
    end
end
local function stageBackup(d,st,bytes,repair)
    local expected=hash(bytes)
    local a,b=backupPaths(d)
    local current=findBackup(d,st.backup)
    assert(current or st.backup=="-" or repair==true,"Backup divergente; restaure a base V1.1")
    -- If the referenced slot already contains these bytes, no write needed.
    if current and st.backup==expected then return expected end
    local path=current==a and b or a
    -- No valid reference exists during explicit base repair. Prefer the
    -- alternate slot, preserving the old legacy file for inspection.
    if not current and st.backup~="-" then path=b end
    put(path,bytes)
    assert(hash(read(path,MAX))==expected,"Backup invalido")
    return expected
end
local function ready(d)
    local st=loadState(d)
    assert(st.pending=="-","Instalacao anterior incompleta; restaure o backup primeiro")
    assert(hash(read(TARGET,MAX))==st.active,"Arquivo atual nao corresponde ao estado; use recuperacao")
    assert(st.backup=="-" or findBackup(d,st.backup),"Backup divergente; restaure a base V1.1")
    return st
end
local function authenticate(msg,sig,st)
    assert(#sig==384,"Assinatura de tamanho incorreto")
    local ok=cryptoTest(msg,sig,"")
    assert(ok==1,"Assinatura nao autorizada")
    return parseManifest(msg,os.time(),st)
end
local function verifyPayload(payload,m)
    assert(#payload==m.size and hash(payload)==m.sha,"Pacote incompleto ou adulterado")
    assert(payload:byte(1)~=27,"Bytecode proibido")
    local chunk,err=(loadstring or load)(payload,"@KSD-OTA-release")
    assert(chunk,"Sintaxe Lua invalida: "..tostring(err))
end
local function prepare()
    local d=directory(); local st=ready(d)
    local msg=assert(download("ksd-manifest.txt",2048))
    local sig=assert(download("ksd-manifest.sig",384))
    local m=authenticate(msg,sig,st)
    local payload=assert(download("ksd-main.lua",m.size))
    verifyPayload(payload,m)
    -- All incoming bytes have passed the signed release policy and syntax check.
    put(d.."/manifest.txt",msg,true); put(d.."/manifest.sig",sig,true); put(d.."/payload.txt",payload,true)
    return "OK|"..m.seq.."|"..m.version.."|"..hash(msg)
end
local function install(expected)
    local d=directory(); local st=ready(d)
    local msg=read(d.."/manifest.txt",2048)
    assert(hash(msg)==expected,"Manifesto mudou depois da confirmacao")
    local m=authenticate(msg,read(d.."/manifest.sig",384),st)
    local payload=read(d.."/payload.txt",MAX); verifyPayload(payload,m)
    local original=read(TARGET,MAX); assert(hash(original)==st.active,"Base mudou")
    baselineBytes()
    assert(stageBackup(d,st,original,false)==st.active,"Backup invalido")
    -- Reserve sequence first. Recovery never lowers it, even on partial failure.
    st.highest=m.seq; st.backup=st.active; st.pending=m.sha
    saveState(d,st)
    assert(read(TARGET,MAX)==original,"Base mudou antes da instalacao")
    put(TARGET,payload)
    assert(hash(read(TARGET,MAX))==m.sha,"Verificacao final falhou")
    st.active=m.sha; st.pending="-"; saveState(d,st)
end
local function recover(base)
    local d=directory(); local st=loadState(d)
    local b
    if base then
        b=baselineBytes()
        if st.backup~="-" and not findBackup(d,st.backup) then
            st.backup=stageBackup(d,st,b,true)
        end
    else
        assert(validhash(st.backup),"Nenhum backup anterior registrado")
        local path
        path,b=findBackup(d,st.backup)
        assert(path and b,"Backup alterado; use a base V1.1")
    end
    -- Keep highest and backup reference. No network and no downloaded execution.
    st.pending=hash(b); saveState(d,st)
    put(TARGET,b)
    st.active=hash(b); st.pending="-"; saveState(d,st)
end
local function info(t) UIManager:show(InfoMessage:new{text=t}) end
local function errtext(e) return tostring(e):gsub("[%c]"," "):sub(1,230) end
local function call(fn,success)
    local ok,e=pcall(fn); info(ok and success or ("Bloqueado: "..errtext(e)))
end
local Service={ksd_revision="KSD-OTA-S2A-V1"}
-- Session-only state: one operation or dialog at a time. A write attempt
-- requires a full restart even if it fails, since disk state may be pending.
local phase="idle"
local generation=0
local function begin(nextphase)
    if phase~="idle" then info("OTA ocupado ou reinicio necessario."); return nil end
    generation=generation+1; phase=nextphase; return generation
end
local function matches(token,expected)
    return token==generation and phase==expected
end
local function reset(token,expected)
    if matches(token,expected) then generation=generation+1; phase="idle"; return true end
    return false
end
local function confirm(token,text,action,fn,success)
    UIManager:show(ConfirmBox:new{text=text,ok_text=action,cancel_text="Cancelar",
        dismissable=false,flush_events_on_show=true,
        cancel_callback=function() reset(token,"confirm") end,
        ok_callback=function()
            if not matches(token,"confirm") then return end
            phase="restart"; generation=generation+1
            local ok,e=pcall(withOperation,fn)
            info(ok and success or ("Bloqueado: "..errtext(e)..". Reinicie e verifique estado."))
        end})
end
function Service.setup()
    local t=begin("confirm"); if not t then return end
    reset(t,"confirm"); info("Servico migrado: ativacao inicial bloqueada. Estado OTA preservado.")
end
function Service.status()
    if phase~="idle" and phase~="restart" then info("OTA ocupado."); return end
    local ok,t=pcall(withOperation,function()
        local d=directory(); local st=loadState(d)
        local current=mode(TARGET)=="file" and hash(read(TARGET,MAX)) or "-"
        local good=st.backup~="-" and findBackup(d,st.backup)~=nil
        return "KSD OTA — estado\nSequencia maxima: "..st.highest.."\nArquivo atual: "..(current==st.active and "OK" or "divergente").."\nInstalacao: "..(st.pending=="-" and "sem pendencia" or "incompleta").."\nBackup anterior: "..(good and "OK" or "nao confirmado").."\nBase V1.1: "..(hash(baselineBytes())==BASE_HASH and "OK" or "invalida").."\nSessao: "..(phase=="restart" and "reinicio necessario" or "pronta")
    end)
    info(ok and t or errtext(t))
end
local function requestRestore(base)
    local t=begin("confirm"); if not t then return end
    confirm(t,(base and "Restaurar base V1.1?" or "Restaurar backup anterior?").." A sequencia nao sera reduzida. Reinicie depois.","Restaurar",function()recover(base)end,"Restauracao concluida no disco. Reinicie o KOReader.")
end
function Service.restore() requestRestore(false) end
function Service.baseline() requestRestore(true) end
local ReleaseQuery=(function()
-- Lab33: authenticated, non-mutating release classification. Not installation authority.
local M={}
local function digest(s)return type(s)=='string' and #s==64 and not s:find('[^0-9a-f]') end
local function int(n,lo,hi)return type(n)=='number' and n>=lo and n<=hi and n%1==0 end
function M.inspect(p)
 assert(p.held()==true,'lock required')
 local st=p.snapshot()
 assert(type(st)=='table' and st.pending=='-' and int(st.highest,3,999999999) and digest(st.active) and digest(st.backup) and int(st.size,1,1048576),'invalid local state')
 local raw,sig=p.download('ksd-manifest.txt',2048),p.download('ksd-manifest.sig',384)
 assert(type(raw)=='string' and #raw>0 and #raw<=2048 and type(sig)=='string' and #sig==384,'invalid metadata')
 assert(p.verify(raw,sig)==true,'signature invalid')
 local seq,version,expiry,size,sha,base=raw:match('^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$')
 assert(seq and #seq<=9 and seq:match('^[1-9]%d*$') and #version<=24 and #expiry<=10 and #size<=7 and digest(sha) and digest(base),'invalid schema')
 seq,expiry,size=tonumber(seq),tonumber(expiry),tonumber(size)
 local now=p.now()
 assert(int(expiry,1797033600,9999999999) and int(size,1,1048576),'invalid metadata size or expiry')
 local status
 if seq==st.highest and sha==st.active then
  assert(size==st.size,'local size mismatch');status='current'
 else
  -- Expiry is installation policy, not an assertion that installed signed
  -- bytes cease to be current. Never accept an expired new package.
  assert(int(now,1797033600,9999999999) and expiry>now and expiry-now<=45*86400,'invalid installation expiry')
  assert(seq>st.highest and base==st.active and sha~=st.active,'release not eligible')
  -- Preserve the original installer policy; do not stage or execute bytes.
  local m=p.authenticate(raw,sig,st)
  assert(type(m)=='table' and m.seq==seq and m.sha==sha and m.base==base and m.version==version and m.size==size,'policy disagreement')
  status='available'
 end
 local latest=p.snapshot()
 assert(type(latest)=='table' and latest.highest==st.highest and latest.active==st.active and latest.backup==st.backup and latest.pending=='-' and latest.size==st.size and p.held()==true,'local state changed')
 return {status=status,sequence=seq,version=version,payload=sha,metadataOnly=true}
end
return M
end)()
local function seamlessPrepare(localSource)
    local d=directory(); local st=ready(d)
    local function fetch(name,limit)
        if not localSource then return download(name,limit) end
        assert(name=="ksd-manifest.txt" or name=="ksd-manifest.sig" or name=="ksd-main.lua","nome invalido")
        local inbox="/mnt/us/ksd-inbox"
        assert(mode("/mnt")=="directory" and mode("/mnt/us")=="directory" and mode(inbox)=="directory","Pasta de recebimento invalida")
        return read(inbox.."/"..name,limit)
    end
    local msg=assert(fetch("ksd-manifest.txt",2048))
    local sig=assert(fetch("ksd-manifest.sig",384))
    local policy=ReleaseQuery
    local r=policy.inspect{
        held=activeLock.held,
        snapshot=function() local x=ready(d); x.size=#read(TARGET,MAX); return x end,
        download=function(n) if n=="ksd-manifest.txt" then return msg elseif n=="ksd-manifest.sig" then return sig end end,
        verify=function(m,s) return #s==384 and cryptoTest(m,s,"")==1 end,
        now=os.time,authenticate=authenticate,
    }
    if r.status=="current" then return "CURRENT|"..r.sequence.."|"..r.version end
    local m=authenticate(msg,sig,st)
    local payload=assert(fetch("ksd-main.lua",m.size))
    verifyPayload(payload,m)
    -- All incoming bytes have passed the signed release policy and syntax check.
    put(d.."/manifest.txt",msg,true); put(d.."/manifest.sig",sig,true); put(d.."/payload.txt",payload,true)
    return "READY|"..m.seq.."|"..m.version.."|"..hash(msg).."|"..m.sha.."|"..m.base
end
local function seamlessCommitted(r)
    local d=directory(); local st=ready(d)
    assert(st.highest==r.sequence and st.active==r.payload and st.backup==r.base and findBackup(d,r.base),"Estado final ou backup divergente")
    baselineBytes()
    local msg=read(d.."/manifest.txt",2048); local sig=read(d.."/manifest.sig",384)
    assert(hash(msg)==r.manifest and #sig==384 and cryptoTest(msg,sig,"")==1,"Manifesto final invalido")
    -- Already committed: verify original policy against its prior base, without reapplying expiration after installation.
    local seq,version,expiry,size,sha,basehash=msg:match("^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$")
    assert(tonumber(seq)==r.sequence and version==r.version and sha==r.payload and basehash==r.base and tonumber(size)==#read(TARGET,MAX),"Manifesto final divergente")
    return true
end
local Worker=(function()
-- Direct, bounded worker. No subreaper, no replacement of KOReader's launcher.
local M={}
function M.new(p,pid,fd,deadline)
 local closed,reaped,failed,overdue,reported=false,false,false,false,false
 local a={}
 local function finish(ok,data)
  if not p.close(fd) then return 'uncertain' end
  closed=true
  if ok then return overdue and 'late' or 'ok',data end
  return 'failed'
 end
 function a.poll()
  if closed then return 'uncertain' end
  -- Report overdue immediately, but never declare a live writer dead.
  -- Continue observation until the exact child is reaped and its group gone.
  if p.now()>=deadline then overdue=true end
  if overdue and not reported then reported=true;return 'overdue' end
  if not reaped then
   local r,st,e=p.waitpid(pid)
   if r==0 or (r==-1 and e==4) then return 'waiting' end
   if r~=pid or type(st)~='number' then return 'uncertain' end
   reaped=true;if st~=0 then failed=true end
  end
  local r,e=p.probeGroup(pid)
  if r~=-1 or e~=3 then return 'waiting' end
  if not p.nonblocking(fd) then return finish(false) end
  local chunks,sz={},0
  for i=1,513 do
   local chunk=p.read(fd,513-sz)
   if type(chunk)~='string' then return finish(false) end
   if #chunk==0 then return finish(not failed,table.concat(chunks)) end
   sz=sz+#chunk;if sz>512 then return finish(false) end
   chunks[#chunks+1]=chunk
  end
  return finish(false)
 end
 return a
end
return M
end)()
local Seamless=(function()
-- KSD Seamless: orchestration only. All write authority remains with the original service.
local M={}
function M.new(native,env)
 local ROOT='/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/'
 local E=env or (function()
  local ffi=require('ffi');require('ffi/posix');local C=ffi.C;local bit=require('bit')
  local UI=require('ui/uimanager');local Device=require('device');local share=require('pluginshare')
  local util=require('ffi/util');local lfs=require('libs/libkoreader-lfs')
  local identity=dofile(ROOT..'session_identity.lua')
  local guard=dofile(ROOT..'clock_guard.lua');local loader=require('pluginloader')
  local launcher=dofile(ROOT..'probe_launcher.lua').kindle(lfs)
  local time=require('ui/time')
  local function monotonic()return time.to_s(UI:getTime())end
  local backend=dofile(ROOT..'probe_backend.lua').new(monotonic,function()return false end)
  local Rec=dofile(ROOT..'record.lua')
  local DIR='/tmp/ksd-seamless-production-v1';local FILE=DIR..'/handoff.txt'
  local function readMarker()
   local m,_,errno=lfs.symlinkattributes(DIR,'mode')
   if not m and errno==2 then return nil,'absent' end
   if m~='directory' or lfs.symlinkattributes(FILE,'mode')~='file' then return nil,'blocked' end
   local f=io.open(FILE,'rb');if not f then return nil,'blocked' end
   local s=f:read(513);local ok=f:close();if not ok or not s or #s>512 then return nil,'blocked' end
   return s,'present'
  end
  local function writeMarker(r)
   local s=Rec.pack(r,identity.measure(identity.linuxRead),identity);if not s or not lfs.mkdir(DIR) then return false end
   local tmp=DIR..'/handoff.tmp'
   local f=io.open(tmp,'wb')
   if not f then lfs.rmdir(DIR);return false end
   local w=f:write(s);local closed=f:close()
   if w==nil or closed~=true then os.remove(tmp);lfs.rmdir(DIR);return false end
   if not os.rename(tmp,FILE) then os.remove(tmp);lfs.rmdir(DIR);return false end
   return readMarker()==s
  end
  local function consume(raw)
   if readMarker()~=raw or not lfs.mkdir(DIR..'/claimed') then return false end
   -- Once claimed, a crash cannot request another restart. Only clean this exact record.
   if not os.remove(FILE) then return false end
   if not lfs.rmdir(DIR..'/claimed') then return false end
   return lfs.rmdir(DIR)==true
  end
  local held,interrupted,saved,original,wrapped
  local function safe()
   local b=Device:getPowerDevice():getCapacityHW();local sz=Device.screen:getSize()
   return type(b)=='number' and b>=30 and b<=100 and sz.w>sz.h and not Device.screen_saver_mode and launcher.clear()
  end
  local function acquire()
   if held or not safe() then return false end
   original={};wrapped={};interrupted=false
   for _,name in ipairs({'Suspend','IntoSS','OutOfSS','ExitingSS','Charging','NotCharging','WakeupFromSuspend','ReadyToSuspend','Power'}) do
    local old=UI.event_handlers[name];if type(old)~='function' then return false end
    original[name]=old;wrapped[name]=function(...)interrupted=true;return old(...)end
   end
   saved={pause=share.pause_auto_suspend,keep=share.keepalive}
   UI:preventStandby();held=true;share.pause_auto_suspend=true;share.keepalive=true
   for name,fn in pairs(wrapped)do UI.event_handlers[name]=fn end
   return true
  end
  local function intact()
   if not held or interrupted or not safe() then return false end
   for name,fn in pairs(wrapped)do if UI.event_handlers[name]~=fn then return false end end
   return true
  end
  local function release()
   if not held then return true end
   for name,fn in pairs(wrapped)do if UI.event_handlers[name]==fn then UI.event_handlers[name]=original[name]end end
   share.pause_auto_suspend=saved.pause;share.keepalive=saved.keep;UI:allowStandby();held=false;return true
  end
  local function start(fn,done,onOverdue)
   local ok,pid,fd=pcall(util.runInSubProcess,function(_,w)
    local pass,res=pcall(fn);local text=pass and type(res)=='string' and #res<=512 and res or 'ERROR'
    util.writeToFD(w,text,true)
   end,true)
   if not ok or type(pid)~='number' or pid<=1 or type(fd)~='number' or fd<0 then return false end
   pcall(function() local flags=tonumber(C.fcntl(fd,C.F_GETFL));assert(flags>=0);assert(C.fcntl(fd,C.F_SETFL,ffi.cast('int',bit.bor(flags,C.O_NONBLOCK)))==0)end)
   local monitor=Worker.new(backend,pid,fd,monotonic()+120)
   local function poll()
    local pass,status,result=pcall(monitor.poll)
    if not pass or status=='uncertain' then done('uncertain');return end
    if status=='overdue' then
     if onOverdue then onOverdue() end
     UI:scheduleIn(2,poll);return
    end
    if status=='waiting' then UI:scheduleIn(1,poll);return end
    done(status,result)
   end
   UI:scheduleIn(1,poll);return true
  end
  return {record=Rec,identity=identity,safe=safe,acquire=acquire,intact=intact,release=release,start=start,
   readMarker=readMarker,writeMarker=writeMarker,consume=consume,measure=function()return identity.measure(identity.linuxRead)end,
   originGone=function(old)return identity.originGone(old,identity.originRead)end,
   renderer=function(actions)return dofile(ROOT..'probe_renderer.lua').kindle(actions)end,
   defer=function(sec,fn)UI:scheduleIn(sec,fn)end,
   notice=function(s)UI:show(require('ui/widget/infomessage'):new{text=s,honor_silent_mode=false})end,
   restart=function()UI:flushSettings();UI:forceRePaint();UI:waitForVSync();if not intact() then return false end;UI:restartKOReader();return true end,
   clock=function(host)return guard.find(loader,host)end,
   top=function()return UI:getTopmostVisibleWidget()end,
   visible=function(w)return w and UI:isWidgetShown(w)==true end}
 end)()
 local A={};local host,renderer,stage,chosen,attached=nil,nil,'idle',nil,false
 local function show(s,v)return renderer and renderer.render{phase=s,version=v}==true end
 local function openClock()
  if not host or not E.safe() then return false end
  local i=E.clock(host);if not i then return false end
  if i.panel_open and E.visible(i) and E.top()==i then return true end
  if i.panel_open or not E.visible(host) or E.top()~=host then return false end
  i:showClock();return i.panel_open==true and E.visible(i)
 end
 local function clear() if renderer then show('idle')end end
 local function finish(s,v,block)
  stage=block and 'failed' or 'done';native.phase(block and 'restart' or 'idle')
  E.release();chosen=nil
  if not show(s,v) then clear();E.notice('KSD: operação encerrada. Confira o estado OTA.')end
 end
 local function uncertain()
  stage='blocked';native.phase('restart');show('blocked');E.notice('KSD: operação não confirmada. Não desligue nem conecte USB enquanto houver atividade. Verifique o estado antes de reiniciar.')
 end
 local function authorize()
  if stage~='confirm' or not chosen then return end
  if not E.safe() or not E.intact() then finish('failed',nil,false);return end
  local r=chosen;stage='installing';native.phase('restart')
  if not show('installing',r.version) then finish('failed',nil,false);return end
  E.defer(0.2,function()
   if stage~='installing' then return end
   if not E.intact() then finish('failed',nil,false);return end
   local started=E.start(function()
    if native.install(r)~=true then return 'ERROR' end
    return 'INSTALLED|'..r.manifest
   end,function(status,report)
    if stage~='installing' then return end
    if status=='uncertain' then uncertain();return end
    if (status~='ok' and status~='late') or report~='INSTALLED|'..r.manifest then finish('failed',nil,true);return end
    local ok,valid=pcall(native.verify,r)
    if not ok or valid~=true or not E.intact() or not show('verified',r.version) then finish('failed',nil,true);return end
    if not E.writeMarker(r) then finish('failed',nil,true);return end
    if not show('restart_requested',r.version) then finish('failed',nil,true);return end
    stage='restarting'
    E.defer(0.3,function()
     local pass,verified=pcall(native.verify,r)
     if stage~='restarting' or not pass or verified~=true or not E.intact() then finish('failed',nil,true);return end
     -- Release after the restart request, if it returns normally; quit() does not terminate Lua immediately.
     local good,requested=pcall(E.restart)
     E.release()
     if not good or requested~=true then finish('failed',nil,true)end
    end)
   end,function()
    -- Do not offer cancel, restart or another write while completion is unknown.
    if stage=='installing' then show('blocked') end
   end)
   if not started then uncertain()end
  end)
 end
 local function cancel()
  if stage=='confirm' then finish('idle',nil,false);clear();stage='idle';openClock()
  elseif stage=='done' or stage=='failed' then clear();stage='idle';if native.idle() then openClock() end end
 end
 local function makeRenderer()renderer=E.renderer{authorize=authorize,cancel=cancel}end
 function A.check()
  if not native.idle() or (stage~='idle' and stage~='done') then E.notice('KSD: operação ocupada.');return end
  local raw,kind=E.readMarker()
  if kind=='present' then
   local r,origin=E.record.unpack(raw,E.identity)
   local verified=false
   if r and E.identity.transition(origin,E.measure()) and E.originGone(origin) and E.safe() then
    local ok,value=pcall(native.verify,r);verified=ok and value==true
   end
   if not verified or not E.consume(raw) then E.notice('KSD: retorno pendente. Confira o estado do atualizador.');return end
  elseif kind~='absent' then E.notice('KSD: registro de retorno não confirmado. Confira o estado do atualizador.');return end
  if not E.safe() or not E.acquire() then E.notice('KSD: confira bateria, orientação e atualizações pendentes do KOReader.');return end
  stage='checking';native.phase('query')
  local ok=pcall(makeRenderer)
  if not ok or not show('checking') then finish('query_failed',nil,false);return end
  E.defer(0.2,function()
   if stage~='checking' then return end
   if not E.intact() then finish('query_failed',nil,false);return end
   local started=E.start(native.prepare,function(status,result)
    if stage~='checking' then return end
    if status=='uncertain' then uncertain();return end
    local r=status=='ok' and E.record.decodeReport(result)
    if not r or not E.intact() then
     local ok,ready=pcall(native.ready)
     finish('query_failed',nil,not (ok and ready==true));return
    end
    if r.current then finish('query_current',r.version,false);return end
    chosen=r;stage='confirm';native.phase('confirm')
    if not show('confirm',r.version) then finish('query_failed',nil,false)end
   end,function()
    if stage=='checking' then show('query_blocked') end
   end)
   if not started then uncertain()end
  end)
 end
 function A.attach(h)
  host=h
  if attached then return end;attached=true
  local raw,kind=E.readMarker();if kind~='present' then return end
  local r,old=E.record.unpack(raw,E.identity)
  if not r then return end
  local attempts=0
  local function resume()
   attempts=attempts+1
   if stage~='idle' or not native.idle() or E.readMarker()~=raw then return end
   local now=E.measure()
   if not E.identity.transition(old,now) or not E.originGone(old) then return end
   local ok,verified=pcall(native.verify,r)
   if not ok or verified~=true or not E.safe() then E.notice('KSD: atualização no disco não confirmada após reinício. Confira o estado OTA.');return end
   local i=E.clock(host);local top=E.top()
   if not i or (top~=host and top~=i) then
    if attempts<20 then E.defer(0.5,resume) end
    return
   end
   if not E.consume(raw) then E.notice('KSD: retorno pendente; confira estado OTA.');return end
   local rendered=pcall(makeRenderer)
   if not rendered or not show('complete',r.version) then clear();openClock();return end
   E.defer(2,function()clear();openClock()end)
  end
  E.defer(1,resume)
 end
 return A
end
return M
end)()
local seamless
local localQuery=false
local function seamlessAdapter()
    if not seamless then
        seamless=Seamless.new{
            prepare=function()return withOperation(function() return seamlessPrepare(localQuery) end)end,
            install=function(r)return withOperation(function()install(r.manifest); return true end)end,
            verify=function(r)return withOperation(function()return seamlessCommitted(r)end)end,
            phase=function(v)phase=v;generation=generation+1 end,
            idle=function()return phase=="idle" end,
            ready=function()return withOperation(function()ready(directory());return true end)end,
        }
    end
    return seamless
end
local function checkSource(useLocal)
    if phase~="idle" then info("OTA ocupado ou reinicio necessario.");return end
    localQuery=useLocal==true
    local ok,e=pcall(function()seamlessAdapter().check()end)
    if not ok then info("KSD: interface indisponivel: "..errtext(e)) end
end
function Service.check() checkSource(false) end
function Service.checkLocal() checkSource(true) end
function Service.attachHost(host)
    local ok,e=pcall(function()seamlessAdapter().attach(host)end)
    if not ok then info("KSD: retorno indisponivel: "..errtext(e))end
end
-- Read-only evidence for the transition review; never loads another service.
function Service.inspectStartup()
    assert(phase=="idle","OTA session not idle")
    local d=directory()
    local st=ready(d)
    assert(validhash(st.backup) and findBackup(d,st.backup),"backup not verified")
    assert(hash(baselineBytes())==BASE_HASH,"baseline invalid")
    return {component="KSD-OTA-141-NATIVE-V1",highest=st.highest,
        active=st.active,backup=st.backup,pending=st.pending,
        service=hash(read("/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/service.lua",MAX))}
end
package.loaded.ksd_ota_service_v1=Service
return Service
]=====]
                local newHash="0bec63805274706d28cc0d6132287afdb7a7eaf9f6ac70b5a5e8d1d107998b64"
                assert(hash(revised)==newHash,"Correção divergente")
                if stage2b then
                    assert(info.highest>=53 and info.pending=="-", "Instalação OTA não finalizada")
                    local priorHash=newHash
                    local function replaceOnce(a,b)
                        local first,last=revised:find(a,1,true)
                        assert(first and not revised:find(a,last+1,true),"Base de manutenção divergente")
                        revised=revised:sub(1,first-1)..b..revised:sub(last+1)
                    end
                    replaceOnce([======[    assert(name=="ksd-manifest.txt" or name=="ksd-manifest.sig" or name=="ksd-main.lua","nome invalido")
    local cmd=]======],[======[    local baseDigest,ext=name:match("^ksd%-transitions/([0-9a-f]+)%.([a-z]+)$")
    local transition=baseDigest and #baseDigest==64 and ((ext=="txt" and limit==2048) or (ext=="sig" and limit==384))
    assert(name=="ksd-manifest.txt" or name=="ksd-manifest.sig" or name=="ksd-main.lua" or transition,"nome invalido")
    local cmd=]======])
                    replaceOnce([======[local Service={ksd_revision="KSD-OTA-S2A-V1"}]======],[======[local Service={ksd_revision="KSD-OTA-S2A-V1",ksd_transition_revision="KSD-OTA-S2B-V1"}]======])
                    replaceOnce([======[local function seamlessPrepare(localSource)]======],[======[-- Choose a per-base authorization only after authenticating the current canonical release.
-- A signed transition must match every byte of canonical metadata except its exact base.
local function selectReleaseMetadata(st,fetch,localSource,verify,now)
    local msg=assert(fetch("ksd-manifest.txt",2048))
    local sig=assert(fetch("ksd-manifest.sig",384))
    assert(type(msg)=="string" and #msg>0 and #msg<=2048 and #sig==384 and verify(msg,sig),"Manifesto principal invalido")
    if localSource then return msg,sig end -- Emergency inbox remains exact-base-only.
    local seq,version,expiry,size,sha,basehash=msg:match("^KSD%-OTA%-RELEASE%-V1\nproject=kindle%-smart%-display\nchannel=stable\nsequence=(%d+)\nversion=(%d+%.%d+%.%d+)\nexpires=(%d+)\nsize=(%d+)\nsha256=([0-9a-f]+)\nbase_sha256=([0-9a-f]+)\npayload=ksd%-main%.lua\n$")
    assert(seq and validhash(basehash) and validhash(sha) and validhash(st.active),"Manifesto principal invalido")
    if (seqnum(seq)==st.highest and sha==st.active) or basehash==st.active then return msg,sig end
    -- Validate canonical schema, expiry and high-water sequence independently of the local base.
    -- This synthetic policy call is NOT authorization to install; the actual manifest below
    -- must independently authorize the real active hash and pass ReleaseQuery/authenticate.
    parseManifest(msg,now,{highest=st.highest,active=basehash})
    assert(sha~=st.active,"Pacote igual ao instalado")
    local path="ksd-transitions/"..st.active
    local alt=assert(fetch(path..".txt",2048))
    local altSig=assert(fetch(path..".sig",384))
    local expected,count=msg:gsub("base_sha256="..basehash.."\n","base_sha256="..st.active.."\n")
    assert(count==1 and alt==expected and #altSig==384 and verify(alt,altSig),"Transicao assinada invalida")
    return alt,altSig
end
local function seamlessPrepare(localSource)]======])
                    replaceOnce([======[    local msg=assert(fetch("ksd-manifest.txt",2048))
    local sig=assert(fetch("ksd-manifest.sig",384))
    local policy=ReleaseQuery]======],[======[    local msg,sig=selectReleaseMetadata(st,fetch,localSource,
        function(m,s)return cryptoTest(m,s,"")==1 end,os.time())
    local policy=ReleaseQuery]======])
                    newHash="682506e7119620c3022bbfbb4d0ac1473623a34520b1749a61ad0dfda2fc1664"
                    assert(hash(revised)==newHash,"Correção de transição divergente")
                    local stageName="stage2b"
                    if stage2c then
                        assert(info.highest>=54,"Instalação OTA não finalizada")
                        priorHash=newHash
                        stageName="stage2c"
                        replaceOnce([=======[local Service={ksd_revision="KSD-OTA-S2A-V1",ksd_transition_revision="KSD-OTA-S2B-V1"}]=======],[=======[local Service={ksd_revision="KSD-OTA-S2A-V1",ksd_transition_revision="KSD-OTA-S2B-V1",ksd_recovery_revision="KSD-OTA-S2C-V1"}]=======])
                        replaceOnce([=======[  local function readMarker()
   local m,_,errno=lfs.symlinkattributes(DIR,'mode')
   if not m and errno==2 then return nil,'absent' end
   if m~='directory' or lfs.symlinkattributes(FILE,'mode')~='file' then return nil,'blocked' end
   local f=io.open(FILE,'rb');if not f then return nil,'blocked' end
   local s=f:read(513);local ok=f:close();if not ok or not s or #s>512 then return nil,'blocked' end
   return s,'present'
  end
  local function writeMarker(r)
   local s=Rec.pack(r,identity.measure(identity.linuxRead),identity);if not s or not lfs.mkdir(DIR) then return false end
   local tmp=DIR..'/handoff.tmp'
   local f=io.open(tmp,'wb')
   if not f then lfs.rmdir(DIR);return false end
   local w=f:write(s);local closed=f:close()
   if w==nil or closed~=true then os.remove(tmp);lfs.rmdir(DIR);return false end
   if not os.rename(tmp,FILE) then os.remove(tmp);lfs.rmdir(DIR);return false end
   return readMarker()==s
  end
  local function consume(raw)
   if readMarker()~=raw or not lfs.mkdir(DIR..'/claimed') then return false end
   -- Once claimed, a crash cannot request another restart. Only clean this exact record.
   if not os.remove(FILE) then return false end
   if not lfs.rmdir(DIR..'/claimed') then return false end
   return lfs.rmdir(DIR)==true
  end
]=======],[=======[  -- Publish and retire an entire directory atomically. Incomplete drafts and
  -- retired records are never interpreted as a live return. All mutations use
  -- the native cooperative operation lock and revalidate the signed commit.
  local function absent(path)
   local a,_,err=lfs.symlinkattributes(path)
   return not a and err==2
  end
  local function readAt(dir)
   if lfs.symlinkattributes(dir,'mode')~='directory' then return nil end
   local ok,only=pcall(function()
    local iter,handle=lfs.dir(dir)
    local pass,value=pcall(function()
     local n=0
     for name in iter,handle do
      if name~='.' and name~='..' then
       if name~='handoff.txt' then return false end
       n=n+1
      end
     end
     return n==1
    end)
    if handle then pcall(function()handle:close()end) end
    return pass and value==true
   end)
   if not ok or not only then return nil end
   local path=dir..'/handoff.txt'
   local a=lfs.symlinkattributes(path)
   if type(a)~='table' or a.mode~='file' or a.nlink~=1 then return nil end
   local f=io.open(path,'rb');if not f then return nil end
   local s=f:read(513);local closed=f:close()
   if not closed or not s or #s<1 or #s>512 then return nil end
   return s
  end
  local function readMarker()
   if absent(DIR) then return nil,'absent' end
   local s=readAt(DIR)
   if not s then return nil,'blocked' end
   return s,'present'
  end
  local function slot(kind)
   for i=1,16 do
    local p=DIR..'.'..kind..'-'..i
    if absent(p) then return p end
   end
  end
  local function writeMarker(r)
   local ok,result=pcall(native.finishMarker,r,function(held)
    if not held() or not absent(DIR) then return false end
    local s=Rec.pack(r,identity.measure(identity.linuxRead),identity)
    if type(s)~='string' or #s<1 or #s>512 then return false end
    local draft=slot('draft')
    if not held() or not draft or not lfs.mkdir(draft) then return false end
    local f=io.open(draft..'/handoff.txt','wb')
    if not f then return false end
    local w=f:write(s);local closed=f:close()
    if not w or closed~=true or readAt(draft)~=s then return false end
    -- Only a complete verified record may become the live directory.
    if not held() or not absent(DIR) or not os.rename(draft,DIR) then return false end
    return held() and readMarker()==s
   end)
   return ok and result==true
  end
  local function consume(raw)
   local r,origin=Rec.unpack(raw,identity)
   if not r or not origin then return false end
   local ok,result=pcall(native.finishMarker,r,function(held)
    if not held() or readMarker()~=raw or not identity.transition(origin,identity.measure(identity.linuxRead))
       or not identity.originGone(origin,identity.originRead) then return false end
    local retired=slot('retired')
    -- Atomic rename is the claim: only one caller can retire this record.
    -- A process interruption during later cleanup cannot block new queries.
    if not held() or not retired or not absent(retired) or not os.rename(DIR,retired) then return false end
    if not held() or not absent(DIR) or readAt(retired)~=raw then return false end
    -- Best-effort cleanup of only the exact known record. Preserve unknown
    -- data; a failed cleanup leaves a bounded retired directory, not a claim.
    pcall(function()
     if held() and readAt(retired)==raw and os.remove(retired..'/handoff.txt') then lfs.rmdir(retired) end
    end)
    return true
   end)
   return ok and result==true
  end
]=======])
                        replaceOnce([=======[local function seamlessAdapter()
    if not seamless then
        seamless=Seamless.new{
            prepare=function()return withOperation(function() return seamlessPrepare(localQuery) end)end,
            install=function(r)return withOperation(function()install(r.manifest); return true end)end,
            verify=function(r)return withOperation(function()return seamlessCommitted(r)end)end,]=======],[=======[local function requireClearReturn()
    assert(activeLock and activeLock.held(),"Bloqueio OTA perdido")
    local a,_,err=lfs.symlinkattributes("/tmp/ksd-seamless-production-v1","mode")
    assert(not a and err==2,"Retorno OTA pendente")
end
local function seamlessAdapter()
    if not seamless then
        seamless=Seamless.new{
            prepare=function()return withOperation(function() requireClearReturn();return seamlessPrepare(localQuery) end)end,
            install=function(r)return withOperation(function()requireClearReturn();install(r.manifest); return true end)end,
            verify=function(r)return withOperation(function()return seamlessCommitted(r)end)end,
            finishMarker=function(r,fn)
                return withOperation(function()
                    assert(seamlessCommitted(r) and activeLock.held(),"Retorno nao confirmado")
                    return fn(activeLock.held)
                end)
            end,]=======])
                        newHash="be9ea5a6f33d6a69b082c1bebd399444ace1d5ee4dbf8aa24173f995fd109e1c"
                        assert(hash(revised)==newHash,"Correção de recuperação divergente")
                    end
                    if originalHash==newHash then
                        assert(info.service==newHash,"Serviço em disco divergente")
                        return "KSD_OTA2_RESTART"
                    end
                    assert(info.service==priorHash and originalHash==priorHash,"Serviço anterior não reconhecido")
                    assert(revised:byte(1)~=27 and (loadstring or load)(revised,"@KSD-OTA-S2B"),"Sintaxe inválida")
                    local backup=state.."/service-before-"..stageName.."-"..priorHash..".lua"
                    local saved=readFile(backup,131072,true)
                    if saved then assert(hash(saved)==priorHash,"Backup do serviço divergente")
                    else NativePut.put(backup,original,lfs,lock.held,true) end
                    assert(hash(readFile(backup,131072))==priorHash and readFile(path,131072)==original,"Base ou backup alterado")
                    NativePut.put(path,revised,lfs,lock.held,true)
                    assert(hash(readFile(path,131072))==newHash,"Verificação final da correção falhou")
                    return "KSD_OTA2_RESTART"
                end
                if originalHash==newHash then
                    assert(info.service==newHash,"Serviço em disco divergente")
                    return "KSD_OTA2_RESTART"
                end
                assert(info.service==originalHash and (originalHash=="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327" or originalHash=="a5d17ba82adf079692ca74a51d8af544fbf59d97eb5803f1399273898835ea78"),"Serviço instalado não reconhecido")
                assert(revised:byte(1)~=27 and (loadstring or load)(revised,"@KSD-OTA-S2A"),"Sintaxe inválida")
                local backup=state.."/service-before-stage2a-"..originalHash..".lua"
                local saved=readFile(backup,131072,true)
                if saved then assert(hash(saved)==originalHash,"Backup do serviço divergente")
                else NativePut.put(backup,original,lfs,lock.held,true) end
                assert(hash(readFile(backup,131072))==originalHash and readFile(path,131072)==original,"Base ou backup alterado")
                NativePut.put(path,revised,lfs,lock.held,true)
                assert(hash(readFile(path,131072))==newHash,"Verificação final da correção falhou")
                return "KSD_OTA2_RESTART"
            elseif action=="ssh" then
                assert(key and #key<=512,"Chave não validada")
                -- No server start here. Ensure the old configuration cannot be live
                -- during enrollment; restart KOReader to reload key-only settings.
                local pid,_,errno=lfs.symlinkattributes("/tmp/dropbear_koreader.pid")
                assert(not pid and errno==2,"Pare o servidor SSH antes do pareamento")
                local folder=root.."/settings/SSH"
                local a,_,e=lfs.symlinkattributes(folder)
                if not a then assert(e==2 and lfs.mkdir(folder),"Não foi possível criar pasta SSH") end
                safeDir(folder)
                local auth=folder.."/authorized_keys"
                local previous=readFile(auth,8192,true)
                assert(previous==nil or previous=="" or previous==key,"Já existem outras chaves; não serão modificadas")
                if previous~=key then NativePut.put(auth,key,lfs,lock.held,true) end
                assert(readFile(auth,8192)==key,"Verificação da chave falhou")
                local inboxStat,_,inboxErr=lfs.symlinkattributes(inbox)
                if not inboxStat then assert(inboxErr==2 and lfs.mkdir(inbox),"Não foi possível criar pasta de recebimento") end
                safeDir(inbox)
                local settings=G_reader_settings
                settings:saveSetting("SSH_allow_no_password",false)
                settings:saveSetting("SSH_key_only_auth",true)
                settings:saveSetting("SSH_autostart",false)
                settings:saveSetting("SSH_force_kill_clients",true)
                assert(settings:flush()~=false,"Falha ao gravar preferências SSH")
                assert(settings:isTrue("SSH_key_only_auth") and not settings:isTrue("SSH_allow_no_password") and not settings:isTrue("SSH_autostart"),"Preferências SSH divergentes")
                return "Chave do notebook cadastrada. Reinicie o KOReader; depois inicie o servidor SSH apenas quando precisar. Acesso somente por chave."
            end
            error("Ação desconhecida")
        end)
    end
    local function run(value)
        local ok,result=pcall(perform,value)
        if not ok then message("Manutenção bloqueada: "..tostring(result):gsub("[%c]"," "):sub(1,240))
        elseif result=="KSD_OTA2_RESTART" then
            -- The signed application only requests restart after the verified
            -- single-file replacement; the old plugin remains loaded until then.
            local restarted,err=pcall(function()
                UIManager:flushSettings()
                UIManager:restartKOReader()
            end)
            if not restarted then message("Serviço gravado. Reinício não confirmado: "..tostring(err):sub(1,160)) end
        elseif result then message(result) end
    end
    if action=="ssh" then
        local InputDialog=require("ui/widget/inputdialog")
        local dialog
        dialog=InputDialog:new{title="Parear notebook: IP espaço código",input="",input_type="text",
            buttons={{{text="Cancelar",id="close",callback=function()UIManager:close(dialog)end},
            {text="Parear",is_enter_default=true,callback=function()
                local value=dialog:getInputText()
                if not validPairing(value) then message("Digite IP privado, espaço e código de 16 caracteres.");return end
                UIManager:close(dialog)
                UIManager:show(ConfirmBox:new{text="Autorizar o notebook indicado? A chave será verificada pelo código e o SSH não será iniciado automaticamente.",
                    ok_text="Autorizar",cancel_text="Cancelar",ok_callback=function()run(value)end})
            end}}}}
        UIManager:show(dialog);dialog:onShowKeyboard()
    elseif action=="clipboard" then run()
    elseif action=="ota2" then
        UIManager:show(ConfirmBox:new{text="Aplicar a manutenção assinada do atualizador? O serviço anterior será preservado. O KOReader reiniciará automaticamente após a verificação.",
            ok_text="Aplicar",cancel_text="Agora não",dismissable=false,ok_callback=function()
                UIManager:preventStandby()
                local ok,err=pcall(run)
                UIManager:allowStandby()
                if not ok then message("Manutenção não concluída: "..tostring(err):sub(1,160)) end
            end})
    else
        UIManager:show(ConfirmBox:new{text="Aplicar a correção assinada do serviço OTA? O código anterior será preservado. Reinicie o KOReader depois.",
            ok_text="Confirmar",cancel_text="Cancelar",ok_callback=function()run()end})
    end
end

function DigitalClock:addToMainMenu(menu_items)
    menu_items.ksd_maintenance_1103 = {
        text = "KSD — Manutenção segura",
        sorting_hint = "more_tools",
        sub_item_table = {
            {text="Corrigir recuperação OTA",callback=function()self:_maintenance1103("ota")end},
            {text="Configurar transferência Wi-Fi",callback=function()self:_maintenance1103("ssh")end},
            {text="Copiar texto recebido",callback=function()self:_maintenance1103("clipboard")end},
            {text="Instalar pacote local assinado",callback=function()
                local service=package.loaded.ksd_ota_service_v1
                if type(service)~="table" or type(service.checkLocal)~="function" then
                    UIManager:show(InfoMessage:new{text="Aplique a correção OTA e reinicie primeiro."});return
                end
                service.checkLocal()
            end},
        },
    }
    menu_items.digital_clock = {
        text = _("Digital clock"),
        sorting_hint = "more_tools",
        callback = function()
            self:showClock()
        end
    }
end

local function solarMinutes(now)
    local year = now.year
    local days = (year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)) and 366 or 365
    local g = 2 * math.pi / days * (now.yday - 1)
    local eq = 229.18 * (0.000075 + 0.001868*math.cos(g) - 0.032077*math.sin(g)
        - 0.014615*math.cos(2*g) - 0.040849*math.sin(2*g))
    local decl = 0.006918 - 0.399912*math.cos(g) + 0.070257*math.sin(g)
        - 0.006758*math.cos(2*g) + 0.000907*math.sin(2*g)
        - 0.002697*math.cos(3*g) + 0.00148*math.sin(3*g)
    local lat = math.rad(tonumber(WEATHER_LAT))
    local arg = (math.cos(math.rad(90.833)) - math.sin(lat)*math.sin(decl)) /
        (math.cos(lat)*math.cos(decl))
    local angle = math.deg(math.acos(math.max(-1, math.min(1, arg))))
    local noon = 720 - 4*tonumber(WEATHER_LON) - eq - 180
    return math.floor(noon - 4*angle + 0.5), math.floor(noon + 4*angle + 0.5)
end

function DigitalClock:_solarTimes(now)
    -- The existing solar formula depends on calendar day and fixed coordinates.
    -- Per-instance cache: no persistent writes, no change to the formula.
    if self.solar_cache_year ~= now.year or self.solar_cache_day ~= now.yday
        or self.solar_rise == nil or self.solar_set == nil then
        self.solar_rise, self.solar_set = solarMinutes(now)
        self.solar_cache_year, self.solar_cache_day = now.year, now.yday
    end
    return self.solar_rise, self.solar_set
end

function DigitalClock:_updateNightTheme(now)
    now = now or os.date("*t")
    local mode = self.preview.night_mode
    local rise, set = self:_solarTimes(now)
    local minute = now.hour*60 + now.min
    local dark = mode == "night" or (mode == "auto" and (minute < rise or minute >= set))
    local changed = self.night_active ~= dark
    self.night_active = dark
    self.solar_rise, self.solar_set = rise, set
    return changed
end

-- Built-in, data-only theme registry. New themes travel in the same signed OTA
-- payload; never load arbitrary Lua or external assets from a preference.
local KSD_THEMES={
    {id="classic",name="Clássico",description="Relógio em cartões · visual original",
        motif=true,weather={568,144},date={568,144}},
    {id="editorial",name="Editorial",description="Tipografia ampla · linhas finas",
        motif=false,clock={40,68,944,280},weather={448,264},date={350,98}},
    {id="reveillon",name="Ano-Novo",description="Feliz Ano Novo",motif=true,weather={568,144},date={568,144},festive=true},
    {id="city",name="Aniversário de São Paulo",description="Parabéns, São Paulo!",motif=true,weather={568,144},date={568,144},festive=true},
    {id="carnival",name="Carnaval",description="Bom Carnaval!",motif=true,weather={568,144},date={568,144},festive=true},
    {id="brother",name="Aniversário do irmão",description="Parabéns, irmão!",motif=true,weather={568,144},date={568,144},festive=true,birthday=true},
    {id="woman",name="Dia da Mulher",description="Feliz Dia da Mulher",motif=true,weather={568,144},date={568,144},festive=true},
    {id="easter",name="Páscoa",description="Feliz Páscoa!",motif=true,weather={568,144},date={568,144},festive=true},
    {id="work",name="Dia do Trabalhador",description="Dia do Trabalhador",motif=true,weather={568,144},date={568,144},festive=true},
    {id="mothers",name="Dia das Mães",description="Feliz Dia das Mães",motif=true,weather={568,144},date={568,144},festive=true},
    {id="fatherb",name="Aniversário do pai",description="Parabéns, pai!",motif=true,weather={568,144},date={568,144},festive=true,birthday=true},
    {id="nerd",name="Dia do Orgulho Nerd",description="Dia do Orgulho Nerd",motif=true,weather={568,144},date={568,144},festive=true},
    {id="love",name="Dia dos Namorados",description="Feliz Dia dos Namorados",motif=true,weather={568,144},date={568,144},festive=true},
    {id="june",name="São João",description="Viva São João!",motif=true,weather={568,144},date={568,144},festive=true},
    {id="fathers",name="Dia dos Pais",description="Feliz Dia dos Pais",motif=true,weather={568,144},date={568,144},festive=true},
    {id="self",name="Meu aniversário",description="Feliz aniversário!",motif=true,weather={568,144},date={568,144},festive=true,birthday=true},
    {id="brazil",name="Independência do Brasil",description="Viva o Brasil!",motif=true,weather={568,144},date={568,144},festive=true},
    {id="children",name="Dia das Crianças",description="Feliz Dia das Crianças",motif=true,weather={568,144},date={568,144},festive=true},
    {id="halloween",name="Halloween",description="Feliz Halloween!",motif=true,weather={568,144},date={568,144},festive=true},
    {id="motherb",name="Aniversário da mãe",description="Parabéns, mãe!",motif=true,weather={568,144},date={568,144},festive=true,birthday=true},
    {id="natalino",name="Natal",description="Feliz Natal",motif=true,weather={568,144},date={568,144},festive=true},
}
local function themeSpec(id)
    for _,theme in ipairs(KSD_THEMES) do
        if theme.id==id then return theme end
    end
    return KSD_THEMES[1]
end
-- All family dates are stored locally, never embedded in an OTA payload.
-- Gregorian arithmetic uses local civil dates at noon to avoid DST transitions.
local function nextCivil(d,delta)
    return os.date("*t",os.time{year=d.year,month=d.month,day=d.day+delta,hour=12,min=0,sec=0})
end
local function easterDate(y)
    local a,b,c=y%19,math.floor(y/100),y%100
    local d,e=math.floor(b/4),b%4
    local f=math.floor((b+8)/25)
    local g=math.floor((b-f+1)/3)
    local h=(19*a+b-d-g+15)%30
    local i,k=math.floor(c/4),c%4
    local l=(32+2*e+2*i-h-k)%7
    local m=math.floor((a+11*h+22*l)/451)
    local n=h+l-7*m+114
    return math.floor(n/31),n%31+1
end
local function carnivalDate(y)
    local m,d=easterDate(y)
    local c=nextCivil({year=y,month=m,day=d},-47)
    return c.month,c.day
end
local function secondSunday(y,m)
    local first=os.date("*t",os.time{year=y,month=m,day=1,hour=12})
    return m,8+(8-first.wday)%7
end
local SEASONAL_THEMES={
    {id="reveillon",month=1,day=1},
    {id="city",month=1,day=25},
    {id="carnival",date=carnivalDate},
    {id="brother",birthday=true},
    {id="woman",month=3,day=8},
    {id="easter",date=easterDate},
    {id="work",month=5,day=1},
    {id="mothers",date=function(y)return secondSunday(y,5) end},
    {id="fatherb",birthday=true},
    {id="nerd",month=5,day=25},
    {id="love",month=6,day=12},
    {id="june",month=6,day=24},
    {id="fathers",date=function(y)return secondSunday(y,8) end},
    {id="self",birthday=true},
    {id="brazil",month=9,day=7},
    {id="children",month=10,day=12},
    {id="halloween",month=10,day=31},
    {id="motherb",birthday=true},
    {id="natalino",month=12,day=25,eve=true},
}
local function validBirthday(value)
    if type(value)~="table" then return nil end
    local m,d=value.month,value.day
    if type(m)~="number" or m%1~=0 or m<1 or m>12 then return nil end
    local max=({31,29,31,30,31,30,31,31,30,31,30,31})[m]
    if not max or type(d)~="number" or d%1~=0 or d<1 or d>max then return nil end
    return {month=m,day=d}
end
local function parseBirthday(value)
    if type(value)~="string" then return nil end
    local d,m=value:match("^%s*(%d%d?)/(%d%d?)%s*$")
    return validBirthday({month=tonumber(m),day=tonumber(d)})
end
local function birthdaySettings(value)
    local out={}
    if type(value)~="table" then return out end
    for _,e in ipairs(SEASONAL_THEMES) do
        if e.birthday then out[e.id]=validBirthday(value[e.id]) end
    end
    return out
end
local function eventDate(event,year,birthdays)
    if event.birthday then
        local b=birthdays and birthdays[event.id]
        if not b then return nil end
        local day=b.day
        if b.month==2 and day==29 and (year%4~=0 or year%100==0 and year%400~=0) then day=28 end
        return b.month,day
    elseif event.date then return event.date(year)
    else return event.month,event.day end
end
local function normalTheme(id)
    local theme=themeSpec(id)
    return theme.festive and "classic" or theme.id
end
local function seasonalThemeForDate(now,birthdays)
    now=now or os.date("*t")
    -- Family dates outrank public events on the same day; only Christmas has an eve.
    for _,family in ipairs({true,false}) do
        for _,event in ipairs(SEASONAL_THEMES) do
            if (event.birthday==true)==family then
                local m,day=eventDate(event,now.year,birthdays)
                if m==now.month and day==now.day then return event.id end
            end
        end
    end
    local tomorrow=nextCivil(now,1)
    for _,event in ipairs(SEASONAL_THEMES) do
        if event.eve then
            local m,day=eventDate(event,tomorrow.year,birthdays)
            if m==tomorrow.month and day==tomorrow.day then return event.id end
        end
    end
end
local function festiveDateLabel(event,now,birthdays)
    local y=now.year
    local m,d=eventDate(event,y,birthdays)
    if not m then return nil end
    if m<now.month or m==now.month and d<now.day then
        y=y+1;m,d=eventDate(event,y,birthdays)
    end
    local months={"janeiro","fevereiro","março","abril","maio","junho","julho","agosto","setembro","outubro","novembro","dezembro"}
    if event.eve then
        local eve=nextCivil({year=y,month=m,day=d},-1)
        if eve.month==m then return eve.day.." e "..d.." de",months[m],nil end
        return string.format("%02d/%02d e %02d/%02d",eve.day,eve.month,d,m),"",nil
    end
    return d.." de",months[m],event.date and tostring(y).." · data móvel" or nil
end
local function civilDateKey(now)
    return now.year*10000+now.month*100+now.day
end
-- A preview chosen by the owner is temporary (only the current civil day).
-- The normal preference never contains an automatically activated theme.
function DigitalClock:_syncSeasonalTheme(now,initial)
    if not self.preview then return false end
    now=now or os.date("*t")
    self.normal_theme=self.normal_theme or normalTheme(self.preview.theme)
    local day=civilDateKey(now)
    if self.seasonal_override_day~=day then
        self.seasonal_override_day,self.seasonal_override_theme=nil,nil
    end
    local id=self.seasonal_override_theme or seasonalThemeForDate(now,self.birthdays) or self.normal_theme
    if self.preview.theme==id then return false end
    self.preview.theme=id
    self.festive_phase=nil
    if not initial then
        self:_clearPainterCache()
        self.visual_header_key,self.visual_weather_key=nil,nil
        self.visual_forecast_tick_key=nil
        self.last_digit_time=os.date("%H%M")
        self:_updateClockRegions()
        -- An automatic transition never changes the active page or a device command.
        -- Submenus belong to the Classic layout only; discard if restoring Editorial.
        if id=="editorial" then self.settings_menu=nil end
    end
    return true
end

function DigitalClock:_themeSpec()
    return themeSpec(self.preview and self.preview.theme)
end

local function defaultPreferences()
    return {wifi=true, night=true, eco=true, auto=true, startup=true, alerts=true,
        brightness=30, brightness_auto=true, timeout=60, interval=30, night_mode="auto",theme="classic"}
end

function DigitalClock:_loadPanelPreferences()
    self.preview = defaultPreferences()
    self.normal_theme="classic"
    self.seasonal_override_day,self.seasonal_override_theme=nil,nil
    self.preferences_unsaved = false
    self.birthdays={}
    self.persistence = nil
    local ok, store = pcall(function()
        return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindle_smart_display.lua")
    end)
    if not ok or not store then
        logger.warn("Kindle Smart Display: settings unavailable", store)
        return
    end
    self.persistence = store
    local read_ok, saved = pcall(store.readSetting, store, "preferences")
    if not read_ok then
        logger.warn("Kindle Smart Display: settings read failed", saved)
        self.persistence = nil
        return
    end
    local valid,dates=pcall(store.readSetting,store,"festive_birthdays")
    if valid then self.birthdays=birthdaySettings(dates) end
    if type(saved) ~= "table" then return end
    self.normal_theme=normalTheme(saved.theme)
    self.preview.theme=self.normal_theme
    for k, v in pairs(self.preview) do
        if type(v) == "boolean" and type(saved[k]) == "boolean" then self.preview[k] = saved[k] end
    end
    -- Migrate the old boolean preference without losing an explicit off setting.
    if saved.night_mode == "auto" or saved.night_mode == "day" or saved.night_mode == "night" then
        self.preview.night_mode = saved.night_mode
    elseif saved.night == false then
        self.preview.night_mode = "day"
    end
    self.preview.night = self.preview.night_mode == "auto"
    local b = saved.brightness
    if type(b) == "number" and b >= 0 and b <= 100 then
        self.preview.brightness = math.floor(b / 5 + 0.5) * 5
    end
    if ({[30]=true,[60]=true,[120]=true,[300]=true})[saved.timeout] then self.preview.timeout = saved.timeout end
    if ({[15]=true,[30]=true,[60]=true})[saved.interval] then self.preview.interval = saved.interval end
end

function DigitalClock:_savePanelSettings(key, value)
    if not self.persistence then return false end
    local ok, err = pcall(function()
        assert(self.persistence:saveSetting(key, value)~=false, "saveSetting failed")
        assert(self.persistence:flush()~=false, "flush failed")
    end)
    if not ok then logger.warn("Kindle Smart Display: save failed", err) end
    return ok
end

function DigitalClock:_savePreferences()
    -- Keep a snapshot, not the mutable preview table owned by the active UI.
    local snapshot={}
    for k,v in pairs(self.preview) do snapshot[k]=v end
    snapshot.theme=self.normal_theme or normalTheme(self.preview.theme)
    if self:_savePanelSettings("preferences",snapshot) then
        self.preferences_unsaved=false;return true
    end
    self.preferences_unsaved=true
    UIManager:show(InfoMessage:new{
        text="Não foi possível confirmar que a configuração foi salva. A alteração vale nesta sessão.",
        timeout=5})
    return false
end

function DigitalClock:_saveBirthday(id,value)
    if not themeSpec(id).birthday then return false end
    local clean=birthdaySettings(self.birthdays)
    if value then
        value=validBirthday(value)
        if not value then return false end
    end
    clean[id]=value
    if not self:_savePanelSettings("festive_birthdays",clean) then return false end
    self.birthdays=clean
    self:_syncSeasonalTheme()
    return true
end
function DigitalClock:_closeBirthdayDialog()
    local dialog=self.birthday_dialog
    self.birthday_dialog=nil
    if dialog then UIManager:close(dialog) end
end
function DigitalClock:_showBirthdayDialog(id)
    if self.birthday_dialog or not themeSpec(id).birthday then return end
    local InputDialog=require("ui/widget/inputdialog")
    local b=self.birthdays and self.birthdays[id]
    local dialog
    local function finish()
        if self.birthday_dialog~=dialog then return end
        self:_closeBirthdayDialog()
        self:_resetReturnTimer();self:_panelRedraw(true)
    end
    local function save(value)
        if self.birthday_dialog~=dialog or not self.panel_open or self.return_suspended then return end
        if not self:_saveBirthday(id,value) then
            UIManager:show(InfoMessage:new{text="Falha ao salvar a data local.",timeout=4});return
        end
        finish()
    end
    dialog=InputDialog:new{
        title=themeSpec(id).name.." — dia/mês (DD/MM)",
        input=b and string.format("%02d/%02d",b.day,b.month) or "",input_type="text",
        dismissable=false,
        buttons={{{text="Cancelar",id="close",callback=finish},
            {text="Remover",callback=function()save(nil) end},
            {text="Salvar",is_enter_default=true,callback=function()
                local date=parseBirthday(dialog:getInputText())
                if not date then UIManager:show(InfoMessage:new{text="Digite uma data válida no formato DD/MM.",timeout=4});return end
                save(date)
            end}}},
    }
    self.birthday_dialog=dialog
    self:_cancelReturnTimer()
    UIManager:show(dialog);dialog:onShowKeyboard()
end

-- Apply visuals only. All device/scene preferences are kept in the same snapshot.
function DigitalClock:_selectTheme(id)
    if themeSpec(id).id~=id or not self.panel_open or self.return_suspended then return false end
    local selected=themeSpec(id)
    local now=os.date("*t")
    self.normal_theme=self.normal_theme or normalTheme(self.preview.theme)
    local changed=not selected.festive and self.normal_theme~=id
    if not selected.festive then self.normal_theme=id end
    -- Manual inspection/override is valid only today and never saved as the default.
    self.seasonal_override_day=civilDateKey(now)
    self.seasonal_override_theme=id
    self:_syncSeasonalTheme(now)
    if changed then self:_savePreferences() end
    self.theme_picker=false
    self.festive_picker=false
    self.settings_menu=nil
    self.settings_open=false
    self.page=1
    self:_resetReturnTimer()
    self:_panelRedraw(true)
    return true
end

function DigitalClock:_preferencesStatus()
    if not self.persistence then return "Configurações indisponíveis" end
    if self.preferences_unsaved then return "Não salvo · Toque para tentar" end
    return "Preferências salvas automaticamente"
end

-- The panel uses percentages; KOReader uses the device's native light steps.
-- Keep the requested percentage in the persistent preferences (hardware rounds it).
function DigitalClock:_applyFrontlight(percent)
    local ok, err = pcall(function()
        local powerd = self.powerd
        assert(Device:hasFrontlight() and powerd, "frontlight unavailable")
        local max = tonumber(powerd.fl_max)
        local min = tonumber(powerd.fl_min) or 0
        assert(max and max > 0 and max >= min, "invalid frontlight range")
        assert(type(percent) == "number" and percent >= 0 and percent <= 100,
            "invalid brightness percentage")
        if percent == 0 then
            powerd:turnOffFrontlight()
        else
            local native = math.max(1, min, math.floor(max * percent / 100 + 0.5))
            powerd:setIntensity(math.min(max, native))
        end
        if powerd.updateResumeFrontlightState then
            powerd:updateResumeFrontlightState()
        end
        -- Check KOReader's reported state, not a claim of physical measurement.
        local actual = powerd:frontlightIntensity()
        local expected = percent == 0 and 0 or
            math.min(max, math.max(1, min, math.floor(max * percent / 100 + 0.5)))
        assert(type(actual) == "number" and actual == expected,
            "frontlight state differs from request")
    end)
    if not ok then logger.warn("Kindle Smart Display: frontlight failed", err) end
    return ok
end

-- Frontlight rules are independent from the display theme and LED controllers.
-- Use the existing local solar calculation, existing weather cache and minute tick.
local LIGHT_EVENING=21*60
local LIGHT_TWILIGHT=90
local LIGHT_LOW,LIGHT_HIGH=10,30
local LIGHT_WEATHER_MAX_AGE=60*60
local LIGHT_IDLE=30

local function lightNight(now,rise)
    local minute=now.hour*60+now.min
    return minute>=LIGHT_EVENING or minute<rise
end

local function lightOvercast(code)
    -- WMO: overcast, fog, drizzle, rain, snow and thunderstorm.
    -- Partly cloudy (1/2) alone does not trigger the boost.
    return code==3 or code==45 or code==48
        or (code and ((code>=51 and code<=57) or (code>=61 and code<=67)
        or (code>=71 and code<=77) or (code>=80 and code<=86)
        or (code>=95 and code<=99)))
end

function DigitalClock:_lightCloudy(epoch)
    local stamp=self.forecast_stamp
    local code=tonumber(self.forecast and self.forecast.current and self.forecast.current[3])
    if not stamp or epoch<stamp or epoch-stamp>LIGHT_WEATHER_MAX_AGE or not code then
        self.light_cloud_stamp,self.light_cloudy,self.light_clear_count=nil,false,0
        return false
    end
    -- A dark report acts immediately. Two distinct fresh non-dark observations
    -- are required to lower the light again before sunset.
    if self.light_cloud_stamp~=stamp then
        self.light_cloud_stamp=stamp
        if lightOvercast(code) then
            self.light_cloudy,self.light_clear_count=true,0
        else
            self.light_clear_count=(self.light_clear_count or 0)+1
            if self.light_clear_count>=2 then self.light_cloudy=false end
        end
    end
    return self.light_cloudy==true
end

function DigitalClock:_autoLightTarget(now,epoch)
    local rise,set=self:_solarTimes(now)
    local minute=now.hour*60+now.min
    local cloudy=self:_lightCloudy(epoch)
    if lightNight(now,rise) then
        return self.light_boost and LIGHT_HIGH or LIGHT_LOW
    end
    if minute>=set then return LIGHT_HIGH end
    if minute>=set-LIGHT_TWILIGHT and cloudy then return LIGHT_HIGH end
    return LIGHT_LOW
end

function DigitalClock:_cancelLightBoost()
    if self.light_boost then UIManager:unschedule(self.light_boost);self.light_boost=nil end
end

function DigitalClock:_cancelLightRamp()
    if self.light_ramp then UIManager:unschedule(self.light_ramp);self.light_ramp=nil end
    self.light_target=nil
end

function DigitalClock:_cancelAutoLight()
    self:_cancelLightBoost()
    self:_cancelLightRamp()
end

function DigitalClock:_lightActive()
    return self.panel_open and not self.return_suspended and self.preview and self.preview.brightness_auto
end

function DigitalClock:_refreshLightSetting()
    -- The frontlight itself needs no E-Ink refresh. Only the visible slider
    -- and requested percentage need updating at the end of the transition.
    if not self.panel_open or self.return_suspended or not self.settings_open then return end
    local classic=self.preview and (self.preview.theme and self.preview.theme~="editorial")
    if classic and (self.settings_menu or self.theme_picker) then return end
    local sx,sy=self.dimen.w/1024,self.dimen.h/758
    local x0,y0=math.floor((classic and 27 or 34)*sx),math.floor((classic and 350 or 518)*sy)
    local x1,y1=math.ceil((classic and 997 or 991)*sx),math.ceil((classic and 526 or 606)*sy)
    UIManager:setDirty(self,"ui",Geom:new{x=(self.dimen.x or 0)+x0,y=(self.dimen.y or 0)+y0,w=x1-x0,h=y1-y0})
end

function DigitalClock:_setLightPercent(percent)
    if self:_applyFrontlight(percent) then
        self.frontlight_percent=percent
        return true
    end
    return false
end

function DigitalClock:_setAutoLightTarget(target)
    if not self:_lightActive() then return end
    if self.light_ramp and self.light_target==target then return end
    self:_cancelLightRamp()
    if self.frontlight_percent==target then return end
    -- First application after opening/resuming is immediate; normal transitions
    -- use at most one 5-point step per 0.2s, with no persistent writes.
    if self.frontlight_percent==nil then
        self:_setLightPercent(target)
        self:_refreshLightSetting()
        return
    end
    self.light_target=target
    local callback
    callback=function()
        if self.light_ramp~=callback then return end
        if not self:_lightActive() then self:_cancelLightRamp();return end
        local current=self.frontlight_percent
        local next_value=current<target and math.min(current+5,target) or math.max(current-5,target)
        local applied=self:_setLightPercent(next_value)
        if not applied then self.frontlight_percent=nil end
        if not applied or next_value==target then
            self:_cancelLightRamp()
            self:_refreshLightSetting()
        else
            UIManager:scheduleIn(0.2,callback)
        end
    end
    self.light_ramp=callback
    callback()
end

function DigitalClock:_syncAutoLight(now,epoch)
    if not self:_lightActive() then return end
    now=now or os.date("*t")
    epoch=epoch or os.time()
    local rise=self:_solarTimes(now)
    if not lightNight(now,rise) then self:_cancelLightBoost() end
    self:_setAutoLightTarget(self:_autoLightTarget(now,epoch))
end

function DigitalClock:_brightnessActivity()
    if not self:_lightActive() then return end
    local now=os.date("*t")
    local rise=self:_solarTimes(now)
    if not lightNight(now,rise) then return end
    self:_cancelLightBoost()
    local callback
    callback=function()
        if self.light_boost~=callback then return end
        self.light_boost=nil
        self:_syncAutoLight()
    end
    self.light_boost=callback
    UIManager:scheduleIn(LIGHT_IDLE,callback)
    self:_syncAutoLight(now)
end

function DigitalClock:_restoreWeatherCache()
    if not self.persistence then return end
    local ok,cached=pcall(self.persistence.readSetting,self.persistence,"weather_cache")
    if not ok then logger.warn("Kindle Smart Display: weather cache read failed",cached);return end
    if type(cached) ~= "table" or type(cached.payload) ~= "string"
        or type(cached.stamp) ~= "number" or cached.stamp <= 0
        or cached.stamp > os.time() or #cached.payload > 65536 then return end
    local code, label = (cached.payload:match("^[^\n]+") or ""):match("^(%d+)\t(.+)$")
    if not code or not label then return end
    if not self:_parseForecast(cached.payload,cached.stamp) then return end
    self.weather_last, self.weather_last_code = label, tonumber(code)
    self:_setWeatherText(label .. " (ant.)", self.weather_last_code)
end

function DigitalClock:showClock()
    startup_decided = true -- Manual opening also consumes this session’s startup.
    logger.dbg("Showing flip clock")

    -- Refresh dimensions every time the clock opens. The orientation may
    -- have changed after the plugin module was first loaded.
    self.dimen = Screen:getSize()
    if self.panel_open then return end
    if self.dimen.w <= self.dimen.h then
        UIManager:show(InfoMessage:new{text="Selecione a orientação horizontal do KOReader antes de abrir o painel."})
        return
    end
    self.panel_open = true
    self.page, self.settings_open, self.theme_picker = 1, false, false
    self.festive_picker=false
    self.settings_menu=nil
    self.return_suspended = false
    self:_cancelReturnTimer()
    self.lights = {{name="Cabeceira"},{name="Mesa"},{name="Parede"}}
    self.scene = 0
    self.magic_status, self.magic_results = "Somente leitura", {}
    self:_loadPanelPreferences()
    self:_syncSeasonalTheme(nil,true)
    self:_loadMagicRegistry()
    self:_loadMagicScenes()
    self:_loadWolDevice()
    self:_updateNightTheme()
    self.forecast, self.forecast_stamp = nil, nil
    if Device:isTouchDevice() then
        self.ges_events.TapClose = nil
        for name, gesture in pairs({PanelTap="tap", PanelSwipe="swipe", PanelHold="hold"}) do
            self.ges_events[name] = {GestureRange:new{ges=gesture, range=Geom:new{x=0,y=0,w=self.dimen.w,h=self.dimen.h}}}
        end
    end

    -- One lightweight child preserves the InputContainer size/ownership contract.
    -- The custom painter is the only visual renderer; no duplicate clock widget tree.
    self[1] = FrameContainer:new{
        background=Blitbuffer.COLOR_WHITE,bordersize=0,padding=0,
        Widget:new{dimen=Geom:new{w=self.dimen.w,h=self.dimen.h}},
    }
    self.covers_fullscreen=true
    self.last_digit_time=os.date("%H%M")
    self.visual_weather_text=WEATHER_CITY .. " | Consultando previsão..."
    self.visual_layout_key="1:false:"..tostring(self.night_active)
    if self.preview.theme~="classic" then self.visual_layout_key=self.visual_layout_key..":"..self.preview.theme end
    self.visual_painter_cache=nil
    self.visual_stats={started=os.time(),paints=0,cpu_samples=0,cpu_sum=0,cpu_peak=0}
    self.visual_partial_ticks=0
    self.visual_header_key,self.visual_weather_key=nil,nil
    self.visual_forecast_tick_key=nil
    self:_updateClockRegions()
    self.powerd = Device:getPowerDevice()
    self:_cancelAutoLight()
    self.frontlight_percent=nil
    self.light_cloud_stamp,self.light_cloudy,self.light_clear_count=nil,false,0
    if not self.preview.brightness_auto then self:_setLightPercent(self.preview.brightness) end

    UIManager:show(self, "full")
    self:_pauseAutoSuspend()
    self:setupAutoRefreshTime()
    if not self:_applyWifi(self.preview.wifi, false) then
        self:_queueWeather(self:_weatherDelay())
    end
end

function DigitalClock:_updateClockRegions()
    local theme=self:_themeSpec()
    local function visualRegion(bounds)
        local y,h=bounds[1],bounds[2]
        local top=math.floor(y*self.dimen.h/758)
        return Geom:new{x=self.dimen.x or 0,y=(self.dimen.y or 0)+top,
            w=self.dimen.w,h=math.ceil((y+h)*self.dimen.h/758)-top}
    end
    self.weather_dimen=visualRegion(theme.weather)
    self.date_dimen=visualRegion(theme.date)
end

function DigitalClock:_setWeatherText(text, code)
    if not self.panel_open then return end
    local first, second = text:match("^(.-) | Mín (.*)$")
    if first then text = first .. "\nMín. " .. second:gsub("Máx ", "Máx. ") end
    self.visual_weather_text=text
    if self.settings_open then return end
    if self.page==1 then UIManager:setDirty(self,"ui",self.weather_dimen)
    elseif self.page==3 or self.page==4 then UIManager:setDirty(self,"ui",self.dimen) end
end

-- The OTA installer has its own independent worker and is never terminated here.
-- These are read-only climate/alert/ICMP jobs. Poll the pipe while the child is alive,
-- validate its complete frame, and reap with WNOHANG; no blocking waits on the UI thread.
function DigitalClock:_startReadWorker(kind, fn, limit)
    self.read_workers=self.read_workers or {}
    if self.read_workers[kind] then return false end
    local ok,ffi,bit=pcall(function()
        require("ffi/posix")
        return require("ffi"),require("bit")
    end)
    if not ok then return false end
    local C=ffi.C
    local launched,pid,fd=pcall(ffiUtil.runInSubProcess,function(_,write_fd)
        local pass,res=pcall(fn)
        if not pass or type(res)~="string" or #res>limit then res="ERROR" end
        ffiUtil.writeToFD(write_fd,tostring(#res)..":"..res,true)
    end,true)
    if not launched or type(pid)~="number" or pid<=1 or type(fd)~="number" or fd<0 then return false end
    local job={pid=pid,fd=fd,ffi=ffi,C=C,limit=limit+16,parts={},size=0}
    self.read_workers[kind]=job
    local configured=pcall(function()
        local flags=tonumber(C.fcntl(fd,C.F_GETFL))
        assert(flags>=0 and C.fcntl(fd,C.F_SETFL,ffi.cast("int",bit.bor(flags,C.O_NONBLOCK)))==0)
        job.buffer=ffi.new("char[4096]")
        job.status=ffi.new("int[1]")
    end)
    if not configured then self:_retireReadWorker(kind);return false end
    return pid,fd
end

function DigitalClock:_retireReadWorker(kind)
    local job=self.read_workers and self.read_workers[kind]
    if not job or job.retired then return end
    job.retired=true
    if job.fd then pcall(job.C.close,job.fd);job.fd=nil end
    job.parts=nil
    local function reap()
        if self.read_workers[kind]~=job then return end
        -- A PID is never signalled once collected. The individual signal also
        -- covers cancellation before the forked child creates its process group.
        local ok,r,err=pcall(function()
            local st=job.status or job.ffi.new("int[1]")
            local r=tonumber(job.C.waitpid(job.pid,st,job.C.WNOHANG))
            return r,job.ffi.errno()
        end)
        if job.reaped or (ok and (r==job.pid or (r==-1 and err==10))) then
            self.read_workers[kind]=nil
            return
        end
        if ok and r==0 and not job.signalled then
            job.signalled=true
            pcall(job.C.kill,-job.pid,9)
            pcall(job.C.kill,job.pid,9)
        end
        -- At most one retired job per kind; never pile up new workers.
        UIManager:scheduleIn(1,reap)
    end
    if job.reaped then self.read_workers[kind]=nil else reap() end
end

function DigitalClock:_pollReadWorker(kind)
    local job=self.read_workers and self.read_workers[kind]
    if not job or job.retired then return true,nil end
    local ok,done,payload=pcall(function()
        local C,ffi=job.C,job.ffi
        if not job.eof then
            -- Bounded work per UI tick, even for a continuously writing process.
            for _=1,4 do
                local n=tonumber(C.read(job.fd,job.buffer,4096))
                local err=ffi.errno()
                if n==0 then job.eof=true;break end
                if n<0 then
                    if err==11 or err==4 then break end -- EAGAIN/EINTR (Linux)
                    error("pipe read")
                end
                job.size=job.size+n
                assert(job.size<=job.limit)
                job.parts[#job.parts+1]=ffi.string(job.buffer,n)
            end
        end
        if not job.reaped then
            local r=tonumber(C.waitpid(job.pid,job.status,C.WNOHANG))
            local err=ffi.errno()
            if r==job.pid then job.reaped=true;job.success=tonumber(job.status[0])==0
            elseif r==-1 and err==10 then job.reaped=true;job.success=false
            elseif r~=0 and not (r==-1 and err==4) then error("waitpid") end
        end
        if not (job.eof and job.reaped) then return false end
        local raw=table.concat(job.parts)
        local count,body=raw:match("^(%d+):(.*)$")
        if not job.success or not count or #count>6 or tonumber(count)~=#body or #body>job.limit-16 then return true,nil end
        return true,body
    end)
    if not ok then self:_retireReadWorker(kind);return true,nil end
    if done then self:_retireReadWorker(kind);return true,payload end
    return false
end

function DigitalClock:_cancelWeather()
    if self.autoRefreshWeather then UIManager:unschedule(self.autoRefreshWeather) end
    if self.pollWeather then UIManager:unschedule(self.pollWeather) end
    if self.weather_pid then
        self:_retireReadWorker("weather")
        self.weather_pid, self.weather_fd = nil, nil
    end
end

-- KOReader owns the radio and network events; never use shell Wi-Fi commands.
function DigitalClock:_networkManager()
    local ok, mgr = pcall(require, "ui/network/manager")
    if ok and mgr then return mgr end
    return nil
end

function DigitalClock:_wifiState()
    local mgr = self:_networkManager()
    if not mgr then return nil end
    local ok, on = pcall(mgr.isWifiOn, mgr)
    if ok and type(on)=="boolean" then return on end
    return nil
end

function DigitalClock:_wifiConnected()
    local mgr = self:_networkManager()
    if not mgr then return nil end
    local ok, connected = pcall(mgr.isConnected, mgr)
    if ok and type(connected)=="boolean" then return connected end
    return nil
end

function DigitalClock:_weatherInterval()
    return (tonumber(self.preview.interval) or 30)*60
end

function DigitalClock:_queueWeather(delay)
    if not self.autoRefreshWeather then return end
    UIManager:unschedule(self.autoRefreshWeather)
    if self.panel_open and not self.return_suspended and self.preview.wifi and not self.weather_pid then
        UIManager:scheduleIn(math.max(1,delay or 1),self.autoRefreshWeather)
    end
end

function DigitalClock:_weatherDelay()
    if self.preview.eco and self.forecast_stamp then
        local age = os.time()-self.forecast_stamp
        if age>=0 and age<self:_weatherInterval() then
            return self:_weatherInterval()-age
        end
    end
    return 1
end

function DigitalClock:_markWeatherOffline()
    local text = self.weather_last and (self.weather_last .. " (ant.)")
        or (WEATHER_CITY .. " | Previsão indisponível")
    self:_setWeatherText(text, self.weather_last_code)
end

function DigitalClock:_applyWifi(wanted, interactive)
    local mgr = self:_networkManager()
    local state = self:_wifiState()
    if not mgr or state==nil then
        logger.warn("Kindle Smart Display: Wi-Fi state unavailable")
        return false
    end
    if not wanted then
        self:_cancelMagicRefresh();self:_invalidateMagicStates()
        self:_cancelMagicScan()
        self:_cancelWeather()
        self:_cancelAlerts()
        self.alert_failed=true
        self:_markWeatherOffline()
        self.wifi_waits = 0
    end
    if state==wanted and not (not wanted and mgr.pending_connection) then
        if wanted then
            self.wifi_waits = self:_wifiConnected()==false and 15 or 0
            self:_queueWeather(self:_weatherDelay())
            self:_queueAlerts(8)
        end
        return true
    end
    if wanted and mgr.pending_connection then
        self.wifi_waits = 15
        self:_queueWeather(2)
        self:_queueAlerts(8)
        return true
    end
    local ok, result
    if wanted then
        ok, result = pcall(mgr.enableWifi,mgr,nil,interactive==true)
        if ok and result~=false then
            self.wifi_waits = 15 -- bounded connection polling, no recursive enable calls
            self:_queueWeather(2)
            self:_queueAlerts(8)
        end
    else
        ok, result = pcall(mgr.disableWifi,mgr,nil,interactive==true)
    end
    if not ok or result==false then
        logger.warn("Kindle Smart Display: Wi-Fi change failed",result)
        return false
    end
    return true
end

-- Read-only LAN discovery. Never send lighting or configuration commands.
local function parseMagicHomeReply(payload, sender)
    if type(payload) ~= "string" or #payload > 512 then return nil end
    payload = payload:gsub("[\r\n%z]+$", "")
    local ip, mac, model = payload:match("^([%d.]+),([%x:%-]+),([^,]+)$")
    if not ip or ip ~= sender then return nil end
    local a,b,c,d = ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a or tonumber(a)>255 or tonumber(b)>255 or tonumber(c)>255 or tonumber(d)>255 then return nil end
    mac = mac:gsub("[:%-]", ""):upper()
    if #mac ~= 12 or not mac:match("^%x+$") then return nil end
    -- Treat the label as untrusted identification, not a confirmed model.
    if #model > 64 or not model:match("^[%w%._%-%s]+$") or model:find("[%c]") then return nil end
    return {ip=ip, mac=mac, model=model}
end

function DigitalClock:_cancelMagicScan()
    self:_cancelMagicTCPScan()
    if self.magic_poll then UIManager:unschedule(self.magic_poll); self.magic_poll=nil end
    if self.magic_udp then pcall(self.magic_udp.close,self.magic_udp); self.magic_udp=nil end
    if self.magic_status=="Buscando..." then self.magic_status="Busca cancelada · Simulação" end
end

function DigitalClock:_showMagicResults()
    local results = self.magic_results or {}
    local lines = {"Magic Home — descoberta local", "Dispositivos encontrados: "..#results, ""}
    for i,v in ipairs(results) do
        lines[#lines+1]=i..". IP: "..v.ip.."\nMAC: "..v.mac.."\nIdentificação: "..v.model.."\n"
    end
    if #results==0 then lines[#lines+1]="Nenhuma resposta válida. Confira se o Kindle e as controladoras estão na mesma rede Wi-Fi, com as fitas energizadas. A ausência de resposta não prova incompatibilidade." end
    lines[#lines+1]="\nSomente identificação. Nenhuma fita foi acionada."
    local message=table.concat(lines,"\n")
    local ok,viewer=pcall(require,"ui/widget/textviewer")
    if ok then
        local built,widget=pcall(function() return viewer:new{title="Dispositivos encontrados",text=message,width=math.floor(self.dimen.w*0.9),height=math.floor(self.dimen.h*0.9)} end)
        if built and widget then UIManager:show(widget); return end
    end
    UIManager:show(InfoMessage:new{text=message})
end

-- Read-only TCP state query; no IP addresses are embedded or persisted.
local function privateMagicIP(ip)
    if type(ip)~="string" then return nil end
    ip=ip:match("^%s*(.-)%s*$")
    local a,b,c,d=ip:match("^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
    if not a then return nil end
    a,b,c,d=tonumber(a),tonumber(b),tonumber(c),tonumber(d)
    if a>255 or b>255 or c>255 or d>255 or d==0 or d==255 then return nil end
    if not (a==10 or (a==172 and b>=16 and b<=31) or (a==192 and b==168)) then return nil end
    return string.format("%d.%d.%d.%d",a,b,c,d)
end

local function decodeMagicState(data)
    if type(data)~="string" or #data~=14 or data:byte(1)~=0x81 then return nil,"Formato de resposta desconhecido" end
    local sum=0
    for i=1,13 do sum=(sum+data:byte(i))%256 end
    if sum~=data:byte(14) then return nil,"Checksum incorreto" end
    local p=data:byte(3)
    if p~=0x23 and p~=0x24 then return nil,"Estado de energia desconhecido" end
    local hex={}
    for i=1,14 do hex[i]=string.format("%02X",data:byte(i)) end
    return {model=data:byte(2),on=p==0x23,r=data:byte(7),g=data:byte(8),b=data:byte(9),mode=data:byte(4),hex=table.concat(hex,"-")}
end

-- Cooperative TCP query or explicitly authorized write: no fork, sleep or blocking timeout.
-- Each poll performs at most one connect/send/receive attempt. Close on every
-- outcome. Never resend a completed request, including after a timeout.
local function beginMagicQuery(ip,limit,packet,authorize)
    ip=privateMagicIP(ip)
    if not ip then return nil,"IPv4 inválido" end
    local tcp
    local ok,job=pcall(function()
        local socket=require("socket")
        tcp=assert(socket.tcp())
        assert(tcp:settimeout(0))
        local started=socket.gettime()
        return {tcp=tcp,socket=socket,ip=ip,started=started,deadline=started+limit,
            phase="connect",sent=0,received="",request=packet or string.char(0x81,0x8A,0x8B,0x96),
            write_only=packet~=nil,authorize=authorize}
    end)
    if not ok then if tcp then pcall(tcp.close,tcp) end;return nil,"Falha ao iniciar consulta" end
    return job
end
local function closeMagicQuery(job)
    if job and job.tcp then
        pcall(job.tcp.close,job.tcp)
        job.tcp=nil
    end
end
local function pollMagicQuery(job)
    if not job or not job.tcp then return true,nil,"Consulta encerrada" end
    local ok,done,state,err=pcall(function()
        local now=job.socket.gettime()
        if now<job.started or now>=job.deadline then return true,nil,"Tempo limite atingido" end
        local tcp=job.tcp
        if job.phase=="connect" then
            local connected,why=tcp:connect(job.ip,5577)
            if connected or why=="already connected" then job.phase="send"
            elseif why~="timeout" and why~="Operation already in progress" then return true,nil,tostring(why)
            else job.phase="connecting" end
            return false
        elseif job.phase=="connecting" then
            local _,writable,why=job.socket.select(nil,{tcp},0)
            if why and why~="timeout" then return true,nil,tostring(why) end
            if writable and #writable>0 then
                local connected,reason=tcp:connect(job.ip,5577)
                if connected or reason=="already connected" then job.phase="send"
                elseif reason~="timeout" and reason~="Operation already in progress" then return true,nil,tostring(reason) end
            end
            return false
        elseif job.phase=="send" then
            if job.write_only then
                if not job.authorize then return true,nil,"Escrita sem autorização" end
                local allowed,reason=job.authorize()
                if not allowed then return true,nil,reason or "Comando cancelado" end
            end
            local last,why,partial=tcp:send(job.request,job.sent+1)
            local n=last or partial or job.sent
            if type(n)~="number" or n<job.sent or n>#job.request then return true,nil,"Envio inválido" end
            job.sent=n
            if n==#job.request then
                if job.write_only then return true,true end
                job.phase="receive"
            elseif why~="timeout" then return true,nil,tostring(why) end
            return false
        elseif job.phase=="receive" then
            local data,why,partial=tcp:receive(14-#job.received)
            job.received=job.received..(data or partial or "")
            if #job.received==14 then
                local parsed,reason=decodeMagicState(job.received)
                return true,parsed,reason
            end
            if #job.received>14 or why~="timeout" then return true,nil,"Resposta incompleta: "..tostring(why) end
            return false
        end
        return true,nil,"Fase inválida"
    end)
    if not ok then closeMagicQuery(job);return true,nil,"Falha TCP" end
    if done then closeMagicQuery(job) end
    return done,state,err
end

function DigitalClock:_showMagicIPDialog()
    if self.magic_operation then return end
    self:_cancelMagicRefresh();self:_cancelMagicScan()
    if not self.preview.wifi or self:_wifiState()==false then
        UIManager:show(InfoMessage:new{text="Conecte o Kindle à rede Wi-Fi local.",timeout=4});return
    end
    local InputDialog=require("ui/widget/inputdialog")
    local dialog
    local function close()
        if self.magic_wizard~=dialog then return false end
        self:_closeMagicWizard();self:_resetReturnTimer();return true
    end
    dialog=InputDialog:new{
        title="Consultar IP — Magic Home",input=self.magic_last_ip or "",input_type="text",
        buttons={{{text="Cancelar",id="close",callback=function() if close() then self:_refreshMagicAfterInteraction() end end},
        {text="Consultar",is_enter_default=true,callback=function()
            if self.magic_wizard~=dialog or not self:_magicVisible() then return end
            local ip=privateMagicIP(dialog:getInputText())
            if not ip then UIManager:show(InfoMessage:new{text="Digite um IPv4 privado válido.",timeout=3});return end
            if not close() then return end
            self.magic_last_ip=ip -- RAM only; never included in the OTA payload or persisted.
            self:_startMagicOperation(function()
            local state,err=self:_magicReadOperationQuery(ip,5)
            local message
            if state then
                self.magic_status="Consulta TCP OK"
                message=string.format("IP: %s\nTCP: 5577\nResposta: 14 bytes\nChecksum: OK\nModelo: 0x%02X\nEstado: %s\nRGB: %d / %d / %d\n\n%s\n\nConsulta somente. Nenhuma fita acionada.",ip,state.model,state.on and "Ligada" or "Desligada",state.r,state.g,state.b,state.hex)
            else
                self.magic_status="Consulta TCP falhou"
                message="IP: "..ip.."\nFalha: "..tostring(err).."\nConfira a rede local e o IP. Nenhuma fita acionada."
            end
            self:_resetReturnTimer();self:_panelRedraw()
            UIManager:show(InfoMessage:new{text=message})
            end)
        end}}},
    }
    self.magic_wizard=dialog;self:_cancelReturnTimer()
    UIManager:show(dialog);dialog:onShowKeyboard()
end


-- Local registry only. MAC is owner-entered metadata, not authenticated by TCP.
local function magicMAC(value)
    if type(value)~="string" then return nil end
    value=value:gsub("[:-]", ""):upper()
    if #value~=12 or not value:match("^%x+$") or value=="000000000000" or value=="FFFFFFFFFFFF" then return nil end
    return value
end
local function magicEntry(text)
    if type(text)~="string" then return nil end
    local ip,mac=text:match("^%s*([%d.]+)%s*[,; ]%s*([%x:%-]+)%s*$")
    ip,mac=privateMagicIP(ip),magicMAC(mac)
    if not ip or not mac then return nil end
    return {ip=ip,mac=mac}
end
local function cleanMagicRegistry(saved)
    local out,ips,macs={},{},{}
    if type(saved)~="table" then return out end
    for i=1,3 do
        local v=saved[tostring(i)]
        if type(v)=="table" then
            local ip,mac=privateMagicIP(v.ip),magicMAC(v.mac)
            if ip and not ips[ip] and (not mac or not macs[mac]) then
                out[tostring(i)]={ip=ip,mac=mac};ips[ip]=true;if mac then macs[mac]=true end
            end
        end
    end
    return out
end
function DigitalClock:_loadMagicRegistry()
    local saved
    if self.persistence then
        local ok,v=pcall(self.persistence.readSetting,self.persistence,"magic_registry_v1")
        if ok then saved=v end
    end
    self.magic_registry=cleanMagicRegistry(saved)
    self.magic_registry_saved=self.magic_registry
    self.magic_recovery_scan=nil
    self:_invalidateMagicStates()
end
function DigitalClock:_invalidateMagicStates()
    for i,l in ipairs(self.lights or {}) do
        l.on=nil;l.level=nil;l.checked=nil;l.magic_state=nil;l.last_error=nil
        l.status=self.magic_registry and self.magic_registry[tostring(i)] and "A consultar" or "Toque para cadastrar"
    end
end
-- A read pass is independent of the serialized, authorized write operation.
function DigitalClock:_cancelMagicRead()
    if self.magic_next_read then UIManager:unschedule(self.magic_next_read);self.magic_next_read=nil end
    if self.magic_refresh then UIManager:unschedule(self.magic_refresh);self.magic_refresh=nil end
    for _,pending in pairs(self.magic_refresh_jobs or {}) do closeMagicQuery(pending.job) end
    self.magic_refresh_jobs=nil
end
function DigitalClock:_cancelMagicRefresh()
    self:_cancelMagicOperation()
    self:_cancelMagicRead()
end
function DigitalClock:_magicVisible()
    return self.panel_open and not self.return_suspended and self.page==2 and not self.settings_open
end
function DigitalClock:_magicOnline()
    return self.preview and self.preview.wifi and self:_wifiState()~=false
end
function DigitalClock:_applyMagicReading(i,state,err)
    local l=self.lights[i];l.on=nil;l.level=nil;l.checked=nil;l.magic_state=nil
    if state and state.model==0x33 then
        l.on=state.on;l.checked=os.date("%H:%M");l.magic_state=state;l.last_error=nil
        -- Relative RGB channel amplitude only, not an independent brightness readback.
        if state.on and state.mode==0x61 then l.level=math.floor(math.max(state.r,state.g,state.b)*100/255+0.5) end
        if not state.on then l.level=0 end
        l.status=(state.on and "Ligada" or "Desligada").." · "..l.checked
    else
        l.status=state and "Modelo diferente" or "Indisponível"
        l.last_error=err
    end
end
local magicPowerIdentity
-- Poll at most three independent read-only sockets on the same scheduler tick.
-- A disconnected controller no longer delays discovery of the other two.
local function magicDisplayKey(light)
    return tostring(light.on)..":"..tostring(light.level)..":"..(light.on==nil and (light.status or "") or "")
end
function DigitalClock:_queueMagicRead()
    if self.magic_next_read then UIManager:unschedule(self.magic_next_read);self.magic_next_read=nil end
    if not self:_magicVisible() then return end
    local callback
    callback=function()
        if self.magic_next_read~=callback then return end
        self.magic_next_read=nil
        if not self:_magicVisible() then return end
        if self.magic_operation or self.magic_refresh or self.magic_wizard or self.magic_udp or self.magic_tcp_poll or self.magic_poll then
            self:_queueMagicRead();return
        end
        self:_startMagicRefresh(true,true)
    end
    self.magic_next_read=callback
    UIManager:scheduleIn(30,callback)
end
function DigitalClock:_startMagicRefresh(preserve,quiet)
    if self.magic_operation or self.magic_wizard then return end
    self:_cancelMagicRead()
    self:_cancelMagicScan()
    if not self:_magicVisible() then return end
    local previous_scene=preserve and self.scene or 0
    if not preserve then self:_invalidateMagicStates();self.scene=0 end
    local total=0
    for i=1,3 do if self.magic_registry[tostring(i)] then total=total+1 end end
    if total==0 then self:_invalidateMagicStates();self.scene=0;self.magic_status="Use Cadastrar fitas";self:_panelRedraw();return end
    if not self:_magicOnline() then
        local changed=self.magic_status~="Wi-Fi indisponível"
        self:_invalidateMagicStates();self.scene=0
        for i,l in ipairs(self.lights) do if self.magic_registry[tostring(i)] then l.status="Wi-Fi indisponível" end end
        self.magic_status="Wi-Fi indisponível"
        if changed or not quiet then self:_panelRedraw() end
        self:_queueMagicRead();return
    end
    if not quiet then self.magic_status="Consultando estados" end
    local jobs,registry={},{}
    local remaining,good=0,0
    local opened=false
    for i=1,3 do registry[i]=self.magic_registry[tostring(i)] end
    self.magic_refresh_jobs=jobs
    local callback
    callback=function()
        if self.magic_refresh~=callback or self.magic_refresh_jobs~=jobs then return end
        if not self:_magicVisible() then self:_cancelMagicRead();return end
        local canceled
        if not self:_magicOnline() then canceled="Consulta interrompida" end
        for i=1,3 do
            if self.magic_registry[tostring(i)]~=registry[i] then canceled="Cadastro alterado";break end
        end
        if canceled then
            self:_cancelMagicRead();self:_invalidateMagicStates();self.scene=0
            self.magic_status=canceled;self:_panelRedraw();self:_queueMagicRead();return
        end
        if not opened then
            -- Start deadlines after the first panel refresh, not before the
            -- E-Ink navigation waveform has had time to run.
            opened=true
            for i=1,3 do
                local entry=registry[i]
                if entry then
                    local job,err
                    if magicMAC(entry.mac) and entry.ip then job,err=beginMagicQuery(entry.ip,2.5)
                    elseif not magicMAC(entry.mac) then err="MAC ausente. Recadastre a fita."
                    else err="IP ainda não localizado" end
                    jobs[i]={job=job,entry=entry,error=err}
                    remaining=remaining+1
                end
            end
        end
        local changed={}
        for i=1,3 do
            local pending=jobs[i]
            if pending then
                local done,state,err=true,nil,pending.error
                if pending.job then done,state,err=pollMagicQuery(pending.job) end
                if done then
                    closeMagicQuery(pending.job);jobs[i]=nil;remaining=remaining-1
                    if state and state.model==0x33 then
                        local verified,why=magicPowerIdentity(pending.entry)
                        if not verified then state=nil;err=why end
                    end
                    local before=magicDisplayKey(self.lights[i])
                    self:_applyMagicReading(i,state,err)
                    if state and state.model==0x33 then good=good+1
                    elseif not magicMAC(pending.entry.mac) then self.lights[i].status="Recadastre MAC"
                    elseif err=="MAC não confirmado. Confira IP e recadastre." or err=="Rede local diferente" then
                        self.lights[i].status="Identidade não confirmada"
                    end
                    if before~=magicDisplayKey(self.lights[i]) then changed[#changed+1]=i end
                end
            end
        end
        if remaining==0 then
            self.magic_refresh=nil;self.magic_refresh_jobs=nil
            local scene=self.scene
            self.scene=(previous_scene~=0 and self:_magicSceneStillMatches(previous_scene)) and previous_scene or 0
            local status=good.."/3 OK · "..(good==3 and "controle ativo" or good==0 and "indisponível" or "controle parcial")
            local status_changed=status~=self.magic_status
            self.magic_status=status
            if not quiet then self:_redrawMagicReadings(changed,"flashui",scene~=self.scene)
            elseif #changed>0 or status_changed or scene~=self.scene then
                self:_redrawMagicReadings(changed,status_changed and "ui" or nil,scene~=self.scene)
            end
            if not self:_startMagicRecovery(not preserve) then self:_queueMagicRead() end;return
        end
        if #changed>0 then self:_redrawMagicReadings(changed,nil,false) end
        UIManager:scheduleIn(0.05,callback)
    end
    self.magic_refresh=callback
    -- Entry requests the existing full layout refresh. Readback after a
    -- command updates only the status strip and changed cards.
    if not quiet then
        if preserve then self:_redrawMagicReadings({},"ui",false) else self:_panelRedraw() end
    end
    UIManager:scheduleIn(0.05,callback)
end

-- One read-only pass after each completed interaction; never interrupt a wizard or scan.
function DigitalClock:_refreshMagicAfterInteraction()
    if not self:_magicVisible() or self.magic_operation or self.magic_refresh or self.magic_tcp_poll
        or self.magic_wizard or self.magic_udp or self.magic_poll then return end
    self:_startMagicRefresh(true)
end

function DigitalClock:_saveMagicRegistry(index,entry)
    local old=self.magic_registry_saved or self.magic_registry
    local next_registry=cleanMagicRegistry(old)
    if entry then
        for key,other in pairs(next_registry) do
            if key~=tostring(index) and (other.ip==entry.ip or other.mac==entry.mac) then return false end
        end
    end
    next_registry[tostring(index)]=entry
    if not self:_savePanelSettings("magic_registry_v1",next_registry) then
        -- Avoid leaving a failed write in the settings object's in-memory table.
        if self.persistence then pcall(self.persistence.saveSetting,self.persistence,"magic_registry_v1",old) end
        return false
    end
    self.magic_registry=next_registry;self.magic_registry_saved=next_registry
    self.magic_recovery_scan=nil
    return true
end
function DigitalClock:_showMagicRegistryDialog(index)
    if self.magic_operation then return end
    self:_cancelMagicRefresh();self:_cancelMagicScan();self:_resetReturnTimer()
    local key=tostring(index)
    local old=self.magic_registry[key]
    local InputDialog=require("ui/widget/inputdialog")
    local dialog
    local function close()
        if self.magic_wizard~=dialog then return false end
        self:_closeMagicWizard();self:_resetReturnTimer();return true
    end
    local function finish()
        if close() and self:_magicVisible() then self:_startMagicRefresh() end
    end
    local function notice(message)
        UIManager:show(InfoMessage:new{text=message,timeout=4})
    end
    dialog=InputDialog:new{
        title=self.lights[index].name.." — IP, MAC (12 dígitos hex.)",
        input=old and ((old.ip or old.last_ip or "")..", "..(old.mac or "")) or "",input_type="text",
        buttons={{{text="Cancelar",id="close",callback=finish},
        {text="Remover",callback=function()
            if self.magic_wizard~=dialog or not self:_magicVisible() or self.magic_registry[key]~=old then return end
            if not self:_saveMagicRegistry(index,nil) then notice("Falha ao salvar cadastro.");return end
            finish()
        end},
        {text="Localizar IP",callback=function()
            if self.magic_wizard~=dialog or not self:_magicVisible() then return end
            if close() then self:_locateMagicIP(index) end
        end},
        {text="Salvar",is_enter_default=true,callback=function()
            if self.magic_wizard~=dialog or not self:_magicVisible() or self.magic_registry[key]~=old then return end
            local entry=magicEntry(dialog:getInputText())
            if not entry then notice("Digite IP privado, vírgula e MAC (12 caracteres hexadecimais).") ;return end
            for k,v in pairs(self.magic_registry_saved or self.magic_registry) do
                if k~=key and (entry.ip==v.ip or entry.mac==v.mac) then notice("IP ou MAC já cadastrado em outra fita.");return end
            end
            if not self:_magicOnline() then notice("Conecte o Kindle ao Wi-Fi local.");return end
            if not close() then return end
            self:_startMagicOperation(function()
            local state=self:_magicReadOperationQuery(entry.ip,5)
            if not state or state.model~=0x33 then notice("IP não respondeu como modelo 0x33. Cadastro não alterado.");return end
            local verified,why=magicPowerIdentity(entry)
            if not verified then notice((why or "Identidade não confirmada").." Cadastro não alterado.");return end
            if not self:_saveMagicRegistry(index,entry) then notice("Falha ao salvar cadastro.");return end
            self.scene=0;self:_invalidateMagicStates();self.magic_status="Cadastro atualizado";self:_panelRedraw()
            end)
        end}}},
    }
    self.magic_wizard=dialog;self:_cancelReturnTimer()
    UIManager:show(dialog);dialog:onShowKeyboard()
end

-- Local /24 discovery only. The kernel routing table is the source of the subnet;
-- never embed the owner's addresses or send probes outside the connected subnet.
local function magicSubnet()
    local file=io.open('/proc/net/route','r')
    if not file then return nil,'Tabela de rotas indisponível' end
    local routes={}
    local defaults={}
    for line in file:lines() do
        local iface,dest,gw,flags,mask=line:match('^(%S+)%s+(%x+)%s+(%x+)%s+(%x+)%s+%S+%s+%S+%s+%S+%s+(%x+)')
        local f=flags and tonumber(flags,16)
        if f and f%2==1 and iface~='lo' then
            if dest=='00000000' and gw~='00000000' then defaults[iface]=true end
            if gw=='00000000' and mask=='00FFFFFF' and #dest==8 and dest:sub(1,2)=='00' then
                local prefix=string.format('%d.%d.%d.',tonumber(dest:sub(7,8),16),tonumber(dest:sub(5,6),16),tonumber(dest:sub(3,4),16))
                if privateMagicIP(prefix..'1') then routes[#routes+1]={iface=iface,prefix=prefix} end
            end
        end
    end
    file:close()
    if #routes==1 then return routes[1] end
    local selected
    for _,r in ipairs(routes) do
        if defaults[r.iface] then
            if selected then return nil,'Mais de uma rede local possível' end
            selected=r
        end
    end
    return selected, selected and nil or 'Busca requer uma rota local IPv4 /24 identificável'
end
local function magicARP(route)
    local entries={}
    local file=io.open('/proc/net/arp','r')
    if not file then return entries end
    for line in file:lines() do
        local ip,flags,mac,iface=line:match('^(%S+)%s+%S+%s+(%S+)%s+(%S+)%s+%S+%s+(%S+)')
        local f=flags and tonumber(flags)
        if ip and iface==route.iface and ip:sub(1,#route.prefix)==route.prefix and privateMagicIP(ip)
            and f and math.floor(f/2)%2==1 then entries[ip]=magicMAC(mac) end
    end
    file:close()
    return entries
end
-- Wake-on-LAN is a single, owner-initiated local broadcast. No hardcoded
-- personal addresses, WAN destination, network scan, server, or credentials.
local function wolMac(value)
    if type(value)~="string" then return nil end
    value=value:match("^%s*(.-)%s*$")
    local mac=magicMAC(value)
    -- Reject multicast/broadcast, including group addresses.
    if not mac or tonumber(mac:sub(1,2),16)%2~=0 then return nil end
    return mac
end

local function wolPacket(mac)
    mac=wolMac(mac)
    if not mac then return nil end
    local bytes={}
    for i=1,12,2 do bytes[#bytes+1]=string.char(tonumber(mac:sub(i,i+1),16)) end
    return string.rep(string.char(255),6)..string.rep(table.concat(bytes),16)
end

local function cleanWolDevice(saved)
    if type(saved)~="table" then return nil end
    local mac=wolMac(saved.mac)
    if not mac then return nil end
    local ip
    if saved.ip~=nil and saved.ip~="" then
        ip=privateMagicIP(saved.ip)
        if not ip then return nil end
    end
    return {mac=mac,ip=ip}
end

local function parseWolDevice(value)
    if type(value)~="string" or #value>128 then return nil end
    local mac,ip=value:match("^%s*([%x:%-]+)%s*,%s*([%d.]+)%s*$")
    if mac then return cleanWolDevice({mac=mac,ip=ip}) end
    return cleanWolDevice({mac=value})
end

function DigitalClock:_loadWolDevice()
    local saved
    if self.persistence then
        local ok,v=pcall(self.persistence.readSetting,self.persistence,"wol_device_v1")
        if ok then saved=v end
    end
    self.wol_device=cleanWolDevice(saved)
    self.wol_menu_open=nil
    self.wol_boot_start=nil
    self.wol_status=nil
    self.wol_last_send=nil
end

function DigitalClock:_wolVisible()
    return self.panel_open and not self.return_suspended and self.page==5 and not self.settings_open
end

function DigitalClock:_wolRoute()
    if not self.preview or not self.preview.wifi or self:_wifiState()~=true then return nil,"Conecte o Kindle ao Wi-Fi local" end
    local route=magicSubnet()
    if not route then return nil,"Rede IPv4 local não identificada" end
    return route
end

function DigitalClock:_wolStatus(message)
    if self.wol_status==message then return end
    self.wol_status=message
    if self:_wolVisible() and not self.wol_dialog then
        local sx,sy=self.dimen.w/1024,self.dimen.h/758
        local classic=self.preview and (self.preview.theme and self.preview.theme~="editorial")
        if classic and self.wol_menu_open then return end
        local x,y=math.floor(255*sx),math.floor((classic and 354 or 283)*sy)
        UIManager:setDirty(self,"ui",Geom:new{
            x=(self.dimen.x or 0)+x,y=(self.dimen.y or 0)+y,
            w=math.ceil((classic and 625 or 720)*sx)-x,h=math.ceil((classic and 406 or 326)*sy)-y})
    end
end

function DigitalClock:_cancelWolProbe()
    if self.wol_poll then UIManager:unschedule(self.wol_poll);self.wol_poll=nil end
    if self.wol_pid then
        self.wol_pid,self.wol_fd=nil,nil
        self:_retireReadWorker("wol")
    end
end

function DigitalClock:_cancelWolNext()
    if self.wol_next then UIManager:unschedule(self.wol_next);self.wol_next=nil end
end

function DigitalClock:_cancelWolMonitor()
    self.wol_menu_open=nil
    self:_cancelWolNext();self:_cancelWolProbe()
    -- A navigation change doesn't cancel the physical boot request.
    self.wol_misses=0
    self.wol_status=nil
    self.wol_confirmed_at=nil
end

function DigitalClock:_wolBooting()
    local age=self.wol_boot_start and os.time()-self.wol_boot_start
    if age and age>=0 and age<60 then return true end
    self.wol_boot_start=nil
    return false
end

function DigitalClock:_queueWolCheck(delay)
    self:_cancelWolNext()
    if not self:_wolVisible() or self.wol_dialog or not self.wol_device or not self.wol_device.ip then return end
    local callback
    callback=function()
        if self.wol_next~=callback then return end
        self.wol_next=nil
        self:_verifyWol()
    end
    self.wol_next=callback
    UIManager:scheduleIn(delay,callback)
end

function DigitalClock:_startWolMonitor()
    if not self:_wolVisible() or self.wol_dialog or self.wol_next or self.wol_poll then return end
    if self.wol_device and self.wol_device.ip then self:_verifyWol() end
end

function DigitalClock:_wolProbeResult(confirmed)
    if confirmed then
        self.wol_confirmed_at=os.time()
        self.wol_boot_start=nil;self.wol_misses=0
        self:_wolStatus("Ligado")
    elseif self:_wolBooting() then
        self:_wolStatus("Inicializando")
    else
        self.wol_confirmed_at=nil
        self.wol_misses=(self.wol_misses or 0)+1
        if self.wol_status~="Ligado" or self.wol_misses>=2 then
            self:_wolStatus("Não detectado")
        end
    end
    self:_queueWolCheck(self:_wolBooting() and 3 or 15)
end

function DigitalClock:_cancelWolDialog()
    local dialog=self.wol_dialog
    self.wol_dialog=nil
    if dialog then UIManager:close(dialog) end
end

function DigitalClock:_saveWolDevice(entry)
    local old=self.wol_device
    if entry~=nil then
        entry=cleanWolDevice(entry)
        if not entry then return false end
    end
    if not self:_savePanelSettings("wol_device_v1",entry or {}) then
        if self.persistence then pcall(self.persistence.saveSetting,self.persistence,"wol_device_v1",old or {}) end
        return false
    end
    self:_cancelWolMonitor()
    self.wol_device=entry
    self.wol_boot_start=nil
    self.wol_status=nil
    self.wol_last_send=nil
    return true
end

function DigitalClock:_showWolDialog()
    if not self:_wolVisible() or self.wol_dialog then return end
    self:_cancelWolMonitor()
    local ok,InputDialog=pcall(require,"ui/widget/inputdialog")
    if not ok then self:_wolStatus("Cadastro indisponível");self:_queueWolCheck(15);return end
    local old=self.wol_device
    local dialog
    local function active()
        return self.wol_dialog==dialog and self:_wolVisible() and self.wol_device==old
    end
    local function close()
        if self.wol_dialog~=dialog then return end
        self:_cancelWolDialog();self:_resetReturnTimer();self:_panelRedraw();self:_startWolMonitor()
    end
    local function notice(message)
        UIManager:show(InfoMessage:new{text=message,timeout=4})
    end
    dialog=InputDialog:new{
        title="Notebook — MAC, IP opcional",
        input=old and (old.mac..(old.ip and (", "..old.ip) or "")) or "",
        input_type="text",
        buttons={{{text="Cancelar",id="close",callback=close},
            {text="Remover",callback=function()
                if not active() then return end
                if not self:_saveWolDevice(nil) then notice("Não foi possível salvar.");return end
                close()
            end},
            {text="Salvar",is_enter_default=true,callback=function()
                if not active() then return end
                local entry=parseWolDevice(dialog:getInputText())
                if not entry then notice("Digite o MAC do notebook. Se quiser verificar o estado, acrescente vírgula e IPv4 privado.");return end
                if not self:_saveWolDevice(entry) then notice("Não foi possível salvar.");return end
                close()
            end}}},
    }
    local original=dialog.onCloseWidget
    dialog.onCloseWidget=function(widget,...)
        if self.wol_dialog==dialog then
            self.wol_dialog=nil
            if self:_wolVisible() then self:_resetReturnTimer();self:_panelRedraw();self:_startWolMonitor() end
        end
        if original then return original(widget,...) end
    end
    self.wol_dialog=dialog;self:_cancelReturnTimer()
    UIManager:show(dialog);dialog:onShowKeyboard()
end

function DigitalClock:_sendWol()
    if not self:_wolVisible() or self.wol_dialog then return end
    local entry=self.wol_device
    local packet=entry and wolPacket(entry.mac)
    if not packet then self:_wolStatus("Cadastre o MAC do notebook");return end
    local route,reason=self:_wolRoute()
    if not route then self:_wolStatus(reason);return end
    -- If an optional status IP is configured, refuse transmission on a
    -- different subnet. Broadcast itself never leaves the on-link network.
    if entry.ip and entry.ip:sub(1,#route.prefix)~=route.prefix then
        self:_wolStatus("Rede diferente do cadastro");return
    end
    local now=os.time()
    local age=self.wol_confirmed_at and now-self.wol_confirmed_at
    if self.wol_status=="Ligado" and age and age>=0 and age<=15 then return end
    if self.wol_last_send and now>=self.wol_last_send and now-self.wol_last_send<3 then return end
    self:_cancelWolNext();self:_cancelWolProbe()
    local udp,stage
    self.wol_last_send=now
    local ok,err=pcall(function()
        stage="Abrir"
        local socket=require("socket")
        udp=assert(socket.udp())
        -- LuaSocket builds with lazy socket creation need an explicit IPv4
        -- bind before SO_BROADCAST. Same ordering as Magic Home discovery.
        stage="Vincular"
        assert(udp:setsockname("0.0.0.0",0))
        stage="Tempo"
        assert(udp:settimeout(0))
        stage="Broadcast"
        assert(udp:setoption("broadcast",true))
        stage="Enviar"
        local sent,why=udp:sendto(packet,route.prefix.."255",9)
        if sent==nil then
            -- Only a definite transport refusal permits one local fallback.
            -- Limited broadcast cannot be forwarded by a router.
            local current=self:_wolRoute()
            assert(current and current.iface==route.iface and current.prefix==route.prefix,
                "Rede mudou")
            stage="Envio alternativo"
            sent,why=udp:sendto(packet,"255.255.255.255",9)
        end
        -- UDP datagrams are atomic. LuaSocket releases document a success
        -- sentinel of 1; other builds report the number of bytes sent.
        assert(sent==1 or sent==#packet,why or "Resultado de envio inválido")
    end)
    if udp then pcall(udp.close,udp) end
    if ok then
        if entry.ip then
            self.wol_boot_start=now;self.wol_misses=0
            self:_wolStatus("Inicializando")
            self:_queueWolCheck(1)
        else
            self:_wolStatus("Comando enviado · "..os.date("%H:%M"))
        end
    else
        logger.warn("Kindle Smart Display: Wake-on-LAN UDP failed",stage,err)
        self.wol_boot_start=nil;self:_wolStatus("Falha UDP · "..(stage or "Inicializar"))
        self:_queueWolCheck(15)
    end
end

function DigitalClock:_verifyWol()
    if not self:_wolVisible() or self.wol_dialog or self.wol_poll then return end
    self:_cancelWolNext()
    local entry=self.wol_device
    if not entry or not entry.ip then self:_wolStatus("Cadastre um IP para verificar");return end
    local function unavailable(message)
        self.wol_misses=0
        self.wol_confirmed_at=nil
        self:_wolStatus(message)
        self:_queueWolCheck(15)
    end
    local route,reason=self:_wolRoute()
    if not route then unavailable(reason);return end
    local ip=privateMagicIP(entry.ip)
    if not ip or ip:sub(1,#route.prefix)~=route.prefix then unavailable("Rede diferente do cadastro");return end
    local neighbor=magicARP(route)[ip]
    if neighbor and neighbor~=entry.mac then unavailable("IP pertence a outro dispositivo");return end
    -- Bounded, read-only ICMP in a subprocess; never sends a wake packet.
    local pid,fd=self:_startReadWorker("wol",function()
        local rc=os.execute("ping -c 1 -W 1 "..ip.." >/dev/null 2>&1")
        return (rc==0 or rc==true) and "OK" or "NO"
    end,8)
    if not pid then unavailable("Verificação indisponível");return end
    self.wol_pid,self.wol_fd=pid,fd
    if not self.wol_status then self:_wolStatus(self:_wolBooting() and "Inicializando" or "Verificando...") end
    local polls=0
    local callback
    callback=function()
        if self.wol_poll~=callback then return end
        local current=self:_wolVisible() and not self.wol_dialog and self:_wolRoute()
        if self.wol_device~=entry or not current or current.iface~=route.iface or current.prefix~=route.prefix then
            self:_cancelWolProbe()
            if self:_wolVisible() and not self.wol_dialog then unavailable("Rede alterada; verificando") end
            return
        end
        local done,payload=self:_pollReadWorker("wol")
        if done then
            self.wol_pid,self.wol_fd,self.wol_poll=nil,nil,nil
            local observed=magicARP(current)[ip]
            if observed and observed~=entry.mac then unavailable("IP pertence a outro dispositivo")
            else self:_wolProbeResult(payload=="OK" and observed==entry.mac) end
        elseif polls>=12 then
            self:_cancelWolProbe();self:_wolProbeResult(false)
        else polls=polls+1;UIManager:scheduleIn(0.25,callback) end
    end
    self.wol_poll=callback;UIManager:scheduleIn(0.25,callback)
end

-- Power only: require registered MAC and matching on-link ARP before a write.
-- ARP is a local safety check, not cryptographic authentication.
magicPowerIdentity=function(entry)
    local ip=entry and privateMagicIP(entry.ip)
    local mac=entry and magicMAC(entry.mac)
    local route=magicSubnet()
    if not ip or not mac then return nil,"MAC ausente. Recadastre a fita." end
    if not route or ip:sub(1,#route.prefix)~=route.prefix then return nil,"Rede local diferente" end
    if magicARP(route)[ip]~=mac then return nil,"MAC não confirmado. Confira IP e recadastre." end
    return true
end
-- Match only enrolled MACs; an ambiguous ARP mapping is never accepted.
local function magicUniqueIP(neighbors,route,mac)
    local found
    for ip,neighbor in pairs(neighbors) do
        if magicMAC(neighbor)==mac and privateMagicIP(ip)==ip and ip:sub(1,#route.prefix)==route.prefix then
            if found then return nil end
            found=ip
        end
    end
    return found
end

-- Derive a volatile, unique-IP registry. Keep the original saved associations
-- unchanged, including the MAC and previous IP of an offline/displaced strip.
local function magicRecoveredRegistry(registry,confirmed)
    local next_registry,claimed={},{}
    local changed=false
    for i=1,3 do
        local key=tostring(i)
        local entry=registry[key]
        local ip=confirmed[key]
        if entry and magicMAC(entry.mac) and privateMagicIP(ip)==ip and ip and not claimed[ip] then
            next_registry[key]={ip=ip,mac=entry.mac,last_ip=entry.last_ip or entry.ip}
            claimed[ip]=true
        end
    end
    for i=1,3 do
        local key=tostring(i)
        local entry=registry[key]
        if entry then
            if not next_registry[key] then
                if entry.ip and claimed[entry.ip] then
                    next_registry[key]={mac=entry.mac,last_ip=entry.last_ip or entry.ip}
                else
                    next_registry[key]=entry
                    if entry.ip then claimed[entry.ip]=true end
                end
            end
            if next_registry[key].ip~=entry.ip then changed=true else next_registry[key]=entry end
        end
    end
    return changed and next_registry or nil
end

-- Called after a completed ordinary state read. Fast ARP recovery first; if
-- there is no changed neighbor, a bounded, read-only parallel /24 sweep can
-- discover changed addresses missing from the local neighbor cache.
-- No discovery runs outside this page or overlaps user commands.
function DigitalClock:_startMagicRecovery(force)
    if not self:_magicVisible() or not self:_magicOnline() or self.magic_operation or self.magic_refresh
        or self.magic_wizard or self.magic_tcp_poll or self.magic_udp or self.magic_poll then return false end
    local route=magicSubnet()
    if not route then return false end
    local registry=self.magic_registry
    local missing,by_mac={},{}
    local wanted=0
    for i=1,3 do
        local key=tostring(i)
        local entry=registry[key]
        local mac=entry and magicMAC(entry.mac)
        if mac and type(self.lights[i].on)~="boolean" then
            missing[key]=mac;by_mac[mac]=key;wanted=wanted+1
        end
    end
    if wanted==0 then return false end
    local ok,socket=pcall(require,"socket")
    if not ok or not socket or not socket.gettime then return false end
    local started=socket.gettime()
    local neighbors=magicARP(route)
    local candidates,seen={},{}
    local function add(ip)
        if ip and privateMagicIP(ip)==ip and ip:sub(1,#route.prefix)==route.prefix and not seen[ip] then
            candidates[#candidates+1]=ip;seen[ip]=true
        end
    end
    for key,mac in pairs(missing) do
        local ip=magicUniqueIP(neighbors,route,mac)
        if ip and ip~=registry[key].ip then add(ip) end
    end
    local quick=#candidates>0
    if not quick then
        local stamp=self.magic_recovery_scan
        if not force and stamp and stamp.iface==route.iface and stamp.prefix==route.prefix
            and started>=stamp.time and started-stamp.time<180 then return false end
        self.magic_recovery_scan={iface=route.iface,prefix=route.prefix,time=started}
        for key,mac in pairs(missing) do
            add(magicUniqueIP(neighbors,route,mac))
            add(registry[key].ip);add(registry[key].last_ip)
        end
        for n=1,254 do add(route.prefix..n) end
    end
    -- Healthy controllers need not wait for the slow path. An explicit power
    -- command can preempt this read-only pass using the existing coordinator.
    self:_cancelMagicRead()
    local jobs,confirmed,ambiguous={}, {}, {}
    local cursor,active=0,0
    local deadline=started+(quick and 4 or 60)
    local callback
    local function sameContext()
        if self.magic_refresh~=callback or self.magic_registry~=registry or not self:_magicVisible()
            or not self:_magicOnline() or self.magic_wizard or self.magic_operation then return false end
        local current=magicSubnet()
        return current and current.iface==route.iface and current.prefix==route.prefix
    end
    local function finish()
        if not sameContext() then self:_cancelMagicRead();self:_queueMagicRead();return end
        local final=magicARP(route)
        for key,ip in pairs(confirmed) do
            if ambiguous[key] or magicUniqueIP(final,route,missing[key])~=ip then confirmed[key]=nil end
        end
        local next_registry=magicRecoveredRegistry(registry,confirmed)
        self:_cancelMagicRead()
        if next_registry then
            self.magic_registry=next_registry
            self.scene=0
            -- Resolve the states on the new mapping, without issuing commands.
            self:_startMagicRefresh(true,true)
        else
            self:_queueMagicRead()
        end
    end
    callback=function()
        if self.magic_refresh~=callback then return end
        if not sameContext() then self:_cancelMagicRead();self:_queueMagicRead();return end
        local now=socket.gettime()
        if now<started or now>=deadline then finish();return end
        for idx,pending in pairs(jobs) do
            local done,state=pollMagicQuery(pending.job)
            if done then
                closeMagicQuery(pending.job);jobs[idx]=nil;active=active-1
                if state and state.model==0x33 then
                    local current=magicARP(route)
                    local mac=magicMAC(current[pending.ip])
                    local key=mac and by_mac[mac]
                    if key and magicUniqueIP(current,route,mac)==pending.ip then
                        if confirmed[key] and confirmed[key]~=pending.ip then ambiguous[key]=true end
                        confirmed[key]=pending.ip
                    end
                end
            end
        end
        local count=0
        for key in pairs(confirmed) do if not ambiguous[key] then count=count+1 end end
        if count==wanted then finish();return end
        -- Up to eight short nonblocking queries at once; no full-screen paints.
        while active<8 and cursor<#candidates do
            cursor=cursor+1
            local ip=candidates[cursor]
            local job=beginMagicQuery(ip,math.min(quick and 2.5 or 1.0,deadline-now))
            if job then jobs[cursor]={job=job,ip=ip};active=active+1 end
        end
        if cursor>=#candidates and active==0 then finish();return end
        UIManager:scheduleIn(0.05,callback)
    end
    self.magic_refresh=callback;self.magic_refresh_jobs=jobs
    UIManager:scheduleIn(0.05,callback)
    return true
end

-- Read-only recovery using known LAN neighbors. No blind reassociation.
local function magicIPCandidate(registry,index,route,neighbors)
    local key=tostring(index)
    local old=registry[key]
    local mac=old and magicMAC(old.mac)
    if not mac or not route then return nil,"Cadastro ou rede local indisponível" end
    local found
    for ip,neighbor in pairs(neighbors) do
        if magicMAC(neighbor)==mac and privateMagicIP(ip)==ip
            and ip:sub(1,#route.prefix)==route.prefix then
            if found then return nil,"Mais de um IP para o MAC cadastrado" end
            found=ip
        end
    end
    if not found then return nil,"MAC não encontrado nos vizinhos da rede" end
    for k,v in pairs(registry) do
        if k~=key and (v.ip==found or magicMAC(v.mac)==mac) then
            return nil,"IP ou MAC já cadastrado em outra fita"
        end
    end
    return {ip=found,mac=mac}
end
function DigitalClock:_locateMagicIP(index)
    if self.magic_operation then return end
    self:_cancelMagicRefresh();self:_cancelMagicScan();self:_resetReturnTimer()
    self:_startMagicOperation(function()
    local function notice(msg)
        UIManager:show(InfoMessage:new{text=msg,timeout=5})
    end
    if not self:_magicVisible() or not self:_magicOnline() then
        notice("Conecte o Kindle ao Wi-Fi local.");return
    end
    local key=tostring(index)
    local old=self.magic_registry[key]
    local route=magicSubnet()
    if not route then notice("Rede local não identificada. Cadastro preservado.");return end
    local candidate,err=magicIPCandidate(self.magic_registry,index,route,magicARP(route))
    if not candidate then notice((err or "IP não localizado")..". Use Cadastrar fitas ou Consultar IP.");return end
    local function validate()
        if not self:_magicVisible() or not self:_magicOnline() or self.magic_registry[key]~=old then
            return nil,"Cadastro ou conexão mudou"
        end
        local current=magicSubnet()
        if not current or current.iface~=route.iface or current.prefix~=route.prefix then
            return nil,"Rede alterada"
        end
        local entry,why=magicIPCandidate(self.magic_registry,index,current,magicARP(current))
        if not entry or entry.ip~=candidate.ip or entry.mac~=candidate.mac then return nil,why or "IP mudou" end
        local state,reason=self:_magicReadOperationQuery(entry.ip,1.5)
        if not state or state.model~=0x33 then return nil,reason or "Modelo não confirmado" end
        local verified,message=magicPowerIdentity(entry)
        if not verified then return nil,message end
        if not self:_magicVisible() or not self:_magicOnline() or self.magic_registry[key]~=old then
            return nil,"Cadastro ou conexão mudou"
        end
        local finalRoute=magicSubnet()
        if not finalRoute or finalRoute.iface~=route.iface or finalRoute.prefix~=route.prefix then
            return nil,"Rede alterada"
        end
        local finalEntry=magicIPCandidate(self.magic_registry,index,finalRoute,magicARP(finalRoute))
        if not finalEntry or finalEntry.ip~=candidate.ip or finalEntry.mac~=candidate.mac then
            return nil,"Identidade alterada"
        end
        return true
    end
    local ok,why=validate()
    if not ok then notice((why or "Identidade não confirmada")..". Cadastro preservado.");return end
    if candidate.ip==old.ip then notice("O IP atual continua correto.");return end
    local ButtonDialog=require("ui/widget/buttondialog")
    local dialog
    local function close()
        if self.magic_wizard~=dialog or not self:_magicVisible() then return false end
        self:_closeMagicWizard();self:_resetReturnTimer();return true
    end
    self:_cancelReturnTimer()
    dialog=ButtonDialog:new{title=self.lights[index].name..": atualizar IP?\n"..(old.ip or old.last_ip or "Não localizado").." → "..candidate.ip.."\nMAC preservado. Nenhuma fita será acionada.",
        dismissable=false,width=math.floor(self.dimen.w*0.85),
        buttons={{{text="Cancelar",callback=function() if close() then self:_refreshMagicAfterInteraction() end end},{text="Confirmar",callback=function()
            if not close() then return end
            self:_startMagicOperation(function()
            local confirmed,reason=validate()
            if not confirmed then notice((reason or "Identidade não confirmada")..". Cadastro preservado.");return end
            if not self:_saveMagicRegistry(index,candidate) then notice("Falha ao salvar cadastro.");return end
            self.scene=0;self:_invalidateMagicStates();self.magic_status="Cadastro atualizado";self:_panelRedraw()
            end)
        end}}}}
    self.magic_wizard=dialog
    UIManager:show(dialog)
    end)
end
-- One cooperative command at a time. A suspended coroutine never owns a
-- socket outside its operation; cancellation closes it before discarding it.
function DigitalClock:_cancelMagicOperation()
    local op=self.magic_operation
    if not op then return end
    self.magic_operation=nil
    if op.callback then UIManager:unschedule(op.callback) end
    closeMagicQuery(op.job);op.job=nil
    self:_invalidateMagicStates();self.scene=0
    self.magic_status="Operação interrompida"
end
function DigitalClock:_magicOperationReady(op)
    if self.magic_operation~=op or not self:_magicVisible() or not self:_magicOnline() then
        return nil,"Operação cancelada"
    end
    for i=1,3 do
        if self.magic_registry[tostring(i)]~=op.registry[i] then return nil,"Cadastro alterado" end
    end
    return true
end
function DigitalClock:_startMagicOperation(body,priority_index,allow_group_preempt)
    if self.magic_operation then return end -- no queued or duplicate gestures
    if not self:_magicVisible() or not self:_magicOnline() then
        self:_magicSceneNotice("Conecte o Kindle ao Wi-Fi local.");return
    end
    if self.magic_tcp_poll or self.magic_wizard or self.magic_udp or self.magic_poll then
        self:_magicSceneNotice("Conclua o cadastro primeiro.");return
    end
    if self.magic_refresh then
        local light=priority_index and self.lights[priority_index]
        if not allow_group_preempt and (not light or not light.magic_state or type(light.on)~="boolean") then
            self:_resetReturnTimer()
            self.magic_status=priority_index and "Aguarde a consulta desta fita." or "Conclua a consulta das fitas primeiro."
            self:_redrawMagicReadings({},"ui",false);return
        end
        -- A confirmed individual target or explicit group power may preempt only read-only polling.
        -- The operation still checks identity and fresh state before any write.
        self:_cancelMagicRead()
    end
    local op={registry={}}
    for i=1,3 do op.registry[i]=self.magic_registry[tostring(i)] end
    op.thread=coroutine.create(body)
    self.magic_operation=op
    local function tick()
        if self.magic_operation~=op then return end
        if not self:_magicOperationReady(op) then
            self:_cancelMagicOperation()
            if self:_magicVisible() then self:_panelRedraw() end
            return
        end
        local ok,delay=coroutine.resume(op.thread)
        if self.magic_operation~=op then return end
        if not ok then
            self:_cancelMagicOperation()
            self.magic_status="Falha na operação · atualize estados"
            if self:_magicVisible() then self:_panelRedraw() end
            return
        end
        if coroutine.status(op.thread)=="dead" then
            closeMagicQuery(op.job);op.job=nil;self.magic_operation=nil
            self:_refreshMagicAfterInteraction()
            return
        end
        UIManager:scheduleIn(math.max(0.05,tonumber(delay) or 0.05),op.callback)
    end
    op.callback=tick
    self:_resetReturnTimer()
    self.magic_status="Processando iluminação";self:_panelRedraw()
    UIManager:scheduleIn(0.05,tick)
end
local function cooperativeMagicExchange(self,ip,limit,packet,entry)
    local op=self.magic_operation
    if not op or not self:_magicOperationReady(op) then return nil,"Operação cancelada" end
    local authorize
    if packet then
        authorize=function()
            local ready,why=self:_magicOperationReady(op)
            if not ready then return nil,why end
            return magicPowerIdentity(entry)
        end
    end
    local job,err=beginMagicQuery(ip,limit,packet,authorize)
    if not job then return nil,err end
    op.job=job
    while true do
        coroutine.yield(0.05)
        -- The scheduler verifies ownership, visibility, Wi-Fi and registry
        -- before resuming. Authorization is also checked immediately at send.
        local done,state,why=pollMagicQuery(job)
        if done then op.job=nil;return state,why end
    end
end
local function cooperativeMagicQuery(self,ip,limit)
    return cooperativeMagicExchange(self,ip,limit or 1.5)
end
function DigitalClock:_magicReadOperationQuery(ip,limit)
    return cooperativeMagicQuery(self,ip,limit)
end
local function sendMagicPower(self,entry,want)
    if type(want)~="boolean" then return nil,"Estado inválido" end
    local ip=entry and privateMagicIP(entry.ip)
    if not ip then return nil,"IP inválido" end
    local power=want and 0x23 or 0x24
    local packet=string.char(0x71,power,0x0F,(0x71+power+0x0F)%256)
    return cooperativeMagicExchange(self,ip,1.5,packet,entry)
end
function DigitalClock:_toggleMagicPowerBody(i)
    self:_resetReturnTimer()
    local function notice(msg)
        UIManager:show(InfoMessage:new{text=msg,timeout=5})
    end
    if not self:_magicVisible() or not self:_magicOnline() then notice("Conecte o Kindle ao Wi-Fi local.");return end
    if self.magic_refresh or self.magic_tcp_poll or self.magic_wizard or self.magic_udp then notice("Conclua a consulta ou cadastro primeiro.");return end
    local entry=self.magic_registry[tostring(i)]
    local l=self.lights[i]
    if not entry or not l then notice("Cadastre esta fita primeiro.");return end
    if not magicMAC(entry.mac) then notice("MAC ausente. Use Cadastrar fitas para confirmar a associação.");return end
    local previous=l.on
    if type(previous)~="boolean" then notice("Atualize o estado antes de acionar.");return end
    local state,err=cooperativeMagicQuery(self,entry.ip,1.5)
    local identity,why=magicPowerIdentity(entry)
    if not state or state.model~=0x33 or not identity then
        self:_applyMagicReading(i,nil,why or err);self.magic_status="Comando bloqueado";self:_panelRedraw()
        notice(why or err or "Modelo não confirmado");return
    end
    -- If the app changed the state since the last display, refresh without writing.
    if state.on~=previous then
        self:_applyMagicReading(i,state);self.magic_status="Estado atualizado";self:_panelRedraw()
        notice("O estado mudou. Toque novamente se desejar alternar.");return
    end
    local want=not previous
    self.scene=0
    local sent,senderr=sendMagicPower(self,entry,want)
    -- A failed send may still have reached the device. Read back, never resend automatically.
    coroutine.yield(0.25)
    local after,readerr=cooperativeMagicQuery(self,entry.ip,1.5)
    if sent and after and after.model==0x33 and after.on~=want then
        coroutine.yield(0.25);after,readerr=cooperativeMagicQuery(self,entry.ip,1.5)
    end
    local verified,verr=magicPowerIdentity(entry)
    if not verified or not after or after.model~=0x33 then
        self:_applyMagicReading(i,nil,verr or readerr or senderr)
        self.magic_status="Estado não confirmado";self:_panelRedraw()
        notice("Estado não confirmado. Atualize antes de tentar novamente.");return
    end
    self:_applyMagicReading(i,after)
    self.scene=0
    if sent and after.on==want then
        self.magic_status=l.name..(want and " ligada" or " desligada").." · OK"
    else
        self.magic_status="Confira o estado real"
        notice("Comando sem confirmação de sucesso. Estado lido novamente; não houve reenvio.")
    end
    self:_resetReturnTimer();self:_panelRedraw()
end

-- Static RGB only (model 0x33, LEDENET 8-byte protocol). Never turn on via brightness.
local function sameMagicRGB(a,b)
    return a and b and a.model==b.model and a.on==b.on and a.mode==b.mode
        and a.r==b.r and a.g==b.g and a.b==b.b
end
local function magicBrightnessTarget(state,delta)
    if not state or state.model~=0x33 or not state.on or state.mode~=0x61 then
        return nil,"Ligue a fita e selecione uma cor fixa no Magic Home."
    end
    if delta~=10 and delta~=-10 then return nil,"Passo inválido" end
    local peak=math.max(state.r,state.g,state.b)
    if peak==0 then return nil,"Escolha uma cor não preta no Magic Home." end
    local pct=math.floor(peak*100/255+0.5)
    if (delta<0 and pct<=10) or (delta>0 and pct>=100) then return nil,"Limite de intensidade atingido." end
    local target=math.max(10,math.min(100,pct+delta))
    local newpeak=math.floor(target*255/100+0.5)
    local function scale(v) return math.floor(v*newpeak/peak+0.5) end
    return {r=scale(state.r),g=scale(state.g),b=scale(state.b),pct=target}
end
local function magicBrightnessPacket(rgb)
    -- Model 0x33 is RGB only; full color write mask 0x00, unused white = 0.
    local packet=string.char(0x31,rgb.r,rgb.g,rgb.b,0x00,0x00,0x0F)
    local sum=0;for j=1,#packet do sum=(sum+packet:byte(j))%256 end
    return packet..string.char(sum)
end
local function sendMagicBrightness(self,entry,rgb)
    local ip=entry and privateMagicIP(entry.ip)
    if not ip then return nil,"IP inválido" end
    return cooperativeMagicExchange(self,ip,1.5,magicBrightnessPacket(rgb),entry)
end
local function magicBrightnessMatches(state,target)
    return state and state.model==0x33 and state.on and state.mode==0x61
        and math.abs(state.r-target.r)<=1 and math.abs(state.g-target.g)<=1 and math.abs(state.b-target.b)<=1
end
function DigitalClock:_adjustMagicBrightnessBody(i,delta)
    self:_resetReturnTimer()
    local function notice(msg) UIManager:show(InfoMessage:new{text=msg,timeout=5}) end
    if not self:_magicVisible() or not self:_magicOnline() then notice("Conecte o Kindle ao Wi-Fi local.");return end
    if self.magic_refresh or self.magic_tcp_poll or self.magic_wizard or self.magic_udp then notice("Conclua a consulta ou cadastro primeiro.");return end
    local entry=self.magic_registry[tostring(i)]
    local l=self.lights[i]
    if not entry or not l then notice("Cadastre esta fita primeiro.");return end
    if not magicMAC(entry.mac) then notice("MAC ausente. Use Cadastrar fitas para confirmar a associação.");return end
    if not l.magic_state then notice("Atualize o estado antes de ajustar.");return end
    local state,err=cooperativeMagicQuery(self,entry.ip,1.5)
    local identity,why=magicPowerIdentity(entry)
    if not state or state.model~=0x33 or not identity then
        self:_applyMagicReading(i,nil,why or err);self.magic_status="Comando bloqueado";self:_panelRedraw()
        notice(why or err or "Modelo não confirmado");return
    end
    if not sameMagicRGB(state,l.magic_state) then
        self:_applyMagicReading(i,state);self.magic_status="Estado atualizado";self:_panelRedraw()
        notice("O estado mudou. Toque novamente para ajustar.");return
    end
    local target,reason=magicBrightnessTarget(state,delta)
    if not target then notice(reason);return end
    self.scene=0
    local sent,senderr=sendMagicBrightness(self,entry,target)
    -- Read back even after failed send; never resend automatically.
    coroutine.yield(0.25)
    local after,readerr=cooperativeMagicQuery(self,entry.ip,1.5)
    if sent and not magicBrightnessMatches(after,target) then
        coroutine.yield(0.25);after,readerr=cooperativeMagicQuery(self,entry.ip,1.5)
    end
    local verified,verr=magicPowerIdentity(entry)
    if not verified or not after or after.model~=0x33 then
        self:_applyMagicReading(i,nil,verr or readerr or senderr);self.magic_status="Estado não confirmado";self:_panelRedraw()
        notice("Estado não confirmado. Atualize antes de tentar novamente.");return
    end
    self:_applyMagicReading(i,after);self.scene=0
    if sent and magicBrightnessMatches(after,target) then
        self.magic_status=l.name.." · intensidade OK"
    else
        self.magic_status="Confira o estado real";notice("A intensidade solicitada não foi confirmada. Não houve reenvio.")
    end
    self:_resetReturnTimer();self:_panelRedraw()
end

-- Local scenes: fixed RGB for powered-on strips; powered-off strips store power only.
local MAGIC_SCENE_NAMES={"Indireta","Leitura","Quente","Descanso"}
local MAGIC_LEGACY_NAMES={"Relaxar","Leitura","Filme","Dormir"}
local function sceneByte(v)
    return type(v)=="number" and v>=0 and v<=255 and v==math.floor(v)
end
local function cleanMagicScenes(raw)
    local out={}
    if type(raw)~="table" then return out end
    for n=1,4 do
        local key=tostring(n);local s=raw[key]
        if type(s)=="table" then
            local entries,seen={},{};local valid=true
            for i=1,3 do
                local e=s[tostring(i)]
                local mac=type(e)=="table" and magicMAC(e.mac)
                if not mac or seen[mac] or type(e.on)~="boolean" or
                    (e.on and not (sceneByte(e.r) and sceneByte(e.g) and sceneByte(e.b))) then valid=false;break end
                seen[mac]=true
                entries[tostring(i)]={mac=mac,on=e.on}
                if e.on then local t=entries[tostring(i)];t.r,t.g,t.b=e.r,e.g,e.b end
            end
            if valid then out[key]=entries end
        end
    end
    return out
end
function DigitalClock:_loadMagicScenes()
    local saved
    if self.persistence then
        local ok,v=pcall(self.persistence.readSetting,self.persistence,"magic_scenes_v1")
        if ok then saved=v end
    end
    self.magic_scenes=cleanMagicScenes(saved)
end
local function magicSceneRead(self,entry)
    if not entry or not magicMAC(entry.mac) then return nil,"Cadastro ou MAC ausente" end
    if not entry.ip then return nil,"IP ainda não localizado" end
    local state,err=cooperativeMagicQuery(self,entry.ip,1.5)
    if not state or state.model~=0x33 then return nil,err or "Modelo não confirmado" end
    local identity,why=magicPowerIdentity(entry)
    if not identity then return nil,why end
    return state
end
local function magicSceneMatches(state,target)
    if not state or state.model~=0x33 or state.on~=target.on then return false end
    if not target.on then return true end
    return magicBrightnessMatches(state,target)
end
function DigitalClock:_magicSceneStillMatches(index)
    local target=cleanMagicScenes(self.magic_scenes)[tostring(index)]
    if not target then return false end
    for i=1,3 do
        local entry=self.magic_registry[tostring(i)]
        local light=self.lights[i]
        local want=target[tostring(i)]
        if not entry or not light or not want or magicMAC(entry.mac)~=want.mac
            or not magicSceneMatches(light.magic_state,want) then return false end
    end
    return true
end
function DigitalClock:_magicSceneNotice(msg)
    self:_resetReturnTimer();self:_panelRedraw()
    UIManager:show(InfoMessage:new{text=msg})
end
function DigitalClock:_captureMagicSceneBody(index)
    if not self:_magicVisible() or not self:_magicOnline() then self:_magicSceneNotice("Conecte o Kindle ao Wi-Fi local.");return end
    local next_scenes=cleanMagicScenes(self.magic_scenes);local captured={}
    for i=1,3 do
        local key=tostring(i);local entry=self.magic_registry[key]
        local state,err=magicSceneRead(self,entry)
        self:_applyMagicReading(i,state,err)
        if not state or (state.on and state.mode~=0x61) then
            self.scene=0;self.magic_status="Cena não salva"
            self:_magicSceneNotice(self.lights[i].name..": "..(err or "selecione uma cor fixa")..". Cena anterior preservada.");return
        end
        local e={mac=magicMAC(entry.mac),on=state.on}
        if state.on then e.r,e.g,e.b=state.r,state.g,state.b end
        captured[key]=e
    end
    next_scenes[tostring(index)]=captured
    next_scenes=cleanMagicScenes(next_scenes)
    if not next_scenes[tostring(index)] then self:_magicSceneNotice("Cadastro inválido. Cena anterior preservada.");return end
    local old=self.magic_scenes
    if not self:_savePanelSettings("magic_scenes_v1",next_scenes) then
        if self.persistence then pcall(self.persistence.saveSetting,self.persistence,"magic_scenes_v1",old) end
        self:_magicSceneNotice("Falha ao salvar cena.");return
    end
    self.magic_scenes=next_scenes;self.scene=index;self.magic_status="Cena salva · 3/3"
    self:_magicSceneNotice(MAGIC_SCENE_NAMES[index].." salva. Nenhuma fita foi acionada.")
end
-- A scene is not atomic across controllers: stop on the first failed step, never retry writes.
function DigitalClock:_applyMagicSceneBody(index)
    if not self:_magicVisible() or not self:_magicOnline() then self:_magicSceneNotice("Conecte o Kindle ao Wi-Fi local.");return end
    local target=cleanMagicScenes(self.magic_scenes)[tostring(index)]
    if not target then self:_magicSceneNotice("Salve a cena primeiro.");return end
    self.scene=0
    local function stillReady(i)
        local entry=self.magic_registry[tostring(i)]
        return self:_magicVisible() and self:_magicOnline() and entry
            and magicMAC(entry.mac)==target[tostring(i)].mac
    end
    local function failure(i,reason,completed,preflight)
        self:_invalidateMagicStates()
        self.magic_status=preflight and "Cena bloqueada" or (completed.."/3 · cena incompleta")
        self:_magicSceneNotice(self.lights[i].name..": "..tostring(reason or "estado não confirmado")..
            (preflight and ". Nenhum comando enviado." or ". Cena incompleta; alterações anteriores podem permanecer. Atualize os estados. Nenhum reenvio automático."))
    end
    -- Validate all associations and all endpoints before sending any write.
    for i=1,3 do
        local key=tostring(i);local entry=self.magic_registry[key]
        if not stillReady(i) then failure(i,"Rede ou associação alterada",0,true);return end
        local state,err=magicSceneRead(self,entry);self:_applyMagicReading(i,state,err)
        if not state then failure(i,err,0,true);return end
    end
    for i=1,3 do
        local key=tostring(i);local entry=self.magic_registry[key];local want=target[key]
        local state,err=magicSceneRead(self,entry)
        if not state then self:_applyMagicReading(i,nil,err);failure(i,err,i-1,false);return end
        if not stillReady(i) or self.magic_registry[key]~=entry then failure(i,"Rede ou associação alterada",i-1,false);return end
        if state.on~=want.on then
            local sent,why=sendMagicPower(self,entry,want.on)
            coroutine.yield(0.25)
            state,err=magicSceneRead(self,entry);self:_applyMagicReading(i,state,err)
            if not sent or not state or state.on~=want.on then failure(i,why or err,i-1,false);return end
        end
        -- Off snapshots do not write color. If powering on, power may briefly restore the previous color.
        if want.on and not magicSceneMatches(state,want) then
            if not stillReady(i) or self.magic_registry[key]~=entry then failure(i,"Rede ou associação alterada",i-1,false);return end
            local sent,why=sendMagicBrightness(self,entry,want)
            coroutine.yield(0.25)
            state,err=magicSceneRead(self,entry);self:_applyMagicReading(i,state,err)
            if not sent or not magicSceneMatches(state,want) then failure(i,why or err,i-1,false);return end
        end
        self:_applyMagicReading(i,state)
    end
    -- Final readback of every target, since another app may change a strip during the operation.
    local matched=0
    for i=1,3 do
        local key=tostring(i)
        if not stillReady(i) then failure(i,"Rede ou associação alterada",matched,false);return end
        local entry=self.magic_registry[key]
        local state,err=magicSceneRead(self,entry)
        if not stillReady(i) or self.magic_registry[key]~=entry then failure(i,"Rede ou associação alterada",matched,false);return end
        self:_applyMagicReading(i,state,err)
        if magicSceneMatches(state,target[key]) then matched=matched+1 end
    end
    if matched==3 then self.scene=index;self.magic_status="Cena aplicada · 3/3";self:_magicSceneNotice(MAGIC_SCENE_NAMES[index].." aplicada. 3/3 confirmadas.")
    else self.magic_status=matched.."/3 · cena incompleta";self:_magicSceneNotice("Nem todos os estados foram confirmados. Atualize antes de tentar novamente.") end
end
-- Explicit group power: individual failures must never block other endpoints.
-- Preserve operation-wide cancellation, endpoint identity and one write per target.
function DigitalClock:_controlMagicGroupBody(action)
    if action~="on" and action~="off" then return end
    local op=self.magic_operation
    if not op or not self:_magicOperationReady(op) then return end
    self:_resetReturnTimer()
    self.scene=0
    local want=action=="on"
    local order,unknown,confirmed={},{},{}
    -- Cached availability only determines order; every endpoint is freshly checked.
    for i=1,3 do
        local light=self.lights[i]
        local list=(light.magic_state and type(light.on)=="boolean") and order or unknown
        list[#list+1]=i
    end
    for _,i in ipairs(unknown) do order[#order+1]=i end
    local function ready()
        return self:_magicOperationReady(op)
    end
    for _,i in ipairs(order) do
        if not ready() then return end
        local entry=op.registry[i]
        local state,err=magicSceneRead(self,entry)
        if not ready() then return end
        if state and state.on~=want then
            local _,why=sendMagicPower(self,entry,want)
            -- Explicit ON/OFF is idempotent; never automatically resend, even
            -- if transport reports failure. Verify actual device state instead.
            for _,delay in ipairs({0.25,0.25,0.50}) do
                coroutine.yield(delay)
                if not ready() then return end
                state,err=magicSceneRead(self,entry)
                if not ready() then return end
                if state and state.on==want then break end
                if err=="MAC não confirmado. Confira IP e recadastre." or err=="Rede local diferente" then break end
            end
            err=err or (not state and why or nil)
        end
        self:_applyMagicReading(i,state,err)
        if state and state.on==want then confirmed[#confirmed+1]=i end
        self:_redrawMagicReadings({i},nil,true)
    end
    -- Final readback of confirmed targets only: another app may change a strip
    -- during the operation. Unreachable targets do not trigger more writes.
    local completed=0
    for _,i in ipairs(confirmed) do
        if not ready() then return end
        local state,err=magicSceneRead(self,op.registry[i])
        if not ready() then return end
        self:_applyMagicReading(i,state,err)
        if state and state.on==want then completed=completed+1 end
    end
    if completed==3 then
        self.magic_status=(want and "Todas ligadas" or "Todas desligadas").." · 3/3"
    else
        self.magic_status=completed.."/3 confirmadas · "..(completed==0 and "sem confirmação" or "controle parcial")
    end
    self:_resetReturnTimer();self:_panelRedraw()
end

function DigitalClock:_toggleMagicPower(i)
    self:_startMagicOperation(function() self:_toggleMagicPowerBody(i) end,i)
end

function DigitalClock:_adjustMagicBrightness(i,delta)
    self:_startMagicOperation(function() self:_adjustMagicBrightnessBody(i,delta) end,i)
end

function DigitalClock:_captureMagicScene(index)
    self:_startMagicOperation(function() self:_captureMagicSceneBody(index) end)
end

function DigitalClock:_applyMagicScene(index)
    self:_startMagicOperation(function() self:_applyMagicSceneBody(index) end)
end

function DigitalClock:_controlMagicGroup(action)
    if action~="on" and action~="off" then return end
    self:_startMagicOperation(function() self:_controlMagicGroupBody(action) end,nil,true)
end

-- The secondary controls are a small modal within the existing custom painter.
-- They use the same day/night palette and touch coordinates, without changing KOReader settings.
local function magicControlLayout(rows)
    local menu={x=132,w=760,title_h=66,row_h=68,pad=14,buttons={}}
    menu.h=menu.title_h+#rows*menu.row_h+menu.pad
    menu.y=math.floor((758-menu.h)/2)
    for i,row in ipairs(rows) do
        local bw=math.floor((menu.w-2*menu.pad-(#row-1)*10)/#row)
        for j,button in ipairs(row) do
            menu.buttons[#menu.buttons+1]={x=menu.x+menu.pad+(j-1)*(bw+10),
                y=menu.y+menu.title_h+(i-1)*menu.row_h,w=bw,h=menu.row_h-8,
                text=button.text,callback=button.callback}
        end
    end
    return menu
end
function DigitalClock:_refreshMagicControls(menu)
    if not self:_magicVisible() then return end
    local sx,sy=self.dimen.w/1024,self.dimen.h/758
    local x0,y0=math.floor(menu.x*sx),math.floor(menu.y*sy)
    local x1,y1=math.ceil((menu.x+menu.w)*sx),math.ceil((menu.y+menu.h)*sy)
    UIManager:setDirty(self,"flashui",Geom:new{x=(self.dimen.x or 0)+x0,
        y=(self.dimen.y or 0)+y0,w=x1-x0,h=y1-y0})
end
function DigitalClock:_handleMagicControlsTap(x,y)
    local menu=self.magic_controls
    if not menu then return false end
    if self.magic_wizard==menu and self:_magicVisible() and not self.magic_operation then
        for _,b in ipairs(menu.buttons) do
            if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then
                b.callback();break
            end
        end
    end
    -- While open, underlying controls and outside taps are never dispatched.
    return true
end
-- Secondary commands remain accessible without crowding the approved screen.
function DigitalClock:_showMagicControls(index)
    if self.magic_operation or self.magic_wizard then return end
    if self.magic_tcp_poll then
        self:_cancelMagicTCPScan();self:_resetReturnTimer();self:_panelRedraw();self:_refreshMagicAfterInteraction();return
    end
    self:_cancelMagicRead()
    local dialog
    local function close()
        if self.magic_wizard~=dialog then return false end
        self:_closeMagicWizard();self:_resetReturnTimer();return true
    end
    local function button(label,action)
        return {text=label,callback=function()
            if close() and self:_magicVisible() then action() end
        end}
    end
    local rows
    if index then
        rows={
            {button("− 10%",function() self:_adjustMagicBrightness(index,-10);self:_refreshMagicAfterInteraction() end),
             button("+ 10%",function() self:_adjustMagicBrightness(index,10);self:_refreshMagicAfterInteraction() end)},
            {button("Cadastrar / editar fita",function() self:_showMagicRegistryDialog(index) end)},
        }
    else
        rows={
            {button("Atualizar estados",function() self:_startMagicRefresh() end)},
            {button("Cadastrar fitas",function() self:_startMagicTCPScan() end)},
            {button("Consultar IP",function() self:_showMagicIPDialog() end)},
        }
    end
    rows[#rows+1]={{text="Fechar",callback=function() if close() then self:_refreshMagicAfterInteraction() end end}}
    self:_cancelReturnTimer()
    dialog=magicControlLayout(rows)
    dialog.title=index and self.lights[index].name or "Dispositivos · opções"
    self.magic_controls=dialog;self.magic_wizard=dialog
    self:_refreshMagicControls(dialog)
end

function DigitalClock:_showMagicSceneDialog(index)
    if self.magic_operation then return end
    if self.magic_refresh or self.magic_tcp_poll or self.magic_wizard or self.magic_udp then
        UIManager:show(InfoMessage:new{text="Conclua a consulta ou cadastro primeiro.",timeout=4});return
    end
    local ButtonDialog=require("ui/widget/buttondialog")
    self.magic_scenes=self.magic_scenes or {}
    local saved=self.magic_scenes[tostring(index)]
    local function close() self:_closeMagicWizard();self:_resetReturnTimer() end
    local function show(title,rows)
        self:_closeMagicWizard();self:_cancelReturnTimer()
        local widget
        for _,row in ipairs(rows) do for _,button in ipairs(row) do
            local callback=button.callback
            button.callback=function()
                if self.magic_wizard==widget and self:_magicVisible() and not self.magic_operation then callback() end
            end
        end end
        widget=ButtonDialog:new{title=title,buttons=rows,dismissable=false,width=math.floor(self.dimen.w*0.85)}
        self.magic_wizard=widget;UIManager:show(widget)
    end
    local rows={}
    if saved then rows[#rows+1]={{text="Aplicar cena",callback=function() close();self:_applyMagicScene(index);self:_refreshMagicAfterInteraction() end}} end
    rows[#rows+1]={{text=saved and "Substituir pela iluminação atual" or "Salvar iluminação atual",callback=function()
        show("Salvar "..MAGIC_SCENE_NAMES[index].."?\n"..(saved and "Substitui a cena anterior.\n" or "").."Apenas consulta as três fitas.",{{{text="Cancelar",callback=function() close();self:_refreshMagicAfterInteraction() end},{text="Salvar",callback=function() close();self:_captureMagicScene(index);self:_refreshMagicAfterInteraction() end}}})
    end}}
    rows[#rows+1]={{text="Cancelar",callback=function() close();self:_refreshMagicAfterInteraction() end}}
    local previous=saved and (index==1 or index==3) and ("\nO espaço antes chamado "..MAGIC_LEGACY_NAMES[index].." mantém a configuração salva. Confira ou substitua.") or ""
    show(MAGIC_SCENE_NAMES[index]..(saved and " — salva" or " — não configurada")..previous,rows)
end

function DigitalClock:_closeMagicWizard()
    if self.magic_wizard then
        local dialog=self.magic_wizard;self.magic_wizard=nil
        if self.magic_controls==dialog then
            self.magic_controls=nil
            self:_refreshMagicControls(dialog)
        else UIManager:close(dialog) end
    end
end
function DigitalClock:_cancelMagicTCPScan()
    closeMagicQuery(self.magic_scan_query);self.magic_scan_query=nil
    if self.magic_tcp_poll then
        UIManager:unschedule(self.magic_tcp_poll);self.magic_tcp_poll=nil
        self.magic_status='Busca cancelada'
    end
    self:_closeMagicWizard()
end
function DigitalClock:_showMagicWizard(results,route)
    if not self:_magicVisible() then return end
    local ButtonDialog=require('ui/widget/buttondialog')
    local chosen,used={},{}
    local function finish()
        self:_closeMagicWizard();self:_resetReturnTimer();self:_startMagicRefresh()
    end
    local function dialog(title,rows)
        self:_closeMagicWizard();self:_cancelReturnTimer()
        local widget
        for _,row in ipairs(rows) do for _,button in ipairs(row) do
            local callback=button.callback
            button.callback=function() if self.magic_wizard==widget and self:_magicVisible() then callback() end end
        end end
        widget=ButtonDialog:new{title=title,buttons=rows,dismissable=false,width=math.floor(self.dimen.w*0.85)}
        self.magic_wizard=widget;UIManager:show(widget)
    end
    local step
    step=function(i)
        if not self:_magicVisible() or not self:_magicOnline() then finish();return end
        if i==4 then
            local lines={'Confirmar associação das fitas?','Confira os IPs com o aplicativo Magic Home.'}
            for j=1,3 do lines[#lines+1]=self.lights[j].name..': '..chosen[tostring(j)].ip end
            lines[#lines+1]='MAC obtido da rede quando disponível; não autenticado.'
            dialog(table.concat(lines,'\n'),{{{text='Cancelar',callback=finish},{text='Cadastrar todas',callback=function()
                if not self:_magicVisible() or not self:_magicOnline() then finish();return end
                self:_closeMagicWizard();self:_resetReturnTimer()
                self:_startMagicOperation(function()
                -- Revalidate the route and each selected endpoint before committing all three.
                local current=magicSubnet()
                if not current or current.iface~=route.iface or current.prefix~=route.prefix then
                    finish();UIManager:show(InfoMessage:new{text='Rede alterada. Faça uma nova busca.'});return
                end
                for j=1,3 do
                    local e=chosen[tostring(j)]
                    local state=self:_magicReadOperationQuery(e.ip,1.5)
                    local mac=magicARP(route)[e.ip]
                    if not state or state.model~=0x33 or not magicMAC(e.mac) or not mac or e.mac~=mac or not magicPowerIdentity(e) then
                        finish();UIManager:show(InfoMessage:new{text='Dispositivo indisponível ou identidade alterada. Cadastro anterior preservado.'});return
                    end
                    e.mac=mac
                end
                -- Recheck all associations again after the last asynchronous read.
                local final=magicSubnet()
                if not final or final.iface~=route.iface or final.prefix~=route.prefix then
                    finish();UIManager:show(InfoMessage:new{text="Rede alterada. Cadastro anterior preservado."});return
                end
                for j=1,3 do if not magicPowerIdentity(chosen[tostring(j)]) then
                    finish();UIManager:show(InfoMessage:new{text="Identidade alterada. Cadastro anterior preservado."});return
                end end
                local clean=cleanMagicRegistry(chosen)
                if not (clean['1'] and clean['2'] and clean['3']) then
                    finish();UIManager:show(InfoMessage:new{text='IP ou MAC duplicado. Cadastro anterior preservado.'});return
                end
                local old=self.magic_registry_saved or self.magic_registry
                if not self:_savePanelSettings('magic_registry_v1',clean) then
                    if self.persistence then pcall(self.persistence.saveSetting,self.persistence,'magic_registry_v1',old) end
                    finish();UIManager:show(InfoMessage:new{text='Falha ao salvar cadastro.'});return
                end
                self.magic_registry=clean;self.magic_registry_saved=clean;self.magic_recovery_scan=nil;self.scene=0;self:_invalidateMagicStates()
                self.magic_status="Cadastro atualizado";self:_panelRedraw()
                finish()
                end)
            end}}})
            return
        end
        local rows={}
        for _,v in ipairs(results) do
            local candidate=v
            if not used[candidate.ip] and magicMAC(candidate.mac) then
                rows[#rows+1]={{text=candidate.ip..'  |  '..candidate.mac,callback=function()
                    if not self:_magicVisible() then finish();return end
                    chosen[tostring(i)]={ip=candidate.ip,mac=candidate.mac};used[candidate.ip]=true;step(i+1)
                end}}
            end
        end
        rows[#rows+1]={{text='Cancelar',callback=finish}}
        dialog('Associar '..self.lights[i].name..' ('..i..'/3)\nSelecione o IP mostrado no aplicativo.',rows)
    end
    step(1)
end
function DigitalClock:_startMagicTCPScan()
    self:_cancelMagicRefresh();self:_cancelMagicScan()
    if not self:_magicVisible() or not self:_magicOnline() then
        UIManager:show(InfoMessage:new{text='Conecte o Kindle à rede Wi-Fi local.'});return
    end
    local route,err=magicSubnet()
    if not route then UIManager:show(InfoMessage:new{text=err..'. O cadastro manual continua disponível.'});return end
    local socket=require("socket")
    local started=socket.gettime()
    local deadline=started+120
    local arp=magicARP(route)
    local candidates,seen={},{}
    local function add(ip)
        if ip and privateMagicIP(ip)==ip and ip:sub(1,#route.prefix)==route.prefix and not seen[ip] then
            seen[ip]=true;candidates[#candidates+1]=ip
        end
    end
    for i=1,3 do
        local entry=self.magic_registry[tostring(i)]
        if entry then add(entry.ip);add(entry.last_ip) end
    end
    local prior={}
    for ip in pairs(arp) do prior[#prior+1]=ip end
    table.sort(prior,function(a,b)return tonumber(a:match('(%d+)$'))<tonumber(b:match('(%d+)$')) end)
    for _,ip in ipairs(prior) do add(ip) end
    for n=1,254 do add(route.prefix..n) end
    local results,idx={},0
    self.magic_status='Buscando 0/3';self:_panelRedraw();self:_resetReturnTimer()
    local function remaining()
        local now=socket.gettime()
        if now<started then return 0 end
        return deadline-now
    end
    local function stillScanning(poll)
        if self.magic_tcp_poll~=poll then return false end
        if not self:_magicVisible() or not self:_magicOnline() then
            self:_cancelMagicTCPScan();return false
        end
        local current=magicSubnet()
        if not current or current.iface~=route.iface or current.prefix~=route.prefix then
            self:_cancelMagicTCPScan();self:_panelRedraw();return false
        end
        return true
    end
    local function finishScan(expired)
        closeMagicQuery(self.magic_scan_query);self.magic_scan_query=nil
        self.magic_tcp_poll=nil;self:_resetReturnTimer()
        self.magic_status=#results..'/3 encontradas';self:_panelRedraw()
        if #results==3 then
            table.sort(results,function(a,b)return tonumber(a.ip:match('(%d+)$'))<tonumber(b.ip:match('(%d+)$')) end)
            self:_showMagicWizard(results,route)
        else
            UIManager:show(InfoMessage:new{text=(expired and 'Tempo limite da busca. ' or '')..
                'Encontradas '..#results..' de 3. Confira as fitas ou use Consultar IP. Cadastro anterior preservado.'})
            self:_refreshMagicAfterInteraction()
        end
    end
    local poll
    poll=function()
        if not stillScanning(poll) then return end
        local left=remaining()
        if left<=0 then finishScan(true);return end
        local ip,state
        if self.magic_scan_query then
            ip=candidates[idx]
            local done
            done,state=pollMagicQuery(self.magic_scan_query)
            if not done then UIManager:scheduleIn(0.05,poll);return end
            self.magic_scan_query=nil
        else
            idx=idx+1;ip=candidates[idx]
            if ip then
                self.magic_scan_query=beginMagicQuery(ip,math.min(0.65,left))
                if self.magic_scan_query then UIManager:scheduleIn(0.05,poll);return end
            end
        end
        if ip then
            if not stillScanning(poll) then return end
            if remaining()<=0 then finishScan(true);return end
            if state and state.model==0x33 then
                local mac=magicARP(route)[ip]
                local duplicate=false
                for _,v in ipairs(results) do if v.mac==mac then duplicate=true;break end end
                if magicMAC(mac) and not duplicate then
                    results[#results+1]={ip=ip,mac=mac}
                    self.magic_status='Encontradas '..#results..'/3';self:_panelRedraw()
                end
            elseif idx%8==0 then
                self.magic_status='Busca '..idx..'/254 · '..#results..'/3';self:_panelRedraw()
            end
        end
        if #results>=3 or not ip or idx>=#candidates then finishScan(false);return end
        self:_resetReturnTimer();UIManager:scheduleIn(0.05,poll)
    end
    self.magic_tcp_poll=poll;UIManager:scheduleIn(0.1,poll)
end

function DigitalClock:_startMagicScan()
    if self.magic_udp then return end
    -- Do not require internet connectivity; only the local radio is needed.
    if not self.preview.wifi or self:_wifiState()==false then
        UIManager:show(InfoMessage:new{text="Conecte o Kindle à mesma rede Wi-Fi das fitas. Não é necessário acesso à internet.",timeout=4});return
    end
    local ok,socket=pcall(require,"socket")
    local udp
    local created,err=pcall(function()
        assert(ok and socket and socket.udp,"LuaSocket indisponível")
        udp=assert(socket.udp())
        -- Prefer the discovery port; some firmware sends replies to it.
        if not udp:setsockname("*",48899) then
            udp:close(); udp=nil; udp=assert(socket.udp()); assert(udp:setsockname("*",0))
        end
        assert(udp:settimeout(0))
        assert(udp:setoption("broadcast",true))
        assert(udp:sendto("HF-A11ASSISTHREAD","255.255.255.255",48899))
    end)
    if not created then
        if udp then pcall(udp.close,udp) end
        logger.warn("Kindle Smart Display: Magic Home discovery failed",err)
        self.magic_status="Falha na busca · Simulação"
        UIManager:show(InfoMessage:new{text="Não foi possível iniciar a busca local. Verifique o Wi-Fi.",timeout=4});self:_panelRedraw();return
    end
    self.magic_udp=udp
    self.magic_status="Buscando..."
    self.magic_results={}
    local seen, ticks = {},0
    local function poll()
        if self.magic_udp~=udp then return end
        if not self.panel_open or self.return_suspended or self:_wifiState()==false or self.page~=2 or self.settings_open then self:_cancelMagicScan();return end
        ticks=ticks+1
        for _=1,32 do
            local payload,ip=udp:receivefrom(512)
            if not payload then break end
            local v=parseMagicHomeReply(payload,ip)
            if v and not seen[v.mac] and #self.magic_results<32 then
                seen[v.mac]=true;self.magic_results[#self.magic_results+1]=v
            end
        end
        if ticks>=24 then
            self:_cancelMagicScan()
            table.sort(self.magic_results,function(a,b)return a.mac<b.mac end)
            self.magic_status=#self.magic_results.." encontrados · Simulação"
            self:_resetReturnTimer(); self:_panelRedraw();self:_showMagicResults()
            return
        end
        if ticks%4==0 then udp:sendto("HF-A11ASSISTHREAD","255.255.255.255",48899) end
        UIManager:scheduleIn(0.35,poll)
    end
    self.magic_poll=poll
    UIManager:scheduleIn(0.35,poll)
    self:_panelRedraw()
end

function DigitalClock:_activeAlerts()
    local active={}
    if not self.preview or not self.preview.alerts then return active end
    local now=os.date("%Y%m%d%H%M")
    for _,a in ipairs(self.alert_items or {}) do if a[1]<=now and now<a[2] then active[#active+1]=a end end
    return active
end
function DigitalClock:_alertsStale()
    local age=self.alert_stamp and os.time()-self.alert_stamp
    return self.alert_failed or not self.preview.wifi or self:_wifiConnected()==false
        or not age or age<0 or age>(self.preview.eco and 3600 or 1800)
end
function DigitalClock:_alertStatus()
    if not self.preview.alerts then return "Desativado" end
    local active=self:_activeAlerts()
    local stale=self:_alertsStale()
    if #active>0 then return stale and "Aviso anterior" or "Aviso vigente" end
    if stale or not self.alert_stamp then return self.alert_pid and "Consultando..." or "Sem verificação" end
    return "Sem avisos · "..os.date("%H:%M",self.alert_stamp)
end
function DigitalClock:_cancelAlerts()
    if self.refreshAlerts then UIManager:unschedule(self.refreshAlerts) end
    if self.pollAlerts then UIManager:unschedule(self.pollAlerts) end
    if self.alert_pid then
        self:_retireReadWorker("alerts")
        self.alert_pid,self.alert_fd=nil,nil
    end
end
function DigitalClock:_queueAlerts(delay)
    if not self.refreshAlerts then return end
    UIManager:unschedule(self.refreshAlerts)
    if self.panel_open and not self.return_suspended and self.preview.alerts and self.preview.wifi and not self.alert_pid then
        UIManager:scheduleIn(math.max(1,delay or 1),self.refreshAlerts)
    end
end
-- Validate the subprocess record format, not the upstream warning's authority.
local function decodeAlertPayload(payload)
    if type(payload)~="string" or #payload>8192 then return nil end
    local head,body=payload:match("^([^\n]+)\n(.*)$")
    if not head then head=payload;body=nil end
    local raw=head:match("^OK\t(%d+)$")
    if not raw or #raw>9 then return nil end
    local count=tonumber(raw)
    local items={}
    local function validTime(v)
        local y,m,d,h,n=v:match("^(%d%d%d%d)(%d%d)(%d%d)(%d%d)(%d%d)$")
        if not y then return false end
        y,m,d,h,n=tonumber(y),tonumber(m),tonumber(d),tonumber(h),tonumber(n)
        if m<1 or m>12 or h>23 or n>59 then return false end
        local leap=y%4==0 and (y%100~=0 or y%400==0)
        local days={31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
        return d>=1 and d<=days[m]
    end
    if body then
        for line in (body.."\n"):gmatch("([^\n]*)\n") do
            local a,b,c,d,e,f=line:match("^(%d+)\t(%d+)\t([^\t]+)\t([^\t]+)\t([^\t]*)\t([^\t]*)$")
            if not a or #items>=3 or not validTime(a) or not validTime(b) or a>=b then return nil end
            -- Match the existing producer's text limits, including its ellipsis.
            if #c>123 or #d>83 or #e>433 or #f>553 then return nil end
            for _,v in ipairs({c,d,e,f}) do if v:find("[%c]") then return nil end end
            items[#items+1]={a,b,c,d,e,f}
        end
    end
    if #items~=math.min(3,count) then return nil end
    return items,count
end

function DigitalClock:_setupAlerts()
    local session=self.refresh_session
    local function active() return self.refresh_session==session and self.panel_open and not self.return_suspended end
    self.alert_items,self.alert_stamp,self.alert_failed={},nil,true
    self.alert_count=0
    local function done(success)
        self.alert_failed=not success
        if self.panel_open and (self.settings_open or self.page==1) then self:_panelRedraw() end
        self:_queueAlerts(self.preview.eco and 1800 or 900)
    end
    self.pollAlerts=function()
        if not active() or not self.alert_pid then return end
        local complete,payload=self:_pollReadWorker("alerts")
        if complete then
            self.alert_pid,self.alert_fd=nil,nil
            local items,count
            if payload then items,count=decodeAlertPayload(payload) end
            if items then
                self.alert_items,self.alert_count,self.alert_stamp=items,count,os.time()
                done(true)
            else done(false) end
        elseif self.alert_polls>=25 then self:_cancelAlerts();done(false)
        else self.alert_polls=self.alert_polls+1;UIManager:scheduleIn(1,self.pollAlerts) end
    end
    self.refreshAlerts=function()
        if not active() or not self.preview.alerts or not self.preview.wifi or self.alert_pid then return end
        if self:_wifiState()==false or self:_wifiConnected()==false then
            self.alert_failed=true
            -- Only when explicitly offline. Keep normal connected cadence,
            -- and the existing immediate scheduling on manual Wi-Fi/resume.
            self:_queueAlerts(self.preview.eco and 120 or 60)
            return
        end
        local pid,fd=self:_startReadWorker("alerts",fetchAlerts,8192)
        if not pid then done(false);return end
        self.alert_pid,self.alert_fd,self.alert_polls=pid,fd,0
        UIManager:scheduleIn(1,self.pollAlerts)
    end
    self:_queueAlerts(8)
end
function DigitalClock:_showAlertDetails()
    local active=self:_activeAlerts()
    if #active==0 then return end
    local function fmt(s) return s:sub(7,8).."/"..s:sub(5,6).."/"..s:sub(1,4).." "..s:sub(9,10)..":"..s:sub(11,12) end
    local lines={"INMET · São Paulo (SP)","Última consulta: "..os.date("%d/%m %H:%M",self.alert_stamp or os.time())}
    if self:_alertsStale() then lines[#lines+1]="Dados anteriores: consulte a fonte oficial para confirmar." end
    for _,a in ipairs(active) do
        lines[#lines+1]="\n"..a[3].." — "..a[4].."\nInício: "..fmt(a[1]).."\nFim: "..fmt(a[2]).."\nRiscos: "..a[5].."\nOrientações: "..a[6]
    end
    if self.alert_count>#active then lines[#lines+1]="Outros avisos podem existir. Consulte o portal oficial." end
    lines[#lines+1]="\nFonte: avisos.inmet.gov.br\nNão substitui os avisos de emergência da Defesa Civil."
    local ok,viewer=pcall(require,"ui/widget/textviewer")
    if ok then UIManager:show(viewer:new{title="Avisos meteorológicos",text=table.concat(lines,"\n"),width=math.floor(self.dimen.w*0.9),height=math.floor(self.dimen.h*0.9)})
    else UIManager:show(InfoMessage:new{text=table.concat(lines,"\n")}) end
end

-- The manual action uses exactly the existing read-only weather worker.
-- Replace only the scheduled automatic start; completion schedules the next
-- automatic refresh using the saved interval. Offline taps keep that timer.
function DigitalClock:_refreshWeatherNow()
    if not self.panel_open or self.return_suspended or self.settings_open
        or (self.page~=3 and self.page~=4) or self:_themeSpec().id=="editorial" then return false end
    if self.weather_pid then return false end
    if not self.preview.wifi or self:_wifiState()==false or self:_wifiConnected()==false then
        self.weather_refresh_error="Sem conexão Wi-Fi"
        self:_markWeatherOffline()
        return false
    end
    if not self.autoRefreshWeather then
        self.weather_refresh_error="Consulta indisponível"
        self:_dirtyDailyWeatherControl()
        return false
    end
    UIManager:unschedule(self.autoRefreshWeather)
    self.autoRefreshWeather()
    return true
end

function DigitalClock:_setupWeather()
    local session=self.refresh_session
    local function active() return self.refresh_session==session and self.panel_open and not self.return_suspended end
    self.weather_last = nil
    self.weather_last_code = nil
    self.weather_refresh_error=nil
    self:_restoreWeatherCache()
    self.wifi_waits = 0
    self.weather_failed = function()
        self.weather_refresh_error="Falha na consulta"
        self:_markWeatherOffline()
        self:_queueWeather(self.preview.eco and self:_weatherInterval() or WEATHER_RETRY)
    end
    self.pollWeather = function()
        if not active() or not self.weather_pid then return end
        local complete,text=self:_pollReadWorker("weather")
        if complete then
            self.weather_pid, self.weather_fd = nil, nil
            local code, label
            if type(text) == "string" then
                local first = text:match("^[^\n]+") or ""
                code, label = first:match("^(%d+)\t(.+)$")
                if code and label and not self:_parseForecast(text) then code,label=nil,nil end
            end
            if code and label then
                self.weather_refresh_error=nil
                self.weather_last = label
                self.weather_last_code = tonumber(code)
                self:_setWeatherText(label, self.weather_last_code)
                self:_syncAutoLight()
                self:_savePanelSettings("weather_cache", {payload=text, stamp=self.forecast_stamp or os.time()})
                self:_queueWeather(self:_weatherInterval())
            else
                self.weather_failed()
            end
        elseif self.weather_polls >= 20 then
            self:_cancelWeather()
            self.weather_failed()
        else
            self.weather_polls = self.weather_polls + 1
            UIManager:scheduleIn(1, self.pollWeather)
        end
    end
    self.autoRefreshWeather = function()
        if not active() or self.weather_pid or not self.preview.wifi then return end
        if self:_wifiState()==false or self:_wifiConnected()==false then
            if (self.wifi_waits or 0)>0 then
                self.wifi_waits = self.wifi_waits-1
                self:_queueWeather(2)
            else
                self.weather_failed()
            end
            return
        end
        self.wifi_waits = 0
        local pid,fd=self:_startReadWorker("weather",fetchWeather,65536)
        if not pid then
            self.weather_failed()
            return
        end
        self.weather_pid, self.weather_fd = pid, fd
        self.weather_refresh_error=nil
        self.weather_polls = 0
        self:_dirtyDailyWeatherControl()
        UIManager:scheduleIn(1, self.pollWeather)
    end
    self:_queueWeather(self:_weatherDelay())
end

-- One pending timer at most; background weather/time refreshes do not reset it.
function DigitalClock:_cancelReturnTimer()
    if self.returnTimer then
        UIManager:unschedule(self.returnTimer)
        self.returnTimer = nil
    end
end

function DigitalClock:_resetReturnTimer()
    self:_cancelReturnTimer()
    if self.magic_wizard or self.wol_dialog or self.birthday_dialog or not self.panel_open or self.return_suspended or not self.preview or not self.preview.auto
        or (self.page == 1 and not self.settings_open) then return end
    local delay = self.preview.timeout
    local callback
    callback = function()
        if self.returnTimer ~= callback then return end
        self.returnTimer = nil
        if not self.panel_open or self.return_suspended or not self.preview.auto then return end
        self:_cancelMagicScan();self:_cancelMagicRefresh()
        self:_cancelWolMonitor()
        self.page, self.settings_open = 1, false
        self.theme_picker=false
    self.festive_picker=false
        self.settings_menu=nil
        self:_panelRedraw()
    end
    self.returnTimer = callback
    UIManager:scheduleIn(delay, callback)
end

-- Exact union of changed digit cards, using the approved 1024x758 grid.
local CLOCK_CARD={x={34,263,541,770},y=55,w=220,h=513,alert_h=476,r=24,font=380}
local FESTIVE_CARD={x=CLOCK_CARD.x,y=117,w=220,h=451,alert_h=414,r=24,font=380}
function DigitalClock:_updateClockDigits(time_string)
    local previous=self.last_digit_time
    self.last_digit_time=time_string
    local left,right,count
    count=0
    for i,x in ipairs(CLOCK_CARD.x) do
        if not previous or previous:sub(i,i)~=time_string:sub(i,i) then
            left=left or x
            right=x+CLOCK_CARD.w
            count=count+1
        end
    end
    if count==0 then return 0,nil end
    local sx,sy=self.dimen.w/1024,self.dimen.h/758
    local theme=self:_themeSpec()
    local card=theme.festive and FESTIVE_CARD or CLOCK_CARD
    local y,h=card.y,card.h
    local bounds=theme.clock
    -- Text HH:MM is measured as one glyph run in Editorial. Repaint its
    -- whole rectangle rather than the four independent classic digit cards.
    if bounds then left,y,right,h=bounds[1],bounds[2],bounds[1]+bounds[3],bounds[4] end
    local x0,x1=math.floor(left*sx),math.ceil(right*sx)
    local y0,y1=math.floor(y*sy),math.ceil((y+h)*sy)
    return count,Geom:new{x=(self.dimen.x or 0)+x0,y=(self.dimen.y or 0)+y0,w=x1-x0,h=y1-y0}
end

-- Track only states for which a physical refresh has been requested.
-- Bound retained XText resources and release them on suspend or close.
function DigitalClock:_clearPainterCache()
    local cache=self.visual_painter_cache
    self.visual_painter_cache=nil
    if not cache then return end
    for _,entry in pairs(cache.texts) do entry.widget:free() end
    for _,glyph in pairs(cache.digits or {}) do glyph:free() end
    for _,art in pairs(cache.festive_art or {}) do art:free() end
    for _,mini in pairs(cache.festive_mini or {}) do mini:free() end
end
-- One maintenance refresh per 30 changed clock ticks at most; navigation,
-- resume and mode transitions reset this counter. No extra timer is needed.
function DigitalClock:_clockMaintenance(changed)
    if changed<=0 then return false end
    self.visual_partial_ticks=(self.visual_partial_ticks or 0)+1
    if self.visual_partial_ticks>=30 then
        self.visual_partial_ticks=0
        return true
    end
    return false
end
function DigitalClock:_weatherPresentationStale(now,connected)
    local stamp=self.forecast_stamp
    return not stamp or now-stamp<0 or now-stamp>self:_weatherInterval()+WEATHER_RETRY
        or not self.preview.wifi or connected==false
        or (self.visual_weather_text or ""):find("(ant.)",1,true)~=nil
end

-- Use the existing approved layout; only the physical refresh extent changes.
function DigitalClock:_dirtyTimedRegion(x,y,w,h)
    local sx,sy=self.dimen.w/1024,self.dimen.h/758
    local x0,y0=math.floor(x*sx),math.floor(y*sy)
    local x1,y1=math.ceil((x+w)*sx),math.ceil((y+h)*sy)
    UIManager:setDirty(self,"ui",Geom:new{x=(self.dimen.x or 0)+x0,y=(self.dimen.y or 0)+y0,w=x1-x0,h=y1-y0})
end

function DigitalClock:_refreshTimedPage(now)
    if self.settings_open then
        if self.theme_picker then self:_dirtyTimedRegion(0,0,1024,66);return end
        -- Time/date, Wi-Fi state, alert status and footer can change independently.
        -- Frontlight changes retain their own slider-specific invalidation.
        self.visual_forecast_tick_key=nil
        if (self.preview.theme and self.preview.theme~="editorial") then
            self:_dirtyTimedRegion(0,0,1024,81)
            if self.settings_menu=="system" then self:_dirtyTimedRegion(27,195,476,108)
            elseif self.settings_menu=="climate" then self:_dirtyTimedRegion(27,195,970,108) end
        else
            self:_dirtyTimedRegion(0,0,1024,66)
            self:_dirtyTimedRegion(34,289,469,67)
            self:_dirtyTimedRegion(34,443,469,67)
        end
        self:_dirtyTimedRegion(34,710,391,36)
        return
    end
    if self.page==3 or self.page==4 then
        -- The daily hour window shifts only on the hour; the weekly window
        -- shifts at midnight. Both must reflect stale/fresh transitions.
        local bucket=os.date(self.page==3 and "%Y-%m-%dT%H:00" or "%Y-%m-%d",now)
        local stale=self:_weatherPresentationStale(now,self:_wifiConnected())
        local key=table.concat({self.page,bucket,tostring(self.forecast_stamp),tostring(stale)},":")
        if self.visual_forecast_tick_key~=key then
            self.visual_forecast_tick_key=key
            self:_panelRedraw()
            return
        end
    else
        self.visual_forecast_tick_key=nil
    end
    self:_dirtyTimedRegion(0,0,1024,(self.page==3 or self.page==4 or self.page==5) and (self.preview.theme and self.preview.theme~="editorial") and 81 or 66)
end

function DigitalClock:_clockStatusKeys(now)
    local ok,capacity=pcall(function() return self.powerd:getCapacity() end)
    local charge=ok and tonumber(capacity) and capacity.."%" or "—"
    local connected=self:_wifiConnected()
    local header=charge..":"..tostring(connected==true)
    local stamp=self.forecast_stamp
    local note=tostring(stamp)..":"..tostring(self:_weatherPresentationStale(now,connected))
    return header,note
end
function DigitalClock:_refreshClockStatus(now)
    local header,note=self:_clockStatusKeys(now)
    -- Classic no longer has a battery/Wi-Fi header. Weather still refreshes.
    if self:_themeSpec().id=="editorial" and self.visual_header_key~=header then
        local sx,sy=self.dimen.w/1024,self.dimen.h/758
        local x0=math.floor(800*sx)
        UIManager:setDirty(self,"ui",Geom:new{x=(self.dimen.x or 0)+x0,y=self.dimen.y or 0,w=self.dimen.w-x0,h=math.ceil(60*sy)})
        self.visual_header_key=header
    end
    if self.visual_weather_key~=note then
        UIManager:setDirty(self,"ui",self.weather_dimen)
        self.visual_weather_key=note
    end
end
-- A single two-second timer, owned by the visible festive clock.
function DigitalClock:_festiveVisible()
    return self.panel_open and not self.return_suspended and self.page==1
        and not self.settings_open and not self.theme_picker and self.preview
        and self:_themeSpec().festive==true
end
function DigitalClock:_cancelFestiveAnimation()
    if self.festive_tick then
        UIManager:unschedule(self.festive_tick)
        self.festive_tick=nil
    end
end
function DigitalClock:_syncFestiveAnimation()
    if not self:_festiveVisible() then self:_cancelFestiveAnimation();return end
    if self.festive_tick then return end
    local callback
    callback=function()
        if self.festive_tick~=callback then return end
        if not self:_festiveVisible() then self:_cancelFestiveAnimation();return end
        -- Never animate behind a modal (low battery, weather alert, etc.).
        if not UIManager.getTopmostVisibleWidget or UIManager:getTopmostVisibleWidget()==self then
            self.festive_phase=1-(self.festive_phase or 0)
            self:_dirtyTimedRegion(0,0,1024,108)
        end
        if self.festive_tick==callback then UIManager:scheduleIn(2,callback) end
    end
    self.festive_tick=callback
    UIManager:scheduleIn(2,callback)
end

function DigitalClock:setupAutoRefreshTime()
    local session={}
    self.refresh_session=session
    local function active()
        return self.refresh_session==session and self.panel_open and not self.return_suspended
    end
    local function schedule(delay,callback)
        UIManager:unschedule(callback)
        if active() then UIManager:scheduleIn(delay,callback) end
    end
    local function closeBatteryWarning()
        local warning=self.bat_info_msg
        self.bat_info_msg=nil
        if warning then warning:onTapClose() end
    end
    self:_setupWeather()
    self:_syncAutoLight()
    self:_setupAlerts()
    -- Update changed individual digits on the next minute boundary.
    self.autoRefreshTime = function()
        if not active() then return end
        logger.dbg("updating flip clock...", os.time())
        self:_syncAutoLight()
        local seasonal_changed=self:_syncSeasonalTheme()
        local time_string = os.date("%H%M")
        local changed,region=self:_updateClockDigits(time_string)
        local alert_key = table.concat((function()
            local t={}
            for _,a in ipairs(self:_activeAlerts()) do t[#t+1]=table.concat(a,"\t") end
            if #t>0 then t[#t+1]=tostring(self:_alertsStale()) end
            return t
        end)(),"|")
        local alert_changed = self.alert_key ~= alert_key
        self.alert_key=alert_key
        local night_changed=self:_updateNightTheme()
        if seasonal_changed or night_changed then
            self:_panelRedraw(true)
        elseif alert_changed and self.page==1 and not self.settings_open then
            self:_panelRedraw()
        elseif self.page==1 and not self.settings_open then
            if self:_clockMaintenance(changed) then self:_panelRedraw(true)
            elseif changed>0 then UIManager:setDirty(self,"ui",region) end
            self:_refreshClockStatus(os.time())
        else
            self:_refreshTimedPage(os.time())
        end
        schedule(61 - tonumber(os.date("%S")), self.autoRefreshTime)
    end

    self.autoRefreshDate = function()
        if not active() then return end
        logger.dbg("updating date...")
        if self:_syncSeasonalTheme() then self:_panelRedraw(true)
        else UIManager:setDirty(self, "ui", (self.page==1 and not self.settings_open) and self.date_dimen or self.dimen) end
        schedule(self:_getNextDateRefreshInSeconds(), self.autoRefreshDate)
    end

    self.autoCheckBatteryLevel = function()
        if not active() then return end
        if Device:hasBattery() then
            local next_battery_check=600
            local ok,batt_lvl,is_charging=pcall(function()
                local main=self.powerd:getCapacity()
                if Device:hasAuxBattery() and self.powerd:isAuxBatteryConnected() then
                    return (main+self.powerd:getAuxCapacity())/2,self.powerd:isAuxCharging()
                end
                return main,self.powerd:isCharging()
            end)
            if ok and type(batt_lvl)=="number" and type(is_charging)=="boolean" then
                if is_charging then next_battery_check=BATTERY_CHECK_INTERVAL end
                if is_charging or batt_lvl>=20 then
                    closeBatteryWarning()
                    self.battery_low_warned=false
                elseif not self.battery_low_warned then
                    self.battery_low_warned=true
                    self.bat_info_msg=InfoMessage:new{
                        text=T("Please recharge your device. Battery level: %1%",batt_lvl)
                    }
                    UIManager:show(self.bat_info_msg)
                end
            end
            -- Charging is the normal desk-display state; no persistent overlay.
            -- The existing header and settings retain battery information.
            if self.page==1 and not self.settings_open then
                self:_refreshClockStatus(os.time())
            elseif self.settings_open then self:_dirtyTimedRegion(34,710,391,36) end
            schedule(next_battery_check,self.autoCheckBatteryLevel)
        end
    end

    -- Unschedule refresh functions when the clock closes or the device sleeps.
    self.onCloseWidget = function()
        if self.refresh_session~=session then return end
        self.refresh_session=nil
        self:_cancelWolDialog();self:_cancelWolMonitor()
        self:_cancelAutoLight()
        if self.birthday_dialog then self:_closeBirthdayDialog() end
        self:_cancelPanelCleanup()
        self.panel_open = false
        if self.festive_tick then self:_cancelFestiveAnimation() end
        self.festive_phase=nil
        self.theme_picker=false
    self.festive_picker=false
        self.settings_menu=nil
        closeBatteryWarning();self.battery_low_warned=false
        self.covers_fullscreen=false
        self:_clearPainterCache()
        self.visual_partial_ticks=0
        self.visual_layout_key=nil
        self.visual_header_key,self.visual_weather_key=nil,nil
        self.visual_forecast_tick_key=nil
        self:_cancelMagicRefresh()
        self:_cancelMagicScan()
        self:_cancelReturnTimer()
        self:_startAutoSuspend()
        self:_cancelWeather()
        self:_cancelAlerts()
        UIManager:unschedule(self.autoRefreshTime)
        UIManager:unschedule(self.autoRefreshDate)
        UIManager:unschedule(self.autoCheckBatteryLevel)
    end
    self.onSuspend = function()
        if not active() then return end
        self:_cancelAutoLight()
        self:_cancelPanelCleanup()
        self.return_suspended = true
        if self.festive_tick then self:_cancelFestiveAnimation() end
        self.theme_picker=false
    self.festive_picker=false
        self.settings_menu=nil
        if self.birthday_dialog then self:_closeBirthdayDialog() end
        self:_cancelWolDialog();self:_cancelWolMonitor()
        closeBatteryWarning();self.battery_low_warned=false
        self:_clearPainterCache()
        self:_cancelMagicRefresh();self:_invalidateMagicStates()
        self:_cancelMagicScan()
        self:_cancelReturnTimer()
        self:_cancelWeather()
        self:_cancelAlerts()
        UIManager:unschedule(self.autoRefreshTime)
        UIManager:unschedule(self.autoRefreshDate)
        UIManager:unschedule(self.autoCheckBatteryLevel)
    end
    self.onResume = function()
        if self.refresh_session~=session or not self.panel_open or not self.return_suspended then return end
        self.return_suspended = false
        self.frontlight_percent=nil
        if not self.preview.brightness_auto then self:_setLightPercent(self.preview.brightness) end
        self:_resetReturnTimer()
        self.wifi_waits = 0
        self:_queueWeather(self:_weatherDelay())
        self:_queueAlerts(8)
        self.autoRefreshTime()
        self.autoRefreshDate()
        self.autoCheckBatteryLevel()
        self:_startMagicRefresh()
        self:_startWolMonitor()
        self:_panelRedraw(true)
    end

    -- Preserve the original minute, midnight and battery-check schedules.
    schedule(61 - tonumber(os.date("%S")), self.autoRefreshTime)
    schedule(self:_getNextDateRefreshInSeconds(), self.autoRefreshDate)
    schedule(1, self.autoCheckBatteryLevel)
    if self.preview and self:_themeSpec().festive then self:_syncFestiveAnimation() end
end

function DigitalClock:onTapClose()
    if not self.panel_open then return end
    UIManager:close(self)
    return true
end

DigitalClock.onAnyKeyPressed = DigitalClock.onTapClose

function DigitalClock:onShowDigitalClock()
    DigitalClock:showClock()
end

-- Integrated screen forecast model.
function DigitalClock:_parseForecast(payload, stamp)
    -- Validate the complete serialized forecast before replacing the last good one.
    if type(payload)~="string" or #payload>65536 then return false end
    stamp=stamp or os.time()
    if type(stamp)~="number" or stamp~=stamp or stamp<=0 or stamp>os.time() then return false end
    local head,body=payload:match("^([^\n]+)\n(.+)$")
    if not head then return false end
    local code,label=head:match("^(%d+)\t(.+)$")
    if not code or #label>512 or label:find("[%c]") then return false end
    local function numeric(v,optional,lo,hi)
        if optional and v=="?" then return true end
        local n=tonumber(v)
        return n~=nil and n==n and n>=lo and n<=hi and n%1==0
    end
    local function rangeList(a,first,ranges)
        for i,r in ipairs(ranges) do
            if not numeric(a[first+i-1],r[3],r[1],r[2]) then return false end
        end
        return true
    end
    local function dateValid(v,hourly)
        local y,m,day,h,min
        if hourly then y,m,day,h,min=v:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d)$")
        else y,m,day=v:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$") end
        if not y then return false end
        y,m,day=tonumber(y),tonumber(m),tonumber(day)
        if m<1 or m>12 then return false end
        local leap=y%4==0 and (y%100~=0 or y%400==0)
        local lengths={31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
        return day>=1 and day<=lengths[m] and (not hourly or (tonumber(h)<24 and tonumber(min)<60))
    end
    local f={hourly={},daily={}}
    for line in (body.."\n"):gmatch("([^\n]*)\n") do
        local a={}
        for v in (line.."|"):gmatch("([^|]*)|") do a[#a+1]=v end
        if a[1]=="C" then
            if f.current or #a~=10 or tonumber(a[3])~=tonumber(code) then return false end
            if not rangeList(a,2,{{-100,65},{0,99},{-100,65},{-100,65},{-120,100,true},{0,100,true},{0,500,true},{0,360,true},{0,1,true}}) or tonumber(a[4])>tonumber(a[5]) then return false end
            f.current=a
        elseif a[1]=="H" then
            if #a~=5 or #f.hourly>=48 or not dateValid(a[2],true) then return false end
            if not rangeList(a,3,{{-100,65,true},{0,99,true},{0,1,true}}) then return false end
            if #f.hourly>0 and a[2]<=f.hourly[#f.hourly][2] then return false end
            f.hourly[#f.hourly+1]=a
        elseif a[1]=="D" then
            if #a~=6 or #f.daily>=7 or not dateValid(a[2],false) then return false end
            if not rangeList(a,3,{{-100,65,true},{-100,65,true},{0,99,true},{0,100,true}}) then return false end
            if tonumber(a[3]) and tonumber(a[4]) and tonumber(a[3])>tonumber(a[4]) then return false end
            if #f.daily>0 and a[2]<=f.daily[#f.daily][2] then return false end
            f.daily[#f.daily+1]=a
        else return false end
    end
    if not f.current or #f.hourly==0 or #f.daily==0 then return false end
    -- Require the producer's complete forecast for its sampling date.
    local day=os.date("%Y-%m-%d",stamp)
    if f.daily[1][2]~=day or f.hourly[1][2]:sub(1,10)~=day then return false end
    self.forecast=f;self.forecast_stamp=stamp
    return true
end

-- Draw using a 1024x758 reference grid with integer physical coordinates.
-- Local fonts only. Do not download or redistribute proprietary typefaces.
-- Resolve one complete family at a time, without changing KOReader's UI font.
local ksdFontFamily
local function ksdFace(size,bold)
    if not ksdFontFamily then
        local root="/mnt/us/koreader/fonts/ksd/"
        local families={{root.."GOTHIC.TTF",root.."GOTHICB.TTF","Century Gothic"},
            {root.."gothic.ttf",root.."gothicb.ttf","Century Gothic"},
            {root.."URWGothic-Book.otf",root.."URWGothic-Demi.otf","URW Gothic"}}
        for _,f in ipairs(families) do
            local a=io.open(f[1],"rb");local b=io.open(f[2],"rb")
            if a then a:close() end;if b then b:close() end
            if a and b then
                local ok1,regular=pcall(Font.getFace,Font,f[1],24)
                local ok2,heavy=pcall(Font.getFace,Font,f[2],24)
                if ok1 and regular and ok2 and heavy then ksdFontFamily=f;break end
            end
        end
        ksdFontFamily=ksdFontFamily or {"cfont","cfont","KOReader"}
    end
    if ksdFontFamily[3]~="KOReader" then
        local ok,face=pcall(Font.getFace,Font,ksdFontFamily[bold and 2 or 1],size)
        if ok and face then return face,false end
    end
    return Font:getFace("cfont",size),bold or false
end
-- Cache only small text layouts; bound retained objects regardless of uptime.
local PAINTER_TEXT_LIMIT=32
local function cachedPanelText(cache,key,build,slot)
    -- High-density pages retain up to 32 stable slots. A sequential scan of
    -- more than 32 texts must not evict all reusable layouts every repaint.
    if slot then
        local entry=cache.texts[slot]
        if entry and entry.value==key then return entry.widget,entry.measure,true end
        local widget,measure=build()
        if entry then
            entry.widget:free()
        elseif cache.count>=PAINTER_TEXT_LIMIT then
            return widget,measure,false -- transient; caller frees after paint
        else
            cache.count=cache.count+1
        end
        cache.texts[slot]={widget=widget,measure=measure,value=key}
        return widget,measure,true
    end
    -- Clock and simpler pages continue reusing equal digit/text layouts.
    cache.tick=cache.tick+1
    local entry=cache.texts[key]
    if entry then entry.used=cache.tick;return entry.widget,entry.measure,true end
    local widget,measure=build()
    if cache.count>=PAINTER_TEXT_LIMIT then
        local oldest,age
        for k,v in pairs(cache.texts) do
            if not age or v.used<age then oldest,age=k,v.used end
        end
        cache.texts[oldest].widget:free()
        cache.texts[oldest]=nil
        cache.count=cache.count-1
    end
    cache.texts[key]={widget=widget,measure=measure,used=cache.tick}
    cache.count=cache.count+1
    return widget,measure,true
end
local function panelPainter(bb,ox,oy,w,h,cache)
    local sx,sy=w/1024,h/758
    local black,white=Blitbuffer.COLOR_BLACK,Blitbuffer.COLOR_WHITE
    local function rect(x,y,rw,rh,c)
        local x0,y0=math.floor(x*sx),math.floor(y*sy)
        local x1,y1=math.floor((x+rw)*sx),math.floor((y+rh)*sy)
        if x1>x0 and y1>y0 then bb:paintRect(ox+x0,oy+y0,x1-x0,y1-y0,c or black) end
    end
    -- Radii are bounded by the fixed layouts, and keyed only by integer radius.
    local corners=cache.corners
    local function roundfill(x,y,rw,rh,r,c)
        r=math.floor(math.min(r,rw/2,rh/2))
        if r<1 then rect(x,y,rw,rh,c);return end
        local offsets=corners[r]
        if not offsets then
            offsets={}
            for j=0,r-1 do
                offsets[j+1]=r-math.sqrt(math.max(0,r*r-(r-j-0.5)^2))
            end
            corners[r]=offsets
        end
        rect(x,y+r,rw,rh-2*r,c)
        for j=0,r-1 do
            local d=offsets[j+1]
            rect(x+d,y+j,rw-2*d,1,c)
            rect(x+d,y+rh-1-j,rw-2*d,1,c)
        end
    end
    local function frame(x,y,rw,rh,r,filled)
        roundfill(x,y,rw,rh,r,black)
        if not filled then roundfill(x+2,y+2,rw-4,rh-4,math.max(0,r-2),white) end
    end
    local function ink(shade,invert)
        if invert then return white end
        if shade then
            local ok,c=pcall(function() return Blitbuffer.Color8(shade*17) end)
            if ok and c then return c end
        end
        return black
    end
    local function text(v,x,y,rw,rh,sz,bold,align,invert,shade)
        local value=tostring(v or "—")
        sz=math.max(9,math.floor(sz*math.min(sx,sy)))
        local function build()
            local widget,measure
            repeat
                if widget then widget:free() end
                local face,weight=ksdFace(sz,bold)
                widget=TextWidget:new{text=value,face=face,bold=weight,padding=0,fgcolor=ink(shade,invert)}
                measure=widget:getSize()
                if (measure.w<=rw*sx and measure.h<=rh*sy) or sz<=9 then break end
                sz=math.max(9,sz-math.max(1,math.floor(sz*0.045)))
            until false
            return widget,measure
        end
        local retain=#value<=128
        local widget,measure
        if retain then
            local key=table.concat({rw,rh,sz,bold and 1 or 0,invert and 1 or 0,shade or 0,value},"\0")
            local slot=cache.slot_mode and table.concat({x,y,rw,rh,sz,bold and 1 or 0,invert and 1 or 0,shade or 0},":") or nil
            widget,measure,retain=cachedPanelText(cache,key,build,slot)
        else widget,measure=build() end
        local offset=align=="left" and 0 or align=="right" and (rw*sx-measure.w) or (rw*sx-measure.w)/2
        if measure.w<=rw*sx and measure.h<=rh*sy then
            widget:paintTo(bb,ox+math.floor(x*sx+offset),oy+math.floor(y*sy+(rh*sy-measure.h)/2))
        end
        if not retain then widget:free() end
    end
    -- Render a single digit with the existing local font, crop to its ink
    -- bounds, then scale the two axes independently. At most ten BB8 glyphs
    -- are retained for the current card size; never stretch on every repaint.
    local function tallDigit(value,x,y,rw,rh,sz)
        local dw,dh=math.max(1,math.floor(rw*sx)),math.max(1,math.floor(rh*sy))
        if not cache.digits or cache.digit_w~=dw or cache.digit_h~=dh then
            for _,glyph in pairs(cache.digits or {}) do glyph:free() end
            cache.digits={};cache.digit_w,cache.digit_h=dw,dh
            cache.digit_failed=false
        end
        local glyph=cache.digits[value]
        if not glyph and not cache.digit_failed and Blitbuffer.new and Blitbuffer.TYPE_BB8 then
            local widget,source,scaled
            local ok=pcall(function()
                local face,weight=ksdFace(math.max(24,math.floor(sz*math.min(sx,sy))),false)
                widget=TextWidget:new{text=value,face=face,bold=weight,padding=0,fgcolor=black}
                local m=widget:getSize()
                assert(m.w>0 and m.h>0 and m.w<1024 and m.h<1024)
                local padding=8
                local sw,sh=m.w+2*padding,m.h+2*padding
                source=Blitbuffer.new(sw,sh,Blitbuffer.TYPE_BB8)
                source:fill(white);widget:paintTo(source,padding,padding)
                local function rowHasInk(yy)
                    for xx=0,sw-1 do if source:getPixel(xx,yy).a<250 then return true end end
                    return false
                end
                local top,bottom=0,sh-1
                while top<=bottom and not rowHasInk(top) do top=top+1 end
                while bottom>=top and not rowHasInk(bottom) do bottom=bottom-1 end
                assert(top<=bottom)
                local function colHasInk(xx)
                    for yy=top,bottom do if source:getPixel(xx,yy).a<250 then return true end end
                    return false
                end
                local left,right=0,sw-1
                while left<=right and not colHasInk(left) do left=left+1 end
                while right>=left and not colHasInk(right) do right=right-1 end
                assert(left<=right)
                local iw,ih=right-left+1,bottom-top+1
                -- Preserve the relative widths of digits (e.g. a narrower 1).
                local target_w=math.max(1,math.min(dw,math.floor(dw*iw/math.max(iw,m.w)+0.5)))
                scaled=source:viewport(left,top,iw,ih):scale(target_w,dh)
            end)
            if widget then widget:free() end
            if source then source:free() end
            if ok and scaled then
                glyph=scaled;cache.digits[value]=glyph
            else
                if scaled then scaled:free() end
                cache.digit_failed=true
            end
        end
        if glyph then
            local gw,gh=glyph:getWidth(),glyph:getHeight()
            bb:blitFrom(glyph,ox+math.floor(x*sx+(dw-gw)/2),oy+math.floor(y*sy),
                0,0,gw,gh)
        else
            -- Compatibility path if a font/buffer backend cannot scale.
            text(value,x,y,rw,rh,sz,false)
        end
    end
    local function icon(name,x,y,size,invert,shade,grid)
        local rows=ICONS[name] or ICONS.unknown
        grid=grid or 32
        local c=ink(shade,invert)
        for i=1,#rows,3 do
            local rw,rh=rows[i+2]*size/grid,size/grid
            -- Small Classic pictograms must not lose their one-pixel strokes.
            if shade then rw=math.max(rw,1/sx);rh=math.max(rh,1/sy) end
            rect(x+rows[i]*size/grid,y+rows[i+1]*size/grid,rw,rh,c)
        end
    end
    local function dot(cx,cy,r,filled)
        roundfill(cx-r,cy-r,2*r,2*r,r,black)
        if not filled then roundfill(cx-r+2,cy-r+2,2*r-4,2*r-4,r-2,white) end
    end
    -- Identical corner geometry, cached for the fixed layout radii/strokes.
    -- Preserve the original scanline order and pixel rounding.
    local function outline(x,y,rw,rh,r,stroke,c)
        r=math.floor(math.min(r,rw/2,rh/2))
        stroke=math.min(stroke,r)
        rect(x,y+r,stroke,rh-2*r,c);rect(x+rw-stroke,y+r,stroke,rh-2*r,c)
        if r<1 then return end
        cache.outlines=cache.outlines or {}
        local key=r..":"..stroke
        local rows=cache.outlines[key]
        if not rows then
            rows={}
            local ir=r-stroke
            for j=0,r-1 do
                local dy=r-j-0.5
                local d=r-math.sqrt(math.max(0,r*r-dy*dy))
                local inner
                if j>=stroke and dy<ir then
                    inner=r-math.sqrt(math.max(0,ir*ir-dy*dy))
                end
                rows[j+1]={d,inner}
            end
            cache.outlines[key]=rows
        end
        local function row(j,offsets)
            local d,inner=offsets[1],offsets[2]
            if not inner then rect(x+d,y+j,rw-2*d,1,c)
            else rect(x+d,y+j,inner-d,1,c);rect(x+rw-inner,y+j,inner-d,1,c) end
        end
        for j=0,r-1 do row(j,rows[j+1]) end
        for j=rh-r,rh-1 do row(j,rows[rh-j]) end
    end
    return rect,frame,text,icon,dot,roundfill,outline,tallDigit
end
local function unit(v,u) return tonumber(v) and (v..(u or "")) or "—" end
local function iconFor(code,day)
    code=tonumber(code)
    if not code then return "unknown" end
    if code==0 and day=="0" then return "moon" end
    return weatherIcon(code)
end
local function labelFor(code) return tonumber(code) and weatherDescription(tonumber(code)) or "—" end
local function weekday(date)
    local y,m,d=tostring(date):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then return "—","—" end
    local t=os.time{year=tonumber(y),month=tonumber(m),day=tonumber(d),hour=12}
    return ({"Dom","Seg","Ter","Qua","Qui","Sex","Sáb"})[os.date("*t",t).wday],d.."/"..m
end

-- Flat 4-bit E-Ink palette. All colors are opaque; no gradients, alpha or images.
local function panelGray(level)
    local ok,color=pcall(function() return Blitbuffer.Color8(level*17) end)
    if ok and color then return color end
    if level>=13 then return Blitbuffer.COLOR_GRAY_E or Blitbuffer.COLOR_WHITE end
    return level>=8 and Blitbuffer.COLOR_GRAY or Blitbuffer.COLOR_BLACK
end
local SETTINGS_LAYOUT={
    theme={x=592,y=85,w=399,h=55},
    theme_cards={x=34,y=180,w=469,h=416,step=488},
    theme_back={x=34,y=627,w=957,h=61},
    mode={x=34,y=190,w=306,h=77,step=322,values={"day","night","auto"}},
    toggle={x=34,y=289,w=469,h=67,stepx=488,stepy=77,
        keys={"wifi","eco","auto","startup","alerts","brightness_auto"}},
    minus={x=34,y=560,w=46,h=46},plus={x=944,y=560,w=46,h=46},
    slider={x=103,y=560,w=818,h=46},
    timeout={x=34,y=620,w=469,h=62},interval={x=522,y=620,w=469,h=62},
}
SETTINGS_LAYOUT.classic={
    mode={x=27,y=233,w=314,h=90,step=328,values={"day","night","auto"}},
    minus={x=46,y=410,w=55,h=55}, plus={x=923,y=410,w=55,h=55},
    slider={x=124,y=410,w=775,h=55},
    menus={themes={x=27,y=553,w=314,h=95},system={x=355,y=553,w=314,h=95},climate={x=683,y=553,w=314,h=95}},
    back={x=800,y=102,w=197,h=52},
    toggles={
        brightness_auto={x=47,y=470,w=929,h=49,view="main"},
        wifi={x=27,y=195,w=476,h=108,view="system"},
        eco={x=521,y=195,w=476,h=108,view="system"},
        auto={x=27,y=320,w=476,h=108,view="system"},
        startup={x=521,y=320,w=476,h=108,view="system"},
        alerts={x=27,y=195,w=970,h=108,view="climate"},
    },
    timeout={x=27,y=445,w=970,h=108},
    interval={x=27,y=320,w=970,h=108},
}
local function settingsToggleRect(i)
    local t=SETTINGS_LAYOUT.toggle
    return t.x+((i-1)%2)*t.stepx,t.y+math.floor((i-1)/2)*t.stepy,t.w,t.h
end
local WOL_LAYOUT={power={x=746,y=217,w=212,h=131},edit={x=34,y=449,w=469,h=90},verify={x=522,y=449,w=469,h=90}}
-- Classic device controls align with the accepted weather/lighting grid.
WOL_LAYOUT.classic={
    card={x=27,y=248,w=970,h=270},
    power={x=746,y=284,w=218,h=198},
    menu={x=640,y=284,w=90,h=198},
    back={x=800,y=175,w=197,h=52},
    edit={x=27,y=248,w=970,h=117},
    verify={x=27,y=381,w=970,h=117},
}

local MAGIC_LAYOUT={
    device={x=36,y=210,w=447,h=121,step=142},
    power={x=391,y=26,w=72,h=70},
    group={{x=542,y=210,w=216,h=146,label="Ligar todas",action="on"},
           {x=773,y=210,w=216,h=146,label="Desligar todas",action="off"}},
    scenes={{index=1,icon="ksd_bed"},{index=3,icon="sun"},{index=2,icon="book"},{index=4,icon="moon"}},
    scene={x=542,y=454,w=105,step=113,h=149},
}
-- Classic layout measured from the owner's definitive preview, using the
-- full 1024x758 reference grid. Editorial keeps its original geometry.
MAGIC_LAYOUT.classic={
    device={x=27,y=248,w=436,h=122,step=139},
    power={x=369,y=24,w=73,h=74},
    group={{x=504,y=248,w=237,h=166,label="Ligar todas",action="on"},
           {x=757,y=248,w=240,h=166,label="Desligar todas",action="off"}},
    scene={x=504,y=526,w=115,step=126,h=122},
    heading={x=27,y=180,w=436,h=52},
    status={x=610,y=690,w=387,h=40},
    nav={x=450,y=690,step=24,w=120,cy=710,r=5},
}
-- The third device and scene row share both vertical edges by construction.
MAGIC_LAYOUT.classic.scene.y=MAGIC_LAYOUT.classic.device.y+2*MAGIC_LAYOUT.classic.device.step
MAGIC_LAYOUT.classic.scene.h=MAGIC_LAYOUT.classic.device.h
local DAILY_WEATHER_LAYOUT={
    refresh={x=815,y=682,w=55,h=56},
    footer={x=870,y=690,w=127,h=40},
    nav=MAGIC_LAYOUT.classic.nav,
    current={x=27,y=248,w=970,h=205},
    hour={x=27,y=526,w=970,h=122},
    week={x=27,y=248,w=970,h=400,label_w=113}
}
function DigitalClock:_dirtyDailyWeatherControl()
    if not self.panel_open or self.return_suspended or self.settings_open
        or (self.page~=3 and self.page~=4) or self:_themeSpec().id=="editorial" then return end
    local b,f=DAILY_WEATHER_LAYOUT.refresh,DAILY_WEATHER_LAYOUT.footer
    self:_dirtyTimedRegion(b.x-2,b.y-2,b.w+4,b.h+4)
    self:_dirtyTimedRegion(f.x,f.y,f.w,f.h)
end
function DigitalClock:_redrawMagicReadings(changed,status_mode,scene_changed)
    if not self:_magicVisible() then return end
    local sx,sy=self.dimen.w/1024,self.dimen.h/758
    local function dirty(mode,x,y,w,h)
        local x0,y0=math.floor(x*sx),math.floor(y*sy)
        local x1,y1=math.ceil((x+w)*sx),math.ceil((y+h)*sy)
        UIManager:setDirty(self,mode,Geom:new{x=(self.dimen.x or 0)+x0,y=(self.dimen.y or 0)+y0,w=x1-x0,h=y1-y0})
    end
    local m=self:_themeSpec().id=="editorial" and MAGIC_LAYOUT or MAGIC_LAYOUT.classic
    local d=m.device
    if #changed>0 then
        local first,last=changed[1],changed[#changed]
        dirty(status_mode=="flashui" and "flashui" or "ui",d.x,d.y+(first-1)*d.step,d.w,(last-first)*d.step+d.h)
    end
    if scene_changed then
        local q=m.scene
        dirty("ui",q.x-2,q.y-4,3*q.step+q.w+8,q.h+8)
    end
    if status_mode then
        local f=m.status or {x=500,y=659,w=491,h=36}
        dirty(status_mode,f.x-4,f.y-4,f.w+8,f.h+8)
    end
end
-- Christmas decoration drawn from the approved mockup, native 4-bit shades.
-- RLE records: x(3 hex), y(2), width(3), shade(1); no external images or assets.
local FESTIVE_ART={
    [0]=[=[0220a01e01440a03b02820a03b03c10a01e00220b02a01370b05402760b05403b50b02a00220c034012d0c068026c0c06803ab0c03400350d002003e0d02101250d021014d0d002017d0d02102630d02102ab0d00202bb0d02103a20d02300350e002004a0e01d011c0e01d014d0e00201890e01d025b0e01d02ab0e00202c80e01d039a0e01d03c30e00200350f00200540f01b01140f01b014d0f00201930f01b02530f01b02ab0f00202d20f01b03920f01b03c30f002003210007005d1001a010d1001a014a10007019310002019c1001a024b1001c02a81000702da1001a038a1001a03c31000200311100900651101a01051101901491100901931100201a41101a02431101a02651100202a71100902e31101903821101a03c011007003112009006d1201a00fc1201a01491200901931200201ac1201a023b1201a02651200202a71200902eb1201a037a1201a03bf1200900311300900751301b00f41301b01491300901901300701b41301b02321301b02651300202a71300902f11301c03711301b03bf13009003114009007b1401f00ea1401f014914009018f1400901bc1401d02281401d02621400702a71400902f11400202fa1401d03671401d03bf14009003115009007b1500200851502100dd15021010715002014915009018f1500901c415021021c1502102611500902a71500902f115002030315021035b15021037d1500203bf1500900241600140301600b007b16002008e16068010716002013c1600141481600b018f1600901cd1606702611600902a61600b02f116002030b16068037d1600203bf16009002317003402f1700d004517001407b17002009817054010717002013b1700341471700d015d17001418f1700901d71705302611700902a51700d02ee17007031517054037d1700203be1700b002418004402f1800d00441800340781800700a41803b010418007013c1800441471800d015c18003418f1800901d91800201e31803b021f1800202611800902a51800202b01800202ed1800903221803b037d1800203bd1800d002619003402e1900f00421900440771900900c119002010319009013e1900341461900f015a19004418e1900b01d91900201ff19001020119001021f1900202611900902a41900302b01900302ed19009033719002037a1900703bd1900203c81900200271a001402e1a00f00411a00340771a00900c11a00201031a009013f1a00141461a00f01591a003418d1a00d01d91a002021f1a00202541a00142601a00b02a41a00202b11a00202ed1a00903371a00203791a00903bc1a00303c81a003002d1b01100421b00140771b00900c11b00201031b00901451b011015a1b001418d1b00201981b00201d61b007021f1b00202531b003425f1b00d02751b00142a31b00302b11b00302ed1b00903371b00203791b00903bc1b00203c91b002002d1c01100771c00900c11c00201031c00901451c011018c1c00301981c00301d51c009021c1c00702541c004425f1c00d02741c00342a31c00202a91c00102b21c00202ed1c00903371c00203791c00903bb1c00303c91c003002e1d00f00771d00900be1d00701031d00901461d00f018c1d00201991d00201d51d009021b1d00902561d003425e1d00f02721d00442a41d00202a81d00302b11d00202e01d00142ec1d00b03341d00703791d00903bb1d00203c11d00103ca1d002002e1e00f00761e00b00bd1e00901021e00b01461e00f018b1e00301991e00301d51e009021b1e00902571e001425e1e00f02711e00342a41e00202a91e00202b11e00202df1e00342eb1e00d03011e00143331e00903791e00903bc1e00203c01e00303c91e002002e1f00f00751f00d00bd1f00901011f00d01461f00f018b1f00201911f001019a1f00201d51f009021b1f009025d1f01102721f00142a41f00202a91f00302b11f00202e01f00442eb1f00d03001f00343331f009036c1f00143781f00b03bc1f00203c11f00203c91f002002f2000d00752000200802000200bd20009010120002010c2000201472000d018c2000201902000301992000201d520009021b20009025d2001102a52000202aa2000102b02000202e22000342ea2000f02fe20004433320009036b2000343772000d038d2000143bc2000203c12000303c920002002821001402f2100d00742100300802100300bd21009010021003010c2100301402100141472100d018c2100201912100201992100201c82100141d42100b021b21009025e2100f02a52100302af2100302e32100142ea2100f02fd21003433321009036c2100443772100d038c2100343bd2100203c22100103c82100200272200340302200b00432200140742200200812200200bd22009010022002010d22002013f2200341482200b015b22001418c2200201912200301992200201c72200341d32200d01e922001421a2200b025e2200f02a62200302ae2200302e92201102fe22001433322009036e2200343762200f038a2200443bd2200303c72200300252300440312300900422300340732300300812300300b02300140bc2300b00ff23003010d23003013d23004414923009015a23003418d2300201922300101982300201c82300441d32300d01e82300342192300d025e2300f02a72300302ad2300302e92301103322300b036f2300143762300f03892300343be2300303c62300300242400340322400700432400440732400200792400100822400200af2400340bb2400d00d12400140ff24002010524001010e24002013c24003414a24007015b24004418d2400301972400301ca2400341d22400f01e624004421924002022424002025f2400d02a82400302ac2400302ea2400f03312400d037524011038a2400143bf2400303c52400300252500140332500500452500340742500200782500300812500200b02500440bb2500d00d025003410025002010425003010d25002013d25001414b25005015d25003418e2500301962500301cb2500141d22500f01e525003421825003022425003025825001425f2500d02a92500502ea2500f033125002033c2500203752501103c02500303c42500300342600300462600140742600200792600200812600200b22600340ba2600f00ce26004410026002010526002010d26002014c26003015e26001418f2600301952600301d12601101e62600142182600202252600202572600342602600b02732600142aa2600302ea2600f033026003033c2600303762600f03c12600500352700100742700200792700300812700200b32700140ba2700f00cd27003410027002010527003010d27002014d2700101902700301942700301d12701102172700302252700302552700442612700902722700342ab2700102eb2700d033027002033d2700203762700f03c227003007528002007a2800100802800200b92801100ce28001410128002010628001010c2800201912800501d22800f021728002021d2800102262800202542800342622800702732800442e42800142eb2800d032f28003033d2800303762800f03c328001007529003007f2900300a22900300b929011010129003010b2900301922900301d22900f021829002021c2900302252900202552900142632900502752900342e32900342ec2900b02ff29001432f29002033529001033e29002035d2900303772900d00762a003007e2a00300a22a00300ba2a00f01022a003010a2a00301932a00101d22a00f02182a002021d2a00202252a00202642a00302762a00142e12a00442ed2a00902fe2a00343302a00203342a003033d2a002035d2a00303702a00143772a00d00772b003007d2b00300a12b00200a42b00100ba2b00f01032b00301092b00301d32b00d02182b002021d2b00302252b00202652b00102e02b00342ee2b00702ff2b00443302b00203352b002033d2b002035c2b002035f2b001036f2b00343782b00b038b2b00140782c003007c2c00300a12c00100a42c00200ba2c00f01042c00301082c00301cc2c00141d32c00d02192c002021e2c00102242c00202e12c00142ef2c00503012c00343302c00203352c003033d2c002035c2c001035f2c002036d2c00443792c009038a2c00340792d00500a02d00200a42d00200bb2d00d01052d00501cb2d00341d42d00b01e72d00142192d00302232d00302f02d00303022d00143312d00203362d001033c2d002035b2d002035f2d002036c2d003437a2d007038b2d004407a2e003009d2e001009f2e00300a42e00300a92e00100b42e00140bb2e00d01062e00301c92e00441d52e00901e62e003421a2e00302222e00302f12e00103312e003033b2e00303582e001035a2e003035f2e00303642e001036d2e001437b2e005038d2e003407b2f001009d2f00500a42f00600b32f00340bc2f00b00cf2f00141072f00101c82f00341d62f00701e72f004421b2f00302212f00303322f003033a2f00303582f005035f2f006037c2f003038e2f001409d3000100a03000200a43000200a93000100b13000440bd3000900ce3000341c93000141d73000501e930003421c30003022030003033330003033930003035830001035b30002035f30002036430001037d3000100a03100200a43100200b03100340be3100700cf3100441d83100301ea31001421d31005033431003033831003035b31002035f3100200a13200200a43200200b13200140bf3200500d13200341d932001021e32003033532005035c32002035f3200200a13300400c03300300d233001416c33006021f33001033633003035c3300400a23400300c134001016a3400b033734001035d3400300a235003016735004016b35009717435007035d3500300a23600301653600301683600f717736005035d3600300a237003016137005016637014717a37004035d3700300a138005016038003016338019717c38003035c3800500a03900300a33900170a439003015f3900301623901b717d39003035b39003035e39001735f3900300a03a00200a23a00370a53a002015e3a00301613a01d717e3a003035b3a002035d3a00373603a002009f3b00300a23b00370a53b003015d3b00301603b01f717f3b003035a3b003035d3b00373603b003009e3c00300a13c00570a63c003011b3c003015c3c003015f3c02171803c00303593c003035c3c00573613c003009e3d00200a03d00770a73d002011b3d003015a3d003015d3d02471813d00303593d002035b3d00773623d002009d3e00300a03e00770a73e003011a3e00401593e003015c3e02671823e00203583e003035b3e00773623e003009c3f003009f3f00970a83f003011a3f002011d3f00101583f003015b3f02871833f00203573f003035a3f00973633f003009b40003009e4000b70a940003011a40002011d40002015740003015a4002971834000303564000303594000b736440003009b41002009d4100d70aa41002011941002011d4100201564100301594102b71844100203564100203584100d736541002009a42003009d4200570a44200670aa42003011942002011d4200201554200301584202d718542002035542003035842005735f42006736542003009943003009c4300570a54300670ab43003011443001011743004011d4300401244300101554300201574302e718543002035443003035743005736043006736643003009944002009b4400570a64400670ac44002011444007011d4400801544400301574401b717244008017a4400c718644001035444002035644005736144006736744002009845003009b4500570a64500670ac45003011445001011945002011d4500201244500101534500301564501b71714500d017e45008718645002035345003035645005736145006736745003009746003009a4600770a54600870ad46003011946002011d4600201534600201554601c717146003017946007018046006718646003018a46005035246003035546007736046008736846003009747006009d4700570a44700670aa47006011a47002011d4700201524700301554701c717147002017d4700501824700571874700a035247006035847005735f47006736547006009648007009d4800d70aa48007011a48002011d4800201514800301544801d71714800201804800501854800271874800b031c4800503284800503514800703584800d736548007009b49003009e4900b70a94900300dc4900500e849005011a4900401514900201534901e717149002018149009018f49004031a4900903264900903564900303594900b736449003009a4a003009d4a00d70aa4a00300da4a00900e64a009011a4a00401504a00301534a01e71714a00201864a00301904a00303194a00303214a00303254a003032d4a00303554a00303584a00d73654a00300994b003009c4b00f70ab4b00300d94b00300e14b00300e54b00300ed4b003011b4b00301504b00201524b01f71714b00201854b00301914b00303194b00203224b00203254b002032e4b00203544b00303574b00f73664b00300644c00500704c00500984c003009b4c01170ac4c00300d94c00200e24c00200e54c00200ee4c002011b4c00301504c00101514c02071714c00301854c00301914c00303184c00203234c003032f4c00203534c00303564c01173674c00300624d009006e4d00900974d003009a4d01370ad4d00300d84d00200e34d00300ef4d002014f4d00201514d02171724d00201854d00301914d00303184d00203234d003032f4d00203524d00303554d01373684d003039a4d00503a64d00500614e00300694e003006d4e00300754e00300964e00300994e01570ae4e00300d84e00200e34e00300ef4e002014f4e00201514e02171724e00301854e00301914e00303184e00203234e003032f4e00203514e00303544e01573694e00303984e00903a44e00900614f002006a4f002006d4f00200764f00200954f00300984f01770af4f00300d84f00200e34f00300ef4f002014e4f00301514f02271734f00201854f00301914f00303194f00203224f00203254f002032e4f00203504f00303534f017736a4f00303974f003039f4f00303a34f00303ab4f003006050002006b50003007750002009550002009750003709c5001470b05000200d95000200e25000200e55000200ee50002014e50002015050023717350002018650003019050003031950003032150003032550003032d50003035050002035250003735750014736b5000203975000203a05000203a35000203ac50002006051002006b51003007751002009451003009751002709d5101370b05100300d95100300e15100300e55100300ed51003014d51003015051023717351003018651004018f51004031051029034f51003035251002735851013736b5100303965100203a15100303ad51002006052002006b52003007752002009352003009652002709e5201370b15200300d152027014d52002014f5202571745200201875200b031052029034e52003035152002735952013736c5200303965200203a15200303ad52002006153002006a53002006d53002007653002009253003009553003709e5301470b25300300d153027014d53001014e53026717453003018853009031053002031253011732353003032653011733753002034d53003035053003735953014736d5300303965300203a15300303ad53002006154003006954003006d54003007554003009154003009454005709d5401670b35400300d15400200d35401070e35400300e65401070f654002014c54002014e54027717554002018a54005031054002031254011732354003032654011733754002034c54003034f54005735854016736e5400303975400203a05400203a35400203ac54002005c55022009055003009355007709c5501870b45500300d15500200d35501070e35500300e65501070f655002014c55002014e55028717655002031055002031255011732355003032655011733755002034b55003034e55007735755018736f55003039755003039f5500303a35500303ab55003005c56022008f5600800975601970b05600800d15600200d35601070e35600300e65601070f656002014c5602c031056029034a56008035256019736b56008039256022005c57002005e5700d706b57003006e5700e707c57002008e5700900975701970b05700900d157027010757003014b5702e031057029034957009035257019736b57009039257022005c58002005e5800d706b58003006e5800e707c5800200955800300985801570af5800300d158027010658004014a58003017758003031258002032358003033558002035058003035358015736a5800303925800203945800d73a15800303a45800e73b258002005c59002005e5900d706b59003006e5900e707c5900200945900300975901570b05900300d35900200e35900300f459002010659002010959002014959002017959002031259002032359003033559002034f59003035259015736b5900303925900203945900d73a15900303a45900e73b259002005c5a02200935a00300965a01570b15a00300d35a00200e35a00300f45a00201055a00301095a00201495a00201795a00203125a00203235a00303355a002034e5a00303515a015736c5a00303925a00203945a00d73a15a00303a45a00e73b25a002005c5b02200925b00300955b01670b15b00170b25b00300d35b00200e35b00300f45b00201035b00401095b003010d5b00101485b002017a5b00203125b00203235b00303355b002034d5b00303505b016736c5b001736d5b00303925b022005e5c002006b5c003007a5c00200915c00300945c004709a5c01270b05c00370b35c00300d35c00200e35c00300f45c00201025c00501095c00501485c002017a5c00203125c00203235c00303355c002034c5c003034f5c00473555c012736b5c003736e5c00303925c022005e5d002006b5d003007a5d00200905d00300935d004709b5d01270af5d00570b45d00300d35d00200e35d00300f45d00201035d00101055d00201095d002010d5d00101485d002017a5d00203125d00203235d00303355d002034b5d003034e5d00473565d012736a5d005736f5d00303945d00203a15d00303b05d002005e5e002006b5e003007a5e002008f5e00300925e004709c5e01970b55e00300d35e00200e35e00300f45e00201065e00101095e00201485e002017a5e00203125e00203235e00303355e002034a5e003034d5e00473575e01973705e00303945e00203a15e00303b05e002005e5f002006b5f003007a5f002008e5f00300915f005709c5f01a70b65f00300d35f00200e35f00300f45f00201065f00201095f00101495f00201795f00203125f00203235f00303355f00203495f003034c5f00573575f01a73715f00303945f00203a15f00303b05f002005e60002006b60003007a60002008d60003009060007709b6001c70b76000300d36000200e36000300f460002010760003014960002017960002031260002032360003033560002034860003034b6000773566001c73726000303946000203a16000303b060002005e61002006b61003007a61002008c61003008f61009709a6101e70b86100300d36100200e36100300f461002010761003014a61003017761003031261002032361003033561002034761003034a6100973556101e73736100303946100203a16100303b061002005e62002006b62003007a62002008b62003008e6202b70b96200300d36200200e36200300f462002014b6202e03126200203236200303356200203466200303496202b73746200303946200203a16200303b062002005e63002006b63003007a63002008a63003008d6302d70ba6300300d36300200e36300300f463002014d6302a03126300203236300303356300203456300303486302d73756300303946300203a16300303b063002005e64002006b64003007a6400200896403500d36400200e36400300f46400203126400203236400303356400203446403503946400203a16400303b064002005e65002006b65003007a6500200886503700d36500200e36500300f46500203126500203236500303356500203436503703946500203a16500303b065002005e66002006b66003007a66002009f6600900d36600200e36600300f466002031266002032366003033566002035a6600903946600203a16600303b066002005e6701e009f6700900d367023031267002032367003033567002035a6700903946700203a16700303b067002005f6801c009f6800900d468021031268025035a6800903946801e009f69009031369023035a6900903956901c009f6a009035a6a009009f6b009035a6b0090]=],
    [1]=[=[0220a01e01440a03b02820a03b03c10a01e00220b02a01370b05402760b05403b50b02a00220c034012d0c068026c0c06803ab0c03400350d002003e0d02101250d021014d0d002017d0d02102630d02102ab0d00202bb0d02103a20d02300350e002004a0e01d011c0e01d014d0e00201890e01d025b0e01d02ab0e00202c80e01d039a0e01d03c30e00200350f00200540f01b01140f01b014d0f00201930f01b02530f01b02ab0f00202d20f01b03920f01b03c30f002003210007005d1001a010d1001a014a10007019310002019c1001a024b1001c02a81000702da1001a038a1001a03c31000200311100900651101a01051101901491100901931100201a41101a02431101a02651100202a71100902e31101903821101a03c011007003112009006d1201a00fc1201a01491200901931200201ac1201a023b1201a02651200202a71200902eb1201a037a1201a03bf1200900311300900751301b00f41301b01491300901901300701b41301b02321301b02651300202a71300902f11301c03711301b03bf13009003114009007b1401f00ea1401f014914009018f1400901bc1401d02281401d02621400702a71400902f11400202fa1401d03671401d03bf14009003115009007b1500200851502100dd15021010715002014915009018f1500901c415021021c1502102611500902a71500902f115002030315021035b15021037d1500203bf1500900301600b007b16002008e1606801071600201481600b018f1600901cd16067026116009029a1600142a61600b02f116002030b16068037d1600203bf16009002f1700d007b1700200981705401071700201471700d018f1700901d71705302611700902991700342a51700d02bb1700142ee17007031517054037d1700203b21700143be1700b002f18002003a1800200781800700a41803b010418007014718002015218002018f1800901d91800201e31803b021f18002026118009029a1800442a51800d02ba1800342ed1800903221803b037d1800203b11800343bd1800d03d318001402e19003003a1900300771900900c119002010319009014619003015219003018219001418e1900b01d91900201ff19001020119001021f19002026119009029c1900342a41900f02b81900442ed19009033719002037a1900703b21900443bd1900d03d219003402e1a002003b1a00200771a00900c11a00201031a00901461a00201531a00201811a003418d1a00d01a31a00141d91a002021f1a00202601a00b029d1a00142a41a00f02b71a00342ed1a00903371a00203791a00903b41a00343bc1a00f03d01a004402d1b003003b1b00300771b00900c11b00201031b00901451b00301531b00301821b004418d1b00d01a21b00341d61b007021f1b002025f1b00d02a31b01102b81b00142ed1b00903371b00203791b00903b51b00143bc1b00f03cf1b003402d1c00200331c001003c1c00200771c00900c11c00201031c00901451c002014b1c00101541c00201841c003418c1c00f01a01c00441d51c009021c1c007025f1c002026a1c00202a31c01102ed1c00903371c00203791c00903bb1c01103d01c001402e1d00200321d003003b1d00200771d00900be1d00701031d00901461d002014a1d00301531d00201851d001418c1d00f019f1d00341d51d009021b1d009025e1d003026a1d00302a41d00f02ec1d00b03341d00703791d00903bb1d011002e1e00200331e002003b1e002006a1e00140761e00b00bd1e00900f61e00141021e00b01461e002014b1e00201531e002018b1e01101a01e00141d51e009021b1e009025e1e002026b1e00202a41e00f02eb1e00d03331e00903791e00903bc1e00f002e1f00200331f003003b1f00200691f00340751f00d008b1f00140bd1f00900f51f00341011f00d01171f00141461f002014b1f00301531f002018b1f01101d51f009021b1f009025d1f003026b1f00302a41f00f02eb1f00202f61f00203331f00903781f00b03bc1f00f002f20002003420001003a20002006a2000440752000d008a2000340bd2000900f62000441012000d011620003414720002014c20001015220002018c2000f01d520009021b20009025d20002026320001026c2000202a52000d02ea2000302f62000303332000903772000d03bc2000f002f21003003921003006c2100340742100f00882100440bd2100900f82100341002100f011421004414721003015121003018c2100f01d42100b021b21009025e21002026221003026b21002029e2100142a52100d02ea2100202f72100203332100903772100203822100203bd2100d003022003003822003006d2200140742200f00872200340bd2200900f92200141002200f011322003414822003015022003018c2200f01d32200d020e22001421a2200b025e22002026322002026b22002029d2200342a62200b02b92200142e92200302f72200303332200903762200303822200303b62200143bd2200d00312300300372300300732301100882300140bc2300b00ff23011011423001414923003014f23003018d2300d01d32300201de23002020d2300342192300d022f23001425e23002026323003026b23002029b2300442a72300902b82300342e92300202ef2300102f82300203262300143322300b03762300203832300203b52300343be2300b03d12300140322400300362400300732401100bb2400d00ff24011014a24003014e24003018624001418d2400d01d22400301de24003020e2400442192400d022e24003425f24002026424001026a24002029a2400342a82400702b92400442ea2400202ee2400302f72400203252400343312400d03472400143752400303832400303b32400443bf2400903d02400340332500500742500f00bb2500200c62500201002500f014b25005018525003418e2500b01a12500141d22500201df2500202102500342182500f022c25004425f25003026925003029b2500142a92500502bb2500342ea2500202ef2500202f72500203262500443312500d034625003437525002037b2500103842500203b22500343c02500703d12500440342600300742600f00ba2600300c62600301002600f014c26003018326004418f2600901a02600341d12600301df2600302112600142182600f022b2600342602600302682600302aa2600302bc2600142ea2600202ef2600302f72600203282600343302600f034426004437626002037a2600303832600203b32600143c12600503d32600340352700100742700f00ba2700200c72700201002700f014d2700101822700341902700701a12700441d12700201d72700101e027002021727011022c2700142612700302672700302ab2700102eb2700202f02700102f62700203292700143302700f034327003437627002037b2700203832700203c22700303d42700140752800d00b92800300c72800301012800d01832800141912800501a32800341d22800201d62800301df2800202172801102622800302662800302eb2800302f528003032f28011034428001437628002037b2800303832800203c328001006e2900140752900d00a22900300b92900200bf2900100c82900200fa2900141012900d01922900301a42900141d22900201d72900201df2900202182900f02632900502ec2900302f429003032f29011035d29003037729002037c29001038229002006d2a00340762a00b00892a00140a22a00300ba2a00200be2a00300c72a00200f92a00341022a00b01152a00141932a00101d22a00201d72a00301df2a00202182a00f02642a00302ed2a00302f32a00303302a00f035d2a00303772a00303812a003006b2b00440772b00900882b00340a12b00200a42b00100ba2b00200bf2b00200c72b00200f72b00441032b00901142b00341d32b00201d82b00101de2b00202182b00f02652b00102ee2b00302f22b00303302b00f035c2b002035f2b00103782b00303802b003006a2c00340782c00700892c00440a12c00100a42c00200ba2c00200bf2c00300c72c00200f62c00341042c00701152c00441d32c00301dd2c00302192c00d02ef2c00503302c00f035c2c001035f2c00203792c003037f2c003006b2d00140792d005008b2d00340a02d00200a42d00200bb2d00200c02d00100c62d00200f72d00141052d00501172d00341d42d00301dc2d00302122d00142192d00d02f02d00303312d00d035b2d002035f2d002037a2d003037e2d003007a2e003008c2e001409d2e001009f2e00300a42e00300a92e00100bb2e00300c52e00301062e00301182e00141d52e00301db2e00302112e003421a2e00b022d2e00142f12e001032a2e00143312e00d03582e001035a2e003035f2e00303642e001037b2e005007b2f001009d2f00500a42f00600bc2f00300c42f00301072f00101d62f00301da2f003020f2f004421b2f009022c2f00343292f00343322f00b03452f00143582f005035f2f006037c2f003009d3000100a03000200a43000200a93000100bd3000300c33000301d730005020e30003421c30007022d30004432730004433330009034430003435830001035b30002035f30002036430001037d3000100a03100200a43100200be3100300c23100301d831003020f31001421d31005022f31003432631003433431007034531004435b31002035f3100200a13200200a43200200bf3200501d932001021e32003023032001432732001433532005034732003435c32002035f3200200a13300400c033003016c33006021f33001033633003034833001435c3300400a23400300c134001016a3400b033734001035d3400300a235003016735004016b35009717435007035d3500300a23600301653600301683600f717736005035d3600300a237003016137005016637014717a37004035d3700300a138005016038003016338019717c38003035c3800500a03900300a33900170a439003015f3900301623901b717d39003035b39003035e39001735f3900300a03a00200a23a00370a53a002015e3a00301613a01d717e3a003035b3a002035d3a00373603a002009f3b00300a23b00370a53b003015d3b00301603b01f717f3b003035a3b003035d3b00373603b003009e3c00300a13c00570a63c003015c3c003015f3c02171803c00302d63c00303593c003035c3c00573613c003009e3d00200a03d00770a73d002015a3d003015d3d02471813d00302d63d00303593d002035b3d00773623d002009d3e00300a03e00770a73e00301593e003015c3e02671823e00202d53e00403583e003035b3e00773623e003009c3f003009f3f00970a83f00301583f003015b3f02871833f00202d53f00202d83f00103573f003035a3f00973633f003009b40003009e4000b70a940003015740003015a4002971834000302d54000202d84000203564000303594000b736440003009b41002009d4100d70aa4100201564100301594102b71844100202d44100202d84100203564100203584100d736541002009a42003009d4200570a44200670aa4200301554200301584202d71854200202d44200202d842002035542003035842005735f42006736542003009943003009c4300570a54300670ab4300301554300201574302e71854300202cf4300102d24300402d84300402df43001035443003035743005736043006736643003009944002009b4400570a64400670ac4400201544400301574401b717244008017a4400c71864400102cf4400702d844008035444002035644005736144006736744002009845003009b4500570a64500670ac4500301534500301564501b71714500d017e4500871864500202cf4500102d44500202d84500202df45001035345003035645005736145006736745003009746003009a4600770a54600870ad4600301534600201554601c717146003017946007018046006718646003018a4600502d44600202d846002035246003035546007736046008736846003009747006009d4700570a44700670aa4700601524700301554701c717147002017d4700501824700571874700a02d54700202d847002035247006035847005735f47006736547006009648007009d4800d70aa4800701514800301544801d71714800201804800501854800271874800b02d54800202d848002031c4800503284800503514800703584800d736548007009b49003009e4900b70a94900300dc4900500e84900501514900201534901e717149002018149009018f4900402d549004031a4900903264900903564900303594900b736449003009a4a003009d4a00d70aa4a00300da4a00900e64a00901504a00301534a01e71714a00201864a00301904a00302d54a00403194a00303214a00303254a003032d4a00303554a00303584a00d73654a00300994b003009c4b00f70ab4b00300d94b00300e14b00300e54b00300ed4b00301504b00201524b01f71714b00201854b00301914b00302d64b00303194b00203224b00203254b002032e4b00203544b00303574b00f73664b00300644c00500704c00500984c003009b4c01170ac4c00300d94c00200e24c00200e54c00200ee4c00201504c00101514c02071714c00301854c00301914c00302d64c00303184c00203234c003032f4c00203534c00303564c01173674c00300624d009006e4d00900974d003009a4d01370ad4d00300d84d00200e34d00300ef4d002014f4d00201514d02171724d00201854d00301914d00303184d00203234d003032f4d00203524d00303554d01373684d003039a4d00503a64d00500614e00300694e003006d4e00300754e00300964e00300994e01570ae4e00300d84e00200e34e00300ef4e002014f4e00201514e02171724e00301854e00301914e00303184e00203234e003032f4e00203514e00303544e01573694e00303984e00903a44e00900614f002006a4f002006d4f00200764f00200954f00300984f01770af4f00300d84f00200e34f00300ef4f002014e4f00301514f02271734f00201854f00301914f00303194f00203224f00203254f002032e4f00203504f00303534f017736a4f00303974f003039f4f00303a34f00303ab4f003006050002006b50003007750002009550002009750003709c5001470b05000200d95000200e25000200e55000200ee50002014e50002015050023717350002018650003019050003031950003032150003032550003032d50003035050002035250003735750014736b5000203975000203a05000203a35000203ac50002006051002006b51003007751002009451003009751002709d5101370b05100300d95100300e15100300e55100300ed51003014d51003015051023717351003018651004018f51004031051029034f51003035251002735851013736b5100303965100203a15100303ad51002006052002006b52003007752002009352003009652002709e5201370b15200300d152027014d52002014f5202571745200201875200b031052029034e52003035152002735952013736c5200303965200203a15200303ad52002006153002006a53002006d53002007653002009253003009553003709e5301470b25300300d153027014d53001014e53026717453003018853009031053002031253011732353003032653011733753002034d53003035053003735953014736d5300303965300203a15300303ad53002006154003006954003006d54003007554003009154003009454005709d5401670b35400300d15400200d35401070e35400300e65401070f654002014c54002014e54027717554002018a54005031054002031254011732354003032654011733754002034c54003034f54005735854016736e5400303975400203a05400203a35400203ac54002005c55022009055003009355007709c5501870b45500300d15500200d35501070e35500300e65501070f655002014c55002014e55028717655002031055002031255011732355003032655011733755002034b55003034e55007735755018736f55003039755003039f5500303a35500303ab55003005c56022008f5600800975601970b05600800d15600200d35601070e35600300e65601070f656002014c5602c031056029034a56008035256019736b56008039256022005c57002005e5700d706b57003006e5700e707c57002008e5700900975701970b05700900d157027014b5702e031057029034957009035257019736b57009039257022005c58002005e5800d706b58003006e5800e707c5800200955800300985801570af5800300d158027014a5800301775800302f858003031258002032358003033558002035058003035358015736a5800303925800203945800d73a15800303a45800e73b258002005c59002005e5900d706b59003006e5900e707c5900200945900300975901570b05900300d35900200e35900300f45900201495900201795900202f759004031259002032359003033559002034f59003035259015736b5900303925900203945900d73a15900303a45900e73b259002005c5a02200935a00300965a01570b15a00300d35a00200e35a00300f45a00201495a00201795a00202f75a00202fa5a00203125a00203235a00303355a002034e5a00303515a015736c5a00303925a00203945a00d73a15a00303a45a00e73b25a002005c5b02200925b00300955b01670b15b00170b25b00300d35b00200e35b00300f45b00201485b002017a5b00202f65b00302fa5b00203125b00203235b00303355b002034d5b00303505b016736c5b001736d5b00303925b022005e5c002006b5c003007a5c00200915c00300945c004709a5c01270b05c00370b35c00300d35c00200e35c00300f45c00201485c002017a5c00202f45c00402fa5c00302fe5c00103125c00203235c00303355c002034c5c003034f5c00473555c012736b5c003736e5c00303925c022005e5d002006b5d003007a5d00200905d00300935d004709b5d01270af5d00570b45d00300d35d00200e35d00300f45d00201485d002017a5d00202f35d00502fa5d00503125d00203235d00303355d002034b5d003034e5d00473565d012736a5d005736f5d00303945d00203a15d00303b05d002005e5e002006b5e003007a5e002008f5e00300925e004709c5e01970b55e00300d35e00200e35e00300f45e00201485e002017a5e00202f45e00102f65e00202fa5e00202fe5e00103125e00203235e00303355e002034a5e003034d5e00473575e01973705e00303945e00203a15e00303b05e002005e5f002006b5f003007a5f002008e5f00300915f005709c5f01a70b65f00300d35f00200e35f00300f45f00201495f00201795f00202f75f00102fa5f00203125f00203235f00303355f00203495f003034c5f00573575f01a73715f00303945f00203a15f00303b05f002005e60002006b60003007a60002008d60003009060007709b6001c70b76000300d36000200e36000300f46000201496000201796000202f76000202fa60001031260002032360003033560002034860003034b6000773566001c73726000303946000203a16000303b060002005e61002006b61003007a61002008c61003008f61009709a6101e70b86100300d36100200e36100300f461002014a6100301776100302f861003031261002032361003033561002034761003034a6100973556101e73736100303946100203a16100303b061002005e62002006b62003007a62002008b62003008e6202b70b96200300d36200200e36200300f462002014b6202e02f86200303126200203236200303356200203466200303496202b73746200303946200203a16200303b062002005e63002006b63003007a63002008a63003008d6302d70ba6300300d36300200e36300300f463002014d6302a03126300203236300303356300203456300303486302d73756300303946300203a16300303b063002005e64002006b64003007a6400200896403500d36400200e36400300f46400203126400203236400303356400203446403503946400203a16400303b064002005e65002006b65003007a6500200886503700d36500200e36500300f46500203126500203236500303356500203436503703946500203a16500303b065002005e66002006b66003007a66002009f6600900d36600200e36600300f466002031266002032366003033566002035a6600903946600203a16600303b066002005e6701e009f6700900d367023031267002032367003033567002035a6700903946700203a16700303b067002005f6801c009f6800900d468021031268025035a6800903946801e009f69009031369023035a6900903956901c009f6a009035a6a009009f6b009035a6b0090]=],
}
local NEW_YEAR_ART={
    [0]=[=[2e50600302e407005003f0800202e408005003e0900402e509003003e0a004003f0b00202e70d00202f20d00303010d00340a40e00302e70e00202f20e00303000e00540400f002004f0f00300a40f00302e80f00102f20f00203000f005404010002004f1000300a31000402e81000202f110003030010005404111001004f1100200601100340a31100200a61100202e81100202f111003030111003404112002004e12003005f1200540a21200200a61200202dd1200142e81200202f112003004113002004e13003005f1300540a21300200a61300202dc1300342e91300102f11300202fd13001404114002004e14003005f14005409e1400100a11400300a61400400ac1400101111400302dd1400342e91400202f01400302fc14003404215001004e15002006015003409e1500600a61500701111500302de1500342e91500202f01500302fb15003434b15001003416001404216002004d16003009e1600100a21600200a61600200ac1600101091600201111600301181600242df1600342e91600202f01600302fa16003434916004003317003404217002004d17003005c1700140a21700200a617002010a1700101111700301181700142e01700342ea1700102f01700202f917003434617007003418003404218002004d18003005b1800340a31800200a618002010a1800201111800301171800242e11800342ea1800202ef1800302f818003434418005034c1800203b718003003519003404319001004d19002005a1900340a31900200a619001010b1900101111900301171900142e21900342ea1900202ef1900302f719003434119006034c1900203b71900300361a00340431a002004c1a00300591a00340a31a004010b1a00201111a00301161a00242d11a00202e31a00342f61a003433f1a005034d1a00203ad1a00203b71a00303c01a00240371b00340431b002004c1b00300581b00340a41b00301041b001410c1b00101111b00301161b00142d01b00402e41b00342f51b003433c1b006034d1b00203ae1b00103b71b00303c01b00140381c00340431c002004c1c00300571c00340a41c00301041c003410c1c00201111c00301151c002411f1c00102d01c00402e51c00142f41c003433b1c004034e1c00203ae1c00203b71c00303bf1c00240391d00340441d001004c1d00200561d00341061d003410d1d00101111d00301151d001411d1d00302d01d00402d71d00102f51d001433b1d002034e1d00203af1d00103b71d00303bf1d001403a1e00340441e002004b1e00300551e00341081e003410d1e00201141e002411b1e00302d11e00202d71e00503041e001033c1e002034e1e00203af1e00203b71e00303be1e002403b1f00340441f002004b1f00300541f003410a1f00341191f00302d71f00903001f005033c1f002034f1f00203b01f00103b71f00303be1f001403c20003405320003410c2000141172000302db2000902fc20005033d20002034f2000203b02000203b72000303bd20002402621002003d2100340522100341172100102df2100502f821005033d2100203502100203a62100143b12100103b72100303bd21001402522004003e2200140512200340912200100b82200101112200302e32200102ed2200302f822001033d2200203502200203a62200343b12200203b72200303bc2200243c922001002523004002c2300100522300140902300500b52300501022300a01102300501182300a02ec23005033e2300203512300203a82300343b22300103b72300303bc2300143c723003002624002002c2400500652400100902400800b22400801022400a01102400501182400a02ec24005033e24002034f2400403aa2400343b22400203bb2400243c524003002c25009006125005008f2500300942500700af2500700b82500301022500a01102500501182500a02e32500102ec2500502f825001033f25002034d2500603ac2500343c325003003026009005d26005008f2600300972600800ab2600800b826003010c2600101112600302df2600502ed2600302f826005033f26002034b26003034e2600373512600303ae2600343c126003003427009005927005008f27003009b2700700a82700700b827003010a2700301172700142db2700502f827009033f27002034827004034c2700573512700303b02700143bf27003003828005005528005008f28003009e2800e00b82800301082800301172800342d72800502fc2800903402800203462800303492800973522800303822800103bf28001003c29001005529001008e2900300a12900800b929003010629003010e2900241152900201192900342d72900103002900503092900203402900203442900303472900b73522900303812900900482a003008e2a00300a32a00400b92a00301042a003010e2a00141112a00301162a001011b2a00342e62a00143042a00103082a00403412a00403452a00e73532a00303812a00f03b72a00300472b005008e2b00300a22b00600b32b00240b92b00301042b001010d2b00241112b00301162b002011d2b00342e52b00342f62b00143082b00403412b00303442b00f73532b00403812b00303892b00e03a42b00c03b62b00503c02b00c00472c005008d2c00300a22c00600b22c00440ba2c003010d2c00141112c00301172c001011f2c00142e42c00342f52c00343082c00403422c00303452c00e73532c00603812c003038f2c00903a42c00c03b62c00503c02c00c00472d005008d2d003009a2d00240a22d00600b22d00440ba2d003010c2d00241112d00301172d00202e32d00342f62d00343092d00203422d00303452d01073552d00503812d00303952d00303a42d00c03b62d00503c02d00c003c2e00100482e00300552e001008d2e00300992e00440a12e00300a62e00300b32e00240ba2e003010c2e00141112e00301182e00102e22e00342ea2e00302f02e00202f72e00343432e00303462e01073562e00603802e00303952e00303b72e00300382f00500552f005008d2f00200992f00440a12f00300a62f00300bb2f002010b2f00241112f00301182f00202e12f00342ea2f00302f02f00202f82f00343432f00303462f01273582f00503802f00303942f00303b02f001003430005005530009008c30003009a3000240a13000300a63000300bb30003010b3000141113000301193000102e03000342ea3000202f13000102f93000343443000303473001273593000503803000303943000303ae3000303bf30001403031005005931009008c3100300a03100300a73100300bb31003010a3100241113100301193100202df3100342e93100302f13100202fa31003434431003034731015735c3100403803100303943100303ac3100303bf31003402c32005005d32009008c3200600a03200300a73200300b83200601113200302de3200342e93200302f13200202fb32003434432003034732017735e32005038032003038d3200243943200303aa3200303c132003402c33001006133005006a33002008b33003008e3300370913300500a03300300a73300300b43300500b93300370bc3300301113300302dd3300342e93300302f13300202fc33003434433003034733018735f33005038033003038c3300443943300303a83300303b33300243bc3300203c333003403f34001406534001006934004008b34003008e34007709534004009f3400300a83400300b13400400b53400770bc3400302de3400142e93400202f23400102fd34003434434003034734019736034004038034003038c3400443933400303a63400303b33400143b73400303bd3400103c534003403e35003405335001406935004008b35003008e3500a709835005009f3500300a83500300ad3500500b23500a70bc3500302e83500302f23500202fe3500143443500203463501b736135004038035003038d3500243933500303a63500103b23500243b73500303bd3500203c735003403d36003405236003406a36002008a36003008d3600f709c3600500a93600500ae3600f70bd3600302d83600342e83600302f23600203433600303463601b736136005037f3600303933600303b23600143b73600303be3600103c936001403c37003405337003408a37003008d3700470933700b709e3700300a93700300ac3701170bd3700302d73700542e83700302f23700203433700303463701c736237004037f3700303933700303b13700243b73700303be37002003b38003404438003004c38002005438003408a38003008d3800370943800a709e3800300a93800300ac3800570b33800a70bd3800302d73800542e83800202f33800103433800303463801d736338004037f3800903933800303b13800143b73800303bf38001003a39003404439003004c39002005539003408a39003008d39003709439009709d3900300aa3900300ad3900370b43900970bd3900302d73900542e73900302f33900203433900303463901d736339004037f3900303823900573873900703923900303b03900243b73900303bf3900200393a00340443a002004d3a00100563a00340893a003008c3a00570933a00a709d3a00300aa3a00300ad3a00370b43a00a70be3a00302d83a00342e73a00302f33a00203293a00303433a00303463a01e73643a003037f3a00303823a00b738d3a00803b03a00143b73a00303c03a00100383b00340433b003004d3b00200573b00340893b003008c3b011709d3b00300aa3b00300ad3b00470b33b00b70be3b00303283b00403433b00203453b02073653b003037f3b00303823b01073923b00303af3b00243b73b00303c03b00200373c00340433c003004d3c00200583c00340893c003008c3c010709c3c00300ab3c00300ae3c00b70bb3c00370be3c00303283c002032b3c00203423c00303453c02073653c003037f3c00303823c01073923c00303af3c00143b73c00303c13c00100363d00340433d003004d3d00200593d00340893d003008c3d010709c3d00300ab3d00300ae3d00a70bc3d00270be3d00303273d003032b3d00203423d00303453d02173663d003037f3d00303823d00473883d00a73923d00303ae3d00243b73d00303c13d00200353e00340433e002004e3e001005a3e003408a3e002008c3e00970973e005709c3e00300ab3e00300ae3e00a70bc3e00270be3e00202f43e00303253e004032b3e003032f3e00103423e00303453e02173663e003037e3e00303813e00473893e00873913e00303b73e00300343f00340423f003004e3f002005b3f003408a3f003008d3f00770983f003709b3f00300ac3f00300af3f00a70bb3f00270bd3f00302f33f00503243f005032b3f00503423f00203443f02073643f006037e3f00303813f00473893f00873913f00303b73f003003540001404240003004e40002005c40003408a40003008d40007709840002709a4000400ac4000400b04000d70bd4000302f340005032540001032740002032b40002032f4000103414000303444001e736240003036740003037e40003038140005738840009739140003004241003004e41002005d41001408a41003008d41008709741003709a4100400ac4100400b04100d70bd4100302f441003032841001032b4100203414100303444101b735f41004036741004037e41003038141010739141003002f42003404242002004f42001008a42003008d4200c70994200400ad4200400b14200c70bd42003032842002032b42001034142003034442019735d42003036842003037e42003038142010739142003002e43005404143003004f43002008b43003008e4300a70984300500ad4300500b24300a70bc43003032943003034243003034543016735b43003036843004037e4300303814300f739043003002e44005404144003004f44002008b44003008e4400a70984400400ae4400400b24400a70bc44003032944003034244003034544014735944003036944003037e4400303814400a738d44003739044003002e45005404145003004f45002008c45003008f4500870974500400af4500400b34500870bb45003034245003034545012735745003036945003037f45002038145009738e45002739045003002f46003404146002005046001008c4600500914600570964600500af4600500b44600570b94600503424600303454600f735446003036a46003037f46003038246008738e46002739046002004047003005047002008d4700d00b04700d03434700303464700c735247003036a47003037f47003038247009738d47002738f47003004048003005048002008f4800700b44800703434800303464800a735048003036a48004037f4800403834800c738f48002008e4900300934900100b64900100b949003034349003034649008734e49003035a49003036b49003037f4900503844900a738e49003008e4a00300b94a00303444a00303474a004734b4a004035a4a003036b4a00403804a00403844a009738d4a003008e4b00300b94b00303444b00303474b00273494b003035a4b001035c4b001036c4b00303814b00403854b007738c4b00400514c002008d4c00300ba4c00303454c00503594c002035c4c002036c4c00403814c00503864c004738a4c00600504d004008d4d00300ba4d00303454d00303564d00103594d002035c4d00203604d001036d4d00303824d00d00504e004008d4e00300ba4e003013b4e00303464e00303564e005035c4e005036d4e00303834e00a00514f002008c4f00300bb4f003013b4f00303464f00303564f00103594f002035c4f00203604f001036e4f00303864f003038a4f002008c5000300bb50003013a50002013d50001034750003035950002035c50002036c50005038650003008c5100300bb51003013a51001013d51002034751003035a51001035c51001036a51003036d51002736f51003038551003008b5200300bc52003013952002013d52002034852003035a52003036752004036b52004736f52003038552003008b5300300bc53003013653001013853003013d53003014253001034853003035a53003036553003036853008737053003038553003008b5400300bc54003013654005013d5400603485400403635400303665400a737054003038554003008a5500300bd55003013655001013955002013d5500201425500103495500303615500303645500d737155003038555003008a5600300bd56003013956002013d56002034956003035f5600303625600f737156003038556003008a5700300bd57003013a57002013d57002034a57003035c57003035f57013737257003038457003007f5800d00be5800300ca58001013a58004034a58003035a58003035d58014737158004038458003007f5900d00bd5900400c759004013b59003034b59003035859003035b59014736f59005038459003007f5a00c00bb5a00600c45a007013b5a003034b5a00303565a00303595a013736c5a00603845a00300825b00700ba5b00600c15b007034c5b00303535b00403575b013736a5b00603845b00300855c00700b85c00d034c5c00303515c00303545c01473685c00503845c00300885d00700b75d00b034c5d00603525d01473665d00503835d003008b5e00700b55e00a034d5e00303505e01473645e00503835e003008e5f00700b45f008034d5f00303505f01173615f00603835f00300916000400b560004034e6000303516000e735f6000603786000e00946100100b561002034e6100303516100c735d6100503786100d034f62003035262009735b6200503786200c034f63003035263007735963005037e6300b03506400303536400373566400603836400c035065003035365001735465006038965006035166006038e660010351670040352680010]=],
    [1]=[=[10209003011f0900341010a005011e0a00541010b005011e0b00543a50b00303c80b00341020c003011f0c00343a40c00503c70c00541110d00303a40d00503c70d00541110e00303770e00303a40e00503c70e00541060f00101110f00303770f00303a50f00303b70f00303c80f003410510003011110003011c1000143761000203791000103b710003010611002011111003011b1100343761100103791100203b711003010612003011112003011b1200243751200203791200203a81200203b71200303c512002410713002011113003011a13003437213001037413003037913003037e1300103a91300203b71300303c413002410714003011114003011a1400242e81400202f11400303721400503791400603a91400203b71400303c41400241081500301111500301191500342e81500202f115003034b15001037215001037515002037915002037e1500103aa1500203b71500303c31500241091600201111600301181600342e91600202f01600303491600403751600203791600203aa1600203b71600303c31600240fe1700141091700301111700301181700242e21700142e91700202f01700303461700703761700203791700203ab1700203b71700303c217002404218002004d1800300fd18004410a1800201111800301171800341241800102e11800342e91800202f01800302f818001434418005034c1800203761800403ab1800203b71800303c218002404219002004d1900300ff19003410a1900301111900301171900241221900402e21900342ea1900202ef1900302f719003434119006034c1900203771900303ac1900203b71900303c11900240431a002004c1a00301001a004410b1a00101161a00341211a00302e31a00342ea1a00202ef1a00302f61a003433f1a005034d1a00203771a00303ad1a00203b71a00303c01a00240431b002004c1b00301021b00441171b001411f1b00402e41b00342ea1b00202ef1b00302f51b003433c1b006034d1b00203ad1b00203b71b00303c01b00240431c002004c1c00301041c003411d1c00402e51c00342eb1c00202ee1c00302f41c003433b1c004034e1c002039e1c00143ae1c00203b71c00303bf1c002403b1d00140431d002004c1d00301051d004411c1d00302e61d00342eb1d00202ee1d00302f31d003433b1d002034e1d002039e1d00343ae1d00203b71d00303bf1d00243d11d001003a1e00340441e002004b1e00300551e00141071e001411a1e00402de1e00102e71e00342f21e003433c1e002034e1e00203a01e00243af1e00203b71e00303be1e00243cf1e003003b1f00340441f002004b1f00300541f003411b1f00102de1f00402e81f00142f11f00342fd1f001033c1f002034f1f00203a21f00243af1f00203be1f00243ce1f002003c20003404420002004b2000300532000342de2000702f22000142fa20004033d20002034f2000203a32000343b02000203bd2000243cc20002003d21003404421002004b2100300522100342e12100702f721004033d2100203502100203a52100343ca21003003e22003404522002004a2200300512200340912200100b82200100f422002011122003012e2200202e42200402ed2200302f422004033d2200203502200203a72200243c822003003f23003404523002004a2300300502300340902300500b52300500f32300400fb2300d011023005011c2300e012d2300402e72300102ec2300502f423001033e2300203512300203a92300243c723002004024003404f2400340902400800b22400800f32400400fb2400d011024005011c2400e012d2400402e72400102ec2400502f424001033e24002034f2400403aa2400343c524002003525001004125003404e25003408f2500300942500700af2500700b82500300f42500200fb2500d011025005011c2500e012e2500202e42500402ec2500502f425004033f25002034d2500603ac2500143c325003003526005004226001404d26003405c26001008f2600300972600800ab2600800b82600301112600302e12600402ed2600302f426007033f26002034b26003034e2600373512600303c326001003527008004e27001405827005008f27003009b2700700a82700700b82700302de2700402e92700142f727007033f27002034827004034c27005735127003003928008005528004008f28003009e2800e00b82800301082800102de2800102e82800342f32800142fa28004034028002034628003034928009735228003038228001003c29005005129005008e2900300a12900800b929003010629004011c2900142e72900342f22900342fd2900103402900203442900303472900b73522900303812900900402a00100482a00300512a001008e2a00300a32a00400b92a00301052a003011b2a00442e62a00342eb2a00302ef2a00202f32a00343412a00403452a00e73532a00303812a00f03942a00203b72a00303da2a00200472b005008e2b00300a22b00600b32b00240b92b00301032b004011d2b00342e52b00342eb2b00302ef2b00202f42b00343412b00303442b00f73532b00403812b00303892b00e039b2b01003b62b00503c52b01103d92b00400472c005008d2c00300a22c00600b22c00440ba2c00301012c004010c2c001411e2c00442e42c00342ea2c00302f02c00202f52c00343422c00303452c00e73532c00603812c003038f2c009039b2c01003b62c00503c52c01103d92c00400402d00100472d00500512d001008d2d003009a2d00240a22d00600b22d00440ba2d00301002d003010b2d00341182d00101202d00442e32d00342ea2d00302f02d00202f62d00343422d00303452d01073552d00503812d00303942d004039b2d01003b62d00503c52d01103da2d002003c2e00500482e00300512e005008d2e00300992e00440a12e00300a62e00300b32e00240ba2e00300fe2e004010b2e00241112e00301172e00301222e00342e22e00342ea2e00302f02e00202f72e00343432e00303462e01073562e00603802e00303952e00303b72e00300392f00400512f008008d2f00200992f00440a12f00300a62f00300bb2f00200ff2f001010a2f00341112f00301182f00201232f00442e32f00142e92f00302f12f00202f82f00343432f00303462f01273582f00503802f00303942f003003530005004330001405530008008c30003009a3000240a13000300a63000300bb30003010a3000241113000301183000301253000142e93000302f13000202f930001434430003034730012735930005038030003039430003003531001004231003404f31001405831005008c3100300a03100300a73100300bb3100301093100341113100301193100202e93100302f131002034431003034731015735c3100403803100303943100303ac31001004132003404e32003405c32001008c3200600a03200300a73200300b83200601083200341113200301193200302e83200302f232002034432003034732017735e32005038032003038d3200243943200303aa3200303c332001404033003404f33003408b33003008e3300370913300500a03300300a73300300b43300500b93300370bc33003010833002411133003011a3300302e83300302f233002034433003034733018735f33005038033003038c3300443943300303a93300203c333003403f34003404534003004b34002005034003408b34003008e34007709534004009f3400300a83400300b13400400b53400770bc34003010734003411134003011b34002034434003034734019736034004038034003038c3400443933400303a73400203c534002403e35003404535003004b35002005135003408b35003008e3500a709835005009f3500300a83500300ad3500500b23500a70bc35003010735002411135003011b3500303443500203463501b736135004038035003038d3500243933500303a53500303c735002403d36003404436003004c36002005236003408a36003008d3600f709c3600500a93600500ae3600f70bd36003010636003411136003011c3600203433600303463601b736136005037f3600303933600303a33600303c836003403c37003404437003004c37002005337003408a37003008d3700470933700b709e3700300a93700300ac3701170bd37003010737001411137003011c3700303433700303463701c736237004037f3700303933700303a23700203b13700243be3700203ca37003403b38003404438003004c38002005438003408a38003008d3800370943800a709e3800300a93800300ac3800570b33800a70bd38003011138003011d3800103433800303463801d736338004037f3800903933800303a03800203b03800243bf3800203cc38002403c39001404439003004c39002005539003408a39003008d39003709439009709d3900300aa3900300ad3900370b43900970bd3900301113900303433900303463901d736339004037f39003038239005738739007039239003039e3900303b03900243b73900303bf3900203ce3900240433a003004d3a00200563a00140893a003008c3a00570933a00a709d3a00300aa3a00300ad3a00370b43a00a70be3a00301113a00303433a00303463a01e73643a003037f3a00303823a00b738d3a008039e3a00103af3a00243b73a00303c03a00203cf3a00340433b003004d3b00200893b003008c3b011709d3b00300aa3b00300ad3b00470b33b00b70be3b00301023b00341113b003011f3b00303433b00203453b02073653b003037f3b00303823b01073923b00303af3b00243b73b00303c03b00203d13b00140433c003004d3c00200893c003008c3c010709c3c00300ab3c00300ae3c00b70bb3c00370be3c00301013c005411e3c00503423c00303453c02073653c003037f3c00303823c01073923c00303ae3c00243b73c00303c13c00200433d003004d3d00200893d003008c3d010709c3d00300ab3d00300ae3d00a70bc3d00270be3d00300de3d00301013d005411e3d00503423d00303453d02173663d003037f3d00303823d00473883d00a73923d00303ae3d00243b73d00303c13d00200423e003004e3e002008a3e002008c3e00970973e005709c3e00300ab3e00300ae3e00a70bc3e00270be3e00200dd3e00401023e003411f3e00303423e00303453e02173663e003037e3e00303813e00473893e00873913e00303ad3e00243b73e00303c23e00200423f003004e3f002008a3f003008d3f00770983f003709b3f00300ac3f00300af3f00a70bb3f00270bd3f00300dd3f00200e03f00203423f00203443f02073643f006037e3f00303813f00473893f00873913f00303ac3f00243b73f00303c33f002008a40003008d40007709840002709a4000400ac4000400b04000d70bd4000300dc4000300e04000203414000303444001e736240003036740003037e4000303814000573884000973914000303ac4000243b74000303c340002008a41003008d41008709741003709a4100400ac4100400b04100d70bd4100300da4100400e04100300e44100103414100303444101b735f41004036741004037e4100303814101073914100303ab4100243b74100303c441002008a42003008d4200c70994200400ad4200400b14200c70bd4200300d94200500e042005034142003034442019735d42003036842003037e4200303814201073914200303ab4200243b74200303c442002008b43003008e4300a70984300500ad4300500b24300a70bc4300300da4300100dc4300200e04300200e443001034243003034543016735b43003036843004037e4300303814300f73904300303aa4300243b74300303c543002008b44003008e4400a70984400400ae4400400b24400a70bc4400300dd4400100e044002034244003034544014735944003036944003037e4400303814400a738d4400373904400303aa4400243b74400303c544002008c45003008f4500870974500400af4500400b34500870bb4500300dd4500200e045001034245003034545012735745003036945003037f45002038145009738e4500273904500303a94500243b74500303c645002008c4600500914600570964600500af4600500b44600570b94600500de4600303424600303454600f735446003036a46003037f46003038246008738e4600273904600203b746003008d4700d00b04700d00de4700303434700303464700c735247003036a47003037f47003038247009738d47002738f4700303b747003008f4800700b44800703434800303464800a735048003036a48004037f4800403834800c738f4800203a54800343b74800303c848003008e4900300934900100b64900100b949003034349003034649008734e49003035a49003036b49003037f4900503844900a738e4900303a44900543b74900303c749005008e4a00300b94a00303444a00303474a004734b4a004035a4a003036b4a00403804a00403844a009738d4a00303a44a00543c74a005008e4b00300b94b00303444b00303474b00273494b003035a4b001035c4b001036c4b00303814b00403854b007738c4b00403a44b00543c74b005008d4c00300ba4c00303454c00503594c002035c4c002036c4c00403814c00503864c004738a4c00603a54c00343c84c003008d4d00300ba4d00303454d00303564d00103594d002035c4d00203604d001036d4d00303824d00d008d4e00300ba4e00302c24e00303464e00303564e005035c4e005036d4e00303834e00a008c4f00300bb4f00302c24f00303464f00303564f00103594f002035c4f00203604f001036e4f00303864f003038a4f002008c5000300bb5000302c15000202c450001034750003035950002035c50002036c50005038650003008c5100300bb5100302c15100102c451002034751003035a51001035c51001036a51003036d51002736f51003038551003008b5200300bc5200302c05200202c452002034852003035a52003036752004036b52004736f52003038552003008b5300300bc5300302bd5300102bf5300302c45300302c953001034853003035a53003036553003036853008737053003038553003008b5400300bc5400302bd5400502c45400603485400403635400303665400a737054003038554003008a5500300bd5500302bd5500102c05500202c45500202c95500103495500303615500303645500d737155003038555003008a5600300bd5600302c05600202c456002034956003035f5600303625600f737156003038556003008a5700300bd5700302c15700202c457002034a57003035c57003035f57013737257003038457003007f5800d00be5800300ca5800102c158004034a58003035a58003035d58014737158004038458003007f5900d00bd5900400c75900402c259003034b59003035859003035b59014736f59005038459003007f5a00c00bb5a00600c45a00702c25a003034b5a00303565a00303595a013736c5a00603845a00300825b00700ba5b00600c15b007034c5b00303535b00403575b013736a5b00603845b00300855c00700b85c00d034c5c00303515c00303545c01473685c00503845c00300885d00700b75d00b034c5d00603525d01473665d00503835d003008b5e00700b55e00a034d5e00303505e01473645e00503835e003008e5f00700b45f008034d5f00303505f01173615f00603835f00300916000400b560004034e6000303516000e735f6000603786000e00946100100b561002034e6100303516100c735d6100503786100d034f62003035262009735b6200503786200c034f63003035263007735963005037e6300b03506400303536400373566400603836400c035065003035365001735465006038965006035166006038e660010351670040352680010]=],
}
local ADDITIONAL_FESTIVE_ART={
    city={[0]=[=[38a0d005038a0e00503890f006038910003038c10001538d10003005d11011038911002038b11003538e11002005d12011038812002038a12005538f12001005d13002006c13002038813001038913003538c13001038d13003505d14002006c14002038814003538b14003038e14003505d15002006c15002030415001038715003538a15002038d15002038f15002505d16002006c16002030316002038616003538916003038c16001538d16002038f16003505d17002006c17002030317003038417004538817003038b17003538e17002039017003505d18002006218004506c18002030218004038318003538718003038a18005538f18002039118003505d19002006219004506c1900200f519002030219002030519002038219003538619003038919003538d19003539019001039219003505d1a00200621a004506c1a00200f51a00203011a00303051a00203811a00353861a00203881a003538e1a00253901a00203931a003505d1b00200621b004506c1b00200f51b00202fb1b00803061b00703801b00353861b00103871b003538e1b00353911b00103941b003505d1c00200621c004506c1c00200f51c00202fc1c00303091c003037f1c00353851c00103861c00353891c001038c1c001538e1c001038f1c00353951c002505d1d002006c1d00200891d01300f51d00202fe1d00303071d003037e1d00353851d00353881d001038b1d003538e1d00203901d00353951d003505d1e002006c1e00200891e01300f51e00202ff1e00303061e003037d1e00353841e00353871e002038a1e005538f1e00203911e00353961e003505d1f002006c1f00200891f002009a1f00200f51f00203001f00203061f002037c1f00353831f00353861f00303891f003538d1f002538f1f00303921f00253971f003505d20002006c20002008920002009a2000200ee2000f030020002030320001030520003037b20003538220003538520004038920002538d20003539020002039220003539820003505d21002006c21002008921002009a2100200ee2100f02ff21002030221007037a21003538121003538421004038821003538e21003539121002039321003539921003505d22002006c22002008922002009a2200200f52200202ff22004030522004037922003538022003538422003038722003538c22001538f22003539222001039422003539a22003505d23002006c23002008923002009a2300200f52300202ff23003030723002037723004537f23003538323003038623003538b23003538f23001039023002539223001039523003539b23002504724018006c24002008924002008e24004509624004509a2400200f52400202fe24002030824002037624003537e24003538324002038524003538b24004539024003539324001039624002539b24003504725018006c25002008925002008e25004509625004509a2500200f52500202fe25001030925001037525003537d25003538325001038425003538a25005539025001039125003539625003539c25003504726002005d26002006c26002008926002008e26004509626004509a2600200f526002037426003537c26003538226001038326003538626001038926003538d26003539026002039226003539726003539d26003504727002005d27002006c27002008927002008e27004509627004509a2700200f527002037327003537b27003538227001038327002538527001038827003538e27003539127002039327002539827003539e27003504728002005d28002006c28002008928002008e28004509628004509a28002037228003537a28003538228003538528001038828002538f28002539128002039328003539928003539f28003504729002005d29002006c29002008929002009a29002037129003537929003538129003538429002038729003538c29002538f29003539229002039429003539a2900253a02900350472a002005d2a002006c2a00200892a002009a2a00203702a00353782a00353802a00353832a00303862a003538c2a00353902a00353932a00203952a003539a2a00353a12a00250472b00200542b004505c2b001505d2b002006c2b00200892b002009a2b002036f2b00353772b003537f2b00353822b00303862b002538b2b00453912b00253932b00203962b002539b2b00353a12b00350472c00200542c004505c2c001505d2c002006c2c00200892c002009a2c002036e2c00353762c003537e2c00353812c00403852c003538b2c001538e2c00253912c00353942c00103962c003539c2c00353a22c00350472d00200542d004505c2d001505d2d002006c2d00200732d018009a2d002036d2d00353752d003537d2d00353802d00403842d003538a2d002538e2d00253912d00103922d00353972d003539d2d00353a32d00350472e00200542e004505c2e001505d2e00200622e004506c2e00200732e018009a2e002036c2e00353742e003537d2e00253802e00403842e002538a2e001538f2e00253922e00103932e00253982e003539e2e00253a42e00350472f00200542f004505c2f001505d2f00200622f004506c2f00200732f00200892f002008e2f004509a2f002036b2f00353732f003537c2f00353802f00303832f00353892f002538c2f002538f2f00253922f00103932f00353992f002539e2f00353a52f003504730002005d30002006230004506c30002007330002008930002008e30004509a30002036930003537230003537b30003537f30003038230003538930001538c30002539030002539230002039430003539930003539f3000353a630002504731002005d31002006231004506c31002007331002008931002008e31004509a31002036831003537131003537a31003537f31002038131003538831002538c31003539031002539231003039531002539a3100353a03100353a731002504732002005d32002006232004506c32002007332002008932002008e32004509a32002036732003537132002537932003537f32002038132002538832001538b32004539132002539332002039532003539b3200353a13200353a732003503133013004733002005d33002006c33002007333002008933002008e33004509a33002036633003537033002537833003537e33002038033003538733002538b33002538e33002539233002539433002039633003539c3300253a23300253a833003503134013004734002005d34002006c34002007334002007834004508934002009a34002036534003536f34003537734003537e34001037f34003538734001538b34002538e34002539234002539434003039734002539c3400353a33400253a934003503135002004235002004735002005d35002006c35002007335002007835004508935002009a35002036435003536e35003537735002537e35001037f35002538135001038635002538b35002538e35002539335002539535002039735003539d3500353a33500353aa35003503136002004236002004736002004c36004505436004505d36002006c36002007336002007836004508936002009a36002036336003536d36003537636002537e36003538136001038636001538a36002538f36002539336002539536002039836003539e3600253a43600353ab36003503137002004237002004737002004c37004505437004505d37002006c37002007337002007837004508937002009a37002036237003536c37003537537003537d37003538037002038537002538a37002538f37002539337001039437002539637001039937002539f3700253a53700353ac37002503138002004238002004738002004c38004505438004505d38002006c38002007338002007838004508938002009a38002036138003536b38003537438003537d38002537f38002038538001538a38002539038002539338001039438002539638001039938003539f3800353a63800353ac38003503139002004239002004739002004c39004505439004505d39002006239004506c39002007339002008939002009a39002036039003536a39003537339003537c39002537e39003038439002538a39002539039002539439001039539002539739001039a3900253a03900353a73900253ad3900350313a00200363a00450423a00200473a002004c3a00450543a004505d3a00200623a004506c3a00200733a00200893a00200963a004509a3a002035f3a00353693a00353723a003537b3a003537e3a00303843a001538a3a00253903a00253943a00103953a00253973a001039b3a00253a13a00253a73a00353ae3a00350313b00200363b00450423b00200473b002005d3b00200623b004506c3b00200733b00200893b00200963b004509a3b002035e3b00353683b00353713b003537a3b003537d3b00303833b00253893b00253913b00253943b00203963b002539b3b00353a13b00353a83b00353af3b00350313c00200363c00450423c00200473c002005d3c00200623c004506c3c00200733c00200893c00200963c004509a3c002035c3c00453673c00353703c003537a3c002537c3c00403833c00153893c00253913c00253943c00303973c001539c3c00253a23c00353a93c00353b03c00350313d00200363d00450423d00200473d002005d3d00200623d004506c3d00200733d00200893d00200963d004509a3d002035b3d00353663d00353703d00253793d003537c3d00403823d00253893d00253923d00253943d00303973d002539c3d00353a33d00353aa3d00353b13d00350313e00200363e00450423e00200473e002005d3e002006c3e00200733e00200893e00200963e004509a3e002035a3e00353653e003536f3e00353783e003537b3e00403823e00153893e00253923e00253953e00303983e002539d3e00353a43e00253ab3e00253b23e00250313f00200423f00200473f002005d3f002006c3f00200733f00200803f00450893f002009a3f00203593f00353643f003536e3f00353783f002537b3f00403813f00253893f00153933f00153953f00303983f002539e3f00253a43f00353ab3f00353b23f003503140002004240002004740002005d40002006c40002007340002008040004508940002009a40002035840003536340003536d40003537740003537b40004038140001538840002539340002539540004039940002539e4000353a54000353ac4000353b340003503141002004241002004741002004c41004505c41001505d41002006c41002007341002008041004508941002009a41002035741003536241003536c41003537641003537a41005038041002538841002539341002539541004039941002539f4100353a64100353ad4100353b441003503142002004242002004742002004c42004505c42001505d42002006c42002007342002008042004508942002009a42002035642003536142003536b42003537542003537a42004038042001538842002539442002539642003039a4200253a04200253a74200253ae4200353b542003503143002004243002004743002004c43004505c43001505d43002006c43002007343002008043004508943002009a43002035543003536043003536a43003537543002537a43004037f43002538843002539443002539643004039a4300253a04300353a74300353af4300253b643003503144002004244002004744002004c44004505c44001505d44002006c44002007344002008944002009a44002035444003535f44003536a44002537444003537944005037f44001538744002539544002539744003039b4400253a14400353a84400353af4400353b744003503145002003e45004504245002004745002004c45004505c45001505d45002006c45002007345002008945002008e45004509645004509a45002035345003535e45003536945003537345003537945004037e45002538745002539545002539745003039b4500253a24500253a94500353b04500353b845002503146002003e46004504246002004746002005d46002006c46002007346002008946002008e46004509646004509a46002035246003535d46003536846003537346002537946004037e46001538746002539546002539746003039c4600253a24600353aa4600253b14600353b846003503147002003e47004504247002004747002005d47002006c47002007347002008947002008e47004509647004509a47002035147003535c47003536747003537247003537847005037d47002538747002539647002539847002039d4700253a34700353aa4700353b24700353b947003503148002003e48004504248002004748002005d48002006c48002007348002008948002008e48004509648004509a48002034f48004535b48003536648003537148003537848004037d48001538748002539648002539848003039d4800253a44800253ab4800353b34800253ba48003503149002003e49004504249002004749002005d49002006c49002007349002008949002008e49004509649004509a49002034e49003535a49003536549003537149002537849004037c49002538649002539749002539949002039e4900253a44900353ac4900353b34900353bb4900350314a00200424a00200474a002005d4a002006c4a00200734a00200784a00450804a00450894a002009a4a002034d4a00353594a00353644a00353704a00353784a004037c4a00153864a00253974a00253994a002039e4a00253a54a00353ad4a00253b44a00353bc4a00350314b00200424b00200474b002005d4b002006c4b00200734b00200784b00450804b00450894b002009a4b002034c4b00353584b00353644b002536f4b00353774b004037b4b00253864b00253974b00253994b002039f4b00253a64b00253ad4b00353b54b00353bd4b00350314c00200424c00200474c002005d4c002006c4c00200734c00200784c00450804c00450894c002009a4c002034b4c00353574c00353634c003536e4c00353774c004037b4c00153864c00253974c00103984c002539a4c001039f4c00253a64c00353ae4c00353b64c00353be4c00250314d00200424d00200474d002005d4d002006c4d00200734d00200784d00450804d00450894d002009a4d002034a4d00353564d00353624d003536e4d00253774d003037a4d00253854d00253984d002539a4d00203a04d00253a74d00353af4d00353b74d00253be4d00350314e00200424e00200474e002005d4e002006c4e00200734e00200784e00450804e00450894e002009a4e00203434e00603494e003534c4e00903554e00353584e00903614e00353644e009036d4e00353704e00a037a4e001537b4e00a03854e00253874e01203994e002539b4e00503a04e00253a24e00603a84e00253aa4e00603b04e00253b24e00503b74e00353ba4e00503bf4e00353c24e00200314f00200424f00200474f002005d4f002006c4f00200734f00200894f002009a4f00203434f007034a4f001534b4f00b03564f00153574f00b03624f00153634f00b036e4f001536f4f00a03794f002537b4f00a03854f00253874f01203994f002539b4f00603a14f00253a34f00503a84f00353ab4f00503b04f00353b34f00503b84f00353bb4f00503c04f00353c34f001003150002004250002004750002005d50002006c50002007350002008950002009a5000203435006603a95000153aa5000703b15000153b25000703b95000153ba5000703c15000153c250002003151013004751027007351029034351081002a5207d002a5307d002a5407d0]=],[1]=[=[38a0d005038a0e00503890f006038910003038c10001538d10003005d11011038911002038b11003538e11002005d12011038812002038a12005538f12001005d13002006c13002038813001038913003538c13001038d13003505d14002006c14002038814003538b14003038e14003505d15002006c15002030415001038715003538a15002038d15002038f15002505d16002006c16002030316002038616003538916003038c16001538d16002038f16003505d17002006c17002030317003038417004538817003038b17003538e17002039017003505d18002006218004506c18002030218004038318003538718003038a18005538f18002039118003505d19002006219004506c1900200f519002030219005038219003538619003038919003538d19003539019001039219003505d1a00200621a004506c1a00200f51a00203011a00603811a00353861a00203881a003538e1a00253901a00203931a003505d1b00200621b004506c1b00200f51b00202fb1b01203801b00353861b00103871b003538e1b00353911b00103941b003505d1c00200621c004506c1c00200f51c00202fc1c010037f1c00353851c00103861c00353891c001038c1c001538e1c001038f1c00353951c002505d1d002006c1d00200891d01300f51d00202fe1d00c037e1d00353851d00353881d001038b1d003538e1d00203901d00353951d003505d1e002006c1e00200891e01300f51e00202ff1e00a037d1e00353841e00353871e002038a1e005538f1e00203911e00353961e003505d1f002006c1f00200891f002009a1f00200f51f00203001f008037c1f00353831f00353861f00303891f003538d1f002538f1f00303921f00253971f003505d20002006c20002008920002009a2000200ee2000f030020008037b20003538220003538520004038920002538d20003539020002039220003539820003505d21002006c21002008921002009a2100200ee2100f02ff2100a037a21003538121003538421004038821003538e21003539121002039321003539921003505d22002006c22002008922002009a2200200f52200202ff22004030522004037922003538022003538422003038722003538c22001538f22003539222001039422003539a22003505d23002006223004506c23002008923002009a2300200f52300202ff23003030723002037723004537f23003538323003038623003538b23003538f23001039023002539223001039523003539b23002504724018006224004506c24002008924002009624004509a2400200f52400202fe24002030824002037624003537e24003538324002038524003538b24004539024003539324001039624002539b24003504725018006225004506c25002008925002009625004509a2500200f52500202fe25001030925001037525003537d25003538325001038425003538a25005539025001039125003539625003539c25003504726002005d26002006226004506c26002008926002009626004509a2600200f526002037426003537c26003538226001038326003538626001038926003538d26003539026002039226003539726003539d26003504727002005d27002006227004506c27002008927002009627004509a2700200f527002037327003537b27003538227001038327002538527001038827003538e27003539127002039327002539827003539e27003504728002005d28002006c28002008928002009628004509a28002037228003537a28003538228003538528001038828002538f28002539128002039328003539928003539f28003504729002005d29002006c29002008929002009a29002037129003537929003538129003538429002038729003538c29002538f29003539229002039429003539a2900253a02900350472a002005d2a002006c2a00200892a002009a2a00203702a00353782a00353802a00353832a00303862a003538c2a00353902a00353932a00203952a003539a2a00353a12a00250472b002004c2b004505c2b001505d2b002006c2b00200892b002009a2b002036f2b00353772b003537f2b00353822b00303862b002538b2b00453912b00253932b00203962b002539b2b00353a12b00350472c002004c2c004505c2c001505d2c002006c2c00200892c002009a2c002036e2c00353762c003537e2c00353812c00403852c003538b2c001538e2c00253912c00353942c00103962c003539c2c00353a22c00350472d002004c2d004505c2d001505d2d002006c2d00200732d018009a2d002036d2d00353752d003537d2d00353802d00403842d003538a2d002538e2d00253912d00103922d00353972d003539d2d00353a32d00350472e002004c2e004505c2e001505d2e002006c2e00200732e018009a2e002036c2e00353742e003537d2e00253802e00403842e002538a2e001538f2e00253922e00103932e00253982e003539e2e00253a42e00350472f002004c2f004505c2f001505d2f002006c2f00200732f00200892f002008e2f00450962f004509a2f002036b2f00353732f003537c2f00353802f00303832f00353892f002538c2f002538f2f00253922f00103932f00353992f002539e2f00353a52f003504730002005d30002006c30002007330002008930002008e30004509630004509a30002036930003537230003537b30003537f30003038230003538930001538c30002539030002539230002039430003539930003539f3000353a630002504731002005d31002006c31002007331002008931002008e31004509631004509a31002036831003537131003537a31003537f31002038131003538831002538c31003539031002539231003039531002539a3100353a03100353a731002504732002005d32002006c32002007332002008932002008e32004509632004509a32002036732003537132002537932003537f32002038132002538832001538b32004539132002539332002039532003539b3200353a13200353a732003503133013004733002005d33002006c33002007333002008933002008e33004509633004509a33002036633003537033002537833003537e33002038033003538733002538b33002538e33002539233002539433002039633003539c3300253a23300253a833003503134013004734002005d34002006c34002007334002007834004508034004508934002009a34002036534003536f34003537734003537e34001037f34003538734001538b34002538e34002539234002539434003039734002539c3400353a33400253a934003503135002004235002004735002005d35002006c35002007335002007835004508035004508935002009a35002036435003536e35003537735002537e35001037f35002538135001038635002538b35002538e35002539335002539535002039735003539d3500353a33500353aa35003503136002004236002004736002005436004505c36001505d36002006c36002007336002007836004508036004508936002009a36002036336003536d36003537636002537e36003538136001038636001538a36002538f36002539336002539536002039836003539e3600253a43600353ab36003503137002004237002004737002005437004505c37001505d37002006c37002007337002007837004508037004508937002009a37002036237003536c37003537537003537d37003538037002038537002538a37002538f37002539337001039437002539637001039937002539f3700253a53700353ac37002503138002004238002004738002005438004505c38001505d38002006c38002007338002007838004508038004508938002009a38002036138003536b38003537438003537d38002537f38002038538001538a38002539038002539338001039438002539638001039938003539f3800353a63800353ac38003503139002004239002004739002005439004505c39001505d39002006239004506c39002007339002008939002009a39002036039003536a39003537339003537c39002537e39003038439002538a39002539039002539439001039539002539739001039a3900253a03900353a73900253ad3900350313a00200363a004503e3a00450423a00200473a00200543a004505c3a001505d3a00200623a004506c3a00200733a00200893a002008e3a004509a3a002035f3a00353693a00353723a003537b3a003537e3a00303843a001538a3a00253903a00253943a00103953a00253973a001039b3a00253a13a00253a73a00353ae3a00350313b00200363b004503e3b00450423b00200473b002005d3b00200623b004506c3b00200733b00200893b002008e3b004509a3b002035e3b00353683b00353713b003537a3b003537d3b00303833b00253893b00253913b00253943b00203963b002539b3b00353a13b00353a83b00353af3b00350313c00200363c004503e3c00450423c00200473c002005d3c00200623c004506c3c00200733c00200893c002008e3c004509a3c002035c3c00453673c00353703c003537a3c002537c3c00403833c00153893c00253913c00253943c00303973c001539c3c00253a23c00353a93c00353b03c00350313d00200363d004503e3d00450423d00200473d002005d3d00200623d004506c3d00200733d00200893d002008e3d004509a3d002035b3d00353663d00353703d00253793d003537c3d00403823d00253893d00253923d00253943d00303973d002539c3d00353a33d00353aa3d00353b13d00350313e00200363e004503e3e00450423e00200473e002005d3e002006c3e00200733e00200893e002008e3e004509a3e002035a3e00353653e003536f3e00353783e003537b3e00403823e00153893e00253923e00253953e00303983e002539d3e00353a43e00253ab3e00253b23e00250313f00200423f00200473f002005d3f002006c3f00200733f00200783f00450893f002009a3f00203593f00353643f003536e3f00353783f002537b3f00403813f00253893f00153933f00153953f00303983f002539e3f00253a43f00353ab3f00353b23f003503140002004240002004740002005d40002006c40002007340002007840004508940002009a40002035840003536340003536d40003537740003537b40004038140001538840002539340002539540004039940002539e4000353a54000353ac4000353b340003503141002004241002004741002004c41004505441004505d41002006c41002007341002007841004508941002009a41002035741003536241003536c41003537641003537a41005038041002538841002539341002539541004039941002539f4100353a64100353ad4100353b441003503142002004242002004742002004c42004505442004505d42002006c42002007342002007842004508942002009a42002035642003536142003536b42003537542003537a42004038042001538842002539442002539642003039a4200253a04200253a74200253ae4200353b542003503143002004243002004743002004c43004505443004505d43002006c43002007343002007843004508943002009a43002035543003536043003536a43003537543002537a43004037f43002538843002539443002539643004039a4300253a04300353a74300353af4300253b643003503144002004244002004744002004c44004505444004505d44002006244004506c44002007344002008944002009a44002035444003535f44003536a44002537444003537944005037f44001538744002539544002539744003039b4400253a14400353a84400353af4400353b744003503145002003645004504245002004745002004c45004505445004505d45002006245004506c45002007345002008945002009645004509a45002035345003535e45003536945003537345003537945004037e45002538745002539545002539745003039b4500253a24500253a94500353b04500353b845002503146002003646004504246002004746002005d46002006246004506c46002007346002008946002009646004509a46002035246003535d46003536846003537346002537946004037e46001538746002539546002539746003039c4600253a24600353aa4600253b14600353b846003503147002003647004504247002004747002005d47002006247004506c47002007347002008947002009647004509a47002035147003535c47003536747003537247003537847005037d47002538747002539647002539847002039d4700253a34700353aa4700353b24700353b947003503148002003648004504248002004748002005d48002006248004506c48002007348002008948002009648004509a48002034f48004535b48003536648003537148003537848004037d48001538748002539648002539848003039d4800253a44800253ab4800353b34800253ba48003503149002003649004504249002004749002005d49002006c49002007349002008949002009649004509a49002034e49003535a49003536549003537149002537849004037c49002538649002539749002539949002039e4900253a44900353ac4900353b34900353bb4900350314a00200424a00200474a002005d4a002006c4a00200734a00200804a00450894a002009a4a002034d4a00353594a00353644a00353704a00353784a004037c4a00153864a00253974a00253994a002039e4a00253a54a00353ad4a00253b44a00353bc4a00350314b00200424b00200474b002005d4b002006c4b00200734b00200804b00450894b002009a4b002034c4b00353584b00353644b002536f4b00353774b004037b4b00253864b00253974b00253994b002039f4b00253a64b00253ad4b00353b54b00353bd4b00350314c00200424c00200474c002005d4c002006c4c00200734c00200804c00450894c002009a4c002034b4c00353574c00353634c003536e4c00353774c004037b4c00153864c00253974c00103984c002539a4c001039f4c00253a64c00353ae4c00353b64c00353be4c00250314d00200424d00200474d002005d4d002006c4d00200734d00200804d00450894d002009a4d002034a4d00353564d00353624d003536e4d00253774d003037a4d00253854d00253984d002539a4d00203a04d00253a74d00353af4d00353b74d00253be4d00350314e00200424e00200474e002005d4e002006c4e00200734e00200804e00450894e002009a4e00203434e00603494e003534c4e00903554e00353584e00903614e00353644e009036d4e00353704e00a037a4e001537b4e00a03854e00253874e01203994e002539b4e00503a04e00253a24e00603a84e00253aa4e00603b04e00253b24e00503b74e00353ba4e00503bf4e00353c24e00200314f00200424f00200474f002005d4f002006c4f00200734f00200894f002009a4f00203434f007034a4f001534b4f00b03564f00153574f00b03624f00153634f00b036e4f001536f4f00a03794f002537b4f00a03854f00253874f01203994f002539b4f00603a14f00253a34f00503a84f00353ab4f00503b04f00353b34f00503b84f00353bb4f00503c04f00353c34f001003150002004250002004750002005d50002006c50002007350002008950002009a5000203435006603a95000153aa5000703b15000153b25000703b95000153ba5000703c15000153c250002003151013004751027007351029034351081002a5207d002a5307d002a5407d0]=]},
    carnival={[0]=[=[0900e001009b0e00100a50e00103c10e00103cc0e00103d60e001008e0f00400990f00300a30f00303950f00153bf0f00403ca0f00303d40f003008d1000600971000500a11000503941000353be1000603c81000503d210005008b11006009611004009f1100503951100353bc1100603c71100403d011005008a12006009412004009d1200503961200253bb1200603c51200403ce12005008813006009213005009a1300603971300253b91300603c31300503cb1300600881400500911400400991400503971400353b91400503c21400403ca1400500881500300901500300981500503981500353b91500303c11500303c91500500881600300901600300971600503991600153b91600303c11600303c816005008817003008f1700300961700500fc1700203b91700303c01700303c717005008718003008f1800300951800500fc1800203b81800303c01800303c618005008719003008e1900300941900500fc1900203b81900303bf1900303c51900500871a003008e1a00300931a00500fc1a00203b81a00303bf1a00303c41a00500871b003008d1b00300921b00500f81b009038e1b00153b81b00303be1b00303c31b00500871c003008d1c00300911c00500f81c009038d1c00353b81c00303be1c00303c21c00500871d003008c1d00300901d00500fc1d002038e1d00353b81d00303bd1d00303c11d00500871e003008c1e00300901e00400fc1e00203181e002038f1e00253b81e00303bd1e00303c11e00400871f002008b1f003008f1f00400fc1f00203181f00203901f00253b81f00203bc1f00303c01f004008620003008a20003008e2000400d32000100ec2000303182000203902000353b72000303bb2000303bf20004008621003008a2100800d22100300e92100903182100203912100353b72100303bb2100800862200b00d12200400e82200b03142200903922200153b72200b00862300a00d22300400e72300500ef2300502fe2300103142300903b72300a00862400900d22400500e62400500f02400502fd2400303142400903b724009003a2500100862500800942500100d32500400e52500500f12500402fc2500403132500b036b2500103b72500803c525001003a26006008626007008f2600600d42600400e42600500f22600402fd26004031226005031826007036b2600603b72600703c026006003a2700b00852701000d42700500e32700500f22700402fd27005031127005031b27005036b2700b03b627010003b28003003e28001503f2800b00852800b00902800150912800300d52800400e22800500f32800302fe28004031028005031c28004036c28003036f2800153702800b03b62800b03c12800153c228003003b29003003e2900650442900b00802900b008b2900650912900300d62900400e12900500f42900302ff29004030f29005031d29004036c29003036f2900653752900b03b12900b03bc2900653c229003003b2a003003e2a00b50492a00b007b2a00e00892a00850912a00300d62a00500e02a00500f52a00302ff2a005030e2a005031d2a004036c2a003036f2a00b537a2a00b03ab2a00f03ba2a00853c22a003003b2b003003e2b010504e2b00800792b00800812b00650872b00100882b00950912b00300d72b00500df2b00500f52b00403002b004030d2b005031e2b003036c2b003036f2b010537f2b00803aa2b00803b22b00653b82b00103b92b00953c22b003003b2c003003e2c01450522c00600772c006007d2c01450912c00300d82c00b00f52c00403012c004030c2c005031f2c003036c2c003036f2c01453832c00603a82c00603ae2c01453c22c003003c2d003003f2d01550542d00700742d007007b2d01550902d00300d92d00900f62d00403012d005030b2d00503202d003036d2d00303702d01553852d00703a52d00703ac2d01553c12d003003c2e003003f2e01750562e00700722e00700792e01750902e00300dc2e00300f62e00403022e005030a2e00503202e004036d2e00303702e01753872e00703a32e00703aa2e01753c12e003003c2f003003f2f01a50592f00600702f00600762f01a50902f00300f72f003011f2f00203032f00b03202f004036d2f00303702f01a538a2f00603a12f00603a72f01a53c12f003003c30003003f3001c505b30006006e3000600743001c50903000300f830003011f30002030430009032130004036d3000303703001c538c30006039f3000603a53001c53c130003003d3100300403101d505d31007006b3100700723101d508f3100300f931003011f31002030731003032131004036e3100303713101d538e31007039c3100703a33101d53c031003003d3200300403201f505f3200700693200700703201f508f3200300f932004011f32002032232003036e3200303713201f539032007039a3200703a13201f53c032003003d3300300403302250623300b006d33022508f3300300f933004011b33009032333003036e3300303713302253933300b039e3302253c033003003d3400300403401050503400a005a3400a506434003006734001506834003006b3400a50753400a007f34010508f3400300fa34004011b34009032434003036e3400303713401053813400a038b3400a539534003039834001539934003039c3400a53a63400a03b03401053c034003003d3500300403500d504d35010005d3500950663500100673500150683500100693500950723501000823500d508f3500300fa35005011f35002032435004036e3500303713500d537e35010038e35009539735001039835001539935001039a3500953a33501003b33500d53c035003003e3600300413600a504b36005005a36005005f36011507036005007f3600500843600a508e3600300fb36004011f36002032436004036f3600303723600a537c36005038b3600503903601153a13600503b03600503b53600a53bf36003003e37003004137008504937004005d3700400613700d506e37004008237004008637008508e3700300fc37004011f37002032537004036f37003037237008537a37004038e3700403923700d539f3700403b33700403b73700853bf37003003e38003004138007504838003005f3800300623800b506d38003008438003008738007508e3800300fc38005032538005036f3800303723800753793800303903800303933800b539e3800303b53800303b83800753bf38003003e3900300413900750483900200603900200623900b506d39002008539002008739007508e3900300fd39008032639004036f3900303723900753793900203913900203933900b539e3900203b63900203b83900753bf39003003e3a00300413a00650473a00200613a00200633a009506c3a00200863a00200883a006508e3a00300db3a00151003a00503273a004036f3a00303723a00653783a00203923a00203943a009539d3a00203b73a00203b93a00653bf3a003003f3b00300423b00550473b00200613b00200633b009506c3b00200863b00200883b005508d3b00300da3b00351023b00303273b00503703b00303733b00553783b00203923b00203943b009539d3b00203b73b00203b93b00553be3b00300353c002003f3c00300423c00550473c00200613c00200633c009506c3c00200863c00200883c005508d3c00300db3c00353283c00803703c00303733c00553783c00203923c00203943c009539d3c00203b73c00203b93c00553be3c00300353d002003f3d00300423d00650483d00200603d00200623d00b506d3d00200853d00200873d006508d3d00300dc3d002532b3d00503703d00303733d00653793d00203913d00203933d00b539e3d00203b63d00203b83d00653be3d00300353e002003f3e00300423e00650483e003005f3e00300623e00b506d3e00300843e00300873e006508d3e00300dd3e002532d3e00303703e00303733e00653793e00303903e00303933e00b539e3e00303b53e00303b83e00653be3e00300353f00200403f00300433f00650493f004005d3f00400613f00d506e3f00400823f00400863f006508c3f00300dd3f00353713f00303743f006537a3f004038e3f00403923f00d539f3f00403b33f00403b73f00653bd3f003003140009004040003004340008504b40005005a40005005f40007506640001006740001506840001006940007507040005007f40005008440008508c4000300de40003537140003037440008537c40005038b40005039040007539740001039840001539940001039a4000753a14000503b04000503b54000853bd4000300314100900404100300434100a504d41010005d41007506441003006741001506841003006b4100750724101000824100a508c4100300df4100153714100303744100a537e41010038e41007539541003039841001539941003039c4100753a34101003b34100a53bd4100300354200200404200300434200d50504200a005a42009506342009006c4200950754200a007f4200d508c4200303714200303744200d53814200a038b42009539442009039d4200953a64200a03b04200d53bd4200300354300200404300300434301e506143005006943005006e4301e508c4300303714300303744301e539243005039a43005039f4301e53bd4300300354400200414400300444401c506044005006a44005006f4401c508b44003011144002035b4400153724400303754401c539144005039b4400503a04401c53bc44003004145004004545019505e45005006c45005007145019508a45004011145002035a45003537245004037645019538f45005039d4500503a24501953bb45004004146006004746016505d46005006d46005007246016508846006011146002035b46003537246006037846016538e46005039e4600503a34601653b946006004347006004947012505b47005006f47005007447012508647006011147002035c47002537447006037a47012538c4700503a04700503a54701253b747006004548006004b4800f505a4800500704800500754800f508448006010d48009035d48002537648006037c4800f538b4800503a14800503a64800f53b548006004749006004d4900b50584900500724900500774900b508249006010d49009035d49003537849006037e4900b53894900503a34900503a84900b53b34900600494a006004f4a00850574a00500734a00500784a00850804a00601114a002035e4a003537a4a00603804a00853884a00503a44a00503a94a00853b14a006004b4b00600514b00450554b00500754b005007a4b004507e4b00601114b002035f4b001537c4b00603824b00453864b00503a64b00503ab4b00453af4b006004d4c00600534c00150544c00500764c005007b4c001507c4c00601114c002037e4c00603844c00153854c00503a74c00503ac4c00153ad4c006004f4d00800784d00803804d00803a94d00800514e00500794e00503704e00153824e00503aa4e00500534f001007b4f001036f4f00353844f00103ac4f001037050003537151002537252002511d53001537253003511c5400353735400353b554002011d5500353745500153b555002011e5600253b556002011f5700253b557002011f5800353b15800901205900353b15900901215a001536f5a00203b55a002036f5b00203b55b002036f5c00203b55c00200b45d001536f5d00200b35e003536b5e00900b45f003536b5f00900b560002536f6000200b661002536f6100200b662003536f6200200b76300350b8640015]=],[1]=[=[0770a00200770b00200dd0b00200770c00200dd0c00200770d00200dd0d00200730e00900900e001009b0e00100a50e00100dd0e00203c10e00103cc0e00103d60e00100730f009008e0f00400990f00300a30f00300d90f00903bf0f00403ca0f00303d40f003007710002008d1000600971000500a11000500d91000903be1000603c81000503d210005007711002008b11006009611004009f1100500dd1100203bc1100603c71100403d011005007712002008a12006009412004009d1200500dd1200203bb1200603c51200403ce12005008813006009213005009a1300600dd1300203b91300603c31300503cb1300600881400500911400400991400503b91400503c21400403ca1400500881500300901500300981500503b91500303c11500303c91500500881600300901600300971600503b91600303c11600303c816005008817003008f1700300961700503b91700303c01700303c717005008718003008f1800300951800503b81800303c01800303c618005008719003008e1900300941900503b81900303bf1900303c51900500871a003008e1a00300931a00500d81a00603b81a00303bf1a00303c41a00500871b003008d1b00300921b00500d51b00a00fd1b00153b81b00303be1b00303c31b00500871c003008d1c00300911c00500d41c00c00fc1c00353b81c00303be1c00303c21c00500871d003008c1d00300901d00500d31d00500dc1d00500fd1d00353031d00603b81d00303bd1d00303c11d00500871e003008c1e00300901e00400d21e00500dd1e00500fe1e00253001e00a03b81e00303bd1e00303c11e00400871f002008b1f003008f1f00400d21f00400de1f00500ff1f00252ff1f00c03b81f00203bc1f00303c01f004002c20002008620003008a20003008e2000400d12000400df2000400ff2000352fe2000503072000503b72000303bb2000303bf20004002c21002008621003008a2100800d22100300e02100401002100352fd2100503082100503b72100303bb21008002c2200200862200b00d32200100e02200401012200152fd2200403092200503192200153b72200b002c2300200862300a00e12300302fc23004030a2300403182300353b72300a00282400900862400900e22400302d62400202fd24003030b2400403192400353b724009002825009003a2500100862500800942500100e32500302d62500202fe25001030b25004031a25002536b2500103b72500803c525001002c26002003a26006008626007008f2600600e32600402d626002030c26003031b26002536b2600603b72600803c026006002c27002003a2700b00852701000e32700400fe2700602d627002030d27003031b27003536b2700b03b627010002c28002003b28003003e28001503f2800b00852800b00902800150912800300e42800400fb2800a02d228009030e28003031c28003536c28003036f2800153702800b03b62800b03c12800153c228003003b29003003e2900650442900b00802900b008b2900650912900300e42900400fa2900c02d229009030e29004031d29001536c29003036f2900653752900b03b12900b03bc2900653c229003003b2a003003e2a00b50492a00b007b2a00e00892a00850912a00300e52a00300f92a00501022a00302d62a002030e2a00403292a006036c2a003036f2a00b537a2a00b03ac2a00e03ba2a00853c22a003003b2b003003e2b010504e2b00800792b00800812b00650872b00100882b00950912b00300e62b00300f82b00501032b00102d62b002030f2b00403262b00a036c2b003036f2b010537f2b00803aa2b00803b22b00653b82b00103b92b00953c22b003003b2c003003e2c01450522c00600772c006007d2c01450912c00300e72c00300f72c00502d62c002030f2c00403252c00c036c2c003036f2c01453832c00603a82c00603ae2c01453c22c003003c2d003003f2d01550542d00700742d007007b2d01550902d00300e72d00400f62d00503102d00303242d005032d2d003036d2d00303702d01553852d00703a52d00703ac2d01553c12d003003c2e003003f2e01750562e00700722e00700792e01750902e00300e72e00400f62e00403112e00303232e005032e2e001036d2e00303702e01753872e00703a32e00703aa2e01753c12e003003c2f003003f2f01a50592f00600702f00600762f01a50902f00300e82f00400f52f00403122f00303222f005036d2f00303702f01a538a2f00603a12f00603a72f01a53c12f003003c30003003f3001c505b30006006e3000600743001c50903000300e83000500f430005031230004032130005036d3000303703001c538c30006039f3000603a53001c53c130003003d3100300403101d505d31007006b3100700723101d508f3100300e93100500f331005031231004032131004036e3100303713101d538e31007039c3100703a33101d53c031003003d3200300403201f505f3200700693200700703201f508f3200300ea3200500f232005031332004032032004036e3200303713201f539032007039a3200703a13201f53c032003003d3300300403302250623300b006d33022508f3300300eb3300b012033001531333005031f33005036e3300303713302253933300b039e3302253c033003003d3400300403401050503400a005a3400a506434003006734001506834003006b3400a50753400a007f34010508f3400300ee34005011f34003531434005031e34005036e3400303713401053813400a038b3400a539534003039834001539934003039c3400a53a63400a03b03401053c034003003d3500300403500d504d35010005d3500950663500100673500150683500100693500950723501000823500d508f3500300f035001012035003531535005031d35005036e3500303713500d537e35010038e35009539735001039835001539935001039a3500953a33501003b33500d53c035003003e3600300413600a504b36005005a36005005f36011507036005007f3600500843600a508e3600301213600253163600b036f3600303723600a537c36005038b3600503903601153a13600503b03600503b53600a53bf36003003e37003004137008504937004005d3700400613700d506e37004008237004008637008508e37003012237002531937005036f37003037237008537a37004038e3700403923700d539f3700403b33700403b73700853bf37003003e38003004138007504838003005f3800300623800b506d38003008438003008738007508e38003012238003531b38001036f3800303723800753793800303903800303933800b539e3800303b53800303b83800753bf38003003e3900300413900750483900200603900200623900b506d39002008539002008739007508e39003012339003536f3900303723900753793900203913900203933900b539e3900203b63900203b83900753bf39003003e3a00300413a00650473a00200613a00200633a009506c3a00200863a00200883a006508e3a00301243a001536f3a00303723a00653783a00203923a00203943a009539d3a00203b73a00203b93a00653bf3a003003f3b00300423b00550473b00200613b00200633b009506c3b00200863b00200883b005508d3b00303703b00303733b00553783b00203923b00203943b009539d3b00203b73b00203b93b00553be3b003003f3c00300423c00550473c00200613c00200633c009506c3c00200863c00200883c005508d3c00303703c00303733c00553783c00203923c00203943c009539d3c00203b73c00203b93c00553be3c003003f3d00300423d00650483d00200603d00200623d00b506d3d00200853d00200873d006508d3d00303703d00303733d00653793d00203913d00203933d00b539e3d00203b63d00203b83d00653be3d003003f3e00300423e00650483e003005f3e00300623e00b506d3e00300843e00300873e006508d3e00303703e00303733e00653793e00303903e00303933e00b539e3e00303b53e00303b83e00653be3e00300403f00300433f00650493f004005d3f00400613f00d506e3f00400823f00400863f006508c3f00303713f00303743f006537a3f004038e3f00403923f00d539f3f00403b33f00403b73f00653bd3f003003640001504040003004340008504b40005005a40005005f40007506640001006740001506840001006940007507040005007f40005008440008508c40003037140003037440008537c40005038b40005039040007539740001039840001539940001039a4000753a14000503b04000503b54000853bd4000300354100350404100300434100a504d41010005d41007506441003006741001506841003006b4100750724101000824100a508c4100303714100303744100a537e41010038e41007539541003039841001539941003039c4100753a34101003b34100a53bd4100300364200350404200300434200d50504200a005a42009506342009006c4200950754200a007f4200d508c4200303714200303744200d53814200a038b42009539442009039d4200953a64200a03b04200d53bd4200300374300250404300300434301e506143005006943005006e4301e508c4300303714300303744301e539243005039a43005039f4301e53bd4300300384400250414400300444401c506044005006a44005006f4401c508b4400303724400303754401c539144005039b4400503a04401c53bc44003003845003504145004004545019505e45005006c45005007145019508a45004037245004037645019538f45005039d4500503a24501953bb45004003946003504146006004746016505d46005006d46005007246016508846006037246006037846016538e46005039e4600503a34601653b946006003a47001504347006004947012505b47005006f47005007447012508647006037447006037a47012538c4700503a04700503a54701253b747006004548006004b4800f505a4800500704800500754800f508448006011248001537648006037c4800f538b4800503a14800503a64800f53b548006004749006004d4900b50584900500724900500774900b508249006011149003537849006037e4900b53894900503a34900503a84900b53b34900600494a006004f4a00850574a00500734a00500784a00850804a00601124a003537a4a00603804a00853884a00503a44a00503a94a00853b14a006004b4b00600514b00450554b00500754b005007a4b004507e4b00601134b002537c4b00603824b00453864b00503a64b00503ab4b00453af4b006004d4c00600534c00150544c00500764c005007b4c001507c4c00601144c002537e4c00603844c00153854c00503a74c00503ac4c00153ad4c006004f4d00800784d00801144d00353804d00803a94d00800514e00500794e00501154e00353824e00503aa4e00500534f001007b4f00101164f00153844f00103ac4f00103b65800153b55900353b65a00353b75b00253b85c002532d5d00203b85d003532d5e00203705e00153b95e003532d5f002036f5f00353ba5f001532d60002037060003532961009037161002532962009037262002532d63002037263003532d64002037364003532d650020374650015]=]},
    brother={[0]=[=[0af0e00150ae0f00350af1000350411100200b011002537f1100100411200200b112002537e1200300411300200b113003537e1300300411400200741400100b21400350e614007036e14001037d14005039014001003d1500900711500400b31500150e41500b036d15003037d15002037f15001538015002038f15003003d16009006e1600400e21600400ed16004036c16005037c16002037e16003538116002038e16005004117002006b1700400e11700300ef17003036c17002036f17002037b17003037e17003538117003038e1700203911700200411800200681800400e01800300f018003036b18003036f18003037b18002037d18005538218002038d1800303911800300411900200641900500df1900300f119003036a19003037019003037a19003037d19005538219003038c1900303921900300641a00200df1a00200e21a00150f21a002036b1a003036f1a003037b1a003037e1a00353811a003038d1a00303911a00300641b00200de1b00200e11b00250f31b002032d1b001536c1b002036f1b002037c1b003037f1b00153801b003038e1b00203911b00200641c00200dd1c00300e01c00350f31c003031c1c007032c1c002532e1c007036c1c005037d1c005038e1c00500641d00200dd1d00200e01d00250f41d002031a1d00b032c1d00b036d1d003037e1d003038f1d00300641e00200dd1e00200e01e00250f41e00203181e00403231e004032a1e004032e1e00253351e004036e1e001037f1e00103901e00100641f00200dc1f00200df1f00250f51f00203171f00303251f00303291f003032f1f00253371f00300642000200dc2000200df2000250f520002031720002032620002032920002032f20003533820002036c20005037d20005038e2000500642100200dc2100200df2100250f521002031621002032721003033021003533921002036b21001036c21005537121001037c21001037d21005538221001038d21001038e2100553932100100642200200db2200200df2200250f622002031622002032722003033122001533922002036b22001036c22005537122001037c22001037d22005538222001038d22001038e2200553932200100642300200db2300200df2300250f623002031623002032723003033923002036b23001036c23005537123001037c23001037d23005538223001038d23001038e2300553932300100642400200db2400200df2400250f624002031624002032724003033924002036b24001036c24005537124001037c24001037d24005538224001038d24001038e24005539324001004c2503b00db2500200e02500250f625002031725002032625002032925002033825002036b25001036c25005537125001037c25001037d25005538225001038d25001038e2500553932500100492604100c22600200db2600200e02600250f626002031726003032526003032926003033726003036b26001036c26005537126001037c26001037d26005538226001038d26001038e2600553932600100472704500c22700200db2700200e02700350f627002031827004032327004032a27004033527004036b27001036c27005537127001037c27001037d27005538227001038d27001038e2700553932700100462800600872800600c22800200db2800200e12800250f628002031a2800b032c2800b036b28001036c28005537128001037c28001037d28005538228001038d28001038e28005539328001004429005008a2900500c22900200db2900200e22900150f62900203112902f036b29001036c29005537129001037c29001037d29005538229001038d29001038e2900553932900100432a005008b2a00500be2a00900db2a00200f62a00203102a031036b2a001036c2a00553712a001037c2a001037d2a00553822a001038d2a001038e2a00553932a00100432b003008d2b00300be2b00900db2b00200f62b00203102b00203122b01553272b004032b2b014533f2b002036b2b001036c2b00553712b001037c2b001037d2b00553822b001038d2b001038e2b00553932b00100422c003008e2c00300c22c00200dc2c00200f52c00203102c00203122c01553272c004032b2c014533f2c002036b2c001036c2c00553712c001037c2c001037d2c00553822c001038d2c001038e2c00553932c00100412d004007a2d005008e2d00400c22d00200dc2d00200f52d00203102d00203122d01553272d004032b2d014533f2d002036b2d001036c2d00553712d001037c2d001037d2d00553822d001038d2d001038e2d00553932d00100412e00300532e00700792e007008f2e00300c22e00200dc2e00200f52e00203102e00203122e01553272e004032b2e014533f2e002036b2e001036c2e00553712e001037c2e001037d2e00553822e001038d2e001038e2e00553932e00100402f00300532f00700782f003007b2f003507e2f00300902f00300dd2f00200f42f00203102f00203122f01553272f004032b2f014533f2f002036b2f001036c2f00553712f001037c2f001037d2f00553822f001038d2f001038e2f00553932f001004030003005330007007730003007a30005507f3000300903000300dd3000200f430002031030002031230015532730004032b30014533f3000203643003700403100300533100700773100200793100750803100200903100300dd3100300f331003031031031036331039003f3200300533200700773200200793200750803200200913200300de3200200f33200203113202f036232003039a3200303c332001503f3300300533300700773300200793300750803300200913300300df3300200f233002031333002032733004033c33002036133003039b3300303c233003503f34003004d34013007734003007a34005507f3400300913400300df3400300f13400302e234002031334002032734004033c34002036134002039c3400203c334003503f35003004d35013007835003007b35003507e3500300913500300e03500300f03500302e235002031335002032735004033c35002036135002039c3500203c435002503f36003004d3601300793600700913600300e13600300ef3600302e236002031336002032736004033c36002036136002039c3600203c536002503f37003004d37013007a3700500843700500913700300e23700400ed3700402e237002031337002032737004033c37002036137002039c3700203c537003503f38003004d3801300833800700913800300e43800b02de38009031338002032738004033c38002036138002039c3800203c638003503f39003004d3901300823900300853900350883900300913900300e63900702de39009031339002032739004033c39002036139002039c3900203c739001503f3a003004d3a01300813a00300843a00550893a00300913a00300e83a00302e23a00203133a00203273a004033c3a00203613a002039c3a002003f3b00300533b00700813b00200833b007508a3b00200913b00300e73b00502e23b00203133b00203273b004033c3b00203613b002039c3b002003f3c00300533c00700813c00200833c007508a3c00200913c00300e73c00502e23c00203133c00203273c004033c3c00203613c002039c3c00200403d00300533d00700813d00200833d007508a3d00200903d00300e63d00703133d00203273d004033c3d00203613d002039c3d00200403e00300533e00700813e00300843e00550893e00300903e00300e53e00903133e00203273e004033c3e00203613e002039c3e00200403f00300533f00700823f00300853f00350883f00300903f00300e93f00203133f00203273f004033c3f00203613f002039c3f002004140003005340007008340007008f4000300e840002031340002032740004033c40002036140002039c40002004141004008441005008e4100400e841002031341002032741004033c41002036141002039c41002004242003008e4200300e742002031342002032742004033c42002035d42006039c42006004343003008d4300300e743002031343002032743004033c43002035c43008039b43008004344005008b4400500e744002031344002032744004033c44002035b4400a039a4400a004445005008a4500500e645002031345002032745004033c45002035a4500403634503903a14500400464600600874600600e646002010846002031346002032746004033c4600203594600403644603703a24600400474704500e547002010847002031347002032747004033c4700203594700303a34700300494804100e548002010848002031348002032748004033c4800203594800503694800303774800303854800303934800303a148005004c4903b00e549003010849002031349002032749004033c4900203594900503694900303774900303854900303934900303a14900500e64a00301044a00903134a00203274a004033c4a00203594a00603684a00503764a00503844a00503924a00503a04a00600e74b00300ef4b00151044b00903134b00203274b004033c4b00203594b003035d4b00203684b002036b4b00203764b00203794b00203844b00203874b00203924b00203954b00203a04b00203a34b00300e84c00300ee4c00351084c00203134c00203274c004033c4c00203594c003035e4c00303664c003036c4c00303744c003037a4c00303824c00303884c00303904c00303964c003039e4c00303a34c00300e94d00200ef4d00351084d00203134d00203274d004033c4d00203594d003035f4d009036d4d009037b4d00903894d00903974d00903a34d00300e94e00300f04e00251084e00203134e00203274e004033c4e00203594e00303614e005036f4e005037d4e005038b4e00503994e00503a34e00300ea4f00300f14f00253134f00203274f004033c4f00203594f00303a34f00300eb5000300f15000353145002903595000303a35000300ec5100300f25100353155102703595100303a35100300ed5200100f35200153245200903595200303a35200303285300203595300303a35300303285400203595400303a35400303285500203595500303a35500303595600303a35600300925700153595700303a35700300915800353595800403a258004009259003535a5900403a15900400935a002535b5a04900945b002535c5b04700945c003535d5c04500955d00350965e00153525e05b03525f05b03526005b0]=],[1]=[=[34a09002034a0a002034a0b002034a0c00203460d00903460e009034a0f002034a10002034a11002036e11001039011001036d12003038f12003036d13003038f13003007414001036c14005037f14001038e14005004215001507115004036c15002036e15001536f15002037e15003038e15002039015001539115002004116003506e16004036b16002036d16003537016002037d16005038d16002038f16003539216002004217003506b17004036a17003036d17003537017003037d17002038017002038c17003038f17003539217003004318002506818004036a18002036c18005537118002037c18003038018003038c18002038e18005539318002004419002506419005036919003036c19005537119003037b19003038119003038b19003038e1900553931900300441a00350641a00200e61a007036a1a003036d1a00353701a003037c1a00303801a003038c1a003038f1a00353921a00300451b00350641b00200e41b00b036b1b003036e1b001536f1b003037d1b00203801b002038d1b00303901b00153911b00300461c00150641c00200e21c00400ed1c004031c1c007032e1c007036c1c005037d1c005038e1c00500641d00200e11d00300ef1d003031a1d00b032c1d00b036d1d003037e1d003038f1d00300641e00200e01e00300f01e00303181e00403231e004032a1e00403351e004036e1e001037f1e00103901e00100641f00200df1f00300f11f00303171f00303251f00303291f00303371f00300642000200df2000200e22000150f220002031720002032620002032920002033820002036c20005037d20005038e2000500642100200de2100200e12100250f321002031621002032721003033921002036b21001036c21005537121001037c21001037d21005538221001038d21001038e2100553932100100642200200dd2200300e02200350f322003031622002032722003033922002036b22001036c22005537122001037c22001037d22005538222001038d22001038e2200553932200100642300200dd2300200e02300250f423002031623002032723003033923002036b23001036c23005537123001037c23001037d23005538223001038d23001038e2300553932300100642400200dd2400200e02400250f424002031624002032724003033924002036b24001036c24005537124001037c24001037d24005538224001038d24001038e24005539324001004c2503b00dc2500200df2500250f525002031725002032625002032925002033825002036b25001036c25005537125001037c25001037d25005538225001038d25001038e2500553932500100492604100dc2600200df2600250f526002031726003032526003032926003033726003036b26001036c26005537126001037c26001037d26005538226001038d26001038e2600553932600100472704500dc2700200df2700250f527002031827004032327004032a27004033527004036b27001036c27005537127001037c27001037d27005538227001038d27001038e2700553932700100462800600872800600db2800200df2800250f628002031a2800b032c2800b036b28001036c28005537128001037c28001037d28005538228001038d28001038e28005539328001004429005008a2900500db2900200df2900250f62900203112902f036b29001036c29005537129001037c29001037d29005538229001038d29001038e2900553932900100432a005008b2a00500c32a00150db2a00200df2a00250f62a00203102a031036b2a001036c2a00553712a001037c2a001037d2a00553822a001038d2a001038e2a00553932a00100432b003008d2b00300c22b00350db2b00200e02b00250f62b00203102b00203122b01553272b004032b2b014533f2b002036b2b001036c2b00553712b001037c2b001037d2b00553822b001038d2b001038e2b00553932b00100422c003008e2c00300c32c00350db2c00200e02c00250f62c00203102c00203122c01553272c004032b2c014533f2c002036b2c001036c2c00553712c001037c2c001037d2c00553822c001038d2c001038e2c00553932c00100412d004007a2d005008e2d00400c42d00250db2d00200e02d00350f62d00203102d00203122d01553272d004032b2d014533f2d002036b2d001036c2d00553712d001037c2d001037d2d00553822d001038d2d001038e2d00553932d00100412e00300532e00700792e007008f2e00300c52e00250db2e00200e12e00250f62e00203102e00203122e01553272e004032b2e014533f2e002036b2e001036c2e00553712e001037c2e001037d2e00553822e001038d2e001038e2e00553932e00100402f00300532f00700782f003007b2f003507e2f00300902f00300c52f00350db2f00200e22f00150f62f00203102f00203122f01553272f004032b2f014533f2f002036b2f001036c2f00553712f001037c2f001037d2f00553822f001038d2f001038e2f00553932f001004030003005330007007730003007a30005507f3000300903000300c63000350db3000200f630002031030002031230015532730004032b30014533f3000203643003700403100300533100700773100200793100750803100200903100300c73100150db3100200f631002031031031036331039003f3200300533200700773200200793200750803200200913200300dc3200200f53200203113202f036232003039a32003003f3300300533300700773300200793300750803300200913300300dc3300200f533002031333002032733004033c33002036133003039b33003003f34003004d34013007734003007a34005507f3400300913400300dc3400200f534002031334002032734004033c34002036134002039c34002003f35003004d35013007835003007b35003507e3500300913500300dd3500200f435002031335002032735004033c35002036135002039c35002003f36003004d3601300793600700913600300dd3600200f436002031336002032736004033c36002036136002039c36002003f37003004d37013007a3700500843700500913700300dd3700300f337003031337002032737004033c37002036137002039c37002003f38003004d3801300833800700913800300de3800200f33800202e338001531338002032738004033c38002036138002039c38002003f39003004d3901300823900300853900350883900300913900300df3900200f23900202e239003531339002032739004033c39002036139002039c39002003f3a003004d3a01300813a00300843a00550893a00300913a00300df3a00300f13a00302e33a00353133a00203273a004033c3a00203613a002039c3a002003f3b00300533b00700813b00200833b007508a3b00200913b00300e03b00300f03b00302e43b00253133b00203273b004033c3b00203613b002039c3b002003f3c00300533c00700813c00200833c007508a3c00200913c00300e13c00300ef3c00302e53c00253133c00203273c004033c3c00203613c002039c3c00200403d00300533d00700813d00200833d007508a3d00200903d00300e23d00400ed3d00402e53d00353133d00203273d004033c3d00203613d002039c3d00200403e00300533e00700813e00300843e00550893e00300903e00300e43e00b02e63e00353133e00203273e004033c3e00203613e002039c3e00200403f00300533f00700823f00300853f00350883f00300903f00300e63f00702e73f00153133f00203273f004033c3f00203613f002039c3f002004140003005340007008340007008f4000300e840003031340002032740004033c40002036140002039c40002004141004008441005008e4100400e741005031341002032741004033c41002036141002039c41002004242003008e4200300e742005031342002032742004033c42002035d42006039c42006004343003008d4300300e643007031343002032743004033c43002035c43008039b43008004344005008b4400500e544009031344002032744004033c44002035b4400a039a4400a004445005008a4500500e945002031345002032745004033c45002035a4500403634503903a14500400464600600874600600e846002031346002032746004033c4600203594600403644603703a24600400474704500e847002031347002032747004033c4700203594700303a34700303d94700200494804100e748002031348002032748004033c4800203594800503694800303774800303854800303934800303a14800503d948002004c4903b00e749002031349002032749004033c4900203594900503694900303774900303854900303934900303a14900503d94900200e74a00201094a00153134a00203274a004033c4a00203594a00603684a00503764a00503844a00503924a00503a04a00603d94a00200e34b00200e64b00201084b00353134b00203274b004033c4b00203594b003035d4b00203684b002036b4b00203764b00203794b00203844b00203874b00203924b00203954b00203a04b00203a34b00303d54b00900e34c00200e64c00201094c00353134c00203274c004033c4c00203594c003035e4c00303664c003036c4c00303744c003037a4c00303824c00303884c00303904c00303964c003039e4c00303a34c00303d54c00900e34d004010a4d00253134d00203274d004033c4d00203594d003035f4d009036d4d009037b4d00903894d00903974d00903a34d00303d94d00200e34e004010b4e00253134e00203274e004033c4e00203594e00303614e005036f4e005037d4e005038b4e00503994e00503a34e00303d94e00200df4f009010b4f00353134f00203274f004033c4f00203594f00303a34f00303d94f00200375000200df5000a010c5000353145002903595000303a35000300375100200e35100200e751003010d5100153155102703595100303a35100300375200200e35200200e85200303285200353595200303a35200300375300200e35300200e95300203295300353595300303a35300300335400900e954003032a5400253595400303a35400300335500900ea55003032b5500253595500303a35500300375600200eb56003032b5600353595600303a35600300375700200ec57003032c5700353595700303a35700300375800200ed58001032d5800153595800403a258004035a5900403a159004035b5a049007b5b002035c5b047007b5c002035d5c045007b5d002007b5e00203525e05b00775f00903525f05b00776000903526005b007b61002007b62002007b630020]=]},
    woman={[0]=[=[0a51a00500ac1a00503511a00503581a00500a41b00e03501b00e00a31c00300a91c00400b01c003034f1c00303551c004035c1c00300a31d00200aa1d00200b11d002034f1d00203561d002035d1d00200381e00500451e00500a21e00200a91e00200b21e00200d81e00500e51e00503161e00503231e005034e1e00203551e002035e1e00203b21e00503bf1e00500361f00900431f00900a21f00200a91f00200b21f00200d61f00900e31f00903141f00903211f009034e1f00203551f002035e1f00203b01f00903bd1f009003420004003d20008004a2000400a22000200a92000200b22000200d42000400dd2000800ea20004031220004031b20008032820004034e20002035520002035e2000203ae2000403b72000803c420004003321003003f21004004c2100300a02100400a92100200b22100400d32100300df2100400ec21003031121003031d21004032a21003034c21004035521002035e2100403ad2100303b92100403c621003003322002004022002004d22002009f2200300a32200200a92200400b12200200b42200300d32200200e02200200ed22002031122002031e22002032b22002034b22003034f22002035522004035d2200203602200303ad2200203ba2200203c722002003223002003f23002004e23002009f2300200a32300300a82300600b02300300b52300200d22300200df2300200ee23002031023002031d23002032c23002034b23002034f23003035423006035c2300303612300203ac2300203b92300203c823002003224002003f24002004e24002009e2400200a42400600aa2400250ac2400600b62400200d22400200df2400200ee24002031024002031d24002032c24002034a2400203502400603562400253582400603622400203ac2400203b92400203c824002003125002003e25002004f25002009e2500200a52500400a92500450ad2500400b62500200d12500200de2500200ef25002030f25002031c25002032d25002034a2500203512500403552500453592500403622500203ab2500203b82500203c925002003126002003e26002004f26002009e2600200a72600200a92600450ad2600400b62600200d12600200de2600200ef26002030f26002031c26002032d26002034a2600203532600203552600453592600403622600703ab2600203b82600203c926002003127002003e27002004f27002009e2700200a72700300aa2700250ac2700600b62700200d12700200de2700200ef27002030f27002031c27002032d27002034a2700203532700303562700253582700603622700903ab2700203b82700203c927002003128002003e28002004f28002009f2800200a72800700b02800300b52800200d12800200de2800200ef28002030f28002031c28002032d28002034b28002035328007035c2800303612800203682800403ab2800203b82800203c928002003029003003e29002004f29003009f2900300a62900700b12900200b42900300d02900300de2900200ef29003030e29003031c29002032d29003034b29003035229007035d29002036029003036a2900303aa2900303b82900203c929003002e2a006003f2a002004e2a00600a02a00800ab2a00200b22a00400ce2a00600df2a00200ee2a006030c2a006031d2a002032c2a006034c2a00803572a002035e2a004036b2a00303a82a00603b92a00203c82a006002d2b00300322b002003f2b002004e2b00200522b00300a22b00400ab2b00200b22b00400cd2b00300d22b00200df2b00200ee2b00200f22b003030b2b00303102b002031d2b002032c2b00203302b003034e2b00403572b002035e2b002036c2b00203a72b00303ac2b00203b92b00203c82b00203cc2b003002d2c00200332c002003f2c004004d2c00200532c002009b2c00600a22c00200ab2c00200b22c00400cd2c00200d32c00200df2c00400ed2c00200f32c002030b2c00203112c002031d2c004032b2c00203312c002034e2c00203572c002035e2c002036c2c00203a72c00203ad2c00203b92c00403c72c00203cd2c002002c2d00200332d003003d2d008004c2d00300542d00200992d00b00ab2d00200b22d00400cc2d00200d32d00300dd2d00800ec2d00300f42d002030a2d00203112d003031b2d008032a2d00303322d002034e2d00203572d002035e2d002036c2d00203a62d00203ad2d00303b72d00803c62d00303ce2d002002c2e00200342e004003c2e003003f2e00450432e003004a2e00400542e00200982e00300a12e00400aa2e00200b12e00500cc2e00200d42e00400dc2e00300df2e00450e32e00300ea2e00400f42e002030a2e00203122e004031a2e003031d2e00453212e00303282e00403322e002034f2e00203562e002035d2e003036b2e00303a62e00203ae2e00403b62e00303b92e00453bd2e00303c42e00403ce2e002002b2f00200362f008003e2f00650442f00800552f00200972f00200a32f00300a92f00400b02f00500cb2f00200d62f00800de2f00650e42f00800f52f00203092f00203142f008031c2f00653222f00803332f002034f2f00303552f004035c2f005036a2f00303a52f00203b02f00803b82f00653be2f00803cf2f002002b30002003830005003d3000850453000500553000200963000200a43001000cb3000200d83000500dd3000850e53000500f530002030930002031630005031b30008532330005033330002034e30010035f3000403683000403a53000203b23000503b73000853bf3000503cf30002002b31002003b31002003d3100850453100200553100200963100200a43100f00cb3100200db3100200dd3100850e53100200f531002030931002031931002031b31008532331002033331002034e3100203513100503583100603603100b03a53100203b53100203b73100853bf3100203cf31002002b32002003b32002003d3200850453200200553200200963200200a43200200aa3200700cb3200200db3200200dd3200850e53200200f532002030932002031932002031b32008532332002033332002034e32002035c3200203623200703a53200203b53200203b73200853bf3200203cf32002002b33002003b33002003d3300850453300500553300200963300200a43300200cb3300200db3300200dd3300850e53300500f533002030933002031933002031b33008532333005033333002034e33002035c3300203a53300203b53300203b73300853bf3300503cf33002002b34002003c34002003e3400650443400800553400200973400200a33400200cb3400200dc3400200de3400650e43400800f534002030934002031a34002031c34006532234008033334002034f34002035b3400303a53400203b63400203b83400653be3400803cf34002002c35002003b35004003f35004504335003004a3500400543500200983500300a13500900cc3500200db3500400df3500450e33500300ea3500400f435002030a35002031935004031d35004532135003032835004033235002035035003035935003035d3500203693500703a63500203b53500403b93500453bd3500303c43500403ce35002002c36002003b3600a004c3600300543600200993601300cc3600200db3600a00ec3600300f436002030a3600203193600a032a3600303323600203513600a035e3600103673600b03a63600203b53600a03c63600303ce36002002d37002003a37002003f37004004d37002005337002009b3700900a93700400cd3700200da3700200df3700400ed3700200f337002030b37002031837002031d37004032b37002033137002035337006035e37002036637004036f3700403a73700203b43700203b93700403c73700203cd37002002d38003003938003004138002004e38002005238003009f3800300ab3800300cd3800300d93800300e13800200ee3800200f238003030b38003031738003031f38002032c38002033038003035f3800103653800303713800303a73800303b33800303bb3800203c83800203cc38003002e39004003739004004139002004e39006009e3900300ac3900300ce3900400d73900400e13900200ee39006030c39004031539004031f39002032c39006035f3900203643900303723900303a83900403b13900403bb3900203c83900600303a00900423a002004f3a003009e3a00200ad3a00200d03a00900e23a00200ef3a003030e3a00903203a002032d3a00303603a00103643a00203733a00203aa3a00903bc3a00203c93a00300313b00600423b002004f3b00200943b006009e3b00200ad3b00200d13b00600e23b00200ef3b002030f3b00603203b002032d3b002035a3b00803643b00203733b00203ab3b00603bc3b00203c93b00200313c00200423c002004f3c00200923c00a009e3c00200ad3c00200d13c00200e23c00200ef3c002030f3c00203203c002032d3c00203583c00a03643c00203733c00203ab3c00203bc3c00203c93c00200313d00200423d002004f3d00200913d003009a3d003009e3d00300ac3d00300d13d00200e23d00200ef3d002030f3d00203203d002032d3d00203573d00303603d00303643d00303723d00303ab3d00203bc3d00203c93d00200313e00200423e002004f3e00200903e002009c3e002009f3e00300ab3e00300d13e00200e23e00200ef3e002030f3e00203203e002032d3e00203563e00203623e00203653e00303713e00303ab3e00203bc3e00203c93e00200323f00200413f002004e3f002008f3f002009d3f00700a93f00400d23f00200e13f00200ee3f00203103f002031f3f002032c3f00203553f00203633f00203663f004036f3f00403ac3f00203bb3f00203c83f002003240002004140002004e40002008f40002009d4000200a14000b00d24000200e14000200ee40002031040002031f40002032c4000203554000203634000203674000b03ac4000203bb4000203c840002003341002004041002004d41002008f41002009d4100200a34100700d34100200e04100200ed41002031141002031e41002032b4100203554100203634100203694100703ad4100203ba4100203c741002003342003003f42004004c42003008f42002009d4200200d34200300df4200400ec42003031142003031d42004032a4200303554200203634200203ad4200303b94200403c642003003443004003d43008004a43004009043002009c4300200d44300400dd4300800ea43004031243004031b4300803284300403564300203624300403ae4300403b74300803c443004003644009004344009009144003009a4400900d64400900e34400903144400903214400903574400303604400303654400103704400703b04400903bd4400900384500500454500500924501300d84500500e54500503164500503234500503584500a036545002036e4500b03b24500503bf4500500944600900a246004035a46006036646001036d4600403764600400984700300a447003036647002036c4700303784700300974800300a548003036648002036b4800303794800300974900200a649002036749002036b49002037a49002008d4a00600974a00200a64a00203614a008036b4a002037a4a002008b4b00a00974b00200a64b002035f4b00b036b4b002037a4b002008a4c00300934c00300974c00300a54c003035e4c00303674c003036b4c00303794c00300894d00200954d00600a44d003035d4d00203694d002036c4d00303784d00300884e00200964e00700a24e004035c4e002036a4e002036d4e00403764e00400884f00200964f003009a4f00b035c4f002036a4f002036e4f00b008850002009650002009c50007035c50002036a50002037050007008851002009651002035c51002036a51002008952002009552002035d52002036952004008a53003009353004035e53003036753003036b53002008b5400b035f5400a036c54002008d55006009455002036155006036c55002009356002036d56002009357002036d57002009358002036d58002009259002036e5900200925a002036e5a00200915b002036f5b00200915c002036f5c00200905d00203705d00200905e00203705e0020]=],[1]=[=[0a71900403531900400a51a00803511a00800a41b00300ab1b00703501b00303571b007003b1c00500a41c00200ac1c00800db1c00503191c00503501c00203581c00803b51c00500391d00900a31d00200ab1d00300b21d00300d91d00903171d009034f1d00203571d003035e1d00303b31d00900371e00400401e00400a21e00300ab1e00200b31e00200d71e00400e01e00403151e004031e1e004034e1e00303571e002035f1e00203b11e00403ba1e00400361f00300421f00300a01f00500aa1f00200b41f00200d61f00300e21f00303141f00303201f003034c1f00503561f00203601f00203b01f00303bc1f003003620002004320002004720005009f2000300a32000200aa2000200b42000200d62000200e32000200e720005031420002032120002032520005034b20003034f2000203562000203602000203b02000203bd2000203c12000500352100200442100a009f2100200a42100200aa2100200b42100200d52100200e42100a03132100203222100a034b2100203502100203562100203602100203af2100203be2100a003522002004322004004c22004009e2200200a42200300a92200400b42200200d52200200e32200400ec22004031322002032122004032a22004034a2200203502200303552200403602200203af2200203bd2200403c622004003423002004223003004e23003009e2300200a52300900b32300300d42300200e22300300ee23003031223002032023003032c23003034a23002035123009035f2300303ae2300203bc2300303c823003003424002004224002004f24002009e2400200a72400300aa2400250ac2400300b22400500d42400200e22400200ef24002031224002032024002032d24002034a24002035324003035624002535824003035e2400503ae2400203bc2400203c924002003225004004125002005025002009e2500200a72500200a92500450ad2500700b52500200d22500400e12500200f025002031025004031f25002032e25002034a2500203532500203552500453592500703612500203ac2500403bb2500203ca25002003026006004126002005026002009f2600200a72600200a92600450ad2600500b62600200d02600600e12600200f026002030e26006031f26002032e26002034b2600203532600203552600453592600503622600703aa2600603bb2600203ca26002002e27004003427002004027002005127002009f2700300a62700400aa2700250ac2700300b62700200ce2700400d42700200e02700200f127002030c27004031227002031e27002032f27002034b2700303522700403562700253582700303622700903a82700403ae2700203ba2700203cb27002002d2800300342800200402800200512800200a02801100b62800200cd2800300d42800200e02800200f128002030b28003031228002031e28002032f28002034c2801103622800203682800403a72800303ae2800203ba2800203cb28002002d2900200352900200402900200512900200a02900600a92900400af2900300b62900200cd2900200d52900200e02900200f129002030b29002031329002031e29002032f29002034c29006035529004035b29003036229002036a2900303a72900203af2900203ba2900203cb29002002c2a00200352a00200402a00200512a00200a02a00200aa2a00200b02a00200b52a00200cc2a00200d52a00200e02a00200f12a002030a2a00203132a002031e2a002032f2a002034c2a00203562a002035c2a00203612a002036b2a00303a62a00203af2a00203ba2a00203cb2a002002c2b00200362b00200402b00200512b00200a02b00200aa2b00200b12b00200b42b00300cc2b00200d62b00200e02b00200f12b002030a2b00203142b002031e2b002032f2b002034c2b00203562b002035d2b00203602b003036c2b00203a62b00203b02b00203ba2b00203cb2b002002b2c00200362c003003f2c00400502c002009b2c00700aa2c00200b12c00500cb2c00200d62c00300df2c00400f02c00203092c00203142c003031d2c004032e2c002034c2c00203562c002035d2c005036c2c00203a52c00203b02c00303b92c00403ca2c002002b2d00200372d004003d2d00800502d00200992d00a00a92d00200b12d00500cb2d00200d72d00400dd2d00800f02d00203092d00203152d004031b2d008032e2d002034d2d00203552d002035d2d003036c2d00203a52d00203b12d00403b72d00803ca2d002002b2e00200392e006003f2e00450432e003004f2e00500982e00300a12e00300a82e00300b12e00500cb2e00200d92e00600df2e00450e32e00300ef2e00503092e00203172e006031d2e00453212e003032d2e005034d2e00303542e003035d2e003036b2e00303a52e00203b32e00603b92e00453bd2e00303c92e005002b2f002003b2f003003e2f00650442f002004e2f00300522f00300972f00200a22f00800b02f00500cb2f00200db2f00300de2f00650e42f00200ee2f00300f22f00303092f00203192f003031c2f00653222f002032c2f00303302f003034e2f008035c2f005036a2f00303a52f00203b52f00303b82f00653be2f00203c82f00303cc2f003002b30002003b30002003d30008504530002004c3000400533000200963000200a43000700af3000500cb3000200db3000200dd3000850e53000200ec3000400f330002030930002031930002031b30008532330002032a30004033130002034e30009035b30003035f3000403683000403a53000203b53000203b73000853bf3000203c63000403cd30002002c31002003b31002003d3100850453100900543100200963100200a43100300a83100b00cc3100200db3100200dd3100850e53100900f431002030a31002031931002031b31008532331009033231002034e3100203553100903603100b03a63100203b53100203b73100853bf3100903ce31002002c32002003b32002003d3200850453200700543200200963200200a43200200aa3200700cc3200200db3200200dd3200850e53200700f432002030a32002031932002031b32008532332007033232002034e32002035732004035c3200203623200703a63200203b53200203b73200853bf3200703ce32002002d33002003b33002003d3300850453300200553300200963300200a43300200cd3300200db3300200dd3300850e53300200f533002030b33002031933002031b33008532333002033333002034e33002035c3300203a73300203b53300203b73300853bf3300203cf33002002d34003003a34004003e3400650443400300553400200973400200a33400200cd3400300da3400400de3400650e43400300f534002030b34003031834004031c34006532234003033334002034f34002035b3400303a73400303b43400403b83400653be3400303cf34002002e35004003835007003f3500450433500600553500200983500300a13500900ce3500400d83500700df3500450e33500600f535002030c35004031635007031d35004532135006033335002035035003035935003035d3500203693500703a83500403b23500703b93500453bd3500603cf3500200303600a003d3600800473600400553600200993601300d03600a00dd3600800e73600400f536002030e3600a031b3600803253600403333600203513600a035e3600103673600b03aa3600a03b73600803c13600403cf36002003037008003f37004004937003005537002009b3700900a93700400d03700800df3700400e93700300f537002030e37008031d37004032737003033337002035337006035e37002036637004036f3700403aa3700803b93700403c33700303cf37002002f38002004038002004a38002005438002009f3800300ab3800300cf3800200e03800200ea3800200f438002030d38002031e38002032838002033238002035f3800103653800303713800303a93800203ba3800203c43800203ce38002002f39002004039002004b39002005439002009e3900300ac3900300cf3900200e03900200eb3900200f439002030d39002031e39002032939002033239002035f3900203643900303723900303a93900203ba3900203c53900203ce39002002f3a00200403a002004b3a00200533a002009e3a00200ad3a00200cf3a00200e03a00200eb3a00200f33a002030d3a002031e3a00203293a00203313a00203603a00103643a00203733a00203a93a00203ba3a00203c53a00203cd3a002002f3b00200403b002004c3b00200523b00300943b006009e3b00200ad3b00200cf3b00200e03b00200ec3b00200f23b003030d3b002031e3b002032a3b00203303b003035a3b00803643b00203733b00203a93b00203ba3b00203c63b00203cc3b003002f3c00200403c002004c3c00200503c00400923c00a009e3c00200ad3c00200cf3c00200e03c00200ec3c00200f03c004030d3c002031e3c002032a3c002032e3c00403583c00a03643c00203733c00203a93c00203ba3c00203c63c00203ca3c00400303d002003f3d002004c3d00600913d003009a3d003009e3d00300ac3d00300d03d00200df3d00200ec3d006030e3d002031d3d002032a3d00603573d00303603d00303643d00303723d00303aa3d00203b93d00203c63d00600303e002003f3e002004c3e00400903e002009c3e002009f3e00300ab3e00300d03e00200df3e00200ec3e004030e3e002031d3e002032a3e00403563e00203623e00203653e00303713e00303aa3e00203b93e00203c63e00400313f002003e3f002004c3f002008f3f002009d3f00700a93f00400d13f00200de3f00200ec3f002030f3f002031c3f002032a3f00203553f00203633f00203663f004036f3f00403ab3f00203b83f00203c63f002003140003003d40003004c40002008f40002009d4000200a14000b00d14000300dd4000300ec40002030f40003031b40003032a4000203554000203634000203674000b03ab4000303b74000303c640002003241004003b41004004b41002008f41002009d4100200a34100700d24100400db4100400eb4100203104100403194100403294100203554100203634100203694100703ac4100403b54100403c54100200344200a004b42002008f42002009d4200200d44200a00eb4200203124200a03294200203554200203634200203ae4200a03c542002003643005003d43002004a43002009043002009c4300200d64300500dd4300200ea43002031443005031b4300203284300203564300203624300403b04300503b74300203c443002003d44003004944003009144003009a4400900dd4400300e944003031b4400303274400303574400303604400303654400103704400703b74400303c344003003e4500400474500400924501300de4500400e745004031c4500403254500403584500a036545002036e4500b03b84500403c14500400404600900944600900a24600400e046009031e46009035a46006036646001036d4600403764600403ba4600900424700500984700300a44700300e247005032047005036647002036c4700303784700303bc4700500974800300a548003036648002036b4800303794800300974900200a649002036749002036b49002037a49002008d4a00600974a00200a64a00203614a008036b4a002037a4a002008b4b00a00974b00200a64b002035f4b00b036b4b002037a4b002008a4c00300934c00300974c00300a54c003035e4c00303674c003036b4c00303794c00300894d00200954d00600a44d003035d4d00203694d002036c4d00303784d00300884e00200964e00700a24e004035c4e002036a4e002036d4e00403764e00400884f00200964f003009a4f00b035c4f002036a4f002036e4f00b008850002009650002009c50007035c50002036a50002037050007008851002009651002035c51002036a51002008952002009552002035d52002036952004008a53003009353004035e53003036753003036b53002008b5400b035f5400a036c54002008d55006009455002036155006036c55002009356002036d56002009357002036d57002009358002036d58002009259002036e5900200925a002036e5a00200915b002036f5b00200915c002036f5c00200905d00203705d00200905e00203705e0020]=]},
    easter={[0]=[=[0660800200790800200650900400780900400640a00600770a006039b0a00100630b00300680b00300760b003007b0b003039a0b00300630c00300680c00300760c003007b0c00303990c00500620d00300690d00300750d003007c0d00303980d00500620e00300690e00300750e003007c0e00303970e00500620f002006a0f00200750f002007d0f00203960f005006110003006a10003007410003007d10003039610004006111003006a11003007411003007d11003039511004006112003006a12003007412003007d12003039412005006113003006a13003007413003007d13003039313005006114003006a14003007414003007d14003039214005006015003006b15003007315003007e15003039115005006016003006b16003007316003007e16003039116004006017003006b17003007317003007e17003039117003006018003006b18003007318003007e1800303911800303a418001003719002006019003006b19003007319003007e1900303911900303a31900300371a00200601a003006b1a00300731a003007e1a00303901a00303a21a00500371b00200601b003006b1b00300731b003007e1b00303901b00303a11b00500371c00200601c003006b1c00300731c003007e1c00303901c00303a01c00500371d00200601d003006b1d00300731d003007e1d00303901d003039e1d00600371e00200601e003006b1e00300731e003007e1e00303901e003039d1e00600371f00200601f003006b1f00300731f003007e1f00303901f003039c1f00500302000f006020003006b20003007320003007e20003039020003039b2000500302100f006021003006b21003007321003007e2100300cc21007032221007038f21003039a21005003722002006022003006b22003007322003007e2200300ca2200b03202200b038f22003039922005003723002006023003006b23003007323003007e2300300c82300f031e2300f038f23003039823005003724002006024003006b24003007324003007e2400300c72400600d224006031d24006032824006038f24003039724005003725002006125003006a25003007425003007d2500300c62500400d525004031c25004032b25004038f25003039625005003726002006126003006a2600d007d2600300c52600400d626004031b26004032c26004038f26003039426006003727002006127003006727013007d2700300c42700400d727004031a27004032d27004038f27003039327006006128003006528017007d2800300c32800400d828004031928004032e28004038e2800303922800500612900a00762900a00c32900300d929003031929003032829003032f29003038329001038e2900800612a00700792a00700c22a00400d92a00403182a00403272a00103282a003532b2a001032f2a00403832a005038e2a007005f2b006007c2b00600c22b00300da2b00303182b00303262b00103272b005532c2b00103302b00303832b00203852b00353882b005038e2b006005e2c005007e2c00500c12c00300db2c00303172c00303262c00103272c005532c2c00103312c00303832c00203852c007538c2c00503922c001005d2d005007f2d00500c12d00300db2d00303172d00303262d00103272d005532c2d00103312d00303832d00203852d00c53912d005005c2e00400812e00400c02e00300dc2e00303162e00303272e00103282e003532b2e00103322e00303822e00203842e01153952e005005b2f00400822f00400c02f00300dc2f00303162f00303282f00303322f00303822f00203842f016539a2f005005a3000400833000400c03000300dc30003031630003033230003038230002038430018539c30002005a3100300843100300bf3100300dd31003031531003031d31003033331003038231002038431017539b3100300593200300853200300bf3200300dd32003031532003031c32001031d32003532032001033332003038232002038432016539a3200300583300400853300400bf3300300dd33003031533003031b33001031c3300553213300103333300303823300203843301553993300300583400300863400300bf3400300c63400100c83400100d63400100d83400100dd34003031534003031b34001031c3400553213400103333400303823400203843401553993400200573500400663500200783500200863500400bf3500300c53500500d53500500dd35003031535003031b35001031c3500553213500103333500303823500203843501453983500300573600300653600400773600400873600300be3600300c43600300c83600300d43600300d83600300de36003031436003031c36001031d3600353203600103343600303823600103833601453973600300573700300643700600763700600873700300be3700300c33700300c93700300d33700300d93700300de37003031437003031d3700303343700303813700203833701453973700200573800300643800600763800600873800300be3800300c23800300ca3800400d13800400da3800300de3800303143800303343800303813800203833800453873800103883800e53963800300563900300653900400773900400883900300be3900600cc3900300d03900300db39006031439003033439003038139002038339004538739004038b3900a53953900300563a00300663a00200783a00200883a00300be3a00500cd3a00500dc3a00503143a00303343a00303813a00203833a007538a3a004038e3a00653943a00300563b00300883b00300be3b00400ce3b00300dd3b00403143b00303343b00303813b00203833b00a538d3b00403913b00353943b00200563c00300883c00300be3c00300cf3c00100de3c00303143c003032b3c00303343c00303813c00203833c00d53903c00103913c00253933c00300563d00300883d00300be3d00300de3d00303143d003032a3d001032b3d003532e3d00103343d00303813d00203833d00f53923d00300563e00300883e00300be3e00300de3e00303143e00303293e001032a3e005532f3e00103343e00303813e00203833e00f53923e00200563f003006c3f00900883f00300be3f00300de3f00303143f00303293f001032a3f005532f3f00103343f00303803f00203823f00f53913f003005640003006d4000700884000300be4000300de40003031440003032940001032a40005532f4000103344000303804000203824000e539040003005741003006e4100500874100300be4100300de41003031441003032a41001032b41003532e4100103344100303804100203824100d538f41003005742003006f4200300874200300bf4200300dd42003031542003032b4200303334200303804200203824200d538f42002005743003006643001006f4300300874300300bf4300300dd4300303154300303334300303804300203824300c538e43003005744004006544004006e4400500794400100864400400bf4400300dd44003031544003031e4400303334400303804400203824400b538d44003005845003006745003006c4500300714500300774500400864500300bf4500300dd45003031545003031d45001031e45003532145001033345003038045002038245001538345001038445009538d4500200584600400684600600734600600854600400bf4600300dd46003031546003031c46001031d46005532246001033346003038046002038246001538346003038646006538c46002005947003006a47001006c4700100744700400854700300c04701f031647003031c47001031d47005532247001033247003038047002038247003538547004038947002538b47003005a4800300754800100844800300c04801f031648003031c48001031d48005532248001033248003037f48002038148007538848005005a4900400834900400c04900300dc49003031649003031d49001031e49003532149001033249003037f49002038149009538a49002005b4a00400824a00400c14a00300db4a00303174a003031e4a00303314a003037f4a00203814a00853894a003005c4b00400814b00400c14b00300db4b00303174b00303314b003037f4b00203814b00753884b003005d4c005007f4c00500c24c00300da4c00303184c00303304c003037f4c00203814c00653874c003005e4d005007e4d00500c24d00400d94d00403184d004032f4d004037f4d00203814d00653874d002005f4e006007c4e00600c34e00300d94e00303194e003032f4e003037f4e00203814e00553864e00300614f00700794f00700c34f00400d84f00403194f004032e4f004037f4f00203814f00453854f00300635000800765000800c45000400d750004031a50004032d50004037f5000103805000553855000200655101700c55100400d651004031b51004032c51004037e5100203805100453845100300675201300c65200400d552004031c52004032b52004037e52002038052003538352003006b5300b00c75300600d253006031d53006032853006037e5300203805300253825300300c85400f031e5400f037e5400203805400253825400200ca5500b03205500b037e5500203805500153815500300cc56007032256007037e56005037e57004037e58004037d59004037d5a003037d5b002037d5c002037d5d0010]=],[1]=[=[0660800200790800200650900400780900400640a00600770a006039b0a00100630b00300680b00300760b003007b0b003039a0b00300630c00300680c00300760c003007b0c00303990c00500620d00300690d00300750d003007c0d00303980d00500620e00300690e00300750e003007c0e00303970e00500620f002006a0f00200750f002007d0f00203960f005006110003006a10003007410003007d10003039610004006111003006a11003007411003007d11003039511004006112003006a12003007412003007d12003039412005006113003006a13003007413003007d13003039313005006114003006a14003007414003007d14003039214005006015003006b15003007315003007e15003039115005006016003006b16003007316003007e16003039116004006017003006b17003007317003007e17003039117003006018003006b18003007318003007e1800303911800303a418001003719002006019003006b19003007319003007e1900303911900303a31900300371a00200601a003006b1a00300731a003007e1a00303901a00303a21a00500371b00200601b003006b1b00300731b003007e1b00303901b00303a11b00500371c00200601c003006b1c00300731c003007e1c00303901c00303a01c00500371d00200601d003006b1d00300731d003007e1d00303901d003039e1d00600371e00200601e003006b1e00300731e003007e1e00303901e003039d1e00600371f00200601f003006b1f00300731f003007e1f00303901f003039c1f00500302000f006020003006b20003007320003007e20003039020003039b2000500302100f006021003006b21003007321003007e2100300cc21007032221007038f21003039a21005003722002006022003006b22003007322003007e2200300ca2200b03202200b038f22003039922005003723002006023003006b23003007323003007e2300300c82300f031e2300f038f23003039823005003724002006024003006b24003007324003007e2400300c72400600d224006031d24006032824006038f24003039724005003725002006125003006a25003007425003007d2500300c62500400d525004031c25004032b25004038f25003039625005003726002006126003006a2600d007d2600300c52600400d626004031b26004032c26004038f26003039426006003727002006127003006727013007d2700300c42700400d727004031a27004032d27004038f27003039327006006128003006528017007d2800300c32800400d828004031928004032e28004038e2800303922800500612900a00762900a00c32900300d22900300d929003031929003032f29003038329001038e2900800612a00700792a00700c22a00400d12a00100d22a00350d52a00100d92a00403182a004032f2a00403832a005038e2a007005f2b006007c2b00600c22b00300d02b00100d12b00550d62b00100da2b00303182b00303302b00303832b00203852b00353882b005038e2b006005e2c005007e2c00500c12c00300d02c00100d12c00550d62c00100db2c00303172c00303312c00303832c00203852c007538c2c00503922c001005d2d005007f2d00500c12d00300d02d00100d12d00550d62d00100db2d00303172d00303312d00303832d00203852d00c53912d005005c2e00400812e00400c02e00300d12e00100d22e00350d52e00100dc2e00303162e00303322e00303822e00203842e01153952e005005b2f00400822f00400c02f00300d22f00300dc2f00303162f00303322f00303822f00203842f016539a2f005005a3000400833000400c03000300dc30003031630003033230003038230002038430018539c30002005a3100300843100300bf3100300c73100300dd31003031531003033331003038231002038431017539b3100300593200300853200300bf3200300c63200100c73200350ca3200100dd32003031532003033332003038232002038432016539a3200300583300400853300400bf3300300c53300100c63300550cb3300100dd3300303153300303333300303823300203843301553993300300583400300863400300bf3400300c53400100c63400550cb3400100dd34003031534003031c34001031e34001032c34001032e3400103333400303823400203843401553993400200573500400663500200783500200863500400bf3500300c53500100c63500550cb3500100dd35003031535003031b35005032b3500503333500303823500203843501453983500300573600300653600400773600400873600300be3600300c63600100c73600350ca3600100de36003031436003031a36003031e36003032a36003032e3600303343600303823600103833601453973600300573700300643700600763700600873700300be3700300c73700300de37003031437003031937003031f37003032937003032f3700303343700303813700203833701453973700200573800300643800600763800600873800300be3800300de3800303143800303183800303203800403273800403303800303343800303813800203833800453873800103883800e53963800300563900300653900400773900400883900300be3900300de39003031439006032239003032639003033139006038139002038339004538739004038b3900a53953900300563a00300663a00200783a00200883a00300be3a00300de3a00303143a00503233a00503323a00503813a00203833a007538a3a004038e3a00653943a00300563b00300883b00300be3b00300de3b00303143b00403243b00303333b00403813b00203833b00a538d3b00403913b00353943b00200563c00300883c00300be3c00300d53c00300de3c00303143c00303253c00103343c00303813c00203833c00d53903c00103913c00253933c00300563d00300883d00300be3d00300d43d00100d53d00350d83d00100de3d00303143d00303343d00303813d00203833d00f53923d00300563e00300883e00300be3e00300d33e00100d43e00550d93e00100de3e00303143e00303343e00303813e00203833e00f53923e00200563f003006c3f00900883f00300be3f00300d33f00100d43f00550d93f00100de3f00303143f00303343f00303803f00203823f00f53913f003005640003006d4000700884000300be4000300d34000100d44000550d94000100de4000303144000303344000303804000203824000e539040003005741003006e4100500874100300be4100300d44100100d54100350d84100100de4100303144100303344100303804100203824100d538f41003005742003006f4200300874200300bf4200300d54200300dd4200303154200303334200303804200203824200d538f42002005743003006643001006f4300300874300300bf4300300dd4300303154300303334300303804300203824300c538e43003005744004006544004006e4400500794400100864400400bf4400300c84400300dd4400303154400303334400303804400203824400b538d44003005845003006745003006c4500300714500300774500400864500300bf4500300c74500100c84500350cb4500100dd45003031545003033345003038045002038245001538345001038445009538d4500200584600400684600600734600600854600400bf4600300c64600100c74600550cc4600100dd46003031546003033346003038046002038246001538346003038646006538c46002005947003006a47001006c4700100744700400854700300c04700300c64700100c74700550cc4700100dc4700303164701f038047002038247003538547004038947002538b47003005a4800300754800100844800300c04800300c64800100c74800550cc4800100dc4800303164801f037f48002038148007538848005005a4900400834900400c04900300c74900100c84900350cb4900100dc49003031649003033249003037f49002038149009538a49002005b4a00400824a00400c14a00300c84a00300db4a00303174a00303314a003037f4a00203814a00853894a003005c4b00400814b00400c14b00300db4b00303174b00303314b003037f4b00203814b00753884b003005d4c005007f4c00500c24c00300da4c00303184c00303304c003037f4c00203814c00653874c003005e4d005007e4d00500c24d00400d94d00403184d004032f4d004037f4d00203814d00653874d002005f4e006007c4e00600c34e00300d94e00303194e003032f4e003037f4e00203814e00553864e00300614f00700794f00700c34f00400d84f00403194f004032e4f004037f4f00203814f00453854f00300635000800765000800c45000400d750004031a50004032d50004037f5000103805000553855000200655101700c55100400d651004031b51004032c51004037e5100203805100453845100300675201300c65200400d552004031c52004032b52004037e52002038052003538352003006b5300b00c75300600d253006031d53006032853006037e5300203805300253825300300c85400f031e5400f037e5400203805400253825400200ca5500b03205500b037e5500203805500153815500300cc56007032256007037e56005037e57004037e58004037d59004037d5a003037d5b002037d5c002037d5d0010]=]},
    work={[0]=[=[0e91500702fd1500100e61600d02fd16001032f16001005a1700100e41701002fc17002032f1700400591800500e31801102fc18003032e18008004719001005819003005b19002505d1900400e21901102f61900e032e1900b00451a00500571a003005a1a005505f1a00200e11a01202f71a00502fe1a005032e1a00303341a00800441b00300471b00150481b00300571b00200591b006505f1b00200e01b00900f01b00202f91b00302fe1b003032e1b00303371b00803b61b00100421c00400461c00350491c00400561c00300591c006505f1c00200df1c00802fa1c00202fe1c002032d1c004033a1c00803b51c00500421d00200441d007504b1d00300551d00300581d007505f1d00200df1d00702fa1d00302fe1d002032d1d003033d1d00803a51d00103b41d00303b71d00253b91d00400421e00200441e008504c1e00b00571e00950601e00200de1e00702f91e008032d1e00303401e00803a31e00403b41e00203b61e00553bb1e00200421f00200441f00a504e1f00800561f00a50601f00200de1f00602f91f00302fe1f003032c1f00403431f00903a21f00703b31f00203b51f00653bb1f00200422000200442001c50602000200de2000602f820003030020002032c2000303472000803a02000403a42000353a72000303b22000303b52000653bb2000200422100200442101c50602100200dd2100602f821001030121001032c21003034a2100803a02100203a22100653a82100403b12100303b42100853bc2100100422200200442201c50602200200dd22006032c22003034d2200803a02200203a22200853aa2200903b32200953bc2200200422300200442301c50602300300dd2300600e623001532b2300503502300803a02300203a22300953ab2300203ad2300f53bc2300200422400200442401d50612400400dd2400600e524003532b2400803532400803a02400203a22401a53bc2400200422500200442501f50632500c00dd2500600e425005532e2500803562500803a02500203a22501a53bc2500200412600300442602050642600c00dd2600600e42600653312600803592600803a02600203a22601a53bc2600300412700200432702b506e2700200dd2700600e327009533427008035c2700503a02700203a22701b53bd2700400402800200422802c506e2800300de2800600e428009533728008035d2800303a02800203a22801d53bf2800b003f2900300422902d506f2900200de2900600e42900a533a29008035d29003039f2900303a22901e53c02900b00362a00b00412a02e506f2a00300de2a00700e52a00850f42a003033d2a008035d2a003039f2a00203a12a02853c92a00200362b00200382b01950512b00600572b018506f2b00200df2b00700e62b00650f32b00603402b009035c2b004039e2b00203a02b02953c92b00300352c00200372c017504e2c00c005a2c014506e2c00300df2c00800e72c00450f22c00803442c008035c2c003039d2c00303a02c02a53ca2c00200352d00200372d016504d2d00400572d004005b2d013506e2d00200de2d00250e02d00900e92d00250f02d00903472d008035c2d00303952d00a039f2d02b53ca2d00300352e00200372e015504c2e00300592e003005c2e011506d2e00200dd2e00450e12e01703472e003534a2e008035b2e00403952e00203972e01753ae2e00603b42e01653ca2e00200342f00200362f015504b2f002005b2f002005d2f00f506c2f00300dc2f00650e22f01503472f006534d2f008035b2f00303942f00203962f01653ac2f00a03b62f01353c92f003003430003003730013504a30002005c30002005e3000e506c3000200db3000850e33001303463000a535030008035b3000303943000203963001453aa3000403b43000403b83001053c830003003531003003831011504931003005c31003005f3100c506b3100300da3100a50e43101103463100a53533100b03943100203963101353a93100303b63100303b93100e53c731003003632003003932010504932002005d32002005f3200c506b3200200da3200c50e63200d03453200b53563200803933200203953201353a83200303b73200303ba3200d53c732002003733003003a3300f504933002005d33002005f3300c506b3300200d93300d50e93300703453300a53593300403933300303963301253a83300203b83300203ba3300c53c633003003834003003b3400d504834002005e3400200603400b506b3400200d83400d53443400b535c3400103943400303973401053a73400203b93400203bb3400b53c634002003935003003c3500c504835002005e3500200603500b506b3500200d73500d53443500a53953500303983500f53a73500203b93500203bb3500b53c635002003a36003003d3600b504836002005e3600200603600b506b3600200d63600d53433600b53963600303993600d53a63600203ba3600203bc3600a53c636002003b37002003d3700b504837002005e3700200603700b506b3700200d53700d53433700a539737003039a3700c53a63700203ba3700203bc3700b53c737002003b38002003d3800b504838002005e3800200603800b506b3800300d53800c53423800b539838003039b3800b53a63800203ba3800203bc3800b53c738002003b39002003d3900b504839002005e3900200603900c506c3900300d43900d53423900a539939002039b3900b53a63900203ba3900203bc3900b53c739002003b3a002003d3a00c50493a002005d3a002005f3a00e506d3a00300d33a00d53413a00b53993a002039b3a00b53a63a00203ba3a00203bc3a00b53c73a003003b3b002003d3b00c50493b002005d3b002005f3b010506f3b00300d23b00d53413b00a539a3b001039b3b00b53a63b00203ba3b00203bc3b00c53c83b003003a3c003003d3c00c50493c003005c3c003005f3c01150703c00300d13c00d53403c00b539a3c002039c3c00b53a73c00203b93c00203bb3c00e53c93c004003a3d002003c3d00e504a3d002005c3d002005e3d01350713d00300d03d00d53403d00a539a3d002039c3d00b53a73d00203b93d00203bb3d01053cb3d00300393e003003c3e00f504b3e002005b3e002005d3e01550723e00200d03e00c533f3e00b53993e003039c3e00c53a83e00203b83e00203ba3e01253cc3e00300393f002003b3f011504c3f00300593f003005c3f01550713f00200913f00100cf3f00d533f3f00a53993f002039b3f00d53a83f00303b73f00303ba3f01353cd3f002003840002003a40013504d40004005740004005b4001650714000200874000100904000500ce4000d533e4000b539840003039b4000e53a94000303b64000303b94001353cc40002003741003003a41014504e4100c005a41017507141002008441005008f4100300924100150934100200cd4100d533e4100a539741003039a4101053aa4100403b44100403b84101453cc41002003742002003942018505142006005742019507042002008442002008642001508742004008e4200300914200250934200200cc4200d533d4200b53964200303994201353ac4200a03b64201653cc4200200364300300394302e50674300b00844300200864300350894300700904300450944300200cb4300d533d4300a53964300203984301653ae4300603b44301753cb4300200374400200394402d506644003008444002008644004508a44002008c4400850944400200cb4400c533c4400b53954400303984402b53c34400a003745003003a4502c50664500200844500200864500e50944500200ca4500d533c4500a53964500203984502a53c245003003846002003a4602b50654600200844600200864600f50954600800c94600d533b4600b53964600303994602953c24600200384700c00444702050644700300844700100854701250974700600c84700d533b4700a53974700203994702853c14700200394800c00454801f506448002008348002008548017509c4800200c74800d533a4800b53974800b03a24801e53c04800300434900400474901d506449002007e49006008449017509b4900300c64900d533a4900a53984900b03a34901d53c04900200454a00300484a01c50644a002007e4a00200804a00c508c4a00400904a00b509b4a00200c64a00c53394a00b53a14a00403a54a01b53c04a00200464b00200484b01c50644b002007d4b002007f4b00b508a4b00800924b008509a4b00200c44b00500c94b00953394b00a53a34b00303a64b01a53c04b00200464c00200484c01c50644c002007d4c00300804c00950894c00300904c00300934c00650994c00300c34c00700ca4c00753384c00b53a44c00203a64c01a53c04c00200464d00200484d01c50644d002007e4d00200804d00950894d00200914d00200934d00650994d00200c24d00200c94d00200cb4d00553384d00a53a44d00203a64d01a53c04d00200464e00200484e00b50534e007005a4e00a50644e002007f4e00200814e00750884e00200924e00200944e00550994e00200c14e00200ca4e00200cc4e00353374e00b53a44e00203a64e00f53b54e00203b74e00953c04e00200464f00200484f00a50524f00a005c4f00850644f002007f4f00300824f00650884f00200924f00200944f006509a4f00200c04f00200cb4f00200cd4f00153374f00a53a44f00203a64f00a53b04f00803b84f00853c04f002004750002004950008505150003005a50003005d50007506450002008050002008250006508850002009250002009450006509a5000200c05000200cb5000203365000b53a55000103a65000953af5000303b65000403ba5000653c050002004751002004951007505051003005b51004005f51003506251004008151001008251006508851002009251002009451006509a5100300c05100200cb5100203365100a53a55100203a75100753ae5100303b85100303bb5100353be51004004752002004952006504f52003005d52003006052001506152003008152002008352006508952002009152002009352008509b5200300c05200200cb5200203355200b53a55200203a75200653ad5200303b952007004753002004953005504e53003005e53005008053003008353006508953003009053003009353009509c5300300c05300200cb5300203355300a53a55300203a75300553ac5300303bb53004004754004004b54002504d54003006054001008054002008254008508a5400800925400b509d5400200c15400200ca5400203345400b53a55400403a95400253ab5400303bc54001004a55005007f5500200815500b508c5500400905500c509c5500200c25500200c95500203345500a53a855005004d56001007e5600300815601750985600600c35600703335600b53ab56001007e5700200805701750975700200c45700503335700a507f5800600855801250975800103325800b507f5900800875900f50965900203325900a50865a00200885a00e50965a00203315a00b50865b00200885b00850905b00200925b00450965b00203315b00a50865c00200885c005508d5c00600935c00350965c00203305c00b50875d00200895d003508c5d00300915d00400955d00150965d00203325d00850875e00200895e001508a5e00400935e00503345e00650875f00500945f00103365f003508a600010338600015]=],[1]=[=[0e91500702fd1500100e61600d02fd16001032f16001005a1700100e41701002fc17002032f1700400591800500e31801102fc18003032e18008004719001005819003005b19002505d1900400e21901102f61900e032e1900b00451a00500571a003005a1a005505f1a00200e11a01202f71a00c032e1a00303341a00800441b00300471b00150481b00300571b00200591b006505f1b00200e01b00900f01b00202f91b008032e1b00303371b00803b61b00100421c00400461c00350491c00400561c00300591c006505f1c00200df1c00802fa1c006032d1c004033a1c00803b51c00500421d00200441d007504b1d00300551d00300581d007505f1d00200df1d00702fa1d006032d1d003033d1d00803a51d00103b41d00303b71d00253b91d00400421e00200441e008504c1e00b00571e00950601e00200de1e00702f91e008032d1e00303401e00803a31e00403b41e00203b61e00553bb1e00200421f00200441f00a504e1f00800561f00a50601f00200de1f00602f91f00302fe1f003032c1f00403431f00903a21f00703b31f00203b51f00653bb1f00200422000200442001c50602000200de2000602f820003030020002032c2000303472000803a02000403a42000353a72000303b22000303b52000653bb2000200422100200442101c50602100200dd2100602f821001030121001032c21003034a2100803a02100203a22100653a82100403b12100303b42100853bc2100100422200200442201c50602200200dd22006032c22003034d2200803a02200203a22200853aa2200903b32200953bc2200200422300200442301c50602300300dd2300600e623001532b2300503502300803a02300203a22300953ab2300203ad2300f53bc2300200422400200442401d50612400400dd2400600e524003532b2400803532400803a02400203a22401a53bc2400200422500200442501f50632500c00dd2500600e425005532e2500803562500803a02500203a22501a53bc2500200412600300442602050642600c00dd2600600e42600653312600803592600803a02600203a22601a53bc2600300412700200432702b506e2700200dd2700600e327009533427008035c2700503a02700203a22701b53bd2700400402800200422802c506e2800300de2800600e428009533728008035d2800303a02800203a22801d53bf2800b003f2900300422902d506f2900200de2900600e42900a533a29008035d29003039f2900303a22901e53c02900b00362a00b00412a02e506f2a00300de2a00700e52a00850f42a003033d2a008035d2a003039f2a00203a12a02853c92a00200362b00200382b01950512b00600572b018506f2b00200df2b00700e62b00650f32b00603402b009035c2b004039e2b00203a02b02953c92b00300352c00200372c017504e2c00c005a2c014506e2c00300df2c00800e72c00450f22c00803442c008035c2c003039d2c00303a02c02a53ca2c00200352d00200372d016504d2d00400572d004005b2d013506e2d00200de2d00250e02d00900e92d00250f02d00903472d008035c2d00303952d00a039f2d02b53ca2d00300352e00200372e015504c2e00300592e003005c2e011506d2e00200dd2e00450e12e01703472e003534a2e008035b2e00403952e00203972e01753ae2e00603b42e01653ca2e00200342f00200362f015504b2f002005b2f002005d2f00f506c2f00300dc2f00650e22f01503472f006534d2f008035b2f00303942f00203962f01653ac2f00a03b62f01353c92f003003430003003730013504a30002005c30002005e3000e506c3000200db3000850e33001303463000a535030008035b3000303943000203963001453aa3000403b43000403b83001053c830003003531003003831011504931003005c31003005f3100c506b3100300da3100a50e43101103463100a53533100b03943100203963101353a93100303b63100303b93100e53c731003003632003003932010504932002005d32002005f3200c506b3200200da3200c50e63200d03453200b53563200803933200203953201353a83200303b73200303ba3200d53c732002003733003003a3300f504933002005d33002005f3300c506b3300200d93300d50e93300703453300a53593300403933300303963301253a83300203b83300203ba3300c53c633003003834003003b3400d504834002005e3400200603400b506b3400200d83400d53443400b535c3400103943400303973401053a73400203b93400203bb3400b53c634002003935003003c3500c504835002005e3500200603500b506b3500200d73500d53443500a53953500303983500f53a73500203b93500203bb3500b53c635002003a36003003d3600b504836002005e3600200603600b506b3600200d63600d53433600b53963600303993600d53a63600203ba3600203bc3600a53c636002003b37002003d3700b504837002005e3700200603700b506b3700200d53700d53433700a539737003039a3700c53a63700203ba3700203bc3700b53c737002003b38002003d3800b504838002005e3800200603800b506b3800300d53800c53423800b539838003039b3800b53a63800203ba3800203bc3800b53c738002003b39002003d3900b504839002005e3900200603900c506c3900300d43900d53423900a539939002039b3900b53a63900203ba3900203bc3900b53c739002003b3a002003d3a00c50493a002005d3a002005f3a00e506d3a00300d33a00d53413a00b53993a002039b3a00b53a63a00203ba3a00203bc3a00b53c73a003003b3b002003d3b00c50493b002005d3b002005f3b010506f3b00300d23b00d53413b00a539a3b001039b3b00b53a63b00203ba3b00203bc3b00c53c83b003003a3c003003d3c00c50493c003005c3c003005f3c01150703c00300d13c00d53403c00b539a3c002039c3c00b53a73c00203b93c00203bb3c00e53c93c004003a3d002003c3d00e504a3d002005c3d002005e3d01350713d00300d03d00d53403d00a539a3d002039c3d00b53a73d00203b93d00203bb3d01053cb3d00300393e003003c3e00f504b3e002005b3e002005d3e01550723e00200d03e00c533f3e00b53993e003039c3e00c53a83e00203b83e00203ba3e01253cc3e00300393f002003b3f011504c3f00300593f003005c3f01550713f00200913f00100cf3f00d533f3f00a53993f002039b3f00d53a83f00303b73f00303ba3f01353cd3f002003840002003a40013504d40004005740004005b4001650714000200874000100904000500ce4000d533e4000b539840003039b4000e53a94000303b64000303b94001353cc40002003741003003a41014504e4100c005a41017507141002008441005008f4100300924100150934100200cd4100d533e4100a539741003039a4101053aa4100403b44100403b84101453cc41002003742002003942018505142006005742019507042002008442002008642001508742004008e4200300914200250934200200cc4200d533d4200b53964200303994201353ac4200a03b64201653cc4200200364300300394302e50674300b00844300200864300350894300700904300450944300200cb4300d533d4300a53964300203984301653ae4300603b44301753cb4300200374400200394402d506644003008444002008644004508a44002008c4400850944400200cb4400c533c4400b53954400303984402b53c34400a003745003003a4502c50664500200844500200864500e50944500200ca4500d533c4500a53964500203984502a53c245003003846002003a4602b50654600200844600200864600f50954600800c94600d533b4600b53964600303994602953c24600200384700c00444702050644700300844700100854701250974700600c84700d533b4700a53974700203994702853c14700200394800c00454801f506448002008348002008548017509c4800200c74800d533a4800b53974800b03a24801e53c04800300434900400474901d506449002007e49006008449017509b4900300c64900d533a4900a53984900b03a34901d53c04900200454a00300484a01c50644a002007e4a00200804a00c508c4a00400904a00b509b4a00200c64a00c53394a00b53a14a00403a54a01b53c04a00200464b00200484b01c50644b002007d4b002007f4b00b508a4b00800924b008509a4b00200c44b00500c94b00953394b00a53a34b00303a64b01a53c04b00200464c00200484c01c50644c002007d4c00300804c00950894c00300904c00300934c00650994c00300c34c00700ca4c00753384c00b53a44c00203a64c01a53c04c00200464d00200484d01c50644d002007e4d00200804d00950894d00200914d00200934d00650994d00200c24d00200c94d00200cb4d00553384d00a53a44d00203a64d01a53c04d00200464e00200484e00b50534e007005a4e00a50644e002007f4e00200814e00750884e00200924e00200944e00550994e00200c14e00200ca4e00200cc4e00353374e00b53a44e00203a64e00f53b54e00203b74e00953c04e00200464f00200484f00a50524f00a005c4f00850644f002007f4f00300824f00650884f00200924f00200944f006509a4f00200c04f00200cb4f00200cd4f00153374f00a53a44f00203a64f00a53b04f00803b84f00853c04f002004750002004950008505150003005a50003005d50007506450002008050002008250006508850002009250002009450006509a5000200c05000200cb5000203365000b53a55000103a65000953af5000303b65000403ba5000653c050002004751002004951007505051003005b51004005f51003506251004008151001008251006508851002009251002009451006509a5100300c05100200cb5100203365100a53a55100203a75100753ae5100303b85100303bb5100353be51004004752002004952006504f52003005d52003006052001506152003008152002008352006508952002009152002009352008509b5200300c05200200cb5200203355200b53a55200203a75200653ad5200303b952007004753002004953005504e53003005e53005008053003008353006508953003009053003009353009509c5300300c05300200cb5300203355300a53a55300203a75300553ac5300303bb53004004754004004b54002504d54003006054001008054002008254008508a5400800925400b509d5400200c15400200ca5400203345400b53a55400403a95400253ab5400303bc54001004a55005007f5500200815500b508c5500400905500c509c5500200c25500200c95500203345500a53a855005004d56001007e5600300815601750985600600c35600703335600b53ab56001007e5700200805701750975700200c45700503335700a507f5800600855801250975800103325800b507f5900800875900f50965900203325900a50865a00200885a00e50965a00203315a00b50865b00200885b00850905b00200925b00450965b00203315b00a50865c00200885c005508d5c00600935c00350965c00203305c00b50875d00200895d003508c5d00300915d00400955d00150965d00203325d00850875e00200895e001508a5e00400935e00503345e00650875f00500945f00103365f003508a600010338600015]=]},
    mothers={[0]=[=[0fb0f00501020f00502f90f00503000f00500fa1000e02f81000e00f91100300ff1100401061100302f71100302fd1100403041100300f81200300ff1200301071200302f61200302fd1200303051200300f81300200ff1300201081300202f61300202fd1300203061300200f81400200ff1400201081400202f61400202fd1400203061400200f81500200ff1500201081500202f61500202fd1500203061500200f71600400ff1600301071600402f51600402fd1600303051600400f61700600ff1700401061700602f41700602fd1700403041700600f51800200fa1800e010b1800202f31800202f81800e03091800200f51900200fb19005010019002510219005010b1900202f31900202f91900502fe1900253001900503091900200f51a00200fe1a00201001a00251021a005010b1a00202f31a00202fc1a00202fe1a00253001a00503091a00200f51b00200fe1b00a010b1b00202f31b00202fc1b00a03091b00200581c00900f61c00300fc1c00701061c00602f41c00302fa1c00703041c00603a01c00900551d00f00f71d00701001d00301071d00402f51d00702fe1d00303051d004039d1d00f00521e01500f81e00501011e00201081e00202f61e00502ff1e00203061e002039a1e01500511f00700611f00700f81f00201011f00201081f00202f61f00202ff1f00203061f00203991f00703a91f007004f2000600642000600f82000201012000201082000202f62000202ff2000203062000203972000603ac20006004e2100500582100800662100500f82100301002100301072100302f62100302fe2100303052100303962100503a02100803ae21005004d2200400552200e00682200400f92200300ff2200401062200302f72200302fd22004030422003039522004039d2200e03b022004004c2300400542300400602300400692300400fa2300e02f82300e039423004039c2300403a82300403b123004004c24003005224004006224004006a2400300fb2400501022400502f924005030024005039424003039a2400403aa2400403b224003004b25003005125003006425001006b2500300b02500600c425006033625006034a2500603932500303992500303ac2500103b325003004b26003005126002005b26005006b2600300ae2600a00c22600a03342600a03482600a03932600303992600203a32600503b326003004a27003005027002005927008006c2700300ac2700300af2700750b62700300c12700300c42700750cb27003033227003033c2700303472700303512700303922700303982700203a12700803b427003004a28003004f28002005828003006028001006c2800300ab2800300ae2800950b72800400bf2800400c32800950cc28003033128003033d2800403452800403522800303922800303972800203a02800303a82800103b428003004929004004f29002005729002006c2900400aa2900300ad2900c50b92900300be2900300c12900c50cd29003033029003033f29003034429003035329003039129004039729002039f2900203b42900400492a003004e2a00200572a002006d2a00300a92a00300ac2a00e50ba2a00200be2a00200c02a00e50ce2a003032f2a00303402a00203442a00203542a00303912a00303962a002039f2a00203b52a00300492b003004e2b00200562b002006d2b00300a92b00200ab2b01050bb2b00100be2b00100bf2b01050cf2b002032f2b00203412b00103442b00103552b00203912b00303962b002039e2b00203b52b00300492c003004e2c00200562c002006d2c00300a82c00200aa2c01150bb2c00400bf2c01150d02c002032e2c00203412c00403562c00203912c00303962c002039e2c00203b52c00300492d003004e2d00200562d00200632d002006d2d00300a82d00200aa2d01150bb2d00400bf2d01150d02d002032e2d00203412d00403562d00203912d00303962d002039e2d00203ab2d00203b52d00300492e003004e2e00200562e00200632e002006d2e00300a82e00200aa2e01150bb2e00400bf2e01150d02e002032e2e00203412e00403562e00203912e00303962e002039e2e00203ab2e00203b52e00300492f003004e2f00200572f00200622f002006d2f00300a82f00200aa2f01250bc2f00200be2f01250d02f002032e2f00203422f00203562f00203912f00303962f002039f2f00203aa2f00203b52f003004930004004e30002005730002006230002006830001006c3000400a83000200aa3002650d030002032e30002035630002039130004039630002039f3000203aa3000203b03000103b430004004a31003004f31002005831003006031003006731002006c3100300a83100200aa3102650d031002032e3100203563100203923100303973100203a03100303a83100303af3100203b431003004a32003004f32002005932009006732002006c3200300a83200200aa3202650d032002032e3200203563200203923200303973200203a13200903af3200203b432003004b33003005033002005b33005006633002006b3300300a83300200aa3302650d033002032e3300203563300203933300303983300203a33300503ae3300203b333003004b34003005134002006534002006b3400300a93400200ab3402450cf34002032f3400203553400203933400303993400203ad3400203b334003004c35003005135003006435003006a3500300a93500300ac3502250ce35003032f3500303543500303943500303993500303ac3500303b235003004c3600400523600400623600400693600400aa3600300ad3602050cd36003033036003035336003039436004039a3600403aa3600403b136004004d3700400543700400603700400683700400ab3700200ad3702050cd37002033137002035337002039537004039c3700403a83700403b037004004e3800500553800e00663800500ac3800200ae3801e50cc38002033238002035238002039638005039d3800e03ae38005004f3900600583900800643900600ac3900300af3901c50cb3900303323900303513900303973900603a03900803ac3900600513a00700613a00700ad3a00300b03a01a50ca3a00303333a00303503a00303993a00703a93a00700523b01500ae3b00300b13b01850c93b00303343b003034f3b003039a3b01500553c00f006e3c00100b03c00200b23c01650c83c00203363c002034e3c00203923c001039d3c00f00583d009006c3d00300b13d00100b23d01650c83d00103373d001034e3d00103923d00303a03d009005b3e003006b3e00400b13e00400b53e01050c53e00403373e004034b3e00403923e00403a33e003005b3f00300693f00500b33f00300b63f00e50c43f00303393f003034a3f00303933f00503a33f003005b40003006740004006b40001506c4000200b44000300b74000c50c340003033a4000303494000303934000203954000153964000403a340003005b41003006641003006941003506c4100200b54100300b84100a50c241003033b4100303484100303934100203954100353984100303a341003005b42003006442004006842004506c4200200b74200200b94200850c142002033d4200203474200203934200203954200453994200403a342003005b43003006343003006643006506c4300200b84300100b94300850c143001033e43001034743001039343002039543006539b4300303a343003005b44003006144004006544006506b4400200b84400300bb4400450bf44003033e44003034544003039444002039644006539c4400403a344003004d45001005b45003005f45004006345008506b4500200ba4500200bc4500250be45002034045002034445002039445002039645008539e4500403a34500303b345001004d46002005b4600600614600a506b4600200bb4600100bc4600250be4600103414600103444600103944600203964600a53a04600603b246002004d47003005b4700600614700a506b4700200bb4700403414700403944700203964700a53a04700603b147003004d48004005b48003006048004006448007506b4800200bb48004034148004039448002039648007539d4800403a34800303b048004004d49006005b49003006449004006849002506a4900200bc4900203424900203954900203974900253994900403a34900303ae49006004d4a00200514a003005b4a00300674a00500bc4a00203424a00203954a00503a34a00303ad4a00303b24a002004d4b00200524b003005b4b003006b4b00100bd4b00103434b00103954b00103a34b00303ac4b00303b24b002004e4c00100534c003005b4c00303a34c00303ab4c00303b24c001004e4d00200544d003005b4d00303a34d00303aa4d00303b14d002004e4e00200554e003005b4e00303a34e00303a94e00303b14e002004e4f00200564f004005b4f00303a34f00303a74f00403b14f002004e5000200585000603a35000603b150002004e5100200595100503a35100503b151002004e5201003a352010004e53001005b5300303a35300303b253001005b5400303a354003005b5500303a355003005b5600303a356003005b5700303a357003005b5800303a358003005b5900303a359003005b5a00303a35a0030]=],[1]=[=[0fd0e00502fb0e00500fc0f00702fa0f00700fb1000301011000702f91000302ff1000700fa1100301021100702f81100303001100700fa1200201011200301071200302f81200202ff1200303051200300f81300401001300301081300302f61300402fe1300303061300300f71400501001400201091400202f51400502fe1400203071400200f61500300fa1500301001500201091500202f41500302f81500302fe1500203071500200f51600300fb1600301001600201091600202f31600302f91600302fe1600203071600200f51700200fc1700701081700302f31700202fa1700703061700300f51800200fd1800701071800502f31800202fb1800703051800500f51900200fe19002010019002510219007010a1900302f31900202fc1900202fe1900253001900703081900300f51a00300fd1a00301001a00251021a006010b1a00202f31a00302fb1a00302fe1a00253001a00603091a00200f61b00300fc1b009010b1b00202f41b00302fa1b00903091b00200581c00900f71c00700ff1c007010b1c00202f51c00702fd1c00703091c00203a01c00900551d00f00f71d00601001d00201041d003010a1d00302f51d00602fe1d00203021d00303081d003039d1d00f00521e01500f71e00201001e00201051e00301091e00302f51e00202fe1e00203031e00303071e003039a1e01500511f00700611f00700f71f00201001f00201061f00502f51f00202fe1f00203041f00503991f00703a91f007004f2000600642000600f72000300ff2000301062000402f52000302fd2000303042000403972000603ac20006004e2100500582100800662100500f82100300fe2100301062100202f62100302fc2100303042100203962100503a02100803ae21005004d2200400552200e00682200400f92200701052200302f722007030322003039522004039d2200e03b022004004c2300400542300400602300400692300400fa2300701042300302f823007030223003039423004039c2300403a82300403b123004004c24003005224004006224004006a2400300ff2400702fd24007039424003039a2400403aa2400403b224003004b25003005125003006425001006b2500300b02500600c42500601002500502fe25005033625006034a2500603932500303992500303ac2500103b325003004b26003005126002005b26005006b2600300ae2600a00c22600a03342600a03482600a03932600303992600203a32600503b326003004a27003005027002005927008006c2700300ac2700300b62700300c12700300cb27003033227003033527007533c27003034727003034a2700753512700303922700303982700203a12700803b427003004a28003004f28002005828003006028001006c2800300ab2800300b72800400bf2800400cc28003033128003033428009533d2800403452800403492800953522800303922800303972800203a02800303a82800103b428003004929004004f29002005729002006c2900400aa2900300b92900300be2900300cd2900303302900303332900c533f2900303442900303472900c535329003039129004039729002039f2900203b42900400492a003004e2a00200572a002006d2a00300a92a00300ba2a00200be2a00200ce2a003032f2a00303322a00e53402a00203442a00203462a00e53542a00303912a00303962a002039f2a00203b52a00300492b003004e2b00200562b002006d2b00300a92b00200bb2b00100be2b00100cf2b002032f2b00203312b01053412b00103442b00103452b01053552b00203912b00303962b002039e2b00203b52b00300492c003004e2c00200562c002006d2c00300a82c00200bb2c00400d02c002032e2c00203302c01153412c00403452c01153562c00203912c00303962c002039e2c00203b52c00300492d003004e2d00200562d00200632d002006d2d00300a82d00200bb2d00400d02d002032e2d00203302d01153412d00403452d01153562d00203912d00303962d002039e2d00203ab2d00203b52d00300492e003004e2e00200562e00200632e002006d2e00300a82e00200bb2e00400d02e002032e2e00203302e01153412e00403452e01153562e00203912e00303962e002039e2e00203ab2e00203b52e00300492f003004e2f00200572f00200622f002006d2f00300a82f00200bc2f00200d02f002032e2f00203302f01253422f00203442f01253562f00203912f00303962f002039f2f00203aa2f00203b52f003004930004004e30002005730002006230002006830001006c3000400a83000200d030002032e30002033030026535630002039130004039630002039f3000203aa3000203b03000103b430004004a31003004f31002005831003006031003006731002006c3100300a83100200d031002032e3100203303102653563100203923100303973100203a03100303a83100303af3100203b431003004a32003004f32002005932009006732002006c3200300a83200200d032002032e3200203303202653563200203923200303973200203a13200903af3200203b432003004b33003005033002005b33005006633002006b3300300a83300200d033002032e3300203303302653563300203933300303983300203a33300503ae3300203b333003004b34003005134002006534002006b3400300a93400200cf34002032f3400203313402453553400203933400303993400203ad3400203b334003004c35003005135003006435003006a3500300a93500300ce35003032f3500303323502253543500303943500303993500303ac3500303b235003004c3600400523600400623600400693600400aa3600300cd36003033036003033336020535336003039436004039a3600403aa3600403b136004004d3700400543700400603700400683700400ab3700200cd37002033137002033337020535337002039537004039c3700403a83700403b037004004e3800500553800e00663800500ac3800200cc3800203323800203343801e535238002039638005039d3800e03ae38005004f3900600583900800643900600ac3900300cb3900303323900303353901c53513900303973900603a03900803ac3900600513a00700613a00700ad3a00300ca3a00303333a00303363a01a53503a00303993a00703a93a00700523b01500ae3b00300c93b00303343b00303373b018534f3b003039a3b01500553c00f006e3c00100b03c00200c83c00203363c00203383c016534e3c00203923c001039d3c00f00583d009006c3d00300b13d00100c83d00103373d00103383d016534e3d00103923d00303a03d009005b3e003006b3e00400b13e00400c53e00403373e004033b3e010534b3e00403923e00403a33e003005b3f00300693f00500b33f00300c43f00303393f003033c3f00e534a3f00303933f00503a33f003005b40003006740004006b40001506c4000200b44000300c340003033a40003033d4000c53494000303934000203954000153964000403a340003005b41003006641003006941003506c4100200b54100300c241003033b41003033e4100a53484100303934100203954100353984100303a341003005b42003006442004006842004506c4200200b74200200c142002033d42002033f4200853474200203934200203954200453994200403a342003005b43003006343003006643006506c4300200b84300100c143001033e43001033f43008534743001039343002039543006539b4300303a343003005b44003006144004006544006506b4400200b84400300bf44003033e44003034144004534544003039444002039644006539c4400403a344003004d45001005b45003005f45004006345008506b4500200ba4500200be45002034045002034245002534445002039445002039645008539e4500403a34500303b345001004d46002005b4600600614600a506b4600200bb4600100be4600103414600103424600253444600103944600203964600a53a04600603b246002004d47003005b4700600614700a506b4700200bb4700403414700403944700203964700a53a04700603b147003004d48004005b48003006048004006448007506b4800200bb48004034148004039448002039648007539d4800403a34800303b048004004d49006005b49003006449004006849002506a4900200bc4900203424900203954900203974900253994900403a34900303ae49006004d4a00200514a003005b4a00300674a00500bc4a00203424a00203954a00503a34a00303ad4a00303b24a002004d4b00200524b003005b4b003006b4b00100bd4b00103434b00103954b00103a34b00303ac4b00303b24b002004e4c00100534c003005b4c00303a34c00303ab4c00303b24c001004e4d00200544d003005b4d00303a34d00303aa4d00303b14d002004e4e00200554e003005b4e00303a34e00303a94e00303b14e002004e4f00200564f004005b4f00303a34f00303a74f00403b14f002004e5000200585000603a35000603b150002004e5100200595100503a35100503b151002004e5201003a352010004e53001005b5300303a35300303b253001005b5400303a354003005b5500303a355003005b5600303a356003005b5700303a357003005b5800303a358003005b5900303a359003005b5a00303a35a0030]=]},
    fatherb={[0]=[=[1050e00201050f002010510002010511002038e11001010512002038d12003010513002038d13003010514002037d14001038c14005039f1400100fe1500f037c15003038c15002038e15001538f15002039e1500300521601500fe1600f037b16005038b16002038d16003539016002039d16005005217015010517002037b17002037e17002038a17003038d17003539017003039d1700203a017002005218002005418011506518002010518002037a18003037e18003038a18002038c18005539118002039c1800303a01800300531900200551900f506419002010519002037919003037f19003038919003038c19005539119003039b1900303a11900300531a00200551a00f50641a00201051a002037a1a003037e1a003038a1a003038d1a00353901a003039c1a00303a01a00300531b00200551b00f50641b00200c51b00700d71b00701051b002037b1b002037e1b002038b1b003038e1b001538f1b003039d1b00203a01b00200531c00200551c00f50641c00200c31c00b00d51c00b01051c002037b1c005038c1c005039d1c00500541d00200561d00d50631d00200c11d00400cc1d00400d31d00400de1d004037c1d003038d1d003039e1d00300541e00200561e00d50631e00200c01e00300ce1e00300d21e00300e01e003037d1e001038e1e001039f1e00100541f00200561f00d50631f00200c01f00200cf1f00200d21f00200e11f00200542000200562000d50632000200bf2000200d02000300e220002037b20005038c20005039d2000500552100200572100b50622100200bf2100200d02100300e221002037a21001037b21005538021001038b21001038c21005539121001039c21001039d2100553a22100100552200f00bf2200200d02200300e222002031322002037a22001037b22005538022001038b22001038c22005539122001039c22001039d2200553a22200100552300f00bf2300200d02300300e223002031323002037a23001037b23005538023001038b23001038c23005539123001039c23001039d2300553a22300100c02400200cf2400200d22400200e124002031324002037a24001037b24005538024001038b24001038c24005539124001039c24001039d2400553a22400100562500d00c02500300ce2500300d22500300e025003031325002037a25001037b25005538025001038b25001038c25005539125001039c25001039d2500553a22500100562600d00c12600400cc2600400d32600400de26004031326002037a26001037b26005538026001038b26001038c26005539126001039c26001039d2600553a22600100562700d00c32700b00d52700b031327002037a27001037b27005538027001038b27001038c27005539127001039c27001039d2700553a22700100562800200612800200ba2802f031328002037a28001037b28005538028001038b28001038c28005539128001039c28001039d2800553a22800100552900300612900300b929031030c2900f037a29001037b29005538029001038b29001038c29005539129001039c29001039d2900553a22900100552a00300612a00300b92a00200bb2a01550d02a00400d42a01450e82a002030c2a00f037a2a001037b2a00553802a001038b2a001038c2a00553912a001039c2a001039d2a00553a22a00100552b00300612b00300b92b00200bb2b01550d02b00400d42b01450e82b00203132b002037a2b001037b2b00553802b001038b2b001038c2b00553912b001039c2b001039d2b00553a22b00100552c00300612c00300b92c00200bb2c01550d02c00400d42c01450e82c00203132c002037a2c001037b2c00553802c001038b2c001038c2c00553912c001039c2c001039d2c00553a22c00100552d003005f2d00500b92d00200bb2d01550d02d00400d42d01450e82d00203132d002037a2d001037b2d00553802d001038b2d001038c2d00553912d001039c2d001039d2d00553a22d00100552e002005d2e00300622e00200b92e00200bb2e01550d02e00400d42e01450e82e00203132e002037a2e001037b2e00553802e001038b2e001038c2e00553912e001039c2e001039d2e00553a22e00100542f003005b2f00300622f00300b92f00200bb2f01550d02f00400d42f01450e82f00203132f002037a2f001037b2f00553802f001038b2f001038c2f00553912f001039c2f001039d2f00553a22f00100543000300593000300623000300b93003103133000203733003700543100600623100300ba3102f03723103900543200400623200300bc3200200d03200400e53200203713200303a93200300543300300623300300bc3300200d03300400e53300203703300303aa3300300543400200633400200bc3400200d03400400e53400203703400203ab3400200533500300633500300bc3500200d03500400e53500203703500203ab3500200533600300633600300bc3600200d03600400e53600203703600203ab3600200533700300633700300bc3700200d03700400e53700203703700203ab3700200533800300623800400bc3800200d03800400e53800203703800203ab38002005339003005f3900700bc3900200d03900400e53900203703900203ab3900200533a002005d3a00300643a00200bc3a00200d03a00400e53a00203703a00203ab3a00200523b003005b3b00300643b00300bc3b00200d03b00400e53b00203703b00203ab3b00200523c00300593c00300643c00300bc3c00200d03c00400e53c00203703c00203ab3c00200523d00300563d00400643d00300bc3d00200d03d00400e53d00203703d00203ab3d00200523e00500643e00300bc3e00200d03e00400e53e00203703e00203ab3e00200523f00300643f00300bc3f00200d03f00400e53f00203703f00203ab3f00200524000200654000200bc4000200d04000400e54000203704000203ab4000200514100300654100300bc4100200d04100400e54100203704100203ab4100200514200300654200300bc4200200d04200400e542002036c4200603ab4200600514300300654300300bc4300200d04300400e543002036b4300803aa4300800514400300624400600bc4400200d04400400e544002036a4400a03a94400a00514500300604500300654500300bc4500200d04500400e54500203694500403724503903b045004005146002005d4600400664600200bc4600200d04600400e54600203684600403734603703b146004005047003005b4700300664700300bc4700200d04700400e54700203684700303b24700300504800300584800400664800300bc4800200d04800400e54800203684800503784800303864800303944800303a24800303b04800500504900300564900300664900300bc4900200d04900400e54900203684900503784900303864900303944900303a24900303b04900500504a00700664a00300bc4a00200d04a00400e54a00203684a00603774a00503854a00503934a00503a14a00503af4a00600504b00400664b00300bc4b00200d04b00400e54b00203684b003036c4b00203774b002037a4b00203854b00203884b00203934b00203964b00203a14b00203a44b00203af4b00203b24b00300504c00200674c00200bc4c00200d04c00400e54c00203684c003036d4c00303754c003037b4c00303834c00303894c00303914c00303974c003039f4c00303a54c00303ad4c00303b24c003004f4d00300674d00300bc4d00200d04d00400e54d00203684d003036e4d009037c4d009038a4d00903984d00903a64d00903b24d003004f4e00300674e00300bc4e00200d04e00400e54e00203684e00303704e005037e4e005038c4e005039a4e00503a84e00503b24e003004f4f00300674f00300bd4f02903684f00303b24f00300505000300665000300be5002703685000303b25000300515100300655100303685100303b25100300525200300645200303685200303b25200300535300300635300303685300303b25300300545400300625400303685400303b25400300565500300605500303685500303b255003005756003005f5600303685600303b256003005857003005e5700303685700303b257003005958003005d5800303685800403b158004005a5900503695900403b059004005b5a003036a5a049005c5b001036b5b047036c5c04503615e05b03615f05b03616005b0]=],[1]=[=[1050e00201050f002010510002010511002037d11001039f11001010512002037c12003039e12003010513002037c13003039e13003010514002037b14005038e14001039d1400500fe1500f037b15002037d15001537e15002038d15003039d15002039f1500153a01500200521601500fe1600f037a16002037c16003537f16002038c16005039c16002039e1600353a116002005217015010517002037917003037c17003537f17003038c17002038f17002039b17003039e1700353a117003005218002005418011506518002010518002037918002037b18005538018002038b18003038f18003039b18002039d1800553a21800200531900200551900f506419002010519002037819003037b19005538019003038a19003039019003039a19003039d1900553a21900300531a00200551a00f50641a00201051a00203791a003037c1a003537f1a003038b1a003038f1a003039b1a003039e1a00353a11a00300531b00200551b00f50641b00200c51b00700d71b00701051b002037a1b003037d1b001537e1b003038c1b002038f1b002039c1b003039f1b00153a01b00300531c00200551c00f50641c00200c31c00b00d51c00b01051c002037b1c005038c1c005039d1c00500541d00200561d00d50631d00200c11d00400cc1d00400d31d00400de1d004037c1d003038d1d003039e1d00300541e00200561e00d50631e00200c01e00300ce1e00300d21e00300e01e003037d1e001038e1e001039f1e00100541f00200561f00d50631f00200c01f00200cf1f00200d21f00200e11f00200542000200562000d50632000200bf2000200d02000300e220002037b20005038c20005039d2000500552100200572100b50622100200bf2100200d02100300e221002037a21001037b21005538021001038b21001038c21005539121001039c21001039d2100553a22100100552200f00bf2200200d02200300e222002037a22001037b22005538022001038b22001038c22005539122001039c22001039d2200553a22200100552300f00bf2300200d02300300e223002037a23001037b23005538023001038b23001038c23005539123001039c23001039d2300553a22300100c02400200cf2400200d22400200e124002037a24001037b24005538024001038b24001038c24005539124001039c24001039d2400553a22400100562500d00c02500300ce2500300d22500300e025003037a25001037b25005538025001038b25001038c25005539125001039c25001039d2500553a22500100562600d00c12600400cc2600400d32600400de26004037a26001037b26005538026001038b26001038c26005539126001039c26001039d2600553a22600100562700d00c32700b00d52700b037a27001037b27005538027001038b27001038c27005539127001039c27001039d2700553a22700100562800200612800200ba2802f037a28001037b28005538028001038b28001038c28005539128001039c28001039d2800553a22800100552900300612900300b929031037a29001037b29005538029001038b29001038c29005539129001039c29001039d2900553a22900100552a00300612a00300b92a00200bb2a01550d02a00400d42a01450e82a00203132a002037a2a001037b2a00553802a001038b2a001038c2a00553912a001039c2a001039d2a00553a22a00100552b00300612b00300b92b00200bb2b01550d02b00400d42b01450e82b00203132b002037a2b001037b2b00553802b001038b2b001038c2b00553912b001039c2b001039d2b00553a22b00100552c00300612c00300b92c00200bb2c01550d02c00400d42c01450e82c00203132c002037a2c001037b2c00553802c001038b2c001038c2c00553912c001039c2c001039d2c00553a22c00100552d003005f2d00500b92d00200bb2d01550d02d00400d42d01450e82d00203132d002037a2d001037b2d00553802d001038b2d001038c2d00553912d001039c2d001039d2d00553a22d00100552e002005d2e00300622e00200b92e00200bb2e01550d02e00400d42e01450e82e00203132e002037a2e001037b2e00553802e001038b2e001038c2e00553912e001039c2e001039d2e00553a22e00100542f003005b2f00300622f00300b92f00200bb2f01550d02f00400d42f01450e82f00203132f002037a2f001037b2f00553802f001038b2f001038c2f00553912f001039c2f001039d2f00553a22f00100543000300593000300623000300b93003103133000203733003700543100600623100300ba3102f030c3100f03723103900543200400623200300bc3200200d03200400e532002030c3200f03713200303a93200300543300300623300300bc3300200d03300400e53300203133300203703300303aa3300300543400200633400200bc3400200d03400400e53400203133400203703400203ab3400200533500300633500300bc3500200d03500400e53500203133500203703500203ab3500200533600300633600300bc3600200d03600400e53600203133600203703600203ab3600200533700300633700300bc3700200d03700400e53700203133700203703700203ab3700200533800300623800400bc3800200d03800400e53800203133800203703800203ab38002005339003005f3900700bc3900200d03900400e53900203703900203ab3900200533a002005d3a00300643a00200bc3a00200d03a00400e53a00203703a00203ab3a00200523b003005b3b00300643b00300bc3b00200d03b00400e53b00203703b00203ab3b00200523c00300593c00300643c00300bc3c00200d03c00400e53c00203703c00203ab3c00200523d00300563d00400643d00300bc3d00200d03d00400e53d00203703d00203ab3d00200523e00500643e00300bc3e00200d03e00400e53e00203703e00203ab3e00200523f00300643f00300bc3f00200d03f00400e53f00203703f00203ab3f00200524000200654000200bc4000200d04000400e54000203704000203ab4000200514100300654100300bc4100200d04100400e54100203704100203ab4100200514200300654200300bc4200200d04200400e542002036c4200603ab4200600514300300654300300bc4300200d04300400e543002036b4300803aa4300800514400300624400600bc4400200d04400400e544002036a4400a03a94400a00514500300604500300654500300bc4500200d04500400e54500203694500403724503903b045004005146002005d4600400664600200bc4600200d04600400e54600203684600403734603703b146004005047003005b4700300664700300bc4700200d04700400e54700203684700303b24700300504800300584800400664800300bc4800200d04800400e54800203684800503784800303864800303944800303a24800303b04800500504900300564900300664900300bc4900200d04900400e54900203684900503784900303864900303944900303a24900303b04900500504a00700664a00300bc4a00200d04a00400e54a00203684a00603774a00503854a00503934a00503a14a00503af4a00600504b00400664b00300bc4b00200d04b00400e54b00203684b003036c4b00203774b002037a4b00203854b00203884b00203934b00203964b00203a14b00203a44b00203af4b00203b24b00300504c00200674c00200bc4c00200d04c00400e54c00203684c003036d4c00303754c003037b4c00303834c00303894c00303914c00303974c003039f4c00303a54c00303ad4c00303b24c003004f4d00300674d00300bc4d00200d04d00400e54d00203684d003036e4d009037c4d009038a4d00903984d00903a64d00903b24d003004f4e00300674e00300bc4e00200d04e00400e54e00203684e00303704e005037e4e005038c4e005039a4e00503a84e00503b24e003004f4f00300674f00300bd4f02903684f00303b24f00300505000300665000300be5002703685000303b25000300515100300655100303685100303b25100300525200300645200303685200303b25200300535300300635300303685300303b25300300545400300625400303685400303b25400300565500300605500303685500303b255003005756003005f5600303685600303b256003005857003005e5700303685700303b257003005958003005d5800303685800403b158004005a5900503695900403b059004005b5a003036a5a049005c5b001036b5b047036c5c04503615e05b03615f05b03616005b0]=]},
    nerd={[0]=[=[1211100101211200101201300200e51400101201400303311400100e215004011f15004032e1500400df16004011916010032b1600400dc17004011a1700601221700603281700400d918004011b1800301241800303251800400d519005011c1900301231900303211900500511a00700d51a002011d1a00201231a00203211a00200511b00700d51b002011d1b00201201b00101221b00303211b00200511c00700d51c002011d1c00803211c00200511d00700d51d002011c1d00401221d00403211d00200511e00700d51e002011c1e00301241e00203211e00203a91e00700511f00700d51f002011c1f00101251f00103211f00203a91f00700512000700d52000203212000203a920007004a2101500d52100203212100203a921007004a2201500d52200203212200203a922007004a2301500d52300203212300203a923007004a2401500d52400203212400203a924007004a2501500bd2503b03092503b03a225015004a2601500ba2604103062604103a226015004a2701500b82704503042704503a227015003c2803100b72800600f82800603032800603442800603a228015003c2903100b52900500fb2900503012900503472900503a229015003c2a03100b42a00500fc2a00503002a00503482a00503a22a015003c2b03100b42b00300fe2b00303002b003034a2b00303a22b015003c2c03100b32c00300ff2c00302ff2c003034b2c00303942c031003c2d03100b22d00400eb2d00500ff2d00402fe2d00403372d005034b2d00403942d031003c2e03100b22e00300c42e00700ea2e00701002e00302fe2e00303102e00703362e007034c2e00303942e03100352f00e004a2f00700582f00700662f00e00b12f00300c42f00700e92f00300ec2f00350ef2f00301012f00302fd2f00303102f00703352f00303382f003533b2f003034d2f00303942f03100353000e004a3000700583000700663000e00b13000300c43000700e83000300eb3000550f03000301013000302fd30003031030007033430003033730005533c30003034d3000303943003100353100e004a3100700583100700663100e00b13100300c43100700e83100200ea3100750f13100201013100302fd31003031031007033431002033631007533d31002034d3100303943103100353200e004a3200700583200700663200e00b03200300c43200700e83200200ea3200750f13200201023200302fc32003031032007033432002033632007533d32002034e3200303943203100353300e004a3300700583300700663300e00b03300300c43300700e83300200ea3300750f13300201023300302fc33003031033007033433002033633007533d33002034e33003038d3300e03a23300703b03300703be3300e00353400e004a3400700583400700663400e00b03400300be3401300e83400300eb3400550f03400301023400302fc34003030a34013033434003033734005533c34003034e34003038d3400e03a23400703b03400703be3400e00353500e004a3500700583500700663500e00b03500300be3501300e93500300ec3500350ef3500301023500302fc35003030a35013033535003033835003533b35003034e35003038d3500e03a23500703b03500703be3500e00353600e00663600e00b03600300be3601300ea3600701023600302fc36003030a36013033636007034e36003038d3600e03a23600703b03600703be3600e00353700e00663700e00b03700300be3701300eb3700500f53700501023700302fc37003030a37013033737005034137005034e37003038d3700e03a23700703b03700703be3700e00353800e00663800e00b03800300be3801300f43800701023800302fc38003030a38013034038007034e38003038d3800e03a23800703b03800703be3800e00353900e00663900e00b03900300be3901300f33900300f63900350f93900301023900302fc39003030a39013033f39003034239003534539003034e39003038d3900e03a23900703b03900703be3900e00353a00e00663a00e00b03a00300be3a01300f23a00300f53a00550fa3a00301023a00302fc3a003030a3a013033e3a00303413a00553463a003034e3a003038d3a00e03be3a00e00353b00e00663b00e00b03b00300c43b00700f23b00200f43b00750fb3b00201023b00302fc3b00303103b007033e3b00203403b00753473b002034e3b003038d3b00e03be3b00e00353c00e00663c00e00b03c00300c43c00700f23c00200f43c00750fb3c00201023c00302fc3c00303103c007033e3c00203403c00753473c002034e3c003038d3c00e03be3c00e003c3d01500583d01500b13d00300c43d00700f23d00200f43d00750fb3d00201013d00302fd3d00303103d007033e3d00203403d00753473d002034d3d003038d3d00e03be3d00e003c3e01500583e01500b13e00300c43e00700f23e00300f53e00550fa3e00301013e00302fd3e00303103e007033e3e00303413e00553463e003034d3e003038d3e00e03be3e00e003c3f01500583f01500b13f00300c43f00700f33f00300f63f00350f93f00301013f00302fd3f00303103f007033f3f00303423f00353453f003034d3f003038d3f00e03be3f00e003c4001500584001500b24000300c44000700f44000701004000302fe40003031040007034040007034c40003038d4000e03be4000e003c4101500584101500b24100400f54100500ff4100402fe41004034141005034b4100403944101503b041015003c4201500584201500b34200300ff4200302ff42003034b4200303944201503b042015003c4301500584301500b44300300fe43003030043003034a4300303944301503b04301500434402300b44400500fc4400503004400503484400503944401503b04401500434502300b54500500fb4500503014500503474500503944501503b04501500434602300b74600600f84600602dc4600103034600603444600603944601503b04601500434702300b84704502dc4700103044704503944701503b04701500434802300ba4804102db48002030648041039b4802300434902300bd4903b02db4900303094903b039b4902300434a02302da4a004039b4a02302d44b010039b4b02302d54c00e039b4c02302d64d00c039b4d02302d74e00a039b4e02302d84f00802d85000802d85100802d75200402dd5200402d75300302df5300202d75400102e0540010]=],[1]=[=[1211100101211200101201300200e51400101201400303311400100e215004011f15004032e1500400df16004011916010032b1600400dc17004011a1700e03281700400d918004011b1800c03251800400d519005011c1900a03211900500d51a002011d1a00803211a00203a91a00700d51b002011d1b00803211b00203a91b00700d51c002011d1c00803211c00203a91c00700d51d002011c1d00401221d00403211d00203a91d00700511e00700d51e002011c1e00301241e00203211e00203a91e00700511f00700d51f002011c1f00101251f00103211f00203a91f00700512000700d52000203212000203a92000700512100700d52100203212100203a22101500512200700d52200203212200203a22201500512300700d52300203212300203a22301500512400700d52400203212400203a224015004a2501500bd2503b03092503b03a225015004a2601500ba2604103062604103a226015004a2701500b82704503042704503a227015004a2801500b72800600f828006030328006034428006039428031004a2901500b52900500fb29005030129005034729005039429031004a2a01500b42a00500fc2a00503002a00503482a00503942a031004a2b01500b42b00300fe2b00303002b003034a2b00303942b031003c2c03100b32c00300ff2c00302ff2c003034b2c00303942c031003c2d03100b22d00400eb2d00500ff2d00402fe2d00403372d005034b2d00403942d031003c2e03100b22e00300c42e00700ea2e00701002e00302fe2e00303102e00703362e007034c2e00303942e031003c2f03100b12f00300c42f00700e92f00300ec2f00350ef2f00301012f00302fd2f00303102f00703352f00303382f003533b2f003034d2f003038d2f00e03a22f00703b02f00703be2f00e003c3003100b13000300c43000700e83000300eb3000550f03000301013000302fd30003031030007033430003033730005533c30003034d30003038d3000e03a23000703b03000703be3000e003c3103100b13100300c43100700e83100200ea3100750f13100201013100302fd31003031031007033431002033631007533d31002034d31003038d3100e03a23100703b03100703be3100e003c3203100b03200300c43200700e83200200ea3200750f13200201023200302fc32003031032007033432002033632007533d32002034e32003038d3200e03a23200703b03200703be3200e00353300e004a3300700583300700663300e00b03300300c43300700e83300200ea3300750f13300201023300302fc33003031033007033433002033633007533d33002034e33003038d3300e03a23300703b03300703be3300e00353400e004a3400700583400700663400e00b03400300be3401300e83400300eb3400550f03400301023400302fc34003030a34013033434003033734005533c34003034e34003038d3400e03a23400703b03400703be3400e00353500e004a3500700583500700663500e00b03500300be3501300e93500300ec3500350ef3500301023500302fc35003030a35013033535003033835003533b35003034e35003038d3500e03a23500703b03500703be3500e00353600e004a3600700583600700663600e00b03600300be3601300ea3600701023600302fc36003030a36013033636007034e36003038d3600e03be3600e00353700e004a3700700583700700663700e00b03700300be3701300eb3700500f53700501023700302fc37003030a37013033737005034137005034e37003038d3700e03be3700e00353800e004a3800700583800700663800e00b03800300be3801300f43800701023800302fc38003030a38013034038007034e38003038d3800e03be3800e00353900e004a3900700583900700663900e00b03900300be3901300f33900300f63900350f93900301023900302fc39003030a39013033f39003034239003534539003034e39003038d3900e03be3900e00353a00e00663a00e00b03a00300be3a01300f23a00300f53a00550fa3a00301023a00302fc3a003030a3a013033e3a00303413a00553463a003034e3a003038d3a00e03be3a00e00353b00e00663b00e00b03b00300c43b00700f23b00200f43b00750fb3b00201023b00302fc3b00303103b007033e3b00203403b00753473b002034e3b003038d3b00e03be3b00e00353c00e00663c00e00b03c00300c43c00700f23c00200f43c00750fb3c00201023c00302fc3c00303103c007033e3c00203403c00753473c002034e3c003038d3c00e03be3c00e00353d00e00663d00e00b13d00300c43d00700f23d00200f43d00750fb3d00201013d00302fd3d00303103d007033e3d00203403d00753473d002034d3d00303943d01503b03d01500353e00e00663e00e00b13e00300c43e00700f23e00300f53e00550fa3e00301013e00302fd3e00303103e007033e3e00303413e00553463e003034d3e00303943e01503b03e01500353f00e00663f00e00b13f00300c43f00700f33f00300f63f00350f93f00301013f00302fd3f00303103f007033f3f00303423f00353453f003034d3f00303943f01503b03f01500354000e00664000e00b24000300c44000700f44000701004000302fe40003031040007034040007034c4000303944001503b040015003c4101500584101500b24100400f54100500ff4100402fe41004034141005034b4100403944101503b041015003c4201500584201500b34200300ff4200302ff42003034b4200303944201503b042015003c4301500584301500b44300300fe43003030043003034a4300303944301503b043015003c4401500584401500b44400500fc44005030044005034844005039b44023003c4501500584501500b54500500fb45005030145005034745005039b45023003c4601500584601500b74600600f84600602dc46001030346006034446006039b46023003c4701500584701500b84704502dc47001030447045039b4702300434802300ba4804102db48002030648041039b4802300434902300bd4903b02db4900303094903b039b4902300434a02302da4a004039b4a02300434b02302d44b01000434c02302d54c00602dd4c00600434d02302d64d00302df4d00300434e02302d74e00302de4e00302d84f00202de4f00202d85000202db5000102dd5000302d85100802d75200402dd5200402d75300302df5300202d75400102e0540010]=]},
    love={[0]=[=[0dd1800103631800100dc1900303621900300d91a007035f1a00700d51b00a035b1b00a00581c00900d01c00e03561c00e03a01c00900551d00f00cb1d01303511d013039d1d00f00521e01500cc1e01103521e011039a1e01500511f00700611f00700cd1f01003531f01003991f00703a91f007004f2000600642000600ce2000f03542000f03972000603ac20006004e2100500582100800662100500ce2100e03542100e03962100503a02100803ae21005004d2200400552200e00682200400cf2200d03552200d039522004039d2200e03b022004004c2300400542300400602300400692300400d02300c03562300c039423004039c2300403a82300403b123004004c24003005224004006224004006a2400300cf2400d03552400d039424003039a2400403aa2400403b224003004b25003005125003006425001006b2500300b02500600c42500600ce2500d033625006034a2500603542500d03932500303992500303ac2500103b325003004b26003005126002005b26005006b2600300ae2600a00c22600a00cd2600500d32600803342600a03482600a03532600503592600803932600303992600203a32600503b326003004a27003005027002005927008006c2700300ac2700300af2700750b62700300c12700300c42700750cb2700600d427007033227003033c27003034727003035127006035a2700703922700303982700203a12700803b427003004a28003004f28002005828003006028001006c2800300ab2800300ae2800950b72800400bf2800400c32800850cb2800500d528005033128003033d28004034528004035128005035b2800503922800303972800203a02800303a82800103b428003004929004004f29002005729002006c2900400aa2900300ad2900c50b92900300be2900300c12900950ca2900600d529005033029003033f29003034429003035029006035b29005039129004039729002039f2900203b42900400492a003004e2a00200572a002006d2a00300a92a00300ac2a00e50ba2a00200be2a00200c02a00850c82a00900d62a004032f2a00303402a00203442a002034e2a009035c2a00403912a00303962a002039f2a00203b52a00300492b003004e2b00200562b002006d2b00300a92b00200ab2b01050bb2b00100be2b00100bf2b00850c72b00600cd2b00250cf2b00200d72b002032f2b00203412b00103442b001034d2b00603552b002035d2b00203912b00303962b002039e2b00203b52b00300492c003004e2c00200562c002006d2c00300a82c00200aa2c01150bb2c00400bf2c00750c62c00500cb2c00550d02c00200d82c001032e2c00203412c004034c2c00503562c002035e2c00103912c00303962c002039e2c00203b52c00300492d003004e2d00200562d00200632d002006d2d00300a82d00200aa2d01150bb2d00400bf2d00650c52d00500ca2d00650d02d002032e2d00203412d004034b2d00503562d00203912d00303962d002039e2d00203ab2d00203b52d00300492e003004e2e00200562e00200632e002006d2e00300a82e00200aa2e01150bb2e00400bf2e00550c42e00500c92e00750d02e002032e2e00203412e004034a2e00503562e00203912e00303962e002039e2e00203ab2e00203b52e00300492f003004e2f00200572f00200622f002006d2f00300a82f00200aa2f01250bc2f00200be2f00550c32f00500c82f00850d02f002032e2f00203422f00203492f00503562f00203912f00303962f002039f2f00203aa2f00203b52f003004930004004e30002005730002006230002006830001006c3000400a83000200aa3001850c23000500c73000950d030002032e30002034830005035630002039130004039630002039f3000203aa3000203b03000103b430004004a31003004f31002005831003006031003006731002006c3100300a83100200aa3101650c03100600c63100a50d031002032e3100203463100603563100203923100303973100203a03100303a83100303af3100203b431003004a32003004f32002005932009006732002006c3200300a83200200aa3201550bf3200600c53200b50d032002032e3200203453200603563200203923200303973200203a13200903af3200203b432003004b33003005033002005b33005006633002006b3300300a83300200aa3301450be3300500c33300d50d033002032e3300203443300503563300203933300303983300203a33300503ae3300203b333003004b34003005134002006534002006b3400300a93400200ab3401250bd3400500c23400d50cf34002032f3400203433400503553400203933400303993400203ad3400203b334003004c35003005135003006435003006a3500300a93500300ac3501050bc3500500c13500d50ce35003032f3500303423500503543500303943500303993500303ac3500303b235003004c3600400523600400623600400693600400aa3600300ad3600e50bb3600500c03600d50cd36003033036003034136005035336003039436004039a3600403aa3600403b136004004d3700400543700400603700400683700400ab3700200ad3700d50ba3700500bf3700e50cd37002033137002034037005035337002039537004039c3700403a83700403b037004004e3800500553800e00663800500ac3800200ae3800b50b93800500be3800e50cc38002033238002033f38005035238002039638005039d3800e03ae38005004f3900600583900800643900600ac3900300af3900850b73900600bd3900e50cb39003033239003033d3900603513900303973900603a03900803ac3900600513a00700613a00700ad3a00300b03a00650b63a00600bc3a00e50ca3a00303333a003033c3a00603503a00303993a00703a93a00700523b01500ae3b00300b13b00450b53b00500ba3b00f50c93b00303343b003033b3b005034f3b003039a3b01500553c00f006e3c00100b03c00200b23c00250b43c00500b93c00f50c83c00203363c002033a3c005034e3c00203923c001039d3c00f00583d009006c3d00300b13d00100b23d00150b33d00500b83d01050c83d00103373d00103393d005034e3d00103923d00303a03d009005b3e003006b3e00400b13e00600b73e00e50c53e00403373e006034b3e00403923e00403a33e003005b3f00300693f00500b13f00500b63f00e50c43f00303373f005034a3f00303933f00503a33f003005b40003006740004006b40001506c4000200af4000800b74000c50c34000303354000803494000303934000203954000153964000403a340003005b41003006641003006941003506c4100200ae4100600b54100300b84100a50c241003033441006033b4100303484100303934100203954100353984100303a341003005b42003006442004006842004506c4200200ad4200500b74200200b94200850c142002033342005033d4200203474200203934200203954200453994200403a342003005b43003006343003006643006506c4300200ac4300500b84300100b94300850c143001033243005033e43001034743001039343002039543006539b4300303a343003005b44003006144004006544006506b4400200ab4400500b84400300bb4400450bf44003033144005033e44003034544003039444002039644006539c4400403a344003004d45001005b45003005f45004006345008506b45002009e4501100ba4500200bc4500250be45002032445011034045002034445002039445002039645008539e4500403a34500303b345001004d46002005b4600600614600a506b46002009e4600200a94600500bb4600100bc4600250be46001032446002032f4600503414600103444600103944600203964600a53a04600603b246002004d47003005b4700600614700a506b47002009e4700200a74700600bb47004032447002032d4700603414700403944700203964700a53a04700603b147003004d48004005b48003006048004006448007506b48002009e4800200a64800600bb48004032448002032c48006034148004039448002039648007539d4800403a34800303b048004004d49006005b49003006449004006849002506a49002009d4900200a54900500bc49002032349002032b4900503424900203954900203974900253994900403a34900303ae49006004d4a00200514a003005b4a00300674a005009d4a00200a44a00500bc4a00203234a002032a4a00503424a00203954a00503a34a00303ad4a00303b24a002004d4b00200524b003005b4b003006b4b001009d4b00200a34b00500bd4b00103234b00203294b00503434b00103954b00103a34b00303ac4b00303b24b002004e4c00100534c003005b4c003009d4c00200a24c00503234c00203284c00503a34c00303ab4c00303b24c001004e4d00200544d003005b4d003009d4d00200a14d00503234d00203274d00503a34d00303aa4d00303b14d002004e4e00200554e003005b4e003009d4e00803234e00803a34e00303a94e00303b14e002004e4f00200564f004005b4f003009c4f00803224f00803a34f00303a74f00403b14f002004e50002005850006009c5000603225000603a35000603b150002004e51002005951005009c5100503225100503a35100503b151002004e52010009c5200403225200403a352010004e53001005b53003009e5300103245300103a35300303b253001005b5400303a354003005b5500303a355003005b5600303a356003005b5700303a357003005b5800303a358003005b5900303a359003005b5a00303a35a0030]=],[1]=[=[0dd1800103631800100dc1900303621900300d91a007035f1a00700d51b00a035b1b00a00581c00900d01c00e03561c00e03a01c00900551d00f00cb1d01303511d013039d1d00f00521e01500cc1e01103521e011039a1e01500511f00700611f00700cd1f01003531f01003991f00703a91f007004f2000600642000600ce2000f03542000f03972000603ac20006004e2100500582100800662100500ce2100e03542100e03962100503a02100803ae21005004d2200400552200e00682200400cf2200d03552200d039522004039d2200e03b022004004c2300400542300400602300400692300400d02300c03562300c039423004039c2300403a82300403b123004004c24003005224004006224004006a2400300cf2400d03552400d039424003039a2400403aa2400403b224003004b25003005125003006425001006b2500300b02500600c42500600ce2500d033625006034a2500603542500d03932500303992500303ac2500103b325003004b26003005126002005b26005006b2600300ae2600a00c22600a00cd2600500d32600803342600a03482600a03532600503592600803932600303992600203a32600503b326003004a27003005027002005927008006c2700300ac2700300b62700300c12700300cb2700600d427007033227003033527007533c27003034727003034a27007535127006035a2700703922700303982700203a12700803b427003004a28003004f28002005828003006028001006c2800300ab2800300b72800400bf2800400cb2800500d528005033128003033428009533d28004034528004034928008535128005035b2800503922800303972800203a02800303a82800103b428003004929004004f29002005729002006c2900400aa2900300b92900300be2900300ca2900600d52900503302900303332900c533f29003034429003034729009535029006035b29005039129004039729002039f2900203b42900400492a003004e2a00200572a002006d2a00300a92a00300ba2a00200be2a00200c82a00900d62a004032f2a00303322a00e53402a00203442a00203462a008534e2a009035c2a00403912a00303962a002039f2a00203b52a00300492b003004e2b00200562b002006d2b00300a92b00200bb2b00100be2b00100c72b00600cf2b00200d72b002032f2b00203312b01053412b00103442b00103452b008534d2b00603532b00253552b002035d2b00203912b00303962b002039e2b00203b52b00300492c003004e2c00200562c002006d2c00300a82c00200bb2c00400c62c00500d02c00200d82c001032e2c00203302c01153412c00403452c007534c2c00503512c00553562c002035e2c00103912c00303962c002039e2c00203b52c00300492d003004e2d00200562d00200632d002006d2d00300a82d00200bb2d00400c52d00500d02d002032e2d00203302d01153412d00403452d006534b2d00503502d00653562d00203912d00303962d002039e2d00203ab2d00203b52d00300492e003004e2e00200562e00200632e002006d2e00300a82e00200bb2e00400c42e00500d02e002032e2e00203302e01153412e00403452e005534a2e005034f2e00753562e00203912e00303962e002039e2e00203ab2e00203b52e00300492f003004e2f00200572f00200622f002006d2f00300a82f00200bc2f00200c32f00500d02f002032e2f00203302f01253422f00203442f00553492f005034e2f00853562f00203912f00303962f002039f2f00203aa2f00203b52f003004930004004e30002005730002006230002006830001006c3000400a83000200c23000500d030002032e30002033030018534830005034d30009535630002039130004039630002039f3000203aa3000203b03000103b430004004a31003004f31002005831003006031003006731002006c3100300a83100200c03100600d031002032e31002033031016534631006034c3100a53563100203923100303973100203a03100303a83100303af3100203b431003004a32003004f32002005932009006732002006c3200300a83200200bf3200600d032002032e32002033032015534532006034b3200b53563200203923200303973200203a13200903af3200203b432003004b33003005033002005b33005006633002006b3300300a83300200be3300500d033002032e3300203303301453443300503493300d53563300203933300303983300203a33300503ae3300203b333003004b34003005134002006534002006b3400300a93400200bd3400500cf34002032f3400203313401253433400503483400d53553400203933400303993400203ad3400203b334003004c35003005135003006435003006a3500300a93500300bc3500500ce35003032f3500303323501053423500503473500d53543500303943500303993500303ac3500303b235003004c3600400523600400623600400693600400aa3600300bb3600500cd3600303303600303333600e53413600503463600d535336003039436004039a3600403aa3600403b136004004d3700400543700400603700400683700400ab3700200ba3700500cd3700203313700203333700d53403700503453700e535337002039537004039c3700403a83700403b037004004e3800500553800e00663800500ac3800200b93800500cc3800203323800203343800b533f3800503443800e535238002039638005039d3800e03ae38005004f3900600583900800643900600ac3900300b73900600cb39003033239003033539008533d3900603433900e53513900303973900603a03900803ac3900600513a00700613a00700ad3a00300b63a00600ca3a00303333a00303363a006533c3a00603423a00e53503a00303993a00703a93a00700523b01500ae3b00300b53b00500c93b00303343b00303373b004533b3b00503403b00f534f3b003039a3b01500553c00f006e3c00100b03c00200b43c00500c83c00203363c00203383c002533a3c005033f3c00f534e3c00203923c001039d3c00f00583d009006c3d00300b13d00100b33d00500c83d00103373d00103383d00153393d005033e3d010534e3d00103923d00303a03d009005b3e003006b3e00400b13e00600c53e00403373e006033d3e00e534b3e00403923e00403a33e003005b3f00300693f00500b13f00500c43f00303373f005033c3f00e534a3f00303933f00503a33f003005b40003006740004006b40001506c4000200af4000800c340003033540008033d4000c53494000303934000203954000153964000403a340003005b41003006641003006941003506c4100200ae4100600b54100300c241003033441006033b41003033e4100a53484100303934100203954100353984100303a341003005b42003006442004006842004506c4200200ad4200500b74200200c142002033342005033d42002033f4200853474200203934200203954200453994200403a342003005b43003006343003006643006506c4300200ac4300500b84300100c143001033243005033e43001033f43008534743001039343002039543006539b4300303a343003005b44003006144004006544006506b4400200ab4400500b84400300bf44003033144005033e44003034144004534544003039444002039644006539c4400403a344003004d45001005b45003005f45004006345008506b45002009e4501100ba4500200be45002032445011034045002034245002534445002039445002039645008539e4500403a34500303b345001004d46002005b4600600614600a506b46002009e4600200a94600500bb4600100be46001032446002032f4600503414600103424600253444600103944600203964600a53a04600603b246002004d47003005b4700600614700a506b47002009e4700200a74700600bb47004032447002032d4700603414700403944700203964700a53a04700603b147003004d48004005b48003006048004006448007506b48002009e4800200a64800600bb48004032448002032c48006034148004039448002039648007539d4800403a34800303b048004004d49006005b49003006449004006849002506a49002009d4900200a54900500bc49002032349002032b4900503424900203954900203974900253994900403a34900303ae49006004d4a00200514a003005b4a00300674a005009d4a00200a44a00500bc4a00203234a002032a4a00503424a00203954a00503a34a00303ad4a00303b24a002004d4b00200524b003005b4b003006b4b001009d4b00200a34b00500bd4b00103234b00203294b00503434b00103954b00103a34b00303ac4b00303b24b002004e4c00100534c003005b4c003009d4c00200a24c00503234c00203284c00503a34c00303ab4c00303b24c001004e4d00200544d003005b4d003009d4d00200a14d00503234d00203274d00503a34d00303aa4d00303b14d002004e4e00200554e003005b4e003009d4e00803234e00803a34e00303a94e00303b14e002004e4f00200564f004005b4f003009c4f00803224f00803a34f00303a74f00403b14f002004e50002005850006009c5000603225000603a35000603b150002004e51002005951005009c5100503225100503a35100503b151002004e52010009c5200403225200403a352010004e53001005b53003009e5300103245300103a35300303b253001005b5400303a354003005b5500303a355003005b5600303a356003005b5700303a357003005b5800303a358003005b5900303a359003005b5a00303a35a0030]=]},
    june={[0]=[=[2f70400102f70501103070601102fb0702d00270800102fc0801e03270800d00270901102fd0900203170900303330900d00370a01102fd0a00303160a003032b0a021002b0b02d02fe0b00303150b003032c0b01e034b0b00d002c0c01e00570c01902ff0c00303150c002032c0c003032f0c01853470c00303570c019002d0d002002f0d01850470d003006f0d01901470d00103000d00203140d003032d0d00303300d01653460d003036f0d019002d0e00300300e01650460e003005b0e02000870e019012f0e01903000e00303130e003032e0e00303310e01553460e002035b0e02003870e019002e0f00300310f01450450f003005c0f01e009f0f01901170f01903010f00303130f002032f0f00203310f01453450f003035c0f01e039f0f019002f10003003210013504510002005d10002007710003008b1002000b710061030210003031210003032f10003033210012534410003035d10002037710003038b1002003b710031003011002003211012504411003005d11003007611003008c1101e00e711001030311002031111003033011003033311011534411002035d11003037611003038c1101e03e711001003012003003312010504312003005e12003007512003008d12002008f1201850a71200300bb12020011b1202003031200303101200303311200303341200f534312003035e12003037512003038d12002038f1201853a71200303bb1202000311300300341300f504313002005f13003007513002008d1300300901301650a61300300bc1301e00eb13020011c1301e03041300303101300203321300203341300e534213003035f13003037513002038d1300303901301653a61300303bc1301e00321400300351400d504214003006014002007414003008e1400300911401450a51400300bd1400200d71400300ec1401e011d14002013714003030514003030f1400303321400303351400d534214002036014002037414003038e1400303911401453a51400303bd1400203d71400300331500200351500c504115003006015003007315003008f1500300921501350a51500200bd1500300d61500300ed1500200ef15018510715003011d15003013615003030615002030e1500303331500303361500b534115002036015003037315003038f1500303921501353a51500203bd1500303d61500300331600300361600a50401600300611600300731600200901600200921601250a41600300be1600300d51600300ed1600300f016016510616003011e16003013516003030616003030e1600203341600203361600a53401600303611600303731600203901600203921601253a41600303be1600303d51600300341700300371700950401700200621700300721700300901700300931701050a31700300bf1700300d51700200ee1700300f117014510517003011f17003013517002030717003030d17003033417003033717008533f1700303621700303721700303901700303931701053a31700303bf1700303d517002003518003003818007503f1800300631800200711800300871800100911800300941800f50a31800200c01800200d41800300ef1800300f218013510518002012018002013418003030818003030c18003033518003033818007533f1800203631800203711800303911800303941800f53a31800203c01800203d418003003619002003819006503e1900300631900300701900300871900100921900300951900d50a21900300c01900300d31900300f01900200f219012510419003012019003013319003030919005033619003033919005533e1900303631900303701900303921900303951900d53a21900303c01900303d31900300361a00300391a005503e1a00200641a00300701a00200861a00300931a00200951a00c50a11a00300c11a00300d31a00200f01a00300f31a01051031a00301211a00301331a00203091a00403371a00203391a004533d1a00303641a00303701a00203931a00203951a00c53a11a00303c11a00303d31a00200371b003003a1b003503d1b00300651b003006f1b00300861b00300931b00300961b00a50a01b00300c21b00300d21b00300f11b00300f41b00f51031b00201221b00301321b003030a1b00303371b003033a1b003533d1b00203651b003036f1b00303931b00303961b00a53a01b00303c21b00303d21b00300381c003003b1c001503c1c00300661c002006e1c00300861c00300941c00300971c00950a01c00200c31c00200d11c00300f21c00300f51c00d51021c00301231c00201311c003030b1c00103381c003033b1c001533c1c00303661c002036e1c00303941c00303971c00953a01c00203c31c00203d11c00300391d00500661d003006e1d00200861d00400951d00300981d007509f1d00300c31d00300d01d00300f31d00200f51d00c51011d00301231d00301301d00303391d00503661d003036e1d00203951d00303981d007539f1d00303c31d00303d01d00300391e00400671e003006d1e00300851e00500961e00200981e006509e1e00300c41e00300d01e00200f31e00300f61e00a51001e00301241e00301301e002033a1e003035e1e00203671e003036d1e00303961e00203981e006539e1e00303ac1e00203c41e00303d01e002003a1f00300681f003006c1f00300851f00500961f00300991f005509e1f00200c51f00300cf1f00300f41f00300f71f00951001f00201251f003012f1f003033a1f003035d1f00303681f003036c1f00303961f00303991f005539e1f00203ab1f00303c51f00303cf1f003003b20001006920005008520006009720003009a20003509d2000300c62000200ce2000300f52000300f82000750ff20003012620002012e20003033b20001035c20005036920005039720003039a20003539d2000303aa2000503c62000203ce20003006921004008421007009821003009b21001509c2100300c62100300ce2100200f62100200f82100650fe21003012621003012e21002035b21007036921004039821003039b21001539c2100303a92100703c62100303ce21002006a2200300842200300872200150882200300992200500c72200300cd2200300f62200300f92200550fe22002012722003012d22003035a22003035e22005036a2200303992200503a82200303ac2200503c72200303cd22003006b2300100842300300872300150882300400992300400c82300300cc2300300f72300300fa2300350fd23003012823003012c23003035923003035e23002036123003036b2300103992300403a72300303ac2300203af2300303c82300303cc23003008424003008724002508924003009a2400300c92400500f82400300fb2400150fc24003012924005035824003035e24002036224003039a2400303a62400303ac2400203b02400303c924005008325004008725002508925003009b2500200c92500400f925005012925004035725003035e25002036325003039b2500103a52500303ac2500203b12500303c925004008326003008626003508926004009b2600200ca2600300f926004012a26003035626003035e2600203642600303a42600303ac2600203b22600303ca26003008327003008627004508a27003009a2700300cb2700100fa27003012b27001035527003035e2700203652700303a32700303ac2700203b32700303cb27001008228004008628004508a2800300982800600fb28001035428003035e2800203662800303a22800303ac2800203b428003008229003008529005508a29004009729007035329003035e2900203672900303a12900303ac2900203b52900300822a00300852a006508b2a00300962a004009a2a001509b2a00303512a004035e2a00203682a004039f2a00403ac2a00203b62a00400822b00300852b006508b2b00300952b00400992b002509b2b00303502b003035e2b002036a2b003039e2b00303ac2b00203b82b00300812c00300842c007508b2c00400942c00400982c004509c2c003034f2c003035e2c002036b2c003039d2c00303ac2c00203b92c00300812d00300842d008508c2d00300932d00400972d005509c2d003034e2d003035e2d002036c2d003039c2d00303ac2d00203ba2d00300762e00100812e00300842e008508c2e00300912e00500962e006509c2e003034d2e003035e2e002036d2e003039b2e00303ac2e00203bb2e00300752f00200802f00400842f008508c2f00900952f007509c2f003034c2f003035e2f002036e2f003039a2f00303ac2f00203bc2f00300753000300803000300833000a508d3000600933000a509d30003034b30003035e30002036f3000303993000303ac3000203bd3000300743100400803100300833100a508d31001008e3100250903100200923100b509d31003034a31003035e3100203703100303983100303ac3100203be31003007332005007f3200400833200d50903200100913200c509d32003034932003035e3200203713200303973200303ac3200203bf32003007233007007f3300300823301b509d33003034833003035e3300203723300303963300303ac3300203c033003007234003007534001507634003007f3400300823401b509d34003034734003035e3400203733400303953400303ac3400203c134003007135004007535001507635004007f35003008235005508735001008835016509e35003034635031039435031007036004007436003507736003007e36004008236004508636003008936015509e36003034636031039436031006f37004007337004507737003007e37003008137005508637003008937015509e37003034837002035e3700203733700203963700203ac3700203c137002006f38003007238005507738004007e38003008138004508538002008838002008a38014509e38003034838003035e3800203723800303963800303ac3800203c038003006e39004007239006507839003007d39004008139004508539002008839002008a39015509f39003034939003035e3900203713900303973900303ac3900203bf39003006d3a00400713a00750783a003007d3a00300803a00450843a00200893a002008b3a014509f3a003034a3a003035e3a00203703a00303983a00303ac3a00203be3a003006c3b00400703b00950793b003007d3b00300803b00450843b00200893b002008b3b014509f3b003034b3b003035e3b002036f3b00303993b00303ac3b00203bd3b003006c3c003006f3c00a50793c003007d3c00300803c00350833c002008a3c002008c3c013509f3c003034c3c003035e3c002036e3c003039a3c00303ac3c00203bc3c003006b3d004006f3d00a50793d00700803d00350833d002008a3d002008c3d01450a03d003034d3d002035e3d002036e3d002039b3d00203ac3d00203bc3d002006b3e004006f3e00b507a3e005007f3e00350823e002008b3e002008d3e01350a03e003034d3e003035e3e002036d3e003039b3e00303ac3e00203bb3e003006c3f003006f3f00b507a3f001007b3f003507e3f001007f3f00350823f002008b3f002008d3f01350a03f003034e3f003035e3f002036c3f003039c3f00303ac3f00203ba3f003006c40004007040011508140002008c40002008e40011509f40004034f40003035e40002036b40003039d4000303ac4000203b940003006d41003007041011508141002008c41002008e41011509f41003035041003035e41002036a41003039e4100303ac4100203b841003006d42003007042010508042002008d42002008f4200f509e42004035142003035e42002036942003039f4200303ac4200203b742003006d4300400714300f508043002008d43002008f4300f509e43003035243002035e4300203694300203a04300203ac4300203b743002006e4400300714400e507f44002008e4400200904400d509d44004035244003035e4400203684400303a04400303ac4400203b644003006e4500300714500e507f45002008e4500200904500d509d45003035345003035e4500203674500303a14500303ac4500203b545003006e4600400724600c507e46002008f4600200914600b509c46004035446003035e4600203664600303a24600303ac4600203b446003006f4700300724700c507e47002008f4700200914700b509c47003035547003035e4700203654700303a34700303ac4700203b347003006f4800400734800a507d48002009048002009248009509b48004035648003035e4800203644800303a44800303ac4800203b24800300704900300734900a507d49002009049002009249009509b49003035749002035e4900203644900203a54900203ac4900203b24900200704a00300734a009507c4a00300904a00300934a008509b4a00303574a003035e4a00203634a00303a54a00303ac4a00203b14a00300704b00400744b009507d4b003008f4b00300924b008509a4b00403584b003035e4b00203624b00303a64b00303ac4b00203b04b00300714c00300744c00a507e4c003008e4c00300914c009509a4c00303594c003035e4c00203614c00303a74c00303ac4c00203af4c00300714d00300744d00b507f4d003008d4d00300904d00950994d004035a4d003035e4d00503a84d00303ac4d00500714e00400754e00b50804e003008c4e003008f4e00a50994e003035b4e00703a94e00700724f00300754f00c50814f003008b4f003008e4f00a50984f004035c4f00503aa4f00500725000400765000c508250003008a50003008d5000b509850003035c5000503aa5000500735100400775100c508351003008951003008c5100b509751004035d5100303ab5100300735200600795200b508452003008852003008b5200c509752003035e5200203ac52002007553007007c53009508553005008a5300c509653004035e5300203ac53002007754007007e5400850865400300895400b509454005035d5400403ab54004007a55006008055007508755001008855009509155008035d5500403ab55004007c5600600825600d508f56007035c5600603aa56006006e57001507e57007008557007508c5700700a057001535c5700603aa57006006e58005508058007008758002508958007009c58005535b58002035e5800203615800203a95800203ac5800203af58002006d5900b50835900b00975900b535b59002035e5900203615900203a95900203ac5900203af59002006d5a00f50855a00600935a00f535b5a001035e5a00203625a00103a95a00103ac5a00203b05a001006d5b01350875b001008f5b013535a5b002035e5b00203625b00203a85b00203ac5b00203b05b002006c5c019508a5c019535a5c002035e5c00203625c00203a85c00203ac5c00203b05c002006c5d03753595d002035e5d00203635d00203a75d00203ac5d00203b15d00200705e02f53595e002035e5e00203635e00203a75e00203ac5e00203b15e00200755f02553585f002035e5f00203645f00203a65f00203ac5f00203b25f00200796001d535860002035e6000203646000203a66000203ac6000203b260002007561025535761002035e6100203656100203a56100203ac6100203b36100200706202f535762002035e6200203656200203a56200203ac6200203b362002006c63037506c64019508a64019506d65013508f65013506d6600f50936600f506d6700b50976700b506e68005509c68005506e6900150a0690015]=],[1]=[=[2f70400102f70501103070601102fb0702d00270800102fc0801e03270800d00270901102fd0900202ff0901853170900303330900d00370a01102fd0a00303000a01653160a003032b0a021002b0b02d02fe0b00303010b01453150b003032c0b01e034b0b00d002c0c01e00570c01902ff0c00303020c01353150c002032c0c00303470c00303570c019002d0d00200470d003006f0d01901470d00103000d00203020d01253140d003032d0d00303460d003036f0d019002d0e00300460e003005b0e02000870e019012f0e01903000e00303030e01053130e003032e0e00303460e002035b0e02003870e019002e0f00300450f003005c0f01e009f0f01901170f01903010f00303040f00f53130f002032f0f00203450f003035c0f01e039f0f019002f10003004510002005d10002005f10018507710003008b1002000b71006103021000303051000d531210003032f10003034410003035d10002035f10018537710003038b1002003b710031003011002004411003005d11003006011016507611003008c1101e00e71100103031100203051100c531111003033011003034411002035d11003036011016537611003038c1101e03e711001003012003004312003005e12003006112014507512003008d1200200a71200300bb12020011b1202003031200303061200a531012003033112003034312003035e12003036112014537512003038d1200203a71200303bb12020003113003004313002005f13003006213013507513002008d1300300a61300300bc1301e00eb13020011c1301e030413003030713009531013002033213002034213003035f13003036213013537513002038d1300303a61300303bc1301e003214003004214003006014002006214012507414003008e1400300a51400300bd1400200bf1401850d71400300ec1401e011d14002011f14018513714003030514003030814007530f14003033214003034214002036014002036214012537414003038e1400303a51400303bd1400203bf1401853d714003003315002004115003006015003006315010507315003008f1500300a51500200bd1500300c01501650d61500300ed15002010715003011d15003012015016513615003030615002030815006530e15003033315003034115002036015003036315010537315003038f1500303a51500203bd1500303c01501653d61500300331600300401600300611600300641600f50731600200901600200a41600300be1600300c11601450d51600300ed16003010616003011e16003012116014513516003030616003030916005530e1600203341600203401600303611600303641600f53731600203901600203a41600303be1600303c11601453d51600300341700300401700200621700300651700d50721700300901700300a31700300bf1700300c21701350d51700200ee17003010517003011f17003012217013513517002030717003030a17003530d17003033417003033f1700303621700303651700d53721700303901700303a31700303bf1700303c21701353d517002003518003003f1800300631800200651800c50711800300911800300a31800200c01800200c21801250d41800300ef18003010518002012018002012218012513418003030818003030b18001530c18003033518003033f1800203631800203651800c53711800303911800303a31800203c01800203c21801253d418003003619002003e1900300631900300661900a50701900300921900300a21900300c01900300c31901050d31900300f019002010419003012019003012319010513319003030919005033619003033e1900303631900303661900a53701900303921900303a21900303c01900303c31901053d31900300361a003003e1a00200641a00300671a00950701a00200931a00200a11a00300c11a00300c41a00f50d31a00200f01a00301031a00301211a00301241a00f51331a00203091a00403371a002033d1a00303641a00303671a00953701a00203931a00203a11a00303c11a00303c41a00f53d31a00200371b003003d1b00300651b00300681b007506f1b00300931b00300a01b00300c21b00300c51b00d50d21b00300f11b00301031b00201221b00301251b00d51321b003030a1b00303371b003033d1b00203651b00303681b007536f1b00303931b00303a01b00303c21b00303c51b00d53d21b00300381c003003c1c00300661c00200681c006506e1c00300871c00100941c00300a01c00200c31c00200c51c00c50d11c00300f21c00301021c00301231c00201251c00c51311c003030b1c00103381c003033c1c00303661c00203681c006536e1c00303941c00303a01c00203c31c00203c51c00c53d11c00300391d00500661d00300691d005506e1d00200871d00100951d003009f1d00300c31d00300c61d00a50d01d00300f31d00201011d00301231d00301261d00a51301d00303391d00503661d00303691d005536e1d00203951d003039f1d00303c31d00303c61d00a53d01d00300391e00400671e003006a1e003506d1e00300861e00300961e002009e1e00300c41e00300c71e00950d01e00200f31e00301001e00301241e00301271e00951301e002033a1e003035e1e00203671e003036a1e003536d1e00303961e002039e1e00303ac1e00203c41e00303c71e00953d01e002003a1f00300681f003006b1f001506c1f00300861f00300961f003009e1f00200c51f00300c81f00750cf1f00300f41f00301001f00201251f00301281f007512f1f003033a1f003035d1f00303681f003036b1f001536c1f00303961f003039e1f00203ab1f00303c51f00303c81f00753cf1f003003b20001006920005008620004009720003009d2000300c62000200c82000650ce2000300f52000300ff20003012620002012820006512e20003033b20001035c20005036920005039720003039d2000303aa2000503c62000203c82000653ce20003006921004008521005009821003009c2100300c62100300c92100550ce2100200f62100200fe21003012621003012921005512e21002035b21007036921004039821003039c2100303a92100703c62100303c92100553ce21002006a2200300852200500992200500c72200300ca2200350cd2200300f62200300fe22002012722003012a22003512d22003035a22003035e22005036a2200303992200503a82200303ac2200503c72200303ca2200353cd22003006b2300100852300600992300400c82300300cb2300150cc2300300f72300300fd23003012823003012b23001512c23003035923003035e23002036123003036b2300103992300403a72300303ac2300203af2300303c82300303cb2300153cc2300300842400700992400500c92400500f82400300fc24003012924005035824003035e24002036224003039a2400303a62400303ac2400203b02400303c92400500842500300872500150882500400992500500c92500400f925005012925004035725003035e25002036325003039b2500103a52500303ac2500203b12500303c92500400842600300872600250892600300982600600ca2600300f926004012a26003035626003035e2600203642600303a42600303ac2600203b22600303ca2600300832700400872700250892700300972700700cb2700100fa27003012b27001035527003035e2700203652700303a32700303ac2700203b32700303cb27001008328003008628003508928004009628004009a28001509b2800300fb28001035428003035e2800203662800303a22800303ac2800203b428003008329003008629004508a29003009529004009929003509c29003035329003035e2900203672900303a12900303ac2900203b52900300822a00400862a004508a2a00400942a00400982a004509c2a00303512a004035e2a00203682a004039f2a00403ac2a00203b62a00400822b00300852b006508b2b00300932b00400972b005509c2b00303502b003035e2b002036a2b003039e2b00303ac2b00203b82b00300822c00300852c006508b2c00300922c00400962c006509c2c003034f2c003035e2c002036b2c003039d2c00303ac2c00203b92c00300822d00300852d006508b2d00400922d00300952d007509c2d003034e2d003035e2d002036c2d003039c2d00303ac2d00203ba2d00300762e00100812e00300842e008508c2e00300912e00400952e008509d2e003034d2e003035e2e002036d2e003039b2e00303ac2e00203bb2e00300752f00200812f00300842f008508c2f00800942f009509d2f003034c2f003035e2f002036e2f003039a2f00303ac2f00203bc2f003007530003008130003008430009508d3000600933000a509d30003034b30003035e30002036f3000303993000303ac3000203bd30003007431004008031004008431003508731001008831005508d31001008e3100350913100100923100b509d31003034a31003035e3100203703100303983100303ac3100203be31003007332005008032003008332004508732001008832015509d32003034932003035e3200203713200303973200303ac3200203bf32003007233007008033003008333003508633003008933015509e33003034833003035e3300203723300303963300303ac3300203c033003007234003007534001507634003007f34004008334003508634003008934015509e34003034734003035e3400203733400303953400303ac3400203c134003007135004007535001507635004007f35003008235003508535002008835002008a35014509e35003034635031039435031007036004007436003507736003007f36003008236003508536002008836002008a36014509e36003034636031039436031006f37004007337004507737003007e37004008237002508437002008937002008b37013509e37003034837002035e3700203733700203963700203ac3700203c137002006f38003007238005507738004007e38003008138003508438002008938002008b38014509f38003034838003035e3800203723800303963800303ac3800203c038003006e39004007239006507839003007e39003008139002508339002008a39002008c39013509f39003034939003035e3900203713900303973900303ac3900203bf39003006d3a00400713a00750783a003007d3a00400813a00250833a002008a3a002008c3a013509f3a003034a3a003035e3a00203703a00303983a00303ac3a00203be3a003006c3b00400703b00950793b003007d3b00300803b00350833b002008a3b002008c3b013509f3b003034b3b003035e3b002036f3b00303993b00303ac3b00203bd3b003006c3c003006f3c00a50793c003007d3c00300803c00250823c002008b3c002008d3c012509f3c003034c3c003035e3c002036e3c003039a3c00303ac3c00203bc3c003006b3d004006f3d00a50793d00700803d00250823d002008b3d002008d3d01350a03d003034d3d002035e3d002036e3d002039b3d00203ac3d00203bc3d002006b3e004006f3e00b507a3e005007f3e00250813e002008c3e002008e3e01250a03e003034d3e003035e3e002036d3e003039b3e00303ac3e00203bb3e003006c3f003006f3f00b507a3f001007b3f003507e3f001007f3f00250813f002008c3f002008e3f01250a03f003034e3f003035e3f002036c3f003039c3f00303ac3f00203ba3f003006c40004007040010508040002008d40002008f40010509f40004034f40003035e40002036b40003039d4000303ac4000203b940003006d41003007041010508041002008d41002008f41010509f41003035041003035e41002036a41003039e4100303ac4100203b841003006d42003007042010508042002008d42002008f4200f509e42004035142003035e42002036942003039f4200303ac4200203b742003006d4300400714300e507f43002008e4300200904300e509e43003035243002035e4300203694300203a04300203ac4300203b743002006e4400300714400e507f44002008e4400200904400d509d44004035244003035e4400203684400303a04400303ac4400203b644003006e4500300714500d507e45002008f4500200914500c509d45003035345003035e4500203674500303a14500303ac4500203b545003006e4600400724600c507e46002008f4600200914600b509c46004035446003035e4600203664600303a24600303ac4600203b446003006f4700300724700b507d4700200904700200924700a509c47003035547003035e4700203654700303a34700303ac4700203b347003006f4800400734800a507d48002009048002009248009509b48004035648003035e4800203644800303a44800303ac4800203b248003007049003007349009507c49002009149002009349008509b49003035749002035e4900203644900203a54900203ac4900203b24900200704a00300734a009507c4a00300904a00300934a008509b4a00303574a003035e4a00203634a00303a54a00303ac4a00203b14a00300704b00400744b009507d4b003008f4b00300924b008509a4b00403584b003035e4b00203624b00303a64b00303ac4b00203b04b00300714c00300744c00a507e4c003008e4c00300914c009509a4c00303594c003035e4c00203614c00303a74c00303ac4c00203af4c00300714d00300744d00b507f4d003008d4d00300904d00950994d004035a4d003035e4d00503a84d00303ac4d00500714e00400754e00b50804e003008c4e003008f4e00a50994e003035b4e00703a94e00700724f00300754f00c50814f003008b4f003008e4f00a50984f004035c4f00503aa4f00500725000400765000c508250003008a50003008d5000b509850003035c5000503aa5000500735100400775100c508351003008951003008c5100b509751004035d5100303ab5100300735200600795200b508452003008852003008b5200c509752003035e5200203ac52002007553007007c53009508553005008a5300c509653004035e5300203ac53002007754007007e5400850865400300895400b509454005035d5400403ab54004007a55006008055007508755001008855009509155008035d5500403ab55004007c5600600825600d508f56007035d5600403ab56004006e57001507e57007008557007508c5700700a057001535c5700603aa57006006e58005508058007008758002508958007009c58005535c5800603aa58006006d5900b50835900b00975900b535b59002035e5900203615900203a95900203ac5900203af59002006d5a00f50855a00600935a00f535b5a002035e5a00203615a00203a95a00203ac5a00203af5a002006d5b01350875b001008f5b013535b5b002035e5b00203615b00203a95b00203ac5b00203af5b002006c5c019508a5c019535a5c002035e5c00203625c00203a85c00203ac5c00203b05c002006c5d037535a5d002035e5d00203625d00203a85d00203ac5d00203b05d00200705e02f535a5e002035e5e00203625e00203a85e00203ac5e00203b05e00200755f02553595f002035e5f00203635f00203a75f00203ac5f00203b15f00200796001d535960002035e6000203636000203a76000203ac6000203b160002007561025535861002035e6100203646100203a66100203ac6100203b26100200706202f535862002035e6200203646200203a66200203ac6200203b262002006c63037535863002035e6300203646300203a66300203ac6300203b263002006c64019508a64019535764002035e6400203656400203a56400203ac6400203b364002006d65013508f65013535765002035e6500203656500203a56500203ac6500203b365002006d6600f50936600f506d6700b50976700b506e68005509c68005506e6900150a0690015]=]},
    fathers={[0]=[=[10e0d002010e0e002010e0f002010e10002010e11002010e12002010e1300201071400f01071500f005216015010e1600203a016015005217015010e1700203a017015005218002005418011506518002010e1800203a01800203a21801153b31800200531900200551900f506419002010e1900203a11900203a31900f53b21900200531a00200551a00f50641a002010e1a00203a11a00203a31a00f53b21a00200531b00200551b00f50641b002010e1b00203a11b00203a31b00f53b21b00200531c00200551c00f50641c00203a11c00203a31c00f53b21c00200541d00200561d00d50631d00203a21d00203a41d00d53b11d00200541e00200561e00d50631e00203a21e00203a41e00d53b11e00200541f00200561f00d50631f00203a21f00203a41f00d53b11f00200542000200562000d50632000203a22000203a42000d53b12000200552100200572100b50622100203a32100203a52100b53b02100200552200f03a32200f00552300f03162302903a32300f03152402b00562500d03142502d03a42500d00562600d031326004033e2600403a42600d00562700d031327003033f2700303a42700d005628002006128002031328003033f2800303a42800203af28002005529003006129003031329003033f2900303a32900303af2900300552a00300612a00303132a003033f2a00303a32a00303af2a00300552b00300612b00300c92b00100e12b00103132b003033f2b00303a32b00303af2b00300552c00300612c00300c42c00700e02c00703132c003033f2c00303a32c00303af2c00300552d003005f2d00500a62d00100bf2d00e00de2d00e01042d00103132d003033f2d00303a32d00303ad2d00500552e002005d2e00300622e00200a62e00200bd2e01100dd2e01101032e00203132e003033f2e00303a32e00203ab2e00303b02e00200542f003005b2f00300622f00300a72f00200bb2f01400dc2f01401022f00203132f003033f2f00303a22f00303a92f00303b02f00300543000300593000300623000300a73000300b93001800da30018010130003031330003033f3000303a23000303a73000303b03000300543100600623100300a83100300b73101b00d93101b010031003031331003033f3100303a23100603b03100300543200400623200300a83200400b43201f00d83201f00ff32004031332003033f3200303a23200403b03200300543300300623300300a83300500b23302300d63302300fe33005031333003033f3300303a23300303b03300300543400200633400200a93400500b03404b00fd34005031334003033f3400303a23400203b13400200533500300633500300a935059031335003033f3500303a13500303b13500300533600300633600300aa36057031336003033f3600303a13600303b13600300533700300633700300aa37057031337003033f3700303a13700303b13700300533800300623800400aa38057031338003033f3800303a13800303b038004005339003005f3900700ab39055031339003033f3900303a13900303ad3900700533a002005d3a00300643a00200ab3a02a00d63a02a03133a003033f3a00303a13a00203ab3a00303b23a00200523b003005b3b00300643b00300ab3b02800d83b02803133b003033f3b00303a03b00303a93b00303b23b00300523c00300593c00300643c00300ac3c02600d93c02603133c003033f3c00303a03c00303a73c00303b23c00300523d00300563d00400643d00300ac3d02500da3d02503133d02f03a03d00303a43d00403b23d00300523e00500643e00300ad3e02300db3e02303133e02f03a03e00503b23e00300523f00300643f00300ad3f02100dd3f02103133f02f03a03f00303b23f00300524000200654000200b04001d00de4001d03134002f03a04000203b34000200514100300654100300b24101a00df4101a03134102f039f4100303b34100300514200300654200300b54201300e342013031342003033f42003039f4200303b34200300514300300654300300b84300d00e64300d031343003033f43003039f4300303b34300300514400300624400600ba4400700ea44007031344003033f44003039f4400303b04400600514500300604500300654500300bd4500100ed45001031345003033f45003039f4500303ae4500303b345003005146002005d46004006646002030846045039f4600203ab4600403b446002005047003005b47003006647003030747047039e4700303a94700303b447003005048003005848004006648003030648002030848045534d48002039e4800303a64800403b448003005049003005649003006649003030549002030749047534e49002039e4900303a44900303b44900300504a00700664a00303054a00203074a047534e4a002039e4a00703b44a00300504b00400664b00303054b00203074b047534e4b002039e4b00403b44b00300504c00200674c00203054c00203074c047534e4c002039e4c00203b54c002004f4d00300674d00303064d00203084d045534d4d002039d4d00303b54d003004f4e00300674e00303074e047039d4e00303b54e003004f4f00300674f00303084f045039d4f00303b54f003005050003006650003039e5000303b450003005151003006551003039f5100303b35100300525200300645200303a05200303b25200300535300300635300303a15300303b15300300545400300625400303a25400303b05400300565500300605500303a45500303ae55003005756003005f5600303a55600303ad56003005857003005e5700303a65700303ac57003005958003005d5800303a75800303ab58003005a5900503a859005005b5a00303a95a003005c5b00103aa5b0010]=],[1]=[=[10e12002010e13002010e14002010e15002005216015010e1600203a016015005217015010e1700203a017015005218002005418011506518002010e1800203a01800203a21801153b31800200531900200551900f50641900201071900f03a11900203a31900f53b21900200531a00200551a00f50641a00201071a00f03a11a00203a31a00f53b21a00200531b00200551b00f50641b002010e1b00203a11b00203a31b00f53b21b00200531c00200551c00f50641c002010e1c00203a11c00203a31c00f53b21c00200541d00200561d00d50631d002010e1d00203a21d00203a41d00d53b11d00200541e00200561e00d50631e002010e1e00203a21e00203a41e00d53b11e00200541f00200561f00d50631f002010e1f00203a21f00203a41f00d53b11f00200542000200562000d506320002010e2000203a22000203a42000d53b12000200552100200572100b50622100203a32100203a52100b53b02100200552200f03a32200f00552300f03162302903a32300f03152402b00562500d03142502d03a42500d00562600d031326004033e2600403a42600d00562700d031327003033f2700303a42700d005628002006128002031328003033f2800303a42800203af28002005529003006129003031329003033f2900303a32900303af2900300552a00300612a00303132a003033f2a00303a32a00303af2a00300552b00300612b00300c92b00100e12b00103132b003033f2b00303a32b00303af2b00300552c00300612c00300c42c00700e02c00703132c003033f2c00303a32c00303af2c00300552d003005f2d00500a62d00100bf2d00e00de2d00e01042d00103132d003033f2d00303a32d00303ad2d00500552e002005d2e00300622e00200a62e00200bd2e01100dd2e01101032e00203132e003033f2e00303a32e00203ab2e00303b02e00200542f003005b2f00300622f00300a72f00200bb2f01400dc2f01401022f00203132f003033f2f00303a22f00303a92f00303b02f00300543000300593000300623000300a73000300b93001800da30018010130003031330003033f3000303a23000303a73000303b03000300543100600623100300a83100300b73101b00d93101b010031003031331003033f3100303a23100603b03100300543200400623200300a83200400b43201f00d83201f00ff32004031332003033f3200303a23200403b03200300543300300623300300a83300500b23302300d63302300fe33005031333003033f3300303a23300303b03300300543400200633400200a93400500b03404b00fd34005031334003033f3400303a23400203b13400200533500300633500300a935059031335003033f3500303a13500303b13500300533600300633600300aa36057031336003033f3600303a13600303b13600300533700300633700300aa37057031337003033f3700303a13700303b13700300533800300623800400aa38057031338003033f3800303a13800303b038004005339003005f3900700ab39055031339003033f3900303a13900303ad3900700533a002005d3a00300643a00200ab3a02a00d63a02a03133a003033f3a00303a13a00203ab3a00303b23a00200523b003005b3b00300643b00300ab3b02800d83b02803133b003033f3b00303a03b00303a93b00303b23b00300523c00300593c00300643c00300ac3c02600d93c02603133c003033f3c00303a03c00303a73c00303b23c00300523d00300563d00400643d00300ac3d02500da3d02503133d02f03a03d00303a43d00403b23d00300523e00500643e00300ad3e02300db3e02303133e02f03a03e00503b23e00300523f00300643f00300ad3f02100dd3f02103133f02f03a03f00303b23f00300524000200654000200b04001d00de4001d03134002f03a04000203b34000200514100300654100300b24101a00df4101a03134102f039f4100303b34100300514200300654200300b54201300e342013031342003033f42003039f4200303b34200300514300300654300300b84300d00e64300d031343003033f43003039f4300303b34300300514400300624400600ba4400700ea44007031344003033f44003039f4400303b04400600514500300604500300654500300bd4500100ed45001031345003033f45003039f4500303ae4500303b345003005146002005d46004006646002030846045039f4600203ab4600403b446002005047003005b47003006647003030747047039e4700303a94700303b447003005048003005848004006648003030648002030848045534d48002039e4800303a64800403b448003005049003005649003006649003030549002030749047534e49002039e4900303a44900303b44900300504a00700664a00303054a00203074a047534e4a002039e4a00703b44a00300504b00400664b00303054b00203074b047534e4b002039e4b00403b44b00300504c00200674c00203054c00203074c047534e4c002039e4c00203b54c002004f4d00300674d00303064d00203084d045534d4d002039d4d00303b54d003004f4e00300674e00303074e047039d4e00303b54e003004f4f00300674f00303084f045039d4f00303b54f003005050003006650003039e5000303b450003005151003006551003039f5100303b35100300525200300645200303a05200303b25200300535300300635300303a15300303b15300300545400300625400303a25400303b05400300565500300605500303a45500303ae55003005756003005f5600303a55600303ad56003005857003005e5700303a65700303ac57003005958003005d5800303a75800303ab58003005a5900503a859005005b5a00303a95a003005c5b00103aa5b0010]=]},
    self={[0]=[=[3810d00153800e00353810f003507f10007038210002507d1100b038311002538611001007b12004008612004038312002538512003007a13003008813003031913002038413001538513003007914003008914003031914002037514001038414005039714001007815003008a1500302f715002031915002037415003038415002038615001538715002039615003005516007007816002007b16001508b1600202f71600203191600203731600503831600203851600353881600203951600500531700b007717002007a17002508c1700202f717002031917002037317002037617002038217003038517003538817003039517002039817002005118004005c18004007618003007918003508c1800302f718002031918002037218003037618003038218002038418005538918002039418003039818003005019003005e19003007619002007919002508d1900200d51900700e71900702f319009031919002037119003037719003038119003038419005538919003039319003039919003004f1a003005f1a00300761a00200791a002508d1a00200d31a00b00e51a00b02f31a00903121a01003721a00303761a00303821a00303851a00353881a00303941a00303981a003004e1b00300601b00300751b00200781b002508e1b00200d11b00400dc1b00400e31b00400ee1b00402f71b00203121b01003731b00203761b00203831b00303861b00153871b00303951b00203981b002004e1c00200511c00150611c00200751c00200781c002508e1c00200d01c00300de1c00300e21c00300f01c00302f71c00203191c00203201c00203731c00503841c00503951c005004d1d00200501d00250621d00200751d00200781d002508e1d00200d01d00200df1d00200e21d00200f11d00202f71d00203191d00203201d00203741d00303851d00303961d003004c1e003004f1e00350621e00300741e00200781e002508f1e00200cf1e00200e01e00300f21e00203191e002031c1e00903751e00103861e00103971e001004c1f002004f1f00250631f00200741f00200781f002508f1f00200cf1f00200e01f00300f21f00203191f002031c1f00903611f001504c20002004f20002506320002007420002007820002508f2000200cf2000200e02000300f220002031920002032020002036020003537320005038420005039520005004b21002004e21002506421002007421002007921002508f2100200cf2100200e02100300f221002031921002032021002036121003537221001037321005537821001038321001038421005538921001039421001039521005539a21001004b22002004e22002506422002007422002007922002508f2200200d02200200df2200200e22200200f122002032022002036222002537222001037322005537822001038322001038422005538922001039422001039522005539a22001004b23002004e23002506423002007423002007923003508f2300200d02300300de2300300e22300300f023003036323002537223001037323005537823001038323001038423005538923001039423001039523005539a23001004a24002004e24002506524002007424002007a24002508f2400200d12400400dc2400400e32400400ee24004036324003537224001037324005537824001038324001038424005538924001039424001039524005539a24001004a25002004e25002506525002007425002007b25001508f2500200d32500b00e52500b036425003537225001037325005537825001038325001038425005538925001039425001039525005539a25001004a26002004e26002506526002007426002008f2600200ca2602f036526001537226001037326005537826001038326001038426005538926001039426001039526005539a26001004a27002004f27002506527002007427002008f2700200c927031037227001037327005537827001038327001038427005538927001039427001039527005539a27001004a28002004f28002506528002007528002008e2800200c92800200cb2801550e02800400e42801450f828002037228001037328005537828001038328001038428005538928001039428001039528005539a28001004a29002004f29003506529002007529002008e2900200c92900200cb2901550e02900400e42901450f829002037229001037329005537829001038329001038429005538929001039429001039529005539a29001004a2a00200502a00250652a00200752a002008e2a00200c92a00200cb2a01550e02a00400e42a01450f82a00203722a00103732a00553782a00103832a00103842a00553892a00103942a00103952a005539a2a001004a2b00200512b00150652b00200762b002008d2b00200c92b00200cb2b01550e02b00400e42b01450f82b00203722b00103732b00553782b00103832b00103842b00553892b00103942b00103952b005539a2b001004a2c00200652c00200762c002008d2c00200a42c00150c92c00200cb2c01550e02c00400e42c01450f82c00203722c00103732c00553782c00103832c00103842c00553892c00103942c00103952c005539a2c001004a2d00200652d00200762d003008c2d00300a32d00350c92d00200cb2d01550e02d00400e42d01450f82d00203722d00103732d00553782d00103832d00103842d00553892d00103942d00103952d005539a2d001004b2e00200642e00200772e002008c2e00200a42e00350c92e03103722e00103732e00553782e00103832e00103842e00553892e00103942e00103952e005539a2e001004b2f00200642f00200782f002008b2f00200a52f00250ca2f02f03722f00103732f00553782f00103832f00103842f00553892f00103942f00103952f005539a2f001004b30002006430002006630001507830003008a3000300a63000250cc3000200e03000400f530002010c30001536b30037004c3100200633100200653100350793100300893100300a63100350cc3100200e03100400f531002010b31003536a31039004c32002006332002006632001507a3200300883200300a73200350cc3200200e03200400f532002010c3200353693200303a132003004c33003006233003007b3300400863300400a83300150cc3300200e03300400f533002010d3300253683300303a233003004d34002006234002007d3400b00cc3400200e03400400f534002010e3400253683400203a334002004e35002006135002007f3500700cc3500200e03500400f535002010e3500353683500203a335002004e3600300603600300813600300cc3600200e03600400f536002010f36003533c3600203683600203a336002004f37003005f3700300803700500cc3700200e03700400f537002011037001533c3700203683700203a337002005038003005e3800300803800500cc3800200e03800400f538002033c3800203683800203a338002005139004005c39004007f3900700cc3900200e03900400f539002033c3900203683900203a33900200533a00b007e3a00900cc3a00200e03a00400f53a00203383a00903683a00203a33a00200553b00700823b00200cc3b00200e03b00400f53b00203383b00903683b00203a33b00200573c00300813c00200cc3c00200e03c00400f53c002033c3c00203683c00203a33c00200563d00500813d00200cc3d00200e03d00400f53d002033c3d00203683d00203a33d00200563e00500803e00200cc3e00200e03e00400f53e002033c3e00203683e00203a33e00200553f00700803f00200cc3f00200e03f00400f53f00203683f00203a33f00200544000900804000200cc4000200e04000400f54000203684000203a340002005841002007f4100200cc4100200e04100400f54100203684100203a341002005742002007f4200200cc4200200e04200400f54200203644200603a342006005743002007e4300200cc4300200e04300400f54300203634300803a243008005644002007e4400200cc4400200e04400400f54400203624400a03a14400a005645002007e4500300cc4500200e04500400f545002036145004036a4503903a845004005646002007f4600300cc4600200e04600400f546002036046004036b4603703a94600400554700200804700300cc4700200e04700400f54700203604700303aa4700300554800200814800300cc4800200e04800400f548002036048005037048003037e48003038c48003039a4800303a84800500544900200824900200cc4900200e04900400f549002036049005037049003037e49003038c49003039a4900303a84900500544a00200824a00300cc4a00200e04a00400f54a00203604a006036f4a005037d4a005038b4a00503994a00503a74a00600544b00300834b00300cc4b00200e04b00400f54b00203604b00303644b002036f4b00203724b002037d4b00203804b002038b4b002038e4b00203994b002039c4b00203a74b00203aa4b00300554c00300844c00300cc4c00200e04c00400f54c00203604c00303654c003036d4c00303734c003037b4c00303814c00303894c003038f4c00303974c003039d4c00303a54c00303aa4c00300564d00300854d00300cd4d02903604d00303664d00903744d00903824d00903904d009039e4d00903aa4d00300574e00300864e00100ce4e02703604e00303684e00503764e00503844e00503924e00503a04e00503aa4e00300584f00203604f00303aa4f00300585000303605000303aa5000300595100303605100303aa51003005a5200303605200303aa52003005b5300303605300303aa53003005b54002030e5400153605400303aa54003005b55002030d5500353605500303aa55003005b56002030e5600353605600303aa56003005b57002030f5700253605700303aa5700300575800903045800203105800253605800403a95800400575900903045900203105900353615900403a859004004a5a002005b5a00200de5a00153045a00203115a00353625a049004a5b002005b5b00200dd5b00353045b00203125b00153635b047004a5c002005b5c00200de5c00353005c00903645c045004a5d00200df5d00253005d00900465e00900e05e00253045e00203595e05b00465f00900e05f00353045f00203595f05b004a6000200e16000353046000203596005b004a6100200e261001504a620020]=],[1]=[=[37511001039711001037412003039612003031913002037413003039613003031914002037314005038614001039514005031915002037315002037515001537615002038515003039515002039715001539815002007f16007031916002037216002037416003537716002038416005039416002039616003539916002007d1700b031917002037117003037417003537717003038417002038717002039317003039617003539917003007b18004008618004031918002037118002037318005537818002038318003038718003039318002039518005539a18002007a1900300881900300d51900700e71900702f819001531919002037019003037319005537819003038219003038819003039219003039519005539a1900300791a00300891a00300d31a00b00e51a00b02f71a00353121a00f03711a00303741a00353771a00303831a00303871a00303931a00303961a00353991a00300781b003008a1b00300d11b00400dc1b00400e31b00400ee1b00402f81b00353121b00f03721b00303751b00153761b00303841b00203871b00203941b00303971b00153981b00300551c00700781c002007b1c001508b1c00200d01c00300de1c00300e21c00300f01c00302f91c00253191c00203731c00503841c00503951c00500531d00b00771d002007a1d002508c1d00200d01d00200df1d00200e21d00200f11d00202fa1d00253191d00203741d00303851d00303961d00300511e004005c1e00400761e00300791e003508c1e00300cf1e00200e01e00300f21e00202fa1e00353191e00203211e00153751e00103861e00103971e00100501f003005e1f00300761f00200791f002508d1f00200cf1f00200e01f00300f21f00202fb1f00353191f00203201f003504f20003005f20003007620002007920002508d2000200cf2000200e02000300f22000202fc20001531920002032120003537320005038420005039520005004e21003006021003007521002007821002508e2100200cf2100200e02100300f221002031921002032221002537221001037321005537821001038321001038421005538921001039421001039521005539a21001004e22002005122001506122002007522002007822002508e2200200d02200200df2200200e22200200f122002032322002537222001037322005537822001038322001038422005538922001039422001039522005539a22001004d23002005023002506223002007523002007823002508e2300200d02300300de2300300e22300300f023003032323003537223001037323005537823001038323001038423005538923001039423001039523005539a23001004c24003004f24003506224003007424002007824002508f2400200d12400400dc2400400e32400400ee24004032424003537224001037324005537824001038324001038424005538924001039424001039524005539a24001004c25002004f25002506325002007425002007825002508f2500200d32500b00e52500b032525001537225001037325005537825001038325001038425005538925001039425001039525005539a25001004c26002004f26002506326002007426002007826002508f2600200ca2602f037226001037326005537826001038326001038426005538926001039426001039526005539a26001004b27002004e27002506427002007427002007927002508f2700200c927031037227001037327005537827001038327001038427005538927001039427001039527005539a27001004b28002004e28002506428002007428002007928002508f2800200c92800200cb2801550e02800400e42801450f828002037228001037328005537828001038328001038428005538928001039428001039528005539a28001004b29002004e29002506429002007429002007929003508f2900200c92900200cb2901550e02900400e42901450f82900202fe29002037229001037329005537829001038329001038429005538929001039429001039529005539a29001004a2a002004e2a00250652a00200742a002007a2a002508f2a00200c92a00200cb2a01550e02a00400e42a01450f82a00202fe2a00203722a00103732a00553782a00103832a00103842a00553892a00103942a00103952a005539a2a001004a2b002004e2b00250652b00200742b002007b2b001508f2b00200a72b00200c92b00200cb2b01550e02b00400e42b01450f82b00202fe2b00203722b00103732b00553782b00103832b00103842b00553892b00103942b00103952b005539a2b001004a2c002004e2c00250652c00200742c002008f2c00200a72c00200c92c00200cb2c01550e02c00400e42c01450f82c00202fe2c00203722c00103732c00553782c00103832c00103842c00553892c00103942c00103952c005539a2c001004a2d002004f2d00250652d00200742d002008f2d00200a72d00200c92d00200cb2d01550e02d00400e42d01450f82d00202fa2d00903722d00103732d00553782d00103832d00103842d00553892d00103942d00103952d005539a2d001004a2e002004f2e00250652e00200752e002008e2e00200972e00200a72e00200c92e03102fa2e00903722e00103732e00553782e00103832e00103842e00553892e00103942e00103952e005539a2e001004a2f002004f2f00350652f00200752f002008e2f00200972f00200a32f00900ca2f02f02fe2f00203722f00103732f00553782f00103832f00103842f00553892f00103942f00103952f005539a2f001004a30002005030002506530002007530002008e3000200973000200a33000900cc3000200e03000400f53000202fe30002036b30037004a31002005131001506531002007631002008d3100200973100200a73100200cc3100200e03100400f53100202fe31002036a31039004a32002006532002007632002008d3200200933200900a73200200cc3200200e03200400f53200203693200303a132003004a33002006533002007633003008c3300300933300900a73300200cc3300200e03300400f53300203683300303a233003004b34002006434002007734002008c3400200973400200cc3400200e03400400f53400203683400203a334002004b35002006435002007835002008b3500200973500200cc3500200e03500400f53500203683500203a335002004b36002006436002007836003008a3600300973600200cc3600200e03600400f53600203683600203a336002004c3700200633700200793700300893700300cc3700200e03700400f53700203683700203a337002004c38002006338002007a3800300883800300cc3800200e03800400f53800203683800203a338002004c39003006239003007b3900400863900400cc3900200e03900400f53900203683900203a339002004d3a00200623a002007d3a00b00cc3a00200e03a00400f53a002033d3a00153683a00203a33a002004e3b00200613b002007f3b00700cc3b00200e03b00400f53b002033c3b00353683b00203a33b002004e3c00300603c00300813c00300cc3c00200e03c00400f53c002033d3c00353683c00203a33c002004f3d003005f3d00300803d00500cc3d00200e03d00400f53d002033e3d00253683d00203a33d00200503e003005e3e00300803e00500cc3e00200e03e00400f53e002033f3e00253683e00203a33e00200513f004005c3f004007f3f00700cc3f00200e03f00400f53f002033f3f00353683f00203a33f00200534000b007e4000900cc4000200e04000400f54000203404000353684000203a34000200554100700824100200cc4100200e04100400f54100203414100153684100203a34100200574200300814200200cc4200200e04200400f54200203644200603a34200600564300500814300200cc4300200e04300400f54300203634300803a24300800564400500804400200cc4400200e04400400f54400203624400a03a14400a00554500700804500200cc4500200e04500400f545002036145004036a4503903a84500400544600900804600200cc4600200e04600400f546002036046004036b4603703a946004005847002007f4700200cc4700200e04700400f54700203604700303aa47003005748002007f4800200cc4800200e04800400f548002036048005037048003037e48003038c48003039a4800303a848005005749002007e4900200cc4900200e04900400f549002036049005037049003037e49003038c49003039a4900303a84900500564a002007e4a00200cc4a00200e04a00400f54a00203604a006036f4a005037d4a005038b4a00503994a00503a74a00600564b002007e4b00300cc4b00200e04b00400f54b00203604b00303644b002036f4b00203724b002037d4b00203804b002038b4b002038e4b00203994b002039c4b00203a74b00203aa4b00300564c002007f4c00300cc4c00200e04c00400f54c00203604c00303654c003036d4c00303734c003037b4c00303814c00303894c003038f4c00303974c003039d4c00303a54c00303aa4c00300554d00200804d00300cd4d02903604d00303664d00903744d00903824d00903904d009039e4d00903aa4d00300554e00200814e00300ce4e02703604e00303684e00503764e00503844e00503924e00503a04e00503aa4e00300544f00200824f00203604f00303aa4f00300545000200825000303605000303aa5000300545100300835100303605100303aa5100300555200300845200303605200303aa5200300565300300855300303605300303aa5300303b45300200575400300865400103605400303aa5400303b45400200585500203605500303aa5500303b45500200585600303605600303aa5600303b45600200595700303605700303aa5700303b057009005a5800303605800403a95800403b058009005b5900302d95900203615900403a85900403b459002005c5a001005d5a00252d95a00203625a04903b45a002005d5b00252d95b00203635b04703b45b002005e5c00252d95c00203055c00153645c045005e5d00351135d00202d55d00903045d003504b5e001505f5e00351135e00202d55e00903055e00353595e05b004a5f00350605f00151135f00202d95f00203065f00253595f05b004b6000351136000202d96000203076000253596005b004c61002510f6100902d961002030761003504d62002510f62009030862003504d63003511363002030963001504e64003511364002004f650015113650020]=]},
    brazil={[0]=[=[02d1100103d311001002d1200103d312001002c1300203d213002002c1400303d214003002b1500403d11500400251601003cb1601000261700e03cc1700603d41700600271800c03cd1800303d61800300281900a00d71900103291900103ce1900303d51900300291a00800d71a00103291a00103cf1a00203d51a00200291b00800d61b00203281b00203cf1b00203d21b00103d41b00300291c00800d61c00303281c00303cf1c00800281d004002e1d00400d51d00403271d00403ce1d00403d41d00400281e00300301e00200cf1e01003211e01003ce1e00303d61e00200281f00100311f00100d01f00600d81f00603221f00e03ce1f00103d71f00100d12000300da2000303232000c00d22100300d92100303242100a00492204d00d32200200d922002032522008036b2204d00482304f00d32300200d62300100d823003032523008036a2304f00482404f00d324008032524008036a2404f004825003004b2504950942500300d22500400d825004032425004032a25004036a25003036d2504953b625003004826003004b2604950942600300d22600300da26002032426003032c26002036a26003036d2604953b626003004827003004b27024506f2700100702702450942700300d22700100db27001032427001032d27001036a27003036d2702453912700103922702453b627003004828003004b28022506d28005007228022509428003036a28003036d28022538f2800503942802253b628003004829003004b29020506b29003007129003007429020509429003036a29003036d29020538d2900303932900303962902053b62900300482a003004b2a01f506a2a00200732a00200752a01f50942a003036a2a003036d2a01f538c2a00203952a00203972a01f53b62a00300482b003004b2b01d50682b00300742b00300772b01d50942b003036a2b003036d2b01d538a2b00303962b00303992b01d53b62b00300482c003004b2c01b50662c00300762c00300792c01b50942c003036a2c003036d2c01b53882c00303982c003039b2c01b53b62c00300482d003004b2d01950642d00300782d003007b2d01950942d003036a2d003036d2d01953862d003039a2d003039d2d01953b62d00300482e003004b2e01750622e003006c2e007007a2e003007d2e01750942e003036a2e003036d2e01753842e003038e2e007039c2e003039f2e01753b62e00300482f003004b2f01650612f002006a2f00b007c2f002007e2f01650942f003036a2f003036d2f01653832f002038c2f00b039e2f00203a02f01653b62f003004830003004b30014505f30003006830004006c30007b07330004007d30003008030014509430003036a30003036d30014538130003038a30004038e30007b39530004039f3000303a23001453b630003004831003004b31012505d31003006731003006a3100bb07531003007f31003008231012509431003036a31003036d31012537f31003038931003038c3100bb3973100303a13100303a43101253b631003004832003004b32010505b3200300663200300693200db07632003008132003008432010509432003036a32003036d32010537d32003038832003038b3200db3983200303a33200303a63201053b632003004833003004b3300f505a3300200653300300683300fb0773300300833300200853300f509433003036a33003036d3300f537c33002038733003038a3300fb3993300303a53300203a73300f53b633003004834003004b3400d505834003006534002006734011b0783400200843400300873400d509434003036a34003036d3400d537a34003038734002038934011b39a3400203a63400303a93400d53b634003004835003004b3500b505635003006435002006635013b0793500200863500300893500b509435003036a35003036d3500b537835003038635002038835013b39b3500203a83500303ab3500b53b635003004836003004b36009505436003006436002006636013b07936002008836003008b36009509436003036a36003036d36009537636003038636002038836013b39b3600203aa3600303ad3600953b636003004837003004b37007505237003006337003006637014b07a37002008a37003008d37007509437003036a37003036d37007537437003038537003038837014b39c3700203ac3700303af3700753b637003004838003004b38006505138002006338008006b3800fb07a38002008c38002008e38006509438003036a38003036d38006537338002038538008038d3800fb39c3800203ae3800203b03800653b638003004839003004b39004504f3900300633900d00703900ab07a39002008d39003009039004509439003036a39003036d3900453713900303853900d03923900ab39c3900203af3900303b23900453b63900300483a003004b3a002504d3a00300633a00200653a005b06a3a00b00753a005b07a3a002008f3a00300923a00250943a003036a3a003036d3a002536f3a00303853a00203873a005b38c3a00b03973a005b39c3a00203b13a00303b43a00253b63a00300483b003004b3b004504f3b00300633b00200653b00ab06f3b00d008d3b00300903b00450943b003036a3b003036d3b00453713b00303853b00203873b00ab3913b00d03af3b00303b23b00453b63b00300483c003004b3c00650513c00200633c00200653c00fb0743c008008c3c002008e3c00650943c003036a3c003036d3c00653733c00203853c00203873c00fb3963c00803ae3c00203b03c00653b63c00300483d003004b3d00750523d00300633d00200653d014b0793d003008a3d003008d3d00750943d003036a3d003036d3d00753743d00303853d00203873d014b39b3d00303ac3d00303af3d00753b63d00300483e003004b3e00950543e00300643e00200663e013b0793e00200883e003008b3e00950943e003036a3e003036d3e00953763e00303863e00203883e013b39b3e00203aa3e00303ad3e00953b63e00300483f003004b3f00b50563f00300643f00200663f013b0793f00200863f00300893f00b50943f003036a3f003036d3f00b53783f00303863f00203883f013b39b3f00203a83f00303ab3f00b53b63f003004840003004b4000d505840003006540002006740011b0784000200844000300874000d509440003036a40003036d4000d537a40003038740002038940011b39a4000203a64000303a94000d53b640003004841003004b4100f505a4100200654100300684100fb0774100300834100200854100f509441003036a41003036d4100f537c41002038741003038a4100fb3994100303a54100203a74100f53b641003004842003004b42010505b4200300664200300694200db0764200300814200300844201050944200301094200102f742001036a42003036d42010537d42003038842003038b4200db3984200303a34200303a64201053b642003004843003004b43012505d43003006743003006a4300bb07543003007f4300300824301250944300301094300102f743001036a43003036d43012537f43003038943003038c4300bb3974300303a14300303a44301253b643003004844003004b44014505f44003006844004006c44007b07344004007d4400300804401450944400301084400202f644002036a44003036d44014538144003038a44004038e44007b39544004039f4400303a24401453b644003004845003004b45016506145002006a4500b007c45002007e4501650944500301084500302f645003036a45003036d45016538345002038c4500b039e4500203a04501653b645003004846003004b46017506246003006c46007007a46003007d4601750944600301074600402f546004036a46003036d46017538446003038e46007039c46003039f4601753b646003004847003004b47019506447003007847003007b4701950944700301014701002ef47010036a47003036d47019538647003039a47003039d4701953b647003004848003004b4801b50664800300764800300794801b50944800301024800e02f04800602f848006036a48003036d4801b538848003039848003039b4801b53b648003004849003004b4901d50684900300744900300774901d50944900301034900c02f14900302fa49003036a49003036d4901d538a4900303964900303994901d53b64900300484a003004b4a01f506a4a00200734a00200754a01f50944a00301044a00a02f24a00302f94a003036a4a003036d4a01f538c4a00203954a00203974a01f53b64a00300484b003004b4b020506b4b00300714b00300744b02050944b00301054b00802f34b00202f94b002036a4b003036d4b020538d4b00303934b00303964b02053b64b00300484c003004b4c022506d4c00500724c02250944c00301054c00802f34c00202f64c00102f84c003036a4c003036d4c022538f4c00503944c02253b64c00300484d003004b4d024506f4d00100704d02450944d00301054d00802f34d008036a4d003036d4d02453914d00103924d02453b64d00300484e003004b4e04950944e00301044e004010a4e00402f24e00402f84e004036a4e003036d4e04953b64e00300484f003004b4f04950944f00301044f003010c4f00202f24f00302fa4f002036a4f003036d4f04953b64f00300485004f010450001010d5000102f25000102fb50001036a5004f00485104f036a5104f00495204d036b5204d0]=],[1]=[=[02d1100103d311001002d1200103d312001002c1300203d213002002c1400303d214003002b1500403d11500400251601003cb16010002617006002e1700603cc1700e00271800300301800303cd1800c002819003002f1900300d71900103291900103ce1900a00291a002002f1a00200d71a00103291a00103cf1a00800291b002002c1b001002e1b00300d61b00203281b00203cf1b00800291c00800d61c00303281c00303cf1c00800281d004002e1d00400d51d00403271d00403ce1d00403d41d00400281e00300301e00200cf1e01003211e01003ce1e00303d61e00200281f00100311f00100d01f00e03221f006032a1f00603ce1f00103d71f00100d12000c032320003032c2000300d22100a032421003032b2100300492204d00d322008032522002032b22002036b2204d00482304f00d323008032523002032823001032a23003036a2304f00482404f00d324008032524008036a2404f004825003004b2504950942500300d22500400d825004032425004032a25004036a25003036d2504953b625003004826003004b2604950942600300d22600300da26002032426003032c26002036a26003036d2604953b626003004827003004b27024506f2700100702702450942700300d22700100db27001032427001032d27001036a27003036d2702453912700103922702453b627003004828003004b28022506d28005007228022509428003036a28003036d28022538f2800503942802253b628003004829003004b29020506b29003007129003007429020509429003036a29003036d29020538d2900303932900303962902053b62900300482a003004b2a01f506a2a00200732a00200752a01f50942a003036a2a003036d2a01f538c2a00203952a00203972a01f53b62a00300482b003004b2b01d50682b00300742b00300772b01d50942b003036a2b003036d2b01d538a2b00303962b00303992b01d53b62b00300482c003004b2c01b50662c00300762c00300792c01b50942c003036a2c003036d2c01b53882c00303982c003039b2c01b53b62c00300482d003004b2d01950642d00300782d003007b2d01950942d003036a2d003036d2d01953862d003039a2d003039d2d01953b62d00300482e003004b2e01750622e003006c2e007007a2e003007d2e01750942e003036a2e003036d2e01753842e003038e2e007039c2e003039f2e01753b62e00300482f003004b2f01650612f002006a2f00b007c2f002007e2f01650942f003036a2f003036d2f01653832f002038c2f00b039e2f00203a02f01653b62f003004830003004b30014505f30003006830004006c30007b07330004007d30003008030014509430003036a30003036d30014538130003038a30004038e30007b39530004039f3000303a23001453b630003004831003004b31012505d31003006731003006a3100bb07531003007f31003008231012509431003036a31003036d31012537f31003038931003038c3100bb3973100303a13100303a43101253b631003004832003004b32010505b3200300663200300693200db07632003008132003008432010509432003036a32003036d32010537d32003038832003038b3200db3983200303a33200303a63201053b632003004833003004b3300f505a3300200653300300683300fb0773300300833300200853300f509433003036a33003036d3300f537c33002038733003038a3300fb3993300303a53300203a73300f53b633003004834003004b3400d505834003006534002006734011b0783400200843400300873400d509434003036a34003036d3400d537a34003038734002038934011b39a3400203a63400303a93400d53b634003004835003004b3500b505635003006435002006635013b0793500200863500300893500b509435003036a35003036d3500b537835003038635002038835013b39b3500203a83500303ab3500b53b635003004836003004b36009505436003006436002006636013b07936002008836003008b36009509436003036a36003036d36009537636003038636002038836013b39b3600203aa3600303ad3600953b636003004837003004b37007505237003006337003006637014b07a37002008a37003008d37007509437003036a37003036d37007537437003038537003038837014b39c3700203ac3700303af3700753b637003004838003004b38006505138002006338008006b3800fb07a38002008c38002008e38006509438003036a38003036d38006537338002038538008038d3800fb39c3800203ae3800203b03800653b638003004839003004b39004504f3900300633900d00703900ab07a39002008d39003009039004509439003036a39003036d3900453713900303853900d03923900ab39c3900203af3900303b23900453b63900300483a003004b3a002504d3a00300633a00200653a005b06a3a00b00753a005b07a3a002008f3a00300923a00250943a003036a3a003036d3a002536f3a00303853a00203873a005b38c3a00b03973a005b39c3a00203b13a00303b43a00253b63a00300483b003004b3b004504f3b00300633b00200653b00ab06f3b00d008d3b00300903b00450943b003036a3b003036d3b00453713b00303853b00203873b00ab3913b00d03af3b00303b23b00453b63b00300483c003004b3c00650513c00200633c00200653c00fb0743c008008c3c002008e3c00650943c003036a3c003036d3c00653733c00203853c00203873c00fb3963c00803ae3c00203b03c00653b63c00300483d003004b3d00750523d00300633d00200653d014b0793d003008a3d003008d3d00750943d003036a3d003036d3d00753743d00303853d00203873d014b39b3d00303ac3d00303af3d00753b63d00300483e003004b3e00950543e00300643e00200663e013b0793e00200883e003008b3e00950943e003036a3e003036d3e00953763e00303863e00203883e013b39b3e00203aa3e00303ad3e00953b63e00300483f003004b3f00b50563f00300643f00200663f013b0793f00200863f00300893f00b50943f003036a3f003036d3f00b53783f00303863f00203883f013b39b3f00203a83f00303ab3f00b53b63f003004840003004b4000d505840003006540002006740011b0784000200844000300874000d509440003036a40003036d4000d537a40003038740002038940011b39a4000203a64000303a94000d53b640003004841003004b4100f505a4100200654100300684100fb0774100300834100200854100f509441003036a41003036d4100f537c41002038741003038a4100fb3994100303a54100203a74100f53b641003004842003004b42010505b4200300664200300694200db0764200300814200300844201050944200301094200102f742001036a42003036d42010537d42003038842003038b4200db3984200303a34200303a64201053b642003004843003004b43012505d43003006743003006a4300bb07543003007f4300300824301250944300301094300102f743001036a43003036d43012537f43003038943003038c4300bb3974300303a14300303a44301253b643003004844003004b44014505f44003006844004006c44007b07344004007d4400300804401450944400301084400202f644002036a44003036d44014538144003038a44004038e44007b39544004039f4400303a24401453b644003004845003004b45016506145002006a4500b007c45002007e4501650944500301084500302f645003036a45003036d45016538345002038c4500b039e4500203a04501653b645003004846003004b46017506246003006c46007007a46003007d4601750944600301074600402f546004036a46003036d46017538446003038e46007039c46003039f4601753b646003004847003004b47019506447003007847003007b4701950944700301014701002ef47010036a47003036d47019538647003039a47003039d4701953b647003004848003004b4801b50664800300764800300794801b509448003010248006010a4800602f04800e036a48003036d4801b538848003039848003039b4801b53b648003004849003004b4901d50684900300744900300774901d509449003010349003010c4900302f14900c036a49003036d4901d538a4900303964900303994901d53b64900300484a003004b4a01f506a4a00200734a00200754a01f50944a00301044a003010b4a00302f24a00a036a4a003036d4a01f538c4a00203954a00203974a01f53b64a00300484b003004b4b020506b4b00300714b00300744b02050944b00301054b002010b4b00202f34b008036a4b003036d4b020538d4b00303934b00303964b02053b64b00300484c003004b4c022506d4c00500724c02250944c00301054c00201084c001010a4c00302f34c008036a4c003036d4c022538f4c00503944c02253b64c00300484d003004b4d024506f4d00100704d02450944d00301054d00802f34d008036a4d003036d4d02453914d00103924d02453b64d00300484e003004b4e04950944e00301044e004010a4e00402f24e00402f84e004036a4e003036d4e04953b64e00300484f003004b4f04950944f00301044f003010c4f00202f24f00302fa4f002036a4f003036d4f04953b64f00300485004f010450001010d5000102f25000102fb50001036a5004f00485104f036a5104f00495204d036b5204d0]=]},
    children={[0]=[=[0480d007006e0d00700460e00b006c0e00b00450f00300480f007504f0f003006b0f003006e0f00750750f00303390f00700431000300461000b505110003006910003006c1000b50771000301081000203371000b00431100200451100d505211002006911002006b1100d50781100201081100203351100403401100400421200200441200f505312002006812002006a1200f507912002010812002033412003034212003004113002004313011505413002006713002006913011507a13002010813002033313003034313003004114002004314011505414002006714002006914011507a14002010814002033214003034414003004015002004215013505515002006615002006815013507b15002010815002033215002033515001534515002035d15007004016002004216013505516002006616002006816013507b16002010816002033116002033416002534616002035b1600b004017002004217013505517002006617002006817013507b1700201011700f03301700303331700353461700303591700403641700400401800200421801350551800200591800b006618002006818013507b1800201011800f033018002033318002534718002035818003036618003004019002004219013505519013006819013507b1900201081900203301900203331900253471900203571900303671900300401a00200421a01150531a017006a1a011507b1a00201081a002032f1a00203321a00253481a00203561a00303681a00300401b00200421b00f50511b00900631b009006c1b00f507b1b00201081b002032f1b00203321b00253481b00203561b00203591b00153691b00203b51b00100411c00200431c00d50501c00600671c006006d1c00d507a1c00201081c002032f1c00203321c00253481c00203551c00203581c002536a1c00203b51c00100411d00200431d00b504e1d00600691d006006f1d00b507a1d00201081d002032e1d00203321d00253491d00203541d00303571d003536a1d00303b41d00300421e00200441e009504d1e005006b1e00500701e00950791e00200be1e01c01081e002032e1e00203321e00253491e00203541e00203571e002536b1e00203b41e00300431f00200451f007504c1f004006d1f00400711f00750781f00200bd1f01e032e1f00203321f00253491f00203541f00203571f002536b1f00203b31f004004320003004620005504b20004006e2000400722000550772000300bc2000200da20002032e20002033320002534920002035320002035620002536c2000203b32000203b620002004521003004821002504a21004006f2100400732100250752100300bc2100200da21002032e21002033321002534921002035321002035621002536c2100203b32100203b62100200462200700702200700bc2200200da22002032e22002033322003534922002035322002035622002536c2200203b22200203b62200200482300400712300400bc2300200da23002032e23002033423002534923002035223002035623002536d2300203b22300203b72300200482400400542400300662400300712400400bc2400200da24002032e24002033524001534924002035224002035624002536d2400203b12400203b72400200482500300532500500652500500722500300bc2500200da25002032e25002034925002035225002035625002536d2500203b12500203b82500200482600300522600700642600700722600300bc2600200c926001a0ca2600150cb2600120cc2600100cd2600120ce2600150cf2600190da26002032e26002034926002035226002035726002536d2600203b02600203b82600200472700300522700700642700700732700300bc2700200c727001d0c82700130c92700700d02700120d127001a0da27002032f27002034827002035227002035727002536d2700203b02700203b82700200472800300522800700642800700732800300bc2800200c628001d0c72800110c82800400cc2800120cd2800110ce2800400d22800180da28002032f28002034828002035228002035728003536d2800203b02800203b92800200472900300532900500652900500732900300bc2900200c62900130c72900200c92900120ca29001b0ce29001d0cf2900160d02900300d329001b0da29002032f29002034829002035229002035829002536d2900203af2900203b92900200462a00300542a00300662a00300742a00300bc2a00200c52a00180c62a00200c82a00130c92a001e0d02a00190d12a00240d32a00170da2a00203302a00203472a00203522a00203592a001536d2a00203af2a00203b92a00200462b00300742b00300bc2b00200c52b00110c62b00200c82b001c0da2b00203302b00203472b00203522b002036d2b00203ae2b00203ba2b00200462c00300742c00300bc2c00200c42c001c0c52c00200c72c00130da2c00203302c00303462c00303522c002036d2c00203ae2c00203ba2c00200462d00300742d00300bc2d00200c42d001a0c52d00200c72d00160da2d00203312d00203462d00203532d002036c2d002039b2d01403bb2d01400462e003005a2e00900742e00300bc2e00200c42e001a0c52e00200c72e00160da2e00203322e00203452e00203532e002036c2e002039c2e00303cb2e00300462f00300582f00d00742f00300bc2f00200c42f001c0c52f00200c72f00130da2f00203322f00303442f00303532f002036c2f002039e2f00303c92f003004630003005630004005a30003505d3000300603000350633000400743000300bc3000200c53000110c63000200c830001b0da30002033330003034330003035430002036b30002039f3000303c830003004631003005531003005831004505c3100500613100450653100300743100300bc3100200c53100170c63100200c83100120c931001e0d03100190d13100260d33100180da31002033431003034231003035431002036b3100203a03100303c731003004732003005432002005632005505b3200700623200550673200200733200300bc3200200c532001e0c63200120c73200200c93200110ca32001a0ce32001d0cf3200150d03200300d332001b0da32002033532004034032004035432003036a3200303a13200303c632003004733003005333002005533006505b3300700623300650683300200733300300bc3300200c633001c0c73300110c83300400cc3300130cd3300110ce3300400d23300170da3300203373300b035533002036a3300203a33300303c433003004734003005234002005434007505b3400700623400750693400200733400300bc3400200c734001d0c83400130c93400800d13400190da3400203393400703563400203693400203a43400303c334003004835003005235002005435008505c3500500613500850693500200723500300bc3500200c935001a0ca3500150cb3500120cc3500100cd3500110ce3500130cf3500180d035001e0da35002033b3500303563500303683500303a53500303c235003004836003005236002005436009505d3600300603600950693600200723600300bc3600200da36002033a3600503573600303673600303a63600303c13600300483700400523700200543701550693700200713700400bc3700200da37002033a3700503583700303663700303a83700303bf3700300493800300523800200543801550693800200713800300bc3800200da3800203393800703593800403643800403a93800303be38003004a3900300533900200553901350683900200703900300bc3900200da39002033839009035b3900b03aa3900203be39002004a3a00400543a00200563a01150673a002006f3a00400bc3a00200da3a002033c3a002035d3a00703aa3a00203be3a002004b3b00400553b00300583b00d50653b003006e3b00400bc3b00200da3b002033b3b002035f3b00303a93b00203bf3b002004c3c00400563c004005a3c00950633c004006d3c00400bd3c01e033b3c002035e3c00503a93c00203bf3c002004d3d00500583d00d006b3d00500be3d01c033a3d002035e3d00503a93d00203bf3d002004e3e006005a3e00900693e006033a3e002035d3e00703a93e00203bf3e00200503f00600673f006033a3f002035c3f00903a83f00203c03f00200514000900634000903394000203604000203a84000203b44000103b64000103c04000200534101700ad4101c00d04101c033941002035f4100203a84100203b24100603c04100200564201100ac4201e00cf4201e033842002035f4200203a84200103b14200303b74200303c14200100594300b00ab4300200c94300200ce4300200ec43002033843002035e4300203a74300203af4300403b84300303c14300200ab4400200c94400200ce4400200ec44002033844003035e4400203a74400203ae4400303ba4400303c14400200ab4500200c94500200ce4500200ec45002033945003035e4500203a74500203ac4500403bb4500303c14500200574600500604600500ab4600200c94600200ce4600200ec46002033a46003035d4600203a64600203aa4600403bd4600303c246002005647007005f4700700ab4700200c94700200ce4700200ec47002033b47003035d4700203a64700203a94700303be4700303c247002005548003005848003505b4800600614800350644800300ab4800200c94800200ce4800200ec48002033c48002035c4800203a64800503c048004005549002005749005505c4900400604900550654900200ab4900200b94900160ba4900200bc49001e0c94900200ce4900200d94900160da4900400de4900110df4900140e049001a0ec49002033c49003035c4900203a64900303c14900300554a00200574a005505c4a00400604a00550654a00200ab4a00200b84a001e0b94a00110ba4a00200bc4a00180c94a00200ce4a00200d94a00160da4a00700e14a00180ec4a002033d4a003035c4a00303a54a00303c34a00200554b00200574b006505d4b002005f4b00650654b00200ab4b00200b84b00190b94b00300bc4b00120c94b00200ce4b00200d94b00160da4b00200dc4b00210de4b00400e24b001d0ec4b002033e4b003035d4b00303a54b00103c44b00100554c00200574c00e50654c00200ab4c00200b84c00130b94c00400bd4c001b0c94c00200ce4c00200d94c00160da4c00200dc4c001b0de4c001e0df4c00140e04c00200e24c00190ec4c002033f4c003035e4c00300554d00300584d00c50644d00300ab4d00200b74d001c0b84d00200ba4d00140bb4d00200bd4d00150c94d00200ce4d00200d94d00160da4d00200dc4d001b0df4d001a0e04d00200e24d00170ec4d00203404d001035f4d00300564e00300594e00a50634e00300ab4e00200b74e00160b84e00200ba4e001b0bb4e00130bc4e00200be4e001d0c94e00200ce4e00200d94e00160da4e00200dc4e001b0df4e00150e04e00200e24e001a0ec4e00203604e00200574f004005b4f00650614f00400ab4f00200b64f001e0b74f00110b84f00100b94f00110bb4f00180bc4f00200be4f00170c94f00200ce4f00200d94f00160da4f00200dc4f00220de4f00110df4f00200e14f00130e24f001e0ec4f00203604f003005850004005c5000450605000400ab5000200b65000190b75000200b95000160bb50001d0bc5000200be5000110c95000200ce5000200d95000160da5000700e15000190ec50002036150003005a51003005d51002505f5100300ab5100200b65100130b75100200b951001b0bc5100130bd5100200bf51001a0c95100200ce5100200d95100160da5100800e25100160ec51002036251003005a5200800ab5200200b552001c0b65200900bf5200140c95200200ce5200200d95200160da5200200dc52001b0de52001e0df5200190e05200110e15200200e352001c0ec52002036352003005c5300400ab5300200b55300150b65300a00c053001d0c95300200ce5300200d95300160da5300200dc53001b0e05300170e15300200e35300190ec53002036453001005c5400400ab5400200b454001e0b55400300b85400130b95400440bd5400120be5400200c05400170c95400200ce5400200d95400160da5400200dc54001b0e05400180e15400200e35400180ec54002005d5500200ab5500200b45500180b55500200b75500140bd55001d0be5500200c05500110c95500200ce5500200d95500160da5500200dc55001b0df55001e0e05500120e15500200e355001a0ec55002005d5600200ab5600200b45600120b55600200b756001a0be5600130bf5600200c156001a0c95600200ce5600200d95600160da5600200dc5600130dd5600140de5600130df5600300e25600120e356001e0ec5600200ab5700200b357001b0b45700200b65700110be5700190bf5700200c15700140c95700200ce5700200d95700160da5700700e15700110e257001d0ec5700200ab5800200b35800150b45800200b65800170be58001e0bf5800110c05800200c258001c0c95800200ce5800200d95800160da5800400de5800110df5800130e05800170e158001d0ec5800200ab5900200c95900200ce5900200ec5900200ab5a00200c95a00200ce5a00200ec5a00200ab5b00200c95b00200ce5b00200ec5b00200ab5c00200c95c00200ce5c00200ec5c00200ab5d00200c95d00200ce5d00200ec5d00200ab5e00200c95e00200ce5e00200ec5e00200ac5f01e00cf5f01e00ad6001c00d06001c0]=],[1]=[=[0480d007006e0d00700460e00b006c0e00b00450f00300480f007504f0f003006b0f003006e0f00750750f00300431000300461000b505110003006910003006c1000b50771000301081000200431100200451100d505211002006911002006b1100d50781100201081100200421200200441200f505312002006812002006a1200f507912002010812002004113002004313011505413002006713002006913011507a13002010813002004114002004314011505414002006714002006914011507a14002010814002004015002004215013505515002006615002006815013507b15002010815002033915007004016002004216013505516002006616002006816013507b1600201081600203371600b004017002004217013505517002006617002006817013507b1700201011700f03351700403401700400401800200421801350551800200591800b006618002006818013507b1800201011800f033418003034218003004019002004219013505519013006819013507b1900201081900203331900303431900300401a00200421a01150531a017006a1a011507b1a00201081a00203321a00303441a00300401b00200421b00f50511b00900631b009006c1b00f507b1b00201081b00203321b00203351b00153451b002035d1b00703b51b00100411c00200431c00d50501c00600671c006006d1c00d507a1c00201081c00203311c00203341c00253461c002035b1c00b03b51c00100411d00200431d00b504e1d00600691d006006f1d00b507a1d00201081d00203301d00303331d00353461d00303591d00403641d00403b41d00300421e00200441e009504d1e005006b1e00500701e00950791e00200be1e01c01081e00203301e00203331e00253471e00203581e00303661e00303b41e00300431f00200451f007504c1f004006d1f00400711f00750781f00200bd1f01e03301f00203331f00253471f00203571f00303671f00303b31f004004320003004620005504b20004006e2000400722000550772000300bc2000200da20002032f2000203322000253482000203562000303682000303b320005004521003004821002504a21004006f2100400732100250752100300bc2100200da21002032f2100203322100253482100203562100203592100153692100203b32100500462200700702200700bc2200200da22002032f22002033222002534822002035522002035822002536a2200203b22200600482300400712300400bc2300200da23002032e23002033223002534923002035423003035723003536a2300303b22300700482400400542400300662400300712400400bc2400200da24002032e24002033224002534924002035424002035724002536b2400203b12400800482500300532500500652500500722500300bc2500200da25002032e25002033225002534925002035425002035725002536b2500203b12500900482600300522600700642600700722600300bc2600200c926001a0ca2600150cb2600120cc2600100cd2600120ce2600150cf2600190da26002032e26002033326002534926002035326002035626002536c2600203b02600a00472700300522700700642700700732700300bc2700200c727001d0c82700130c92700700d02700120d127001a0da27002032e27002033327002534927002035327002035627002536c2700203b02700a00472800300522800700642800700732800300bc2800200c628001d0c72800110c82800400cc2800120cd2800110ce2800400d22800180da28002032e28002033328003534928002035328002035628002536c2800203b02800b00472900300532900500652900500732900300bc2900200c62900130c72900200c92900120ca29001b0ce29001d0cf2900160d02900300d329001b0da29002032e29002033429002534929002035229002035629002536d2900203af2900c00462a00300542a00300662a00300742a00300bc2a00200c52a00180c62a00200c82a00130c92a001e0d02a00190d12a00240d32a00170da2a002032e2a00203352a00153492a00203522a00203562a002536d2a00203af2a00c00462b00300742b00300bc2b00200c52b00110c62b00200c82b001c0da2b002032e2b00203492b00203522b00203562b002536d2b00203ae2b00e00462c00300742c00300bc2c00200c42c001c0c52c00200c72c00130da2c002032e2c00203492c00203522c00203572c002536d2c00203ae2c00e00462d00300742d00300bc2d00200c42d001a0c52d00200c72d00160da2d002032f2d00203482d00203522d00203572d002536d2d002039b2d03400462e003005a2e00900742e00300bc2e00200c42e001a0c52e00200c72e00160da2e002032f2e00203482e00203522e00203572e003536d2e002039c2e03200462f00300582f00d00742f00300bc2f00200c42f001c0c52f00200c72f00130da2f002032f2f00203482f00203522f00203582f002536d2f002039e2f02e004630003005630004005a30003505d3000300603000350633000400743000300bc3000200c53000110c63000200c830001b0da30002033030002034730002035230002035930001536d30002039f3002c004631003005531003005831004505c3100500613100450653100300743100300bc3100200c53100170c63100200c83100120c931001e0d03100190d13100260d33100180da31002033031002034731002035231002036d3100203a03102a004732003005432002005632005505b3200700623200550673200200733200300bc3200200c532001e0c63200120c73200200c93200110ca32001a0ce32001d0cf3200150d03200300d332001b0da32002033032003034632003035232002036d3200203a132028004733003005333002005533006505b3300700623300650683300200733300300bc3300200c633001c0c73300110c83300400cc3300130cd3300110ce3300400d23300170da33002033133002034633002035333002036c3300203a333024004734003005234002005434007505b3400700623400750693400200733400300bc3400200c734001d0c83400130c93400800d13400190da34002033234002034534002035334002036c3400203a434022004835003005235002005435008505c3500500613500850693500200723500300bc3500200c935001a0ca3500150cb3500120cc3500100cd3500110ce3500130cf3500180d035001e0da35002033235003034435003035335002036c3500203a535020004836003005236002005436009505d3600300603600950693600200723600300bc3600200da36002033336003034336003035436002036b3600203a63601e00483700400523700200543701550693700200713700400bc3700200da37002033437003034237003035437002036b3700203a83701a00493800300523800200543801550693800200713800300bc3800200da38002033538004034038004035438003036a3800303a938018004a3900300533900200553901350683900200703900300bc3900200da3900203373900b035539002036a3900203aa39016004a3a00400543a00200563a01150673a002006f3a00400bc3a00200da3a00203393a00703563a00203693a00203aa3a016004b3b00400553b00300583b00d50653b003006e3b00400bc3b00200da3b002033b3b00303563b00303683b00303a93b018004c3c00400563c004005a3c00950633c004006d3c00400bd3c01e033a3c00503573c00303673c00303a93c018004d3d00500583d00d006b3d00500be3d01c033a3d00503583d00303663d00303a93d018004e3e006005a3e00900693e00603393e00703593e00403643e00403a93e01800503f00600673f00603383f009035b3f00b03a83f01a005140009006340009033c40002035d4000703a84001a00534101700ad4101c00d04101c033b41002035f4100303a84101a00564201100ac4201e00cf4201e033b42002035e4200503a84200c03b74200b00594300b00ab4300200c94300200ce4300200ec43002033a43002035e4300503a74300c03b84300b00ab4400200c94400200ce4400200ec44002033a44002035d4400703a74400a03ba4400900ab4500200c94500200ce4500200ec45002033a45002035c4500903a74500903bb4500800574600500604600500ab4600200c94600200ce4600200ec4600203394600203604600203a64600803bd46007005647007005f4700700ab4700200c94700200ce4700200ec47002033947002035f4700203a64700603be47006005548003005848003505b4800600614800350644800300ab4800200c94800200ce4800200ec48002033848002035f4800203a64800503c048004005549002005749005505c4900400604900550654900200ab4900200b94900160ba4900200bc49001e0c94900200ce4900200d94900160da4900400de4900110df4900140e049001a0ec49002033849002035e4900203a64900303c14900300554a00200574a005505c4a00400604a00550654a00200ab4a00200b84a001e0b94a00110ba4a00200bc4a00180c94a00200ce4a00200d94a00160da4a00700e14a00180ec4a00203384a003035e4a00203a54a00303c34a00200554b00200574b006505d4b002005f4b00650654b00200ab4b00200b84b00190b94b00300bc4b00120c94b00200ce4b00200d94b00160da4b00200dc4b00210de4b00400e24b001d0ec4b00203394b003035e4b00203a54b00103c44b00100554c00200574c00e50654c00200ab4c00200b84c00130b94c00400bd4c001b0c94c00200ce4c00200d94c00160da4c00200dc4c001b0de4c001e0df4c00140e04c00200e24c00190ec4c002033a4c003035d4c00200554d00300584d00c50644d00300ab4d00200b74d001c0b84d00200ba4d00140bb4d00200bd4d00150c94d00200ce4d00200d94d00160da4d00200dc4d001b0df4d001a0e04d00200e24d00170ec4d002033b4d003035d4d00200564e00300594e00a50634e00300ab4e00200b74e00160b84e00200ba4e001b0bb4e00130bc4e00200be4e001d0c94e00200ce4e00200d94e00160da4e00200dc4e001b0df4e00150e04e00200e24e001a0ec4e002033c4e002035c4e00200574f004005b4f00650614f00400ab4f00200b64f001e0b74f00110b84f00100b94f00110bb4f00180bc4f00200be4f00170c94f00200ce4f00200d94f00160da4f00200dc4f00220de4f00110df4f00200e14f00130e24f001e0ec4f002033c4f003035c4f002005850004005c5000450605000400ab5000200b65000190b75000200b95000160bb50001d0bc5000200be5000110c95000200ce5000200d95000160da5000700e15000190ec50002033d50003035c50003005a51003005d51002505f5100300ab5100200b65100130b75100200b951001b0bc5100130bd5100200bf51001a0c95100200ce5100200d95100160da5100800e25100160ec51002033e51003035d51003005a5200800ab5200200b552001c0b65200900bf5200140c95200200ce5200200d95200160da5200200dc52001b0de52001e0df5200190e05200110e15200200e352001c0ec52002033f52003035e52003005c5300400ab5300200b55300150b65300a00c053001d0c95300200ce5300200d95300160da5300200dc53001b0e05300170e15300200e35300190ec53002034053001035f53003005c5400400ab5400200b454001e0b55400300b85400130b95400440bd5400120be5400200c05400170c95400200ce5400200d95400160da5400200dc54001b0e05400180e15400200e35400180ec54002036054002005d5500200ab5500200b45500180b55500200b75500140bd55001d0be5500200c05500110c95500200ce5500200d95500160da5500200dc55001b0df55001e0e05500120e15500200e355001a0ec55002036055003005d5600200ab5600200b45600120b55600200b756001a0be5600130bf5600200c156001a0c95600200ce5600200d95600160da5600200dc5600130dd5600140de5600130df5600300e25600120e356001e0ec5600203615600300ab5700200b357001b0b45700200b65700110be5700190bf5700200c15700140c95700200ce5700200d95700160da5700700e15700110e257001d0ec5700203625700300ab5800200b35800150b45800200b65800170be58001e0bf5800110c05800200c258001c0c95800200ce5800200d95800160da5800400de5800110df5800130e05800170e158001d0ec5800203635800300ab5900200c95900200ce5900200ec5900203645900100ab5a00200c95a00200ce5a00200ec5a00200ab5b00200c95b00200ce5b00200ec5b00200ab5c00200c95c00200ce5c00200ec5c00200ab5d00200c95d00200ce5d00200ec5d00200ab5e00200c95e00200ce5e00200ec5e00200ac5f01e00cf5f01e00ad6001c00d06001c0]=]},
    halloween={[0]=[=[2d10a001031f0a00102d10b003031d0b00302d20c00502f20c00102fe0c001031a0c00502d20d00702f20d00202fd0d00203180d00702d20e00a02f10e00402fc0e00403150e00a02d30f00b02f10f00502fb0f00503130f00b02d31000e02f01000602fb1000603101000e02d31101202f01100702fa11007030c1101202d41201402ef1200902f91200903091201400781300102d41301802ef1301303051301803b31300100741400502d51404703af14005006f1500a02d51504703aa1500a006d16001006f1600a02d516047032c1601303a81600103aa1600a006d1700702d617045032a1701703a817007006c1800402d61804503291801903a718004006c1900400bd19001010b1900102d619045032719005033f1900503a719004006b1a00400bd1a00301091a00302d71a04303261a00503401a00503a61a004006b1b00400be1b00500de1b00100ea1b00101061b00502d71b00902e31b02b03111b00903241b00503421b00503a61b004006a1c00400be1c00700de1c00200e91c00201041c00702d71c00702e41c02903131c00703231c00503431c00503a51c004006a1d00400be1d00a00dd1d00400e81d00401011d00a02d81d00302e41d02903161d00303211d00503451d00503a51d00400691e00400bf1e00b00dd1e00500e71e00500ff1e00b02d81e00102e51e02703181e00103211e00403461e00403a41e00400691f00400bf1f00e00dc1f00600e71f00600fc1f00e02e61f02503201f00403471f00403a41f00400682000400bf2001200dc2000700e62000700f82001202e72002303202000303482000303a32000400682100400c02101400db2100900e52100900f52101402e72102303202100303482100303a32100400572200700662200700752200700c02201800db2201300f12201802e82200e02fb2200e031f2200403482200403922200703a12200703b02200700542300d00632300d00722300d00c12304702e92300b02fd2300b031f23003034923003038f2300d039e2300d03ad2300d005224005005724007505e24008006624007506d24008007524007507c2400500c12404702ea24007030024007031f24003034924003038d2400503922400753992400803a12400753a82400803b02400753b72400500502500400542500b505f2500400632500d50702500400742500b507f2500400c12504702ea25005030225005031f25003034925003038b25004038f2500b539a25004039e2500d53ab2500403af2500b53ba25004004f2600300522600c505e2600300612601150722600300752600c50812600300c22604502eb26001030526001031e26003034a26003038a26003038d2600c539926003039c2601153ad2600303b02600c53bc26003004e2700300512700c505d2700300602701350732700300762700c50822700300c227045031e27003034a27003038927003038c2700c539827003039b2701353ae2700303b12700c53bd27003004d28002004f2800d505c28003005f2801550742800300772800d50842800200c228045031e28003034a28003038828002038a2800d539728003039a2801553af2800303b22800d53bf28002004c29002004e2900d505b29004005f2901550742900400782900d50852900200c329043031d29004032b29003033d29003034a2900403872900203892900d539629004039a2901553af2900403b32900d53c029002004b2a003004e2a00c505a2a003005e2a00200602a01350732a00200762a00300792a00c50852a00300c32a00900cf2a02b00fd2a009031d2a003032a2a005033c2a005034b2a00303862a00303892a00c53952a00303992a002039b2a01353ae2a00203b12a00303b42a00c53c02a003004b2b002004d2b00d505a2b003005e2b00200602b01350732b00200762b00300792b00d50862b00200c32b00700d02b02900ff2b007031d2b00303292b007033b2b007034b2b00303862b00203882b00d53952b00303992b002039b2b01353ae2b00203b12b00303b42b00d53c12b002004a2c002004c2c00d50592c003005f2c00200612c01150722c00200772c003007a2c00d50872c00200c42c00300d02c02901022c003031c2c00403292c007033b2c007034b2c00403852c00203872c00d53942c003039a2c002039c2c01153ad2c00203b22c00303b52c00d53c22c00200492d003004c2d00c50582d004005f2d00200612d01150722d00200772d004007b2d00c50872d00300c42d00100d12d02701042d001031c2d00303282d009033a2d009034c2d00303842d00303872d00c53932d004039a2d002039c2d01153ad2d00203b22d00403b62d00c53c22d00300492e002004b2e00d50582e00300602e00200622e00f50712e00200782e003007b2e00d50882e00200d22e025031c2e00303282e009033a2e009034c2e00303842e00203862e00d53932e003039b2e002039d2e00f53ac2e00203b32e00303b62e00d53c32e00200482f003004b2f00c50572f00400602f00200622f00f50712f00200782f004007c2f00c50882f00300d32f023031c2f00303282f009033a2f009034c2f00303832f00303862f00c53922f004039b2f002039d2f00f53ac2f00203b32f00403b72f00c53c32f003004830002004a3000d50573000300613000200633000d507030002007930003007c3000d50893000200d330023031c30003032830009033a30009034c3000303833000203853000d539230003039c30002039e3000d53ab3000203b43000303b73000d53c430002004831002004a3100d50573100c00633100d50703100c007c3100d50893100200d43100e00e73100e031c31003032831009033a31009034c3100303833100203853100d53923100c039e3100d53ab3100c03b73100d53c43100200473200200493200d50563200e00643200b506f3200e007d3200d508a3200200d53200b00e93200b031c32003032832009033a32009034c3200303823200203843200d53913200e039f3200b53aa3200e03b83200d53c53200200473300200493300d505633002005833023507b33002007d3300d508a3300200d63300700ec33007031c33003032933007033b33007034c3300303823300203843300d53913300203933302353b63300203b83300d53c53300200473400200493400d505634002005834023507b34002007d3400d508a3400200d63400500ee34005031c34003032934007033b34007034c3400303823400203843400d53913400203933402353b63400203b83400d53c53400200473500200493500d505635002005835023507b35002007d3500d508a3500200d73500100f135001031c35003032a35005033c35005034c3500303823500203843500d53913500203933502353b63500203b83500d53c53500200463600200483600d505536002005736025507c36002007e3600d508b36002031c36003032b36003033d36003034c3600303813600203833600d53903600203923602553b73600203b93600d53c63600200463700200483700d505537002005737025507c37002007e3700d508b37002031c37003034c3700303813700203833700d53903700203923702553b73700203b93700d53c63700200463800200483800d505538002005738025507c38002007e3800d508b38002031c38003034c3800303813800203833800d53903800203923802553b73800203b93800d53c63800200463900200483900d505539002005739025507c39002007e3900d508b39002031c39003034c3900303813900203833900d53903900203923902553b73900203b93900d53c63900200463a00200483a00d50553a00200573a025507c3a002007e3a00d508b3a002031c3a003034c3a00303813a00203833a00d53903a00203923a02553b73a00203b93a00d53c63a00200463b00200483b00d50553b00200573b025507c3b002007e3b00d508b3b002031c3b00303333b005034c3b00303813b00203833b00d53903b00203923b02553b73b00203b93b00d53c63b00200463c00200483c00d50553c00200573c025507c3c002007e3c00d508b3c002031c3c00303323c007034c3c00303813c00203833c00d53903c00203923c02553b73c00203b93c00d53c63c00200463d00200483d00d50553d00200573d025507c3d002007e3d00d508b3d002031c3d00303313d009034c3d00303813d00203833d00d53903d00203923d02553b73d00203b93d00d53c63d00200463e00200483e00d50553e00200573e025507c3e002007e3e00d508b3e002031c3e00303303e00b034c3e00303813e00203833e00d53903e00203923e02553b73e00203b93e00d53c63e00200463f00200483f00d50553f00200573f025507c3f002007e3f00d508b3f002031c3f00303303f00b034c3f00303813f00203833f00d53903f00203923f02553b73f00203b93f00d53c63f00200464000200484000d505540004005940010506940001006a40010507a40004007e4000d508b40002031c4000303304000b034c4000303814000203834000d53904000403944001053a44000103a54001053b54000403b94000d53c64000200474100200494100d505641005005b4100d506841003006b4100d507841005007d4100d508a41002031c4100303304100b034c4100303824100203844100d53914100503964100d53a34100303a64100d53b34100503b84100d53c54100200474200200494200d505642007005d42009506642007006d42009507642007007d4200d508a42002031c4200303304200b034c4200303824200203844200d53914200703984200953a14200703a84200953b14200703b84200d53c54200200474300200494300d505643005005c43003005f43006506543003006b43003006e43006507443003007843005007d4300d508a43002031c43003033143009034c4300303824300203844300d539143005039743003039a4300653a04300303a64300303a94300653af4300303b34300503b84300d53c54300200474400200494400d505644002005844001505944003005e44003006144002506344004006c44004007044002507244003007744003007a44001507b44002007d4400d508a44002031c44003033244007034c4400303824400203844400d539144002039344001539444003039944003039c44002539e4400403a74400403ab4400253ad4400303b24400303b54400153b64400203b84400d53c544002004845002004a4500d505745002005945001505a45002006045005006e45005007745002007945001507a45002007c4500d508945002031c45003033345005034c4500303834500203854500d539245002039445001539545002039b4500503a94500503b24500203b44500153b54500203b74500d53c445002004846002004a4600d505746002005946001505a46003006246002006f46002007646003007946001507a46002007c4600d508946002031c46003034c4600303834600203854600d539246002039446001539546003039d4600203aa4600203b14600303b44600153b54600203b74600d53c446002004847003004b4700c505747003005a47001505b47003007547003007847001507947003007c4700c508847003031c47003032747001032947001034147001034347001034c4700303834700303864700c53924700303954700153964700303b04700303b34700153b44700303b74700c53c347003004948002004b4800d505848002005a48002505c48002007548002007748002507948002007b4800d508848002031c48003032648002032948002034048002034348002034c4800303844800203864800d53934800203954800253974800203b04800203b24800253b44800203b64800d53c348002004949003004c4900c505849003005b49001505c49003007449003007749001507849003007b4900c508749003031c49003032549008033e49008034c4900303844900303874900c53934900303964900153974900303af4900303b24900153b34900303b64900c53c249003004a4a002004c4a00d50594a002005b4a002505d4a00200744a00200764a00250784a002007a4a00d50874a002031c4a00303234a00503294a005033d4a00503434a005034c4a00303854a00203874a00d53944a00203964a00253984a00203af4a00203b14a00253b34a00203b54a00d53c24a002004b4b002004d4b00d505a4b002005c4b001505d4b01900764b00150774b00200794b00d50864b002031c4b00303224b005032b4b004033c4b00403444b005034c4b00303864b00203884b00d53954b00203974b00153984b01903b14b00153b24b00203b44b00d53c14b002004b4c003004e4c00c505a4c003005d4c001505e4c01700754c00150764c00300794c00c50854c003031c4c00303214c004032c4c004033b4c00403464c004034c4c00303864c00303894c00c53954c00303984c00153994c01703b04c00153b14c00303b44c00c53c04c003004c4d002004e4d00d505b4d002005d4d01950764d00200784d00d50854d002031c4d00303204d004032d4d00503394d00503474d004034c4d00303874d00203894d00d53964d00203984d01953b14d00203b34d00d53c04d002004d4e002004f4e00d505c4e002005e4e01750754e00200774e00d50844e002031c4e007032f4e00403384e00403484e00703884e002038a4e00d53974e00203994e01753b04e00203b24e00d53bf4e002004e4f00300514f00c505d4f00300604f01350734f00300764f00c50824f003031c4f00603304f00403374f00403494f00603894f003038c4f00c53984f003039b4f01353ae4f00303b14f00c53bd4f003004f5000300525000c505e5000300615001150725000300755000c508150003031c50005033150009034a50005038a50003038d5000c539950003039c5001153ad5000303b05000c53bc5000300505100400545100b505f5100400635100d50705100400745100b507f51004031c51003033251007034c51003038b51004038f5100b539a51004039e5100d53ab5100403af5100b53ba51004005252005005752007505e52008006652007506d52008007552007507c52005031c52002033452003034d52002038d5200503925200753995200803a15200753a85200803b05200753b75200500545300d00635300d00725300d031c53001033553001034e53001038f5300d039e5300d03ad5300d00575400700665400700755400703925400703a15400703b0540070]=],[1]=[=[2d100003031d0000302d101006031a0100602d20200703180200702d20300a03150300a02d20400c03130400c02d20500d03120500d02d30600d03110600d02d30700e03100700e02d30800f030f0800f02d309010030e0901002d30a011030d0a01102d40b011030c0b01102d40c01202f20c00102fe0c001030b0c01202d40d01402f20d00202fd0d00203090d01400bd0e001010b0e00102d40e01502f10e00402fc0e00403080e01500bd0f00301090f00302d50f01502f10f00502fb0f00503070f01500bd1000601061000602d51001602f01000602fb1000603061001600be1100701041100702d51101702f01100702fa1100703051101700be1200a01011200a02d51201802ef1200902f91200903041201800781300100be1300c00ff1300c02d61301802ef1301303031301803b31300100741400500be1400d00fe1400d02d61404503af14005006f1500a00bf1500d00fd1500d02d61504503aa1500a006d16001006f1600a00bf1600e00fc1600e02d61604503a81600103aa1600a006d1700700bf1700f00fb1700f02d61704503a817007006c1800400bf1801000fa1801002d71804303a718004006c1900400bf1901100f91901102d71904303a719004006b1a00400c01a01100f81a01102d71a04303a61a004006b1b00400c01b01200de1b00100ea1b00100f71b01202d71b00902e31b02b03111b00903a61b004006a1c00400c01c01400de1c00200e91c00200f51c01402d81c00602e41c02903131c006032c1c01303a51c004006a1d00400c01d01500dd1d00400e81d00400f41d01502d81d00302e41d02903161d003032a1d01703a51d00400691e00400c11e01500dd1e00500e71e00500f31e01502d81e00102e51e02703181e00103291e01903a41e00400691f00400c11f01600dc1f00600e71f00600f21f01602e61f02503271f005033f1f00503a41f00400682000400c12001700dc2000700e62000700f12001702e72002303262000503402000503a32000400682100400c12101800db2100900e52100900f02101802e72102303242100503422100503a32100400572200700662200700752200700c22201800db2201300ef2201802e82200e02fb2200e03232200503432200503922200703a12200703b02200700542300d00632300d00722300d00c22304502e92300b02fd2300b032123005034523005038f2300d039e2300d03ad2300d005224005005724007505e24008006624007506d24008007524007507c2400500c22404502ea24007030024007032124004034624004038d2400503922400753992400803a12400753a82400803b02400753b72400500502500400542500b505f2500400632500d50702500400742500b507f2500400c22504502ea25005030225005032025004034725004038b25004038f2500b539a25004039e2500d53ab2500403af2500b53ba25004004f2600300522600c505e2600300612601150722600300752600c50812600300c22604502eb26001030526001032026003034826003038a26003038d2600c539926003039c2601153ad2600303b02600c53bc26003004e2700300512700c505d2700300602701350732700300762700c50822700300c327043032027003034827003038927003038c2700c539827003039b2701353ae2700303b12700c53bd27003004d28002004f2800d505c28003005f2801550742800300772800d50842800200c328043031f28004034828004038828002038a2800d539728003039a2801553af2800303b22800d53bf28002004c29002004e2900d505b29004005f2901550742900400782900d50852900200c329043031f2900303492900303872900203892900d539629004039a2901553af2900403b32900d53c029002004b2a003004e2a00c505a2a003005e2a00200602a01350732a00200762a00300792a00c50852a00300c32a00900cf2a02b00fd2a009031f2a00303492a00303862a00303892a00c53952a00303992a002039b2a01353ae2a00203b12a00303b42a00c53c02a003004b2b002004d2b00d505a2b003005e2b00200602b01350732b00200762b00300792b00d50862b00200c42b00600d02b02900ff2b006031f2b00303492b00303862b00203882b00d53952b00303992b002039b2b01353ae2b00203b12b00303b42b00d53c12b002004a2c002004c2c00d50592c003005f2c00200612c01150722c00200772c003007a2c00d50872c00200c42c00300d02c02901022c003031e2c003034a2c00303852c00203872c00d53942c003039a2c002039c2c01153ad2c00203b22c00303b52c00d53c22c00200492d003004c2d00c50582d004005f2d00200612d01150722d00200772d004007b2d00c50872d00300c42d00100d12d02701042d001031e2d003034a2d00303842d00303872d00c53932d004039a2d002039c2d01153ad2d00203b22d00403b62d00c53c22d00300492e002004b2e00d50582e00300602e00200622e00f50712e00200782e003007b2e00d50882e00200d22e025031e2e003034a2e00303842e00203862e00d53932e003039b2e002039d2e00f53ac2e00203b32e00303b62e00d53c32e00200482f003004b2f00c50572f00400602f00200622f00f50712f00200782f004007c2f00c50882f00300d32f023031d2f004032b2f003033d2f003034a2f00403832f00303862f00c53922f004039b2f002039d2f00f53ac2f00203b32f00403b72f00c53c32f003004830002004a3000d50573000300613000200633000d507030002007930003007c3000d50893000200d330023031d30003032a30005033c30005034b3000303833000203853000d539230003039c30002039e3000d53ab3000203b43000303b73000d53c430002004831002004a3100d50573100c00633100d50703100c007c3100d50893100200d43100e00e73100e031d31003032931007033b31007034b3100303833100203853100d53923100c039e3100d53ab3100c03b73100d53c43100200473200200493200d50563200e00643200b506f3200e007d3200d508a3200200d53200b00e93200b031c32004032932007033b32007034b3200403823200203843200d53913200e039f3200b53aa3200e03b83200d53c53200200473300200493300d505633002005833023507b33002007d3300d508a3300200d63300700ec33007031c33003032833009033a33009034c3300303823300203843300d53913300203933302353b63300203b83300d53c53300200473400200493400d505634002005834023507b34002007d3400d508a3400200d63400500ee34005031c34003032834009033a34009034c3400303823400203843400d53913400203933402353b63400203b83400d53c53400200473500200493500d505635002005835023507b35002007d3500d508a3500200d73500100f135001031c35003032835009033a35009034c3500303823500203843500d53913500203933502353b63500203b83500d53c53500200463600200483600d505536002005736025507c36002007e3600d508b36002031c36003032836009033a36009034c3600303813600203833600d53903600203923602553b73600203b93600d53c63600200463700200483700d505537002005737025507c37002007e3700d508b37002031c37003032837009033a37009034c3700303813700203833700d53903700203923702553b73700203b93700d53c63700200463800200483800d505538002005738025507c38002007e3800d508b38002031c38003032838009033a38009034c3800303813800203833800d53903800203923802553b73800203b93800d53c63800200463900200483900d505539002005739025507c39002007e3900d508b39002031c39003032939007033b39007034c3900303813900203833900d53903900203923902553b73900203b93900d53c63900200463a00200483a00d50553a00200573a025507c3a002007e3a00d508b3a002031c3a00303293a007033b3a007034c3a00303813a00203833a00d53903a00203923a02553b73a00203b93a00d53c63a00200463b00200483b00d50553b00200573b025507c3b002007e3b00d508b3b002031c3b003032a3b005033c3b005034c3b00303813b00203833b00d53903b00203923b02553b73b00203b93b00d53c63b00200463c00200483c00d50553c00200573c025507c3c002007e3c00d508b3c002031c3c003032b3c003033d3c003034c3c00303813c00203833c00d53903c00203923c02553b73c00203b93c00d53c63c00200463d00200483d00d50553d00200573d025507c3d002007e3d00d508b3d002031c3d003034c3d00303813d00203833d00d53903d00203923d02553b73d00203b93d00d53c63d00200463e00200483e00d50553e00200573e025507c3e002007e3e00d508b3e002031c3e003034c3e00303813e00203833e00d53903e00203923e02553b73e00203b93e00d53c63e00200463f00200483f00d50553f00200573f025507c3f002007e3f00d508b3f002031c3f003034c3f00303813f00203833f00d53903f00203923f02553b73f00203b93f00d53c63f00200464000200484000d505540004005940010506940001006a40010507a40004007e4000d508b40002031c40003034c4000303814000203834000d53904000403944001053a44000103a54001053b54000403b94000d53c64000200474100200494100d505641005005b4100d506841003006b4100d507841005007d4100d508a41002031c41003033341005034c4100303824100203844100d53914100503964100d53a34100303a64100d53b34100503b84100d53c54100200474200200494200d505642007005d42009506642007006d42009507642007007d4200d508a42002031c42003033242007034c4200303824200203844200d53914200703984200953a14200703a84200953b14200703b84200d53c54200200474300200494300d505643005005c43003005f43006506543003006b43003006e43006507443003007843005007d4300d508a43002031c43003033143009034c4300303824300203844300d539143005039743003039a4300653a04300303a64300303a94300653af4300303b34300503b84300d53c54300200474400200494400d505644002005844001505944003005e44003006144002506344004006c44004007044002507244003007744003007a44001507b44002007d4400d508a44002031c4400303304400b034c4400303824400203844400d539144002039344001539444003039944003039c44002539e4400403a74400403ab4400253ad4400303b24400303b54400153b64400203b84400d53c544002004845002004a4500d505745002005945001505a45002006045005006e45005007745002007945001507a45002007c4500d508945002031c4500303304500b034c4500303834500203854500d539245002039445001539545002039b4500503a94500503b24500203b44500153b54500203b74500d53c445002004846002004a4600d505746002005946001505a46003006246002006f46002007646003007946001507a46002007c4600d508946002031c4600303304600b034c4600303834600203854600d539246002039446001539546003039d4600203aa4600203b14600303b44600153b54600203b74600d53c446002004847003004b4700c505747003005a47001505b47003007547003007847001507947003007c4700c508847003031c4700303304700b034c4700303834700303864700c53924700303954700153964700303b04700303b34700153b44700303b74700c53c347003004948002004b4800d505848002005a48002505c48002007548002007748002507948002007b4800d508848002031c4800303304800b034c4800303844800203864800d53934800203954800253974800203b04800203b24800253b44800203b64800d53c348002004949003004c4900c505849003005b49001505c49003007449003007749001507849003007b4900c508749003031c49003033149009034c4900303844900303874900c53934900303964900153974900303af4900303b24900153b34900303b64900c53c249003004a4a002004c4a00d50594a002005b4a002505d4a00200744a00200764a00250784a002007a4a00d50874a002031c4a00303324a007034c4a00303854a00203874a00d53944a00203964a00253984a00203af4a00203b14a00253b34a00203b54a00d53c24a002004b4b002004d4b00d505a4b002005c4b001505d4b01900764b00150774b00200794b00d50864b002031c4b00303334b005034c4b00303864b00203884b00d53954b00203974b00153984b01903b14b00153b24b00203b44b00d53c14b002004b4c003004e4c00c505a4c003005d4c001505e4c01700754c00150764c00300794c00c50854c003031c4c003034c4c00303864c00303894c00c53954c00303984c00153994c01703b04c00153b14c00303b44c00c53c04c003004c4d002004e4d00d505b4d002005d4d01950764d00200784d00d50854d002031c4d00303274d00103294d00103414d00103434d001034c4d00303874d00203894d00d53964d00203984d01953b14d00203b34d00d53c04d002004d4e002004f4e00d505c4e002005e4e01750754e00200774e00d50844e002031c4e00303264e00203294e00203404e00203434e002034c4e00303884e002038a4e00d53974e00203994e01753b04e00203b24e00d53bf4e002004e4f00300514f00c505d4f00300604f01350734f00300764f00c50824f003031c4f00303254f008033e4f008034c4f00303894f003038c4f00c53984f003039b4f01353ae4f00303b14f00c53bd4f003004f5000300525000c505e5000300615001150725000300755000c508150003031c50003032350005032950005033d50005034350005034c50003038a50003038d5000c539950003039c5001153ad5000303b05000c53bc5000300505100400545100b505f5100400635100d50705100400745100b507f51004031c51003032251005032b51004033c51004034451005034c51003038b51004038f5100b539a51004039e5100d53ab5100403af5100b53ba51004005252005005752007505e52008006652007506d52008007552007507c52005031c52003032152004032c52004033b52004034652004034c52003038d5200503925200753995200803a15200753a85200803b05200753b75200500545300d00635300d00725300d031c53003032053004032d53005033953005034753004034c53003038f5300d039e5300d03ad5300d005754007006654007007554007031c54007032f5400403385400403485400703925400703a15400703b054007031c55006033055004033755004034955006031c56005033156009034a56005031c57003033257007034c57003031c58002033458003034d58002031c59001033559001034e590010]=]},
    motherb={[0]=[=[3a41100103a31200303a31300303931400103a21400503b51400103921500303a21500203a41500153a51500203b41500303911600503a11600203a31600353a61600203b31600503911700203941700203a01700303a31700353a61700303b31700203b61700203901800303941800303a01800203a21800553a71800203b21800303b618003038f19003039519003039f1900303a21900553a71900303b11900303b71900303901a00303941a00303a01a00303a31a00353a61a00303b21a00303b61a00303911b00203941b00203a11b00303a41b00153a51b00303b31b00203b61b00200581c00903911c00503a21c00503b31c00500551d00f03921d00303a31d00303b41d00300521e01503931e00103a41e00103b51e00100511f00700611f007004f2000600642000603912000503a22000503b320005004e2100500582100800662100503902100103912100553962100103a12100103a22100553a72100103b22100103b32100553b821001004d2200400552200e00682200403902200103912200553962200103a12200103a22200553a72200103b22200103b32200553b822001004c2300400542300400602300400692300403902300103912300553962300103a12300103a22300553a72300103b22300103b32300553b823001004c24003005224004006224004006a2400303902400103912400553962400103a12400103a22400553a72400103b22400103b32400553b824001004b25003005125003006425001006b2500300b02500600c425006033625006034a2500603902500103912500553962500103a12500103a22500553a72500103b22500103b32500553b825001004b26003005126002005b26005006b2600300ae2600a00c22600a03342600a03482600a03902600103912600553962600103a12600103a22600553a72600103b22600103b32600553b826001004a27003005027002005927008006c2700300ac2700300af2700750b62700300c12700300c42700750cb27003033227003033c2700303472700303512700303902700103912700553962700103a12700103a22700553a72700103b22700103b32700553b827001004a28003004f28002005828003006028001006c2800300ab2800300ae2800950b72800400bf2800400c32800950cc28003033128003033d2800403452800403522800303902800103912800553962800103a12800103a22800553a72800103b22800103b32800553b828001004929004004f29002005729002006c2900400aa2900300ad2900c50b92900300be2900300c12900c50cd29003033029003033f2900303442900303532900303902900103912900553962900103a12900103a22900553a72900103b22900103b32900553b82900100492a003004e2a00200572a002006d2a00300a92a00300ac2a00e50ba2a00200be2a00200c02a00e50ce2a003032f2a00303402a00203442a00203542a00303902a00103912a00553962a00103a12a00103a22a00553a72a00103b22a00103b32a00553b82a00100492b003004e2b00200562b002006d2b00300a92b00200ab2b01050bb2b00100be2b00100bf2b01050cf2b002032f2b00203412b00103442b00103552b00203902b00103912b00553962b00103a12b00103a22b00553a72b00103b22b00103b32b00553b82b00100492c003004e2c00200562c002006d2c00300a82c00200aa2c01150bb2c00400bf2c01150d02c002032e2c00203412c00403562c00203902c00103912c00553962c00103a12c00103a22c00553a72c00103b22c00103b32c00553b82c00100492d003004e2d00200562d00200632d002006d2d00300a82d00200aa2d01150bb2d00400bf2d01150d02d002032e2d00203412d00403562d00203902d00103912d00553962d00103a12d00103a22d00553a72d00103b22d00103b32d00553b82d00100492e003004e2e00200562e00200632e002006d2e00300a82e00200aa2e01150bb2e00400bf2e01150d02e002032e2e00203412e00403562e00203902e00103912e00553962e00103a12e00103a22e00553a72e00103b22e00103b32e00553b82e00100492f003004e2f00200572f00200622f002006d2f00300a82f00200aa2f01250bc2f00200be2f01250d02f002032e2f00203422f00203562f00203902f00103912f00553962f00103a12f00103a22f00553a72f00103b22f00103b32f00553b82f001004930004004e30002005730002006230002006830001006c3000400a83000200aa3002650d030002032e30002035630002038930037004a31003004f31002005831003006031003006731002006c3100300a83100200aa3102650d031002032e31002035631002038831039004a32003004f32002005932009006732002006c3200300a83200200aa3202650d032002032e3200203563200203873200303bf32003004b33003005033002005b33005006633002006b3300300a83300200aa3302650d033002032e3300203563300203863300303c033003004b34003005134002006534002006b3400300a93400200ab3402450cf34002032f3400203553400203863400203c134002004c35003005135003006435003006a3500300a93500300ac3502250ce35003032f3500303543500303863500203c135002004c3600400523600400623600400693600400aa3600300ad3602050cd3600303303600303533600303863600203c136002004d3700400543700400603700400683700400ab3700200ad3702050cd3700203313700203533700203863700203c137002004e3800500553800e00663800500ac3800200ae3801e50cc3800203323800203523800203863800203c138002004f3900600583900800643900600ac3900300af3901c50cb3900303323900303513900303863900203c13900200513a00700613a00700ad3a00300b03a01a50ca3a00303333a00303503a00303863a00203c13a00200523b01500ae3b00300b13b01850c93b00303343b003034f3b00303863b00203c13b00200553c00f006e3c00100b03c00200b23c01650c83c00203363c002034e3c00203863c00203c13c00200583d009006c3d00300b13d00100b23d01650c83d00103373d001034e3d00103863d00203c13d002005b3e003006b3e00400b13e00400b53e01050c53e00403373e004034b3e00403863e00203c13e002005b3f00300693f00500b33f00300b63f00e50c43f00303393f003034a3f00303863f00203c13f002005b40003006740004006b40001506c4000200b44000300b74000c50c340003033a4000303494000303864000203c140002005b41003006641003006941003506c4100200b54100300b84100a50c241003033b4100303484100303864100203c141002005b42003006442004006842004506c4200200b74200200b94200850c142002033d4200203474200203824200603c142006005b43003006343003006643006506c4300200b84300100b94300850c143001033e4300103474300103814300803c043008005b44003006144004006544006506b4400200b84400300bb4400450bf44003033e4400303454400303804400a03bf4400a004d45001005b45003005f45004006345008506b4500200ba4500200bc4500250be45002034045002034445002037f4500403884503903c645004004d46002005b4600600614600a506b4600200bb4600100bc4600250be46001034146001034446001037e4600403894603703c746004004d47003005b4700600614700a506b4700200bb47004034147004037e4700303c847003004d48004005b48003006048004006448007506b4800200bb48004034148004037e48005038e48003039c4800303aa4800303b84800303c648005004d49006005b49003006449004006849002506a4900200bc49002034249002037e49005038e49003039c4900303aa4900303b84900303c649005004d4a00200514a003005b4a00300674a00500bc4a00203424a002037e4a006038d4a005039b4a00503a94a00503b74a00503c54a006004d4b00200524b003005b4b003006b4b00100bd4b00103434b001037e4b00303824b002038d4b00203904b002039b4b002039e4b00203a94b00203ac4b00203b74b00203ba4b00203c54b00203c84b003004e4c00100534c003005b4c003037e4c00303834c003038b4c00303914c00303994c003039f4c00303a74c00303ad4c00303b54c00303bb4c00303c34c00303c84c003004e4d00200544d003005b4d003037e4d00303844d00903924d00903a04d00903ae4d00903bc4d00903c84d003004e4e00200554e003005b4e003037e4e00303864e00503944e00503a24e00503b04e00503be4e00503c84e003004e4f00200564f004005b4f003037e4f00303c84f003004e50002005850006037e5000303c850003004e51002005951005037e5100303c851003004e52010037e5200303c852003004e53001005b53003037e5300303c853003005b54003037e5400303c854003005b55003037e5500303c855003005b56003037e5600303c856003005b57003037e5700303c857003005b58003037e5800403c758004005b59003037f5900403c659004005b5a00303805a04903815b04703825c04503775e05b03775f05b03776005b0]=],[1]=[=[3931100103b51100103921200303b41200303921300303b41300303911400503a41400103b31400503911500203931500153941500203a31500303b31500203b51500153b61500203901600203921600353951600203a21600503b21600203b41600353b716002038f1700303921700353951700303a21700203a51700203b11700303b41700353b717003038f1800203911800553961800203a11800303a51800303b11800203b31800553b818002038e1900303911900553961900303a01900303a61900303b01900303b31900553b819003038f1a00303921a00353951a00303a11a00303a51a00303b11a00303b41a00353b71a00303901b00303931b00153941b00303a21b00203a51b00203b21b00303b51b00153b61b00300581c00903911c00503a21c00503b31c00500551d00f03921d00303a31d00303b41d00300521e01503931e00103a41e00103b51e00100511f00700611f007004f2000600642000603912000503a22000503b320005004e2100500582100800662100503902100103912100553962100103a12100103a22100553a72100103b22100103b32100553b821001004d2200400552200e00682200403902200103912200553962200103a12200103a22200553a72200103b22200103b32200553b822001004c2300400542300400602300400692300403902300103912300553962300103a12300103a22300553a72300103b22300103b32300553b823001004c24003005224004006224004006a2400303902400103912400553962400103a12400103a22400553a72400103b22400103b32400553b824001004b25003005125003006425001006b2500300b02500600c425006033625006034a2500603902500103912500553962500103a12500103a22500553a72500103b22500103b32500553b825001004b26003005126002005b26005006b2600300ae2600a00c22600a03342600a03482600a03902600103912600553962600103a12600103a22600553a72600103b22600103b32600553b826001004a27003005027002005927008006c2700300ac2700300b62700300c12700300cb27003033227003033527007533c27003034727003034a2700753512700303902700103912700553962700103a12700103a22700553a72700103b22700103b32700553b827001004a28003004f28002005828003006028001006c2800300ab2800300b72800400bf2800400cc28003033128003033428009533d2800403452800403492800953522800303902800103912800553962800103a12800103a22800553a72800103b22800103b32800553b828001004929004004f29002005729002006c2900400aa2900300b92900300be2900300cd2900303302900303332900c533f2900303442900303472900c53532900303902900103912900553962900103a12900103a22900553a72900103b22900103b32900553b82900100492a003004e2a00200572a002006d2a00300a92a00300ba2a00200be2a00200ce2a003032f2a00303322a00e53402a00203442a00203462a00e53542a00303902a00103912a00553962a00103a12a00103a22a00553a72a00103b22a00103b32a00553b82a00100492b003004e2b00200562b002006d2b00300a92b00200bb2b00100be2b00100cf2b002032f2b00203312b01053412b00103442b00103452b01053552b00203902b00103912b00553962b00103a12b00103a22b00553a72b00103b22b00103b32b00553b82b00100492c003004e2c00200562c002006d2c00300a82c00200bb2c00400d02c002032e2c00203302c01153412c00403452c01153562c00203902c00103912c00553962c00103a12c00103a22c00553a72c00103b22c00103b32c00553b82c00100492d003004e2d00200562d00200632d002006d2d00300a82d00200bb2d00400d02d002032e2d00203302d01153412d00403452d01153562d00203902d00103912d00553962d00103a12d00103a22d00553a72d00103b22d00103b32d00553b82d00100492e003004e2e00200562e00200632e002006d2e00300a82e00200bb2e00400d02e002032e2e00203302e01153412e00403452e01153562e00203902e00103912e00553962e00103a12e00103a22e00553a72e00103b22e00103b32e00553b82e00100492f003004e2f00200572f00200622f002006d2f00300a82f00200bc2f00200d02f002032e2f00203302f01253422f00203442f01253562f00203902f00103912f00553962f00103a12f00103a22f00553a72f00103b22f00103b32f00553b82f001004930004004e30002005730002006230002006830001006c3000400a83000200d030002032e30002033030026535630002038930037004a31003004f31002005831003006031003006731002006c3100300a83100200d031002032e31002033031026535631002038831039004a32003004f32002005932009006732002006c3200300a83200200d032002032e3200203303202653563200203873200303bf32003004b33003005033002005b33005006633002006b3300300a83300200d033002032e3300203303302653563300203863300303c033003004b34003005134002006534002006b3400300a93400200cf34002032f3400203313402453553400203863400203c134002004c35003005135003006435003006a3500300a93500300ce35003032f3500303323502253543500303863500203c135002004c3600400523600400623600400693600400aa3600300cd3600303303600303333602053533600303863600203c136002004d3700400543700400603700400683700400ab3700200cd3700203313700203333702053533700203863700203c137002004e3800500553800e00663800500ac3800200cc3800203323800203343801e53523800203863800203c138002004f3900600583900800643900600ac3900300cb3900303323900303353901c53513900303863900203c13900200513a00700613a00700ad3a00300ca3a00303333a00303363a01a53503a00303863a00203c13a00200523b01500ae3b00300c93b00303343b00303373b018534f3b00303863b00203c13b00200553c00f006e3c00100b03c00200c83c00203363c00203383c016534e3c00203863c00203c13c00200583d009006c3d00300b13d00100c83d00103373d00103383d016534e3d00103863d00203c13d002005b3e003006b3e00400b13e00400c53e00403373e004033b3e010534b3e00403863e00203c13e002005b3f00300693f00500b33f00300c43f00303393f003033c3f00e534a3f00303863f00203c13f002005b40003006740004006b40001506c4000200b44000300c340003033a40003033d4000c53494000303864000203c140002005b41003006641003006941003506c4100200b54100300c241003033b41003033e4100a53484100303864100203c141002005b42003006442004006842004506c4200200b74200200c142002033d42002033f4200853474200203824200603c142006005b43003006343003006643006506c4300200b84300100c143001033e43001033f4300853474300103814300803c043008005b44003006144004006544006506b4400200b84400300bf44003033e4400303414400453454400303804400a03bf4400a004d45001005b45003005f45004006345008506b4500200ba4500200be45002034045002034245002534445002037f4500403884503903c645004004d46002005b4600600614600a506b4600200bb4600100be46001034146001034246002534446001037e4600403894603703c746004004d47003005b4700600614700a506b4700200bb47004034147004037e4700303c847003004d48004005b48003006048004006448007506b4800200bb48004034148004037e48005038e48003039c4800303aa4800303b84800303c648005004d49006005b49003006449004006849002506a4900200bc49002034249002037e49005038e49003039c4900303aa4900303b84900303c649005004d4a00200514a003005b4a00300674a00500bc4a00203424a002037e4a006038d4a005039b4a00503a94a00503b74a00503c54a006004d4b00200524b003005b4b003006b4b00100bd4b00103434b001037e4b00303824b002038d4b00203904b002039b4b002039e4b00203a94b00203ac4b00203b74b00203ba4b00203c54b00203c84b003004e4c00100534c003005b4c003037e4c00303834c003038b4c00303914c00303994c003039f4c00303a74c00303ad4c00303b54c00303bb4c00303c34c00303c84c003004e4d00200544d003005b4d003037e4d00303844d00903924d00903a04d00903ae4d00903bc4d00903c84d003004e4e00200554e003005b4e003037e4e00303864e00503944e00503a24e00503b04e00503be4e00503c84e003004e4f00200564f004005b4f003037e4f00303c84f003004e50002005850006037e5000303c850003004e51002005951005037e5100303c851003004e52010037e5200303c852003004e53001005b53003037e5300303c853003005b54003037e5400303c854003005b55003037e5500303c855003005b56003037e5600303c856003005b57003037e5700303c857003005b58003037e5800403c758004005b59003037f5900403c659004005b5a00303805a04903815b04703825c04503775e05b03775f05b03776005b0]=]},
}
local FESTIVE_MINI={
    reveillon=[=[0aa0100100070200100aa02001001f0300100ad0300100b103001000704001000a04002000f04001001f0400100ad04001000a05001001e0500300390500100af0500100c205001000506001000a06001000d06001001f0600100390600200a50600100ae0600100bf0600200c30600100dc06001000607001000c0700100a70700200bf0700100dc07002000108001001b08001002308001003608002003908001003b0800200ac0800100bf0800100c40800100dd08001000409002001a09001001d09002002009002002409001003709001004d09004005909001005c09001006909001007f0900100840900100af0900200c20900300090a001001a0a001001f0a00100240a00100390a002004d0a00400590a002005c0a00100690a002007f0a00200840a00100b20a00200c00a00600cf0a00200d20a00300d80a00300dc0a00200df0a003000d0b00100190b002001f0b00200250b00100390b001004d0b00200530b00400590b002005c0b001005e0b00400680b003006e0b00500760b003007f0b00300840b00100880b003008d0b00100910b00200940b00400a90b00100ab0b00100c10b00600cf0b00100d40b00100da0b001000f0c00100110c00100190c003001e0c00100200c00100230c003004d0c00200520c00600590c004005e0c00400680c004006e0c00600750c005007f0c00300840c00100870c005008d0c00200910c00100930c00600ab0c00100ad0c00100c10c00800cf0c00100d40c00100060d001000c0d00100190d001001b0d00400200d006004d0d00400520d00200560d00200590d00400600d00200670d002006a0d002006e0d00200720d00200750d00100790d002007f0d00100810d00200840d00100870d001008b0d002008e0d00100900d00200930d00200970d00200a70d00100ab0d00100ad0d00100c10d00800cf0d00200d40d00100dc0d00200050e00100080e001000a0e001000d0e00100190e00500210e00100230e00100250e001004d0e00200520e00600590e004005f0e00200670e006006e0e00200720e00400790e002007f0e00100820e00300870e001008b0e002008e0e00400930e00100980e00100ba0e00100c00e00a00cf0e00600dc0e00100080f00100190f002001c0f00200210f00300250f001004d0f00200520f00200570f00100590f004005e0f00200670f003006b0f002006e0f00200720f00200750f00100790f002007f0f00100820f00300870f002008b0f002008e0f00300930f00200970f00200ad0f00200ba0f00200c00f00a00cf0f00100d20f002000310001000710001001910005002210004004d10002005310005005910004005e10004006610002006c10001006e10002007210002007510005007f10001008310002008710005008f1000200941000400c01000700ca1000100cf1000300d310001001a1100200231100200541100200601100200771100200841100100891100200951100200c11100400ca1100100cf11005000b12001001a1200100241200100c11200200c61200100cb1200100d01200300191300100251300100431300200c11300100c61300100ca1300200d01300200191400100251400100431400200c21400100c81400500d01400100161500400251500100431500100c21500100c61500700d01500100181600200241600300c31600800d01600100231700100c31700600ce1700300c41800200d11800200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e52300100002400100152400b003424001003724001004d24009006b24001007a2400100882401d00ae2400100b12400100c62400a00e52400100002500100132500f003425001003725001004b2500d006b25001007a2500100882501d00ae2500100b12500100c42500f00e525001000026001001126013003426001003726001004926011006b26001007a2600100882601d00ae2600100b12600100c22601300e526001000027001001027015003427001003727001004827013006b27001007a2700100882701d00ae2700100b12700100c12701500e527001000028001000f28017003428001003728001004728015006b28001007a2800100872801e00ae2800100b12800100bf2801800e528001000029001000e29019003429001003729001004629017006b29001007a2900100872901e00ae2900100b12900100be2901a00e52900100002a001000d2a01b00342a00100372a00100462a017006b2a001007a2a00100872a01e00ae2a00100b12a00100be2a01b00e52a00100002b001000c2b01d00342b00100372b00100452b019006b2b001007a2b00100872b01e00ae2b00100b12b00100bd2b01d00e52b00100002c001000c2c00c001d2c00d00342c00100372c00100452c00a00542c00b006b2c001007a2c00100872c00600ae2c00100b12c00100bc2c00c00ce2c00d00e52c00100002d001000b2d00a00202d00a00342d00100372d00100442d00900562d009006b2d001007a2d00100872d00600ae2d00100b12d00100bb2d00b00d02d00b00e52d00100002e001000b2e00900222e00900342e00100372e00100442e00800572e008006b2e001007a2e00100872e00600ae2e00100b12e00100bb2e00900d22e00a00e52e00100002f001000a2f00900232f00800342f00100372f00100432f00800582f008006b2f001007a2f00100872f00600ae2f00100b12f00100ba2f00900d32f00900e52f001000030001000a30008002430008003430001003730001004330007005930007006b30001007a3000100863000700ae3000100b13000100ba3000800d43000900e530001000031001000931008002431008003431001003731001004331007005931007006b31001007a3100100863100700ae3100100b13100100b93100800d53100800e531001000032001000932007002532008003432001003732001004232007005a32007006b32001007a3200100863200700ae3200100b13200100b93200800d63200800e532001000033001000933007002633007003433001003733001004233007005a33007006b33001007a3300100863300600ae3300100b13300100b83300800d63300800e533001000034001000834007002634007003434001003734001004234007005a34007006b34001007a3400100863400600ae3400100b13400100b83400700d73400800e534001000035001000835007002735007003435001003735001004235006005b35006006b35001007a3500100863500600ae3500100b13500100b83500700d83500700e535001000036001000836007002736007003436001003736001004236006005b36006006b36001007a3600100863600600ae3600100b13600100b73600800d83600700e536001000037001000737007002737007003437001003737001004237006005b37006006b37001007a3700100863700600ae3700100b13700100b73700700d83700800e537001000038001000738007002838006003438001003738001004238006005b38006006b38001007a3800100853800700ae3800100b13800100b73800700d93800700e538001000039001000739007002839006003439001003739001004139007005b39007006b39001007a3900100853900700ae3900100b13900100b73900700d93900700e53900100003a00100073a00700283a00700343a00100373a00100413a007005b3a007006b3a001007a3a00100853a00700ae3a00100b13a00100b73a00600d93a00700e53a00100003b00100073b00600283b00700343b00100373b00100413b007005b3b007006b3b001007a3b00100853b00600ae3b00100b13b00100b63b00700da3b00600e53b00100003c00100073c00600283c00700343c00100373c001005b3c006006b3c001007a3c00100853c00600ae3c00100b13c00100b63c00700da3c00700e53c00100003d00100073d00600283d00700343d00100373d001005b3d006006b3d001007a3d00100853d00600ae3d00100b13d00100b63d00700da3d00700e53d00100003e00100073e00600283e00700343e00100373e001005b3e006006b3e001007a3e00100853e00600ae3e00100b13e00100b63e00700da3e00700e53e00100003f00100073f00600283f00700343f00100373f001005a3f007006b3f001007a3f00100853f00600ae3f00100b13f00100b63f00600da3f00700e53f001000040001000740006002840007003440001003740001005a40007006b40001007a4000100844000700ae4000100b14000100b64000600da4000700e540001000041001000741006002841007003441001003741001005a41007006b41001007a4100100844100700914100800ae4100100b14100100b64100600da4100700e541001000042001000742006002842007003442001003742001005942008006b42001007a42001008442007008e4200e00ae4200100b14200100b64200600da4200700e542001000043001002843007003443001003743001005943007006b43001007a43001008443006008d4301000ae4300100b14300100b64300600db4300600e543001000044001002844007003444001003744001005844008006b44001007a44001008444006008b4401400ae4400100b14400100b64400600db4400600e544001000045001002845006003445001003745001005745009006b45001007145004007a4500100844501c00ae4500100b14500100b64500600da4500700e545001000046001002746007003446001003746001005646009006b46001007046006007a4600100844601d00ae4600100b14600100b64600600da4600700e54600100004700100274700700344700100374700100544700b006b47001006f47008007a4700100844701e00ae4700100b14700100b64700600da4700700e547001000048001002748007003448001003748001004d48011006b48001006f48008007a4800100834802000ae4800100b14800100b64800600da4800700e548001000049001002649008003449001003749001004d49010006b49001006f49008007a4900100834902000ae4900100b14900100b64900700da4900700e54900100004a00100264a00700344a00100374a001004d4a00f006b4a00100704a006007a4a00100834a00d00994a00b00ae4a00100b14a00100b64a00700da4a00700e54a00100004b00100264b00700344b00100374b001004d4b00f006b4b00100714b004007a4b00100834b00b009b4b00a00ae4b00100b14b00100b64b00700da4b00700e54b00100004c00100254c00800344c00100374c001004d4c00f006b4c001007a4c00100834c00a009c4c00900ae4c00100b14c00100b64c00700da4c00600e54c00100004d00100254d00700344d00100374d001004d4d010006b4d001007a4d00100834d009009d4d00900ae4d00100b14d00100b64d00700d94d00700e54d00100004e00100244e00800344e00100374e001004d4e011006b4e001007a4e00100834e008009e4e00800ae4e00100b14e00100b74e00700d94e00700e54e00100004f00100234f00800344f00100374f001004d4f012006b4f001007a4f00100834f007009f4f00800ae4f00100b14f00100b74f00700d94f00700e54f001000050001002350008003450001003750001004e50012006b50001007a50001008250008009f5000800ae5000100b15000100b75000700d85000800e55000100005100100225100800345100100375100100555100b006b51001007a5100100835100600a05100800ae5100100b15100100b75100800d85100700e55100100005200100225200800345200100375200100575200a006b52001007a5200100855200300a05200800ae5200100b15200100b85200700d85200700e55200100005300100215300800345300100375300100585300a006b53001007a5300100875300100a15300700ae5300100b15300100b85300800d75300800e553001000054001002054009003454001003754001005a54008006b54001007a5400100a15400700ae5400100b15400100b85400800d65400800e554001000055001001f55009003455001003755001005a55009006b55001007a5500100a25500700ae5500100b15500100b95500800d65500800e555001000056001001f56009003456001003756001005b56008006b56001007a5600100a25600700ae5600100b15600100b95600800d55600800e556001000057001001e57009003457001003757001005c57008006b57001007a5700100a25700700ae5700100b15700100ba5700800d45700900e557001000058001001d58009003458001003758001005c58008006b58001007a5800100a35800600ae5800100b15800100ba5800900d35800a00e558001000059001001d59009003459001003759001005d59007006b59001007159004007a5900100a35900700ae5900100b15900100bb5900a00d25900a00e55900100005a001001c5a00900345a00100375a001005d5a008006b5a00100705a006007a5a00100a35a00700ae5a00100b15a00100bb5a00b00d05a00c00e55a00100005b001001b5b00900345b00100375b001005e5b007006b5b00100705b007007a5b00100a35b00700ae5b00100b15b00100bc5b00d00cd5b00e00e55b00100005c001001a5c00900345c00100375c001005e5c007006b5c001006f5c008007a5c00100a35c00700ae5c00100b15c00100bd5c01e00e55c00100005d001001a5d00900345d00100375d001005e5d007006b5d001006f5d008007a5d00100a35d00700ae5d00100b15d00100bd5d01e00e55d00100005e00100195e00900345e00100375e001005e5e007006b5e00100705e006007a5e00100a35e00700ae5e00100b15e00100be5e01c00e55e00100005f00100185f00900345f00100375f001005f5f006006b5f00100715f005007a5f00100a45f00600ae5f00100b15f00100bf5f01b00e55f001000060001001860009003460001003760001005f60007006b60001007260002007a6000100a46000600ae6000100b16000100c06001900e560001000061001001761009003461001003761001005f61007006b61001007a6100100a46100600ae6100100b16100100c26101700e561001000062001001662009003462001003762001005f62007006b62001007a6200100a46200600ae6200100b16200100c36200d00d16200700e562001000063001001563009003463001003763001003e63005005f63007006b63001007a63001007f6300600a36300700ae6300100b16300100c66300800d06300800e563001000064001001564009003464001003764001003d64007005f64007006b64001007a64001007f6400600a36400700ae6400100b16400100d06400700e564001000065001001465009003465001003765001003d65007005f65007006b65001007a65001007f6500700a36500700ae6500100b16500100cf6500800e565001000066001001366009003466001003766001003d66007005f66007006b66001007a66001007f6600700a36600700ae6600100b16600100cf6600700e566001000067001001367009003467001003767001003d67007005f67007006b67001007a67001007f6700700a36700700ae6700100b16700100ce6700800e567001000068001001268009003468001003768001003d68007005f68007006b68001007a6800100806800600a36800700ae6800100b16800100ce6800700e568001000069001001169009003469001003769001003e69006005f69006006b69001007a6900100806900600a36900600ae6900100b16900100ce6900700e56900100006a00100106a00900346a00100376a001003e6a006005f6a006006b6a001007a6a00100806a00700a26a00700ae6a00100b16a00100cd6a00800e56a00100006b00100106b00900346b00100376b001003e6b006005f6b006006b6b001007a6b00100806b00700a26b00700ae6b00100b16b00100cd6b00700e56b00100006c001000f6c00900346c00100376c001003e6c007005e6c007006b6c001007a6c00100806c00700a26c00700ae6c00100b16c00100cc6c00800e56c00100006d001000e6d00900346d00100376d001003e6d007005e6d007006b6d001007a6d00100816d00700a16d00800ae6d00100b16d00100cc6d00700e56d00100006e001000e6e00800346e00100376e001003e6e007005e6e007006b6e001007a6e00100816e00700a16e00700ae6e00100b16e00100cb6e00800e56e00100006f001000d6f00900346f00100376f001003f6f007005d6f007006b6f001007a6f00100816f00700a16f00700ae6f00100b16f00100cb6f00700e56f001000070001000c70009003470001003770001003f70007005d70007006b70001007a7000100817000800a07000800ae7000100b17000100ca7000800e570001000071001000b71009003471001003771001003f71008005c71008006b71001007a7100100827100700a07100700ae7100100b17100100ca7100700e571001000072001000b72009003472001003772001004072007005c72007006b72001007a72001008272008009f7200800ae7200100b17200100c97200800e572001000073001000a73009003473001003773001004073008005b73008006b73001007a73001008373008009e7300800ae7300100b17300100c97300700e573001000074001000974009003474001003774001004074009005a74009006b74001007a74001008374008009d7400900ae7400100b17400100c87400800e574001000075001000975008003475001003775001004175008005a75008006b75001007a75001008475008009d7500900ae7500100b17500100c87500700e57500100007600100087600900347600100377600100417600a005976009006b76001007a7600100847600a009b7600a00ae7600100b17600100c77600800e57600100007700100077700900347700100377700100427700a00577700a006b77001007a7700100857700a009a7700a00ae7700100b17700100c77700700e57700100007800100077800800347800100377800100437800b00557800b006b78001007a7800100867800b00987800c00ae7800100b17800100c77800700e57800100007900100067902800347900100377900100437901d006b79001007a7900100867901d00ae7900100b17900100c67900800e57900100007a00100067a02900347a00100377a00100447a01b006b7a001007a7a00100877a01b00ae7a00100b17a00100c67a00700e57a00100007b00100067b02900347b00100377b00100457b019006b7b001007a7b00100887b01900ae7b00100b17b00100c57b00800e57b00100007c00100067c02900347c00100377c00100467c017006b7c001007a7c00100897c01700ae7c00100b17c00100c57c00700e57c00100007d00100067d02900347d00100377d00100477d015006b7d001007a7d001008a7d01500ae7d00100b17d00100c47d00800e57d00100007e00100067e02900347e00100377e00100487e013006b7e001007a7e001008b7e01300ae7e00100b17e00100c47e00700e57e00100007f00100067f02900347f00100377f001004a7f00f006b7f001007a7f001008d7f00f00ae7f00100b17f00100c37f00800e57f001000080001000680029003480001003780001004c8000b006b80001007a80001008f8000b00ae8000100b18000100c38000700e580001000081001000681028003481001003781001005081004006b81001007a8100100938100300ae8100100b18100100c38100700e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    city=[=[0d203001000e0400400d104002000e0500100b10500100d105003000e0600200b00600300d00600200d306001000e07001001907001001c0700100320700200b00700100b20700100d007004000e0800100320800200b00800300d00800200d308001000909001000e09001001a09001001c09001004109003005609001005f09002007409003007a09003008909003009b0900100a40900100d00900100d309002000e0a00100180a00100400a00500560a002005f0a00100730a005007c0a00100890a004009b0a00100a40a00200cf0a00200d30a002000e0b00100130b00200180b00100400b00200440b00100470b004004d0b00200510b00400560b005005e0b00300630b005006a0b00200730b002007a0b00400810b00300890b001008c0b002008f0b00500950b00100990b001009b0b001009f0b00300a40b00200cf0b00200d30b00200040c004000e0c00100400c00200430c00200460c00200490c003004d0c00200500c00200530c00200560c006005d0c00200600c00200630c00500690c00400740c00300790c002007c0c00300800c00200830c00200890c00b00950c00100980c002009b0c001009e0c00500a40c00200cf0c00100d20c00100d40c00100080d001000a0d001000c0d001000e0d00100400d00400460d001004a0d002004d0d001004f0d00200540d00100560d002005b0d001005d0d00800670d00100690d00300750d00300790d001007d0d00400840d00100890d004008e0d00200920d00200950d00100980d002009b0d001009d0d00200a20d00100a40d00200cf0d00100d40d00100050e00100080e001000e0e002001c0e00100400e00200450e002004a0e002004d0e001004f0e00200540e00100560e002005b0e00700630e00200670e002006b0e00200760e004007d0e00400840e00100890e001008e0e00100920e00200950e00100980e002009b0e001009d0e00200a20e00100a40e00100ce0e00200d40e00100080f001000e0f00100400f00200460f00200490f005004f0f00200530f00200560f002005a0f002005d0f00200610f00100630f00200670f004006c0f00100730f00200760f00200790f002007c0f00300800f00200830f00200890f001008e0f00200920f00200950f00200980f002009b0f001009d0f00200a10f00200a40f00100ce0f00100d40f002000710002000a10001000e10001001c10001004010002004710004004d10001005010005005610005005e10004006310002006710001006a10003006e10002007410003007a10005008010004008910001008f10005009610004009b10001009e1000400a41000200ca1000100cd1000200d410002000711002000e11001001a11001001c11001006e1100200cd1100200d511001000812001000e1200100c31200100c51200200c81200100cb1200100cd1200200d51200200d81200100da1200100dc1200100de1200100031301b00c11301f00021401e00041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    carnival=[=[01a0300100190400600dd04007001805001001a05001001c0500200dd0500100df05003001806001001a0600200340600100dd0600400180700300340700100dd07003001808003002a08001002f0800400b50800300dd08002000609003001809004002b09001002e09002003209001006a0900300b00900100b50900100b70900100ca0900300dc0900400060a00700150a007002b0a00400330a001004f0a00500690a00500920a00200950a00200b00a00200b30a00200b80a00100ca0a00700d90a00700060b00900120b00900330b001004f0b00200520b00200570b002005d0b00200610b00200680b002006d0b00200710b00300780b001007b0b00300810b002008a0b001008d0b00200920b00200950b00200b10b00300b80b00100cb0b00900d70b00900060c01500340c001003c0c002004f0c00500560c004005c0c00800680c00100700c00600770c002007a0c00500800c008008a0c001008c0c00600930c00100950c00200b90c00100cb0c01500070d003000e0d00500170d00400340d002004f0d00500550d00200590d002005c0d001005f0d00200630d00100680d00100700d00100740d00200770d001007a0d001007d0d00200800d00100840d00200870d00100890d002008c0d00100900d00200930d00100950d00200b90d00200cb0d00400d30d00500dc0d00300070e003000f0e00400180e003004f0e00200530e00300590e002005c0e001005f0e00200630e00100680e00200700e00100740e00200770e001007a0e001007d0e00400840e00200870e003008c0e00100900e00200930e00100950e00200ba0e00200cb0e00300d30e00400dc0e00300040f00200070f004000d0f00700160f004004f0f00200530f00100550f00200590f002005c0f001005f0f00200630f00100680f002006d0f00200700f00200740f00200770f001007a0f001007d0f00200800f00100840f00200870f003008c0f00200900f00200930f00100cc0f00400d20f00700db0f004000710009001110009004f10005005610004005c10001005f10002006310001006910005007010006007710001007a10001007d10002008010006008810002008c1000600931000100951000200cc1000900d610009000811007001311006003911002007211001008211001008e1100100cd1100600d711007000a1200300141200300cf1200300d91200300db1500200cb1600100cb1700100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    brother=[=[0070400100cf04001000705001002e0500100310500100ca0500200ce0500200d305001001006001002d0600100320600100ca0600200ce0600200d306001002d0700100b60700100b90700500cb0700100cf0700100d307001001008001002d0800100330800100ba0800100be0800100ca0800200ce0800200d308001000909011003309001004b09003006009002006909002007e09001008e09003009a0900100b60900200b90900300bd0900200ca0900200ce0900200d30900100080a00100190a00200260a001004a0a00500600a00200690a001007e0a00100900a001009a0a00100b40a00c00ca0a00200ce0a00200d30a00100070b001000c0b00100150b002001a0b001002d0b00100320b001004a0b002004e0b00100510b00400570b002005b0b00400600b00500680b003006d0b00500740b002007e0b00100800b00700880b003008e0b00400940b004009a0b00100b40b00c00c90b00400ce0b00300d20b00300070c001000b0c00300140c003001b0c001002d0c00100320c001004a0c002004d0c00200500c00200530c00200560c003005a0c002005d0c00200600c00300640c00200670c002006a0c002006d0c00500730c004007d0c00200800c00200830c00200860c006008d0c00200900c00300940c005009a0c00100b50c00100ba0c00100be0c00200c80c00100d60c00100070d001000a0d00500150d00100170d002001b0d001002e0d004004a0d004004f0d00200540d00100560d00200590d002005e0d00100600d00200650d007006d0d00200710d00100730d003007e0d00100800d00200830d00200870d001008a0d002008d0d00100910d00400970d002009a0d00100a90d00100b50d00100ba0d00100d60d00100070e001000b0e00300170e003001b0e001002f0e002004a0e002004f0e00200540e00100560e00200590e002005e0e00100600e00200650e007006d0e00200710e00100740e003007e0e00100800e00200830e00200870e001008a0e002008d0e00100910e00400970e002009a0e00100a90e00100b50e00100ba0e00100bf0e00100d60e00100070f001000c0f00100170f002001a0f001002f0f001004a0f00200500f00200530f00200560f002005a0f002005d0f00200600f00200640f00200670f002006a0f002006d0f00200710f00100730f00100750f00200780f001007e0f00100800f00200830f00200870f001008a0f002008d0f00200900f00500970f002009a0f00100b50f00100ba0f00100bf0f00100d60f001000810001001910002002f10001004a10002005010005005610002005a10005006010005006810004006d10002007110001007310004007810002007e10001008010001008310002008710001008a10002008e10005009410004009a1000100b51000100ba1000100bf1000100c61000300d510003000911010002f1100100371100100781100100b51100100ba1100100bf1100100c61100100c91100200cd1100100d01100200d41100100d711002002f1200100371200100b51200100ba1200100bf1200100c61200300d61200300301300100b61300900c61300100d81300100ba1400100c61400100d81400100c61500100d71500100c61601200d91600100c51700200d81700200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    woman=[=[01f0600400c406003000507002000807002002b07002002f0700200b50700200b90700200c30700100c50700100c70700100db0700200de07002000408001000708001000a08001001e08006002a08001002d0800100b70800100bb0800100c30800500da0800100dd0800100e008001000309001000b09001002009003002a09001002d0900100310900100480900100b40900100b70900100bb0900100c20900100c40900300c80900200d90900100e10900100030a00200070a001000a0a002001e0a00200230a00100290a002002d0a00100310a00200460a00400510a00100530a001005d0a00500640a00200740a00200800a00300860a002008f0a00200920a00100b30a00200b70a00100bb0a00200c30a00100c50a00100c70a00100ca0a00100d90a00200dd0a00100e00a00200020b00100050b005000c0b001001c0b001001f0b004002b0b00500460b001004c0b00200510b00100530b00100560b003005d0b00200610b00200680b00200720b00400780b00300800b00300860b002008d0b001008f0b00200920b00400990b003009f0b00200b50b00500c30b00500ca0b00100d80b00100db0b00500e20b00100020c00100060c004000c0c001001c0c001001f0c002002c0c00400460c001004a0c00500510c00100530c006005d0c00200620c00100640c00200670c00500700c00600770c00600800c00400850c00300890c002008d0c00400920c00500980c005009e0c00300b70c00300c30c00200c60c00100c90c00100d80c00100dc0c00400e20c00100050d003000a0d002001d0d00200290d001002c0d00300310d00200460d006004e0d00200510d00100530d00200570d002005d0d00200620d00100640d004006b0d00100700d00200740d00200770d001007b0d00200800d00400850d00100870d00100890d002008d0d001008f0d00200920d00100950d00200980d002009c0d001009e0d00200b30d00100b60d00300bb0d00200c90d00100cb0d00100d90d00100dc0d00200e00d00200030e002000b0e001001b0e00400210e001002a0e001002e0e00100310e00100460e001004a0e00600510e00100530e00200560e002005d0e00200620e00100640e004006b0e00100700e00100740e00200770e001007b0e00200800e00200830e00300870e00100890e002008d0e001008f0e00200920e00100950e00200980e005009e0e00200b40e00100b80e00100bb0e00100c60e00300cc0e00100d90e00200e10e00100070f001000a0f001001a0f001001d0f004002a0f001002e0f00100310f00100460f001004a0f002004e0f00100510f00100530f00100550f002005d0f00200600f00300640f004006a0f00200700f00200740f00200770f002007b0f00200800f00200830f00300870f00100890f002008d0f001008f0f00200920f00100950f00200980f002009c0f001009e0f00200b40f00100b80f00100bb0f00100c50f00100c80f00400da0f00100dd0f00100e00f001000510005001d10002002b10006004610001004b10004005110001005310006005d10005006410002006710005007110005007710006008010002008310002008710001008a10004008f10002009210001009510002009810005009e1000200b51000600c81000100cb1000200db10005001c11001001f11001007911001009a1100100c91100200cd11001001912001001b12002001f1200100c91200200cd12001001c13001001e1300100ca1300100cc13001001a1400200c81400100ca14001001b1500100cb1500100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    easter=[=[01002001001402002000f0300100110300100140300100160300100d503001000f0400100110400100140400100160400100d404001000f0500100110500100130500100160500100d305002000f0600100110600100130600100160600100d30600100d706002000407002000f0700100110700100130700100160700100d30700100d607002000508001000f0800100110800100130800100160800100280800400b80800300d30800100d508002000f09008002709001002b0900200750900100b70900100bb0900100d309003000f0a00200150a00200260a001002c0a00100540a00400600a00100620a001006c0a00400740a00200900a00200b60a00100ba0a00100bc0a00100d00a005000e0b00100170b00100260b001002d0b00100540b004005f0b00200620b001006c0b00500900b00200b60b00100ba0b00100bd0b00100d00b007000d0c00100180c00100260c001002d0c00100540c002005a0c004005f0c00200620c00100640c004006c0c001006f0c00200720c00500780c003007d0c00400830c004008a0c00500900c00200b50c00400bd0c00100d00c006000d0d00100100d00100140d00200180d00100250d00200280d001002a0d00400540d00400590d002005d0d00100600d00100620d00100660d002006c0d00700750d00200780d002007c0d00200800d00200830d00200860d00200890d002008d0d00200900d00200b50d00100bd0d00100d00d006000c0e00100180e00100250e00200290e001002d0e00100540e00400590e00600600e00100620e00100650e002006c0e00400710e00200760e00100780e003007c0e00200820e00200870e003008d0e00200900e00200b50e00100bd0e00100d00e005000c0f00100120f00200180f00100250f001002d0f00100540f00200590f002005c0f002005f0f00200620f00100650f001006c0f00100710f00200760f001007a0f00400820f00200870f00100890f002008d0f00200900f00100b50f00100bb0f00100bd0f00100cf0f005000d10001001210002001810001002610001002d10001005410002005910002005c10002005f10002006210001006410004006c10002007110006007810004007d1000500831000500891000600901000100b51000100bd1000100cf10004000d11001001411001001711002002611008005511001005a11003006011001006211001006411004006c11001007211005007911002007e11003008411003008a1100500901100100b61100100b81100100bc1100200cf11004000e12002001612002002612001002c1200100b61200100bc1200100cf12003000f13007002713001002b1300200b71300100bb1300100cf1300200281400400b81400300cf1400100cf1500100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    work=[=[02f0500300bc05001000806002000d06002002e0600400af0600200bb06005000807007002d0700200af0700200bb0700100c00700300d80700100dc07002000808008002d0800200bb0800200c30800300d70800700070900c002d09003004c0900100bd0900200c60900200d70900800050a00e002d0a00400320a00200450a005004c0a001005c0a00100670a00400750a00200830a00100850a00200960a00200c00a00300c70a00100d60a00c00040b007000d0b006002d0b00600450b00200490b002004c0b00100500b00200590b00400600b00200690b001006d0b00100700b00200750b005007e0b00200830b00100850b004008d0b00200930b005009a0b00300a00b00200c20b00300c60b00100d40b00e00050c005000e0c004002c0c00300300c00200450c00200490c002004c0c001004f0c00500580c005005f0c00500690c001006c0c002006f0c00500750c006007c0c00600830c00100850c005008c0c00500920c00600990c005009f0c00300c10c00200c60c00100d40c00600dd0c00400060d004000e0d004002b0d00300450d00200490d002004c0d001004e0d00200520d00200570d002005c0d001005e0d00200620d00200690d001006c0d001006f0d00100730d00100750d002007a0d001007c0d00200800d00200830d00100850d00200890d001008b0d002008f0d00200920d00100960d004009d0d001009f0d00200c10d00200d50d00400dd0d00400060e004000e0e005002a0e00300450e00100490e002004c0e001004e0e00100530e00100570e002005c0e001005e0e00200630e00100690e001006c0e001006e0e00200730e00100750e002007a0e00300800e00200830e00100850e00200890e001008b0e00200900e00300960e004009d0e001009f0e00200c00e00200d60e00300dd0e00500050f006000d0f007001a0f002002a0f00200450f00200480f002004c0f001004e0f00200520f00200570f002005b0f002005e0f00200620f00200690f001006c0f001006f0f00100730f00100750f00200790f002007c0f00200800f00200830f00100850f00200890f001008b0f002008f0f00200920f00200960f00200990f001009c0f002009f0f00200c00f00200d50f00500dc0f00600051000c001710005002910003004510005004c10001004f10005005810005005f10004006910001006c10001006f10005007510006007d10005008310001008510002008910001008c10005009210006009910004009f1000200bf1000200d41000e00061100b00171100700281100300711100100781100100941100100bf1100200d51100b00091200700161200700271200300be1200200d812007000913003000d13003001713002001b1300300261300100be1300200d81300300dc1300300091400200161400800bd1400200d91400100161500700bd1500200181600400bd1600200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    mothers=[=[0360300100350400100370400100ae0400300b20400100330500100350500100370500100ae0500100b00500100b20500100340600400ad0600100af06004000b0700600330700100350700100370700100ae0700100b00700100b20700100d507006000a08003000f0800100110800100340800300af0800300d40800300d90800100db08001000a09001000e0900100120900100210900300260900300bd0900100bf0900100c20900100c40900100d40900100d80900100dc0900100090a00200120a00100200a00a00470a00400520a00100540a002005e0a00500650a00200750a00200860a002008c0a00200900a00300bc0a00100c00a00100c50a00100d30a00200dc0a00100090b002000f0b00100120b00100200b00a00470b001004e0b00100520b001005e0b00200610b003006a0b00100730b00100750b002007a0b00100800b00100860b003008b0b00300910b00100980b001009d0b00100c50b00100d30b00200d70b00100d90b00100dc0b001000a0c001000e0c00100110c00100200c00a00470c001004c0c00400520c00100540c00200570c004005e0c00200620c00200650c00200680c00600720c00500780c006007f0c00300860c003008b0c003008f0c00600960c005009c0c00400c50c00100d40c00200d80c00100db0c002000a0d003000f0d00300210d00900470d003004b0d002004f0d00200520d00100540d00200580d002005e0d00200630d00100650d00200680d001006c0d00200710d00200750d00200780d002007c0d00400860d004008b0d003008f0d00200930d00200960d00100990d002009c0d00200bc0d00100c40d00100d50d00200d90d003000c0e00400220e00700470e002004b0e00600520e00100540e00200580e001005e0e00200630e00100650e004006c0e00200710e00100750e00200780e001007c0e002007f0e00300860e006008d0e001008f0e00100930e008009d0e00200bd0e00100c30e00100d60e005000d0f00200110f00100230f00500470f001004b0f002004f0f00100520f00100540f00200570f002005e0f00200620f00200650f00200680f001006c0f00200710f00200750f00200780f001007c0f00200810f00100860f00200890f002008d0f001008f0f00100930f00200960f001009a0f001009e0f00200be0f00100c20f00100d40f00200d80f001000e10004002410002004710001004c10004005210001005410007005e1000500651000200681000600711000600781000a008610002008910002008c10002008f10006009610005009c1000400d410005000a11002000e11004002511001004d11002005811002006911002007311002007911002007f11002009011003009711003009d1100200c01100100d41100500db11001000b12001000e1200100d81200100da12001000d1300200d81300200db13001000d1400200d814001000e1500100d81500100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    fatherb=[=[0360400100d204001000c0500400360500200ce0500100d20500200d605002000c06005002706002002c0600100ce0600200d20600200d606002000c0700400260700100290700200ce0700100d207001000c08004002a08001002e0800100700800100ce0800200d20800200d608002000c09004002609009005109004006709001006f0900200910900200940900100b50900100ce0900200d20900200d609002000c0a001000f0a00100240a00c00510a00400660a002006f0a00100910a00100940a00100b40a00200ce0a00200d20a00200d60a002000c0b001000f0b00100240b00c00510b00100540b00200570b005005d0b00200610b00400670b005006e0b00400730b005007a0b00300840b005008b0b00500910b00100940b00100cd0b00300d10b00300d50b004000c0c001000f0c00100250c001002a0c001002f0c00100510c00400560c00200590c003005d0c00200600c00200630c00300670c002006a0c002006d0c00200710c00100730c00200770c00100790c002007c0c00100840c00200880c002008b0c002008e0c00200910c00200940c00100cc0c00100d90c001000c0d001000f0d00200250d001002a0d00100510d00300560d001005a0d002005d0d00100600d00100640d004006b0d00a00770d002007a0d00200840d00100880d004008f0d00100910d00200940d00100cb0d001000b0e00200100e00100250e001002a0e00100510e00100560e001005a0e002005d0e00100600e00100640e00200670e001006b0e00700730e00200770e002007b0e00200840e00100880e004008f0e00100910e00200940e001000b0f00100100f00100250f001002a0f00100510f00100560f00200590f003005d0f00100600f00200630f00300670f002006a0f002006d0f00200700f00200730f00200770f006007e0f00200840f005008b0f002008e0f00200910f00200940f00100cb0f00100da0f001000b10001001010001002510001002a10001005110001005710004005d10001006110004006710004006e10004007410001007710001007a10003007e10002008410004008c1000400911000100941000100ca1000300d910003000b11001001011001002511001002a11001007e1100200841100100c91100200cd1100200d01100200d41100100d71100200db11001000b12001001012001002512001002a1200100841200100c91200300d912003000b1300100101300100261300900c91300100db13001000c14001000f1400100c91400200db14001000d1500200ca1500100db1500100c81600100ca1601200c81700300db1700200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    nerd=[=[03c05003000b06002002b06001003c06003000b0700200d907002000a08005002b0800100670800200b80800100d908002000909006002409011004109005004809002005809002006509006007c09002007f09001008e0900300930900200a40900100b10901100d80900500060a00c00230a00100350a00100410a00200450a002004c0a00200560a004005c0a00300640a00200690a002006e0a00100710a002007c0a002007f0a00400860a003008e0a00300930a00200970a003009e0a00100a10a00400b00a00200c20a00100d50a00100d70a00600de0a00100050b00300090b003000d0b00200100b00400220b00100270b00200300b00200350b00100410b00200460b00100480b002004b0b00500540b006005b0b00500640b002006a0b002006d0b00200700b00500760b002007a0b001007c0b002007f0b00500850b005008e0b00400930b00200960b005009c0b00300a00b00500b00b00100b40b00200bd0b00300c30b00100d40b00c00040c004000a0c001000d0c00200100c00400220c00100260c00400300c00200360c00100410c00200460c00100480c004004f0c00100540c00200580c002005b0c001005f0c00100640c001006a0c002006d0c001006f0c00200740c00100760c002007a0c001007c0c002007f0c00100820c00200850c00100890c002008e0c00200910c00100930c00200960c00100990c002009c0c002009f0c00200a30c00200af0c00200b40c00300bd0c00300c30c00100d30c00300d70c00300db0c00200de0c00400040d00400100d00400220d00100250d00500300d00100330d00100360d00100410d00200460d00100480d004004f0d00100540d00100580d004005f0d00200640d002006a0d002006d0d001006f0d00200740d00100760d002007a0d001007c0d002007f0d00100820d00200850d00100890d002008e0d00200910d00a009c0d002009f0d00200a40d00100af0d00200b30d00500be0d00100c00d00200c30d00100d20d00400d80d00100db0d00200de0d00400050e00300100e00400220e00100270e00200320e00300360e00100410e00200450e00200480e002004b0e001004f0e00100540e00200580e002005b0e001005f0e00100640e00200690e002006c0e00200700e00100730e00200760e002007a0e001007c0e002007f0e00100820e00200850e00200890e001008e0e00200920e00200960e001009a0e001009c0e002009f0e00200a30e00200b00e00100b40e00200bf0e00300c30e00100d20e00400de0e00400060f005000d0f00500220f00200270f00200320f00200350f00100410f00500480f002004b0f00500540f006005b0f00500650f005006c0f00200700f00500770f004007c0f002007f0f00100820f00200850f005008e0f00200920f00300960f005009c0f00200a00f00500b00f00100b50f00100c00f00200c30f00100d30f00300de0f00400071000a002310002003410002004d10001005610001005d1000100671000100741000100781000100871000100981000100b11000100c21000100d41000500db1000500081100800241101000701100500b21101000d51100a00711200200a61200400d61200800a71300200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    love=[=[02b0600300c706002000b0700600290700400c40700500d507006000a08003000f08001001108001002a0800300c50800300d40800300d90800100db08001000a09001000e0900100120900100210900300260900700bd0900100bf0900100c20900100c40900400d40900100d80900100dc0900100090a00200120a00100200a00a003f0a00300480a002004b0a00100530a00400590a00200680a00100760a002007a0a001009d0a00100bc0a00100c00a00100c30a00200c70a00100d30a00200dc0a00100090b002000f0b00100120b00100200b00a003f0b00100440b00200480b002004b0b001004d0b00200530b00200560b002005a0b001005d0b00100670b002006c0b00100710b00100760b002007a0b002007e0b00100840b00100870b001008d0b00100950b001009b0b001009d0b00100a10b00100a60b00100c20b00200c50b00100d30b00200d70b00100d90b00100dc0b001000a0c001000e0c00100110c00100200c00a003f0c00100430c00400480c004004d0c00300530c00200570c004005c0c00500640c005006a0c00400700c00300760c003007a0c001007d0c00d008b0c00400910c00200940c00400990c005009f0c00400a50c00300c10c00100c50c00100d40c00200d80c00100db0c002000a0d003000f0d00300210d009003f0d00500460d004004b0d001004e0d00200530d00200570d006005f0d00200640d00100670d002006a0d001006d0d00200700d00200760d00100780d001007a0d001007c0d00200800d00400850d00200880d002008b0d001008e0d00200910d00100930d00200970d00100990d001009d0d001009f0d00100a30d00400bc0d00100c00d00100c40d00100d50d00200d90d003000c0e00400220e007003f0e00100420e00500480e002004b0e001004d0e00200530e00200570e00100590e004005f0e00200640e00100670e002006a0e001006d0e00200710e00200760e00100790e002007c0e00200800e00400850e00200880e002008b0e001008e0e00400930e00100970e003009d0e001009f0e00100a30e00100a60e00200be0e00200c30e00100d60e005000d0f00200110f00100220f006003f0f00100430f00400480f00800530f00500590f002005c0f00500640f005006a0f004006f0f00400760f00100790f002007d0f00700850f00200880f002008b0f00400900f00200930f00500990f005009f0f00900bd0f00200c20f00100d40f00200d80f001000e10004002110001002410002003f10001004410002004810001004b10001004d10003005310004005a10001005d10004006510002006810001006b10002007010002007610001007a10001007e10003008310001008610001008910001008c10002009110001009410004009a10002009d1000100a01000300a51000200bc1000200d410005000a11002000e1100400201100100251100100b91100100bb1100200c01100100d41100500db11001000b12001000e12001001e1200200b91200300d81200100da12001000d13002001d1300200b91300100d81300200db13001000d1400200d814001000e1500100d81500100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    june=[=[0af0100700020200700b00200100b50200200bb02008000303007000e03008001a0300500b50300100bb0300700c70300700d203006000304006000e04001001404001001a04007002504007003104007003c0400700b10400100b40400100bc0400500c70400100cd0400100d20400800de04007000405004000f05001001305001001a05006002505001002b05001003105007003d0500100420500100b20500300bd0500400c80500100cc0500100d30500600de0500100e405001000506002001006001001206001001806001001b06004002606001002a06001003206005003d0600100410600100b30600100be0600200c90600100cb0600100d40600400df0600100e306001000607001001107002001807001001c07003002707001002a07001003207004003e0700100410700100be0700100c70700100c90700200d50700200da0700100e00700100e207001001108001001708002001d08001002808002003308002003f0800200c60800300ca0800100d50800200d90800200e108001001709003001d0900100340900100c50900100c90900100d80900100dc0900100e10900100170a003001c0a002004f0a00200540a00400680a003006e0a003007f0a001008a0a00200950a00200c40a00100c70a00100ca0a00100d60a00200da0a00100dd0a00100140b00100170b007004f0b00200540b00100600b00100670b002006a0b002006f0b00100760b001007f0b00100840b001008a0b00100910b00100950b00200c30b00100c70b00100cb0b00100d50b00100de0b00100130c00200160c00800500c00100530c00200560c004005c0c001005e0c00600670c002006d0c00600740c004007f0c00100820c00400880c006008f0c00500950c00200c20c00100c70c00100cc0c00100d40c00200da0c00100de0c00200120d00300160d00900500d00200530d00100560d00200590d001005b0d002005e0d00200620d00200680d003006d0d00100710d00400770d002007f0d00100810d00200850d00200880d002008c0d002008f0d00100930d00100950d00200c20d00100c70d00100cc0d00100d40d00200d90d00200de0d00200120e00600190e00600500e00400560e00200590e004005e0e00100620e002006a0e00400710e00400780e001007f0e00100810e00200860e003008c0e00400930e00100950e00200c30e00100c70e00100cb0e00100d50e00100de0e00100120f00600190f00600510f00300560f00200590f003005e0f00100620f00200670f002006a0f002006d0f00100710f00400770f002007f0f00100810f00200850f00200880f001008c0f002008f0f00100930f00100960f00100c30f00100c70f00100ca0f00100d60f00100da0f00100dd0f001001210005001a10005005110002005610002005a10002005e10006006710005006d10006007410004007c10004008210005008810006008f1000500951000200c41000100c71000100c91000100d71000100da1000100dc10001001211005001a11004005f11002006911002006e11002007511002007d11002008311002008a1100200901100300c51100100c91100100d81100100db11001001312004001a1200400c61200300d91200200131300500191300400c71300100d91300200151400800c71400100da14001001215002001715004001d1500200c71500100d91500200121600d00c61600300d916002001417009001218004001b1800400041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    fathers=[=[03804002000c0500400380500200d705005000c0600500d706005000c0700400d707005000c0800400b60800a00d808003000c09004004d0900100960900100b50900100bf0900200d809003000c0a001000f0a001002e0a001004b0a00400560a00100580a00200620a00500690a00200790a00200890a00500960a00100b50a00100c00a00100d80a00100da0a002000c0b001000f0b00100200b00100250b005002c0b006004b0b00100510b00200560b001005b0b00300620b00200660b002006d0b00200770b004007d0b00300830b00200890b002008d0b00100900b00300960b00100990b00200b50b00100c00b00100d80b00100da0b002000c0c001000f0c00100200c01400350c001004b0c00100500c00400560c00100580c002005b0c00300620c00200670c00100690c002006c0c00500760c005007c0c00500820c00400890c002008d0c001008f0c00600960c00100980c00400b50c00100c00c00100d70c00200db0c001000c0d001000f0d00200210d015004b0d00600530d00200560d00100580d002005c0d00200620d00200670d00100690d00400700d00100750d00200790d002007c0d00100800d00100820d00200890d005008f0d00100930d00200960d00100980d00200b50d00100c00d00100d70d00100db0d001000b0e00200100e00100210e00a002c0e009004b0e001004f0e00600560e00100580e002005b0e00200620e00200670e00100690e00400700e00100750e00100790e00400800e00200830e00300890e002008f0e00100930e00200960e00100990e00300b50e00100bf0e00200d70e00100db0e001000b0f00100100f00100220f007002d0f008004b0f001004f0f00200530f00100560f00100580f00400620f00200650f00300690f002006c0f001006f0f00200750f00200790f002007c0f001007f0f00200820f00100840f00200890f002008f0f00200930f00200960f00100980f001009a0f00200b50f00c00d70f00100db0f001000b10001001010001002410003003010002004b10001005010004005610001005810007006210005006910002006c10005007610005007c10005008210004008910002008f1000600961000100981000400b51000100bf1000200d71000100db10002000b11001001011001007e1100100911100100b21101200d71100100dc11001000b1200100101200100b21201200d61200100dc12001000b1300100101300100d71300100dc13001000c14001000f1400100d81400100db14001000d1500200d91500100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    self=[=[0150400200180400100d004001000c0500200140500200190500100ae0500100b60500100cc0500200d00500200d405002000b06001000f06001001406001002a06003002f0600300ae0600100b50600400cc0600200d00600200d406002000a07001000f07001001407001001a07001002d0700200320700100b70700200cc07001000a08001001a08001002a08001002d0800200310800100cc0800200d00800200d408002001009001001a0900100280900c00890900100cc0900200d00900200d40900200100a00100140a00100280a00c004c0a00400570a00100590a00200700a00100880a00200900a00100990a00100cc0a00200d00a00200d40a00200100b00100190b00100280b00c004c0b00300570b00100700b00100880b00100900b00100990b00100cb0b00300cf0b00300d40b003000a0c001000f0c00100150c004002e0c001004c0c00100510c00400570c00100590c002005c0c00400640c005006a0c00400700c00100720c00200760c00100780c004007e0c00300820c00300860c006008d0c00400930c00400990c00100ca0c00100d70c001000b0d001000e0d00100160d002002e0d001004c0d00300500d00200540d00200570d00100590d002005d0d00200630d00200670d002006a0d002006d0d00200700d00100720d00200750d00200780d001007b0d002007e0d00200810d00200860d00200890d003008d0d00100900d00100920d00200960d00200990d00100bf0d001000c0e00200170e001002e0e001004c0e00300500e00600570e00100590e002005d0e00200630e00100670e002006a0e001006d0e00200700e00100730e00100750e00100770e006007e0e00200810e00300860e001008a0e002008d0e00100900e00100920e00100960e00200990e00100be0e002000c0f002002e0f001004c0f00100500f00600570f00100590f002005c0f00200630f00200670f002006a0f001006d0f00200700f00100730f00300770f006007e0f00200830f00200860f001008a0f002008d0f00100900f00100920f00100960f00200990f00100c90f00100d80f001001610001002e10001004c10001005110002005410002005710001005910007006310006006a10001006d10002007010001007410002007810002007b10002007e1000200811000400861000800901000100921000500991000100c81000300d710003000c11001001711001002e11001004c11001005211003005711001005911002005c11004006411005006a11001006e11001007011001007411001007911003007e11001008211002008711004008d1100100901100100931100300991100100c81100100cb1100200cf1100100d21100100d51100200d911001000c12001001712001002912001002b12001002d1200200301200100321200100c81200200d712003000d1300100c81300100d91300100c71400200d914001000d1500200c81500100d91500100091600200b11600200c81601200091700100c61700300d91700200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    brazil=[=[0e30400100010500300e205003000106003002b0600100e206003002a0700300b907003000908013002a0800300b90800300ca0801300090901300ca0901300090a00800140a00800540a00200590a002005c0a00100760a005008b0a001008d0a00100900a00100ca0a00800d50a00800090b00700110b00300160b00600550b00200590b002005c0b001005e0b00100620b00100650b002006f0b00200760b00200790b002007d0b00200810b00200870b002008b0b001008d0b00100900b00100ca0b00700d20b00300d70b00600090c00500100c00100140c00100170c00500550c00200590c001005c0c001005e0c00200610c00200640c005006d0c00500760c005007c0c00300800c00500860c004008b0c001008d0c00100900c00100ca0c00500d10c00100d50c00100d80c00500090d00300100d00300150d00100190d00300560d00100580d002005c0d001005e0d00200610d00100630d00200680d001006d0d00200710d00200760d005007c0d002007f0d00200830d00200860d002008b0d001008d0d00100900d00100ca0d00300d10d00300d60d00100da0d00300090e00300100e00600190e00300560e003005c0e001005f0e00300630e00200680e001006d0e00100710e00200760e002007a0e001007c0e002007f0e00200840e00100870e002008b0e001008d0e00100900e00100ca0e00300d00e00700da0e00300090f00500100f00100140f00100180f00400560f003005c0f001005f0f00300630f00200680f001006d0f00200710f00200760f002007a0f001007c0f002007f0f00200830f00200860f00100880f002008b0f001008d0f00100900f00100ca0f00500d10f00100d50f00100d90f004000910006001110003001610006003710001005710002005c10001005f10002006410005006e10004007610005007c10002008010005008610003008b10001008d1000100901000100ae1000100ca1000600d21000300d71000600091100800141100800361100300ad1100300ca1100800d51100800091201300361200300ad1200300ca1201300091301300ca1301300041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    children=[=[0090300200120300300080400400110400500370400100bd0400100c00400100070500600100500600360500300bc0500100c10500100c60500300070600f00370600100bc0600100c50600100c90600100080700400120700300250700700bc0700100c20700100c50700100ca0700100dc07001000908001001308001002508001002c08001007f0800300c20800100c40800100db08002000909001000b09002001009002001309001002509001002809002002c09001003f09004004a09004005609005005d09001006d09001007e0900500880900100c20900100c40900100dd0900100090a00100140a00100250a00100270a001002c0a001003f0a00200450a003004a0a004004f0a00300560a002005a0a002005d0a00100600a005006a0a00400700a00500760a003007d0a00200820a00200850a00200880a001008b0a00500910a00400980a003009e0a00400a40a00300bc0a00100c10a00100c40a00100da0a00100dd0a00100080b002000d0b00300140b00100250b00100270b001002c0b001003f0b00200440b00200470b002004a0b004004f0b00300560b002005b0b001005d0b001005f0b00600690b005006f0b00600760b003007d0b00100840b00300880b001008a0b00600910b00400970b002009a0b002009d0b00200a00b00200a30b00400bd0b00100c10b00100ca0b00100d60b00200e10b00100090c001000c0c00500130c00100250c00100280c002002c0c001003f0c00700470c002004a0c00400500c00200560c002005b0c001005d0c001005f0c00200630c00200680c002006d0c001006f0c00200730c00200760c002007d0c00100840c00200880c001008a0c001008e0c00200910c00100940c004009d0c00100a10c00200a40c00200be0c00200c50c00100ca0c00100d80c00100e00c00100090d001000c0d00600130d00100250d001002c0d001003f0d00200430d006004a0d004004f0d00200560d002005a0d002005d0d001005f0d00200630d00200680d002006d0d001006f0d00100730d00200770d002007d0d00100840d00200880d001008a0d001008e0d00200910d00100940d004009d0d00100a10d00200a50d00200be0d00200c60d00100c90d00100d90d00100de0d001000a0e001000c0e00500120e00100250e00100280e001003f0e00200440e00100470e002004a0e004004f0e00200560e00200590e003005d0e001005f0e00200630e00200690e002006c0e002006f0e00200730e00200760e00100780e002007d0e00300810e00300850e00100880e001008a0e002008e0e00200910e00100940e00200970e002009a0e002009d0e00200a00e00200a30e00200a60e00100c70e00200d90e00100de0e001000b0f00700260f002002a0f002003f0f00200440f004004a0f001004c0f00700560f005005d0f00100600f00500690f00500700f00500760f003007e0f00500850f00100880f001008b0f00500910f00100940f00200980f003009e0f00400a40f00300be0f00100c70f001000d1000300211000100301000100991000100be1000100c71000100da1000100dd10001000c1100500281100200991100100bf1100100d81100200df11001000c12005002112001002412002002812002002c1200200c712001000d13003002113001002413002002813002002c1300200c813001000e14001002114001002314003002814002002c14003002815002002d15001002116001002816002003016001002217001002717001002f1700100041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    halloween=[=[0a50300300ad0300100b00300100b50300300a60400500ac0400500b20400600120500300a60501100bb0500500d90500300110600200250600200370600100a70601000b90600200c00600200d806002001107001002607003002d07001002f0700200340700400aa0700900b80700200c10700200d807001000c0800a00260801200ab0800300b00800300b80800100c20800100d30800a000b0900d002609011004f0900100b80900100c20900100d10900e000a0a00f00270a001002a0a00a00350a002004d0a00400580a001005a0a00200640a00200680a00200710a00200740a00200980a00100b70a00100ba0a00200bf0a00200c20a00200d10a00f00090b005000f0b00a002a0b009004d0b00100530b00200580b001005d0b00300640b00200680b002006d0b00200720b00100740b00200780b00300830b00100860b003008d0b00200930b00300980b00100b70b00100ba0b00300be0b00300c30b00100d00b00500d60b00a00090c011002b0c00200310c001004d0c00100520c00400580c001005a0c002005d0c00400640c00200680c002006b0c00600720c00100740c00200770c007007f0c00200820c00200850c005008b0c00500920c00400980c00100b70c00100ba0c00200bf0c00200c30c00100d00c01100090d011004d0d00300510d00200550d00200580d001005a0d002005e0d00200640d006006b0d002006f0d00200720d00100740d00200770d001007b0d001007d0d001007f0d00200820d00100840d00200880d002008b0d002008f0d00200920d00100950d00200980d00100b70d00100c30d00100d00d01100090e011004d0e00100510e00600580e001005a0e002005d0e00200640e00200680e002006b0e001006f0e00200720e00100740e004007b0e001007d0e00600840e006008b0e00600920e00100950e00200980e00100b70e00100bd0e00100c30e00100d00e01100090f011004d0f00100510f00200550f00100580f001005a0f002005d0f00200640f00200680f002006b0f002006f0f00200720f00100740f00200770f001007a0f002007e0f00200810f00200840f00200890f001008b0f002008f0f00100920f00100950f00200980f00100b70f00100bc0f00300c30f00100d00f011000910008001210008004d10001005210004005810001005a10007006410002006810002006c10005007210001007410002007710005007e10001008110001008510005008c1000400921000100951000200981000100b71000100bc1000200c31000100d01000800d91000700091100600141100500871100100b71100100ba1100100c01100100c31100100d01100600db11005000a1200f00b71200300bb1200200be1200200c11200300d11200e000b1300d00b71300200bc1300300c21300200d21300d000d1400100101400200141400200d41400100d71400200db1400200041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    motherb=[=[0d80400100d30500200d70500200dc0500100d30600200d70600200db06002000b0700600d80700100dc07001000a08003000f0800100110800100d30800200d70800200db08002000a09001000e09001001209001002109003002609003004e09003006309001006c09002008b0900300970900200bd0900100bf0900100c20900100c40900100d30900200d70900200db0900200090a00200120a00100200a00a004d0a00500630a002006c0a001008d0a00100970a00200bc0a00100c00a00100c50a00100d30a00200d70a00200db0a00200090b002000f0b00100120b00100200b00a004d0b00200510b00100540b00400590b003005d0b00500630b005006b0b00300700b00400770b00200810b007008b0b00500920b00300970b00200c50b00100d20b00400d70b00300db0b003000a0c001000e0c00100110c00100200c00a004d0c00200500c00200530c00200560c00200590c003005d0c00500630c006006a0c002006d0c00200700c00500760c00400800c00600870c002008a0c002008d0c00300910c00200940c00200970c00200c50c00100d10c00100df0c001000a0d003000f0d00300210d009004d0d00400520d00200570d00100590d002005c0d00200610d00100630d00200670d00800700d00200740d00100760d00300800d00200840d00200870d002008a0d001008e0d00800970d00200bc0d00100c40d00100df0d001000c0e00400220e007004d0e00200520e00200570e00100590e002005c0e00200610e00100630e00200680e00700700e00200740e00100770e00300800e00200840e00200870e002008a0e001008e0e00800970e00200bd0e00100c30e001000d0f00200110f00100230f005004d0f00200530f00200560f00200590f002005c0f00200600f00200630f00200670f002006a0f002006d0f00200700f00200740f00100760f00100780f002007b0f00100800f00200840f00200870f002008a0f002008d0f00300910f00200940f00200be0f00100c20f00100d00f00100df0f001000e10004002410002004d10002005310005005910002005d10005006310005006a10004007010002007410001007610003007b10001008010002008410001008810001008b1000500911000400971000200cf1000300de10003000a11002000e11004002511001007b1100100c01100100cf1100100d21100200d61100100d91100200dc1100200e011002000b12001000e1200100cf1200300df12003000d1300200cf1300100e113001000d1400200cf1400100e114001000e1500100cf1500100e01500100cf1601200e21600100ce1700200e01700300041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
    natalino=[=[0000200a00430201300900201300dd0200900040300200070300b003a0300c00470300200540300b00870300b009c0300100a00300c00d40300c000404002001104009003304009004704002005804002005d0400a007f0400a008b04001009b0400200aa0400a00cc0400a00df0400200030500300150500100190501b00370500100470500300580500200660501a008a05003009b0500300ad0500100b30501a00ce0500100de05003000306004001406003002606001003606002004606004005706004006906002007a06001008a06003009a06001009d0600100ac0600200bd0600200ce0600200de0600100e106001000307004001407003002507002003607003004607004005707001005a07001006907002007907003008907004009b0700100ab0700400bd0700200cd0700300de0700100e107001000308003001308001001708001002508003003508001003808001004708002005708001005a08001006808003007908003008a08003009b0800300ab0800400bd0800200cd0800400de0800100e008001001409001002409004003609001003809001005809002006809004007c09001008a09003009c0900100ab0900400bc0900100bf0900100cd0900400df0900100140a003001f0a00100240a00400360a00200680a00300790a00100ac0a00200bc0a00100bf0a00100c70a00100cd0a003001e0b00200250b00300690b00200790b00300bd0b00200c60b00300ce0b001001f0c00100260c001004f0c00200bd0c00100c70c001001e0d002004d0d00700c70d001001e0e002004b0e00a005e0e00300690e001006c0e00100770e001007b0e00200860e001008f0e00100c60e003001d0f004003c0f001004a0f00c005d0f00500690f002006c0f00100760f003007b0f00200850f002008f0f00200c50f004001c10002002010002003b10003004a1000c005d10002006410002006910002006f10001007610003007b10002008010002008510002008a10002008f1000200c51000100c810002001c11006002d11001003011001003c11001004911008005411005005d11002006311005006911002006c11001006e11004007611004007b11002007e11006008511003008911005008f1100200b71100200ba1100200c411006001012001001312001001c12006002c12001002e12001003112001004812009005512001005812001005d12004006212002006712001006912002006c12001007012002007612002007912001007b12002007e12002008212002008512002008812002008c12002008f1200200b61200100b91200100c41200600d61200100d912001000f13001001113002001413001001b13002001e13005002c13001002e1300200311300100481300a005513002005813001005d13002006213006006913002006c13001006f13002007613002007913004007e13001008213002008513002008813002008d13001008f1300200b51300900c41300100c61300500d71300100da13001000e14008001a14002001e14006002a1400a00481400a005714001005d14002006214002006714001006914002006c14001006e14002007614002007a14003007e14001008214002008514002008814002008c14002008f1400200b41400a00c31400200c61400600d41400200d71400200da14001000e15008001b15006002215001002a15002002e15002003215001003715001004715001005215001005d15002006315005006915002006c15006007615002007a15003007e15006008515002008915005008f1500200b51500100b91500100bd1500100c31500600ca1500200d415008000e16001001116002001516001001a16002001d16004002216002002e16001003616003005e16001006416003006c16001006f16003007b16001007f16003008a16002008d1600100b91600100bd1600100c31600100c61600300ca1600200d41600100d71600200da16002000e17001001117001001517001001917003001d17008002e1700100371700100471700100521700100b91700100bd1700100c11700300c51700800d41700100d717001000e1800100111800200151800100191800c002a18002002e1800200321800100b51800100b91800100bd1800100c11800d00d41800100d71800100db18001001e1900200b51900800c61900200d51900600041c02d003b1c02d007e1c02d00b51c02d00021d00100321d00100391d00100691d001007c1d00100ac1d00100b31d00100e31d00100011e00100331e00100381e001006a1e001007b1e00100ad1e00100b21e00100e41e001000020001003420001003720001006b20001007a2000100ae2000100b12000100e520001000021001003421001003721001006b21001007a2100100ae2100100b12100100e521001000022001003422001003722001006b22001007a2200100ae2200100b12200100e522001000023001003423001003723001006b23001007a2300100ae2300100b12300100e523001000024001001224011003424001003724001004c2400b006b24001007a24001008f2400b00ae2400100b12400100d42400800e524001000025001001225011003425001003725001004a2500f006b25001007a25001008d2500f00ae2500100b12500100d32500900e525001000026001001226011003426001003726001004926012006b26001007a26001008b2601300ae2600100b12600100d32600900e526001000027001001227011003427001003727001004727015006b27001007a27001008a2701500ae2700100b12700100d22700a00e527001000028001001228011003428001003728001004628018006b28001007a2800100892801700ae2800100b12800100d22800a00e52800100002900100122901100342900100372900100452901a006b29001007a2900100882901900ae2900100b12900100d12900b00e52900100002a00100122a01100342a00100372a00100442a01b006b2a001007a2a00100872a01b00ae2a00100b12a00100d12a00b00e52a00100002b00100122b01100342b00100372b00100442b01c006b2b001007a2b00100862b01d00ae2b00100b12b00100d12b00b00e52b00100002c001001c2c00700342c00100372c00100432c00c00542c00d006b2c001007a2c00100862c00c00972c00d00ae2c00100b12c00100d02c00c00e52c00100002d001001d2d00600342d00100372d00100422d00b00572d00a006b2d001007a2d00100852d00a009a2d00a00ae2d00100b12d00100d02d00c00e52d00100002e001001d2e00600342e00100372e00100422e00900592e009006b2e001007a2e00100852e009009c2e00900ae2e00100b12e00100cf2e00d00e52e00100002f001001d2f00600342f00100372f00100412f009005a2f009006b2f001007a2f00100842f009009d2f00800ae2f00100b12f00100cf2f00d00e52f001000030001001d30006003430001003730001004130008005b30008006b30001007a30001008430008009e3000800ae3000100b13000100ce3000e00e530001000031001001d31006003431001003731001004031008005c31007006b31001007a31001008331008009e3100800ae3100100b13100100ce3100e00e531001000032001001d32006003432001003732001004032008005c32008006b32001007a32001008332007009f3200800ae3200100b13200100cd3200f00e532001000033001001d33006003433001003733001004033007005d33007006b33001007a3300100833300700a03300700ae3300100b13300100cd3300700d53300700e533001000034001001d34006003434001003734001003f34008005d34007006b34001007a3400100823400700a03400700ae3400100b13400100cd3400700d53400700e534001000035001001d35006003435001003735001003f35007005e35007006b35001007a3500100823500700a13500700ae3500100b13500100cc3500700d53500700e535001000036001001d36006003436001003736001003f36007005e36007006b36001007a3600100823600700a13600700ae3600100b13600100cc3600700d53600700e536001000037001001d37006003437001003737001003f37006005e37007006b37001007a3700100813700700a13700700ae3700100b13700100cb3700700d53700700e537001000038001001d38006003438001003738001003e38007005f38006006b38001007a3800100813800700a13800700ae3800100b13800100cb3800700d53800700e538001000039001001d39006003439001003739001003e39007005f39007006b39001007a3900100813900700a23900600ae3900100b13900100ca3900800d53900700e53900100003a001001d3a00600343a00100373a001003e3a007005f3a007006b3a001007a3a00100813a00700a23a00700ae3a00100b13a00100ca3a00700d53a00700e53a00100003b001001d3b00600343b00100373b001003e3b007005f3b007006b3b001007a3b00100813b00600a23b00700ae3b00100b13b00100c93b00800d53b00700e53b00100003c001001d3c00600343c00100373c001003e3c006005f3c007006b3c001007a3c00100813c00600a23c00700ae3c00100b13c00100c93c00700d53c00700e53c00100003d001001d3d00600343d00100373d001003e3d006005f3d007006b3d001007a3d00100813d00600a23d00700ae3d00100b13d00100c93d00700d53d00700e53d00100003e001001d3e00600343e00100373e001003e3e006005f3e007006b3e001007a3e00100813e00600a23e00700ae3e00100b13e00100c83e00700d53e00700e53e00100003f001001d3f00600343f00100373f001003e3f006005f3f007006b3f001007a3f00100813f00600a23f00700ae3f00100b13f00100c83f00700d53f00700e53f001000040001001d40006003440001003740001003e40006005f40007006b40001007a4000100814000600a24000700ae4000100b14000100c74000700d54000700e540001000041001001d41006003441001003741001003e41006005f41007006b41001007a4100100814100600a24100700ae4100100b14100100c74100700d54100700e541001000042001001d42006003442001003742001003e42006005f42007006b42001007a4200100814200600a24200700ae4200100b14200100c64200800d54200700e542001000043001001d43006003443001003743001005f43007006b43001007a4300100a24300700ae4300100b14300100c64300700d54300700e543001000044001001d44006003444001003744001005f44007006b44001007a4400100a24400700ae4400100b14400100c54400800d54400700e544001000045001001d45006003445001003745001005f45007006b45001007245002007a4500100a24500600ae4500100b14500100c54500700d54500700e545001000046001001d46006003446001003746001005e46007006b46001007146004007a4600100a14600700ae4600100b14600100c54600700d54600700e546001000047001001d47006003447001003747001005e47007006b47001007047006007a4700100a14700700ae4700100b14700100c44700700d54700700e547001000048001001d48006003448001003748001005e48007006b48001007048006007a4800100a14800700ae4800100b14800100c44800700d54800700e548001000049001001d49006003449001003749001005d49008006b49001007049006007a4900100a04900800ae4900100b14900100c34900700d54900700e54900100004a001001d4a00600344a00100374a001005d4a007006b4a00100714a004007a4a00100a04a00700ae4a00100b14a00100c34a00700d54a00700e54a00100004b001001d4b00600344b00100374b001005d4b007006b4b00100724b002007a4b00100a04b00700ae4b00100b14b00100c24b00800d54b00700e54b00100004c001001d4c00600344c00100374c001005c4c008006b4c001007a4c001009f4c00800ae4c00100b14c00100c24c00700d54c00700e54c00100004d001001d4d00600344d00100374d001005c4d007006b4d001007a4d001009e4d00800ae4d00100b14d00100c14d00800d54d00700e54d00100004e001001d4e00600344e00100374e001005b4e008006b4e001007a4e001009e4e00800ae4e00100b14e00100c14e00700d54e00700e54e00100004f001001d4f00600344f00100374f001005a4f009006b4f001007a4f001009d4f00800ae4f00100b14f00100c14f00700d54f00700e54f001000050001001d50006003450001003750001005a50008006b50001007a50001009d5000800ae5000100b15000100c05000700d55000700e550001000051001001d51006003451001003751001005951009006b51001007a51001009c5100800ae5100100b15100100c05100700d55100700e551001000052001001d52006003452001003752001005952008006b52001007a52001009b5200900ae5200100b15200100bf5200700d55200700e552001000053001001d53006003453001003753001005853008006b53001007a53001009b5300800ae5300100b15300100bf5300700d55300700e553001000054001001d54006003454001003754001005754009006b54001007a54001009a5400900ae5400100b15400100be5400800d55400700e554001000055001001d55006003455001003755001005755008006b55001007a5500100995500900ae5500100b15500100be5500700d55500700e555001000056001001d56006003456001003756001005656009006b56001007a5600100995600800ae5600100b15600100bd5600800d55600700e556001000057001001d57006003457001003757001005557009006b57001007a5700100985700900ae5700100b15700100bd5700700d55700700e557001000058001001d58006003458001003758001005458009006b58001007a5800100975800900ae5800100b15800100bc5800800d55800700e558001000059001001d59006003459001003759001005459009006b59001007a5900100975900900ae5900100b15900100bc5900700d55900700e55900100005a001001d5a00600345a00100375a00100535a009006b5a00100715a004007a5a00100965a00900ae5a00100b15a00100bc5a00700d55a00700e55a00100005b001001d5b00600345b00100375b00100525b009006b5b00100705b006007a5b00100955b00900ae5b00100b15b00100bb5b00800d55b00700e55b00100005c001001d5c00600345c00100375c00100525c009006b5c00100705c006007a5c00100945c00900ae5c00100b15c00100bb5c00700d55c00700e55c00100005d001001d5d00600345d00100375d00100515d009006b5d00100705d006007a5d00100945d00900ae5d00100b15d00100ba5d00800d55d00700e55d00100005e001001d5e00600345e00100375e00100505e009006b5e00100715e005007a5e00100935e00900ae5e00100b15e00100ba5e00700d55e00700e55e00100005f001001d5f00600345f00100375f001004f5f009006b5f00100725f002007a5f00100925f00900ae5f00100b15f00100b95f00800d55f00700e55f001000060001001d60006003460001003760001004f60009006b60001007a6000100926000900ae6000100b16000100b96000700d56000700e560001000061001001d61006003461001003761001004e61009006b61001007a6100100916100900ae6100100b16100100b86100800d56100700e561001000062001001d62006003462001003762001004d62009006b62001007a6200100906200900ae6200100b16200100b86200700d56200700e562001000063001001d63006003463001003763001004d63008006b63001007a63001008f6300900ae6300100b16300100b86300700d56300700e563001000064001001d64006003464001003764001004c64009006b64001007a64001008f6400900ae6400100b16400100b76400800d56400700e564001000065001001d65006003465001003765001004b65009006b65001007a65001008e6500900ae6500100b16500100b76500700d56500700e565001000066001001d66006003466001003766001004a66009006b66001007a66001008d6600900ae6600100b16600100b66600800d56600700e566001000067001001d67006003467001003767001004a67009006b67001007a67001008d6700900ae6700100b16700100b66700700d56700700e567001000068001001d68006003468001003768001004968009006b68001007a68001008c6800900ae6800100b16800100b66802b00e568001000069001001d69006003469001003769001004869009006b69001007a69001008b6900900ae6900100b16900100b66902b00e56900100006a001001d6a00600346a00100376a00100486a008006b6a001007a6a001008a6a00900ae6a00100b16a00100b66a02b00e56a00100006b001001d6b00600346b00100376b00100476b009006b6b001007a6b001008a6b00900ae6b00100b16b00100b66b02b00e56b00100006c001001d6c00600346c00100376c00100466c009006b6c001007a6c00100896c00900ae6c00100b16c00100b66c02b00e56c00100006d001001d6d00600346d00100376d00100456d009006b6d001007a6d00100886d00900ae6d00100b16d00100b66d02b00e56d00100006e001001d6e00600346e00100376e00100456e009006b6e001007a6e00100886e00800ae6e00100b16e00100b66e02b00e56e00100006f001001d6f00600346f00100376f00100446f009006b6f001007a6f00100876f00900ae6f00100b16f00100b66f02b00e56f001000070001001d70006003470001003770001004370009006b70001007a7000100867000900ae7000100b17000100d57000700e570001000071001001d71006003471001003771001004371008006b71001007a7100100857100900ae7100100b17100100d57100700e571001000072001001d72006003472001003772001004272009006b72001007a7200100857200900ae7200100b17200100d57200700e572001000073001001d73006003473001003773001004173009006b73001007a7300100847300900ae7300100b17300100d57300700e573001000074001001d74006003474001003774001004074009006b74001007a7400100837400900ae7400100b17400100d57400700e574001000075001001d75006003475001003775001004075009006b75001007a7500100837500800ae7500100b17500100d57500700e575001000076001001d76006003476001003776001003f76009006b76001007a7600100827600900ae7600100b17600100d57600700e576001000077001001d77006003477001003777001003e77009006b77001007a7700100817700900ae7700100b17700100d57700700e577001000078001001d78006003478001003778001003e78008006b78001007a7800100807800900ae7800100b17800100d57800700e578001000079001001d79006003479001003779001003d79029006b79001007a7900100807902800ae7900100b17900100d57900700e57900100007a001001d7a00600347a00100377a001003d7a029006b7a001007a7a00100807a02900ae7a00100b17a00100d57a00700e57a00100007b001001d7b00600347b00100377b001003d7b029006b7b001007a7b00100807b02800ae7b00100b17b00100d57b00700e57b00100007c001001d7c00600347c00100377c001003d7c029006b7c001007a7c00100807c02800ae7c00100b17c00100d57c00700e57c00100007d001001d7d00600347d00100377d001003d7d029006b7d001007a7d00100807d02800ae7d00100b17d00100d57d00700e57d00100007e001001d7e00600347e00100377e001003d7e029006b7e001007a7e00100807e02800ae7e00100b17e00100d57e00700e57e00100007f001001d7f00600347f00100377f001003d7f029006b7f001007a7f00100807f02800ae7f00100b17f00100d57f00700e57f001000080001001d80006003480001003780001003d80029006b80001007a8000100808002900ae8000100b18000100d58000700e580001000081001001d81006003481001003781001003e81027006b81001007a8100100808102800ae8100100b18100100d68100500e581001000082001003482001003782001006b82001007a8200100ae8200100b18200100e582001000083001003483001003783001006b83001007a8300100ae8300100b18300100e583001000084001003484001003784001006b84001007a8400100ae8400100b18400100e584001000085001006b85001007a8500100e585001000186001003386001003886001006a86001007b8600100ad8600100b28600100e486001000287001003287001003987001006987001007c8700100ac8700100b38700100e38700100038802f003a8802f007d8802f00b48802f0]=],
}
local function paintFestiveArt(bb,ox,oy,w,h,cache,phase,rect,theme_id)
    phase=phase==1 and 1 or 0
    local packed=(ADDITIONAL_FESTIVE_ART[theme_id] or (theme_id=="reveillon" and NEW_YEAR_ART or FESTIVE_ART))[phase]
    local art_key=(theme_id or "natalino")..":"..phase
    local sx,sy=w/1024,h/758
    local art_h=math.max(1,math.floor(108*sy))
    local function spans(draw)
        for i=1,#packed,9 do
            local x=tonumber(packed:sub(i,i+2),16)
            local y=tonumber(packed:sub(i+3,i+4),16)
            local rw=tonumber(packed:sub(i+5,i+7),16)
            local shade=tonumber(packed:sub(i+8,i+8),16)
            draw(x,y,rw,shade)
        end
    end
    -- Cache at most two compact BB8 strips. No repeated decoding on each tick.
    cache.festive_art=cache.festive_art or {}
    local strip=cache.festive_art[art_key]
    if not strip and not cache.festive_art_failed and Blitbuffer.new and Blitbuffer.TYPE_BB8 then
        local created
        local ok=pcall(function()
            created=Blitbuffer.new(w,art_h,Blitbuffer.TYPE_BB8)
            created:fill(Blitbuffer.COLOR_WHITE)
            local palette={[0]=panelGray(0),[4]=panelGray(4),[7]=panelGray(7)}
            spans(function(x,y,rw,shade)
                local x0,y0=math.floor(x*sx),math.floor(y*sy)
                local x1,y1=math.floor((x+rw)*sx),math.floor((y+1)*sy)
                if x1>x0 and y1>y0 then created:paintRect(x0,y0,x1-x0,y1-y0,palette[shade] or panelGray(shade)) end
            end)
        end)
        if ok and created then
            strip=created;cache.festive_art[art_key]=strip
        else
            if created then created:free() end
            cache.festive_art_failed=true
        end
    end
    if strip then bb:blitFrom(strip,ox,oy,0,0,w,art_h)
    else
        -- Compatibility fallback; preserve the shape even without BB8 support.
        spans(function(x,y,rw,shade) rect(x,y,rw,1,panelGray(shade)) end)
    end
end

local function paintFestiveMini(id,x,y,rect,bb,ox,oy,w,h,cache)
    local packed=FESTIVE_MINI[id]
    if not packed then return end
    local sx,sy=w/1024,h/758
    local bx,by=math.floor(x*sx),math.floor(y*sy)
    local bw,bh=math.floor((x+230)*sx)-bx,math.floor((y+137)*sy)-by
    local function spans(draw)
        for i=1,#packed,9 do
            draw(tonumber(packed:sub(i,i+2),16),tonumber(packed:sub(i+3,i+4),16),
                 tonumber(packed:sub(i+5,i+7),16),tonumber(packed:sub(i+8,i+8),16))
        end
    end
    cache.festive_mini=cache.festive_mini or {}
    local entry=cache.festive_mini[id]
    if not entry and not cache.festive_mini_failed and Blitbuffer.new and Blitbuffer.TYPE_BB8 then
        local created
        local ok=pcall(function()
            created=Blitbuffer.new(bw,bh,Blitbuffer.TYPE_BB8)
            created:fill(Blitbuffer.COLOR_WHITE)
            spans(function(rx,ry,rw,shade)
                local x0,y0=math.floor((x+rx)*sx)-bx,math.floor((y+ry)*sy)-by
                local x1,y1=math.floor((x+rx+rw)*sx)-bx,math.floor((y+ry+1)*sy)-by
                if x1>x0 and y1>y0 then created:paintRect(x0,y0,x1-x0,y1-y0,panelGray(shade)) end
            end)
        end)
        if ok and created then entry=created;cache.festive_mini[id]=entry
        else if created then created:free() end;cache.festive_mini_failed=true end
    end
    if entry then bb:blitFrom(entry,ox+bx,oy+by,0,0,bw,bh)
    else spans(function(rx,ry,rw,shade)rect(x+rx,y+ry,rw,1,panelGray(shade)) end) end
end
function DigitalClock:_paintDisplay(bb,x,y)
    if not self.panel_open or not self[1] then return end
    self.dimen.x,self.dimen.y=x,y
    local cache=self.visual_painter_cache
    local layout=self.theme_picker and ("themes:"..tostring(self.festive_picker)..":"..tostring(self.theme_picker_page)) or (self.settings_open and ("settings:"..(self.settings_menu or "main")) or tostring(self.page))
    local slot_mode=self.settings_open or self.page==3 or self.page==4
    if not cache or cache.w~=self.dimen.w or cache.h~=self.dimen.h then
        self:_clearPainterCache()
        cache={w=self.dimen.w,h=self.dimen.h,layout=layout,slot_mode=slot_mode,
            texts={},corners={},outlines={},count=0,tick=0}
        self.visual_painter_cache=cache
    elseif cache.layout~=layout then
        for _,mini in pairs(cache.festive_mini or {}) do mini:free() end
        cache.festive_mini=nil;cache.festive_mini_failed=nil
        -- Keep reusable geometry across pages, and keep the original value
        -- cache when both pages use it. Slot entries belong to one layout only.
        if cache.slot_mode or slot_mode then
            for _,entry in pairs(cache.texts) do entry.widget:free() end
            cache.texts={};cache.count=0;cache.tick=0
        end
        cache.layout,cache.slot_mode=layout,slot_mode
    end
    local rect,frame,text,icon,dot,roundfill,outline,tallDigit=panelPainter(bb,x,y,self.dimen.w,self.dimen.h,cache)
    local white,black=Blitbuffer.COLOR_WHITE,Blitbuffer.COLOR_BLACK
    local pale,edge=panelGray(14),panelGray(11)
    local theme=self:_themeSpec()
    local editorial=theme.id=="editorial"
    local function line(x,y,w) rect(x,y,w,1,edge) end
    local function card(x,y,w,h,r,fill,border)
        roundfill(x,y,w,h,r,border or edge)
        roundfill(x+1,y+1,w-2,h-2,r-1,fill or white)
    end
    local function motif()
        -- Distinct pale opaque shades, small enough not to compete with the content.
        for i=6,1,-1 do roundfill(900+(i-1)*10,90,39,43,19,panelGray(14-math.floor((i-1)/2))) end
    end
    local function header(title)
        local date=self:_getDateString():match("^[^\n]+")
        text(date,34,10,800,48,editorial and 25 or 27,not editorial,"left")
        text(os.date("%H:%M"),880,10,111,48,31,true,"right")
        line(34,65,957)
        text(title,34,82,self.settings_open and not self.theme_picker and 530 or 820,61,editorial and 52 or 39,true,"left")
        if theme.motif and not self.settings_open then motif() end
    end
    local function dots()
        for i=1,5 do dot(432+(i-1)*40,732,7,self.page==i) end
    end
    local function battery()
        local ok,cap=pcall(function() return self.powerd:getCapacity() end)
        return ok and tonumber(cap) and cap.."%" or "—"
    end
    local f=self.forecast or {hourly={},daily={}}
    local c=f.current or {}
    local stale=self:_weatherPresentationStale(os.time(),self:_wifiConnected())
    local function weatherNote(x,y,w)
        local msg
        if not self.forecast_stamp then msg="Aguardando previsão"
        elseif stale then
            msg="Dados de "..os.date("%d/%m %H:%M",self.forecast_stamp)
        end
        if msg then text(msg,x,y,w,22,17,false,"left") end
    end
    rect(0,0,1024,758,white)
    if self.settings_open and self.theme_picker then
        -- The approved two standard cards and one grouped festive menu.
        local function button(x,y,w,h,title)
            frame(x,y,w,h,14);text(title,x+6,y,w-12,h,26,true)
        end
        local date=self:_getDateString():match("^[^\n]+")
        text(date,34,10,800,48,27,true,"left")
        text(os.date("%H:%M"),880,10,111,48,31,true,"right")
        line(34,80,957)
        text(self.festive_picker and "Comemorativos" or "Temas",34,91,957,70,42,true,"left")
        if self.festive_picker then
            local page=math.max(1,math.min(5,self.theme_picker_page or 1))
            local first=(page-1)*4+1
            local now=os.date("*t")
            for index=first,math.min(first+3,#SEASONAL_THEMES) do
                local event=SEASONAL_THEMES[index]
                local item=themeSpec(event.id)
                local n=index-first
                local xx,yy=34+(n%2)*488,179+math.floor(n/2)*211
                frame(xx,yy,468,193,18)
                paintFestiveMini(event.id,xx+15,yy+23,rect,bb,x,y,self.dimen.w,self.dimen.h,cache)
                local selected=theme.id==item.id
                if selected then outline(xx,yy,468,193,18,3,black) end
                local names={
                    city={"Aniversário de","São Paulo"},brother={"Aniversário do","irmão"},
                    fatherb={"Aniversário do","pai"},motherb={"Aniversário da","mãe"},
                    work={"Dia do","Trabalhador"},nerd={"Dia do Orgulho","Nerd"},
                    love={"Dia dos","Namorados"},brazil={"Independência","do Brasil"},
                }
                local title=names[event.id]
                if title then
                    text(title[1],xx+255,yy+23,197,28,24,true,"left")
                    text(title[2],xx+255,yy+50,197,30,24,true,"left")
                else text(item.name,xx+255,yy+22,197,39,24,true,"left") end
                local a,b,c=festiveDateLabel(event,now,self.birthdays)
                if a then
                    text(a,xx+255,yy+96,197,31,21,false,"left")
                    if b~="" then text(b,xx+255,yy+124,197,28,21,false,"left") end
                    if c then text(c,xx+255,yy+155,197,27,16,false,"left")
                    elseif event.birthday then text("Editar data",xx+255,yy+155,197,27,17,true,"left") end
                else
                    text("Cadastrar data",xx+255,yy+111,197,33,21,true,"left")
                    text("Toque aqui",xx+255,yy+145,197,28,17,false,"left")
                end
            end
            line(34,602,957)
            button(34,635,205,63,"Anterior")
            button(251,635,522,63,"Voltar")
            button(785,635,205,63,"Próximo")
            text(page.." / 5",34,714,956,30,19,false)
        else
            for index=1,2 do
                local item=KSD_THEMES[index]
                local xx=34+(index-1)*488
                frame(xx,174,468,305,18)
                if self.normal_theme==item.id or not self.normal_theme and theme.id==item.id then outline(xx,174,468,305,18,3,black) end
                if index==1 then
                    for n=1,4 do
                        local bx=xx+25+(n-1)*102+(n>2 and 12 or 0)
                        outline(bx,195,87,154,10,2,black)
                        text(("2045"):sub(n,n),bx+3,198,81,148,105,true)
                    end
                    dot(xx+229,250,5,true);dot(xx+229,294,5,true)
                else text("20:45",xx+25,195,418,154,130,true) end
                text(item.name,xx+25,355,418,55,36,true,"left")
                text(index==1 and "Relógio em cartões" or "Tipografia ampla",xx+25,410,418,32,24,false,"left")
                if self.normal_theme==item.id or not self.normal_theme and theme.id==item.id then
                    text("Selecionado",xx+25,441,418,27,20,true,"left")
                end
            end
            frame(34,496,956,103,18)
            text("Comemorativos",126,507,789,48,33,true,"left")
            text("19 temas · ativação automática por data",126,551,789,38,24,false,"left")
            text("›",922,496,62,103,54,false)
            text("☆",49,496,64,103,43,false)
            button(34,640,956,64,"Voltar às configurações")
        end
        return
    end
    -- Classic settings preview: isolate secondary preferences by category.
    if self.settings_open and not editorial then
        local soft,rule=panelGray(6),panelGray(9)
        local menu=self.settings_menu
        local cs=SETTINGS_LAYOUT.classic
        local function box(x,y,w,h,selected)
            outline(x,y,w,h,18,selected and 3 or 2,selected and black or soft)
        end
        local function label(s,x,y,w,h,sz,bold,align)
            text(s,x,y,w,h,sz,bold,align,false,0)
        end
        local function switch(x,y,on)
            roundfill(x,y,58,30,15,on and black or soft)
            roundfill(x+(on and 31 or 4),y+4,22,22,11,white)
        end
        local function toggle(x,y,w,h,name,status,on,ico)
            box(x,y,w,h)
            icon(ico,x+24,y+(h-32)/2,32,false,0)
            label(name,x+76,y+12,w-166,42,27,true,"left")
            label(status,x+76,y+53,w-166,32,23,false,"left")
            switch(x+w-79,y+(h-30)/2,on)
        end
        local function more(x,y,w,h,name,status,ico)
            box(x,y,w,h)
            icon(ico,x+24,y+(h-32)/2,32,false,0)
            label(name,x+76,y+12,w-155,42,27,true,"left")
            label(status,x+76,y+53,w-155,32,23,false,"left")
            label("›",x+w-66,y,45,h,48,false)
        end
        label(self:_getDateString():match("^[^\n]+"),27,22,800,49,26,true,"left")
        label(os.date("%H:%M"),880,22,117,49,26,true,"right")
        rect(27,80,970,2,rule)
        label(menu=="system" and "Sistema" or menu=="climate" and "Clima" or "Configurações",27,99,730,58,42,true,"left")
        if menu then
            local b=cs.back
            outline(b.x,b.y,b.w,b.h,12,2,soft)
            label("Voltar",b.x+8,b.y,b.w-16,b.h,25,true)
        elseif theme.motif then
            for i=0,5 do roundfill(886+i*15,118,36,26,13,panelGray(15-math.floor(i/2))) end
        end
        local function state(k) return self.preview[k] and "Ativado" or "Desativado" end
        if menu=="system" then
            local wifi=self:_wifiState()
            local status=wifi==nil and "Indisponível" or wifi and (self:_wifiConnected()==false and "Sem conexão" or "Conectado") or (self.preview.wifi and (self.wifi_waits or 0)>0 and "Conectando..." or "Desativado")
            local b=cs.toggles.wifi
            toggle(b.x,b.y,b.w,b.h,"Wi-Fi",status,wifi==nil and self.preview.wifi or wifi,"wifi")
            local b=cs.toggles.eco
            toggle(b.x,b.y,b.w,b.h,"Economia de energia",state("eco"),self.preview.eco,"leaf")
            local b=cs.toggles.auto
            toggle(b.x,b.y,b.w,b.h,"Retorno automático",state("auto"),self.preview.auto,"clock")
            local b=cs.toggles.startup
            toggle(b.x,b.y,b.w,b.h,"Inicialização automática",state("startup"),self.preview.startup,"power")
            local secs=self.preview.timeout
            local b=cs.timeout
            more(b.x,b.y,b.w,b.h,"Retorno ao relógio",secs==30 and "30 segundos" or secs==60 and "1 minuto" or (secs/60).." minutos","clock")
        elseif menu=="climate" then
            local b=cs.toggles.alerts
            toggle(b.x,b.y,b.w,b.h,"Alertas do clima",self:_alertStatus(),self.preview.alerts,"alert")
            local b=cs.interval
            more(b.x,b.y,b.w,b.h,"Atualização do clima",self.preview.interval.." minutos","clock")
        else
            label("Modo de exibição",27,173,970,36,27,true,"left")
            rect(27,216,970,2,rule)
            local m=cs.mode
            for i,v in ipairs(m.values) do
                local xx=m.x+(i-1)*m.step
                local selected=self.preview.night_mode==v
                box(xx,m.y,m.w,m.h,selected)
                icon(({"sun","moon","clock"})[i],xx+22,261,34,false,0)
                label(({"Dia","Noite","Automático"})[i],xx+72,233,230,90,29,true,"left")
            end
            label("Iluminação da tela",27,350,650,36,27,true,"left")
            local auto=self.preview.brightness_auto
            local level=auto and self.frontlight_percent or self.preview.brightness
            if auto and self.frontlight_percent==nil then level=nil end
            label(level~=nil and level.."%" or "—",856,350,141,36,29,true,"right")
            box(27,397,970,128)
            local c=auto and soft or black
            local g=auto and 6 or 0
            local minus,plus,sl=cs.minus,cs.plus,cs.slider
            outline(minus.x,minus.y,minus.w,minus.h,12,2,c)
            outline(plus.x,plus.y,plus.w,plus.h,12,2,c)
            text("−",minus.x,minus.y,minus.w,minus.h,33,true,nil,false,g)
            text("+",plus.x,plus.y,plus.w,plus.h,33,true,nil,false,g)
            roundfill(sl.x,sl.y+23,sl.w,8,4,panelGray(11))
            if level and level>0 then roundfill(sl.x,sl.y+23,sl.w*level/100,8,4,c) end
            if level then roundfill(sl.x+sl.w*level/100-10,sl.y+17,20,20,10,c) end
            label("Brilho automático",47,475,650,39,25,false,"left")
            switch(918,479,auto)
            for _,v in ipairs({{"Temas","ksd_grid","themes"},{"Sistema","ksd_wol_gear","system"},{"Clima","sun","climate"}}) do
                local b=cs.menus[v[3]]
                local xx=b.x
                box(xx,b.y,b.w,b.h)
                icon(v[2],xx+22,582,35,false,0,v[2]=="ksd_wol_gear" and 64 or nil)
                label(v[1],xx+72,553,198,95,29,true,"left")
                label("›",xx+270,553,33,95,43,false)
            end
        end
        rect(27,676,970,2,rule)
        local status=(self.preferences_unsaved or not self.persistence) and self:_preferencesStatus()
            or "Bateria: "..battery().." · Wi-Fi "..(self:_wifiConnected()==true and "conectado" or "offline")
        label(status,34,710,391,36,18,false,"left")
        icon("ksd_chevron",490,715,30,false,0)
        outline(600,701,262,45,12,2,soft)
        label("Buscar atualizações",606,701,250,45,21,true)
        label("V1.10.21",870,710,121,36,19,false,"right")
        return
    end
    if self.settings_open then
        header("Configurações")
        local t=SETTINGS_LAYOUT.theme
        if editorial then line(t.x,t.y+t.h-1,t.w) else frame(t.x,t.y,t.w,t.h,14) end
        text("Tema: "..theme.name,t.x+15,t.y,t.w-53,t.h,26,true,"left")
        icon("ksd_chevron",t.x+t.w-42,t.y+13,29)
        text("Modo de exibição",34,142,957,42,29,true,"left")
        local m=SETTINGS_LAYOUT.mode
        local names={"Dia","Noite","Automático"}
        local icons={"sun","moon","clock"}
        for i,v in ipairs(m.values) do
            local xx=m.x+(i-1)*m.step;local on=self.preview.night_mode==v
            if editorial then
                text(names[i],xx+5,m.y,m.w-10,m.h-5,32,on)
                if on then rect(xx,m.y+m.h-4,m.w,4,black)
                else line(xx,m.y+m.h-1,m.w) end
            else
                card(xx,m.y,m.w,m.h,20,on and panelGray(13) or white,on and black or edge)
                if on then outline(xx,m.y,m.w,m.h,20,2,black) end
                icon(icons[i],xx+22,m.y+22,32)
                text(names[i],xx+75,m.y,m.w-88,m.h,28,true,"left")
            end
        end
        names={"Wi-Fi","Economia de energia","Retorno automático","Inicialização automática","Alertas do clima","Brilho automático"}
        icons={"wifi","leaf","clock","power","alert","sun"}
        for i,k in ipairs(SETTINGS_LAYOUT.toggle.keys) do
            local xx,yy,ww,hh=settingsToggleRect(i)
            local on=self.preview[k];local status=on and "Ativado" or "Desativado"
            if k=="wifi" then
                local state=self:_wifiState()
                if state~=nil then on=state;status=state and "Ativado" or "Desativado" end
                if state==nil then status="Indisponível"
                elseif state and self:_wifiConnected()==false then status="Sem conexão"
                elseif state then status="Conectado"
                elseif self.preview.wifi and (self.wifi_waits or 0)>0 then status="Conectando..." end
            elseif k=="alerts" then status=self:_alertStatus() end
            if editorial then
                text(names[i],xx+4,yy+1,ww-90,36,27,true,"left")
                text(status,xx+4,yy+36,ww-90,27,21,false,"left")
                line(xx,yy+hh-1,ww)
            else
                card(xx,yy,ww,hh,18,pale)
                icon(icons[i],xx+16,yy+21,26)
                text(names[i],xx+56,yy+2,ww-145,34,25,true,"left")
                text(status,xx+56,yy+34,ww-145,28,19,false,"left")
            end
            roundfill(xx+ww-75,yy+20,56,27,14,on and black or edge)
            roundfill(xx+ww-(on and 43 or 72),yy+23,21,21,11,white)
        end
        local minus,plus,sl=SETTINGS_LAYOUT.minus,SETTINGS_LAYOUT.plus,SETTINGS_LAYOUT.slider
        local automatic=self.preview.brightness_auto
        -- Automatic mode reports the last successfully applied request.
        local level=self.preview.brightness
        if automatic then level=self.frontlight_percent end
        text("Iluminação da tela",34,518,435,38,26,true,"left")
        if automatic then text("Automático",490,518,330,38,21,false,"left") end
        text(level~=nil and (level.."%") or "—",855,518,136,38,26,true,"right")
        for i,b in ipairs({minus,plus}) do
            if editorial then
                if not automatic then line(b.x,b.y+b.h-1,b.w) end
            elseif automatic then card(b.x,b.y,b.w,b.h,12,pale)
            else frame(b.x,b.y,b.w,b.h,12) end
            text(i==1 and "−" or "+",b.x,b.y,b.w,b.h,30,not editorial or not automatic)
        end
        if editorial then
            rect(sl.x,sl.y+21,sl.w,3,edge)
            if level and level>0 then rect(sl.x,sl.y+20,sl.w*level/100,5,automatic and panelGray(7) or black) end
        else
            roundfill(sl.x,sl.y+19,sl.w,8,4,panelGray(12))
            if level and level>0 then roundfill(sl.x,sl.y+19,sl.w*level/100,8,4,automatic and panelGray(7) or black) end
        end
        if level then dot(sl.x+sl.w*level/100,sl.y+23,10,true) end
        local secs=self.preview.timeout
        local label=secs==30 and "30 segundos" or secs==60 and "1 minuto" or (secs/60).." minutos"
        for _,v in ipairs({{SETTINGS_LAYOUT.timeout,"Retorno ao relógio",label},{SETTINGS_LAYOUT.interval,"Atualização do clima",self.preview.interval.." minutos"}}) do
            local b=v[1]
            if editorial then
                line(b.x,b.y+b.h-1,b.w)
                text(v[2],b.x+4,b.y+1,b.w-8,29,23,false,"left")
                text(v[3],b.x+4,b.y+30,b.w-8,30,27,true,"left")
            else
                card(b.x,b.y,b.w,b.h,16,white)
                text(v[2],b.x+16,b.y+2,b.w-32,32,23,true,"left")
                text(v[3],b.x+16,b.y+31,b.w-32,29,21,false,"left")
            end
        end
        line(34,703,957)
        local status=(self.preferences_unsaved or not self.persistence) and self:_preferencesStatus()
            or "Bateria: "..battery().." · Wi-Fi "..(self:_wifiConnected()==true and "conectado" or "offline")
        text(status,34,710,391,36,18,false,"left")
        text("⌃",470,708,84,44,25,true)
        if editorial then line(600,749,262) else frame(600,711,262,39,14) end
        text("Buscar atualizações",606,711,250,39,21,true)
        text("V1.10.21",870,710,121,36,19,false,"right")
        return
    end
    if self.page==1 then
        if theme.id=="editorial" then
            icon("wifi",817,20,30);rect(860,15,1,36,edge)
            local charge=battery();local percent=tonumber(charge:match("^(%d+)%%$"))
            frame(874,24,35,20,3);rect(910,30,3,8)
            if percent then rect(878,28,27*math.max(0,math.min(100,percent))/100,12) end
            text(charge,920,12,71,43,24,false,"right")
            if self:_wifiConnected()~=true then rect(814,34,37,2) end
            -- Editorial cover: real time/date, forecast and alerts only.
            -- The supplied reference uses a large unboxed left-aligned clock.
            local bounds=theme.clock
            text(os.date("%H:%M"),bounds[1],bounds[2],bounds[3],bounds[4],312,true,"left")
            local date=self:_getDateString()
            local main,holiday=date:match("^([^\n]*)\n(.*)$")
            text(main or date,44,350,936,55,40,false,"left")
            if holiday then text(holiday,44,407,936,34,24,false,"left") end
            line(44,449,936)
            icon(iconFor(c[3],c[10]),44,473,80)
            text(unit(c[2],"°"),144,458,223,111,90,true,"left")
            rect(384,475,1,77,edge)
            text(labelFor(c[3]),410,459,570,63,36,false,"left")
            text(WEATHER_CITY,410,524,570,45,25,false,"left")
            weatherNote(44,570,936)
            line(44,603,936)
            text("Máxima",44,613,181,40,25,false,"left")
            text(unit(c[5],"°"),230,606,200,54,43,true,"left")
            rect(512,613,1,46,edge)
            text("Mínima",544,613,181,40,25,false,"left")
            text(unit(c[4],"°"),730,606,250,54,43,true,"left")
            self.alert_hit=nil
            local active=self:_activeAlerts()
            if #active>0 then
                local a=active[1]
                line(44,669,936)
                icon("alert",55,675,24)
                text((self:_alertsStale() and "Aviso anterior · " or "INMET · ")..a[3].." · "..a[4].." · Toque",90,669,878,36,20,true)
                self.alert_hit={44,669,936,36}
            end
            dots();return
        end
        local festive=theme.festive
        local clock_card=festive and FESTIVE_CARD or CLOCK_CARD
        if festive then
            paintFestiveArt(bb,x,y,self.dimen.w,self.dimen.h,cache,self.festive_phase,rect,theme.id)
            if theme.id=="reveillon" then text("Feliz Ano Novo",319,27,386,58,45,true)
            elseif theme.id=="natalino" then text("Feliz Natal",405,48,248,58,44,true)
            else text(theme.description,290,24,444,64,42,true) end
        else
            -- A small rounded monochrome detail, outside the digit area.
            -- Quantize to the panel's native 16 shades, no alpha or overlays.
            for i=0,87 do
                local dx=math.min(i+0.5,88-i-0.5)
                local inset=dx<11 and math.floor(11-math.sqrt(121-(11-dx)^2)+0.5) or 0
                rect(902+i,15+inset,1,22-2*inset,panelGray(14-math.floor(i*5/87+0.5)))
            end
        end
        local active=self:_activeAlerts()
        local height=#active>0 and clock_card.alert_h or clock_card.h
        local hm=os.date("%H%M")
        for i,xx in ipairs(clock_card.x) do
            outline(xx,clock_card.y,clock_card.w,height,clock_card.r,2,black)
            tallDigit(hm:sub(i,i),xx+17,clock_card.y+31,clock_card.w-34,height-62,clock_card.font)
        end
        local mid=clock_card.y+height/2
        dot(512,mid-42,15,true);dot(512,mid+42,15,true)
        line(48,581,928)
        icon(iconFor(c[3],c[10]),80,606,82)
        text(unit(c[2],"°"),170,593,150,90,76,true)
        text("Máx. "..unit(c[5],"°"),326,601,158,40,27,false,"left")
        text("Mín. "..unit(c[4],"°"),326,642,158,40,27,false,"left")
        rect(512,597,1,85,edge)
        local date,di=self:_getDateString()
        local main,holiday=date:match("^([^\n]*)\n(.*)$")
        local day,rest=(main or date):match("^(.-), (.*)$")
        icon(di or "calendar",566,610,56)
        text((day or date)..(day and "," or ""),645,598,330,43,26,false,"left")
        if rest then text(rest,645,639,330,43,26,false,"left") end
        if holiday then text(holiday,540,684,445,24,18,false,"left") end
        weatherNote(48,684,470)
        self.alert_hit=nil
        if #active>0 then
            local a=active[1];local old=self:_alertsStale()
            card(52,540,920,36,12,pale,edge)
            icon("alert",63,546,24)
            text((old and "Aviso anterior · " or "INMET · ")..a[3].." · "..a[4].." · Toque",96,540,862,36,20,true)
            self.alert_hit={52,540,920,36}
        end
        dots();return
    end
    -- Editorial interior pages use the exact existing interaction and dirty
    -- rectangles. The alternate painter never sends commands or starts timers.
    if editorial and self.page==2 then
        header("Iluminação")
        text("Dispositivos",36,150,447,40,28,true,"left")
        text("Grupo",542,150,447,40,28,true,"left")
        line(36,192,447);line(542,192,447)
        rect(515,151,1,488,edge)
        local d,p=MAGIC_LAYOUT.device,MAGIC_LAYOUT.power
        for i,l in ipairs(self.lights) do
            local yy=d.y+(i-1)*d.step
            text(l.name,d.x+4,yy+12,340,53,42,true,"left")
            local status=l.status or "A consultar"
            if l.on==true then status="Ligada · "..(l.level and ("~"..l.level.."%") or "—")
            elseif l.on==false then status="Desligada" end
            text(status,d.x+4,yy+65,340,37,25,false,"left")
            icon("power",p.x+22,yy+p.y+4,29)
            text(l.on==true and "Desligar" or l.on==false and "Ligar" or "Alternar",p.x+1,yy+p.y+34,p.w-2,32,19,true)
            line(p.x+2,yy+p.y+p.h-1,p.w-4)
            line(d.x,yy+d.h-1,d.w)
        end
        for _,b in ipairs(MAGIC_LAYOUT.group) do
            icon("power",b.x+8,b.y+12,29)
            text(b.action=="on" and "Ligar" or "Desligar",b.x+8,b.y+44,b.w-16,57,37,true,"left")
            text("todas",b.x+8,b.y+103,b.w-16,32,25,false,"left")
            line(b.x,b.y+b.h-1,b.w)
        end
        rect(765,210,1,146,edge)
        text("Cenas",542,393,447,40,29,true,"left");line(542,437,447)
        local q=MAGIC_LAYOUT.scene
        for i,b in ipairs(MAGIC_LAYOUT.scenes) do
            local xx=q.x+(i-1)*q.step
            local active=self.scene==b.index
            if i>1 then rect(xx-4,q.y+10,1,q.h-12,edge) end
            icon(b.icon,xx+(q.w-38)/2,q.y+13,38)
            text(MAGIC_SCENE_NAMES[b.index],xx+2,q.y+60,q.w-4,41,22,true)
            if active then
                text("Ativa",xx+2,q.y+105,q.w-4,28,20,false)
                rect(xx,q.y+q.h-3,q.w,3,black)
            else line(xx,q.y+q.h-1,q.w) end
        end
        text(self.magic_status or "Controle de iluminação",500,659,491,36,19,false,"right")
    elseif editorial and self.page==3 then
        header("Clima do dia")
        text(WEATHER_CITY,36,151,460,37,27,true,"left")
        text((stale and "Anterior · " or "Agora · ")..labelFor(c[3]),36,190,460,40,27,false,"left")
        text(unit(c[2],"°"),36,230,335,141,145,true,"left")
        icon(iconFor(c[3],c[10]),371,260,96)
        text("Sensação: "..unit(c[6],"°C"),36,375,460,45,27,false,"left")
        rect(516,151,1,270,edge)
        local details={{"Máxima",unit(c[5],"°")},{"Mínima",unit(c[4],"°")},
            {"Umidade",unit(c[7],"%")},{"Vento",unit(c[8]," km/h")}}
        for i,v in ipairs(details) do
            local xx=548+((i-1)%2)*226;local yy=170+math.floor((i-1)/2)*126
            text(v[1],xx,yy,210,35,25,false,"left")
            text(v[2],xx,yy+36,210,73,48,true,"left")
            line(xx,yy+116,210)
        end
        line(34,438,957)
        text("Previsão por horário",34,446,957,44,33,true,"left")
        local hours={};local now=os.date("%Y-%m-%dT%H:00")
        for _,v in ipairs(f.hourly) do if v[2]>=now and v[2]:sub(1,10)==now:sub(1,10) then hours[#hours+1]=v end end
        table.sort(hours,function(a,b)return a[2]<b[2] end)
        if #hours==0 then text("Previsão por hora indisponível",34,501,957,158,28,true) end
        for i=1,math.min(8,#hours) do
            local v=hours[i];local xx=34+(i-1)*121
            if i>1 then rect(xx-5,503,1,151,edge) end
            text(v[2]:sub(12,13).."h",xx+4,507,102,39,25,true)
            icon(iconFor(v[4],v[5]),xx+35,551,40)
            text(unit(v[3],"°"),xx+4,600,102,49,39,true)
        end
        local rise,set=self:_solarTimes(os.date("*t"))
        local function hm(n) return string.format("%02d:%02d",math.floor(n/60)%24,n%60) end
        weatherNote(34,671,450)
        text("Nascer ~"..hm(rise).." · Pôr ~"..hm(set),490,665,501,30,19,false,"right")
    elseif editorial and self.page==4 then
        header("Previsão semanal")
        text(WEATHER_CITY.." · próximos 7 dias",34,145,957,42,25,false,"left")
        local cols={{34,176,"Dia"},{220,326,"Condição"},{555,122,"Máx."},{686,122,"Mín."},{817,174,"Chuva"}}
        for i,v in ipairs(cols) do text(v[3],v[1],190,v[2],38,23,true,i<=2 and "left" or "center") end
        rect(34,229,957,2,black)
        local upcoming={};local today=os.date("%Y-%m-%d")
        for _,v in ipairs(f.daily) do if v[2]>=today then upcoming[#upcoming+1]=v end end
        local months={"jan","fev","mar","abr","mai","jun","jul","ago","set","out","nov","dez"}
        for i=1,7 do
            local v=upcoming[i] or {};local yy=231+(i-1)*60
            local wd,dt=weekday(v[2]);local day,month=dt:match("^(%d+)/(%d+)$")
            text(wd,34,yy+3,83,53,29,i==1,"left")
            text(day and (day.." "..months[tonumber(month)]) or dt,118,yy+3,93,53,23,false,"left")
            icon(iconFor(v[5]),220,yy+11,38)
            text(labelFor(v[5]),266,yy+3,280,53,25,false,"left")
            text(unit(v[4],"°"),555,yy+2,122,55,39,true)
            text(unit(v[3],"°"),686,yy+2,122,55,34,false)
            text(unit(v[6],"%"),817,yy+2,174,55,30,false)
            line(34,yy+59,957)
        end
        weatherNote(34,665,957)
    elseif editorial and self.page==5 then
        header("Dispositivos")
        text("Acer Nitro 5",34,184,680,93,69,true,"left")
        text("Estado",34,283,210,43,27,false,"left")
        local status=self.wol_status or (self.wol_device and "Pronto para ligar" or "Não cadastrado")
        -- Retain the exact V1.10.0 regional status refresh rectangle.
        text(status,255,283,465,43,33,true,"left")
        text(self.wol_device and "Wake-on-LAN · Rede local" or "Cadastre o endereço MAC",34,335,680,42,24,false,"left")
        rect(734,217,1,131,edge)
        local p=WOL_LAYOUT.power
        icon("power",p.x+(p.w-43)/2,p.y+12,43)
        text("Ligar",p.x+8,p.y+62,p.w-16,62,41,true)
        line(p.x,p.y+p.h-1,p.w)
        line(34,410,957)
        for _,v in ipairs({{WOL_LAYOUT.edit,"Cadastrar / editar"},{WOL_LAYOUT.verify,"Verificar estado"}}) do
            local b=v[1]
            text(v[2],b.x+8,b.y,b.w-52,b.h-3,34,true,"left")
            line(b.x,b.y+b.h-1,b.w)
            icon("ksd_chevron",b.x+b.w-36,b.y+30,28)
        end
        if self.wol_device and not self.wol_device.ip then
            text("IP opcional para verificar se o notebook responde.",34,561,957,50,23,false,"left")
        elseif self.wol_device then
            text("A ausência de resposta não confirma desligamento.",34,561,957,50,23,false,"left")
        end
    elseif self.page==2 then
        -- Owner-approved Classic lighting screen: thin contours, no fill,
        -- two columns, one shared top and bottom edge on the final row.
        local m=MAGIC_LAYOUT.classic
        local d,p,q=m.device,m.power,m.scene
        -- Use dark native E-Ink shades and a two-pixel border. Thin
        -- regular glyphs and pale one-pixel contours washed out on the PW2.
        local soft,medium,rule=panelGray(6),panelGray(4),panelGray(9)
        local function lightCard(x,y,w,h,r,border)
            roundfill(x,y,w,h,r,border)
            roundfill(x+2,y+2,w-4,h-4,r-2,white)
        end
        local date=self:_getDateString():match("^[^\n]+")
        text(date,27,22,800,49,26,true,"left",false,0)
        text(os.date("%H:%M"),880,22,117,49,26,true,"right",false,0)
        rect(27,80,970,2,rule)
        text("Iluminação",27,99,800,58,42,true,"left",false,0)
        -- Subtle, flat e-ink accent. No alpha or image assets.
        if theme.motif then
            for i=0,5 do
                roundfill(886+i*15,118,36,26,13,panelGray(15-math.floor(i/2)))
            end
        end
        local function sectionTitle(label,xx,yy,ww)
            text(label,xx,yy,ww,42,25,true,"left",false,0)
            rect(xx,yy+51,ww,2,rule)
        end
        sectionTitle("Dispositivos",d.x,180,d.w)
        sectionTitle("Grupo",q.x,180,493)
        for i,l in ipairs(self.lights) do
            local yy=d.y+(i-1)*d.step
            lightCard(d.x,yy,d.w,d.h,18,soft)
            local ix,iy=d.x+34,yy+49
            if i==1 then icon("ksd_bed",ix,iy,25,false,0)
            else
                -- The approved preview uses a compact grid/brick glyph.
                outline(ix+3,iy+3,20,19,2,1,black)
                rect(ix+3,iy+9,20,1,black);rect(ix+3,iy+16,20,1,black)
                rect(ix+9,iy+3,1,19,black);rect(ix+16,iy+3,1,19,black)
            end
            text(l.name,d.x+90,yy+25,245,38,29,true,"left",false,0)
            local status=l.status or "A consultar"
            if l.on==true then status="Ligada · "..(l.level and ("~"..l.level.."%") or "—")
            elseif l.on==false then status="Desligada" end
            text(status,d.x+90,yy+66,245,30,21,false,"left",false,l.on==nil and 3 or 0)
            local unavailable=l.on==nil
            lightCard(p.x,yy+p.y,p.w,p.h,14,unavailable and panelGray(8) or medium)
            icon("power",p.x+(p.w-25)/2,yy+p.y+(p.h-25)/2,25,false,unavailable and 6 or 0)
        end
        for _,b in ipairs(m.group) do
            lightCard(b.x,b.y,b.w,b.h,18,medium)
            icon("power",b.x+(b.w-25)/2,b.y+48,25,false,0)
            text(b.label,b.x+6,b.y+83,b.w-12,40,25,true,nil,false,0)
        end
        sectionTitle("Cenas",q.x,456,493)
        for i,b in ipairs(MAGIC_LAYOUT.scenes) do
            local xx=q.x+(i-1)*q.step;local on=self.scene==b.index
            lightCard(xx,q.y,q.w,q.h,17,on and black or soft)
            if on then outline(xx,q.y,q.w,q.h,17,2,black) end
            icon(b.icon,xx+(q.w-25)/2,q.y+22,25,false,0)
            text(MAGIC_SCENE_NAMES[b.index],xx+3,q.y+65,q.w-6,30,20,true,nil,false,0)
        end
        rect(27,676,970,2,rule)
        local nav=m.nav
        for i=1,5 do
            local cx=nav.x+nav.step*(i-0.5)
            roundfill(cx-nav.r,nav.cy-nav.r,2*nav.r,2*nav.r,nav.r,self.page==i and black or medium)
            if self.page~=i then roundfill(cx-nav.r+1,nav.cy-nav.r+1,2*nav.r-2,2*nav.r-2,nav.r-1,white) end
        end
        local f=m.status
        text(self.magic_status or "Controle de iluminação",f.x,f.y,f.w,f.h,20,false,"right",false,0)
        return
    elseif self.page==3 or self.page==4 then
        -- Classic weather views share the owner-approved lighting palette and footer.
        local m=DAILY_WEATHER_LAYOUT
        local soft,medium,rule=panelGray(6),panelGray(4),panelGray(9)
        local function weatherCard(xx,yy,ww,hh,r,border)
            roundfill(xx,yy,ww,hh,r,border or soft)
            roundfill(xx+2,yy+2,ww-4,hh-4,r-2,white)
        end
        local date=self:_getDateString():match("^[^\n]+")
        text(date,27,22,800,49,26,true,"left",false,0)
        text(os.date("%H:%M"),880,22,117,49,26,true,"right",false,0)
        rect(27,80,970,2,rule)
        text(self.page==3 and "Clima do dia" or "Clima semanal",27,99,800,58,42,true,"left",false,0)
        if theme.motif then
            for i=0,5 do
                roundfill(886+i*15,118,36,26,13,panelGray(15-math.floor(i/2)))
            end
        end
        text(WEATHER_CITY,27,180,436,42,25,false,"left",false,0)
        rect(27,231,970,2,rule)
        if self.page==3 then
            -- One spacious overview: current temperature and the daily extremes.
            -- Secondary meteorological measurements remain in the cache/Editorial.
            local a=m.current
            weatherCard(a.x,a.y,a.w,a.h,18)
            icon(iconFor(c[3],c[10]),a.x+45,a.y+31,107,false,0)
            text(unit(c[2],"°"),a.x+183,a.y+10,335,136,128,true,"left",false,0)
            text((stale and self.forecast_stamp and "Anterior · " or "")..labelFor(c[3]),a.x+20,a.y+149,510,44,28,false,nil,false,0)
            rect(a.x+549,a.y+36,2,a.h-72,rule)
            for i,v in ipairs({{"Máxima",unit(c[5],"°")},{"Mínima",unit(c[4],"°")}}) do
                local xx=a.x+569+(i-1)*196
                text(v[1],xx,a.y+50,185,35,24,false,nil,false,0)
                text(v[2],xx,a.y+88,185,71,58,true,nil,false,0)
            end

            text("Previsão por horário",27,470,970,38,25,true,"left",false,0)
            rect(27,515,970,2,rule)
            local hours={};local now=os.date("%Y-%m-%dT%H:00")
            for _,v in ipairs(f.hourly) do if v[2]>=now and v[2]:sub(1,10)==now:sub(1,10) then hours[#hours+1]=v end end
            table.sort(hours,function(l,r)return l[2]<r[2] end)
            local h=m.hour
            weatherCard(h.x,h.y,h.w,h.h,18)
            if #hours==0 then
                text("Previsão por hora indisponível",h.x+12,h.y,h.w-24,h.h,24,true,nil,false,0)
            end
            local count=math.min(8,#hours)
            for i=1,count do
                local v=hours[i]
                -- Distribute the remaining hours across the same full-width card,
                -- eliminating redundant per-hour frames and retaining every slot.
                local cell=h.w/count
                local xx=h.x+(i-1)*cell
                text(v[2]:sub(12,13).."h",xx+4,h.y+7,cell-8,30,22,false,nil,false,0)
                icon(iconFor(v[4],v[5]),xx+(cell-33)/2,h.y+42,33,false,0)
                text(unit(v[3],"°"),xx+4,h.y+79,cell-8,35,29,true,nil,false,0)
            end
        else
            -- One outlined card: date and condition over a compact weekly matrix.
            local a=m.week
            weatherCard(a.x,a.y,a.w,a.h,18)
            local by_date={}
            for _,v in ipairs(f.daily) do by_date[v[2]]=v end
            local now=os.date("*t")
            local start=a.x+a.label_w+8
            local cell=(a.x+a.w-8-start)/7
            rect(a.x+15,a.y+151,a.w-30,2,rule)
            rect(a.x+15,a.y+304,a.w-30,2,rule)
            local rows={{"Máxima",a.y+167},{"Mínima",a.y+241},{"Chuva",a.y+333}}
            for _,r in ipairs(rows) do
                text(r[1],a.x+13,r[2],a.label_w-12,44,22,false,"left",false,0)
            end
            for i=1,7 do
                local day=os.time{year=now.year,month=now.month,day=now.day+i-1,hour=12}
                local date=os.date("%Y-%m-%d",day)
                local v=by_date[date] or {}
                local wd,dt=weekday(date)
                local xx=start+cell*(i-1)
                text(i==1 and "Hoje" or wd,xx+3,a.y+15,cell-6,33,25,true,nil,false,0)
                text(dt,xx+3,a.y+51,cell-6,30,21,false,nil,false,0)
                if tonumber(v[5]) then
                    icon(iconFor(v[5]),xx+(cell-52)/2,a.y+91,52,false,0)
                else
                    text("—",xx+3,a.y+91,cell-6,52,27,false,nil,false,0)
                end
                text(unit(v[4],"°"),xx+3,rows[1][2],cell-6,44,39,true,nil,false,0)
                text(unit(v[3],"°"),xx+3,rows[2][2],cell-6,44,33,false,nil,false,0)
                text(unit(v[6],"%"),xx+3,rows[3][2],cell-6,44,25,false,nil,false,0)
            end
        end

        rect(27,676,970,2,rule)
        local last=self.forecast_stamp and ((stale and "Dados de " or "Atualizado ")..os.date("%d/%m %H:%M",self.forecast_stamp)) or "Aguardando previsão"
        text(last,27,690,387,40,20,false,"left",false,0)
        local nav=m.nav
        for i=1,5 do
            local cx=nav.x+nav.step*(i-0.5)
            roundfill(cx-nav.r,nav.cy-nav.r,2*nav.r,2*nav.r,nav.r,self.page==i and black or medium)
            if self.page~=i then roundfill(cx-nav.r+1,nav.cy-nav.r+1,2*nav.r-2,2*nav.r-2,nav.r-1,white) end
        end
        -- Unframed refresh arrow at the owner's marked footer position.
        -- The invisible touch target is larger than the icon itself.
        local btn=m.refresh
        icon("ksd_refresh",btn.x+(btn.w-28)/2,btn.y+(btn.h-28)/2,28,false,self.weather_pid and 6 or 0)
        local status
        if not self.preview.wifi or self:_wifiConnected()==false or self.weather_refresh_error=="Sem conexão Wi-Fi" then status="Sem Wi-Fi"
        elseif self.weather_pid then status="Atualizando..."
        elseif self.weather_refresh_error=="Falha na consulta" then status="Falha no clima"
        elseif self.weather_refresh_error then status="Indisponível"
        else status="Auto · "..math.floor(self:_weatherInterval()/60).." min" end
        local ff=m.footer
        text(status,ff.x,ff.y,ff.w,ff.h,20,false,"right",false,0)
        return
    elseif self.page==5 then
        local m=WOL_LAYOUT.classic
        local soft,medium,rule=panelGray(6),panelGray(4),panelGray(9)
        local function deviceCard(b,r,border)
            roundfill(b.x,b.y,b.w,b.h,r,border or soft)
            roundfill(b.x+2,b.y+2,b.w-4,b.h-4,r-2,white)
        end
        local date=self:_getDateString():match("^[^\n]+")
        text(date,27,22,800,49,26,true,"left",false,0)
        text(os.date("%H:%M"),880,22,117,49,26,true,"right",false,0)
        rect(27,80,970,2,rule)
        text("Dispositivos",27,99,800,58,42,true,"left",false,0)
        if theme.motif then
            for i=0,5 do
                roundfill(886+i*15,118,36,26,13,panelGray(15-math.floor(i/2)))
            end
        end
        local open=self.wol_menu_open
        text(open and "Opções do notebook" or "Notebook",27,180,742,42,25,false,"left",false,0)
        rect(27,231,970,2,rule)
        if open then
            local mb=m.back
            deviceCard(mb,12)
            text("Voltar",mb.x+8,mb.y,mb.w-16,mb.h,25,true,nil,false,0)
            for _,v in ipairs({{m.edit,"Cadastrar / editar","›"},{m.verify,"Verificar estado",""}}) do
                local b=v[1]
                deviceCard(b,18)
                text(v[2],b.x+32,b.y,b.w-150,b.h,34,true,"left",false,0)
                if v[3]~="" then
                    text(v[3],b.x+b.w-110,b.y,82,b.h,47,false,nil,false,0)
                else
                    icon("ksd_refresh",b.x+b.w-87,b.y+36,44,false,0)
                end
            end
            if self.wol_device and not self.wol_device.ip then
                text("IP opcional para verificar se o notebook responde.",27,545,970,54,23,false,"left",false,0)
            elseif self.wol_device then
                text("A ausência de resposta não confirma desligamento.",27,545,970,54,23,false,"left",false,0)
            end
        else
            deviceCard(m.card,18)
            -- Native e-ink laptop pictogram.
            outline(77,324,146,91,10,4,black)
            roundfill(63,416,174,14,5,black)
            rect(121,419,58,3,white)
            text("Acer Nitro 5",255,288,370,61,46,true,"left",false,0)
            local status=self.wol_status or (self.wol_device and "Pronto para ligar" or "Não cadastrado")
            text(status,255,354,370,52,27,false,"left",false,0)
            text(self.wol_device and "Wake-on-LAN · Rede local" or "Cadastre o endereço MAC",255,415,370,43,23,false,"left",false,0)
            local mb=m.menu
            deviceCard(mb,18)
            icon("ksd_wol_gear",mb.x+(mb.w-64)/2,mb.y+(mb.h-64)/2,64,false,0,64)
            local b=m.power
            deviceCard(b,18,self.wol_device and soft or rule)
            icon("power",b.x+(b.w-53)/2,b.y+39,53,false,self.wol_device and 0 or 6)
            text("Ligar",b.x+10,b.y+105,b.w-20,53,34,true,nil,false,self.wol_device and 0 or 6)
        end
        rect(27,676,970,2,rule)
        local nav=MAGIC_LAYOUT.classic.nav
        for i=1,5 do
            local cx=nav.x+nav.step*(i-0.5)
            roundfill(cx-nav.r,nav.cy-nav.r,2*nav.r,2*nav.r,nav.r,self.page==i and black or medium)
            if self.page~=i then roundfill(cx-nav.r+1,nav.cy-nav.r+1,2*nav.r-2,2*nav.r-2,nav.r-1,white) end
        end
        return
    end
    line(34,703,957);dots()
end

function DigitalClock:_paintMagicControls(bb,x,y)
    local menu=self.magic_controls
    if not menu or self.magic_wizard~=menu or not self:_magicVisible() then return end
    local rect,_,text,_,_,roundfill,outline=panelPainter(bb,x,y,self.dimen.w,self.dimen.h,self.visual_painter_cache)
    local white,black=Blitbuffer.COLOR_WHITE,Blitbuffer.COLOR_BLACK
    local pale,edge=panelGray(14),panelGray(11)
    if self.preview and self.preview.theme=="editorial" then
        rect(menu.x,menu.y,menu.w,menu.h,black)
        rect(menu.x+2,menu.y+2,menu.w-4,menu.h-4,white)
        text(menu.title,menu.x+menu.pad+8,menu.y+4,menu.w-2*menu.pad-16,menu.title_h-8,38,true,"left")
        rect(menu.x+menu.pad,menu.y+menu.title_h-4,menu.w-2*menu.pad,1,edge)
        for _,b in ipairs(menu.buttons) do
            text(b.text,b.x+10,b.y+2,b.w-20,b.h-4,29,true)
            rect(b.x,b.y+b.h-1,b.w,1,edge)
        end
        return
    end
    roundfill(menu.x,menu.y,menu.w,menu.h,24,white)
    outline(menu.x,menu.y,menu.w,menu.h,24,2,black)
    text(menu.title,menu.x+menu.pad+8,menu.y+4,menu.w-2*menu.pad-16,menu.title_h-8,35,true,"left")
    for _,b in ipairs(menu.buttons) do
        roundfill(b.x,b.y,b.w,b.h,14,pale)
        outline(b.x,b.y,b.w,b.h,14,1,edge)
        text(b.text,b.x+10,b.y+2,b.w-20,b.h-4,28,true)
    end
end

-- Invert only this widget after painting its complete normal layout.
-- Do not toggle Screen night mode or alter KOReader's reader preferences.
function DigitalClock:paintTo(bb,x,y)
    if not self.panel_open or not self[1] then return end
    local stats=self.visual_stats
    local started=stats and os.clock()
    self:_paintDisplay(bb,x,y)
    if self.magic_controls then self:_paintMagicControls(bb,x,y) end
    if self.night_active then
        bb:invertRect(x,y,self.dimen.w,self.dimen.h)
    end
    if stats then
        stats.paints=stats.paints+1
        local elapsed=os.clock()-started
        if elapsed>=0 and elapsed<math.huge then
            stats.cpu_samples=stats.cpu_samples+1
            stats.cpu_sum=stats.cpu_sum+elapsed
            stats.cpu_peak=math.max(stats.cpu_peak,elapsed)
        end
    end
end

-- One high-fidelity cleanup after the last layout change. Rapid swipes coalesce;
-- ordinary digit, weather and light-state updates do not schedule a full-screen flash.
function DigitalClock:_cancelPanelCleanup()
    if self.visual_cleanup then
        UIManager:unschedule(self.visual_cleanup)
        self.visual_cleanup=nil
    end
end
function DigitalClock:_schedulePanelCleanup(key)
    self:_cancelPanelCleanup()
    local callback
    callback=function()
        if self.visual_cleanup~=callback then return end
        self.visual_cleanup=nil
        if not self.panel_open or self.return_suspended or self.visual_layout_key~=key then return end
        self.visual_partial_ticks=0
        UIManager:setDirty(self,"full")
    end
    self.visual_cleanup=callback
    UIManager:scheduleIn(0.8,callback)
end
function DigitalClock:_panelRedraw(force_full)
    if not self.panel_open or self.return_suspended then return end
    if self.festive_tick or (self.preview and (self.preview.theme and self.preview.theme~="classic" and self.preview.theme~="editorial")) then self:_syncFestiveAnimation() end
    local key=tostring(self.page)..":"..tostring(self.settings_open)..":"..tostring(self.night_active)
    if self.preview and self.preview.theme and self.preview.theme~="classic" then key=key..":"..self.preview.theme end
    if self.theme_picker then key=key..":themes:"..tostring(self.festive_picker)..":"..tostring(self.theme_picker_page) end
    if self.settings_open and self.settings_menu then key=key..":"..self.settings_menu end
    if self.wol_menu_open and self.page==5 and not self.settings_open then key=key..":wol-menu" end
    local changed=self.visual_layout_key~=key
    self.visual_layout_key=key
    if changed or force_full then self.visual_forecast_tick_key=nil end
    if force_full then
        self:_cancelPanelCleanup();self.visual_partial_ticks=0
        UIManager:setDirty(self,"full")
    else
        UIManager:setDirty(self,"ui",self.dimen)
        if changed then self.visual_partial_ticks=0;self:_schedulePanelCleanup(key) end
    end
end
function DigitalClock:onPanelSwipe(_,ges)
    if not self.panel_open then return end
    if self.preview and self.preview.brightness_auto then self:_brightnessActivity() end
    if self.magic_controls or self.wol_dialog then return true end
    local was_visible=self:_magicVisible()
    ges=ges or _;local dir=ges and ges.direction
    self.wol_menu_open=nil
    if self.theme_picker then
        if dir=="north" then
            if self.festive_picker then self.festive_picker=false;self.theme_picker_page=1
            else self.theme_picker=false end
            self:_resetReturnTimer();self:_panelRedraw(true)
        else self:_resetReturnTimer() end
        return true
    end
    if self.settings_open and self.settings_menu then
        if dir=="north" then
            self.settings_menu=nil
            self:_resetReturnTimer();self:_panelRedraw(true)
        else self:_resetReturnTimer() end
        return true
    end
    if dir=="south" then self.settings_open=true;self.settings_menu=nil
    elseif dir=="north" then self.settings_open=false;self.settings_menu=nil
    elseif not self.settings_open and dir=="west" then self.page=self.page%5+1
    elseif not self.settings_open and dir=="east" then self.page=(self.page+3)%5+1 end
    if self.page==5 and not self.settings_open then self:_startWolMonitor()
    else
        self.wol_menu_open=nil
        if self.wol_poll or self.wol_next or self.wol_status then self:_cancelWolMonitor() end
    end
    if not self:_magicVisible() then self:_cancelMagicScan();self:_cancelMagicRefresh()
    elseif not was_visible then
        if self.festive_tick then self:_cancelFestiveAnimation() end
        self:_resetReturnTimer();self:_startMagicRefresh();return true
    end
    self:_resetReturnTimer()
    self:_panelRedraw();return true
end
function DigitalClock:onPanelHold()
    if self.preview and self.preview.brightness_auto then self:_brightnessActivity() end
    if self.magic_controls or self.wol_dialog then return true end
    if self.panel_open then return self:onTapClose() end
end
-- Manual, read-only local audit. The version label is the entry point, so
-- the approved settings layout is not changed. No file contents leave this device.
-- Conservative, opt-in profile. Keep file management, OTA, recovery, power and network plugins.
local KSD_LIGHT_PLUGINS={bookshortcuts=true,exporter=true,japanese=true,movetoarchive=true,
    newsdownloader=true,opds=true,qrclipboard=true,readtimer=true,vocabbuilder=true,wallabag=true}
local KSD_PROFILE_KEY="ksd_light_profile_v1"

-- Use copies, not the live settings table. Preserve every unrelated key and prior disabled entry.
local function lightProfilePlan(disabled,journal,installed,restore)
    if disabled~=nil and type(disabled)~="table" then return nil,"Configuração de plugins inválida." end
    if type(installed)~="table" then return nil,"Carregador indisponível." end
    local next_disabled={}
    for k,v in pairs(disabled or {}) do next_disabled[k]=v end
    local changes={}
    if journal~=nil then
        if type(journal)~="table" or journal.version~=1 or type(journal.prior)~="table" then return nil,"Registro de restauração inválido." end
        for k,v in pairs(journal.prior) do
            if not KSD_LIGHT_PLUGINS[k] or (v~="absent" and v~="false") then return nil,"Registro de restauração inválido." end
        end
    end
    if restore then
        if not journal then return nil,"Nenhum perfil para restaurar." end
        for name,prior in pairs(journal.prior) do
            -- Do not undo a manual re-enable or touch a different setting.
            if next_disabled[name]==true then
                if prior=="false" then next_disabled[name]=false else next_disabled[name]=nil end
                changes[#changes+1]=name
            end
        end
        table.sort(changes)
        return {disabled=next_disabled,journal=nil,changes=changes}
    end
    if journal then return nil,"Restaure o perfil anterior antes de reaplicar." end
    local prior={}
    for name in pairs(KSD_LIGHT_PLUGINS) do
        -- Only disable a uniquely identified, enabled built-in plugin at the expected path.
        if installed[name]==true and (next_disabled[name]==nil or next_disabled[name]==false) then
            prior[name]=next_disabled[name]==false and "false" or "absent"
            next_disabled[name]=true
            changes[#changes+1]=name
        end
    end
    if #changes==0 then return nil,"Nenhum plugin elegível para desativar." end
    table.sort(changes)
    return {disabled=next_disabled,journal={version=1,prior=prior},changes=changes}
end

function DigitalClock:_lightProfilePlan(restore)
    local settings=G_reader_settings
    local loader=package.loaded.pluginloader
    if not settings or type(loader)~="table" or type(loader.enabled_plugins)~="table" or
        type(loader.disabled_plugins)~="table" or type(loader.loaded_plugins)~="table" then
        return nil,"Carregador de plugins indisponível."
    end
    local known={}
    local function scan(group,enabled)
        for _,plugin in pairs(group) do
            if type(plugin)=="table" and type(plugin.name)=="string" then
                local n=plugin.name
                local path="plugins/"..n..".koplugin"
                local valid=(plugin.path==path or plugin.path=="/mnt/us/koreader/"..path)
                -- Ambiguous or unexpected paths never become eligible, including duplicates.
                if known[n]~=nil then known[n]=false else known[n]=enabled and valid or false end
            end
        end
    end
    scan(loader.enabled_plugins,true)
    scan(loader.disabled_plugins,false)
    if not restore then
        -- Never apply a profile to a session without its existing recovery service.
        local disabled=settings:readSetting("plugins_disabled")
        local service=package.loaded.ksd_ota_service_v1
        local function trustedInstance(n)
            local i=loader.loaded_plugins[n]
            local path="plugins/"..n..".koplugin"
            return type(i)=="table" and (i.path==path or i.path=="/mnt/us/koreader/"..path)
        end
        if settings:isTrue("plugins_disable_external") or not known.digitalclock or not known.ksd_ota_validacao or
            (type(disabled)=="table" and (disabled.digitalclock or disabled.ksd_ota_validacao)) or
            not trustedInstance("digitalclock") or not trustedInstance("ksd_ota_validacao") or
            type(service)~="table" or type(service.check)~="function" then return nil,"Atualizador não confirmado. Nenhuma alteração." end
    end
    return lightProfilePlan(settings:readSetting("plugins_disabled"),settings:readSetting(KSD_PROFILE_KEY),known,restore)
end

function DigitalClock:_stageLightProfile(plan)
    -- Use the same settings and normal restart lifecycle as KOReader's plugin manager.
    -- No plugin is stopped or reloaded in the running session; no direct file writes or shell calls.
    local settings=G_reader_settings
    local prev_disabled=settings:readSetting("plugins_disabled")
    local prev_journal=settings:readSetting(KSD_PROFILE_KEY)
    local ok=pcall(function()
        settings:saveSetting("plugins_disabled",plan.disabled)
        if plan.journal then settings:saveSetting(KSD_PROFILE_KEY,plan.journal) else settings:delSetting(KSD_PROFILE_KEY) end
    end)
    if not ok then
        pcall(function()
            if prev_disabled==nil then settings:delSetting("plugins_disabled") else settings:saveSetting("plugins_disabled",prev_disabled) end
            if prev_journal==nil then settings:delSetting(KSD_PROFILE_KEY) else settings:saveSetting(KSD_PROFILE_KEY,prev_journal) end
        end)
        return false
    end
    return true
end

function DigitalClock:_changeLightProfile(restore)
    local ok,plan,message=pcall(self._lightProfilePlan,self,restore)
    if not ok or not plan then
        UIManager:show(InfoMessage:new{text=ok and message or "Não foi possível preparar o perfil."});return
    end
    local ConfirmBox=require("ui/widget/confirmbox")
    local list=#plan.changes>0 and table.concat(plan.changes,", ") or "Nenhuma alteração adicional."
    local title=restore and "Restaurar plugins do perfil?" or "Ativar perfil leve?"
    UIManager:show(ConfirmBox:new{text=title.."\n\n"..list.."\n\nNenhum arquivo será excluído. A mudança só valerá após reiniciar o KOReader.",
        ok_text=restore and "Restaurar" or "Ativar",cancel_text="Cancelar",ok_callback=function()
            -- Recompute after confirmation; no stale plan can overwrite intervening edits.
            local valid,current=pcall(self._lightProfilePlan,self,restore)
            if not valid or not current or table.concat(current.changes,"\n")~=table.concat(plan.changes,"\n") then
                UIManager:show(InfoMessage:new{text="Configuração mudou. Abra o perfil novamente."});return
            end
            if not self:_stageLightProfile(current) then
                UIManager:show(InfoMessage:new{text="Não foi possível preparar a configuração."});return
            end
            UIManager:askForRestart("Perfil preparado. Reinicie apenas o KOReader para aplicar. Se adiar, a mudança valerá na próxima inicialização.")
        end})
end

function DigitalClock:_showAuditMenu()
    local ButtonDialog=require("ui/widget/buttondialog")
    local dialog
    local journal=G_reader_settings:readSetting(KSD_PROFILE_KEY)
    local rows={
        {{text="Ver auditoria local",callback=function() UIManager:close(dialog);self:_showLocalAudit() end}},
        {{text=journal~=nil and "Restaurar perfil anterior" or "Ativar perfil leve",callback=function()
            UIManager:close(dialog);self:_changeLightProfile(journal~=nil)
        end}},
        {{text="Fechar",callback=function() UIManager:close(dialog) end}},
    }
    dialog=ButtonDialog:new{title="Auditoria e otimização\n"..(journal~=nil and "Perfil leve registrado" or "Configuração original"),buttons=rows,width=math.floor(self.dimen.w*0.85)}
    UIManager:show(dialog)
end

-- Local, read-only metrics: no networking, external commands or credential collection.
local function localAuditRuntime(lines,settings,loader)
    local function read(key)
        if not settings then return nil end
        return settings:readSetting(key)
    end
    local function flag(value)
        if value==true then return "Sim" elseif value==nil or value==false then return "Não" end
        return "Indefinido"
    end
    local function proc(path,max)
        local f=io.open(path,"rb");if not f then return "" end
        local data=f:read(max) or "";f:close();return data
    end
    local function getInstance(name)
        local v=type(loader)=="table" and type(loader.loaded_plugins)=="table" and loader.loaded_plugins[name]
        if type(v)=="table" then return v end
    end
    local dim=read("autodim_starttime_minutes")
    local warm=read("autowarmth_activate")
    lines[#lines+1]="Diagnóstico em execução (local)"
    lines[#lines+1]="AutoDim configurado: "..(type(dim)=="number" and dim>0 and "Sim" or (dim==nil or type(dim)=="number") and "Não" or "Indefinido")
    lines[#lines+1]="AutoWarmth configurado: "..(type(warm)=="number" and warm>0 and "Sim" or (warm==nil or type(warm)=="number") and "Não" or "Indefinido")
    lines[#lines+1]="SSH início automático: "..flag(read("SSH_autostart"))
    lines[#lines+1]="SSH permite sem senha: "..flag(read("SSH_allow_no_password"))
    lines[#lines+1]="SSH somente chave: "..flag(read("SSH_key_only_auth"))
    local pid=proc("/tmp/dropbear_koreader.pid",32):match("^%s*(%d+)%s*$")
    local running=false
    if pid and #pid<=10 and tonumber(pid)>0 then
        local comm=proc("/proc/"..pid.."/comm",64)
        running=comm:match("^dropbear[^\n]*\n?$")~=nil
    end
    lines[#lines+1]="SSH processo pelo PID do KOReader: "..(running and "Identificado" or "Não confirmado")
    local http=read("httpinspector")
    lines[#lines+1]="HTTPInspector início automático: "..(type(http)=="table" and flag(http.autostart) or http==nil and "Não" or "Indefinido")
    local instance=getInstance("httpinspector")
    lines[#lines+1]="HTTPInspector socket: "..(instance and (instance.http_socket~=nil and "Presente" or "Ausente") or "Não confirmado")
    local stat=proc("/proc/self/status",32768)
    local rss=stat:match("\nVmRSS:%s+(%d+)%s+kB")
    lines[#lines+1]="Memória residente KOReader: "..(rss and (rss.." kB") or "Indisponível")
    local mounts=proc("/proc/mounts",32768)
    local fs=mounts:match("[%S]+%s+/mnt/us%s+([%w_%-]+)%s")
    lines[#lines+1]="Sistema de arquivos /mnt/us: "..(fs or "Não confirmado")
    local journal=read(KSD_PROFILE_KEY)
    local disabled=read("plugins_disabled")
    local count,loaded=0,0
    for name in pairs(KSD_LIGHT_PLUGINS) do
        if type(disabled)=="table" and disabled[name]==true then count=count+1 end
        if getInstance(name) then loaded=loaded+1 end
    end
    lines[#lines+1]="Perfil leve: "..(journal~=nil and "Registrado" or "Não registrado")
    lines[#lines+1]="Candidatos desativados na configuração: "..count.."/10"
    lines[#lines+1]="Candidatos carregados nesta sessão: "..loaded.."/10"
    lines[#lines+1]="Configuração, PID e socket não provam acessibilidade pela rede."
    lines[#lines+1]=""
end

function DigitalClock:_showLocalAudit()
    local ok,lfs=pcall(require,"libs/libkoreader-lfs")
    local loader=package.loaded.pluginloader
    local lines={"Kindle Smart Display V1.10.21","Consulta local · nenhum envio pela rede","","Tema: "..self:_themeSpec().name}
    local runtime_ok=pcall(localAuditRuntime,lines,G_reader_settings,loader)
    if not runtime_ok then lines[#lines+1]="Diagnóstico de execução indisponível." end
    local stats=self.visual_stats
    if stats then
        local age=os.time()-stats.started
        lines[#lines+1]="Sessão do painel: "..(age>=0 and string.format("%dh %02dmin",math.floor(age/3600),math.floor(age/60)%60) or "Relógio alterado")
        lines[#lines+1]="Pinturas concluídas: "..stats.paints
        if stats.cpu_samples>0 then
            lines[#lines+1]=string.format("CPU por pintura (média/pico): %.1f / %.1f ms",1000*stats.cpu_sum/stats.cpu_samples,1000*stats.cpu_peak)
        else lines[#lines+1]="CPU por pintura: Sem amostras" end
        local cache=self.visual_painter_cache
        lines[#lines+1]="Textos retidos: "..(cache and cache.count or 0).."/"..PAINTER_TEXT_LIMIT
        lines[#lines+1]="Tempo de CPU não inclui a atualização física E-Ink."
        lines[#lines+1]="A sessão reinicia ao reabrir o painel; não certifica disponibilidade contínua."
        lines[#lines+1]=""
    end
    local status={}
    if type(loader)=="table" then
        for _,group in ipairs({{"enabled_plugins","Habilitado"},{"disabled_plugins","Desabilitado"}}) do
            for _,plugin in pairs(type(loader[group[1]])=="table" and loader[group[1]] or {}) do
                if type(plugin)=="table" and type(plugin.name)=="string" and #plugin.name<=80 and plugin.name:match("^[%w_%-]+$") then
                    status[plugin.name]=group[2]
                end
            end
        end
    end
    if ok then
        local scanned=pcall(function()
            local count=0
            for file in lfs.dir("/mnt/us/koreader/plugins") do
                count=count+1;if count>256 then break end
                local name=file:match("^([%w_%-]+)%.koplugin$")
                if name and #name<=80 and not status[name] then status[name]="Não listado no carregador" end
            end
        end)
        if not scanned then lines[#lines+1]="Pasta de plugins indisponível." end
    end
    local names={}
    for name in pairs(status) do names[#names+1]=name end
    table.sort(names)
    lines[#lines+1]="KOReader: "..#names.." plugins identificados"
    if #names==0 then lines[#lines+1]="Carregador indisponível; inventário não confirmado." end
    for i=1,math.min(128,#names) do
        local name=names[i]
        local loaded=type(loader)=="table" and type(loader.loaded_plugins)=="table" and loader.loaded_plugins[name]~=nil
        lines[#lines+1]=name.." · "..status[name]..(loaded and " / carregado" or "")
    end
    if #names>128 then lines[#lines+1]="Lista limitada a 128 plugins." end
    lines[#lines+1]=""
    lines[#lines+1]="Arquivos do atualizador OTA (referências aprovadas)"
    local expected={
        ["clock_guard.lua"]="1ae7dbd1ade25ccb8538d7c7a72bf701ecf77a82a0291880306a3d13e0b78e4f",
        ["main.lua"]="3197aba189982a2cdd3a11146344773f2d885cdaffaa11554774113797fa4e03",
        ["probe_backend.lua"]="8492d4e7bba7951d17dfaea342ee1906cd4345b0b536b7a094bd9d263376c2dd",
        ["probe_launcher.lua"]="1ae81bb643e24d8b20b4487360aef59094c94097449545d4db30dc522f4007d5",
        ["probe_renderer.lua"]="e65ec21a7f2ca7126a51c9132b64fe9f1232cd133b4cdf2cef0901a4182a6aba",
        ["probe_screen.lua"]="88675e5af247263b6b92fd262b08234eb5fe0f183b5348dcc9e7a51c57696024",
        ["record.lua"]="fd5cc5e187d8772fd93e6b75751b4f1e7d2eefdf3d65ea4eb2ea762c670ded27",
        ["release_query.lua"]="d1fffe0df0c5905df1f54199f1f5e251e7f98b1b8cf4db292884ab6625015e68",
        ["seamless.lua"]="7c8976a3f06262149f776861c13ae8b6e72582f59441af8925027400a848682d",
        ["service.lua"]="a5d17ba82adf079692ca74a51d8af544fbf59d97eb5803f1399273898835ea78",
        ["session_identity.lua"]="48928477664c741be51e970283d6d8ee30a180be8cadcc328d36b34a99804705",
        ["worker.lua"]="72b8599ab6f64bc1a48128e76a059e597a3d84bdbc47b32dd126a528f7042dcb",
    }
    local hash_ok,hash=pcall(function()
        local ffi=require("ffi")
        require("ffi/crypto")
        ffi.cdef[[unsigned char *SHA256(const unsigned char *d, size_t n, unsigned char *md);]]
        local crypto=ffi.loadlib("crypto","57")
        return function(data)
            local bytes=ffi.new("unsigned char[32]")
            assert(crypto.SHA256(ffi.cast("const unsigned char *",data),#data,bytes)~=nil)
            local hex={}
            for i=0,31 do hex[#hex+1]=string.format("%02x",tonumber(bytes[i])) end
            return table.concat(hex)
        end
    end)
    local list={}
    for n in pairs(expected) do list[#list+1]=n end
    table.sort(list)
    local same=0
    for _,name in ipairs(list) do
        local path="/mnt/us/koreader/plugins/ksd_ota_validacao.koplugin/"..name
        local result,permissions="Não verificado","?"
        if ok then
            local a=lfs.symlinkattributes(path)
            if not a then result="Ausente"
            elseif a.mode~="file" or type(a.size)~="number" or a.size>128*1024 then result="Formato inesperado"
            else
                permissions=a.permissions or "?"
                if hash_ok then
                    local file=io.open(path,"rb")
                    if file then
                        local data=file:read(128*1024+1);file:close()
                        if data and #data==a.size then
                            local valid,digest=pcall(hash,data)
                            if valid then
                                if digest==expected[name] or (name=="service.lua" and
                                    (digest=="deb1f116f5278ac7c47becb9d7a7e5ec81c6f86c9c7f312a32d0a0edd10d8327" or digest=="0bec63805274706d28cc0d6132287afdb7a7eaf9f6ac70b5a5e8d1d107998b64" or digest=="682506e7119620c3022bbfbb4d0ac1473623a34520b1749a61ad0dfda2fc1664" or digest=="be9ea5a6f33d6a69b082c1bebd399444ace1d5ee4dbf8aa24173f995fd109e1c")) then
                                    result="OK";same=same+1
                                else result="Difere" end
                            end
                        end
                    end
                end
            end
        end
        lines[#lines+1]=name.." · "..result.." · "..permissions
    end
    lines[#lines+1]="Arquivos reconhecidos: "..same.."/"..#list.." arquivos conferidos."
    lines[#lines+1]="Permissões do volume podem refletir a montagem do sistema de arquivos."
    lines[#lines+1]="Um resultado diferente não confirma comprometimento."
    local message=table.concat(lines,"\n")
    local shown,viewer=pcall(require,"ui/widget/textviewer")
    if shown then
        local created,widget=pcall(function() return viewer:new{title="Auditoria local",text=message,width=math.floor(self.dimen.w*0.95),height=math.floor(self.dimen.h*0.95)} end)
        if created and widget then UIManager:show(widget);return end
    end
    UIManager:show(InfoMessage:new{text="Não foi possível abrir o inventário. Atualizador OTA: "..same.."/"..#list})
end

function DigitalClock:onPanelTap(_,ges)
    if not self.panel_open then return end
    ges=ges or _;if not ges or not ges.pos then return true end
    if self.preview and self.preview.brightness_auto then self:_brightnessActivity() end
    local x=(ges.pos.x-(self.dimen.x or 0))*1024/self.dimen.w
    local y=(ges.pos.y-(self.dimen.y or 0))*758/self.dimen.h
    if self.wol_dialog or self:_handleMagicControlsTap(x,y) then return true end
    local function inside(a,b,w,h) return x>=a and x<a+w and y>=b and y<b+h end
    local was_visible=self:_magicVisible()
    if self.settings_open then
        if self.theme_picker then
            if self.festive_picker then
                local page=math.max(1,math.min(5,self.theme_picker_page or 1))
                local first=(page-1)*4+1
                for index=first,math.min(first+3,#SEASONAL_THEMES) do
                    local n=index-first
                    local xx,yy=34+(n%2)*488,179+math.floor(n/2)*211
                    if inside(xx,yy,468,193) then
                        local event=SEASONAL_THEMES[index]
                        if event.birthday and inside(xx+250,yy+85,218,108) then self:_showBirthdayDialog(event.id)
                        else self:_selectTheme(event.id) end
                        return true
                    end
                end
                if inside(34,635,205,63) then self.theme_picker_page=math.max(1,page-1)
                elseif inside(785,635,205,63) then self.theme_picker_page=math.min(5,page+1)
                elseif inside(251,635,522,63) then self.festive_picker=false;self.theme_picker_page=1 end
            else
                for index=1,2 do
                    if inside(34+(index-1)*488,174,468,305) then self:_selectTheme(KSD_THEMES[index].id);return true end
                end
                if inside(34,496,956,103) then self.festive_picker=true;self.theme_picker_page=1
                elseif inside(34,640,956,64) then self.theme_picker=false;self.festive_picker=false end
            end
            self:_resetReturnTimer();self:_panelRedraw(true);return true
        end
        local classic=(self.preview.theme and self.preview.theme~="editorial")
        local cs=SETTINGS_LAYOUT.classic
        local view=classic and (self.settings_menu or "main") or "main"
        local function hit(b) return inside(b.x,b.y,b.w,b.h) end
        local t=SETTINGS_LAYOUT.theme
        if (classic and view=="main" and hit(cs.menus.themes)) or (not classic and hit(t)) then
            self.settings_menu=nil
            self.theme_picker=true
            self.festive_picker=false
            self.theme_picker_page=1
            self:_resetReturnTimer();self:_panelRedraw(true);return true
        end
        if classic then
            if view~="main" and hit(cs.back) then
                self.settings_menu=nil
                self:_resetReturnTimer();self:_panelRedraw(true);return true
            elseif view=="main" then
                for _,menu in ipairs({"system","climate"}) do
                    if hit(cs.menus[menu]) then
                        self.settings_menu=menu
                        self:_resetReturnTimer();self:_panelRedraw(true);return true
                    end
                end
            end
        end
        if self.preferences_unsaved and self.persistence and inside(28,707,400,40) then
            self:_savePreferences();self:_resetReturnTimer();self:_panelRedraw();return true
        end
        if inside(870,704,121,50) then
            self:_resetReturnTimer();self:_showAuditMenu();return true
        end
        if (classic and inside(600,701,262,45)) or (not classic and inside(600,704,262,50)) then
            -- KSD-141-PREVIEW: never load an OTA service from the display.
            local function getEnabledService()
                local name="ksd_ota_validacao"
                local settings=G_reader_settings:readSetting("plugins_disabled",{})
                if type(settings)~="table" or (settings[name]~=nil and settings[name]~=false) or
                   G_reader_settings:isTrue("plugins_disable_external") then return nil end
                -- PluginLoader is already initialized; never call loadPlugins.
                local loader=package.loaded["pluginloader"]
                if type(loader)~="table" or type(loader.enabled_plugins)~="table" or
                   type(loader.disabled_plugins)~="table" or type(loader.loaded_plugins)~="table" then return nil end
                local function known(v)
                    return type(v)=="table" and
                        (v.path=="plugins/"..name..".koplugin" or
                         v.path=="/mnt/us/koreader/plugins/"..name..".koplugin")
                end
                local count=0
                for _,v in pairs(loader.enabled_plugins) do
                    if type(v)~="table" then return nil end
                    if v.name==name then
                        if not known(v) then return nil end
                        count=count+1
                    end
                end
                for _,v in pairs(loader.disabled_plugins) do
                    if type(v)~="table" or v.name==name then return nil end
                end
                if count~=1 or not known(loader.loaded_plugins[name]) then return nil end
                local service=package.loaded.ksd_ota_service_v1
                if type(service)~="table" or type(service.check)~="function" then return nil end
                return service
            end
            local function unavailable()
                UIManager:show(InfoMessage:new{text="Atualizador indisponível. Confira o plugin OTA no KOReader."})
            end
            local ok, service=pcall(getEnabledService)
            if not ok or not service then unavailable();return true end
            local check=service.check
            self:onTapClose()
            UIManager:scheduleIn(1,function()
                local valid,current=pcall(getEnabledService)
                if not valid or current~=service or current.check~=check then unavailable();return end
                if current.ksd_transition_revision=="KSD-OTA-S2B-V1" and current.ksd_revision=="KSD-OTA-S2A-V1" then
                    if current.ksd_recovery_revision=="KSD-OTA-S2C-V1" then check() else self:_maintenance1103("ota4") end
                elseif current.ksd_revision=="KSD-OTA-S2A-V1" then self:_maintenance1103("ota3")
                else self:_maintenance1103("ota2") end
            end)
            return true
        end
        local before = {}
        for k,v in pairs(self.preview) do before[k]=v end
        local layout=classic and cs or SETTINGS_LAYOUT
        local m=layout.mode
        for i,mode in ipairs(m.values) do
            if view=="main" and inside(m.x+(i-1)*m.step,m.y,m.w,m.h) then
                self.preview.night_mode=mode
                self.preview.night=mode=="auto"
            end
        end
        local wifiTap=false
        for i,k in ipairs(SETTINGS_LAYOUT.toggle.keys) do
            local b=cs.toggles[k]
            if (classic and b.view==view and hit(b)) or (not classic and inside(settingsToggleRect(i))) then
                if k=="wifi" then
                    wifiTap=true
                    local state=self:_wifiState()
                    if state==nil then state=self.preview.wifi end
                    local mgr=self:_networkManager()
                    if self.preview.wifi and mgr and mgr.pending_connection then self.preview.wifi=false
                    else self.preview.wifi=not state end
                else self.preview[k]=not self.preview[k] end
            end
        end
        local sl=layout.slider
        if view=="main" and hit(layout.minus) then
            if not self.preview.brightness_auto then self.preview.brightness=math.max(0,self.preview.brightness-10) end
        elseif view=="main" and hit(layout.plus) then
            if not self.preview.brightness_auto then self.preview.brightness=math.min(100,self.preview.brightness+10) end
        elseif view=="main" and hit(sl) then
            if not self.preview.brightness_auto then self.preview.brightness=math.floor((x-sl.x)/sl.w*20+0.5)*5 end
        elseif (not classic or view=="system") and hit(layout.timeout) then local a={[30]=60,[60]=120,[120]=300,[300]=30};self.preview.timeout=a[self.preview.timeout]
        elseif (not classic or view=="climate") and hit(layout.interval) then local a={[15]=30,[30]=60,[60]=15};self.preview.interval=a[self.preview.interval]
        elseif inside(440,699,144,59) then self.settings_open=false;self.settings_menu=nil end
        if self.preview.brightness_auto~=before.brightness_auto then
            self:_cancelAutoLight()
            if self.preview.brightness_auto then
                self:_syncAutoLight()
            elseif not self:_setLightPercent(self.preview.brightness) then
                self.preview.brightness_auto=before.brightness_auto
                self.frontlight_percent=nil -- reported hardware state may be uncertain
                self:_syncAutoLight()
                UIManager:show(InfoMessage:new{text="Não foi possível ajustar a iluminação frontal.", timeout=3})
            end
        elseif not self.preview.brightness_auto and self.preview.brightness~=before.brightness then
            if not self:_setLightPercent(self.preview.brightness) then
                self.preview.brightness=before.brightness
                UIManager:show(InfoMessage:new{text="Não foi possível ajustar a iluminação frontal.", timeout=3})
            end
        end
        -- A tap on Wi-Fi may request a reconnect even if the saved preference is already on.
        if wifiTap then
            if not self:_applyWifi(self.preview.wifi,true) then
                self.preview.wifi=before.wifi
                self:_queueWeather(self:_weatherDelay())
                UIManager:show(InfoMessage:new{text="Não foi possível alterar o Wi-Fi.", timeout=3})
            end
        elseif self.preview.interval~=before.interval or self.preview.eco~=before.eco then
            if not self.weather_pid then
                local age = self.forecast_stamp and math.max(0,os.time()-self.forecast_stamp)
                self:_queueWeather(age and math.max(1,self:_weatherInterval()-age) or 1)
            end
        end
        if self.preview.alerts ~= before.alerts then
            if self.preview.alerts then self.alert_failed=true;self:_queueAlerts(1) else self:_cancelAlerts() end
        elseif self.preview.eco~=before.eco then self:_queueAlerts(1) end
        for k,v in pairs(self.preview) do
            if before[k] ~= v then
                self:_savePreferences()
                break
            end
        end
    elseif self.page==1 and self.alert_hit and #self:_activeAlerts()>0 and inside(self.alert_hit[1],self.alert_hit[2],self.alert_hit[3],self.alert_hit[4]) then
        self:_showAlertDetails()
    elseif (self.page==3 or self.page==4) and self:_themeSpec().id~="editorial" and
           inside(DAILY_WEATHER_LAYOUT.refresh.x,DAILY_WEATHER_LAYOUT.refresh.y,DAILY_WEATHER_LAYOUT.refresh.w,DAILY_WEATHER_LAYOUT.refresh.h) then
        self:_resetReturnTimer()
        self:_refreshWeatherNow()
        return true
    elseif (self.page==2 or self.page==3 or self.page==4 or self.page==5) and self:_themeSpec().id~="editorial" and
           inside(MAGIC_LAYOUT.classic.nav.x,MAGIC_LAYOUT.classic.nav.y,MAGIC_LAYOUT.classic.nav.w,758-MAGIC_LAYOUT.classic.nav.y) then
        local n=MAGIC_LAYOUT.classic.nav
        self.page=math.floor((x-n.x)/n.step)+1
    elseif ((self.page~=2 and self.page~=3 and self.page~=4 and self.page~=5) or self:_themeSpec().id=="editorial") and y>=710 and x>=412 and x<612 then self.page=math.floor((x-412)/40)+1
    elseif self.page==5 then
        local function hit(b) return inside(b.x,b.y,b.w,b.h) end
        self:_resetReturnTimer()
        if self:_themeSpec().id~="editorial" then
            local m=WOL_LAYOUT.classic
            if hit(self.wol_menu_open and m.back or m.menu) then
                self.wol_menu_open=not self.wol_menu_open
                self:_panelRedraw();return true
            end
            if self.wol_menu_open then
                if hit(m.edit) or hit(m.verify) then
                    self.wol_menu_open=nil
                    self:_panelRedraw()
                    if hit(m.edit) then self:_showWolDialog() else self:_verifyWol() end
                end
                return true
            end
            if hit(m.power) then self:_sendWol();return true end
        else
            if hit(WOL_LAYOUT.power) then self:_sendWol();return true end
            if hit(WOL_LAYOUT.edit) then self:_showWolDialog();return true end
            if hit(WOL_LAYOUT.verify) then self:_verifyWol();return true end
        end
    elseif self.page==2 then
        local m=self:_themeSpec().id=="editorial" and MAGIC_LAYOUT or MAGIC_LAYOUT.classic
        for _,b in ipairs(m.group) do
            if inside(b.x,b.y,b.w,b.h) then
                self:_controlMagicGroup(b.action);self:_refreshMagicAfterInteraction();return true
            end
        end
        local h=m.heading or {x=36,y=147,w=447,h=47}
        local f=m.status or {x=500,y=659,w=491,h=36}
        if inside(h.x,h.y,h.w,h.h) or inside(f.x,f.y,f.w,f.h) then
            self:_showMagicControls();return true
        end
        local d,p=m.device,m.power
        for i,l in ipairs(self.lights) do
            local yy=d.y+(i-1)*d.step
            if inside(p.x,yy+p.y,p.w,p.h) then
                self:_toggleMagicPower(i);self:_refreshMagicAfterInteraction();return true
            end
            if inside(d.x,yy,d.w,d.h) then self:_showMagicControls(i);return true end
        end
        local q=m.scene
        for i,b in ipairs(MAGIC_LAYOUT.scenes) do
            if inside(q.x+(i-1)*q.step,q.y,q.w,q.h) then
                self:_showMagicSceneDialog(b.index);self:_refreshMagicAfterInteraction();return true
            end
        end
        self:_refreshMagicAfterInteraction()
    end
    if self.page==5 and not self.settings_open then self:_startWolMonitor()
    else
        self.wol_menu_open=nil
        if self.wol_poll or self.wol_next or self.wol_status then self:_cancelWolMonitor() end
    end
    if not self:_magicVisible() then self:_cancelMagicScan();self:_cancelMagicRefresh()
    elseif not was_visible then
        if self.festive_tick then self:_cancelFestiveAnimation() end
        self:_resetReturnTimer();self:_updateNightTheme();self:_startMagicRefresh();return true
    end
    self:_resetReturnTimer()
    self:_panelRedraw(self:_updateNightTheme())
    return true
end

return DigitalClock
