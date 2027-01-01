--!strict
-- Definition types, the public API surface and the type functions that build id unions.

-- Keys of a definition table; never when the section is absent.
export type function Keys(t)
	if t:is("union") then
		for _, part in t:components() do
			if part:is("table") then
				t = part
			end
		end
	end
	if not t:is("table") then
		return types.never
	end
	local list = {}
	for key in t:properties() do
		table.insert(list, key)
	end
	if #list == 0 then
		return types.never
	elseif #list == 1 then
		return list[1]
	end
	return types.unionof(table.unpack(list))
end

-- Keys of the products whose Kind is `wanted`.
export type function KeysOfKind(t, wanted)
	if not t:is("table") then
		return types.never
	end
	local list = {}
	for key, property in t:properties() do
		local product = property.read
		if product and product:is("table") then
			local kind = product:readproperty(types.singleton("Kind"))
			if kind and kind == wanted then
				table.insert(list, key)
			end
		end
	end
	if #list == 0 then
		return types.never
	elseif #list == 1 then
		return list[1]
	end
	return types.unionof(table.unpack(list))
end


-- Keys of the products whose Kind is *not* `excluded` (e.g. everything except Pass).
export type function KeysExceptKind(t, excluded)
	if not t:is("table") then
		return types.never
	end
	local list = {}
	for key, property in t:properties() do
		local product = property.read
		if product and product:is("table") then
			local kind = product:readproperty(types.singleton("Kind"))
			if kind and kind ~= excluded then
				table.insert(list, key)
			end
		end
	end
	if #list == 0 then
		return types.never
	elseif #list == 1 then
		return list[1]
	end
	return types.unionof(table.unpack(list))
end

export type function MapKeys(t, value)
	local result = types.newtable()
	if t:is("union") then
		for _, part in t:components() do
			if part:is("table") then
				t = part
			end
		end
	end
	if t:is("table") then
		for key in t:properties() do
			result:setproperty(key, value)
		end
	end
	return result
end

-- One entry per path accepted by Client.Get and Client.Observe, mapped to its value type.
export type function Paths(state, currencies, products)
	local result = types.newtable()
	for _, section in { "Wallet", "Owned", "Inventory", "Perks", "Offers", "Quests", "Seasons", "Titles", "Badges", "XP", "Lootboxes" } do
		local key = types.singleton(section)
		local value = state:readproperty(key)
		if value then
			result:setproperty(key, value)
		end
	end
	for index, definitions in { currencies, products } do
		local section = if index == 1 then "Wallet" else "Owned"
		local values = state:readproperty(types.singleton(section))
		local found: type = definitions
		if found:is("union") then
			for _, part in found:components() do
				if part:is("table") then
					found = part
				end
			end
		end
		if values ~= nil and (values :: type):is("table") and found:is("table") then
			for key in found:properties() do
				local value = values:readproperty(key)
				if value then
					result:setproperty(types.singleton(section .. "." .. (key:value() :: string)), value)
				end
			end
		end
	end
	return result
end

export type Kind = "Consumable" | "Permanent" | "Timed" | "Pass" | "Subscription" | "Bundle" | "Seasonal" | "Cosmetic" | "CurrencyPack"
export type State = "Pending" | "Delivering" | "Failed" | "Completed" | "Cancelled" | "Reversed"
export type RewardType = "currency" | "item" | "unlock" | "time" | "xp" | "title" | "badge" | "lootbox" | "season_xp"
export type Metadata = { [string]: unknown }
export type Custom = { [string]: unknown }

export type Reward =
	{ Type: "currency", Id: string, Amount: number }
	| { Type: "item", Id: string, Amount: number, Metadata: Metadata? }
	| { Type: "unlock", Id: string }
	| { Type: "time", Id: string, Seconds: number }
	| { Type: "xp", Amount: number, Track: string? }
	| { Type: "title", Id: string }
	| { Type: "badge", Id: string }
	| { Type: "lootbox", Id: string, Amount: number? }
	| { Type: "season_xp", Amount: number }

-- Passed to OnGrant / OnRevoke, which run atomically and must not yield.
export type HandlerContext = {
	UserId: number,
	Player: Player?,
	ProductId: string,
	RecordId: string,
	Data: Custom,
	Grant: (reward: Reward) -> (),
}

