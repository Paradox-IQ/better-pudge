# Better Pudge (`pudge_pro.lua`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

## Quick Start & Compatibility

- **Menu Path:** `Heroes -> Hero List -> Pudge Pro` (3 tabs: **Main Settings**, **Combo Settings**, **Panel Settings**).
- **Important:** make sure to **disable Umbrella's built-in Pudge script** to prevent conflicting orders.
- **Kill Stealer:** if Umbrella's built-in `General -> Kill Stealer` is enabled, it may interrupt attacks or consume the same Linken's Sphere breaker. If conflicts happen, disable the main `Enable` switch in `General -> Kill Stealer` during matches (or remove Pudge abilities from its list).
- Inside **Main Settings -> Enable -> Gear**, you will find the maximum response profile, restore previous combat settings, and the opt-in **Combo details** review (hidden by default).

---

## 1. Smart Combo & Dismember

- **Three Opening Modes:**
  - `Smart`: opens with Dismember in close range and picks between Blink and Meat Hook at distance.
  - `R First`: saves Meat Hook for chasing when the target is close or Blink is available.
  - `Q First`: tries a clear Meat Hook before spending optional items.
- **Blink into Dismember:**
  - Lands on the closest valid side of the target, optionally using the outer edge of Dismember on long jumps (**Allow max range**).
  - Respects enemy tower dives (**Dive under towers**) and enemy headcount advantage (**Enemy advantage**).
  - Supports **Arcane Blink** mana restoration when only mana is missing for Dismember.
- **After Hook Latch:**
  - Runs straight toward the hooked enemy during the reel-in and casts Dismember at the first valid range tick (**Instant Max-Range R**).
  - Optional short step during Hook flight on clear long shots toward stationary targets, plus **Phase Boots** on long pulls.
  - Follow-up after a manual Hook while holding the Combo key (**Follow manual Hook**).
- **Dismember Protection & Linken's Breaking:**
  - Never wastes Dismember into **Linken's Sphere**, **Lotus Orb**, **Mirror Shield**, **Counterspell**, cyclones, or invulnerability.
  - Configurable drag-to-reorder Linken's breaker priority, optional breaking during pull, and strict exclusion of unsuitable consumables/neutrals.
  - Optional **Cover the gap** (one permitted Hex before R when Hook control may expire early).
- **Movement & Attacks:** `Attack and Step`, `Move to Cursor`, `Attack Only`, and `Off` modes with attack windup protection.
- **3-Zone Bodyblock & After Hook:** optional experimental **Bodyblock (experimental)** in Combo (off by default) and **After Hook -> Bodyblock after Hook** (on by default: when Dismember is unavailable after landing a Hook, Pudge automatically bodyblocks the pulled enemy with Rot while holding Combo or Enemy Hook; strictly respects `Attack Only` and `Off` movement modes). Flanks behind only when faster, accelerates past the shoulder, and weaves across the target path using the farthest of 3 front points without STOP or HOLD orders. Its gear lets you choose style (`Aggressive`, `Optimal`, `Smooth`) and safe hits that only swing when the target cannot slip past during windup (plus lethal and stunned targets). Defers **Phase Boots** while actively blocking in front so enemies do not pass through.

---

## 2. Accurate Meat Hook

- **4D Corridor & Creep-Edge Sniping:** checks projectile width, speed, cast point, latency, dying creeps, and side angles to skirt around blockers cleanly.
- **Movement Prediction:** forced dash interception, **Zigzag prediction** exit detection, and separate Hex tracking (distinct from Stun/Root).
- **Timed & Return Hooks:** auto-timings for Eul's Scepter, Wind Waker, Astral Imprisonment, Disruption, Aegis, Reincarnation, TP scrolls, and BoT2.
- **Cast-Point Cancel Guard:** safely cancels Meat Hook during windup when the target dodges or a blocker steps in, respecting network latency.
- **Extra Target Units:** optional targeting for Spirit Bear (Lone Druid), Tempest Double (Arc Warden), and Vengeful Spirit's Aghanim's Scepter illusion.
- **Walk Into Range:** approaches visible targets within reach for enemy Hook or Combo without walking into fog or moving Pudge on ally Hook.

---

## 3. Utilities & Team Support

- **Ally Hook (No Shard Required):** dedicated hold key pulls a teammate toward Pudge, prioritizing controlled or injured allies.
- **Aghanim's Shard:** automatically accounts for the bonus Meat Hook cast range (+100 units).
- **Rot:** separate switches for combat and during Dismember channel with an HP threshold and auto-disable after Dismember. Manual Rot toggles are never overridden.
- **Flesh Heap:** automatically triggers damage block during Dismember, near enemies in Combo, while Rot is active, or at 70% HP or below.
- **Anti-Rubick:** quickly toggles Rot or shows an alert when an enemy Rubick is nearby so you do not give away a useful spell.

---

## 4. Items, Visuals & Auto-Updater

- **Combat, Team & Neutral Items:**
  - Full combat item list respecting channel safety (Shiva's Guard and Blade Mail wait until Dismember channel starts; Bloodstone is cast outside channel).
  - Team support items (including Glimmer Cape) requiring nearby enemies.
  - Support for 15 active neutral items with localized EN/RU tooltips.
- **Clickable Inventory Badges:** `ON`/`OFF` badges in the corner of bottom-right inventory slots (optional `Ctrl` modifier). Toggling affects Combo only and never blocks manual casting.
- **Indicators & Diagnostics:** target lock line, optional Hook range ring, world countdown timers (TP, Portal, Aegis, Reincarnation, Cyclones), Blink/approach indicators, and automatic hiding under the open menu. Opt-in **Combo details** shows last combo timings and R hold reasons right inside the open menu.
- **Built-in Auto-Updater:** checks 6 version sources (GitHub Raw, jsDelivr Data API, GitHub Releases API, and tagged CDN mirrors), downloads strictly from the release tag across 4 mirrors, runs unified identity, version, format and syntax checks before atomic replacement with backup, protects modified local files, newer builds and differing duplicates in `scripts`, and keeps the working copy with manual GitHub update guidance when compile verification is unavailable.
