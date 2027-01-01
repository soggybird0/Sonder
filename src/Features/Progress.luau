--!strict
-- Inventory, quests, seasons and live events.

local Types = require("../Types")
local Utils = require("../Core/Utils")
local Engine = require("../Core/Engine")
local Hub = require("./Hub")
local Util = Utils.Util
local Economy = Hub.Economy
local Draft = Engine.Draft
local Access = Hub.Access
local Signal = Utils.Signal

-- Inventory ---------------------------------------------------------------

local Inventory = {}

function Inventory.New(core: Types.Core, economy: Types.Economy): Types.InventoryApi<string>
	local ensure = Economy.Ensure

	local function get(userId: number, itemId: string): Types.InventorySlot?
		local profile = core.Profiles.Get(userId)
		local slot = profile and profile.Data.Inventory[itemId]
		return if slot then Util.Copy(slot) else nil
	end

	local function count(userId: number, itemId: string): number
		local slot = get(userId, itemId)
		return if slot then slot.Amount else 0
	end

	local function valid(itemId: string, amount: number)
		ensure(core.Schema.Items[itemId], "UnknownItem")
		ensure(amount > 0 and amount % 1 == 0, "InvalidAmount")
	end

	return {
		Get = get,
		Count = count,
		Has = function(userId: number, itemId: string, amount: number?)
			return count(userId, itemId) >= (amount or 1)
		end,
		Grant = function(userId: number, itemId: string, amount: number, metadata: Types.Metadata?)
			return economy.Transact(userId, nil, function(_, actions)
				valid(itemId, amount)
				actions.Item(itemId, amount, metadata)
			end)
		end,
		Revoke = function(userId: number, itemId: string, amount: number)
			return economy.Transact(userId, nil, function(data, actions)
				valid(itemId, amount)
				local slot = data.Inventory[itemId]
				ensure(slot and slot.Amount >= amount, "Insufficient")
				actions.Item(itemId, -amount)
			end)
		end,
		SetMetadata = function(userId: number, itemId: string, metadata: Types.Metadata)
			return economy.Transact(userId, nil, function(data)
				local slot = data.Inventory[itemId]
				ensure(slot, "NotOwned")
				slot.Metadata = metadata
			end)
		end,
		List = function(userId: number)
			local profile = core.Profiles.Get(userId)
			return if profile then Util.Copy(profile.Data.Inventory) else {}
		end,
	}
end

-- Quests ------------------------------------------------------------------

local Quests = {}

-- Daily and weekly quests reset when the period number changes.
local function period(quest: Types.QuestDef): number
	if quest.Type == "daily" then
		return os.time() // 86400
	elseif quest.Type == "weekly" then
		return os.time() // 604800
	end
	return 0
end

function Quests.New(core: Types.Core, economy: Types.Economy): Types.QuestsApi<string>
	local ensure = Economy.Ensure

	local function open(data: Types.PlayerData, questId: string): (Types.QuestProgress, Types.QuestDef)
		local quest = core.Schema.Quests[questId]
		ensure(quest, "UnknownQuest")
		local now = os.time()
		ensure(not quest.StartsAt or now >= quest.StartsAt, "NotStarted")
		ensure(not quest.EndsAt or now <= quest.EndsAt, "Ended")
		for _, needed in quest.Requires or ({} :: { string }) do
			local other = data.Quests[needed]
			ensure(other and other.Claimed, "MissingRequirement")
		end
		local progress = data.Quests[questId]
		if not progress or progress.Period ~= period(quest) then
			progress = { Objectives = {}, Completed = false, Claimed = false, Period = period(quest) }
			data.Quests[questId] = progress
		end
		return progress, quest
	end

	local function claimIn(progress: Types.QuestProgress, quest: Types.QuestDef, actions: Types.Actions)
		ensure(progress.Completed, "NotCompleted")
		ensure(not progress.Claimed, "AlreadyClaimed")
		progress.Claimed = true
		for _, reward in quest.Rewards do
			actions.Reward(reward)
		end
		if quest.Type == "repeatable" then
			progress.Objectives, progress.Completed, progress.Claimed = {}, false, false
		end
	end

	return {
		Start = function(userId: number, questId: string)
			return economy.Transact(userId, nil, function(data)
				open(data, questId)
			end)
		end,
		Progress = function(userId: number, questId: string, objectiveId: string, amount: number?)
			return economy.Transact(userId, nil, function(data, actions)
				local progress, quest = open(data, questId)
				ensure(not progress.Completed, "AlreadyCompleted")
				local found = false
				local done = true
				for _, objective in quest.Objectives do
					local current = progress.Objectives[objective.Id] or 0
					if objective.Id == objectiveId then
						found = true
						current = math.min(current + (amount or 1), objective.Target)
						progress.Objectives[objective.Id] = current
					end
					done = done and current >= objective.Target
				end
				ensure(found, "UnknownObjective")
				progress.Completed = done
				if done and quest.AutoClaim then
					claimIn(progress, quest, actions)
				end
			end)
		end,
		Claim = function(userId: number, questId: string)
			return economy.Transact(userId, nil, function(data, actions)
				local progress, quest = open(data, questId)
				claimIn(progress, quest, actions)
			end)
		end,
		ListActive = function(userId: number)
			local list: { [string]: Types.QuestProgress } = {}
			local profile = core.Profiles.Get(userId)
			if profile then
				for id, progress in profile.Data.Quests do
					if not progress.Claimed then
						list[id] = Util.Copy(progress)
					end
				end
			end
			return list
		end,
		Get = function(userId: number, questId: string): Types.QuestProgress?
			local profile = core.Profiles.Get(userId)
			return if profile then Util.Copy(profile.Data.Quests[questId]) else nil
		end,
	}
