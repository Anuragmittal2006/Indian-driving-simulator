# Progress log (read this first in a new chat)

Game: Indian Driving Simulator (3D, Android). Engine: Godot 4.3 (GL Compatibility), arm64 only.
Build: GitHub Actions `.github/workflows/build.yml` -> container `barichello/godot-ci:4.3`, debug-signed APK,
published as a GitHub Release (`build-N`). Workflow also pushes its log to branch `ci-logs` (file `ci.log`).
Note: workflow shell must be `bash` (container default `sh` breaks `pipefail`).

## Phase 0 - DONE (build-1)
- Project skeleton, Android export preset, working APK pipeline.
- main.gd: endless road, red box car, auto-forward, touch left/right half to steer, km/h label.

## Next
- Phase 0.1: set `config/icon` in project.godot (currently warns "No project icon").
- Phase 1: proper controls (steer, accelerator, brake), better camera, road feel.
- Phase 2: Indian traffic AI. Phase 3: assets/environment. Phase 4: menus/missions/settings/FPS. Phase 5: polish + test ads.
