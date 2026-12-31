---
title: Promos
description: Server-only promo codes.
---

Codes are passed to `Start`, so clients never see the list.

```luau
Shop.Start({
	Promos = {
		WELCOME = Sonder.Promo({
			Rewards = { Sonder.Currency("Coins", 250) },
			Limit = 1000, -- across all servers
			EndsAt = 1806537600,
		}),
	},
})
```

Each player can redeem a code once. Input is case-insensitive and spaces are ignored.

```luau
local ok, reason = Shop.Client.Redeem("welcome")
```

On the server: `Shop.Promos.Redeem(userId, code)` and `Shop.Promos.HasRedeemed(userId, code)`.

## Tips

Use `Limit` for "first 1000 players" codes and `EndsAt` for event codes. Handle the reasons in your text box:

```luau
local ok, reason = Shop.Client.Redeem(textBox.Text)
status.Text = if ok then "Redeemed!" elseif reason == "AlreadyRedeemed" then "Already used" else "Invalid code"
```
