---
title: Events
description: Timed global multipliers.
---

```luau
Shop.Events.Register({
	Id = "double_weekend",
	Name = "Double Coins",
	StartsAt = os.time(),
	EndsAt = os.time() + 172800,
	Multiplier = { Coins = 2, xp = 2 },
})

Shop.Events.Started:Connect(function(event)
	print(event.Name, "started")
end)
```

Also `Ended`, `IsActive(id)`, `GetActive()` and `GetMultiplier(key)`.

- Events live in server memory. Register them on every server, after `Start`.
- Start and end are checked every 15 seconds.
- Keys are currency ids, or `xp` for season XP.

## Weekend event

Register with fixed timestamps so every server agrees, however late it starts:

```luau
local starts = DateTime.fromUniversalTime(2027, 1, 2).UnixTimestamp
Shop.Events.Register({ Id = "weekend", Name = "Double Coins", StartsAt = starts, EndsAt = starts + 172800, Multiplier = { Coins = 2 } })
```

The multiplier applies to currency you award, not to Robux purchases.
