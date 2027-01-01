--!strict
-- Saved data, the transaction journal, atomic writes, sessions and processing.
local Players = game:GetService("Players")

local Types = require("../Types")
local Utils = require("./Utils")
local Util = Utils.Util
local BufferCodec = Utils.BufferCodec
local Signal = Utils.Signal
local Log = Utils.Log

-- Data --------------------------------------------------------------------

local Data = {}

local template: Types.PlayerData = {
	Version = 0,
	Wallet = {},
	Owned = {},
	Inventory = {},
	Journal = {},
	Ledger = {},
	Stats = { RobuxSpent = 0, Purchases = 0 },
	Offers = {},
	Periods = {},
	Codes = {},
	Operations = {},
	PassEpoch = {},
	Gift = {},
	Quests = {},
	Seasons = {},
	XP = {},
	Titles = {},
	Badges = {},
	Lootboxes = {},
	Seal = {},
	Custom = {},
}
Data.Template = template

-- Fail closed: migrations edit a copy of Custom, committed only if all succeed.
function Data.Migrate(data: Types.PlayerData, migrations: { (custom: Types.Custom) -> () })
	if data.Version > #migrations then
		error(`data version {data.Version} is newer than this server ({#migrations})`)
	end
	local custom = Util.Copy(data.Custom)
	for version = data.Version + 1, #migrations do
		migrations[version](custom)
	end
	data.Custom = custom
	data.Version = #migrations
end



-- Journal -----------------------------------------------------------------

local Journal = {}

local HISTORY_LIMIT = 16
local FULL_RECORDS = 100

export type Fields = { Product: string, Robux: number?, GiftTo: number?, From: number? }

local transitions: { [string]: { [string]: boolean } } = {
	Pending = { Delivering = true, Completed = true, Cancelled = true, Failed = true },
	Delivering = { Pending = true, Completed = true, Failed = true, Cancelled = true },
	Failed = { Delivering = true, Completed = true, Cancelled = true },
	Completed = { Reversed = true },
	Cancelled = {},
	Reversed = {},
}

function Journal.Create(data: Types.PlayerData, id: string, fields: Fields): Types.Record
	local now = os.time()
	local record: Types.Record = {
		Id = id,
		Product = fields.Product,
		Robux = fields.Robux,
		GiftTo = fields.GiftTo,
		From = fields.From,
		State = "Pending",
		Created = now,
		Updated = now,
		Attempts = 0,
		Steps = {},
		Effects = {},
		History = { { At = now, To = "Pending" :: Types.State } },
	}
	data.Journal[id] = record
	return record
end

function Journal.Move(record: Types.Record, to: Types.State, note: string?)
	assert(transitions[record.State][to], `illegal transition {record.State} -> {to} ({record.Id})`)
	record.State = to
	record.Updated = os.time()
	table.insert(record.History, { At = record.Updated, To = to, Note = note })
	while #record.History > HISTORY_LIMIT do
		table.remove(record.History, 1)
	end
end

function Journal.IsSettled(record: Types.Record): boolean
	return record.State == "Cancelled"
		or record.State == "Reversed"
		or (record.State == "Completed" and not record.Refund)
end

-- Old records lose detail but never their identity, so duplicates stay blocked.
function Journal.Compact(data: Types.PlayerData)
	local settled: { Types.Record } = {}
	for _, record in data.Journal do
		if Journal.IsSettled(record) and #record.History > 0 then
			table.insert(settled, record)
		end
	end
	if #settled <= FULL_RECORDS then
		return
	end
	table.sort(settled, function(a: Types.Record, b: Types.Record)
		return a.Updated > b.Updated
	end)
	for index = FULL_RECORDS + 1, #settled do
		settled[index].History = {}
		settled[index].Steps = {}
	end
end

-- Draft -------------------------------------------------------------------

local LEDGER_LIMIT = 100

export type Env = { Schema: Types.Schema, Multiplier: (key: string) -> number }

local Draft = {}

function Draft.Entry(data: Types.PlayerData, id: string): Types.Entry
	local existing = data.Owned[id]
	if existing then
		return existing
	end
	local entry: Types.Entry = { Balance = 0, Expires = 0, Sources = {} }
	data.Owned[id] = entry
	return entry
end

local function sourced(map: Types.Sourced, id: string): { [string]: boolean }
	local found = map[id] or {}
	map[id] = found
	return found
