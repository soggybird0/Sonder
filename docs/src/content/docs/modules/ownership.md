---
title: Ownership
description: Game passes, subscriptions and product ownership.
---

| Call | Returns |
|---|---|
| `Shop.Owns(userId, id)` | Any product or pass |
| `Shop.OwnsPass(userId, passId)` | Game passes only |
| `Shop.OwnsProduct(userId, productId)` | Everything except passes |
| `Shop.Count(userId, consumableId)` | Balance of a consumable |
| `Shop.TimeLeft(userId, timedId)` | Seconds remaining |
| `Shop.Ownership.Sync(player)` | Rechecks passes and subscriptions |

```luau
if Shop.OwnsPass(player.UserId, "VIP") then
	-- give the VIP tag
end
```

Passes and subscriptions sync on join (turn off with `AutoSyncPasses = false`) and after a purchase. A failed Roblox lookup never removes ownership.

## Giving a pass benefit

Data can load after the character spawns, so handle both:

```luau
local function equip(player: Player)
	if Shop.OwnsPass(player.UserId, "VIP") and player.Character then
		player.Character.Humanoid.WalkSpeed = 24
	end
end

Shop.Ready:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid")
		equip(player)
	end)
	equip(player)
end)

Shop.Changed:Connect(function(userId, record)
	local player = game:GetService("Players"):GetPlayerByUserId(userId)
	if player and record.Product == "VIP" and record.State == "Completed" then
		equip(player) -- bought just now
	end
end)
```
