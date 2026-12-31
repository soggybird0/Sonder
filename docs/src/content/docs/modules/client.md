---
title: Client
description: Client mirror, observers, purchase prompts.
---

```luau
Shop.Client.Start()
```

The client holds a read-only copy of the player's data. Every change is made by the server.

## Read and observe

`Balance(currency)`, `Count(id)`, `Owns(id)`, `OwnsPass(id)`, `OwnsProduct(id)`, `TimeLeft(id)`, `Price(id)` (yields on first use) and `State()`.

```luau
local disconnect = Shop.Client.ObserveOwned("VIP", function(owned)
	print("VIP:", owned)
end)

Shop.Client.Observe("Inventory"):Connect(function(inventory)
	print(inventory)
end)
```

Observers fire with the current value as soon as there is one, then on changes. Changes arrive about every half second.

## Requests

`Prompt`, `PromptPass`, `PromptProduct`, `Gift`, `Buy`, `Redeem`, `ClaimQuest` and `ClaimSeason` return `success, errorCode`.

## Signals

`Ready` fires once when data first arrives. `Transaction` fires with `{ Product, State }`.

## Keeping UI correct

Set a default on every label, then let observers update it. An observer for something the player never had, such as `Owned.VIP`, may not fire at all.

`Start` waits for the server, so create your UI first. Call it once per client: from one LocalScript, and have others require the same `Shop` module.

## Showing Robux prices

```luau
task.spawn(function()
	local price = Shop.Client.Price("Coins500")
	button.Text = if price then `500 Coins - R${price}` else "500 Coins"
end)
```
