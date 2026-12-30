-- Kindle Smart Display — V1.10.29 (base V1.10.28; avoid unused status probes, stage 4C).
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
    -- One civil-day snapshot; always observe today's local date, even after
    -- time correction, timezone change or resume. No extra timer or I/O.
    local cached=self.visual_date_cache
    if cached and cached.year==now.year and cached.month==now.month
        and cached.day==now.day and cached.wday==now.wday then
        return cached.text,cached.icon
    end
    local holiday = holidayName(now)
    local text = string.format("%s, %d de %s de %d", WEEKDAYS[now.wday], now.day, MONTHS[now.month], now.year)
    if holiday then text = text .. "\nFeriado: " .. holiday end
    local icon=holiday and "holiday" or "calendar"
    self.visual_date_cache={year=now.year,month=now.month,day=now.day,wday=now.wday,text=text,icon=icon}
    return text,icon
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
    if valid then self.birthdays=birthdaySettings(dates)
    else
        -- Keep known preferences, but do not overwrite an unread private record.
        logger.warn("Kindle Smart Display: birthday settings read failed")
        self.persistence=nil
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
    local store=self.persistence
    if not store then return false end
    -- LuaSettings stages the value in memory before flushing the entire store.
    -- Never let a failed write become part of a later, unrelated successful flush.
    local read_ok,previous=pcall(store.readSetting,store,key)
    if not read_ok then
        logger.warn("Kindle Smart Display: save skipped; previous setting unreadable")
        return false
    end
    local ok, err = pcall(function()
        assert(store:saveSetting(key,value)~=false,"saveSetting failed")
        assert(store:flush()~=false,"flush failed")
    end)
    if not ok then
        logger.warn("Kindle Smart Display: save failed",err)
        local restored=pcall(function()
            assert(store:saveSetting(key,previous)~=false,"restore failed")
            assert(store:readSetting(key)==previous,"restore unconfirmed")
        end)
        -- If the in-memory rollback cannot be confirmed, stop using this store.
        -- Do not flush during rollback: disk durability after a failure is unknown.
        if not restored then
            self.persistence=nil
            logger.warn("Kindle Smart Display: settings store disabled after failed restoration")
        end
    end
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
    if self.birthday_dialog or not self.panel_open or self.return_suspended
        or not self.settings_open or not self.theme_picker or not self.festive_picker
        or not themeSpec(id).birthday then return end
    local ok,InputDialog=pcall(require,"ui/widget/inputdialog")
    if not ok then UIManager:show(InfoMessage:new{text="Editor de data indisponível.",timeout=4});return end
    local b=self.birthdays and self.birthdays[id]
    local dialog
    local function finish()
        if self.birthday_dialog~=dialog then return end
        self:_closeBirthdayDialog()
        self:_resetReturnTimer();self:_panelRedraw(true)
    end
    local function save(value)
        if self.birthday_dialog~=dialog or not self.panel_open or self.return_suspended
            or not self.settings_open or not self.theme_picker or not self.festive_picker then return end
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
    local original=dialog.onCloseWidget
    dialog.onCloseWidget=function(widget,...)
        if self.birthday_dialog==dialog then
            self.birthday_dialog=nil
            if self.panel_open and not self.return_suspended then
                self:_resetReturnTimer();self:_panelRedraw(true)
            end
        end
        if original then return original(widget,...) end
    end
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
        local expected = self:_lightNativeValue(percent)
        if percent == 0 then
            powerd:turnOffFrontlight()
        else
            powerd:setIntensity(expected)
        end
        if powerd.updateResumeFrontlightState then
            powerd:updateResumeFrontlightState()
        end
        -- Check KOReader's reported state, not a claim of physical measurement.
        local actual = powerd:frontlightIntensity()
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

function DigitalClock:_lightNativeValue(percent)
    local powerd=self.powerd
    assert(Device:hasFrontlight() and powerd, "frontlight unavailable")
    local max=tonumber(powerd.fl_max)
    local min=tonumber(powerd.fl_min) or 0
    assert(max and max>0 and max>=min, "invalid frontlight range")
    assert(type(percent)=="number" and percent>=0 and percent<=100,
        "invalid brightness percentage")
    return percent==0 and 0 or math.min(max,math.max(1,min,math.floor(max*percent/100+0.5)))
end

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
    -- A partial write or failed read makes even the previous level uncertain.
    self.frontlight_percent=nil
    return false
end

