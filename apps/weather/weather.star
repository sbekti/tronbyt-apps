"""
Applet: Weather
Summary: Weather now and next hours
Description: Current conditions, today's high and low, when rain starts, and the next 12 hours, from Open-Meteo.
Author: sbekti
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("images/clear.png", CLEAR = "file")
load("images/clouds.png", CLOUDS = "file")
load("images/drizzle.png", DRIZZLE = "file")
load("images/fog.png", FOG = "file")
load("images/hail.png", HAIL = "file")
load("images/moon.png", MOON = "file")
load("images/moonish.png", MOONISH = "file")
load("images/partly_sun.png", PARTLY_SUN = "file")
load("images/rain.png", RAIN = "file")
load("images/sleet.png", SLEET = "file")
load("images/snow.png", SNOW = "file")
load("images/thunderstorm.png", THUNDERSTORM = "file")
load("math.star", "math")
load("render.star", "render")
load("schema.star", "schema")
load("time.star", "time")

DEFAULT_LOCATION = json.encode({
    "lat": "40.6781784",
    "lng": "-73.9441579",
    "description": "Brooklyn, NY, USA",
    "locality": "Brooklyn",
    "timezone": "America/New_York",
})

FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
CACHE_SECONDS = 600

# 16 hours: the rain line looks 12 hours ahead, and the last 4-hour column
# of the next-hours view starts 12 hours from now.
FORECAST_HOURS = 16
RAIN_LOOKAHEAD_HOURS = 12
COLUMN_STEP_HOURS = 4

# An hour counts as wet at this precipitation probability (percent).
WET_CHANCE = 40

SNOW_CODES = [71, 73, 75, 77, 85, 86]

# WMO weather code -> (day icon, night icon), per Open-Meteo's code table.
ICONS = {
    0: (CLEAR, MOON),
    1: (PARTLY_SUN, MOONISH),
    2: (PARTLY_SUN, MOONISH),
    3: (CLOUDS, CLOUDS),
    45: (FOG, FOG),
    48: (FOG, FOG),
    51: (DRIZZLE, DRIZZLE),
    53: (DRIZZLE, DRIZZLE),
    55: (DRIZZLE, DRIZZLE),
    56: (SLEET, SLEET),
    57: (SLEET, SLEET),
    61: (RAIN, RAIN),
    63: (RAIN, RAIN),
    65: (RAIN, RAIN),
    66: (SLEET, SLEET),
    67: (SLEET, SLEET),
    71: (SNOW, SNOW),
    73: (SNOW, SNOW),
    75: (SNOW, SNOW),
    77: (SNOW, SNOW),
    80: (RAIN, RAIN),
    81: (RAIN, RAIN),
    82: (RAIN, RAIN),
    85: (SNOW, SNOW),
    86: (SNOW, SNOW),
    95: (THUNDERSTORM, THUNDERSTORM),
    96: (HAIL, HAIL),
    99: (HAIL, HAIL),
}

WHITE = "#ffffff"
GRAY = "#8a8a8a"
WARM = "#ffa64d"
COOL = "#6cb6ff"
WET = "#3d8bff"
TRACK = "#1a1a1a"

SMALL_FONT = "tom-thumb"
SMALL_CHAR_WIDTH = 4

# Characters of SMALL_FONT that fit across the screen inside the 1px side padding.
SMALL_LINE_CHARS = (64 - 2) // SMALL_CHAR_WIDTH

def main(config):
    location = json.decode(config.get("location", DEFAULT_LOCATION))
    use_24h = config.bool("24h", False)
    data = fetch_forecast(location, config.get("units", "C"))
    if data == None:
        return []

    if config.get("view", "now") == "next12h":
        return render.Root(child = next_hours_view(data, use_24h))

    now = time.now().in_location(data["timezone"])
    return render.Root(
        delay = 500,
        child = render.Animation(children = [
            now_view(data, now, use_24h, True),
            now_view(data, now, use_24h, False),
        ]),
    )

def fetch_forecast(location, units):
    resp = http.get(
        FORECAST_URL,
        params = {
            "latitude": str(location["lat"]),
            "longitude": str(location["lng"]),
            "timezone": location.get("timezone") or "auto",
            "current": "temperature_2m,apparent_temperature,weather_code,is_day,precipitation",
            "hourly": "temperature_2m,precipitation_probability,weather_code",
            "daily": "temperature_2m_max,temperature_2m_min",
            "forecast_hours": str(FORECAST_HOURS),
            "forecast_days": "1",
            "temperature_unit": "fahrenheit" if units == "F" else "celsius",
        },
        ttl_seconds = CACHE_SECONDS,
    )
    if resp.status_code != 200:
        print("Open-Meteo returned %d" % resp.status_code)
        return None
    return resp.json()

def now_view(data, now, use_24h, show_colon):
    current = data["current"]
    daily = data["daily"]
    day, night = ICONS.get(int(current["weather_code"]), (CLOUDS, CLOUDS))
    icon = day if current["is_day"] else night

    clock = now.format("15:04" if use_24h else "3:04")
    if not show_colon:
        clock = clock.replace(":", " ")

    high = "H" + whole(daily["temperature_2m_max"][0])
    low = " L" + whole(daily["temperature_2m_min"][0])
    feels = "FEELS " + degrees(current["apparent_temperature"])
    if len(list((feels + high + low).codepoints())) > SMALL_LINE_CHARS:
        feels = "FL " + degrees(current["apparent_temperature"])

    rain_text, is_wet = rain_outlook(data, use_24h)

    return render.Padding(
        pad = (1, 1, 1, 0),
        child = render.Column(
            expanded = True,
            main_align = "space_between",
            children = [
                render.Row(
                    expanded = True,
                    main_align = "space_between",
                    cross_align = "center",
                    children = [
                        render.Text(clock, font = "tb-8", color = WHITE),
                        render.Row(
                            cross_align = "center",
                            children = [
                                render.Image(src = icon.readall(), width = 13, height = 13),
                                render.Text(degrees(current["temperature_2m"]), font = "6x13", color = WHITE),
                            ],
                        ),
                    ],
                ),
                render.Row(
                    expanded = True,
                    main_align = "space_between",
                    children = [
                        render.Text(feels, font = SMALL_FONT, color = GRAY),
                        render.Row(children = [
                            render.Text(high, font = SMALL_FONT, color = WARM),
                            render.Text(low, font = SMALL_FONT, color = COOL),
                        ]),
                    ],
                ),
                render.Text(rain_text, font = SMALL_FONT, color = WET if is_wet else GRAY),
            ],
        ),
    )

def rain_outlook(data, use_24h):
    """Returns (text, is_wet) answering "do I need an umbrella in the next 12 hours?"."""
    hourly = data["hourly"]
    times = hourly["time"][:RAIN_LOOKAHEAD_HOURS + 1]
    chances = hourly["precipitation_probability"]
    codes = hourly["weather_code"]

    if data["current"]["precipitation"] > 0:
        kind = precipitation_kind(data["current"]["weather_code"])
        for i in range(1, len(times)):
            if chances[i] < WET_CHANCE:
                return ("%s TIL %s" % (kind, hour_label(times[i], use_24h)), True)
        return ("%s NEXT %dH" % (kind, RAIN_LOOKAHEAD_HOURS), True)

    for i in range(len(times)):
        if chances[i] >= WET_CHANCE:
            label = "NOW" if i == 0 else hour_label(times[i], use_24h)
            return ("%s %s %d%%" % (precipitation_kind(codes[i]), label, chances[i]), True)
    return ("DRY NEXT %dH" % RAIN_LOOKAHEAD_HOURS, False)

def next_hours_view(data, use_24h):
    hourly = data["hourly"]
    columns = []
    for start in range(0, len(hourly["time"]), COLUMN_STEP_HOURS):
        chance = max(hourly["precipitation_probability"][start:start + COLUMN_STEP_HOURS])
        label = "NOW" if start == 0 else short_hour_label(hourly["time"][start], use_24h)
        columns.append(hour_column(hourly["temperature_2m"][start], chance, label))

    return render.Padding(
        pad = (0, 1, 0, 0),
        child = render.Row(expanded = True, main_align = "space_evenly", children = columns),
    )

def hour_column(temperature, chance, label):
    bar_height = 12
    filled = int(math.round(bar_height * chance / 100))
    bar = [render.Box(width = 6, height = bar_height, color = TRACK)]
    if filled > 0:
        bar.append(render.Padding(
            pad = (0, bar_height - filled, 0, 0),
            child = render.Box(width = 6, height = filled, color = WET),
        ))
    return render.Column(
        cross_align = "center",
        children = [
            render.Text(whole(temperature), font = SMALL_FONT, color = WHITE),
            render.Box(width = 1, height = 2),
            render.Stack(children = bar),
            render.Box(width = 1, height = 2),
            render.Text(label, font = SMALL_FONT, color = GRAY),
        ],
    )

def precipitation_kind(code):
    return "SNOW" if int(code) in SNOW_CODES else "RAIN"

def hour_of(iso_local):
    # Open-Meteo returns local times like "2026-12-12T15:00".
    return int(iso_local[11:13])

def hour_label(iso_local, use_24h):
    if use_24h:
        return iso_local[11:16]
    hour = hour_of(iso_local)
    return "%d%s" % (hour % 12 or 12, "AM" if hour < 12 else "PM")

def short_hour_label(iso_local, use_24h):
    if use_24h:
        return iso_local[11:13]
    hour = hour_of(iso_local)
    return "%d%s" % (hour % 12 or 12, "A" if hour < 12 else "P")

def whole(value):
    return str(int(math.round(value)))

def degrees(value):
    return whole(value) + "°"

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Location to show the weather for.",
                icon = "locationDot",
            ),
            schema.Dropdown(
                id = "view",
                name = "View",
                desc = "What this screen shows.",
                icon = "eye",
                default = "now",
                options = [
                    schema.Option(display = "Now and today", value = "now"),
                    schema.Option(display = "Next 12 hours", value = "next12h"),
                ],
            ),
            schema.Dropdown(
                id = "units",
                name = "Units",
                desc = "Temperature units.",
                icon = "temperatureHalf",
                default = "C",
                options = [
                    schema.Option(display = "Celsius", value = "C"),
                    schema.Option(display = "Fahrenheit", value = "F"),
                ],
            ),
            schema.Toggle(
                id = "24h",
                name = "24-hour clock",
                desc = "Show times in 24-hour format.",
                icon = "clock",
                default = False,
            ),
        ],
    )
