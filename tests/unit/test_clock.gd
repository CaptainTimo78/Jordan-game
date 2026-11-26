extends "res://tests/unit/test_base.gd"


func test_prayer_order_and_noon() -> void:
	var t: Dictionary = WorldClockScript().compute_prayer_times(2026, 6, 11, 31.95, 35.91, 3.0, 18.0, 18.0, 1.0)
	check(t.fajr < t.sunrise and t.sunrise < t.dhuhr and t.dhuhr < t.asr and t.asr < t.maghrib and t.maghrib < t.isha, "prayers in order")
	# Amman, mid-June, UTC+3: dhuhr ~12:3x, maghrib ~19:4x.
	check(t.dhuhr > 12 * 60 + 20 and t.dhuhr < 12 * 60 + 50, "dhuhr ~12:35 (got %s)" % DataUtil.format_clock(t.dhuhr))
	check(t.maghrib > 19 * 60 + 30 and t.maghrib < 20 * 60, "maghrib ~19:45 (got %s)" % DataUtil.format_clock(t.maghrib))
	check(t.fajr > 3 * 60 + 30 and t.fajr < 4 * 60 + 30, "fajr ~04:00 (got %s)" % DataUtil.format_clock(t.fajr))


func test_sun_is_up_at_noon_and_down_at_midnight() -> void:
	var s := WorldClockScript()
	var noon: Vector3 = s.compute_sun_direction(2026, 6, 11, 12 * 60 + 40, 31.95, 35.91, 3.0)
	var night: Vector3 = s.compute_sun_direction(2026, 6, 11, 0, 31.95, 35.91, 3.0)
	check(noon.y > 0.9, "sun high at noon in June (y=%.2f)" % noon.y)
	check(night.y < -0.3, "sun below horizon at midnight")
	var evening: Vector3 = s.compute_sun_direction(2026, 6, 11, 19 * 60, 31.95, 35.91, 3.0)
	check(evening.x < 0.0, "evening sun is in the west")


func test_start_date_is_thursday() -> void:
	var clock := al("WorldClock")
	clock.reset()
	eq(clock.weekday_name(), "thu", "11 June 2026")
	clock.advance(24 * 60)
	eq(clock.weekday_name(), "fri", "next day")
	clock.reset()


func WorldClockScript() -> GDScript:
	return load("res://autoload/world_clock.gd")
