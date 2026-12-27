return function(G)
	local Assets = G.Assets
	local HttpService = G.HttpService
	local Runtime = G.Runtime
	local addButton = G.addButton
	local addSection = G.addSection
	local addSlider = G.addSlider
	local logWarning = G.logWarning
	local notify = G.notify
	local setLabel = G.setLabel

	local MUSIC_BASE = "https://raw.githubusercontent.com/southgomon/Gomon-Music/main/"
	local MIN_AUDIO_BYTES = 1000
	local LOAD_ATTEMPTS = 3
	local SoundService = game:GetService("SoundService")

	local httpGet = G.Http and G.Http.Get or function(url)
		local ok, body = pcall(game.HttpGet, game, url)

		if ok and type(body) == "string" and body ~= "" then
			return body
		end

		return nil, ok and "empty response" or tostring(body)
	end

	local function isSafeFileName(name)
		return not name:find("[/\\:%?#]") and not name:find("..", 1, true)
	end

	local Music = {
		Name = "Music",
		Active = false,
		Loading = false,
		Pending = false,
		Token = 0,
		Sound = nil,
		Dropdown = nil,
		StatusLabel = nil,
		State = {Index = 1, Volume = 1},
		Songs = {Names = {}, Files = {}, Default = 1}
	}

	function Music.SetStatus(text)
		setLabel(Music.StatusLabel, "Status: " .. tostring(text))
	end

	function Music.IsSupported()
		return type(isfile) == "function"
			and type(writefile) == "function"
			and type(getcustomasset) == "function"
	end

	function Music.Stop()
		Music.Token = Music.Token + 1
		Music.Pending = false
		Music.Active = false

		local sound = Music.Sound
		Music.Sound = nil

		if sound then
			pcall(sound.Stop, sound)
			pcall(sound.Destroy, sound)
		end

		Music.SetStatus("Stopped")
	end

	function Music.Shutdown()
		Music.Stop()
	end

	function Music.ReadList()
		local data = httpGet(MUSIC_BASE .. "songs.json", {Attempts = LOAD_ATTEMPTS, Cache = false})

		if type(data) ~= "string" then
			return nil
		end

		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, data)

		if ok and type(decoded) == "table" then
			return decoded
		end

		return nil
	end

	function Music.StoreList(list)
		local songs = Music.Songs
		local foundDefault = false

		table.clear(songs.Names)
		table.clear(songs.Files)
		songs.Default = 1

		for _, item in ipairs(list) do
			local valid = type(item) == "table"
				and type(item.name) == "string"
				and type(item.file) == "string"
				and item.name ~= ""
				and item.file ~= ""
				and isSafeFileName(item.file)

			if valid then
				songs.Names[#songs.Names + 1] = item.name
				songs.Files[#songs.Files + 1] = item.file

				if item.default == true and not foundDefault then
					foundDefault = true
					songs.Default = #songs.Names
				end
			end
		end
	end

	function Music.ApplyList()
		local names = Music.Songs.Names

		Music.State.Index = Music.Songs.Default

		local dropdown = Music.Dropdown

		if dropdown and type(dropdown.Refresh) == "function" then
			pcall(dropdown.Refresh, dropdown, names)
		end

		if dropdown and type(dropdown.Select) == "function" then
			pcall(dropdown.Select, dropdown, names[Music.State.Index])
		end
	end

	function Music.LoadList()
		if Music.Loading then
			return
		end

		Music.Loading = true

		task.spawn(function()
			local list = Music.ReadList()

			if list then
				Music.StoreList(list)
			end

			Music.Loading = false

			if not Runtime.Active then
				return
			end

			if #Music.Songs.Names == 0 then
				Music.Pending = false
				Music.SetStatus("Song list failed to load")
				logWarning("Music error: could not load songs.json")
				return
			end

			Music.ApplyList()
			Music.SetStatus("Stopped")

			if Music.Pending then
				Music.Pending = false
				Music.Play()
			end
		end)
	end

	function Music.FetchAsset(file, title)
		local path = Assets.Path("zenra_music_" .. file)

		Music.SetStatus("Checking " .. title .. "...")

		local okExists, exists = pcall(isfile, path)

		if not (okExists and exists) then
			Music.SetStatus("Downloading " .. title .. "...")

			local data, fetchError = httpGet(MUSIC_BASE .. file, {Attempts = LOAD_ATTEMPTS, Cache = false})

			if not data then
				Music.SetStatus("Download error: " .. tostring(fetchError))
				return nil
			end

			if #data <= MIN_AUDIO_BYTES then
				Music.SetStatus("Download invalid")
				return nil
			end

			local okWrite, errWrite = pcall(writefile, path, data)

			if not okWrite then
				Music.SetStatus("Save error: " .. tostring(errWrite))
				return nil
			end
		end

		Music.SetStatus("Preparing " .. title .. "...")

		local ok, asset = pcall(getcustomasset, path)

		if ok and type(asset) == "string" and asset ~= "" then
			return asset
		end

		Music.SetStatus("Asset error: " .. tostring(asset))
		return nil
	end

	function Music.Play()
		if not Music.IsSupported() then
			notify("Music", "Executor does not support custom audio.", 3)
			return
		end

		local songs = Music.Songs

		if #songs.Files == 0 then
			Music.Pending = true
			Music.SetStatus("Waiting for song list...")
			Music.LoadList()
			return
		end

		Music.Stop()

		local index = Music.State.Index
		local file = songs.Files[index] or songs.Files[1]
		local title = songs.Names[index] or songs.Names[1]
		local token = Music.Token

		Music.SetStatus("Loading " .. title .. "...")

		task.spawn(function()
			local ok, err = pcall(function()
				local asset = Music.FetchAsset(file, title)

				if not asset or not Runtime.Active or token ~= Music.Token then
					return
				end

				local sound = Instance.new("Sound")
				sound.Name = "ZenraMusic"
				sound.SoundId = asset
				sound.Volume = Music.State.Volume
				sound.Looped = true
				sound.Parent = SoundService

				Music.Sound = sound
				Music.Active = true
				sound:Play()
				Music.SetStatus("Playing: " .. title)
			end)

			if not ok then
				Music.SetStatus("Error: " .. tostring(err))
				logWarning("Music error: " .. tostring(err))
			end
		end)
	end

	function Music.BuildUi(tab)
		local section = addSection(tab, "Music")

		Music.StatusLabel = section:Section({
			Title = "Status: Stopped",
			TextSize = 14,
			TextTransparency = 0.3
		})

		Music.Dropdown = section:Dropdown({
			Title = "Song",
			Desc = "Choose which song to play",
			Flag = "Music_Song",
			Values = {"Loading..."},
			Value = "Loading...",
			Callback = function(option)
				local name = type(option) == "table" and (option.Title or option[1]) or option

				for index, songName in ipairs(Music.Songs.Names) do
					if songName == name then
						Music.State.Index = index
						break
					end
				end

				if Music.Active then
					Music.Play()
				end
			end
		})

		addSlider(section, "Music Volume", "Music_Volume", 0, 5, 1, function(value)
			Music.State.Volume = tonumber(value) or 1

			if Music.Sound then
				Music.Sound.Volume = Music.State.Volume
			end
		end)

		addButton(section, "PLAY", Music.Play)
		addButton(section, "STOP", Music.Stop)

		Music.LoadList()
		task.defer(Music.Play)
	end

	Runtime.OnShutdown(Music.Shutdown)

	G.Music = Music
end
