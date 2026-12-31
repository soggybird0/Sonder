---
title: Errors
description: Error codes returned by Sonder calls.
---

| Code | Meaning |
|---|---|
| `NotLoaded` | Player data is not ready |
| `UnknownProduct`, `UnknownOffer`, `UnknownCurrency`, `UnknownItem`, `UnknownQuest`, `UnknownSeason`, `UnknownObjective` | No such id |
| `Insufficient` | Not enough currency or items |
| `InvalidAmount` | Not a whole number in range |
| `AlreadyOwned` | Permanent, pass or subscription already owned |
| `MissingRequirement` | A required product or quest is missing |
| `LimitReached`, `PeriodLimitReached` | Purchase limit hit |
| `NotStarted`, `Ended`, `Expired` | Outside the time window |
| `Vetoed` | Blocked by `BeforePrompt` or `Validate` |
| `NotAPass`, `NotAProduct` | Wrong prompt for this id |
| `NotGiftable`, `BadRecipient`, `SaveFailed` | Gift refused |
| `InvalidCode`, `AlreadyRedeemed` | Promo code |
| `NotCompleted`, `AlreadyCompleted`, `AlreadyClaimed` | Quest or season state |
| `NotPremium`, `LevelTooLow`, `NoReward`, `NotOwned` | Claim or item refused |
| `RateLimited`, `BadRequest`, `ServerError` | Client requests |
