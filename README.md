# WiFi Service Simulator (Roblox)

> **Current Version:** `v0.2.2`
> **Genre:** Realistic-lite ISP Field Technician Simulator (Solo / 1–4 Player Co-op)

A stylized low-poly Roblox simulator set in an expanded Philippine barangay (**Brgy. San Isidro**) where you run a **ByteLink Fiber** branch, greet walk-in customers and phone callers modeled after your real Roblox friends, drive your Service Van alongside passing Jeepneys and Tricycles, shout **"Ayo! Tao po!"** at client gates, climb a yellow extension ladder up concrete utility posts (**Poste NAP-01 / NAP-02 / NAP-03**) to patch overhead fiber drops, wire indoor ONTs/Routers/PCs/Smart TVs up close, chat with neighbors, and earn payouts + tips!

## Features (`v0.2.2`)
- **Expanded Philippine Barangay (`560×440`):** 3 playable client houses (**Lot 2**, **Lot 4**, and **Lot 8, Maple St**) each paired with its own street utility pole (`NAP-01`, `NAP-02`, `NAP-03`), plus **Barangay Welcome Arch**, **Panaderia ni Mang Boy**, **ByteLink Fiber Branch & Parking Bay**, **Ate Liza's Sari-Sari Store**, **Covered Basketball Court**, **Waiting Shed**, and neighbor residences.
- **Filipino `"Ayo!"` Gate Tradition:** Client gates start closed — press `[E] Shout "Ayo! Tao po!"` at the front steel gate and watch the homeowner walk out the front door, wave, slide open the gate, and welcome you inside!
- **Animated NPCs, Street Pedestrians & Walk-In Customers:** Procedural `Motor6D` walking, breathing, waving, and talking animations across R15/R6 friend avatars and fallback rigs. Walk-in customers stroll along the sidewalk right through the office front door to the reception counter, and 5 neighborhood friends walk the sidewalks of Maple St.
- **Passing Philippine Street Traffic:** Stylized low-poly **Jeepneys** (`SAN ISIDRO - BAYAN`, `PALENGKE - HIGHWAY`), **Tricycles**, and **Sedans** cruise both lanes of Maple St with rolling vertical wheels and smooth obstacle braking for players and your Service Van.
- **Interactive NPC Conversations & Merienda Boosts:** Press `[E] Talk` on any NPC (Dispatcher, Walk-In Client, Homeowner, Sari-Sari Storekeeper, Panaderia Vendor, Basketball Tambay, Waiting Shed Commuter, or walking pedestrians) using a minimalist transparent frosted-glass dialogue card (`[1]–[4]` or mouse click) — accept tickets directly in chat, ask homeowners for live symptom & LAN checks, get street directions, or buy **Cold Softdrinks / Hot Pandesal** for a temporary walk-speed boost!
- **Detailed Zoom-In Wiring Workstation:** Smooth camera zoom into ONT, Router, 220V Outlet, Poste NAP Splitter, Client PC, and Smart TV ports with interactive cable stripping/crimping and 3D connector plugging.
- **Tactical Smoked-Glass HUD & Operations Overlay:** Razor-thin 1px hairline borders, sharp architectural glass panels, warm amber active accents, `Jura` uppercase headers, live camera `BlurEffect` when opening menus, left-rail tabbed Operations Overlay (`[J]` Dispatch / `[M]` Menu), square `[X]` settings checkboxes, centered frosted-glass Diagnostics card, and `[Left Ctrl]` cursor lock/hide toggle.

## Build & Run
1. Install [Rojo](https://rojo.space/) (`7.8+`) and [Roblox Studio](https://create.roblox.com/).
2. Build the place file:
   ```powershell
   rojo build default.project.json -o wifi-service-simulator.rbxl
   ```
   Or live-sync directly into Studio with `rojo serve` + the Rojo Studio plugin.
3. Open `wifi-service-simulator.rbxl` in Roblox Studio and press **Play (F5)**.

See [DESIGN.md](DESIGN.md) for the full architecture and milestone roadmap (`0.1.x` → `0.4.0`).
