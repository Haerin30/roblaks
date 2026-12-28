--!strict
export type CableCondition = "MISSING" | "LOOSE" | "CUT" | "OK"

export type ItemId =
	"ont_box"
	| "router_budget"
	| "cable_fiber_drop"
	| "cable_eth_patch"
	| "cable_power_cord"

export type ItemDef = {
	Id: ItemId,
	Name: string,
	ShortName: string,
	Category: "Hardware" | "Cable",
	Cost: number,
	StarterStock: number,
	Color: Color3,
	Description: string,
}

export type HouseId = "house_1" | "house_2" | "house_3"

export type HouseDef = {
	Id: HouseId,
	Address: string,
	NapLabel: string,
	Cx: number,
	Cz: number,
	PostX: number,
	WallColor: Color3,
	RoofColor: Color3,
	SofaColor: Color3,
}

export type TicketSource = "PHONE" | "WALK_IN"

export type FaultPreset = {
	Id: string,
	HouseId: HouseId,
	Source: TicketSource,
	ClientName: string,
	Address: string,
	Title: string,
	Summary: string,
	BasePayout: number,
	MaxTip: number,
	SLASeconds: number,
	RequiredItems: { [ItemId]: number },
	InitialState: HouseNetworkState,
}

export type HouseNetworkState = {
	StreetBoxOk: boolean,
	OntInstalled: boolean,
	Fiber: CableCondition,
	RouterInstalled: boolean,
	Power: CableCondition,
	Wan: CableCondition,
	LanPC: CableCondition,
	LanTV: CableCondition,
}

export type LedSnapshot = {
	OntPwr: string,
	OntPon: string,
	OntLos: string,
	RouterPwr: string,
	RouterWan: string,
	RouterLan1: string,
	RouterLan2: string,
	RouterWifi: string,
	PcOnline: boolean,
	TvOnline: boolean,
	InternetOnline: boolean,
}

export type DiagnosticLine = {
	Label: string,
	Ok: boolean,
	Detail: string,
}

export type JobReport = {
	TicketTitle: string,
	ClientName: string,
	Quality: number,
	Rating: "GOOD" | "PASS" | "BAD" | "ABANDONED",
	BasePayout: number,
	TipBonus: number,
	TotalCashDelta: number,
	RepDelta: number,
	ElapsedSeconds: number,
	SLASeconds: number,
	Diagnostics: { DiagnosticLine },
	IsPreview: boolean,
}

export type ActiveTicketSnapshot = {
	Id: string,
	HouseId: HouseId,
	Source: TicketSource,
	ClientName: string,
	Address: string,
	Title: string,
	Summary: string,
	BasePayout: number,
	MaxTip: number,
	SLASeconds: number,
	StartedAt: number,
	RequiredItems: { [string]: number },
}

export type CompanySnapshot = {
	Version: string,
	Cash: number,
	Reputation: number,
	JobsCompleted: number,
	VanLevel: number,
	BranchStock: { [string]: number },
	VanCargo: { [string]: number },
	Carry: { [string]: number },
	CarryCount: number,
	CarryLimit: number,
	VanCargoCount: number,
	VanCargoLimit: number,
	PendingTicket: ActiveTicketSnapshot?,
	ActiveTicket: ActiveTicketSnapshot?,
	LedState: LedSnapshot?,
	HasLadder: boolean,
	LadderPlaced: boolean,
	PlacedHouseId: string?,
	NapOpen: boolean,
	GateUnlocked: boolean,
}

export type DialogueChoice = {
	Id: string,
	Text: string,
	NextNode: string?,
	ServerAction: string?,
	CloseAfter: boolean?,
}

export type DialogueNode = {
	Text: string,
	Choices: { DialogueChoice },
}

export type DialoguePayload = {
	NpcId: string,
	SpeakerName: string,
	RoleTag: string,
	StartNode: string,
	Nodes: { [string]: DialogueNode },
}

return {}
