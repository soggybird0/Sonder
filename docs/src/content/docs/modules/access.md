---
title: Access
description: Purchase gates, perk multipliers, blocked offers.
---

There is no `Shop.Access` table. Gates are options on products and offers, checked for you.

| Option | Effect |
|---|---|
| `Requires`, `RequiresAll`, `RequiresAny` | Must own these products |
| `StartsAt`, `EndsAt` | Unix time sale window |
| `Limit` | Purchases ever |
| `PeriodLimit` with `PeriodSeconds` | Purchases per period |
| `Validate(data, productId)` | Return `false` to block a product (not offers) |

`Start({ BeforePrompt = function(player, productId) ... end })` can veto any prompt.

## Perks

```luau
VIP = Sonder.Pass(111111, { Perks = { CoinMultiplier = 2 } }),
```

```luau
local amount = 10 * Shop.Perk(player.UserId, "CoinMultiplier") -- 1 if none
```

Perks with the same name multiply together.

## Example: a level-locked offer

```luau
Offers = {
	RareCrate = Sonder.Offer({
		Price = { Coins = 500 },
		Rewards = { Sonder.Lootbox("Rare") },
		Requires = "VIP",
		PeriodLimit = 3,
		PeriodSeconds = 86400, -- 3 per day
	}),
},
```

`Shop.Client.Buy("RareCrate")` returns `MissingRequirement` or `PeriodLimitReached` so your UI can say why. Opening lootboxes is up to your game; Sonder only counts them.
