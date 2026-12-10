# Nitro Strike

A Rocket League Sideswipe–style 1v1 car soccer game for Roblox, written in Luau.

## Features

- **Arcade car physics** (`CarPhysics`): driving on walls and ceilings, jumps, double jumps, directional flips, boost, air control and landing assist, on a 2D plane.
- **One physics module on both sides**: the owning client simulates the player's car, and the server uses the same module for bots.
- **Bot AI** (`BotBrain`) with three difficulties. It produces the same input a player does and predicts where the ball is going.
- **Match system** (`Match`): up to 6 arenas run at once, with kickoff countdowns, goal detection, overtime, forfeits and per-player stats (goals, shots, saves, score).
- **Matchmaking** (`MatchService`): an online 1v1 queue or a bot match.
- **Saved profiles**: loadout, keybinds, wins, matches and goals. Saves use `UpdateAsync` with retries, and nothing saves if loading failed, so a failed load can't overwrite real progress.
- **Server-side checks**: loadout and keybind changes are validated, and the car-state remote is rate-limited with a token bucket.
- **Client**: rebindable keyboard, gamepad and touch controls; a dynamic side-view camera; garage customization; HUD and results screen; effects and sounds.

## Structure

```
src/
  shared/   ReplicatedStorage.NitroStrike   (Config, CarPhysics, Cosmetics)
  server/   ServerScriptService.NitroStrike (MatchService, Match, CarFactory, BotBrain)
  client/   StarterPlayerScripts.NitroStrikeClient (App, CarController, CameraController, Input, Effects)
```

This repo has the code only. The arena, car and ball models (made in Blender), the UI and the remotes live in the Roblox place file.
