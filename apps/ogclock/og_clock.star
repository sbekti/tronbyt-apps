"""
Applet: OG Clock (Open-Meteo)
Summary: Time and current weather
Description: OG Clock by g3rmanaviator with current temperature, humidity and conditions from Open-Meteo. No API key required.
Author: g3rmanaviator, sbekti
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("images/cloudy.png", CLOUDY_ASSET = "file")
load("images/foggy.png", FOGGY_ASSET = "file")
load("images/moony.png", MOONY_ASSET = "file")
load("images/moonyish.png", MOONYISH_ASSET = "file")
load("images/rainy.png", RAINY_ASSET = "file")
load("images/sleety2.png", SLEETY2_ASSET = "file")
load("images/snowy2.png", SNOWY2_ASSET = "file")
load("images/sunny.png", SUNNY_ASSET = "file")
load("images/sunnyish.png", SUNNYISH_ASSET = "file")
load("images/thundery.png", THUNDERY_ASSET = "file")
load("math.star", "math")
load("render.star", "render")
load("schema.star", "schema")
load("time.star", "time")

DEFAULT_LOCATION = """
{
	"lat": "40.6781784",
	"lng": "-73.9441579",
	"description": "Brooklyn, NY, USA",
	"locality": "Brooklyn",
	"place_id": "ChIJCSF8lBZEwokRhngABHRcdoI",
	"timezone": "America/New_York"
}
"""

FORECAST_URL = "https://api.open-meteo.com/v1/forecast"

TEMP_COLOR_DEFAULT = "#FFFFFF"
TIME_NIGHT_COLOR = "#333333"

WEATHER_ICONS = {
    "cloudy.png": CLOUDY_ASSET.readall(),
    "foggy.png": FOGGY_ASSET.readall(),
    "moony.png": MOONY_ASSET.readall(),
    "moonyish.png": MOONYISH_ASSET.readall(),
    "rainy.png": RAINY_ASSET.readall(),
    "sleety2.png": SLEETY2_ASSET.readall(),
    "snowy2.png": SNOWY2_ASSET.readall(),
    "sunny.png": SUNNY_ASSET.readall(),
    "sunnyish.png": SUNNYISH_ASSET.readall(),
    "thundery.png": THUNDERY_ASSET.readall(),
}

def icon_for(code, is_day):
    """Map a WMO weather code (https://open-meteo.com/en/docs) to an icon file."""
    if code == 0:
        return "sunny.png" if is_day else "moony.png"
    if code <= 2:
        return "sunnyish.png" if is_day else "moonyish.png"
    if code == 3:
        return "cloudy.png"
    if code in (45, 48):
        return "foggy.png"
    if code in (56, 57, 66, 67):
        return "sleety2.png"
    if code in (71, 73, 75, 77, 85, 86):
        return "snowy2.png"
    if code >= 95:
        return "thundery.png"
    return "rainy.png"  # drizzle, rain and rain showers

def get_current_conditions(latitude, longitude, display_metric):
    res = http.get(
        FORECAST_URL,
        params = {
            "latitude": str(latitude),
            "longitude": str(longitude),
            "current": "temperature_2m,relative_humidity_2m,weather_code,is_day",
            "temperature_unit": "celsius" if display_metric else "fahrenheit",
        },
        ttl_seconds = 300,
    )
    if res.status_code != 200:
        fail("Open-Meteo request failed with status %d" % res.status_code)
    current = res.json()["current"]
    return {
        "temp": int(math.round(current["temperature_2m"])),
        "humidity": int(math.round(current["relative_humidity_2m"])),
        "icon_ref": icon_for(int(current["weather_code"]), current["is_day"] == 1),
    }

def nightScreen(now, config):
    # Use OG Clock’s settings
    use_24_hour = config.bool("24hour_format", False)
    time_color = TIME_NIGHT_COLOR  # dim color at night

    # Blinking colon: reuse your exact OG logic
    if config.bool("blink", True):
        blink_vec = [render.Text(":", font = "6x13", color = time_color)] * 5
        blink_vec.extend([render.Text(":", font = "6x13", color = "#000")] * 5)
        blink_text = render.Animation(blink_vec)
    else:
        blink_text = render.Text(":", font = "6x13", color = time_color)

    # Hours / minutes: reuse your existing formatting
    if use_24_hour:
        hour_text = now.format("15")
        minute_text = now.format("04")
    else:
        if now.hour == 0:
            hour_text = "12"
        elif now.hour > 12:
            hour_text = str(now.hour - 12)
        else:
            hour_text = str(now.hour)
        minute_text = now.format("04 PM")

    return render.Root(
        delay = 500,
        max_age = 120,
        child = render.Padding(
            pad = (0, 8, 0, 0),
            child = render.Column(
                expanded = True,
                cross_align = "center",
                children = [
                    render.Box(width = 64, height = 1),
                    render.Row(
                        children = [
                            render.Text(content = hour_text, font = "6x13", color = time_color),
                            blink_text,
                            render.Text(content = minute_text, font = "6x13", color = time_color),
                        ],
                    ),
                ],
            ),
        ),
    )

def main(config):
    # Get location info from config or use default
    location_info = json.decode(config.get("location", DEFAULT_LOCATION))
    timezone = location_info["timezone"]
    latitude = float(location_info["lat"])
    longitude = float(location_info["lng"])

    # Add this right after getting the current time
    now = time.now().in_location(timezone)

    # Night mode check
    nightModeStr = config.get("nightModeStart")
    if nightModeStr == None:
        nightModeStartHr = 23
        nightModeStartMin = 0
    else:
        nightModeStartHr = int(nightModeStr[0:2])
        if nightModeStartHr >= 24:
            nightModeStartHr = 0
        nightModeStartMin = int(nightModeStr[2:4])

    dayModeStr = config.get("nightModeEnd")
    if dayModeStr == None:
        dayModeEndHr = 7
        dayModeEndMin = 0
    else:
        dayModeEndHr = int(dayModeStr[0:2])
        dayModeEndMin = int(dayModeStr[2:4])

    # Update variable names to match:
    start_total = nightModeStartHr * 60 + nightModeStartMin
    end_total = dayModeEndHr * 60 + dayModeEndMin

    night_mode_enabled = config.bool("night_mode", False)
    if night_mode_enabled:
        current_hour = now.hour
        current_minute = now.minute
        current_total = current_hour * 60 + current_minute

        # Check if night mode crosses midnight
        if start_total > end_total:
            # Crosses midnight (e.g., 23:00 to 07:00)
            in_night_mode = current_total >= start_total or current_total < end_total
        else:
            # Same day (e.g., 01:00 to 05:00)
            in_night_mode = current_total >= start_total and current_total < end_total

        if in_night_mode:
            return nightScreen(now, config)

    # Get display settings from OG Clock
    use_24_hour = config.bool("24hour_format", False)
    time_color = config.get("time_color", "fff")

    # Get blinking separator setting (matching custom clock implementation)
    if config.bool("blink", True):
        blink_vec = [render.Text(":", font = "6x13", color = time_color)] * 5
        blink_vec.extend([render.Text(":", font = "6x13", color = "#000")] * 5)
        blink_text = render.Animation(blink_vec)
    else:
        blink_text = render.Text(":", font = "6x13", color = time_color)

    # Weather settings
    display_metric = config.get("systemOfMeasurement", "Imperial").lower() == "metric"
    temp_color = config.get("tempColor", TEMP_COLOR_DEFAULT)

    # Format time components for proper blinking colon display
    if use_24_hour:
        hour_text = now.format("15")
        minute_text = now.format("04")
    else:
        if now.hour == 0:
            hour_text = "12"
        elif now.hour > 12:
            hour_text = str(now.hour - 12)
        else:
            hour_text = str(now.hour)
        minute_text = now.format("04 PM")

    result_current_conditions = get_current_conditions(latitude, longitude, display_metric)
    weather_image = render.Image(width = 16, height = 16, src = WEATHER_ICONS[result_current_conditions["icon_ref"]])

    # Temperature and humidity display
    show_unit = config.bool("show_temp_unit", True)
    temp_unit = ("C" if display_metric else "F") if show_unit else ""
    temp_text = render.Text(
        content = str(result_current_conditions.get("temp", "?")) + "°" + temp_unit,
        font = "5x8",
        color = temp_color,
    )

    humidity_text = render.Text(
        content = str(result_current_conditions.get("humidity", "?")) + "%",
        font = "5x8",
        color = "#848fEE",
    )

    # Layout - keeping OG Clock structure but adding weather
    return render.Root(
        delay = 500,
        max_age = 60,
        child = render.Box(
            render.Column(
                expanded = True,
                main_align = "space_evenly",
                cross_align = "center",
                children = [
                    # Render Time - using the exact custom clock blinking implementation
                    render.Row(
                        children = [
                            render.Text(
                                content = hour_text,
                                font = "6x13",
                                color = time_color,
                            ),
                            # Blinking colon separator (exactly like custom clock)
                            blink_text,
                            render.Text(
                                content = minute_text,
                                font = "6x13",
                                color = time_color,
                            ),
                        ],
                    ),
                    # Weather section
                    render.Row(
                        cross_align = "center",
                        children = [
                            # Render Weather Icon
                            weather_image,
                            # Add spacing
                            render.Box(width = 4, height = 1),
                            render.Column(
                                children = [
                                    # Render Temperature
                                    temp_text,
                                    # Render Humidity
                                    humidity_text,
                                ],
                            ),
                        ],
                    ),
                    # Keeps the original three-row spacing.
                    render.Box(width = 1, height = 1),
                ],
            ),
        ),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Location for which to display time and weather.",
                icon = "locationArrow",
            ),
            schema.Toggle(
                id = "24hour_format",
                name = "24 hour clock",
                desc = "Enable for 24-hour time format.",
                icon = "clock",
                default = False,
            ),
            schema.Color(
                id = "time_color",
                name = "Time color",
                desc = "Change the color of the time.",
                icon = "brush",
                default = "fff",
            ),
            schema.Dropdown(
                id = "systemOfMeasurement",
                name = "System of measurement",
                desc = "Choose which system to display measurements",
                icon = "ruler",
                default = "Imperial",
                options = [
                    schema.Option(
                        display = "Imperial",
                        value = "Imperial",
                    ),
                    schema.Option(
                        display = "Metric",
                        value = "Metric",
                    ),
                ],
            ),
            schema.Color(
                id = "tempColor",
                name = "Temperature color",
                desc = "Color for temperature display",
                icon = "brush",
                default = TEMP_COLOR_DEFAULT,
            ),
            schema.Toggle(
                id = "show_temp_unit",
                name = "Show temperature unit",
                desc = "Display C or F after temperature",
                icon = "thermometer",
                default = True,
            ),
            schema.Toggle(
                id = "blink",
                name = "Blinking separator",
                desc = "Blink the colon between hours and minutes.",
                icon = "gear",
                default = True,
            ),
            schema.Toggle(
                id = "night_mode",
                name = "Night Mode",
                desc = "Enable night mode - Dim the display and show only the clock",
                icon = "gear",
                default = False,
            ),
            schema.Text(
                id = "nightModeStart",
                name = "Night Mode Start",
                icon = "clock",
                desc = "Use 24-hour format (HHmm), e.g. 2300",
                default = "2300",
            ),
            schema.Text(
                id = "nightModeEnd",
                name = "Night Mode End",
                icon = "clock",
                desc = "Use 24-hour format (HHmm), e.g. 0730",
                default = "0700",
            ),
        ],
    )