-- Passed to Deliver / Undo, which write to your own datastore.
export type DeliverContext = {
	UserId: number,
	Player: Player?,
	ProductId: string,
	RecordId: string,
	Step: (name: string, action: () -> ()) -> (),
}

export type Handler = (context: HandlerContext) -> ()
export type ExternalHandler = (context: DeliverContext) -> boolean
export type Predicate = (data: PlayerData, productId: string) -> boolean

export type ProductOptions = {
	Name: string?,
	Description: string?,
	Icon: string?,
	Tags: { string }?,
	Category: string?,
	Rewards: { Reward }?,
	Perks: { [string]: number }?,
	Giftable: boolean?,
	Limit: number?,
	PeriodLimit: number?,
	PeriodSeconds: number?,
	Requires: string?,
	RequiresAll: { string }?,
	RequiresAny: { string }?,
	StartsAt: number?,
	EndsAt: number?,
	Hidden: boolean?,
	OnGrant: Handler?,
	OnRevoke: Handler?,
	OnExpire: ((userId: number, productId: string) -> ())?,
	Deliver: ExternalHandler?,
	Undo: ExternalHandler?,
	Validate: Predicate?,
	Priority: number?,
}

-- Flat (not an intersection) so type functions can read Kind.
export type Product<K = Kind> = {
	Kind: K,
	AssetId: number?,
	SubscriptionId: string?,
	Name: string?,
	Description: string?,
	Icon: string?,
	Tags: { string }?,
	Category: string?,
	Rewards: { Reward }?,
	Perks: { [string]: number }?,
	Giftable: boolean?,
	Limit: number?,
	PeriodLimit: number?,
	PeriodSeconds: number?,
	Requires: string?,
	RequiresAll: { string }?,
	RequiresAny: { string }?,
	StartsAt: number?,
	EndsAt: number?,
	Hidden: boolean?,
	OnGrant: Handler?,
	OnRevoke: Handler?,
	OnExpire: ((userId: number, productId: string) -> ())?,
	Deliver: ExternalHandler?,
	Undo: ExternalHandler?,
	Validate: Predicate?,
	Priority: number?,
}

export type Offer = {
	Price: { [string]: number },
	Rewards: { Reward },
	Limit: number?,
	PeriodLimit: number?,
	PeriodSeconds: number?,
	Requires: string?,
	RequiresAll: { string }?,
	RequiresAny: { string }?,
	StartsAt: number?,
	EndsAt: number?,
	Hidden: boolean?,
	Tags: { string }?,
}

export type CurrencyDef = { Default: number?, Max: number?, DisplayName: string?, Icon: string? }

export type ItemDef = {
	Name: string?,
	Description: string?,
	Icon: string?,
	MaxStack: number?,
	Rarity: ("Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic")?,
	Tags: { string }?,
}

export type QuestObjective = { Id: string, Target: number, Type: string?, Params: Metadata? }

export type QuestDef = {
	Name: string,
	Description: string?,
	Type: "daily" | "weekly" | "seasonal" | "story" | "achievement" | "repeatable",
	Objectives: { QuestObjective },
	Rewards: { Reward },
	Requires: { string }?, -- quest ids that must be claimed first
	StartsAt: number?,
	EndsAt: number?,
	AutoClaim: boolean?,
}

export type SeasonDef = {
	Name: string,
	StartsAt: number,
	EndsAt: number,
	XpPerLevel: number,
	MaxLevel: number,
	FreeTrack: { [number]: { Reward } },
	PremiumTrack: { [number]: { Reward } },
	PremiumProductId: string?,
	DailyXpCap: number?,
}

export type PromoCode = {
	Rewards: { Reward },
	Limit: number?, -- across all servers
	StartsAt: number?,
	EndsAt: number?,
	Requires: string?,
}

export type GameEvent = {
	Id: string,
	Name: string,
	StartsAt: number,
	EndsAt: number,
	Multiplier: { [string]: number }?, -- currency ids, or "xp"
	OnStart: (() -> ())?,
	OnEnd: (() -> ())?,
}

-- Saved data -------------------------------------------------------------

export type Entry = { Balance: number, Expires: number, Sources: { [string]: boolean }, Subscribed: boolean? }
export type InventorySlot = { Id: string, Amount: number, Metadata: Metadata?, AcquiredAt: number }
export type QuestProgress = { Objectives: { [string]: number }, Completed: boolean, Claimed: boolean, Period: number }
export type SeasonProgress = {
	Xp: number,
	Level: number,
	Premium: boolean,
	Day: number,
	DayXp: number,
	ClaimedFree: { [string]: boolean },
	ClaimedPremium: { [string]: boolean },
}
export type Effect = { Kind: RewardType, Id: string, Amount: number }

