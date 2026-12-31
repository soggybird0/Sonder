---
title: Schema & Declare
description: Catalog definition helpers.
---

`Sonder({ ... })` takes your whole catalog and validates it at startup. A bad definition errors immediately with a `[Sonder.Schema]` message.

## Sections

`Currencies`, `Products`, `Offers`, `Items`, `Quests` and `Seasons`. Only `Products` is required. Promo codes do **not** go here (see [Promos](/modules/promos/)).

## Product builders

| Builder | Sells | Default reward |
|---|---|---|
| `Sonder.Consumable(assetId, options?)` | Developer product | 1 of itself |
| `Sonder.Permanent(assetId, options?)` | Developer product | Unlocks itself |
| `Sonder.Timed(assetId, seconds, options?)` | Developer product | Time on itself |
| `Sonder.Bundle(assetId, rewards, options?)` | Developer product | The rewards you list |
| `Sonder.Pass(assetId, options?)` | Game pass | Unlocks itself |
| `Sonder.Subscription(subscriptionId, options?)` | Subscription | None |

## Rewards

`Currency(id, amount)`, `ItemReward(id, amount, metadata?)`, `Unlock(productId)`, `Time(productId, seconds)`, `XP(amount, track?)`, `SeasonXP(amount)`, `Title(id)`, `Badge(id)`, `Lootbox(id, amount?)`.

## Custom reward logic

```luau
Sonder.Consumable(444444, {
	OnGrant = function(context)
		-- Atomic: must not yield. An error discards everything.
		context.Data.Kills = 0
		context.Grant(Sonder.Title("Fresh Start"))
	end,
})
```

To write to your own datastore, use `Deliver` instead. It may yield, runs **at least once**, and must return `true` only after your write is saved. Use `context.RecordId` as the idempotency key. A product has `OnGrant` or `Deliver`, not both.

`OnRevoke` and `Undo` are their refund counterparts. Wallet, item and unlock changes reverse automatically.

## Picking a product type

Ask what the player gets. Something used up (coins, potions): `Consumable`. Kept forever and sold with a developer product: `Permanent`. Lasts a while: `Timed`. Several things at once: `Bundle`. A normal game pass: `Pass`.

```luau
Starter = Sonder.Bundle(777777, {
	Sonder.Currency("Coins", 1000),
	Sonder.ItemReward("Potion", 5),
}, { Limit = 1 }), -- once per player

DoubleXP = Sonder.Timed(888888, 3600), -- buying again adds another hour
```

Check a timed product with `Shop.TimeLeft(userId, "DoubleXP") > 0`.
