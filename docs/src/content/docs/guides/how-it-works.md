---
title: How Sonder works
description: What happens to a purchase, and why it is safe.
---

## The problem

Roblox charges the player, then asks your game to hand over the goods. If the server crashes, the save fails, or Roblox asks twice, a naive script loses purchases or grants them twice.

## One Robux purchase, start to finish

1. The player confirms the Roblox prompt.
2. Roblox sends your server a **receipt** with a unique id.
3. Sonder writes a **record** for that id in the player's **journal**.
4. Rewards are applied to a copy of the data. If anything errors, the copy is thrown away.
5. Sonder waits until ProfileStore confirms the change is saved.
6. Only then does it tell Roblox the purchase was processed.

If any step fails, Roblox is told "not yet" and sends the receipt again later, for example when the player rejoins. The record id is how Sonder knows it has seen it before.

## Words you will meet

| Term | Meaning |
|---|---|
| Profile | One player's saved data, loaded on one server at a time |
| Journal | The list of that player's transactions |
| Record | One transaction and its state |
| Effect | One thing a record granted, kept so a refund can undo it |
| Atomic | All of it happens, or none of it |

## Record states

`Pending` is waiting, `Delivering` is running your `Deliver` function, `Completed` is done, `Failed` gave up retrying for now, `Cancelled` was refunded before delivery, `Reversed` was refunded after.

To see what happened to a purchase:

```luau
print(Shop.Explain(userId, "r_" .. purchaseId))
```

## Who is in charge

The server owns all data. The client receives a read-only copy and can only send requests, which are checked and rate limited. An exploiter can change what their own screen shows, not what is saved.
