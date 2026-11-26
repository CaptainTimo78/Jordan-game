extends Node
## Global signal hub.
##
## Systems talk to each other through these signals instead of holding direct
## references, so any system can be removed or replaced without breaking others.

## Something that quest/dialogue conditions may depend on changed
## (flag, affinity, world var, hour). QuestManager re-evaluates on this.
signal state_changed(reason: String)
signal flag_changed(flag_name: String, value: Variant)

# World / locations
signal location_entered(location_id: String)
signal location_exited(location_id: String)
signal area_entered(area_id: String)
signal area_exited(area_id: String)
signal interacted(target_id: String)
signal player_spawned(player: Node3D)

# Rendering
signal render_mode_changed(mode: int)

# Dialogue
signal dialogue_started(dialogue_id: String)
signal dialogue_finished(dialogue_id: String)
## Emitted when a dialogue line carries an "event" field (used by directors / cutscenes).
signal dialogue_event(event_name: String, line: Dictionary)

# Quests
signal quest_started(quest_id: String)
signal quest_stage_entered(quest_id: String, stage_id: String)
signal quest_completed(quest_id: String, outcome: String)
signal quest_failed(quest_id: String)
signal objective_changed(text: String)

# Social / phone / food
signal affinity_changed(character_id: String, value: float, delta: float)
signal meal_eaten(dish_id: String, companions: Array)
signal phone_ringing(contact_id: String)
signal message_received(contact_id: String, message: Dictionary)

# UI feedback
signal notify(text: String)
signal interaction_prompt(text: String)
