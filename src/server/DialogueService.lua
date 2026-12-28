--!strict
-- DialogueService: Interactive branching conversations with every NPC in Brgy. San Isidro!
-- Pauses walking NPCs so they turn, wave, and gesture toward the player during conversation,
-- and resumes their patrol cleanly when the dialogue closes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Houses = require(Shared:WaitForChild("Registries"):WaitForChild("Houses"))

local CompanyStateService = require(script.Parent.CompanyStateService)
local JobValidatorService = require(script.Parent.JobValidatorService)
local TicketService = require(script.Parent.TicketService)
local NpcAnimator = require(script.Parent.NpcAnimator)

export type NpcTalkInfo = {
	NpcId: string,
	SpeakerName: string,
	RoleTag: string,
	Rig: Model?,
}

local DialogueService = {}

local activeSessions: { [Player]: { Rig: Model?, NpcId: string } } = {}

local function releaseRigForPlayer(player: Player)
	local sess = activeSessions[player]
	activeSessions[player] = nil
	if not sess or not sess.Rig or not sess.Rig.Parent then
		return
	end
	-- Keep paused only if another co-op player is currently talking to this exact NPC
	for otherPlayer, otherSess in pairs(activeSessions) do
		if otherPlayer ~= player and otherSess.Rig == sess.Rig then
			return
		end
	end
	NpcAnimator.setPaused(sess.Rig, false)
	NpcAnimator.setMode(sess.Rig, "IDLE")
end

local function describeHouseLocation(houseId: Types.HouseId): string
	if houseId == "house_3" then
		return "West end of Maple St (right across from Panaderia ni Mang Boy, Poste NAP-01)"
	elseif houseId == "house_1" then
		return "Center of Maple St (right across from Ate Liza's Sari-Sari Store, Poste NAP-02)"
	else
		return "East end of Maple St (across from the Covered Court & Waiting Shed, Poste NAP-03)"
	end
end

local function buildHomeownerSymptomHint(state: Types.HouseNetworkState, napLabel: string): string
	local issues: { string } = {}
	if not state.OntInstalled then
		table.insert(issues, "wala pang ONT fiber box sa wall panel")
	end
	if state.Fiber ~= "OK" then
		if state.Fiber == "CUT" then
			table.insert(issues, "naputol ata yung fiber drop cable mula sa Poste " .. napLabel)
		elseif state.Fiber == "LOOSE" then
			table.insert(issues, "umiilaw ng RED LOS yung ONT — maluwag ata yung fiber sa Poste " .. napLabel)
		else
			table.insert(issues, "kailangan pa i-patch yung fiber drop mula sa Poste " .. napLabel)
		end
	end
	if not state.RouterInstalled then
		table.insert(issues, "wala pang WiFi Router sa shelf")
	elseif state.Power ~= "OK" then
		table.insert(issues, "walang power yung WiFi Router sa 220V outlet")
	end
	if state.Wan ~= "OK" then
		table.insert(issues, "hindi nakakabit ng maayos yung blue WAN cable mula ONT papuntang Router")
	end
	if state.LanPC ~= "OK" then
		table.insert(issues, "walang internet yung Home Office PC ko (LAN1)")
	end
	if state.LanTV ~= "OK" then
		table.insert(issues, "offline din yung Smart TV sa sala (LAN2)")
	end

	if #issues == 0 then
		return "Chineck ko kani-kanina lang boss — mukhang konektado na lahat! Subukan niyo na i-Test at Submit sa Job Tablet!"
	end
	return "Ganito kasi nangyari boss: " .. table.concat(issues, ", tapos ") .. ". Pa-check naman po!"
end

