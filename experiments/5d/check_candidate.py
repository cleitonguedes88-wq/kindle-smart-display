import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path.cwd()
source = ROOT / "ksd-main.lua"
before = source.read_bytes()
with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp) / "ksd-main.lua"
    path.write_bytes(before)
    for name in ("preferences.patch", "forecast-validation.patch", "preferences-status.patch", "alert-validation.patch"):
        subprocess.run(["patch", "--batch", "--forward", "--fuzz=0", "-p1",
                        "-i", str(ROOT / "experiments/5d" / name)],
                       cwd=tmp, check=True)
    subprocess.run(["luajit", "-b", str(path), str(path.with_suffix(".luac"))], check=True)
    code = path.read_text()
    start = code.index("local function defaultPreferences()")
    end = code.index("-- The panel uses percentages;", start)
    harness = pathlib.Path(tmp) / "test.lua"
    harness.write_text((ROOT / "experiments/5d/preferences_test_prelude.lua").read_text()
                       + code[start:end]
                       + (ROOT / "experiments/5d/test_preferences.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
    parser_start = code.index("function DigitalClock:_parseForecast(")
    parser_end = code.index("-- Draw using", parser_start)
    cache_start = code.index("function DigitalClock:_restoreWeatherCache()")
    cache_end = code.index("function DigitalClock:showClock()", cache_start)
    harness.write_text((ROOT / "experiments/5d/forecast_test_prelude.lua").read_text()
                       + code[parser_start:parser_end] + code[cache_start:cache_end]
                       + (ROOT / "experiments/5d/test_forecast.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
    alert_start = code.index("local function decodeAlertPayload(")
    alert_end = code.index("function DigitalClock:_setupAlerts()", alert_start)
    harness.write_text(code[alert_start:alert_end]
                       + (ROOT / "experiments/5d/test_alerts.lua").read_text())
    subprocess.run(["luajit", str(harness)], check=True)
assert source.read_bytes() == before
