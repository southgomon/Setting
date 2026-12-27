return function(G)
	local Firebase = G.Firebase
	local Http = G.Http
	local HttpService = G.HttpService
	local LocalPlayer = G.LocalPlayer
	local logWarning = G.logWarning
	local MarketplaceService = G.MarketplaceService
	local Overlay = G.Overlay
	local Players = G.Players
	local ReportTab = G.ReportTab
	local RunService = G.RunService
	local Runtime = G.Runtime
	local Session = G.Session
	local TweenService = G.TweenService
	local addButton = G.addButton
	local addInfoLine = G.addInfoLine
	local addSection = G.addSection
	local isDeveloper = G.isDeveloper
	local isDeveloperId = G.isDeveloperId
	local newMaid = G.newMaid
	local notify = G.notify
	local setLabel = G.setLabel
	local spawnLoop = G.spawnLoop
	local trim = G.trim
	local window = G.window

	local httpRequest = (type(request) == "function" and request)
		or (type(http_request) == "function" and http_request)
		or (type(syn) == "table" and type(syn.request) == "function" and syn.request)

	local httpGet = G.Http and G.Http.Get or function(url)
		local ok, body = pcall(game.HttpGet, game, url)

		if ok and type(body) == "string" and body ~= "" then
			return body
		end

		return nil, ok and "empty response" or tostring(body)
	end

	do
		local host = type(Firebase) == "table" and type(Firebase.Url) == "string" and Firebase.Url:match("^https://([^/%?#]+)")

		if Http and host then
			Http.Hosts[host] = true
		end
	end

	local JSON_HEADERS = {["Content-Type"] = "application/json"}

	local function decodeJson(body)
		local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
		return ok and data or nil
	end

	local function isSuccess(response)
		return response
			and response.StatusCode
			and response.StatusCode >= 200
			and response.StatusCode < 300
	end

	local function isAuthFailure(response)
		local code = response and response.StatusCode
		return code == 401 or code == 403
	end

	local function firebaseUrl(path, token, query)
		local url = Firebase.Url .. path .. ".json"

		if token then
			url = url .. "?auth=" .. token
		end

		if query then
			url = url .. (token and "&" or "?") .. query
		end

		return url
	end

	local function sendRequest(options)
		if httpRequest then
			pcall(httpRequest, options)
		end
	end

	local function getJson(url)
		if not httpRequest then
			return nil
		end

		local ok, response = pcall(httpRequest, {Url = url, Method = "GET"})

		if not ok or not response then
			return nil
		end

		if not isSuccess(response) then
			return nil, response.StatusCode
		end

		local body = tostring(response.Body or "")

		if trim(body) == "null" then
			return {}
		end

		local data = decodeJson(body)

		if type(data) ~= "table" then
			return nil
		end

		return data
	end

	local function setupDeveloperTags()
		local marks, tracked, restHeights = {}, {}, {}
		local notice = nil

		local function clearMark(plr)
			local mark = marks[plr]
			marks[plr] = nil
			restHeights[plr] = nil

			if mark then
				pcall(mark.Destroy, mark)
			end
		end

		local function refreshMark(plr)
			if not Runtime.Active or not Overlay then
				return
			end

			local char = plr.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local head = char and char:FindFirstChild("Head")
			local torso = char and (
				char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
			)
			local mark = marks[plr]

			if not root or not head or not root:IsDescendantOf(workspace) then
				if mark then
					clearMark(plr)
				end
				return
			end

			if torso
				and torso.CFrame.UpVector.Y > 0.9
				and root.AssemblyLinearVelocity.Magnitude < 0.5
			then
				local y = head.Position.Y - root.Position.Y + 1.25

				if y > 1.5
					and y < 5
					and (not restHeights[plr] or math.abs(restHeights[plr] - y) > 0.1)
				then
					restHeights[plr] = y
				end
			end

			if not restHeights[plr] then
				restHeights[plr] = 3
			end

			if mark and mark.Parent then
				if mark.Adornee ~= root then
					mark.Adornee = root
				end
				return
			end

			mark = Instance.new("BillboardGui")
			mark.Name = "ZenraDeveloperTag"
			mark.Adornee = root
			mark.AlwaysOnTop = false
			mark.Size = UDim2.fromScale(2.6, 0.3)
			mark.StudsOffsetWorldSpace = Vector3.new(
				head.Position.X - root.Position.X,
				restHeights[plr],
				head.Position.Z - root.Position.Z
			)
			mark.MaxDistance = 100
			mark.Parent = Overlay

			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Text = "Developer"
			label.TextColor3 = Color3.new(1, 1, 1)
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.TextStrokeTransparency = 0.5
			label.TextStrokeColor3 = Color3.new(0, 0, 0)
			label.Parent = mark

			local limit = Instance.new("UITextSizeConstraint")
			limit.MinTextSize = 6
			limit.MaxTextSize = 28
			limit.Parent = label

			marks[plr] = mark
		end

		local function showNotice(message)
			if not Overlay then
				return
			end

			if notice then
				pcall(notice.Destroy, notice)
			end

			local text = Instance.new("TextLabel")
			text.AnchorPoint = Vector2.new(0.5, 0)
			text.Position = UDim2.new(0.5, 0, 0.12, 0)
			text.Size = UDim2.new(0.9, 0, 0, 24)
			text.BackgroundTransparency = 1
			text.Text = message or "Developer has joined the server"
			text.TextColor3 = Color3.new(1, 1, 1)
			text.Font = Enum.Font.GothamBold
			text.TextScaled = true
			text.TextStrokeTransparency = 0.4
			text.TextStrokeColor3 = Color3.new(0, 0, 0)
			text.ZIndex = 300
			text.Parent = Overlay

			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = 18
			limit.Parent = text

			notice = text

			task.delay(5, function()
				if notice ~= text or not text.Parent then
					return
				end

				pcall(function()
					TweenService:Create(
						text,
						TweenInfo.new(0.4),
						{TextTransparency = 1, TextStrokeTransparency = 1}
					):Play()
				end)

				task.delay(0.45, function()
					if notice == text then
						notice = nil
					end

					pcall(text.Destroy, text)
				end)
			end)
		end

		local function untrack(plr)
			local entry = tracked[plr]
			tracked[plr] = nil

			if entry then
				Session:Drop(entry)
			end

			clearMark(plr)
		end

		local function track(plr, announce)
			if tracked[plr] or not isDeveloper(plr) then
				return
			end

			local entry = newMaid()
			tracked[plr] = entry
			refreshMark(plr)

			entry:Connect(plr.CharacterAdded, function(char)
				task.spawn(function()
					char:WaitForChild("Head", 5)
					refreshMark(plr)
				end)
			end)

			entry:Connect(plr.CharacterRemoving, function()
				clearMark(plr)
			end)

			if announce and plr ~= LocalPlayer then
				showNotice()
			end
		end

		for _, plr in ipairs(Players:GetPlayers()) do
			track(plr, true)
		end

		Session:Connect(Players.PlayerAdded, function(plr)
			track(plr, true)
		end)

		Session:Connect(Players.PlayerRemoving, untrack)

		Session:Connect(RunService.RenderStepped, function()
			for plr, mark in pairs(marks) do
				local char = plr.Character
				local head = char and char:FindFirstChild("Head")
				local body = mark.Adornee
				local y = restHeights[plr]

				if head and body and y and body.Parent then
					mark.StudsOffsetWorldSpace = Vector3.new(
						head.Position.X - body.Position.X,
						y,
						head.Position.Z - body.Position.Z
					)
				end
			end
		end)

		spawnLoop(1, function()
			for plr in pairs(tracked) do
				if plr.Parent then
					refreshMark(plr)
				end
			end
		end)
	end

	local presenceJobKey = game.JobId ~= "" and game.JobId or "studio"

	local PRESENCE_ALIVE = 180
	local PRESENCE_DELETE = 600
	local REPORT_LIMIT = 15

	local function presenceUrl(userId, token, job)
		return firebaseUrl("/presence/" .. (job or presenceJobKey) .. "/" .. tostring(userId), token)
	end

	local function sendPresence()
		if not httpRequest then
			logWarning("Presence skipped: executor has no request().")
			return
		end

		local ok, response = pcall(httpRequest, {
			Url = presenceUrl(LocalPlayer.UserId),
			Method = "PUT",
			Headers = JSON_HEADERS,
			Body = HttpService:JSONEncode({
				name = LocalPlayer.Name,
				display = LocalPlayer.DisplayName,
				t = {[".sv"] = "timestamp"}
			})
		})

		if not ok or not isSuccess(response) then
			logWarning("Presence update failed: " .. tostring(ok and response and response.StatusCode or response))
		end
	end

	local function deletePresence(userId, token, job)
		sendRequest({
			Url = presenceUrl(userId, token, job),
			Method = "DELETE"
		})
	end

	local function newestTimestamp(data)
		local newest = 0

		for _, users in pairs(data) do
			if type(users) == "table" then
				for _, entry in pairs(users) do
					if type(entry) == "table" and type(entry.t) == "number" and entry.t > newest then
						newest = entry.t
					end
				end
			end
		end

		return newest
	end

	local function comparePresence(a, b)
		local aHere, bHere = a.job == presenceJobKey, b.job == presenceJobKey

		if aHere ~= bHere then
			return aHere
		end

		if a.job ~= b.job then
			return a.job < b.job
		end

		return a.name:lower() < b.name:lower()
	end

	local function fetchPresence(token)
		if not token then
			return nil
		end

		local data, status = getJson(firebaseUrl("/presence", token))

		if not data then
			return nil, status
		end

		local newest = newestTimestamp(data)
		local list, stale = {}, {}

		for job, users in pairs(data) do
			if type(users) == "table" then
				for userId, entry in pairs(users) do
					local id = tostring(userId)

					if type(entry) ~= "table" then
						stale[#stale + 1] = {job = job, id = id}
					else
						local age = type(entry.t) == "number" and (newest - entry.t) / 1000 or nil
						local ghost = job == presenceJobKey and not Players:GetPlayerByUserId(tonumber(id) or 0)

						if ghost or (age and age > PRESENCE_DELETE) then
							stale[#stale + 1] = {job = job, id = id}
						elseif not (age and age > PRESENCE_ALIVE) then
							list[#list + 1] = {
								job = job,
								id = id,
								name = tostring(entry.name or "?"),
								display = tostring(entry.display or ""),
								legacy = age == nil
							}
						end
					end
				end
			end
		end

		table.sort(list, comparePresence)

		return list, stale
	end

	local function checkControl()
		local body = httpGet(firebaseUrl("/control/" .. tostring(LocalPlayer.UserId)), {Cache = false, Attempts = 1})

		if type(body) ~= "string" or not Runtime.Active then
			return
		end

		local data = decodeJson(body)

		if type(data) ~= "table" then
			return
		end

		if type(data.ban) == "table" and not isDeveloper(LocalPlayer) then
			local reason = tostring(data.ban.reason or "")

			if reason == "" then
				reason = "You were kicked by the Developer."
			end

			LocalPlayer:Kick("Disconnected by Developer.\nReason: " .. reason)
			return
		end

		if data.kill == true then
			pcall(Runtime.Shutdown)
		end
	end

	local function clipText(value, limit)
		value = tostring(value or "")

		local length = utf8.len(value)

		if length and length > limit then
			value = value:sub(1, utf8.offset(value, limit + 1) - 1)
		end

		return value
	end

	local REPORT_LABELS = {
		bug = "BUG",
		song = "SONG",
		feature = "FEATURE"
	}

	local function fetchReports(token)
		local data, status = getJson(firebaseUrl("/reports", token, "orderBy=%22%24key%22&limitToLast=" .. REPORT_LIMIT))

		if not data then
			return nil, status
		end

		local keys = {}

		for key, entry in pairs(data) do
			if type(entry) == "table" then
				keys[#keys + 1] = key
			end
		end

		table.sort(keys, function(a, b)
			return a > b
		end)

		local list = {}

		for _, key in ipairs(keys) do
			list[#list + 1] = data[key]
		end

		return list
	end

	local function setupReports()
		local COOLDOWN = 60
		local MAX_LENGTH = 300
		local KIND_NAMES = {"Bug Report", "Song Request", "Feature Request"}
		local KIND_VALUES = {
			["Bug Report"] = "bug",
			["Song Request"] = "song",
			["Feature Request"] = "feature"
		}

		local selectedKind = KIND_NAMES[1]
		local lastSent = nil
		local sending = false
		local placeName = nil

		local section = addSection(ReportTab, "Send Report")

		addInfoLine(section, "Report a bug, request a song or a feature. Cooldown: " .. COOLDOWN .. "s.")

		section:Dropdown({
			Title = "Type",
			Values = KIND_NAMES,
			Value = selectedKind,
			Callback = function(option)
				local name = type(option) == "table" and (option.Title or option[1]) or option

				if KIND_VALUES[name] then
					selectedKind = name
				end
			end
		})

		local messageInput = section:Input({
			Title = "Message",
			Placeholder = "Describe the bug or write the song name",
			Value = ""
		})

		local function validate(text)
			if text == "" then
				return "Write a message first."
			end

			if #text > MAX_LENGTH then
				return "Message is too long (max " .. MAX_LENGTH .. ")."
			end

			if not httpRequest then
				return "Your executor does not support HTTP requests."
			end

			if lastSent then
				local remaining = COOLDOWN - (os.clock() - lastSent)

				if remaining > 0 then
					return "Wait " .. math.ceil(remaining) .. " seconds."
				end
			end

			return nil
		end

		local function resolvePlaceName()
			if not placeName then
				local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, game.PlaceId)
				placeName = ok and type(info) == "table" and clipText(info.Name, 60) or "?"
			end

			return placeName
		end

		addButton(section, "SEND", function()
			if sending then
				return
			end

			local text = trim(messageInput.Value)
			local problem = validate(text)

			if problem then
				notify("Report", problem)
				return
			end

			sending = true

			task.spawn(function()
				local place = resolvePlaceName()

				local ok, response = pcall(httpRequest, {
					Url = firebaseUrl("/reports"),
					Method = "POST",
					Headers = JSON_HEADERS,
					Body = HttpService:JSONEncode({
						type = KIND_VALUES[selectedKind],
						text = text,
						uid = tostring(LocalPlayer.UserId),
						name = LocalPlayer.Name,
						display = LocalPlayer.DisplayName,
						place = tostring(game.PlaceId),
						game = place,
						job = presenceJobKey,
						t = {[".sv"] = "timestamp"}
					})
				})

				sending = false

				if ok and isSuccess(response) then
					lastSent = os.clock()
					pcall(messageInput.Set, messageInput, "")
					notify("Report", "Sent. Thank you!")
				else
					notify("Report", "Failed to send. Try again later.", 3)
				end
			end)
		end)
	end

	local SESSION_EXPIRED = "Session expired, tap Unlock Premium again."

	local function formatPresenceList(list, selfId)
		local lines, count, servers, legacy = {}, 0, 0, false
		local currentJob = nil

		local function membersOf(job)
			local members = 0

			for _, other in ipairs(list) do
				if other.job == job and other.id ~= selfId then
					members = members + 1
				end
			end

			return members
		end

		for _, entry in ipairs(list) do
			if entry.id ~= selfId then
				if entry.job ~= currentJob then
					currentJob = entry.job
					servers = servers + 1

					local title = currentJob == presenceJobKey and "This server" or "Server " .. string.sub(currentJob, 1, 6)
					lines[#lines + 1] = title .. " (" .. membersOf(currentJob) .. ")"
				end

				count = count + 1
				legacy = legacy or entry.legacy

				lines[#lines + 1] = count
					.. ". " .. entry.display
					.. " (@" .. entry.name .. ") - " .. entry.id
					.. (entry.legacy and " *" or "")
			end
		end

		table.insert(lines, 1, "Script users: " .. count .. " in " .. servers .. " server(s), not counting you")

		if legacy then
			lines[#lines + 1] = "* old script version, online status not verified"
		end

		return table.concat(lines, "\n")
	end

	local function formatReports(list)
		local lines = {"Reports: " .. #list}

		for index, item in ipairs(list) do
			local kind = REPORT_LABELS[item.type] or "BUG"
			local when = type(item.t) == "number" and os.date("%d/%m %H:%M", math.floor(item.t / 1000)) or "?"

			lines[#lines + 1] = index
				.. ". [" .. kind .. "] "
				.. tostring(item.display or item.name or "?")
				.. " (@" .. tostring(item.name or "?")
				.. ", " .. tostring(item.uid or "?") .. ") "
				.. when
				.. "\n" .. tostring(item.text or "")
		end

		return table.concat(lines, "\n\n")
	end

	local function setupPremiumAdmin()
		local idToken = nil
		local unlocked = false

		local function signIn(password)
			local ok, response = pcall(httpRequest, {
				Url = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=" .. Firebase.ApiKey,
				Method = "POST",
				Headers = JSON_HEADERS,
				Body = HttpService:JSONEncode({
					email = Firebase.AdminEmail,
					password = password,
					returnSecureToken = true
				})
			})

			if not ok or not response or not response.Body then
				return false, "Request failed."
			end

			local decoded = decodeJson(response.Body)

			if not decoded then
				return false, "Unreadable response."
			end

			if decoded.idToken then
				return true, decoded.idToken
			end

			return false, (decoded.error and decoded.error.message) or "Login failed."
		end

		local function putNode(path, body, token)
			local ok, response = pcall(httpRequest, {
				Url = firebaseUrl(path, token),
				Method = "PUT",
				Headers = JSON_HEADERS,
				Body = body
			})

			if ok and isSuccess(response) then
				return true
			end

			return false, ok and response or nil
		end

		local function resolveTargetId(raw)
			raw = trim(raw)

			if raw == "" then
				return nil
			end

			local asNumber = tonumber(raw)

			if asNumber then
				return asNumber
			end

			local lowered = raw:lower()

			for _, plr in ipairs(Players:GetPlayers()) do
				if plr.Name:lower() == lowered or plr.DisplayName:lower() == lowered then
					return plr.UserId
				end
			end

			return nil
		end

		local function requireToken()
			if not idToken then
				notify("Premium", SESSION_EXPIRED, 3)
			end

			return idToken
		end

		local function adminCall(path, body, onSuccess, describeFailure)
			local token = requireToken()

			if not token then
				return
			end

			task.spawn(function()
				local ok, response = putNode(path, body, token)

				if ok then
					onSuccess()
					return
				end

				local expired = isAuthFailure(response)

				if expired then
					idToken = nil
				end

				notify("Premium", describeFailure(response, expired), 3)
			end)
		end

		local PremiumTab = window:Tab({Title = "★Premium★", Icon = "crown"})
		local adminSection = addSection(PremiumTab, "Premium Login")

		local passwordInput = adminSection:Input({
			Title = "Password",
			Placeholder = "Enter password then Unlock Premium",
			Value = ""
		})

		local function buildAdminControls()
			local targetInput = adminSection:Input({
				Title = "Target UserId / Username",
				Placeholder = "UserId or player name",
				Value = ""
			})

			local function requireTarget()
				local targetId = resolveTargetId(targetInput.Value)

				if not targetId then
					notify("Premium", "Target not found.")
				end

				return targetId
			end

			local function controlPath(targetId, node)
				return "/control/" .. tostring(targetId) .. "/" .. node
			end

			local function sendKill(value)
				local targetId = requireTarget()

				if not targetId then
					return
				end

				adminCall(
					controlPath(targetId, "kill"),
					value and "true" or "null",
					function()
						notify("Premium", (value and "Kill" or "Restore") .. " sent.")
					end,
					function(response, expired)
						if expired then
							return SESSION_EXPIRED
						end

						return "Failed: " .. tostring(response and (response.StatusMessage or response.Body) or "Request failed.")
					end
				)
			end

			addButton(adminSection, "KILL SCRIPT TARGET", function()
				sendKill(true)
			end)

			addButton(adminSection, "RESTORE TARGET", function()
				sendKill(false)
			end)

			local reasonInput = adminSection:Input({
				Title = "Kick Message",
				Placeholder = "Kick message",
				Value = ""
			})

			addButton(adminSection, "KICK ALWAYS", function()
				local targetId = requireTarget()

				if not targetId then
					return
				end

				if targetId == LocalPlayer.UserId then
					notify("Premium", "You cannot kick yourself.")
					return
				end

				if isDeveloperId(targetId) then
					notify("Premium", "Developers cannot be kicked.")
					return
				end

				local reason = trim(reasonInput.Value)

				if reason == "" then
					reason = "You were kicked by the Developer."
				end

				adminCall(
					controlPath(targetId, "ban"),
					HttpService:JSONEncode({reason = reason, t = os.time(), by = LocalPlayer.Name}),
					function()
						notify("Premium", "Kick always set for " .. tostring(targetId) .. ".")
					end,
					function()
						return "Kick always failed."
					end
				)
			end)

			addButton(adminSection, "CANCEL KICK", function()
				local targetId = requireTarget()

				if not targetId then
					return
				end

				adminCall(
					controlPath(targetId, "ban"),
					"null",
					function()
						notify("Premium", "Kick cancelled.")
					end,
					function()
						return "Cancel kick failed."
					end
				)
			end)

			local listLabel = adminSection:Section({
				Title = "Script users: tap REFRESH LIST",
				TextSize = 14
			})

			local refreshing = false

			local function refreshList()
				if refreshing then
					return
				end

				local token = requireToken()

				if not token then
					return
				end

				refreshing = true

				local list, stale = fetchPresence(token)

				if not list then
					local denied = stale == 401 or stale == 403

					setLabel(
						listLabel,
						denied and "Script users: permission denied, publish the new Firebase rules"
							or "Script users: failed to load"
					)

					refreshing = false
					return
				end

				setLabel(listLabel, formatPresenceList(list, tostring(LocalPlayer.UserId)))

				for index = 1, math.min(#stale, 20) do
					local item = stale[index]
					deletePresence(item.id, token, item.job)
				end

				refreshing = false
			end

			addButton(adminSection, "REFRESH LIST", function()
				task.spawn(refreshList)
			end)

			local reportSection = addSection(PremiumTab, "Player Reports")

			local reportLabel = reportSection:Section({
				Title = "Reports: tap REFRESH REPORTS",
				TextSize = 14
			})

			local loadingReports = false

			addButton(reportSection, "REFRESH REPORTS", function()
				if loadingReports then
					return
				end

				local token = requireToken()

				if not token then
					return
				end

				loadingReports = true

				task.spawn(function()
					local list, status = fetchReports(token)
					loadingReports = false

					if list then
						setLabel(reportLabel, formatReports(list))
					elseif status == 401 or status == 403 then
						idToken = nil
						notify("Premium", SESSION_EXPIRED, 3)
					else
						setLabel(reportLabel, "Reports: failed to load")
					end
				end)
			end)

			addButton(reportSection, "CLEAR ALL REPORTS", function()
				adminCall(
					"/reports",
					"null",
					function()
						setLabel(reportLabel, "Reports: 0")
						notify("Premium", "All reports cleared.")
					end,
					function()
						return "Clear reports failed."
					end
				)
			end)
		end

		addButton(adminSection, "Unlock Premium", function()
			if passwordInput.Value == "" then
				notify("Premium", "Enter the password first.")
				return
			end

			task.spawn(function()
				local ok, tokenOrMessage = signIn(passwordInput.Value)

				if not ok then
					notify("Premium", "Wrong password: " .. tostring(tokenOrMessage), 3)
					return
				end

				idToken = tokenOrMessage
				pcall(passwordInput.Set, passwordInput, "")

				if not unlocked then
					unlocked = true
					buildAdminControls()
				end

				notify("Premium", "Premium unlocked.")
			end)
		end)
	end

	setupDeveloperTags()
	setupReports()
	setupPremiumAdmin()

	do
		local busy = {}

		local function runOnce(name, fn)
			if busy[name] then
				return
			end

			busy[name] = true

			task.spawn(function()
				pcall(fn)
				busy[name] = nil
			end)
		end

		runOnce("presence", sendPresence)

		local ticks = 0

		spawnLoop(15, function()
			runOnce("control", checkControl)

			ticks = ticks + 1

			if ticks % 4 == 0 then
				runOnce("presence", sendPresence)
			end
		end)

		Session:Connect(Players.PlayerRemoving, function(plr)
			if plr == LocalPlayer or isDeveloper(LocalPlayer) then
				task.spawn(deletePresence, plr.UserId, nil)
			end
		end)

		Runtime.OnShutdown(function()
			task.spawn(deletePresence, LocalPlayer.UserId, nil)
		end)
	end
end
