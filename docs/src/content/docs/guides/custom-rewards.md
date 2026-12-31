---
title: Custom rewards
description: Grant things Sonder does not track for you.
---

Sonder can apply currency, items, unlocks, time, XP, titles, badges and lootboxes by itself. For anything else, pick one of two hooks.

## Which one?

| Your data lives... | Use | Guarantee |
|---|---|---|
| Inside Sonder (`context.Data`) | `OnGrant` | Applied once, all or nothing |
| In your own datastore or profile | `Deliver` | Runs at least once |

## OnGrant: the easy, safe one

```luau
PetEgg = Sonder.Consumable(555555, {
	OnGrant = function(context)
		local eggs = (context.Data.Eggs :: number?) or 0
		context.Data.Eggs = eggs + 1
	end,
	OnRevoke = function(context)
		context.Data.Eggs = (context.Data.Eggs :: number) - 1
	end,
}),
```

It must not yield: no `task.wait`, datastore calls or HTTP. Read the value later with `Shop.Custom(userId)`.

## Deliver: your own storage

"At least once" means a crash at the wrong moment runs it again. Save the record id **in the same write** as the reward:

```luau
local store = game:GetService("DataStoreService"):GetDataStore("Pets")

Dragon = Sonder.Consumable(666666, {
	Deliver = function(context)
		local ok = pcall(function()
			store:UpdateAsync(tostring(context.UserId), function(data)
				data = data or { pets = {}, applied = {} }
				if not data.applied[context.RecordId] then
					table.insert(data.pets, "Dragon")
					data.applied[context.RecordId] = true
				end
				return data
			end)
		end)
		return ok -- true only once it is saved
	end,
}),
```

If you return `false`, Sonder retries. With ProfileStore, changing `profile.Data` is not saved yet; return `true` only after the save is confirmed.

Add `Undo` if a refund should remove the reward.
