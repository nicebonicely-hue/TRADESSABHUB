--[[
  SAB COMBINADO: TRADE ALIAS INLINE V4 + STRAWBERRY VISUAL V9
  - Lado "your": siempre muestra Strawberry Elephant.
  - Lado "other": solo muestra Strawberry Elephant si el participante del trade
    coincide con REAL_TARGETS (antes o despues de aplicar el alias).
]]

-- ============================================================================
-- PARTE 1: SAB TRADE ALIAS INLINE V4 (10 REAL_TARGETS)
-- ============================================================================
-- Indices locales por clase. Se lee el arbol una vez y se mantienen las listas con sus eventos.
-- Los nombres, textos, posiciones y demas propiedades se siguen leyendo en vivo.
local function indexTree(root, classify)
	local idx = {root = root}
	local lists, slots, dirty = {}, {}, {}
	local function add(obj)
		local key = classify(obj)
		if not key then return end
		if not lists[key] then lists[key], slots[key] = {}, {} end
		local list, pos = lists[key], slots[key]
		if pos[obj] then return end
		local i = #list + 1
		list[i], pos[obj] = obj, i
	end
	local function remove(obj)
		local key = classify(obj)
		local pos = key and slots[key]
		local i = pos and pos[obj]
		if i then
			local list = lists[key]
			list[i], pos[obj], dirty[key] = false, nil, true
			while list[#list] == false do list[#list] = nil end
		end
	end
	local empty = {}
	function idx:items(key)
		local list = lists[key]
		if not list then return empty end
		if dirty[key] then
			local pos, clean = slots[key], {}
			for _, obj in ipairs(list) do
				if obj then
					local i = #clean + 1
					clean[i], pos[obj] = obj, i
				end
			end
			dirty[key], lists[key], list = nil, clean, clean
		end
		return list
	end
	-- Una sola conexion por evento, incluso si la pantalla tiene su propio manejador.
	local added = root.DescendantAdded:Connect(function(obj)
		if not idx.root then return end
		add(obj)
		if idx.onAdd then idx.onAdd(obj) end
	end)
	local removed = root.DescendantRemoving:Connect(function(obj)
		if not idx.root then return end
		remove(obj)
		if idx.onRemove then idx.onRemove(obj) end
	end)
	function idx:close()
		added:Disconnect()
		removed:Disconnect()
		table.clear(lists)
		table.clear(slots)
		self.root, self.onAdd, self.onRemove = nil, nil, nil
	end
	for _, obj in ipairs(root:GetDescendants()) do add(obj) end
	return idx
end

local AliasModule = {}
do
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local HttpService = game:GetService("HttpService")
	local ContentProvider = game:GetService("ContentProvider")

	local localPlayer = Players.LocalPlayer
	local pg = localPlayer:WaitForChild("PlayerGui")
	local REAL_TARGETS = {
		{ username = "CabarcasPuggies", id = nil },
		{ username = "lauritaestelar67", id = nil },
		{ username = "CabarcasChicleteiras", id = nil },
		{ username = "CabarcasGatitos", id = nil },
		{ username = "CabarcasOrcas", id = nil },
		{ username = "CabarcasMateos", id = nil },
		{ username = "CabarcasKeys", id = nil },
		{ username = "Doxaim", id = nil },
		{ username = "qujiloom", id = nil },
		{ username = "zolpery", id = nil },
	}
	local PRIMARY_REAL_USERNAME = REAL_TARGETS[1].username
	local GUI_ID = "SAB_TradeAlias_InlineV4"
	local CONFIG_FILE = "SAB_AliasInline_V3_Config.json"
	-- Enlace LOCAL con el script del elefante: registra la identidad verificada
	-- ANTES de aplicar el alias visible. No cambia la contraparte del servidor.
	local SHARED_COUNTERPART_KEY = "SAB_RealTradeCounterpart_V1"
	local ENV = (type(getgenv) == "function" and getgenv()) or _G
	local function clearSharedCounterpart()
		local bridge = ENV[SHARED_COUNTERPART_KEY]
		if type(bridge) == "table" and bridge.owner == GUI_ID then
			ENV[SHARED_COUNTERPART_KEY] = nil
		end
	end
	clearSharedCounterpart()

	local cfg = {
		ToggleKey = "RightShift",
		Scale = 0.88,
		PosX = 18,
		PosY = 170,
	}

	local function clamp(v, lo, hi)
		return math.max(lo, math.min(hi, v))
	end

	local function validKeyName(name)
		if type(name) ~= "string" then return false end
		local code = Enum.KeyCode[name]
		return code ~= nil and code ~= Enum.KeyCode.Unknown
			and code ~= Enum.KeyCode.Escape
			and code ~= Enum.KeyCode.Return
			and code ~= Enum.KeyCode.KeypadEnter
	end

	local function readConfig()
		if type(readfile) ~= "function" then return end
		local ok, data = pcall(function()
			return HttpService:JSONDecode(readfile(CONFIG_FILE))
		end)
		if not ok or type(data) ~= "table" then return end
		if validKeyName(data.ToggleKey) then cfg.ToggleKey = data.ToggleKey end
		if type(data.Scale) == "number" then cfg.Scale = clamp(data.Scale, 0.65, 1.25) end
		if type(data.PosX) == "number" then cfg.PosX = clamp(math.floor(data.PosX), 0, 10000) end
		if type(data.PosY) == "number" then cfg.PosY = clamp(math.floor(data.PosY), 0, 10000) end
	end
	readConfig()

	local function saveConfig()
		if type(writefile) ~= "function" then return false, "Tu executor no permite writefile" end
		local ok, err = pcall(function()
			writefile(CONFIG_FILE, HttpService:JSONEncode(cfg))
		end)
		return ok, ok and "Guardado" or tostring(err)
	end

	-- Cerrar instancias anteriores; cada version restaura lo que modifico.
	for _, name in ipairs({
		"SAB_AliasVisual_Identificado", "SAB_TradeAlias_InlineV2", "SAB_TradeAlias_InlineV3", GUI_ID,
	}) do
		local old = pg:FindFirstChild(name)
		if old then pcall(function() old:Destroy() end) end
	end

	local alive = true
	local aliasName = nil
	local aliasImage = nil
	local aliasCache = {} -- Cache instantanea por username en minusculas -> { name, id, image }
	local savedTrade = nil
	local tradeHooks = {}
	local savedChat = {}
	local chatHooks = {}
	local watchedTradeRoot = nil
	local loading = false
	local loadToken = 0
	local waitingKey = false
	local globalConnections = {}

	local function connectGlobal(signal, fn)
		local conn = signal:Connect(fn)
		table.insert(globalConnections, conn)
		return conn
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_ID
	gui.IgnoreGuiInset = false
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 201
	gui.Parent = pg

	local function corner(parent, px)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, px)
		c.Parent = parent
		return c
	end

	local function label(parent, name, txt, x, y, w, h, size, bold)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.Text = txt
		t.Position = UDim2.fromOffset(x, y)
		t.Size = UDim2.fromOffset(w, h)
		t.BackgroundTransparency = 1
		t.TextColor3 = Color3.fromRGB(242, 246, 250)
		t.TextSize = size
		t.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextYAlignment = Enum.TextYAlignment.Center
		t.Parent = parent
		return t
	end

	local function button(parent, name, txt, x, y, w, h, col)
		local b = Instance.new("TextButton")
		b.Name = name
		b.Text = txt
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, h)
		b.BackgroundColor3 = col or Color3.fromRGB(53, 65, 82)
		b.BorderSizePixel = 0
		b.AutoButtonColor = true
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Parent = parent
		corner(b, 5)
		return b
	end

	local frame = Instance.new("Frame")
	frame.Name = "Config"
	frame.Size = UDim2.fromOffset(318, 206)
	frame.Position = UDim2.fromOffset(cfg.PosX, cfg.PosY)
	frame.BackgroundColor3 = Color3.fromRGB(23, 29, 41)
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.Parent = gui
	corner(frame, 9)

	local scaler = Instance.new("UIScale")
	scaler.Scale = cfg.Scale
	scaler.Parent = frame

	local titlebar = Instance.new("Frame")
	titlebar.Name = "DragHandle"
	titlebar.Size = UDim2.new(1, 0, 0, 33)
	titlebar.BackgroundColor3 = Color3.fromRGB(37, 49, 65)
	titlebar.BorderSizePixel = 0
	titlebar.Active = true
	titlebar.Parent = frame
	corner(titlebar, 9)

	label(titlebar, "Title", "SAB  |  TRADE ALIAS", 11, 5, 248, 23, 14, true)
	local hideBtn = button(titlebar, "Hide", "–", 279, 4, 30, 25, Color3.fromRGB(88, 55, 61))
	local realLabel = label(frame, "RealIdentity", "Trade REAL: @" .. PRIMARY_REAL_USERNAME, 11, 38, 295, 18, 11, false)
	realLabel.TextColor3 = Color3.fromRGB(142, 220, 189)

	local input = Instance.new("TextBox")
	input.Name = "AliasUsername"
	input.Position = UDim2.fromOffset(11, 62)
	input.Size = UDim2.fromOffset(200, 32)
	input.BackgroundColor3 = Color3.fromRGB(42, 52, 68)
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.PlaceholderText = "Username del alias"
	input.PlaceholderColor3 = Color3.fromRGB(162, 179, 198)
	input.Text = ""
	input.TextColor3 = Color3.new(1, 1, 1)
	input.TextSize = 13
	input.Font = Enum.Font.Gotham
	input.Parent = frame
	corner(input, 5)

	local loadBtn = button(frame, "LoadAlias", "CARGAR", 219, 62, 88, 32, Color3.fromRGB(35, 124, 89))

	local status = label(frame, "Status", "Escribe un usuario y pulsa CARGAR.", 11, 100, 296, 30, 11, false)
	status.TextWrapped = true
	status.TextYAlignment = Enum.TextYAlignment.Top
	status.TextColor3 = Color3.fromRGB(194, 209, 226)

	label(frame, "ScaleCaption", "Tamaño", 11, 137, 55, 26, 11, false)
	local minus = button(frame, "ScaleMinus", "−", 69, 135, 27, 26)
	local scaleValue = label(frame, "ScaleValue", "88%", 100, 136, 45, 25, 11, true)
	local plus = button(frame, "ScalePlus", "+", 146, 135, 27, 26)
	local keyBtn = button(frame, "ToggleKey", "Tecla: " .. cfg.ToggleKey, 183, 135, 124, 26)
	keyBtn.TextSize = 11

	local hint = label(frame, "Hint", "Arrastra desde el título", 11, 173, 197, 20, 10, false)
	hint.TextColor3 = Color3.fromRGB(148, 164, 185)
	local saveBtn = button(frame, "SaveConfig", "GUARDAR", 220, 170, 87, 27, Color3.fromRGB(48, 87, 135))

	local function refreshScale()
		scaler.Scale = cfg.Scale
		scaleValue.Text = tostring(math.floor(cfg.Scale * 100 + 0.5)) .. "%"
	end
	refreshScale()

	local function setStatus(msg)
		if alive and status.Parent then status.Text = msg end
	end

	local function isTargetAllowed(target)
		if type(target) ~= "table" or type(target.username) ~= "string" then return false end
		local clean = (target.username:match("^%s*(.-)%s*$") or ""):lower()
		return clean ~= "" and clean ~= "---"
	end

	local function findRealPlayerMatch()
		for _, plr in ipairs(Players:GetPlayers()) do
			for _, target in ipairs(REAL_TARGETS) do
				if isTargetAllowed(target) and plr.Name:lower() == target.username:lower() then
					if target.id == nil or plr.UserId == target.id then
						return plr, target
					end
				end
			end
		end
		return nil, nil
	end

	local function isAnyRealPlayerIdMismatch()
		local hasId = false
		for _, target in ipairs(REAL_TARGETS) do
			if target.id ~= nil then hasId = true; break end
		end
		if not hasId then return false end
		for _, plr in ipairs(Players:GetPlayers()) do
			for _, target in ipairs(REAL_TARGETS) do
				if isTargetAllowed(target) and plr.Name:lower() == target.username:lower() and target.id ~= nil and plr.UserId ~= target.id then
					return true
				end
			end
		end
		return false
	end

	local function getMatchedRealTarget(usernameText)
		local txt = tostring(usernameText or "")
		local clean = txt:gsub("^@", ""):gsub("'s Offer$", ""):gsub("’s Offer$", "")
		clean = (clean:match("^%s*(.-)%s*$") or ""):lower()
		if clean == "" then return nil end

		for _, target in ipairs(REAL_TARGETS) do
			if isTargetAllowed(target) then
				local expectedTitle = "@" .. target.username .. "'s Offer"
				if txt == expectedTitle or clean == target.username:lower() then
					local localMatch = Players:FindFirstChild(target.username)
					if localMatch then
						if target.id == nil or localMatch.UserId == target.id then
							return target
						end
					else
						return target
					end
				end
			end
		end
		return nil
	end

	local function clearTradeHooks()
		for _, conn in ipairs(tradeHooks) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(tradeHooks)
	end

	local function restoreTrade()
		clearTradeHooks()
		clearSharedCounterpart()
		if not savedTrade then return end
		local ref = savedTrade
		savedTrade = nil
		if ref.username and ref.username.Parent and ref.username.Text == ref.fakeText then
			ref.username.Text = ref.realText
		end
		if ref.headshot and ref.headshot.Parent and ref.headshot.Image == ref.fakeImage then
			ref.headshot.Image = ref.realImage
		end
		local other = ref.username and ref.username.Parent
		local existingTag = other and other:FindFirstChild("SAB_RealParticipantDisclosure")
		if existingTag then existingTag:Destroy() end
	end

	-- Deteccion automatica del nombre de la contraparte al abrir un trade:
	-- escribe el nombre en el TextBox `input` sin tocar la logica de alias ni pulsar CARGAR.
	local autoFilledTradeRoot = nil
	local autoFillWatchedLabels = {}

	local function cleanDetectedUsername(raw)
		local txt = tostring(raw or ""):gsub("<.->", "")
		txt = txt:gsub("^@", ""):gsub("'s Offer$", ""):gsub("’s Offer$", "")
		txt = txt:match("^%s*(.-)%s*$") or ""
		if #txt >= 3 and #txt <= 20 and txt:match("^[%w_]+$") then
			return txt
		end
		return nil
	end

	local function checkAutoFillFromOther(other, tradeRoot)
		if not alive or not other or not tradeRoot then return end
		if autoFilledTradeRoot == tradeRoot then return end

		local usernameLabel = other:FindFirstChild("Username")
		if not (usernameLabel and usernameLabel:IsA("TextLabel")) then return end

		local detected = nil
		-- Si ya hay un savedTrade activo sobre este mismo label, usar su texto real capturado
		if savedTrade and savedTrade.username == usernameLabel and savedTrade.realText then
			detected = cleanDetectedUsername(savedTrade.realText)
		end
		if not detected then
			detected = cleanDetectedUsername(usernameLabel.Text)
		end

		if detected then
			autoFilledTradeRoot = tradeRoot
			if input and input.Parent then
				input.Text = detected
			end
		elseif not autoFillWatchedLabels[usernameLabel] then
			autoFillWatchedLabels[usernameLabel] = true
			local conn
			conn = usernameLabel:GetPropertyChangedSignal("Text"):Connect(function()
				if not alive or not usernameLabel.Parent then
					if conn then pcall(function() conn:Disconnect() end) end
					autoFillWatchedLabels[usernameLabel] = nil
					return
				end
				local lateDetected = cleanDetectedUsername(usernameLabel.Text)
				if lateDetected and autoFilledTradeRoot ~= tradeRoot then
					autoFilledTradeRoot = tradeRoot
					if input and input.Parent then
						input.Text = lateDetected
					end
					if conn then pcall(function() conn:Disconnect() end) end
					autoFillWatchedLabels[usernameLabel] = nil
				end
			end)
			table.insert(globalConnections, conn)
		end
	end

	local function tradeFields()
		local sg = pg:FindFirstChild("TradeLiveTrade")
		if not sg or not sg:IsA("ScreenGui") or not sg.Enabled then return nil end
		local root = sg:FindFirstChild("TradeLiveTrade")
		if not root or not root:IsA("GuiObject") or not root.Visible then return nil end
		local other = root:FindFirstChild("Other")
		if not other then return nil end
		local username = other:FindFirstChild("Username")
		local picture = other:FindFirstChild("PlayerImage")
		local headshot = picture and picture:FindFirstChild("Headshot")
		if not username or not username:IsA("TextLabel") then return nil end
		if not headshot or not headshot:IsA("ImageLabel") then return nil end
		return other, username, headshot, root
	end

	local function originalAvatarMatches(img, targetId)
		if type(img) ~= "string" then return false end
		if img == "" then return true end
		if targetId ~= nil then
			local idStr = tostring(targetId)
			return img:find("id=" .. idStr, 1, true) ~= nil
				or img:find("userId=" .. idStr, 1, true) ~= nil
				or img:find("/" .. idStr .. "/", 1, true) ~= nil
		end
		return true
	end

	local function targetUserMatches(usernameText)
		return getMatchedRealTarget(usernameText) ~= nil
	end

	local function isRealCounterpartVerified(username, headshot)
		if not username or not headshot then return false end
		local matchedTarget = getMatchedRealTarget(username.Text)
		if not matchedTarget then return false end
		local avatarOk = originalAvatarMatches(headshot.Image, matchedTarget.id)
		local localMatch = Players:FindFirstChild(matchedTarget.username)
		if localMatch then
			if matchedTarget.id ~= nil and localMatch.UserId ~= matchedTarget.id then return false end
			return avatarOk
		end
		return avatarOk or headshot.Image ~= ""
	end

	local tradeLock = false
	local function updateTrade()
		if not alive or tradeLock then return end
		local other, username, headshot, tradeRoot = tradeFields()
		if other and tradeRoot then
			checkAutoFillFromOther(other, tradeRoot)
		else
			autoFilledTradeRoot = nil
		end
		if not other or not aliasName or not aliasImage then
			restoreTrade()
			return
		end

		if savedTrade and (savedTrade.username ~= username or savedTrade.headshot ~= headshot) then
			restoreTrade()
		end

		local fakeText = "@" .. aliasName .. "'s Offer"
		local ours = savedTrade and savedTrade.username == username
			and username.Text == savedTrade.fakeText
			and headshot.Image == savedTrade.fakeImage
		local matchedTarget = getMatchedRealTarget(username.Text)
		local original = isRealCounterpartVerified(username, headshot)
		if not original and not ours then
			restoreTrade()
			return
		end

		local activeTarget = matchedTarget or (savedTrade and savedTrade.target)
		local expectedOriginalTitle = activeTarget and ("@" .. activeTarget.username .. "'s Offer") or nil

		-- Captura verificable de esta misma cabecera, aunque ahora tenga alias.
		-- Al apuntar a instancias concretas de la GUI, no se hereda a otros trades.
		local realPlayer = activeTarget and Players:FindFirstChild(activeTarget.username) or nil
		local idValid = realPlayer and (not activeTarget.id or realPlayer.UserId == activeTarget.id)
		if realPlayer and idValid
			and (original or (savedTrade and savedTrade.realText == expectedOriginalTitle)) then
			ENV[SHARED_COUNTERPART_KEY] = {
				owner = GUI_ID,
				userId = realPlayer.UserId,
				player = realPlayer,
				root = tradeRoot,
				other = other,
				username = username,
				headshot = headshot,
				verifiedOriginalTitle = expectedOriginalTitle,
				targetUsername = activeTarget.username,
			}
		else
			clearSharedCounterpart()
		end

		if not savedTrade then
			savedTrade = {
				target = activeTarget,
				username = username,
				headshot = headshot,
				realText = username.Text,
				realImage = headshot.Image,
				fakeText = fakeText,
				fakeImage = aliasImage,
			}
			-- Interceptar en 0ms cualquier intento del juego de volver a poner el nombre o avatar real
			table.insert(tradeHooks, username:GetPropertyChangedSignal("Text"):Connect(function()
				if alive and not tradeLock and savedTrade and aliasName then
					local targetTxt = "@" .. aliasName .. "'s Offer"
					if username.Text ~= targetTxt and targetUserMatches(username.Text) then
						tradeLock = true
						savedTrade.realText = username.Text
						savedTrade.fakeText = targetTxt
						username.Text = targetTxt
						tradeLock = false
					end
				end
			end))
			table.insert(tradeHooks, headshot:GetPropertyChangedSignal("Image"):Connect(function()
				if alive and not tradeLock and savedTrade and aliasImage then
					local targetId = savedTrade.target and savedTrade.target.id or nil
					if headshot.Image ~= aliasImage and originalAvatarMatches(headshot.Image, targetId) then
						tradeLock = true
						if headshot.Image ~= "" then
							savedTrade.realImage = headshot.Image
						end
						savedTrade.fakeImage = aliasImage
						headshot.Image = aliasImage
						tradeLock = false
					end
				end
			end))
		end

		tradeLock = true
		savedTrade.fakeText = fakeText
		savedTrade.fakeImage = aliasImage
		if username.Text ~= fakeText then username.Text = fakeText end
		if headshot.Image ~= aliasImage then headshot.Image = aliasImage end
		tradeLock = false
	end

	-- Consulta externa limpia para el modulo del elefante:
	-- Devuelve true si el participante actual del trade ("other") pertenece a REAL_TARGETS,
	-- tanto si se ve su username real como si ya se aplico el alias encima.
	function AliasModule.isOtherParticipantInRealTargets()
		if not alive then return false end
		if savedTrade and isTargetAllowed(savedTrade.target) then
			local other, username, headshot, tradeRoot = tradeFields()
			if other and username and headshot and savedTrade.username == username and savedTrade.headshot == headshot then
				local fakeText = aliasName and ("@" .. aliasName .. "'s Offer") or nil
				if getMatchedRealTarget(username.Text) ~= nil or (fakeText and username.Text == fakeText) then
					return true
				end
			end
		end
		local bridge = ENV[SHARED_COUNTERPART_KEY]
		if type(bridge) == "table" and bridge.owner == GUI_ID then
			local bridgePlr = bridge.player
			if bridgePlr and bridgePlr.Parent then
				for _, target in ipairs(REAL_TARGETS) do
					if isTargetAllowed(target) and bridgePlr.Name:lower() == target.username:lower()
						and (target.id == nil or bridgePlr.UserId == target.id) then
						return true
					end
				end
			end
		end
		local _, username, headshot = tradeFields()
		if username and headshot and isRealCounterpartVerified(username, headshot) then
			return true
		end
		return false
	end

	-- Lectura pasiva para el historial visual: quien es la contraparte real y que alias se esta mostrando.
	-- No modifica nada ni toca remotos.
	function AliasModule.getTradeSnapshot()
		if not alive then return nil end
		local other, username = tradeFields()
		if not other or not username then return nil end
		local real = nil
		if savedTrade and savedTrade.username == username and savedTrade.realText then
			real = cleanDetectedUsername(savedTrade.realText)
		end
		if not real then real = cleanDetectedUsername(username.Text) end
		local fakeText = aliasName and ("@" .. aliasName .. "'s Offer") or nil
		local aliasActive = fakeText ~= nil and savedTrade ~= nil and username.Text == fakeText
		return {
			realUser = real,
			alias = aliasActive and aliasName or nil,
			aliasImage = aliasActive and aliasImage or nil,
			isTarget = AliasModule.isOtherParticipantInRealTargets(),
		}
	end

	-- Alias configurado actualmente (nil si no hay)
	function AliasModule.currentAlias()
		if not alive or not aliasName then return nil end
		return aliasName, aliasImage
	end
	-- true si el username (real) pertenece a REAL_TARGETS
	function AliasModule.isRealTargetName(name)
		if not alive or type(name) ~= "string" then return false end
		return getMatchedRealTarget(name) ~= nil
	end
	-- Alias a mostrar para un username real; solo si es un usuario configurado y hay alias cargado
	function AliasModule.aliasForRealUser(name)
		if not alive or not aliasName or type(name) ~= "string" then return nil end
		if getMatchedRealTarget(name) then return aliasName end
		return nil
	end

	-- Las fotos del chat se alteran solo si pertenecen al UserId REAL
	-- y el trade visible se verifico en la cabecera principal.
	-- No modifica mensajes, autores, confirmaciones ni remotos.
	local chatIndex
	local function clearChatHooks()
		if chatIndex then chatIndex:close(); chatIndex = nil end
		for _, conn in ipairs(chatHooks) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(chatHooks)
		watchedTradeRoot = nil
	end

	local function restoreChat()
		clearChatHooks()
		for imageLabel, rec in pairs(savedChat) do
			if imageLabel and imageLabel.Parent then
				pcall(function()
					if imageLabel.Image == rec.applied then
						imageLabel.Image = rec.original
					end
				end)
			end
			savedChat[imageLabel] = nil
		end
	end

	local function activeChat()
		local sg = pg:FindFirstChild("TradeLiveTrade")
		if not sg or not sg:IsA("ScreenGui") or not sg.Enabled then return nil end
		local root = sg:FindFirstChild("TradeLiveTrade")
		if not root or not root:IsA("GuiObject") or not root.Visible then return nil end
		local chat = root:FindFirstChild("Chat")
		if chat then
			local staleDisclosure = chat:FindFirstChild("SAB_ChatRealParticipantDisclosure")
			if staleDisclosure then pcall(function() staleDisclosure:Destroy() end) end
		end
		return chat, root
	end

	local chatLock = false
	local function applyChatAvatar(obj)
		if chatLock or not alive or not aliasImage or not savedTrade then return end
		if not (obj and obj:IsA("ImageLabel") and obj.Name == "Headshot"
			and obj.Parent and obj.Parent.Name == "PlayerImage") then
			return
		end

		local targetId = savedTrade.target and savedTrade.target.id or nil
		local entry = savedChat[obj]
		if entry then
			if obj.Image == entry.original or obj.Image == entry.applied then
				if obj.Image ~= aliasImage then
					chatLock = true
					obj.Image = aliasImage
					chatLock = false
				end
				entry.applied = aliasImage
			elseif obj.Image ~= "" then
				-- La GUI pudo reciclar esta imagen para OTRO usuario.
				savedChat[obj] = nil
			end
		elseif obj.Image ~= "" and (
			(targetId ~= nil and originalAvatarMatches(obj.Image, targetId))
			or (savedTrade.realImage and savedTrade.realImage ~= "" and obj.Image == savedTrade.realImage)
		) then
			savedChat[obj] = { original = obj.Image, applied = aliasImage }
			chatLock = true
			obj.Image = aliasImage
			chatLock = false

			-- Reaccion en 0ms si el chat reasigna la textura del mensaje
			table.insert(chatHooks, obj:GetPropertyChangedSignal("Image"):Connect(function()
				if alive and not chatLock and aliasImage and savedTrade then
					applyChatAvatar(obj)
				end
			end))
		end
	end

	local function updateChat()
		if not alive or not aliasName or not aliasImage or not savedTrade then
			restoreChat()
			return
		end
		local chat, root = activeChat()
		if not chat or not savedTrade.username or not savedTrade.username.Parent then
			restoreChat()
			return
		end

		if isAnyRealPlayerIdMismatch() then
			restoreChat()
			return
		end

		if watchedTradeRoot ~= root or not chatIndex or chatIndex.root ~= chat then
			clearChatHooks()
			watchedTradeRoot = root
			chatIndex = indexTree(chat, function(obj)
				if obj:IsA("ImageLabel") then return "images" end
			end)
			-- Interceptar mensajes nuevos en el instante exacto en que se crean (0ms)
			table.insert(chatHooks, chat.DescendantAdded:Connect(function(desc)
				if not alive or not aliasImage or not savedTrade then return end
				if desc:IsA("ImageLabel") and desc.Name == "Headshot" then
					applyChatAvatar(desc)
					table.insert(chatHooks, desc:GetPropertyChangedSignal("Image"):Connect(function()
						if alive and not chatLock then applyChatAvatar(desc) end
					end))
				end
			end))
		end

		for _, obj in ipairs(chatIndex:items("images")) do
			if obj:IsA("ImageLabel") and obj.Name == "Headshot"
				and obj.Parent and obj.Parent.Name == "PlayerImage" then
				applyChatAvatar(obj)
			end
		end
	end

	-- Aplicacion directa sin restaurar al real entre medias (0 parpadeo)
	local function applyAliasData(name, imageUrl)
		aliasName = name
		aliasImage = imageUrl
		updateTrade()
		updateChat()
	end

	local function resolveUserIdFast(name)
		local lowerName = name:lower()
		if aliasCache[lowerName] then
			return aliasCache[lowerName].id
		end
		-- 1) Si el usuario esta en el servidor actual, obtener su UserId en 0ms sin llamada web
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Name:lower() == lowerName then
				return plr.UserId
			end
		end
		-- 2) Si no esta en este servidor, consultar API de Roblox
		local ok, id = pcall(function()
			return Players:GetUserIdFromNameAsync(name)
		end)
		return (ok and type(id) == "number") and id or nil
	end

	local function loadAlias()
		if not alive then return end
		local name = (input.Text or ""):match("^%s*(.-)%s*$") or ""
		name = name:gsub("^@", "")
		if #name < 3 or #name > 20 or not name:match("^[%w_]+$") then
			setStatus("Username inválido (3–20 letras, números o _).")
			return
		end

		local lowerName = name:lower()
		-- Si ya esta en cache, aplicar en 0 milisegundos sin mostrar "Buscando..."
		local cached = aliasCache[lowerName]
		if cached then
			loadToken = loadToken + 1
			loading = false
			loadBtn.Text = "CARGAR"
			applyAliasData(cached.name, cached.image)
			setStatus("Listo: @" .. cached.name .. ".")
			return
		end

		-- Si esta en el servidor actual, tambien se aplica en 0 milisegundos sin esperar red
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Name:lower() == lowerName then
				local directThumb = "rbxthumb://type=AvatarHeadShot&id=" .. plr.UserId .. "&w=150&h=150"
				aliasCache[lowerName] = { name = plr.Name, id = plr.UserId, image = directThumb }
				loadToken = loadToken + 1
				loading = false
				loadBtn.Text = "CARGAR"
				applyAliasData(plr.Name, directThumb)
				setStatus("Listo: @" .. plr.Name .. ".")
				task.spawn(function()
					pcall(function() ContentProvider:PreloadAsync({ directThumb }) end)
				end)
				return
			end
		end

		loadToken = loadToken + 1
		local myToken = loadToken
		loading = true
		setStatus("Buscando foto de perfil...")
		loadBtn.Text = "..."

		task.spawn(function()
			local id = resolveUserIdFast(name)
			if not alive or myToken ~= loadToken then return end
			if not id then
				setStatus("No se encontró ese username.")
			else
				-- Usar rbxthumb directo inmediatamente (evita esperar GetUserThumbnailAsync)
				local directThumb = "rbxthumb://type=AvatarHeadShot&id=" .. id .. "&w=150&h=150"
				aliasCache[lowerName] = { name = name, id = id, image = directThumb }
				applyAliasData(name, directThumb)
				setStatus("Listo: @" .. name .. ".")

				-- Precargar textura en segundo plano para garantizar 0 parpadeo
				task.spawn(function()
					pcall(function() ContentProvider:PreloadAsync({ directThumb }) end)
				end)
			end
			if myToken == loadToken then
				loading = false
				if alive then loadBtn.Text = "CARGAR" end
			end
		end)
	end

	loadBtn.MouseButton1Click:Connect(loadAlias)
	input.FocusLost:Connect(function(enterPressed)
		if enterPressed then loadAlias() end
	end)

	minus.MouseButton1Click:Connect(function()
		cfg.Scale = clamp(math.floor((cfg.Scale - 0.05) * 100 + 0.5) / 100, 0.65, 1.25)
		refreshScale()
		saveConfig()
	end)
	plus.MouseButton1Click:Connect(function()
		cfg.Scale = clamp(math.floor((cfg.Scale + 0.05) * 100 + 0.5) / 100, 0.65, 1.25)
		refreshScale()
		saveConfig()
	end)

	keyBtn.MouseButton1Click:Connect(function()
		waitingKey = true
		keyBtn.Text = "PULSA TECLA..."
		setStatus("Pulsa una tecla. ESC cancela; evita E y F del juego.")
	end)

	saveBtn.MouseButton1Click:Connect(function()
		local ok, result = saveConfig()
		setStatus(ok and ("Configuración guardada. Toggle: " .. cfg.ToggleKey) or result)
	end)

	hideBtn.MouseButton1Click:Connect(function()
		frame.Visible = false
	end)

	-- Arrastrar SOLO por la barra superior: no interfiere con escribir o botones.
	local dragging = false
	local dragStart = nil
	local initialPos = nil

	titlebar.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = inp.Position
			initialPos = frame.Position
		end
	end)
	connectGlobal(UserInputService.InputChanged, function(inp)
		if not alive or not dragging or not dragStart or not initialPos then return end
		if inp.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		local delta = inp.Position - dragStart
		local camera = workspace.CurrentCamera
		local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
		local w = 318 * cfg.Scale
		local h = 206 * cfg.Scale
		cfg.PosX = clamp(initialPos.X.Offset + delta.X, 0, math.max(0, viewport.X - w))
		cfg.PosY = clamp(initialPos.Y.Offset + delta.Y, 0, math.max(0, viewport.Y - h - 36))
		frame.Position = UDim2.fromOffset(cfg.PosX, cfg.PosY)
	end)
	connectGlobal(UserInputService.InputEnded, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 and dragging then
			dragging = false
			saveConfig()
		end
	end)

	connectGlobal(UserInputService.InputBegan, function(inp, processed)
		if not alive or inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if waitingKey then
			waitingKey = false
			if inp.KeyCode == Enum.KeyCode.Escape then
				setStatus("Cambio de tecla cancelado.")
			elseif validKeyName(inp.KeyCode.Name) then
				cfg.ToggleKey = inp.KeyCode.Name
				local ok = saveConfig()
				setStatus(ok and ("Tecla guardada: " .. cfg.ToggleKey) or ("Tecla asignada: " .. cfg.ToggleKey .. " (sin archivo)"))
			else
				setStatus("Tecla no válida; usa otra.")
			end
			keyBtn.Text = "Tecla: " .. cfg.ToggleKey
			return
		end
		if processed or UserInputService:GetFocusedTextBox() then return end
		if inp.KeyCode.Name == cfg.ToggleKey then
			frame.Visible = not frame.Visible
		end
	end)

	-- Vigila apertura del trade desde ChildAdded/DescendantAdded y en cada frame (0ms)
	connectGlobal(pg.DescendantAdded, function(desc)
		if not alive then return end
		if desc.Name == "TradeLiveTrade" or desc.Name == "Other" or desc.Name == "Username" or desc.Name == "Headshot" then
			updateTrade()
			updateChat()
		end
	end)

	connectGlobal(RunService.RenderStepped, function()
		if not alive or not gui.Parent then return end
		updateTrade()
		updateChat()
	end)

	gui.Destroying:Connect(function()
		alive = false
		restoreChat()
		restoreTrade()
		for _, conn in ipairs(globalConnections) do
			pcall(function() conn:Disconnect() end)
		end
		table.clear(globalConnections)
	end)

	print("[SAB TRADE ALIAS V4] Listo. Cabecera y avatares VERIFICADOS en chat; panel compacto, movible, escala +/-, tecla " .. cfg.ToggleKey .. ".")
