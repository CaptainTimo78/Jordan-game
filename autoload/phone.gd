extends Node
## The in-game mobile: contacts, calls, texts (in Arabizi, the way people
## actually text in Amman), and invites to meet up or eat.
##
## The UI (systems/ui/phone/phone_ui.gd) is a pure view over this node.

signal incoming_call(contact_id: String)
signal call_started(contact_id: String)
signal call_ended(contact_id: String)
signal messages_changed(contact_id: String)

## Canned replies the player can send. mood = effect on the friend.
const QUICK_REPLIES := [
	{"arabizi": "tamam 👍", "en": "OK 👍", "mood": 0.02},
	{"arabizi": "ana jay, 10 da2aye2", "en": "On my way, 10 minutes", "mood": 0.05},
	{"arabizi": "hahahaha wallah", "en": "hahaha I swear", "mood": 0.04},
	{"arabizi": "mish fadi hala2", "en": "Can't right now", "mood": -0.05},
]

var threads: Dictionary = {}      # contact_id -> Array[{from, arabizi, en, minute, read}]
var in_call := ""
var _incoming: Dictionary = {}


func reset() -> void:
	threads.clear()
	in_call = ""
	_incoming = {}


func has_incoming() -> bool:
	return not _incoming.is_empty()


func incoming_contact() -> String:
	return str(_incoming.get("contact", ""))


## Player-initiated call. Returns {ok, reason}. Await it to wait for the call to end.
func call_contact(contact_id: String) -> Dictionary:
	if in_call != "" or DialogueManager.is_in_conversation():
		return {"ok": false, "reason": "You're already on a call."}
	Relationships.register_call(contact_id)
	var av := Relationships.is_available(contact_id)
	if not av.available:
		return {"ok": false, "reason": av.reason}
	await _run_call(contact_id, _call_dialogue(contact_id))
	return {"ok": true, "reason": ""}


## Script/quest-initiated incoming call.
func ring(contact_id: String, dialogue_id: String) -> void:
	_incoming = {"contact": contact_id, "dialogue": dialogue_id}
	AudioDirector.start_ringtone()
	incoming_call.emit(contact_id)
	EventBus.phone_ringing.emit(contact_id)


func answer() -> void:
	if _incoming.is_empty():
		return
	var c: Dictionary = _incoming
	_incoming = {}
	AudioDirector.stop_ringtone()
	await _run_call(c.contact, c.dialogue)


func decline() -> void:
	if _incoming.is_empty():
		return
	var id: String = _incoming.contact
	_incoming = {}
	AudioDirector.stop_ringtone()
	Relationships.add_mood(id, -0.1)
	Relationships.add_affinity(id, -1.0)
	call_ended.emit(id)


func _run_call(contact_id: String, dialogue_id: String) -> void:
	in_call = contact_id
	call_started.emit(contact_id)
	await DialogueManager.play(dialogue_id, "phone")
	in_call = ""
	Relationships.add_affinity(contact_id, 0.5)
	call_ended.emit(contact_id)


func _call_dialogue(contact_id: String) -> String:
	var d: String = Relationships.get_def(contact_id).get("call_dialogue", "")
	return d if DialogueManager.has_dialogue(d) else "call_generic"


# --- messages -----------------------------------------------------------------------------

func receive_message(contact_id: String, arabizi: String, english: String) -> void:
	if not threads.has(contact_id):
		threads[contact_id] = []
	threads[contact_id].append({"from": contact_id, "arabizi": arabizi, "en": english,
		"minute": WorldClock.total_minutes, "read": false})
	AudioDirector.play_sfx("notify")
	EventBus.message_received.emit(contact_id, threads[contact_id].back())
	EventBus.notify.emit("%s: %s" % [Relationships.display_name(contact_id), arabizi])
	messages_changed.emit(contact_id)


func send_quick_reply(contact_id: String, reply_index: int) -> void:
	var r: Dictionary = QUICK_REPLIES[reply_index]
	if not threads.has(contact_id):
		threads[contact_id] = []
	threads[contact_id].append({"from": "player", "arabizi": r.arabizi, "en": r.en,
		"minute": WorldClock.total_minutes, "read": true})
	Relationships.add_mood(contact_id, float(r.mood))
	messages_changed.emit(contact_id)


func mark_read(contact_id: String) -> void:
	for m in threads.get(contact_id, []):
		m.read = true


func unread_count() -> int:
	var n := 0
	for id in threads:
		for m in threads[id]:
			if not m.read:
				n += 1
	return n


# --- invites -------------------------------------------------------------------------------

## activity: "eat" | "coffee" | "argileh". Returns {accepted, reply_arabizi, reply_en}.
func invite(contact_id: String, activity: String) -> Dictionary:
	var c := Relationships.get_def(contact_id)
	var av := Relationships.is_available(contact_id)
	var aff := Relationships.get_affinity(contact_id)
	var needed := float(c.get("invite_affinity", {}).get(activity, 0.0))
	var result := {"accepted": false, "reply_arabizi": "", "reply_en": ""}
	if not av.available:
		result.reply_arabizi = "mish 2ader hala2, ba7kilak ba3dein"
		result.reply_en = "Can't now, I'll call you later. (%s)" % av.reason
	elif aff < needed:
		result.reply_arabizi = "yimkin marra tanye"
		result.reply_en = "Maybe another time."
		Relationships.add_mood(contact_id, -0.02)
	else:
		result.accepted = true
		result.reply_arabizi = {"eat": "yalla! ana ju3an mawt", "coffee": "akeed, wein?", "argileh": "yalla 3al ar2ileh"}.get(activity, "yalla")
		result.reply_en = {"eat": "Let's go! I'm starving", "coffee": "Sure, where?", "argileh": "Let's go for argileh"}.get(activity, "Let's go")
		GameState.set_flag("invite_%s_%s" % [contact_id, activity], WorldClock.day_index())
		Relationships.add_mood(contact_id, 0.1)
	receive_message(contact_id, result.reply_arabizi, result.reply_en)
	return result


func serialize() -> Dictionary:
	return {"threads": threads.duplicate(true)}


func deserialize(data: Dictionary) -> void:
	reset()
	threads = data.get("threads", {}).duplicate(true)
