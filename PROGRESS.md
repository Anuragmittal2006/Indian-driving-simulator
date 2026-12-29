# Progress log (read this first in a new chat)

Game: Indian Driving Simulator (3D, Android). Engine: Godot 4.3 (GL Compatibility), arm64 only.
Build: GitHub Actions `.github/workflows/build.yml` -> container `barichello/godot-ci:4.3`, debug-signed APK,
published as a GitHub Release (`build-N`). Workflow also pushes its log to branch `ci-logs` (file `ci.log`).
APK signing: permanent `debug.keystore` is committed (debug-only key, alias androiddebugkey / pass android) so every build
installs OVER the previous one; version code = workflow run number. (build-3/build-4 used random keys: uninstall them once.)
Note: workflow shell must be `bash` (container default `sh` breaks `pipefail`).
Local checks (Claude's sandbox): Godot 4.3 binary from github.com/godotengine/godot releases works headless;
`xvfb-run` + mesa gives real screenshots (`--rendering-driver opengl3`). GitHub job-log download is blocked in the sandbox,
so read `ci.log` from branch `ci-logs` via the contents API.

## Working rules (from the user)
- NEVER code all vehicle types at once. One vehicle type per phase.
- Every phase ends with: working build, commit, and an update of this file (what is done, what is next),
  so a new chat can resume from here without redoing earlier work.
- User describes real Indian traffic behaviour; it is recorded in TRAFFIC_BEHAVIOR.md (one section per vehicle type)
  and turned into parameters ("personality numbers") for that vehicle's AI.
- User talks Hinglish; reply in Hinglish, short, mobile-friendly.

## Code map (all procedural, no editor needed)
- `main.gd` wires everything: world, player car, camera, HUD; SPOT cycles spawn points, RESET respawns.
- `scripts/mesh_builder.gd` one-mesh vertex-colour quad/box collector (winding is auto-fixed from the normal).
- `scripts/world.gd` the test map + sky/fog + `spots` + `zone_name(pos)`.
- `scripts/player_car.gd` arcade bicycle-model car (accel/brake/reverse, speed-limited steering, body pitch/roll).
- `scripts/signals.gd` traffic lights (38 s cycle, countdown labels). API: `world.lights.state_for_arm(id)` (0 red,1 yellow,2 green), `remaining_for_arm(id)`.
- `scripts/chase_camera.gd` chase + driver view (CAM button). `scripts/hud.gd` multi-touch buttons, speedometer, FPS.
- Car updates in `_process` (not physics) to stay smooth at 120 Hz.

## Map conventions (important for traffic AI later)
- Chauraha at origin, junction box 24x24 (J=12). Four straight arms, traffic keeps LEFT.
- Arm coords: s = distance outward from centre, t = sideways (t>0 = right when looking outward).
  Lane coming INTO the centre is t>0; going OUT is t<0. Helper `_p(dir, s, t, y)` converts to world.
- North (-Z) 3000 m highway: 2 lanes x 3.5 m each way, 2 m raised median, 1.5 m shoulders, dashed lane lines.
- East (+X) 1800 m narrow road 5 m wide (~1.5 lane), worn asphalt, NO markings.
- South (+Z) 2500 m 2-lane road 7 m, dashed centre line, solid edge lines.
- West (-X) 1200 m market road: 2-lane like south + raised footpaths + ~200 shop buildings both sides (2-5 floors, awnings, signboards, windows), electric poles. Buildings start at s=J+16 and run 1044 m.
- Every arm has zebra + stop line at the junction (narrow road has none) and a dead-end turn-around pad + barrier at the far end.

## Phase 0 - DONE (build-3): pipeline test.
## Phase 1A - DONE (see latest release): player car + 4 roads + junction (no signals, no buildings yet).
- Verified locally: 0-100 km/h ~10 s, brake 3.6 s from 134 km/h, steering limited at speed, screenshots OK.
- Awaiting the user's feel-test on phone (controls, speed feel, camera).

## Phase 1B - DONE (see latest release)
- Traffic lights at all 4 approaches (+ second head on highway median), countdown numbers; clock starts so NS is red / EW green.
- Market buildings, electric poles, highway street lights, km posts (every 500 m on each arm).
- Narrow road: ~47 potholes + gentle undulation. `world.surface_offset(pos)` gives surface height; player car samples 4 wheels
  and runs a spring-damper (body bounce/pitch/roll), small speed loss + tiny yaw kick when a wheel drops into a pothole.
- Lights are NOT enforced on the player; traffic AI (Phase 2) must obey them.

## Phase 1C - DONE (see latest release): thele + crowds on market footpaths
- ~160 thele (fruit/veg, food cart, clothes, tea; many with umbrellas) on both footpaths, 4-9 static people around each
  (some spill onto the road edge). World keeps `world.stalls` (s, t, side) for pedestrian AI. Static for now, no collision yet.

## Phase 1D + 1E - DONE (see latest release): walking pedestrians, sudden crossings, accident feedback
- `scripts/pedestrians.gd` (details in TRAFFIC_BEHAVIOR.md "Implemented"). HUD shows "Hit N  Avoided M". Local test results:
  50 km/h no brake -> hit; brake 0.7 s -> stops ~3 m short; brake 0.9 s -> hit; 80 km/h brake 0.7 s -> stops ~5 m short.
- Cost ~0.9 ms/frame on desktop (far people refreshed every 4th frame). Pedestrians only on the market road for now
  (not yet on highway/other roads, no zebra-crossing walkers at the chauraha).
- Known simplifications: pedestrians do not avoid a stationary car; thele/static crowd have no collision; cars are not hit-tested vs thele.

## Phase 1F - DONE (see latest release): tuning + horn + sounds (user feedback after build-8)
- Pedestrians now hug the road edge in single file (~10-15% of a lane); ~20% of singles/pairs walk inside the lane (t 1.9-2.5).
- HORN button (also H / Space on keyboard): people ahead in the car's path wait 0.35-1 s, look at the car and drift to the road edge slowly (`peds.on_horn()`).
- HUD: bigger buttons, moved inward (margin = 8.5% of width), HORN button above BRAKE.
- Sounds (all procedural, generated by `python3 tools/gen_audio.py` into `audio/*.wav`, loaded by `scripts/audio.gd`):
  engine (pitch follows a 6-gear model), car horn (loop), market ambience (babble, vendor calls, far honks; louder near the market road),
  accident thud+gasp, and `horn_bike.wav` (ready for Phase 2b bikes).

## Phase 1G - DONE: settings + crowd tweak (build-10)
- HUD gear button -> Settings panel with 2 sliders (People/crowd sound, Car engine sound); saved in user://settings.cfg.
- Crowd: 190 people pool, groups walk two abreast (~25% of a lane), singles at the edge.

## Phase 2a - DONE (see latest release): TRAFFIC FRAMEWORK with generic box vehicles
- `scripts/traffic.gd` (header comment explains it). Max 70 vehicles in a +-320 m window around the player on all 4 arms
  (density per 100 m per direction: highway 0.8, south 0.9, narrow 0.5, market 2.0), speed ranges per road (km/h): highway 60-100,
  2-lane 40-70, narrow 20-40, market 10-25. Keep left, follow lane centres (highway 2 lanes each way), drive straight through the chauraha
  onto the opposite arm. IDM car-following; stop for the player, for walking people on the market road (nudge sideways / slow to 15 km/h near them),
  for red lights at the stop line (6% "jumpers" ignore red) and do not enter the box while cross traffic is inside.
- Every vehicle has personality numbers: aggression, patience, honk, light_jump, behavior ("overtaker" 80% / "calm" 20% - for Phase 2b bikes).
- Player-vs-vehicle overlap = "Vehicle crash" overlay (HUD shows Hit / Avoided / Crash / Vehicles). `traffic.reset()` on respawn.
- Local sim results: 0 overlaps, 0 red-light violations by normal drivers over 240 s, ~0.34 ms/frame desktop.
- Vehicles are plain boxes (body + cabin, MultiMesh). Lane changes / overtaking are NOT implemented yet (that is Phase 2b with bikes).

## Phase 2b - DONE (see latest release): BIKES (in `scripts/traffic.gd`, `_decide_bike`)
- ~55-70% of vehicles are bikes (per-road share). Drawn as 4 MultiMeshes (frame, 2 wheels, rider torso, helmet head), lean when weaving.
- 20% "calm": keep to the road side (shoulder/left edge) at 28-65 km/h (market ~30, highway ~60). 80% "overtaker": desired 30-50 (market) ... 80-110 km/h (highway).
- Brain: lateral bins of 0.4 m across the usable road (own side, oncoming lane, shoulder; never the highway median). Every obstacle (vehicles both directions,
  also through the junction, the player, walking people, red-light wall) blocks the bins it covers with a SAFE SPEED (can still stop even if the obstacle brakes hard).
  The bike picks the bin with the best reachable speed (small bonus for its old choice / preferred t), moves laterally at up to 2.2 m/s and drives at the safe speed:
  it squeezes through any gap that is wide enough at full speed, never cuts in front of a vehicle that has no room to brake, waits in the other lane if it must,
  and stops before a collision. Deadlock breaker: stuck > 5 s (not at a red light) => 3 s "ghost" against oncoming vehicles.
- Overtakers honk continuously while passing (horn_bike.wav on a pool of 6 AudioStreamPlayer3D following the nearest honking bikes); horn stays 0.5 s after the pass.
  Overtakes happen on both sides (verified: outer shoulder/left lane on highway, oncoming lane/right on 2-lane roads).
- Bikes obey red lights (15% jumpers) and filter forward between queued vehicles. Local sim: 0 player crashes, overtakers avg ~45 km/h in dense test traffic.
- Known: a few tiny overlaps (<0.3 m) in red-light queues / head-on ghost passes (visual only); AI tick ~1 ms desktop (decisions every 4th frame per bike).

## Phase 2b.1 + 1H - DONE (build-13): bike horn tuning + camera views
- Bike horn (overtakers only, calm bikes never honk): coming up behind a slower vehicle -> 2-3 short beeps once per vehicle; when really passing, half of the bikes
  (`horn_style` "cont") blow one continuous horn until the pass ends (+0.6 s), the other half ("beeps") only beep-beep; no room after the beeps -> follow quietly, wait,
  then pass with the horn. Pedestrians ahead -> 1-2 beeps (4 s cooldown). Beeps = 0.2 s on / 0.18 s off using the looping horn sample.
- Camera: CAM button cycles chase -> driver -> HIGH (further back/above). Drag a finger on an empty part of the screen to look around (even fully behind), it springs back.
  REAR button toggles a rear-view mirror (second camera in a SubViewport 560x190, flipped like a mirror, rendered every 2nd frame) placed left of the top buttons.

## Phase 2c + 1I - DONE (build-14): CARS (planner shared with bikes) + tilt steering
- Cars now use the SAME lateral planner as bikes (`_decide_bike` in traffic.gd, name kept) with per-vehicle numbers: `react` (reaction time: bike 0.4, normal car 1.1, rash 0.5),
  `bb` (planned braking), `lat_rate`, `lat_w`/`pref_w` (cost of leaving the preferred lane centre), lateral margin (rash 0.05 m, normal 0.25 m, bike 0.14 m).
  Cars use `ROAD_T_CAR` (highway: own carriageway only, other roads: whole road incl. oncoming lane).
- Normal cars: stay in lane, change lane to overtake only when it is worth it and safe (highway lane change + return; market: nearly always queue), never cut in front of a car
  that has no room to brake. RASH cars (RASH_P: highway 20%, south 15%, east 12%, market 0%) are PURE WHITE, faster (x1.3), tiny margins: squeeze between two cars at full speed,
  never wait, honk needlessly (beeps every ~3 s when tailgating, continuous horn when passing). Everybody else is colourful (COLORS has no white/grey/black).
- AI car horns use `audio/horn_car.wav` through the same 8-player AudioStreamPlayer3D pool as bike horns (pitch varies per vehicle).
- Tilt steering: Settings -> Steering control: ARROWS / TILT / FLIP TILT (saved). Uses Input.get_accelerometer(): steer = -accel.x/4.5 (landscape, wheel-like), dead zone 0.06;
  FLIP TILT reverses it if a device feels backwards (not testable in the sandbox - check on the phone).

## Phase 2c.1 (build-15): traffic ahead of a fast player + speed variety
- Problem found by the user: driving 80-90 km/h the road ahead was empty and all NPCs had similar speeds.
- Fix: the traffic window extends 9 m per m/s of player speed ahead; density is now balanced SEPARATELY behind and ahead of the player (`_manage_spawns` halves),
  higher densities (highway 1.8/100 m/direction, south 1.6, east 1.0, market 3.0), MAX_V 140. Far vehicles (>200 m) think every 8th frame.
- Speeds: every driver has a personal factor (`_speed_factor`, N(1,0.18) clamped 0.7-1.3); cars highway 45-100 km/h, rash (white) 105-135 (highway), 85-115 (2-lane), 55-80 (narrow);
  overtaker bikes highway 65-125. `_pick_v0()` is the single place for desired speeds.

## Phase 2d - DONE (build-16): TRUCKS + night mode
- Trucks (`type` "truck", 8.6 x 2.5 m, drawn as cab + cargo + chassis MultiMeshes): share of traffic north 14%, south 8%, east 5%, market 2%.
  They use the shared planner with heavy-vehicle numbers: planned braking 4.5, reaction 1.4 s, slow acceleration, big lateral margins, lane-change costs lat_w/pref_w 1.4
  (so they only leave their lane when the vehicle ahead is VERY slow (< ~7 m/s relative) or stopped, then return). Highway: 80% spawn in the fast (divider-side, inner) lane.
  Desired speeds `TRUCK_KMH`: highway 55-75, south 32-52, east 18-32, market 8-16. `ROAD_T_TRUCK` = lateral range of a truck centre.
- Night mode (Settings -> Time of day DAY/NIGHT, saved): `world.set_night()` (dark sky/fog, dim moonlight), the player car gets a SpotLight3D headlight, and `traffic.set_night()`
  turns ~10% of trucks rash (pure white, 95-112 km/h on the highway, small lane-change costs) - the empty trucks. At day they calm down again.
- Local tests: slower blocker -> truck follows; very slow/stopped blocker -> truck moves to the other lane.
- NO truck horn yet. 3-wheelers (autos, e-rickshaws): user has NOT yet described their behaviour -> ask the user first (Phase 2e).

## Phase 2e - DONE (build-17): 3-WHEELERS (autos), `type` "auto" in traffic.gd
- Model: front wheel + fender, open body, coloured roof (green/black/yellow styles), rear wheels, driver and optional passenger (reuses bike rider boxes + ptorso/phead), blinking indicator.
  Size 2.7 x 1.45 m. Share of traffic: market 12%, south 8%, east 6%, highway 3%. Desired speed AUTO_KMH (<= ~55 km/h everywhere, market 8-18), hugs the left edge (pref t = edge).
- Bike-like nose, wide rear: the planner looks for gaps as wide as the FRONT WHEEL (`plan_w` 1.0) but blocks with the real width (1.45) once beside an obstacle
  -> it often gets stuck half-way in a gap. Overtakes only with plenty of room (lateral move needs path speed >= max(6, 0.8 v)) so no sharp overtakes.
- Passenger cycle (`_auto_logic`, not on the highway, only when |s|>45 m): cruise -> pull (indicator, brakes, slides to the kerb ignoring who is behind) -> wait 5-11 s (passenger
  gets in/out) -> merge (indicator, dives sharply into a gap of only ~2 m behind a vehicle, lateral rate 1.6, strong pref to its lane) -> inline (stays in the line 8-14 s) -> cruise.
- Voluntary slowing is now gentle for ALL vehicles (max 3.8 m/s2 when only the driver's own desired speed is lower; obstacle-forced braking stays up to 9).
- NOT done yet: auto U-turns (needs galis/side roads, map phase 3), auto horn, e-rickshaws.

## Phase 4a - DONE (build-18): refinement round after the user's play-test
- **Pedestrians** (`pedestrians.gd`): CROSS_CHANCE 0.05; 85% of crossers are "careful": they stand at the kerb and only step out when `_cross_threat()` says the player AND all traffic on
  the market road leave the whole crossing free (+1.2 s margin, nothing beside/in front of the kerb); while crossing they re-check every 0.15 s: less than half way -> run back,
  more than half way -> hurry. 15% are "risky" (old near-miss behaviour, counted in "Avoided"). Waiting people nearly stop walking.
- **Horn sliders** (Settings -> HORN, live, saved): overall amount, honking at pedestrians, bikes beep-beep / continuous, rash cars beep-beep / continuous, rash cars needless honking,
  plus a live counter "Honking right now: N vehicles". Per overtake the vehicle rolls ONCE: continuous / beep-beep / silent (`pass_mode`). Current DEFAULTS (settings_panel.gd): master 0.6,
  ped 0.3, bike beep 0.5 / cont 0.3, rash car beep 0.5 / cont 0.5, needless 0.3. **TODO next chat: the user will tell the numbers he likes -> put them into DEFAULTS.**
  Measured: all sliders 100% = ~9 vehicles honking at once (the old, too noisy behaviour); defaults ~2.5; master 0 = ~0.
- **Settings screen** is now a proper tabbed screen (`scripts/settings_panel.gd`): DISPLAY (mirror, FPS, counters), CONTROLS (ARROWS/TILT, flip, sensitivity), SOUND (people, engine, horn volume),
  HORN, WORLD (DAY/NIGHT, traffic amount). It does not block driving; touches inside it do not steer the camera (`hud.ui_block`). The old settings code inside hud.gd is dead code (delete in cleanup).
- **Vehicle steering realism** (`_move` in traffic.gd): vehicles have a heading offset psi (rate-limited: bike 3.0 rad/s max 0.55, car 1.4/0.3, rash car 2.0/0.4, truck 0.7/0.18, auto 3.5/0.85) and only
  move sideways because they move forward -> smooth S-curves instead of sliding sticks; yaw = real heading.
- **Yielding**: a vehicle stuck in the wrong lane (> 1.6 m from its preferred lateral position and blocked) triples its wish to return, halves the gap it needs and slips back into its line.
- **Deadlock breaker**: stuck > 5 s = ignores oncoming vehicles for 3 s; stuck > 9 s = passes through others for 4 s, or vanishes if it is > 80 m from the player (fixed a growing jam at the junction exit).
- **Highway board**: big green board "BAKRA / RIHAAN ROAD" with a white arrow pointing right, 900 m out on the left of the outbound highway carriageway (world.gd `_highway_board`).

## Roadmap
- NEXT (suggested order): small things the user wants (ask which), then Phase 3a MAP (see TRAFFIC_BEHAVIOR.md "Map wishes": curvy 2-lane and narrow roads, loops joining highway<->narrow road and
  2-lane<->market far end, 90-degree galis/side roads). This needs a rewrite of the straight "arm" coordinate system (world.gd, traffic.gd, pedestrians.gd, signals.gd)
  into path-based roads (polyline with s along the road, t sideways) - do it in sub-phases: 3a-1 path roads + curves + loops, 3a-2 galis and merging traffic.
  Then Phase 2d TRUCKS (spec in TRAFFIC_BEHAVIOR.md).
  The user's bike spec is already in TRAFFIC_BEHAVIOR.md ("Bikes"): squeeze through any gap at full speed, never crash (stop just before),
  continuous horn while overtaking (stops after), overtake from BOTH sides. `audio/horn_bike.wav` is ready (use AudioStreamPlayer3D on each bike).
- Phase 2a: generic traffic framework (spawning, lane-less movement, personality params). No real vehicle types yet.
- Phase 2b: bikes. 2c: cars. 2d: autos / e-rickshaws. 2e: trucks / buses.
- Phase 2f: cycles / carts (pedestrians moved to 1D/1E). 2g: animals and obstacles (cows, dogs, speed breakers, potholes).
- Phase 2h: horn, signals, junction behaviour, chaos tuning.
- Phase 3: assets/environment. Phase 4: menus, missions, settings (steering wheel / tilt option, 3D quality), FPS meter. Phase 5: polish + test ads.

## Status
- User has NOT yet described traffic behaviour (TRAFFIC_BEHAVIOR.md not started).
