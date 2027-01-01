--!strict
--[[
	Sonder - Atomic transactions, minus the spaghetti.

		local Shop = Sonder({
			Currencies = { Coins = { Default = 100 } },
			Products = { Vip = Sonder.Pass(123456) },
		})

		Shop.Start({ Mock = true })               -- server
		Shop.Economy.Add(userId, "Coins", 50)

		Shop.Client.Start()                       -- client

	Every call uses ".", never ":" (signals use ":Connect"). Autocomplete needs the new type solver.

		Deliver handlers run at least once: use context.RecordId as an idempotency key.
		Developer product refunds need your own webhook relay calling Shop.Refund.
]]
local RunService = game:GetService("RunService")

local Types = require("@self/Types")
local Utils = require("@self/Core/Utils")

local Declare = Utils.Declare
local Schema = Utils.Schema

export type Reward = Types.Reward
export type Kind = Types.Kind
export type Product<K = Types.Kind> = Types.Product<K>
export type ProductOptions = Types.ProductOptions
export type Offer = Types.Offer
export type CurrencyDef = Types.CurrencyDef
export type ItemDef = Types.ItemDef
export type QuestDef = Types.QuestDef
export type SeasonDef = Types.SeasonDef
export type PromoCode = Types.PromoCode
export type HandlerContext = Types.HandlerContext
export type DeliverContext = Types.DeliverContext
export type ServerOptions = Types.ServerOptions
export type PlayerData = Types.PlayerData
export type Record = Types.Record

export type Definitions<C, P, O, I, Q, S> = {
	Currencies: C?,
	Products: P,
	Offers: O?,
	Items: I?,
	Quests: Q?,
	Seasons: S?,
}

export type Shop<C, P, O, I, Q, S> = Types.Shop<C, P, O, I, Q, S>

local isServer = RunService:IsServer()
local createServer = if isServer then require("@self/Runtime/Server") else nil
local createClient = if isServer then nil else require("@self/Runtime/Client")

local declarators = {
	Version = "1.0.0",
	Consumable = Declare.Consumable,
	Permanent = Declare.Permanent,
	Timed = Declare.Timed,
	Pass = Declare.Pass,
	Bundle = Declare.Bundle,
	Subscription = Declare.Subscription,
	Offer = Declare.Offer,
	Item = Declare.Item,
	Quest = Declare.Quest,
	Season = Declare.Season,
	Promo = Declare.Promo,
	Currency = Declare.Currency,
	ItemReward = Declare.ItemReward,
	Unlock = Declare.Unlock,
	Time = Declare.Time,
	XP = Declare.XP,
	SeasonXP = Declare.SeasonXP,
	Title = Declare.Title,
	Badge = Declare.Badge,
	Lootbox = Declare.Lootbox,
}

export type Module = typeof(declarators)
	& (<C, P, O, I, Q, S>(definitions: Definitions<C, P, O, I, Q, S>) -> Shop<C, P, O, I, Q, S>)

local function build(_module: unknown, definitions: unknown): unknown
	local schema = Schema.Build(definitions :: Utils.Input)
	-- On the server, Shop is the server API itself, so Shop.Economy and Shop.Server.Economy are one table.
	local shop = ((if createServer then createServer(schema) else {}) :: unknown) :: { [string]: unknown }
	rawset(shop, "Schema", schema)
	rawset(shop, "Server", if createServer then shop else nil)
	rawset(shop, "Client", if createClient then createClient(schema) else nil)
	return shop
end

-- A generic call signature cannot be inferred from setmetatable, so it is declared and cast once.
local callable = setmetatable(declarators, { __call = build })
local Sonder = (callable :: never) :: Module

return Sonder
