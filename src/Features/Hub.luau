--!strict
-- Ownership, economy, receipts, gifting, passes and promo codes.
local MarketplaceService = game:GetService("MarketplaceService")
local DataStoreService = game:GetService("DataStoreService")

local Types = require("../Types")
local Utils = require("../Core/Utils")
local Engine = require("../Core/Engine")
local Draft = Engine.Draft
local Journal = Engine.Journal
local Log = Utils.Log
local Schema = Utils.Schema

-- Access ------------------------------------------------------------------

export type Gate = {
	read Limit: number?,
	read PeriodLimit: number?,
	read PeriodSeconds: number?,
	read Requires: string?,
	read RequiresAll: { string }?,
	read RequiresAny: { string }?,
	read StartsAt: number?,
	read EndsAt: number?,
}

local Access = {}

function Access.Owns(data: Types.PlayerData, productId: string): boolean
	local entry = data.Owned[productId]
	if not entry then
		return false
	end
	return entry.Balance > 0 or entry.Expires > os.time() or next(entry.Sources) ~= nil or entry.Subscribed == true
end

function Access.Perk(schema: Types.Schema, data: Types.PlayerData, name: string): number
	local total = 1
	for id, product in schema.Products do
		local perk = product.Perks and product.Perks[name]
		if perk and Access.Owns(data, id) then
			total *= perk
		end
	end
	return total
end

-- Why this can't be bought right now, or nil.
function Access.Blocked(data: Types.PlayerData, id: string, gate: Gate): string?
	local now = os.time()
	if gate.StartsAt and now < gate.StartsAt then
		return "NotStarted"
	end
	if gate.EndsAt and now > gate.EndsAt then
		return "Ended"
	end
	if gate.Requires and not Access.Owns(data, gate.Requires) then
		return "MissingRequirement"
	end
	for _, needed in gate.RequiresAll or ({} :: { string }) do
		if not Access.Owns(data, needed) then
			return "MissingRequirement"
		end
	end
	if gate.RequiresAny then
		local any = false
		for _, needed in gate.RequiresAny do
			any = any or Access.Owns(data, needed)
		end
		if not any then
			return "MissingRequirement"
		end
	end
	if gate.Limit and (data.Offers[id] or 0) >= gate.Limit then
		return "LimitReached"
	end
	local period = data.Periods[id]
	if gate.PeriodLimit and period and now - period.Since < (gate.PeriodSeconds or 0) and period.Count >= gate.PeriodLimit then
		return "PeriodLimitReached"
	end
	return nil
end

function Access.BlockedProduct(data: Types.PlayerData, id: string, product: Types.Product<Types.Kind>): string?
	local kind = product.Kind
	if (kind == "Permanent" or kind == "Pass" or kind == "Subscription" or kind == "Cosmetic") and Access.Owns(data, id) then
		return "AlreadyOwned"
	end
	if product.Validate and not product.Validate(data, id) then
		return "Vetoed"
	end
	return Access.Blocked(data, id, product)
end

-- Counts a purchase towards Limit and PeriodLimit.
function Access.Count(data: Types.PlayerData, id: string, gate: Gate)
	if gate.Limit then
		data.Offers[id] = (data.Offers[id] or 0) + 1
	end
	if gate.PeriodLimit then
		local now = os.time()
		local period = data.Periods[id]
		if not period or now - period.Since >= (gate.PeriodSeconds or 0) then
			period = { Since = now, Count = 0 }
			data.Periods[id] = period
		end
		period.Count += 1
	end
end

-- Economy -----------------------------------------------------------------

local Economy = {}

-- Raise inside a Transact body to abort with a code.
function Economy.Ensure(condition: unknown, code: string)
	if not condition then
		error(`SONDER:{code}`)
	end
end

