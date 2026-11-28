# Roblox Fighters

A 2D platform fighter for Roblox in the style of Smash Melee/Ultimate, built for combos: hitstun is
0.5 frames per knockback unit (Smash uses 0.4), light moves have early cancels, and there's an input
buffer, hitlag, DI and a combo counter. Movement and combat use a custom fixed-60Hz simulation instead of
Roblox physics. The camera, HUD and stages are custom too; the only Roblox piece left is the player's avatar.

## Run it

This is a [Rojo](https://rojo.space) project.

```bash
rojo build -o RobloxFighters.rbxlx
```

Open `RobloxFighters.rbxlx` in Studio and press Play. To edit live instead, run `rojo serve` and connect
the Rojo Studio plugin to an empty baseplate. Studio prints `[Fighter tests] all passed` in Output
on Play.

A training dummy (the tan fighter) is always on stage; press **R** to put it back at 0%. Press **M** (or the
top-right button) to switch stages, and **H** to hide the controls panel on the left:

- **The Void**: one flat stage, no platforms (Final Destination-style)
- **Sky Arena**: main stage with three soft platforms (Battlefield-style)

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move / aim | A D / W S (or arrows) | Left stick |
| Jump (tap = short hop, hold = full hop) | Space | A / Y |
| Attack (jab, tilts, aerials) | J + direction | X |
| Special (W+K = recovery) | K + direction | B |
| Smash attack | L + direction | Right stick |
| Shield / air dodge | Shift | Bumpers / triggers |
| Grab, then throw (direction, or attack = forward) | Shift + J, then A/D/W/S | Shield + X |
| Spot dodge / roll | Shield + S / Shield + A/D | |
| Fast fall / drop through platform | Tap S | Tap down |

Other mechanics: ledge grab (jump, up/in to get up, down/away to drop), wavedash (angled air dodge into the
ground), L-cancel (shield within 7 frames before landing an aerial), and out-of-shield up special / up smash.

## Layout

- `src/shared/Fighter.luau`: the simulation and all tuning constants (`C`). Change the game feel here.
- `src/shared/Moves.luau`: frame data, hitboxes and poses for every move
- `src/shared/Stages.luau`: stage geometry, blast zones and colors
- `src/server/main.server.luau`: builds stages, owns percent and combos, validates hits, runs the dummy
- `src/client/`: input, the local simulation, networking, and the procedural poses, camera, effects and HUD
- `tests/`: assertion checks for the simulation that run in Studio

Networking follows the usual Roblox pattern: each client simulates its own fighter and claims hits it
sees. The server checks reach, applies damage and knockback, and sends the launch to the victim.
