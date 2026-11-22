local M = {}
-- ---- Color3 / Vector3 / Enum / Random
local function lerp(a, b, t)
	return a + (b - a) * t
end
local ColorMT = {}
ColorMT.__index = {
	Lerp = function(self, o, t)
		return setmetatable({ R = lerp(self.R, o.R, t), G = lerp(self.G, o.G, t), B = lerp(self.B, o.B, t) }, ColorMT)
	end,
}
local function c(r, g, b)
	return setmetatable({ R = r, G = g, B = b }, ColorMT)
end
M.Color3 = {
	fromRGB = function(r, g, b)
		return c(r / 255, g / 255, b / 255)
	end,
	new = function(r, g, b)
		return c(r, g, b)
	end,
	fromHSV = function(h, s, v)
		return c(v, v, v)
	end,
}
M.Vector3 = {
	new = function(x, y, z)
		return { X = x, Y = y, Z = z }
	end,
	zero = { X = 0, Y = 0, Z = 0 },
}
M.Vector2 = M.Vector3
M.Enum = setmetatable({}, {
	__index = function()
		return setmetatable({}, {
			__index = function(_, k)
				return k
			end,
		})
	end,
})
M.Random = {
	new = function(seed)
		local state = ((seed or 1) * 1103515245 + 12345) % 2147483648
		local r = {}
		function r:NextInteger(a, b)
			state = (state * 1103515245 + 12345) % 2147483648
			return a + (state // 65536) % (b - a + 1)
		end
		function r:NextNumber()
			state = (state * 1103515245 + 12345) % 2147483648
			return (state // 65536) / 32768
		end
		return r
	end,
}

-- Genel amaçlı: her çağrıda boş tablo veren Roblox kurucuları (arayüz/CFrame değerleri testte önemsiz)
local function blank()
	return setmetatable({}, {
		__mul = function(a) return a end,
		__index = function() return function() return blank() end end,
	})
end
local generic = setmetatable({}, { __index = function() return function() return blank() end end })
M.UDim2 = generic
M.UDim = generic
M.CFrame = generic
M.NumberSequence = generic
M.NumberSequenceKeypoint = generic
M.ColorSequence = generic
M.NumberRange = generic
M.TweenInfo = generic
M.G = generic
-- ---- Instance
local InstanceMT = {}
local function newInstance(className)
	local inst = { ClassName = className, _children = {}, _attrs = {}, Name = className }
	return setmetatable(inst, InstanceMT)
end
InstanceMT.__index = function(self, key)
	if key == "Value" then
		return rawget(self, "_value") -- 'Value' ham tabloda tutulmaz: her atama __newindex'ten geçer (özellik değişim sinyali için)
	end
	local methods = {
		FindFirstChild = function(s, name)
			return rawget(s, "_children")[name]
		end,
		FindFirstChildOfClass = function()
			return nil
		end,
		SetAttribute = function(s, k, v)
			rawget(s, "_attrs")[k] = v
		end,
		GetAttribute = function(s, k)
			return rawget(s, "_attrs")[k]
		end,
		-- Özellik değişim sinyali (PlayerStats ömür boyu kas takibi: leaderstats.Value): değer DEĞİŞİNCE dinleyiciler çağrılır
		GetPropertyChangedSignal = function(s, property)
			return {
				Connect = function(_, f)
					local signals = rawget(s, "_propSignals")
					if not signals then
						signals = {}
						rawset(s, "_propSignals", signals)
					end
					signals[property] = signals[property] or {}
					table.insert(signals[property], f)
					return { Disconnect = function() end }
				end,
			}
		end,
		-- Touched: parça dokunma olayı (WorldsGate geçit tetiği, raf pedleri); taklitte dinleyici saklanır, çağrılmaz
		Touched = {
			Connect = function(_, f)
				local list = rawget(self, "_touched")
				if not list then
					list = {}
					rawset(self, "_touched", list)
				end
				table.insert(list, f)
				return { Disconnect = function() end }
			end,
		},
		-- Destroy: ebeveynin _children tablosundan çıkarır (süs kurup kaldıran modüllerin testi için)
		-- TeleportOptions taklidi: ışınlama verisi saklanır
		SetTeleportData = function(s, data)
			rawset(s, "_teleportData", data)
		end,
		GetTeleportData = function(s)
			return rawget(s, "_teleportData")
		end,
		Destroy = function(s)
			local parent = rawget(s, "Parent")
			if type(parent) == "table" and rawget(parent, "_children") and rawget(parent, "_children")[rawget(s, "Name")] == s then
				rawget(parent, "_children")[rawget(s, "Name")] = nil
			end
		end,
	}
	return methods[key]
end
InstanceMT.__newindex = function(self, key, value)
	-- Lua'da __newindex sadece anahtar tabloda YOKKEN çalışır; sinyal her değişimde tetiklensin diye 'Value' ham tabloda değil '_value'da saklanır
	local old
	if key == "Value" then
		old = rawget(self, "_value")
		rawset(self, "_value", value)
	else
		old = rawget(self, key)
		rawset(self, key, value)
	end
	local signals = rawget(self, "_propSignals")
	if signals and signals[key] and old ~= value then
		for _, listener in signals[key] do
			listener()
		end
	end
	if key == "Parent" and value ~= nil and type(value) == "table" and rawget(value, "_children") then
		rawget(value, "_children")[rawget(self, "Name")] = self
	end
end
M.Instance = { new = newInstance }
M.newInstance = newInstance
-- ---- task
local delayed = {}
M.delayed = delayed
M.task = {
	spawn = function(f, ...)
		local ok, err = pcall(f, ...)
		if not ok and not string.find(tostring(err), "__stop__") then
			print("task.spawn error:", err)
		end
	end,
	delay = function(t, f)
		table.insert(delayed, { t, f })
	end,
	wait = function()
		error("__stop__")
	end,
	defer = function(f, ...)
		f(...)
	end,
}
M.warn = function(...)
	print("WARN", ...)
end
-- ---- game servisleri
local events = {}
M.events = events
local function signal(name)
	return {
		Connect = function(_, f)
			events[name] = f
			return { Disconnect = function() end }
		end,
	}
end
local datastore = {}
M.datastore = datastore
M.datastoreFailures = 0
local function encode(x)
	local t = type(x)
	if t == "table" then
		local parts = {}
		if #x > 0 then
			for _, y in x do
				table.insert(parts, encode(y))
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		for k, y in x do
			table.insert(parts, '"' .. tostring(k) .. '":' .. encode(y))
		end
		return "{" .. table.concat(parts, ",") .. "}"
	elseif t == "string" then
		return '"' .. x .. '"'
	end
	return tostring(x)
end
-- Roblox PolicyService taklidi: M.policy.restricted = true ise 'ArePaidRandomItemsRestricted' döner (test için)
M.policy = { restricted = false }
M.published = {}
M.subscribers = {}
M.badgesAwarded = {}
M.analytics = {} -- AnalyticsService taklidinin kayıtları
M.playersById = {} -- test: çevrimiçi oyuncular (Players:GetPlayerByUserId)
local services = {
	PolicyService = {
		GetPolicyInfoForPlayerAsync = function()
			return { ArePaidRandomItemsRestricted = M.policy.restricted, IsPaidItemTradingAllowed = true }
		end,
	},
	DataStoreService = {
		GetDataStore = function()
			return {
				GetAsync = function(_, key)
					return datastore[key]
				end,
				UpdateAsync = function(_, key, fn)
					if M.datastoreFailures > 0 then -- test: DataStore geçici hatası
						M.datastoreFailures -= 1
						error("mock datastore failure")
					end
					local updated = fn(datastore[key])
					if updated ~= nil then -- Roblox'ta işlev nil dönerse güncelleme İPTAL olur, eski değer kalır
						datastore[key] = updated
					end
					return datastore[key]
				end,
			}
		end,
	},
	Players = {
		PlayerAdded = signal("PlayerAdded"),
		PlayerRemoving = signal("PlayerRemoving"),
		GetPlayers = function()
			return {}
		end,
		GetPlayerByUserId = function(_, userId)
			return M.playersById[userId]
		end,
		GetPlayerFromCharacter = function()
			return nil
		end,
	},
	-- AnalyticsService taklidi: ekonomi ve özel olayları M.analytics'e yazar ({ kind = 'economy' | 'custom', ... })
	AnalyticsService = {
		LogEconomyEvent = function(_, player, flow, currency, balance, amount, transaction, sku)
			table.insert(M.analytics, { kind = "economy", player = player, flow = flow, currency = currency, balance = balance, amount = amount, transaction = transaction, sku = sku })
		end,
		LogCustomEvent = function(_, player, name, value, fields)
			table.insert(M.analytics, { kind = "custom", player = player, name = name, value = value, fields = fields })
		end,
		LogOnboardingFunnelStepEvent = function(_, player, step, name)
			table.insert(M.analytics, { kind = "funnel", player = player, step = step, name = name })
		end,
	},
	-- BadgeService taklidi: AwardBadge çağrılarını M.badgesAwarded'a yazar ({ userId, badgeId })
	BadgeService = {
		AwardBadge = function(_, userId, badgeId)
			table.insert(M.badgesAwarded, { userId = userId, badgeId = badgeId })
			return true
		end,
	},
	-- MessagingService taklidi: PublishAsync yayınlananları M.published'a yazar, SubscribeAsync dinleyiciyi M.subscribers[konu]'ya koyar (test dinleyiciyi elle çağırabilir)
	MessagingService = {
		PublishAsync = function(_, topic, data)
			table.insert(M.published, { topic = topic, data = data })
		end,
		SubscribeAsync = function(_, topic, handler)
			M.subscribers[topic] = handler
			return { Disconnect = function() end }
		end,
	},
	HttpService = {
		JSONEncode = function(_, v)
			return encode(v)
		end,
		GenerateGUID = function()
			return "mock-server-guid"
		end,
	},
	ReplicatedStorage = setmetatable({}, {
		__index = function(_, k)
			if k == "WaitForChild" then
				return function(self)
					return self
				end
			end
		end,
	}),
}
-- Workspace: diğer her şeyde boş işlev döndüren genel taklit, ama öznitelikler GERÇEKTEN saklanır (ServerEvents'in 'PowerHourActive' özniteliği gibi sunucu çapı durum testleri için)
do
	local attrs = {}
	local attrSignals = {}
	services.Workspace = setmetatable({}, {
		__index = function(_, key)
			if key == "SetAttribute" then
				return function(_, name, value)
					local old = attrs[name]
					attrs[name] = value
					if old ~= value then
						for _, listener in attrSignals[name] or {} do
							listener()
						end
					end
				end
			elseif key == "GetAttribute" then
				return function(_, name)
					return attrs[name]
				end
			elseif key == "GetAttributeChangedSignal" then
				return function(_, name)
					return {
						Connect = function(_, listener)
							attrSignals[name] = attrSignals[name] or {}
							table.insert(attrSignals[name], listener)
							return { Disconnect = function() end }
						end,
					}
				end
			end
			return function() end
		end,
	})
end
-- MemoryStore taklidi (sıralı haritalar; süre aşımı yok sayılır). M.memory[ad][anahtar] = { value, sortKey }
M.memory = {}
local function sortedMap(name)
	M.memory[name] = M.memory[name] or {}
	local store = M.memory[name]
	return {
		SetAsync = function(_, key, value)
			if M.memoryFailures and M.memoryFailures > 0 then
				M.memoryFailures -= 1
				error("mock memorystore failure")
			end
			store[key] = { value = value }
			return true
		end,
		GetAsync = function(_, key)
			return store[key] and store[key].value
		end,
		RemoveAsync = function(_, key)
			store[key] = nil
		end,
		UpdateAsync = function(_, key, fn)
			local updated = fn(store[key] and store[key].value)
			if updated ~= nil then
				store[key] = { value = updated }
			end
			return store[key] and store[key].value
		end,
		GetRangeAsync = function(_, _, count)
			local keys = {}
			for key in store do
				table.insert(keys, key)
			end
			table.sort(keys)
			local items = {}
			for index = 1, math.min(count, #keys) do
				table.insert(items, { key = keys[index], value = store[keys[index]].value })
			end
			return items
		end,
	}
end
services.MemoryStoreService = {
	GetSortedMap = function(_, name)
		return sortedMap(name)
	end,
}
-- Teleport taklidi: ayrılan sunucular ve ışınlamalar kaydedilir
M.reserved = {}
M.teleports = {}
services.TeleportService = {
	ReserveServer = function(_, placeId)
		local code = "code-" .. (#M.reserved + 1)
		table.insert(M.reserved, { placeId = placeId, code = code })
		return code
	end,
	TeleportAsync = function(_, placeId, players, options)
		if M.teleportFails then
			error("mock teleport failure")
		end
		table.insert(M.teleports, { placeId = placeId, players = players, code = options and rawget(options, "ReservedServerAccessCode"), data = options and rawget(options, "_teleportData") })
	end,
}

M.game = {
	PlaceId = 4242,
	JobId = "job-test",
	PrivateServerId = "",
	PrivateServerOwnerId = 0,
	GetService = function(_, name)
		return services[name] or setmetatable({}, {
			__index = function()
				return function() end
			end,
		})
	end,
	BindToClose = function() end,
}
M.workspace = {
	GetServerTimeNow = function()
		return os.time() + 0.0
	end,
}
return M
