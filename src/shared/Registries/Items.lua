--!strict
local Types = require(script.Parent.Parent.Types)

local Items: { [string]: Types.ItemDef } = {
	ont_box = {
		Id = "ont_box",
		Name = "Fiber ONT Box",
		ShortName = "ONT Box",
		Category = "Hardware",
		Cost = 45,
		StarterStock = 4,
		Color = Color3.fromRGB(235, 240, 245),
		Description = "Wall-mounted optical terminal that converts street fiber to Ethernet.",
	},
	router_budget = {
		Id = "router_budget",
		Name = "WiFi Router (AC1200)",
		ShortName = "Router",
		Category = "Hardware",
		Cost = 60,
		StarterStock = 4,
		Color = Color3.fromRGB(45, 52, 64),
		Description = "Dual-band starter router with WAN + 2 LAN ports.",
	},
	cable_fiber_drop = {
		Id = "cable_fiber_drop",
		Name = "Fiber Drop Cable",
		ShortName = "Fiber Cable",
		Category = "Cable",
		Cost = 20,
		StarterStock = 6,
		Color = Color3.fromRGB(250, 210, 50),
		Description = "Connects the street junction box to the indoor ONT box.",
	},
	cable_eth_patch = {
		Id = "cable_eth_patch",
		Name = "Ethernet Patch Cable",
		ShortName = "Ethernet",
		Category = "Cable",
		Cost = 10,
		StarterStock = 12,
		Color = Color3.fromRGB(48, 132, 245),
		Description = "Connects ONT to Router (WAN) and Router to Client PC / TV (LAN).",
	},
	cable_power_cord = {
		Id = "cable_power_cord",
		Name = "Router Power Cord",
		ShortName = "Power Cord",
		Category = "Cable",
		Cost = 8,
		StarterStock = 6,
		Color = Color3.fromRGB(58, 62, 68),
		Description = "Supplies AC power from the wall outlet to the router.",
	},
}

local Order: { Types.ItemId } = {
	"ont_box",
	"router_budget",
	"cable_fiber_drop",
	"cable_eth_patch",
	"cable_power_cord",
}

return {
	Defs = Items,
	Order = Order,
}
