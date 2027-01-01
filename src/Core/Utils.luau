--!strict
-- Small utilities used by both sides, plus definition validation.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require("../Types")

-- Log ---------------------------------------------------------------------

local Environment = if RunService:IsServer() then "Server" else "Client"

export type LogLevel = "Trace" | "Debug" | "Info" | "Warn" | "Error" | "Fatal"

local levels: { [LogLevel]: number } = {
	Trace = 0,
	Debug = 1,
	Info = 2,
	Warn = 3,
	Error = 4,
	Fatal = 5,
}

local minimumLevel = 2

local function getMessage(level: number, message: string): string?
	if level >= minimumLevel then
		return `[Sonder.{Environment}]: {message}`
	end
	return nil
end

local Log = {}

function Log.SetLevel(level: LogLevel)
	minimumLevel = assert(levels[level], `[Sonder]: unknown log level "{level}"`)
end

function Log.Trace(message: string)
	local result = getMessage(levels.Trace, message)
	if result then
		print(result)
	end
end

function Log.Debug(message: string)
	local result = getMessage(levels.Debug, message)
	if result then
		print(result)
	end
end

function Log.Info(message: string)
	local result = getMessage(levels.Info, message)
	if result then
		print(result)
	end
end

function Log.Warn(message: string)
	local result = getMessage(levels.Warn, message)
	if result then
		warn(result)
	end
end

function Log.Error(message: string)
	local result = getMessage(levels.Error, message)
	if result then
		warn(result)
	end
end

function Log.Fatal(message: string)
	local result = getMessage(levels.Fatal, message)
	if result then
		error(result, 2)
	end
end

-- Util --------------------------------------------------------------------

local Util = {}

local function copy(value: unknown): unknown
	if type(value) ~= "table" then
		return value
	end
	local result: { [unknown]: unknown } = {}
	for key, child in value :: { [unknown]: unknown } do
		result[key] = copy(child)
	end
	return result
end

function Util.Copy<T>(value: T): T
	return copy(value) :: T
end

function Util.Same(a: unknown, b: unknown): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	local left, right = a :: { [unknown]: unknown }, b :: { [unknown]: unknown }
	for key, value in left do
		if not Util.Same(value, right[key]) then
			return false
		end
	end
	for key in right do
		if left[key] == nil then
			return false
		end
	end
	return true
end

-- Signal ------------------------------------------------------------------

local Signal = {}

function Signal.New<T...>(): Types.Signal<T...>
	local listeners: { [() -> ()]: (T...) -> () } = {}
	return {
		Connect = function(_: Types.Signal<T...>, listener: (T...) -> ()): () -> ()
			local function disconnect()
				listeners[disconnect] = nil
			end
			listeners[disconnect] = listener
			return disconnect
		end,
		Fire = function(_: Types.Signal<T...>, ...: T...)
			for _, listener in listeners do
				task.spawn(listener, ...)
			end
		end,
	}
end

-- Remotes -----------------------------------------------------------------

local NAME = "SonderRemotes"

export type Remotes = { Call: RemoteFunction, Sync: RemoteEvent }

local Remotes = {}

function Remotes.Create(): Remotes
	local folder = Instance.new("Folder")
	folder.Name = NAME
	folder.Parent = ReplicatedStorage
	local call = Instance.new("RemoteFunction")
	call.Name = "Call"
	call.Parent = folder
	local sync = Instance.new("RemoteEvent")
	sync.Name = "Sync"
	sync.Parent = folder
	return { Call = call, Sync = sync }
end

function Remotes.Await(): Remotes
	local folder = ReplicatedStorage:WaitForChild(NAME)
	return {
		Call = folder:WaitForChild("Call") :: RemoteFunction,
		Sync = folder:WaitForChild("Sync") :: RemoteEvent,
	}
end

-- RuntimeTypes ------------------------------------------------------------

local RuntimeTypes = {}

function RuntimeTypes.Text(value: unknown): string?
	if type(value) ~= "string" or #value == 0 or #value > 64 then
		return nil
	end
	return value
end

function RuntimeTypes.Integer(value: unknown): number?
	if type(value) ~= "number" or value % 1 ~= 0 then
		return nil
	end
	return value
end

function RuntimeTypes.Track(value: unknown): ("free" | "premium")?
	if value == "free" then
		return "free"
	elseif value == "premium" then
		return "premium"
	end
	return nil
end

