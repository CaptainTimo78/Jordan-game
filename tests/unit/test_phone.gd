extends "res://tests/unit/test_base.gd"


func test_call_refused_when_asleep() -> void:
	var clock := al("WorldClock")
	clock.reset()
	clock.set_time_of_day("03:30")
	var r: Dictionary = await al("Phone").call_contact("mohammed")
	check(not r.ok, "Mohammed doesn't pick up at 3:30")
	check(r.reason.contains("asleep"), "reason explains why (%s)" % r.reason)
	clock.reset()


func test_invite_and_texts() -> void:
	var phone := al("Phone")
	var rel := al("Relationships")
	phone.reset()
	rel.reset()
	al("WorldClock").reset()
	al("WorldClock").set_time_of_day("20:00")
	var r: Dictionary = phone.invite("mohammed", "eat")
	check(r.accepted, "Mohammed accepts dinner at 8pm")
	check(phone.threads.has("mohammed"), "reply arrives as a text")
	check(phone.unread_count() == 1, "one unread message")
	phone.mark_read("mohammed")
	eq(phone.unread_count(), 0)
	var layla: Dictionary = phone.invite("layla", "argileh")
	check(not layla.accepted, "Layla isn't close enough for argileh yet")
	phone.reset()
	rel.reset()
	al("WorldClock").reset()


func test_call_spam_lowers_mood() -> void:
	var rel := al("Relationships")
	rel.reset()
	var before: float = rel.get_mood("mohammed")
	for i in 5:
		rel.register_call("mohammed")
	check(rel.get_mood("mohammed") < before, "calling five times in an hour is annoying")
	rel.reset()
