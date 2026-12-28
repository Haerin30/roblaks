--!strict
local Types = require(script.Parent.Parent.Types)

-- Three distinct playable Filipino homes along Maple St (Brgy. San Isidro)
-- Each shares the exact local architectural layout relative to (Cx, Cz) with PostX = Cx - 14.8!
local Houses: { [string]: Types.HouseDef } = {
	house_3 = {
		Id = "house_3",
		Address = "Lot 2, Maple St",
		NapLabel = "NAP-01",
		Cx = -104,
		Cz = 32,
		PostX = -118.8,
		WallColor = Color3.fromRGB(216, 236, 238), -- Mint / Sky Filipino bungalow
		RoofColor = Color3.fromRGB(48, 98, 148),   -- Blue corrugated GI roof
		SofaColor = Color3.fromRGB(86, 118, 138),
	},
	house_1 = {
		Id = "house_1",
		Address = "Lot 4, Maple St",
		NapLabel = "NAP-02",
		Cx = 32,
		Cz = 32,
		PostX = 17.2,
		WallColor = Color3.fromRGB(244, 232, 206), -- Classic warm cream bungalow
		RoofColor = Color3.fromRGB(58, 128, 92),   -- Green corrugated GI roof
		SofaColor = Color3.fromRGB(72, 98, 128),
	},
	house_2 = {
		Id = "house_2",
		Address = "Lot 8, Maple St",
		NapLabel = "NAP-03",
		Cx = 116,
		Cz = 32,
		PostX = 101.2,
		WallColor = Color3.fromRGB(246, 216, 194), -- Warm peach / terracotta house
		RoofColor = Color3.fromRGB(156, 68, 56),   -- Red-oxide corrugated GI roof
		SofaColor = Color3.fromRGB(128, 82, 72),
	},
}

local Order: { Types.HouseId } = {
	"house_3",
	"house_1",
	"house_2",
}

return {
	Defs = Houses,
	Order = Order,
}
