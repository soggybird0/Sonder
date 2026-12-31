---
title: Seasons
description: Battle-pass style XP tracks.
---

```luau
Seasons = {
	S1 = Sonder.Season({
		Name = "Season 1",
		StartsAt = 1798761600,
		EndsAt = 1806537600,
		XpPerLevel = 100,
		MaxLevel = 30,
		DailyXpCap = 1000,
		FreeTrack = { [1] = { Sonder.Currency("Coins", 50) } },
		PremiumTrack = { [1] = { Sonder.Title("Founder") } },
		PremiumProductId = "VIP",
	}),
},
```

| Call (`Shop.Seasons.`) | Does |
|---|---|
| `AddXp(userId, seasonId, amount)` | Returns the new level |
| `Claim(userId, seasonId, level, "free" or "premium")` | Claims once |
| `SetPremium(userId, seasonId, on)` | Unlock premium manually |
| `Get(userId, seasonId)` | Progress |
| `IsActive(seasonId)` | Boolean |

Premium needs `SetPremium` or ownership of `PremiumProductId`. Tracks cannot reward `SeasonXP`.

## Running a season

`StartsAt` and `EndsAt` are Unix timestamps: `DateTime.fromUniversalTime(2027, 1, 1).UnixTimestamp`. Give XP from gameplay with `AddXp`, and let players claim each reached level:

```luau
Shop.Client.ClaimSeason("S1", 1, "free")
```

Levels do not pay out by themselves. When a season ends, add the next one under a new id.