end

-- Seasons -----------------------------------------------------------------

local Seasons = {}

function Seasons.New(core: Types.Core, economy: Types.Economy): Types.SeasonsApi<string>
	local ensure = Economy.Ensure

	local function isActive(seasonId: string): boolean
		local season = core.Schema.Seasons[seasonId]
		if not season then
			return false
		end
		local now = os.time()
		return now >= season.StartsAt and now <= season.EndsAt
	end

	return {
		IsActive = isActive,
		AddXp = function(userId: number, seasonId: string, amount: number): number
			economy.Transact(userId, nil, function(data)
				ensure(isActive(seasonId) and amount > 0 and amount % 1 == 0, "Rejected")
				local boosted = math.floor(amount * core.Events.GetMultiplier("xp"))
				Draft.SeasonXp(data, seasonId, core.Schema.Seasons[seasonId], boosted)
			end)
			local profile = core.Profiles.Get(userId)
			local progress = profile and profile.Data.Seasons[seasonId]
			return if progress then progress.Level else 0
		end,
		Get = function(userId: number, seasonId: string): Types.SeasonProgress?
			local profile = core.Profiles.Get(userId)
			return if profile then Util.Copy(profile.Data.Seasons[seasonId]) else nil
		end,
		Claim = function(userId: number, seasonId: string, level: number, track: "free" | "premium")
			return economy.Transact(userId, nil, function(data, actions)
				local season = core.Schema.Seasons[seasonId]
				ensure(season, "UnknownSeason")
				local progress = Draft.Season(data, seasonId)
				ensure(progress.Level >= level, "LevelTooLow")
				local premium = track == "premium"
				if premium then
					local pass = season.PremiumProductId
					ensure(progress.Premium or (pass and Access.Owns(data, pass)), "NotPremium")
				end
				local rewards = (if premium then season.PremiumTrack else season.FreeTrack)[level]
				ensure(rewards, "NoReward")
				-- String keys: sparse numeric keys cannot be saved.
				local claimed = if premium then progress.ClaimedPremium else progress.ClaimedFree
				ensure(not claimed[tostring(level)], "AlreadyClaimed")
				claimed[tostring(level)] = true
				for _, reward in rewards do
					actions.Reward(reward)
				end
			end)
		end,
		SetPremium = function(userId: number, seasonId: string, premium: boolean)
			return economy.Transact(userId, nil, function(data)
				ensure(core.Schema.Seasons[seasonId], "UnknownSeason")
				Draft.Season(data, seasonId).Premium = premium
			end)
		end,
	}
end

-- Events ------------------------------------------------------------------

local Events = {}

function Events.New(): Types.EventsApi
	local registered: { [string]: Types.GameEvent } = {}
	local active: { [string]: boolean } = {}
	local started: Types.Signal<Types.GameEvent> = Signal.New()
	local ended: Types.Signal<Types.GameEvent> = Signal.New()

	local function tick()
		local now = os.time()
		for id, event in registered do
			local running = now >= event.StartsAt and now <= event.EndsAt
			if running ~= (active[id] == true) then
				active[id] = running
				local callback = if running then event.OnStart else event.OnEnd
				if callback then
					task.spawn(callback)
				end
				(if running then started else ended):Fire(event)
			end
		end
	end

	task.spawn(function()
		while true do
			task.wait(15)
			tick()
		end
	end)

	return {
		Started = started,
		Ended = ended,
		Register = function(event: Types.GameEvent)
			registered[event.Id] = event
			tick()
		end,
		IsActive = function(id: string)
			return active[id] == true
		end,
		GetActive = function()
			local list: { Types.GameEvent } = {}
			for id, event in registered do
				if active[id] then
					table.insert(list, event)
				end
			end
			return list
		end,
		GetMultiplier = function(key: string)
			local total = 1
			for id, event in registered do
				local value = event.Multiplier and event.Multiplier[key]
				if active[id] and value then
					total *= value
				end
			end
			return total
		end,
	}
end

return {
	Inventory = Inventory,
	Quests = Quests,
	Seasons = Seasons,
	Events = Events,
}
