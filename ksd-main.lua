-- Kindle Smart Display — V1.10.14 (base V1.10.13; festive calendar and New Year clock).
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
    {id="natalino",name="Natalino",description="Pisca-piscas · relógio de Natal",
        motif=true,weather={568,144},date={568,144},festive=true},
    {id="reveillon",name="Réveillon",description="Fogos · relógio de Ano Novo",
        motif=true,weather={568,144},date={568,144},festive=true},
}
local function themeSpec(id)
    for _,theme in ipairs(KSD_THEMES) do
        if theme.id==id then return theme end
    end
    return KSD_THEMES[1]
end
-- Dates are local civil days. New recurring themes add one entry here.
-- Fixed events can specify a year; movable events can provide a trusted
-- date(year) resolver returning month and day, authored in this signed payload.
-- The event date takes precedence over the eve of another event; ties use
-- registry order. No network query, OS setting change or elapsed-24h arithmetic.
local SEASONAL_THEMES={
    {id="natalino",month=12,day=25},
    {id="reveillon",month=1,day=1},
}
local function normalTheme(id)
    local theme=themeSpec(id)
    return theme.festive and "classic" or theme.id
end
local function seasonalThemeForDate(now)
    now=now or os.date("*t")
    local function match(date)
        for _,event in ipairs(SEASONAL_THEMES) do
            local month,day=event.month,event.day
            if event.date then month,day=event.date(date.year) end
            if (not event.year or event.year==date.year) and month==date.month
                and day==date.day and themeSpec(event.id).festive then return event.id end
        end
    end
    local today=match(now)
    if today then return today end
    -- Normalize the next calendar day, including 31 Dec and leap years.
    local tomorrow=os.date("*t",os.time{year=now.year,month=now.month,day=now.day+1,hour=12,min=0,sec=0})
    return match(tomorrow)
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
    local id=self.seasonal_override_theme or seasonalThemeForDate(now) or self.normal_theme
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
    local classic=self.preview and (self.preview.theme=="classic" or self.preview.theme=="natalino" or self.preview.theme=="reveillon")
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
                    if magicMAC(entry.mac) then job,err=beginMagicQuery(entry.ip,2.5)
                    else err="MAC ausente. Recadastre a fita." end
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
            self:_queueMagicRead();return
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
    local old=self.magic_registry
    local next_registry=cleanMagicRegistry(old)
    next_registry[tostring(index)]=entry
    if not self:_savePanelSettings("magic_registry_v1",next_registry) then
        -- Avoid leaving a failed write in the settings object's in-memory table.
        if self.persistence then pcall(self.persistence.saveSetting,self.persistence,"magic_registry_v1",old) end
        return false
    end
    self.magic_registry=next_registry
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
        input=old and (old.ip..", "..(old.mac or "")) or "",input_type="text",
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
            for k,v in pairs(self.magic_registry) do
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
        local classic=self.preview and (self.preview.theme=="classic" or self.preview.theme=="natalino" or self.preview.theme=="reveillon")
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
    if candidate.ip==old.ip then notice("O IP cadastrado continua correto.");return end
    local ButtonDialog=require("ui/widget/buttondialog")
    local dialog
    local function close()
        if self.magic_wizard~=dialog or not self:_magicVisible() then return false end
        self:_closeMagicWizard();self:_resetReturnTimer();return true
    end
    self:_cancelReturnTimer()
    dialog=ButtonDialog:new{title=self.lights[index].name..": atualizar IP?\n"..old.ip.." → "..candidate.ip.."\nMAC preservado. Nenhuma fita será acionada.",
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
                local old=self.magic_registry
                if not self:_savePanelSettings('magic_registry_v1',clean) then
                    if self.persistence then pcall(self.persistence.saveSetting,self.persistence,'magic_registry_v1',old) end
                    finish();UIManager:show(InfoMessage:new{text='Falha ao salvar cadastro.'});return
                end
                self.magic_registry=clean;self.scene=0;self:_invalidateMagicStates()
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
        if entry then add(entry.ip) end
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
    if self.magic_wizard or self.wol_dialog or not self.panel_open or self.return_suspended or not self.preview or not self.preview.auto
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
        if (self.preview.theme=="classic" or self.preview.theme=="natalino" or self.preview.theme=="reveillon") then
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
    self:_dirtyTimedRegion(0,0,1024,(self.page==3 or self.page==4 or self.page==5) and (self.preview.theme=="classic" or self.preview.theme=="natalino" or self.preview.theme=="reveillon") and 81 or 66)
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
        self:_cancelPanelCleanup()
        self.panel_open = false
        if self.festive_tick then self:_cancelFestiveAnimation() end
        self.festive_phase=nil
        self.theme_picker=false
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
        self.settings_menu=nil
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
local function paintFestiveArt(bb,ox,oy,w,h,cache,phase,rect,theme_id)
    phase=phase==1 and 1 or 0
    local packed=(theme_id=="reveillon" and NEW_YEAR_ART or FESTIVE_ART)[phase]
    local art_key=theme_id=="reveillon" and ("reveillon:"..phase) or phase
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

function DigitalClock:_paintDisplay(bb,x,y)
    if not self.panel_open or not self[1] then return end
    self.dimen.x,self.dimen.y=x,y
    local cache=self.visual_painter_cache
    local layout=self.theme_picker and "themes" or (self.settings_open and ("settings:"..(self.settings_menu or "main")) or tostring(self.page))
    local slot_mode=self.settings_open or self.page==3 or self.page==4
    if not cache or cache.w~=self.dimen.w or cache.h~=self.dimen.h then
        self:_clearPainterCache()
        cache={w=self.dimen.w,h=self.dimen.h,layout=layout,slot_mode=slot_mode,
            texts={},corners={},outlines={},count=0,tick=0}
        self.visual_painter_cache=cache
    elseif cache.layout~=layout then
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
        header("Temas")
        -- Two previews fit comfortably on the six-inch landscape display.
        -- Selection is local and immediately returns to the clock.
        local first=(self.theme_picker_page or 1)*2-1
        local tc=SETTINGS_LAYOUT.theme_cards
        for index=first,math.min(first+1,#KSD_THEMES) do
            local item=KSD_THEMES[index]
            local xx=tc.x+(index-first)*tc.step
            local selected=theme.id==item.id
            if editorial then
                if index>first then rect(xx-10,tc.y,1,tc.h,edge) end
                if selected then rect(xx+24,tc.y+tc.h-3,tc.w-48,3,black)
                else line(xx+24,tc.y+tc.h-1,tc.w-48) end
            else
                card(xx,tc.y,tc.w,tc.h,22,white,selected and black or edge)
                if selected then outline(xx,tc.y,tc.w,tc.h,22,3,black) end
            end
            if item.id~="editorial" then
                if item.id=="natalino" then
                    for n=1,9 do
                        local bx=xx+34+(n-1)*49
                        rect(bx,209,3,8,black);roundfill(bx-3,217,9,11,4,n%2==0 and pale or black)
                    end
                    text("Feliz Natal",xx+25,233,418,36,27,true)
                elseif item.id=="reveillon" then
                    for _,cx in ipairs({xx+91,xx+367}) do
                        rect(cx-1,207,3,6,black);rect(cx-1,225,3,6,black)
                        rect(cx-12,217,6,3,black);rect(cx+7,217,6,3,black)
                        rect(cx-8,210,3,3,black);rect(cx+6,210,3,3,black)
                        rect(cx-8,226,3,3,black);rect(cx+6,226,3,3,black)
                    end
                    text("Feliz Ano Novo",xx+25,233,418,36,27,true)
                end
                local top=item.festive and 279 or 227
                local ch=item.festive and 137 or 150
                for n=1,4 do
                    local bx=xx+25+(n-1)*102+(n>2 and 12 or 0)
                    outline(bx,top,87,ch,13,2,black)
                    text(("2045"):sub(n,n),bx+3,top+3,81,ch-6,105,true)
                end
                dot(xx+229,top+ch/2-21,5,true);dot(xx+229,top+ch/2+21,5,true)
            else
                text("20:45",xx+28,221,410,152,130,true,"left")
                text("Sábado, 19 de dezembro",xx+28,375,410,42,25,false,"left")
                line(xx+28,430,413)
            end
            text(item.name,xx+24,463,421,53,37,true,"left")
            text(item.description,xx+24,514,421,34,23,false,"left")
            text(selected and "Selecionado" or "Toque para aplicar",xx+24,551,421,34,23,true,"left")
        end
        if #KSD_THEMES>2 then
            frame(34,627,200,61,14)
            text("Anterior",34,627,200,61,24,true)
            frame(244,627,537,61,14)
            text("Voltar",244,627,537,61,27,true)
            frame(791,627,200,61,14)
            text("Próximo",791,627,200,61,24,true)
        else
            if editorial then line(34,687,957) else frame(34,627,957,61,14) end
            text("Voltar às configurações",34,627,957,61,27,true)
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
        label("V1.10.14",870,710,121,36,19,false,"right")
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
        text("V1.10.14",870,710,121,36,19,false,"right")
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
            else text("Feliz Natal",405,48,248,58,44,true) end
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
    if self.festive_tick or (self.preview and (self.preview.theme=="natalino" or self.preview.theme=="reveillon")) then self:_syncFestiveAnimation() end
    local key=tostring(self.page)..":"..tostring(self.settings_open)..":"..tostring(self.night_active)
    if self.preview and self.preview.theme and self.preview.theme~="classic" then key=key..":"..self.preview.theme end
    if self.theme_picker then key=key..":themes" end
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
            self.theme_picker=false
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
    local lines={"Kindle Smart Display V1.10.14","Consulta local · nenhum envio pela rede","","Tema: "..self:_themeSpec().name}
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
    lines[#lines+1]="Arquivos do atualizador OTA (referência RC1)"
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
                                if digest==expected[name] then result="OK";same=same+1 else result="Difere" end
                            end
                        end
                    end
                end
            end
        end
        lines[#lines+1]=name.." · "..result.." · "..permissions
    end
    lines[#lines+1]="Compatibilidade RC1: "..same.."/"..#list.." arquivos conferidos."
    lines[#lines+1]="Permissões do volume podem refletir a montagem do sistema de arquivos."
    lines[#lines+1]="Um resultado diferente não confirma comprometimento."
    local message=table.concat(lines,"\n")
    local shown,viewer=pcall(require,"ui/widget/textviewer")
    if shown then
        local created,widget=pcall(function() return viewer:new{title="Auditoria local",text=message,width=math.floor(self.dimen.w*0.95),height=math.floor(self.dimen.h*0.95)} end)
        if created and widget then UIManager:show(widget);return end
    end
    UIManager:show(InfoMessage:new{text="Não foi possível abrir o inventário. Atualizador RC1: "..same.."/"..#list})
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
            local first=(self.theme_picker_page or 1)*2-1
            local tc=SETTINGS_LAYOUT.theme_cards
            for index=first,math.min(first+1,#KSD_THEMES) do
                if inside(tc.x+(index-first)*tc.step,tc.y,tc.w,tc.h) then
                    self:_selectTheme(KSD_THEMES[index].id);return true
                end
            end
            if #KSD_THEMES>2 and (inside(34,627,200,61) or inside(791,627,200,61)) then
                local step=x<234 and -1 or 1
                self.theme_picker_page=math.max(1,math.min(math.ceil(#KSD_THEMES/2),(self.theme_picker_page or 1)+step))
                self:_resetReturnTimer();self:_panelRedraw(true);return true
            end
            local back=SETTINGS_LAYOUT.theme_back
            if inside(back.x,back.y,back.w,back.h) then
                self.theme_picker=false
                self:_resetReturnTimer();self:_panelRedraw(true)
            else self:_resetReturnTimer() end
            return true
        end
        local classic=(self.preview.theme=="classic" or self.preview.theme=="natalino" or self.preview.theme=="reveillon")
        local cs=SETTINGS_LAYOUT.classic
        local view=classic and (self.settings_menu or "main") or "main"
        local function hit(b) return inside(b.x,b.y,b.w,b.h) end
        local t=SETTINGS_LAYOUT.theme
        if (classic and view=="main" and hit(cs.menus.themes)) or (not classic and hit(t)) then
            self.settings_menu=nil
            self.theme_picker=true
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
                if type(settings)~="table" or settings[name]~=nil or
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
                check()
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
