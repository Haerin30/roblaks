# WiFi Service Simulator (Roblox)

> **Current Version:** `v0.1.9`
> **Genre:** Realistic-lite ISP Field Technician Simulator (Solo / 1–4 Player Co-op)

A stylized low-poly Roblox simulator set in a Philippine barangay (**Brgy. San Isidro**) where you run a **ByteLink Fiber** branch, take phone calls and walk-in tickets from your real Roblox friends, load hardware into your Service Van, climb a yellow extension ladder up concrete utility posts (**Poste NAP-01**) to patch overhead fiber drops, wire indoor ONTs/Routers/PCs/Smart TVs, and earn payouts + tips!

## Features (`v0.1.9`)
- **Detailed Zoom-In Wiring Workstation:** Interacting with the ONT, Router, Power Outlet, Poste NAP-01, Client PC, or Smart TV smoothly zooms the camera into the port bay, lets you strip & crimp cut cables, pick the matching port (`SC/APC`, `WAN`, `LAN1`, `LAN2`, `AC 220V`), and watch a 3D connector plug slide & lock in while the LEDs flip green!
- **First-Person ISP Field Workflow:** Mount ONT & Router, connect Power, overhead Fiber Drop (`Poste NAP-01`), WAN Ethernet, and Client PC / Smart TV LAN cables with live LED cascades.
- **Drivable Service Van:** Hinged double rear cargo doors, visible 3D cargo rack items, wall-safe door exit, and roof-mounted removable yellow extension ladder.
- **Philippine Barangay Environment:** Concrete utility posts (`Poste`) with sagging telco bundles, recessed high-mounted `NAP-01` splitter box, Ate Liza's Sari-Sari Store, hollow-block fence, corrugated GI roof, and coconut palms.
- **Roblox Friend Avatar NPCs:** Automatically fetches your real Roblox friends to populate the Branch Dispatcher, Sari-Sari Storekeeper, Walk-In Clients, Phone Callers, and Homeowners.
- **Native Roblox Hotbar Tools:** Real 3D equipment & ladder tools synced cleanly into Roblox's standard Backpack hotbar.
- **Minimalist Translucent HUD:** Clean frosted-glass top stat pills, circular side action buttons, live Supply Shop, animated Settings modal, Dispatch & Diagnostics modals, and Driving HUD.

## Build & Run
1. Install [Rojo](https://rojo.space/) (`7.8+`) and [Roblox Studio](https://create.roblox.com/).
2. Build the place file:
   ```powershell
   rojo build default.project.json -o wifi-service-simulator.rbxl
   ```
   Or live-sync directly into Studio with `rojo serve` + the Rojo Studio plugin.
3. Open `wifi-service-simulator.rbxl` in Roblox Studio and press **Play (F5)**.

See [DESIGN.md](DESIGN.md) for the full architecture and milestone roadmap (`0.1.x` → `0.4.0`).
