# Side quests — 15 concepts

Each is a data stub in `data/quests/side/` with `implemented: false`, so it never auto-starts. Every stub carries prerequisites written in the quest expression language, and planned beats, outcomes and timers in a `design` block. Building one means filling in real `stages` and, if needed, a director script.

## Wasta  ·  واسطة
`sq01_wasta` — unlocks when `flag('free_roam')`

Your Jordanian ID renewal is stuck at the Civil Status department. The queue is three days long, or you can call a cousin of a friend of Mohammed's uncle. Every favour you take is a favour you owe.

**Beats:** Visit the Civil Status office (queue minigame, ticket numbers called in Arabic) → Call around for wasta: Mohammed / Khalto Hala / Rami each know 'someone' → Pay the favour back (drive someone's mother to a clinic, attend a funeral)

**Outcomes:** done_honest (waited three days, small affinity with the clerk) / done_wasta (fast, but you now owe Abu Fadi)

**Timer:** stage `queue`, 4320 game-minutes, on expiry → missed_appointment

## The Neighbour's Zaffeh  ·  زفّة الجيران
`sq02_zaffeh` — unlocks when `flag('free_roam') and day() >= 2`

The family downstairs is marrying off their eldest. You're expected to dance the dabke, carry the groom on your shoulders, and pretend the fireworks at 1 a.m. are normal.

**Beats:** Get invited on the stairwell → Get a suit pressed (wardrobe: smart) → Join the zaffeh procession — dabke rhythm minigame → Car convoy honking through Abdoun at midnight

**Outcomes:** great_dabke / stepped_on_the_bride / left_early (neighbours will talk)

## The Best Knafeh in Al-Balad  ·  أطيب كنافة بالبلد
`sq03_best_knafeh` — unlocks when `flag('free_roam')`

Mohammed, Layla and Rami each swear by a different knafeh place downtown. Settle it — and find the stall Sami's grandfather took him to, which might not exist any more.

**Beats:** Taste at three downtown places (Meals.eat knafeh with each friend) → Use Nostalgic view to find the old stall's location in memory → Find out what became of it (the son runs it in Sweifieh now)

**Outcomes:** crowned_a_winner / found_the_old_stall

## Road Trip South  ·  رحلة عالجنوب
`sq04_road_trip_south` — unlocks when `affinity('mohammed') >= 45 and is_weekend()`

A weekend down the Desert/King's Highway with Mohammed and Rami: Dead Sea float, Karak castle, Petra at dawn, a night under the stars in Wadi Rum.

**Beats:** Pick a route (Desert Highway fast vs King's Highway scenic) → Dead Sea: float, mud, sunburn → Petra: the Siq at 6 a.m. → Wadi Rum: Bedouin camp dinner (zarb), stars

**Outcomes:** perfect_trip / car_broke_down_in_maan (still a perfect trip)

**Timer:** stage `petra`, 2880 game-minutes, on expiry → rushed

## The Meter Is Broken  ·  العدّاد خربان
`sq05_taxi_fare` — unlocks when `flag('free_roam')`

Every taxi you take has a meter that is 'broken'. Learn to haggle, or learn to insist on the meter, or just download the ride-hailing app like everyone else.

**Beats:** Hail a yellow taxi → Fare argument (dialogue skill check: tone, local phrases) → Pay / walk / call Rami

**Outcomes:** fair_price / ripped_off / got_out_and_walked

## Khalto Hala's Saturday Lunch  ·  غدا خالتو هالة
`sq06_family_obligation` — unlocks when `flag('khalto_lunch_invite')`

Your aunt has invited you for Saturday lunch, which means fourteen relatives, an interrogation about your marriage prospects, and the first real conversation about selling Teta's house.

**Beats:** Buy knafeh on the way (she said not to bring anything) → Survive the relatives (dialogue gauntlet) → The house: whose side are you on?

**Outcomes:** sided_with_layla / sided_with_family / avoided_the_subject

**Timer:** stage `arrive`, 1440 game-minutes, on expiry → never_showed (affinity -15, the whole family knows)

## The Gas Truck Song  ·  غنّية سيارة الغاز
`sq07_gas_canister` — unlocks when `flag('noticed_gas_low')`

The stove's canister is empty. Every morning a truck drives the streets playing a tune — flag it down, haggle, and carry a 12 kg canister up three floors.

**Beats:** Hear the tune (mornings only) → Chase the truck through the streets → Carry the canister home (stamina)

**Outcomes:** cooked_breakfast / paid_a_kid_to_carry_it

## Friday Mansaf  ·  منسف الجمعة
`sq08_mansaf` — unlocks when `flag('promised_mansaf') and is_friday()`

Lunch at Mohammed's parents' after Friday prayer. Eat standing with your right hand, roll the rice into a ball, never refuse the host — Um Mohammed will keep putting meat in front of you.

**Beats:** Arrive on time-ish (after Jumu'ah) → Mansaf minigame: right hand only, shake the coffee cup when done → Abu Mohammed tells the story of the day you two broke his window (memory flashback in Nostalgic)

**Outcomes:** honoured_guest / used_left_hand (they laughed, it's fine, it's not fine)

**Timer:** stage `lunch`, 240 game-minutes, on expiry → missed_mansaf

## Shawarma at 2 a.m.  ·  شاورما الساعة ٢
`sq09_shawarma_2am` — unlocks when `flag('shawarma_plan') or affinity('rami') >= 20`

Rami's rule: the best shawarma is only the best after 2 a.m. A night drive across West Amman to prove it, with a stop at every place he 'used to' like.

**Beats:** Meet Rami after midnight → Three stops, three opinions → Argue on a bonnet at the 7th circle

**Outcomes:** rami_opens_up_about_germany / food_coma

## Two-Apple Argileh on Rainbow Street  ·  أرجيلة تفاحتين
`sq10_argileh` — unlocks when `affinity('layla') >= 15`

Layla agrees to meet you — at a café on Rainbow Street, over argileh, to decide if she can trust you about the house.

**Beats:** Pick the café → Conversation with relationship-gated options (what you remember vs what she remembers)

**Outcomes:** layla_ally / layla_cold

## Line 6 Service  ·  سرفيس خط ٦
`sq11_service_taxi` — unlocks when `flag('free_roam')`

Learn the shared service-taxi lines: wave one down, squeeze in, pass the fare forward hand to hand. Ride downtown like an Ammani.

**Beats:** Find the stop → Ride (pass coins forward for other passengers) → Get off at the right place by saying 'ala janab'

**Outcomes:** mastered_service / ended_up_in_zarqa

## First Iftar Back  ·  أول فطور برمضان
`sq12_ramadan_iftar` — unlocks when `ramadan()`

If you play into Ramadan: the city goes quiet before sunset and explodes after the cannon. Break the fast with a family who insists you join them.

**Beats:** Fast-hours city (shops closed, NPCs irritable) → The maghrib cannon / adhan → Qatayef run after iftar

**Outcomes:** joined_the_family / broke_fast_alone

## The Cinema That Became a Mall  ·  السينما اللي صارت مول
`sq13_old_cinema` — unlocks when `flag('free_roam') and get_var('memory_reach') >= 150`

In memory there's a cinema where you saw your first film. Now? A mall. Find someone who worked there; get the old poster back.

**Beats:** Find the cinema in Nostalgic mode → Switch to Modern: what's there now → Track down the old projectionist in Jabal Al-Weibdeh

**Outcomes:** got_the_poster / let_it_go

## One More Match in the Wadi  ·  ماتش أخير بالوادي
`sq14_football_wadi` — unlocks when `affinity('mohammed') >= 55`

Mohammed gets the old neighbourhood boys together for a match in the wadi under Abdoun Bridge — the one place that was there before the bridge was.

**Beats:** Round up the old team by phone (availability matters) → Five-a-side minigame → Shawarma after, of course

**Outcomes:** won / lost_to_the_kids

## Sunscreen Is for Tourists  ·  الكريم للسياح
`sq15_dead_sea_sunburn` — unlocks when `affinity('rami') >= 25 and is_weekend()`

Rami insists Ammanis don't need sunscreen at the Dead Sea. A short, painful lesson in pride.

**Beats:** Drive down 1,400 m to the lowest point on Earth → Float, read a newspaper → Mud → Regret

**Outcomes:** lobster / listened_to_your_aunt

## One Lira  ·  ليرة
`sq16_water_seller` — unlocks with `free_roam` once you've met him at the red light in chapter 1

The man who sells water at the light on the way in from the airport is Abu Ammar. He ran a falafel stand in Wehdat until the rent tripled. How you treated him on your first night decides how he greets you next time: the bottle you bought, the lira he wouldn't take without giving you the water, the five you gave, the "no change, uncle", or the window you didn't turn to.

**Beats:** Pass the same light again; he recognises Mohammed's car first → Tea on his plastic stool: the stand, the rent, his daughter's tawjihi → Help without charity (a market stall through Khalto Hala's neighbour, Rami's catering cousin) or just keep stopping

**Outcomes:** stall / regular / pride
