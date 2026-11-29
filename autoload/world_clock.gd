extends Node
## Game time, calendar, prayer times and sun position for Amman.
##
## Prayer times are computed astronomically each day (same family of formulas as
## PrayTimes.org). Angles/timezone live in data/world/prayer_config.json —
## verify them against the Ministry of Awqaf timetable before shipping.

signal minute_tick(minute_of_day: float)
signal hour_changed(hour: int)
signal day_changed(day_index: int)
signal prayer_called(prayer: String)

const PRAYERS := ["fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha"]
const WEEKDAYS := ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

## Game minutes that pass per real second.
var time_scale := 1.0
var paused := false
## Temporary pace for a scene (e.g. the drive holds golden hour). Not saved;
## < 0 means use time_scale.
var scene_scale := -1.0

## Minutes since 00:00 of the start date.
var total_minutes := 0.0
var start_unix := 0
var config: Dictionary = {}

var _last_hour := -1
var _last_day := -1
var _last_minute := -1
var _prayer_cache: Dictionary = {}
var _called_today: Dictionary = {}


func _ready() -> void:
	var cfg: Variant = DataUtil.load_json("res://data/world/prayer_config.json")
	config = cfg if cfg is Dictionary else {}
	reset()


func reset() -> void:
	scene_scale = -1.0
	var start: Dictionary = config.get("start_date", {"year": 2026, "month": 6, "day": 11})
	start_unix = Time.get_unix_time_from_datetime_dict({
		"year": int(start.year), "month": int(start.month), "day": int(start.day),
		"hour": 0, "minute": 0, "second": 0})
	total_minutes = DataUtil.parse_clock(str(config.get("start_time", "17:20")))
	_prayer_cache.clear()
	_called_today.clear()
	_last_hour = hour()
	_last_day = day_index()


func _process(delta: float) -> void:
	if paused:
		return
	advance(delta * (scene_scale if scene_scale >= 0.0 else time_scale))


## Advances the clock by game minutes, firing hour/day/prayer signals.
func advance(minutes: float) -> void:
	total_minutes += minutes
	var m := int(total_minutes)
	if m != _last_minute:
		_last_minute = m
		minute_tick.emit(minute_of_day())
		_check_prayers()
	var h := hour()
	if h != _last_hour:
		_last_hour = h
		hour_changed.emit(h)
		EventBus.state_changed.emit("hour")
	var d := day_index()
	if d != _last_day:
		_last_day = d
		_called_today.clear()
		day_changed.emit(d)
		EventBus.state_changed.emit("day")


## Jumps to a clock time (today if later, else tomorrow unless allow_back).
func set_time_of_day(clock: String, allow_back := true) -> void:
	var target := float(DataUtil.parse_clock(clock))
	var base := day_index() * 1440.0
	var t := base + target
	if t < total_minutes and not allow_back:
		t += 1440.0
	total_minutes = t
	_last_hour = hour()
	EventBus.state_changed.emit("time_set")


func day_index() -> int:
	return int(floor(total_minutes / 1440.0))


func minute_of_day() -> float:
	return fposmod(total_minutes, 1440.0)


func hour() -> int:
	return int(minute_of_day() / 60.0)


func clock_string() -> String:
	return DataUtil.format_clock(minute_of_day())


func date_dict() -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(start_unix + day_index() * 86400)


func weekday_name() -> String:
	return WEEKDAYS[int(date_dict().weekday)]


func is_night() -> bool:
	var t := prayer_times()
	var m := minute_of_day()
	return m < t.sunrise or m > t.maghrib + 20.0


# --- prayer times ------------------------------------------------------------------

func prayer_times(day := -1) -> Dictionary:
	if day < 0:
		day = day_index()
	if _prayer_cache.has(day):
		return _prayer_cache[day]
	var d := Time.get_datetime_dict_from_unix_time(start_unix + day * 86400)
	var t := compute_prayer_times(int(d.year), int(d.month), int(d.day),
		float(config.get("latitude", 31.95)), float(config.get("longitude", 35.91)),
		float(config.get("timezone", 3.0)), float(config.get("fajr_angle", 18.0)),
		float(config.get("isha_angle", 18.0)), float(config.get("asr_factor", 1.0)))
	_prayer_cache[day] = t
	return t


## Name of the prayer whose congregation window we're in ("" if none).
## Window = from the call to prayer for `prayer_window_minutes` minutes.
func current_prayer_window() -> String:
	var t := prayer_times()
	var m := minute_of_day()
	var window := float(config.get("prayer_window_minutes", 20))
	for p in ["fajr", "dhuhr", "asr", "maghrib", "isha"]:
		var start: float = t[p]
		var w := window
		if p == "dhuhr" and weekday_name() == "fri":
			w = float(config.get("jumuah_window_minutes", 75))
			start -= 20.0
		if m >= start and m < start + w:
			return "jumuah" if (p == "dhuhr" and weekday_name() == "fri") else p
	return ""


