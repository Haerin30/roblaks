--!strict
local Constants = {}

Constants.VERSION = "0.2.2"
Constants.GAME_NAME = "WiFi Service Simulator"

Constants.STARTING_CASH = 300
Constants.STARTING_REPUTATION = 0
Constants.STARTING_VAN_LEVEL = 1
Constants.MAX_CARRY_ITEMS = 6
Constants.VAN_CARGO_CAPACITY = 10

Constants.GOOD_QUALITY_THRESHOLD = 80
Constants.PASS_QUALITY_THRESHOLD = 50
Constants.ABANDON_REP_PENALTY = -8
Constants.BAD_SERVICE_REP_PENALTY = -6
Constants.PASS_REP_GAIN = 4
Constants.GOOD_REP_GAIN = 10

Constants.LED_COLORS = {
	OFF = Color3.fromRGB(35, 38, 42),
	GREEN = Color3.fromRGB(58, 226, 118),
	AMBER = Color3.fromRGB(255, 191, 56),
	RED = Color3.fromRGB(240, 68, 68),
	BLUE = Color3.fromRGB(64, 178, 255),
}

Constants.CABLE_COLORS = {
	FIBER = Color3.fromRGB(250, 210, 50), -- Yellow armored fiber drop
	WAN = Color3.fromRGB(48, 132, 245),   -- Blue WAN patch cable
	LAN_PC = Color3.fromRGB(245, 130, 48),-- Orange LAN cable to PC
	LAN_TV = Color3.fromRGB(60, 200, 120),-- Green LAN cable to Smart TV
	POWER = Color3.fromRGB(32, 34, 38),   -- Dark power cord
}

Constants.INTERACT_DISTANCE = 10
Constants.MERIENDA_COST = 5
Constants.BASE_WALK_SPEED = 16
Constants.BOOST_WALK_SPEED = 22
Constants.BOOST_DURATION = 90

-- Optional: paste specific Roblox friend UserIds here if testing in Local Server (where Player1 has UserId -1).
-- In normal Studio Play (F5) and live Roblox games, your real Roblox friends are fetched automatically!
Constants.PINNED_FRIEND_IDS = {} :: { number }

return Constants
