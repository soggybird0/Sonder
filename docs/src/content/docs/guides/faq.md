---
title: FAQ and troubleshooting
description: Common questions and errors.
---

## Errors

**"call Shop.Start() before using Shop.Economy"**
Another script ran first. Call `Start` in one server script, and use player data after `Shop.Ready`.

**Everything returns `NotLoaded`**
The player's data is not ready, or `Start` was never called.

**"[Sonder.Schema] ... AssetId must be a positive integer"**
A placeholder such as `0` is still in your catalog.

**"AssetId is used twice"**
Two products share a number.

**The client hangs at `Client.Start()`**
It waits for the server. Check the server script ran without errors.

**A purchase prompt opens but nothing arrives**
Look in the server output for the product id. Make sure the id matches and nothing else sets `ProcessReceipt`.

## Questions

**Can players cheat by firing remotes?**
They can ask for a prompt, a purchase with their own currency, or a claim. The server checks each one. There is no request that adds currency.

**Can I keep my existing data system?**
Yes. Sonder uses its own store. Use `Deliver` to write rewards into yours.

**Can I add products after release?**
Yes. Do not rename or reuse existing ids.

**How do I change a price?**
Robux prices are set on Roblox. Coin prices are in your `Offers`.

**Do refunds happen automatically?**
Passes are re-checked on join. Developer product refunds need your own webhook relay that calls `Shop.Refund`.

**Is saved data limited?**
Roblox allows 4 MB per key. Purchase records are never deleted, so only a player with many thousands of purchases would get near it.

**How do I delete a player's data?**
`Shop.Erase(userId)`. Use `Shop.Export(userId)` for a copy.