export type Record = {
	Id: string,
	Product: string,
	State: State,
	Created: number,
	Updated: number,
	Attempts: number,
	Steps: { [string]: boolean },
	Effects: { Effect },
	History: { { At: number, To: State, Note: string? } },
	Robux: number?,
	GiftTo: number?,
	From: number?,
	Refund: boolean?,
	Error: string?,
}

export type LedgerEntry = { At: number, Kind: RewardType, Id: string, Amount: number, Source: string }
export type Sourced = { [string]: { [string]: boolean } }

export type PlayerData = {
	Version: number,
	Wallet: { [string]: number },
	Owned: { [string]: Entry },
	Inventory: { [string]: InventorySlot },
	Journal: { [string]: Record },
	Ledger: { LedgerEntry },
	Stats: { RobuxSpent: number, Purchases: number },
	Offers: { [string]: number },
	Periods: { [string]: { Since: number, Count: number } },
	Codes: { [string]: number },
	Operations: { [string]: number },
	PassEpoch: { [string]: number },
	Gift: { Product: string?, To: number?, At: number? },
	Quests: { [string]: QuestProgress },
	Seasons: { [string]: SeasonProgress },
	XP: { [string]: number },
	Titles: Sourced,
	Badges: Sourced,
	Lootboxes: { [string]: number },
	Seal: { Wallet: buffer?, Ownership: buffer? },
	Custom: Custom,
}

export type ServerOptions = {
	AdminUserIds: { number }?,
	AutoSyncPasses: boolean?,
	LogLevel: ("Trace" | "Debug" | "Info" | "Warn" | "Error" | "Fatal")?,
	StoreName: string?,
	Mock: boolean?,
	Migrations: { (custom: Custom) -> () }?,
	Leaderboard: boolean?,
	Analytics: boolean?,
	Promos: { [string]: PromoCode }?, -- server-only so codes never replicate
	BeforePrompt: ((player: Player, productId: string) -> boolean)?,
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, listener: (T...) -> ()) -> () -> (),
	Fire: (self: Signal<T...>, T...) -> (),
}

export type Health = { StoreErrors: number, Completed: number, Reversed: number, Failed: number }
export type Spender = { userId: number, robux: number }
export type Notice = { Product: string, State: State }

export type Schema = {
	Currencies: { [string]: CurrencyDef },
	Products: { [string]: Product<Kind> },
	Offers: { [string]: Offer },
	Items: { [string]: ItemDef },
	Quests: { [string]: QuestDef },
	Seasons: { [string]: SeasonDef },
	ByAsset: { [number]: string },
	ByPass: { [number]: string },
}

export type EconomyApi<CurrencyId, ConsumableId> = {
	Add: (userId: number, currency: CurrencyId, amount: number, operationId: string?) -> (boolean, string?),
	Spend: (userId: number, currency: CurrencyId, amount: number, operationId: string?) -> (boolean, string?),
	Balance: (userId: number, currency: CurrencyId) -> number?,
	Consume: (userId: number, productId: ConsumableId, amount: number, operationId: string?) -> (boolean, string?),
}

export type FullEconomyApi<CurrencyId, ConsumableId, ProductId, OfferId> = EconomyApi<CurrencyId, ConsumableId> & {
	Buy: (userId: number, offerId: OfferId) -> (boolean, string?),
	Redeem: (userId: number, code: string) -> (boolean, string?),
	Grant: (userId: number, productId: ProductId, operationId: string) -> boolean,
	Update: (userId: number, body: (custom: Custom) -> ()) -> (boolean, string?),
}

export type PromosApi = {
	Redeem: (userId: number, code: string) -> (boolean, string?),
	HasRedeemed: (userId: number, code: string) -> boolean,
}

export type OwnershipApi<ProductId, PassId> = {
	-- Either catalog id; prefer OwnsProduct / OwnsPass when you want kind-checked calls.
	Owns: (userId: number, productId: ProductId | PassId) -> boolean,
	OwnsProduct: (userId: number, productId: ProductId) -> boolean,
	OwnsPass: (userId: number, passId: PassId) -> boolean,
	Sync: (player: Player) -> (),
}