-- BufferCodec -------------------------------------------------------------

local BufferCodec = {}

local CRC_TABLE: { number } = {}
do
	for i = 0, 255 do
		local crc = i
		for _ = 1, 8 do
			if bit32.band(crc, 1) == 1 then
				crc = bit32.bxor(bit32.rshift(crc, 1), 0xEDB88320)
			else
				crc = bit32.rshift(crc, 1)
			end
		end
		CRC_TABLE[i] = crc
	end
end

local function crc32(data: buffer, offset: number?, length: number?): number
	local off = offset or 0
	local len = length or (buffer.len(data) - off)
	local crc = 0xFFFFFFFF
	for i = 0, len - 1 do
		local b = buffer.readu8(data, off + i)
		crc = bit32.bxor(bit32.rshift(crc, 8), CRC_TABLE[bit32.band(bit32.bxor(crc, b), 0xFF)])
	end
	return bit32.bxor(crc, 0xFFFFFFFF)
end

local function writeVarint(buf: buffer, offset: number, value: number): number
	value = math.floor(value)
	while value >= 0x80 do
		buffer.writeu8(buf, offset, bit32.bor(bit32.band(value, 0x7F), 0x80))
		offset += 1
		value = bit32.rshift(value, 7)
	end
	buffer.writeu8(buf, offset, value)
	return offset + 1
end

local function readVarint(buf: buffer, offset: number): (number, number)
	local result = 0
	local shift = 0
	while true do
		local b = buffer.readu8(buf, offset)
		offset += 1
		result = bit32.bor(result, bit32.lshift(bit32.band(b, 0x7F), shift))
		if bit32.band(b, 0x80) == 0 then
			return result, offset
		end
		shift += 7
		if shift > 35 then
			error("varint too long")
		end
	end
end

