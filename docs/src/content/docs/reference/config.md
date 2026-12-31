---
title: Config keys
description: Keys accepted in definitions.
---

## Currencies

`Default`, `Max`, `DisplayName`, `Icon`

## Products

`Rewards`, `Perks`, `Giftable`, `Limit`, `PeriodLimit`, `PeriodSeconds`, `Requires`, `RequiresAll`, `RequiresAny`, `StartsAt`, `EndsAt`, `Priority` (pass sync order), `OnGrant`, `OnRevoke`, `OnExpire`, `Deliver`, `Undo`, `Validate`

Display only, not used by Sonder: `Name`, `Description`, `Icon`, `Tags`, `Category`, `Hidden`.

Product ids are up to 40 letters, digits, `_`, `-` or `.`. Do not rename them after release.

## Offers

`Price`, `Rewards`, `Limit`, `PeriodLimit`, `PeriodSeconds`, `Requires`, `RequiresAll`, `RequiresAny`, `StartsAt`, `EndsAt`

## Items

`MaxStack`, plus display fields `Name`, `Description`, `Icon`, `Rarity`, `Tags`

## Quests

`Name`, `Type`, `Objectives`, `Rewards`, `Requires`, `StartsAt`, `EndsAt`, `AutoClaim`, `Description`

## Seasons

`Name`, `StartsAt`, `EndsAt`, `XpPerLevel`, `MaxLevel`, `FreeTrack`, `PremiumTrack`, `PremiumProductId`, `DailyXpCap`
