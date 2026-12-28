# WiFi Service Simulator — System Design Document

> **Status:** Active Build — `v0.2.0` (Expanded Barangay, Animated NPCs, Passing Traffic, `"Ayo!"` Gate Tradition & NPC Conversations)
> **Target Version:** `0.1.0` (Vertical Slice) → `0.2.0` (Living Barangay & Multi-House World) → `0.4.0` (Full Core Loop)
> **Genre:** Realistic-lite ISP Field Technician Simulator (Solo / 1–4 Player Co-op)
> **Camera:** First-Person Only (`CameraMode.LockFirstPerson`)
> **Art Direction:** Stylized Low-Poly (clean geometry, readable silhouettes, color-coded cables & LEDs)

---

## 1. High-Level Vision & Core Loop

Players run a small neighborhood **WiFi Service Branch** together (1–4 players sharing one company, cash, inventory, tools, and active tickets).

**30-Second Loop (On-Site):**
1. Inspect the client's setup (walk room-to-room with **Signal Scanner** or inspect ports/LEDs).
2. Diagnose the issue (missing hardware, loose/cut cable, dead modem, street junction fault, bad placement, or router misconfiguration).
3. Fix physically (mount ONT/router, plug power/fiber/Ethernet, crimp/replace cable, add extender) and logically (open **Router Admin UI** to configure SSID, password, DHCP/DNS, or firmware).
4. Run the **Speed & Signal Test** across key rooms to hit the ticket's pass threshold.

**5-Minute Loop (Branch ↔ Neighborhood):**
1. Receive calls (phone desk) or walk-in clients (reception counter) at the **Company Branch**.
2. Review ticket summary, required parts, and payout → accept ticket (assigns house).
3. Load required routers/cables/extenders from branch shelves into player inventory or the **Basic Service Van** cargo.
4. Drive the Service Van (or walk nearby) to the client's house in the compact town.
5. Complete ticket → earn **Base Payout + Good Service Tip** (or take a **Reputation penalty** for bad/incomplete service) → return to branch to restock parts, buy better tools/van/branch upgrades, and unlock harder multi-fault tickets.

---

## 2. Architecture (Server / Client / Shared)

Mapped directly to the dedicated-server / client separation in Minecraft modding:

```mermaid
flowchart LR
    subgraph Shared["ReplicatedStorage (Shared)"]
        Defs["Config Registries<br/>(Items, Tools, Faults, Upgrades, Houses)"]
        Types["Data Types & Enums"]
        Net["Remote Contracts<br/>(Events & Functions)"]
    end

    subgraph Server["ServerScriptService (Authoritative)"]
        State["CompanyStateService<br/>(Cash, Rep, Crew, Inventory, Upgrades)"]
        Ticket["TicketService<br/>(Call/Walk-in Generator, Active Jobs)"]
        Job["JobValidatorService<br/>(Wiring Graph, Router Config, Signal Math)"]
        World["TownService<br/>(House Spawner, Street Junction Boxes, NPCs)"]
        Van["VehicleService<br/>(Service Van Spawning & Cargo)"]
        Save["PersistenceService<br/>(DataStoreService, Load/Save)"]
    end

    subgraph Client["StarterPlayerScripts / StarterGui (Client)"]
        HUD["HUD & Ticket Board UI"]
        RouterUI["Router Admin Panel UI<br/>(SSID, Pass, DHCP/DNS, Firmware)"]
        Scanner["Signal Scanner Overlay<br/>(dBm Bars & Room Coverage)"]
        Interact["Interaction Controller<br/>(Prompts, Cable Aiming, Placement)"]
        AudioVFX["Audio & VFX Controller"]
    end

    Shared --> Server
    Shared --> Client
    Client -- "Remote Requests<br/>(validated on server)" --> Server
    Server -- "State Snapshots / Events" --> Client
```

### Core Engineering Rules
- **Server-authoritative truth:** Cash, inventory, ticket payouts, wiring connections, router settings, and speed/signal pass checks are *never* trusted from the client.
- **Data-driven registries:** Every item, fault type, upgrade, tool, and house template lives in a module under `ReplicatedStorage/Shared/Registries/` so new content can be added without rewriting core services.
- **Deterministic signal model:** Signal strength (`dBm`) in each room is computed on the server from router tier, distance, wall attenuation count, interference/channel, and extender relay links. Clients render the server-computed values cleanly.

---

## 3. Core Systems Breakdown

### 3.1 Branch & Ticket Dispatch
- **Ticket sources:**
  - **Phone Calls:** Branch desk phone rings with an indicator; answering opens incoming ticket popup.
  - **Walk-in Clients:** Low-poly NPC walks through the branch door to the reception counter with a speech bubble / prompt.
- **Ticket types:**
  1. `NEW_INSTALL` — Mount ONT/modem/router, wire power + fiber + Ethernet, configure SSID/password, pass room coverage test.
  2. `WIRING_REPAIR` — Diagnose unplugged power, loose/cut Ethernet, damaged fiber drop, or wrong port (WAN vs LAN).
  3. `CONFIG_FIX` — Fix wrong SSID/password, IP/DHCP conflict, bad DNS, or stuck firmware/reboot needed.
  4. `SIGNAL_COVERAGE` — Relocate router away from thick walls/corner and/or install a mesh node / extender to eliminate dead zones.
  5. `EXTERNAL_OUTAGE` — Inspect and repair/reset the street junction box outside the house or swap a fried modem/router.
  6. `MIXED_PRO` (later tier) — Combines 2–3 faults in one house for high payout.

