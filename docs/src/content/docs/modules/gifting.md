---
title: Gifting
description: Gift flow for products marked giftable.
---

```luau
Coins500 = Sonder.Consumable(222222, {
	Giftable = true,
	Rewards = { Sonder.Currency("Coins", 500) },
}),
```

```luau
local ok, reason = Shop.Client.Gift("Coins500", friendUserId)
```

```luau
Shop.GiftReceived:Connect(function(player, fromUserId, productId)
	print(player.Name, "received", productId)
end)
```

The recipient can be offline or on another server. Passes and subscriptions cannot be gifted.

:::caution
Roblox receipts do not name a recipient. Sonder saves the intent, then matches the next receipt for that product within 10 minutes. Buying the same product outside the game in that window could send it as the gift.
:::

## Building a gift button

Get the friend's `UserId` from a player in the server or from your own friend picker. A `true` result means the prompt opened. The recipient gets the reward after the buyer pays, on their next join if offline.
