--!strict
-- Read-only mirror of the player's state, plus requests. Nothing here is authoritative.
local MarketplaceService = game:GetService("MarketplaceService")

local Types = require("../Types")
local Utils = require("../Core/Utils")
local Remotes = Utils.Remotes
local Signal = Utils.Signal
local Util = Utils.Util

type State = Types.ClientState<{ [string]: number }, { [string]: Types.OwnedView }>
type Sections = { [string]: unknown }
type Observer = { signal: Types.Signal<unknown>, last: unknown }

return function(schema: Types.Schema): Types.AnyClient
	local remotes: Utils.Remotes? = nil
	local state: State? = nil
	local observers: { [string]: Observer } = {}
	local prices: { [string]: number } = {}
	local early: Sections = {}
	local ready: Types.Signal<> = Signal.New()
	local transaction: Types.Signal<Types.Notice> = Signal.New()
	local api = { Ready = ready, Transaction = transaction } :: Types.AnyClient

	local function read(path: string): unknown
		local value: unknown = state
		for _, part in string.split(path, ".") do
			if type(value) ~= "table" then
				return nil
			end
			value = (value :: Sections)[part]
		end
		return value
	end

	local function notify()
		for path, observer in observers do
			local value = read(path)
			if not Util.Same(value, observer.last) then
				observer.last = Util.Copy(value)
				observer.signal:Fire(value)
			end
		end
	end

	function api.Start()
		assert(not remotes, "[Sonder]: already started")
		local found = Remotes.Await()
		remotes = found
		found.Sync.OnClientEvent:Connect(function(kind: string, payload: unknown)
			if kind == "State" and not state then
				for section, value in payload :: Sections do
					early[section] = value
				end
			elseif kind == "State" and state then
				local target = (state :: unknown) :: Sections
				for section, value in payload :: Sections do
					target[section] = value
				end
				notify()
			elseif kind == "Transaction" then
				transaction:Fire(payload :: Types.Notice)
			end
		end)
		task.spawn(function()
			while not state do
				local ok, snapshot = pcall(found.Call.InvokeServer, found.Call, "Snapshot")
				if ok and type(snapshot) == "table" then
					local target = (snapshot :: unknown) :: Sections
					for section, value in early do
						target[section] = value
					end
					state = (snapshot :: unknown) :: State
					notify()
					ready:Fire()
				else
					task.wait(0.5)
				end
			end
		end)
	end

	local function call(action: string, ...: string | number): (boolean, string?)
		local found = remotes or error("[Sonder]: call Client.Start() first", 2)
		return found.Call:InvokeServer(action, ...)
	end

	function api.Prompt(productId: string)
		return call("Prompt", productId)
	end
	function api.PromptProduct(productId: string): (boolean, string?)
		local product = schema.Products[productId]
		if not product or product.Kind == "Pass" then
			return false, "NotAProduct"
		end
		return call("Prompt", productId)
	end
	function api.PromptPass(passId: string): (boolean, string?)
		local product = schema.Products[passId]
		if not product or product.Kind ~= "Pass" then
			return false, "NotAPass"
		end
		return call("Prompt", passId)
	end
	function api.Gift(productId: string, recipientUserId: number)
		return call("Gift", productId, recipientUserId)
	end
	function api.Buy(offerId: string)
		return call("Buy", offerId)
	end
	function api.Redeem(code: string)
		return call("Redeem", code)
	end
	function api.ClaimQuest(questId: string)
		return call("ClaimQuest", questId)
	end
	function api.ClaimSeason(seasonId: string, level: number, track: "free" | "premium")
		return call("ClaimSeason", seasonId, level, track)
	end

	function api.State(): State?
		return state
	end

	api.Get = read

	function api.Observe(path: string): Types.Signal<unknown>
		local observer = observers[path]
		if observer then
			return observer.signal
		end
		local base: Types.Signal<unknown> = Signal.New()
		local signal: Types.Signal<unknown> = {
			Connect = function(_: Types.Signal<unknown>, listener: (unknown) -> ()): () -> ()
				local disconnect = base:Connect(listener)
				local current = read(path)
				if current ~= nil then
					task.spawn(listener, current)
				end
				return disconnect
			end,
			Fire = function(_: Types.Signal<unknown>, value: unknown)
				base:Fire(value)
			end,
		}
		observers[path] = { signal = signal, last = Util.Copy(read(path)) }
		return signal
	end

	function api.ObserveBalance(currency: string, listener: (number) -> ()): () -> ()
		return api.Observe(`Wallet.{currency}`):Connect(function(value)
			listener((value :: number?) or 0)
		end)
	end

	function api.ObserveOwned(productId: string, listener: (boolean) -> ()): () -> ()
		return api.Observe(`Owned.{productId}.Owned`):Connect(function(value)
			listener(value == true)
		end)
	end

	function api.Balance(currency: string): number
		return (read(`Wallet.{currency}`) :: number?) or 0
	end
	function api.Count(productId: string): number
		return (read(`Owned.{productId}.Balance`) :: number?) or 0
	end
	function api.Owns(productId: string): boolean
		return read(`Owned.{productId}.Owned`) == true
	end
	function api.OwnsProduct(productId: string): boolean
		local product = schema.Products[productId]
		return product ~= nil and product.Kind ~= "Pass" and api.Owns(productId)
	end
	function api.OwnsPass(passId: string): boolean
		local product = schema.Products[passId]
		return product ~= nil and product.Kind == "Pass" and api.Owns(passId)
	end
	function api.TimeLeft(productId: string): number
		local expires = read(`Owned.{productId}.Expires`) :: number?
		return if expires then math.max(0, expires - os.time()) else 0
	end

	-- Localized Robux price. Yields on first use.
	function api.Price(productId: string): number?
		local product = schema.Products[productId]
		local asset = product and product.AssetId
		if not asset then
			return nil
		end
		if not prices[productId] then
			local info = if product.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
			local ok, result = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, asset, info)
			if ok then
				prices[productId] = result.PriceInRobux
			end
		end
		return prices[productId]
	end

	return api
end
