---
title: Economy
description: Soft currency and offer purchases. Integer amounts only.
---

Server only, under `Shop.Economy`. Changes return `success, errorCode`.

| Call | Does |
|---|---|
| `Add(userId, currency, amount, operationId?)` | Earn currency |
| `Spend(userId, currency, amount, operationId?)` | Fails with `Insufficient` |
| `Balance(userId, currency)` | `nil` until loaded |
| `Consume(userId, productId, amount, operationId?)` | Use up a consumable |
| `Buy(userId, offerId)` | Price and rewards commit together |
| `Grant(userId, productId, operationId)` | Give a product for free |
| `Redeem(userId, code)` | Redeem a promo code |
| `Update(userId, fn)` | Edit your own saved fields |

```luau
local ok, reason = Shop.Economy.Spend(player.UserId, "Coins", 50)
if not ok then
	warn(reason)
end

Shop.Economy.Update(player.UserId, function(custom)
	custom.Level = ((custom.Level :: number?) or 0) + 1
end)
```

## Rules

- Amounts are whole numbers above zero.
- `Max` and event multipliers apply to earnings (including offer, quest and promo rewards), never to Robux purchases.
- `Grant` queues a message if the player is not on this server.

## When to use an operation id

Use one when something must happen only once, even if your code runs again:

```luau
Shop.Economy.Add(player.UserId, "Coins", 500, `tutorial_{player.UserId}`)
```

Repeating it returns `true` without adding again. Only the player's data remembers it, so keep the id stable. For ordinary repeated rewards, leave it out.

## Common questions

**Why did the balance not go past `Max`?** Free earnings are capped. Paid rewards are not.

**Can a balance be negative?** Yes, if Coins were spent and the purchase is later refunded.

**Can I use decimals?** No. Multiply first and use `math.floor`.