end

-- ============================================================================
-- PARTE 1B: SAB TRADE COUNTER (contador "x/max" de la otra persona; independiente del alias)
-- Solo actua cuando la otra persona pertenece a REAL_TARGETS (misma consulta que usa el alias).
-- ============================================================================
do
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local UserInputService = game:GetService("UserInputService")
	local HttpService = game:GetService("HttpService")

	local localPlayer = Players.LocalPlayer
	local pg = localPlayer:WaitForChild("PlayerGui")
	local GUI_ID = "SAB_TradeCounter_Mini"
	local CONFIG_FILE = "SAB_TradeCounter_Config.json"
	local TOGGLE_KEY = Enum.KeyCode.RightControl
	local RED, WHITE = Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 255, 255)

	local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

	local cfg = {Value = nil, PosX = 18, PosY = 392}

	local function parseValue(txt)
		local s = tostring(txt or ""):gsub("%s+", "")
		local a, b = s:match("^(%d+)/(%d+)$")
		if a then return tonumber(a), tonumber(b) end
		return nil
	end

	-- Lee "a/b" de cualquier texto del contador (con etiquetas, espacios, etc.)
	local function readSlots(t)
		local s = tostring(t or ""):gsub("<.->", "")
		local a, b = s:match("(%d+)%s*/%s*(%d+)")
		if a then return a .. "/" .. b end
		return nil
	end

	local function readConfig()
		if type(readfile) ~= "function" then return end
		local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CONFIG_FILE)) end)
		if not ok or type(data) ~= "table" then return end
		if type(data.Value) == "string" and parseValue(data.Value) then cfg.Value = data.Value end
		if type(data.PosX) == "number" then cfg.PosX = clamp(math.floor(data.PosX), 0, 10000) end
		if type(data.PosY) == "number" then cfg.PosY = clamp(math.floor(data.PosY), 0, 10000) end
	end
	readConfig()

	local function saveConfig()
		if type(writefile) ~= "function" then return false end
		return (pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(cfg)) end))
	end

	local old = pg:FindFirstChild(GUI_ID)
	if old then pcall(function() old:Destroy() end) end

	local alive = true
	local conns = {}
	local function connect(signal, fn)
		local c = signal:Connect(fn)
		conns[#conns + 1] = c
		return c
	end

	-- ---------------- GUI ----------------
	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_ID
	gui.IgnoreGuiInset = false
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 202
	gui.Parent = pg

	local function corner(parent, px)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, px)
		c.Parent = parent
	end
	local function label(parent, name, txt, x, y, w, h, size, bold)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.Text = txt
		t.Position = UDim2.fromOffset(x, y)
		t.Size = UDim2.fromOffset(w, h)
		t.BackgroundTransparency = 1
		t.TextColor3 = Color3.fromRGB(242, 246, 250)
		t.TextSize = size
		t.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextYAlignment = Enum.TextYAlignment.Center
		t.Parent = parent
		return t
	end
	local function button(parent, name, txt, x, y, w, h, col)
		local b = Instance.new("TextButton")
		b.Name = name
		b.Text = txt
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, h)
		b.BackgroundColor3 = col or Color3.fromRGB(53, 65, 82)
		b.BorderSizePixel = 0
		b.AutoButtonColor = true
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Parent = parent
		corner(b, 5)
		return b
	end

	local FULL_H, MINI_H = 152, 30
	local frame = Instance.new("Frame")
	frame.Name = "Counter"
	frame.Size = UDim2.fromOffset(262, FULL_H)
	frame.Position = UDim2.fromOffset(cfg.PosX, cfg.PosY)
	frame.BackgroundColor3 = Color3.fromRGB(23, 29, 41)
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.ClipsDescendants = true
	frame.Parent = gui
	corner(frame, 9)

	local titlebar = Instance.new("Frame")
	titlebar.Name = "DragHandle"
	titlebar.Size = UDim2.new(1, 0, 0, 30)
	titlebar.BackgroundColor3 = Color3.fromRGB(37, 49, 65)
	titlebar.BorderSizePixel = 0
	titlebar.Active = true
	titlebar.Parent = frame
	corner(titlebar, 9)
	label(titlebar, "Title", "SAB  |  CONTADOR", 11, 3, 190, 24, 13, true)
	local hideBtn = button(titlebar, "Hide", "–", 228, 3, 26, 24, Color3.fromRGB(88, 55, 61))

	local origLabel = label(frame, "Original", "Original: (abre un trade)", 11, 36, 240, 18, 11, false)
	origLabel.TextColor3 = Color3.fromRGB(142, 220, 189)

	local input = Instance.new("TextBox")
	input.Name = "CounterValue"
	input.Position = UDim2.fromOffset(11, 58)
	input.Size = UDim2.fromOffset(150, 30)
	input.BackgroundColor3 = Color3.fromRGB(42, 52, 68)
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.PlaceholderText = "Contador (ej: 7/28)"
	input.PlaceholderColor3 = Color3.fromRGB(162, 179, 198)
	input.Text = cfg.Value or ""
	input.TextColor3 = Color3.new(1, 1, 1)
	input.TextSize = 13
	input.Font = Enum.Font.Gotham
	input.Parent = frame
	corner(input, 5)

	local saveBtn = button(frame, "Save", "GUARDAR", 169, 58, 82, 30, Color3.fromRGB(35, 124, 89))
	local status = label(frame, "Status", "Solo cambia el contador con usuarios de la lista.", 11, 92, 240, 28, 10, false)
	status.TextWrapped = true
	status.TextYAlignment = Enum.TextYAlignment.Top
	status.TextColor3 = Color3.fromRGB(194, 209, 226)
	local resetBtn = button(frame, "Reset", "ORIGINAL", 11, 122, 90, 24, Color3.fromRGB(88, 55, 61))
	local hint = label(frame, "Hint", "Tecla: RightControl", 110, 122, 140, 24, 10, false)
	hint.TextColor3 = Color3.fromRGB(148, 164, 185)

	local function setStatus(msg)
		if alive and status.Parent then status.Text = msg end
	end

	-- ---------------- Logica del contador (Other.BaseSlots) ----------------
	local lbl, st = nil, nil
	local labelConns = {}
	local pendingFill = false

	local function findSlots()
		local sg = pg:FindFirstChild("TradeLiveTrade")
		if not sg or not sg:IsA("ScreenGui") or not sg.Enabled then return nil end
		local root = sg:FindFirstChild("TradeLiveTrade")
		if not root or not root:IsA("GuiObject") or not root.Visible then return nil end
		local other = root:FindFirstChild("Other")
		local l = other and other:FindFirstChild("BaseSlots")
		if l and l:IsA("TextLabel") then return l end
		return nil
	end

	local function applyCustom()
		if not (lbl and st and lbl.Parent and cfg.Value) then return end
		local a, b = parseValue(cfg.Value)
		if not a then return end
		st.mine = cfg.Value
		st.mineColor = (a > b) and RED or WHITE
		st.applied = true
		if lbl.Text ~= st.mine then lbl.Text = st.mine end
		if lbl.TextColor3 ~= st.mineColor then lbl.TextColor3 = st.mineColor end
	end

	local function restoreLabel()
		if not (lbl and st and st.applied) then return end
		st.applied = false
		st.mine, st.mineColor = nil, nil
		if not lbl.Parent then return end
		if st.game and lbl.Text ~= st.game then lbl.Text = st.game end
		if st.gameColor and lbl.TextColor3 ~= st.gameColor then lbl.TextColor3 = st.gameColor end
	end

	local function dropLabel()
		restoreLabel()
		for _, c in ipairs(labelConns) do pcall(function() c:Disconnect() end) end
		labelConns = {}
		lbl, st = nil, nil
	end

	local evaluate
	local function hookLabel(l)
		lbl = l
		st = {game = l.Text, gameColor = l.TextColor3, applied = false}
		pendingFill = true
		labelConns[#labelConns + 1] = l:GetPropertyChangedSignal("Text"):Connect(function()
			if not alive or lbl ~= l or not st then return end
			if l.Text == st.mine then return end -- eco de nuestra propia escritura
			st.game = l.Text
			evaluate()
		end)
		labelConns[#labelConns + 1] = l:GetPropertyChangedSignal("TextColor3"):Connect(function()
			if not alive or lbl ~= l or not st then return end
			if st.mineColor and l.TextColor3 == st.mineColor then return end
			st.gameColor = l.TextColor3
			if st.applied then applyCustom() end
		end)
	end

	evaluate = function()
		if not alive then return end
		local l = findSlots()
		if l ~= lbl then
			dropLabel()
			if l then hookLabel(l) end
		end
		if not lbl then
			origLabel.Text = "Original: (abre un trade)"
			return
		end
		local isTarget = AliasModule.isOtherParticipantInRealTargets()
		if cfg.Value and isTarget then applyCustom() else restoreLabel() end
		local orig = st.game or lbl.Text
		origLabel.Text = "Original: " .. orig .. (isTarget and "" or "  (usuario fuera de la lista)")
		-- Si cambia la otra persona sin que la ventana se haya cerrado, el campo se vuelve a rellenar (cualquier jugador)
		local snap = AliasModule.getTradeSnapshot()
		local who = snap and snap.realUser and snap.realUser:lower() or nil
		if who then
			if st.user and st.user ~= who then pendingFill = true; st.filled = nil end
			st.user = who
		end
		-- RELLENADO del campo: con cualquier jugador. Para usuarios de la lista sigue igual (valor guardado o el original);
		-- para el resto se escribe el contador original detectado. La APLICACION del contador no cambia (ver arriba).
		local origNorm = readSlots(orig)
		if pendingFill and origNorm and not input:IsFocused() then
			local fillText = (isTarget and cfg.Value) or origNorm
			input.Text = fillText
			st.filled = fillText
			pendingFill = false
		elseif st.filled and origNorm and input.Text == st.filled and not input:IsFocused() then
			-- mientras no toques el campo, sigue al contador real (llega con retraso o cambia durante el trade) y a la
			-- deteccion del usuario de la lista; en cuanto lo editas ya no se sobrescribe
			local want = (isTarget and cfg.Value) or origNorm
			if want ~= st.filled then
				input.Text = want
				st.filled = want
			end
		end
	end

	local function onSave()
		local s = input.Text:gsub("%s+", "")
		if s == "" then
			cfg.Value = nil
			saveConfig()
			evaluate()
			setStatus("Sin valor guardado: se muestra el original.")
			return
		end
		local a, b = s:match("^(%d+)/(%d+)$")
		if not a then
			local only = s:match("^(%d+)$")
			local origN = st and st.game and readSlots(st.game)
			local origMax = origN and origN:match("/(%d+)$")
			if only and origMax then a, b = only, origMax end
		end
		if not a then
			setStatus("Formato: 7/28 (o solo 7 para mantener el maximo).")
			return
		end
		a, b = tonumber(a), tonumber(b)
		if a > 99999 or b < 1 or b > 99999 then
			setStatus("Valores fuera de rango (max 99999).")
			return
		end
		cfg.Value = string.format("%d/%d", a, b)
		input.Text = cfg.Value
		local ok = saveConfig()
		evaluate()
		setStatus("Guardado: " .. cfg.Value .. (ok and "" or " (sin archivo)") .. ". Solo usuarios de la lista.")
	end

	connect(saveBtn.MouseButton1Click, onSave)
	connect(input.FocusLost, function(enter)
		if enter then onSave() end
	end)
	connect(resetBtn.MouseButton1Click, function()
		cfg.Value = nil
		saveConfig()
		evaluate()
		input.Text = (st and st.game and readSlots(st.game)) or ""
		setStatus("Original restaurado.")
	end)

	local collapsed = false
	connect(hideBtn.MouseButton1Click, function()
		collapsed = not collapsed
		frame.Size = UDim2.fromOffset(262, collapsed and MINI_H or FULL_H)
		hideBtn.Text = collapsed and "+" or "–"
	end)

	-- Arrastrar desde el titulo
	local dragging, dragStart, startPos = false, nil, nil
	connect(titlebar.InputBegan, function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging, dragStart, startPos = true, inp.Position, frame.Position
		end
	end)
	connect(UserInputService.InputChanged, function(inp)
		if not alive or not dragging or inp.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		local d = inp.Position - dragStart
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
		cfg.PosX = clamp(startPos.X.Offset + d.X, 0, math.max(0, vp.X - 262))
		cfg.PosY = clamp(startPos.Y.Offset + d.Y, 0, math.max(0, vp.Y - 70))
		frame.Position = UDim2.fromOffset(cfg.PosX, cfg.PosY)
	end)
	connect(UserInputService.InputEnded, function(inp)
		if dragging and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
			saveConfig()
		end
	end)
	connect(UserInputService.InputBegan, function(inp, processed)
		if not alive or processed or inp.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if UserInputService:GetFocusedTextBox() then return end
		if inp.KeyCode == TOGGLE_KEY then frame.Visible = not frame.Visible end
	end)

	-- Reaccion inmediata cuando aparece la interfaz de trade y revision ligera cada 0.1 s
	connect(pg.DescendantAdded, function(desc)
		if not alive then return end
		local n = desc.Name
		if n == "BaseSlots" or n == "TradeLiveTrade" or n == "Other" then evaluate() end
	end)
	local acc = 0
	connect(RunService.RenderStepped, function(dt)
		if not alive or not gui.Parent then return end
		acc += dt
		if acc >= 0.1 then
			acc = 0
			evaluate()
		end
	end)

	gui.Destroying:Connect(function()
		alive = false
		dropLabel()
		for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
		table.clear(conns)
	end)

	evaluate()
	print("[SAB TRADE COUNTER] Listo. Contador Other.BaseSlots solo para usuarios de la lista; tecla RightControl.")
end

