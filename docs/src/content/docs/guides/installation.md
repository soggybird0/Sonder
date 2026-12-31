---
title: Installation
description: Add Sonder to a game with Wally and Rojo.
---

Sonder is published as `soggybird0/sonder`. It depends on ProfileStore, which Wally installs for you.

- [Latest GitHub release](https://github.com/soggybird0/Sonder/releases)
- [Creator Store asset](https://create.roblox.com/store/asset/84620306663953)

## 1. Add it to `wally.toml`

```toml
[place]
server-packages = "game.ServerScriptService.ServerPackages"

[dependencies]
Sonder = "soggybird0/sonder@1.0.0"
```

:::caution
The `[place]` entry is required. Sonder is a shared package with a server dependency, and `wally install` fails without it.
:::

## 2. Install

```sh
wally install
```

## 3. Map the folders in Rojo

```json
"ReplicatedStorage": { "Packages": { "$path": "Packages" } },
"ServerScriptService": { "ServerPackages": { "$path": "ServerPackages" } }
```

## 4. Before you play

- Publish the place and enable **API Services** in Game Settings, or use `Mock = true` while testing.
- Remove any other `ProcessReceipt` or `BindReceiptHandler` code. Sonder handles developer product receipts.
- Turn on the new Luau type solver if you want id autocomplete and typo errors.

Next: [Quick start](/guides/quick-start/).

## Check it worked

```luau
local Sonder = require(game:GetService("ReplicatedStorage").Packages.Sonder)
print(Sonder.Version) -- 1.0.0
```

| Problem | Fix |
|---|---|
| `wally install` mentions `server-packages` | Add the `[place]` section |
| `Packages` missing in Studio | Check the Rojo mapping and reconnect |
| ProfileStore not found | `ServerPackages` must be under `ServerScriptService` |
