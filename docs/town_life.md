# Town life

The saved world seed generates each resident's personality, speech style, initial relationships and daily preferences. Names, jobs, biographies and the town layout remain authored. Personalities and relationships persist; plans vary by resident and day. Den's name and sex are editable on `PlayerData` (`Den`, `Male` by default).

Each saved personality also has a stable `voice`: register, cadence, verbosity, directness, humor, disclosure and question frequency. Most choices follow the resident's temperament; register and humor use a separate seeded draw. Older personalities gain these choices once without rerolling traits, relationships or memories. The runtime `NpcProfile.voice` dictionary is visible in the Remote Inspector and travels with the profile to every provider request.

The optional backend’s `npc-voice.js` compiles those closed choices into concrete phrasing guidance shared by player dialogue, event reactions and resident conversations. Response modes and social tones describe the current disposition, while voice governs how that person expresses it. Shared prompts allow different sentence rhythms and levels of elaboration. Voices are tendencies, not catchphrases or mandatory jokes; evidence limits, relationship context, direct speech, farewell behavior and bubble size limits still apply. Mocks verify propagation and save stability, not the dialogue model's actual prose quality.

## Offline play

The default game runs without a dialogue server, API key or model. `NpcLocalPolicy` handles activity choices, perceived events, listening, social decisions and speech. To opt in to the [model backend](../tools/server/README.md), launch the game with `ARCADIA_AI=1`. Both modes use the same saves, decision tickets, evidence checks and task priorities.

Offline, click a line or use Up/Down to select and E or Enter to confirm. Left/Right and More cycle through pages. The resident’s job, their relationship with the player and their last line affect the available responses. A choice carries an explicit intent, so a change in wording cannot turn a question into a threat. The free-text field appears for model-assisted conversations. A failed text request returns the menu without committing an interpretation of the message.

A resident remembers up to twenty fingerprints of delivered lines and their topics. A rolling village history discourages several people saying the same thing in a row. A follow-up draws on the current subject, then moves to a related one when the available lines run out. The authored vocabulary is finite. NPCs draw gossip only from their own active accounts.

## Ownership

| Component | Responsibility |
| --- | --- |
| `TownLife` | Scene-owned clock, place catalog, bounded decision scheduling and save coordination |
| `TownLifeState` | Saved personalities, plans, relationship graph, positions and social history |
| `NpcTemperament` / `NpcRoutinePlan` | Seeded personality generation and daily preferences |
| `WorldNavigation` / `TownNavigation` | Scene-owned outdoor grid, per-room grids, static walkability and space reservations |
| `ActorRoute` / `ActorCrowd` | Cached A* following and predictive nearby-body steering |
| `NpcPursuit` | Enemy pursuit routes and leased lateral attack approaches |
| `TownBuildings` / `NpcInterior` | Enterable furnished rooms, door transitions and navigation between spaces |
| `NpcDailyRoutine` | Routine destination and current activity/place; delegates locomotion to the shared route component (`travel`, `stop`) |
| `NpcCompany` | Personal preferences for company, public destinations and companions |
| `TownEncounters` | Nearby two-way social sessions, model calls and interruption guards |
| `TownRumors` | Per-person accounts, provenance, confidence, expiry and loop prevention |
| `NpcMemoryStore` | Long-term admission; feelings toward the player live in the resident's `NpcMindState` relationships |
| `NpcAmbientHistory` | Short-lived audible speech context for varied reactions; never creates factual memories |
| `NpcBrain` / `NpcTaskController` | The resident's current task (routine, safety, social, guard, recovery); routines are started by `TownLife._request_routine` |