-- ============================================================================
-- PARTE 2: SAB STRAWBERRY VISUAL V9 (VINCULADA A REAL_TARGETS + ALIAS EN "other")
-- ============================================================================
do
	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")
	local RunService = game:GetService("RunService")
	local CollectionService = game:GetService("CollectionService")
	local ProximityPromptService = game:GetService("ProximityPromptService")
	local UserInputService = game:GetService("UserInputService")
	local HttpService = game:GetService("HttpService")

	local LP = Players.LocalPlayer
	local PG = LP:WaitForChild("PlayerGui")
	local FROM, TO = "Noobini Pizzanini", "Strawberry Elephant"
	local INCOME = "$750M/s"
	local PREFIX = "SAB_Strawberry_v9"
	local SELL_VISUAL = "Sell: $500B"
	local GRAB_VISUAL_NAME = "Strawberry Elephant"
	local BASE_GRAB_TRANSPARENCY = 0.5
	local KEYS_FILE = "SAB_Strawberry_V9_Teclas.json"
	local UI_SCALE_FILE = "SAB_Strawberry_V9_Escala_GUI.json"
	local GOLD = Color3.fromRGB(255, 220, 55)
	local WHITE = Color3.new(1, 1, 1)
	-- Seleccion de brainrot: por defecto sigue siendo Strawberry Elephant (valores originales intactos).
	local DEFAULT_KEY = "Strawberry Elephant"
	local SELECTION_FILE = "SAB_Strawberry_V9_Brainrot.json"
	local RARITY_TEXT, RARITY_COLOR = "OG", GOLD
	local PRICE_TEXT = "$750B"
	local HISTORY_FILE = "SAB_Strawberry_V9_HistorialVisual.json"
	local HISTORY_MAX = 200

	local ENV = (type(getgenv) == "function" and getgenv()) or _G
	for _, k in ipairs({
		"SAB_Strawberry_v9_Cleanup", "SAB_Strawberry_v8_Cleanup", "SAB_Strawberry_v7_Cleanup",
		"SAB_Strawberry_v6_Cleanup", "SAB_Strawberry_v5_Cleanup", "SAB_Strawberry_v4_Cleanup",
		"SAB_Strawberry_v3_Cleanup", "SAB_Strawberry_v2_Cleanup", "SAB_LocalStrawberry_Cleanup"
	}) do
		if type(ENV[k]) == "function" then pcall(ENV[k]) end
	end

	do
		local previous = PG:FindFirstChild(PREFIX .. "_UI")
		if previous then previous:Destroy() end
		local previousClones = workspace:FindFirstChild(PREFIX .. "_Clones")
		if previousClones then previousClones:Destroy() end
	end

	local S = {
		alive = true,
		overheadGap = -2,
		autoGrab = true,
		autoTrade = true,
		angle = 315,
		cachedCount = "1,272",
		cachedCountWhen = "23-Nov-2026 18:59",
		selectedKey = "Strawberry Elephant",
		-- Existencias de respaldo (se reemplazan solas por el dato real del Index cuando el juego lo carga)
		counts = {
			["Strawberry Elephant"] = "1,272",
			["Meowl"] = "2,198", ["John Pork"] = "594",
			["Headless Horseman"] = "53", ["Skibidi Toilet"] = "2,577",
		},
		traitsByKey = {},
		status = "Cargando modelos...",
		postTradeUntil = 0,
		wasTargetTradeOpen = false,
		lastPostTradeCapture = -math.huge,
		lastSweepClock = -math.huge,
		sweeping = false,
		queued = false,
		promptSetting = false,
		editingPopup = false,
		inputMode = "toggle",
		toggleKey = "F8",
		uiScaleValue = 0.78,
		capture = nil,
		cashStartT = 0,
		source = nil,
		idleAnimation = nil,
		held = nil,
		hoverCard = nil,
		sellModule = nil,
		connections = {},
		bases = {},
		tradeCards = {},
		persistentTradeLabels = {},
		worldLabels = {},
		hiddenDuplicateLabels = {},
		raisedOverheads = {},
		overheadGuiHooks = {},
		sellPrompts = {},
		grabPrompts = {},
		hoverLabels = {},
		popupHooks = {},
		tradeRoots = {},
		tradeWatches = {},
		keyBindings = {},
		actions = {},
		actionNames = {},
		cashDisplays = {},
		prehiddenRelocations = {},
		pendingRelocations = {autoEnabled = true, autoNextScan = 0},
		ui = {},
		miniLog = {},
	}

	local folder = Instance.new("Folder")
	folder.Name = PREFIX .. "_Clones"
	folder.Parent = workspace

	local U = {}
	function U.output(t)
		S.status = tostring(t)
		print("[SAB V9] " .. S.status)
	end
	function U.lower(s) return tostring(s or ""):lower() end
	function U.contains(s, pattern) return U.lower(s):find(U.lower(pattern), 1, true) ~= nil end
	function U.same(s, match) return U.lower(s):gsub("^%s+", ""):gsub("%s+$", "") == U.lower(match) end
	function U.safe(f, default)
		local ok, val = pcall(f)
		return ok and val or default
	end
	function U.path(o) return U.safe(function() return o:GetFullName() end, "(destruido)") end
	function U.root(m)
		if not m then return nil end
		return m:FindFirstChild("RootPart", true) or m.PrimaryPart
			or m:FindFirstChildWhichIsA("BasePart", true)
	end
	function U.pose(m)
		if not m then return nil end
		local ok, cf = pcall(function() return m:GetPivot() end)
		if ok and cf then return cf end
		local r = U.root(m)
		if r and r:IsA("BasePart") then return r.CFrame end
		return nil
	end
	function U.track(conn)
		S.connections[#S.connections + 1] = conn
		return conn
	end

	do
		local mod = RS:FindFirstChild("Controllers")
		mod = mod and mod:FindFirstChild("FastOverheadController")
		if mod then
			local ok, ctl = pcall(require, mod)
			if ok and type(ctl) == "table" and type(ctl.setStudsOffsetY) == "function" then
				S.sellModule = ctl
			end
		end

		-- Catalogo de brainrots (mismos datos que usa el spawner: Datas.Animals / Rarities)
		local function safeReq(path)
			local cur = RS
			for seg in string.gmatch(path, "[^%.]+") do
				cur = cur and cur:FindFirstChild(seg)
			end
			if not cur then return nil end
			local ok, m = pcall(require, cur)
			return ok and m or nil
		end
		local AnimalsData = safeReq("Datas.Animals") or {}
		local RaritiesData = safeReq("Datas.Rarities") or {}
		local GameData = safeReq("Datas.Game")
		local NumberUtils = safeReq("Utils.NumberUtils")
		local EggScale = safeReq("Shared.EggScale")
		local okA, BrainrotAssets = pcall(function()
			return require(RS:WaitForChild("Shared"):WaitForChild("BrainrotAssets"))
		end)
		if not okA then BrainrotAssets = nil end
		S.eggScale = EggScale
		local TraitsData = safeReq("Datas.Traits") or {}
		S.traitsData = TraitsData
		S.SA = safeReq("Shared.Animals")
		S.animalsData = AnimalsData
		S.TroveMod = safeReq("Packages.Trove")
		S.AOC = safeReq("Controllers.AnimalOverheadController")
		S.FOC = safeReq("Controllers.FastOverheadController")
		S.Gradients = safeReq("Packages.Gradients")
		S.raritiesData = RaritiesData
		S.ownGuis = setmetatable({}, {__mode = "k"})
		S.sourceCache = {}
		S.traitIcons = setmetatable({}, {__mode = "k"})
		S.overheadK = setmetatable({}, {__mode = "k"})
		S.traitWarned = {}
		S.overheadAuto = true
		S.overheadGapBase = -2

		local SUF = {"", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"}
		local function fmtNum(n)
			if NumberUtils then
				local ok, s = pcall(function() return NumberUtils:ToString(n) end)
				if ok and type(s) == "string" then return (s:gsub("^%$", "")) end
			end
			local i = 1
			while n >= 1000 and i < #SUF do n = n / 1000; i += 1 end
			local s = string.format("%.2f", n):gsub("%.?0+$", "")
			return s .. SUF[i]
		end
		local function baseGen(d)
			local mod = GameData and GameData.Game and GameData.Game.AnimalGanerationModifier or 0.1
			return d.Generation or (d.Price or 0) * mod
		end
		local function rarityWeight(r) local d = RaritiesData[r]; return d and d.Weight or 1 end

		S.catalog = {}
		for key, d in pairs(AnimalsData) do
			if type(key) == "string" and key ~= FROM and type(d) == "table" and not d.LuckyBlock and not d.Egg then
				S.catalog[#S.catalog + 1] = {
					key = key, display = d.DisplayName or key, rarity = d.Rarity or "Common",
					gen = baseGen(d), price = d.Price or 0, weight = rarityWeight(d.Rarity),
				}
			end
		end
		table.sort(S.catalog, function(a, b)
			if a.weight ~= b.weight then return a.weight > b.weight end
			if a.gen ~= b.gen then return a.gen > b.gen end
			return a.display < b.display
		end)
		S.catalogByKey = {}
		for _, e in ipairs(S.catalog) do S.catalogByKey[e.key] = e end

		-- Traits disponibles (mismos datos que usa el spawner)
		S.traitList = {}
		for key, d in pairs(TraitsData) do
			if type(key) == "string" and type(d) == "table" then
				S.traitList[#S.traitList + 1] = {
					key = key, display = d.Display or key,
					color = typeof(d.Color) == "Color3" and d.Color or WHITE,
					modifier = d.MultiplierModifier or 0,
				}
			end
		end
		table.sort(S.traitList, function(a, b)
			if a.modifier ~= b.modifier then return a.modifier > b.modifier end
			return a.display < b.display
		end)

		function S.currentTraits()
			local t = S.traitsByKey[S.selectedKey]
			return type(t) == "table" and t or {}
		end

		-- Misma formula que Shared.Animals.GetGeneration (sin mutacion ni multiplicador del jugador)
		function S.genWithTraits(base, list)
			if not list or #list == 0 then return base end
			local mod, sleepy = 1, false
			for _, t in ipairs(list) do
				local td = TraitsData[t]
				if td then
					if t ~= "Sleepy" then mod += td.MultiplierModifier or 0 else sleepy = true end
				end
			end
			local v = base * mod
			if sleepy then v *= 0.5 end
			return math.round(v)
		end

		S.fmtNum = fmtNum
		S.offlineSec = 0

		-- Canal de datos del jugador (igual que visualajeno) para saber si tiene VIP: solo lectura, siempre en pcall
		function S.playerChannel()
			if S._chan then return S._chan end
			local ok, res = pcall(function()
				local ctlFolder = RS:FindFirstChild("Controllers")
				local dc = ctlFolder and ctlFolder:FindFirstChild("DataController")
				local ctl = dc and require(dc)
				local dbg = debug and debug.getupvalues or getupvalues
				if not (type(ctl) == "table" and type(ctl.Load) == "function" and dbg) then return nil end
				local pk = RS:FindFirstChild("Packages")
				local sy = pk and pk:FindFirstChild("Synchronizer")
				local okS, Sync = false, nil
				if sy then okS, Sync = pcall(require, sy) end
				for _, v in pairs(dbg(ctl.Load)) do
					if type(v) == "table" and not (okS and rawequal(v, Sync))
						and rawget(v, "CacheTable") ~= nil and rawget(v, "Listeners") ~= nil then
						return v
					end
				end
				return nil
			end)
			if ok and res then S._chan = res end
			return S._chan
		end

		-- Tiempo maximo de dinero sin conexion del juego: Datas.Game.Game.OfflineMaxTime ([0] normal, [1] VIP), en minutos
		function S.offlineCap()
			local t = GameData and GameData.Game and GameData.Game.OfflineMaxTime or {}
			local vip = false
			pcall(function()
				local ch = S.playerChannel()
				local gp = ch and ch:Get("Gamepass")
				vip = type(gp) == "table" and gp.VIP == true
			end)
			return (t[vip and 1 or 0] or t[0] or 60) * 60
		end

		local OFFLINE_FILE = "SAB_Strawberry_V9_Offline.json"
		function S.saveOffline()
			if type(writefile) ~= "function" then return end
			pcall(function()
				writefile(OFFLINE_FILE, HttpService:JSONEncode({
					savedAt = DateTime.now().UnixTimestamp, offline = S.offlineSec,
				}))
			end)
		end

		-- Guardado de seleccion + traits (con retraso para no escribir en cada clic)
		function S.saveSelection()
			if type(writefile) ~= "function" then return end
			pcall(function()
				writefile(SELECTION_FILE, HttpService:JSONEncode({key = S.selectedKey, traits = S.traitsByKey}))
			end)
		end
		local savePending = false
		function S.saveSoon()
			if savePending then return end
			savePending = true
			task.delay(0.4, function()
				savePending = false
				S.saveSelection()
			end)
		end

		-- Existencias reales: lectura PASIVA de PublicExistCounts (lo mismo que muestra "X Exist" en el Index).
		-- El juego lo llena al abrir el Index o pasar el mouse por un brainrot; no se hace ninguna peticion al servidor.
		local existRep = nil
		task.spawn(function()
			local RepClient = safeReq("Packages.ReplicatorClient")
			if RepClient and type(RepClient.get) == "function" then
				local okE, rep = pcall(function() return RepClient.get("PublicExistCounts") end)
				if okE then existRep = rep end
			end
		end)
		local function commas(n)
			local s = tostring(math.floor(n))
			local k
			repeat
				s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
			until k == 0
			return s
		end
		function S.liveExist(key)
			if not existRep then return nil end
			local ok, n = pcall(function()
				local e = existRep:TryIndex({"data", key})
				local muts = type(e) == "table" and e.mutations
				return type(muts) == "table" and muts["None"] or nil
			end)
			n = ok and tonumber(n) or nil
			return n and commas(n) or nil
		end
		-- Devuelve true si cambio el valor mostrado del brainrot seleccionado
		function S.refreshExist()
			local key = S.selectedKey
			local live = S.liveExist(key)
			if live then S.counts[key] = live end
			if S.counts[key] ~= S.cachedCount then
				S.cachedCount = S.counts[key]
				S.cachedCountWhen = "Indice del juego"
				return true
			end
			return false
		end

		-- Carga el modelo + animacion Idle del brainrot elegido. Devuelve true si el modelo existe.
		function S.loadSource(key)
			local cached = S.sourceCache[key]
			if cached and cached[1] then
				S.source, S.idleAnimation = cached[1], cached[2]
				return true
			end
			local source
			local okAssets, errAssets = pcall(function()
				if not BrainrotAssets then error("BrainrotAssets no disponible") end
				source = BrainrotAssets.getModel(key, 15)
			end)
			if not okAssets or typeof(source) ~= "Instance" or not source:IsA("Model") then
				warn("[SAB V9] No se pudo obtener " .. tostring(key) .. ":", errAssets)
				return false
			end
			S.source = source
			S.idleAnimation = nil
			local animFolder = RS:FindFirstChild("Animations")
			animFolder = animFolder and animFolder:FindFirstChild("Animals")
			animFolder = animFolder and animFolder:FindFirstChild(key)
			if animFolder then
				local best, score = nil, -1
				for _, d in ipairs(animFolder:GetDescendants()) do
					if d:IsA("Animation") and d.AnimationId ~= "" then
						local n = U.lower(d.Name)
						local sc = n:find("idle", 1, true) and 100 or n:find("default", 1, true) and 60 or 1
						if sc > score then best, score = d, sc end
					end
				end
				if best then S.idleAnimation = best end
			end
			S.sourceCache[key] = {S.source, S.idleAnimation}
			return true
		end

		-- Textos visuales segun el brainrot elegido. Strawberry Elephant conserva sus valores originales.
		function S.applyTexts(key)
			S.selectedKey = key
			do
				local tl = S.currentTraits()
				S.traitSig = (#tl > 0) and (key .. "|" .. table.concat(tl, ",")) or nil
			end
			local liveCount = S.liveExist and S.liveExist(key)
			if liveCount then S.counts[key] = liveCount end
			S.cachedCount = S.counts[key]
			S.cachedCountWhen = S.cachedCount and "Dato guardado" or nil
			if key == DEFAULT_KEY then
				TO, INCOME, SELL_VISUAL, GRAB_VISUAL_NAME = DEFAULT_KEY, "$750M/s", "Sell: $500B", DEFAULT_KEY
				RARITY_TEXT, RARITY_COLOR, PRICE_TEXT = "OG", GOLD, "$750B"
				local tl = S.currentTraits()
				S.curGen = S.genWithTraits(750e6, tl)
				if #tl > 0 then INCOME = "$" .. fmtNum(S.genWithTraits(750e6, tl)) .. "/s" end
				if S.onTextsChanged then S.onTextsChanged() end
				return
			end
			local e = S.catalogByKey[key]
			local d = AnimalsData[key]
			TO = (e and e.display) or key
			GRAB_VISUAL_NAME = TO
			S.curGen = S.genWithTraits(e and e.gen or 0, S.currentTraits())
			INCOME = "$" .. fmtNum(S.curGen) .. "/s"
			PRICE_TEXT = "$" .. fmtNum(e and e.price or 0)
			-- Misma proporcion que el original (precio $750B -> venta $500B)
			SELL_VISUAL = "Sell: $" .. fmtNum((e and e.price or 0) * 500 / 750)
			RARITY_TEXT = (d and d.Rarity) or "Common"
			local rar = RaritiesData[RARITY_TEXT]
			RARITY_COLOR = (rar and typeof(rar.Color) == "Color3") and rar.Color or WHITE
			if S.onTextsChanged then S.onTextsChanged() end
		end

		-- Seleccion guardada de sesiones anteriores
		local startKey = DEFAULT_KEY
		if type(readfile) == "function" then
			local okR, saved = pcall(function() return HttpService:JSONDecode(readfile(SELECTION_FILE)) end)
			if okR and type(saved) == "table" and type(saved.traits) == "table" then
				for k, list in pairs(saved.traits) do
					if type(k) == "string" and type(list) == "table" then
						local clean = {}
						for _, t in ipairs(list) do
							if type(t) == "string" and TraitsData[t] and not table.find(clean, t) then clean[#clean + 1] = t end
						end
						if #clean > 0 then S.traitsByKey[k] = clean end
					end
				end
			end
			if okR and type(saved) == "table" and type(saved.key) == "string" and AnimalsData[saved.key] then
				startKey = saved.key
			end
		end
		if startKey ~= DEFAULT_KEY and not S.loadSource(startKey) then startKey = DEFAULT_KEY end
		if startKey == DEFAULT_KEY and not S.loadSource(DEFAULT_KEY) then
			U.output("ERROR: Strawberry Elephant no esta en AssetCache")
		end
		S.applyTexts(startKey)

		-- Dinero sin conexion: lo pendiente guardado + el tiempo que estuviste fuera (hasta el limite del juego)
		do
			local nowU = DateTime.now().UnixTimestamp
			if type(readfile) == "function" then
				local okO, saved = pcall(function() return HttpService:JSONDecode(readfile(OFFLINE_FILE)) end)
				if okO and type(saved) == "table" and type(saved.savedAt) == "number" then
					local away = math.max(0, nowU - saved.savedAt)
					S.offlineSec = math.min((tonumber(saved.offline) or 0) + away, S.offlineCap())
					if S.offlineSec < 1 then S.offlineSec = 0 end
				end
			end
			S.saveOffline()
			task.spawn(function()
				while S.alive do
					task.wait(20)
					if S.alive then S.saveOffline() end
				end
			end)
		end
	end

	local function classifyPlot(obj)
		local class = obj.ClassName
		if class == "TextLabel" or class == "ProximityPrompt" then return class end
		if obj:IsA("Model") then return "Model" end
	end
	local function classifyWorldGui(obj)
		if obj:IsA("BillboardGui") or obj:IsA("SurfaceGui") then return "gui" end
	end
	local function classifyModel(obj)
		if obj:IsA("BasePart") then return "parts" end
		return classifyWorldGui(obj)
	end
	function U.indexed(slot, root, classify)
		local idx = S[slot]
		if idx and idx.root ~= root then idx:close(); idx = nil end
		if not idx and root then idx = indexTree(root, classify) end
		S[slot] = idx
		return idx
	end

	local M = {}
	function M.setCloneTransparency(st, modifier)
		local val = modifier or 0
		if not st.cloneIndex then st.cloneIndex = indexTree(st.clone, classifyModel) end
		for _, d in ipairs(st.cloneIndex:items("parts")) do
			if d.LocalTransparencyModifier ~= val then
				d.LocalTransparencyModifier = val
			end
		end
	end

	function M.isTargetBeingGrabbed(st)
		local target = st.target
		if not target or not target.Parent then return false end
		if S.held and S.held.target and S.held.target.Parent then
			local tPos = U.pose(target)
			local hPos = U.pose(S.held.target)
			if tPos and hPos then
				local dx, dz = tPos.Position.X - hPos.Position.X, tPos.Position.Z - hPos.Position.Z
				if (dx * dx + dz * dz) <= 6.5 * 6.5 then
					return true
				end
			end
		end
		for _, d in ipairs(st.targetIndex:items("parts")) do
			if d.Transparency >= 0.25 and d.Transparency < 0.98 then
				return true
			end
		end
		return false
	end

	function M.makeModel()
		if not S.source then return nil end
		local okClone, m = pcall(function() return S.source:Clone() end)
		if not okClone or not m then return nil end
		m.Name = "BrainrotVisual_LOCAL"
		local isRig, motorRig = false, false
		local parts = {}
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then
				d:Destroy()
			elseif d:IsA("Bone") then
				isRig = true
			elseif d:IsA("Motor6D") then
				isRig, motorRig = true, true
			elseif d:IsA("BasePart") then
				parts[#parts + 1] = d
			end
		end
		local r = U.root(m)
		if S.selectedKey ~= DEFAULT_KEY and S.eggScale and type(S.eggScale.GetEggScale) == "function" then
			local okS, sc = pcall(function() return S.eggScale.GetEggScale(S.selectedKey) end)
			if okS and type(sc) == "number" and sc > 0 and sc ~= 1 then pcall(function() m:ScaleTo(m:GetScale() * sc) end) end
		end
		for _, d in ipairs(parts) do
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
			d.LocalTransparencyModifier = 0
			d.Anchored = (not motorRig) or d == r
		end
		return m, isRig
	end

	function M.playIdle(m, isRig)
		if not isRig or not S.idleAnimation then return end
		local animator = m:FindFirstChildWhichIsA("Animator", true)
		if not animator then
			local controller = m:FindFirstChildOfClass("AnimationController")
			if not controller then
				controller = Instance.new("AnimationController")
				controller.Parent = m
			end
			animator = Instance.new("Animator")
			animator.Parent = controller
		end
		pcall(function()
			local t = animator:LoadAnimation(S.idleAnimation)
			t.Looped = true
			t.Priority = Enum.AnimationPriority.Idle
			t:Play(0.2)
		end)
	end

	local function runCleanup(r)
		if r == nil then return end
		pcall(function()
			local t = typeof(r)
			if t == "function" then r()
			elseif t == "Instance" then r:Destroy()
			elseif t == "RBXScriptConnection" then r:Disconnect()
			elseif type(r) == "table" then
				if type(r.Destroy) == "function" then r:Destroy()
				elseif type(r.Clean) == "function" then r:Clean() end
			end
		end)
	end

	-- Aplica las traits elegidas al clon visual (misma funcion del juego: Shared.Animals:ApplyTraits).
	-- forViewport: en ViewportFrame no hay fisica, asi que se fijan las piezas a mano como hace el spawner.
	function M.applyTraits(m, forViewport)
		local list = S.currentTraits and S.currentTraits() or {}
		if #list == 0 or not (S.SA and type(S.SA.ApplyTraits) == "function") then return nil end
		local before = {}
		for _, d in ipairs(m:GetDescendants()) do before[d] = true end
		local ok, res = pcall(function() return S.SA:ApplyTraits(m, S.selectedKey, table.clone(list)) end)
		if not ok then
			U.output("TRAITS: no se pudieron aplicar (" .. tostring(res) .. ")")
			return nil
		end
		local function ghost(d)
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.Massless = true
			end
		end
		for _, d in ipairs(m:GetDescendants()) do ghost(d) end
		-- Las piezas de trait van unidas con RigidConstraint (necesita fisica). Se colocan y sueldan a mano para que
		-- queden bien al instante tanto en el mundo como en los ViewportFrame del trade (sin fisica).
		local placed = setmetatable({}, {__mode = "k"})
		local function basePartOf(a)
			local p = a and a.Parent
			if p and p:IsA("BasePart") then return p end
			return a and a:FindFirstAncestorWhichIsA("BasePart") or nil
		end
		local function place()
			if not (m and m.Parent) then return end
			for _, rc in ipairs(m:GetDescendants()) do
				if rc:IsA("RigidConstraint") and not placed[rc] then
					local a0, a1 = rc.Attachment0, rc.Attachment1
					local p0, p1 = basePartOf(a0), basePartOf(a1)
					if p0 and p1 and a0 and a1 then
						placed[rc] = true
						pcall(function()
							p0.CFrame = a1.WorldCFrame * a0.CFrame:Inverse()
							local w = Instance.new("WeldConstraint")
							w.Part0 = p1
							w.Part1 = p0
							w.Parent = p0
						end)
					end
				end
			end
		end
		place()
		m.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") then ghost(d)
			elseif d:IsA("RigidConstraint") then task.defer(place) end
		end)
		task.delay(0.15, place)
		task.delay(0.6, place)
		-- Aviso (una vez por combinacion) si el juego no agrego ninguna pieza 3D
		local sig = S.traitSig
		if sig and not S.traitWarned[sig] then
			task.delay(0.8, function()
				if S.traitWarned[sig] or not (m and m.Parent) then return end
				for _, d in ipairs(m:GetDescendants()) do
					if not before[d] and d:IsA("BasePart") then return end
				end
				S.traitWarned[sig] = true
				U.output("TRAITS: el juego no agrego piezas 3D para " .. tostring(S.selectedKey) .. " (se muestran los iconos del cartel)")
			end)
		end
		return res
	end

	local function hidePart(state, d)
		if d:IsA("BasePart") then
			if not state.originalTransparency[d] then
				state.originalTransparency[d] = {d.LocalTransparencyModifier}
			end
			d.LocalTransparencyModifier = 1
		end
	end

	-- Red de seguridad: destruye clones del mundo que ya no pertenecen a ninguna base/held (evita brainrots duplicados)
	function M.sweepOrphans()
		local live = {}
		for _, st in pairs(S.bases) do
			if st.clone then live[st.clone] = true end
		end
		if S.held and S.held.clone then live[S.held.clone] = true end
		local now = os.clock()
		for _, c in ipairs(folder:GetChildren()) do
			if c.Name == "BrainrotVisual_LOCAL" and not live[c] and now - (c:GetAttribute("BVTime") or 0) > 1.5 then
				pcall(function() c:Destroy() end)
			end
		end
	end

	function M.createWorldVisual(target, previouslyHidden)
		if not target or not target.Parent then return nil end
		local c, rig = M.makeModel()
		if not c then return nil end
		local st = {target = target, clone = c, originalTransparency = {}}
		-- Medidas para la altura automatica del cartel (antes de aplicar traits, igual que el juego/visualajeno)
		pcall(function()
			st.extY = c:GetExtentsSize().Y
			st.targetExtY = target:GetExtentsSize().Y
			st.cloneAtt = c:FindFirstChild("OVERHEAD_ATTACHMENT", true) or false
			st.targetAtt = target:FindFirstChild("OVERHEAD_ATTACHMENT", true) or false
			-- Alturas relativas al pivote, medidas una sola vez: asi el cartel no sigue el vaiven de la animacion
			if st.cloneAtt then st.cloneAttRel = st.cloneAtt.WorldPosition.Y - c:GetPivot().Position.Y end
			if st.targetAtt then st.targetAttRel = st.targetAtt.WorldPosition.Y - target:GetPivot().Position.Y end
		end)
		if previouslyHidden then
			for part, transparency in pairs(previouslyHidden) do
				if part and part.Parent then st.originalTransparency[part] = {transparency} end
			end
		end
		local p = U.pose(target)
		if p then c:PivotTo(p) end
		st.targetIndex = indexTree(target, classifyModel)
		for _, d in ipairs(st.targetIndex:items("parts")) do hidePart(st, d) end
		c:SetAttribute("BVTime", os.clock())
		c.Parent = folder
		st.traitCleanup = M.applyTraits(c, false)
		M.playIdle(c, rig)
		st.newPart = target.DescendantAdded:Connect(function(d)
			if S.alive and d:IsA("BasePart") then hidePart(st, d) end
		end)
		return st
	end

	function M.restoreWorldVisual(st)
		if not st then return end
		if st.newPart then st.newPart:Disconnect() end
		if st.targetIndex then st.targetIndex:close() end
		if st.cloneIndex then st.cloneIndex:close() end
		if st.detachedConnection then st.detachedConnection:Disconnect() end
		if st.ovh and S.destroyOwnOverhead then S.destroyOwnOverhead(st) end
		if st.traitCleanup then runCleanup(st.traitCleanup); st.traitCleanup = nil end
		if st.clone then st.clone:Destroy() end
		for part, original in pairs(st.originalTransparency or {}) do
			if part.Parent then part.LocalTransparencyModifier = original[1] end
		end
	end

	local B = {}
	function B.plotItems(plots, class)
		return U.indexed("plotIndex", plots, classifyPlot):items(class)
	end

	-- Se conserva el orden de GetDescendants al decidir entre varias altas simultaneas.
	function B.modelsIn(plot, known)
		local plots = workspace:FindFirstChild("Plots")
		if not plots or not plot:IsDescendantOf(plots) then return plot:GetDescendants() end
		local matches = {}
		for _, model in ipairs(B.plotItems(plots, "Model")) do
			if model.Name == FROM and model:IsDescendantOf(plot)
				and (not known or (not known[model] and not S.bases[model])) then
				matches[#matches + 1] = model
				if known and #matches > 1 then return plot:GetDescendants() end
			end
		end
		return matches
	end
	function B.plotOfModel(model)
		local plots = workspace:FindFirstChild("Plots")
		local node = model
		while node and plots do
			if node.Parent == plots then return node end
			node = node.Parent
		end
		return nil
	end

	function B.snapshotNoobinis(plot)
		local known = {}
		if plot then
			for _, obj in ipairs(B.modelsIn(plot)) do
				if obj:IsA("Model") and obj.Name == FROM then
					known[obj] = true
				end
			end
		end
		return known
	end

	function B.ownPlotCandidate(strict, onlyPlot)
		local plots = workspace:FindFirstChild("Plots")
		if not plots or (onlyPlot and onlyPlot.Parent ~= plots) then return nil end
		local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		local labels
		for _, plot in ipairs(onlyPlot and {onlyPlot} or plots:GetChildren()) do
			if plot:GetAttribute("Owner") == LP.Name or plot:GetAttribute("UserId") == LP.UserId
				or plot:GetAttribute("OwnerId") == LP.UserId then
				return plot
			end
			labels = labels or B.plotItems(plots, "TextLabel")
			for _, d in ipairs(labels) do
				if d:IsDescendantOf(plot) then
					if not strict and U.contains(d.Text, LP.Name) then return plot end
					if strict then
						local text = tostring(d.Text):gsub("<.->", "")
						if U.same(text, LP.Name .. "'s Base") or U.same(text, LP.Name .. "’s Base")
							or U.same(text, "Base de " .. LP.Name) then return plot end
					end
				end
			end
		end
		if strict then return nil end
		if hrp then
			local bestPlot, bestDist = nil, math.huge
			for _, plot in ipairs(plots:GetChildren()) do
				local cf = U.pose(plot)
				if cf then
					local dist = (cf.Position - hrp.Position).Magnitude
					if dist < bestDist then
						bestPlot, bestDist = plot, dist
					end
				end
			end
			if bestPlot and bestDist <= 160 then return bestPlot end
		end
		return nil
	end

	function B.findBase()
		local plots = workspace:FindFirstChild("Plots")
		if not plots then return nil end
		local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		local best, dist = nil, math.huge
		local tied = false
		for _, m in ipairs(B.plotItems(plots, "Model")) do
			if m.Name == FROM then
				local p = U.pose(m)
				if p then
					local d = hrp and (hrp.Position - p.Position).Magnitude or 0
					if d < dist then best, dist, tied = m, d, false
					elseif d == dist then tied = true end
				end
			end
		end
		if tied then
			for _, m in ipairs(plots:GetDescendants()) do
				if m:IsA("Model") and m.Name == FROM then
					local p = U.pose(m)
					if p and (hrp and (hrp.Position - p.Position).Magnitude or 0) == dist then return m end
				end
			end
		end
		return best
	end

	function B.clearPrehidden(model, restore)
		local record = S.prehiddenRelocations[model]
		if not record then return end
		S.prehiddenRelocations[model] = nil
		if restore then
			for part, original in pairs(record.originalTransparency) do
				if part and part.Parent then part.LocalTransparencyModifier = original end
			end
		end
	end

	function B.armRelocation(st)
		if not st or st.relocationArmed or not st.plot or not st.plot.Parent then return end
		st.relocationArmed = true
		local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		local cf = U.pose(st.target)
		local position = hrp and hrp.Position or (cf and cf.Position)
		S.pendingRelocations[#S.pendingRelocations + 1] = {
			plot = st.plot,
			known = st.knownAtSelection or {},
			oldModel = st.target,
			playerPos = position,
			expires = os.clock() + 45,
		}
		U.output("BASE: movimiento detectado; rastreando nuevo pedestal en tiempo real")
	end

	function B.watchBaseDetachment(st)
		if st.detachedConnection or not st.target then return end
		st.detachedConnection = st.target.AncestryChanged:Connect(function()
			if not S.alive or st.relocationArmed or not st.plot then return end
			if not st.target:IsDescendantOf(st.plot) then
				B.armRelocation(st)
			end
		end)
	end

	local O = {}
	local P = {}

	function O.worldAnchor(gui)
		if not gui then return nil end
		local ad = (gui:IsA("BillboardGui") or gui:IsA("SurfaceGui")) and gui.Adornee or nil
		if ad then
			if ad:IsA("BasePart") then return ad.Position end
			if ad:IsA("Attachment") then return ad.WorldPosition end
			if ad:IsA("Model") then
				local p = U.pose(ad)
				return p and p.Position
			end
		end
		local node = gui.Parent
		for _ = 1, 7 do
			if not node then break end
			if node:IsA("BasePart") then return node.Position end
			if node:IsA("Attachment") then return node.WorldPosition end
			if node:IsA("Model") then
				local p = U.pose(node)
				if p then return p.Position end
			end
			node = node.Parent
		end
		return nil
	end

	function O.guiAncestor(o)
		local n = o.Parent
		while n and n ~= workspace and n ~= PG do
			if n:IsA("BillboardGui") or n:IsA("SurfaceGui") then return n end
			n = n.Parent
		end
		return nil
	end

	function O.isOriginalNoobiniName(label)
		if not label:IsA("TextLabel") then return false end
		local txt = tostring(label.Text or ""):gsub("<.->", "")
		if U.same(txt, FROM) then return true end
		local rec = S.worldLabels[label]
		return rec ~= nil and U.same(tostring(rec[1] or ""):gsub("<.->", ""), FROM)
			and U.same(rec.desired, TO) and U.same(txt, TO)
	end

	function O.overheadMatchesAnyBase(gui)
		if not gui or not gui.Parent then return false end
		local hasOriginalName = false
		for _, label in ipairs(gui:GetDescendants()) do
			if O.isOriginalNoobiniName(label) then
				hasOriginalName = true
				break
			end
		end
		if not hasOriginalName then return false end
		local pos = O.worldAnchor(gui)
		local radiusSq = (os.clock() < S.postTradeUntil) and (12 * 12) or (4.2 * 4.2)
		local ad = (gui:IsA("BillboardGui") or gui:IsA("SurfaceGui")) and gui.Adornee or nil
		for target in pairs(S.bases) do
			if target and target.Parent and target.Name == FROM then
				if gui:IsDescendantOf(target) or (ad and (ad == target or ad:IsDescendantOf(target))) then
					return true
				end
				if pos then
					local cf = U.pose(target)
					if cf then
						local dx, dz = pos.X - cf.Position.X, pos.Z - cf.Position.Z
						if dx * dx + dz * dz <= radiusSq then return true end
					end
				end
			end
		end
		return false
	end

	function O.assignedOverhead(label)
		if not label or not label.Parent then return false end
		local gui = O.guiAncestor(label)
		if not gui or gui.Name ~= "AnimalOverhead" then return false end
		return O.overheadMatchesAnyBase(gui)
	end

	function O.restoreHiddenDuplicateLabels(forGui)
		for lbl, rec in pairs(S.hiddenDuplicateLabels) do
			if not forGui or rec.gui == forGui then
				if rec.conn then pcall(function() rec.conn:Disconnect() end) end
				if lbl and lbl.Parent then
					rec.locking = true
					pcall(function()
						lbl.Text = rec.origText
						lbl.TextColor3 = rec.origColor
						lbl.Visible = rec.origVisible
						lbl.TextTransparency = rec.origTransparency
					end)
					rec.locking = false
				end
				S.hiddenDuplicateLabels[lbl] = nil
			end
		end
	end

	function O.enforceDuplicateNameLabel(lbl, gui)
		local rec = S.hiddenDuplicateLabels[lbl]
		if not rec or rec.locking or not lbl.Parent then return end
		if lbl.Text == "" and lbl.TextTransparency == 1 and not lbl.Visible then return end
		if not O.assignedOverhead(lbl) then return end
		rec.locking = true
		if lbl.Text ~= "" then lbl.Text = "" end
		if lbl.TextTransparency ~= 1 then lbl.TextTransparency = 1 end
		if lbl.Visible then lbl.Visible = false end
		rec.locking = false
	end

	function O.hideDuplicateNameLabel(lbl, gui)
		if S.hiddenDuplicateLabels[lbl] then
			O.enforceDuplicateNameLabel(lbl, gui)
			return
		end
		local rec = {
			gui = gui, origText = lbl.Text, origColor = lbl.TextColor3,
			origVisible = lbl.Visible, origTransparency = lbl.TextTransparency, locking = false,
		}
		S.hiddenDuplicateLabels[lbl] = rec
		rec.conn = lbl:GetPropertyChangedSignal("Text"):Connect(function()
			if S.alive then O.enforceDuplicateNameLabel(lbl, gui) end
		end)
		O.enforceDuplicateNameLabel(lbl, gui)
	end

	function O.enforceWorldLabel(label)
		local rec = S.worldLabels[label]
		if not rec or rec.setting then return end
		local expectedColor = typeof(rec.gold) == "Color3" and rec.gold or GOLD
		if label.Text == rec.desired and (not rec.gold or label.TextColor3 == expectedColor) then return end
		if not O.assignedOverhead(label) then return end
		if label.Text ~= rec.desired then
			rec.setting = true
			label.Text = rec.desired
			rec.setting = false
		end
		if rec.gold and label.TextColor3 ~= expectedColor then
			rec.setting = true
			label.TextColor3 = expectedColor
			rec.setting = false
		end
	end

	function O.swapText(label, value, gold)
		local rec = S.worldLabels[label]
		if not rec then
			rec = {label.Text, label.TextColor3, desired = value, gold = gold, setting = false}
			S.worldLabels[label] = rec
			rec.connection = label:GetPropertyChangedSignal("Text"):Connect(function()
				if S.alive then O.enforceWorldLabel(label) end
			end)
		else
			rec.desired = value
			rec.gold = gold
		end
		O.enforceWorldLabel(label)
	end

	function O.currentTargetClone(gui)
		local anchor = O.worldAnchor(gui)
		local chosen, bestDistance = nil, math.huge
		local maxDist = (os.clock() < S.postTradeUntil) and 12 or 4.2
		if anchor then
			for _, st in pairs(S.bases) do
				if st.clone and st.clone.Parent and st.target and st.target.Parent then
					local pivot = U.pose(st.target)
					if pivot then
						local dist = (Vector2.new(anchor.X, anchor.Z) - Vector2.new(pivot.Position.X, pivot.Position.Z)).Magnitude
						if dist < maxDist and dist < bestDistance then
							chosen, bestDistance = st.clone, dist
						end
					end
				end
			end
		end
		if not chosen then
			for _, st in pairs(S.bases) do
				if st.clone and st.clone.Parent then return st.clone end
			end
		end
		return chosen
	end

	local visibleModelTopY
	do
		local partCache = setmetatable({}, {__mode = "k"})
		visibleModelTopY = function(model)
			if not model then return nil end
			local rec = partCache[model]
			if not rec then
				rec = {parts = nil}
				partCache[model] = rec
				local function markDirty(obj)
					if obj:IsA("BasePart") then rec.parts = nil end
				end
				model.DescendantAdded:Connect(markDirty)
				model.DescendantRemoving:Connect(markDirty)
				model.Destroying:Connect(function() partCache[model] = nil end)
			end
			if not rec.parts then
				local parts = {}
				for _, obj in ipairs(model:GetDescendants()) do
					if obj:IsA("BasePart") then parts[#parts + 1] = obj end
				end
				rec.parts = parts
			end
			local top = -math.huge
			for _, p in ipairs(rec.parts) do
				if p.Transparency < 0.98 and p.LocalTransparencyModifier < 0.98 then
					local cf, sz = p.CFrame, p.Size
					local halfY = (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) * 0.5
					top = math.max(top, p.Position.Y + halfY)
				end
			end
			return top > -math.huge and top or nil
		end
	end

	-- Altura (Y mundo) del punto de anclaje del cartel, igual que PlotClient/visualajeno:
	-- OVERHEAD_ATTACHMENT del modelo, o pivote + extents.Y * 0.75 * OverheadYOffsetModifier.
	function O.anchorY(model, rel, extY, key, pose)
		if rel and pose then return pose.Position.Y + rel end
		if not extY then
			local ok, v = pcall(function() return model:GetExtentsSize().Y end)
			extY = ok and v or nil
		end
		if not extY or not pose then return nil end
		local d = S.animalsData and S.animalsData[key]
		return pose.Position.Y + extY * 0.75 * ((d and d.OverheadYOffsetModifier) or 1)
	end

	-- Y absoluta del plato del cartel para este modelo (nil si no se puede calcular: se usa el metodo anterior)
	function O.autoPlateY(rec, model)
		if not S.overheadAuto or not model or not rec or not rec.gui then return nil end
		local now = os.clock()
		if rec.autoAt and rec.autoModel == model and now - rec.autoAt < 0.1 then return rec.autoY end
		local st
		for _, s in pairs(S.bases) do
			if s.clone == model then st = s; break end
		end
		local result = nil
		if st and st.target and st.target.Parent and st.extY and st.targetExtY then
			local pose = U.pose(st.target)
			if pose then
				local newY = O.anchorY(model, st.cloneAttRel, st.extY, S.selectedKey, pose)
				local oldY = O.anchorY(st.target, st.targetAttRel, st.targetExtY, FROM, pose)
				if newY and oldY and rec.plate and rec.plate.Parent then
					local k = S.overheadK[rec.gui]
					if k == nil then
						-- Relacion plato/anclaje del Noobini original. Si el plato aun no se asento (lectura absurda), se usa el
						-- desplazamiento nativo conocido.
						local measured = rec.plate.Position.Y - oldY
						if measured < -2 or measured > 12 then measured = rec.baseNativeOffset end
						k = measured
						S.overheadK[rec.gui] = k
					end
					local delta = math.clamp(newY - oldY, -30, 30)
					result = oldY + delta + k
					if not rec.autoLogged then
						rec.autoLogged = true
						U.output(string.format("CARTEL auto: %s ancla %.2f (Noobini %.2f) k=%.2f", tostring(S.selectedKey), newY, oldY, k))
					end
				end
			end
		end
		rec.autoAt, rec.autoModel, rec.autoY = now, model, result
		return result
	end

	function O.clearTraitIcons(gui)
		local rec = S.traitIcons[gui]
		if not rec then return end
		S.traitIcons[gui] = nil
		if rec.trove then pcall(function() rec.trove:Destroy() end) end
		for _, d in ipairs(rec.added) do
			if d.Parent then pcall(function() d:Destroy() end) end
		end
	end

	-- Iconos de traits del cartel con la misma funcion nativa que usa visualajeno (AnimalOverheadController:Populate)
	function O.populateTraits(gui)
		local sig = S.traitSig
		local rec = S.traitIcons[gui]
		if (rec and rec.sig) == sig then return end
		if rec then O.clearTraitIcons(gui) end
		if not sig then return end
		local AOC = S.AOC
		if not (AOC and type(AOC.Populate) == "function") then return end
		rec = {sig = sig, added = {}}
		S.traitIcons[gui] = rec
		local tr = S.TroveMod and type(S.TroveMod.new) == "function" and S.TroveMod.new() or nil
		rec.trove = tr
		local conn = gui.DescendantAdded:Connect(function(d) rec.added[#rec.added + 1] = d end)
		local ok, err = pcall(function()
			AOC:Populate({
				Overhead = gui, Index = S.selectedKey, Traits = table.clone(S.currentTraits()),
				Mutation = nil, Player = LP, Trove = tr or {Add = function(_, x) return x end},
			})
		end)
		conn:Disconnect()
		if not ok then U.output("TRAITS: cartel sin iconos (" .. tostring(err) .. ")") end
		-- Populate escribe los datos nativos: se reponen nuestros textos/colores
		for label in pairs(S.worldLabels) do
			if label.Parent and O.guiAncestor(label) == gui then O.enforceWorldLabel(label) end
		end
	end

	function O.stOfClone(model)
		for _, s in pairs(S.bases) do
			if s.clone == model then return s end
		end
		return nil
	end

	function O.destroyOwn(st)
		local o = st.ovh
		if not o then return end
		st.ovh = nil
		for _, c in ipairs(o.conns) do pcall(function() c:Disconnect() end) end
		if o.clean then runCleanup(o.clean) end
		if o.trove then pcall(function() o.trove:Destroy() end) end
		if o.gui and o.gui.Parent then pcall(function() o.gui:Destroy() end) end
		if o.holder then pcall(function() o.holder:Destroy() end) end
		for gui, was in pairs(o.hidden) do
			if gui.Parent then pcall(function() gui.Enabled = was end) end
		end
	end
	S.destroyOwnOverhead = O.destroyOwn

	-- Crea el AnimalOverhead exactamente como visualajeno (createFastOverhead sobre el OVERHEAD_ATTACHMENT del modelo,
	-- o un anclaje a extents.Y * 0.75 * OverheadYOffsetModifier) y lo rellena con AnimalOverheadController:Populate.
	function O.createOwn(st)
		local FOC, AOC = S.FOC, S.AOC
		if not (FOC and AOC and type(FOC.createFastOverhead) == "function" and type(AOC.Populate) == "function"
			and FOC.GuiTemplates and FOC.GuiTemplates.AnimalOverhead) then return false end
		if not (st.clone and st.clone.Parent and st.target and st.target.Parent) then return false end
		local pose = U.pose(st.target)
		if not pose then return false end
		local o = {conns = {}, hidden = {}}
		st.creatingOvh = true
		local ok, err = pcall(function()
			local att = st.cloneAtt
			if att and not att.Parent then att = nil end
			if not att then
				local holder = Instance.new("Part")
				holder.Name = "BVOverheadAnchor_LOCAL"
				holder.Anchored = true
				holder.CanCollide = false
				holder.CanQuery = false
				holder.CanTouch = false
				holder.Transparency = 1
				holder.Size = Vector3.new(0.2, 0.2, 0.2)
				holder.CFrame = CFrame.new(pose.Position)
				holder.Parent = folder
				o.holder = holder
				att = Instance.new("Attachment")
				local d = S.animalsData and S.animalsData[S.selectedKey]
				att.CFrame = CFrame.new(0, (st.extY or 4) * 0.75 * ((d and d.OverheadYOffsetModifier) or 1), 0)
				att.Parent = holder
			end
			local ovh, clean = FOC.createFastOverhead({adornee = att, guiTemplate = FOC.GuiTemplates.AnimalOverhead})
			o.gui, o.clean = ovh, clean
			S.ownGuis[ovh] = true
			local root = O.guiAncestor(ovh)
			if root then S.ownGuis[root] = true end
			local tr = S.TroveMod and type(S.TroveMod.new) == "function" and S.TroveMod.new() or nil
			o.trove = tr
			local tl = S.currentTraits()
			AOC:Populate({
				Overhead = ovh, Index = S.selectedKey, Traits = (#tl > 0) and table.clone(tl) or nil,
				Mutation = nil, Player = LP, Trove = tr or {Add = function(_, x) return x end},
			})
			local def = S.animalsData and S.animalsData[S.selectedKey]
			local want = INCOME
			local gen = ovh:FindFirstChild("Generation")
			if gen then
				gen.Text = want
				gen.Visible = want ~= "" and not (def and def.HideGeneration)
				o.conns[#o.conns + 1] = gen:GetPropertyChangedSignal("Text"):Connect(function()
					if gen.Text ~= want then gen.Text = want end
				end)
			end
			local stolen = ovh:FindFirstChild("Stolen")
			if stolen then stolen.Visible = false end
			local banner = ovh:FindFirstChild("1OF1Banner")
			if banner then
				banner.Visible = false
				o.conns[#o.conns + 1] = banner:GetPropertyChangedSignal("Visible"):Connect(function()
					if banner.Visible then banner.Visible = false end
				end)
			end
		end)
		st.creatingOvh = nil
		if not ok then
			U.output("CARTEL: no se pudo crear el cartel propio (" .. tostring(err) .. "); se usa el del juego")
			st.ovh = o
			O.destroyOwn(st)
			return false
		end
		st.ovh = o
		O.applyManualOffset(st)
		return true
	end

	-- Ajuste fino manual (botones CARTEL -/+ 0.5) sobre el cartel propio
	function O.applyManualOffset(st)
		local o = st and st.ovh
		if not (o and o.gui and S.sellModule) then return end
		local extra = S.overheadGap - S.overheadGapBase
		if extra ~= 0 or o.offsetSet then
			o.offsetSet = true
			pcall(S.sellModule.setStudsOffsetY, o.gui, 2.5 + extra)
		end
	end

	-- El juego marca el estado del brainrot (STOLEN / IN FUSE / en intercambio, texto naranja) en etiquetas del cartel
	-- REAL. Como el cartel real esta oculto, su estado se copia al cartel propio (Visible, Text y color).
	local function isStateLabelName(n)
		n = string.lower(n)
		return n:find("stolen", 1, true) or n:find("trad", 1, true) or n:find("fuse", 1, true)
			or n:find("status", 1, true) or n:find("busy", 1, true)
	end
	function O.mirrorState(st, o, gui)
		o.mirrored = o.mirrored or {}
		if o.mirrored[gui] then return end
		o.mirrored[gui] = true
		for _, real in ipairs(gui:GetChildren()) do
			if real:IsA("TextLabel") and isStateLabelName(real.Name) then
				local name = real.Name
				local function sync()
					if not (S.alive and st.ovh == o and o.gui and real.Parent) then return end
					local own = o.gui:FindFirstChild(name)
					if not (own and own:IsA("TextLabel")) then return end
					if own.Text ~= real.Text then own.Text = real.Text end
					if own.TextColor3 ~= real.TextColor3 then own.TextColor3 = real.TextColor3 end
					if own.Visible ~= real.Visible then own.Visible = real.Visible end
				end
				for _, prop in ipairs({"Visible", "Text", "TextColor3"}) do
					o.conns[#o.conns + 1] = real:GetPropertyChangedSignal(prop):Connect(sync)
				end
				sync()
			end
		end
	end

	-- Sustituye el cartel del Noobini por el propio: el cartel real se oculta (y se restaura al deshacer)
	function O.adoptOwnOverhead(gui)
		local model = O.currentTargetClone(gui)
		local st = model and O.stOfClone(model)
		if not st or st.ovhFailed then return false end
		if st.creatingOvh then return true end
		if not st.ovh then
			if not O.createOwn(st) then
				st.ovhFailed = true
				return false
			end
		end
		local o = st.ovh
		if o.hidden[gui] == nil then
			o.hidden[gui] = gui.Enabled
			o.conns[#o.conns + 1] = gui:GetPropertyChangedSignal("Enabled"):Connect(function()
				if S.alive and st.ovh == o and gui.Enabled then gui.Enabled = false end
			end)
		end
		if gui.Enabled then gui.Enabled = false end
		O.mirrorState(st, o, gui)
		return true
	end

	function O.enforceOverheadHeight(gui, rec)
		if not S.alive or not gui.Parent or not rec.plate or not rec.plate.Parent then return end
		local now = os.clock()
		if not rec.matchOk or now > rec.matchOk then
			if not O.overheadMatchesAnyBase(gui) then rec.matchOk = nil; return end
			rec.matchOk = now + 0.2
		end
		local desired = O.autoPlateY(rec, rec.model)
		if desired then
			desired += S.overheadGap - S.overheadGapBase
		else
			local top = visibleModelTopY(rec.model)
			if not top then return end
			desired = top + rec.plate.Size.Y / 2 + S.overheadGap
		end
		rec.desiredY = desired
		local difference = desired - rec.plate.Position.Y
		if S.sellModule and math.abs(difference) > 0.15 and now - (rec.lastCorrected or -1) > 0.2 then
			rec.lastCorrected = now
			rec.nativeOffset = math.clamp(rec.nativeOffset + math.clamp(difference, -15, 15), -20, 50)
			pcall(S.sellModule.setStudsOffsetY, gui, rec.nativeOffset)
		end
	end

	function O.raiseOverhead(gui)
		if not gui then return end
		local plate = (gui:IsA("BillboardGui") or gui:IsA("SurfaceGui")) and (gui.Adornee or gui.Parent) or nil
		if not (plate and plate:IsA("BasePart")) then return end
		local model = O.currentTargetClone(gui)
		if not model then return end
		local rec = S.raisedOverheads[gui]
		local created = false
		if not rec then
			created = true
			rec = {
				originalY = plate.Position.Y, baseNativeOffset = 2.5, nativeOffset = 2.5,
				desiredY = plate.Position.Y, lastMeasuredY = plate.Position.Y, plate = plate,
				model = model, gui = gui, lastCorrected = -math.huge,
			}
		else
			rec.plate = plate
			rec.model = model
		end
		local desiredY = O.autoPlateY(rec, model)
		if desiredY then
			desiredY += S.overheadGap - S.overheadGapBase
		else
			local highest = visibleModelTopY(model)
			if not highest then return end
			desiredY = highest + plate.Size.Y / 2 + S.overheadGap
		end
		rec.desiredY = desiredY
		if created then S.raisedOverheads[gui] = rec end
		if gui:IsA("SurfaceGui") then O.enforceOverheadHeight(gui, rec) end
	end

	function O.watchOverheadGui(gui)
		if not gui or S.overheadGuiHooks[gui] then return end
		local hooks = {}
		if gui:IsA("BillboardGui") or gui:IsA("SurfaceGui") then
			hooks[#hooks + 1] = gui:GetPropertyChangedSignal("Adornee"):Connect(function()
				if S.alive and next(S.bases) and O.overheadMatchesAnyBase(gui) then
					O.changeBillboard(gui)
				end
			end)
		end
		hooks[#hooks + 1] = gui.AncestryChanged:Connect(function()
			if S.alive and gui.Parent and next(S.bases) and O.overheadMatchesAnyBase(gui) then
				O.changeBillboard(gui)
			end
		end)
		hooks[#hooks + 1] = gui.DescendantAdded:Connect(function(desc)
			if S.alive and desc:IsA("TextLabel") and next(S.bases) and O.overheadMatchesAnyBase(gui) then
				O.changeBillboard(gui)
			end
		end)
		S.overheadGuiHooks[gui] = hooks
	end

	function O.changeBillboard(gui)
		if S.ownGuis[gui] then return end
		if not O.overheadMatchesAnyBase(gui) then return end
		O.watchOverheadGui(gui)
		if O.adoptOwnOverhead(gui) then return end
		O.raiseOverhead(gui)
		local primaryNameLabel = nil
		local extraNameLabels = {}
		for _, l in ipairs(gui:GetDescendants()) do
			if l:IsA("TextLabel") and not S.hiddenDuplicateLabels[l] then
				local v = U.lower(l.Text)
				if O.isOriginalNoobiniName(l) then
					if not primaryNameLabel then primaryNameLabel = l else extraNameLabels[#extraNameLabels + 1] = l end
				elseif U.same(v, "Común") or U.same(v, "Comun") or U.same(v, "Common") or U.same(v, "OG") or U.same(v, RARITY_TEXT) then
					O.swapText(l, RARITY_TEXT, RARITY_COLOR)
				elseif v:match("^%s*%$1%s*/%s*s%s*$") or U.same(v, INCOME) then
					O.swapText(l, INCOME)
				elseif v:match("^%s*%$25%s*$") or U.same(v, "$750B") or U.same(v, PRICE_TEXT) then
					O.swapText(l, PRICE_TEXT)
				end
			end
		end
		if primaryNameLabel then
			O.swapText(primaryNameLabel, TO)
			for _, dup in ipairs(extraNameLabels) do O.hideDuplicateNameLabel(dup, gui) end
		end
		if S.traitSig or S.traitIcons[gui] then O.populateTraits(gui) end
	end

	function O.collectDebrisOverheads(debris)
		local overheads = {}
		if debris then
			for _, child in ipairs(U.indexed("debrisIndex", debris, classifyWorldGui):items("gui")) do
				if (child:IsA("BillboardGui") or child:IsA("SurfaceGui")) and child.Name == "AnimalOverhead" then
					overheads[#overheads + 1] = child
				end
			end
		end
		return overheads
	end

	function O.applyOverheadsForTarget(target, cachedDebris)
		if not target or not target.Parent then return end
		local cf = U.pose(target)
		if not cf then return end
		local inPostTrade = os.clock() < S.postTradeUntil
		local radiusSq = inPostTrade and (12 * 12) or (4.2 * 4.2)
		local debris = workspace:FindFirstChild("Debris")
		if debris then
			local list = cachedDebris or O.collectDebrisOverheads(debris)
			for _, child in ipairs(list) do
				if child.Parent then
					local pos = O.worldAnchor(child)
					if pos then
						local dx, dz = pos.X - cf.Position.X, pos.Z - cf.Position.Z
						if dx * dx + dz * dz <= radiusSq then O.changeBillboard(child) end
					elseif inPostTrade then
						O.changeBillboard(child)
					end
				end
			end
		end
		local st = S.bases[target]
		local guis = st and st.targetIndex and st.targetIndex:items("gui") or target:GetDescendants()
		for _, desc in ipairs(guis) do
			if (desc:IsA("BillboardGui") or desc:IsA("SurfaceGui")) and desc.Name == "AnimalOverhead" then
				O.changeBillboard(desc)
			end
		end
	end

	function O.updateOverheads()
		if not next(S.bases) then return end
		local overheads = O.collectDebrisOverheads(workspace:FindFirstChild("Debris"))
		for target in pairs(S.bases) do O.applyOverheadsForTarget(target, overheads) end
	end

	function O.restoreOverheads()
		local traitGuis = {}
		for gui in pairs(S.traitIcons) do traitGuis[#traitGuis + 1] = gui end
		for _, gui in ipairs(traitGuis) do O.clearTraitIcons(gui) end
		for _, hooks in pairs(S.overheadGuiHooks) do
			for _, c in ipairs(hooks) do pcall(function() c:Disconnect() end) end
		end
		table.clear(S.overheadGuiHooks)
		O.restoreHiddenDuplicateLabels()
		for gui, rec in pairs(S.raisedOverheads) do
			if gui.Parent and S.sellModule then
				pcall(S.sellModule.setStudsOffsetY, gui, rec.baseNativeOffset)
			end
		end
		table.clear(S.raisedOverheads)
		for l, old in pairs(S.worldLabels) do
			if old.connection then old.connection:Disconnect() end
			if l.Parent then l.Text, l.TextColor3 = old[1], old[2] end
		end
		table.clear(S.worldLabels)
	end

	function O.unlinkOldOverhead(st)
		for gui, rec in pairs(S.raisedOverheads) do
			if rec.model == st.clone then
				O.clearTraitIcons(gui)
				O.restoreHiddenDuplicateLabels(gui)
				if gui.Parent and S.sellModule then
					pcall(S.sellModule.setStudsOffsetY, gui, rec.baseNativeOffset)
				end
				S.raisedOverheads[gui] = nil
				for label, old in pairs(S.worldLabels) do
					if O.guiAncestor(label) == gui then
						if old.connection then old.connection:Disconnect() end
						if label.Parent then label.Text, label.TextColor3 = old[1], old[2] end
						S.worldLabels[label] = nil
					end
				end
			end
		end
	end

	function P.promptPosition(prompt)
		local a = prompt.Parent
		if a and a:IsA("Attachment") then return a.WorldPosition end
		if a and a:IsA("BasePart") then return a.Position end
		return nil
	end

	function P.isNearSelectedBase(prompt)
		if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Parent then return false end
		local plots = workspace:FindFirstChild("Plots")
		if not plots or not prompt:IsDescendantOf(plots) then return false end
		local pos = P.promptPosition(prompt)
		if not pos then return false end
		for target in pairs(S.bases) do
			if target and target.Parent then
				local cf = U.pose(target)
				if cf then
					local dx, dz = pos.X - cf.Position.X, pos.Z - cf.Position.Z
					if dx * dx + dz * dz <= 4.2 * 4.2 and math.abs(pos.Y - cf.Position.Y) <= 9 then
						return true
					end
				end
			end
		end
		return false
	end

	function P.isSelectedSellPrompt(prompt)
		if not P.isNearSelectedBase(prompt) or prompt.KeyboardKeyCode ~= Enum.KeyCode.F then return false end
		local state = prompt:GetAttribute("State")
		if state and U.lower(state) ~= "sell" then return false end
		return S.sellPrompts[prompt] ~= nil or U.contains(prompt.ActionText, "sell") or U.contains(prompt.ActionText, "vender")
	end

	function P.isSelectedGrabPrompt(prompt)
		if not P.isNearSelectedBase(prompt) or prompt.KeyboardKeyCode ~= Enum.KeyCode.E then return false end
		local state = prompt:GetAttribute("State")
		if state and U.lower(state) == "sell" then return false end
		local action = U.lower(prompt.ActionText)
		return U.contains(action, "grab") or U.contains(action, "agarr")
			or U.contains(action, "take") or U.contains(prompt.ObjectText, FROM)
			or S.grabPrompts[prompt] ~= nil
	end

	function P.enforcePrompt(prompt, field, value)
		if not S.alive or S.promptSetting or not prompt or not prompt.Parent then return end
		if prompt[field] ~= value then
			S.promptSetting = true
			prompt[field] = value
			S.promptSetting = false
		end
	end

	function P.observePrompt(prompt, tbl, field, targetValue)
		local rec = tbl[prompt]
		if not rec then
			rec = {original = prompt[field]}
			tbl[prompt] = rec
			rec.changed = prompt:GetPropertyChangedSignal(field):Connect(function()
				if not S.alive or S.promptSetting then return end
				if field == "ActionText" and P.isSelectedSellPrompt(prompt) then
					P.enforcePrompt(prompt, field, targetValue)
				elseif field == "ObjectText" and P.isSelectedGrabPrompt(prompt) then
					P.enforcePrompt(prompt, field, targetValue)
				end
			end)
			rec.destroying = prompt.Destroying:Connect(function()
				if rec.changed then rec.changed:Disconnect() end
				tbl[prompt] = nil
			end)
		end
		P.enforcePrompt(prompt, field, targetValue)
	end

	function P.scanSellPrompts()
		if not next(S.bases) then return end
		local plots = workspace:FindFirstChild("Plots")
		if not plots then return end
		for _, prompt in ipairs(B.plotItems(plots, "ProximityPrompt")) do
			if prompt:IsA("ProximityPrompt") then
				if P.isSelectedSellPrompt(prompt) then
					P.observePrompt(prompt, S.sellPrompts, "ActionText", SELL_VISUAL)
				elseif P.isSelectedGrabPrompt(prompt) then
					P.observePrompt(prompt, S.grabPrompts, "ObjectText", GRAB_VISUAL_NAME)
				end
			end
		end
	end

	function P.restoreSell()
		for _, group in ipairs({S.sellPrompts, S.grabPrompts}) do
			for prompt, rec in pairs(group) do
				if rec.changed then rec.changed:Disconnect() end
				if rec.destroying then rec.destroying:Disconnect() end
				if prompt.Parent then
					local field = group == S.sellPrompts and "ActionText" or "ObjectText"
					pcall(function() prompt[field] = rec.original end)
				end
			end
			table.clear(group)
		end
	end

	local H = {}
	local heldTag = "Held_" .. tostring(LP.UserId)
	function H.isOurHeldMarker(marker, hrp)
		if not marker:IsA("BasePart") or not marker:IsDescendantOf(workspace) then return false end
		if not CollectionService:HasTag(marker, heldTag) then return false end
		for _, c in ipairs(marker:GetChildren()) do
			if c:IsA("WeldConstraint") and (c.Part0 == hrp or c.Part1 == hrp) then return true end
		end
		return false
	end

	function H.linkedToMarker(model, marker)
		local r = model:FindFirstChild("RootPart", true)
		if not (r and r:IsA("BasePart")) then return false end
		for _, w in ipairs(r:GetDescendants()) do
			if (w:IsA("Weld") or w:IsA("WeldConstraint"))
				and ((w.Part0 == r and w.Part1 == marker) or (w.Part1 == r and w.Part0 == marker)) then
				return true
			end
		end
		return false
	end

	function H.findHeld()
		local char = LP.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then return nil, nil end
		local markers = CollectionService:GetTagged("ClientRenderBrainrot")
		if #markers == 0 then return nil, nil end
		local wsChildren
		for _, marker in ipairs(markers) do
			if H.isOurHeldMarker(marker, hrp) then
				wsChildren = wsChildren or workspace:GetChildren()
				for _, m in ipairs(wsChildren) do
					if m:IsA("Model") and m.Name == FROM and H.linkedToMarker(m, marker) then
						return m, marker
					end
				end
			end
		end
		return nil, nil
	end

	function H.restoreHeld()
		if S.held then
			M.restoreWorldVisual(S.held)
			S.held = nil
		end
	end

	function H.rescanHeld()
		if not S.alive then return end
		if not S.autoGrab then H.restoreHeld(); return end
		local target, marker = H.findHeld()
		if S.held and (S.held.target ~= target or not marker) then H.restoreHeld() end
		if target and not S.held then
			S.held = M.createWorldVisual(target)
			if S.held then
				S.held.marker = marker
				U.output("GRAB: detectado por Held_ + Weld; seguimiento cada frame")
			end
		end
	end

	local T = {}
	local function classifyText(obj)
		if obj:IsA("TextLabel") then return "labels" end
	end
	local function classifyTrade(obj)
		if obj:IsA("TextLabel") then return "labels" end
		if obj:IsA("ViewportFrame") then return "viewports" end
		if obj:IsA("GuiObject") then return "gui" end
	end
	function T.indexPopup()
		local index = PG:FindFirstChild("Index")
		return index and index:FindFirstChild("Popup", true)
	end

	function T.popupTitle(popup)
		local header = popup and popup:FindFirstChild("Header")
		local txt = header and header:FindFirstChild("Txt1", true)
		return txt and txt:IsA("TextLabel") and txt or nil
	end

	function T.countFromExists(text)
		local t = tostring(text or ""):gsub("<.->", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local number = t:match("^([%d][%d%.,%s]*[KkMmBbTt]?)%s+[Ee][Xx][Ii][Ss][Tt]")
		if number then
			number = number:gsub("%s+$", "")
			if number:match("^%d[%d%.,%s]*[KkMmBbTt]?$") then return number end
		end
		return nil
	end

	function T.scrapeCountFromOriginalIndex()
		local popup = T.indexPopup()
		local title = T.popupTitle(popup)
		if not (popup and popup.Visible and title) or S.hoverCard then return end
		if not (U.contains(title.Text, TO) or U.contains(title.Text, "Elefante de fresa")) then return end
		local infos = popup:FindFirstChild("Infos")
		local exists = infos and infos:FindFirstChild("Exists")
		local label = exists and exists:FindFirstChild("Label")
		if next(S.hoverLabels) ~= nil or S.editingPopup then return end
		if exists and exists:IsA("GuiObject") and not exists.Visible then return end
		if label and label:IsA("TextLabel") then
			local count = T.countFromExists(label.Text)
			if count and count ~= S.cachedCount then
				S.cachedCount = count
				S.counts[S.selectedKey] = count
				S.cachedCountWhen = "Indice actual de esta sesion"
				U.output("INDEX: " .. TO .. " = " .. count .. " existencias (indice original)")
			end
		end
	end

	function T.enforcePersistentTradeLabel(label, rec)
		if not S.alive or not S.autoTrade or not rec or rec.setting or not label or not label.Parent then return end
		rec.setting = true
		if rec.desiredText and label.Text ~= rec.desiredText then
			label.Text = rec.desiredText
		end
		if rec.desiredColor and label.TextColor3 ~= rec.desiredColor then
			label.TextColor3 = rec.desiredColor
		end
		if rec.forceVisible then
			if not label.Visible then label.Visible = true end
			if label.TextTransparency > 0.01 then label.TextTransparency = 0 end
		end
		rec.setting = false
	end

	function T.registerPersistentTradeLabel(label, desiredText, desiredColor, forceVisible)
		if not label or not label:IsA("TextLabel") then return end
		local rec = S.persistentTradeLabels[label]
		if not rec then
			rec = {
				origText = label.Text,
				origColor = label.TextColor3,
				origVisible = label.Visible,
				origTransparency = label.TextTransparency,
				desiredText = desiredText,
				desiredColor = desiredColor,
				forceVisible = forceVisible and true or false,
				setting = false,
			}
			S.persistentTradeLabels[label] = rec
			rec.connText = label:GetPropertyChangedSignal("Text"):Connect(function()
				T.enforcePersistentTradeLabel(label, rec)
			end)
			rec.connColor = label:GetPropertyChangedSignal("TextColor3"):Connect(function()
				T.enforcePersistentTradeLabel(label, rec)
			end)
			if forceVisible then
				rec.connVis = label:GetPropertyChangedSignal("Visible"):Connect(function()
					T.enforcePersistentTradeLabel(label, rec)
				end)
				rec.connTrans = label:GetPropertyChangedSignal("TextTransparency"):Connect(function()
					T.enforcePersistentTradeLabel(label, rec)
				end)
			end
			rec.connDest = label.Destroying:Connect(function()
				if rec.connText then pcall(function() rec.connText:Disconnect() end) end
				if rec.connColor then pcall(function() rec.connColor:Disconnect() end) end
				if rec.connVis then pcall(function() rec.connVis:Disconnect() end) end
				if rec.connTrans then pcall(function() rec.connTrans:Disconnect() end) end
				if rec.connDest then pcall(function() rec.connDest:Disconnect() end) end
				S.persistentTradeLabels[label] = nil
			end)
		else
			if desiredText then rec.desiredText = desiredText end
			if desiredColor then rec.desiredColor = desiredColor end
			if forceVisible then rec.forceVisible = true end
		end
		T.enforcePersistentTradeLabel(label, rec)
	end

	function T.restoreSinglePersistentTradeLabel(label)
		local rec = S.persistentTradeLabels[label]
		if not rec then return end
		if rec.connText then pcall(function() rec.connText:Disconnect() end) end
		if rec.connColor then pcall(function() rec.connColor:Disconnect() end) end
		if rec.connVis then pcall(function() rec.connVis:Disconnect() end) end
		if rec.connTrans then pcall(function() rec.connTrans:Disconnect() end) end
		if rec.connDest then pcall(function() rec.connDest:Disconnect() end) end
		if label and label.Parent then
			rec.setting = true
			pcall(function()
				label.Text = rec.origText
				label.TextColor3 = rec.origColor
				label.Visible = rec.origVisible
				label.TextTransparency = rec.origTransparency
			end)
			rec.setting = false
		end
		S.persistentTradeLabels[label] = nil
	end

	function T.enforceAllPersistentTradeLabels()
		if not S.alive or not S.autoTrade then return end
		for label, rec in pairs(S.persistentTradeLabels) do
			if label and label.Parent then
				T.enforcePersistentTradeLabel(label, rec)
			else
				S.persistentTradeLabels[label] = nil
			end
		end
	end

	function T.restorePersistentTradeLabels()
		for label in pairs(S.persistentTradeLabels) do
			T.restoreSinglePersistentTradeLabel(label)
		end
	end

	function T.setTradeText(state, label, value, color)
		if not state.texts[label] then state.texts[label] = {label.Text, label.TextColor3} end
		local isWhiteStatOrTitle = (value == TO) or (value == INCOME)
		local finalColor = color or (isWhiteStatOrTitle and WHITE or nil)
		if label.Text ~= value then label.Text = value end
		if finalColor and label.TextColor3 ~= finalColor then label.TextColor3 = finalColor end
		if isWhiteStatOrTitle then
			T.registerPersistentTradeLabel(label, value, finalColor, true)
		end
	end

	function T.isMiniName(text)
		local n = U.lower(tostring(text or "")):gsub("<.->", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
		return n == "strawberry elephant" or n == U.lower(TO) or n == "elefante de fresa" or n == "noobini pizzanini" or n == "noobini"
	end

	function T.isProtectedTradeStat(text)
		local n = U.lower(tostring(text or "")):gsub("<.->", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
		return n == U.lower(INCOME) or n:match("^%$%s*750%s*m%s*/%s*s$") ~= nil
			or n == U.lower(TO) or n == "elefante de fresa" or n == "og" or n == U.lower(RARITY_TEXT)
	end

	function T.isNoobiniStatOrName(text)
		local n = U.lower(tostring(text or "")):gsub("<.->", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
		if n == "" or T.isProtectedTradeStat(n) then return false end
		return n:find("noobini", 1, true) ~= nil
			or n:match("^%$%s*1%s*/%s*s$") ~= nil
			or n:match("^%$%s*25$") ~= nil
			or n == "común" or n == "comun" or n == "common"
	end

	function T.isProtectedTradeTitle(label)
		if not label then return false end
		if S.persistentTradeLabels[label] then return true end
		for _, st in pairs(S.tradeCards) do
			if st.title == label then return true end
		end
		return false
	end

	function T.markMiniCaptionInvisible(state, label, force, precomputedApparent)
		if not (label and label:IsA("TextLabel") and label.Parent) then return end
		if label == state.title or T.isProtectedTradeTitle(label) then return end
		local app = precomputedApparent or U.safe(function() return label.ContentText end, "")
		if T.isProtectedTradeStat(label.Text) or T.isProtectedTradeStat(app) then return end
		local known = state.duplicateCaptions[label]
		if not known then
			local isSameName = T.isMiniName(label.Text) or T.isMiniName(app)
				or T.isNoobiniStatOrName(label.Text) or T.isNoobiniStatOrName(app)
			if not force and not isSameName then return end
			if not isSameName and label.TextSize > 22 and label.AbsoluteSize.Y > 26 then return end
			known = {
				originalVisible = label.Visible, originalTransparency = label.TextTransparency,
				originalStroke = label.TextStrokeTransparency, connections = {}, locking = false,
			}
			state.duplicateCaptions[label] = known
			local function enforce()
				if not S.alive or not label.Parent or known.locking then return end
				if T.isProtectedTradeTitle(label) then return end
				local curApp = U.safe(function() return label.ContentText end, "")
				if T.isProtectedTradeStat(label.Text) or T.isProtectedTradeStat(curApp) then return end
				known.locking = true
				if label.Visible then label.Visible = false end
				if label.TextTransparency ~= 1 then label.TextTransparency = 1 end
				if label.TextStrokeTransparency ~= 1 then label.TextStrokeTransparency = 1 end
				known.locking = false
			end
			known.connections[#known.connections + 1] = label:GetPropertyChangedSignal("Visible"):Connect(enforce)
			known.connections[#known.connections + 1] = label:GetPropertyChangedSignal("TextTransparency"):Connect(enforce)
			known.connections[#known.connections + 1] = label:GetPropertyChangedSignal("TextStrokeTransparency"):Connect(enforce)
			known.connections[#known.connections + 1] = label:GetPropertyChangedSignal("Text"):Connect(function()
				local txt = label.Text
				local curApp = U.safe(function() return label.ContentText end, "")
				if T.isProtectedTradeStat(txt) or T.isProtectedTradeStat(curApp) then return end
				if T.isMiniName(txt) or T.isMiniName(curApp) or T.isNoobiniStatOrName(txt) or T.isNoobiniStatOrName(curApp) then
					enforce()
				end
			end)
		end
		if not known.locking then
			known.locking = true
			label.Visible = false
			label.TextTransparency = 1
			label.TextStrokeTransparency = 1
			known.locking = false
		end
	end

	function T.hideMiniCaptionsOutsideSelection(state)
		if not state.viewport or not state.viewport.Parent then return end
		local spos, ssiz = state.selection.AbsolutePosition, state.selection.AbsoluteSize
		local vpos, vsiz = state.viewport.AbsolutePosition, state.viewport.AbsoluteSize
		local minX, minY = math.min(spos.X, vpos.X) - 16, math.min(spos.Y, vpos.Y) - 16
		local maxX, maxY = math.max(spos.X + ssiz.X, vpos.X + vsiz.X) + 16, math.max(spos.Y + ssiz.Y, vpos.Y + vsiz.Y) + 16
		if (maxX - minX) < 10 or (maxY - minY) < 10 then return end
		local parentGui = state.selection:FindFirstAncestorOfClass("ScreenGui") or PG
		local idx = S.tradeRoots[parentGui]
		local labels = idx and idx:items("labels") or parentGui:GetDescendants()
		for _, label in ipairs(labels) do
			if label:IsA("TextLabel") and not label:IsDescendantOf(state.selection) then
				-- Primero la posicion: solo se procesan textos que pueden tapar esta carta.
				local center = label.AbsolutePosition + label.AbsoluteSize / 2
				if center.X >= minX and center.X <= maxX and center.Y >= minY and center.Y <= maxY
					and not T.isProtectedTradeTitle(label) then
					local app = U.safe(function() return label.ContentText end, "")
					if not T.isProtectedTradeStat(label.Text) and not T.isProtectedTradeStat(app)
						and (T.isMiniName(label.Text) or T.isMiniName(app) or T.isNoobiniStatOrName(label.Text) or T.isNoobiniStatOrName(app)) then
						T.markMiniCaptionInvisible(state, label, true, app)
					end
				end
			end
		end
	end

	function T.hideCompactTextOverViewport(state)
		local vp = state.viewport
		if not (vp and vp.Parent and state.selection and state.selection.Parent) then return end
		local spos, ssiz = state.selection.AbsolutePosition, state.selection.AbsoluteSize
		local vpos, vsiz = vp.AbsolutePosition, vp.AbsoluteSize
		if vsiz.X < 20 or vsiz.Y < 20 then return end
		local left, right = math.min(spos.X, vpos.X) + 2, math.max(spos.X + ssiz.X, vpos.X + vsiz.X) - 2
		local upper, lowerEdge = math.min(spos.Y, vpos.Y) + 14, vpos.Y + vsiz.Y * 0.58
		for _, label in ipairs(state.labelIndex:items("labels")) do
			if label:IsA("TextLabel") and label.Parent and label ~= state.title and not T.isProtectedTradeTitle(label)
				and label.Visible and label.TextTransparency < 0.99 and label.Text:match("%S") then
				local app = U.safe(function() return label.ContentText end, "")
				if T.isProtectedTradeStat(label.Text) or T.isProtectedTradeStat(app) then continue end
				if T.isMiniName(label.Text) or T.isMiniName(app) or T.isNoobiniStatOrName(label.Text) or T.isNoobiniStatOrName(app) then
					T.markMiniCaptionInvisible(state, label, true, app)
				elseif label.AbsoluteSize.Y <= 30 and label.AbsoluteSize.X <= ssiz.X * 0.92 then
					local c = label.AbsolutePosition + label.AbsoluteSize * 0.5
					local val = U.lower(app ~= "" and app or label.Text)
					if c.X >= left and c.X <= right and c.Y >= upper and c.Y <= lowerEdge
						and not val:match("^%s*%$") and val ~= "og" then
						T.markMiniCaptionInvisible(state, label, true, app)
					end
				end
			end
		end
	end

	function T.suppress3dNameTags(previewModel)
		for _, obj in ipairs(previewModel:GetDescendants()) do
			if obj:IsA("Humanoid") then
				pcall(function() obj.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
				pcall(function() obj.NameDisplayDistance = 0 end)
			elseif obj:IsA("BillboardGui") or obj:IsA("SurfaceGui") then
				obj.Enabled = false
			end
		end
	end

	function T.recolorTradeLabels(state)
		if not state.labelIndex then state.labelIndex = indexTree(state.selection, classifyText) end
		for _, d in ipairs(state.labelIndex:items("labels")) do
			if d:IsA("TextLabel") then
				local value = U.lower(d.Text)
				local app = U.safe(function() return d.ContentText end, "")
				if value:match("^%s*%$1%s*/%s*s%s*$") or U.same(value, INCOME) or value:match("^%s*%$%s*750%s*m%s*/%s*s%s*$") then
					T.setTradeText(state, d, INCOME, WHITE)
					continue
				elseif U.same(value, "Común") or U.same(value, "Comun") or U.same(value, "Common") then
					T.setTradeText(state, d, RARITY_TEXT, RARITY_COLOR)
					continue
				elseif d == state.title or U.contains(value, FROM) or U.contains(value, "noobini") or U.same(value, TO) or U.contains(value, "elefante de fresa") then
					T.setTradeText(state, d, TO, WHITE)
					continue
				end
				if T.isProtectedTradeStat(d.Text) or T.isProtectedTradeStat(app) then continue end
				if d ~= state.title and not T.isProtectedTradeTitle(d)
					and (T.isMiniName(d.Text) or T.isMiniName(app) or T.isNoobiniStatOrName(d.Text) or T.isNoobiniStatOrName(app)) then
					T.markMiniCaptionInvisible(state, d, true, app)
					continue
				end
				if value:match("^%s*%$25%s*$") then
					T.markMiniCaptionInvisible(state, d, true, app)
				end
			end
		end
		T.hideMiniCaptionsOutsideSelection(state)
		T.hideCompactTextOverViewport(state)
	end

	-- Iconos de las traits sobre la carta (trade e historial): no dependen del renderizado 3D del ViewportFrame
	function T.addTraitBadges(st)
		local list = S.currentTraits()
		if #list == 0 then return end
		local parent = st.viewport and st.viewport.Parent
		if not (parent and parent:IsA("GuiObject")) then parent = st.selection end
		if not parent then return end
		local z = (st.viewport and st.viewport.ZIndex or 1) + 6
		local holder = Instance.new("Frame")
		holder.Name = "TraitBadges_LOCAL"
		holder.BackgroundTransparency = 1
		holder.Active = false
		holder.Size = UDim2.new(1, -6, 0.24, 0)
		holder.Position = UDim2.new(0, 3, 0, 3)
		holder.ZIndex = z
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 2)
		layout.Parent = holder
		for i, key in ipairs(list) do
			local td = S.traitsData and S.traitsData[key] or {}
			local item
			if type(td.Icon) == "string" and td.Icon ~= "" then
				item = Instance.new("ImageLabel")
				item.Image = td.Icon
				item.BackgroundTransparency = 1
			else
				item = Instance.new("TextLabel")
				item.Text = string.sub(tostring(td.Display or key), 1, 2)
				item.Font = Enum.Font.GothamBold
				item.TextScaled = true
				item.TextColor3 = WHITE
				item.BackgroundColor3 = typeof(td.Color) == "Color3" and td.Color or Color3.fromRGB(60, 60, 60)
				item.BackgroundTransparency = 0.2
			end
			item.Name = "Trait_" .. key
			item.LayoutOrder = i
			item.BorderSizePixel = 0
			item.Active = false
			item.ZIndex = z
			item.Size = UDim2.fromScale(0, 1)
			local ar = Instance.new("UIAspectRatioConstraint")
			ar.AspectRatio = 1
			ar.DominantAxis = Enum.DominantAxis.Height
			ar.Parent = item
			item.Parent = holder
		end
		holder.Parent = parent
		st.badges = holder
	end

	local TRADE_LIFT = {
		["Tacorita Bicicleta"] = 0.5, ["W or L"] = 0.5, ["25"] = 0.5, ["Cocoa Assassino"] = 0.5,
		["Los Jolly Combinasionas"] = 0.5, ["Bunny Bunny Bunny Sahur"] = 0.5, ["S'more Serat"] = 0.5,
		["Boppin Bunny"] = 0.65, ["Queen Bee"] = 0.4,
	}

	-- Misma camara que el juego (fov 50, zoom propio de cada brainrot, holgura 0.7) usando su caja y su zoom
	function T.nativeFitCam(st, cam)
		local SA, model = S.SA, st.clone
		if not (SA and model and type(SA.GetBoundingBox) == "function" and type(SA.GetZoom) == "function") then return false end
		local key = S.selectedKey
		local ok, _, size = pcall(function() return SA:GetBoundingBox(key, model) end)
		if not ok or typeof(size) ~= "Vector3" then return false end
		local okZ, zoom = pcall(function() return SA:GetZoom(key, 0.75) end)
		if not okZ or type(zoom) ~= "number" then return false end
		local focus = model:GetPivot()
		if TRADE_LIFT[key] then
			focus = focus + Vector3.new(0, size.Y * TRADE_LIFT[key], 0)
		elseif model.PrimaryPart then
			focus = model.PrimaryPart.CFrame
		end
		if key == "Tosto Dino" then focus = focus * CFrame.new(0, 0, -1.75) end
		local mx = math.max(size.X, size.Y, size.Z)
		local dist = mx * 0.5 / math.tan(math.rad(25)) * zoom + mx * 0.7
		local theta = math.rad(S.angle)
		local ray = Vector3.new(-math.sin(theta), 0.12, math.cos(theta)).Unit
		cam.FieldOfView = 50
		cam.CFrame = CFrame.lookAt(focus.Position + ray * dist, focus.Position)
		return true
	end

	function T.updateTradeCamera(st)
		local vp, model = st.viewport, st.clone
		if not (vp and vp.Parent and model and model.Parent) then return end
		local cam = vp.CurrentCamera
		if not cam then return end
		if T.nativeFitCam(st, cam) then return end
		local bc, sz
		if st.baseBox then bc, sz = st.baseBox[1], st.baseBox[2] else bc, sz = model:GetBoundingBox() end
		local fov = 50
		cam.FieldOfView = fov
		local theta = math.rad(S.angle)
		local ray = Vector3.new(-math.sin(theta), 0.12, math.cos(theta)).Unit
		local look = CFrame.lookAt(bc.Position + ray * 10, bc.Position)
		local right, up = look.RightVector, look.UpVector
		local width = math.abs(right.X) * sz.X + math.abs(right.Y) * sz.Y + math.abs(right.Z) * sz.Z
		local height = math.abs(up.X) * sz.X + math.abs(up.Y) * sz.Y + math.abs(up.Z) * sz.Z
		local aspect = math.max(0.65, vp.AbsoluteSize.X / math.max(1, vp.AbsoluteSize.Y))
		local tan = math.tan(math.rad(fov / 2))
		local distance = math.max(height / (2 * tan * 0.68), width / (2 * tan * aspect * 0.83)) + sz.Magnitude * 0.10
		cam.CFrame = CFrame.lookAt(bc.Position + ray * distance, bc.Position)
	end

	function T.resolveViewport(selection)
		local spacer = selection:FindFirstChild("Spacer")
		if spacer then
			local title = spacer:FindFirstChild("Title")
			local vp = spacer:FindFirstChild("ViewportFrame")
			local wm = vp and vp:FindFirstChildWhichIsA("WorldModel")
			if title and title:IsA("TextLabel") and vp and vp:IsA("ViewportFrame") and wm then
				return spacer, title, vp, wm
			end
		end
		local bestLabel, bestVp, bestWm
		local descendants = selection:GetDescendants()
		for _, d in ipairs(descendants) do
			if d:IsA("ViewportFrame") then
				local world = d:FindFirstChildWhichIsA("WorldModel")
				if world and world:FindFirstChild(FROM) then
					bestVp, bestWm = d, world
					break
				end
			end
		end
		if bestVp then
			for _, d in ipairs(descendants) do
				if d:IsA("TextLabel") and (U.same(d.Text, FROM) or U.same(d.Text, TO) or U.contains(d.Text, "Elefante de fresa")) then
					bestLabel = d
					break
				end
			end
		end
		if bestLabel and bestVp and bestWm then return selection, bestLabel, bestVp, bestWm end
		return nil
	end

	function T.tradeCardSide(node)
		local p = node
		while p and p ~= PG do
			local n = U.lower(p.Name)
			local side = nil
			if n == "your" or n == "yours" or n == "you" or n == "mine" or n == "my" or n:find("your", 1, true) == 1 or n:find("myoffer", 1, true) == 1 then
				side = "your"
			elseif n == "other" or n == "their" or n == "theirs" or n == "partner" or n:find("other", 1, true) == 1 then
				side = "other"
			end
			if side then
				local parent = p.Parent
				while parent and parent ~= PG do
					if parent:IsA("ScreenGui") then
						local guiName = U.lower(parent.Name)
						if (guiName:find("trade", 1, true) or guiName:find("confirm", 1, true) or guiName:find("accept", 1, true))
							and not guiName:find("plaza", 1, true) and not guiName:find("browser", 1, true) then
							return side
						end
						return nil
					end
					parent = parent.Parent
				end
				return nil
			end
			p = p.Parent
		end
		return nil
	end

	-- Verifica si una carta del trade puede mostrarse como elefante segun el lado y el alias/lista:
	-- - "your": siempre permitido.
	-- - "other": solo permitido si el jugador del trade esta en REAL_TARGETS (incluyendo con alias aplicado).
	-- Carta dentro de una fila abierta del historial: el lado "Other" cuenta si esa persona esta en REAL_TARGETS
	function T.historyOtherIsTarget(node)
		if not (node and node:FindFirstAncestor("History")) then return false end
		local p, other = node, nil
		while p and p ~= PG do
			if p.Name == "Other" and p.Parent and p.Parent.Name == "Btn" then
				other = p
				break
			end
			p = p.Parent
		end
		if not other then return false end
		local lbl = other:FindFirstChild("Label")
		if not (lbl and lbl:IsA("TextLabel")) then return false end
		local real = S.histRealName and S.histRealName[lbl]
		if not real then
			local lt = tostring(lbl.Text):gsub("<.->", "")
			real = lt:match("^@?([%w_]+)")
		end
		return real ~= nil and AliasModule.isRealTargetName(real)
	end

	function T.isSideAllowedForElephant(side, node)
		if side == "your" then return true end
		if side == "other" then
			if AliasModule.isOtherParticipantInRealTargets() then return true end
			return node ~= nil and T.historyOtherIsTarget(node)
		end
		return false
	end

	function T.isTradeScreen(screen)
		if not screen:IsA("ScreenGui") then return false end
		local n = U.lower(screen.Name)
		if n:find("plaza", 1, true) or n:find("browser", 1, true) or n:find("shop", 1, true) then return false end
		return n:find("trade", 1, true) ~= nil or n:find("confirm", 1, true) ~= nil or n:find("accept", 1, true) ~= nil
	end

	function T.cardFromLabel(label)
		local a = label.Parent
		for _ = 1, 9 do
			if not a or a == PG then break end
			if a:IsA("GuiObject") and a.Name:match("^Selection_Brainrot") and T.tradeCardSide(a) then return a end
			a = a.Parent
		end
		a = label.Parent
		for _ = 1, 9 do
			if not a or a == PG then break end
			if a:IsA("GuiObject") and T.tradeCardSide(a) then
				local _, title, vp, wm = T.resolveViewport(a)
				if title == label and vp and wm then return a end
			end
			a = a.Parent
		end
		return nil
	end

	function T.cardFromViewport(vp)
		local wm = vp:FindFirstChildWhichIsA("WorldModel")
		if not wm or not wm:FindFirstChild(FROM) then return nil end
		local a = vp.Parent
		for _ = 1, 9 do
			if not a or a == PG then break end
			if a:IsA("GuiObject") and a.Name:match("^Selection_Brainrot") and T.tradeCardSide(a) then return a end
			a = a.Parent
		end
		a = vp.Parent
		for _ = 1, 9 do
			if not a or a == PG then break end
			if a:IsA("GuiObject") and T.tradeCardSide(a) then
				local _, title, usedViewport = T.resolveViewport(a)
				if title and usedViewport == vp then return a end
			end
			a = a.Parent
		end
		return nil
	end

	function T.applyPopupText(label, newValue, color)
		if not S.hoverLabels[label] then S.hoverLabels[label] = {label.Text, label.TextColor3} end
		label.Text = newValue
		if color then label.TextColor3 = color end
	end

	function T.restorePopup()
		for label, old in pairs(S.hoverLabels) do
			if label.Parent then
				label.Text, label.TextColor3 = old[1], old[2]
				if old[3] then
					-- vuelve el gradiente original de la rareza del popup
					for _, g in ipairs(label:GetChildren()) do
						if g:IsA("UIGradient") then g:Destroy() end
					end
					for _, g in ipairs(old[3]) do g.Parent = label end
				end
			end
		end
		table.clear(S.hoverLabels)
		if S.hoverVis then
			for obj, vis in pairs(S.hoverVis) do
				if obj.Parent then obj.Visible = vis end
			end
			table.clear(S.hoverVis)
		end
	end

	-- Rareza con el mismo estilo que le da el juego: con GradientPreset va en blanco + Gradients.apply, si no, su color
	function T.applyPopupRarity(label)
		local rec = S.hoverLabels[label]
		if not rec then
			local saved = {}
			for _, g in ipairs(label:GetChildren()) do
				if g:IsA("UIGradient") then saved[#saved + 1] = g:Clone() end
			end
			rec = {label.Text, label.TextColor3, saved}
			S.hoverLabels[label] = rec
		end
		if rec.rarity == RARITY_TEXT and label.Text == RARITY_TEXT then return end
		rec.rarity = RARITY_TEXT
		label.Text = RARITY_TEXT
		for _, g in ipairs(label:GetChildren()) do
			if g:IsA("UIGradient") then g:Destroy() end
		end
		local rar = S.raritiesData and S.raritiesData[RARITY_TEXT]
		if rar and rar.GradientPreset and S.Gradients and type(S.Gradients.apply) == "function" then
			label.TextColor3 = WHITE
			pcall(function() S.Gradients.apply(label, rar.GradientPreset) end)
		else
			label.TextColor3 = RARITY_COLOR
		end
	end

	function T.updateNativePopup()
		if not S.hoverCard or S.editingPopup then return end
		local popup = T.indexPopup()
		if not popup then return end
		S.editingPopup = true
		local title = T.popupTitle(popup)
		local infos = popup:FindFirstChild("Infos")
		local rarity = infos and infos:FindFirstChild("Rarity")
		local cps = infos and infos:FindFirstChild("Cps")
		local exists = infos and infos:FindFirstChild("Exists")
		local existsLabel = exists and exists:FindFirstChild("Label")
		if title and title:IsA("TextLabel") then T.applyPopupText(title, TO) end
		if rarity and rarity:IsA("TextLabel") then T.applyPopupRarity(rarity) end
		if cps and cps:IsA("TextLabel") then T.applyPopupText(cps, INCOME) end
		if existsLabel and existsLabel:IsA("TextLabel") then
			S.hoverVis = S.hoverVis or {}
			if exists:IsA("GuiObject") and S.hoverVis[exists] == nil then S.hoverVis[exists] = exists.Visible end
			if S.cachedCount then
				T.applyPopupText(existsLabel, S.cachedCount .. " Exist")
				if exists:IsA("GuiObject") then exists.Visible = true end
			elseif exists:IsA("GuiObject") then
				-- brainrot sin contador de existencias: no aparece ningun texto de existencias (nunca el del Noobini)
				exists.Visible = false
			end
		end
		S.editingPopup = false
	end

	-- Carta visual mas cercana al mouse (cubre el caso en que el juego muestra su popup sin disparar MouseEnter de la carta)
	function T.cardNearMouse()
		local mouse = UserInputService:GetMouseLocation()
		local inset = game:GetService("GuiService"):GetGuiInset()
		local best, bestD
		for selection in pairs(S.tradeCards) do
			if selection.Parent then
				local pos, size = selection.AbsolutePosition, selection.AbsoluteSize
				for _, mp in ipairs({mouse, mouse - inset}) do
					local dx = math.max(pos.X - mp.X, 0, mp.X - (pos.X + size.X))
					local dy = math.max(pos.Y - mp.Y, 0, mp.Y - (pos.Y + size.Y))
					local d = math.sqrt(dx * dx + dy * dy)
					if not bestD or d < bestD then best, bestD = selection, d end
				end
			end
		end
		return best, bestD
	end

	-- Si el popup nativo muestra al Noobini real y el mouse esta junto a una carta visual, se trata como hover de esa carta
	function T.adoptVirtualHover()
		if S.hoverCard or S.editingPopup or next(S.tradeCards) == nil then return end
		local popup = T.indexPopup()
		local title = popup and popup.Visible and T.popupTitle(popup)
		if not title or not U.contains(title.Text, FROM) then return end
		local card, dist = T.cardNearMouse()
		local st = card and S.tradeCards[card]
		if not st or dist > 90 then return end
		S.hoverCard = card
		S.virtualHover = true
		T.recolorTradeLabels(st)
		T.updateNativePopup()
	end

	function T.checkVirtualHover()
		if not S.virtualHover then return end
		local popup = T.indexPopup()
		local card, dist = T.cardNearMouse()
		if not (popup and popup.Visible) or card ~= S.hoverCard or (dist or 1e9) > 140 then
			local st = S.hoverCard and S.tradeCards[S.hoverCard]
			S.hoverCard = nil
			S.virtualHover = nil
			T.restorePopup()
			if st then T.recolorTradeLabels(st) end
		end
	end

	local function dropPopupLabel(obj)
		local hook = S.popupHooks[obj]
		if hook then hook:Disconnect(); S.popupHooks[obj] = nil end
	end

	function T.watchNativePopup()
		local p = T.indexPopup()
		if S.popupIndex and S.popupIndex.root ~= p then
			for _, hook in pairs(S.popupHooks) do hook:Disconnect() end
			table.clear(S.popupHooks)
		end
		local idx = U.indexed("popupIndex", p, classifyText)
		if not idx then return end
		idx.onRemove = dropPopupLabel
		for _, d in ipairs(idx:items("labels")) do
			if d:IsA("TextLabel") and not S.popupHooks[d] then
				S.popupHooks[d] = d:GetPropertyChangedSignal("Text"):Connect(function()
					if not S.alive then return end
					if S.hoverCard and not S.editingPopup then
						task.defer(T.updateNativePopup)
					else
						task.defer(function()
							pcall(T.adoptVirtualHover)
							T.scrapeCountFromOriginalIndex()
						end)
					end
				end)
			end
		end
	end

	function T.restoreCard(st, stale)
		if not st then return end
		if st.labelIndex then st.labelIndex:close(); st.labelIndex = nil end
		if st.enter then st.enter:Disconnect() end
		if st.leave then st.leave:Disconnect() end
		if st.modelAdded then st.modelAdded:Disconnect() end
		if st.titleChanged then st.titleChanged:Disconnect() end
		if st.viewportChanged then st.viewportChanged:Disconnect() end
		if S.hoverCard == st.selection then S.hoverCard = nil; S.virtualHover = nil; T.restorePopup() end
		for label, saved in pairs(st.duplicateCaptions or {}) do
			for _, connection in ipairs(saved.connections or {}) do connection:Disconnect() end
			if label.Parent then
				label.Visible = saved.originalVisible
				label.TextTransparency = saved.originalTransparency
				label.TextStrokeTransparency = saved.originalStroke
			end
		end
		if st.notice then st.notice:Destroy() end
		if st.badges then pcall(function() st.badges:Destroy() end); st.badges = nil end
		if st.traitCleanup then runCleanup(st.traitCleanup); st.traitCleanup = nil end
		if st.clone then st.clone:Destroy() end
		if not stale and st.worldModel and st.worldModel.Parent then
			for _, model in ipairs(st.originalModels or {}) do
				if model and not model.Parent then pcall(function() model.Parent = st.worldModel end) end
			end
		end
		if st.viewport and st.viewport.Parent and st.camera then
			local cam = st.viewport.CurrentCamera
			if cam then cam.CFrame, cam.FieldOfView = st.camera[1], st.camera[2] end
		end
		if not stale then
			for label in pairs(st.texts or {}) do
				T.restoreSinglePersistentTradeLabel(label)
			end
			for label, original in pairs(st.texts or {}) do
				if label.Parent then label.Text, label.TextColor3 = original[1], original[2] end
			end
		end
	end

	function T.applyCard(selection)
		local side = T.tradeCardSide(selection)
		if not side or not T.isSideAllowedForElephant(side, selection) or S.tradeCards[selection] then return end
		local _, title, vp, wm = T.resolveViewport(selection)
		if not title or not (U.same(title.Text, FROM) or U.same(title.Text, TO) or U.contains(title.Text, "Elefante de fresa")) then return end
		-- Un mismo viewport nunca recibe dos clones (varias "cartas" candidatas pueden apuntar al mismo ViewportFrame)
		for _, other in pairs(S.tradeCards) do
			if other.worldModel == wm or other.viewport == vp then return end
		end
		if wm:FindFirstChild("BrainrotVisual_LOCAL") then return end
		local orig = wm:FindFirstChild(FROM)
		if not (orig and orig:IsA("Model")) then return end
		local clone, rigged = M.makeModel()
		if not clone then return end
		local st = {
			selection = selection, title = title, viewport = vp, worldModel = wm,
			originalModels = {}, texts = {}, duplicateCaptions = {}, clone = clone, side = side,
		}
		local cam = vp.CurrentCamera
		if cam then st.camera = {cam.CFrame, cam.FieldOfView} end
		clone:PivotTo(orig:GetPivot())
		for _, item in ipairs(wm:GetChildren()) do
			if item:IsA("Model") and (item.Name == FROM or item == orig) then
				st.originalModels[#st.originalModels + 1] = item
				item.Parent = nil
			end
		end
		clone.Parent = wm
		T.suppress3dNameTags(clone)
		if #S.currentTraits() > 0 then
			-- Camara calculada ANTES de las traits (igual que el juego/visualajeno): sus piezas inflarian la caja
			local okB, bcf, bsz = pcall(function() local a, b = clone:GetBoundingBox() return a, b end)
			if okB then st.baseBox = {bcf, bsz} end
		end
		st.traitCleanup = M.applyTraits(clone, true)
		T.addTraitBadges(st)
		S.tradeCards[selection] = st
		M.playIdle(clone, rigged)
		T.recolorTradeLabels(st)
		T.updateTradeCamera(st)
		st.modelAdded = wm.ChildAdded:Connect(function(child)
			if not S.alive or not st.selection.Parent then return end
			if child:IsA("Model") and child ~= st.clone and child.Name == FROM then
				st.originalModels[#st.originalModels + 1] = child
				child.Parent = nil
				if st.clone and not st.clone.Parent then st.clone.Parent = wm end
				T.updateTradeCamera(st)
			end
		end)
		local settingTitle = false
		st.titleChanged = title:GetPropertyChangedSignal("Text"):Connect(function()
			if not S.alive or settingTitle then return end
			if U.same(title.Text, FROM) then
				settingTitle = true
				T.setTradeText(st, title, TO, WHITE)
				settingTitle = false
			end
		end)
		st.viewportChanged = vp:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			if S.alive then
				task.defer(function()
					if S.alive and S.tradeCards[selection] == st then T.updateTradeCamera(st) end
				end)
			end
		end)
		st.enter = selection.MouseEnter:Connect(function()
			S.hoverCard = selection
			S.virtualHover = nil
			T.recolorTradeLabels(st)
			T.updateNativePopup()
		end)
		st.leave = selection.MouseLeave:Connect(function()
			if S.hoverCard == selection then S.hoverCard = nil; T.restorePopup() end
			T.recolorTradeLabels(st)
		end)
	end

	-- applyCard necesita un WorldModel con el modelo original. Las cartas activas se
	-- revisan siempre, aunque ya no quede ningun original pendiente en esa pantalla.
	local function hasOriginalCard(idx)
		for _, vp in ipairs(idx:items("viewports")) do
			local wm = vp:FindFirstChildWhichIsA("WorldModel")
			if wm and wm:FindFirstChild(FROM) then return true end
		end
		return false
	end

	function T.refreshCards()
		for selection, st in pairs(S.tradeCards) do
			local currentSide = T.tradeCardSide(selection)
			local notAllowed = currentSide == nil or not T.isSideAllowedForElephant(currentSide, selection)
			local missing = not selection.Parent or not st.viewport.Parent or not st.worldModel.Parent or not st.title.Parent
			if notAllowed or missing then
				T.restoreCard(st, missing)
				S.tradeCards[selection] = nil
			elseif not (U.same(st.title.Text, TO) or U.same(st.title.Text, FROM) or U.contains(st.title.Text, "Elefante de fresa")) then
				T.restoreCard(st, true)
				S.tradeCards[selection] = nil
			else
				T.recolorTradeLabels(st)
				for _, child in ipairs(st.worldModel:GetChildren()) do
					if child:IsA("Model") and child ~= st.clone and child.Name == FROM then
						st.originalModels[#st.originalModels + 1] = child
						child.Parent = nil
					end
				end
			end
		end
		local discovered = {}
		local function consider(d)
			local candidate
			if d:IsA("GuiObject") and d.Name:match("^Selection_Brainrot") and T.tradeCardSide(d) then
				candidate = d
			elseif d:IsA("TextLabel") and (U.same(d.Text, FROM) or U.same(d.Text, TO) or U.contains(d.Text, "Elefante de fresa")) then
				candidate = T.cardFromLabel(d)
			elseif d:IsA("ViewportFrame") then
				candidate = T.cardFromViewport(d)
			end
			if candidate and not discovered[candidate] then
				local cSide = T.tradeCardSide(candidate)
				if cSide and T.isSideAllowedForElephant(cSide, candidate) then
					discovered[candidate] = true
				end
			end
		end
		for _, screen in ipairs(PG:GetChildren()) do
			if T.isTradeScreen(screen) then
				local idx = S.tradeRoots[screen]
				if not idx then
					for _, d in ipairs(screen:GetDescendants()) do consider(d) end
				elseif hasOriginalCard(idx) then
					for _, d in ipairs(idx:items("gui")) do consider(d) end
					for _, d in ipairs(idx:items("labels")) do consider(d) end
					for _, d in ipairs(idx:items("viewports")) do consider(d) end
				end
			end
		end
		for selection in pairs(discovered) do
			if not S.tradeCards[selection] then pcall(T.applyCard, selection) end
		end
		T.enforceAllPersistentTradeLabels()
	end

	function T.restoreTrades()
		for selection, st in pairs(S.tradeCards) do
			T.restoreCard(st)
			S.tradeCards[selection] = nil
		end
		T.restorePersistentTradeLabels()
		T.restorePopup()
	end

	function T.armPostTradeBaseCapture(reason)
		local now = os.clock()
		S.postTradeUntil = now + 10
		if (now - S.lastPostTradeCapture) < 0.35 then return end
		S.lastPostTradeCapture = now
		local targetPlot = B.ownPlotCandidate()
		local plots = workspace:FindFirstChild("Plots")
		local candidatePlots = {}
		if targetPlot then candidatePlots[#candidatePlots + 1] = targetPlot end
		for _, st in pairs(S.bases) do
			if st.plot and st.plot.Parent then
				local dup = false
				for _, p in ipairs(candidatePlots) do if p == st.plot then dup = true; break end end
				if not dup then candidatePlots[#candidatePlots + 1] = st.plot end
			end
		end
		if #candidatePlots == 0 and plots then
			for _, p in ipairs(plots:GetChildren()) do candidatePlots[#candidatePlots + 1] = p end
		end
		local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		local pos = hrp and hrp.Position or nil
		local expiresAt = now + 10
		for _, pl in ipairs(candidatePlots) do
			local known = B.snapshotNoobinis(pl)
			for m in pairs(S.bases) do known[m] = true end
			S.pendingRelocations[#S.pendingRelocations + 1] = {
				plot = pl, known = known, oldModel = nil, playerPos = pos, expires = expiresAt, fromTrade = true,
			}
		end
		U.output("TRADE: " .. tostring(reason) .. " -> captura activa en base")
	end

	function T.syncTradeAcceptanceWatcher()
		if S.wasTargetTradeOpen then
			S.wasTargetTradeOpen = false
			T.armPostTradeBaseCapture("trade completado")
		end
	end

	function T.sweepNow()
		if not S.alive or S.sweeping then return end
		local now = os.clock()
		if (now - S.lastSweepClock) < 0.02 then return end
		S.lastSweepClock = now
		S.sweeping = true
		T.syncTradeAcceptanceWatcher()
		if S.autoTrade then pcall(T.refreshCards) end
		S.sweeping = false
	end

	function T.sweepSoon()
		if not S.alive or S.queued then return end
		S.queued = true
		task.defer(function()
			S.queued = false
			T.sweepNow()
		end)
	end

	function T.watchTitle(t)
		if S.tradeWatches[t] or not t:IsA("TextLabel") then return end
		if t.Name ~= "Title" and not U.same(t.Text, FROM) then return end
		S.tradeWatches[t] = t:GetPropertyChangedSignal("Text"):Connect(function()
			if S.alive and S.autoTrade then T.sweepNow() end
		end)
	end

	function T.dropTradeScreen(screen)
		local idx = S.tradeRoots[screen]
		if not idx then return end
		S.tradeRoots[screen] = nil
		for _, obj in ipairs(idx:items("labels")) do
			local c = S.tradeWatches[obj]
			if c then c:Disconnect(); S.tradeWatches[obj] = nil end
		end
		idx:close()
	end

	function T.watchTradeScreen(screen)
		if S.tradeRoots[screen] or not T.isTradeScreen(screen) then return end
		local idx = indexTree(screen, classifyTrade)
		S.tradeRoots[screen] = idx
		for _, obj in ipairs(idx:items("labels")) do T.watchTitle(obj) end
		idx.onAdd = function(obj)
			if not S.alive then return end
			if obj:IsA("TextLabel") then T.watchTitle(obj) end
			if obj:IsA("Model") and obj.Name == FROM and obj.Parent and obj.Parent:IsA("WorldModel") then
				local selection = T.cardFromViewport(obj.Parent.Parent)
				if selection and not S.tradeCards[selection] and S.autoTrade then
					local side = T.tradeCardSide(selection)
					if side and T.isSideAllowedForElephant(side, selection) then
						pcall(T.applyCard, selection)
						return
					end
				end
			end
			if obj:IsA("ViewportFrame") or obj:IsA("WorldModel") or obj:IsA("Model") or obj:IsA("TextLabel")
				or (obj:IsA("GuiObject") and obj.Name:match("^Selection_Brainrot")) then
				T.sweepSoon()
			end
		end
		idx.onRemove = function(obj)
			if not S.alive then return end
			local c = S.tradeWatches[obj]
			if c then c:Disconnect(); S.tradeWatches[obj] = nil end
			if obj:IsA("GuiObject") or obj:IsA("WorldModel") then
				if S.wasTargetTradeOpen then T.armPostTradeBaseCapture("cierre de ventana de trade") end
				T.sweepSoon()
			end
		end
		T.sweepNow()
	end

	local C = {}
	function C.parseCashAmount(txt)
		local value, suffix = tostring(txt or ""):match("^%s*%$%s*([%d%.,]+)%s*([KkMmBbTt]?)%s*$")
		if not value then return nil end
		local n = tonumber((value:gsub(",", "")))
		if not n then return nil end
		local multi = ({K = 1e3, M = 1e6, B = 1e9, T = 1e12})[suffix:upper()] or 1
		return n * multi
	end

	function C.isSelectedCashPad(gui)
		if not (gui and gui.Parent and gui:IsA("SurfaceGui") and gui.Name == "CashPad") then return false end
		local part = gui.Adornee or gui.Parent
		if not (part and part:IsA("BasePart")) then return false end
		local pos = part.Position
		for target in pairs(S.bases) do
			if target and target.Parent then
				local cf = U.pose(target)
				if cf then
					local dx, dz = pos.X - cf.Position.X, pos.Z - cf.Position.Z
					local horizontal = math.sqrt(dx * dx + dz * dz)
					if horizontal >= 3.0 and horizontal <= 6.35 and math.abs(pos.Y - cf.Position.Y) <= 8 then
						return true
					end
				end
			end
		end
		return false
	end

	function C.showCashAmount(rec)
		local label = rec.label
		if not label.Parent or rec.writing then return end
		local elapsedSeconds = math.floor(math.max(0, os.clock() - rec.startedAt))
		local trillions = S.cashStartT + elapsedSeconds
		local desired = trillions == 0 and "$0" or ("$" .. tostring(trillions) .. "T")
		rec.fake = desired
		if label.Text ~= desired then
			rec.writing = true
			label.Text = desired
			rec.writing = false
		end
	end

	-- Etiqueta "(Offline Cash: $X)" del CashPad: floor(segundos fuera) * generacion del brainrot elegido, con el
	-- mismo texto que usa el juego (por eso Roblox lo sigue traduciendo). Sin dato guardado se deja el del juego.
	function C.refreshOffline(rec)
		local off = rec.offLabel
		if not (off and off.Parent and rec.offReal) then return end
		if (S.offlineSec or 0) >= 1 and S.curGen then
			local amount = math.floor(S.offlineSec) * S.curGen
			local txt = '(Offline Cash: <font color="#73ff00">$' .. S.fmtNum(amount) .. '</font>)'
			rec.offFake = txt
			rec.offApplied = true
			rec.offWriting = true
			if off.Text ~= txt then off.Text = txt end
			if not off.Visible then off.Visible = true end
			rec.offWriting = false
		elseif rec.offApplied then
			rec.offApplied = false
			rec.offFake = nil
			rec.offWriting = true
			off.Text = rec.offReal.text
			off.Visible = rec.offReal.visible
			rec.offWriting = false
		end
	end
	S.onTextsChanged = function()
		for _, rec in pairs(S.cashDisplays) do C.refreshOffline(rec) end
	end

	function C.restoreCashRecord(label, rec)
		if rec.offConns then
			for _, c in ipairs(rec.offConns) do pcall(function() c:Disconnect() end) end
			rec.offConns = nil
		end
		if rec.offApplied and rec.offLabel and rec.offLabel.Parent and rec.offReal then
			rec.offApplied = false
			rec.offLabel.Text = rec.offReal.text
			rec.offLabel.Visible = rec.offReal.visible
		end
		if rec.changed then rec.changed:Disconnect() end
		if rec.destroyed then rec.destroyed:Disconnect() end
		if label.Parent then
			rec.writing = true
			label.Text = rec.realText
			rec.writing = false
		end
		S.cashDisplays[label] = nil
	end

	function C.restoreCashDisplays()
		for label, rec in pairs(S.cashDisplays) do C.restoreCashRecord(label, rec) end
	end

	function C.watchCashPad(gui)
		if not C.isSelectedCashPad(gui) then return end
		local label = gui:FindFirstChild("CollectAmount")
		if not (label and label:IsA("TextLabel")) or S.cashDisplays[label] then return end
		local initialAmount = C.parseCashAmount(label.Text)
		if initialAmount == nil then return end
		local rec = {
			label = label, gui = gui, realText = label.Text, lastReal = initialAmount,
			startedAt = os.clock(), fake = "$0", writing = false,
		}
		S.cashDisplays[label] = rec
		rec.changed = label:GetPropertyChangedSignal("Text"):Connect(function()
			if not S.alive or rec.writing or not label.Parent then return end
			local txt = label.Text
			if txt == rec.fake then return end
			local newReal = C.parseCashAmount(txt)
			if newReal ~= nil then
				rec.realText = txt
				if newReal < rec.lastReal - 0.001 then
					rec.startedAt = os.clock()
					-- al recoger se cobra tambien el dinero sin conexion pendiente (igual que en visualajeno)
					if (S.offlineSec or 0) > 0 then
						S.offlineSec = 0
						S.saveOffline()
						S.onTextsChanged()
					end
				end
				rec.lastReal = newReal
			end
			C.showCashAmount(rec)
		end)
		rec.destroyed = label.Destroying:Connect(function()
			if rec.changed then rec.changed:Disconnect() end
			S.cashDisplays[label] = nil
		end)
		local off = gui:FindFirstChild("Offline")
		if off and off:IsA("TextLabel") then
			rec.offLabel = off
			rec.offReal = {text = off.Text, visible = off.Visible}
			rec.offConns = {
				off:GetPropertyChangedSignal("Text"):Connect(function()
					if not S.alive or rec.offWriting or not off.Parent then return end
					if rec.offApplied and off.Text == rec.offFake then return end
					rec.offReal.text = off.Text
					C.refreshOffline(rec)
				end),
				off:GetPropertyChangedSignal("Visible"):Connect(function()
					if not S.alive or rec.offWriting or not off.Parent then return end
					if rec.offApplied and off.Visible then return end
					rec.offReal.visible = off.Visible
					C.refreshOffline(rec)
				end),
			}
			C.refreshOffline(rec)
		end
		C.showCashAmount(rec)
		U.output("CASH PAD: $0 inicial; +$1T por segundo (solo visual)")
	end

	function C.refreshCashPads()
		for label, rec in pairs(S.cashDisplays) do
			if not label.Parent or not C.isSelectedCashPad(rec.gui) then
				C.restoreCashRecord(label, rec)
			end
		end
		if not next(S.bases) then return end
		local debris = workspace:FindFirstChild("Debris")
		if not debris then return end
		for _, gui in ipairs(U.indexed("debrisIndex", debris, classifyWorldGui):items("gui")) do
			local plate = gui.Parent
			if gui.Name == "CashPad" and plate and plate.Parent == debris and plate:IsA("BasePart")
				and plate:FindFirstChild("CashPad") == gui then
				C.watchCashPad(gui)
			end
		end
	end

	function B.applyBase(silent)
		S.pendingRelocations.autoEnabled = true
		S.pendingRelocations.autoNextScan = 0
		local target = B.findBase()
		if not target then
			if not silent then U.output("BASE: no encuentro Noobini dentro de Plots") end
			return false
		end
		if S.bases[target] then
			if not silent then U.output("BASE: ya aplicada") end
			return true
		end
		local st = M.createWorldVisual(target)
		if st then
			st.plot = B.plotOfModel(target)
			st.knownAtSelection = B.snapshotNoobinis(st.plot)
			S.bases[target] = st
			B.watchBaseDetachment(st)
			U.output("BASE: modelo y Idle OK. Seguimiento de reubicacion activado")
			return true
		end
		if not silent then U.output("BASE: no se pudo clonar") end
		return false
	end

	function B.applyBaseFull(silent)
		if B.applyBase(silent) then
			O.updateOverheads()
			P.scanSellPrompts()
			C.refreshCashPads()
		end
	end

	function B.relocationRequestFor(model)
		if not (model and model:IsA("Model") and model.Name == FROM) then return nil end
		local currentPlot = B.plotOfModel(model)
		if not currentPlot then return nil end
		for _, req in ipairs(S.pendingRelocations) do
			if req.plot == currentPlot and not req.known[model]
				and req.oldModel ~= model and not S.bases[model] and os.clock() <= req.expires then
				return req
			end
		end
		return nil
	end

	local function prehidePart(rec, part)
		if part:IsA("BasePart") and rec.originalTransparency[part] == nil then
			rec.originalTransparency[part] = part.LocalTransparencyModifier
			part.LocalTransparencyModifier = 1
		end
	end

	function B.prehideNewModel(model, added)
		if not B.relocationRequestFor(model) then return nil end
		local rec = S.prehiddenRelocations[model]
		if not rec then
			rec = {originalTransparency = {}}
			S.prehiddenRelocations[model] = rec
			for _, part in ipairs(model:GetDescendants()) do prehidePart(rec, part) end
		elseif added then
			prehidePart(rec, added)
		end
		return rec
	end

	function B.activateCandidateModel(candidate, plot, reqIndex)
		if not candidate or not candidate.Parent or S.bases[candidate] then return false end
		local prehidden = S.prehiddenRelocations[candidate]
		local st = M.createWorldVisual(candidate, prehidden and prehidden.originalTransparency)
		if not st then return false end
		B.clearPrehidden(candidate, false)
		local targetPlot = plot or B.plotOfModel(candidate)
		st.plot = targetPlot
		st.knownAtSelection = targetPlot and B.snapshotNoobinis(targetPlot) or {}
		S.bases[candidate] = st
		B.watchBaseDetachment(st)
		if reqIndex and S.pendingRelocations[reqIndex] then table.remove(S.pendingRelocations, reqIndex) end
		if targetPlot then
			for other in pairs(S.prehiddenRelocations) do
				if other ~= candidate and B.plotOfModel(other) == targetPlot then
					local needed = false
					for _, remaining in ipairs(S.pendingRelocations) do
						if remaining.plot == targetPlot and not remaining.known[other] and remaining.oldModel ~= other then
							needed = true
							break
						end
					end
					if not needed then B.clearPrehidden(other, true) end
				end
			end
		end
		U.output("BASE: Noobini actualizado a " .. TO .. " + cartel")
		O.applyOverheadsForTarget(candidate)
		task.delay(0.08, function()
			if S.alive and candidate.Parent and S.bases[candidate] then O.applyOverheadsForTarget(candidate) end
		end)
		P.scanSellPrompts()
		C.refreshCashPads()
		return true
	end

	function B.tryRelocation()
		if #S.pendingRelocations == 0 then return end
		for i = #S.pendingRelocations, 1, -1 do
			local req = S.pendingRelocations[i]
			if os.clock() > req.expires or not req.plot or not req.plot.Parent then
				table.remove(S.pendingRelocations, i)
				for model in pairs(S.prehiddenRelocations) do
					if B.plotOfModel(model) == req.plot then B.clearPrehidden(model, true) end
				end
			else
				for _, obj in ipairs(B.modelsIn(req.plot, req.known)) do
					if obj:IsA("Model") and obj.Name == FROM and not req.known[obj] and not S.bases[obj] then
						if B.activateCandidateModel(obj, req.plot, i) then break end
					end
				end
			end
		end
	end

	function S.pendingRelocations.autoApply(model, verifiedPlot)
		if not S.alive or not S.pendingRelocations.autoEnabled or not model or not model.Parent
			or not model:IsA("Model") or model.Name ~= FROM or S.bases[model] or not U.root(model) then return false end
		local plot = B.plotOfModel(model)
		if not plot or plot ~= (verifiedPlot or B.ownPlotCandidate(true, plot) or B.ownPlotCandidate(false, plot)) then return false end
		for i, req in ipairs(S.pendingRelocations) do
			if req.plot == plot and not req.known[model] and req.oldModel ~= model and os.clock() <= req.expires then
				return B.activateCandidateModel(model, plot, i)
			end
		end
		return B.activateCandidateModel(model, plot)
	end

	function S.pendingRelocations.autoScan()
		if not S.alive or not S.pendingRelocations.autoEnabled then return end
		local now = os.clock()
		if now < (S.pendingRelocations.autoNextScan or 0) then return end
		S.pendingRelocations.autoNextScan = now + 1
		local plot = S.pendingRelocations.autoPlot
		plot = (plot and (B.ownPlotCandidate(true, plot) or B.ownPlotCandidate(false, plot)))
			or B.ownPlotCandidate(true) or B.ownPlotCandidate(false)
		S.pendingRelocations.autoPlot = plot
		if plot then
			for _, obj in ipairs(B.modelsIn(plot, S.bases)) do
				if obj:IsA("Model") and obj.Name == FROM and not S.bases[obj] then
					S.pendingRelocations.autoApply(obj, plot)
				end
			end
		end
		if not next(S.bases) then B.applyBaseFull(true) end
	end

	local function restoreAll()
		S.pendingRelocations.autoEnabled = false
		S.pendingRelocations.autoNextScan = 0
		for i = #S.pendingRelocations, 1, -1 do S.pendingRelocations[i] = nil end
		for model in pairs(S.prehiddenRelocations) do B.clearPrehidden(model, true) end
		C.restoreCashDisplays()
		H.restoreHeld()
		for target, st in pairs(S.bases) do M.restoreWorldVisual(st); S.bases[target] = nil end
		O.restoreOverheads()
		P.restoreSell()
		T.restoreTrades()
	end

	-- Cambia el brainrot que reemplaza visualmente al Noobini Pizzanini (solo Noobini; no spawnea nada).
	local function selectBrainrot(key)
		if not S.alive or type(key) ~= "string" then return false end
		if key == S.selectedKey and S.source then return true end
		local prevKey = S.selectedKey
		local prevSource, prevAnim = S.source, S.idleAnimation
		restoreAll()
		if not S.loadSource(key) then
			S.source, S.idleAnimation = prevSource, prevAnim
			S.applyTexts(prevKey)
			S.pendingRelocations.autoEnabled = true
			S.pendingRelocations.autoNextScan = 0
			B.applyBaseFull(true)
			U.output("SELECTOR: no se pudo cargar " .. key .. "; se mantiene " .. TO)
			return false
		end
		S.applyTexts(key)
		S.saveSelection()
		S.pendingRelocations.autoEnabled = true
		S.pendingRelocations.autoNextScan = 0
		B.applyBaseFull(true)
		if S.autoTrade then T.sweepNow() end
		U.output("SELECTOR: Noobini Pizzanini -> " .. TO .. " | " .. INCOME .. " | " .. RARITY_TEXT)
		return true
	end

	-- Reaplica el aspecto con la seleccion/traits actuales (con retraso para agrupar varios clics)
	local reapplyQueued = false
	local function reapplyVisuals()
		restoreAll()
		S.applyTexts(S.selectedKey)
		S.pendingRelocations.autoEnabled = true
		S.pendingRelocations.autoNextScan = 0
		B.applyBaseFull(true)
		if S.autoTrade then T.sweepNow() end
		U.output("TRAITS: " .. TO .. " | " .. INCOME .. " | " .. tostring(#S.currentTraits()) .. " trait(s)")
		if S.ui and S.ui.refreshTraits then pcall(S.ui.refreshTraits) end
	end
	local function setTraits(list)
		if not S.alive then return end
		local clean = {}
		for _, t in ipairs(list or {}) do
			if S.traitsData and S.traitsData[t] and not table.find(clean, t) then clean[#clean + 1] = t end
		end
		S.traitsByKey[S.selectedKey] = (#clean > 0) and clean or nil
		S.saveSoon()
		if reapplyQueued then return end
		reapplyQueued = true
		task.defer(function()
			reapplyQueued = false
			if S.alive then
				local ok, err = pcall(reapplyVisuals)
				if not ok then U.output("ERROR: " .. tostring(err)) end
			end
		end)
	end

	-- ==================== HISTORIAL VISUAL (solo cliente, solo archivo local) ====================
	-- Registra, cuando el juego avisa "Trade with @x completed", como se vio ese trade (alias + brainrot + traits).
	-- No toca el servidor ni el historial real; solo reescribe visualmente el nombre/foto del alias en la lista del juego.
	local Hist = {entries = {}, pending = nil, open = false, rows = {}, lastCommit = -math.huge, lastScan = 0, conns = {}, orderMap = {}, rowInfo = setmetatable({}, {__mode = "k"}),
		done = setmetatable({}, {__mode = "k"}), lastByUser = {}, seq = 0,
		rowEntry = setmetatable({}, {__mode = "k"}), removed = {}}
	S.histRealName = setmetatable({}, {__mode = "k"})
	Hist.watched = setmetatable({}, {__mode = "k"})
	Hist.fieldHooks = {}
	local MONTHS = {Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12}

	-- Orden cronologico estricto: mas reciente primero (desempate por orden de creacion)
	function Hist.sortEntries()
		table.sort(Hist.entries, function(a, b)
			if a.time ~= b.time then return a.time > b.time end
			return (a.seq or 0) > (b.seq or 0)
		end)
	end

	-- Un mismo trade nunca tiene dos registros: se juntan los del mismo usuario a <=12 s entre si, y los "fantasma"
	-- cuyo usuario es el alias de otro registro cercano. Se conserva el que tenga mas datos visuales.
	function Hist.dedupe()
		local function same(a, b)
			return tostring(a.realUser or ""):lower() == tostring(b.realUser or ""):lower()
				and a.alias == b.alias and a.display == b.display and a.key == b.key
				and (a.yours or 0) == (b.yours or 0) and (a.theirs or 0) == (b.theirs or 0)
				and table.concat(a.traitNames or {}, ",") == table.concat(b.traitNames or {}, ",")
				and math.abs(a.time - b.time) <= 8
		end
		local oldest = {}
		for i = #Hist.entries, 1, -1 do oldest[#oldest + 1] = Hist.entries[i] end
		local kept = {}
		for _, e in ipairs(oldest) do
			local dup = false
			for k = #kept, math.max(1, #kept - 3), -1 do
				if same(kept[k], e) then dup = true; break end
			end
			if not dup then kept[#kept + 1] = e end
		end
		-- registro "fantasma" creado a nombre del alias justo despues del trade real
		local final = {}
		for _, e in ipairs(kept) do
			local ghost = false
			if not e.alias and not e.display then
				local ukey = tostring(e.realUser or ""):lower()
				for _, o in ipairs(kept) do
					if o ~= e and o.alias and o.alias:lower() == ukey and math.abs(o.time - e.time) <= 8 then
						ghost = true
						break
					end
				end
			end
			if not ghost then final[#final + 1] = e end
		end
		local changed = #final ~= #Hist.entries
		Hist.entries = {}
		for i = #final, 1, -1 do Hist.entries[#Hist.entries + 1] = final[i] end
		for i, e in ipairs(Hist.entries) do e.seq = #Hist.entries - i + 1 end
		Hist.seq = #Hist.entries
		return changed
	end

	function Hist.load()
		if type(readfile) ~= "function" then return end
		local ok, data = pcall(function() return HttpService:JSONDecode(readfile(HISTORY_FILE)) end)
		if not ok or type(data) ~= "table" or type(data.entries) ~= "table" then return end
		local seen = {}
		for _, e in ipairs(data.entries) do
			if type(e) == "table" and type(e.id) == "string" and type(e.time) == "number" and not seen[e.id] then
				seen[e.id] = true
				e.traits = type(e.traits) == "table" and e.traits or {}
				e.traitNames = type(e.traitNames) == "table" and e.traitNames or {}
				Hist.entries[#Hist.entries + 1] = e
			end
		end
		Hist.sortEntries()
		if Hist.dedupe() then Hist.saveSoon() end
		while #Hist.entries > HISTORY_MAX do table.remove(Hist.entries) end
	end

	function Hist.save()
		if type(writefile) ~= "function" then return end
		pcall(function()
			writefile(HISTORY_FILE, HttpService:JSONEncode({version = 1, entries = Hist.entries}))
		end)
	end
	local histSavePending = false
	function Hist.saveSoon()
		if histSavePending then return end
		histSavePending = true
		task.delay(0.5, function()
			histSavePending = false
			Hist.save()
		end)
	end

	function Hist.describe(e)
		local who = e.alias and ("@" .. e.alias .. "  (real: @" .. tostring(e.realUser) .. ")") or ("@" .. tostring(e.realUser or "?"))
		local items
		if e.display and e.display ~= "" then
			local tr = (#(e.traitNames or {}) > 0) and ("  •  " .. table.concat(e.traitNames, ", ")) or ""
			items = e.display .. tr .. "  |  " .. tostring(e.income or "") .. "  |  " .. tostring(e.rarity or "")
		else
			items = "(sin brainrot visual)"
		end
		return os.date("%d/%m/%Y %H:%M", e.time) .. "  " .. who .. "\n" .. items
			.. "\nEntregados: " .. tostring(e.yours or 0) .. "  |  Recibidos: " .. tostring(e.theirs or 0)
	end

	-- Foto de la contraparte/estado del trade mientras esta abierto
	function Hist.snapshot()
		local snap = AliasModule.getTradeSnapshot and AliasModule.getTradeSnapshot() or nil
		if not snap then
			Hist.open = false
			return
		end
		if not Hist.open then
			Hist.open = true
			Hist.pending = nil
		end
		local yours, theirs = 0, 0
		for _, st in pairs(S.tradeCards) do
			if st.side == "your" then yours += 1 elseif st.side == "other" then theirs += 1 end
		end
		local old = Hist.pending
		if not snap.isTarget and yours + theirs == 0 and not (old and old.yours + old.theirs > 0) then
			Hist.pending = nil
			return
		end
		local traitNames = {}
		for _, t in ipairs(S.currentTraits()) do
			local td = S.traitsData and S.traitsData[t]
			traitNames[#traitNames + 1] = td and (td.Display or t) or t
		end
		Hist.pending = {
			realUser = snap.realUser or (old and old.realUser),
			alias = snap.alias or (old and old.alias),
			aliasImage = snap.aliasImage or (old and old.aliasImage),
			key = S.selectedKey, display = TO, traits = table.clone(S.currentTraits()), traitNames = traitNames,
			income = INCOME, rarity = RARITY_TEXT,
			yours = math.max(yours, old and old.yours or 0), theirs = math.max(theirs, old and old.theirs or 0),
			lastSeen = os.clock(),
		}
	end

	function Hist.onCompleted(name)
		local now = os.clock()
		if now - Hist.lastCommit < 2 then return end
		local p = Hist.pending
		if not p or now - p.lastSeen > 45 or (p.realUser and p.realUser:lower() ~= tostring(name):lower()) then
			-- Trade normal (sin alias ni brainrots visuales): se guarda igual, con nombre real y sin cambios visuales
			p = {realUser = tostring(name), yours = 0, theirs = 0, traits = {}, traitNames = {}}
		end
		-- Aviso duplicado del mismo trade (otra etiqueta de la notificacion, texto repetido...): no genera otro registro
		local rkey = tostring(p.realUser or name):lower()
		local nkey = tostring(name):lower()
		if now - (Hist.lastByUser[rkey] or -1e9) < 8 or now - (Hist.lastByUser[nkey] or -1e9) < 8 then return end
		Hist.pending = nil
		Hist.lastCommit = now
		Hist.lastByUser[rkey] = now
		Hist.lastByUser[nkey] = now
		local visual = (p.yours + p.theirs) > 0
		local e = {
			id = HttpService:GenerateGUID(false), time = os.time(),
			realUser = p.realUser or name, alias = p.alias, aliasImage = p.aliasImage,
			key = visual and p.key or nil, display = visual and p.display or nil,
			traits = visual and p.traits or {}, traitNames = visual and p.traitNames or {},
			income = visual and p.income or nil, rarity = visual and p.rarity or nil,
			yours = p.yours, theirs = p.theirs,
		}
		Hist.seq += 1
		e.seq = Hist.seq
		Hist.assignCache = nil
		table.insert(Hist.entries, 1, e)
		Hist.sortEntries()
		while #Hist.entries > HISTORY_MAX do table.remove(Hist.entries) end
		Hist.saveSoon()
		if Hist.refreshUi then pcall(Hist.refreshUi) end
		U.output("HISTORIAL: guardado trade visual con @" .. tostring(e.alias or e.realUser))
	end

	-- Cambia @real por @alias dentro del texto original de la notificacion (formato y color intactos)
	local function aliasInToast(l, raw, name)
		-- Si el nombre del aviso es el MIO (yo cancele), nunca se cambia: mis cuentas tambien estan en la lista de alias
		if LP and name:lower() == LP.Name:lower() then return end
		local alias = AliasModule.aliasForRealUser(name)
		if alias and alias:lower() ~= name:lower() then
			local esc = name:gsub("%p", "%%%0")
			local newText = raw:gsub("@" .. esc, "@" .. alias, 1)
			if newText ~= raw then
				Hist.done[l] = newText -- nuestro propio texto no se vuelve a procesar
				l.Text = newText
			end
		end
	end

	function Hist.checkToast(l)
		local raw = l.Text
		if type(raw) ~= "string" or raw == "" or #raw > 240 then return end
		if not raw:find("Trade with @", 1, true) and not raw:find("canceled", 1, true) then return end
		if Hist.done[l] == raw then return end
		Hist.done[l] = raw
		local txt = raw:gsub("<.->", "")
		local name = txt:match("Trade with @([%w_]+) completed")
		if name then
			Hist.onCompleted(name)
			-- Solo para usuarios configurados (REAL_TARGETS) con alias cargado; el resto conserva su nombre real
			aliasInToast(l, raw, name)
		else
			local cname = txt:match("@([%w_]+) canceled")
			if cname then
				Hist.pending = nil
				aliasInToast(l, raw, cname)
			end
		end
	end

	function Hist.watchLabel(l)
		Hist.checkToast(l)
		if Hist.watched[l] then return end
		local sg = l:FindFirstAncestorWhichIsA("ScreenGui")
		if sg and sg.Name:lower():find("notif", 1, true) then
			Hist.watched[l] = l:GetPropertyChangedSignal("Text"):Connect(function()
				if S.alive then Hist.checkToast(l) end
			end)
		end
	end

	-- Reescritura visual (solo cliente) de filas del historial real del juego que correspondan a un alias guardado
	local function rowLabels(btn)
		local left, right
		for _, c in ipairs(btn:GetChildren()) do
			if c:IsA("TextLabel") then
				if c.TextXAlignment ~= Enum.TextXAlignment.Right then left = c else right = c end
			end
		end
		return left, right
	end
	local function parseTradeTime(txt)
		local mo, d, h, mi, ap = string.match(txt or "", "^(%a+) (%d+), (%d+):(%d+) (%a+)$")
		if not mo or not MONTHS[mo] then return nil end
		h = tonumber(h) % 12 + (ap == "PM" and 12 or 0)
		local nowT = os.time()
		local off = os.time(os.date("*t", nowT)) - nowT
		local now = os.date("*t", nowT)
		local function mk(year)
			return os.time({year = year, month = MONTHS[mo], day = tonumber(d), hour = h, min = tonumber(mi), sec = 0}) - off
		end
		local t = mk(now.year)
		if t > nowT + 86400 then t = mk(now.year - 1) end
		return t
	end

	function Hist.find(name, t)
		local lname = tostring(name):lower()
		local best, bestD
		for _, e in ipairs(Hist.entries) do
			if e.alias and e.realUser and e.realUser:lower() == lname then
				local d = t and math.abs(e.time - t) or 0
				if not t or d <= 180 then
					if not best or d < bestD then best, bestD = e, d end
					if not t then break end
				end
			end
		end
		return best
	end

	function Hist.override(obj, prop, value, realName)
		local rec = Hist.rows[obj]
		if not rec then
			rec = {prop = prop, orig = obj[prop], value = value, setting = false, realName = realName}
			Hist.rows[obj] = rec
			rec.destroyed = obj.Destroying:Connect(function()
				if Hist.rows[obj] == rec then Hist.rows[obj] = nil end
				S.histRealName[obj] = nil
			end)
			if prop == "Text" then
				if realName then S.histRealName[obj] = realName end
				rec.conn = obj:GetPropertyChangedSignal("Text"):Connect(function()
					if not S.alive or rec.setting or obj.Text == rec.value then return end
					-- solo se vuelve a forzar si el juego puso otra vez el nombre real de esa fila
					if rec.realName and obj.Text:lower():find(rec.realName:lower(), 1, true) then
						rec.setting = true
						obj.Text = rec.value
						rec.setting = false
					else
						if rec.conn then rec.conn:Disconnect() end
						if rec.destroyed then rec.destroyed:Disconnect() end
						Hist.rows[obj] = nil
					end
				end)
			elseif prop == "Image" then
				rec.conn = obj:GetPropertyChangedSignal("Image"):Connect(function()
					if not S.alive or rec.setting or obj.Image == rec.value then return end
					rec.setting = true
					obj.Image = rec.value
					rec.setting = false
				end)
			end
		end
		rec.value = value
		if obj[prop] ~= value then
			rec.setting = true
			obj[prop] = value
			rec.setting = false
		end
	end

	function Hist.restoreRows()
		for obj, rec in pairs(Hist.rows) do
			if rec.destroyed then rec.destroyed:Disconnect() end
			if rec.conn then pcall(function() rec.conn:Disconnect() end) end
			if obj.Parent then pcall(function() obj[rec.prop] = rec.orig end) end
			Hist.rows[obj] = nil
		end
	end

	-- Alias de una fila: solo el registro guardado de ESE trade. Nunca el alias activo ahora.
	function Hist.aliasFor(name, t)
		return Hist.find(name, t)
	end

	-- Si la hora de la fila no se puede leer: la i-esima fila (mas nueva primero) de una persona = el i-esimo registro suyo
	function Hist.byRank(name, row)
		local sf = row and row.Parent
		if not (sf and row:IsA("GuiObject")) then return nil end
		local lname = name:lower()
		local rank = 0
		for _, sib in ipairs(sf:GetChildren()) do
			if sib ~= row and sib:IsA("GuiObject") and sib.LayoutOrder < row.LayoutOrder then
				local sbtn = sib:FindFirstChild("Btn")
				if sbtn and not sbtn:FindFirstChild("You") then
					local l = rowLabels(sbtn)
					if l then
						local real = S.histRealName[l]
						if not real then
							local t2 = tostring(l.Text):gsub("<.->", "")
							real = t2:match("Trade with @([%w_]+)")
						end
						if real and real:lower() == lname then rank += 1 end
					end
				end
			end
		end
		local k = 0
		for _, e in ipairs(Hist.entries) do
			if e.realUser and e.realUser:lower() == lname then
				if k == rank then return e.alias and e or nil end
				k += 1
			end
		end
		return nil
	end

	-- Las entradas se mantienen en el mismo orden que en el archivo y se agrupan una vez por lista.
	local function groupEntries()
		local byUser = {}
		for _, e in ipairs(Hist.entries) do
			if e.realUser then
				local key = e.realUser:lower()
				local list = byUser[key]
				if not list then list = {}; byUser[key] = list end
				list[#list + 1] = e
			end
		end
		return byUser
	end

	local function addClosedRow(cache, row, key, right)
		local txt = right and right.Text or ""
		local info = Hist.rowInfo[row]
		if not info or info.txt ~= txt then
			info = {txt = txt, t = parseTradeTime(txt)}
			Hist.rowInfo[row] = info
		end
		local g = cache.groups[key]
		if not g then
			g = {rows = {}, ents = cache.byUser[key] or {}, allUntimed = true}
			cache.groups[key] = g
		end
		local r = {row = row, t = info.t, order = row.LayoutOrder}
		g.rows[#g.rows + 1] = r
		return g, r
	end

	-- Mismo criterio para la primera asignacion y la comprobacion final.
	local function matchEntry(ents, used, i, r, allUntimed)
		local pick
		if r.t then
			-- mismo minuto: el registro mas nuevo para la fila mas nueva
			for _, e in ipairs(ents) do
				if not used[e] and e.time >= r.t - 30 and e.time <= r.t + 75 then pick = e; break end
			end
			-- trades largos (hora de inicio): el registro mas cercano posterior
			if not pick then
				for k = #ents, 1, -1 do
					local e = ents[k]
					if not used[e] and e.time > r.t + 75 and e.time <= r.t + 240 then pick = e; break end
				end
			end
		elseif allUntimed then
			pick = ents[i]
		end
		if pick then used[pick] = true end
		return pick or false
	end

	local function matchGroup(g, result)
		local rows = g.rows
		table.sort(rows, function(a, b) return a.order < b.order end)
		g.used, g.allUntimed = {}, true
		for _, r in ipairs(rows) do
			if r.t then g.allUntimed = false; break end
		end
		for i, r in ipairs(rows) do
			result[r.row] = matchEntry(g.ents, g.used, i, r, g.allUntimed)
		end
	end

	function Hist.assignList(sf, bindings)
		local cache = {sf = sf, map = {}, groups = {}, byUser = groupEntries()}
		for _, row in ipairs(sf:GetChildren()) do
			if row:IsA("GuiObject") then
				local btn = row:FindFirstChild("Btn")
				if btn and not btn:FindFirstChild("You") then
					local left, right = rowLabels(btn)
					if left then
						local real = S.histRealName[left]
						if not real then
							local lt = tostring(left.Text):gsub("<.->", "")
							real = lt:match("Trade with @([%w_]+)")
						end
						if real then
							local _, r = addClosedRow(cache, row, real:lower(), right)
							if bindings then
								r.btn, r.left, r.name = btn, left, real
								bindings[#bindings + 1] = r
							end
						end
					end
				end
			end
		end
		for _, g in pairs(cache.groups) do matchGroup(g, cache.map) end
		cache.t = os.clock()
		Hist.assignCache = cache
		return cache.map
	end

	-- Cuando varias filas llegan juntas, solo hay que incorporar la nueva. La reconciliacion
	-- original sigue validando el conjunto al terminar la tanda, sin aplazar la primera aplicacion.
	local function provisionalEntry(sf, row, name, right)
		if not sf then return nil end
		local cache = Hist.assignCache
		if not cache or cache.sf ~= sf or os.clock() - cache.t >= 0.05 then
			local map = Hist.assignList(sf)
			return map[row]
		end
		if cache.map[row] == nil then
			local g, r = addClosedRow(cache, row, name:lower(), right)
			local i = #g.rows
			if i > 1 and g.rows[i - 1].order < r.order and not (g.allUntimed and r.t) then
				cache.map[row] = matchEntry(g.ents, g.used, i, r, g.allUntimed)
			else
				matchGroup(g, cache.map)
			end
		end
		return cache.map[row]
	end

	-- Quita un cambio visual de una etiqueta/foto y devuelve el valor original del juego
	function Hist.release(obj)
		local rec = Hist.rows[obj]
		if not rec then return end
		if rec.destroyed then rec.destroyed:Disconnect() end
		if rec.conn then pcall(function() rec.conn:Disconnect() end) end
		if obj.Parent then pcall(function() obj[rec.prop] = rec.orig end) end
		Hist.rows[obj] = nil
		if S.histRealName then S.histRealName[obj] = nil end
	end

	local function headshotOf(parent)
		local pi = parent and parent:FindFirstChild("PlayerImage")
		local img = pi and pi:FindFirstChild("Headshot")
		if img and img:IsA("ImageLabel") then return img end
		return nil
	end

	-- Aplica (o quita) el alias de UN registro sobre una fila cerrada
	function Hist.applyClosed(btn, row, left, name, entry)
		local rec = Hist.rowEntry[row]
		if not rec or rec.name ~= name:lower() or rec.entry ~= (entry or false) then
			Hist.rowEntry[row] = {name = name:lower(), entry = entry or false}
		end
		local img = headshotOf(btn)
		if entry and entry.alias then
			Hist.override(left, "Text", "Trade with @" .. entry.alias, name)
			if Hist.rows[left] then Hist.rows[left].entry = entry end
			if img then
				if type(entry.aliasImage) == "string" and entry.aliasImage ~= "" then
					Hist.override(img, "Image", entry.aliasImage)
				else
					Hist.release(img)
				end
			end
		else
			Hist.release(left)
			if img then Hist.release(img) end
		end
	end

	local function realNameOfClosed(left)
		local name = S.histRealName[left]
		if name then return name end
		local lt = tostring(left.Text):gsub("<.->", "")
		return lt:match("Trade with @([%w_]+)")
	end

	-- Las filas pueden llegar en cualquier orden: tras cada llegada se recalcula con la lista completa (mismo frame,
	-- antes de dibujar) y se corrige solo lo que cambie. Cada registro sigue perteneciendo a su propia fila.
	function Hist.reconcile(sf)
		-- La primera pasada ya encontro los botones y etiquetas de cada fila.
		local bindings = {}
		local map = Hist.assignList(sf, bindings)
		for _, r in ipairs(bindings) do
			local row, entry = r.row, map[r.row]
			local rec = Hist.rowEntry[row]
			if not rec or rec.name ~= r.name:lower() or rec.entry ~= entry then
				Hist.applyClosed(r.btn, row, r.left, r.name, entry or nil)
			end
			r.btn, r.left, r.name = nil, nil, nil
		end
	end

	function Hist.queueReconcile(sf)
		if Hist.reconcilePending or not sf then return end
		Hist.reconcilePending = true
		task.defer(function()
			Hist.reconcilePending = false
			if S.alive and sf.Parent then pcall(Hist.reconcile, sf) end
		end)
	end

	function Hist.fixRow(btn)
		local you = btn:FindFirstChild("You")
		local row = btn.Parent
		local sf = row and row.Parent
		if not (row and row:IsA("GuiObject")) then return end
		if not you then
			local left, right = rowLabels(btn)
			if not left then return end
			local name = realNameOfClosed(left)
			if not name then return end
			local rec = Hist.rowEntry[row]
			if not (rec and rec.name == name:lower()) then
				local entry = provisionalEntry(sf, row, name, right)
				Hist.applyClosed(btn, row, left, name, entry or nil)
				Hist.queueReconcile(sf)
			else
				Hist.applyClosed(btn, row, left, name, rec.entry or nil)
			end
		else
			local other = btn:FindFirstChild("Other")
			local lbl = other and other:FindFirstChild("Label")
			if not (lbl and lbl:IsA("TextLabel")) then return end
			local name = S.histRealName[lbl]
			if not name then
				local lt = tostring(lbl.Text):gsub("<.->", "")
				name = lt:match("^@([%w_]+)")
			end
			if not name then return end
			local rec = Hist.rowEntry[row]
			if not (rec and rec.name == name:lower()) then
				-- el detalle hereda el registro de la fila cerrada que acaba de reemplazar (mismo puesto en la lista)
				local found
				if sf then
					for _, sib in ipairs(sf:GetChildren()) do
						if sib ~= row and sib:IsA("GuiObject") and sib.LayoutOrder == row.LayoutOrder then
							local r2 = Hist.rowEntry[sib]
							if r2 and r2.name == name:lower() then found = r2; break end
						end
					end
				end
				if not found then
					local now = os.clock()
					for i = #Hist.removed, 1, -1 do
						local r = Hist.removed[i]
						if now - r.t > 1.5 then
							table.remove(Hist.removed, i)
						elseif r.order == row.LayoutOrder and r.rec.name == name:lower() then
							found = r.rec
							table.remove(Hist.removed, i)
							break
						end
					end
				end
				if not found then return end
				rec = {name = found.name, entry = found.entry}
				Hist.rowEntry[row] = rec
			end
			local entry = rec.entry
			if entry and entry.alias then
				Hist.override(lbl, "Text", "@" .. entry.alias, name)
				if Hist.rows[lbl] then Hist.rows[lbl].entry = entry end
				local img = headshotOf(other)
				if img and type(entry.aliasImage) == "string" and entry.aliasImage ~= "" and not Hist.rows[img] then
					Hist.override(img, "Image", entry.aliasImage)
				end
			end
		end
	end

	function Hist.historyFrame()
		local g = PG:FindFirstChild("TradePlayerList")
		local t = g and g:FindFirstChild("TradePlayerList")
		local s = t and t:FindFirstChild("Sections")
		local h = s and s:FindFirstChild("History")
		return h and h:FindFirstChild("ScrollingFrame")
	end

	function Hist.hasWork()
		return #Hist.entries > 0
	end

	function Hist.scan()
		if not Hist.hasWork() then return end
		local sf = Hist.historyFrame()
		if not sf then return end
		for _, row in ipairs(sf:GetChildren()) do
			if row:IsA("GuiObject") then
				local btn = row:FindFirstChild("Btn")
				if btn then Hist.fixRow(btn) end
			end
		end
	end

	function Hist.unhook()
		for _, c in ipairs(Hist.conns) do pcall(function() c:Disconnect() end) end
		Hist.conns = {}
		Hist.hooked = nil
		Hist.assignCache = nil
		for obj, conn in pairs(Hist.fieldHooks) do
			conn:Disconnect()
			Hist.fieldHooks[obj] = nil
		end
	end

	-- Engancha la lista del historial: el alias se aplica en el mismo instante en que aparece la fila/etiqueta/foto
	-- (antes del siguiente render), sin esperar al barrido periodico.
	function Hist.hook()
		local sf = Hist.historyFrame()
		if not sf then
			if Hist.hooked then Hist.unhook() end
			return
		end
		if Hist.hooked == sf and sf.Parent then return end
		Hist.unhook()
		Hist.hooked = sf
		local function bind(d)
			local btn = d:FindFirstAncestor("Btn")
			if btn then Hist.fixRow(btn) end
		end
		table.insert(Hist.conns, sf.ChildAdded:Connect(function(row)
			if not S.alive or not Hist.hasWork() then return end
			local btn = row:FindFirstChild("Btn")
			if btn then Hist.fixRow(btn) end
		end))
		table.insert(Hist.conns, sf.ChildRemoved:Connect(function(row)
			Hist.assignCache = nil
			local rec = Hist.rowEntry[row]
			if rec and row:IsA("GuiObject") then
				Hist.removed[#Hist.removed + 1] = {order = row.LayoutOrder, rec = rec, t = os.clock()}
				while #Hist.removed > 24 do table.remove(Hist.removed, 1) end
			end
		end))
		table.insert(Hist.conns, sf.DescendantAdded:Connect(function(d)
			if not S.alive or not Hist.hasWork() then return end
			local p = d.Parent
			local prop
			if d:IsA("TextLabel") then
				if p and (p.Name == "Btn" or (d.Name == "Label" and p.Name == "Other")) then prop = "Text" end
			elseif d:IsA("ImageLabel") then
				if d.Name == "Headshot" and p and p.Name == "PlayerImage" then prop = "Image" end
			end
			if not prop then return end
			bind(d)
			if Hist.fieldHooks[d] then return end
			Hist.fieldHooks[d] = d:GetPropertyChangedSignal(prop):Connect(function()
				local rec = Hist.rows[d]
				if rec and (rec.setting or d[prop] == rec.value) then return end
				if S.alive then bind(d) end
			end)
		end))
		table.insert(Hist.conns, sf.DescendantRemoving:Connect(function(d)
			local hook = Hist.fieldHooks[d]
			if hook then hook:Disconnect(); Hist.fieldHooks[d] = nil end
		end))
		Hist.scan()
		return true
	end

	-- Llamado cada ~0.16s desde el bucle principal (barato: solo lecturas)
	function Hist.tick()
		Hist.snapshot()
		local scanned = Hist.hook()
		local now = os.clock()
		if now - Hist.lastScan >= 1 then
			Hist.lastScan = now
			if not scanned then Hist.scan() end
		end
	end
	Hist.load()

	local function cleanup()
		if not S.alive then return end
		S.alive = false
		if S.popupIndex then S.popupIndex:close() end
		if S.plotIndex then S.plotIndex:close() end
		if S.debrisIndex then S.debrisIndex:close() end
		pcall(Hist.unhook)
		for _, conn in pairs(Hist.watched) do conn:Disconnect() end
		table.clear(Hist.watched)
		pcall(Hist.restoreRows)
		pcall(S.saveSelection)
		pcall(S.saveOffline)
		for _, c in ipairs(S.connections) do c:Disconnect() end
		for screen in pairs(S.tradeRoots) do T.dropTradeScreen(screen) end
		for _, con in pairs(S.tradeWatches) do con:Disconnect() end
		table.clear(S.tradeWatches)
		for _, hook in pairs(S.popupHooks) do hook:Disconnect() end
		table.clear(S.popupHooks)
		pcall(function() RunService:UnbindFromRenderStep(PREFIX .. "_EnforceOverhead") end)
		restoreAll()
		folder:Destroy()
		if S.ui.gui then S.ui.gui:Destroy() end
	end
	ENV.SAB_Strawberry_v9_Cleanup = cleanup

	-- UI y Teclas
	do
		local function validKey(name)
			if type(name) ~= "string" then return false end
			local ok, k = pcall(function() return Enum.KeyCode[name] end)
			return ok and k and k ~= Enum.KeyCode.Unknown
		end
		if type(readfile) == "function" then
			local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(KEYS_FILE)) end)
			if ok and type(saved) == "table" then
				if validKey(saved.toggleKey) then S.toggleKey = saved.toggleKey end
				if saved.mode == "hold" or saved.mode == "toggle" then S.inputMode = saved.mode end
				if type(saved.bindings) == "table" then
					for id, name in pairs(saved.bindings) do
						if type(id) == "string" and validKey(name) then S.keyBindings[id] = name end
					end
				end
			end
			local okScale, cfgScale = pcall(function() return HttpService:JSONDecode(readfile(UI_SCALE_FILE)) end)
			if okScale and type(cfgScale) == "table" and type(cfgScale.scale) == "number" and cfgScale.scale == cfgScale.scale then
				S.uiScaleValue = math.clamp(cfgScale.scale, 0.50, 1.20)
			end
		end

		local function saveKeys()
			if type(writefile) ~= "function" then
				U.output("TECLAS: el executor no ofrece writefile; cambios solo durante esta sesion")
				return
			end
			local payload = {version = 9, toggleKey = S.toggleKey, mode = S.inputMode, bindings = S.keyBindings}
			local ok, err = pcall(function() writefile(KEYS_FILE, HttpService:JSONEncode(payload)) end)
			U.output(ok and ("TECLAS: configuracion guardada en " .. KEYS_FILE) or ("TECLAS ERROR: " .. tostring(err)))
		end

		local ui = Instance.new("ScreenGui")
		ui.Name = PREFIX .. "_UI"
		ui.ResetOnSpawn = false
		ui.Parent = PG
		S.ui.gui = ui

		local panel = Instance.new("Frame")
		panel.Name = "Panel"
		panel.Size = UDim2.fromOffset(276, 369)
		panel.Position = UDim2.fromOffset(14, 170)
		panel.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
		panel.BorderSizePixel = 0
		panel.Active = true
		panel.Draggable = true
		panel.Parent = ui
		S.ui.panel = panel

		local mainUiScale = Instance.new("UIScale")
		mainUiScale.Name = "SoloEscalaPanel"
		mainUiScale.Scale = S.uiScaleValue
		mainUiScale.Parent = panel

		local settings = Instance.new("Frame")
		settings.Name = "ConfiguracionTeclas"
		settings.Size = UDim2.fromOffset(338, 415)
		settings.Position = UDim2.fromOffset(306, 170)
		settings.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
		settings.BorderSizePixel = 0
		settings.Visible = false
		settings.Active = true
		settings.Draggable = true
		settings.Parent = ui

		local settingsUiScale = Instance.new("UIScale")
		settingsUiScale.Name = "SoloEscalaTeclas"
		settingsUiScale.Scale = S.uiScaleValue
		settingsUiScale.Parent = settings

		local function changeUiScale(delta)
			S.uiScaleValue = math.clamp(math.floor((S.uiScaleValue + delta) * 100 + 0.5) / 100, 0.50, 1.20)
			mainUiScale.Scale = S.uiScaleValue
			settingsUiScale.Scale = S.uiScaleValue
			if S.ui.pickerScale then S.ui.pickerScale.Scale = S.uiScaleValue end
			for _, sc in ipairs(S.ui.extraScales or {}) do sc.Scale = S.uiScaleValue end
			if type(writefile) == "function" then
				pcall(function() writefile(UI_SCALE_FILE, HttpService:JSONEncode({scale = S.uiScaleValue})) end)
			end
		end

		Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
		local title = Instance.new("TextLabel")
		title.Text = "BRAINROT VISUAL V9 (LOCAL)"
		title.Font = Enum.Font.GothamBold
		title.TextSize = 12
		title.TextColor3 = Color3.new(1, 1, 1)
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, -12, 0, 27)
		title.Position = UDim2.fromOffset(6, 3)
		title.Parent = panel

		local msg = Instance.new("TextLabel")
		msg.Position = UDim2.fromOffset(6, 32)
		msg.Size = UDim2.new(1, -12, 0, 49)
		msg.BackgroundTransparency = 1
		msg.TextColor3 = Color3.fromRGB(190, 245, 205)
		msg.TextWrapped = true
		msg.TextSize = 10
		msg.Font = Enum.Font.Code
		msg.Parent = panel
		S.ui.msg = msg

		local function button(name, x, y, f, id)
			local b = Instance.new("TextButton")
			b.Text = name
			b.Size = UDim2.fromOffset(128, 27)
			b.Position = UDim2.fromOffset(x, y)
			b.BackgroundColor3 = Color3.fromRGB(48, 75, 92)
			b.BorderSizePixel = 0
			b.Font = Enum.Font.GothamBold
			b.TextSize = 10
			b.TextColor3 = Color3.new(1, 1, 1)
			b.Parent = panel
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
			local wrapped = function()
				if not S.alive then return end
				local ok, err = pcall(f)
				if not ok then U.output("ERROR: " .. tostring(err)) end
			end
			b.MouseButton1Click:Connect(wrapped)
			if id then S.actions[id] = wrapped; S.actionNames[id] = name end
			return b
		end

		button("BASE: APLICAR", 7, 88, function() B.applyBaseFull(false) end, "base")
		button("TRADE: REVISAR", 143, 88, function()
			T.refreshCards()
			U.output("TRADE: revisado (Your siempre; Other solo si coincide con lista/alias)")
		end, "tradeRefresh")

		local grabButton, tradeButton
		grabButton = button("GRAB: AUTO ON", 7, 121, function()
			S.autoGrab = not S.autoGrab
			grabButton.Text = S.autoGrab and "GRAB: AUTO ON" or "GRAB: AUTO OFF"
			H.rescanHeld()
		end, "grabAuto")
		tradeButton = button("TRADE: AUTO ON", 143, 121, function()
			S.autoTrade = not S.autoTrade
			tradeButton.Text = S.autoTrade and "TRADE: AUTO ON" or "TRADE: AUTO OFF"
			if not S.autoTrade then T.restoreTrades() else T.sweepNow() end
		end, "tradeAuto")

		button("RESTAURAR TODO", 7, 154, function() restoreAll(); U.output("Aspecto original restaurado") end, "restore")
		button("CERRAR", 143, 154, cleanup, "close")

		local function tuneOverhead(delta)
			S.overheadGap = math.clamp(S.overheadGap + delta, -10, 10)
			for gui, rec in pairs(S.raisedOverheads) do O.enforceOverheadHeight(gui, rec) end
			for _, st in pairs(S.bases) do O.applyManualOffset(st) end
			U.output(string.format("CARTEL: margen sobre malla %.2f studs", S.overheadGap))
		end
		button("CARTEL -0.5", 7, 187, function() tuneOverhead(-0.5) end, "heightDown")
		button("CARTEL +0.5", 143, 187, function() tuneOverhead(0.5) end, "heightUp")

		Instance.new("UICorner", settings).CornerRadius = UDim.new(0, 8)
		local function makeLabel(parent, text, y, w, size)
			local l = Instance.new("TextLabel")
			l.Text = text
			l.Font = Enum.Font.Gotham
			l.TextSize = size or 12
			l.TextColor3 = Color3.fromRGB(233, 238, 244)
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.BackgroundTransparency = 1
			l.Size = UDim2.fromOffset(w or 306, 25)
			l.Position = UDim2.fromOffset(12, y)
			l.Parent = parent
			return l
		end
		local function makeConfigButton(parent, text, x, y, w, cb)
			local b = Instance.new("TextButton")
			b.Text = text
			b.Font = Enum.Font.GothamBold
			b.TextSize = 11
			b.TextColor3 = Color3.new(1, 1, 1)
			b.BackgroundColor3 = Color3.fromRGB(50, 74, 94)
			b.BorderSizePixel = 0
			b.Size = UDim2.fromOffset(w, 26)
			b.Position = UDim2.fromOffset(x, y)
			b.Parent = parent
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
			b.MouseButton1Click:Connect(cb)
			return b
		end

		makeLabel(settings, "TECLAS Y VISIBILIDAD", 8, 300, 14)
		makeLabel(settings, "F8 por defecto. Evita E/F: las usa el juego.", 34, 316, 10)
		local modeButton, toggleBindButton
		local bindingButtons = {}
		local keyHelp = makeLabel(panel, "", 326, 260, 10)

		local function updateBindingLabels()
			if toggleBindButton then toggleBindButton.Text = "Mostrar GUI: " .. S.toggleKey end
			if modeButton then modeButton.Text = S.inputMode == "toggle" and "MODO: PULSAR" or "MODO: MANTENER" end
			for id, btn in pairs(bindingButtons) do btn.Text = S.keyBindings[id] or "SIN TECLA" end
			keyHelp.Text = "GUI: " .. S.toggleKey .. "  |  modo: " .. (S.inputMode == "toggle" and "PULSAR" or "MANTENER")
		end

		local function assignKey(id, keyName)
			if id == "toggleUi" then
				for other, value in pairs(S.keyBindings) do if value == keyName then S.keyBindings[other] = nil end end
				S.toggleKey = keyName
			else
				if S.toggleKey == keyName then
					U.output("TECLAS: esta tecla oculta el GUI; elige otra")
					return
				end
				for other, value in pairs(S.keyBindings) do
					if other ~= id and value == keyName then S.keyBindings[other] = nil end
				end
				S.keyBindings[id] = keyName
			end
			U.output("TECLAS: asignada " .. keyName .. " a " .. (S.actionNames[id] or "Mostrar GUI"))
			updateBindingLabels()
		end

		modeButton = makeConfigButton(settings, "", 12, 65, 150, function()
			S.inputMode = S.inputMode == "toggle" and "hold" or "toggle"
			updateBindingLabels()
			if S.inputMode == "hold" then
				ui.Enabled = false
				U.output("GUI: modo mantener activo; sosten " .. S.toggleKey .. " para mostrar")
			else
				ui.Enabled = true
				U.output("GUI: modo pulsar activo")
			end
		end)
		toggleBindButton = makeConfigButton(settings, "", 170, 65, 155, function()
			S.capture = "toggleUi"
			toggleBindButton.Text = "PULSA UNA TECLA..."
		end)
		makeLabel(settings, "Pulsa una casilla para asignar una tecla. ESC cancela.", 96, 317, 10)

		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = "Atajos"
		scroll.Size = UDim2.fromOffset(314, 220)
		scroll.Position = UDim2.fromOffset(12, 122)
		scroll.BackgroundColor3 = Color3.fromRGB(32, 38, 45)
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 4
		scroll.Parent = settings

		local order = {
			{"base", "BASE: APLICAR"}, {"tradeRefresh", "TRADE: REVISAR"}, {"grabAuto", "GRAB: AUTO"},
			{"tradeAuto", "TRADE: AUTO"}, {"restore", "RESTAURAR TODO"}, {"heightDown", "CARTEL -0.5"},
			{"heightUp", "CARTEL +0.5"}, {"settings", "ABRIR TECLAS"}, {"saveKeys", "GUARDAR TECLAS"},
			{"picker", "ELEGIR BRAINROT"}, {"traits", "TRAITS"}, {"history", "HISTORIAL"},
			{"traitsClear", "LIMPIAR TRAITS"}, {"close", "CERRAR SCRIPT"},
		}
		for i, item in ipairs(order) do
			local id, labelText = item[1], item[2]
			makeLabel(scroll, labelText, (i - 1) * 31 + 2, 168, 11)
			local btn = makeConfigButton(scroll, "", 173, (i - 1) * 31 + 1, 132, function()
				S.capture = id
				bindingButtons[id].Text = "PULSA UNA TECLA"
			end)
			bindingButtons[id] = btn
		end
		scroll.CanvasSize = UDim2.fromOffset(0, #order * 31 + 6)
		makeConfigButton(settings, "GUARDAR CONFIGURACION", 12, 352, 220, saveKeys)
		makeConfigButton(settings, "CERRAR", 239, 352, 86, function() settings.Visible = false end)
		makeLabel(settings, "La venta real y los trades no cambian.", 386, 318, 10)
		updateBindingLabels()


		-- ==================== SELECTOR DE BRAINROT (reemplaza SOLO al Noobini) ====================
		local picker = Instance.new("Frame")
		picker.Name = "SelectorBrainrot"
		picker.Size = UDim2.fromOffset(338, 415)
		picker.Position = UDim2.fromOffset(306, 170)
		picker.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
		picker.BorderSizePixel = 0
		picker.Visible = false
		picker.Active = true
		picker.Draggable = true
		picker.Parent = ui
		Instance.new("UICorner", picker).CornerRadius = UDim.new(0, 8)
		local pickerScale = Instance.new("UIScale")
		pickerScale.Name = "SoloEscalaSelector"
		pickerScale.Scale = S.uiScaleValue
		pickerScale.Parent = picker
		S.ui.pickerScale = pickerScale
		S.ui.extraScales = {}
		S.ui.panels = {settings, picker}
		function S.ui.hideAllPanels()
			for _, f in ipairs(S.ui.panels) do f.Visible = false end
		end

		makeLabel(picker, "ELEGIR BRAINROT (cambia el Noobini)", 8, 316, 13)
		local currentLabel = makeLabel(picker, "", 32, 316, 10)
		currentLabel.TextColor3 = Color3.fromRGB(190, 245, 205)

		local search = Instance.new("TextBox")
		search.Name = "Buscar"
		search.PlaceholderText = "Buscar: meowl, dragon cannelloni..."
		search.Text = ""
		search.ClearTextOnFocus = false
		search.Font = Enum.Font.Gotham
		search.TextSize = 12
		search.TextColor3 = Color3.new(1, 1, 1)
		search.PlaceholderColor3 = Color3.fromRGB(150, 158, 168)
		search.BackgroundColor3 = Color3.fromRGB(32, 38, 45)
		search.BorderSizePixel = 0
		search.TextXAlignment = Enum.TextXAlignment.Left
		search.Size = UDim2.fromOffset(314, 28)
		search.Position = UDim2.fromOffset(12, 60)
		search.Parent = picker
		Instance.new("UICorner", search).CornerRadius = UDim.new(0, 5)
		Instance.new("UIPadding", search).PaddingLeft = UDim.new(0, 8)

		local list = Instance.new("ScrollingFrame")
		list.Name = "Lista"
		list.Size = UDim2.fromOffset(314, 280)
		list.Position = UDim2.fromOffset(12, 96)
		list.BackgroundColor3 = Color3.fromRGB(32, 38, 45)
		list.BorderSizePixel = 0
		list.ScrollBarThickness = 5
		list.AutomaticCanvasSize = Enum.AutomaticSize.Y
		list.CanvasSize = UDim2.fromOffset(0, 0)
		list.Parent = picker
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 2)
		layout.Parent = list

		local rows = {}
		local function refreshCurrent()
			currentLabel.Text = "Actual: " .. TO .. "  |  " .. INCOME .. "  |  " .. RARITY_TEXT
				.. (S.cachedCount and ("  |  " .. S.cachedCount .. " Exist") or "")
			for key, row in pairs(rows) do
				row.btn.BackgroundColor3 = key == S.selectedKey and Color3.fromRGB(46, 110, 82) or Color3.fromRGB(44, 52, 62)
			end
		end
		for i, e in ipairs(S.catalog or {}) do
			local btn = Instance.new("TextButton")
			btn.Name = e.key
			btn.LayoutOrder = i
			btn.Size = UDim2.new(1, -8, 0, 24)
			btn.BackgroundColor3 = Color3.fromRGB(44, 52, 62)
			btn.BorderSizePixel = 0
			btn.AutoButtonColor = true
			btn.Font = Enum.Font.Gotham
			btn.TextSize = 11
			btn.TextColor3 = Color3.new(1, 1, 1)
			btn.TextXAlignment = Enum.TextXAlignment.Left
			btn.Text = "  " .. e.display .. "  [" .. e.rarity .. "]"
			btn.Parent = list
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
			btn.MouseButton1Click:Connect(function()
				if not S.alive then return end
				local ok, err = pcall(selectBrainrot, e.key)
				if not ok then U.output("ERROR: " .. tostring(err)) end
				refreshCurrent()
			end)
			rows[e.key] = {btn = btn, e = e}
		end
		if #(S.catalog or {}) == 0 then
			makeLabel(list, "No se pudo leer el catalogo de brainrots", 4, 300, 11)
		end
		local function filterList()
			local q = U.lower(search.Text):gsub("^%s+", ""):gsub("%s+$", "")
			for _, row in pairs(rows) do
				row.btn.Visible = q == "" or U.contains(row.e.display, q) or U.contains(row.e.key, q)
			end
		end
		search:GetPropertyChangedSignal("Text"):Connect(filterList)
		makeConfigButton(picker, "CERRAR", 239, 382, 86, function() picker.Visible = false end)
		makeLabel(picker, "Solo cambia los Noobini de tu base. No spawnea nada.", 382, 222, 9)
		refreshCurrent()
		S.ui.refreshCurrent = refreshCurrent

		-- ==================== PANELES NUEVOS: TRAITS e HISTORIAL ====================
		local function newPanel(name)
			local f = Instance.new("Frame")
			f.Name = name
			f.Size = UDim2.fromOffset(338, 415)
			f.Position = UDim2.fromOffset(306, 170)
			f.BackgroundColor3 = Color3.fromRGB(24, 28, 34)
			f.BorderSizePixel = 0
			f.Visible = false
			f.Active = true
			f.Draggable = true
			f.Parent = ui
			Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
			local sc = Instance.new("UIScale")
			sc.Scale = S.uiScaleValue
			sc.Parent = f
			table.insert(S.ui.extraScales, sc)
			table.insert(S.ui.panels, f)
			return f
		end
		local function newScroll(parent, h)
			local sf = Instance.new("ScrollingFrame")
			sf.Size = UDim2.fromOffset(314, h)
			sf.Position = UDim2.fromOffset(12, 60)
			sf.BackgroundColor3 = Color3.fromRGB(32, 38, 45)
			sf.BorderSizePixel = 0
			sf.ScrollBarThickness = 5
			sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
			sf.CanvasSize = UDim2.fromOffset(0, 0)
			sf.Parent = parent
			local lay = Instance.new("UIListLayout")
			lay.SortOrder = Enum.SortOrder.LayoutOrder
			lay.Padding = UDim.new(0, 2)
			lay.Parent = sf
			return sf
		end

		-- TRAITS
		local tpanel = newPanel("SelectorTraits")
		makeLabel(tpanel, "TRAITS VISUALES (se guardan)", 8, 316, 13)
		local tInfo = makeLabel(tpanel, "", 32, 316, 10)
		tInfo.TextColor3 = Color3.fromRGB(190, 245, 205)
		local tList = newScroll(tpanel, 316)
		local traitRows = {}
		local function traitSelected(key)
			for _, t in ipairs(S.currentTraits()) do if t == key then return true end end
			return false
		end
		local function refreshTraits()
			tInfo.Text = "Para: " .. TO .. "  |  " .. tostring(#S.currentTraits()) .. " trait(s)  |  " .. INCOME
			for key, row in pairs(traitRows) do
				row.BackgroundColor3 = traitSelected(key) and Color3.fromRGB(46, 110, 82) or Color3.fromRGB(44, 52, 62)
			end
			if S.ui.refreshCurrent then S.ui.refreshCurrent() end
		end
		S.ui.refreshTraits = refreshTraits
		for i, tr in ipairs(S.traitList or {}) do
			local btn = Instance.new("TextButton")
			btn.Name = tr.key
			btn.LayoutOrder = i
			btn.Size = UDim2.new(1, -8, 0, 24)
			btn.BackgroundColor3 = Color3.fromRGB(44, 52, 62)
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.Gotham
			btn.TextSize = 11
			btn.TextColor3 = Color3.new(1, 1, 1)
			btn.TextXAlignment = Enum.TextXAlignment.Left
			local modText = tr.key == "Sleepy" and "x0.5" or ("+" .. tostring(tr.modifier) .. "x")
			btn.Text = "       " .. tr.display .. "   (" .. modText .. ")"
			btn.Parent = tList
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
			local bar = Instance.new("Frame")
			bar.Size = UDim2.fromOffset(5, 16)
			bar.Position = UDim2.fromOffset(7, 4)
			bar.BackgroundColor3 = tr.color
			bar.BorderSizePixel = 0
			bar.Parent = btn
			btn.MouseButton1Click:Connect(function()
				if not S.alive then return end
				local list = table.clone(S.currentTraits())
				local idx = table.find(list, tr.key)
				if idx then table.remove(list, idx) else table.insert(list, tr.key) end
				setTraits(list)
				S.traitsByKeyDirty = true
				refreshTraits()
				task.delay(0.4, function() if S.alive then refreshTraits() end end)
			end)
			traitRows[tr.key] = btn
		end
		if #(S.traitList or {}) == 0 then
			makeLabel(tList, "No se pudo leer el catalogo de traits", 4, 300, 11)
		end
		makeConfigButton(tpanel, "LIMPIAR", 12, 382, 90, function()
			setTraits({})
			refreshTraits()
			task.delay(0.4, function() if S.alive then refreshTraits() end end)
		end)
		makeConfigButton(tpanel, "CERRAR", 239, 382, 86, function() tpanel.Visible = false end)
		makeLabel(tpanel, "Solo visual. Cada brainrot guarda sus traits.", 360, 316, 9)
		refreshTraits()

		-- HISTORIAL
		local hpanel = newPanel("HistorialVisual")
		makeLabel(hpanel, "HISTORIAL VISUAL (local)", 8, 316, 13)
		local hInfo = makeLabel(hpanel, "", 32, 316, 10)
		hInfo.TextColor3 = Color3.fromRGB(190, 245, 205)
		local hList = newScroll(hpanel, 316)
		local historyLabels = {}
		local lastTail
		local function newHistoryLabel(e, i)
			local l = Instance.new("TextLabel")
			l.LayoutOrder = i
			l.AutomaticSize = Enum.AutomaticSize.Y
			l.Size = UDim2.new(1, -8, 0, 50)
			l.BackgroundColor3 = Color3.fromRGB(44, 52, 62)
			l.BorderSizePixel = 0
			l.Font = Enum.Font.Gotham
			l.TextSize = 10
			l.TextColor3 = Color3.new(1, 1, 1)
			l.TextWrapped = true
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.TextYAlignment = Enum.TextYAlignment.Center
			l.Text = Hist.describe(e)
			l.Parent = hList
			Instance.new("UICorner", l).CornerRadius = UDim.new(0, 4)
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 6)
			pad.PaddingRight = UDim.new(0, 6)
			pad.PaddingTop = UDim.new(0, 4)
			pad.PaddingBottom = UDim.new(0, 4)
			pad.Parent = l
			return l
		end

		function Hist.refreshUi()
			-- Hist.load y Hist.onCompleted ya ordenaron la lista. Mantener el orden relativo
			-- al insertar arriba evita cambiar el LayoutOrder de todas las entradas antiguas.
			local count = #Hist.entries
			local text = tostring(count) .. " intercambio(s) visual(es) guardado(s)"
			if hInfo.Text ~= text then hInfo.Text = text end
			-- Al alcanzar el limite, la fila que acaba de salir sirve para la nueva entrada.
			local spare
			if count == HISTORY_MAX and lastTail and lastTail ~= Hist.entries[count]
				and not table.find(Hist.entries, lastTail) then
				spare = historyLabels[lastTail]
			end
			local offset, keep = 0, {}
			for i, e in ipairs(Hist.entries) do
				local label = historyLabels[e]
				if label and label.Parent == hList then offset = label.LayoutOrder - i; break end
			end
			for i, e in ipairs(Hist.entries) do
				local l = historyLabels[e]
				local order = i + offset
				if not l and spare and spare.Parent == hList then
					l, spare, historyLabels[lastTail] = spare, nil, nil
					l.Text = Hist.describe(e)
				end
				if not l or l.Parent ~= hList then
					l = newHistoryLabel(e, order)
				elseif l.LayoutOrder ~= order then
					l.LayoutOrder = order
				end
				keep[e] = l
			end
			for e, l in pairs(historyLabels) do
				if not keep[e] then l:Destroy() end
			end
			historyLabels = keep
			lastTail = Hist.entries[count]
			hList.CanvasPosition = Vector2.new(0, 0)
		end
		makeConfigButton(hpanel, "BORRAR TODO", 12, 382, 110, function()
			Hist.entries = {}
			Hist.assignCache = nil
			Hist.orderMap = {}
			Hist.rowEntry = setmetatable({}, {__mode = "k"})
			Hist.restoreRows()
			Hist.save()
			Hist.refreshUi()
		end)
		makeConfigButton(hpanel, "CERRAR", 239, 382, 86, function() hpanel.Visible = false end)
		makeLabel(hpanel, "Solo registro local; no toca el servidor.", 360, 316, 9)
		Hist.refreshUi()

		button("ELEGIR BRAINROT", 7, 254, function()
			local was = picker.Visible
			S.ui.hideAllPanels()
			picker.Visible = not was
			if picker.Visible then refreshCurrent() end
		end, "picker")
		button("TRAITS", 143, 254, function()
			local was = tpanel.Visible
			S.ui.hideAllPanels()
			tpanel.Visible = not was
			if tpanel.Visible then refreshTraits() end
		end, "traits")
		button("HISTORIAL", 7, 287, function()
			local was = hpanel.Visible
			S.ui.hideAllPanels()
			hpanel.Visible = not was
			if hpanel.Visible then Hist.refreshUi() end
		end, "history")
		button("LIMPIAR TRAITS", 143, 287, function()
			setTraits({})
			task.delay(0.4, function() if S.alive then refreshTraits() end end)
		end, "traitsClear")

		button("TECLAS / AJUSTES", 7, 221, function()
			local was = settings.Visible
			S.ui.hideAllPanels()
			settings.Visible = not was
			if settings.Visible then updateBindingLabels() end
		end, "settings")
		button("GUARDAR TECLAS", 143, 221, saveKeys, "saveKeys")

		local function scaleControl(textValue, x, delta)
			local b = Instance.new("TextButton")
			b.Name = delta < 0 and "EscalaMenos" or "EscalaMas"
			b.Text = textValue
			b.Size = UDim2.fromOffset(26, 18)
			b.Position = UDim2.fromOffset(x, 349)
			b.BackgroundColor3 = Color3.fromRGB(50, 74, 94)
			b.BorderSizePixel = 0
			b.Font = Enum.Font.GothamBold
			b.TextColor3 = Color3.new(1, 1, 1)
			b.TextSize = 12
			b.ZIndex = 5
			b.Parent = panel
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
			b.MouseButton1Click:Connect(function() if S.alive then changeUiScale(delta) end end)
		end
		scaleControl("-", 211, -0.05)
		scaleControl("+", 242, 0.05)

		U.track(UserInputService.InputBegan:Connect(function(input, processed)
			if not S.alive or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			local key = input.KeyCode
			if key == Enum.KeyCode.Unknown then return end
			if S.capture then
				local capturing = S.capture
				S.capture = nil
				if key == Enum.KeyCode.Escape then
					U.output("TECLAS: asignacion cancelada")
					updateBindingLabels()
					return
				elseif key == Enum.KeyCode.Backspace and capturing ~= "toggleUi" then
					S.keyBindings[capturing] = nil
					U.output("TECLAS: atajo eliminado")
					updateBindingLabels()
					return
				end
				assignKey(capturing, key.Name)
				return
			end
			if UserInputService:GetFocusedTextBox() then return end
			if key.Name == S.toggleKey then
				if S.inputMode == "toggle" then ui.Enabled = not ui.Enabled else ui.Enabled = true end
				return
			end
			if processed then return end
			for id, boundKey in pairs(S.keyBindings) do
				if boundKey == key.Name and S.actions[id] then
					S.actions[id]()
					break
				end
			end
		end))
		U.track(UserInputService.InputEnded:Connect(function(input)
			if not S.alive or S.inputMode ~= "hold" then return end
			if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == S.toggleKey then
				ui.Enabled = false
			end
		end))
		if S.inputMode == "hold" then ui.Enabled = false end
	end

	-- Loops y Listeners
	do
		RunService:BindToRenderStep(PREFIX .. "_EnforceOverhead", Enum.RenderPriority.Last.Value + 30, function()
			if not S.alive then return end
			if S.autoGrab then H.rescanHeld() end
			if S.autoTrade then T.enforceAllPersistentTradeLabels() end
			for label in pairs(S.worldLabels) do O.enforceWorldLabel(label) end
			for lbl, rec in pairs(S.hiddenDuplicateLabels) do
				if lbl.Parent then O.enforceDuplicateNameLabel(lbl, rec.gui) end
			end
			for label, rec in pairs(S.cashDisplays) do
				if label.Parent then C.showCashAmount(rec) end
			end
			for gui, rec in pairs(S.raisedOverheads) do
				if gui.Parent and gui:IsA("SurfaceGui") then O.enforceOverheadHeight(gui, rec) end
			end
		end)

		local elapsed, longElapsed, overheadElapsed, relocationElapsed = 0, 0, 0, 0
		local existElapsed = 0
		U.track(RunService.RenderStepped:Connect(function(dt)
			if not S.alive then return end
			if S.ui.msg and S.ui.msg.Text ~= S.status then S.ui.msg.Text = S.status end
			local plots = workspace:FindFirstChild("Plots")
			for target, st in pairs(S.bases) do
				local stillInPlot = plots and target.Parent and target:IsDescendantOf(plots)
				if not stillInPlot then
					B.armRelocation(st)
					O.unlinkOldOverhead(st)
					M.restoreWorldVisual(st)
					S.bases[target] = nil
				elseif not st.clone or not st.clone.Parent then
					O.unlinkOldOverhead(st)
					M.restoreWorldVisual(st)
					local newSt = M.createWorldVisual(target)
					if newSt then
						newSt.plot = st.plot
						newSt.knownAtSelection = B.snapshotNoobinis(st.plot)
						S.bases[target] = newSt
						O.applyOverheadsForTarget(target)
					else
						S.bases[target] = nil
					end
				else
					local cf = U.pose(target)
					if cf and st.clone:GetPivot() ~= cf then st.clone:PivotTo(cf) end
					M.setCloneTransparency(st, M.isTargetBeingGrabbed(st) and BASE_GRAB_TRANSPARENCY or 0)
				end
			end
			if S.held and S.held.target and S.held.target.Parent and S.held.clone and S.held.clone.Parent then
				local cf = U.pose(S.held.target)
				if cf then S.held.clone:PivotTo(cf) end
			end
			elapsed += dt
			longElapsed += dt
			overheadElapsed += dt
			relocationElapsed += dt
			existElapsed += dt
			if existElapsed >= 1.5 then
				existElapsed = 0
				pcall(S.refreshExist)
			end
			if relocationElapsed >= 0.08 and #S.pendingRelocations > 0 then
				relocationElapsed = 0
				B.tryRelocation()
			end
			if elapsed >= 0.12 then
				elapsed = 0
				if not S.hoverCard then pcall(T.adoptVirtualHover) end
				if S.virtualHover then pcall(T.checkVirtualHover) end
				if S.hoverCard then T.updateNativePopup() else T.scrapeCountFromOriginalIndex() end
				T.watchNativePopup()
			end
			if longElapsed >= 0.16 then
				longElapsed = 0
				pcall(Hist.tick)
				T.syncTradeAcceptanceWatcher()
				if S.autoTrade then T.sweepNow() end
				for _, st in pairs(S.tradeCards) do T.updateTradeCamera(st) end
			end
			local overheadInterval = (os.clock() < S.postTradeUntil) and 0.12 or 0.45
			if overheadElapsed >= overheadInterval then
				overheadElapsed = 0
				S.pendingRelocations.autoScan()
				O.updateOverheads()
				P.scanSellPrompts()
				C.refreshCashPads()
				M.sweepOrphans()
			end
		end))

		U.track(workspace.ChildAdded:Connect(function(c)
			if S.alive and c:IsA("Model") and c.Name == FROM then H.rescanHeld() end
		end))

		local plotRoot = workspace:FindFirstChild("Plots")
		if plotRoot then
			U.indexed("plotIndex", plotRoot, classifyPlot)
			U.track(plotRoot.DescendantAdded:Connect(function(obj)
				if not S.alive then return end
				local model = obj
				while model and model ~= plotRoot do
					if model:IsA("Model") and model.Name == FROM then break end
					model = model.Parent
				end
				if model and model ~= plotRoot and model:IsA("Model") and model.Name == FROM then
					if S.bases[model] then return end
					if (obj == model or ((obj:IsA("BasePart") or obj.Name == "RootPart") and obj == U.root(model)))
						and S.pendingRelocations.autoApply(model) then return end
					if #S.pendingRelocations == 0 and (os.clock() < S.postTradeUntil or S.wasTargetTradeOpen) then
						T.armPostTradeBaseCapture("entrada de Noobini tras trade")
					end
					local rec = B.prehideNewModel(model, obj)
					if rec and not rec.queued then
						rec.queued = true
						task.defer(function()
							rec.queued = nil
							if S.alive and model.Parent then B.tryRelocation() end
						end)
					end
				end
			end))
		end

		local function handleOverheadAdded(d)
			if not S.alive or not next(S.bases) then return end
			if d.Name == "AnimalOverhead" and (d:IsA("BillboardGui") or d:IsA("SurfaceGui")) then
				if O.overheadMatchesAnyBase(d) or os.clock() < S.postTradeUntil then O.changeBillboard(d) end
			elseif d:IsA("TextLabel") then
				local overhead = O.guiAncestor(d)
				if overhead and overhead.Name == "AnimalOverhead" and (O.overheadMatchesAnyBase(overhead) or os.clock() < S.postTradeUntil) then
					O.changeBillboard(overhead)
				end
			end
		end
		U.track(workspace.DescendantAdded:Connect(handleOverheadAdded))
		U.track(PG.DescendantAdded:Connect(handleOverheadAdded))
		U.track(PG.DescendantAdded:Connect(function(d)
			if S.alive and d:IsA("TextLabel") then pcall(Hist.watchLabel, d) end
		end))

		U.track(ProximityPromptService.PromptShown:Connect(function(prompt)
			if not S.alive then return end
			if P.isSelectedSellPrompt(prompt) then
				P.observePrompt(prompt, S.sellPrompts, "ActionText", SELL_VISUAL)
			elseif P.isSelectedGrabPrompt(prompt) then
				P.observePrompt(prompt, S.grabPrompts, "ObjectText", GRAB_VISUAL_NAME)
			end
		end))

		U.track(workspace.DescendantAdded:Connect(function(d)
			if S.alive and d:IsA("ProximityPrompt") then
				task.defer(function()
					if S.alive and d.Parent then
						if P.isSelectedSellPrompt(d) then
							P.observePrompt(d, S.sellPrompts, "ActionText", SELL_VISUAL)
						elseif P.isSelectedGrabPrompt(d) then
							P.observePrompt(d, S.grabPrompts, "ObjectText", GRAB_VISUAL_NAME)
						end
					end
				end)
			end
		end))

		local cashDebris = workspace:FindFirstChild("Debris")
		if cashDebris then
			U.track(cashDebris.DescendantAdded:Connect(function(obj)
				if S.alive and obj.Name == "CashPad" and obj:IsA("SurfaceGui") then
					task.defer(function() if S.alive then C.watchCashPad(obj) end end)
				end
			end))
		end

		for _, screen in ipairs(PG:GetChildren()) do T.watchTradeScreen(screen) end
		U.track(PG.ChildAdded:Connect(function(ch)
			if S.alive and T.isTradeScreen(ch) then T.watchTradeScreen(ch) end
		end))
		U.track(PG.ChildRemoved:Connect(T.dropTradeScreen))

		U.track(CollectionService:GetInstanceAddedSignal("ClientRenderBrainrot"):Connect(function()
			if S.alive then H.rescanHeld() end
		end))
		U.track(LP.CharacterAdded:Connect(function()
			H.restoreHeld()
			task.delay(0.3, H.rescanHeld)
		end))

		task.defer(function()
			if S.alive then
				S.pendingRelocations.autoScan()
				if not next(S.bases) then B.applyBaseFull(true) end
			end
		end)

		U.output((S.source and "Modelo OK" or "MODELO NO DISPONIBLE")
			.. " | cartel auto sobre modelo (margen " .. tostring(S.overheadGap)
			.. " studs) | Noobini -> " .. tostring(TO) .. " | Grab E nombre + Sell F visual | CASH $0 +$1T/s visual | indice="
			.. tostring(S.cachedCount) .. " (ultima captura) | TRADE: Your siempre; Other solo si coincide con lista/alias")
	end

	-- ==================== LOCALIZADOR MANUAL (CTRL+F7) ====================
	do
		local function miniPrint(line)
			line = tostring(line)
			print("[SAB MINI] " .. line)
			S.miniLog[#S.miniLog + 1] = line
		end
		local function inPixelBounds(gui, px, py)
			local p, z = gui.AbsolutePosition, gui.AbsoluteSize
			return px >= p.X and px <= p.X + z.X and py >= p.Y and py <= p.Y + z.Y
		end
		local function miniProbe()
			local mouse = UserInputService:GetMouseLocation()
			local px, py = mouse.X, mouse.Y
			miniPrint("CTRL+F7 | Puntero " .. math.floor(px) .. "," .. math.floor(py))
			local picked = {}
			for _, st in pairs(S.tradeCards) do
				if st.selection.Parent and st.viewport and st.viewport.Parent then
					if inPixelBounds(st.selection, px, py) or inPixelBounds(st.viewport, px, py) then
						local candidates = {}
						for _, d in ipairs(st.selection:GetDescendants()) do
							if d:IsA("TextLabel") and d.Parent and d ~= st.title
								and d ~= st.notice and d.Name ~= "SAB_Preview_ArticuloReal"
								and inPixelBounds(d, px, py) then
								candidates[#candidates + 1] = d
							end
						end
						table.sort(candidates, function(a, b)
							return a.AbsoluteSize.X * a.AbsoluteSize.Y < b.AbsoluteSize.X * b.AbsoluteSize.Y
						end)
						for i, l in ipairs(candidates) do
							if i > 10 then break end
							miniPrint("GUI " .. U.path(l) .. " | Text=" .. tostring(l.Text)
								.. " | Size=" .. tostring(l.AbsoluteSize)
								.. " | TextSize=" .. tostring(l.TextSize)
								.. " | Visible=" .. tostring(l.Visible))
						end
						for _, l in ipairs(candidates) do
							if l.Visible and l.TextSize <= 18 and l.AbsoluteSize.Y <= 26 and l.Text:match("%S") then
								T.markMiniCaptionInvisible(st, l, true)
								picked[#picked + 1] = U.path(l)
								miniPrint("OCULTADO POR PUNTERO: " .. U.path(l))
								break
							end
						end
						local wm = st.worldModel
						if wm then
							for _, d in ipairs(wm:GetDescendants()) do
								if d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
									miniPrint("3D GUI " .. U.path(d) .. " | Enabled=" .. tostring(d.Enabled))
								elseif d:IsA("Humanoid") then
									miniPrint("Humanoid " .. U.path(d) .. " DisplayName=" .. tostring(d.DisplayName))
								end
							end
						end
					end
				end
			end
			if #picked == 0 then
				miniPrint("No encontre un TextLabel pequeno directamente bajo el puntero; guardando objetos GUI superpuestos")
				local ok, hits = pcall(function() return PG:GetGuiObjectsAtPosition(px, py) end)
				if ok then
					for i, l in ipairs(hits) do
						if i > 18 then break end
						miniPrint("HIT " .. U.path(l) .. " | Clase=" .. l.ClassName
							.. (l:IsA("TextLabel") and (" | Text=" .. tostring(l.Text)) or ""))
					end
				end
			end
			local result = table.concat(S.miniLog, "\n")
			if type(writefile) == "function" then pcall(writefile, "SAB_MiniTexto_Diagnostico.txt", result) end
			if type(setclipboard) == "function" then pcall(setclipboard, result) end
			miniPrint("Resultado guardado/copiado: SAB_MiniTexto_Diagnostico.txt")
		end

		U.track(UserInputService.InputBegan:Connect(function(input, processed)
			if not S.alive or processed or UserInputService:GetFocusedTextBox() then return end
			if input.KeyCode == Enum.KeyCode.F7
				and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
				miniProbe()
			end
		end))
		print("[SAB MINI] Localizador activo: si queda texto encima del elefante, pon el mouse SOBRE el minitexto y pulsa CTRL+F7")
	end
end
