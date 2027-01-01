# Sonder
<img width="120" height="120" alt="Sonder_Logo" src="https://github.com/user-attachments/assets/d4ef354b-eea8-4fe3-8436-6421fd673786" />     
Atomic transactions, minus the spaghetti.
---

> Sonder is a shop layer for Roblox: soft currency, game passes, developer products, offers, and a typed client mirror — built on ProfileStore with atomic grants.

Links

* Docs: https://sonder.soggybird0.workers.dev
* GitHub: you are here lol 😂
* Release: https://github.com/soggybird0/Sonder/releases/tag/v1.0.0
* Creator Store: https://create.roblox.com/store/asset/84620306663953
* Wally: `soggybird0/sonder@1.0.0`

---

## Sound familiar?

* Shop logic scattered across multiple scripts, each handling its own little piece of the economy.
* Players somehow managing to buy the same thing twice.
* Currency balances getting out of sync between the server and client.
* Developer product receipts becoming their own entire subsystem.
* One small change to the shop breaking three unrelated systems.
* Spending more time maintaining shop infrastructure than actually building the game.

---
# **Your shop shouldn't be another game system you have to babysit.**
---

### What it does

* Catalog via Sonder.Pass, Consumable, Offer, rewards helpers
* Server API: Shop.Start, Economy.Add / Spend / Buy, OwnsPass / OwnsProduct
* Client: Shop.Client.Start, balance / owned observers
* Journal-style transactions (RecordId for idempotent deliver handlers)
* Compile-time PassId vs ProductId (new type solver)
* Dot methods only on the public surface (better autocomplete)
* Optional wallet / ownership seals (BufferCodec)

---

## Minimal setup

wally.toml:
```
[place]
server-packages = "game.ServerScriptService.ServerPackages"

[dependencies]
Sonder = "soggybird0/sonder@1.0.0"
```

Shared:

```lua
local Sonder = require(path.to.Sonder)

local Shop = Sonder({
  Currencies = {
    Coins = { Default = 100, Max = 1_000_000 },
  },

  Products = {
    VIP = Sonder.Pass(111111, { Name = "VIP" }),
    Coins500 = Sonder.Consumable(222222, {
      Rewards = { Sonder.Currency("Coins", 500) },
    }),
  },

  Offers = {
    Starter = {
      Price = { Coins = 50 },
      Rewards = { Sonder.Currency("Coins", 100) },
    },
  },
})

Shop.Ready:Connect(function(player)
  Shop.Economy.Add(player.UserId, "Coins", 50)
end)

Shop.Start({ Mock = true }) -- use real DataStores when published + API Services on
```

---

## Notes

- Sonder owns developer-product receipts, simply remove other ProcessReceipt / receipt handlers

- Integer currency amounts only on wallet ops

---

Full installation guide: https://sonder.soggybird0.workers.dev/guides/installation/

Feedback and issues welcome on GitHub or this post.
