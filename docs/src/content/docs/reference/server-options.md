---
title: Server options
description: Everything Shop.Start accepts.
---

| Option | Default | Purpose |
|---|---|---|
| `StoreName` | `"Sonder_v2"` | ProfileStore name |
| `Mock` | `false` | Nothing is saved |
| `LogLevel` | | `Trace` to `Fatal` |
| `AutoSyncPasses` | `true` | Check passes on join |
| `AdminUserIds` | `{}` | Used by `Admin.IsAdmin` |
| `Migrations` | `{}` | Functions that update your custom fields, in order |
| `Promos` | `{}` | Promo codes |
| `BeforePrompt` | | Return `false` to block a prompt |
| `Analytics` | `false` | Roblox analytics |
| `Leaderboard` | `false` | Persistent top spenders |

## Operations

`Refund(userId, purchaseId, productId?)`, `Retry(userId, recordId)`, `Reconcile(player)`, `Transaction`, `Explain`, `Export`, `Erase` and `Health()`.

:::caution
Developer product refunds arrive by webhook. You need your own relay that calls `Shop.Refund`.
:::