func _check_prayers() -> void:
	var t := prayer_times()
	var m := minute_of_day()
	for p in ["fajr", "dhuhr", "asr", "maghrib", "isha"]:
		if not _called_today.has(p) and m >= t[p] and m < t[p] + 5.0:
			_called_today[p] = true
			prayer_called.emit(p)
			EventBus.state_changed.emit("prayer:" + p)


static func _julian_date(y: int, mo: int, d: int) -> float:
	if mo <= 2:
		y -= 1
		mo += 12
	var a := floori(y / 100.0)
	var b := 2 - a + floori(a / 4.0)
	return floor(365.25 * (y + 4716)) + floor(30.6001 * (mo + 1)) + d + b - 1524.5


## Returns {declination (deg), equation_of_time (hours)} for a Julian date.
static func _sun_position(jd: float) -> Dictionary:
	var dd := jd - 2451545.0
	var g := fposmod(357.529 + 0.98560028 * dd, 360.0)
	var q := fposmod(280.459 + 0.98564736 * dd, 360.0)
	var l := fposmod(q + 1.915 * sin(deg_to_rad(g)) + 0.020 * sin(deg_to_rad(2.0 * g)), 360.0)
	var e := 23.439 - 0.00000036 * dd
	var ra := rad_to_deg(atan2(cos(deg_to_rad(e)) * sin(deg_to_rad(l)), cos(deg_to_rad(l)))) / 15.0
	ra = fposmod(ra, 24.0)
	var decl := rad_to_deg(asin(sin(deg_to_rad(e)) * sin(deg_to_rad(l))))
	var eqt := q / 15.0 - ra
	eqt = fposmod(eqt + 12.0, 24.0) - 12.0
	return {"decl": decl, "eqt": eqt}


## Minutes-of-day for each prayer (local time).
static func compute_prayer_times(y: int, mo: int, d: int, lat: float, lon: float, tz: float,
		fajr_angle: float, isha_angle: float, asr_factor: float) -> Dictionary:
	var jd := _julian_date(y, mo, d) - lon / (15.0 * 24.0)
	var sp := _sun_position(jd + 0.5)
	var decl: float = sp.decl
	var dhuhr: float = 12.0 + tz - lon / 15.0 - sp.eqt
	var latr := deg_to_rad(lat)
	var declr := deg_to_rad(decl)

	var hour_angle := func(angle: float) -> float:
		var c := (-sin(deg_to_rad(angle)) - sin(declr) * sin(latr)) / (cos(declr) * cos(latr))
		return rad_to_deg(acos(clampf(c, -1.0, 1.0))) / 15.0

	var asr_angle := -rad_to_deg(atan(1.0 / (asr_factor + tan(absf(latr - declr)))))
	var t := {
		"fajr": dhuhr - hour_angle.call(fajr_angle),
		"sunrise": dhuhr - hour_angle.call(0.833),
		"dhuhr": dhuhr + 2.0 / 60.0,
		"asr": dhuhr + hour_angle.call(asr_angle),
		"maghrib": dhuhr + hour_angle.call(0.833),
		"isha": dhuhr + hour_angle.call(isha_angle),
	}
	for k in t:
		t[k] = t[k] * 60.0
	return t


# --- sun ----------------------------------------------------------------------------

## Unit vector pointing from the ground toward the sun (x = east, -z = north).
func sun_direction() -> Vector3:
	var d := date_dict()
	return compute_sun_direction(int(d.year), int(d.month), int(d.day), minute_of_day(),
		float(config.get("latitude", 31.95)), float(config.get("longitude", 35.91)),
		float(config.get("timezone", 3.0)))


static func compute_sun_direction(y: int, mo: int, d: int, minute: float, lat: float, lon: float, tz: float) -> Vector3:
	var sp := _sun_position(_julian_date(y, mo, d) + 0.5)
	var solar_time := minute / 60.0 - tz + lon / 15.0 + float(sp.eqt)
	var h := deg_to_rad((solar_time - 12.0) * 15.0)
	var latr := deg_to_rad(lat)
	var declr := deg_to_rad(float(sp.decl))
	var alt := asin(sin(latr) * sin(declr) + cos(latr) * cos(declr) * cos(h))
	var az := atan2(-sin(h), tan(declr) * cos(latr) - sin(latr) * cos(h))
	return Vector3(cos(alt) * sin(az), sin(alt), -cos(alt) * cos(az)).normalized()


# --- persistence --------------------------------------------------------------------

func serialize() -> Dictionary:
	return {"total_minutes": total_minutes, "time_scale": time_scale}


func deserialize(data: Dictionary) -> void:
	total_minutes = float(data.get("total_minutes", total_minutes))
	time_scale = float(data.get("time_scale", time_scale))
	_last_hour = hour()
	_last_day = day_index()
	_called_today.clear()