end

function Draft.Season(data: Types.PlayerData, seasonId: string): Types.SeasonProgress
	local found = data.Seasons[seasonId]
	if found then
		return found
	end
	local progress: Types.SeasonProgress = {
		Xp = 0,
		Level = 0,
		Premium = false,
		Day = 0,
		DayXp = 0,
		ClaimedFree = {},
		ClaimedPremium = {},
	}
	data.Seasons[seasonId] = progress
	return progress
end

-- Returns how much was actually added after the daily cap.
function Draft.SeasonXp(data: Types.PlayerData, seasonId: string, season: Types.SeasonDef, amount: number): number
	amount = math.floor(amount)
	local progress = Draft.Season(data, seasonId)
	local today = os.time() // 86400
	if progress.Day ~= today then
		progress.Day, progress.DayXp = today, 0
	end
	local added = if season.DailyXpCap then math.clamp(season.DailyXpCap - progress.DayXp, 0, amount) else amount
	progress.DayXp += added
	progress.Xp += added
	progress.Level = math.min(season.MaxLevel, progress.Xp // season.XpPerLevel)
	return added
end

local function actionsFor(env: Env, data: Types.PlayerData, record: Types.Record?): Types.Actions
	local ensure = function(condition: unknown, code: string)
		if not condition then
			error(`SONDER:{code}`)
		end
	end
	
	local schema = env.Schema
	local source = if record then record.Id else "direct"

	local function note(kind: Types.RewardType, id: string, amount: number)
		if record then
			table.insert(record.Effects, { Kind = kind, Id = id, Amount = amount })
		end
		table.insert(data.Ledger, { At = os.time(), Kind = kind, Id = id, Amount = amount, Source = source })
		while #data.Ledger > LEDGER_LIMIT do
			table.remove(data.Ledger, 1)
		end
	end

	local function currency(id: string, delta: number)
		local definition = schema.Currencies[id]
		ensure(definition, "UnknownCurrency")
		ensure(delta % 1 == 0, "InvalidAmount")
		local before = data.Wallet[id] or definition.Default or 0
		-- Event multipliers and Max apply to earnings, never to paid rewards.
		if not record and delta > 0 then
			delta = math.floor(delta * env.Multiplier(id))
			if definition.Max then
				delta = math.max(0, math.min(delta, definition.Max - before))
			end
		end
		data.Wallet[id] = before + delta
		note("currency", id, delta)
	end

	local function item(id: string, delta: number, metadata: Types.Metadata?)
		ensure(delta % 1 == 0, "InvalidAmount")
		local definition = schema.Items[id]
		if definition then
			local fresh: Types.InventorySlot = { Id = id, Amount = 0, AcquiredAt = os.time() }
			local slot: Types.InventorySlot = data.Inventory[id] or fresh
			local after = slot.Amount + delta
			if not record and delta > 0 and definition.MaxStack then
				after = math.max(slot.Amount, math.min(after, definition.MaxStack))
			end
			delta = after - slot.Amount
			slot.Amount = after
			slot.Metadata = metadata or slot.Metadata
			data.Inventory[id] = if after == 0 then nil else slot
		else
			Draft.Entry(data, id).Balance += delta
		end
		note("item", id, delta)
	end

	local function reward(value: Types.Reward)
		if value.Type == "currency" then
			currency(value.Id, value.Amount)
		elseif value.Type == "item" then
			item(value.Id, value.Amount, value.Metadata)
		elseif value.Type == "unlock" then
			Draft.Entry(data, value.Id).Sources[source] = true
			note("unlock", value.Id, 1)
		elseif value.Type == "time" then
			local entry = Draft.Entry(data, value.Id)
			entry.Expires = math.max(os.time(), entry.Expires) + value.Seconds
			note("time", value.Id, value.Seconds)
		elseif value.Type == "xp" then
			local track = value.Track or "main"
			local xpAmount = math.floor(value.Amount)
			ensure(xpAmount > 0, "InvalidAmount")
			data.XP[track] = (data.XP[track] or 0) + xpAmount
			note("xp", track, xpAmount)
		elseif value.Type == "title" then
			sourced(data.Titles, value.Id)[source] = true
			note("title", value.Id, 1)
		elseif value.Type == "badge" then
			sourced(data.Badges, value.Id)[source] = true
			note("badge", value.Id, 1)
		elseif value.Type == "lootbox" then
			local amount = value.Amount or 1
			data.Lootboxes[value.Id] = (data.Lootboxes[value.Id] or 0) + amount
			note("lootbox", value.Id, amount)
		elseif value.Type == "season_xp" then
			local now = os.time()
			local amount = math.floor(value.Amount * env.Multiplier("xp"))
			for id, season in schema.Seasons do
				if now >= season.StartsAt and now <= season.EndsAt then
					note("season_xp", id, Draft.SeasonXp(data, id, season, amount))
				end
			end
		end
	end

	return { Currency = currency, Item = item, Reward = reward }
end

-- A compensation, not a rollback: spent value can leave a negative balance.
function Draft.Reverse(env: Env, data: Types.PlayerData, record: Types.Record)
	for _, effect in record.Effects do
		local kind, id, amount = effect.Kind, effect.Id, effect.Amount
		if kind == "currency" then
			data.Wallet[id] = (data.Wallet[id] or 0) - amount
		elseif kind == "item" then
			local slot = data.Inventory[id]
			if env.Schema.Items[id] then
				if slot then
					slot.Amount -= amount
					data.Inventory[id] = if slot.Amount <= 0 then nil else slot
				end
			else
				Draft.Entry(data, id).Balance -= amount
			end
		elseif kind == "unlock" then
			Draft.Entry(data, id).Sources[record.Id] = nil
		elseif kind == "time" then
			Draft.Entry(data, id).Expires -= amount
		elseif kind == "xp" then
			data.XP[id] = (data.XP[id] or 0) - amount
		elseif kind == "title" then
			sourced(data.Titles, id)[record.Id] = nil
		elseif kind == "badge" then
			sourced(data.Badges, id)[record.Id] = nil
		elseif kind == "lootbox" then
			data.Lootboxes[id] = (data.Lootboxes[id] or 0) - amount
		elseif kind == "season_xp" then
			local season = env.Schema.Seasons[id]
			if season then
				local progress = Draft.Season(data, id)
				progress.Xp = math.max(0, progress.Xp - amount)
				progress.Level = math.min(season.MaxLevel, progress.Xp // season.XpPerLevel)
			end
		end
	end
	record.Effects = {}
end

-- All or nothing.
function Draft.Run(
	env: Env,
	data: Types.PlayerData,
	recordId: string?,
	body: (draft: Types.PlayerData, record: Types.Record?, actions: Types.Actions) -> ()
): (boolean, string?)
	-- Journal records are shared except the one being changed, so cost doesn't grow with history.
	local shallow = table.clone(data)
	shallow.Journal = {}
	local draft = Util.Copy(shallow)
	draft.Journal = table.clone(data.Journal)
	if recordId and data.Journal[recordId] then
		draft.Journal[recordId] = Util.Copy(data.Journal[recordId])
	end
	local record = if recordId then draft.Journal[recordId] else nil
	local thread = coroutine.create(body)
	local ok, problem = coroutine.resume(thread, draft, record, actionsFor(env, draft, record))
	if ok and coroutine.status(thread) ~= "dead" then
		coroutine.close(thread)
		return false, "atomic callback yielded"
	end
	if not ok then
		return false, tostring(problem)
	end
	-- Same table identity, new contents: ProfileStore holds this reference.
	local target = (data :: unknown) :: { [string]: unknown }
	table.clear(target)
	for key, value in (draft :: unknown) :: { [string]: unknown } do
		target[key] = value
	end
	return true, nil
end

-- Integrity ---------------------------------------------------------------

-- A CRC copy of balances and ownership, saved beside the normal tables.

local Integrity = {}

local function ownership(data: Types.PlayerData): Utils.OwnershipMap
	local map: Utils.OwnershipMap = {}
	for id, entry in data.Owned do
		local sources = entry.Sources
		map[id] = {
			Owned = (type(sources) == "table" and next(sources) ~= nil)
				or (entry.Balance or 0) > 0
				or entry.Subscribed == true,
			Epoch = data.PassEpoch[id] or 1,
			ExpiresAt = if entry.Expires > 0 then entry.Expires else nil,
		}
	end
	return map
end

function Integrity.Seal(data: Types.PlayerData)
	data.Seal = {
		Wallet = BufferCodec.PackNumberMap(data.Wallet),
		Ownership = BufferCodec.PackOwnership(ownership(data)),
	}
end

function Integrity.Verify(data: Types.PlayerData): (boolean, { string })
	local problems: { string } = {}
	if not data.Seal then
		return true, problems
	end

	local walletBuf = data.Seal.Wallet
	if typeof(walletBuf) == "buffer" then
		local map, err = BufferCodec.UnpackNumberMap(walletBuf)
		if not map then
			table.insert(problems, `wallet seal: {err}`)
		elseif not Util.Same(map, data.Wallet) then
			table.insert(problems, "wallet does not match its seal")
		end
	end

	local ownedBuf = data.Seal.Ownership
	if typeof(ownedBuf) == "buffer" then
		local map, err = BufferCodec.UnpackOwnership(ownedBuf)
		if not map then
			table.insert(problems, `ownership seal: {err}`)
		elseif not Util.Same(map, ownership(data)) then
			table.insert(problems, "ownership does not match its seal")
		end
	end

	return #problems == 0, problems
end

-- Profiles ----------------------------------------------------------------

local ProfileStore = (require("../../ProfileStore") :: unknown) :: Types.ProfileStoreModule

local SAVE_TIMEOUT = 30

local Profiles = {}

function Profiles.New(options: Types.ServerOptions): Types.Profiles
	local real = ProfileStore.New(options.StoreName or "Sonder_v2", Data.Template)
	local store: Types.Store = if options.Mock then real.Mock else real

	local sessions: { [number]: Types.Profile } = {}
	local loading: { [number]: boolean } = {}
	local loaded: Types.Signal<Player, Types.Profile> = Signal.New()
	local errors = 0

	ProfileStore.OnError:Connect(function()
		errors += 1
	end)

	local function key(userId: number): string
		return `p_{userId}`
	end

	local function get(userId: number): Types.Profile?
		local profile = sessions[userId]
		return if profile and profile:IsActive() then profile else nil
	end

	local function load(player: Player)
		local userId = player.UserId
		if loading[userId] or sessions[userId] then
			return
		end
		loading[userId] = true
		local profile = store:StartSessionAsync(key(userId), {
			Cancel = function()
				return player.Parent ~= Players
			end,
		})
		loading[userId] = nil

		if not profile then
			if player.Parent == Players then
				player:Kick("Your data could not be loaded. Please rejoin.")
			end
			return
		end

		local session = profile :: Types.Profile
		session:AddUserId(userId)
		session:Reconcile()
		local intact, problems = Integrity.Verify(session.Data)
		if not intact then
			Log.Warn(`integrity check for {userId}: {table.concat(problems, "; ")} - resealing from live data`)
			Integrity.Seal(session.Data)
		end
		local ok, problem = pcall(Data.Migrate, session.Data, options.Migrations or {})
		if not ok then
			Log.Error(`migration failed for {userId}: {problem}`)
			session:EndSession()
			player:Kick("Your data could not be upgraded. Please rejoin later.")
			return
		end

		session.OnSave:Connect(function()
			Integrity.Seal(session.Data)
		end)
		session.OnSessionEnd:Connect(function()
			sessions[userId] = nil
			if player.Parent == Players then
				player:Kick("Your data session ended. Please rejoin.")
			end
		end)

		if player.Parent ~= Players then
			session:EndSession()
			return
		end
		sessions[userId] = session
		loaded:Fire(player, session)
	end

	return {
		Loaded = loaded,
		Errors = function()
			return errors
		end,
		Load = load,
		Release = function(player: Player)
			local profile = sessions[player.UserId]
			if profile then
				profile:EndSession()
			end
		end,
		Get = get,
		WaitFor = function(userId: number, timeout: number)
			local deadline = os.clock() + timeout
			while not get(userId) and os.clock() < deadline do
				task.wait(0.2)
			end
			return get(userId)
		end,
		-- Yields until the change is visible in LastSavedData, i.e. really on the DataStore.
		Confirm = function(profile: Types.Profile, saved: (data: Types.PlayerData) -> boolean)
			local deadline = os.clock() + SAVE_TIMEOUT
			local nextSave = 0
			while os.clock() < deadline do
				if saved(profile.LastSavedData) then
					return true
				end
				if not profile:IsActive() then
					return false
				end
				if os.clock() >= nextSave then
					nextSave = os.clock() + 8
					profile:Save()
				end
				task.wait(0.2)
			end
			return false
		end,
		Message = function(userId: number, message: Types.Message)
			return store:MessageAsync(key(userId), message)
		end,
		Read = function(userId: number): Types.PlayerData?
			local active = get(userId)
			if active then
				return Util.Copy(active.Data)
			end
			local profile = store:GetAsync(key(userId))
			return if profile then profile.Data else nil
		end,
		Erase = function(userId: number)
			local profile = sessions[userId]
			if profile then
				sessions[userId] = nil
				profile:EndSession()
			end
			return store:RemoveAsync(key(userId))
		end,
	}
end

-- Processor ---------------------------------------------------------------

local MAX_ATTEMPTS = 8

local Processor = {}

function Processor.New(core: Types.Core, env: Env, gift: (number, Types.Profile, string) -> boolean): Types.Processor
	local schema, players = core.Schema, core.Players
	local busy: { [string]: boolean } = {}
	local changed: Types.Signal<number, Types.Record> = Signal.New()
	local completed, reversed, failed = 0, 0, 0

	local function publish(userId: number, record: Types.Record)
		if record.State == "Completed" then
			completed += 1
		elseif record.State == "Reversed" then
			reversed += 1
		elseif record.State == "Failed" then
			failed += 1
		end
		Log.Info(`{record.Id}: {record.State} (user {userId})`)
		changed:Fire(userId, table.clone(record))
	end

	-- Handler contexts -------------------------------------------------------

	local function deliverContext(userId: number, profile: Types.Profile, record: Types.Record, prefix: string): Types.DeliverContext
		local id = record.Id
		return {
			UserId = userId,
			Player = players:GetPlayerByUserId(userId),
			ProductId = record.Product,
			RecordId = id,
			Step = function(name: string, action: () -> ())
				local key = prefix .. name
				if profile.Data.Journal[id].Steps[key] then
					return
				end
				action()
				assert(profile:IsActive(), "session ended during delivery")
				-- Re-read: another change may have swapped the data while we yielded.
				profile.Data.Journal[id].Steps[key] = true
			end,
		}
	end

	local function handlerContext(userId: number, record: Types.Record, data: Types.PlayerData, actions: Types.Actions): Types.HandlerContext
		return {
			UserId = userId,
			Player = players:GetPlayerByUserId(userId),
			ProductId = record.Product,
			RecordId = record.Id,
			Data = data.Custom,
			Grant = actions.Reward,
		}
	end

	-- Transitions ------------------------------------------------------------

	local function complete(userId: number, profile: Types.Profile, id: string): boolean
		local record = profile.Data.Journal[id]
		local product = schema.Products[record.Product]
		if not product then
			Log.Error(`{id}: "{record.Product}" is no longer defined`)
			return false
		end

		local deliver = product.Deliver
		if deliver then
			if not players:GetPlayerByUserId(userId) then
				return false
			end
			-- Saved before the yield, so a crash leaves evidence that delivery started.
			Journal.Move(record, "Delivering")
			record.Attempts += 1
			local ok, done = pcall(deliver, deliverContext(userId, profile, record, ""))
			if not profile:IsActive() then
				return false
			end
			record = profile.Data.Journal[id]
			if record.State ~= "Delivering" then
				return false
			end
			if not ok or done ~= true then
				record.Error = if ok then "Deliver did not return true" else tostring(done)
				Journal.Move(record, if record.Attempts >= MAX_ATTEMPTS then "Failed" else "Pending", record.Error)
				publish(userId, record)
				return false
			end
		end

		local ok, problem = Draft.Run(env, profile.Data, id, function(data, found, actions)
			local current = found :: Types.Record
			for _, reward in product.Rewards or ({} :: { Types.Reward }) do
				actions.Reward(reward)
			end
			if product.OnGrant then
				product.OnGrant(handlerContext(userId, current, data, actions))
			end
			current.Error = nil
			if not product.Deliver then
				current.Attempts += 1
			end
			Journal.Move(current, "Completed")
			if current.Robux then
				data.Stats.RobuxSpent += current.Robux
				data.Stats.Purchases += 1
			end
			Journal.Compact(data)
		end)

		record = profile.Data.Journal[id]
		if not ok then
			record.Attempts += 1
			record.Error = problem
			if record.Attempts >= MAX_ATTEMPTS and record.State ~= "Failed" then
				Journal.Move(record, "Failed", problem)
			end
			Log.Warn(`{id}: {problem}`)
		end
		publish(userId, record)
		return ok
	end

	local function undone(userId: number, profile: Types.Profile, record: Types.Record): boolean
		local product = schema.Products[record.Product]
		local undo = product and product.Undo
		if not undo then
			return true
		end
		if not players:GetPlayerByUserId(userId) then
			return false
		end
		local ok, done = pcall(undo, deliverContext(userId, profile, record, "undo:"))
		return ok and done == true and profile:IsActive()
	end

	local function reverse(userId: number, profile: Types.Profile, id: string): boolean
		if not undone(userId, profile, profile.Data.Journal[id]) then
			return false
		end
		local ok, problem = Draft.Run(env, profile.Data, id, function(data, found, actions)
			local current = found :: Types.Record
			local product = schema.Products[current.Product]
			if product and product.OnRevoke then
				product.OnRevoke(handlerContext(userId, current, data, actions))
			end
			Draft.Reverse(env, data, current)
			current.Refund = nil
			Journal.Move(current, "Reversed")
		end)
		if ok then
			publish(userId, profile.Data.Journal[id])
		else
			Log.Error(`{id}: reversal failed: {problem}`)
		end
		return ok
	end

	-- A refund before completion: undo whatever was partly delivered, then close.
	local function cancel(userId: number, profile: Types.Profile, id: string): boolean
		local record = profile.Data.Journal[id]
		local touched = record.Attempts > 0 or next(record.Steps) ~= nil
		if touched and not undone(userId, profile, record) then
			return false
		end
		record = profile.Data.Journal[id]
		record.Refund = nil
		Journal.Move(record, "Cancelled", "refunded before completion")
		publish(userId, record)
		return true
	end

	-- Scheduling -------------------------------------------------------------

	local function advance(userId: number, profile: Types.Profile, id: string): boolean
		local record = profile.Data.Journal[id]
		if Journal.IsSettled(record) then
			return true
		end
		if not record.Refund then
			if record.GiftTo then
				return gift(userId, profile, id)
			end
			local done = complete(userId, profile, id)
			if not profile.Data.Journal[id].Refund then
				return done
			end
		end
		if profile.Data.Journal[id].State == "Completed" then
			return reverse(userId, profile, id)
		end
		return cancel(userId, profile, id)
	end

	-- True when nothing more is owed.
	local function run(userId: number, id: string): boolean
		local lock = `{userId}/{id}`
		local profile = core.Profiles.Get(userId)
		if not profile or not profile.Data.Journal[id] or busy[lock] then
			return false
		end
		busy[lock] = true
		local ok, result = pcall(advance, userId, profile :: Types.Profile, id)
		busy[lock] = nil
		if not ok then
			Log.Error(`{id}: {result}`)
			return false
		end
		return result == true
	end

	return {
		Changed = changed,
		Counts = function()
			return completed, reversed, failed
		end,
		Run = run,
		Refund = function(userId: number, id: string, productId: string?): boolean
			local profile = core.Profiles.Get(userId)
			if not profile then
				return false
			end
			local record: Types.Record? = profile.Data.Journal[id]
			if not record then
				if not productId then
					return false
				end
				record = Journal.Create(profile.Data, id, { Product = productId })
			end
			local found = record :: Types.Record
			if found.State ~= "Cancelled" and found.State ~= "Reversed" then
				found.Refund = true
				run(userId, id)
			end
			return true
		end,
		Recover = function(userId: number, includeFailed: boolean)
			local profile = core.Profiles.Get(userId)
			if not profile then
				return
			end
			local pending: { string } = {}
			for id, record in profile.Data.Journal do
				if not Journal.IsSettled(record) and (includeFailed or record.State ~= "Failed") then
					if record.State == "Delivering" and not busy[`{userId}/{id}`] then
						Journal.Move(record, "Pending", "recovered")
					end
					table.insert(pending, id)
				end
			end
			for _, id in pending do
				run(userId, id)
			end
		end,
	}
end

return {
	Data = Data,
	Journal = Journal,
	Draft = Draft,
	Integrity = Integrity,
	Profiles = Profiles,
	Processor = Processor,
}