export type AnalyticsApi<ProductId> = {
	Purchase: (userId: number, productId: ProductId, robux: number?) -> (),
	SessionStart: (userId: number) -> (),
	SessionEnd: (userId: number, seconds: number) -> (),
	Funnel: (userId: number, step: string) -> (),
	Custom: (userId: number, name: string, value: number?) -> (),
	-- This server's session only; Shop.TopSpenders is the persistent board.
	GetTopSpenders: (limit: number?) -> { { UserId: number, Spent: number } },
}

export type InventoryApi<ItemId> = {
	Get: (userId: number, itemId: ItemId) -> InventorySlot?,
	Count: (userId: number, itemId: ItemId) -> number,
	Has: (userId: number, itemId: ItemId, amount: number?) -> boolean,
	Grant: (userId: number, itemId: ItemId, amount: number, metadata: Metadata?) -> (boolean, string?),
	Revoke: (userId: number, itemId: ItemId, amount: number) -> (boolean, string?),
	SetMetadata: (userId: number, itemId: ItemId, metadata: Metadata) -> (boolean, string?),
	List: (userId: number) -> { [string]: InventorySlot },
}

export type QuestsApi<QuestId> = {
	Start: (userId: number, questId: QuestId) -> (boolean, string?),
	Progress: (userId: number, questId: QuestId, objectiveId: string, amount: number?) -> (boolean, string?),
	Claim: (userId: number, questId: QuestId) -> (boolean, string?),
	Get: (userId: number, questId: QuestId) -> QuestProgress?,
	ListActive: (userId: number) -> { [string]: QuestProgress },
}

export type SeasonsApi<SeasonId> = {
	AddXp: (userId: number, seasonId: SeasonId, amount: number) -> number,
	Get: (userId: number, seasonId: SeasonId) -> SeasonProgress?,
	Claim: (userId: number, seasonId: SeasonId, level: number, track: "free" | "premium") -> (boolean, string?),
	SetPremium: (userId: number, seasonId: SeasonId, premium: boolean) -> (boolean, string?),
	IsActive: (seasonId: SeasonId) -> boolean,
}

export type EventsApi = {
	Register: (event: GameEvent) -> (),
	IsActive: (eventId: string) -> boolean,
	GetActive: () -> { GameEvent },
	GetMultiplier: (key: string) -> number,
	Started: Signal<GameEvent>,
	Ended: Signal<GameEvent>,
}

export type AdminApi<CurrencyId, ProductId> = {
	IsAdmin: (player: Player) -> boolean,
	GrantProduct: (userId: number, productId: ProductId, operationId: string) -> boolean,
	RevokeProduct: (userId: number, productId: ProductId) -> boolean,
	SetCurrency: (userId: number, currency: CurrencyId, amount: number) -> (boolean, string?),
	AddCurrency: (userId: number, currency: CurrencyId, delta: number) -> (boolean, string?),
	Inspect: (userId: number) -> PlayerData?,
	ForceSave: (userId: number) -> boolean,
}

export type ServerApi<CurrencyId, ProductId, PassId, ConsumableId, TimedId, OfferId, ItemId, QuestId, SeasonId> = {
	Ready: Signal<Player>,
	Changed: Signal<number, Record>,
	GiftReceived: Signal<Player, number, string>,
	Start: (options: ServerOptions?) -> (),
	Prompt: (player: Player, productId: ProductId | PassId) -> (boolean, string?),
	PromptProduct: (player: Player, productId: ProductId) -> (boolean, string?),
	PromptPass: (player: Player, passId: PassId) -> (boolean, string?),
	Gift: (player: Player, productId: ProductId | PassId, recipientUserId: number) -> (boolean, string?),
	Buy: (player: Player, offerId: OfferId) -> (boolean, string?),
	Redeem: (player: Player, code: string) -> (boolean, string?),
	Grant: (userId: number, productId: ProductId, operationId: string) -> boolean,
	Owns: (userId: number, productId: ProductId | PassId) -> boolean,
	OwnsProduct: (userId: number, productId: ProductId) -> boolean,
	OwnsPass: (userId: number, passId: PassId) -> boolean,
	Count: (userId: number, productId: ConsumableId) -> number,
	TimeLeft: (userId: number, productId: TimedId) -> number,
	Perk: (userId: number, name: string) -> number,
	Custom: (userId: number) -> Custom?,
	UpdateCustom: (userId: number, body: (custom: Custom) -> ()) -> (boolean, string?),
	Refund: (userId: number, purchaseId: string, productId: ProductId?) -> boolean,
	Reconcile: (player: Player) -> (),
	Retry: (userId: number, recordId: string) -> boolean,
	Transaction: (userId: number, recordId: string) -> Record?,
	Explain: (userId: number, recordId: string) -> string,
	Export: (userId: number) -> PlayerData?,
	Erase: (userId: number) -> boolean,
	TopSpenders: (count: number) -> { Spender },
	Health: () -> Health,
	Economy: FullEconomyApi<CurrencyId, ConsumableId, ProductId, OfferId>,
	Promos: PromosApi,
	Ownership: OwnershipApi<ProductId, PassId>,
	Analytics: AnalyticsApi<ProductId>,
	Inventory: InventoryApi<ItemId>,
	Quests: QuestsApi<QuestId>,
	Seasons: SeasonsApi<SeasonId>,
	Events: EventsApi,
	Admin: AdminApi<CurrencyId, ProductId>,
}