function DigitalClock:_setAutoLightTarget(target)
    if not self:_lightActive() then return end
    if self.light_ramp and self.light_target==target then return end
    self:_cancelLightRamp()
    if self.frontlight_percent==target then
        -- The OS or an interrupted transition may have changed the reported level.
        -- Read only here; do not repeatedly write an already confirmed target.
        local ok,matches=pcall(function()
            return self.powerd:frontlightIntensity()==self:_lightNativeValue(target)
        end)
        if ok and matches then return end
        self.frontlight_percent=nil
    end
    -- First application after opening/resuming or lost confirmation is immediate; normal transitions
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
    if not self.panel_open or self.return_suspended or not self.preview then return end
    if not self.preview.brightness_auto then
        -- Recover a failed manual application on the existing lifecycle tick.
        -- The retained manual preference is unchanged; no new timer or save.
        if self.frontlight_percent==nil then self:_setLightPercent(self.preview.brightness) end
        return
    end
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
        if age>=0 and age<self:_weatherInterval()
            and os.date("%Y-%m-%d",self.forecast_stamp)==os.date("%Y-%m-%d") then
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
function DigitalClock:_queueMagicRead(delay)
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
    UIManager:scheduleIn(delay or 30,callback)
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
    local online=self:_magicOnline()
    local route=online and self:_magicRoute()
    if not route then
        local status=online and "Rede local indisponível" or "Wi-Fi indisponível"
        local changed=self.magic_status~=status
        self:_invalidateMagicStates();self.scene=0;self.magic_recovery_scan=nil
        for i,l in ipairs(self.lights) do if self.magic_registry[tostring(i)] then l.status=status end end
        self.magic_status=status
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
        if not self:_magicOnline() then canceled="Consulta interrompida"
        elseif not self:_magicRouteMatches(route) then canceled="Rede alterada" end
        for i=1,3 do
            if self.magic_registry[tostring(i)]~=registry[i] then canceled="Cadastro alterado";break end
        end
        if canceled then
            self:_cancelMagicRead();self:_invalidateMagicStates();self.scene=0;self.magic_recovery_scan=nil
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
                    if not magicMAC(entry.mac) then err="MAC ausente. Recadastre a fita."
                    elseif not entry.ip then err="IP ainda não localizado"
                    elseif entry.ip:sub(1,#route.prefix)~=route.prefix then err="Rede local diferente"
                    else job,err=beginMagicQuery(entry.ip,2.5) end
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
    if not self:_savePanelSettings("magic_registry_v1",next_registry) then return false end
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
-- Route identity is independent of Internet access: the local controller
-- may remain reachable when the meteorological provider is not.
function DigitalClock:_magicRoute()
    return magicSubnet()
end
function DigitalClock:_magicRouteMatches(route)
    local current=self:_magicRoute()
    return route and current and current.iface==route.iface and current.prefix==route.prefix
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
    self.wol_route_key=nil
    self.wol_confirmed_at=nil
    self.wol_misses=0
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

-- Match route snapshots, not the mutable network manager or Internet state.
local function wolSameRoute(a,b)
    return a and b and a.iface==b.iface and a.prefix==b.prefix
end

function DigitalClock:_observeWolRoute(route)
    local key=route and (route.iface.."|"..route.prefix)
    if key==self.wol_route_key then return end
    self.wol_route_key=key
    self.wol_confirmed_at=nil
    self.wol_misses=0
    self.wol_boot_start=nil
    if self.wol_status=="Ligado" or self.wol_status=="Inicializando" then
        self:_wolStatus(key and "Verificando..." or "Rede local indisponível")
    end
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
    if entry~=nil then
        entry=cleanWolDevice(entry)
        if not entry then return false end
    end
    if not self:_savePanelSettings("wol_device_v1",entry or {}) then return false end
    self:_cancelWolMonitor()
    self.wol_device=entry
    self.wol_boot_start=nil
    self.wol_status=nil
    self.wol_last_send=nil
    self.wol_route_key=nil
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
    self:_observeWolRoute(route)
    local function unavailable(message)
        self:_cancelWolProbe()
        self.wol_confirmed_at=nil;self.wol_misses=0
        self:_wolStatus(message);self:_queueWolCheck(15)
    end
    if not route then unavailable(reason);return end
    -- The optional status IP constrains the subnet, not the target MAC.
    if entry.ip and entry.ip:sub(1,#route.prefix)~=route.prefix then
        unavailable("Rede diferente do cadastro");return
    end
    local now=os.time()
    local age=self.wol_confirmed_at and now-self.wol_confirmed_at
    if self.wol_status=="Ligado" and age and age>=0 and age<=15 then
        if entry.ip and magicARP(route)[entry.ip]==entry.mac then return end
        self.wol_confirmed_at=nil;self.wol_misses=0
        self:_wolStatus("Verificando...")
    end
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
        -- The selected local route may have changed while opening the socket.
        assert(wolSameRoute(route,self:_wolRoute()),"Rede mudou")
        local sent,why=udp:sendto(packet,route.prefix.."255",9)
        if sent==nil then
            -- Only a definite transport refusal permits one local fallback.
            -- Limited broadcast cannot be forwarded by a router.
            assert(wolSameRoute(route,self:_wolRoute()),"Rede mudou")
            stage="Envio alternativo"
            sent,why=udp:sendto(packet,"255.255.255.255",9)
        end
        -- UDP datagrams are atomic. LuaSocket releases document a success
        -- sentinel of 1; other builds report the number of bytes sent.
        assert(sent==1 or sent==#packet,why or "Resultado de envio inválido")
    end)
    if udp then pcall(udp.close,udp) end
    if ok then
        local current=self:_wolRoute()
        if not wolSameRoute(route,current) then
            self:_observeWolRoute(current)
            -- Datagram was accepted; never replay it on the new route.
            self:_wolStatus(entry.ip and "Rede alterada; verificando" or "Comando enviado")
            self:_queueWolCheck(15)
            return
        end
        if entry.ip then
            self.wol_boot_start=now;self.wol_misses=0
            self:_wolStatus("Inicializando")
            self:_queueWolCheck(1)
        else
            self:_wolStatus("Comando enviado · "..os.date("%H:%M"))
        end
    else
        logger.warn("Kindle Smart Display: Wake-on-LAN UDP failed",stage,err)
        self:_observeWolRoute(self:_wolRoute())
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
    self:_observeWolRoute(route)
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
        if self.wol_device~=entry or not wolSameRoute(route,current) then
            self:_cancelWolProbe()
            if self:_wolVisible() and not self.wol_dialog then
                self:_observeWolRoute(current);unavailable("Rede alterada; verificando")
            end
            return
        end
        local done,payload=self:_pollReadWorker("wol")
        if done then
            self.wol_pid,self.wol_fd,self.wol_poll=nil,nil,nil
            -- Reject a completed old-route probe even if the old ARP entry remains.
            current=self:_wolRoute()
            if not wolSameRoute(route,current) then
                self:_observeWolRoute(current);unavailable("Rede alterada; verificando");return
            end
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
    local function interrupted()
        self:_cancelMagicRead()
        if self:_magicVisible() then
            self:_invalidateMagicStates();self.scene=0;self.magic_recovery_scan=nil
            self.magic_status="Consulta interrompida";self:_panelRedraw();self:_queueMagicRead()
        end
    end
    local function finish()
        if not sameContext() then interrupted();return end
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
        if not sameContext() then interrupted();return end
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
    if not self:_magicRouteMatches(op.route) then return nil,"Rede alterada" end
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
    local route=self:_magicRoute()
    if not route then
        self:_cancelMagicRead();self:_invalidateMagicStates();self.scene=0;self.magic_recovery_scan=nil
        self.magic_status="Rede local indisponível"
        self:_magicSceneNotice("Rede IPv4 local não identificada.");self:_queueMagicRead();return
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
    local op={registry={},route=route}
    for i=1,3 do op.registry[i]=self.magic_registry[tostring(i)] end
    op.thread=coroutine.create(body)
    self.magic_operation=op
    local function tick()
        if self.magic_operation~=op then return end
        if not self:_magicOperationReady(op) then
            self:_cancelMagicOperation()
            if self:_magicVisible() then
                self.magic_recovery_scan=nil
                self:_panelRedraw();self:_queueMagicRead(1)
            end
            return
        end
        local ok,delay=coroutine.resume(op.thread)
        if self.magic_operation~=op then return end
        if not ok then
            self:_cancelMagicOperation()
            self.magic_status="Falha na operação · atualize estados"
            if self:_magicVisible() then self:_panelRedraw();self:_queueMagicRead(1) end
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
    ip=privateMagicIP(ip)
    if not ip or ip:sub(1,#op.route.prefix)~=op.route.prefix then return nil,"Rede local diferente" end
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
    if not self:_savePanelSettings("magic_scenes_v1",next_scenes) then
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
                if not self:_savePanelSettings('magic_registry_v1',clean) then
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
        if not self.preview.alerts or not self.preview.wifi or self:_wifiState()==false or self:_wifiConnected()==false then
            self:_cancelAlerts();done(false);return
        end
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
    self.climate_network_state,self.climate_wifi_wanted=nil,nil
    self.climate_day=os.date("%Y-%m-%d")
    self:_restoreWeatherCache()
    self.wifi_waits = 0
    self.weather_failed = function()
        self.weather_refresh_error="Falha na consulta"
        self:_markWeatherOffline()
        self:_queueWeather(self.preview.eco and self:_weatherInterval() or WEATHER_RETRY)
    end
    self.pollWeather = function()
        if not active() or not self.weather_pid then return end
        if not self.preview.wifi or self:_wifiState()==false or self:_wifiConnected()==false then
            self:_cancelWeather()
            self.weather_refresh_error="Sem conexão Wi-Fi"
            self:_markWeatherOffline()
            self:_queueWeather(self.preview.eco and self:_weatherInterval() or WEATHER_RETRY)
            return
        end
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

-- Use the existing minute/date/resume lifecycle, not an extra network timer.
-- A known disconnect invalidates the observation and retires read-only jobs;
-- an observed reconnect shortens the delay even in eco mode. Unknown status
-- does not imply a reconnect. Never enable the radio or affect OTA here.
function DigitalClock:_syncClimateContinuity(now)
    if not self.panel_open or self.return_suspended or not self.preview then return end
    local wanted=self.preview.wifi==true
    local was_wanted=self.climate_wifi_wanted
    self.climate_wifi_wanted=wanted
    local state
    local radio,connected=self:_wifiState(),self:_wifiConnected()
    if not wanted or radio==false or connected==false then state=false
    elseif connected==true then state=true end
    local previous=self.climate_network_state
    if state~=nil then self.climate_network_state=state end
    local day=os.date("%Y-%m-%d",now)
    local old_day=self.climate_day
    self.climate_day=day
    if state==false and (previous~=false or (not wanted and was_wanted~=false)) then
        self:_cancelWeather();self:_cancelAlerts()
        self.weather_refresh_error="Sem conexão Wi-Fi"
        self:_markWeatherOffline()
        self.alert_failed=true
        self:_queueWeather(self.preview.eco and self:_weatherInterval() or WEATHER_RETRY)
        self:_queueAlerts(self.preview.eco and 120 or 60)
    elseif state==true and previous==false then
        self.wifi_waits=0
        self:_queueWeather(2);self:_queueAlerts(2)
    end
    if old_day and old_day~=day and wanted and state~=false
        and (not self.forecast_stamp or os.date("%Y-%m-%d",self.forecast_stamp)~=day) then
        self:_queueWeather(2)
    end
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
    self.visual_date_cache=nil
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
        or os.date("%Y-%m-%d",now)~=os.date("%Y-%m-%d",stamp)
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

function DigitalClock:_clockStatusKeys(now,weather_only)
    local connected=self:_wifiConnected()
    local header
    if not weather_only then
        local ok,capacity=pcall(function() return self.powerd:getCapacity() end)
        local charge=ok and tonumber(capacity) and capacity.."%" or "—"
        header=charge..":"..tostring(connected==true)
    end
    local stamp=self.forecast_stamp
    local note=tostring(stamp)..":"..tostring(self:_weatherPresentationStale(now,connected))
    return header,note
end
function DigitalClock:_refreshClockStatus(now)
    -- Classic and festive clocks do not show a battery/Wi-Fi header.
    -- Keep the independent battery warning and weather refresh unchanged.
    local editorial=self:_themeSpec().id=="editorial"
    local header,note=self:_clockStatusKeys(now,not editorial)
    if editorial and self.visual_header_key~=header then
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
        self:_syncClimateContinuity(os.time())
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
        self:_syncClimateContinuity(os.time())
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
    if not f.current or #f.hourly~=48 or #f.daily~=7 then return false end
    -- The producer requests 7 local calendar days and serializes the first
    -- 48 hourly slots (00:00 through the next day 23:00). Count alone is not
    -- sufficient: reject gaps, wrong hours and inconsistent present-day extrema.
    local date=os.date("*t",stamp)
    local days={}
    for i=1,7 do
        local at=os.time{year=date.year,month=date.month,day=date.day+i-1,hour=12}
        days[i]=os.date("%Y-%m-%d",at)
        if f.daily[i][2]~=days[i] then return false end
    end
    for i=1,48 do
        local expected=days[math.floor((i-1)/24)+1]..string.format("T%02d:00",(i-1)%24)
        if f.hourly[i][2]~=expected then return false end
    end
    if tonumber(f.current[4])~=tonumber(f.daily[1][3]) or tonumber(f.current[5])~=tonumber(f.daily[1][4]) then return false end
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
-- RLE records: 12-bit x, 8-bit y, 12-bit width, 4-bit shade; no external assets.
local FESTIVE_ART={
    [0]=[=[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]=],
    [1]=[=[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]=],
}
local NEW_YEAR_ART={
    [0]=[=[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]=],
    [1]=[=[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]=],
}
local ADDITIONAL_FESTIVE_ART={
    city={[0]=[=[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]=],[1]=[=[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]=]},
    carnival={[0]=[=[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]=],[1]=[=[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]=]},
    brother={[0]=[=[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]=],[1]=[=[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]=]},
    woman={[0]=[=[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]=],[1]=[=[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]=]},
    easter={[0]=[=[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]=],[1]=[=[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]=]},
    work={[0]=[=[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]=],[1]=[=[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]=]},
    mothers={[0]=[=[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]=],[1]=[=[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]=]},
    fatherb={[0]=[=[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]=],[1]=[=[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]=]},
    nerd={[0]=[=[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]=],[1]=[=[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]=]},
    love={[0]=[=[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]=],[1]=[=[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]=]},
    june={[0]=[=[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]=],[1]=[=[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]=]},
    fathers={[0]=[=[EODQAgEODgAgEODwAgEOEAAgEOEQAgEOEgAgEOEwAgEHFADwEHFQDwBSFgFQEOFgAgOgFgFQBSFwFQEOFwAgOgFwFQBSGAAgBUGAEVBlGAAgEOGAAgOgGAAgOiGAEVOzGAAgBTGQAgBVGQD1BkGQAgEOGQAgOhGQAgOjGQD1OyGQAgBTGgAgBVGgD1BkGgAgEOGgAgOhGgAgOjGgD1OyGgAgBTGwAgBVGwD1BkGwAgEOGwAgOhGwAgOjGwD1OyGwAgBTHAAgBVHAD1BkHAAgOhHAAgOjHAD1OyHAAgBUHQAgBWHQDVBjHQAgOiHQAgOkHQDVOxHQAgBUHgAgBWHgDVBjHgAgOiHgAgOkHgDVOxHgAgBUHwAgBWHwDVBjHwAgOiHwAgOkHwDVOxHwAgBUIAAgBWIADVBjIAAgOiIAAgOkIADVOxIAAgBVIQAgBXIQC1BiIQAgOjIQAgOlIQC1OwIQAgBVIgDwOjIgDwBVIwDwMWIwKQOjIwDwMVJAKwBWJQDQMUJQLQOkJQDQBWJgDQMTJgBAM+JgBAOkJgDQBWJwDQMTJwAwM/JwAwOkJwDQBWKAAgBhKAAgMTKAAwM/KAAwOkKAAgOvKAAgBVKQAwBhKQAwMTKQAwM/KQAwOjKQAwOvKQAwBVKgAwBhKgAwMTKgAwM/KgAwOjKgAwOvKgAwBVKwAwBhKwAwDJKwAQDhKwAQMTKwAwM/KwAwOjKwAwOvKwAwBVLAAwBhLAAwDELABwDgLABwMTLAAwM/LAAwOjLAAwOvLAAwBVLQAwBfLQBQCmLQAQC/LQDgDeLQDgEELQAQMTLQAwM/LQAwOjLQAwOtLQBQBVLgAgBdLgAwBiLgAgCmLgAgC9LgEQDdLgEQEDLgAgMTLgAwM/LgAwOjLgAgOrLgAwOwLgAgBULwAwBbLwAwBiLwAwCnLwAgC7LwFADcLwFAECLwAgMTLwAwM/LwAwOiLwAwOpLwAwOwLwAwBUMAAwBZMAAwBiMAAwCnMAAwC5MAGADaMAGAEBMAAwMTMAAwM/MAAwOiMAAwOnMAAwOwMAAwBUMQBgBiMQAwCoMQAwC3MQGwDZMQGwEAMQAwMTMQAwM/MQAwOiMQBgOwMQAwBUMgBABiMgAwCoMgBAC0MgHwDYMgHwD/MgBAMTMgAwM/MgAwOiMgBAOwMgAwBUMwAwBiMwAwCoMwBQCyMwIwDWMwIwD+MwBQMTMwAwM/MwAwOiMwAwOwMwAwBUNAAgBjNAAgCpNABQCwNASwD9NABQMTNAAwM/NAAwOiNAAgOxNAAgBTNQAwBjNQAwCpNQWQMTNQAwM/NQAwOhNQAwOxNQAwBTNgAwBjNgAwCqNgVwMTNgAwM/NgAwOhNgAwOxNgAwBTNwAwBjNwAwCqNwVwMTNwAwM/NwAwOhNwAwOxNwAwBTOAAwBiOABACqOAVwMTOAAwM/OAAwOhOAAwOwOABABTOQAwBfOQBwCrOQVQMTOQAwM/OQAwOhOQAwOtOQBwBTOgAgBdOgAwBkOgAgCrOgKgDWOgKgMTOgAwM/OgAwOhOgAgOrOgAwOyOgAgBSOwAwBbOwAwBkOwAwCrOwKADYOwKAMTOwAwM/OwAwOgOwAwOpOwAwOyOwAwBSPAAwBZPAAwBkPAAwCsPAJgDZPAJgMTPAAwM/PAAwOgPAAwOnPAAwOyPAAwBSPQAwBWPQBABkPQAwCsPQJQDaPQJQMTPQLwOgPQAwOkPQBAOyPQAwBSPgBQBkPgAwCtPgIwDbPgIwMTPgLwOgPgBQOyPgAwBSPwAwBkPwAwCtPwIQDdPwIQMTPwLwOgPwAwOyPwAwBSQAAgBlQAAgCwQAHQDeQAHQMTQALwOgQAAgOzQAAgBRQQAwBlQQAwCyQQGgDfQQGgMTQQLwOfQQAwOzQQAwBRQgAwBlQgAwC1QgEwDjQgEwMTQgAwM/QgAwOfQgAwOzQgAwBRQwAwBlQwAwC4QwDQDmQwDQMTQwAwM/QwAwOfQwAwOzQwAwBRRAAwBiRABgC6RABwDqRABwMTRAAwM/RAAwOfRAAwOwRABgBRRQAwBgRQAwBlRQAwC9RQAQDtRQAQMTRQAwM/RQAwOfRQAwOuRQAwOzRQAwBRRgAgBdRgBABmRgAgMIRgRQOfRgAgOrRgBAO0RgAgBQRwAwBbRwAwBmRwAwMHRwRwOeRwAwOpRwAwO0RwAwBQSAAwBYSABABmSAAwMGSAAgMISARVNNSAAgOeSAAwOmSABAO0SAAwBQSQAwBWSQAwBmSQAwMFSQAgMHSQR1NOSQAgOeSQAwOkSQAwO0SQAwBQSgBwBmSgAwMFSgAgMHSgR1NOSgAgOeSgBwO0SgAwBQSwBABmSwAwMFSwAgMHSwR1NOSwAgOeSwBAO0SwAwBQTAAgBnTAAgMFTAAgMHTAR1NOTAAgOeTAAgO1TAAgBPTQAwBnTQAwMGTQAgMITQRVNNTQAgOdTQAwO1TQAwBPTgAwBnTgAwMHTgRwOdTgAwO1TgAwBPTwAwBnTwAwMITwRQOdTwAwO1TwAwBQUAAwBmUAAwOeUAAwO0UAAwBRUQAwBlUQAwOfUQAwOzUQAwBSUgAwBkUgAwOgUgAwOyUgAwBTUwAwBjUwAwOhUwAwOxUwAwBUVAAwBiVAAwOiVAAwOwVAAwBWVQAwBgVQAwOkVQAwOuVQAwBXVgAwBfVgAwOlVgAwOtVgAwBYVwAwBeVwAwOmVwAwOsVwAwBZWAAwBdWAAwOnWAAwOrWAAwBaWQBQOoWQBQBbWgAwOpWgAwBcWwAQOqWwAQ]=],[1]=[=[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]=]},
    self={[0]=[=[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]=],[1]=[=[N1EQAQOXEQAQN0EgAwOWEgAwMZEwAgN0EwAwOWEwAwMZFAAgNzFABQOGFAAQOVFABQMZFQAgNzFQAgN1FQAVN2FQAgOFFQAwOVFQAgOXFQAVOYFQAgB/FgBwMZFgAgNyFgAgN0FgA1N3FgAgOEFgBQOUFgAgOWFgA1OZFgAgB9FwCwMZFwAgNxFwAwN0FwA1N3FwAwOEFwAgOHFwAgOTFwAwOWFwA1OZFwAwB7GABACGGABAMZGAAgNxGAAgNzGABVN4GAAgODGAAwOHGAAwOTGAAgOVGABVOaGAAgB6GQAwCIGQAwDVGQBwDnGQBwL4GQAVMZGQAgNwGQAwNzGQBVN4GQAwOCGQAwOIGQAwOSGQAwOVGQBVOaGQAwB5GgAwCJGgAwDTGgCwDlGgCwL3GgA1MSGgDwNxGgAwN0GgA1N3GgAwODGgAwOHGgAwOTGgAwOWGgA1OZGgAwB4GwAwCKGwAwDRGwBADcGwBADjGwBADuGwBAL4GwA1MSGwDwNyGwAwN1GwAVN2GwAwOEGwAgOHGwAgOUGwAwOXGwAVOYGwAwBVHABwB4HAAgB7HAAVCLHAAgDQHAAwDeHAAwDiHAAwDwHAAwL5HAAlMZHAAgNzHABQOEHABQOVHABQBTHQCwB3HQAgB6HQAlCMHQAgDQHQAgDfHQAgDiHQAgDxHQAgL6HQAlMZHQAgN0HQAwOFHQAwOWHQAwBRHgBABcHgBAB2HgAwB5HgA1CMHgAwDPHgAgDgHgAwDyHgAgL6HgA1MZHgAgMhHgAVN1HgAQOGHgAQOXHgAQBQHwAwBeHwAwB2HwAgB5HwAlCNHwAgDPHwAgDgHwAwDyHwAgL7HwA1MZHwAgMgHwA1BPIAAwBfIAAwB2IAAgB5IAAlCNIAAgDPIAAgDgIAAwDyIAAgL8IAAVMZIAAgMhIAA1NzIABQOEIABQOVIABQBOIQAwBgIQAwB1IQAgB4IQAlCOIQAgDPIQAgDgIQAwDyIQAgMZIQAgMiIQAlNyIQAQNzIQBVN4IQAQODIQAQOEIQBVOJIQAQOUIQAQOVIQBVOaIQAQBOIgAgBRIgAVBhIgAgB1IgAgB4IgAlCOIgAgDQIgAgDfIgAgDiIgAgDxIgAgMjIgAlNyIgAQNzIgBVN4IgAQODIgAQOEIgBVOJIgAQOUIgAQOVIgBVOaIgAQBNIwAgBQIwAlBiIwAgB1IwAgB4IwAlCOIwAgDQIwAwDeIwAwDiIwAwDwIwAwMjIwA1NyIwAQNzIwBVN4IwAQODIwAQOEIwBVOJIwAQOUIwAQOVIwBVOaIwAQBMJAAwBPJAA1BiJAAwB0JAAgB4JAAlCPJAAgDRJABADcJABADjJABADuJABAMkJAA1NyJAAQNzJABVN4JAAQODJAAQOEJABVOJJAAQOUJAAQOVJABVOaJAAQBMJQAgBPJQAlBjJQAgB0JQAgB4JQAlCPJQAgDTJQCwDlJQCwMlJQAVNyJQAQNzJQBVN4JQAQODJQAQOEJQBVOJJQAQOUJQAQOVJQBVOaJQAQBMJgAgBPJgAlBjJgAgB0JgAgB4JgAlCPJgAgDKJgLwNyJgAQNzJgBVN4JgAQODJgAQOEJgBVOJJgAQOUJgAQOVJgBVOaJgAQBLJwAgBOJwAlBkJwAgB0JwAgB5JwAlCPJwAgDJJwMQNyJwAQNzJwBVN4JwAQODJwAQOEJwBVOJJwAQOUJwAQOVJwBVOaJwAQBLKAAgBOKAAlBkKAAgB0KAAgB5KAAlCPKAAgDJKAAgDLKAFVDgKABADkKAFFD4KAAgNyKAAQNzKABVN4KAAQODKAAQOEKABVOJKAAQOUKAAQOVKABVOaKAAQBLKQAgBOKQAlBkKQAgB0KQAgB5KQA1CPKQAgDJKQAgDLKQFVDgKQBADkKQFFD4KQAgL+KQAgNyKQAQNzKQBVN4KQAQODKQAQOEKQBVOJKQAQOUKQAQOVKQBVOaKQAQBKKgAgBOKgAlBlKgAgB0KgAgB6KgAlCPKgAgDJKgAgDLKgFVDgKgBADkKgFFD4KgAgL+KgAgNyKgAQNzKgBVN4KgAQODKgAQOEKgBVOJKgAQOUKgAQOVKgBVOaKgAQBKKwAgBOKwAlBlKwAgB0KwAgB7KwAVCPKwAgCnKwAgDJKwAgDLKwFVDgKwBADkKwFFD4KwAgL+KwAgNyKwAQNzKwBVN4KwAQODKwAQOEKwBVOJKwAQOUKwAQOVKwBVOaKwAQBKLAAgBOLAAlBlLAAgB0LAAgCPLAAgCnLAAgDJLAAgDLLAFVDgLABADkLAFFD4LAAgL+LAAgNyLAAQNzLABVN4LAAQODLAAQOELABVOJLAAQOULAAQOVLABVOaLAAQBKLQAgBPLQAlBlLQAgB0LQAgCPLQAgCnLQAgDJLQAgDLLQFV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]=]},
    brazil={[0]=[=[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]=],[1]=[=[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]=]},
    children={[0]=[=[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]=],[1]=[=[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]=]},
    halloween={[0]=[=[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]=],[1]=[=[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]=]},
    motherb={[0]=[=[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]=],[1]=[=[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]=]},
}
local FESTIVE_MINI={
    reveillon=[=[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CuNwAQCxNwAQC3NwBwDYNwCADlNwAQAAOAAQAHOABwAoOABgA0OAAQA3OAAQBCOABgBbOABgBrOAAQB6OAAQCFOABwCuOAAQCxOAAQC3OABwDZOABwDlOAAQAAOQAQAHOQBwAoOQBgA0OQAQA3OQAQBBOQBwBbOQBwBrOQAQB6OQAQCFOQBwCuOQAQCxOQAQC3OQBwDZOQBwDlOQAQAAOgAQAHOgBwAoOgBwA0OgAQA3OgAQBBOgBwBbOgBwBrOgAQB6OgAQCFOgBwCuOgAQCxOgAQC3OgBgDZOgBwDlOgAQAAOwAQAHOwBgAoOwBwA0OwAQA3OwAQBBOwBwBbOwBwBrOwAQB6OwAQCFOwBgCuOwAQCxOwAQC2OwBwDaOwBgDlOwAQAAPAAQAHPABgAoPABwA0PAAQA3PAAQBbPABgBrPAAQB6PAAQCFPABgCuPAAQCxPAAQC2PABwDaPABwDlPAAQAAPQAQAHPQBgAoPQBwA0PQAQA3PQAQBbPQBgBrPQAQB6PQAQCFPQBgCuPQAQCxPQAQC2PQBwDaPQBwDlPQAQAAPgAQAHPgBgAoPgBwA0PgAQA3PgAQBbPgBgBrPgAQB6PgAQCFPgBgCuPgAQCxPgAQC2PgBwDaPgBwDlPgAQAAPwAQAHPwBgAoPwBwA0PwAQA3PwAQBaPwBwBrPwAQB6PwAQCFPwBgCuPwAQCxPwAQC2PwBgDaPwBwDlPwAQAAQAAQAHQABgAoQABwA0QAAQA3QAAQBaQABwBrQAAQB6QAAQCEQABwCuQAAQCxQAAQC2QABgDaQABwDlQAAQAAQQAQAHQQBgAoQQBwA0QQAQA3QQAQBaQQBwBrQQAQB6QQAQCEQQBwCRQQCACuQQAQCxQQAQC2QQBgDaQQBwDlQQAQAAQgAQAHQgBgAoQgBwA0QgAQA3QgAQBZQgCABrQgAQB6QgAQCEQgBwCOQgDgCuQgAQCxQgAQC2QgBgDaQgBwDlQgAQAAQwAQAoQwBwA0QwAQA3QwAQBZQwBwBrQwAQB6QwAQCEQwBgCNQwEACuQwAQCxQwAQC2QwBgDbQwBgDlQwAQAARAAQAoRABwA0RAAQA3RAAQBYRACABrRAAQB6RAAQCERABgCLRAFACuRAAQCxRAAQC2RABgDbRABgDlRAAQAARQAQAoRQBgA0RQAQA3RQAQBXRQCQBrRQAQBxRQBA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]=],
    city=[=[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DlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    carnival=[=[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DlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    brother=[=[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AAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    woman=[=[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ASKQEQA0KQAQA3KQAQBFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    easter=[=[AQAgAQAUAgAgAPAwAQARAwAQAUAwAQAWAwAQDVAwAQAPBAAQARBAAQAUBAAQAWBAAQDUBAAQAPBQAQARBQAQATBQAQAWBQAQDTBQAgAPBgAQARBgAQATBgAQAWBgAQDTBgAQDXBgAgAEBwAgAPBwAQARBwAQATBwAQAWBwAQDTBwAQDWBwAgAFCAAQAPCAAQARCAAQATCAAQAWCAAQAoCABAC4CAAwDTCAAQDVCAAgAPCQCAAnCQAQArCQAgB1CQAQC3CQAQC7CQAQDTCQAwAPCgAgAVCgAgAmCgAQAsCgAQBUCgBABgCgAQBiCgAQBsCgBAB0CgAgCQCgAgC2CgAQC6CgAQC8CgAQDQCgBQAOCwAQAXCwAQAmCwAQAtCwAQBUCwBABfCwAgBiCwAQBsCwBQCQCwAgC2CwAQC6CwAQC9CwAQDQCwBwANDAAQAYDAAQAmDAAQAtDAAQBUDAAgBaDABABfDAAgBiDAAQBkDABABsDAAQBvDAAgByDABQB4DAAwB9DABACDDABACKDABQCQDAAgC1DABAC9DAAQDQDABgANDQAQAQDQAQAUDQAgAYDQAQAlDQAgAoDQAQAqDQBABUDQBABZDQAgBdDQAQBgDQAQBiDQAQBmDQAgBsDQBwB1DQAgB4DQAgB8DQAgCADQAgCDDQAgCGDQAgCJDQAgCNDQAgCQDQAgC1DQAQC9DQAQDQDQBgAMDgAQAYDgAQAlDgAgApDgAQAtDgAQBUDgBABZDgBgBgDgAQBiDgAQBlDgAgBsDgBABxDgAgB2DgAQB4DgAwB8DgAgCCDgAgCHDgAwCNDgAgCQDgAgC1DgAQC9DgAQDQDgBQAMDwAQASDwAgAYDwAQAlDwAQAtDwAQBUDwAgBZDwAgBcDwAgBfDwAgBiDwAQBlDwAQBsDwAQBxDwAgB2DwAQB6DwBACCDwAgCHDwAQCJDwAgCNDwAgCQDwAQC1DwAQC7DwAQC9DwAQDPDwBQANEAAQASEAAgAYEAAQAmEAAQAtEAAQBUEAAgBZEAAgBcEAAgBfEAAgBiEAAQBkEABABsEAAgBxEABgB4EABAB9EABQCDEABQCJEABgCQEAAQC1EAAQC9EAAQDPEABAANEQAQAUEQAQAXEQAgAmEQCABVEQAQBaEQAwBgEQAQBiEQAQBkEQBABsEQAQByEQBQB5EQAgB+EQAwCEEQAwCKEQBQCQEQAQC2EQAQC4EQAQC8EQAgDPEQBAAOEgAgAWEgAgAmEgAQAsEgAQC2EgAQC8EgAQDPEgAwAPEwBwAnEwAQArEwAgC3EwAQC7EwAQDPEwAgAoFABAC4FAAwDPFAAQDPFQAQAEHALQA7HALQB+HALQC1HALQACHQAQAyHQAQA5HQAQBpHQAQB8HQAQCsHQAQCzHQAQDjHQAQABHgAQAzHgAQA4HgAQBqHgAQB7HgAQCtHgAQCyHgAQDkHgAQAAIAAQA0IAAQA3IAAQBrIAAQB6IAAQCuIAAQCxIAAQDlIAAQAAIQAQA0IQAQA3IQAQBrIQAQB6IQAQCuIQAQCxIQAQDlIQAQAAIgAQA0IgAQA3IgAQBrIgAQB6IgAQCuIgAQCxIgAQDlIgAQAAIwAQA0IwAQA3IwAQBrIwAQB6IwAQCuIwAQCxIwAQDlIwAQAAJAAQASJAEQA0JAAQA3JAAQBMJACwBrJAAQB6JAAQCPJACwCuJAAQCxJAAQDUJACADlJAAQAAJQAQASJQEQA0JQAQA3JQAQBKJQDwBrJQAQB6JQAQCNJQDwCuJQAQCxJQAQDTJQCQDlJQAQAAJgAQASJgEQA0JgAQA3JgAQBJJgEgBrJgAQB6JgAQCLJgEwCuJgAQCxJgAQDTJgCQDlJgAQAAJwAQASJwEQA0JwAQA3JwAQBHJwFQBrJwAQB6JwAQCKJwFQCuJwAQCxJwAQDSJwCgDlJwAQAAKAAQASKAEQA0KAAQA3KAAQBGKAGABrKAAQB6KAAQCJKAFwCuKAAQCxKAAQDSKACgDlKAAQAAKQAQASKQEQA0KQAQA3KQAQBFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    work=[=[AvBQAwC8BQAQAIBgAgANBgAgAuBgBACvBgAgC7BgBQAIBwBwAtBwAgCvBwAgC7BwAQDABwAwDYBwAQDcBwAgAICACAAtCAAgC7CAAgDDCAAwDXCABwAHCQDAAtCQAwBMCQAQC9CQAgDGCQAgDXCQCAAFCgDgAtCgBAAyCgAgBFCgBQBMCgAQBcCgAQBnCgBAB1CgAgCDCgAQCFCgAgCWCgAgDACgAwDHCgAQDWCgDAAECwBwANCwBgAtCwBgBFCwAgBJCwAgBMCwAQBQCwAgBZCwBABgCwAgBpCwAQBtCwAQBwCwAgB1CwBQB+CwAgCDCwAQCFCwBACNCwAgCTCwBQCaCwAwCgCwAgDCCwAwDGCwAQDUCwDgAFDABQAODABAAsDAAwAwDAAgBFDAAgBJDAAgBMDAAQBPDABQBYDABQBfDABQBpDAAQBsDAAgBvDABQB1DABgB8DABgCDDAAQCFDABQCMDABQCSDABgCZDABQCfDAAwDBDAAgDGDAAQDUDABgDdDABAAGDQBAAODQBAArDQAwBFDQAgBJDQAgBMDQAQBODQAgBSDQAgBXDQAgBcDQAQBeDQAgBiDQAgBpDQAQBsDQAQBvDQAQBzDQAQB1DQAgB6DQAQB8DQAgCADQAgCDDQAQCFDQAgCJDQAQCLDQAgCPDQAgCSDQAQCWDQBACdDQAQCfDQAgDBDQAgDVDQBADdDQBAAGDgBAAODgBQAqDgAwBFDgAQBJDgAgBMDgAQBODgAQBTDgAQBXDgAgBcDgAQBeDgAgBjDgAQBpDgAQBsDgAQBuDgAgBzDgAQB1DgAgB6DgAwCADgAgCDDgAQCFDgAgCJDgAQCLDgAgCQDgAwCWDgBACdDgAQCfDgAgDADgAgDWDgAwDdDgBQAFDwBgANDwBwAaDwAgAqDwAgBFDwAgBIDwAgBMDwAQBODwAgBSDwAgBXDwAgBbDwAgBeDwAgBiDwAgBpDwAQBsDwAQBvDwAQBzDwAQB1DwAgB5DwAgB8DwAgCADwAgCDDwAQCFDwAgCJDwAQCLDwAgCPDwAgCSDwAgCWDwAgCZDwAQCcDwAgCfDwAgDADwAgDVDwBQDcDwBgAFEADAAXEABQApEAAwBFEABQBMEAAQBPEABQBYEABQBfEABABpEAAQBsEAAQBvEABQB1EABgB9EABQCDEAAQCFEAAgCJEAAQCMEABQCSEABgCZEABACfEAAgC/EAAgDUEADgAGEQCwAXEQBwAoEQAwBxEQAQB4EQAQCUEQAQC/EQAgDVEQCwAJEgBwAWEgBwAnEgAwC+EgAgDYEgBwAJEwAwANEwAwAXEwAgAbEwAwAmEwAQC+EwAgDYEwAwDcEwAwAJFAAgAWFACAC9FAAgDZFAAQAWFQBwC9FQAgAYFgBAC9FgAgAEHALQA7HALQB+HALQC1HALQACHQAQAyHQAQA5HQAQBpHQAQB8HQAQCsHQAQCzHQAQDjHQAQABHgAQAzHgAQA4HgAQBqHgAQB7HgAQCtHgAQCyHgAQDkHgAQAAIAAQA0IAAQA3IAAQBrIAAQB6IAAQCuIAAQCxIAAQDlIAAQAAIQAQA0IQAQA3IQAQBrIQAQB6IQAQCuIQAQCxIQAQDlIQAQAAIgAQA0IgAQA3IgAQBrIgAQB6IgAQCuIgAQCxIgAQDlIgAQAAIwAQA0IwAQA3IwAQBrIwAQB6IwAQCuIwAQCxIwAQDlIwAQAAJAAQASJAEQA0JAAQA3JAAQBMJACwBrJAAQB6JAAQCPJACwCuJAAQCxJAAQDUJACADlJAAQAAJQAQASJQEQA0JQAQA3JQAQBKJQDwBrJQAQB6JQAQCNJQDwCuJQAQCxJQAQDTJQCQDlJQAQAAJgAQASJgEQA0JgAQA3JgAQBJJgEgBrJgAQB6JgAQCLJgEwCuJgAQCxJgAQDTJgCQDlJgAQAAJwAQASJwEQA0JwAQA3JwAQBHJwFQBrJwAQB6JwAQCKJwFQCuJwAQCxJwAQDSJwCgDlJwAQAAKAAQASKAEQA0KAAQA3KAAQBGKAGABrKAAQB6KAAQCJKAFwCuKAAQCxKAAQDSKACgDlKAAQAAKQAQASKQEQA0KQAQA3KQAQBFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    mothers=[=[A2AwAQA1BAAQA3BAAQCuBAAwCyBAAQAzBQAQA1BQAQA3BQAQCuBQAQCwBQAQCyBQAQA0BgBACtBgAQCvBgBAALBwBgAzBwAQA1BwAQA3BwAQCuBwAQCwBwAQCyBwAQDVBwBgAKCAAwAPCAAQARCAAQA0CAAwCvCAAwDUCAAwDZCAAQDbCAAQAKCQAQAOCQAQASCQAQAhCQAwAmCQAwC9CQAQC/CQAQDCCQAQDECQAQDUCQAQDYCQAQDcCQAQAJCgAgASCgAQAgCgCgBHCgBABSCgAQBUCgAgBeCgBQBlCgAgB1CgAgCGCgAgCMCgAgCQCgAwC8CgAQDACgAQDFCgAQDTCgAgDcCgAQAJCwAgAPCwAQASCwAQAgCwCgBHCwAQBOCwAQBSCwAQBeCwAgBhCwAwBqCwAQBzCwAQB1CwAgB6CwAQCACwAQCGCwAwCLCwAwCRCwAQCYCwAQCdCwAQDFCwAQDTCwAgDXCwAQDZCwAQDcCwAQAKDAAQAODAAQARDAAQAgDACgBHDAAQBMDABABSDAAQBUDAAgBXDABABeDAAgBiDAAgBlDAAgBoDABgByDABQB4DABgB/DAAwCGDAAwCLDAAwCPDABgCWDABQCcDABADFDAAQDUDAAgDYDAAQDbDAAgAKDQAwAPDQAwAhDQCQBHDQAwBLDQAgBPDQAgBSDQAQBUDQAgBYDQAgBeDQAgBjDQAQBlDQAgBoDQAQBsDQAgBxDQAgB1DQAgB4DQAgB8DQBACGDQBACLDQAwCPDQAgCTDQAgCWDQAQCZDQAgCcDQAgC8DQAQDEDQAQDVDQAgDZDQAwAMDgBAAiDgBwBHDgAgBLDgBgBSDgAQBUDgAgBYDgAQBeDgAgBjDgAQBlDgBABsDgAgBxDgAQB1DgAgB4DgAQB8DgAgB/DgAwCGDgBgCNDgAQCPDgAQCTDgCACdDgAgC9DgAQDDDgAQDWDgBQANDwAgARDwAQAjDwBQBHDwAQBLDwAgBPDwAQBSDwAQBUDwAgBXDwAgBeDwAgBiDwAgBlDwAgBoDwAQBsDwAgBxDwAgB1DwAgB4DwAQB8DwAgCBDwAQCGDwAgCJDwAgCNDwAQCPDwAQCTDwAgCWDwAQCaDwAQCeDwAgC+DwAQDCDwAQDUDwAgDYDwAQAOEABAAkEAAgBHEAAQBMEABABSEAAQBUEABwBeEABQBlEAAgBoEABgBxEABgB4EACgCGEAAgCJEAAgCMEAAgCPEABgCWEABQCcEABADUEABQAKEQAgAOEQBAAlEQAQBNEQAgBYEQAgBpEQAgBzEQAgB5EQAgB/EQAgCQEQAwCXEQAwCdEQAgDAEQAQDUEQBQDbEQAQALEgAQAOEgAQDYEgAQDaEgAQANEwAgDYEwAgDbEwAQANFAAgDYFAAQAOFQAQDYFQAQAEHALQA7HALQB+HALQC1HALQACHQAQAyHQAQA5HQAQBpHQAQB8HQAQCsHQAQCzHQAQDjHQAQABHgAQAzHgAQA4HgAQBqHgAQB7HgAQCtHgAQCyHgAQDkHgAQAAIAAQA0IAAQA3IAAQBrIAAQB6IAAQCuIAAQCxIAAQDlIAAQAAIQAQA0IQAQA3IQAQBrIQAQB6IQAQCuIQAQCxIQAQDlIQAQAAIgAQA0IgAQA3IgAQBrIgAQB6IgAQCuIgAQCxIgAQDlIgAQAAIwAQA0IwAQA3IwAQBrIwAQB6IwAQCuIwAQCxIwAQDlIwAQAAJAAQASJAEQA0JAAQA3JAAQBMJACwBrJAAQB6JAAQCPJACwCuJAAQCxJAAQDUJACADlJAAQAAJQAQASJQEQA0JQAQA3JQAQBKJQDwBrJQAQB6JQAQCNJQDwCuJQAQCxJQAQDTJQCQDlJQAQAAJgAQASJgEQA0JgAQA3JgAQBJJgEgBrJgAQB6JgAQCLJgEwCuJgAQCxJgAQDTJgCQDlJgAQAAJwAQASJwEQA0JwAQA3JwAQBHJwFQBrJwAQB6JwAQCKJwFQCuJwAQCxJwAQDSJwCgDlJwAQAAKAAQASKAEQA0KAAQA3KAAQBGKAGABrKAAQB6KAAQCJKAFwCuKAAQCxKAAQDSKACgDlKAAQAAKQAQASKQEQA0KQAQA3KQAQBFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    fatherb=[=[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DPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    nerd=[=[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BEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    love=[=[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DRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    june=[=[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CxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    fathers=[=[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BBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    self=[=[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CGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    brazil=[=[DjBAAQABBQAwDiBQAwABBgAwArBgAQDiBgAwAqBwAwC5BwAwAJCAEwAqCAAwC5CAAwDKCAEwAJCQEwDKCQEwAJCgCAAUCgCABUCgAgBZCgAgBcCgAQB2CgBQCLCgAQCNCgAQCQCgAQDKCgCADVCgCAAJCwBwARCwAwAWCwBgBVCwAgBZCwAgBcCwAQBeCwAQBiCwAQBlCwAgBvCwAgB2CwAgB5CwAgB9CwAgCBCwAgCHCwAgCLCwAQCNCwAQCQCwAQDKCwBwDSCwAwDXCwBgAJDABQAQDAAQAUDAAQAXDABQBVDAAgBZDAAQBcDAAQBeDAAgBhDAAgBkDABQBtDABQB2DABQB8DAAwCADABQCGDABACLDAAQCNDAAQCQDAAQDKDABQDRDAAQDVDAAQDYDABQAJDQAwAQDQAwAVDQAQAZDQAwBWDQAQBYDQAgBcDQAQBeDQAgBhDQAQBjDQAgBoDQAQBtDQAgBxDQAgB2DQBQB8DQAgB/DQAgCDDQAgCGDQAgCLDQAQCNDQAQCQDQAQDKDQAwDRDQAwDWDQAQDaDQAwAJDgAwAQDgBgAZDgAwBWDgAwBcDgAQBfDgAwBjDgAgBoDgAQBtDgAQBxDgAgB2DgAgB6DgAQB8DgAgB/DgAgCEDgAQCHDgAgCLDgAQCNDgAQCQDgAQDKDgAwDQDgBwDaDgAwAJDwBQAQDwAQAUDwAQAYDwBABWDwAwBcDwAQBfDwAwBjDwAgBoDwAQBtDwAgBxDwAgB2DwAgB6DwAQB8DwAgB/DwAgCDDwAgCGDwAQCIDwAgCLDwAQCNDwAQCQDwAQDKDwBQDRDwAQDVDwAQDZDwBAAJEABgAREAAwAWEABgA3EAAQBXEAAgBcEAAQBfEAAgBkEABQBuEABAB2EABQB8EAAgCAEABQCGEAAwCLEAAQCNEAAQCQEAAQCuEAAQDKEABgDSEAAwDXEABgAJEQCAAUEQCAA2EQAwCtEQAwDKEQCADVEQCAAJEgEwA2EgAwCtEgAwDKEgEwAJEwEwDKEwEwAEHALQA7HALQB+HALQC1HALQACHQAQAyHQAQA5HQAQBpHQAQB8HQAQCsHQAQCzHQAQDjHQAQABHgAQAzHgAQA4HgAQBqHgAQB7HgAQCtHgAQCyHgAQDkHgAQAAIAAQA0IAAQA3IAAQBrIAAQB6IAAQCuIAAQCxIAAQDlIAAQAAIQAQA0IQAQA3IQAQBrIQAQB6IQAQCuIQAQCxIQAQDlIQAQAAIgAQA0IgAQA3IgAQBrIgAQB6IgAQCuIgAQCxIgAQDlIgAQAAIwAQA0IwAQA3IwAQBrIwAQB6IwAQCuIwAQCxIwAQDlIwAQAAJAAQASJAEQA0JAAQA3JAAQBMJACwBrJAAQB6JAAQCPJACwCuJAAQCxJAAQDUJACADlJAAQAAJQAQASJQEQA0JQAQA3JQAQBKJQDwBrJQAQB6JQAQCNJQDwCuJQAQCxJQAQDTJQCQDlJQAQAAJgAQASJgEQA0JgAQA3JgAQBJJgEgBrJgAQB6JgAQCLJgEwCuJgAQCxJgAQDTJgCQDlJgAQAAJwAQASJwEQA0JwAQA3JwAQBHJwFQBrJwAQB6JwAQCKJwFQCuJwAQCxJwAQDSJwCgDlJwAQAAKAAQASKAEQA0KAAQA3KAAQBGKAGABrKAAQB6KAAQCJKAFwCuKAAQCxKAAQDSKACgDlKAAQAAKQAQASKQEQA0KQAQA3KQAQBFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    children=[=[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BFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    halloween=[=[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BCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    motherb=[=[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CuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
    natalino=[=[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CuIwAQCxIwAQDlIwAQAAJAAQASJAEQA0JAAQA3JAAQBMJACwBrJAAQB6JAAQCPJACwCuJAAQCxJAAQDUJACADlJAAQAAJQAQASJQEQA0JQAQA3JQAQBKJQDwBrJQAQB6JQAQCNJQDwCuJQAQCxJQAQDTJQCQDlJQAQAAJgAQASJgEQA0JgAQA3JgAQBJJgEgBrJgAQB6JgAQCLJgEwCuJgAQCxJgAQDTJgCQDlJgAQAAJwAQASJwEQA0JwAQA3JwAQBHJwFQBrJwAQB6JwAQCKJwFQCuJwAQCxJwAQDSJwCgDlJwAQAAKAAQASKAEQA0KAAQA3KAAQBGKAGABrKAAQB6KAAQCJKAFwCuKAAQCxKAAQDSKACgDlKAAQAAKQAQASKQEQA0KQAQA3KQAQBFKQGgBrKQAQB6KQAQCIKQGQCuKQAQCxKQAQDRKQCwDlKQAQAAKgAQASKgEQA0KgAQA3KgAQBEKgGwBrKgAQB6KgAQCHKgGwCuKgAQCxKgAQDRKgCwDlKgAQAAKwAQASKwEQA0KwAQA3KwAQBEKwHABrKwAQB6KwAQCGKwHQCuKwAQCxKwAQDRKwCwDlKwAQAALAAQAcLABwA0LAAQA3LAAQBDLADABULADQBrLAAQB6LAAQCGLADACXLADQCuLAAQCxLAAQDQLADADlLAAQAALQAQAdLQBgA0LQAQA3LQAQBCLQCwBXLQCgBrLQAQB6LQAQCFLQCgCaLQCgCuLQAQCxLQAQDQLQDADlLQAQAALgAQAdLgBgA0LgAQA3LgAQBCLgCQBZLgCQBrLgAQB6LgAQCFLgCQCcLgCQCuLgAQCxLgAQDPLgDQDlLgAQAALwAQAdLwBgA0LwAQA3LwAQBBLwCQBaLwCQBrLwAQB6LwAQCELwCQCdLwCACuLwAQCxLwAQDPLwDQDlLwAQAAMAAQAdMABgA0MAAQA3MAAQBBMACABbMACABrMAAQB6MAAQCEMACACeMACACuMAAQCxMAAQDOMADgDlMAAQAAMQAQAdMQBgA0MQAQA3MQAQBAMQCABcMQBwBrMQAQB6MQAQCDMQCACeMQCACuMQAQCxMQAQDOMQDgDlMQAQAAMgAQAdMgBgA0MgAQA3MgAQBAMgCABcMgCABrMgAQB6MgAQCDMgBwCfMgCACuMgAQCxMgAQDNMgDwDlMgAQAAMwAQAdMwBgA0MwAQA3MwAQBAMwBwBdMwBwBrMwAQB6MwAQCDMwBwCgMwBwCuMwAQCxMwAQDNMwBwDVMwBwDlMwAQAANAAQAdNABgA0NAAQA3NAAQA/NACABdNABwBrNAAQB6NAAQCCNABwCgNABwCuNAAQCxNAAQDNNABwDVNABwDlNAAQAANQAQAdNQBgA0NQAQA3NQAQA/NQBwBeNQBwBrNQAQB6NQAQCCNQBwChNQBwCuNQAQCxNQAQDMNQBwDVNQBwDlNQAQAANgAQAdNgBgA0NgAQA3NgAQA/NgBwBeNgBwBrNgAQB6NgAQCCNgBwChNgBwCuNgAQCxNgAQDMNgBwDVNgBwDlNgAQAANwAQAdNwBgA0NwAQA3NwAQA/NwBgBeNwBwBrNwAQB6NwAQCBNwBwChNwBwCuNwAQCxNwAQDLNwBwDVNwBwDlNwAQAAOAAQAdOABgA0OAAQA3OAAQA+OABwBfOABgBrOAAQB6OAAQCBOABwChOABwCuOAAQCxOAAQDLOABwDVOABwDlOAAQAAOQAQAdOQBgA0OQAQA3OQAQA+OQBwBfOQBwBrOQAQB6OQAQCBOQBwCiOQBgCuOQAQCxOQAQDKOQCADVOQBwDlOQAQAAOgAQAdOgBgA0OgAQA3OgAQA+OgBwBfOgBwBrOgAQB6OgAQCBOgBwCiOgBwCuOgAQCxOgAQDKOgBwDVOgBwDlOgAQAAOwAQAdOwBgA0OwAQA3OwAQA+OwBwBfOwBwBrOwAQB6OwAQCBOwBgCiOwBwCuOwAQCxOwAQDJOwCADVOwBwDlOwAQAAPAAQAdPABgA0PAAQA3PAAQA+PABgBfPABwBrPAAQB6PAAQCBPABgCiPABwCuPAAQCxPAAQDJPABwDVPABwDlPAAQAAPQAQAdPQBgA0PQAQA3PQAQA+PQBgBfPQBwBrPQAQB6PQAQCBPQBgCiPQBwCuPQAQCxPQAQDJPQBwDVPQBwDlPQAQAAPgAQAdPgBgA0PgAQA3PgAQA+PgBgBfPgBwBrPgAQB6PgAQCBPgBgCiPgBwCuPgAQCxPgAQDIPgBwDVPgBwDlPgAQAAPwAQAdPwBgA0PwAQA3PwAQA+PwBgBfPwBwBrPwAQB6PwAQCBPwBgCiPwBwCuPwAQCxPwAQDIPwBwDVPwBwDlPwAQAAQAAQAdQABgA0QAAQA3QAAQA+QABgBfQABwBrQAAQB6QAAQCBQABgCiQABwCuQAAQCxQAAQDHQABwDVQABwDlQAAQAAQQAQAdQQBgA0QQAQA3QQAQA+QQBgBfQQBwBrQQAQB6QQAQCBQQBgCiQQBwCuQQAQCxQQAQDHQQBwDVQQBwDlQQAQAAQgAQAdQgBgA0QgAQA3QgAQA+QgBgBfQgBwBrQgAQB6QgAQCBQgBgCiQgBwCuQgAQCxQgAQDGQgCADVQgBwDlQgAQAAQwAQAdQwBgA0QwAQA3QwAQBfQwBwBrQwAQB6QwAQCiQwBwCuQwAQCxQwAQDGQwBwDVQwBwDlQwAQAARAAQAdRABgA0RAAQA3RAAQBfRABwBrRAAQB6RAAQCiRABwCuRAAQCxRAAQDFRACADVRABwDlRAAQAARQAQAdRQBgA0RQAQA3RQAQBfRQBwBrRQAQByRQAgB6RQAQCiRQBgCuRQAQCxRQAQDFRQBwDVRQBwDlRQAQAARgAQAdRgBgA0RgAQA3RgAQBeRgBwBrRgAQBxRgBAB6RgAQChRgBwCuRgAQCxRgAQDFRgBwDVRgBwDlRgAQAARwAQAdRwBgA0RwAQA3RwAQBeRwBwBrRwAQBwRwBgB6RwAQChRwBwCuRwAQCxRwAQDERwBwDVRwBwDlRwAQAASAAQAdSABgA0SAAQA3SAAQBeSABwBrSAAQBwSABgB6SAAQChSABwCuSAAQCxSAAQDESABwDVSABwDlSAAQAASQAQAdSQBgA0SQAQA3SQAQBdSQCABrSQAQBwSQBgB6SQAQCgSQCACuSQAQCxSQAQDDSQBwDVSQBwDlSQAQAASgAQAdSgBgA0SgAQA3SgAQBdSgBwBrSgAQBxSgBAB6SgAQCgSgBwCuSgAQCxSgAQDDSgBwDVSgBwDlSgAQAASwAQAdSwBgA0SwAQA3SwAQBdSwBwBrSwAQBySwAgB6SwAQCgSwBwCuSwAQCxSwAQDCSwCADVSwBwDlSwAQAATAAQAdTABgA0TAAQA3TAAQBcTACABrTAAQB6TAAQCfTACACuTAAQCxTAAQDCTABwDVTABwDlTAAQAATQAQAdTQBgA0TQAQA3TQAQBcTQBwBrTQAQB6TQAQCeTQCACuTQAQCxTQAQDBTQCADVTQBwDlTQAQAATgAQAdTgBgA0TgAQA3TgAQBbTgCABrTgAQB6TgAQCeTgCACuTgAQCxTgAQDBTgBwDVTgBwDlTgAQAATwAQAdTwBgA0TwAQA3TwAQBaTwCQBrTwAQB6TwAQCdTwCACuTwAQCxTwAQDBTwBwDVTwBwDlTwAQAAUAAQAdUABgA0UAAQA3UAAQBaUACABrUAAQB6UAAQCdUACACuUAAQCxUAAQDAUABwDVUABwDlUAAQAAUQAQAdUQBgA0UQAQA3UQAQBZUQCQBrUQAQB6UQAQCcUQCACuUQAQCxUQAQDAUQBwDVUQBwDlUQAQAAUgAQAdUgBgA0UgAQA3UgAQBZUgCABrUgAQB6UgAQCbUgCQCuUgAQCxUgAQC/UgBwDVUgBwDlUgAQAAUwAQAdUwBgA0UwAQA3UwAQBYUwCABrUwAQB6UwAQCbUwCACuUwAQCxUwAQC/UwBwDVUwBwDlUwAQAAVAAQAdVABgA0VAAQA3VAAQBXVACQBrVAAQB6VAAQCaVACQCuVAAQCxVAAQC+VACADVVABwDlVAAQAAVQAQAdVQBgA0VQAQA3VQAQBXVQCABrVQAQB6VQAQCZVQCQCuVQAQCxVQAQC+VQBwDVVQBwDlVQAQAAVgAQAdVgBgA0VgAQA3VgAQBWVgCQBrVgAQB6VgAQCZVgCACuVgAQCxVgAQC9VgCADVVgBwDlVgAQAAVwAQAdVwBgA0VwAQA3VwAQBVVwCQBrVwAQB6VwAQCYVwCQCuVwAQCxVwAQC9VwBwDVVwBwDlVwAQAAWAAQAdWABgA0WAAQA3WAAQBUWACQBrWAAQB6WAAQCXWACQCuWAAQCxWAAQC8WACADVWABwDlWAAQAAWQAQAdWQBgA0WQAQA3WQAQBUWQCQBrWQAQB6WQAQCXWQCQCuWQAQCxWQAQC8WQBwDVWQBwDlWQAQAAWgAQAdWgBgA0WgAQA3WgAQBTWgCQBrWgAQBxWgBAB6WgAQCWWgCQCuWgAQCxWgAQC8WgBwDVWgBwDlWgAQAAWwAQAdWwBgA0WwAQA3WwAQBSWwCQBrWwAQBwWwBgB6WwAQCVWwCQCuWwAQCxWwAQC7WwCADVWwBwDlWwAQAAXAAQAdXABgA0XAAQA3XAAQBSXACQBrXAAQBwXABgB6XAAQCUXACQCuXAAQCxXAAQC7XABwDVXABwDlXAAQAAXQAQAdXQBgA0XQAQA3XQAQBRXQCQBrXQAQBwXQBgB6XQAQCUXQCQCuXQAQCxXQAQC6XQCADVXQBwDlXQAQAAXgAQAdXgBgA0XgAQA3XgAQBQXgCQBrXgAQBxXgBQB6XgAQCTXgCQCuXgAQCxXgAQC6XgBwDVXgBwDlXgAQAAXwAQAdXwBgA0XwAQA3XwAQBPXwCQBrXwAQByXwAgB6XwAQCSXwCQCuXwAQCxXwAQC5XwCADVXwBwDlXwAQAAYAAQAdYABgA0YAAQA3YAAQBPYACQBrYAAQB6YAAQCSYACQCuYAAQCxYAAQC5YABwDVYABwDlYAAQAAYQAQAdYQBgA0YQAQA3YQAQBOYQCQBrYQAQB6YQAQCRYQCQCuYQAQCxYQAQC4YQCADVYQBwDlYQAQAAYgAQAdYgBgA0YgAQA3YgAQBNYgCQBrYgAQB6YgAQCQYgCQCuYgAQCxYgAQC4YgBwDVYgBwDlYgAQAAYwAQAdYwBgA0YwAQA3YwAQBNYwCABrYwAQB6YwAQCPYwCQCuYwAQCxYwAQC4YwBwDVYwBwDlYwAQAAZAAQAdZABgA0ZAAQA3ZAAQBMZACQBrZAAQB6ZAAQCPZACQCuZAAQCxZAAQC3ZACADVZABwDlZAAQAAZQAQAdZQBgA0ZQAQA3ZQAQBLZQCQBrZQAQB6ZQAQCOZQCQCuZQAQCxZQAQC3ZQBwDVZQBwDlZQAQAAZgAQAdZgBgA0ZgAQA3ZgAQBKZgCQBrZgAQB6ZgAQCNZgCQCuZgAQCxZgAQC2ZgCADVZgBwDlZgAQAAZwAQAdZwBgA0ZwAQA3ZwAQBKZwCQBrZwAQB6ZwAQCNZwCQCuZwAQCxZwAQC2ZwBwDVZwBwDlZwAQAAaAAQAdaABgA0aAAQA3aAAQBJaACQBraAAQB6aAAQCMaACQCuaAAQCxaAAQC2aAKwDlaAAQAAaQAQAdaQBgA0aQAQA3aQAQBIaQCQBraQAQB6aQAQCLaQCQCuaQAQCxaQAQC2aQKwDlaQAQAAagAQAdagBgA0agAQA3agAQBIagCABragAQB6agAQCKagCQCuagAQCxagAQC2agKwDlagAQAAawAQAdawBgA0awAQA3awAQBHawCQBrawAQB6awAQCKawCQCuawAQCxawAQC2awKwDlawAQAAbAAQAdbABgA0bAAQA3bAAQBGbACQBrbAAQB6bAAQCJbACQCubAAQCxbAAQC2bAKwDlbAAQAAbQAQAdbQBgA0bQAQA3bQAQBFbQCQBrbQAQB6bQAQCIbQCQCubQAQCxbQAQC2bQKwDlbQAQAAbgAQAdbgBgA0bgAQA3bgAQBFbgCQBrbgAQB6bgAQCIbgCACubgAQCxbgAQC2bgKwDlbgAQAAbwAQAdbwBgA0bwAQA3bwAQBEbwCQBrbwAQB6bwAQCHbwCQCubwAQCxbwAQC2bwKwDlbwAQAAcAAQAdcABgA0cAAQA3cAAQBDcACQBrcAAQB6cAAQCGcACQCucAAQCxcAAQDVcABwDlcAAQAAcQAQAdcQBgA0cQAQA3cQAQBDcQCABrcQAQB6cQAQCFcQCQCucQAQCxcQAQDVcQBwDlcQAQAAcgAQAdcgBgA0cgAQA3cgAQBCcgCQBrcgAQB6cgAQCFcgCQCucgAQCxcgAQDVcgBwDlcgAQAAcwAQAdcwBgA0cwAQA3cwAQBBcwCQBrcwAQB6cwAQCEcwCQCucwAQCxcwAQDVcwBwDlcwAQAAdAAQAddABgA0dAAQA3dAAQBAdACQBrdAAQB6dAAQCDdACQCudAAQCxdAAQDVdABwDldAAQAAdQAQAddQBgA0dQAQA3dQAQBAdQCQBrdQAQB6dQAQCDdQCACudQAQCxdQAQDVdQBwDldQAQAAdgAQAddgBgA0dgAQA3dgAQA/dgCQBrdgAQB6dgAQCCdgCQCudgAQCxdgAQDVdgBwDldgAQAAdwAQAddwBgA0dwAQA3dwAQA+dwCQBrdwAQB6dwAQCBdwCQCudwAQCxdwAQDVdwBwDldwAQAAeAAQAdeABgA0eAAQA3eAAQA+eACABreAAQB6eAAQCAeACQCueAAQCxeAAQDVeABwDleAAQAAeQAQAdeQBgA0eQAQA3eQAQA9eQKQBreQAQB6eQAQCAeQKACueQAQCxeQAQDVeQBwDleQAQAAegAQAdegBgA0egAQA3egAQA9egKQBregAQB6egAQCAegKQCuegAQCxegAQDVegBwDlegAQAAewAQAdewBgA0ewAQA3ewAQA9ewKQBrewAQB6ewAQCAewKACuewAQCxewAQDVewBwDlewAQAAfAAQAdfABgA0fAAQA3fAAQA9fAKQBrfAAQB6fAAQCAfAKACufAAQCxfAAQDVfABwDlfAAQAAfQAQAdfQBgA0fQAQA3fQAQA9fQKQBrfQAQB6fQAQCAfQKACufQAQCxfQAQDVfQBwDlfQAQAAfgAQAdfgBgA0fgAQA3fgAQA9fgKQBrfgAQB6fgAQCAfgKACufgAQCxfgAQDVfgBwDlfgAQAAfwAQAdfwBgA0fwAQA3fwAQA9fwKQBrfwAQB6fwAQCAfwKACufwAQCxfwAQDVfwBwDlfwAQAAgAAQAdgABgA0gAAQA3gAAQA9gAKQBrgAAQB6gAAQCAgAKQCugAAQCxgAAQDVgABwDlgAAQAAgQAQAdgQBgA0gQAQA3gQAQA+gQJwBrgQAQB6gQAQCAgQKACugQAQCxgQAQDWgQBQDlgQAQAAggAQA0ggAQA3ggAQBrggAQB6ggAQCuggAQCxggAQDlggAQAAgwAQA0gwAQA3gwAQBrgwAQB6gwAQCugwAQCxgwAQDlgwAQAAhAAQA0hAAQA3hAAQBrhAAQB6hAAQCuhAAQCxhAAQDlhAAQAAhQAQBrhQAQB6hQAQDlhQAQABhgAQAzhgAQA4hgAQBqhgAQB7hgAQCthgAQCyhgAQDkhgAQAChwAQAyhwAQA5hwAQBphwAQB8hwAQCshwAQCzhwAQDjhwAQADiALwA6iALwB9iALwC0iALw]=],
}
-- Six ASCII symbols encode the original 36-bit record without changing any
-- coordinates, width or shade. Decode only on raster cache misses or fallback.
local FESTIVE_DIGITS={}
do
    local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    for i=1,#alphabet do FESTIVE_DIGITS[alphabet:byte(i)]=i-1 end
end
local function festiveSpans(packed,draw)
    for i=1,#packed,6 do
        local a,b,c,d,e,f=packed:byte(i,i+5)
        a,b,c,d,e,f=FESTIVE_DIGITS[a],FESTIVE_DIGITS[b],FESTIVE_DIGITS[c],
            FESTIVE_DIGITS[d],FESTIVE_DIGITS[e],FESTIVE_DIGITS[f]
        draw(a*64+b,c*4+math.floor(d/16),(d%16)*256+e*4+math.floor(f/16),f%16)
    end
end
local function festivePalette()
    local colors={}
    for shade=0,15 do colors[shade]=panelGray(shade) end
    return colors
end
local function paintFestiveArt(bb,ox,oy,w,h,cache,phase,rect,theme_id)
    phase=phase==1 and 1 or 0
    local packed=(ADDITIONAL_FESTIVE_ART[theme_id] or (theme_id=="reveillon" and NEW_YEAR_ART or FESTIVE_ART))[phase]
    local art_key=(theme_id or "natalino")..":"..phase
    local sx,sy=w/1024,h/758
    local art_h=math.max(1,math.floor(108*sy))
    -- At most two strips, even if the caller changes theme/size without first
    -- resetting the painter. Release obsolete buffers before allocation.
    if cache.festive_art_theme~=theme_id or cache.festive_art_w~=w or cache.festive_art_h~=h then
        for _,old in pairs(cache.festive_art or {}) do old:free() end
        cache.festive_art={};cache.festive_art_failed=nil
        cache.festive_art_theme,cache.festive_art_w,cache.festive_art_h=theme_id,w,h
    end
    cache.festive_art=cache.festive_art or {}
    local strip=cache.festive_art[art_key]
    if not strip and not cache.festive_art_failed and Blitbuffer.new and Blitbuffer.TYPE_BB8 then
        local created
        local ok=pcall(function()
            created=Blitbuffer.new(w,art_h,Blitbuffer.TYPE_BB8)
            created:fill(Blitbuffer.COLOR_WHITE)
            local palette=festivePalette()
            festiveSpans(packed,function(x,y,rw,shade)
                local x0,y0=math.floor(x*sx),math.floor(y*sy)
                local x1,y1=math.floor((x+rw)*sx),math.floor((y+1)*sy)
                if x1>x0 and y1>y0 then created:paintRect(x0,y0,x1-x0,y1-y0,palette[shade]) end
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
        local palette=festivePalette()
        festiveSpans(packed,function(x,y,rw,shade) rect(x,y,rw,1,palette[shade]) end)
    end
end

local function paintFestiveMini(id,x,y,rect,bb,ox,oy,w,h,cache)
    local packed=FESTIVE_MINI[id]
    if not packed then return end
    local sx,sy=w/1024,h/758
    local bx,by=math.floor(x*sx),math.floor(y*sy)
    local bw,bh=math.floor((x+230)*sx)-bx,math.floor((y+137)*sy)-by
    cache.festive_mini=cache.festive_mini or {}
    local entry=cache.festive_mini[id]
    if not entry and not cache.festive_mini_failed and Blitbuffer.new and Blitbuffer.TYPE_BB8 then
        local created
        local ok=pcall(function()
            created=Blitbuffer.new(bw,bh,Blitbuffer.TYPE_BB8)
            created:fill(Blitbuffer.COLOR_WHITE)
            local palette=festivePalette()
            festiveSpans(packed,function(rx,ry,rw,shade)
                local x0,y0=math.floor((x+rx)*sx)-bx,math.floor((y+ry)*sy)-by
                local x1,y1=math.floor((x+rx+rw)*sx)-bx,math.floor((y+ry+1)*sy)-by
                if x1>x0 and y1>y0 then created:paintRect(x0,y0,x1-x0,y1-y0,palette[shade]) end
            end)
        end)
        if ok and created then entry=created;cache.festive_mini[id]=entry
        else if created then created:free() end;cache.festive_mini_failed=true end
    end
    if entry then bb:blitFrom(entry,ox+bx,oy+by,0,0,bw,bh)
    else
        local palette=festivePalette()
        festiveSpans(packed,function(rx,ry,rw,shade)rect(x+rx,y+ry,rw,1,palette[shade]) end)
    end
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
    -- Sample once on demand within this paint, including nil/unknown.
    -- Never retain the observation across paints or use it for commands.
    local sampled,online=false,nil
    local function connected()
        if not sampled then online=self:_wifiConnected();sampled=true end
        return online
    end
    local stale
    if not self.settings_open and (self.page==1 or self.page==3 or self.page==4) then
        stale=self:_weatherPresentationStale(os.time(),connected())
    end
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
            local status=wifi==nil and "Indisponível" or wifi and (connected()==false and "Sem conexão" or "Conectado") or (self.preview.wifi and (self.wifi_waits or 0)>0 and "Conectando..." or "Desativado")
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
            or "Bateria: "..battery().." · Wi-Fi "..(connected()==true and "conectado" or "offline")
        label(status,34,710,391,36,18,false,"left")
        icon("ksd_chevron",490,715,30,false,0)
        outline(600,701,262,45,12,2,soft)
        label("Buscar atualizações",606,701,250,45,21,true)
        label("V1.10.29",870,710,121,36,19,false,"right")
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
                elseif state and connected()==false then status="Sem conexão"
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
            or "Bateria: "..battery().." · Wi-Fi "..(connected()==true and "conectado" or "offline")
        text(status,34,710,391,36,18,false,"left")
        text("⌃",470,708,84,44,25,true)
        if editorial then line(600,749,262) else frame(600,711,262,39,14) end
        text("Buscar atualizações",606,711,250,39,21,true)
        text("V1.10.29",870,710,121,36,19,false,"right")
        return
    end
    if self.page==1 then
        if theme.id=="editorial" then
            icon("wifi",817,20,30);rect(860,15,1,36,edge)
            local charge=battery();local percent=tonumber(charge:match("^(%d+)%%$"))
            frame(874,24,35,20,3);rect(910,30,3,8)
            if percent then rect(878,28,27*math.max(0,math.min(100,percent))/100,12) end
            text(charge,920,12,71,43,24,false,"right")
            if connected()~=true then rect(814,34,37,2) end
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
        if not self.preview.wifi or connected()==false or self.weather_refresh_error=="Sem conexão Wi-Fi" then status="Sem Wi-Fi"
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
    if self.return_suspended or self.birthday_dialog or self.wol_dialog or self.magic_wizard or self.magic_controls then return true end
    if self.preview and self.preview.brightness_auto then self:_brightnessActivity() end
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
    if not self.panel_open then return end
    if self.return_suspended or self.birthday_dialog or self.wol_dialog or self.magic_wizard or self.magic_controls then return true end
    if self.preview and self.preview.brightness_auto then self:_brightnessActivity() end
    return self:onTapClose()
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
    local lines={"Kindle Smart Display V1.10.29","Consulta local · nenhum envio pela rede","","Tema: "..self:_themeSpec().name}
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
    if self.return_suspended or self.birthday_dialog or self.wol_dialog
        or (self.magic_wizard and not self.magic_controls) then return true end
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
