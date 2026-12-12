"""
Applet: Daily Forecast (Open-Meteo)
Summary: Three day forecast
Description: NWS Daily Forecast by Glen Robertson with data from Open-Meteo. Shows weather icon, day of week, low / high temperature, and dominant wind direction.
Author: Glen Robertson, sbekti
"""

load("assets.star", "WEATHER_ICONS", "WIND_ICONS")
load("encoding/json.star", "json")
load("http.star", "http")
load("humanize.star", "humanize")
load("math.star", "math")
load("render.star", "render")
load("schema.star", "schema")
load("time.star", "time")

FORECAST_URL = "https://api.open-meteo.com/v1/forecast"

DEFAULT_LOCATION = json.encode({
    "lat": "40.6781784",
    "lng": "-73.9441579",
    "description": "Brooklyn, NY, USA",
    "locality": "Brooklyn",
    "timezone": "America/New_York",
})

DAY_LABELS = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
WIND_POINTS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

# After this hour today's daytime is over, so the forecast starts tomorrow.
EVENING_HOUR = 18

def pick_icon(code):
    """Map a WMO weather code (https://open-meteo.com/en/docs) to a daytime icon."""
    if code == 0:
        return WEATHER_ICONS["sunny"]
    if code <= 2:
        return WEATHER_ICONS["sunnyish"]
    if code == 3:
        return WEATHER_ICONS["cloudy"]
    if code in (45, 48):
        return WEATHER_ICONS["foggy"]
    if code in (56, 57, 66, 67):
        return WEATHER_ICONS["sleety2"]
    if code in (71, 73, 75, 77, 85, 86):
        return WEATHER_ICONS["snowy2"]
    if code >= 95:
        return WEATHER_ICONS["thundery"]
    return WEATHER_ICONS["rainy"]  # drizzle, rain and rain showers

def daytime_code(date, hourly):
    """Summarise a day's daylight hours, as Apple Weather does.

    Open-Meteo's daily weather_code is the most severe code over all 24 hours, so a
    cloudy night turns a sunny day overcast. Precipitation during daylight wins;
    otherwise the most common sky condition does, the sunnier one on a tie.
    """
    codes = [
        int(code)
        for t, code, is_day in zip(hourly["time"], hourly["weather_code"], hourly["is_day"])
        if t.startswith(date) and is_day == 1
    ]
    wet = [code for code in codes if code >= 51]
    if wet:
        return max(wet)
    counts = {}
    for code in codes:
        counts[code] = counts.get(code, 0) + 1
    return sorted(counts.keys(), key = lambda code: (-counts[code], code))[0]

def wind_point(degrees):
    return WIND_POINTS[int(math.round(degrees / 45.0)) % 8]

def render_forecast_column(fc):
    children = []

    icon = fc["icon"]
    if icon:
        children.append(render.Image(width = 13, height = 13, src = icon))
    else:
        children.append(render.Box(width = 13, height = 13))

    children.append(render.Text(fc["dow"], font = "CG-pixel-3x5-mono", color = "#ffffff"))
    children.append(render.Box(width = 1, height = 1))

    # low on the left (blue), high on the right (red)
    low_text = str(fc["temp_min"]) if fc["temp_min"] != None else "--"
    high_text = str(fc["temp_max"]) if fc["temp_max"] != None else "--"
    children.append(render.Row(
        children = [
            render.Text(low_text, font = "tom-thumb", color = "#0096FF"),
            render.Box(width = 1, height = 1),
            render.Text(high_text, font = "tom-thumb", color = "#FA8072"),
        ],
        main_align = "center",
    ))

    arrow_src = WIND_ICONS.get(fc["wind_dir"])
    if arrow_src:
        children.append(render.Image(width = 7, height = 7, src = arrow_src))
    else:
        children.append(render.Box(width = 7, height = 7))

    return render.Column(
        children = children,
        main_align = "center",
        cross_align = "center",
    )

def fetch_forecasts(location, display_celsius):
    timezone = location.get("timezone", "America/New_York")
    res = http.get(
        FORECAST_URL,
        params = {
            "latitude": str(location["lat"]),
            "longitude": str(location["lng"]),
            "daily": "temperature_2m_max,temperature_2m_min,wind_direction_10m_dominant",
            "hourly": "weather_code,is_day",
            "temperature_unit": "celsius" if display_celsius else "fahrenheit",
            "timezone": timezone,
            "forecast_days": "4",
        },
        ttl_seconds = 3600,
    )
    if res.status_code != 200:
        fail("Open-Meteo request failed with status %d" % res.status_code)
    daily = res.json()["daily"]
    hourly = res.json()["hourly"]

    first = 1 if time.now().in_location(timezone).hour >= EVENING_HOUR else 0
    forecasts = []
    for i in range(first, first + 3):
        date = time.parse_time(daily["time"][i], format = "2006-01-02", location = timezone)
        forecasts.append({
            "dow": DAY_LABELS[humanize.day_of_week(date)],
            "temp_min": int(math.round(daily["temperature_2m_min"][i])),
            "temp_max": int(math.round(daily["temperature_2m_max"][i])),
            "icon": pick_icon(daytime_code(daily["time"][i], hourly)),
            "wind_dir": wind_point(daily["wind_direction_10m_dominant"][i]),
        })
    return forecasts

def main(config):
    display_celsius = config.get("tempUnits", "F") == "C"
    location = json.decode(config.get("location", DEFAULT_LOCATION))
    columns = [render_forecast_column(fc) for fc in fetch_forecasts(location, display_celsius)]
    divider1 = render.Column(children = [render.Box(width = 1, height = 32, color = "#5A5A5A")])
    divider2 = render.Column(children = [render.Box(width = 1, height = 32, color = "#5A5A5A")])

    return render.Root(
        child = render.Row(
            children = [columns[0], divider1, columns[1], divider2, columns[2]],
            main_align = "space_evenly",
            expanded = True,
        ),
    )

def get_schema():
    temp_units_options = [
        schema.Option(display = "Fahrenheit", value = "F"),
        schema.Option(display = "Celsius", value = "C"),
    ]
    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Location for which to display weather data.",
                icon = "locationDot",
            ),
            schema.Dropdown(
                id = "tempUnits",
                name = "Temperature units",
                desc = "The units for temperature display",
                icon = "gear",
                default = temp_units_options[0].value,
                options = temp_units_options,
            ),
        ],
    )