### 3.2 Physical Network Graph (per House)
Every house defines a small directed **node/port graph** validated by `JobValidatorService`:

```text
[Street Junction Box] --(Fiber)--> [ONT / Wall Box] --(WAN Ethernet)--> [Router / Modem] --(LAN Ethernet)--> [Client PC / TV]
                                                                               |                    |
                                                                       [Power Outlet]        [Wireless / Mesh]
                                                                                                    |
                                                                                              [House Rooms]
```

Each node has explicit state:
- `Installed` (`boolean`), `Health` (`OK` | `DAMAGED` | `FRIED`), `Powered` (`boolean`)
- `Ports` (e.g., `FIBER_IN`, `WAN`, `LAN_1`, `LAN_2`, `POWER`, `PC_ETH`, `TV_ETH`) with connected link references & cable condition (`OK` | `LOOSE` | `CUT`)
- **Failure cascade:** If the street box is damaged, power is off, or a cable is cut/loose, the LED status changes (e.g., `Power: Green`, `Fiber/LOS: Blinking Red`, `Internet: Amber/Off`), giving players realistic visual clues *before* they even open the admin UI.

### 3.3 Router Admin UI (Realistic-Lite)
Opened via a laptop/tablet tool or interacting with the router once powered:
- **Status tab:** Live link state (Street → ONT → WAN → Internet), current firmware version, uptime, reboot button.
- **Wireless tab:** Edit **SSID**, **Password**, **Band** (`2.4 GHz` longer range / slower vs `5 GHz` faster / shorter range), **Channel** (auto or manual 1/6/11 to avoid neighbor interference).
- **Network tab:** Toggle **DHCP** (`Auto` vs static IP collision fix), **DNS** (`Auto ISP` / `1.1.1.1` / `8.8.8.8` / broken typo).
- **Diagnostics tab:** Simple **Speed Test** (Mbps download/upload + ping ms) & **Room Signal Check** across the house's test zones.

### 3.4 Signal & Coverage Model
- Rooms are defined as `BasePart` regions (tagged via `CollectionService` / house config).
- For each room zone, server computes:
  - Base RSSI from router transmit power (tier: Budget / Mid / Pro)
  - Distance falloff + wall penalty (simple raycast or room-wall matrix between router/extender and room center)
  - Band modifier (`2.4 GHz` penetrates walls better; `5 GHz` gives higher speed)
  - Mesh/Extender boost (picks best path: direct or via powered/linked extender)
- Converted to readable `dBm` (e.g., `-45 dBm Excellent`, `-68 dBm Good`, `-82 dBm Dead Zone`) and Mbps throughput.

### 3.5 Inventory, Tools & Economy
**Shared Company Resources:**
- `Cash` (`number`) & `Reputation` (`number`, drives company level / unlocks harder tickets & districts)
- `BranchStock` (table of owned hardware counts stored on branch shelves)
- `VanCargo` (subset loaded into the service van, capped by van cargo upgrade level)
- Each player also has a small **Carry Inventory** (toolbelt + up to `N` hardware items).

**Hardware Items (Consumables / Deployables):**
- Routers: `router_budget`, `router_mid`, `router_pro`
- Mesh / Extender: `extender_basic`, `extender_mesh`
- Fiber / Cables: `cable_eth_patch`, `cable_fiber_drop`, `cable_power_cord`
- Wall / ISP Parts: `ont_box`, `junction_fuse`

**Tool Upgrades (Shared Branch/Crew Unlocks):**
- `Crimper / Drill` (Lv 1–3) — faster mounting & cable repair/terminating
- `Signal Scanner` (Lv 1–3) — unlocks numeric dBm, wall-blocker highlight, interference channel hint
- `Cable Tester` (Lv 1–3) — highlights exact loose/cut segment or bad port instantly

**Vehicle & Branch Upgrades:**
- **Service Van:** Starts with **Basic Van (`Lv 1`)**, Engine Speed (`Lv 2`), Expanded Cargo Rack (`Lv 3`)
- **Branch Office:** Extra Ticket Queue Slot (`Lv 1–3`), Walk-in Desk / Reception Bell, Automated Restock Shelf, Better Storage Racks

### 3.5.1 Service Quality, Tips & Reputation Penalty
- Every completed ticket scores **Service Quality (0–100%)** based on:
  - Speed vs. target SLA time
  - Clean installation (no missing/loose LAN cables to PC/TV, proper ports, no unneeded extra parts wasted)
  - Room signal & speed test result
- **Good Service (`>= 80%`):** Full payout + **Tip Bonus (+15% to +35%)** + positive Reputation.
- **Passable Service (`50–79%`):** Full base payout, small Reputation gain, no tip.
- **Bad Service / Cancelled or Failed (`< 50%` or client disconnects unsatisfied):** Reduced payout + **Reputation penalty** (bad reviews), never a harsh soft-lock/game-over.