export type OwnedView = { Balance: number, Expires: number, Owned: boolean }

export type ClientState<Wallet, Owned> = {
	Wallet: Wallet,
	Owned: Owned,
	Inventory: { [string]: InventorySlot },
	Perks: { [string]: number },
	Offers: { [string]: number },
	Quests: { [string]: QuestProgress },
	Seasons: { [string]: SeasonProgress },
	Titles: Sourced,
	Badges: Sourced,
	XP: { [string]: number },
	Lootboxes: { [string]: number },
}

export type ClientApi<State, CurrencyId, ProductId, PassId, ConsumableId, TimedId, OfferId, QuestId, SeasonId> = {
	Ready: Signal<>,
	Transaction: Signal<Notice>,
	Start: () -> (),
	Prompt: (productId: ProductId | PassId) -> (boolean, string?),
	PromptProduct: (productId: ProductId) -> (boolean, string?),
	PromptPass: (passId: PassId) -> (boolean, string?),
	Gift: (productId: ProductId | PassId, recipientUserId: number) -> (boolean, string?),
	Buy: (offerId: OfferId) -> (boolean, string?),
	Redeem: (code: string) -> (boolean, string?),
	ClaimQuest: (questId: QuestId) -> (boolean, string?),
	ClaimSeason: (seasonId: SeasonId, level: number, track: "free" | "premium") -> (boolean, string?),
	State: () -> State?,
	ObserveBalance: (currency: CurrencyId, listener: (balance: number) -> ()) -> () -> (),
	ObserveOwned: (productId: ProductId | PassId, listener: (owned: boolean) -> ()) -> () -> (),
	Balance: (currency: CurrencyId) -> number,
	Count: (productId: ConsumableId) -> number,
	Owns: (productId: ProductId | PassId) -> boolean,
	OwnsProduct: (productId: ProductId) -> boolean,
	OwnsPass: (passId: PassId) -> boolean,
	TimeLeft: (productId: TimedId) -> number,
	Price: (productId: ProductId | PassId) -> number?,
}

-- Every id is a plain string inside the library; the entry module narrows them.
export type AnyServer = ServerApi<string, string, string, string, string, string, string, string, string>
type AnyState = ClientState<{ [string]: number }, { [string]: OwnedView }>
export type AnyClient = ClientApi<AnyState, string, string, string, string, string, string, string, string> & {
	Get: (path: string) -> unknown,
	Observe: (path: string) -> Signal<unknown>,
}

type PathApi<Paths> = {
	Get: <K>(path: K & keyof<Paths>) -> index<Paths, K>,
	-- Connect also fires with the current value, if there is one.
	Observe: <K>(path: K & keyof<Paths>) -> Signal<index<Paths, K>>,
}


-- ProductId = catalog entries that are not Pass (dev products, bundles, timed, ...).
-- PassId    = gamepass entries only.
export type Server<C, P, O, I, Q, S> = ServerApi<
	Keys<C>,
	KeysExceptKind<P, "Pass">,
	KeysOfKind<P, "Pass">,
	KeysOfKind<P, "Consumable">,
	KeysOfKind<P, "Timed">,
	Keys<O>,
	Keys<I>,
	Keys<Q>,
	Keys<S>
>

type ViewOf<C, P> = ClientState<MapKeys<C, number>, MapKeys<P, OwnedView?>>

