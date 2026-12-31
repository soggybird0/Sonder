---
title: Quests
description: Objectives, periods, claim rewards.
---

```luau
Quests = {
	DailyKills = Sonder.Quest({
		Name = "Daily kills",
		Type = "daily",
		Objectives = { { Id = "kills", Target = 10 } },
		Rewards = { Sonder.Currency("Coins", 100) },
	}),
},
```

```luau
Shop.Quests.Progress(player.UserId, "DailyKills", "kills", 1)
local ok, reason = Shop.Quests.Claim(player.UserId, "DailyKills")
```

Also `Start`, `Get` and `ListActive` (unclaimed quests). Clients can call `Shop.Client.ClaimQuest(questId)`.

## Types

- `daily` resets at midnight UTC; `weekly` resets every Thursday at midnight UTC.
- `repeatable` resets as soon as it is claimed.
- `story`, `achievement` and `seasonal` do not reset. Use `StartsAt` and `EndsAt` to limit them.

`Requires` lists quests that must be claimed first. `AutoClaim = true` pays out on completion.

## Full flow

Report progress where the event happens, on the server:

```luau
local function onZombieDefeated(player: Player)
	Shop.Quests.Progress(player.UserId, "DailyKills", "kills", 1)
end
```

`Progress` creates the quest if needed. Once complete it returns `AlreadyCompleted`, which is safe to ignore. The client shows a Claim button and calls `Shop.Client.ClaimQuest("DailyKills")`; watch `Shop.Client.Observe("Quests")` for progress.
