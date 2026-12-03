# Rule The World

An iOS app backed by a Next.js API server. This repository is a monorepo
containing both halves of the product:

- [`ios/`](ios/) — the native iOS app (`RuleTheWorld`), built with Swift/Xcode.
  See [ios/README.md](ios/README.md) for build/verification commands and
  [ios/Architecture.md](ios/Architecture.md) for architectural decisions.
- [`web/`](web/) — the API server for the iOS app: Next.js (App Router),
  better-auth, Drizzle/Postgres, deployed to Vercel. See
  [web/README.md](web/README.md) for local setup, auth, database, and
  deployment details.

## Player-facing terminology

- Use **tile** (singular) and **tiles** (plural) for individual map units in all player-facing copy, including accessibility labels, onboarding, permission prompts, maneuver descriptions, and errors. Do not call them hexes, hexagons, cells, or squares.
- Use **maneuver**/**maneuvers** for the collectible items (infiltrate, defend, explore, attack) that move troops around the map, and **troops** for the on-tile army strength shown instead of "score".
- Use **territory** for the land a player controls collectively, not as the name of a single tile. For example: “Capture tiles to expand your territory.”
- Technical identifiers, H3 geometry terminology, database/API fields, and template placeholders (such as `HexCell`, `cells`, `squares`, and `{squares}`) may retain their existing names; they are not player-facing terminology.
