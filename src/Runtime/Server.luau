--!strict
-- Admin, telemetry, replication, networking, and the composition of every service.
local RunService = game:GetService("RunService")
local AnalyticsService = game:GetService("AnalyticsService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Types = require("../Types")
local Utils = require("../Core/Utils")
local Engine = require("../Core/Engine")
local Hub = require("../Features/Hub")
local Progress = require("../Features/Progress")
local Economy = Hub.Economy
local Log = Utils.Log
local Util = Utils.Util
local Access = Hub.Access
local Remotes = Utils.Remotes
local RuntimeTypes = Utils.RuntimeTypes
local Signal = Utils.Signal
local Profiles = Engine.Profiles
local Processor = Engine.Processor
local Events = Progress.Events
local Gifting = Hub.Gifting
local Inbox = Hub.Inbox
local Inventory = Progress.Inventory
local Ownership = Hub.Ownership
local Promos = Hub.Promos
local Quests = Progress.Quests
local Receipts = Hub.Receipts
local Seasons = Progress.Seasons

-- Admin -------------------------------------------------------------------

local Admin = {}

function Admin.New(
	core: Types.Core,
	economy: Types.Economy,
	processor: Types.Processor,
	telemetry: Types.Telemetry
): Types.AdminApi<string, string>
	local admins: { [number]: boolean } = {}
	for _, id in core.Options.AdminUserIds or ({} :: { number }) do
		admins[id] = true
	end

	return {
		IsAdmin = function(player: Player)
			-- Negative ids are Studio test players only.
			return admins[player.UserId] == true or (RunService:IsStudio() and player.UserId < 0)
		end,
		GrantProduct = function(userId: number, productId: string, operationId: string)
			telemetry.Event(userId, "admin_grant")
			return economy.Grant(userId, productId, `admin_{operationId}`)
		end,
		-- Reverses every completed transaction that granted this product.
		RevokeProduct = function(userId: number, productId: string): boolean
			local profile = core.Profiles.Get(userId)
			if not profile then
				return false
			end
			local ids: { string } = {}
			for id, record in profile.Data.Journal do
				if record.Product == productId and record.State == "Completed" then
					table.insert(ids, id)
				end
			end
			for _, id in ids do
				processor.Refund(userId, id)
			end
			telemetry.Event(userId, "admin_revoke")
			return #ids > 0
		end,
		SetCurrency = function(userId: number, currency: string, amount: number)
			return economy.Transact(userId, nil, function(data)
				Economy.Ensure(core.Schema.Currencies[currency], "UnknownCurrency")
				Economy.Ensure(amount >= 0 and amount % 1 == 0, "InvalidAmount")
				data.Wallet[currency] = amount
			end)
		end,
		-- Never takes a balance below zero.
		AddCurrency = function(userId: number, currency: string, delta: number)
			return economy.Transact(userId, nil, function(data)
				local definition = core.Schema.Currencies[currency]
				Economy.Ensure(definition, "UnknownCurrency")
				Economy.Ensure(delta % 1 == 0, "InvalidAmount")
				local before = data.Wallet[currency] or definition.Default or 0
				data.Wallet[currency] = math.max(0, before + delta)
			end)
		end,
		Inspect = function(userId: number): Types.PlayerData?
			return core.Profiles.Read(userId)
		end,
		ForceSave = function(userId: number)
			local profile = core.Profiles.Get(userId)
			if not profile then
				return false
			end
			profile:Save()
			return true
		end,
	}
end

-- Analytics ---------------------------------------------------------------

local Analytics = {}

function Analytics.New(telemetry: Types.Telemetry): Types.AnalyticsApi<string>
	local spent: { [number]: number } = {}

	return {
		Purchase = function(userId: number, productId: string, robux: number?)
			if robux and robux > 0 then
				spent[userId] = (spent[userId] or 0) + robux
			end
			telemetry.Event(userId, `purchase_{productId}`, robux)
		end,
		SessionStart = function(userId: number)
			telemetry.Event(userId, "session_start")
		end,
		SessionEnd = function(userId: number, seconds: number)
			telemetry.Event(userId, "session_end", seconds)
		end,
		Funnel = function(userId: number, step: string)
			telemetry.Event(userId, `funnel_{step}`)
		end,
		Custom = telemetry.Event,
		GetTopSpenders = function(limit: number?)
			local list: { { UserId: number, Spent: number } } = {}
			for userId, total in spent do
				table.insert(list, { UserId = userId, Spent = total })
			end
			table.sort(list, function(a: { UserId: number, Spent: number }, b: { UserId: number, Spent: number })
				return a.Spent > b.Spent
			end)
			for index = #list, (limit or 10) + 1, -1 do
				list[index] = nil
			end
			return list
		end,
	}
end

-- Telemetry ---------------------------------------------------------------

local CACHE_SECONDS = 60

local Telemetry = {}

function Telemetry.New(core: Types.Core): Types.Telemetry
	local options = core.Options
	local board: OrderedDataStore? = nil
	if options.Leaderboard and not options.Mock then
		board = DataStoreService:GetOrderedDataStore(`{options.StoreName or "Sonder_v2"}_Spent`)
	end
	local cache: { Types.Spender } = {}
	local cachedAt = -CACHE_SECONDS

	return {
		Record = function(userId: number, record: Types.Record)
			local player = core.Players:GetPlayerByUserId(userId)
			local profile = core.Profiles.Get(userId)
			if not player or not profile or record.State ~= "Completed" then
				return
			end
			if options.Analytics then
				for _, effect in record.Effects do
					if effect.Kind == "currency" and effect.Amount > 0 then
						pcall(function()
							AnalyticsService:LogEconomyEvent(
								player,
								Enum.AnalyticsEconomyFlowType.Source,
								effect.Id,
								effect.Amount,
								math.max(0, profile.Data.Wallet[effect.Id]),
								Enum.AnalyticsEconomyTransactionType.IAP.Name,
								record.Product
							)
						end)
					end
				end
			end
			if board and record.Robux then
				local ok, problem = pcall(function()
					(board :: OrderedDataStore):SetAsync(tostring(userId), profile.Data.Stats.RobuxSpent)
				end)
				if not ok then
					Log.Warn(`leaderboard write failed: {problem}`)
				end
			end
		end,
		Event = function(userId: number, name: string, value: number?)
			Log.Debug(`event {name} (user {userId})`)
			local player = core.Players:GetPlayerByUserId(userId)
			if options.Analytics and player then
				pcall(function()
					AnalyticsService:LogCustomEvent(player, name, value)
				end)
			end
		end,
		Top = function(count: number)
			local store = board
			if store and os.clock() - cachedAt >= CACHE_SECONDS then
				local ok = pcall(function()
					local fresh: { Types.Spender } = {}
					for _, entry in store:GetSortedAsync(false, 100):GetCurrentPage() do
						table.insert(fresh, { userId = tonumber(entry.key) or 0, robux = entry.value :: number })
					end
					cache = fresh
				end)
				if ok then
					cachedAt = os.clock()
				end
			end
			local result: { Types.Spender } = {}
			for index = 1, math.min(count, #cache) do
				result[index] = cache[index]
			end
			return result
		end,
	}
end

-- Diagnostics -------------------------------------------------------------

local Diagnostics = {}

function Diagnostics.Explain(record: Types.Record?): string
	if not record then
		return "transaction not found"
	end
	local lines = { `{record.Id} | {record.Product} | {record.State} | attempts {record.Attempts}` }
	for _, entry in record.History do
		local when = os.date("!%Y-%m-%d %H:%M:%S", entry.At)
		table.insert(lines, `  {when}  {entry.To}{if entry.Note then ` ({entry.Note})` else ""}`)
	end
	for _, effect in record.Effects do
		table.insert(lines, `  effect: {effect.Kind} {effect.Id} {effect.Amount}`)
	end
	for step in record.Steps do
		table.insert(lines, `  step: {step}`)
	end
	if record.Error then
		table.insert(lines, `  error: {record.Error}`)
	end
	return table.concat(lines, "\n")
end

function Diagnostics.Health(profiles: Types.Profiles, processor: Types.Processor): Types.Health
	local completed, reversed, failed = processor.Counts()
	return { StoreErrors = profiles.Errors(), Completed = completed, Reversed = reversed, Failed = failed }
end

-- Replication -------------------------------------------------------------

local INTERVAL = 0.5

type View = Types.ClientState<{ [string]: number }, { [string]: Types.OwnedView }>
type Sections = { [string]: unknown }

local Replication = {}

function Replication.New(core: Types.Core, remote: RemoteEvent): Types.Replication
	local schema = core.Schema
	local sent: { [Player]: View } = {}

	local function view(data: Types.PlayerData): View
		local wallet: { [string]: number } = {}
		for id, definition in schema.Currencies do
			wallet[id] = data.Wallet[id] or definition.Default or 0
		end
		local perks: { [string]: number } = {}
		for _, product in schema.Products do
			for name in product.Perks or ({} :: { [string]: number }) do
				perks[name] = Access.Perk(schema, data, name)
			end
		end
		local owned: { [string]: Types.OwnedView } = {}
		for id, entry in data.Owned do
			owned[id] = { Balance = entry.Balance, Expires = entry.Expires, Owned = Access.Owns(data, id) }
		end
		return Util.Copy({
			Wallet = wallet,
			Owned = owned,
			Perks = perks,
			Inventory = data.Inventory,
			Offers = data.Offers,
			Quests = data.Quests,
			Seasons = data.Seasons,
			Titles = data.Titles,
			Badges = data.Badges,
			XP = data.XP,
			Lootboxes = data.Lootboxes,
		})
	end

	local function flush(player: Player)
		local profile = core.Profiles.Get(player.UserId)
		local previous = sent[player]
		if not profile or not previous then
			return
		end
		local current = view(profile.Data)
		local old = (previous :: unknown) :: Sections
		local changes: Sections = {}
		for section, value in (current :: unknown) :: Sections do
			if not Util.Same(value, old[section]) then
				changes[section] = value
			end
		end
		if next(changes) then
			sent[player] = current
			remote:FireClient(player, "State", changes)
		end
	end

	return {
		Full = function(player: Player): unknown
			local profile = core.Profiles.Get(player.UserId)
			if not profile then
				return nil
			end
			local current = view(profile.Data)
			sent[player] = current
			return current
		end,
		Start = function()
			core.Players.PlayerRemoving:Connect(function(player: Player)
				sent[player] = nil
			end)
			task.spawn(function()
				while true do
					task.wait(INTERVAL)
					for player in sent do
						flush(player)
					end
				end
			end)
		end,
	}
end

-- Network -----------------------------------------------------------------

local RATE = 8 -- calls per second
local BURST = 16

type Action = (player: Player, first: unknown, second: unknown, third: unknown) -> (unknown, string?)

local Network = {}

function Network.Start(core: Types.Core, api: Types.AnyServer, replication: Types.Replication, remotes: Utils.Remotes)
	local buckets: { [Player]: { tokens: number, at: number } } = {}

	local function allow(player: Player): boolean
		local now = os.clock()
		local bucket = buckets[player] or { tokens = BURST, at = now }
		buckets[player] = bucket
		bucket.tokens = math.min(BURST, bucket.tokens + (now - bucket.at) * RATE)
		bucket.at = now
		if bucket.tokens < 1 then
			return false
		end
		bucket.tokens -= 1
		return true
	end

	local function withId(run: (player: Player, id: string) -> (boolean, string?)): Action
		return function(player, first)
			local id = RuntimeTypes.Text(first)
			if not id then
				return false, "BadRequest"
			end
			return run(player, id)
		end
	end

	local actions: { [string]: Action } = {
		Snapshot = function(player)
			return replication.Full(player), nil
		end,
		Prompt = withId(api.Prompt),
		Buy = withId(api.Buy),
		Redeem = withId(api.Redeem),
		ClaimQuest = withId(function(player, id)
			return api.Quests.Claim(player.UserId, id)
		end),
		Gift = function(player, first, second)
			local id, recipient = RuntimeTypes.Text(first), RuntimeTypes.Integer(second)
			if not id or not recipient then
				return false, "BadRequest"
			end
			return api.Gift(player, id, recipient)
		end,
		ClaimSeason = function(player, first, second, third)
			local id, level, track = RuntimeTypes.Text(first), RuntimeTypes.Integer(second), RuntimeTypes.Track(third)
			if not id or not level or not track then
				return false, "BadRequest"
			end
			return api.Seasons.Claim(player.UserId, id, level, track)
		end,
	}

	remotes.Call.OnServerInvoke = function(player: Player, action: unknown, first: unknown, second: unknown, third: unknown): (unknown, string?)
		if not allow(player) then
			return false, "RateLimited"
		end
		local handler = if type(action) == "string" then actions[action] else nil
		if not handler then
			return false, "BadRequest"
		end
		local ok, result, problem = pcall(handler, player, first, second, third)
		if not ok then
			return false, "ServerError"
		end
		return result, problem
	end

	core.Players.PlayerRemoving:Connect(function(player: Player)
		buckets[player] = nil
	end)
end

local RECOVER_SECONDS = 30
local NEEDS_START = {
	"Economy", "Inventory", "Quests", "Seasons", "Events", "Admin", "Promos", "Ownership", "Analytics",
	"Prompt", "PromptProduct", "PromptPass", "Gift", "Buy", "Redeem", "Grant", "Owns", "OwnsProduct", "OwnsPass",
	"Count", "TimeLeft", "Perk", "Custom", "UpdateCustom", "Refund", "Reconcile", "Retry", "Transaction",
	"Explain", "Export", "Erase", "TopSpenders", "Health",
}

return function(schema: Types.Schema): Types.AnyServer
	local ready: Types.Signal<Player> = Signal.New()
	local changed: Types.Signal<number, Types.Record> = Signal.New()
	local giftReceived: Types.Signal<Player, number, string> = Signal.New()
	local api = { Ready = ready, Changed = changed, GiftReceived = giftReceived } :: Types.AnyServer
	local started = false

	setmetatable((api :: unknown) :: {}, {
		__index = function(_, key: string): nil
			if not started and table.find(NEEDS_START, key) then
				error(`[Sonder]: call Shop.Start() before using Shop.{key}`, 2)
			end
			return nil
		end,
	})

	function api.Start(given: Types.ServerOptions?)
		assert(not started, "[Sonder]: already started")
		started = true
		local options: Types.ServerOptions = given or {}
		if options.LogLevel then
			Log.SetLevel(options.LogLevel)
		end

		-- Services -----------------------------------------------------------

		local events = Events.New()
		local core: Types.Core = {
			Schema = schema,
			Options = options,
			Players = Players,
			Profiles = Profiles.New(options),
			Events = events,
			GiftReceived = giftReceived,
		}
		local profiles = core.Profiles
		local env: Engine.Env = { Schema = schema, Multiplier = events.GetMultiplier }
		local telemetry = Telemetry.New(core)

		local processorRef: Types.Processor? = nil
		local gifting = Gifting.New(core, function(userId, record)
			(processorRef :: Types.Processor).Changed:Fire(userId, record)
		end)
		local processor = Processor.New(core, env, gifting.Send)
		processorRef = processor
		local economy = Economy.New(core, env, processor)
		local ownership = Ownership.New(core, processor)
		local promos = Promos.New(core, economy)
		local remotes = Remotes.Create()
		local replication = Replication.New(core, remotes.Sync)

		local analytics = Analytics.New(telemetry)

		-- Public API ---------------------------------------------------------

		local function data(userId: number): Types.PlayerData?
			local profile = profiles.Get(userId)
			return if profile then profile.Data else nil
		end

		local function open(player: Player, product: Types.Product<Types.Kind>)
			local asset = product.AssetId
			if product.Kind == "Subscription" and product.SubscriptionId then
				MarketplaceService:PromptSubscriptionPurchase(player, product.SubscriptionId)
			elseif product.Kind == "Pass" and asset then
				MarketplaceService:PromptGamePassPurchase(player, asset)
			elseif asset then
				MarketplaceService:PromptProductPurchase(player, asset)
			end
		end

		local function check(player: Player, productId: string): (Types.Product<Types.Kind>?, string?)
			local product = schema.Products[productId]
			local current = data(player.UserId)
			if not product then
				return nil, "UnknownProduct"
			end
			if not current then
				return nil, "NotLoaded"
			end
			if options.BeforePrompt and not options.BeforePrompt(player, productId) then
				return nil, "Vetoed"
			end
			return product, nil
		end

		-- A copy, so the public table never exposes Transact.
		api.Economy = {
			Add = economy.Add,
			Spend = economy.Spend,
			Balance = economy.Balance,
			Consume = economy.Consume,
			Buy = economy.Buy,
			Grant = economy.Grant,
			Redeem = promos.Redeem,
			Update = function(userId: number, body: (custom: Types.Custom) -> ())
				return economy.Transact(userId, nil, function(draft)
					body(draft.Custom)
				end)
			end,
		}
		api.Promos = promos
		api.Analytics = analytics
		api.Ownership = {
			Sync = ownership.Sync,
			Owns = function(userId: number, productId: string)
				local current = data(userId)
				return if current then Access.Owns(current, productId) else false
			end,
			OwnsProduct = function(userId: number, productId: string)
				return api.OwnsProduct(userId, productId)
			end,
			OwnsPass = function(userId: number, passId: string)
				return api.OwnsPass(userId, passId)
			end,
		}
		api.Inventory = Inventory.New(core, economy)
		api.Quests = Quests.New(core, economy)
		api.Seasons = Seasons.New(core, economy)
		api.Events = events
		api.Admin = Admin.New(core, economy, processor, telemetry)

		function api.Prompt(player: Player, productId: string): (boolean, string?)
			local product, problem = check(player, productId)
			local current = data(player.UserId)
			if not product or not current then
				return false, problem
			end
			local reason = Access.BlockedProduct(current, productId, product)
			if reason then
				return false, reason
			end
			gifting.Cancel(player.UserId)
			open(player, product)
			return true, nil
		end

		function api.PromptProduct(player: Player, productId: string): (boolean, string?)
			local product = schema.Products[productId]
			if product and product.Kind == "Pass" then
				return false, "NotAProduct"
			end
			return api.Prompt(player, productId)
		end
		function api.PromptPass(player: Player, passId: string): (boolean, string?)
			local product = schema.Products[passId]
			if product and product.Kind ~= "Pass" then
				return false, "NotAPass"
			end
			return api.Prompt(player, passId)
		end

		function api.Gift(player: Player, productId: string, recipient: number): (boolean, string?)
			local product, problem = check(player, productId)
			if not product then
				return false, problem
			end
			local current = data(player.UserId)
			local blocked = if current then Access.Blocked(current, productId, product) else "NotLoaded"
			if blocked then
				return false, blocked
			end
			local ok, reason = gifting.Prepare(player.UserId, productId, recipient)
			if ok then
				open(player, product)
			end
			return ok, reason
		end

		function api.Buy(player: Player, offerId: string)
			return economy.Buy(player.UserId, offerId)
		end
		function api.Redeem(player: Player, code: string)
			return promos.Redeem(player.UserId, code)
		end
		api.Grant = economy.Grant

		function api.Owns(userId: number, productId: string): boolean
			local current = data(userId)
			return if current then Access.Owns(current, productId) else false
		end
		function api.OwnsProduct(userId: number, productId: string): boolean
			local product = schema.Products[productId]
			return product ~= nil and product.Kind ~= "Pass" and api.Owns(userId, productId)
		end
		function api.OwnsPass(userId: number, passId: string): boolean
			local product = schema.Products[passId]
			return product ~= nil and product.Kind == "Pass" and api.Owns(userId, passId)
		end
		function api.Count(userId: number, productId: string): number
			local current = data(userId)
			local entry = current and current.Owned[productId]
			return if entry then entry.Balance else 0
		end
		function api.TimeLeft(userId: number, productId: string): number
			local current = data(userId)
			local entry = current and current.Owned[productId]
			return if entry then math.max(0, entry.Expires - os.time()) else 0
		end
		function api.Perk(userId: number, name: string): number
			local current = data(userId)
			return if current then Access.Perk(schema, current, name) else 1
		end
		function api.Custom(userId: number): Types.Custom?
			local current = data(userId)
			return if current then Util.Copy(current.Custom) else nil
		end
		api.UpdateCustom = api.Economy.Update

		function api.Refund(userId: number, purchaseId: string, productId: string?): boolean
			return profiles.Message(userId, { Type = "Refund", Id = `r_{purchaseId}`, Product = productId or "" })
		end
		function api.Reconcile(player: Player)
			ownership.Sync(player)
			processor.Recover(player.UserId, true)
		end
		api.Retry = processor.Run
		function api.Transaction(userId: number, recordId: string): Types.Record?
			local snapshot = profiles.Read(userId)
			return if snapshot then snapshot.Journal[recordId] else nil
		end
		function api.Explain(userId: number, recordId: string): string
			return Diagnostics.Explain(api.Transaction(userId, recordId))
		end
		api.Export = profiles.Read
		api.Erase = profiles.Erase
		api.TopSpenders = telemetry.Top
		function api.Health()
			return Diagnostics.Health(profiles, processor)
		end

		-- Lifecycle ----------------------------------------------------------

		local joined: { [number]: number } = {}

		processor.Changed:Connect(function(userId: number, record: Types.Record)
			if record.State == "Completed" and record.Robux then
				analytics.Purchase(userId, record.Product, record.Robux)
			end
			telemetry.Record(userId, record)
			changed:Fire(userId, record)
			local player = Players:GetPlayerByUserId(userId)
			if player then
				remotes.Sync:FireClient(player, "Transaction", { Product = record.Product, State = record.State })
			end
		end)

		profiles.Loaded:Connect(function(player: Player, profile: Types.Profile)
			Inbox.Attach(core, processor, player, profile)
			if options.AutoSyncPasses ~= false then
				ownership.Sync(player)
			end
			processor.Recover(player.UserId, true)
			joined[player.UserId] = os.time()
			analytics.SessionStart(player.UserId)
			ready:Fire(player)
		end)

		Receipts.Start(core, processor, gifting)
		ownership.Start()
		replication.Start()
		Network.Start(core, api, replication, remotes)

		MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, _: number, bought: boolean)
			if not bought then
				gifting.Cancel(userId)
			end
		end)
		Players.PlayerAdded:Connect(profiles.Load)
		Players.PlayerRemoving:Connect(function(player: Player)
			local since = joined[player.UserId]
			if since then
				analytics.SessionEnd(player.UserId, os.time() - since)
				joined[player.UserId] = nil
			end
			profiles.Release(player)
		end)
		for _, player in Players:GetPlayers() do
			task.spawn(profiles.Load, player)
		end

		local function expire(userId: number)
			local current = data(userId)
			if not current then
				return
			end
			for id, entry in current.Owned do
				if entry.Expires > 0 and entry.Expires <= os.time() then
					entry.Expires = 0
					local product = schema.Products[id]
					if product and product.OnExpire then
						task.spawn(product.OnExpire, userId, id)
					end
				end
			end
		end

		task.spawn(function()
			while true do
				task.wait(RECOVER_SECONDS)
				for _, player in Players:GetPlayers() do
					expire(player.UserId)
					task.spawn(processor.Recover, player.UserId, false)
				end
			end
		end)
	end

	return api
end
