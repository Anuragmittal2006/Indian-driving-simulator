# Indian traffic behaviour (told by the user, an Indian bike + car driver)

One section per road-user type. Written down so any new chat can continue without asking again.
Implement ONE type per phase (user's rule).

## Footpaths, thele and pedestrians (told in chat after Phase 1B)
- In India footpaths are occupied by **thele** (handcarts) and stalls, with crowds around them. Pedestrians therefore walk on the road.
- **Quantity of people must stay HIGH** - India has a lot of people; do not reduce crowd counts, especially around thele.
- Pedestrians walking on the road: 1-2 people take little space. A group of 3-4 together takes **at least 25% of one lane's width**,
  so cars have to slow down and steer around them. This "slow down, squeeze through" experience is the core of the traffic feel.
- Pedestrians **cross the road even when vehicles are coming fast**, so the player has to brake suddenly.
- Among people walking along the side: roughly **1 in 10 people** (a PROBABILITY per person, NOT "every 10 m") will suddenly cross the road.
  Timing of the crossing: the oncoming car should miss them by only **a few feet** if the player does nothing special -
  not super safe, not extremely close. If the player brakes: safe. If the player does NOT brake: **accident guaranteed**.

## Bikes (told by the user after build-8; to be implemented in Phase 2a framework + 2b)
- Bikes just **speed up**: wherever they see a gap they **squeeze in at FULL speed**, even if there is no room ahead of the car in front;
  if needed they end up waiting/standing in the other lane, but they still push in.
- If there is even a small gap through which a bike *can* pass, it goes for it at full speed.
- They must **never actually crash**: a bike stops just before an accident happens (it brakes at the last moment).
- **Overtaking**: the bike blows a **continuous horn the whole time it is overtaking**, so the vehicle being overtaken knows; horn stops when the overtake is finished.
- Overtaking happens from **BOTH sides**. Traffic keeps left, so the "proper" overtake is from the right, but bikers (especially) also overtake on the
  LEFT whenever there is space on a car's left. Horn is always blown.

## Bike mix (told after build-9; for Phase 2b)
- Not all bikes behave the same. Out of every 10 bikes: **2 are calm** - they ride normally along the road side at ~30-60 km/h depending on place
  (slow in the market, faster on the highway). The other **8 always overtake** and keep weaving/squeezing forward as described above.
- Each bike therefore gets `behavior = "calm"` (20%) or `"overtaker"` (80%).

## Pedestrian tuning after build-8 (user feedback)
- Walkers must NOT block the road too much: people on one side should cover only a small part of a lane so a car can still use that lane
  and just steers slightly into the other lane to pass. (build-8: single file ~13% felt unnatural -> build-10: singles ~13%, pairs/groups of 3-4 walk
  two abreast, staggered, ~25% of a lane. User asked for slightly more crowd too: 190 people pool.)
- Some walk in the lane; when the player **honks**, they step aside slowly and "arrogantly" (late, lazy, looking back at the car).

## Sound (user wants atmosphere)
- Market crowd / vendors / distant honks ambience, car engine, horn.

## Cars (told after build-13; Phase 2c)
- Same idea as bikes but milder: only about **2 of 10 cars are "rash"** (highways etc.). Rash cars are drawn **completely white**, every other car is colourful
  (so the user can spot rash drivers while testing).
- **Normal cars**: in the market everybody tries to stay in line (queue); if there is still a real gap they may slip past from the side.
  On highways they are NOT limited to one lane: a slow driver can be in the fast lane, so a faster car moves to the other lane, overtakes and comes back.
  That is normal driving, not rash.
- **Rash cars**: want to overtake even if both lanes have cars; the moment there is a small gap they go through between the two at full speed,
  never wait (if one lane is blocked/stopped they swerve into the other one), and honk needlessly.
- **Single (2-way) roads**: a car overtakes only if the oncoming car can be avoided (just like a bike would squeeze past); otherwise it follows.

## Trucks (told after build-13; Phase 2d, NOT built yet)
- The calmest vehicles. They drive in the **fast lane (divider side)** at normal speed, in line, relaxed.
- Only ~**1 in 10 is rash, and only at night** (they are empty trucks with no load, so they speed).
- Otherwise they never overtake, EXCEPT when the lane ahead is very slow or stopped/broken down: then they shift to the other lane, pass and come back to their lane.

## Map wishes (told after build-13; Phase 3a/3b, NOT built yet)
- Make the 2-lane road and the narrow (unmarked) road **curvy**. Connect ALL roads into loops: the highway keeps going with long curves/straights
  and joins the narrow road; the 2-lane road winds round and joins the far end of the market road.
- Add small connecting roads (**galis**) at **90 degrees**: in the market road, and on the 2-lane and narrow roads (not on the highway). Bikes and cars suddenly
  merge/join the main road from them (no gentle highway-style merge). The galis and connecting roads should also connect to each other.

## 3-wheelers = autos (told after build-16; Phase 2e)
- Front is like a bike (single wheel in the middle) -> tries to squeeze in anywhere like a bike; the rear is like a car (wide) -> often cannot actually get through.
- Designed to turn very sharply in a circle; because the front wheel is in the middle, the driver behind cannot predict whether it is turning.
- NOT on highways for passengers, but on all other roads it stops at the SIDE to pick up / drop passengers. When free again it turns sharply into the (tiny) gap between
  the player's car and the car ahead: the front wheel is already in so the car behind cannot move; as the front car pulls away it slides in completely and ends up in the
  same line; then it tries to overtake again somehow.
- Slow: max ~60 km/h even on the highway, always hugs the left edge. Overtakes only when there is plenty of room (it can topple over in a sharp manoeuvre).
- Otherwise follows the rules. Bad habit: squeezing into gaps; sometimes makes a U-turn (with indicator or hand signal) - U-turns matter once galis exist (it drops a passenger in a gali and leaves from elsewhere).

## Buses / cycles / animals / other small things
- (not told yet - ask the user one thing at a time, when its phase starts)

### Implemented (Phase 1D + 1E, `scripts/pedestrians.gd`)
- Walkers exist only on the market road, within +-230 m of the player (pool of 140 people, MultiMesh). 50% singles, 25% pairs, 25% groups of 3-4
  (group walks side by side near a lane edge, ~1.7 m wide = ~47% of a 3.5 m lane).
- CROSS_CHANCE = 10% of walking entities are "crossers". A crosser steps out when the player's car is `d_target` metres away:
  `d_target = v*0.7 + v^2/(2*9) + 2.5 m`, walking speed chosen so it reaches the car's lane centre exactly when the car would arrive.
  Brake within ~0.7 s -> car stops ~3 m (about 10 ft) before them. Brake 0.9 s late or never -> hit. Only "armed" if seen from far (never an unfair last-moment step-out).
- Hit = car body overlaps a person while |speed| > 1 m/s: person is thrown and lies down, big red "ACCIDENT!" overlay, camera shake,
  car loses 45% speed, counters "Hit N / Avoided M" on HUD. Game continues (testing phase). Walking people are also hit if the car runs into them.