export type Client<C, P, O, Q, S> = ClientApi<
	ViewOf<C, P>,
	Keys<C>,
	KeysExceptKind<P, "Pass">,
	KeysOfKind<P, "Pass">,
	KeysOfKind<P, "Consumable">,
	KeysOfKind<P, "Timed">,
	Keys<O>,
	Keys<Q>,
	Keys<S>
> & PathApi<Paths<ViewOf<C, P>, C, P>>

export type Shop<C, P, O, I, Q, S> = Server<C, P, O, I, Q, S> & {
	Schema: Schema,
	Server: Server<C, P, O, I, Q, S>, -- nil on the client
	Client: Client<C, P, O, Q, S>, -- nil on the server
}

export type Message = { Type: "Gift" | "Grant" | "Refund", Id: string, Product: string, From: number? }

export type Profile = {
	Data: PlayerData,
	LastSavedData: PlayerData,
	IsActive: (self: Profile) -> boolean,
	Save: (self: Profile) -> (),
	EndSession: (self: Profile) -> (),
	Reconcile: (self: Profile) -> (),
	AddUserId: (self: Profile, userId: number) -> (),
	MessageHandler: (self: Profile, handler: (message: Message, processed: () -> ()) -> ()) -> (),
	OnSave: { Connect: (self: unknown, listener: () -> ()) -> unknown },
	OnSessionEnd: { Connect: (self: unknown, listener: () -> ()) -> unknown },
}

export type Store = {
	StartSessionAsync: (self: Store, key: string, params: { Cancel: () -> boolean }) -> Profile?,
	MessageAsync: (self: Store, key: string, message: Message) -> boolean,
	GetAsync: (self: Store, key: string) -> Profile?,
	RemoveAsync: (self: Store, key: string) -> boolean,
}

export type ProfileStoreModule = {
	New: (name: string, template: PlayerData) -> Store & { Mock: Store },
	OnError: { Connect: (self: unknown, listener: () -> ()) -> unknown },
}

export type Actions = {
	Currency: (id: string, delta: number) -> (),
	Item: (id: string, delta: number, metadata: Metadata?) -> (),
	Reward: (reward: Reward) -> (),
}

export type Profiles = {
	Loaded: Signal<Player, Profile>,
	Errors: () -> number,
	Load: (player: Player) -> (),
	Release: (player: Player) -> (),
	Get: (userId: number) -> Profile?,
	WaitFor: (userId: number, timeout: number) -> Profile?,
	Confirm: (profile: Profile, saved: (data: PlayerData) -> boolean) -> boolean,
	Message: (userId: number, message: Message) -> boolean,
	Read: (userId: number) -> PlayerData?,
	Erase: (userId: number) -> boolean,
}

export type Processor = {
	Changed: Signal<number, Record>,
	Counts: () -> (number, number, number),
	Run: (userId: number, recordId: string) -> boolean,
	Refund: (userId: number, recordId: string, productId: string?) -> boolean,
	Recover: (userId: number, includeFailed: boolean) -> (),
}

export type Body = (data: PlayerData, actions: Actions) -> ()

export type Economy = EconomyApi<string, string> & {
	-- Atomic: all changes commit or none do. Idempotent when operationId is given.
	Transact: (userId: number, operationId: string?, body: Body) -> (boolean, string?),
	Buy: (userId: number, offerId: string) -> (boolean, string?),
	Grant: (userId: number, productId: string, operationId: string) -> boolean,
}

export type Gifting = {
	Prepare: (userId: number, productId: string, recipient: number) -> (boolean, string?),
	Cancel: (userId: number) -> (),
	Claim: (data: PlayerData, productId: string) -> number?,
	Send: (userId: number, profile: Profile, recordId: string) -> boolean,
}

export type Ownership = {
	Pass: (userId: number, productId: string, justBought: boolean) -> (),
	Sync: (player: Player) -> (),
	Start: () -> (),
}

export type Replication = {
	Full: (player: Player) -> unknown,
	Start: () -> (),
}

export type Telemetry = {
	Record: (userId: number, record: Record) -> (),
	Event: (userId: number, name: string, value: number?) -> (),
	Top: (count: number) -> { Spender },
}

export type Promos = PromosApi

export type Core = {
	Schema: Schema,
	Options: ServerOptions,
	Players: Players,
	Profiles: Profiles,
	Events: EventsApi,
	GiftReceived: Signal<Player, number, string>,
}

return nil
