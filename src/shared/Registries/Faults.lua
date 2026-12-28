--!strict
local Types = require(script.Parent.Parent.Types)

local FaultPresets: { Types.FaultPreset } = {
	{
		Id = "new_install_maple",
		Source = "PHONE",
		ClientName = "Maya Santos",
		Address = "104 Maple St",
		Title = "New Fiber Install",
		Summary = "Just moved in! Need an ONT, router, power, fiber drop, WAN, plus LAN wired to my PC and Smart TV.",
		BasePayout = 180,
		MaxTip = 65,
		SLASeconds = 210,
		RequiredItems = {
			ont_box = 1,
			router_budget = 1,
			cable_fiber_drop = 1,
			cable_eth_patch = 3,
			cable_power_cord = 1,
		},
		InitialState = {
			StreetBoxOk = true,
			OntInstalled = false,
			Fiber = "MISSING",
			RouterInstalled = false,
			Power = "MISSING",
			Wan = "MISSING",
			LanPC = "MISSING",
			LanTV = "MISSING",
		},
	},
	{
		Id = "walkin_cut_fiber",
		Source = "WALK_IN",
		ClientName = "Devon Reyes",
		Address = "Lot 4, Maple St (Brgy. San Isidro)",
		Title = "No Internet — Cut Fiber at Poste NAP-01",
		Summary = "Our overhead drop from Poste NAP-01 got clipped! Grab the yellow ladder off the van roof, climb up to open NAP-01, replace the fiber, and reseat power/PC LAN.",
		BasePayout = 140,
		MaxTip = 50,
		SLASeconds = 180,
		RequiredItems = {
			cable_fiber_drop = 1,
			cable_eth_patch = 1,
		},
		InitialState = {
			StreetBoxOk = true,
			OntInstalled = true,
			Fiber = "CUT",
			RouterInstalled = true,
			Power = "LOOSE",
			Wan = "OK",
			LanPC = "LOOSE",
			LanTV = "OK",
		},
	},
	{
		Id = "call_tv_and_wan",
		Source = "PHONE",
		ClientName = "Liam Cruz",
		Address = "104 Maple St",
		Title = "WiFi Drops & TV Offline",
		Summary = "WAN light stays off and our living room Smart TV needs a wired Ethernet line for streaming.",
		BasePayout = 125,
		MaxTip = 45,
		SLASeconds = 160,
		RequiredItems = {
			cable_eth_patch = 1,
		},
		InitialState = {
			StreetBoxOk = true,
			OntInstalled = true,
			Fiber = "OK",
			RouterInstalled = true,
			Power = "OK",
			Wan = "LOOSE",
			LanPC = "OK",
			LanTV = "MISSING",
		},
	},
}

return {
	Presets = FaultPresets,
}
