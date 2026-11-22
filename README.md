# Tank Ambush: Maze Royale

A four-player tank battle royale for Roblox. Tanks move hidden inside a small maze, then all players are revealed and fire at the same moment. Short rounds, shrinking walls and a sudden-death finale.

<!-- Add 2-3 screenshots or a short GIF here: garage, hidden phase, showdown -->

## At a glance

| | |
|---|---|
| Status | In development (Roblox, 2026) |
| Code | ~10,000 lines of Luau in 51 modules |
| History | 67 commits |
| Tooling | Rojo, Selene, luau-lsp, Python test harness and simulator |

## Features

- **Cheat-proof hidden movement.** Opponent positions are never sent to the client during the hidden phase, only at the showdown, so wall-hack exploits have nothing to reveal. The server validates speed, turning and wall collisions.
- **Adaptive AI opponents.** Five bot difficulty levels (reaction time, aim error, hiding behaviour, randomness) that adapt to the player's recent win rate. Bots only know what a human player could know.
- **Matchmaking.** Server-side queue that fills empty slots with bots after a short wait.
- **Ranking.** Multiplayer Elo rating, ranks, seasons and leaderboards.
- **Progression.** Garage with tank skins, shop, power crates, level-ups and persistent player data.

## Architecture

```
src/
  server/   match flow, matchmaking, bot AI, maze generation, player data (e.g. MatchServer, Matchmaker, BotBrain, MazeBuilder)
  client/   camera, controls, HUD, garage, effects (e.g. CameraRig, Controls, Garage, Hud)
  shared/   config, maps, maze grid, movement and shot rules used by both sides
tools/      Python test harness (mocktest) and match simulator
```

## Testing

`tools/mocktest.py` runs the game logic without Roblox. Example measurement: against a stationary target, level 1 bots hit about 10% of shots and level 5 bots 100%; most 4-bot matches end with a single winner.

## Development approach

I own the game design, balancing and testing. The code was written with an AI coding assistant (Claude Code) under my direction: I specified the systems, reviewed the changes and tested them in Roblox Studio with the automated tools above.

---
Levent Koçtaş · [LinkedIn](https://www.linkedin.com/in/levent-ko%C3%A7ta%C5%9F-13464623a) · levent.k2005@gmail.com