`DialogManager` continues to own only player conversation UI. Town life is attached to the generated region, not another Autoload. New activities extend the place catalog and routine candidates plus one task boundary; see [the add-a-goal recipe](npc_cognition_architecture.md#recipe-add-a-goal-or-task). Ownership of evidence, knowledge, memory, commitments and saves is in [the cognition architecture](npc_cognition_architecture.md).

## Routine and movement

The clock advances 1.5 game minutes per real second by default, with a day/night tint. It pauses while the game is closed. Breakfast and lunch have varied times and locations; residents have their own workplaces and several leisure venues. The local rules or optional Jev provider rate feasible activities (`select_goal`), and Godot combines that judgment with the resident's needs, obligations, concerns and commitments (`TownLife.goal_frame`). Up to four routine decisions run concurrently (`max_decision_workers`). An unavailable, stale or invalid decision keeps the resident's own priorities or the day's plan entry.

Moving bodies are excluded from the static navigation bake. Live routes detour around residents and Den, destinations reserve personal space, and local steering lets approaching walkers yield. A reserved spot is always in the walkable region the walker stands in, so a fenced garden or a pocket between fixtures is never offered to someone who cannot reach it. Blocked routes are retried. Optional visits and social destinations avoid crowded venues, and nothing sends more guests into the inn than its common room has stools. Encounters arise from proximity along routes or at destinations, rather than a global gathering command.

The outdoor grid covers the whole generated region, including enemy forests, and exists even with town life disabled. Interiors have separate grids. `ActorFootprint` rounds each scene's foot collider while preserving its extents and offset. Actor bodies use physics layer 2 and collide with layers 1 (world) and 2 (actors); interaction areas detect layer 2. Weapon/hurtbox layers are independent. Grid clearance derives from the largest initial NPC footprint, plus a small margin. New actor sizes or runtime changes to static geometry require rebuilding the relevant grid.

Routes remain cached while the actor makes progress. Changed destinations or lack of progress trigger replanning, with a one-second retry cooldown and a budget of four route requests per physics frame per grid. Clear intermediate waypoints can be skipped using a footprint sweep. `ActorCrowd` builds one spatial snapshot per frame, predicts nearby contacts, favors passing on the right and allows a stable participant to back away from a bottleneck. NPC steering accelerates gradually; Den's input remains direct. Idle, awake, unlocked residents step aside early enough for a running player. A resident held up for `ActorCrowd.SQUEEZE_WAIT` seconds by the same body in its way (a housemate seated in a one-tile lane between dense furniture, or a pair talking in a doorway) slips past it: the two bodies ignore each other until they are apart again. Den is never squeezed past, so a passage he blocks still waits for him.

Enemies share this navigation for both roaming and pursuit. Two attackers can claim opposite lateral approaches while others wait at separate nearby positions. Claims expire or release when pursuit ends. Approaches and actual melee contacts require an unobstructed line through world geometry; each target receives at most one hit per swing. Preferred spacing guides the approach without preventing attacks against closer opponents. Attack readiness is also checked immediately after movement, avoiding endless tracking of a running target.

Door transitions check the arriving actor's actual collider and current occupancy. If the threshold is occupied, they try offsets within 12 pixels. A fully blocked arrival leaves the actor, space and camera unchanged; residents retry and Den can interact again. Successful transitions move the actor's navigation registration between spaces.

`TownNavigation.metrics()` reports build time, route count/time, steering count/time and nearby-body checks. These are diagnostic totals, not frame-rate measurements. The isolated three-enemy regression uses three searches over 12 simulated seconds at 60 and 120 physics ticks; the corridor scenario completes with two searches. The full 3,522-tree test region's outdoor bake measured about 60 ms locally; machines and scene density will vary.

Each household has an enterable home and shop, and the town has two public rooms: the schoolhouse (`RegionLayout.PUBLIC_BUILDINGS`, space `school`) and the inn, which is the cook's home (`home:sella_rowan`). Press the existing interact key (E) near the exterior door to enter, and near the interior door to leave. Rooms use the owned Towns/Towns II artwork; run the world-pack importer when installing those assets on another checkout. Doors are currently unlocked.

`TownInteriorLayout.BUILDINGS` authors one small, densely furnished plan per building: a stucco or wooden-plank wall style, warm wood floors (cobble, earth or parquet zones in forges, kitchens and barns), and partition walls with two-cell doorways or alcoves that separate a bedroom or workroom. Every home has a hearth or stove; trades get their own workroom (forge with anvil and quench, loom and spinning wheel, sawhorse and workbench, potion racks, display counters, dye vats, meat counter and smoker). Beds, table places (one per housemate, at least 20 px apart), work corners, school desks and tavern stools are grid points listed in household order (the founder, then elders first, as `TownBuildings` orders residents). Rug colours and wall pictures vary with the world seed. `TownInteriorLayout.validate` checks overlapping furniture, blocked doorways and blocked anchors; the interior scenario also routes from each threshold to every anchor. `InteriorArt` draws floors, walls and rugs from the plan, then places furniture at the collision anchors in the plan. Alternate furniture sprites retain the original footprints and sort at the same floor positions. Public stools use the named seat coordinates directly and draw below actors. `NpcInterior` builds partition collision and the navigation grid, and answers `bed_for`, `meal_for`, `work_for`, `seats(group)` and `spot(name)`. Door interaction and arrival use the visible threshold, with a short approach range. Interaction prompts use the native theme font at the bottom of the viewport.

Lessons happen inside the schoolhouse: the `school` place has one desk per child (stable, by sorted child id), and the teacher works at the teacher's table. The `tavern` place is the inn's common room with a stool per guest (spread by day, skipping stools that other guests' routines already lead to) and a capacity of its seats. The innkeeper works the bar in the late afternoon and evening and goes to bed after closing. Some adults spend an hour in the tavern after supper, depending on the person and day. Residents who want company favor the tavern from 17:00 to 22:00. The MEAL option uses the tavern at midday (11:00–14:00) and in the evening, and the market otherwise. The inn counts visitors on their way, guests seated and people still leaving. When all stools are taken, meals move to the market by day or home in the evening, social gatherings move to the square, and optional tavern visits drop out. Outdoor town places (square, market, garden, playground, patrol points) come from `RegionLayout.TOWN_PLACES`.

Residents walk through their own doors to work, eat and rest. Rest places them in bed with a sleeping pose. Interaction or nearby combat wakes them, and dialogue receives the room, activity and recent awakening. Sleeping residents cannot see events or initiate speech. Separate rooms have independent navigation and perception boundaries; actors keep their identity and cognition through transitions. Saved room membership restores residents indoors after restarting. Recipes and household food consumption settle in the economy ledger.

Activity durations stop at the next daily schedule boundary. Morning wakeups run locally even while a provider is unavailable or slow; stale nighttime decisions cannot put residents back to bed. Daytime rests are bounded breaks, with no consecutive REST selection when the schedule calls for another activity, and are not offered when the plan changes within `rest_min_minutes`. Fatigue rises slowly enough (`fatigue_awake_per_minute`, one day and a half to saturate) that a normal day ends in bed rather than in afternoon naps. Fixed obligations (work, school, play, children's bedtime) start a few seeded minutes apart per person; a household still shares its meal times. Guards linger at patrol stops (`patrol_dwell_*`) and residents run from danger.

Residents at work occasionally take a one-cell step (`fidget_*`). Meals, lessons and tavern seats suppress these steps. Walkers pause between points around their destination. Children run out across the green and back toward a visible playmate. Local movement uses the routine task’s own route, checks for a clear path and releases it on interruption. All these destinations use the eight-pixel navigation grid.

Idle residents notice Den once per approach when they have a clear line of sight. During leisure, a friend may take a step toward him and a wary resident may step back. The normal crowd rules still let residents yield to passing traffic.

Wake context includes its cause and expires after five game minutes, 30 real seconds, or leaving the room. Waking does not imply morning. Door transitions update indoor/outdoor lighting immediately, using the current clock.

## Personal projects, households and weather

`ResidentAmbitions` tracks actual time spent working, studying, patrolling or getting to know neighbors. After 480 game minutes of practice, the resident can use free time for a twelve-minute outing to complete a milestone. The market, green and square provide different destinations. Finishing a milestone can earn a small premium from the treasury. Preparation survives interruptions and saving. Fixed duties and urgent tasks still take precedence.

Merchants and households share the `TownEconomy` market. Raw harvests settle before processing and baking. Low stock raises prices, and a surplus lowers them. A rotating adult shopper can buy food and put it in the household pantry. The shopper buys at a staffed counter. Settlement uses stored portions first and rotates which family has first access to scarce goods. A trusted neighbor with spare food may give a portion when the two residents meet. The economy models NPC transactions, with no player inventory purchases.

### Market stalls

The farmhand, fisher and baker walk to the produce, fish and bread stalls for work between 07:40 and 16:00. They take separate lunch breaks starting at 11:00, 11:50 and 12:40. The awnings protect trade from ordinary rain and snow. Downpours, blizzards and heatwaves close the stalls. An absent seller leaves the shutter down.

| Season | Produce | Fish | Bread |
| --- | --- | --- | --- |
| Spring | Radishes | River trout | Oat rolls |
| Summer | Berries | Perch | Honey cakes |
| Autumn | Apples | Smoked trout | Rye loaves |
| Winter | Turnips | Salt fish | Flatbread |

All three stalls draw from the existing food stock and price per portion. Households take turns shopping when supplies run low. Four game minutes of service require both parties at their respective positions. The seller's household keeps one coin from a completed purchase. The ledger records both parties, product, quantity and payment. Each participant can discuss their most recent sale or purchase that day, even after reloading. The overnight settlement still covers unmet food needs from remaining stock.

### Climate controls

In debug builds, press **F3** during play to open the climate controls. Click any season and weather combination, or use the arrow keys and Enter. Press **F3** or **Esc** to close the panel while keeping the selection. Select a highlighted option again to release just that override. **Reset both** returns to the seeded climate. The clock keeps running. The overrides expire on scene exit and are never saved. NPC actions and conversations still have normal consequences, so use a test save for experiments. Daily firewood accounting follows the actual calendar.

The HUD shows the season alongside the absolute day and time. Spring starts on day 1, summer on day 8, autumn on day 15 and winter on day 22. The cycle repeats every 28 days. `TownClimate` derives four-hour fronts from the map seed and absolute time. Loading a save preserves the weather without storing another clock. Seasonal daylight drives shadows, lamps and window light. Vegetation changes colour, with a persistent frosty palette in winter.

Fog can form before dawn. Summer afternoons can bring heatwaves and winter snow can turn into a blizzard. Rain, downpours, heatwaves and snow prompt residents to reconsider outdoor work and leisure. Lessons and patrols continue. Cold weather adds scarves and night travellers carry lanterns.

Fog and blizzards reduce outdoor sight to 45% of normal range. Downpours reduce it to 70%. Downpours and blizzards also reduce outdoor hearing to 60%. These limits apply before identifying witnesses and recording sightings. Awake residents share their local climate view with dialogue and decisions. Indoors they know the calendar and can hear rain or strong wind, but cannot describe the sky. Ask about weather or the season in offline conversation. Neighbours can also discuss conditions during small talk.

In winter families also buy firewood. A household that lacks food or winter fuel may have an ill member the next day. They rest while an available adult can fetch medicine at the market.

## Social decisions and knowledge

Residents initially know the names, jobs and homes of the other townspeople. Directed relationships vary in familiarity, trust and affection. Knowing a neighbor does not reveal their private memories, current position or death automatically.

The afternoon visit on the schedule represents free time. A resident may look for someone they recently saw at the market, square, garden or tavern. Only a personal sighting up to 50 game minutes old can guide a social visit. The resident goes to the remembered spot or an available stool. The optional `companion` field in the saved life record identifies whom they hope to meet. Each new activity clears it unless that activity chooses a companion.

Without a specific person in mind, sociability and the need for company determine whether the resident takes a stroll or looks for neighbors. Short replans keep the outing in the same place. These choices work offline. School, watch shifts, meals and emergency tasks retain their own rules.

On the social tick, `TownEncounters.mingle` rotates who gets the first invitation. Each initiator ranks visible neighbors by relationship, distance and interest in seeing someone new. Fear and grief draw people toward familiar faces. A recent conversation reduces the urge to repeat it, with the effect fading over three game hours. A resident can avoid an encounter if either participant distrusts or fears the other. The usual invitation and conversation checks still apply.

`TownBonds` updates once per pair per day after a delivered ordinary conversation. Shared history can lead to friendship, arguments, reconciliation and courtship between unrelated, unattached adults. Gossip follows its own trust rules. Friends can arrange to meet in the square the following afternoon. The player can also ask to meet tomorrow. Arrive between 17:15 and 18:00 in sight of the resident. They can only hold a missed promise against the player if they actually waited.

The optional model backend exposes the following routes.

| Endpoint | Decision |
| --- | --- |
| `POST /v2/cognition/select-goal` | Supplied activity choice and duration (`TownLife._choose_activity`) |
| `POST /v2/cognition/social` | Engage, topic, tone and willingness to linger |
| `POST /v2/cognition/listen` | Listener belief, memory admission, importance and bounded relationship effects |
| `POST /v2/cognition/utterance` | Whether and how a resident speaks about something they perceived |
| `POST /v2/dialogue/say` | Spoken words for an admitted exchange, using the dialogue provider |

The routes, tickets, outcomes and the retired v1 `/life/*` routes are described in [the cognition architecture](npc_cognition_architecture.md#decision-service-and-routes).

Conversations require proximity, line of sight, availability and individual cooldowns. At most three pairs converse concurrently. The listener gets a turn after a greeting. Resting residents do not initiate these encounters. Injury, death, player dialogue, separation and a session deadline invalidate pending results and release both actors. Model refusal or service failure never fabricates a conversation or new information. When the social judgment itself is unavailable, neighbors who met still stop and face each other for a few seconds (`greeting_min_seconds`..`greeting_max_seconds`, outcome `greeted_without_provider`): no words, memory, rumor or relationship change, only a small easing of each one's social need (`greeting_social_relief`), if even the local judgment is unavailable.

Audible exchanges generate speech bubbles when Den is nearby. Offscreen exchanges use the same social and listener decisions but omit dialogue generation. For an audible rumor, successful speech must precede the knowledge transfer. Speech stays direct, uses ASCII quote normalization, and follows the existing dialogue style rules. Bubbles fit their text up to `maximum_width`, wrap vertically and use the theme font at its native size; neither text nor its parent is scaled to fit.

Ambient dialogue has its own voice guidance: one immediate thought shaped by personality, familiarity and circumstance. Witnesses receive their own relationship to recognized participants; hearing alone never supplies identities. Each awake listener keeps at most six nearby utterances for 45 seconds so generation can respond to what others just said. Exact repeated long combat reactions are suppressed even when simultaneous requests return the same words. Player dialogue displays the speaker's actual profile name above the text at the native font size.

Only perceived events and admitted conversation claims/statements enter the rumor ledger. Each account retains its original observer, immediate source, chain, evidence basis, confidence and event ID. A listener cannot learn an account the speaker does not know. Accounts cannot circulate back through the same chain or gain confidence through repetition. Chains stop after four transfers. Each person keeps at most 32 recent accounts, expiring after three game hours or seven game days depending on importance/admission. Memory admission remains a separate listener decision.

Hearsay enters memory as `hearsay`, not an eyewitness event. Believed reports can change trust toward Den by at most 0.03 per admitted transfer; conversations can slightly change affection and familiarity between residents. World facts such as death are never changed by rumors. Town knowledge, activity, social history and attributed rumors reach subsequent player dialogue. Current concerns and feelings toward Den also inform routine and social decisions.

## Persistence and debugging

Town state is the `world.life` block of `user://npc_world_v2.json`, saved atomically with memories, minds and named deaths by `NpcSaveCoordinator`. Older saves (`npc_world.json`, `npc_memory.json`) are migrated once on load without a reset. Daily-plan revisions regenerate plans while keeping personalities, relationships and memories. No wall-clock catch-up is performed on restart. The existing explicit world reset clears life state together with the other world data. How migration treats old data is in [the cognition architecture](npc_cognition_architecture.md#file-and-migration).

With the game stopped, `tools/reset_npc_world.gd -- --confirm --keep-region` resets NPC memories, deaths and social/routine state while retaining the forest seed. The old v2 save is backed up (`npc_world_v2.json.reset-<unix time>.bak`) before replacement; omitting `--keep-region` also resets the region seed.

In Godot's Remote Inspector, select a resident and inspect **Town Life** (`runtime_life`): current activity and place, destination, personality, known townspeople, recent social exchanges, rumors and routine context. **Runtime Memory** shows admitted memories and recent dialogue. **Cognition** shows the current task, claims, goal scores, request outcomes, decision trace, commitments and pending evidence; use it first for a resident that appears stuck (see [the stuck-resident recipe](npc_cognition_architecture.md#recipe-inspect-a-stuck-resident)). Runtime diagnostics are removed from model context.

Restart the optional backend after changing its routes. The game uses local decisions during a transport outage.

## Validation

All automated provider tests use mocks and temporary saves. `tools/run_npc_cognition_checks.sh` (`.ps1` on Windows) runs the unit runner, the integration scripts (including the cognition matrix, soak and runtime smoke scripts) and the backend tests together; see [godot_testing.md](godot_testing.md#cognition-checks). With Godot installed, the town scenarios individually:

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --log-file /tmp/arcadia-unit.log --script res://tests/test_runner.gd
"$GODOT" --headless --path . --fixed-fps 60 --log-file /tmp/arcadia-traffic.log --script res://tests/integration/town_traffic_test.gd
"$GODOT" --headless --path . --fixed-fps 60 --log-file /tmp/arcadia-contacts.log --script res://tests/integration/actor_contacts_test.gd
"$GODOT" --headless --path . --fixed-fps 60 --log-file /tmp/arcadia-navigation.log --script res://tests/integration/actor_navigation_test.gd -- 60
"$GODOT" --headless --path . --fixed-fps 60 --log-file /tmp/arcadia-life.log --script res://tests/integration/town_life_world_test.gd
"$GODOT" --headless --path . --fixed-fps 60 --log-file /tmp/arcadia-interiors.log --script res://tests/integration/town_interiors_test.gd
cd tools/server
GODOT="$GODOT" npm test
```

The full-world HTTP test needs the locally installed licensed world assets and skips when those assets or `GODOT` are absent. It checks real actor movement, destination arrival, social speech, rumor transfer and save reload through mocked providers. The traffic scenario checks two opposing walkers passing a stationary actor. Unit tests cover source attribution, cancellation, save validation, seeded personalities, destination spacing and dynamic bubble sizing. Actual Jev activity preferences and generated prose still need playtesting; mocks validate the application behavior and contracts.

The contacts scenario exercises real player input at walking/running speeds and opposing NPCs in a corridor with a passing bay. The navigation scenario checks a wall detour and a pack reaching both attack approaches; pass `30`, `60` or `120` after `--` and match `--fixed-fps` to check different physics rates. Unit tests cover rounded footprints, cached routes, search budgets, overlap escape, blocked landings, wall occlusion and single-hit swings. The interior scenario also checks that a blocked entry preserves player position and camera limits. Stationary blockers keep their physics body enabled; disabling their entire process mode would remove the collision being tested.