### 3.6 Co-op Sync & Anti-Griefing
- 1–4 players join a shared crew instance (private/party server ready; single-branch town works cleanly for 1–4 players out of the box).
- Any crew member can take/work on an active ticket; cash and XP go to the shared company pool.
- `ActiveInteractionLocks` prevent two players from duplicating or fighting over the exact same node/port/router edit simultaneously (e.g., mounting a router locks it for 1–2s).
- **Undo/Drop safety:** Unfinished hardware dropped on the floor or returned to the van is never permanently lost; cancelling a ticket returns unused stocked parts to branch/van.

---

## 4. Saved Data Schema (v1)

```lua
type CompanySave = {
    SchemaVersion: number,       -- 1
    Cash: number,                -- Starting: 300
    Reputation: number,          -- Starting: 0
    JobsCompleted: number,
    BranchStock: { [string]: number },
    ToolLevels: {
        Crimper: number,         -- 1..3
        Scanner: number,         -- 1..3
        CableTester: number,     -- 1..3
    },
    VanLevel: number,            -- 1 = Basic Van (Starter), 2 = Fast, 3 = Cargo+
    BranchUpgrades: {
        TicketSlots: number,     -- 1..3
        ShelfCapacity: number,   -- 1..3
        ReceptionDesk: number,   -- 1..2
    },
}
```

---

## 5. Planned Project Structure (Rojo)

```text
wifi-service-simulator/
├── DESIGN.md
├── default.project.json
├── src/
│   ├── shared/
│   │   ├── Types.lua
│   │   ├── Constants.lua
│   │   ├── Net.lua                -- RemoteEvent/RemoteFunction registry
│   │   └── Registries/
│   │       ├── Items.lua
│   │       ├── Faults.lua
│   │       ├── Upgrades.lua
│   │       └── Houses.lua
│   ├── server/
│   │   ├── init.server.lua        -- Bootstraps services in order
│   │   ├── CompanyStateService.lua
│   │   ├── TicketService.lua
│   │   ├── JobValidatorService.lua
│   │   ├── TownService.lua
│   │   ├── VehicleService.lua
│   │   └── PersistenceService.lua
│   └── client/
│       ├── init.client.lua
│       ├── InteractionController.lua
│       ├── ScannerController.lua
│       ├── AudioVFXController.lua
│       └── UI/
│           ├── HUD.lua
│           ├── TicketBoardUI.lua
│           ├── RouterAdminUI.lua
│           └── ShopUI.lua
└── assets/                        -- Generated .wav SFX, 2D icons/textures, optional meshes
```

---

## 6. Milestone Plan (Incremental & Playtestable)

| Version | Milestone | What's Built | How You Test It |
| :--- | :--- | :--- | :--- |
| **`0.1.0`** | **Vertical Slice (Core Loop)** | First-person lock, Branch office + Basic Service Van + 1 low-poly house (procedurally built), walk-in/call ticket, `NEW_INSTALL` + `WIRING_REPAIR` faults, full cabling (Power + Fiber + WAN + LAN to PC/TV), LED status, tip & reputation rating, cash payout, HUD. | Start in branch (1st person) → accept ticket → grab router & cables → drive basic van to house → wire Power/Fiber/WAN/LAN → run test → get paid + tip/reputation. |
| **`0.2.0`** | **Router Admin UI & Diagnostics** | Full Router Admin Panel (SSID, password, band/channel, DHCP, DNS, firmware reboot, Speed Test), `CONFIG_FIX` tickets, Signal Scanner tool + room dBm zones, `SIGNAL_COVERAGE` + extenders. | Fix DNS/DHCP/password tickets, compare 2.4 vs 5 GHz in far rooms, place an extender to clear a dead zone. |
| **`0.3.0`** | **Full Town, Van & External ISP** | Compact town (4–6 distinct houses + street junction boxes), `EXTERNAL_OUTAGE` + fried modem swaps, drivable Service Van with cargo rack, co-op interaction locks. | Test 2-player local server in Studio: drive van together, one fixes street junction box while the other swaps modem & configures router. |
| **`0.4.0`** | **Shop, Upgrades, Save & Polish** | All 4 upgrade tracks (tools, hardware tiers, van, branch), `DataStoreService` saving, procedural SFX & icons, particle/LED polish, balance pass. | Earn cash, buy upgrades, stop & replay Studio session to verify save persistence, complete multi-fault pro tickets. |

---

## 7. Finalized Design Decisions

1. **Camera perspective:** **First-person only** (`CameraMode.LockFirstPerson`) for tactile port/LED inspection and immersive indoor work.
2. **Cabling scope:** **Both core + client LAN** — Power + Fiber + WAN Ethernet **plus** LAN Ethernet cables to client devices (PC / TV).
3. **Money balance & rating:** **Bad service lowers Reputation (and payout)**; **good service earns a Tip Bonus** (no harsh game-over).
4. **Starting transport:** Start with a **Basic Service Van (`VanLevel = 1`)** parked outside the branch.