function Economy.New(core: Types.Core, env: Engine.Env, processor: Types.Processor): Types.Economy
	local schema = core.Schema
	local ensure = Economy.Ensure

	local function transact(userId: number, operationId: string?, body: Types.Body): (boolean, string?)
		local profile = core.Profiles.Get(userId)
		if not profile then
			return false, "NotLoaded"
		end
		if operationId and profile.Data.Operations[operationId] then
			return true, nil
		end
		local ok, problem = Draft.Run(env, profile.Data, nil, function(data, _, actions)
			body(data, actions)
			if operationId then
				data.Operations[operationId] = os.time()
			end
		end)
		if ok then
			return true, nil
		end
		return false, string.match(problem or "", "SONDER:(%w+)") or problem
	end

	local function balanceOf(data: Types.PlayerData, currency: string): number
		local definition = schema.Currencies[currency]
		ensure(definition, "UnknownCurrency")
		return data.Wallet[currency] or definition.Default or 0
	end

	local function positive(amount: number)
		ensure(amount > 0 and amount % 1 == 0, "InvalidAmount")
	end

	return {
		Transact = transact,
		Add = function(userId: number, currency: string, amount: number, operationId: string?)
			return transact(userId, operationId, function(_, actions)
				positive(amount)
				actions.Currency(currency, amount)
			end)
		end,
		Spend = function(userId: number, currency: string, amount: number, operationId: string?)
			return transact(userId, operationId, function(data, actions)
				positive(amount)
				ensure(balanceOf(data, currency) >= amount, "Insufficient")
				actions.Currency(currency, -amount)
			end)
		end,
		Balance = function(userId: number, currency: string): number?
			local profile = core.Profiles.Get(userId)
			local definition = schema.Currencies[currency]
			if not profile or not definition then
				return nil
			end
			return profile.Data.Wallet[currency] or definition.Default or 0
		end,
		Consume = function(userId: number, productId: string, amount: number, operationId: string?)
			return transact(userId, operationId, function(data, actions)
				positive(amount)
				local entry = data.Owned[productId]
				ensure(entry and entry.Balance >= amount, "Insufficient")
				actions.Item(productId, -amount)
			end)
		end,
		-- Price and rewards commit together or not at all.
		Buy = function(userId: number, offerId: string): (boolean, string?)
			local offer = schema.Offers[offerId]
			if not offer then
				return false, "UnknownOffer"
			end
			return transact(userId, nil, function(data, actions)
				local reason = Access.Blocked(data, `offer:{offerId}`, offer)
				ensure(not reason, reason or "Blocked")
				for currency, amount in offer.Price do
					ensure(balanceOf(data, currency) >= amount, "Insufficient")
					actions.Currency(currency, -amount)
				end
				for _, reward in offer.Rewards do
					actions.Reward(reward)
				end
				Access.Count(data, `offer:{offerId}`, offer)
			end)
		end,
		Grant = function(userId: number, productId: string, operationId: string): boolean
			if not schema.Products[productId] then
				return false
			end
			local profile = core.Profiles.Get(userId)
			if not profile then
				return core.Profiles.Message(userId, { Type = "Grant", Id = operationId, Product = productId })
			end
			local id = `g_{operationId}`
			if not profile.Data.Journal[id] then
				Journal.Create(profile.Data, id, { Product = productId })
			end
			return processor.Run(userId, id)
		end,
	}
end

-- Receipts ----------------------------------------------------------------

type Receipt = { PurchaseId: string, PlayerId: number, ProductId: number, CurrencySpent: number }

local Receipts = {}

function Receipts.Start(core: Types.Core, processor: Types.Processor, gifting: Types.Gifting)
	local function handle(receipt: Receipt): boolean
		local productId = core.Schema.ByAsset[receipt.ProductId]
		if not productId then
			Log.Error(`developer product {receipt.ProductId} is not defined`)
			return false
		end
		local userId = receipt.PlayerId
		if not core.Players:GetPlayerByUserId(userId) then
			return false
		end
		local profile = core.Profiles.WaitFor(userId, 20)
		if not profile then
			return false
		end

		local id = `r_{receipt.PurchaseId}`
		if not profile.Data.Journal[id] then
			local giftTo = gifting.Claim(profile.Data, productId)
			Journal.Create(profile.Data, id, { Product = productId, Robux = receipt.CurrencySpent, GiftTo = giftTo })
			if not giftTo then
				Access.Count(profile.Data, productId, core.Schema.Products[productId])
			end
		end
		if not processor.Run(userId, id) then
			return false
		end
		return core.Profiles.Confirm(profile, function(saved)
			local stored = saved.Journal[id]
			return stored ~= nil and Journal.IsSettled(stored)
		end)
	end

	MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(receipt: Receipt)
		local ok, done = pcall(handle, receipt)
		if not ok then
			Log.Error(`receipt {receipt.PurchaseId}: {done}`)
		end
		return if ok and done then Enum.ReceiptDecision.Processed else Enum.ReceiptDecision.NotProcessedYet
	end)
end

-- Gifting -----------------------------------------------------------------

local INTENT_SECONDS = 600

local Gifting = {}

