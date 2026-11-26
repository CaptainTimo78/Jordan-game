# Data formats

All content is plain JSON under `data/`, loaded at startup. You can edit it
without touching code; restart the game to pick up changes.

## Expression language (conditions & effects)
Quests, dialogue and schedules use short expressions, evaluated by
`core/script_context.gd` with Godot's `Expression`. Strings take single
quotes. Use `and`, `or` and `not`.

**Queries:**
- `flag('x')`, `get_var('memory_reach')`, `gender()`
- `affinity('mohammed')`, `mood('mohammed')`, `available('layla')`
- `hour()`, `minute_of_day()`, `time_between(22, 3)` (wraps past midnight),
  `weekday()`, `is_friday()`, `is_weekend()`, `ramadan()`, `prayer_now()`,
  `day()`
- `quest_active('id')`, `quest_done('id')`, `quest_outcome('id')`,
  `quest_stage('id')`, `location()`, `has_item('flat_keys')`,
  `ate_with('rami')`, `nostalgic()`

**Effects** (used in `do` / `on_enter` / `on_complete` lists):
- `set_flag('x')`, `set_flag('x', 3)`, `set_var('ramadan', true)`
- `add_affinity('id', 5)`, `add_mood('id', -0.1)`, `meet('id')`,
  `unlock_contact('id')`
- `start_quest('id')`, `goto_stage('q', 's')`, `complete_quest('q', 'outcome')`,
  `fail_quest('q')`
- `give('item')`, `take('item')`, `notify('text')`, `grow_memory(40)`,
  `send_text('mohammed', 'arabizi', 'english')`

## Dialogue — `data/dialogue/<id>.json`
```json
{
  "id": "mq01_call",
  "speakers": {"officer": {"ar": "ضابط الجوازات", "tr": "Dabit ij-jawazat", "en": "Passport officer"}},
  "lines": [
    {"speaker": "mohammed", "ar": "يلّا يا حبيبي، أنا برّا!", "tr": "Yalla ya habibi, ana barra!", "en": "Yalla ya habibi, I'm outside!"},
    {"speaker": "mohammed", "ar": {"m": "ناطرك", "f": "ناطرتك"}, "tr": {"m": "natrak", "f": "natrik"}, "en": "I'm waiting.",
     "do": ["set_flag('mohammed_called')"]},
    {"speaker": "player", "timeout": 9, "default": 0, "choices": [
      {"ar": "…", "tr": "…", "en": "…", "goto": "warm", "if": "affinity('mohammed') > 20", "show_locked": true,
       "lock_reason": "Not close enough yet", "do": ["add_affinity('mohammed', 2)"], "say": true}
    ]},
    {"id": "warm", "speaker": "mohammed", "ar": "…", "tr": "…", "en": "…"},
    {"branch": [{"if": "is_friday()", "goto": "friday"}, {"goto": "end"}]},
    {"event": "jump_cut_1", "wait": 3.0},
    {"do": ["grow_memory(40)"]}
  ]
}
```
- **Text fields.** Every spoken line has `ar` (Arabic script, written the
  way Ammanis actually talk), `tr` (readable transliteration) and `en`. Each
  field can be `{"m": ..., "f": ...}` for the player's grammatical gender, and
  `{player}` is replaced by the player's name. Code-switching goes straight
  into the line, e.g. `"و please لا تاخد تكسي"`.
- **Flow.**
  - Lines play in order.
  - `goto` jumps to a line `id`; `"end"` stops.
  - `if` skips a line when false.
  - `branch` jumps on the first matching condition.
- **Choices.**
  - A choice whose `if` is false is hidden, unless it has `show_locked: true`,
    in which case it shows greyed out with its `lock_reason` (relationship
    gating).
  - In ambient mode, choices time out after `timeout` seconds and pick
    `default`.
- **Other fields.**
  - `event` fires `EventBus.dialogue_event`. Directors use it, for example
    for the drive's jump cuts.
  - `wait` pauses, with subtitles cleared.
  - `duration` overrides auto-advance timing in ambient mode.
- **Modes** (chosen by the caller):
  - `conversation`: blocking; the player advances.
  - `phone`: the same, with a phone icon.
  - `ambient`: non-blocking, auto-advances.

## Quests — `data/quests/{main,side}/<id>.json`
```json
{
  "id": "mq01_homecoming", "type": "main", "title": {"en": "...", "ar": "..."},
  "prerequisites": "flag('free_roam') and affinity('rami') >= 20",
  "start": "auto | offer | script", "implemented": true,
  "director": "res://scenes/sequences/opening/mq01_director.gd",
  "start_stage": "landing",
  "stages": {
    "landing": {"objective": {"en": "...", "ar": "..."}, "on_enter": ["..."],
                "complete_when": "flag('reached_passport')", "next": "passport", "marker": "npc_id"},
    "choice": {"outcomes": [{"if": "flag('a')", "next": "x"}, {"if": "flag('b')", "complete": "good", "do": ["..."]},
                            {"if": "flag('c')", "fail": true}],
               "timer": {"minutes": 240, "on_expire": {"complete": "late"}}}
  },
  "on_start": [], "on_complete": [], "on_fail": [],
  "outcome_effects": {"good": ["add_affinity('layla', 5)"]}
}
```
- **Start modes:**
  - `auto`: starts as soon as `prerequisites` is true.
  - `offer`: appears in `QuestManager.available_quests()`, for phone/NPC
    offers.
  - `script`: only starts through `start_quest()`.
- **Re-evaluation.** Stages are re-checked whenever state changes: a flag,
  affinity, the hour, a location change, or the end of a dialogue. Timers
  count game minutes.
- **Directors.** A director is a Node script that gets
  `on_stage_entered(stage)` and `on_restored(stage)` after a load. Use one for
  staging: loading locations, spawning NPCs and running cutscenes.

## Characters — `data/characters/<id>.json`
- **Fields:**
  - `name`/`nickname` (ar/tr/en), `role`
  - `affinity_start` (−100..100), `mood_baseline` (−1..1)
  - `met_at_start`, `contact_at_start`
  - `devout` (0..1: above 0.75 they won't answer during prayer windows;
    above 0.3 during Jumu'ah)
  - `voice_pitch`, `loves_food` (dish ids give a bonus), `call_dialogue`
  - `invite_affinity` per activity
- **Schedule.** A list of `{days: "sun-thu" | "fri" | "*", from, to, status,
  answers_phone, reason, if}` blocks. The first match wins.

## Food — `data/food/dishes.json`
- **Fields:** `affinity` (gain per companion), `communal_bonus`, `minutes` (game
  time spent eating), `served` windows, `ramadan_only`, `fasting_hours_closed`.
- **Effects:** `Meals.eat(dish, companions)` applies affinity and mood, and sets
  `ate_<dish>` and `ate_<dish>_with_<id>`.

## World
- `data/world/locations.json`: interiors (`scene`) and the open world
  (`open_world`, with lat/lon `spawns`).
- `data/world/prayer_config.json`: coordinates, timezone (UTC+3), twilight
  angles, prayer window lengths, and the game's start date and time.
- `data/geo/import/*.json`: OSM importer configs (see `OSM_IMPORTER.md`).

## Saves
`user://saves/<slot>.json` is versioned (`version: 1`). Each system
serializes itself. `GameState._migrate()` upgrades old saves: add a step
whenever the format changes.
