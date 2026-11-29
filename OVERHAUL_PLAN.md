# Visual overhaul - phases

Honest scope: everything below is built in code or with models the user adds. Nothing is tested on a device by the
assistant (no Godot, no phone in its workspace) - every phase is a build for the user to try and report back.

| Phase | Content | State |
|---|---|---|
| 17 | Black / graphite / red glass theme, studio showroom (reflections, no ring), new main menu layout, garage in the same showroom, loading overlay with real stages, fades | done (needs phone test) |
| 18 | Racing HUD (glass info panel, nitro bar, digital speedometer + gear, animated countdown), smaller touch buttons, results fade | done (needs phone test) |
| 19 | Environments: road and ground textures (CC0 ambientCG / Poly Haven files added by the user), bridges, mountains, city detail | needs textures from the user |
| 20 | Cars: wheel spin and steering for imported wheels, suspension, brake lights for imported models, LOD, quality presets | after cars are tested |

Causes of the cartoon look (found in the code): procedural boxes for cars and scenery, flat single-colour materials with no
textures, no reflections (sky only), basic UI. Phase 17 fixes the UI and showroom lighting; textures and models need real assets.
