---
title: Quick start
description: Define a shop, start it, and sell something.
---

## 1. Define your shop

A ModuleScript named `Shop` in ReplicatedStorage. Server and client both require it.

```luau
local Sonder = require(game:GetService("ReplicatedStorage").Packages.Sonder)

return Sonder({
	Currencies = {
		Coins = { Default = 100, Max = 1_000_000 },
	},
	Products = {
		VIP = Sonder.Pass(111111, { Perks = { CoinMultiplier = 2 } }),
		Coins500 = Sonder.Consumable(222222, {
			Rewards = { Sonder.Currency("Coins", 500) },
		}),
		Potion = Sonder.Consumable(333333),
	},
	Offers = {
		PotionPack = Sonder.Offer({
			Price = { Coins = 50 },
			Rewards = { Sonder.ItemReward("Potion", 3) },
		}),
	},
})
```

Replace the numbers with your own game pass and developer product ids. Each must be a positive integer and used once.

## 2. Start the server

```luau
local Shop = require(game:GetService("ReplicatedStorage").Shop)

Shop.Ready:Connect(function(player)
	-- Data is loaded from here on.
	Shop.Economy.Add(player.UserId, "Coins", 25, `welcome_{player.UserId}`)
end)

Shop.Start({ Mock = true }) -- Mock: nothing is saved
```

The last argument of `Add` is an operation id. The same id is only applied once.

## 3. Use it from the client

```luau
local Shop = require(game:GetService("ReplicatedStorage").Shop)

Shop.Client.Start()

Shop.Client.ObserveBalance("Coins", function(coins)
	print("Coins:", coins)
end)

local button = script.Parent -- a TextButton
button.Activated:Connect(function()
	local ok, reason = Shop.Client.Buy("PotionPack")
	if not ok then
		warn(reason)
	end
end)
```

Use `Shop.Client.Prompt("Coins500")` to open a Robux purchase.

:::note
Calls use `.`, not `:`. Signals are the exception: `Shop.Ready:Connect(...)`.
:::

Want every step explained? Follow [Your first shop](/guides/first-shop/).
