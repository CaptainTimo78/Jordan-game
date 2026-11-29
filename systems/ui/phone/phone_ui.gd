class_name PhoneUI
extends CanvasLayer
## The in-game mobile. Tab opens it. Screens: home, contacts, contact card
## (call / text / invite to eat), messages, incoming call, in call, settings.
## Pure view over the Phone / Relationships / RenderMode autoloads.

const W := 340.0
const H := 600.0

var _frame: PanelContainer
var _screen: VBoxContainer
var _title: Label
var _status: Label
var _open := false
var _view := "home"
var _contact := ""
var _call_started := 0.0


func _ready() -> void:
	add_to_group("phone_ui")
	layer = 30
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_frame = PanelContainer.new()
	var sb := UIStyle.panel(28, Color(0.07, 0.07, 0.08, 0.96))
	sb.border_color = Color(0.25, 0.24, 0.22)
	sb.set_border_width_all(6)
	_frame.add_theme_stylebox_override("panel", sb)
	_frame.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_frame.custom_minimum_size = Vector2(W, H)
	_frame.position = Vector2(-W - 30, 40)
	root.add_child(_frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_frame.add_child(v)
	_status = UIStyle.label("", 13, UIStyle.MUTED)
	v.add_child(_status)
	_title = UIStyle.label("", 22, UIStyle.INK, true)
	v.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_screen = VBoxContainer.new()
	_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen.add_theme_constant_override("separation", 6)
	scroll.add_child(_screen)
	_frame.visible = false

	Phone.incoming_call.connect(_on_incoming)
	Phone.call_started.connect(func(id): _contact = id; _call_started = WorldClock.total_minutes; _show("in_call"))
	Phone.call_ended.connect(func(_id): _show("home"); close())
	Phone.messages_changed.connect(func(id): if _open and _view == "thread" and _contact == id: _show("thread"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phone"):
		if Phone.has_incoming():
			Phone.answer()
		elif _open and Phone.in_call == "":
			close()
		elif not DialogueManager.is_in_conversation():
			open()
		get_viewport().set_input_as_handled()
	elif _open and event.is_action_pressed("pause") and Phone.in_call == "":
		close()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _open


func open(view := "home") -> void:
	_open = true
	_frame.visible = true
	_frame.position.y = 40
	InputRouter.push_block("phone")
	AudioDirector.play_sfx("ui")
	_show(view)


func close() -> void:
	if not _open:
		return
	_open = false
	_frame.visible = false
	InputRouter.pop_block("phone")


func _on_incoming(id: String) -> void:
	_contact = id
	if not _open:
		_open = true
		_frame.visible = true
		InputRouter.push_block("phone")
	_show("incoming")


func _process(_d: float) -> void:
	if not _open:
		return
	_status.text = "%s   ·   %s" % [WorldClock.clock_string(), "4G" if Phone.in_call == "" else "on a call"]
	if _view == "in_call":
		var secs := int((WorldClock.total_minutes - _call_started) * 60.0 / maxf(WorldClock.time_scale, 0.01))
		_title.text = "%s   %02d:%02d" % [Relationships.display_name(_contact), (secs / 60) % 60, secs % 60]


func _clear() -> void:
	for c in _screen.get_children():
		c.queue_free()


func _btn(text: String, cb: Callable) -> Button:
	var b := UIStyle.button(text, 17)
	b.pressed.connect(func(): AudioDirector.play_sfx("ui"); cb.call())
	_screen.add_child(b)
	return b


func _show(view: String) -> void:
	_view = view
	_clear()
	match view:
		"home":
			_title.text = "Phone  ·  هاتف"
			var unread := Phone.unread_count()
			_screen.add_child(UIStyle.label("Wallet  %.2f JD   ·   المحفظة" % GameState.money, 14, UIStyle.ACCENT))
			_btn("Tasks  ·  مهام", func(): _show("tasks"))
			_btn("Contacts  ·  جهات الاتصال", func(): _show("contacts"))
			_btn("Messages%s  ·  رسائل" % (" (%d)" % unread if unread > 0 else ""), func(): _show("messages"))
			_btn("Settings  ·  إعدادات", func(): _show("settings"))
			_screen.add_child(UIStyle.label("PHONE button — close" if InputRouter.touch_mode else "Tab — close", 13, UIStyle.MUTED))
		"tasks":
			_title.text = "Tasks  ·  مهام"
			var any := false
			for id in QuestManager.active_quests():
				any = true
				var q: Dictionary = QuestManager.defs.get(id, {})
				var t: Dictionary = q.get("title", {})
				var head := UIStyle.label("%s   %s" % [str(t.get("en", id)), t.get("ar", "")], 17, UIStyle.ACCENT if q.get("type", "") == "main" else UIStyle.INK, true)
				_screen.add_child(head)
				var obj: Variant = QuestManager.stage_def(id).get("objective")
				if obj is Dictionary:
					var l := UIStyle.label("•  " + str(obj.get("en", "")), 14)
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					_screen.add_child(l)
			if not any:
				_screen.add_child(UIStyle.label("Nothing on your list. Walk around — Amman will find you.", 14, UIStyle.MUTED))
			var done: Array = []
			for id in QuestManager.states:
				if QuestManager.is_completed(id):
					done.append(id)
			if not done.is_empty():
				_screen.add_child(UIStyle.label("Done", 13, UIStyle.MUTED))
				for id in done:
					var t: Dictionary = QuestManager.defs.get(id, {}).get("title", {})
					_screen.add_child(UIStyle.label("%s   %s" % [str(t.get("en", id)), t.get("ar", "")], 14, UIStyle.MUTED))
			_btn("Back", func(): _show("home"))
		"contacts":
			_title.text = "Contacts"
			for id in Relationships.contacts():
				var av := Relationships.is_available(id)
				var dot := "free" if av.available else "busy"
				var hearts := "affinity %d" % int(Relationships.get_affinity(id))
				var cid: String = id
				_btn("[%s]  %s   %s   %s" % [dot, Relationships.display_name(id), Relationships.display_name(id, "ar"), hearts], func(): _contact = cid; _show("contact"))
			_btn("Back", func(): _show("home"))
		"contact":
			_title.text = Relationships.display_name(_contact)
			var def := Relationships.get_def(_contact)
			var role := UIStyle.label(str(def.get("role", "")), 14, UIStyle.MUTED)
			role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_screen.add_child(role)
			var av := Relationships.is_available(_contact)
			var mood := Relationships.get_mood(_contact)
			_screen.add_child(UIStyle.label("Affinity %d   ·   Mood %s" % [int(Relationships.get_affinity(_contact)), _mood_word(mood)], 14))
			if not av.available:
				var r := UIStyle.label(av.reason, 14, UIStyle.ACCENT)
				r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_screen.add_child(r)
			_btn("Call", _call)
			_btn("Messages", func(): _show("thread"))
			_btn("Invite to eat", func(): _invite("eat"))
			_btn("Coffee?", func(): _invite("coffee"))
			_btn("Argileh tonight?", func(): _invite("argileh"))
			_btn("Back", func(): _show("contacts"))
		"messages":
			_title.text = "Messages"
			if Phone.threads.is_empty():
				_screen.add_child(UIStyle.label("No messages yet.", 15, UIStyle.MUTED))
			for id in Phone.threads:
				var last: Dictionary = Phone.threads[id].back()
				var cid: String = id
				_btn("%s: %s" % [Relationships.display_name(id), last.arabizi], func(): _contact = cid; _show("thread"))
			_btn("Back", func(): _show("home"))
		"thread":
			_title.text = "Messages  ·  " + Relationships.display_name(_contact)
			Phone.mark_read(_contact)
			for m in Phone.threads.get(_contact, []):
				var mine: bool = m.from == "player"
				var l := UIStyle.label(("        " if mine else "") + m.arabizi, 16, UIStyle.ACCENT if mine else UIStyle.INK)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_screen.add_child(l)
				var tr := UIStyle.label(("        " if mine else "") + m.en, 12, UIStyle.MUTED)
				tr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_screen.add_child(tr)
			_screen.add_child(UIStyle.label("Quick reply:", 13, UIStyle.MUTED))
			for i in Phone.QUICK_REPLIES.size():
				var r: Dictionary = Phone.QUICK_REPLIES[i]
				var idx := i
				_btn(r.arabizi, func(): Phone.send_quick_reply(_contact, idx))
			_btn("Back", func(): _show("contact"))
		"incoming":
			_title.text = "Incoming call  ·  %s" % Relationships.display_name(_contact)
			_screen.add_child(UIStyle.arabic_label(Relationships.display_name(_contact, "ar"), 26))
			_screen.add_child(UIStyle.label("is calling…", 16, UIStyle.MUTED))
			_btn("Answer   (PHONE)" if InputRouter.touch_mode else "Answer   (Tab)", func(): Phone.answer())
			_btn("Decline", func(): Phone.decline(); close())
		"in_call":
			_title.text = Relationships.display_name(_contact)
			_screen.add_child(UIStyle.label("On the call — subtitles below.", 14, UIStyle.MUTED))
		"settings":
			_title.text = "Settings"
			_btn("Graphics:  %s   (%s)" % [RenderMode.profile().display_name, "THEN" if InputRouter.touch_mode else "F2"], func(): RenderMode.toggle(); _show.call_deferred("settings"))
			var subs: Dictionary = GameState.settings.subtitles
			for lang in ["ar", "tr", "en"]:
				var key: String = lang
				var lname: String = {"ar": "Arabic", "tr": "Transliteration", "en": "English"}[lang]
				_btn("Subtitles %s:  %s" % [lname, "on" if subs.get(lang, true) else "off"], func(): subs[key] = not subs.get(key, true); _show("settings"))
			_btn("Voice:  %s" % GameState.settings.voice, func(): _cycle_voice(); _show("settings"))
			_btn("Save game", func(): GameState.save_game())
			_btn("Back", func(): _show("home"))


func _call() -> void:
	var result: Dictionary = await Phone.call_contact(_contact)
	if not result.ok:
		EventBus.notify.emit(result.reason)
		_show("contact")


func _invite(activity: String) -> void:
	Phone.invite(_contact, activity)
	_show("thread")


func _cycle_voice() -> void:
	var order := ["blips", "tts", "silent"]
	GameState.settings.voice = order[(order.find(GameState.settings.voice) + 1) % order.size()]


static func _mood_word(m: float) -> String:
	if m > 0.6:
		return "great"
	if m > 0.2:
		return "good"
	if m > -0.2:
		return "meh"
	if m > -0.6:
		return "annoyed"
	return "upset"
