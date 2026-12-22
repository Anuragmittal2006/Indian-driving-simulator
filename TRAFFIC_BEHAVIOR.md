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

## Bikes / cars / 3-wheelers / trucks / buses / cycles / animals
- (not told yet - ask the user one vehicle type at a time, when its phase starts)

### Implemented (Phase 1D + 1E, `scripts/pedestrians.gd`)
- Walkers exist only on the market road, within +-230 m of the player (pool of 140 people, MultiMesh). 50% singles, 25% pairs, 25% groups of 3-4
  (group walks side by side near a lane edge, ~1.7 m wide = ~47% of a 3.5 m lane).
- CROSS_CHANCE = 10% of walking entities are "crossers". A crosser steps out when the player's car is `d_target` metres away:
  `d_target = v*0.7 + v^2/(2*9) + 2.5 m`, walking speed chosen so it reaches the car's lane centre exactly when the car would arrive.
  Brake within ~0.7 s -> car stops ~3 m (about 10 ft) before them. Brake 0.9 s late or never -> hit. Only "armed" if seen from far (never an unfair last-moment step-out).
- Hit = car body overlaps a person while |speed| > 1 m/s: person is thrown and lies down, big red "ACCIDENT!" overlay, camera shake,
  car loses 45% speed, counters "Hit N / Avoided M" on HUD. Game continues (testing phase). Walking people are also hit if the car runs into them.
