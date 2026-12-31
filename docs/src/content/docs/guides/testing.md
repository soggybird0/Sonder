---
title: Testing and going live
description: Try your shop safely, then ship it.
---

## Mock mode

```luau
Shop.Start({ Mock = true })
```

Nothing is saved, so every Play starts as a new player. Great for trying the flow.

## Testing saving

Remove `Mock`, publish the place, and enable **Studio Access to API Services** in Game Settings. Consider a separate name while testing:

```luau
Shop.Start({ StoreName = "Shop_Testing" })
```

## What Studio cannot tell you

Developer product purchases in Studio are free test purchases. Game pass ownership may not behave like a real purchase, so check passes in a live server. Also test gifting with two real accounts.

## Launch checklist

- Real asset ids for every product.
- `Mock` removed and the final `StoreName` chosen. Changing it later hides players' data.
- No other receipt handler anywhere in the game.
- A test purchase, a rejoin, and a pass checked in a live server.
- Admin user ids set if you use admin commands.

## When something is wrong

```luau
Shop.Start({ LogLevel = "Debug" })

Shop.Changed:Connect(function(userId, record)
	print(userId, record.Product, record.State, record.Error)
end)
print(Shop.Health())
```
