---
title: Your first shop
description: Build a working Coin shop from an empty place.
---

By the end of this guide you will have a place where players earn Coins by clicking a block, buy more with Robux, spend them on Potions, and earn double with a VIP pass.

You need Sonder [installed](/guides/installation/) and a published place.

## Step 1: Create the Roblox products

Sonder does not create products; Roblox does. In the Creator Dashboard, open your experience's monetization settings and create:

- A **game pass** called VIP.
- A **developer product** called 500 Coins.

Copy both ids. A game pass can be bought once and is owned forever. A developer product can be bought again and again.

## Step 2: Describe your shop

Create a ModuleScript called `Shop` in **ReplicatedStorage**. This is your catalog: the one list of everything that exists.

```luau
local Sonder = require(game:GetService("ReplicatedStorage").Packages.Sonder)

return Sonder({
	Currencies = {
		Coins = { Default = 100 }, -- new players start with 100
	},
	Products = {
		VIP = Sonder.Pass(111111, { -- your pass id
			Perks = { CoinMultiplier = 2 },
		}),
		Coins500 = Sonder.Consumable(222222, { -- your developer product id
			Rewards = { Sonder.Currency("Coins", 500) },
		}),
		Potion = Sonder.Consumable(333333), -- only sold for Coins
	},
	Offers = {
		PotionPack = Sonder.Offer({
			Price = { Coins = 50 },
			Rewards = { Sonder.ItemReward("Potion", 3) },
		}),
	},
})
```

Three ideas to notice:

- **Names like `Coins500` are yours.** You use them everywhere instead of asset ids.
- **Rewards say what a purchase gives.** You write no receipt code.
- **Offers cost in-game currency.** Products cost Robux.

`Potion` is never sold for Robux, so it has a made-up asset id. Every consumable still needs a unique number.

## Step 3: Start the server

Create a Script in **ServerScriptService**.

```luau
local Shop = require(game:GetService("ReplicatedStorage").Shop)

-- Connect before Start, so no player is missed.
Shop.Ready:Connect(function(player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = leaderstats
	leaderstats.Parent = player

	task.spawn(function()
		while player.Parent do
			coins.Value = Shop.Economy.Balance(player.UserId, "Coins") or 0
			task.wait(0.5)
		end
	end)
end)

Shop.Start()

-- A block players click to earn Coins
local block = Instance.new("Part")
block.Anchored = true
block.Position = Vector3.new(0, 3, -12)
block.BrickColor = BrickColor.new("Bright yellow")
block.Parent = workspace

local detector = Instance.new("ClickDetector")
detector.Parent = block

local lastClick: { [Player]: number } = {}
detector.MouseClick:Connect(function(player)
	if os.clock() - (lastClick[player] or 0) < 0.5 then
		return
	end
	lastClick[player] = os.clock()

	local amount = 5 * Shop.Perk(player.UserId, "CoinMultiplier")
	Shop.Economy.Add(player.UserId, "Coins", amount)
end)
```

`Shop.Ready` fires once a player's data is loaded. Before that, balance changes return `false, "NotLoaded"`.

`Perk` returns `1` for players without VIP, so the same line works for everyone.

## Step 4: Add buttons

Create a **LocalScript** in `StarterPlayer > StarterPlayerScripts`. It builds its own UI so there is nothing to set up by hand.

```luau
local Players = game:GetService("Players")
local Shop = require(game:GetService("ReplicatedStorage").Shop)

local gui = Instance.new("ScreenGui")
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function button(order: number, text: string): TextButton
	local made = Instance.new("TextButton")
	made.Size = UDim2.fromOffset(220, 40)
	made.Position = UDim2.new(0, 16, 0.4, (order - 1) * 48)
	made.Text = text
	made.Parent = gui
	return made
end

local potions = button(1, "Potions: 0")
local pack = button(2, "3 Potions (50 Coins)")
local robux = button(3, "500 Coins (Robux)")
local vip = button(4, "Get VIP")

Shop.Client.Start()

-- These only fire once the player has some, so the button text above is the default.
Shop.Client.Observe("Owned.Potion"):Connect(function(entry)
	if entry then
		potions.Text = `Potions: {entry.Balance}`
	end
end)
Shop.Client.ObserveOwned("VIP", function(owned)
	vip.Text = if owned then "You are VIP" else "Get VIP"
end)

pack.Activated:Connect(function()
	local ok, reason = Shop.Client.Buy("PotionPack")
	if not ok then
		pack.Text = reason or "Failed"
		task.wait(1.5)
		pack.Text = "3 Potions (50 Coins)"
	end
end)
robux.Activated:Connect(function()
	Shop.Client.Prompt("Coins500")
end)
vip.Activated:Connect(function()
	Shop.Client.PromptPass("VIP")
end)
```

The client **asks**, the server **decides**. A `true` from `Prompt` only means the Roblox window opened, not that anything was bought.

## Step 5: Press Play

1. Click the block and watch Coins rise.
2. Buy the Potion pack. Coins drop by 50 and you have 3 Potions.
3. Spend all your Coins and try again: the button shows `Insufficient`.
4. Buy 500 Coins. In Studio this is a test purchase and costs nothing.
5. Stop, press Play again, and check your Coins are still there.

If they reset, see [Testing](/guides/testing/).

## Step 6: Use a Potion

Selling something is only half of it. When your game uses a Potion, take it from the player on the server:

```luau
local ok = Shop.Economy.Consume(player.UserId, "Potion", 1)
if ok then
	player.Character.Humanoid.Health = player.Character.Humanoid.MaxHealth
end
```

Always consume first and give the effect only if it succeeded.

## Where next

[How Sonder works](/guides/how-it-works/) explains why this is safe. [Custom rewards](/guides/custom-rewards/) covers rewards Sonder does not know about, like a pet or a vehicle.
