# Progress log (read this first in a new chat)

Game: Indian Driving Simulator (3D, Android). Engine: Godot 4.3 (GL Compatibility), arm64 only.
Build: GitHub Actions `.github/workflows/build.yml` -> container `barichello/godot-ci:4.3`, debug-signed APK,
published as a GitHub Release (`build-N`). Workflow also pushes its log to branch `ci-logs` (file `ci.log`).
Note: workflow shell must be `bash` (container default `sh` breaks `pipefail`).

## Phase 0 - DONE (build-3 is the first working APK)
- Project skeleton, Android export preset, working APK pipeline.
- main.gd: endless road, red box car, auto-forward, touch left/right half to steer, km/h label.

## Working rules (from the user)
- NEVER code all vehicle types at once. One vehicle type per phase.
- Every phase ends with: working build, commit, and an update of this file (what is done, what is next),
  so a new chat can resume from here without redoing earlier work.
- User describes real Indian traffic behaviour; it is recorded in TRAFFIC_BEHAVIOR.md (one section per vehicle type)
  and turned into parameters ("personality numbers") for that vehicle's AI.

## Roadmap
- Phase 0.1: set `config/icon` in project.godot (build warns "No project icon").
- Phase 1: player car controls (steer, accelerator, brake), camera, driving feel.
- Phase 2a: generic traffic framework (spawning, lanes-less movement, personality params). No real vehicle types yet.
- Phase 2b: bikes. 2c: cars. 2d: autos / e-rickshaws. 2e: trucks / buses.
- Phase 2f: pedestrians / cycles / carts. 2g: animals and obstacles (cows, dogs, speed breakers, potholes).
- Phase 2h: horn, signals, junction behaviour, chaos tuning.
- Phase 3: assets/environment. Phase 4: menus, missions, settings, FPS meter. Phase 5: polish + test ads.

## Status
- Currently: waiting for user's traffic-behaviour descriptions (TRAFFIC_BEHAVIOR.md not started yet).