local function buildPayload(info: NpcTalkInfo): Types.DialoguePayload
	local npcId = info.NpcId
	local active = TicketService.getActivePreset()
	local pending = TicketService.getPendingPreset()
	local rep = CompanyStateService.getReputation()
	local nodes: { [string]: Types.DialogueNode } = {}

	if npcId == "dispatcher" then
		local statusLine = "Tahimik pa ang linya ngayon, pero may tatawag o papasok na walk-in client any second!"
		if active then
			statusLine = string.format(
				'Active ticket mo ngayon kina %s sa %s ("%s"). Huwag kalimutan sumigaw ng "Ayo!" sa gate nila bago pumasok!',
				active.ClientName,
				active.Address,
				active.Title
			)
		elseif pending then
			local via = if pending.Source == "PHONE" then "tumatawag sa Dispatch Phone" else "nasa harap ng counter natin"
			statusLine = string.format(
				"Sakto! Si %s ay %s ngayon para sa %s (%s).",
				pending.ClientName,
				via,
				pending.Address,
				pending.Title
			)
		end

		nodes.start = {
			Text = "Uy partner! Welcome sa ByteLink Fiber San Isidro Branch. " .. statusLine,
			Choices = {
				{ Id = "c_ticket", Text = "Open Dispatch Ticket Screen", ServerAction = "OPEN_TICKET_MODAL", CloseAfter = true },
				{ Id = "c_leds", Text = "Remind me how ONT & Router LEDs work", NextNode = "leds" },
				{ Id = "c_map", Text = "Where are Lot 2, Lot 4, and Lot 8?", NextNode = "map" },
				{ Id = "c_bye", Text = "Copy that, back to work!", CloseAfter = true },
			},
		}
		nodes.leds = {
			Text = "Madali lang! Sa ONT: pag RED ang LOS, ibig sabihin walang signal galing sa Poste NAP box (gamitin ang Van Ladder!). Pag GREEN ang PON, pasok na ang fiber. Tapos kabit mo Power + blue WAN sa Router, at orange/green LAN sa PC at Smart TV para may tip!",
			Choices = {
				{ Id = "c_back", Text = "Where are the houses located?", NextNode = "map" },
				{ Id = "c_ok", Text = "Got it, salamat!", CloseAfter = true },
			},
		}
		nodes.map = {
			Text = "Tatlong main client lots tayo sa South side ng Maple St:\n• Lot 2 (West) — tapat ng Panaderia ni Mang Boy [Poste NAP-01]\n• Lot 4 (Center) — tapat ng Sari-Sari Store [Poste NAP-02]\n• Lot 8 (East) — tapat ng Covered Court & Waiting Shed [Poste NAP-03]",
			Choices = {
				{ Id = "c_ticket2", Text = "Check Dispatch Ticket", ServerAction = "OPEN_TICKET_MODAL", CloseAfter = true },
				{ Id = "c_done", Text = "Thanks partner!", CloseAfter = true },
			},
		}
	elseif npcId == "walkin_client" then
		if pending then
			nodes.start = {
				Text = string.format(
					'Ayo! Good day po! Ako si %s taga-%s. %s Kaya niyo po bang puntahan ngayon? Bayad kami ng $%d plus hanggang +$%d tip pag pulido!',
					pending.ClientName,
					pending.Address,
					pending.Summary,
					pending.BasePayout,
					pending.MaxTip
				),
				Choices = {
					{ Id = "c_accept", Text = "Accept Ticket & Head Out Now!", ServerAction = "ACCEPT_TICKET_FROM_CHAT", CloseAfter = true },
					{ Id = "c_ask", Text = "Where is your house & what devices do you use?", NextNode = "details" },
					{ Id = "c_card", Text = "View Full Dispatch Card", ServerAction = "OPEN_TICKET_MODAL", CloseAfter = true },
					{ Id = "c_wait", Text = "Sandali po, kuha lang ako ng gamit sa shelf.", CloseAfter = true },
				},
			}
			nodes.details = {
				Text = string.format(
					'Nasa %s yung bahay namin (%s). Gamit namin parehong Home Office PC (LAN1) at 4K Smart TV sa sala (LAN2). Pagdating niyo sa gate, sigaw lang kayo ng "Ayo!" para pagbuksan ko kayo!',
					pending.Address,
					describeHouseLocation(pending.HouseId)
				),
				Choices = {
					{ Id = "c_accept2", Text = "Sige po! Accept Ticket — kita tayo sa bahay niyo!", ServerAction = "ACCEPT_TICKET_FROM_CHAT", CloseAfter = true },
					{ Id = "c_later", Text = "Wait lang po, prepare ko lang ang Service Van.", CloseAfter = true },
				},
			}
		else
			nodes.start = {
				Text = "Salamat ulit boss! Mauuna na ako pauwi para abangan kayo sa gate namin!",
				Choices = {
					{ Id = "c_bye", Text = "Ingat po, sunod na kami!", CloseAfter = true },
				},
			}
		end
	elseif npcId == "homeowner" then
		local state = JobValidatorService.getState()
		local leds = JobValidatorService.computeLeds()
		local hDef = if active then Houses.Defs[active.HouseId] else Houses.Defs.house_1

		if leds.InternetOnline and leds.PcOnline and leds.TvOnline then
			nodes.start = {
				Text = "Grabe ang bilis na boss! Green na lahat sa router, online na yung Work PC ko (1000 Mbps) pati 4K Smart TV! I-Submit niyo na sa Job Tablet sa tabi ng pinto — may dagdag na tip ako para sa inyo!",
				Choices = {
					{ Id = "c_check", Text = "Glad to hear! Any other issues?", NextNode = "all_good" },
					{ Id = "c_sub", Text = "Awesome, submitting at the Job Tablet now!", CloseAfter = true },
				},
			}
			nodes.all_good = {
				Text = "Wala na boss, super solid ng gawa ng ByteLink! Salamat talaga, irerekomenda ko kayo sa mga kapitbahay!",
				Choices = {
					{ Id = "c_bye", Text = "Maraming salamat po!", CloseAfter = true },
				},
			}
		else
			nodes.start = {
				Text = string.format(
					"Tuloy po kayo boss! Salamat at nandito na ang ByteLink sa %s. Nasa kaliwang wall yung Network Panel namin, at nasa harap ng bakod yung Poste %s.",
					hDef.Address,
					hDef.NapLabel
				),
				Choices = {
					{ Id = "c_what", Text = "What happened to your WiFi connection?", NextNode = "symptom" },
					{ Id = "c_live", Text = "Can you check if your PC & Smart TV have internet now?", NextNode = "live_check" },
					{ Id = "c_where", Text = "Where is the street NAP box & Job Tablet?", NextNode = "layout" },
					{ Id = "c_work", Text = "Got it, let me wire it up!", CloseAfter = true },
				},
			}
			nodes.symptom = {
				Text = buildHomeownerSymptomHint(state, hDef.NapLabel),
				Choices = {
					{ Id = "c_live2", Text = "Check connection status right now", NextNode = "live_check" },
					{ Id = "c_ok", Text = "Copy that, I'll fix it right up!", CloseAfter = true },
				},
			}
			local statusParts: { string } = {}
			table.insert(statusParts, if leds.InternetOnline then "WiFi/WAN: ONLINE" else "WiFi/WAN: OFFLINE")
			table.insert(statusParts, if leds.PcOnline then "Office PC (LAN1): ONLINE" else "Office PC (LAN1): OFFLINE")
			table.insert(statusParts, if leds.TvOnline then "Smart TV (LAN2): ONLINE" else "Smart TV (LAN2): OFFLINE")
			nodes.live_check = {
				Text = "Sandali silipin ko... Heto status ngayon: " .. table.concat(statusParts, "  •  ") .. ". Kailangan online lahat bago i-Submit para full 5-star tip!",
				Choices = {
					{ Id = "c_hint", Text = "Remind me what seems loose or missing", NextNode = "symptom" },
					{ Id = "c_back", Text = "On it — sandali lang po!", CloseAfter = true },
				},
			}
			nodes.layout = {
				Text = string.format(
					"Yung Poste %s nasa labas lang ng gate — ilagay niyo yung yellow Extension Ladder mula sa bubong ng Van [G]. Pag tapos na lahat, pindutin yung Job Tablet stand malapit sa pinto para mag-Speed Test [E] at Submit [F]!",
					hDef.NapLabel
				),
				Choices = {
					{ Id = "c_thx", Text = "Salamat po!", CloseAfter = true },
				},
			}
		end
	elseif npcId == "sari_keeper" then
		local repLine = if rep >= 25
			then "Usap-usapan sa buong barangay ang bilis ng gawa ng ByteLink ah! Sikat na kayo!"
			elseif rep < 5 then "Naku suki, galingan niyo sa pag-ayos ng fiber ha — medyo mainit ulo ng mga nagla-lag sa ML!"
			else "Balita ko maraming nagpapakabit ng fiber ngayon dito sa Maple St!"

		nodes.start = {
			Text = "Ayo suki! Init ng araw ah! Gusto mo muna ng malamig na softdrinks at tinapay ($" .. Constants.MERIENDA_COST .. ") pampabilis kumilos?",
			Choices = {
				{
					Id = "c_buy",
					Text = string.format("Buy Cold Softdrinks & Bread ($%d — +Speed Boost)", Constants.MERIENDA_COST),
					ServerAction = "BUY_MERIENDA_SARI",
					CloseAfter = true,
				},
				{ Id = "c_dir", Text = "Ask for house directions on Maple St", NextNode = "directions" },
				{ Id = "c_chis", Text = "Anong balita dito sa Brgy. San Isidro?", NextNode = "gossip" },
				{ Id = "c_bye", Text = "Salamat Ate, mamaya ulit!", CloseAfter = true },
			},
		}
		nodes.directions = {
			Text = "Kabisado ko lahat ng lote dito! Lot 2 nasa West tapat ng Panaderia ni Mang Boy. Lot 4 itong katapat mismo ng tindahan ko! Lot 8 naman nasa East lampas ng Covered Basketball Court.",
			Choices = {
				{
					Id = "c_buy2",
					Text = string.format("Pabili na rin ng Merienda ($%d — +Speed Boost)", Constants.MERIENDA_COST),
					ServerAction = "BUY_MERIENDA_SARI",
					CloseAfter = true,
				},
				{ Id = "c_thx", Text = "Big help, salamat Ate!", CloseAfter = true },
			},
		}
		nodes.gossip = {
			Text = repLine .. ' Tsaka tandaan mo: laging sumigaw ng "Ayo! Tao po!" sa gate bago pumasok sa bahay ng client!',
			Choices = {
				{ Id = "c_ok", Text = "Haha noted Ate, salamat!", CloseAfter = true },
			},
		}
	elseif npcId == "bakery_keeper" then
		nodes.start = {
			Text = "Magandang araw boss! Bagong lutong mainit na pandesal at barakong kape ($4) — pampalakas umakyat ng poste ng fiber!",
			Choices = {
				{ Id = "c_buy", Text = "Buy Hot Pandesal & Kape ($4 — +Speed Boost)", ServerAction = "BUY_MERIENDA_BAKERY", CloseAfter = true },
				{ Id = "c_west", Text = "Ask about this West side of the barangay", NextNode = "west_info" },
				{ Id = "c_bye", Text = "Bango ng pandesal! Balik ako Mang Boy!", CloseAfter = true },
			},
		}
		nodes.west_info = {
			Text = "Tahimik at presko dito malapit sa Welcome Arch! Yung Lot 2 nasa tapat lang mismo ng panaderia ko, at yung Poste NAP-01 nasa kanto lang ng bakod nila.",
			Choices = {
				{ Id = "c_buy2", Text = "Sige pabili ng Hot Pandesal ($4 — +Speed Boost)!", ServerAction = "BUY_MERIENDA_BAKERY", CloseAfter = true },
				{ Id = "c_thx", Text = "Salamat po!", CloseAfter = true },
			},
		}
	elseif npcId == "court_neighbor" then
		nodes.start = {
			Text = "Uy boss ByteLink! Pagkatapos ng laro namin dito sa Covered Court, rekta rank game kami sa bahay — kaya salamat sa mabilis na fiber!",
			Choices = {
				{ Id = "c_game", Text = "Who's winning the barangay basketball game?", NextNode = "hoops" },
				{ Id = "c_tip", Text = "Any tips for getting bigger client tips?", NextNode = "pro_tip" },
				{ Id = "c_bye", Text = "Galingan sa tres pre!", CloseAfter = true },
			},
		}
		nodes.hoops = {
			Text = "Lamang ang Team Purok 2 ng dalawang puntos! Pero mamaya pag uwi, kailangan zero ping sa PC at 4K streaming sa TV.",
			Choices = {
				{ Id = "c_ok", Text = "Kami bahala sa fiber niyo!", CloseAfter = true },
			},
		}
		nodes.pro_tip = {
			Text = "Heto sikreto pre: bukod sa ONT at Router, i-check mo lagi kung naka-plug pareho yung PC LAN1 at Smart TV LAN2, tapos tapusin mo bago maubos ang SLA timer. Automatic malaki tip!",
			Choices = {
				{ Id = "c_thx", Text = "Solid tip, salamat pre!", CloseAfter = true },
			},
		}
	else
		-- Waiting Shed commuter & walking street pedestrians!
		local dirText = "Wala ka pang active ticket ngayon? Silip ka sa Dispatch Desk o kausapin mo yung customer na pumapasok sa ByteLink office!"
		if active then
			dirText = string.format(
				'Ah hinahanap mo kina %s (%s)? Nasa %s lang yun! Huwag kalimutan sumigaw ng "Ayo!" sa gate nila ha.',
				active.ClientName,
				active.Address,
				describeHouseLocation(active.HouseId)
			)
		end

		local greetings = {
			"Uy boss taga-ByteLink Fiber ka diba? Ang linis ng Service Van niyo ah! Kumusta biyahe?",
			"Magandang araw! Buti nagbukas na ng branch ang ByteLink dito sa Brgy. San Isidro, dati laging putol net namin eh!",
			"Ayo boss! Ingat sa pagtawid sa Maple St ha, medyo maraming dumadaang jeep at tricycle ngayon!",
		}
		local pick = greetings[(string.byte(npcId, #npcId) % #greetings) + 1]

		nodes.start = {
			Text = pick,
			Choices = {
				{
					Id = "c_where",
					Text = if active then ("Do you know where " .. active.Address .. " is?") else "Any neighbors looking for WiFi service?",
					NextNode = "directions",
				},
				{ Id = "c_rep", Text = "What do neighbors think of ByteLink Fiber?", NextNode = "rep_talk" },
				{ Id = "c_bye", Text = "Ingat po sa daan!", CloseAfter = true },
			},
		}
		nodes.directions = {
			Text = dirText,
			Choices = {
				{ Id = "c_thx", Text = "Maraming salamat!", CloseAfter = true },
			},
		}
		nodes.rep_talk = {
			Text = if rep >= 25
				then string.format("5-star na kayo dito (%d★ Rep)! Lahat ng kapitbahay ko gusto na lumipat sa ByteLink Unli Fiber!", rep)
				elseif rep >= 10 then string.format("Maganda feedback ng mga kapitbahay (%d★ Rep)! Tuloy niyo lang yung mabilis at maayos na wiring.", rep)
				else string.format("Bago pa lang kayo tinitingnan ng barangay (%d★ Rep) — pag pulido gawa niyo, kakalat agad good reviews!", rep),
			Choices = {
				{ Id = "c_nice", Text = "Makakaasa kayo boss!", CloseAfter = true },
			},
		}
	end

	return {
		NpcId = info.NpcId,
		SpeakerName = info.SpeakerName,
		RoleTag = info.RoleTag,
		StartNode = "start",
		Nodes = nodes,
	}
end

function DialogueService.openFor(player: Player, info: NpcTalkInfo)
	releaseRigForPlayer(player)
	activeSessions[player] = {
		Rig = info.Rig,
		NpcId = info.NpcId,
	}

	if info.Rig and info.Rig.Parent then
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local facePos = if hrp then hrp.Position else nil
		NpcAnimator.setPaused(info.Rig, true, facePos)
		NpcAnimator.setMode(info.Rig, "WAVE", 1.35, "TALK")
	end

	local payload = buildPayload(info)
	Net.getEvent("OpenDialogue"):FireClient(player, payload)
end

function DialogueService.init()
	Net.getEvent("DialogueAction").OnServerEvent:Connect(function(player, actionId)
		if type(actionId) ~= "string" then
			return
		end

		if actionId == "CLOSE_DIALOGUE" then
			releaseRigForPlayer(player)
		elseif actionId == "OPEN_TICKET_MODAL" then
			releaseRigForPlayer(player)
			Net.getEvent("ShowTicketModal"):FireClient(player)
		elseif actionId == "ACCEPT_TICKET_FROM_CHAT" then
			releaseRigForPlayer(player)
			local ok, msg = TicketService.acceptPending(player)
			CompanyStateService.notify(player, if ok then "success" else "warn", msg)
		elseif actionId == "BUY_MERIENDA_SARI" then
			releaseRigForPlayer(player)
			local ok, msg = CompanyStateService.buyMeriendaBoost(player, "Cold Softdrinks & Bread", Constants.MERIENDA_COST)
			CompanyStateService.notify(player, if ok then "success" else "warn", msg)
		elseif actionId == "BUY_MERIENDA_BAKERY" then
			releaseRigForPlayer(player)
			local ok, msg = CompanyStateService.buyMeriendaBoost(player, "Fresh Hot Pandesal & Kape", 4)
			CompanyStateService.notify(player, if ok then "success" else "warn", msg)
		end
	end)

	Players.PlayerRemoving:Connect(releaseRigForPlayer)
end

return DialogueService