function Gifting.New(core: Types.Core, sent: (userId: number, record: Types.Record) -> ()): Types.Gifting
	return {
		-- The intent is saved before any prompt opens.
		Prepare = function(userId: number, productId: string, recipient: number): (boolean, string?)
			local product = core.Schema.Products[productId]
			local profile = core.Profiles.Get(userId)
			if not profile then
				return false, "NotLoaded"
			end
			if not product or not product.Giftable then
				return false, "NotGiftable"
			end
			if recipient == userId or recipient <= 0 or recipient % 1 ~= 0 then
				return false, "BadRecipient"
			end
			local at = os.time()
			profile.Data.Gift = { Product = productId, To = recipient, At = at }
			local saved = core.Profiles.Confirm(profile, function(data)
				return data.Gift.At == at and data.Gift.To == recipient
			end)
			return saved, if saved then nil else "SaveFailed"
		end,
		Cancel = function(userId: number)
			local profile = core.Profiles.Get(userId)
			if profile then
				profile.Data.Gift = {}
			end
		end,
		Claim = function(data: Types.PlayerData, productId: string): number?
			local intent = data.Gift
			if intent.Product ~= productId or os.time() - (intent.At or 0) > INTENT_SECONDS then
				return nil
			end
			data.Gift = {}
			return intent.To
		end,
		Send = function(userId: number, profile: Types.Profile, id: string): boolean
			-- Persist the recipient first so a redelivery cannot pick a different one.
			local stored = core.Profiles.Confirm(profile, function(data)
				return data.Journal[id] ~= nil
			end)
			local record = profile.Data.Journal[id]
			local recipient = record.GiftTo
			if not stored or not recipient then
				return false
			end
			local delivered = core.Profiles.Message(recipient, { Type = "Gift", Id = id, Product = record.Product, From = userId })
			if not delivered or not profile:IsActive() then
				return false
			end
			record = profile.Data.Journal[id]
			if record.State == "Pending" then
				Journal.Move(record, "Completed", `gifted to {recipient}`)
				profile.Data.Stats.RobuxSpent += record.Robux or 0
				profile.Data.Stats.Purchases += 1
				sent(userId, table.clone(record))
			end
			return true
		end,
	}
end

-- Inbox -------------------------------------------------------------------

local Inbox = {}

function Inbox.Attach(core: Types.Core, processor: Types.Processor, player: Player, profile: Types.Profile)
	local userId = player.UserId
	profile:MessageHandler(function(message: Types.Message, processed: () -> ())
		if message.Type == "Gift" or message.Type == "Grant" then
			if not core.Schema.Products[message.Product] then
				return -- keep it until a server that knows the product sees it
			end
			local id = if message.Type == "Gift" then `gift_{message.Id}` else `g_{message.Id}`
			if not profile.Data.Journal[id] then
				Journal.Create(profile.Data, id, { Product = message.Product, From = message.From })
				if message.Type == "Gift" then
					core.GiftReceived:Fire(player, message.From or 0, message.Product)
				end
			end
			-- The journal entry and message removal are saved in the same write.
			processed()
			task.spawn(processor.Run, userId, id)
			return
		end

		local record = profile.Data.Journal[message.Id]
		local recipient = record and record.GiftTo
		if not recipient then
			if processor.Refund(userId, message.Id, message.Product) then
				processed()
			end
			return
		end
		task.spawn(function()
			local forwarded = core.Profiles.Message(recipient, { Type = "Refund", Id = `gift_{message.Id}`, Product = message.Product })
			if not forwarded then
				return
			end
			processed()
			local current = profile.Data.Journal[message.Id]
			if current.State == "Completed" then
				Journal.Move(current, "Reversed", "gift refunded")
			elseif current.State ~= "Reversed" and current.State ~= "Cancelled" then
				Journal.Move(current, "Cancelled", "gift refunded")
			end
		end)
	end)
end

-- Ownership ---------------------------------------------------------------

local Ownership = {}

