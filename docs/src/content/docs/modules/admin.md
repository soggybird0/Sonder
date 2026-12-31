---
title: Admin
description: Privileged grant, revoke and currency tools.
---

These do not check who is asking. Check `IsAdmin` before running a command for a player.

```luau
Shop.Start({ AdminUserIds = { 123456 } })

if Shop.Admin.IsAdmin(player) then
	Shop.Admin.AddCurrency(targetUserId, "Coins", 500)
end
```

| Call (`Shop.Admin.`) | Does |
|---|---|
| `GrantProduct(userId, productId, operationId)` | Give a product once per id |
| `RevokeProduct(userId, productId)` | Reverses completed transactions |
| `SetCurrency(userId, currency, amount)` | Overwrite a balance |
| `AddCurrency(userId, currency, delta)` | Negative allowed, stops at zero |
| `Inspect(userId)` | Copy of saved data |
| `ForceSave(userId)` | Save now |

In Studio, test players with negative ids count as admins.

## A simple chat command

```luau
game:GetService("Players").PlayerAdded:Connect(function(player)
	player.Chatted:Connect(function(message)
		local amount = tonumber(string.match(message, "^/coins (%-?%d+)$"))
		if amount and Shop.Admin.IsAdmin(player) then
			Shop.Admin.AddCurrency(player.UserId, "Coins", amount)
		end
	end)
end)
```
