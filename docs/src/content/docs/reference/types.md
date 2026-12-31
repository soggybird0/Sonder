---
title: Types
description: Exported Luau types.
---

```luau
local Sonder = require(game:GetService("ReplicatedStorage").Packages.Sonder)
```

Ids autocomplete from your definitions on the new type solver, with no annotations needed.

Sonder also exports `Reward`, `Product`, `ProductOptions`, `Offer`, `CurrencyDef`, `ItemDef`, `QuestDef`, `SeasonDef`, `PromoCode`, `HandlerContext`, `DeliverContext`, `ServerOptions`, `PlayerData` and `Record`. Wally's link file does not re-export types; run [wally-package-types](https://github.com/JohnnyMorganz/wally-package-types) if you want to name them.

## Transaction record

| Field | Meaning |
|---|---|
| `Id` | `r_`, `pass_`, `g_` or `gift_` prefixed |
| `Product` | Your product id |
| `State` | `Pending`, `Delivering`, `Failed`, `Completed`, `Cancelled`, `Reversed` |
| `Effects` | What was granted |
| `Error` | Last failure |