function Ownership.New(core: Types.Core, processor: Types.Processor): Types.Ownership
	local schema, players = core.Schema, core.Players

	local function pass(userId: number, productId: string, justBought: boolean)
		local asset = schema.Products[productId].AssetId
		if not asset then
			return
		end
		local ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, userId, asset)
		local profile = core.Profiles.Get(userId)
		if not ok or not profile then
			return
		end
		local data = profile.Data
		local epoch = data.PassEpoch[productId] or 1
		local record = data.Journal[`pass_{productId}_{epoch}`]
		local closed = record ~= nil and (record.State == "Cancelled" or record.State == "Reversed")

		if closed and (justBought or not has) then
			epoch += 1
			data.PassEpoch[productId] = epoch
		end
		local id = `pass_{productId}_{epoch}`
		if has then
			if not data.Journal[id] then
				Journal.Create(data, id, { Product = productId })
			end
			processor.Run(userId, id)
		elseif data.Journal[id] then
			processor.Refund(userId, id)
		end
	end

	local function subscription(player: Player, productId: string)
		local key = schema.Products[productId].SubscriptionId
		if not key then
			return
		end
		local ok, status = pcall(MarketplaceService.GetUserSubscriptionStatusAsync, MarketplaceService, player, key)
		local profile = core.Profiles.Get(player.UserId)
		if ok and profile then
			Draft.Entry(profile.Data, productId).Subscribed = status.IsSubscribed
		end
	end

	return {
		Pass = pass,
		Sync = function(player: Player)
			local ids: { string } = {}
			for id in schema.Products do
				table.insert(ids, id)
			end
			table.sort(ids, function(a: string, b: string)
				return (schema.Products[a].Priority or 0) > (schema.Products[b].Priority or 0)
			end)
			for _, id in ids do
				local kind = schema.Products[id].Kind
				if kind == "Pass" then
					pass(player.UserId, id, false)
				elseif kind == "Subscription" then
					subscription(player, id)
				end
			end
		end,
		Start = function()
			MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, assetId: number, bought: boolean)
				local productId = schema.ByPass[assetId]
				if bought and productId then
					pass(player.UserId, productId, true)
				end
			end)
			players.UserSubscriptionStatusChanged:Connect(function(player: Player, subscriptionId: string)
				for id, product in schema.Products do
					if product.SubscriptionId == subscriptionId then
						subscription(player, id)
					end
				end
			end)
		end,
	}
end

-- Promos ------------------------------------------------------------------

local Promos = {}

function Promos.New(core: Types.Core, economy: Types.Economy): Types.Promos
	local ensure = Economy.Ensure
	local codes: { [string]: Types.PromoCode } = {}
	for code, definition in core.Options.Promos or ({} :: { [string]: Types.PromoCode }) do
		local promo = table.clone(definition)
		promo.Rewards = Schema.Rewards(core.Schema, code, promo.Rewards)
		codes[string.upper(code)] = promo
	end
	local mockUses: { [string]: number } = {}

	-- A global limit needs a counter shared between servers.
	local function reserve(code: string, limit: number): boolean
		if core.Options.Mock then
			mockUses[code] = (mockUses[code] or 0) + 1
			return mockUses[code] <= limit
		end
		local taken = false
		local ok = pcall(function()
			local store = DataStoreService:GetDataStore(`{core.Options.StoreName or "Sonder_v2"}_Promos`)
			store:UpdateAsync(code, function(uses: number?): number?
				local used = uses or 0
				taken = used < limit
				return if taken then used + 1 else nil
			end)
		end)
		return ok and taken
	end

	return {
		HasRedeemed = function(userId: number, input: string)
			local profile = core.Profiles.Get(userId)
			return profile ~= nil and profile.Data.Codes[string.upper((string.gsub(input, "%s+", "")))] ~= nil
		end,
		Redeem = function(userId: number, input: string): (boolean, string?)
			local code = string.upper((string.gsub(input, "%s+", "")))
			local promo = codes[code]
			if not promo then
				return false, "InvalidCode"
			end
			local now = os.time()
			if promo.StartsAt and now < promo.StartsAt then
				return false, "NotStarted"
			end
			if promo.EndsAt and now > promo.EndsAt then
				return false, "Expired"
			end
			local profile = core.Profiles.Get(userId)
			if not profile then
				return false, "NotLoaded"
			end
			if profile.Data.Codes[code] then
				return false, "AlreadyRedeemed"
			end
			if promo.Requires and not Access.Owns(profile.Data, promo.Requires) then
				return false, "MissingRequirement"
			end
			if promo.Limit and not reserve(code, promo.Limit) then
				return false, "LimitReached"
			end
			return economy.Transact(userId, nil, function(data, actions)
				ensure(not data.Codes[code], "AlreadyRedeemed")
				data.Codes[code] = os.time()
				for _, reward in promo.Rewards do
					actions.Reward(reward)
				end
			end)
		end,
	}
end

return {
	Access = Access,
	Economy = Economy,
	Receipts = Receipts,
	Gifting = Gifting,
	Inbox = Inbox,
	Ownership = Ownership,
	Promos = Promos,
}