local function writeString(buf: buffer, offset: number, str: string): number
	offset = writeVarint(buf, offset, #str)
	buffer.writestring(buf, offset, str)
	return offset + #str
end

local function readString(buf: buffer, offset: number): (string, number)
	local len
	len, offset = readVarint(buf, offset)
	local str = buffer.readstring(buf, offset, len)
	return str, offset + len
end

local MAGIC = 0x534E
local VERSION = 1

export type OwnershipMap = { [string]: {
	Owned: boolean,
	Epoch: number,
	GrantedAt: number?,
	ExpiresAt: number?,
} }

function BufferCodec.PackOwnership(map: OwnershipMap): buffer
	local estimated = 16
	for id in map do
		estimated += #id + 24
	end
	local buf = buffer.create(math.max(estimated, 64))
	local offset = 0

	buffer.writeu16(buf, offset, MAGIC)
	offset += 2
	buffer.writeu8(buf, offset, VERSION)
	offset += 1

	local count = 0
	for _ in map do
		count += 1
	end
	offset = writeVarint(buf, offset, count)

	for productId, rec in map do
		offset = writeString(buf, offset, productId)
		offset = writeVarint(buf, offset, rec.Epoch or 1)
		local flags = 0
		if rec.Owned then
			flags = bit32.bor(flags, 0x01)
		end
		if rec.ExpiresAt then
			flags = bit32.bor(flags, 0x02)
		end
		if rec.GrantedAt then
			flags = bit32.bor(flags, 0x04)
		end
		buffer.writeu8(buf, offset, flags)
		offset += 1
		if rec.GrantedAt then
			buffer.writef64(buf, offset, rec.GrantedAt)
			offset += 8
		end
		if rec.ExpiresAt then
			buffer.writef64(buf, offset, rec.ExpiresAt)
			offset += 8
		end
	end

	local crc = crc32(buf, 0, offset)
	if offset + 4 > buffer.len(buf) then
		local bigger = buffer.create(offset + 4)
		buffer.copy(bigger, 0, buf, 0, offset)
		buf = bigger
	end
	buffer.writeu32(buf, offset, crc)
	offset += 4

	local final = buffer.create(offset)
	buffer.copy(final, 0, buf, 0, offset)
	return final
end

function BufferCodec.UnpackOwnership(buf: buffer): (OwnershipMap?, string?)
	if buffer.len(buf) < 7 then
		return nil, "buffer too short"
	end
	local offset = 0
	local magic = buffer.readu16(buf, offset)
	offset += 2
	if magic ~= MAGIC then
		return nil, "bad magic"
	end
	local version = buffer.readu8(buf, offset)
	offset += 1
	if version ~= VERSION then
		return nil, `unsupported version {version}`
	end

	local count
	count, offset = readVarint(buf, offset)
	local map: OwnershipMap = {}

	for _ = 1, count do
		local productId
		productId, offset = readString(buf, offset)
		local epoch
		epoch, offset = readVarint(buf, offset)
		local flags = buffer.readu8(buf, offset)
		offset += 1
		local owned = bit32.band(flags, 0x01) ~= 0
		local hasExpiry = bit32.band(flags, 0x02) ~= 0
		local grantedAt: number? = nil
		local expiresAt: number? = nil
		if bit32.band(flags, 0x04) ~= 0 then
			grantedAt = buffer.readf64(buf, offset)
			offset += 8
		end
		if hasExpiry then
			expiresAt = buffer.readf64(buf, offset)
			offset += 8
		end
		map[productId] = {
			Owned = owned,
			Epoch = epoch,
			GrantedAt = grantedAt,
			ExpiresAt = expiresAt,
		}
	end

	if offset + 4 > buffer.len(buf) then
		return nil, "missing crc"
	end
	local expected = buffer.readu32(buf, offset)
	local actual = crc32(buf, 0, offset)
	if expected ~= actual then
		return nil, "crc mismatch - data corrupted or tampered"
	end

	return map, nil
end

function BufferCodec.PackNumberMap(map: { [string]: number }): buffer
	local estimated = 8
	for k in map do
		estimated += #k + 12
	end
	local buf = buffer.create(math.max(estimated, 32))
	local offset = 0
	buffer.writeu16(buf, offset, 0x4E4D)
	offset += 2
	local count = 0
	for _ in map do
		count += 1
	end
	offset = writeVarint(buf, offset, count)
	for k, v in map do
		offset = writeString(buf, offset, k)
		buffer.writef64(buf, offset, v)
		offset += 8
	end
	local crc = crc32(buf, 0, offset)
	if offset + 4 > buffer.len(buf) then
		local bigger = buffer.create(offset + 4)
		buffer.copy(bigger, 0, buf, 0, offset)
		buf = bigger
	end
	buffer.writeu32(buf, offset, crc)
	offset += 4
	local final = buffer.create(offset)
	buffer.copy(final, 0, buf, 0, offset)
	return final
end

function BufferCodec.UnpackNumberMap(buf: buffer): ({ [string]: number }?, string?)
	if buffer.len(buf) < 6 then
		return nil, "too short"
	end
	local offset = 0
	if buffer.readu16(buf, offset) ~= 0x4E4D then
		return nil, "bad magic"
	end
	offset += 2
	local count
	count, offset = readVarint(buf, offset)
	local map = {}
	for _ = 1, count do
		local k
		k, offset = readString(buf, offset)
		map[k] = buffer.readf64(buf, offset)
		offset += 8
	end
	if offset + 4 > buffer.len(buf) then
		return nil, "missing crc"
	end
	local expected = buffer.readu32(buf, offset)
	if crc32(buf, 0, offset) ~= expected then
		return nil, "crc mismatch"
	end
	return map, nil
end

BufferCodec.Crc32 = crc32

-- Declare -----------------------------------------------------------------

local function product<K>(kind: K, assetId: number?, options: Types.ProductOptions?): Types.Product<K>
	local result = (if options then table.clone(options) else {}) :: Types.Product<K>
	result.Kind = kind
	result.AssetId = assetId
	return result
end

local Declare = {}

function Declare.Consumable(assetId: number, options: Types.ProductOptions?): Types.Product<"Consumable">
	return product("Consumable" :: "Consumable", assetId, options)
end
function Declare.Permanent(assetId: number, options: Types.ProductOptions?): Types.Product<"Permanent">
	return product("Permanent" :: "Permanent", assetId, options)
end
function Declare.Timed(assetId: number, seconds: number, options: Types.ProductOptions?): Types.Product<"Timed">
	local result = product("Timed" :: "Timed", assetId, options)
	result.Rewards = result.Rewards or { { Type = "time", Id = "@self", Seconds = seconds } }
	return result
end
function Declare.Pass(assetId: number, options: Types.ProductOptions?): Types.Product<"Pass">
	return product("Pass" :: "Pass", assetId, options)
end
function Declare.Bundle(assetId: number, rewards: { Types.Reward }, options: Types.ProductOptions?): Types.Product<"Bundle">
	local result = product("Bundle" :: "Bundle", assetId, options)
	result.Rewards = rewards
	return result
end
function Declare.Subscription(subscriptionId: string, options: Types.ProductOptions?): Types.Product<"Subscription">
	local result = product("Subscription" :: "Subscription", nil, options)
	result.SubscriptionId = subscriptionId
	return result
end

function Declare.Offer(definition: Types.Offer): Types.Offer
	return definition
end
function Declare.Item(definition: Types.ItemDef): Types.ItemDef
	return definition
end
function Declare.Quest(definition: Types.QuestDef): Types.QuestDef
	return definition
end
function Declare.Season(definition: Types.SeasonDef): Types.SeasonDef
	return definition
end
function Declare.Promo(definition: Types.PromoCode): Types.PromoCode
	return definition
end

function Declare.Currency(id: string, amount: number): Types.Reward
	return { Type = "currency", Id = id, Amount = amount }
end
function Declare.ItemReward(id: string, amount: number, metadata: Types.Metadata?): Types.Reward
	return { Type = "item", Id = id, Amount = amount, Metadata = metadata }
end
function Declare.Unlock(id: string): Types.Reward
	return { Type = "unlock", Id = id }
end
function Declare.Time(id: string, seconds: number): Types.Reward
	return { Type = "time", Id = id, Seconds = seconds }
end
function Declare.XP(amount: number, track: string?): Types.Reward
	return { Type = "xp", Amount = amount, Track = track }
end
function Declare.SeasonXP(amount: number): Types.Reward
	return { Type = "season_xp", Amount = amount }
end
function Declare.Title(id: string): Types.Reward
	return { Type = "title", Id = id }
end
function Declare.Badge(id: string): Types.Reward
	return { Type = "badge", Id = id }
end
function Declare.Lootbox(id: string, amount: number?): Types.Reward
	return { Type = "lootbox", Id = id, Amount = amount }
end

-- Schema ------------------------------------------------------------------

export type Input = {
	Currencies: { [string]: Types.CurrencyDef }?,
	Products: { [string]: Types.Product<Types.Kind> },
	Offers: { [string]: Types.Offer }?,
	Items: { [string]: Types.ItemDef }?,
	Quests: { [string]: Types.QuestDef }?,
	Seasons: { [string]: Types.SeasonDef }?,
	Promos: unknown?, -- rejected, see Build
}

local Schema = {}

local function check(condition: unknown, message: string)
	if not condition then
		error(`[Sonder.Schema] {message}`, 0)
	end
end

local function positive(value: number?): boolean
	return value ~= nil and value > 0 and value % 1 == 0
end

local function known(products: { [string]: Types.Product<Types.Kind> }, owner: string, ids: { string }?)
	for _, id in ids or ({} :: { string }) do
		check(products[id], `"{owner}": unknown requirement "{id}"`)
	end
end

-- Also used for promo codes, which are passed to the server separately.
function Schema.Rewards(schema: Types.Schema, owner: string, list: { Types.Reward }): { Types.Reward }
	local resolved: { Types.Reward } = {}
	for _, source in list do
		local reward = table.clone(source)
		if reward.Type == "currency" then
			check(schema.Currencies[reward.Id] and positive(reward.Amount), `"{owner}": bad currency reward`)
		elseif reward.Type == "item" then
			check((schema.Items[reward.Id] or schema.Products[reward.Id]) and positive(reward.Amount), `"{owner}": bad item reward`)
		elseif reward.Type == "unlock" then
			check(schema.Products[reward.Id], `"{owner}": unknown product "{reward.Id}"`)
		elseif reward.Type == "time" then
			if reward.Id == "@self" then
				reward.Id = owner
			end
			check(schema.Products[reward.Id] and positive(reward.Seconds), `"{owner}": bad time reward`)
		elseif reward.Type == "title" or reward.Type == "badge" then
			check(type(reward.Id) == "string" and reward.Id ~= "", `"{owner}": {reward.Type} needs an Id`)
		elseif reward.Type == "lootbox" then
			check(reward.Id ~= "" and (reward.Amount == nil or positive(reward.Amount)), `"{owner}": bad lootbox reward`)
		elseif reward.Type == "xp" or reward.Type == "season_xp" then
			check(positive(reward.Amount), `"{owner}": bad xp reward`)
		else
			check(false, `"{owner}": unknown reward type "{reward.Type}"`)
		end
		table.insert(resolved, reward)
	end
	return resolved
end

function Schema.Build(input: Input): Types.Schema
	check(input.Promos == nil, "move Promos to Shop.Start({ Promos = ... }); definitions replicate to clients")
	local schema: Types.Schema = {
		Currencies = input.Currencies or {},
		Products = {},
		Offers = {},
		Items = input.Items or {},
		Quests = input.Quests or {},
		Seasons = input.Seasons or {},
		ByAsset = {},
		ByPass = {},
	}
	local subscriptions: { [string]: boolean } = {}

	for id, source in input.Products do
		check(string.match(id, "^[%w_%-%.]+$") and #id <= 40, `product "{id}": bad id`)
		local product = table.clone(source)
		if product.Kind == "Subscription" then
			local subscription = product.SubscriptionId
			check(subscription and not subscriptions[subscription], `"{id}": missing or duplicate SubscriptionId`)
			subscriptions[subscription :: string] = true
		else
			local asset = product.AssetId
			check(positive(asset), `"{id}": AssetId must be a positive integer`)
			local index = if product.Kind == "Pass" then schema.ByPass else schema.ByAsset
			check(not index[asset :: number], `"{id}": AssetId is used twice`)
			index[asset :: number] = id
		end
		check(not (product.Deliver and product.OnGrant), `"{id}": use Deliver OR OnGrant`)
		check(not product.Giftable or (product.Kind ~= "Pass" and product.Kind ~= "Subscription"), `"{id}": cannot be gifted`)
		check(not product.PeriodLimit or positive(product.PeriodSeconds), `"{id}": PeriodLimit needs PeriodSeconds`)
		schema.Products[id] = product
	end

	for id, product in schema.Products do
		local rewards: { Types.Reward }? = product.Rewards
		if not rewards then
			if product.Kind == "Consumable" then
				local item: Types.Reward = { Type = "item", Id = id, Amount = 1 }
				rewards = { item }
			elseif product.Kind == "Permanent" or product.Kind == "Pass" or product.Kind == "Cosmetic" then
				local unlock: Types.Reward = { Type = "unlock", Id = id }
				rewards = { unlock }
			end
		end
		product.Rewards = Schema.Rewards(schema, id, rewards or ({} :: { Types.Reward }))
		check(not product.Requires or schema.Products[product.Requires], `"{id}": unknown requirement`)
		known(schema.Products, id, product.RequiresAll)
		known(schema.Products, id, product.RequiresAny)
	end

	for id, source in input.Offers or ({} :: { [string]: Types.Offer }) do
		local offer = table.clone(source)
		check(next(offer.Price), `offer "{id}": needs a Price`)
		for currency, amount in offer.Price do
			check(schema.Currencies[currency] and positive(amount), `offer "{id}": bad price`)
		end
		offer.Rewards = Schema.Rewards(schema, id, offer.Rewards)
		check(not offer.Requires or schema.Products[offer.Requires], `offer "{id}": unknown requirement`)
		known(schema.Products, id, offer.RequiresAll)
		known(schema.Products, id, offer.RequiresAny)
		schema.Offers[id] = offer
	end

	for id, quest in schema.Quests do
		check(#quest.Objectives > 0, `quest "{id}": needs objectives`)
		Schema.Rewards(schema, id, quest.Rewards)
		for _, needed in quest.Requires or ({} :: { string }) do
			check(schema.Quests[needed], `quest "{id}": unknown quest "{needed}"`)
		end
	end
	for id, season in schema.Seasons do
		check(season.EndsAt > season.StartsAt and positive(season.MaxLevel) and positive(season.XpPerLevel), `season "{id}": bad range`)
		check(not season.PremiumProductId or schema.Products[season.PremiumProductId], `season "{id}": unknown PremiumProductId`)
		for _, track in { season.FreeTrack, season.PremiumTrack } do
			for _, rewards in track do
				for _, reward in Schema.Rewards(schema, id, rewards) do
					check(reward.Type ~= "season_xp", `season "{id}": a track cannot reward season_xp`)
				end
			end
		end
	end

	return schema
end

return {
	Log = Log,
	Util = Util,
	Signal = Signal,
	Remotes = Remotes,
	RuntimeTypes = RuntimeTypes,
	BufferCodec = BufferCodec,
	Declare = Declare,
	Schema = Schema,
}
