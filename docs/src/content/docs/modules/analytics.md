---
title: Analytics
description: Economy logging and spend leaderboards.
---

```luau
Shop.Start({
	Analytics = true,   -- send events to Roblox analytics
	Leaderboard = true, -- persistent top spenders
})

local top = Shop.TopSpenders(10) -- { { userId, robux } }
```

Purchases and sessions are recorded for you. Add your own with `Shop.Analytics.Funnel(userId, step)` and `Shop.Analytics.Custom(userId, name, value?)`.

`Shop.Analytics.GetTopSpenders(limit?)` covers **this server's session only** and returns `{ { UserId, Spent } }`. `Shop.TopSpenders` is cached for 60 seconds and is empty in mock mode.

## What to look at

Turn on `Analytics` to see currency sources and custom events in your experience's analytics. Use `Funnel` to find where players drop off, for example `shop_opened` then `buy_clicked`.
