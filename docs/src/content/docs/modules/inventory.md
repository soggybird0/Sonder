---
title: Inventory
description: Stackable items separate from product ownership.
---

Declare items in the `Items` section.

```luau
Items = {
	Sword = Sonder.Item({ MaxStack = 1, Rarity = "Rare" }),
},
```

| Call (`Shop.Inventory.`) | Returns |
|---|---|
| `Grant(userId, itemId, amount, metadata?)` | `success, errorCode` |
| `Revoke(userId, itemId, amount)` | `success, errorCode` |
| `SetMetadata(userId, itemId, metadata)` | `success, errorCode` |
| `Get(userId, itemId)` | A copy of the slot, or `nil` |
| `Count(userId, itemId)` | Number |
| `Has(userId, itemId, amount?)` | Boolean |
| `List(userId)` | A copy of all slots |

`MaxStack` caps free grants. Paid rewards are never trimmed.

## Items or consumables?

A **consumable** is a product with a balance, changed with `Economy.Consume`. An **item** lives in `Items`, can carry metadata and a stack limit, and need not be sold at all. Use items for loot and drops.

```luau
Shop.Inventory.Grant(userId, "Sword", 1, { Skin = "Gold" })
if Shop.Inventory.Has(userId, "Sword") then
	-- give the tool
end
```
