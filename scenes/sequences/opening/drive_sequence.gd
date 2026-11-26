class_name DriveSequence
extends Node
## Airport -> Abdoun ride with Mohammed at golden hour.
##
## The car drives the whole real-length route; the dialogue file
## (data/dialogue/mq01_drive.json) fires "jump_cut_1" / "jump_cut_2" events
## that fade to black, skip the car ahead along the route and advance the
## clock — film-style cuts so the ride is ~4-5 minutes, not 25.
##
## Not a Node3D on purpose: the floating origin only shifts Node3D children of
## the world root; the car and corridor are added there and handle it.

signal finished

var car: Car
var corridor: RouteCorridor
var traffic: Array = []
var route_info: Dictionary = {}
var _cut_busy := false


func run(player: Player, world_root: Node3D) -> void:
	route_info = RouteBuilder.build_opening_route()
	var pts: PackedVector3Array = route_info.points
	print("DriveSequence: %s route, %.1f km" % [route_info.source, _length(pts) / 1000.0])

	car = Car.new()
	car.name = "MohammedsCar"
	car.paint = Color(0.96, 0.96, 0.94)
	car.max_speed_kmh = 88.0
	car.lane_offset = 6.6 if route_info.source == "placeholder" else 1.6
	car.honk_chance_per_min = 3.0
	world_root.add_child(car)
	car.seat_driver("mohammed", "mohammed")
	car.set_route(pts, route_info.speeds)

	var stop: float = route_info.corridor_stop
	if stop > 0.0:
		corridor = RouteCorridor.new()
		corridor.name = "AirportRoadPlaceholder"
		world_root.add_child(corridor)
		corridor.setup(pts, stop)
		corridor.set_focus(0.0)
		_spawn_traffic(world_root, pts)

	player.enter_vehicle(car)
	car.make_passenger_camera_current()
	WorldStreamer.set_target(car)
	car.driving = true
	AudioDirector.set_ambience("car", -10.0)
	EventBus.dialogue_event.connect(_on_event)
	DialogueManager.play("mq01_drive", "ambient")
	await car.arrived
	EventBus.dialogue_event.disconnect(_on_event)
	finished.emit()


func _process(_delta: float) -> void:
	if not is_instance_valid(car):
		return
	if is_instance_valid(corridor):
		corridor.set_focus(car.s)
	for t in traffic:
		if not is_instance_valid(t.car):
			continue
		var c: Car = t.car
		var rel: float = (c.s if not t.oncoming else c.total_length() - c.s) - car.s
		if absf(rel) > 700.0 or not c.driving:
			_reposition(t, randf_range(150.0, 500.0) * (1.0 if randf() < 0.7 else -0.4))


func _spawn_traffic(world_root: Node3D, pts: PackedVector3Array) -> void:
	var rev := pts.duplicate()
	rev.reverse()
	var colors := [Color(0.95, 0.8, 0.15), Color(0.95, 0.95, 0.93), Color(0.15, 0.15, 0.16), Color(0.6, 0.62, 0.64), Color(0.5, 0.1, 0.1)]
	for i in 7:
		var oncoming := i >= 4
		var c := Car.new()
		c.name = "Traffic_%d" % i
		c.paint = colors[i % colors.size()]
		c.max_speed_kmh = randf_range(70.0, 105.0)
		c.lane_offset = [3.3, 9.9, 6.6, 3.3, 3.3, 6.6, 9.9][i]
		c.honk_chance_per_min = 1.0
		world_root.add_child(c)
		c.set_route(rev if oncoming else pts)
		c.driving = true
		var t := {"car": c, "oncoming": oncoming}
		traffic.append(t)
		_reposition(t, 120.0 + i * 140.0)


func _reposition(t: Dictionary, ahead: float) -> void:
	var c: Car = t.car
	var target := car.s + ahead
	var stop: float = route_info.corridor_stop
	target = clampf(target, 0.0, maxf(stop - 50.0, 0.0))
	c.jump_to(c.total_length() - target if t.oncoming else target)
	c.speed = c.max_speed_kmh / 3.6 * 0.8
	c.driving = true


func _on_event(event_name: String, _line: Dictionary) -> void:
	match event_name:
		"jump_cut_1":
			_cut(0.45, 14.0, "طريق المطار — بعد ربع ساعة\nAirport Road — a quarter of an hour later")
		"jump_cut_2":
			var total := car.total_length()
			var stop: float = route_info.corridor_stop
			var target := (stop - 450.0) / total if stop > 0.0 else 0.85
			_cut(target, 11.0, "عبدون\nAbdoun")
		"honk":
			AudioDirector.play_at("horn", car, 0.0)


func _cut(fraction: float, minutes: float, caption: String) -> void:
	if _cut_busy or car == null:
		return
	var target := clampf(fraction, 0.0, 0.98) * car.total_length()
	if target <= car.s:
		return
	_cut_busy = true
	await Locations.fade_out(0.5)
	car.jump_to(target)
	car.speed = 14.0
	WorldClock.advance(minutes)
	if corridor:
		corridor.set_focus(car.s)
	for t in traffic:
		_reposition(t, randf_range(80.0, 400.0))
	await Locations.show_title(caption, 1.4)
	await Locations.fade_in(0.6)
	_cut_busy = false


static func _length(pts: PackedVector3Array) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l
