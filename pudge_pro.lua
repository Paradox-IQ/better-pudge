local qLocalization = (function()
	local lib = {}

	local a = function(...)
		return ...
	end

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers
	do
		helpers = {
			resolve = a(function(root, path)
				if type(path) ~= "string" or path == "" or path:sub(1, 1) == "." or path:sub(-1) == "." or path:find("..", 1, true) then
					return nil
				end

				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return nil
					end

					root = root[key]
				end

				if type(root) == "string" then return root end
				return nil
			end),

			is_object = a(function(value)
				return type(value) == "table" or type(value) == "userdata"
			end),

			has_method = a(function(object, name)
				return helpers.is_object(object) and type(object[name]) == "function"
			end),

			is_menu_object = a(function(value)
				return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
			end),

			is_list = a(function(value)
				if type(value) ~= "table" or #value == 0 then
					return false
				end

				for i = 1, #value do
					if type(value[i]) ~= "string" then
						return false
					end
				end

				return true
			end),

			is_indexed_list = a(function(object)
				return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
			end),
		}
	end

	function lib.new(translations)
		local languages = {}

		for i, name in ipairs(state.lang and state.lang:List() or {}) do
		local code = name:match("%a+")
		if name:find("Рус", 1, true) or name:find("рус", 1, true) or name:find("РУС", 1, true) then code = "ru" end
			if code then languages[i - 1] = code end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
			targets = setmetatable({}, { __mode = "k" }),
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

				local code = localization.languages[language_index]
				if not code and type(language_index) == "string" then code = language_index end
				if not code and not state.lang and translations.ru then return "ru" end
					if not code then return "en" end
					if localization.translations[code] then return code end
					code = code:lower()
					if localization.translations[code] then return code end
					code = code:sub(1, 2)
					return localization.translations[code] and code or "en"
				end),

				localize = a(function(path, language_index)
					if type(path) ~= "string" then
						return path
					end

					local language = methods.get_language(language_index)

					return helpers.resolve(localization.translations[language], path)
						or helpers.resolve(localization.translations.en, path)
						or path
				end),

				has = a(function(path)
					if type(path) ~= "string" or path == "" then return false end
					for _, dictionary in pairs(localization.translations) do
						if helpers.resolve(dictionary, path) ~= nil then return true end
					end
					return false
				end),

				localize_items = a(function(items, language_index)
					local result, localized = {}, false

					for i = 1, #items do
						local value = items[i]

						if methods.has(value) then
							result[i] = methods.localize(value, language_index)
							localized = true
						else
							result[i] = value
						end
					end

					return result, localized
				end),

				apply = a(function(object, kind, path, language_index)
					if kind == "label" then
						if methods.has(path) then
							object:ForceLocalization(methods.localize(path, language_index))
						end
					elseif kind == "tooltip" then
						object:ToolTip(methods.localize(path, language_index))
					elseif kind == "items" then
						local value = object:Get()

						object:Update((methods.localize_items(path, language_index)))
						object:Set(value)
					end
				end),

				track = a(function(object, kind, path, apply_now)
					local record = localization.objects[object]

					if path == nil then
						if record then
							record[kind] = nil
							if next(record) == nil then localization.objects[object] = nil end
						end
						return
					end

					if record == nil then
						record = {}
						localization.objects[object] = record
					end

					record[kind] = path

					if apply_now then
						methods.apply(object, kind, path)
					end
				end),

				register = a(function(object, path)
					object = localization.targets[object] or object
					if type(path) ~= "string" or path == "" or not helpers.has_method(object, "ForceLocalization") then
						return
					end

					methods.track(object, "label", path, true)
				end),

				update = a(function(language_index)
					for object, record in pairs(localization.objects) do
						for kind, path in pairs(record) do
							methods.apply(object, kind, path, language_index)
						end
					end
				end),

				wrap = a(function(target, bind_self)
					if not helpers.is_object(target) then
						return target
					end
					target = localization.targets[target] or target

					local proxy

					proxy = setmetatable({}, {
						__index = function(_, key)
							local member = target[key]

							if type(member) ~= "function" then
								return member
							end

							return function(...)
								local args = table.pack(...)

								if bind_self and args[1] == proxy then
									table.move(args, 2, args.n, 1)
									args[args.n] = nil
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths, setter_path
								local update_items = key == "Update" and helpers.is_indexed_list(target)

								if setters[key] then
									if methods.has(args[1]) then
										setter_path = args[1]
										args[1] = methods.localize(args[1])
									end
								else
									local name_index = bind_self and 1 or args.n

									if methods.has(args[name_index]) then
										name_path = args[name_index]
									end

									local items_index

									if key == "Combo" then
										items_index = 2
									elseif update_items then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = table.move(args[items_index], 1, #items, 1, {})
											args[items_index] = items
										end
									end
								end

								local results

								if bind_self then
									results = table.pack(member(target, table.unpack(args, 1, args.n)))
								else
									results = table.pack(member(table.unpack(args, 1, args.n)))
								end

								if setters[key] and args.n > 0 then
									methods.track(target, setters[key], setter_path, false)
								elseif update_items and args.n > 0 then
									methods.track(target, "items", item_paths, false)
									item_paths = nil
								end

								for i = 1, results.n do
									local result = results[i]

									if helpers.is_menu_object(result) then
										if name_path then
											methods.register(result, name_path)
										end

										if item_paths then
											methods.track(result, "items", item_paths, false)
											item_paths = nil
										end

										results[i] = methods.wrap(result, true)
									end
								end

								if item_paths then
									methods.track(target, "items", item_paths, false)
								end

								return table.unpack(results, 1, results.n)
							end
						end,

						__newindex = function(_, key, value)
							target[key] = value
						end,
					})

					localization.targets[proxy] = target
					return proxy
				end),
			}
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,

			Get = methods.localize,
			Localize = methods.localize,

			Update = methods.update,
			Register = methods.register,
			OnLanguageChanged = function(fn) methods.language_changed = fn end,

			Wrap = methods.wrap,

			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()

			for methods in pairs(state.instances) do
			methods.update(language_index)
			if methods.language_changed then methods.language_changed() end
			end
		end, true)
	end

	return lib
end)()

local localization = qLocalization.new({
	en = {
		bp_badges = "Inventory switches",
		bp_badges_tip = "Ctrl + left click toggles the selected uses of an item. Clicking again restores those uses. Disabled categories stay off. Manual use is unchanged.",
		bp_gear_badge = "Inventory controls",
		bp_badge_ctrl = "Require Ctrl",
		bp_badge_ctrl_tip = "Turn off to switch items with a plain left click on the badge.",

		bp_badge_on = "ON",
		bp_badge_off = "OFF",
		bp_badge_click = "LMB",
		bp_badge_enable = "Enable",
		bp_badge_block = "Disable",
		bp_badge_config = "Check settings",
		bp_hud_save_warn = "Unsafe pull",
		bp_nt_ash_legion_shield = "Physical barrier in close combat. Slows Pudge.",
		bp_nt_kobold_cup = "Movement speed while chasing.",
		bp_nt_jidi_pollen_bag = "Damage and healing reduction against nearby enemies.",
		bp_nt_idol_of_screeauk = "Evasion and slow resistance in combat.",
		bp_nt_minotaur_horn = "Close-range defense when not already immune.",
		bp_nt_polliwog_charm = "Regenerate Pudge's health at 70% or less.",
		bp_nt_demonicon = "Summon warriors near an enemy.",
		bp_nt_fallen_sky = "Meteor leap onto a stationary target at a safe position.",
		bp_nt_crippling_crossbow = "Slow the target and reduce healing.",
		bp_nt_seeds_of_serenity = "Create a healing area under an injured Pudge.",
		bp_nt_brick = "Damage an enemy and their barrier.",
		bp_nt_mana_draught = "Recover mana before closing in. Damage can interrupt the effect.",
		bp_nt_heavy_blade = "Remove a dispellable enemy buff or Atos root on Pudge.",
		bp_nt_metamorphic_mandible = "Gain chase speed at the cost of armor.",
		bp_nt_riftshadow_prism = "Create an illusion at the cost of health. Pudge Pro does not control it.",
		bp_profile_layout = "Layout migration",
		bp_tabs_migrated = "Imported settings",
		bp_tabs_ru = "Russian layout",
		bp_native_layout = "Native menu layout",
		bp_group_safety = "Protection",
		bp_group_target = "Target selection",
		bp_group_marks = "Inventory",
		bp_gear_weave = "Zigzag prediction",
		bp_review_enabled = "Combo details",
		bp_review_enabled_tip = "Show the last combo timings under Panel Settings. You can enable this after combat.",
		bp_replay_retry = "Last retry",
		bp_replay_retry_tip = "Time from the first to the latest R order on the same target.",
		bp_renewal = "Control renewal on",
		bp_renewal_tip = "Umbrella Auto Control Renewal is enabled. Its own conditions may limit which abilities it handles. Pudge Pro does not change it.",
		bp_group_timing = "Dismember timing",
		bp_quick_initialized_v1 = "Fast defaults applied",
		bp_quick_backup_v1 = "Previous combat settings",
		bp_quick_apply = "Maximum response",
		bp_quick_apply_tip = "Use the fast Hook, approach, Blink and R settings. Keeps hotkeys, item lists and safety options.",
		bp_quick_restore = "Restore previous settings",
		bp_quick_restore_tip = "Restore the combat settings saved before the last change to maximum response.",

		bp_page_main = "Combo",
		bp_page_hook = "Hook",
		bp_page_items = "Items",
		bp_page_display = "Display",
		bp_group_main = "Hero settings",
		bp_group_combo = "Movement and attacks",
		bp_group_ballistics = "Meat Hook",
		bp_group_timed = "Allied heroes",
		bp_group_items = "Item settings",
		bp_group_extras = "Rot",
		bp_group_visuals = "Aim and timers",
		bp_group_update = "Updates",
		bp_enable = "Enable",
		bp_enable_tip = "Hold Combo, Hook enemy or Pull ally. Set movement and aim under Combo Settings.",
		bp_gear_extra = "Preferences",
		bp_approach = "Walk into range",
		bp_approach_tip = "While holding enemy Hook or Combo, approach a visible target until a spell can reach. Ally Hook does not move Pudge.",
		bp_gear_approach = "Approach settings",
		bp_approach_q = "Enemy Hook",
		bp_approach_q_tip = "Approach for Q only if the predicted hit is out of range. Never walk into fog.",
		bp_approach_combo = "Combo",
		bp_approach_combo_tip = "Use the target line before entering the fight. Respects attack-only and manual movement modes.",
		bp_approach_limit = "Max approach distance",
		bp_approach_limit_tip = "Only pursue a target this far beyond reach. Movement is sent in short steps.",
		bp_prefer_blink = "Prefer Blink",
		bp_prefer_blink_tip = "If Blink plus R is short by up to 180 units, walk first instead of throwing a long Hook. Requires Combo approach.",
		bp_edge_blink = "Allow max range",
		bp_edge_blink_tip = "When a close landing is impossible, use the outer edge if R reaches. Keep terrain and threat checks.",
		bp_early_break = "Break during pull",
		bp_early_break_tip = "Use a permitted instant breaker on a confirmed hook while the enemy is outside R. Avoid displacing items.",
		bp_lead_ms = "R order lead (ms)",
		bp_lead_ms_tip = "Maximum lead for one R order on a confirmed pull. Capped by latency, one tick and 100 units. Zero waits for actual range.",
		bp_trace_orders = "Trace other orders",
		bp_trace_orders_tip = "Show outside order tags in the last combo. When the action log is on, record the order and its time.",
		bp_arcane_mana = "Use Arcane Blink mana",
		bp_arcane_mana_tip = "When only mana is missing for R, allow Arcane Blink if its restore covers the cost. Check mana after landing.",
		bp_shield_channel = "Items during R",
		bp_shield_channel_tip = "Allow enabled Shiva and Blade Mail only after the channel starts. Disabling does not affect W or E.",
		bp_grenade_hp = "HP after Grenade",
		bp_grenade_hp_tip = "Keep at least this much health after cost and loss of the last grenade. Enable Blood Grenade in the item list.",
		bp_phase_pull = "Phase on catch",
		bp_phase_pull_tip = "Use enabled Phase Boots once on a long pull, after the first move and before R range.",
		bp_gear_combat = "Combat item settings",
		bp_group_review = "Last combo",
		bp_replay_q = "Hook to first R",
		bp_replay_step = "Step after catch",
		bp_replay_forward = "Movement delay",
		bp_replay_forward_tip = "First observed shift of at least 3 units toward the target. A dash means no clear motion was observed.",
		bp_replay_before = "Step before catch",
		bp_replay_step_tip = "First move order relative to the observed hit. Actual movement can start later.",
		bp_replay_blink = "Blink to first R",
		bp_replay_direct = "Direct Dismember",
		bp_qlog_aim = "Hook",
		bp_qlog_pause = "Wait",
		bp_qlog_tip = "Shows the most recent order and the latest observed hold condition. The timer only counts consecutive observations. A cast order does not confirm a hit.",
		bp_qlog_normal = "Lead",
		bp_qlog_still = "Stationary",
		bp_qlog_special = "Timed or forced",
		bp_qlog_block = "Blocked path",
		bp_qlog_move = "Uncertain aim",
		bp_qlog_reach = "Out of range",
		bp_qlog_none = "No target nearby",
		bp_qlog_time = "Waiting for timing",
		bp_qlog_ready = "Order interval",
		bp_qlog_cd = "Cooldown",
		bp_qlog_mana = "Low mana",
		bp_qlog_busy = "Cannot cast",
		bp_qlog_input = "Manual input",
		bp_qlog_dodge = "Dodger clearing mine",
		bp_qlog_hide = "Invisibility",
		bp_qlog_cut = "Cancelled on turn",
		bp_qlog_obstacle = "Cancelled on blocker",
		bp_qlog_cancel = "Cast cancelled",
		bp_qlog_flight = "Previous Hook",
		bp_qlog_channel = "Channeling",
		bp_qlog_turn = "Checking turn",
		bp_replay_entry = "No combo yet",
		bp_replay_entry_tip = "Time from the catch or Blink landing to the first R order. Retries are shown separately.",
		bp_replay_phase = "Order to windup",
		bp_replay_channel = "Windup to channel",
		bp_replay_cast_tip = "For repeated orders the time is measured from the latest attempt. A dash means no transition was observed.",
		bp_replay_gap = "Control gap",
		bp_replay_overlap = "Control overlap",
		bp_replay_gap_tip = "From end of Hook pull to start of R channel on the same victim. Overlap means R started first. These are client timings.",
		bp_replay_other = "Order tag",
		bp_replay_command = "Other order",
		bp_replay_move = "Move",
		bp_replay_attack = "Attack",
		bp_replay_stop = "Stop or hold",
		bp_replay_no_ack = "R order unconfirmed",
		bp_replay_cancel = "Key released · Stop sent for R",
		bp_guard = "R protection",
		bp_guard_tip = "Last reason for holding or cancelling R. Manual orders and other scripts retain control.",
		bp_guard_linken = "R held · Linken's Sphere",
		bp_guard_break = "R held · breaking Linken's",
		bp_guard_mirror = "R held · Mirror Shield",
		bp_guard_lotus = "R held · Lotus Orb",
		bp_guard_counter = "R held · Counterspell",
		bp_guard_eul = "R held · Cyclone",
		bp_guard_other = "R ordered outside Pudge Pro",
		bp_guard_immune = "R held · invulnerable",
		bp_guard_stop = "Stop sent",
		bp_guard_range_tip = "Distance to the target when Pudge Pro sent R and estimated cast range. An order can be sent before the cast actually starts.",
		bp_replay_ext_r = "External R",
	bp_replay_ext_tip = "First R order without our tag on this victim during the pull or shortly after. The tag is not proof of who sent the order or what interrupted R.",
		bp_replay_boots = "Phase order",
	bp_replay_boots_tip = "Our Phase Boots order relative to the catch. A sent command does not confirm the speed buff.",
		bp_guard_range = "R distance / range",
		bp_guard_budget = "Windup left ~",
	bp_guard_budget_tip = "Estimated from the observed windup start plus cast point, relative to the end of Hook. This is not a measured gap.",
		bp_replay_eul = "Cyclone after pull",
	bp_guard_cyclone = "Cyclone on target",
	bp_replay_eul_tip = "First observed Cyclone on the same target near the end of Hook. The source and key press time are unknown.",
		bp_guard_late = "Windup after pull",
		bp_guard_edge = "Pull left",
		bp_guard_edge_tip = "Observed time from the start of R windup to the end of Hook. If this is shorter than the cast point, the target may escape.",
		bp_replay_interrupted = "Windup ended without channel",
		bp_replay_other_tip = "Last visible external order on Pudge during the sequence. A name is only an order tag. Hidden orders cannot be attributed.",
		bp_replay_unknown = "No tag",
		bp_replay_ms = "ms",
		bp_cover_gap = "Cover the gap",
		bp_cover_gap_tip = "Use one enabled Hex just before R when Hook control may expire first. Only with spare mana and no immunity, reflection or spell block.",
		bp_fast_q = "Prioritize Hook",
		bp_fast_q_tip = "After one optional item, try a clear Hook before spending more. Still waits for a valid line.",
		bp_debug_trace = "Debug log",
		bp_debug_trace_tip = "Writes key decisions (cast, cancel, skip, combo) to debug.log without spamming.",
		bp_invis_safe = "Keep Invisibility",
		bp_invis_safe_tip = "Pauses background auto-TP and old holds while invisible. A fresh key press still fires.",
		bp_warn_pudge = "Built-in Pudge enabled",
		bp_warn_pudge_tip = "Checked only while the menu is open.",
		bp_warn_ks = "Kill Stealer enabled",
		bp_warn_ks_tip = "Built-in Kill Stealer may interrupt attacks or use the same Linken's breaker. Checked only in menu.",
		bp_combo_key = "Combo Key (Hold)",
		bp_combo_key_tip = "Hold for the full combo: Blink into Dismember, smart Hook, step forward on latch, Rot, shield (E) and items.",
		bp_enemy_key = "Enemy Hook (Hold)",
		bp_enemy_key_tip = "Hold to aim and throw Meat Hook at the best enemy near your cursor, skirting creeps cleanly.",
		bp_ally_key = "Pull an ally (hold)",
		bp_ally_key_tip = "Hold near a teammate to pull them to Pudge with Meat Hook. Prioritizes controlled or injured allies. No Shard required.",
		bp_after_block = "Bodyblock after Hook",
		bp_after_block_tip = "If Dismember is unavailable, hold Combo or Enemy Hook to block the target with Rot. Overrides Move to Cursor. Attack Only and Off keep their movement limits.",
		bp_entry_mode = "How to Start Combo",
		bp_entry_mode_tip = "At close range, use Dismember first. Hook First tries a clear shot before optional items. Dismember First keeps Hook in reserve near the edge of R.",
		bp_entry_smart = "Smart",
		bp_entry_r_first = "Dismember First",
		bp_entry_q_first = "Hook First",
		bp_combo_abilities = "Combo abilities",
		bp_combo_abilities_tip = "Choose which abilities are allowed. The opening mode sets the order.",
		bp_gear_auto_combo = "Follow-Up After Hook",
		bp_after_aim = "R after Hook",
		bp_after_aim_tip = "Hold Enemy Hook to run toward your catch and cast Dismember as soon as possible.",
		bp_after_manual = "Follow manual Hook",
		bp_after_manual_tip = "If you hold Combo after landing a manual Hook, follows up immediately with step and Dismember.",
		bp_blink_combo = "Blink into R",
		bp_blink_combo_tip = "Land as close as possible on the near side of the enemy. Use the edge of R only for long jumps. Enable Blink in the item list.",
		bp_gear_blink = "Blink Settings",
		bp_blink_margin = "R range buffer",
		bp_blink_margin_tip = "Preferred distance inside R range. Allow max range can relax this on a long jump.",
		bp_blink_tower = "Dive under towers",
		bp_blink_tower_tip = "Lets you Blink into active enemy tower range during Combo.",
		bp_blink_max_outnum = "Enemy advantage",
		bp_blink_max_outnum_tip = "Skips Blink if nearby enemies outnumber your team by more than this amount.",
		bp_close_q = "Allow Point-Blank Hook",
		bp_close_q_tip = "Uses Hook in melee range when Dismember is down. Off saves Hook for fleeing targets.",
		bp_pull_step = "Run to hooked enemy",
		bp_pull_step_tip = "Move straight toward the hooked enemy while reeling them in. Cast R at the first opportunity within range.",
		bp_gear_pull = "Closing the gap",
		bp_pre_step = "Step during flight",
		bp_pre_step_tip = "While holding combo or enemy Hook, take one short step if the path is clear and R is ready. A miss can still move Pudge up to 104 units.",
		bp_flight_ms = "Early step (ms)",
		bp_flight_ms_tip = "Start one short step this long before expected contact on a long, clear Hook toward a stationary enemy. 180 restores the previous timing.",
		bp_step_cap = "Run ahead",
		bp_step_cap_tip = "Extra distance beyond the predicted intercept. Keeps Pudge moving until R can start. Does not delay R.",
		bp_edge_r = "Instant Max-Range R",
		bp_edge_r_tip = "Casts Dismember the moment the hooked enemy enters range without waiting for full pull animation.",
		bp_walk_mode = "After attack",
		bp_walk_mode_tip = "Attack and Step chases with lead and weaves in hits only when they will not lose the target. Optional experimental bodyblock can be enabled below. Move to Cursor follows your pointer. Both protect attack swings.",
		bp_walk_hitrun = "Attack and Step",
		bp_walk_orb = "Move to Cursor",
		bp_walk_atk = "Attack Only",
		bp_walk_off = "Off",
		bp_gear_walk = "Movement Tuning",
		bp_bodyblock = "Bodyblock (experimental)",
		bp_bodyblock_tip = "Experimental 3-zone angle-based blocking (off by default). Flanks behind when faster, overtakes from the shoulder, and weaves across the enemy path using the farthest of 3 front points. Configure style and safe hits in its gear, or use After Hook -> Bodyblock after Hook.",
		bp_gear_bodyblock = "Bodyblock settings",
		bp_bb_style = "Block style",
		bp_bb_style_tip = "Aggressive cuts closest to the target nose. Optimal balances tight blocking and stability. Smooth keeps more space ahead with fewer orders.",
		bp_bb_aggressive = "Aggressive",
		bp_bb_optimal = "Optimal",
		bp_bb_smooth = "Smooth",
		bp_bb_hits = "Safe hits while blocking",
		bp_bb_hits_tip = "Allows melee hits during bodyblock only when the enemy cannot slip past during your attack swing, plus lethal or stunned targets. Turn off for pure blocking with lethal/stunned hits only.",
		bp_attack_inset = "Approach Buffer",
		bp_attack_inset_tip = "Extra distance stepped inward before starting a melee attack.",
		bp_keep_inset = "Kite Spacing",
		bp_keep_inset_tip = "Controls how tightly Pudge sticks to a stationary target between hits. Higher values hug the target closer (50 stays right on top).",
		bp_min_move = "Ignore Tiny Steps",
		bp_min_move_tip = "Skips micro move orders shorter than this distance.",
		bp_cursor_radius = "Cursor radius",
		bp_cursor_radius_tip = "How far from your mouse cursor the script looks for a target.",
		bp_target_lock_ms = "Keep target (ms)",
		bp_target_lock_ms_tip = "Keeps the current target locked briefly so aiming never jumps between nearby heroes.",
		bp_extra_targets = "Other targets",
		bp_extra_targets_tip = "Choose non-hero enemy units you want Hook and Combo to treat as targets.",
		bp_gear_targets = "Extra Target Units",
		bp_extra_bear = "Spirit Bear (Lone Druid)",
		bp_extra_bear_tip = "Allows targeting Lone Druid's Spirit Bear.",
		bp_extra_tempest = "Tempest Double (Arc Warden)",
		bp_extra_tempest_tip = "Allows targeting Arc Warden's Tempest Double.",
		bp_extra_venge = "Venge Illusion (Aghanim)",
		bp_extra_venge_tip = "Allows targeting Vengeful Spirit's strong illusion.",
		bp_bind_combo_name = "Pudge Pro: Combo",
		bp_bind_enemy_name = "Pudge Pro: Enemy Hook",
		bp_bind_ally_name = "Pudge Pro: Pull ally",
		bp_min_conf = "Aim threshold",
		bp_min_conf_tip = "45 gives the fastest response in the quick profile. A higher score can delay an uncertain shot. The score is not a hit percentage.",
		bp_gear_pred = "Prediction Settings",
		bp_fast_cap = "Threshold ramp (ms)",
		bp_fast_cap_tip = "Only applies to thresholds above 45. While holding the key, the required aim score falls to 45 over this time.",
		bp_weave = "Zigzag prediction",
		bp_qlog_rhythm = "Repeated route",
		bp_weave_exit = "Cover a straight exit",
		bp_weave_exit_tip = "On a steady zigzag, shift toward a possible straight run only if both edges stay within reach. No added wait. Uses the same obstacle checks.",
		bp_weave_tip = "After three turns, aim near the middle if Hook covers both sides. For wider turns, require four turns and a matching previous route.",
		bp_cover_stop = "Cover a sudden stop",
		bp_cover_stop_tip = "For erratic movement, check whether Hook can reach both a stopped enemy and their projected paths. Straight runs keep full lead.",
		bp_arc = "Predict curved runs",
		bp_arc_tip = "Follow a steady curve while the enemy keeps turning at a consistent rate. Straight runs need no extra samples.",
		bp_fog_predict = "Predict in Brief Fog",
		bp_fog_predict_tip = "Briefly tracks enemies after they step into fog (up to 1.8s) using last speed and position.",
		bp_wall_slide = "Slide Along Cliffs & Trees",
		bp_wall_slide_tip = "Curves predicted walking paths around nearby trees and walls.",
		bp_ally_skip_chan = "Avoid interruptions",
		bp_ally_skip_chan_tip = "Skip channelling allies unless the cursor is within 140 units of them.",
		bp_edge_snipe = "Hook past creeps",
		bp_edge_snipe_tip = "Tracks moving creeps and allies to curve Hook shots cleanly past blockers.",
		bp_gear_corridor = "Corridor Settings",
		bp_obs_safety = "Blocker Margin",
		bp_obs_safety_tip = "Extra gap kept around creeps and allies so hooks do not clip them.",
		bp_dying_creep = "Shoot Through Dying Creeps",
		bp_dying_creep_tip = "Fires through a creep only when incoming allied damage kills it before the hook reaches it.",
		bp_clump_enemy = "Allow another hero",
		bp_clump_enemy_tip = "In Enemy Hook mode, still fires if another enemy steps into the line ahead of your target.",
		bp_pango_safe = "Skip Rolling Pangolier",
		bp_pango_safe_tip = "Avoids hooking Rolling Thunder unless it kills him or you have Debuff Immunity.",
		bp_stop_cancel = "Cancel a miss",
		bp_stop_cancel_tip = "Adjusts aim while turning and cancels Hook if the target blinks, uses Eul, or gets blocked.",
		bp_gear_cancel = "Windup Safety",
		bp_turn_reaim = "Adjust Aim While Turning",
		bp_turn_reaim_tip = "Updates the Hook angle smoothly while Pudge is still turning, without cancelling.",
		bp_cancel_margin = "Dodge Cancel Tolerance",
		bp_cancel_margin_tip = "How far sideways a target must dodge past catch width before cancelling the cast.",
		bp_never_manual = "Never Cancel Manual Hooks",
		bp_never_manual_tip = "Never overrides or cancels a Meat Hook you pressed yourself.",
		bp_timed_sync = "Time the hook",
		bp_timed_sync_tip = "Times Hook landing for Eul, Astral, teleports, Aegis and allied Atos or Gleipnir.",
		bp_gear_timed = "Timed Hook Targets",
		bp_timed_stasis = "Cyclone and banish",
		bp_timed_stasis_tip = "Waits and lands Hook exactly when invulnerable banish or cyclone ends.",
		bp_timed_tp = "Teleport timing",
		bp_timed_tp_tip = "Interrupts fleeing teleports and times Hook to catch arriving enemies.",
		bp_auto_tp = "Auto-Hook TP Arrivals",
		bp_auto_tp_tip = "Automatically hooks confirmed enemy TP arrivals and Aegis or WK Reincarnation without holding a key.",
		bp_timed_reincarn = "Aegis and rebirth",
		bp_timed_reincarn_tip = "Times Hook for Aegis (5.0s) and Wraith King Reincarnation (3.0s) respawns.",
		bp_atos_sync = "Sync with Allied Atos or Gleipnir",
		bp_atos_sync_tip = "Uses the expected arrival time of an allied root to adjust Hook aim.",
		bp_protect_team_cc = "Preserve allied CC",
		bp_protect_team_cc_tip = "Holds Hook until allied Chronosphere, Black Hole, Duel, RP or Lasso finishes.",
		bp_save_risk = "Risky rescue",
		bp_save_risk_tip = "Compares nearby enemies and tower range at Pudge and the ally. A warning still allows the pull.",
		bp_save_risk_warn = "Warn",
		bp_save_risk_block = "Cancel",
		bp_reserve_r = "Save Mana for Dismember",
		bp_reserve_r_tip = "Before spending mana on optional actions, budget for Dismember and a planned Hook. Does not block Hook itself.",
		bp_gear_reserve = "Mana Reserve",
		bp_reserve_extra = "Extra Mana Cushion",
		bp_reserve_extra_tip = "Additional mana kept on top of Dismember's cost.",
		bp_items_enable = "Use items",
		bp_items_enable_tip = "Controls the regular item list. Blink, shield breaking, team items and neutral items have separate controls.",
		bp_enemy_items = "Items on Enemy Hook",
		bp_enemy_items_tip = "Use enabled combat, neutral and team items while holding Enemy Hook. Reserves mana for Hook and Dismember. Never casts Blink.",
		bp_combo_items = "Combat items",
		bp_combo_items_tip = "Select allowed items here. Blink also needs Blink into R under Combo Settings.",
		bp_linken_enable = "Break Linken's Sphere",
		bp_linken_enable_tip = "Use an allowed item to break Linken's. R waits for the shield to drop even when breaking is off. R also waits out Lotus, Mirror Shield and Counterspell.",
		bp_gear_linken = "Linken's Settings",
		bp_linken_items = "Breaker Priority",
		bp_linken_items_tip = "Drag items to set the order used to break Linken's Sphere (non-triggering items are excluded).",
		bp_reflect_safe = "Protect other items",
		bp_reflect_safe_tip = "Also hold offensive targeted items against spell reflection. R and Linken's breakers always wait out reflection.",
		bp_neutrals_enable = "Neutral items",
		bp_neutrals_enable_tip = "Uses an allowed item in Combo, even when regular items are off. Keeps mana for the planned abilities.",
		bp_gear_neutrals = "Neutral Items Pool",
		bp_neutral_items = "Allowed neutral items",
		bp_neutral_items_tip = "Left-click icons to allow or block use. Fallen Sky, Mandible and Prism are opt-in. Random movement, pushes, bounty rerolls and stance changes stay manual.",
		bp_team_items = "Team items",
		bp_team_items_tip = "Uses Pipe, Crimson, Greaves, Mek, Drums, Bearing, Solar Crest and Glimmer Cape in fights.",
		bp_gear_team = "Team item rules",
		bp_team_min_allies = "Min Allies Nearby",
		bp_team_min_allies_tip = "Minimum allied heroes near you (including Pudge) to trigger aura items.",
		bp_item_hp_thresh = "Low HP Save Trigger (%)",
		bp_item_hp_thresh_tip = "HP percent that triggers defensive saves like Blade Mail, Satanic, Glimmer or Greaves.",
		bp_anti_rubick = "Anti-Rubick",
		bp_anti_rubick_tip = "Helps stop enemy Rubick from stealing Hook or Dismember with Spell Steal.",
		bp_gear_rubick = "Anti-Rubick Options",
		bp_rubick_mode = "Protection Mode",
		bp_rubick_mode_tip = "Quick Rot Flick briefly taps Rot to hide your last spell. Alert Only shows a warning badge.",
		bp_rubick_flick = "Quick Rot Flick",
		bp_rubick_warn = "Alert Only",
		bp_dism_rot = "During Dismember",
		bp_dism_rot_tip = "Automatically turns Rot on during Dismember (manual or Combo) and watches your HP.",
		bp_gear_dism_rot = "Dismember Rot Options",
		bp_dism_rot_hp = "Turn OFF At HP (%)",
		bp_dism_rot_hp_tip = "Turns Rot off mid-channel if Pudge's health drops to or below this percent.",
		bp_dism_rot_off = "Turn Off After R Ends",
		bp_dism_rot_off_tip = "When off, return an active Rot to manual control after R if your HP is above the safety limits.",
		bp_rot_combo = "During combat",
		bp_rot_combo_tip = "Controls Rot during Combo. Automatic damage block has its own switch.",
		bp_gear_rot_combo = "Rot & Meat Shield Options",
		bp_rot_on_hp = "Turn Rot ON Above HP (%)",
		bp_rot_on_hp_tip = "Rot starts above this HP level. If the two limits overlap, the ON threshold stays one percentage point above OFF.",
		bp_rot_off_hp = "Turn Rot OFF At HP (%)",
		bp_rot_off_hp_tip = "Turns script Rot off at or below this health percentage. Dismember uses its own limit.",
		bp_flesh_heap_auto = "Automatic Meat Shield",
		bp_flesh_heap_auto_tip = "Activates damage block during Dismember or near enemies in Combo, with Rot or at 70% health or below.",
		bp_draw_enable = "Show indicators",
		bp_draw_enable_tip = "Show targeting, timers and inventory switches.",
		bp_draw_line = "Target lock",
		bp_draw_line_tip = "Tracks your aim, the actual Hook target and Dismember while held.",
		bp_draw_range = "Hook Range Circle",
		bp_draw_range_tip = "Draws a subtle Meat Hook max cast range ring around Pudge.",
		bp_draw_timed = "Enemy timers",
		bp_draw_timed_tip = "Shows up to five countdowns above targets, teleport arrivals and respawns.",
		bp_draw_combo_hud = "Blink and approach",
		bp_draw_combo_hud_tip = "Mark Blink placement and the approach direction after a catch.",
		bp_hide_under_menu = "Hide in menu",
		bp_hide_under_menu_tip = "Hide game overlays when the Umbrella menu is open.",
		bp_upd_mode = "Update Mode",
		bp_upd_mode_tip = "Ask: shows the What's New card. Auto: installs in main menu. Off: manual check only.",
		bp_upd_m_ask = "Ask Me",
		bp_upd_m_auto = "Auto",
		bp_upd_m_off = "Off",
		bp_upd_status_lbl = "Version",
		bp_upd_check = "Check for updates",
		bp_upd_check_tip = "Check GitHub for a newer version and open the update card if available.",
		bp_upd_changelog = "What's new",
		bp_upd_changelog_tip = "Show the changes in this version.",
		bp_upd_reload = "Reload Scripts",
		bp_upd_reload_tip = "Reloads Umbrella scripts (available outside a match).",
		bp_upd_st_idle = "%s (up to date)",
		bp_upd_st_local = "%s (local build)",
		bp_upd_st_checking = "%s (checking...)",
		bp_upd_st_downloading = "Downloading %s...",
		bp_upd_st_avail = "New version: %s",
		bp_upd_st_ready = "Ready: %s (reload)",
		bp_upd_st_err = "%s (no connection)",
		bp_upd_st_nowrite = "%s (could not save)",
		bp_upd_st_manual = "%s (manual update)",
		bp_upd_st_off = "%s (updates off)",
		bp_upd_st_dup = "%s (extra copies: %d)",
		bp_upd_card_title = "Pudge Pro",
		bp_upd_card_sub_avail = "Update available",
		bp_upd_card_sub_done = "Updated",
		bp_upd_card_sub_cur = "Build features",
		bp_upd_card_dl = "Downloading update...",
		bp_upd_card_ready = "Update installed. Reload scripts to apply.",
		bp_upd_card_manual = "Auto-verify is unavailable here. Update pudge_pro.lua manually from GitHub.",
		bp_upd_card_fallback = "Standalone Pudge Pro with smart Combo, exact Hook aiming and extra utilities.",
		bp_upd_btn_update = "Update",
		bp_upd_btn_later = "Later",
		bp_upd_btn_skip = "Skip",
		bp_upd_btn_reload = "Reload Now",
		bp_upd_btn_ok = "Got It",
		bp_upd_toast_ready = "[Pudge Pro] Updated to %s. Reloading...",
		bp_upd_toast_ready_manual = "[Pudge Pro] Updated to %s. Click Reload Scripts to apply.",
		bp_upd_toast_avail = "[Pudge Pro] Version %s is available.",
		bp_upd_toast_manual = "[Pudge Pro] Version %s is available on GitHub. Update pudge_pro.lua manually.",
		bp_upd_toast_latest = "[Pudge Pro] You already have the latest version (%s).",
		bp_upd_toast_local = "[Pudge Pro] Local build %s is active.",
		bp_upd_toast_dedup = "[Pudge Pro] Removed %d duplicate file(s), kept %s.",
		bp_upd_toast_dedup_lock = "[Pudge Pro] Found %d duplicate file(s) in scripts/. Please remove extras manually.",
		bp_upd_toast_dup_diff = "[Pudge Pro] Two different builds share %s. Both were kept safely.",
		bp_hud_rubick = "Rubick can steal!",
		bp_sec_fmt = "%s %.1fs",
		bp_tm_tp = "TP",
		bp_tm_solar = "Gate",
		bp_tm_aegis = "Aegis",
		bp_tm_reincarn = "Reincarn",
		bp_tm_eul = "Eul",
		bp_tm_wind = "Wind Waker",
		bp_tm_tornado = "Tornado",
		bp_tm_cyclone = "Cyclone",
		bp_tm_astral = "Astral",
		bp_tm_disrupt = "Disruption",
		bp_tm_phase = "Phase",
		bp_tm_nightmare = "Nightmare",
		bp_tm_song = "Song",
		bp_tm_cc = "Timed",
		bp_hud_intercept = "Wrong target",
	},
	ru = {
		bp_badges = "Метки предметов",
		bp_badges_tip = "Ctrl + ЛКМ на метке отключает выбранные способы применения предмета. Повторный клик вернёт их. Выключенные разделы останутся выключенными. Вручную предмет доступен всегда.",
		bp_gear_badge = "Управление метками",
		bp_badge_ctrl = "Только с Ctrl",
		bp_badge_ctrl_tip = "Выключи, чтобы переключать обычным кликом по метке. За пределами метки мышь работает как обычно.",

		bp_badge_on = "ВКЛ",
		bp_badge_off = "ВЫКЛ",
		bp_badge_click = "ЛКМ",
		bp_badge_enable = "Включить",
		bp_badge_block = "Выключить",
		bp_badge_config = "См. настройки",
		bp_hud_save_warn = "Опасный хук",
		bp_nt_ash_legion_shield = "Физический барьер в ближнем бою. Замедляет Пуджа.",
		bp_nt_kobold_cup = "Ускорение при погоне.",
		bp_nt_jidi_pollen_bag = "Урон и снижение лечения у врагов рядом.",
		bp_nt_idol_of_screeauk = "Уклонение и сопротивление замедлению в бою.",
		bp_nt_minotaur_horn = "Защита вблизи, если ещё нет иммунитета.",
		bp_nt_polliwog_charm = "Восстановление здоровья Пуджа при 70% и ниже.",
		bp_nt_demonicon = "Призыв воинов рядом с противником.",
		bp_nt_fallen_sky = "Прыжок метеором по неподвижной цели в безопасную точку.",
		bp_nt_crippling_crossbow = "Замедление и снижение лечения цели.",
		bp_nt_seeds_of_serenity = "Создать область лечения под раненым Пуджем.",
		bp_nt_brick = "Физический урон врагу и его барьеру.",
		bp_nt_mana_draught = "Восстановить ману до сближения. Урон может прервать эффект.",
		bp_nt_heavy_blade = "Снять развеиваемое усиление врага или корни Атоса с Пуджа.",
		bp_nt_metamorphic_mandible = "Ускорение в погоне ценой снижения брони.",
		bp_nt_riftshadow_prism = "Создать иллюзию за здоровье. Управление остаётся у игрока или Illusion Controller.",
		bp_profile_layout = "Перенос настроек",
		bp_tabs_migrated = "Настройки перенесены",
		bp_tabs_ru = "Русские вкладки",
		bp_native_layout = "Новое меню",
		bp_group_safety = "Защита",
		bp_group_target = "Выбор цели",
		bp_group_marks = "Инвентарь",
		bp_gear_weave = "Антизигзаг",
		bp_review_enabled = "Разбор комбо",
		bp_review_enabled_tip = "Покажет время хука и ульты на вкладке настроек панели. Можно включить после боя, даже если журнал был выключен.",
		bp_replay_retry = "Повтор R",
		bp_replay_retry_tip = "Сколько времени прошло от первой команды R до последней попытки по той же цели.",
		bp_renewal = "Автопродление вкл.",
		bp_renewal_tip = "В Umbrella включено автопродление контроля. Его фильтры определяют, какие умения затрагиваются. Pudge Pro не меняет чужие настройки.",
		bp_group_timing = "Тайминг ульты",
		bp_quick_initialized_v1 = "Применены быстрые настройки",
		bp_quick_backup_v1 = "Прошлые параметры боя",
		bp_quick_apply = "Максимальный отклик",
		bp_quick_apply_tip = "Ускорить бросок, подход, прыжок и ульту. Клавиши, списки предметов и ограничения безопасности сохраняются.",
		bp_quick_restore = "Вернуть настройки",
		bp_quick_restore_tip = "Восстановить боевые параметры, сохранённые перед последним применением максимального отклика.",

		bp_page_main = "Комбо",
		bp_hud_intercept = "Другая цель",
		bp_page_hook = "Хук",
		bp_page_items = "Предметы",
		bp_page_display = "Экран",
		bp_group_main = "Настройки героя",
		bp_group_combo = "Движение и атака",
		bp_group_ballistics = "Настройки хука",
		bp_group_timed = "Помощь союзникам",
		bp_group_items = "Настройки предметов",
		bp_group_extras = "Гниение",
		bp_group_visuals = "Прицел и таймеры",
		bp_group_update = "Обновления",
		bp_enable = "Включить",
		bp_enable_tip = "Удерживай клавишу комбо, хука врага или спасения союзника. Прицеливание и движение находятся в настройках комбо.",
		bp_gear_extra = "Параметры Пуджа",
		bp_approach = "Подходить к цели",
		bp_approach_tip = "Пока держишь хук врага или комбо, подойти к видимой цели на дальность приёма. При спасении союзника Пудж остаётся на месте.",
		bp_gear_approach = "Настройки подхода",
		bp_approach_q = "При удержании хука",
		bp_approach_q_tip = "Подойти для Q, когда до точки попадания не хватает дальности. В туман не идти.",
		bp_approach_combo = "При удержании комбо",
		bp_approach_combo_tip = "Сближаться по линии к врагу до начала боя. В режимах без движения подход отключён.",
		bp_approach_limit = "Максимум для подхода",
		bp_approach_limit_tip = "Насколько далеко за пределами дальности можно начать подход. Пудж двигается короткими отрезками.",
		bp_prefer_blink = "Блинк в приоритете",
		bp_prefer_blink_tip = "Если для прыжка с ультой не хватает до 180 единиц, сначала подойти, сохранив хук. Требуется подход в комбо.",
		bp_edge_blink = "Прыжок на пределе",
		bp_edge_blink_tip = "Если вплотную не достать, прыгнуть на предельную дальность, когда хватает R. Проверки препятствий и опасности остаются.",
		bp_early_break = "Снять Линку в полёте",
		bp_early_break_tip = "После своего попадания снять Линку разрешённым мгновенным предметом до входа в радиус R. Не применять предметы со сдвигом.",
		bp_lead_ms = "Упреждение R (мс)",
		bp_lead_ms_tip = "Предел упреждения для одного приказа R. Учитывает задержку и один тик, максимум 100 единиц до радиуса. Ноль отключает упреждение.",
		bp_trace_orders = "Чужие приказы",
		bp_trace_orders_tip = "Показывать метку последнего внешнего приказа в разборе комбо. При включённом журнале писать также команду и время.",
		bp_arcane_mana = "Мана от синего блинка",
		bp_arcane_mana_tip = "Если для R не хватает только маны, разрешить прыжок с Arcane Blink, когда восстановления хватит. После посадки проверить ману.",
		bp_shield_channel = "Предметы во время R",
		bp_shield_channel_tip = "Разрешить выбранные Shiva и Blade Mail после начала канала ульты. Выключение не затрагивает W и E.",
		bp_grenade_hp = "Здоровье после гранаты",
		bp_grenade_hp_tip = "Минимум здоровья после расхода и потери бонуса последней гранаты. Включи гранату в списке предметов.",
		bp_phase_pull = "Фазы при попадании",
		bp_phase_pull_tip = "После первого шага на длинном притягивании один раз нажать разрешённые Phase Boots. Ульта важнее ускорения.",
		bp_gear_combat = "Условия предметов",
		bp_group_review = "Разбор комбо",
		bp_replay_q = "От хука до R",
		bp_replay_step = "Шаг после хука",
		bp_replay_forward = "До движения",
		bp_replay_forward_tip = "Время до первого заметного смещения к цели хотя бы на 3 единицы. Прочерк означает, что смещение не удалось увидеть.",
		bp_replay_before = "Шаг до хука",
		bp_replay_step_tip = "Когда отправлен первый приказ движения относительно попадания хука. Сам герой может тронуться позже.",
		bp_replay_blink = "От блинка до R",
		bp_replay_direct = "Ульта без входа",
		bp_qlog_aim = "Хук",
		bp_qlog_pause = "Пауза",
		bp_qlog_tip = "Показывает последний приказ и последнюю причину ожидания при удержании. Время считается по последовательным замерам. Попадание проверяется отдельно.",
		bp_qlog_normal = "Упреждение",
		bp_qlog_still = "На месте",
		bp_qlog_special = "По таймингу",
		bp_qlog_block = "Путь перекрыт",
		bp_qlog_move = "Низкая оценка",
		bp_qlog_reach = "Вне дальности",
		bp_qlog_none = "Цель не выбрана",
		bp_qlog_time = "Ждём момент",
		bp_qlog_ready = "Между приказами",
		bp_qlog_cd = "Перезарядка",
		bp_qlog_mana = "Мало маны",
		bp_qlog_busy = "Каст недоступен",
		bp_qlog_input = "Ручной приказ",
		bp_qlog_dodge = "Dodger бьёт мину",
		bp_qlog_hide = "Невидимость",
		bp_qlog_cut = "Отмена при увороте",
		bp_qlog_obstacle = "Отмена из-за помехи",
		bp_qlog_cancel = "Отмена замаха",
		bp_qlog_flight = "Прошлый хук",
		bp_qlog_channel = "Идёт каст",
		bp_qlog_turn = "Смена курса",
		bp_replay_entry = "Пока нет комбо",
		bp_replay_entry_tip = "От попадания хука или прыжка до первого приказа R. Повторный приказ показывается отдельно.",
		bp_replay_phase = "Приказ до замаха",
		bp_replay_channel = "Замах до канала",
		bp_replay_cast_tip = "При повторном приказе отсчёт до замаха идёт от последней попытки. Прочерк означает, что переход не замечен.",
		bp_replay_gap = "Разрыв контроля",
		bp_replay_overlap = "Запас контроля",
		bp_replay_gap_tip = "От конца притягивания до канала R на той же цели. Запас означает, что R началась раньше. Это время по наблюдениям клиента.",
		bp_replay_other = "Метка",
		bp_replay_command = "Команда",
		bp_replay_move = "Движение",
		bp_replay_attack = "Атака",
		bp_replay_stop = "Стоп или удержание",
		bp_replay_no_ack = "Приказ R не подтверждён",
		bp_replay_cancel = "Клавиша отпущена · отправлен стоп R",
		bp_guard = "Защита ульты",
		bp_guard_tip = "Последняя причина задержки или отмены ульты. Ручные приказы и команды других скриптов сохраняют управление.",
		bp_guard_linken = "Ульта ждёт · Линка",
		bp_guard_break = "Ульта ждёт · сбиваем Линку",
		bp_guard_mirror = "Ульта ждёт · зеркальный щит",
		bp_guard_lotus = "Ульта ждёт · Лотус",
		bp_guard_counter = "Ульта ждёт · щит Антимага",
		bp_guard_eul = "Ульта ждёт · циклон",
		bp_guard_other = "Приказ ульты вне Pudge Pro",
		bp_guard_immune = "Ульта ждёт · неуязвимость",
		bp_guard_stop = "Отправлен стоп",
		bp_guard_range_tip = "Расстояние до цели в момент приказа Pudge Pro и расчётная дальность R. Ранний приказ не означает, что замах уже начался.",
		bp_replay_ext_r = "Чужая R",
	bp_replay_ext_tip = "Время от захвата до первого приказа R без нашей метки по той же цели. По метке нельзя доказать источник команды или причину прерывания.",
		bp_replay_boots = "Приказ на Фазы",
	bp_replay_boots_tip = "Время нашего приказа Phase Boots после попадания хука. Команда не подтверждает, что ускорение началось.",
		bp_guard_range = "R / дальность",
		bp_guard_budget = "До конца замаха ~",
	bp_guard_budget_tip = "Оценка остатка замаха при окончании хука. Считаем от первого видимого кадра замаха с учётом времени применения R. Точный разрыв виден только по началу канала.",
		bp_replay_eul = "Циклон после тяги",
	bp_guard_cyclone = "Цель в циклоне",
	bp_replay_eul_tip = "Первый замеченный циклон на этой цели в конце притягивания или вскоре после него. Время нажатия кнопки и источник эффекта неизвестны.",
		bp_guard_late = "Замах после тяги",
		bp_guard_edge = "Остаток тяги",
		bp_guard_edge_tip = "Сколько ещё длилось притягивание в момент начала замаха R. Если времени меньше замаха, враг может успеть нажать предмет.",
		bp_replay_interrupted = "Замах R без канала",
		bp_replay_other_tip = "Последняя замеченная внешняя команда Пуджу во время связки. Имя взято из метки приказа. Скрытые команды определить нельзя.",
		bp_replay_unknown = "Без метки",
		bp_replay_ms = "мс",
		bp_cover_gap = "Хекс перед ультой",
		bp_cover_gap_tip = "Если контроля хука может не хватить, один раз применить разрешённый Hex до входа в радиус R. Нужен запас маны. Учитывает БКБ, отражение и Линку.",
		bp_fast_q = "Не затягивать хук",
		bp_fast_q_tip = "После одного предмета проверить возможность хука до остальных трат. При закрытой линии броска не будет.",
		bp_debug_trace = "Журнал действий",
		bp_debug_trace_tip = "Пишет короткие события (бросок, отмена, комбо) в debug.log для разбора ошибок.",
		bp_invis_safe = "Беречь невидимость",
		bp_invis_safe_tip = "После ухода в невидимость останавливает прежнее удержание и автоматический хук. Для новой атаки нажми клавишу ещё раз.",
		bp_warn_pudge = "Включён второй Пудж",
		bp_warn_pudge_tip = "Оба скрипта могут отдавать команды Пуджу. Проверь клавиши и отключи повторяющиеся действия.",
		bp_warn_ks = "Автодобивание вкл.",
		bp_warn_ks_tip = "Встроенное добивание героев может потратить предмет или способность раньше комбо.",
		bp_combo_key = "Комбо",
		bp_combo_key_tip = "Удерживай у врага. Пудж выберет способ сближения и применит разрешённые способности и предметы.",
		bp_enemy_key = "Хук врага",
		bp_enemy_key_tip = "Удерживай у нужного врага. Пудж рассчитает упреждение и проверит, свободен ли путь хука.",
		bp_ally_key = "Хук союзника",
		bp_ally_key_tip = "Удерживай у союзника, чтобы притянуть его к Пуджу. Приоритет у раненых и оглушённых. Осколок не нужен.",
		bp_after_block = "Бодиблок после хука",
		bp_after_block_tip = "Когда ульта недоступна, удерживай комбо или хук врага, чтобы перекрыть цели путь с гниением. Блок важнее движения за курсором. В режимах Только атаки и Не управлять герой не идёт на блок.",
		bp_entry_mode = "Первое действие",
		bp_entry_mode_tip = "В упор всегда начинает с ульты. Режим Q проверяет бросок до предметов. Режим R оставляет хук в запасе, если до захвата осталось не больше 120 единиц.",
		bp_entry_smart = "Умный выбор",
		bp_entry_r_first = "Сначала ульта (R)",
		bp_entry_q_first = "Сначала хук (Q)",
		bp_combo_abilities = "Умения в комбо",
		bp_combo_abilities_tip = "Выбери разрешённые способности. Первое действие задаётся настройкой выше.",
		bp_gear_auto_combo = "После хука",
		bp_after_aim = "Ульта после хука",
		bp_after_aim_tip = "Продолжай держать хук врага, чтобы после попадания бежать к цели и применить ульту при первой возможности.",
		bp_after_manual = "После ручного хука",
		bp_after_manual_tip = "Разрешает продолжить притягивание шагом и ультой при удержании комбо после ручного броска.",
		bp_blink_combo = "Блинк в ульту",
		bp_blink_combo_tip = "Прыгать вплотную со своей стороны и сразу применять ульту. Край радиуса использовать при дальнем прыжке. Блинк должен быть выбран в предметах.",
		bp_gear_blink = "Куда можно прыгать",
		bp_blink_margin = "Запас радиуса R",
		bp_blink_margin_tip = "Желаемый запас до границы R. Если включён прыжок на пределе, дальний вход разрешён и без запаса.",
		bp_blink_tower = "Прыгать под вышку",
		bp_blink_tower_tip = "Разрешает прыгать в зону атаки вражеской башни.",
		bp_blink_max_outnum = "Перевес врагов",
		bp_blink_max_outnum_tip = "Сравнивает число врагов и союзников у места прыжка. Ноль запрещает прыжок при любом перевесе врагов.",
		bp_close_q = "Разрешить хук в упор",
		bp_close_q_tip = "Разрешает бросок вблизи, если ульта недоступна. Когда можно схватить цель, приоритет у ульты.",
		bp_pull_step = "Бежать навстречу",
		bp_pull_step_tip = "Пока хук тянет врага, бежать прямо к нему. При входе в радиус сразу пробовать ульту.",
		bp_gear_pull = "Сближение",
		bp_pre_step = "Шаг в полёте хука",
		bp_pre_step_tip = "Пока держишь комбо или хук врага, сделать короткий шаг, если путь свободен и ульта готова. При промахе Пудж может пройти до 104 единиц.",
		bp_flight_ms = "Шаг до захвата (мс)",
		bp_flight_ms_tip = "За сколько до попадания сделать короткий шаг при дальнем хуке по неподвижной цели. Нужен свободный путь. Для прежнего момента шага выбери 180.",
		bp_step_cap = "Запас хода",
		bp_step_cap_tip = "Продлить путь за расчётную точку встречи, чтобы Пудж не тормозил до ульты. Как только R доступна, ждать конца движения не нужно.",
		bp_edge_r = "Ульта с края",
		bp_edge_r_tip = "Пытается схватить врага, как только хватает дальности, ещё во время притягивания.",
		bp_walk_mode = "Движение",
		bp_walk_mode_tip = "Атака и шаг бежит на опережение и даёт тычки только когда это не срывает погоню. Ниже можно включить экспериментальный бодиблок. За курсором ведёт к мышке. Оба режима не сбивают замах атаки.",
		bp_walk_hitrun = "Атака и шаг",
		bp_walk_orb = "За курсором",
		bp_walk_atk = "Только атаки",
		bp_walk_off = "Не управлять",
		bp_gear_walk = "Настройки шага и атаки",
		bp_bodyblock = "Бодиблок (экспериментально)",
		bp_bodyblock_tip = "Экспериментальный трёхзонный бодиблок по углу (по умолчанию выключен). Заходит с фланга если быстрее цели, обгоняет с плеча и режет путь самой дальней из трёх точек перед носом. Стиль и безопасные тычки доступны в шестерёнке, а авто-блок без ульты в После хука -> Бодиблок после хука.",
		bp_gear_bodyblock = "Настройки бодиблока",
		bp_bb_style = "Стиль блока",
		bp_bb_style_tip = "Агрессивный режет максимально близко к носу цели. Оптимальный держит баланс плотности и стабильности. Плавный оставляет больше запаса вперёд и даёт меньше приказов.",
		bp_bb_aggressive = "Агрессивный",
		bp_bb_optimal = "Оптимальный",
		bp_bb_smooth = "Плавный",
		bp_bb_hits = "Безопасные тычки в бодиблоке",
		bp_bb_hits_tip = "Разрешает удары с руки в бодиблоке только когда враг не успеет проскочить за время замаха, а также для добивания и целей в контроле. Если выключить, Пудж бьёт только на добивание и по стоячим.",
		bp_attack_inset = "Запас при сближении",
		bp_attack_inset_tip = "На сколько единиц заходить внутрь дальности атаки при подходе.",
		bp_keep_inset = "Отступ от края атаки",
		bp_keep_inset_tip = "Насколько близко Пудж держится к стоячей цели между ударами. Чем больше значение, тем плотнее (при 50 идёт вплотную).",
		bp_min_move = "Минимальная длина шага",
		bp_min_move_tip = "Пудж пропускает шаги короче этого расстояния.",
		bp_cursor_radius = "Радиус у курсора",
		bp_cursor_radius_tip = "На каком расстоянии от мышки скрипт ищет цель для комбо и хука.",
		bp_target_lock_ms = "Удержание цели (мс)",
		bp_target_lock_ms_tip = "Коротко держит выбранного героя, чтобы прицел не прыгал между двумя врагами рядом.",
		bp_extra_targets = "Другие цели",
		bp_extra_targets_tip = "Выбери нестандартных врагов, которых комбо и хук тоже будут ловить.",
		bp_gear_targets = "Кого еще считать целью",
		bp_extra_bear = "Медведь Друида",
		bp_extra_bear_tip = "Разрешает хук и комбо по медведю Друида.",
		bp_extra_tempest = "Копия Арка",
		bp_extra_tempest_tip = "Разрешает выбирать копию Арк Вардена.",
		bp_extra_venge = "Иллюзия Венги",
		bp_extra_venge_tip = "Разрешает выбирать иллюзию Венги от Аганима.",
		bp_bind_combo_name = "Пудж: комбо",
		bp_bind_enemy_name = "Пудж: хук врага",
		bp_bind_ally_name = "Пудж: притянуть союзника",
		bp_min_conf = "Мин. оценка хука",
		bp_min_conf_tip = "45 баллов в быстром профиле. Если поднять порог, хук может дольше ждать при резких манёврах. Баллы не показывают вероятность попадания.",
		bp_gear_pred = "Настройки упреждения",
		bp_fast_cap = "Время снижения порога (мс)",
		bp_fast_cap_tip = "Работает при пороге выше 45. За это время при удержании клавиши он снижается до 45. Закрытая линия по-прежнему блокирует хук.",
		bp_weave = "Антизигзаг",
		bp_qlog_rhythm = "Повтор маршрута",
		bp_weave_exit = "Выход из зигзага",
		bp_weave_exit_tip = "При устойчивом ритме сместить прицел по ходу врага, если хук достаёт до обоих краёв зигзага. Без дополнительной паузы. Учитывает препятствия.",
		bp_weave_tip = "После трёх разворотов целиться между краями, если хук достаёт до обоих. Для широкого зигзага нужны четыре разворота и совпадение с прошлым маршрутом.",
		bp_cover_stop = "Учесть остановку",
		bp_cover_stop_tip = "При неровном беге проверить, можно ли зацепить врага и при остановке, и при продолжении движения. На прямой сохраняется полное упреждение.",
		bp_arc = "Бег по дуге",
		bp_arc_tip = "Учитывать плавный поворот, пока враг бежит по устойчивой дуге. При движении по прямой ждать замеров не нужно.",
		bp_fog_predict = "Учитывать уход в туман",
		bp_fog_predict_tip = "Продолжает оценивать движение цели до 1,8 с после потери обзора.",
		bp_wall_slide = "Обход деревьев и стен",
		bp_wall_slide_tip = "Поворачивает прогноз пути цели вдоль ближайших деревьев и обрывов.",
		bp_ally_skip_chan = "Не сбивать каст",
		bp_ally_skip_chan_tip = "Пропускает союзника, пока он телепортируется или поддерживает заклинание. Наведи курсор ближе 140 единиц, чтобы всё же притянуть его.",
		bp_edge_snipe = "Обходить крипов",
		bp_edge_snipe_tip = "Следит за движением крипов и союзников, чтобы цеплять врага самым краем хука.",
		bp_gear_corridor = "Настройки обхода крипов",
		bp_obs_safety = "Запас до препятствий",
		bp_obs_safety_tip = "Дополнительный зазор вокруг крипов и союзников, чтобы хук случайно не зацепил их.",
		bp_dying_creep = "Учитывать гибель крипов",
		bp_dying_creep_tip = "Учитывает уже летящие атаки, если по расчёту крип погибнет до встречи с хуком.",
		bp_clump_enemy = "Задеть другого врага",
		bp_clump_enemy_tip = "В режиме Хук врага не отменяет бросок, если перед целью зашел другой вражеский герой.",
		bp_pango_safe = "Учитывать перекат Пангольера",
		bp_pango_safe_tip = "Пропускает опасный захват в перекате, если хук не добивает врага и Пудж уязвим к оглушению.",
		bp_stop_cancel = "Отменять промах",
		bp_stop_cancel_tip = "Пока хук ещё не вылетел, проверяет, не ушла ли цель и не перекрыл ли кто-то путь.",
		bp_gear_cancel = "Настройки защиты замаха",
		bp_turn_reaim = "Доводка при развороте",
		bp_turn_reaim_tip = "Плавно уточняет точку хука без отмены, пока Пудж еще поворачивается.",
		bp_cancel_margin = "Допуск уворота",
		bp_cancel_margin_tip = "Насколько цель должна отклониться от линии хука для отмены броска.",
		bp_never_manual = "Не трогать ручные хуки",
		bp_never_manual_tip = "Никогда не перебивает и не отменяет хук, который ты нажал сам.",
		bp_timed_sync = "Хук по таймингу",
		bp_timed_sync_tip = "Подгадывает прилет хука под Еул, Астрал, телепорт, Аегис и летящий Атос или Глейпнир.",
		bp_gear_timed = "События для расчёта",
		bp_timed_stasis = "Еул, изгнание и сон",
		bp_timed_stasis_tip = "Подбирает время броска к ожидаемому окончанию неуязвимости.",
		bp_timed_tp = "Телепорты",
		bp_timed_tp_tip = "Сбивает улетающий ТП и ловит врагов в точке прилета.",
		bp_auto_tp = "Автохук на прилёте",
		bp_auto_tp_tip = "Разрешает фоновый бросок без клавиши, когда враг появляется в точке телепорта или воскрешения.",
		bp_timed_reincarn = "Аегис и воскрешение",
		bp_timed_reincarn_tip = "Рассчитывает бросок к моменту возвращения героя в бой.",
		bp_atos_sync = "Союзный Атос и Глейпнир",
		bp_atos_sync_tip = "При расчёте броска учитывает, когда союзный предмет остановит цель.",
		bp_protect_team_cc = "Не срывать контроль",
		bp_protect_team_cc_tip = "Старается не вытащить врага из области, где его удерживает союзник.",
		bp_save_risk = "Риск для союзника",
		bp_save_risk_tip = "Сравнивает число врагов у Пуджа и у союзника, проверяет вражеские башни. В режиме предупреждения хук всё равно летит.",
		bp_save_risk_warn = "Сообщить",
		bp_save_risk_block = "Отменить",
		bp_reserve_r = "Мана на ульту",
		bp_reserve_r_tip = "Перед тратой маны на предметы и защиту учитывает стоимость ульты и запланированного хука. Сам бросок не блокирует.",
		bp_gear_reserve = "Запас маны",
		bp_reserve_extra = "Дополнительный запас маны",
		bp_reserve_extra_tip = "Сколько маны оставлять сверху помимо стоимости ульты.",
		bp_items_enable = "Применять предметы",
		bp_items_enable_tip = "Управляет списком ниже. Прыжок, снятие Линки, помощь команде и нейтральный предмет настраиваются отдельно.",
		bp_enemy_items = "Предметы при хуке врага",
		bp_enemy_items_tip = "Применять выбранные боевые, нейтральные и командные предметы при удержании клавиши Хук врага. Сохраняет ману на хук и ульту. Блинк не использует.",
		bp_combo_items = "Боевые предметы",
		bp_combo_items_tip = "Выбери предметы для боя. Если нужен прыжок, разреши Блинк здесь и включи его в настройках комбо.",
		bp_linken_enable = "Сбивать Линку",
		bp_linken_enable_tip = "Шестерёнка открывает список предметов и их порядок. Без подходящего предмета ульта ждёт снятия Линки. Ульта также ждёт конца отражения.",
		bp_gear_linken = "Настройки сбития Линки",
		bp_linken_items = "Порядок предметов",
		bp_linken_items_tip = "Перетащи предметы, чтобы задать приоритет. Бесполезные против Линки предметы исключены.",
		bp_reflect_safe = "Беречь другие предметы",
		bp_reflect_safe_tip = "Задержать и направленные предметы при отражении. Ульта и сбитие Линки всегда ждут, пока спадёт отражение.",
		bp_neutrals_enable = "Нейтралки",
		bp_neutrals_enable_tip = "Использует надетый предмет в комбо независимо от обычных предметов. Сохраняет ману для запланированных способностей.",
		bp_gear_neutrals = "Когда применять артефакты",
		bp_neutral_items = "Разрешённые артефакты",
		bp_neutral_items_tip = "Выбери артефакты для комбо. Для метеора, превращения и призмы нужно явное разрешение. Толчок, случайный прыжок, смена стойки и списка наград остаются ручными.",
		bp_team_items = "Командные предметы",
		bp_team_items_tip = "Включает защиту и ускорение в бою. На союзника с низким здоровьем может применить накидку невидимости.",
		bp_gear_team = "Когда помогать",
		bp_team_min_allies = "Мин. союзников",
		bp_team_min_allies_tip = "Считает союзников в радиусе 800, включая Пуджа.",
		bp_item_hp_thresh = "Здоровье (%)",
		bp_item_hp_thresh_tip = "При каком запасе здоровья использовать защитные предметы.",
		bp_anti_rubick = "Защита от Рубика",
		bp_anti_rubick_tip = "Предупреждает, когда вражеский Рубик может украсть последнюю способность.",
		bp_gear_rubick = "Реакция на Рубика",
		bp_rubick_mode = "Режим защиты",
		bp_rubick_mode_tip = "Можно кратко включить гниение после важной способности или только показать предупреждение. Успех защиты не гарантирован.",
		bp_rubick_flick = "Кратко включить гниение",
		bp_rubick_warn = "Только предупреждать",
		bp_dism_rot = "Во время ульты",
		bp_dism_rot_tip = "Включает гниение во время ульты и бережёт здоровье Пуджа. Ручное гниение остаётся под твоим управлением.",
		bp_gear_dism_rot = "Здоровье во время ульты",
		bp_dism_rot_hp = "Выключать при здоровье (%)",
		bp_dism_rot_hp_tip = "Порог, при котором скрипт выключает своё гниение во время ульты.",
		bp_dism_rot_off = "Выключать после ульты",
		bp_dism_rot_off_tip = "Если выключено и здоровья достаточно, после ульты оставит включённое гниение под твоим управлением.",
		bp_rot_combo = "В бою",
		bp_rot_combo_tip = "Управляет гниением вблизи цели. Для автоматической защиты есть отдельная настройка.",
		bp_gear_rot_combo = "Гниение и защита",
		bp_rot_on_hp = "Включать выше (%)",
		bp_rot_on_hp_tip = "Гниение включается выше этого порога. Если пороги пересекаются, для включения нужен ещё один процентный пункт сверх порога выключения.",
		bp_rot_off_hp = "Выключать при (%)",
		bp_rot_off_hp_tip = "При таком запасе здоровья или ниже скрипт выключит своё гниение. Во время ульты действует отдельный порог.",
		bp_flesh_heap_auto = "Автоблок урона (E)",
		bp_flesh_heap_auto_tip = "Применяет защиту в ульте или рядом с врагом в комбо, при гниении либо при здоровье до 70%.",
		bp_draw_enable = "Показывать подсказки",
		bp_draw_enable_tip = "Показывать прицел, таймеры и метки предметов.",
		bp_draw_line = "Захват цели",
		bp_draw_line_tip = "При удержании показывает прицел и направление. В полёте, при притягивании и во время ульты следует за целью.",
		bp_draw_range = "Дальность хука",
		bp_draw_range_tip = "Показывает текущую дальность хука.",
		bp_draw_timed = "Таймеры над целью",
		bp_draw_timed_tip = "Показывает, когда враг вернётся в бой или завершит телепорт.",
		bp_draw_combo_hud = "Блинк и подход",
		bp_draw_combo_hud_tip = "Показывать место прыжка и направление движения после попадания хуком.",
		bp_hide_under_menu = "Скрыть под меню",
		bp_hide_under_menu_tip = "Скрывать подсказки на карте при открытом меню Umbrella.",
		bp_upd_mode = "Обновления",
		bp_upd_mode_tip = "Спрашивать: покажет карточку изменений. Авто: ставит в главном меню. Выкл: только вручную.",
		bp_upd_m_ask = "Спрашивать",
		bp_upd_m_auto = "Автоматически",
		bp_upd_m_off = "Выкл",
		bp_upd_status_lbl = "Версия",
		bp_upd_check = "Проверить обновления",
		bp_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
		bp_upd_changelog = "Что нового",
		bp_upd_changelog_tip = "Открыть список изменений версии.",
		bp_upd_reload = "Перезагрузить скрипты",
		bp_upd_reload_tip = "Перезагружает скрипты Umbrella (работает вне матча).",
		bp_upd_st_idle = "%s (свежая версия)",
		bp_upd_st_local = "%s (локальная сборка)",
		bp_upd_st_checking = "%s (проверяю...)",
		bp_upd_st_downloading = "Скачивание %s...",
		bp_upd_st_avail = "Доступна %s",
		bp_upd_st_ready = "Готова %s (перезагрузи)",
		bp_upd_st_err = "%s (нет связи)",
		bp_upd_st_nowrite = "%s (ошибка сохранения)",
		bp_upd_st_manual = "%s (обнови вручную)",
		bp_upd_st_off = "%s (выключено)",
		bp_upd_st_dup = "%s (лишние копии: %d)",
		bp_upd_card_title = "Pudge Pro",
		bp_upd_card_sub_avail = "Доступно обновление",
		bp_upd_card_sub_done = "Установлено",
		bp_upd_card_sub_cur = "Возможности сборки",
		bp_upd_card_dl = "Скачиваю обновление...",
		bp_upd_card_ready = "Готово! Перезагрузите скрипты, чтобы применить.",
		bp_upd_card_manual = "Автопроверка кода недоступна. Обнови pudge_pro.lua вручную с GitHub.",
		bp_upd_card_fallback = "Помощь с хуком, комбо и применением предметов.",
		bp_upd_btn_update = "Обновить",
		bp_upd_btn_later = "Позже",
		bp_upd_btn_skip = "Пропустить",
		bp_upd_btn_reload = "Перезагрузить",
		bp_upd_btn_ok = "Понятно",
		bp_upd_toast_ready = "[Pudge Pro] Обновлен до %s. Перезагружаю...",
		bp_upd_toast_ready_manual = "[Pudge Pro] Обновлен до %s. Нажмите Перезагрузить скрипты.",
		bp_upd_toast_avail = "[Pudge Pro] Доступна новая версия %s.",
		bp_upd_toast_manual = "[Pudge Pro] Доступна версия %s на GitHub. Обнови pudge_pro.lua вручную.",
		bp_upd_toast_latest = "[Pudge Pro] У вас уже последняя версия (%s).",
		bp_upd_toast_local = "[Pudge Pro] Запущена локальная сборка %s.",
		bp_upd_toast_dedup = "[Pudge Pro] Удалены лишние копии (%d шт.), оставлен %s.",
		bp_upd_toast_dedup_lock = "[Pudge Pro] Найдены лишние копии (%d шт.) в scripts/. Удалите их вручную.",
		bp_upd_toast_dup_diff = "[Pudge Pro] Два разных файла имеют версию %s. Оба сохранены для безопасности.",
		bp_hud_rubick = "Рядом Рубик!",
		bp_sec_fmt = "%s %.1f с",
		bp_tm_tp = "ТП",
		bp_tm_solar = "Портал",
		bp_tm_aegis = "Аегис",
		bp_tm_reincarn = "Воскрешение",
		bp_tm_eul = "Еул",
		bp_tm_wind = "Ветерок",
		bp_tm_tornado = "Торнадо",
		bp_tm_cyclone = "Циклон",
		bp_tm_astral = "Астрал",
		bp_tm_disrupt = "Изгнание",
		bp_tm_phase = "Фаза",
		bp_tm_nightmare = "Кошмар",
		bp_tm_song = "Сон",
		bp_tm_cc = "Контроль",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	HERO_NAME = "npc_dota_hero_pudge",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_pudge_png.vtex_c",
	HOOK_ICON = "panorama/images/spellicons/pudge_meat_hook_png.vtex_c",
	ROT_ICON = "panorama/images/spellicons/pudge_rot_png.vtex_c",
	HEAP_ICON = "panorama/images/spellicons/pudge_flesh_heap_png.vtex_c",
	DISM_ICON = "panorama/images/spellicons/pudge_dismember_png.vtex_c",
	RUBICK_ICON = "panorama/images/heroes/icons/npc_dota_hero_rubick_png.vtex_c",
	TAB_NAME = "Pudge Pro",
	SCRIPT_TITLE = "Pudge Pro",
	DB_KEY = "pudge_pro",
	FINGERPRINT_KEY = "bp_group_main",
	ORDER_ID = "bp_hook_order",
	VERSION = "v1.1.0",
	DUP_GUARD_MIN_VER = { 1, 0, 0 },
	CHANGELOG = {
		ru = {
			"Усилен контроль удержания и отмены: после ручного STOP или HOLD старое удержание не оживает при открытии меню, отпускание отменяет только собственный шаг, а после хука сохраняется конкретная пойманная цель без переключения по курсору; если ульте осталось менее секунды перезарядки, скрипт дождётся первого доступного тика.",
			"Улучшены Blink в Dismember и защита от щитов: учитывается пересечение дальностей с безопасной боковой точкой у препятствий, перед ультой повторно проверяются Linken's Sphere, Lotus Orb, Mirror Shield и Counterspell, а снаряд для снятия Линки отслеживается до фактического контакта.",
			"Уточнён расчёт хука сквозь движущихся умирающих крипов и синхронизация с союзными Atos и Gleipnir; улучшено управление гниением по раздельным порогам здоровья и в невидимости, а бодиблок после хука строго соблюдает режимы Только атака и Выкл.",
			"Поправлены расход Soul Ring и Bloodstone с проверкой реального дефицита маны и доступного источника урона, резерв маны на хук до физического края и жесты клика по меткам инвентаря с точным восстановлением ролей предметов.",
			"Усилена защита автообновления: единая проверка принадлежности скрипта, версии, формата и синтаксиса перед записью, сохранение рабочей копии при недоступной автопроверке кода или изменении файла на диске, защита от перезаписи более новой версии и отличающихся дубликатов.",
		},
		en = {
			"Hardened hold and cancel ownership: manual STOP or HOLD no longer revives after opening the menu, releasing a key cancels only our own follow-up, the hooked victim stays locked regardless of cursor movement, and Enemy Hook waits for a nearly ready Dismember on landing.",
			"Improved Blink into Dismember and shield guards: uses exact range intersection with safe side-landing around obstacles, re-checks Linken's Sphere, Lotus Orb, Mirror Shield and Counterspell before R, and tracks Linken's breaker projectiles until contact.",
			"Refined Hook timing through moving dying creeps and allied Atos or Gleipnir sync; improved Rot direction lead, separate channel vs combat HP thresholds and invisibility safety, and made post-Hook bodyblock respect Attack Only and Off movement modes.",
			"Fixed Soul Ring and Bloodstone resource checks by verifying actual mana deficit and available damage sources, extended Hook mana reserve to the physical catch edge, and tightened inventory badge click gestures and role restoration.",
			"Hardened the auto-updater: unified script identity, version, format and syntax checks before writing, safe preservation with manual update guidance when compile verification is unavailable or the local file changed, and protection against overwriting newer builds or differing duplicates.",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.1.0",
			ru = {
				"Усилен контроль удержания и отмены: после ручного STOP или HOLD старое удержание не оживает при открытии меню, отпускание отменяет только собственный шаг, а после хука сохраняется конкретная пойманная цель без переключения по курсору; если ульте осталось менее секунды перезарядки, скрипт дождётся первого доступного тика.",
				"Улучшены Blink в Dismember и защита от щитов: учитывается пересечение дальностей с безопасной боковой точкой у препятствий, перед ультой повторно проверяются Linken's Sphere, Lotus Orb, Mirror Shield и Counterspell, а снаряд для снятия Линки отслеживается до фактического контакта.",
				"Уточнён расчёт хука сквозь движущихся умирающих крипов и синхронизация с союзными Atos и Gleipnir; улучшено управление гниением по раздельным порогам здоровья и в невидимости, а бодиблок после хука строго соблюдает режимы Только атака и Выкл.",
				"Поправлены расход Soul Ring и Bloodstone с проверкой реального дефицита маны и доступного источника урона, резерв маны на хук до физического края и жесты клика по меткам инвентаря с точным восстановлением ролей предметов.",
				"Усилена защита автообновления: единая проверка принадлежности скрипта, версии, формата и синтаксиса перед записью, сохранение рабочей копии при недоступной автопроверке кода или изменении файла на диске, защита от перезаписи более новой версии и отличающихся дубликатов.",
			},
			en = {
				"Hardened hold and cancel ownership: manual STOP or HOLD no longer revives after opening the menu, releasing a key cancels only our own follow-up, the hooked victim stays locked regardless of cursor movement, and Enemy Hook waits for a nearly ready Dismember on landing.",
				"Improved Blink into Dismember and shield guards: uses exact range intersection with safe side-landing around obstacles, re-checks Linken's Sphere, Lotus Orb, Mirror Shield and Counterspell before R, and tracks Linken's breaker projectiles until contact.",
				"Refined Hook timing through moving dying creeps and allied Atos or Gleipnir sync; improved Rot direction lead, separate channel vs combat HP thresholds and invisibility safety, and made post-Hook bodyblock respect Attack Only and Off movement modes.",
				"Fixed Soul Ring and Bloodstone resource checks by verifying actual mana deficit and available damage sources, extended Hook mana reserve to the physical catch edge, and tightened inventory badge click gestures and role restoration.",
				"Hardened the auto-updater: unified script identity, version, format and syntax checks before writing, safe preservation with manual update guidance when compile verification is unavailable or the local file changed, and protection against overwriting newer builds or differing duplicates.",
			},
		},
		{
			ver = "v1.0.5",
			ru = {
				"Переработан движок бодиблока по трёхзонной геометрии: обход с фланга если быстрее цели, разгон и обгон с плеча сбоку и плотный змей по самой дальней из трёх точек перед носом без стопов и задержек.",
				"Добавлен переключатель Бодиблок после хука в разделе После хука: если ульта недоступна, при удержании Комбо или Хук врага скрипт сам бодиблочит притянутого врага с гниением; в шестерёнке бодиблока доступны стиль (Агрессивный, Оптимальный, Плавный) и безопасные тычки, а Phase Boots откладываются во время блока спереди.",
				"Убрана задержка включения гниения и Flesh Heap после попадания хуком: гниение включается сразу при входе притягиваемой цели в радиус, а анимация окончания хука больше не стопорит комбо.",
				"Убраны лишние микрошаги вокруг стоячей цели вплотную после хука.",
			},
			en = {
				"Reworked hero bodyblocking with 3-zone angle geometry: flanks behind only when faster, accelerates past the shoulder, and weaves across the enemy path using the farthest of 3 front points without STOP or HOLD orders.",
				"Added Bodyblock after Hook under After Hook: when Dismember is unavailable, holding Combo or Enemy Hook automatically bodyblocks the pulled enemy with Rot; Bodyblock gear offers style (Aggressive, Optimal, Smooth) and safe hits, and Phase Boots are deferred while blocking in front.",
				"Removed the post-Hook delay on Rot and Flesh Heap: Rot turns on immediately as the pulled target enters range, and Hook followthrough no longer stalls Combo.",
				"Removed unnecessary micro-steps around stationary targets in melee range after Hook.",
			},
		},
		{
			ver = "v1.0.4",
			ru = {
				"Исправлен расчёт первого столкновения хука с боковыми крипами, отмены разрешённых хуков через другого врага в режиме Хук врага и отмена хука по движущемуся телепорту.",
				"Устранена отмена чужого телепорта, циклона и действий Dodger старым контролем хука, добавлен пересчёт союзного контроля в замахе и перебор нескольких точек телепорта.",
				"Исправлены повторы и ложные срабатывания защиты от Рубика, защита ручного гниения при задержке ответа, выключение гниения при открытии меню/чата и повторная попытка выключения.",
				"Поправлены резерв маны на хук в комбо, выбор общей цели для предметов и хука, проверка восстанавливающейся Линки перед прыжком, условия Soul Ring, гранаты, сосуда, командных предметов и урона с учётом брони.",
				"Улучшено преследование цели: убрано торможение при сорванном замахе и ложном автоударе, шаг к цели у вышки в комбо не замирает, и не сдаёт назад при встречном беге врага.",
				"Переключены метки инвентаря на подтверждение отпусканием кнопки мыши, усилена безопасность автообновления (отложенная установка вне матча, проверка синтаксиса и защита копий) и поправлена документация.",
			},
			en = {
				"Fixed Hook first-contact collision against side creeps, false cancels of allowed clump-enemy hooks in Enemy Hook mode, and self-cancels on moving teleport targets.",
				"Prevented stale Hook cast guard from cancelling external teleports, Cyclones or Dodger actions, added windup re-checks for allied control, and added fallback across multiple TP targets.",
				"Fixed duplicate and false Anti-Rubick Rot flicks, delayed manual Rot ownership, Rot safety-off when opening menu/chat, and retries for dropped Rot OFF orders.",
				"Fixed independent Hook mana reservation, unified Enemy Hook item/Hook targeting, recovering Linken's check before Blink, Soul Ring/Blood Grenade/Essence Distiller/team item rules, and armor-adjusted lethal checks.",
				"Improved melee chase: cleared stalled windups and unrequested auto-attack locks, prevented tower freeze on foot approach to R, and prevented backward steps when enemies run toward Pudge.",
				"Switched inventory badges to key-up confirmation, hardened the auto-updater (deferred out-of-match auto install, syntax check, safe copy handling), and corrected feature docs.",
			},
		},
		{
			ver = "v1.0.3",
			ru = {
				"Добавлен переключатель Предметы при хуке врага (выключен по умолчанию, в разделе Предметы): при удержании клавиши Хук врага применяются выбранные боевые, нейтральные и командные предметы, включая Shiva и Blade Mail во время канала ульты.",
				"Применение предметов при хуке врага всегда сохраняет ману на Meat Hook и Dismember, учитывает метки ВКЛ/ВЫКЛ в инвентаре, защиту от Линки и отражений и не тратит Blink.",
				"Переработана защита от Рубика: мгновенное перекрытие гниением срабатывает сразу после реального вылета хука (даже во время полёта, притягивания, комбо или если Рубик в тумане войны/на КД/далеко), без преждевременного срабатывания до замаха, с корректным циклом выкл-вкл если гниение уже активно.",
				"Доработан экспериментальный бодиблок при преследовании: сужено смещение перед целью, чтобы не оставлять зазор для прохода, добавлен срез траектории по направлению взгляда врага и плавный заход с плеча без спама приказами (по умолчанию остаётся выключенным).",
			},
			en = {
				"Added an Items on Enemy Hook toggle (off by default, under Items): while holding Enemy Hook, uses enabled combat, neutral and team items, including Shiva and Blade Mail during Dismember channel.",
				"Enemy Hook item casting always reserves mana for Meat Hook and Dismember, respects inventory ON/OFF badges and Linken/reflect guards, and never casts Blink.",
				"Reworked Anti-Rubick: instant Rot flick triggers right on actual Hook launch (even mid-flight, mid-pull, during Combo, or when Rubick is in Fog of War/far away/on short CD), avoids premature pre-cast-point flicks, and properly cycles OFF-ON when Rot is already active.",
				"Refined experimental chase bodyblocking: tightened front weave so Pudge no longer leaves a pass-through gap, added live facing-angle cut-offs and tighter shoulder overtakes without order flooding (remains off by default).",
			},
		},
		{
			ver = "v1.0.2",
			ru = {
				"Переработано преследование в комбо: убрано залипание после замаха атаки, Пудж стабильно бежит на опережение и не тормозит на краю удара.",
				"Улучшена логика тычек на бегу: удар наносится только когда враг рядом и не успеет выйти из зоны гниения за время замаха.",
				"Исправлено гниение в бою: учитывается реальный радиус касания, убрано преждевременное выключение при погоне, ускорено повторное включение и исправлено выключение после отпускания комбо.",
				"Добавлен экспериментальный бодиблок при преследовании (выключен по умолчанию, включается в настройках комбо под пунктом Движение).",
			},
			en = {
				"Reworked Combo chase: removed backswing movement lockups so Pudge reliably leads fleeing enemies instead of stalling at attack range edge.",
				"Improved running melee attacks: Pudge only stops to hit when close enough that the target cannot escape Rot during windup.",
				"Fixed combat Rot toggle: uses real hit reach, stops turning off prematurely mid-chase, re-enables immediately upon re-entering range, and reliably turns off on combo release.",
				"Added experimental chase bodyblocking (off by default, toggleable in Combo Settings right under Movement).",
			},
		},
		{
			ver = "v1.0.1",
			ru = {
				"Исправлено преследование и Hit and Run в комбо: Пудж теперь липнет к цели впритык и не отходит назад в ближнем бою.",
				"Убрана мёртвая зона между тычками: после завершения замаха Пудж сразу шагает к цели с упреждением по направлению её бега.",
				"В комбо Пудж больше не застревает перед деревом на прямой к врагу и обходит препятствие через обычный поиск пути.",
			},
			en = {
				"Fixed melee chase and Hit and Run in Combo: Pudge now sticks tightly to the target and never steps backward in close range.",
				"Removed the dead zone between swings: right after attack windup finishes, Pudge immediately steps toward and leads moving enemies.",
				"In Combo mode, Pudge no longer stalls behind a blocking tree on the straight line and paths around it smoothly.",
			},
		},
		{
			ver = "v1.0.0",
			ru = {
				"Первый релиз Better Pudge v1.0.0: самостоятельный герой Pudge Pro с умным комбо, точным хуком и автообновлением.",
				"Точный Meat Hook: 4D-проверка коридора и обход крипов, перехват рывков, выход из зигзага, тайминги под Eul/Astral/TP/Aegis и отмена при уходе цели.",
				"Комбо (Smart / R First / Q First): Blink в Dismember с защитой от Линки, Лотуса, Mirror Shield и Counterspell, шаг навстречу при притягивании и ранний R.",
				"Отдельная клавиша хука союзников (без Shard), Rot в бою и во время R, авто-Flesh Heap и Анти-Рубик.",
				"Кликабельные переключатели предметов прямо в инвентаре (ВКЛ/ВЫКЛ), поддержка активных нейтральных артефактов, таймеры в мире и встроенное автообновление.",
			},
			en = {
				"First release of Better Pudge v1.0.0: standalone Pudge Pro hero with smart Combo, accurate Meat Hook, and built-in auto-updater.",
				"Accurate Meat Hook: 4D corridor and creep-edge sniping, dash intercept, zigzag exit prediction, Eul/Astral/TP/Aegis timings, and safe cast-point cancel.",
				"Combo (Smart / R First / Q First): Blink into Dismember with Linken's, Lotus, Mirror Shield and Counterspell guards, pull-step approach, and early R.",
				"Dedicated ally Hook hotkey (no Shard required), combat and channel Rot, auto Flesh Heap, and Anti-Rubick.",
				"Clickable ON/OFF inventory item badges, active neutral item support, world countdown timers, and multi-mirror auto-updates.",
			},
		},
	},
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/Paradox-IQ/better-pudge/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better-pudge@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better-pudge@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better-pudge@", bust = false },
	},
	UPD_VER_SOURCES = {
		{ name = "GitHub Raw", url = "https://raw.githubusercontent.com/Paradox-IQ/better-pudge/main/version.txt", kind = "text", bust = true, fresh = true },
		{ name = "jsDelivr API", url = "https://data.jsdelivr.com/v1/packages/gh/Paradox-IQ/better-pudge/resolved", kind = "jsdelivr", bust = true, fresh = true },
		{ name = "GitHub API", url = "https://api.github.com/repos/Paradox-IQ/better-pudge/releases/latest", kind = "gh_release", bust = false, fresh = true },
		{ name = "jsDelivr Fastly", url = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better-pudge@latest/version.txt", kind = "text", bust = false, fresh = false },
		{ name = "jsDelivr CDN", url = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better-pudge@latest/version.txt", kind = "text", bust = false, fresh = false },
		{ name = "jsDelivr GCore", url = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better-pudge@latest/version.txt", kind = "text", bust = false, fresh = false },
	},
	UPD_FILE = "pudge_pro.lua",
	UPD_MIN_BYTES = 12000,
	UPD_CHECK_SEC = 1800,
	HOOK_SPEED_DEF = 1600.0,
	HOOK_WIDTH_DEF = 100.0,
	HOOK_CAST_POINT_DEF = 0.30,
	HOOK_RANGE_DEF = 1300.0,
	HOOK_START_OFFSET = 16.0,
	HERO_HULL_DEF = 24.0,
	PUDGE_TURN_RATE_DEF = 0.7,
	EDGE_COARSE = { 22.0, 46.0, 70.0, 92.0, 108.0 },
	EDGE_REFINE_DELTAS = { 8.0, -8.0 },
	WALL_ANGLES_COS = { math.cos(0.61), math.cos(-0.61), math.cos(1.13), math.cos(-1.13) },
	WALL_ANGLES_SIN = { math.sin(0.61), math.sin(-0.61), math.sin(1.13), math.sin(-1.13) },
	NEAR_ANG_MAG = { 0.32, -0.32, 0.64, -0.64 },
	NEAR_ANG_COS = { math.cos(0.32), math.cos(-0.32), math.cos(0.64), math.cos(-0.64) },
	NEAR_ANG_SIN = { math.sin(0.32), math.sin(-0.32), math.sin(0.64), math.sin(-0.64) },
	FORBIDDEN_LINKEN_BREAKERS = {
		item_urn_of_shadows = true,
		item_spirit_vessel = true,
		item_essence_distiller = true,
		item_psychic_headband = true,
		item_crippling_crossbow = true,
		item_brick = true,
	},
	BLINK_ITEMS = {
		"item_overwhelming_blink",
		"item_arcane_blink",
		"item_swift_blink",
		"item_blink",
	},
	MS_DEFAULTS = {
		abilities = {
			{ "pudge_dismember", "panorama/images/spellicons/pudge_dismember_png.vtex_c", true },
			{ "pudge_rot", "panorama/images/spellicons/pudge_rot_png.vtex_c", true },
			{ "pudge_meat_hook", "panorama/images/spellicons/pudge_meat_hook_png.vtex_c", true },
			{ "pudge_flesh_heap", "panorama/images/spellicons/pudge_flesh_heap_png.vtex_c", true },
		},
		combo_items = {
			{ "item_blink", "panorama/images/items/blink_png.vtex_c", true },
			{ "item_black_king_bar", "panorama/images/items/black_king_bar_png.vtex_c", true },
			{ "item_blade_mail", "panorama/images/items/blade_mail_png.vtex_c", true },
			{ "item_shivas_guard", "panorama/images/items/shivas_guard_png.vtex_c", true },
			{ "item_rod_of_atos", "panorama/images/items/rod_of_atos_png.vtex_c", true },
			{ "item_gungir", "panorama/images/items/gungir_png.vtex_c", true },
			{ "item_orchid", "panorama/images/items/orchid_png.vtex_c", true },
			{ "item_bloodthorn", "panorama/images/items/bloodthorn_png.vtex_c", true },
			{ "item_sheepstick", "panorama/images/items/sheepstick_png.vtex_c", true },
			{ "item_abyssal_blade", "panorama/images/items/abyssal_blade_png.vtex_c", true },
			{ "item_diffusal_blade", "panorama/images/items/diffusal_blade_png.vtex_c", true },
			{ "item_disperser", "panorama/images/items/disperser_png.vtex_c", true },
			{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", true },
			{ "item_dagon_5", "panorama/images/items/dagon_5_png.vtex_c", true },
			{ "item_nullifier", "panorama/images/items/nullifier_png.vtex_c", true },
			{ "item_heavens_halberd", "panorama/images/items/heavens_halberd_png.vtex_c", true },
			{ "item_spirit_vessel", "panorama/images/items/spirit_vessel_png.vtex_c", true },
			{ "item_urn_of_shadows", "panorama/images/items/urn_of_shadows_png.vtex_c", true },
			{ "item_essence_distiller", "panorama/images/items/essence_distiller_png.vtex_c", false },
			{ "item_blood_grenade", "panorama/images/items/blood_grenade_png.vtex_c", false },
			{ "item_veil_of_discord", "panorama/images/items/veil_of_discord_png.vtex_c", true },
			{ "item_bloodstone", "panorama/images/items/bloodstone_png.vtex_c", true },
			{ "item_phase_boots", "panorama/images/items/phase_boots_png.vtex_c", true },
			{ "item_soul_ring", "panorama/images/items/soul_ring_png.vtex_c", true },
			{ "item_satanic", "panorama/images/items/satanic_png.vtex_c", true },
			{ "item_harpoon", "panorama/images/items/harpoon_png.vtex_c", true },
			{ "item_lotus_orb", "panorama/images/items/lotus_orb_png.vtex_c", true },
			{ "item_glimmer_cape", "panorama/images/items/glimmer_cape_png.vtex_c", true },
		},
		linken_items = {
			{ "item_diffusal_blade", "panorama/images/items/diffusal_blade_png.vtex_c", true },
			{ "item_disperser", "panorama/images/items/disperser_png.vtex_c", true },
			{ "item_rod_of_atos", "panorama/images/items/rod_of_atos_png.vtex_c", true },
			{ "item_orchid", "panorama/images/items/orchid_png.vtex_c", true },
			{ "item_bloodthorn", "panorama/images/items/bloodthorn_png.vtex_c", true },
			{ "item_force_staff", "panorama/images/items/force_staff_png.vtex_c", true },
			{ "item_hurricane_pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
			{ "item_cyclone", "panorama/images/items/cyclone_png.vtex_c", true },
			{ "item_nullifier", "panorama/images/items/nullifier_png.vtex_c", true },
			{ "item_heavens_halberd", "panorama/images/items/heavens_halberd_png.vtex_c", true },
			{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", false },
			{ "item_dagon_5", "panorama/images/items/dagon_5_png.vtex_c", false },
			{ "item_sheepstick", "panorama/images/items/sheepstick_png.vtex_c", false },
			{ "item_abyssal_blade", "panorama/images/items/abyssal_blade_png.vtex_c", false },
			{ "item_harpoon", "panorama/images/items/harpoon_png.vtex_c", false },
		},
		team_items = {
			{ "item_pipe", "panorama/images/items/pipe_png.vtex_c", true },
			{ "item_crimson_guard", "panorama/images/items/crimson_guard_png.vtex_c", true },
			{ "item_guardian_greaves", "panorama/images/items/guardian_greaves_png.vtex_c", true },
			{ "item_mekansm", "panorama/images/items/mekansm_png.vtex_c", true },
			{ "item_ancient_janggo", "panorama/images/items/ancient_janggo_png.vtex_c", true },
			{ "item_boots_of_bearing", "panorama/images/items/boots_of_bearing_png.vtex_c", true },
			{ "item_solar_crest", "panorama/images/items/solar_crest_png.vtex_c", true },
			{ "item_glimmer_cape", "panorama/images/items/glimmer_cape_png.vtex_c", true },
		},
		neutral_items = {
			{ "item_ash_legion_shield", "panorama/images/items/ash_legion_shield_png.vtex_c", true },
			{ "item_kobold_cup", "panorama/images/items/kobold_cup_png.vtex_c", true },
			{ "item_jidi_pollen_bag", "panorama/images/items/jidi_pollen_bag_png.vtex_c", true },
			{ "item_idol_of_screeauk", "panorama/images/items/idol_of_screeauk_png.vtex_c", true },
			{ "item_minotaur_horn", "panorama/images/items/minotaur_horn_png.vtex_c", true },
			{ "item_polliwog_charm", "panorama/images/items/polliwog_charm_png.vtex_c", true },
			{ "item_demonicon", "panorama/images/items/demonicon_png.vtex_c", true },
			{ "item_fallen_sky", "panorama/images/items/fallen_sky_png.vtex_c", false },
			{ "item_crippling_crossbow", "panorama/images/items/crippling_crossbow_png.vtex_c", true },
			{ "item_seeds_of_serenity", "panorama/images/items/seeds_of_serenity_png.vtex_c", true },
			{ "item_brick", "panorama/images/items/brick_png.vtex_c", true },
			{ "item_mana_draught", "panorama/images/items/mana_draught_png.vtex_c", true },
			{ "item_heavy_blade", "panorama/images/items/heavy_blade_png.vtex_c", true },
			{ "item_metamorphic_mandible", "panorama/images/items/metamorphic_mandible_png.vtex_c", false },
			{ "item_riftshadow_prism", "panorama/images/items/riftshadow_prism_png.vtex_c", false },
		},
	},
	TEAM_AOE_ITEMS = { "item_pipe", "item_crimson_guard", "item_guardian_greaves", "item_mekansm", "item_boots_of_bearing", "item_ancient_janggo" },
	TRACKED_MODS = {
		modifier_magnataur_skewer_movement = "DASH",
		modifier_spirit_breaker_charge_of_darkness = "DASH",
		modifier_item_force_staff_active = "DASH",
		modifier_forcestaff_active = "DASH",
		modifier_item_hurricane_pike_active = "DASH",
		modifier_item_hurricane_pike_active_alternate = "DASH",
		modifier_item_harpoon_pull = "DASH",
		modifier_primal_beast_onslaught_movement_adjustable = "DASH",
		modifier_pangolier_gyroshell = "DASH",
		modifier_pangolier_gyroshell_ricochet = "DASH",
		modifier_pangolier_swashbuckle = "DASH",
		modifier_pangolier_shield_crash_jump = "DASH",
		modifier_earth_spirit_rolling_boulder_caster = "DASH",
		modifier_earth_spirit_boulder_smash = "DASH",
		modifier_earth_spirit_geomagnetic_grip = "DASH",
		modifier_mirana_leap = "DASH",
		modifier_monkey_king_bounce_leap = "DASH",
		modifier_slark_pounce = "DASH",
		modifier_huskar_life_break_charge = "DASH",
		modifier_rattletrap_hookshot = "DASH",
		modifier_rattletrap_cog_push = "DASH",
		modifier_shredder_timber_chain = "DASH",
		modifier_phoenix_icarus_dive = "DASH",
		modifier_marci_companion_run_ally_move = "DASH",
		modifier_marci_rebound_jump = "DASH",
		modifier_marci_dispose_air = "DASH",
		modifier_kez_echo_slash_dash = "DASH",
		modifier_kez_grappling_claw_movement = "DASH",
		modifier_dawnbreaker_celestial_hammer_caster = "DASH",
		modifier_dawnbreaker_fire_wreath_caster = "DASH",
		modifier_techies_suicide_leap = "DASH",
		modifier_snapfire_firesnap_cookie_short_hop = "DASH",
		modifier_mars_spear_impale = "DASH",
		modifier_tiny_toss = "DASH",
		modifier_tusk_walrus_kick_air_time = "DASH",
		modifier_dark_seer_vacuum = "DASH",
		modifier_muerta_dead_shot_fear = "DASH",
		modifier_invoker_deafening_blast_knockback = "DASH",
		modifier_keeper_of_the_light_blinding_light_knockback = "DASH",
		modifier_drowranger_wave_of_silence_knockback = "DASH",
		modifier_batrider_flaming_lasso = "DASH",
		modifier_lich_sinister_gaze = "DASH",
		modifier_teleporting = "TP_DEP",
		modifier_kunkka_x_marks_the_spot = "X_MARK",
		modifier_disruptor_glimpse = "GLIMPSE",
		modifier_ember_spirit_sleight_of_fist_caster_invulnerability = "SOF",
		modifier_eul_cyclone = "INVULN",
		modifier_wind_waker = "INVULN",
		modifier_invoker_tornado = "INVULN",
		modifier_brewmaster_storm_cyclone = "INVULN",
		modifier_obsidian_destroyer_astral_imprisonment_prison = "INVULN",
		modifier_shadow_demon_disruption = "INVULN",
		modifier_puck_phase_shift = "INVULN",
		modifier_bane_nightmare_invulnerable = "INVULN",
		modifier_naga_siren_song_of_the_siren = "INVULN",
		modifier_pangolier_rollup = "INVULN",
		modifier_life_stealer_infest = "INVULN",
		modifier_phoenix_supernova_hiding = "INVULN",
		modifier_earth_spirit_petrify = "INVULN",
		modifier_brewmaster_primal_split = "INVULN",
		modifier_morphling_waveform = "INVULN_DASH",
		modifier_faceless_void_time_walk = "INVULN_DASH",
		modifier_sandking_burrowstrike = "INVULN_DASH",
		modifier_storm_spirit_ball_lightning = "INVULN_DASH",
		modifier_ember_spirit_fire_remnant_charge = "INVULN_DASH",
		modifier_void_spirit_dissimilate_phase = "INVULN",
		modifier_phantom_lancer_doppelwalk_phase = "INVULN",
		modifier_juggernaut_omnislash = "INVULN",
		modifier_juggernaut_swiftslash = "INVULN",
		modifier_tusk_snowball_movement = "INVULN",
		modifier_riki_tricks_of_the_trade_phase = "INVULN",
		modifier_manta_phase = "INVULN",
		modifier_naga_siren_mirror_image = "INVULN",
		modifier_chaos_knight_phantasm = "INVULN",
	},
	STASIS_MODS = {
		modifier_eul_cyclone = { label = "EUL" },
		modifier_wind_waker = { label = "WIND_WAKER", drift = true },
		modifier_invoker_tornado = { label = "TORNADO" },
		modifier_brewmaster_storm_cyclone = { label = "CYCLONE" },
		modifier_obsidian_destroyer_astral_imprisonment_prison = { label = "ASTRAL" },
		modifier_shadow_demon_disruption = { label = "DISRUPTION" },
		modifier_puck_phase_shift = { label = "PHASE_SHIFT", early_exit = true },
		modifier_bane_nightmare_invulnerable = { label = "NIGHTMARE" },
		modifier_naga_siren_song_of_the_siren = { label = "SONG" },
	},
	SNAP_MODS = {
		modifier_disruptor_glimpse = "GLIMPSE",
		modifier_ember_spirit_sleight_of_fist_caster_invulnerability = "SOF",
	},
	INSTANT_INVULN_MODS = {
		modifier_eul_cyclone = true,
		modifier_wind_waker = true,
		modifier_invoker_tornado = true,
		modifier_brewmaster_storm_cyclone = true,
		modifier_obsidian_destroyer_astral_imprisonment_prison = true,
		modifier_shadow_demon_disruption = true,
		modifier_puck_phase_shift = true,
		modifier_bane_nightmare_invulnerable = true,
		modifier_naga_siren_song_of_the_siren = true,
		modifier_pangolier_rollup = true,
		modifier_life_stealer_infest = true,
		modifier_phoenix_supernova_hiding = true,
		modifier_earth_spirit_petrify = true,
		modifier_brewmaster_primal_split = true,
		modifier_ember_spirit_sleight_of_fist_caster_invulnerability = true,
		modifier_morphling_waveform = true,
		modifier_faceless_void_time_walk = true,
		modifier_sandking_burrowstrike = true,
		modifier_storm_spirit_ball_lightning = true,
		modifier_ember_spirit_fire_remnant_charge = true,
		modifier_void_spirit_dissimilate_phase = true,
		modifier_phantom_lancer_doppelwalk_phase = true,
		modifier_juggernaut_omnislash = true,
		modifier_juggernaut_swiftslash = true,
		modifier_tusk_snowball_movement = true,
		modifier_riki_tricks_of_the_trade_phase = true,
		modifier_manta_phase = true,
		modifier_naga_siren_mirror_image = true,
		modifier_chaos_knight_phantasm = true,
	},
	FORCED_MODS = {
		modifier_magnataur_skewer_movement = { kind = "SKEWER", speed = 900.0, max_dist = 1100.0, free_path = true },
		modifier_spirit_breaker_charge_of_darkness = { kind = "SB_CHARGE", speed = 750.0, max_dist = 99999.0, free_path = true },
		modifier_item_force_staff_active = { kind = "FORCE_SELF", speed = 1200.0, max_dist = 600.0, free_path = true, def_dur = 0.50 },
		modifier_forcestaff_active = { kind = "FORCE_SELF", speed = 1200.0, max_dist = 600.0, free_path = true, def_dur = 0.50 },
		modifier_item_hurricane_pike_active = { kind = "FORCE_SELF", speed = 1200.0, max_dist = 600.0, free_path = true, def_dur = 0.50 },
		modifier_item_hurricane_pike_active_alternate = { kind = "PIKE_THRUST", speed = 2250.0, max_dist = 425.0, free_path = true, def_dur = 0.19 },
		modifier_item_harpoon_pull = { kind = "HARPOON", speed = 2000.0, max_dist = 1000.0, free_path = true, def_dur = 0.30, pull_pct = 0.35, min_dist = 100.0 },
		modifier_primal_beast_onslaught_movement_adjustable = { kind = "LINEAR_YAW", speed = 1200.0, max_dist = 2000.0, free_path = true },
		modifier_pangolier_gyroshell = { kind = "GYROSHELL", speed = 550.0, max_dist = 99999.0, free_path = true },
		modifier_pangolier_gyroshell_ricochet = { kind = "GYROSHELL", speed = 550.0, max_dist = 400.0, free_path = true },
		modifier_pangolier_swashbuckle = { kind = "SWASHBUCKLE", speed = 2000.0, max_dist = 800.0, free_path = true },
		modifier_pangolier_shield_crash_jump = { kind = "LINEAR_YAW", speed = 562.5, max_dist = 225.0, free_path = true, def_dur = 0.40 },
		modifier_earth_spirit_rolling_boulder_caster = { kind = "ROLLING_BOULDER", speed = 1000.0, max_dist = 1600.0, free_path = true },
		modifier_earth_spirit_boulder_smash = { kind = "KNOCKBACK", speed = 900.0, max_dist = 800.0, free_path = true },
		modifier_earth_spirit_geomagnetic_grip = { kind = "TO_CASTER", speed = 800.0, max_dist = 1400.0, free_path = true },
		modifier_mirana_leap = { kind = "LINEAR_YAW", speed = 1300.0, max_dist = 650.0, free_path = true, def_dur = 0.50 },
		modifier_monkey_king_bounce_leap = { kind = "LINEAR_VEL_OR_YAW", speed = 1050.0, max_dist = 1000.0, free_path = true, def_dur = 0.80 },
		modifier_slark_pounce = { kind = "SLARK_POUNCE", speed = 933.33, max_dist = 700.0, scepter_dist = 900.0, free_path = true, def_dur = 0.75 },
		modifier_huskar_life_break_charge = { kind = "LINEAR_VEL_OR_YAW", speed = 1200.0, max_dist = 650.0, free_path = true },
		modifier_rattletrap_hookshot = { kind = "PARTICLE_OR_VEL", speed = 4000.0, max_dist = 3000.0, free_path = true },
		modifier_rattletrap_cog_push = { kind = "KNOCKBACK", speed = 428.0, max_dist = 300.0, free_path = true, def_dur = 0.70 },
		modifier_shredder_timber_chain = { kind = "PARTICLE_OR_VEL", speed = 2200.0, max_dist = 1400.0, free_path = true },
		modifier_phoenix_icarus_dive = { kind = "ICARUS_DIVE", speed = 1100.0, max_dist = 1400.0, free_path = true },
		modifier_marci_companion_run_ally_move = { kind = "LINEAR_VEL_OR_YAW", speed = 1700.0, max_dist = 750.0, free_path = true },
		modifier_marci_rebound_jump = { kind = "LINEAR_VEL_OR_YAW", speed = 1700.0, max_dist = 750.0, free_path = true },
		modifier_marci_dispose_air = { kind = "KNOCKBACK", speed = 500.0, max_dist = 250.0, free_path = true, def_dur = 0.50 },
		modifier_kez_echo_slash_dash = { kind = "LINEAR_VEL_OR_YAW", speed = 1600.0, max_dist = 250.0, free_path = true },
		modifier_kez_grappling_claw_movement = { kind = "PARTICLE_OR_VEL", speed = 1800.0, max_dist = 1000.0, free_path = true },
		modifier_techies_suicide_leap = { kind = "LINEAR_VEL_OR_YAW", speed = 1333.0, max_dist = 1000.0, free_path = true, def_dur = 0.75 },
		modifier_snapfire_firesnap_cookie_short_hop = { kind = "LINEAR_VEL_OR_YAW", speed = 878.1, max_dist = 425.0, free_path = true, def_dur = 0.484 },
		modifier_mars_spear_impale = { kind = "MARS_SPEAR", speed = 1400.0, max_dist = 1200.0, free_path = true },
		modifier_tiny_toss = { kind = "KNOCKBACK", speed = 1000.0, max_dist = 1100.0, free_path = true, def_dur = 1.10 },
		modifier_tusk_walrus_kick_air_time = { kind = "KNOCKBACK", speed = 1200.0, max_dist = 1200.0, free_path = true, def_dur = 1.00 },
		modifier_batrider_flaming_lasso = { kind = "LASSO_TOW", speed = 400.0, max_dist = 3000.0, free_path = false },
		modifier_lich_sinister_gaze = { kind = "TO_CASTER", speed = 160.0, max_dist = 500.0, free_path = false },
	},
	SELF_SLIDE_MODS = {
		modifier_item_force_staff_active = true,
		modifier_forcestaff_active = true,
		modifier_item_hurricane_pike_active = true,
		modifier_item_hurricane_pike_active_alternate = true,
		modifier_item_harpoon_pull = true,
	},
	ALLY_PRIORITY_CC_MODS = {
		modifier_faceless_void_chronosphere_freeze = true,
		modifier_enigma_black_hole_pull = true,
		modifier_legion_commander_duel = true,
		modifier_batrider_flaming_lasso = true,
		modifier_bane_fiends_grip = true,
		modifier_pudge_dismember = true,
		modifier_necrolyte_reapers_scythe = true,
		modifier_beastmaster_primal_roar = true,
		modifier_winter_wyvern_winters_curse = true,
		modifier_axe_berserkers_call = true,
		modifier_magnataur_reverse_polarity = true,
	},
	PROTECT_TEAM_CC_MODS = {
		modifier_faceless_void_chronosphere_freeze = true,
		modifier_enigma_black_hole_pull = true,
		modifier_legion_commander_duel = true,
		modifier_batrider_flaming_lasso = true,
		modifier_magnataur_reverse_polarity = true,
	},
	COMPAT_INSTANT_CASTS = {
		pudge_flesh_heap = true,
		item_phase_boots = true,
		item_shivas_guard = true,
		item_blade_mail = true,
		item_black_king_bar = true,
		item_soul_ring = true,
		item_pipe = true,
		item_crimson_guard = true,
		item_mekansm = true,
		item_guardian_greaves = true,
		item_ancient_janggo = true,
		item_boots_of_bearing = true,
		item_bloodstone = true,
		item_satanic = true,
		item_veil_of_discord = true,
	},
	FREE_PATH_MODS = {
		modifier_batrider_firefly = true,
		modifier_winter_wyvern_arctic_burn_flight = true,
		modifier_night_stalker_darkness = true,
		modifier_spectre_spectral_dagger_in_path = true,
		modifier_broodmother_spin_web = true,
		modifier_spider_legs_active = true,
		modifier_item_force_boots_active = true,
	},
	CC_LOCK_STATES = {
		[Enum.ModifierState.MODIFIER_STATE_STUNNED] = true,
		[Enum.ModifierState.MODIFIER_STATE_ROOTED] = true,
		[Enum.ModifierState.MODIFIER_STATE_FROZEN] = true,
		[Enum.ModifierState.MODIFIER_STATE_HEXED] = true,
	},
	DIRTY_MODS = {},
}

do
	for k in pairs(K.TRACKED_MODS) do K.DIRTY_MODS[k] = true end
	for k in pairs(K.ALLY_PRIORITY_CC_MODS) do K.DIRTY_MODS[k] = true end
	for k in pairs(K.FREE_PATH_MODS) do K.DIRTY_MODS[k] = true end
	local extra_dirty = {
		"modifier_pudge_meat_hook",
		"modifier_pudge_dismember",
		"modifier_item_lotus_orb_active",
		"modifier_antimage_counterspell",
		"modifier_item_sphere_target",
		"modifier_item_aeon_disk_buff",
		"modifier_item_blade_mail_reflect",
		"modifier_black_king_bar_immune",
	}
	for i = 1, #extra_dirty do
		K.DIRTY_MODS[extra_dirty[i]] = true
	end
end

local H = {}

function H.upd_escape_pat(s)
	return (tostring(s or ""):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function H.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a then
		return nil
	end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.upd_extract_ver(body, kind)
	if type(body) ~= "string" or #body == 0 then
		return nil
	end
	if body:sub(1, 3) == "\239\187\191" then
		body = body:sub(4)
	end
	if body:find("^%s*<") then
		return nil
	end
	if kind == "jsdelivr" then
		local v = body:match('"version"%s*:%s*"([^"]+)"')
		return v and H.upd_parse_ver(v) or nil
	elseif kind == "gh_release" then
		local assets_pos = body:find('"assets"%s*:')
		local head = assets_pos and body:sub(1, assets_pos - 1) or body
		if head:find('"draft"%s*:%s*true') or head:find('"prerelease"%s*:%s*true') then
			return nil
		end
		local v = head:match('"tag_name"%s*:%s*"([^"]+)"')
		return v and H.upd_parse_ver(v) or nil
	end
	if body:find("<", 1, true) then
		return nil
	end
	return H.upd_parse_ver(body)
end

function H.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function H.upd_path_safe(path)
	if type(path) ~= "string" or path == "" then
		return false
	end
	if path:find("..", 1, true) then
		return false
	end
	for i = 1, #path do
		local b = path:byte(i)
		if b < 32 or b > 126 then
			return false
		end
	end
	return true
end

function H.upd_norm_path(path)
	if type(path) ~= "string" or path == "" then
		return ""
	end
	local s = path:gsub("\\", "/"):gsub("/+", "/"):lower()
	while s:sub(1, 2) == "./" do
		s = s:sub(3)
	end
	return s
end

function H.upd_same_path(a, b)
	local na = H.upd_norm_path(a)
	local nb = H.upd_norm_path(b)
	if na == "" or nb == "" then
		return false
	end
	if na == nb then
		return true
	end
	if na:sub(1, 8) == "scripts/" and #nb > #na and nb:sub(-(#na + 1)) == "/" .. na then
		return true
	end
	if nb:sub(1, 8) == "scripts/" and #na > #nb and na:sub(-(#nb + 1)) == "/" .. nb then
		return true
	end
	return false
end

function H.upd_is_not_found_err(err)
	if err == nil then
		return true
	end
	local low = tostring(err):lower()
	if low:find("no such file", 1, true) or low:find("cannot find", 1, true)
		or low:find("not found", 1, true) or low:find("enoent", 1, true) then
		return true
	end
	return false
end

function H.upd_read_file(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return nil, "unsafe"
	end
	local f, open_err = io.open(path, "rb")
	if not f then
		return nil, open_err
	end
	local data, read_err = f:read("*a")
	f:close()
	if type(data) ~= "string" then
		return nil, read_err or "read_error"
	end
	return data, nil
end

function H.upd_has_compiler()
	return type(load) == "function" or (_G ~= nil and type(_G["loadstring"]) == "function")
end

function H.upd_compile_check(body, chunk_name)
	if type(load) == "function" then
		local ch = load(body, chunk_name, "t")
		return ch ~= nil, true
	end
	local ls = _G and _G["loadstring"]
	if type(ls) == "function" then
		local ch = ls(body, chunk_name)
		return ch ~= nil, true
	end
	return false, false
end

function H.upd_validate_body(raw_body, target_ver, require_compiler)
	if type(raw_body) ~= "string" then
		return false, nil, "type"
	end
	local body = raw_body
	if body:sub(1, 3) == "\239\187\191" then
		body = body:sub(4)
	end
	if #body < K.UPD_MIN_BYTES or #body > 4194304 then
		return false, nil, "size"
	end
	if body:find("^%s*<") or body:find("\0", 1, true) or body:sub(1, 4) == "\27Lua" then
		return false, nil, "format"
	end
	local tail_txt = body:sub(math.max(1, #body - 127))
	if not tail_txt:find("return%s+script%s*$") then
		return false, nil, "tail"
	end
	local head_txt = body:sub(1, math.min(#body, 393216))
	if not head_txt:find('HERO_NAME%s*=%s*"' .. H.upd_escape_pat(K.HERO_NAME) .. '"') then
		return false, nil, "hero"
	end
	if not head_txt:find('DB_KEY%s*=%s*"' .. H.upd_escape_pat(K.DB_KEY) .. '"') then
		return false, nil, "db"
	end
	if not head_txt:find('FINGERPRINT_KEY%s*=%s*"' .. H.upd_escape_pat(K.FINGERPRINT_KEY) .. '"') then
		return false, nil, "fp"
	end
	local ver = head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	local ver_t = H.upd_parse_ver(ver)
	if not ver_t then
		return false, nil, "ver"
	end
	if target_ver ~= nil then
		local tv_t = H.upd_parse_ver(target_ver)
		if not tv_t or H.upd_ver_cmp(ver_t, tv_t) ~= 0 then
			return false, nil, "ver_mismatch"
		end
	end
	local comp_ok, has_comp = H.upd_compile_check(body, K.DB_KEY .. "_chk")
	if has_comp and not comp_ok then
		return false, nil, "syntax"
	end
	if require_compiler and not has_comp then
		return false, nil, "no_compiler"
	end
	return true, { body = body, ver = ver, ver_t = ver_t, compiled = (has_comp and comp_ok) }, nil
end

function H.upd_write_file(path, content, expected_orig)
	if not H.upd_path_safe(path) or type(content) ~= "string" or not io or type(io.open) ~= "function" then
		return false
	end
	local orig, orig_err = H.upd_read_file(path)
	if expected_orig ~= nil then
		if orig == nil or orig ~= expected_orig then
			return false
		end
	elseif orig == nil and orig_err ~= nil and not H.upd_is_not_found_err(orig_err) then
		return false
	end
	local had_orig = (orig ~= nil and #orig > 0)
	local bak = path .. ".backup"
	local tmp = path .. ".tmp"
	local bak_ok = false
	if had_orig then
		local fb = io.open(bak, "wb")
		if not fb then
			return false
		end
		local ok_bw = fb:write(orig)
		local ok_bf = fb:flush()
		local ok_bc = fb:close()
		if ok_bw and ok_bf == true and ok_bc == true and H.upd_read_file(bak) == orig then
			bak_ok = true
		end
		if not bak_ok then
			return false
		end
	end
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local ft = io.open(tmp, "wb")
	if not ft then
		return false
	end
	local ok_tw = ft:write(content)
	local ok_tf = ft:flush()
	local ok_tc = ft:close()
	local verify = H.upd_read_file(tmp)
	if not (ok_tw and ok_tf == true and ok_tc == true and verify == content) then
		if has_rm then
			os.remove(tmp)
		end
		return false
	end
	if has_rn then
		local ok_ren = os.rename(tmp, path)
		if ok_ren == true and H.upd_read_file(path) == content then
			return true
		end
		if has_rm and bak_ok then
			os.remove(path)
			ok_ren = os.rename(tmp, path)
			if ok_ren == true and H.upd_read_file(path) == content then
				return true
			end
		end
	end
	if has_rm then
		os.remove(tmp)
	end
	if had_orig and bak_ok and H.upd_read_file(path) ~= orig then
		if has_rn then
			os.rename(bak, path)
		end
		if H.upd_read_file(path) ~= orig then
			local fr = io.open(path, "wb")
			if fr then
				fr:write(orig)
				fr:flush()
				fr:close()
			end
		end
	end
	return false
end

function H.upd_validate_script(body, target_ver)
	local ok = H.upd_validate_body(body, target_ver, true)
	return ok == true
end

function H.upd_kv_get(key, def)
	if type(db) == "userdata" or type(db) == "table" then
		local v = db[K.DB_KEY .. "_" .. key]
		if v ~= nil and v ~= "" then return v end
	end
	return def
end

function H.upd_kv_set(key, val)
	if type(db) ~= "userdata" and type(db) ~= "table" then return end
	if val == "" then val = nil end
	db[K.DB_KEY .. "_" .. key] = val
end

do
	local function import_legacy(store, legacy)
		if type(store) ~= "userdata" and type(store) ~= "table" then return end
		local schema_key = K.DB_KEY .. "_storage_schema"
		if store[schema_key] ~= nil then return end
		if type(legacy) ~= "table" and type(legacy) ~= "userdata" then return end
		local read_legacy = legacy.ReadString
		if type(read_legacy) ~= "function" then return end
		for _, key in ipairs({ "upd_skip_ver", "upd_post_ver", "dup_cleaned", "dup_reload_at" }) do
			local full = K.DB_KEY .. "_" .. key
			if store[full] == nil then
				local v = read_legacy(K.DB_KEY, key, "")
				if type(v) == "string" and v ~= "" then store[full] = v end
			end
		end
		store[schema_key] = 1
	end
	import_legacy(db, Config)
end

function H.upd_can_open(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return false
	end
	local f = io.open(path, "rb")
	if not f then
		return false
	end
	f:close()
	return true
end

function H.upd_scripts_dir()
	if H.upd_can_open("scripts/" .. K.UPD_FILE) or H.upd_can_open("debug.log") or H.upd_can_open("gui.json") then
		return "scripts", "."
	end
	local dir = ""
	if Engine and type(Engine.GetCheatDirectory) == "function" then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if H.upd_path_safe(dir) then
		return dir .. "/scripts", dir
	end
	return nil, nil
end

function H.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	local canon_low = K.UPD_FILE:lower()
	if low == "" or low == canon_low then
		return false
	end
	local stem = canon_low:gsub("%.lua$", "")
	local esc = H.upd_escape_pat(stem)
	if low:match("^" .. esc .. "%s*%(%d+%)") then
		return true
	end
	if low:match("^" .. esc .. "[_%-]%d+%.lua$") then
		return true
	end
	if low:match("^" .. esc .. "%s*%-") then
		return true
	end
	return false
end

function H.upd_read_log_scripts(cheat_dir)
	local out = {}
	if not cheat_dir or not io or type(io.open) ~= "function" then
		return out
	end
	local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
	if not H.upd_path_safe(log_path) then
		return out
	end
	local f = io.open(log_path, "rb")
	if not f then
		return out
	end
	local txt = nil
	if type(f.seek) == "function" then
		local sz = f:seek("end")
		if type(sz) == "number" then
			f:seek("set", math.max(0, sz - 65536))
			txt = f:read(65536)
		end
	end
	if not txt then
		txt = f:read("*a")
	end
	f:close()
	if type(txt) ~= "string" or #txt == 0 then
		return out
	end
	local last_pos = nil
	local from = 1
	while true do
		local p = txt:find("loaded userscripts:", from, true)
		if not p then
			break
		end
		last_pos = p + 19
		from = last_pos
	end
	if not last_pos then
		return out
	end
	local chunk = txt:sub(last_pos):gsub("\r\n","\n")
	local started = false
	for raw in chunk:gmatch("([^\r\n]*)[\r\n]?") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if line == "" then
			if started then
				break
			end
		else
			local valid = line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true)) and H.upd_path_safe(line)
			if not valid then
				if started then
					break
				end
			else
				started = true
				out[#out + 1] = line
			end
		end
	end
	return out
end

function H.upd_inspect_file(path, fname)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return nil
	end
	local full_txt = H.upd_read_file(path)
	if type(full_txt) ~= "string" then
		return nil
	end
	local ok, info = H.upd_validate_body(full_txt, nil, false)
	if not ok or not info then
		return nil
	end
	return {
		name = fname,
		path = path,
		size = #full_txt,
		ver = info.ver,
		ver_t = info.ver_t,
		compiled = info.compiled,
		is_canon = (fname:lower() == K.UPD_FILE:lower()),
	}
end

function H.upd_scan_files(include_log)
	local sdir, cdir = H.upd_scripts_dir()
	if not sdir then
		return {}
	end
	local cands = {}
	local seen = {}
	local function add_cand(nm)
		if type(nm) ~= "string" or nm == "" then
			return
		end
		local low = nm:lower()
		if not seen[low] then
			seen[low] = true
			cands[#cands + 1] = nm
		end
	end
	if include_log and cdir then
		local logged = H.upd_read_log_scripts(cdir)
		for i = 1, #logged do
			local name=logged[i]
			if name:lower()==K.UPD_FILE:lower() or H.upd_is_browser_dup_name(name) then add_cand(name) end
		end
	end
	local stem = K.UPD_FILE:gsub("%.lua$", "")
	add_cand(K.UPD_FILE)
	for i = 1, 25 do
		add_cand(stem .. " (" .. tostring(i) .. ").lua")
	end
	for i = 1, 15 do
		add_cand(stem .. "(" .. tostring(i) .. ").lua")
		add_cand(stem .. "_" .. tostring(i) .. ".lua")
		add_cand(stem .. "-" .. tostring(i) .. ".lua")
	end
	add_cand(stem .. " (1) (1).lua")
	add_cand(stem .. " (2) (1).lua")
	add_cand(stem .. " - Copy.lua")
	local found = {}
	for i = 1, #cands do
		local nm = cands[i]
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then
			found[#found + 1] = rec
		end
	end
	return found
end

function H.upd_consolidate_files()
	local sdir = H.upd_scripts_dir()
	if not sdir then
		return 0, 0, false, false
	end
	local files = H.upd_scan_files(true)
	if #K.UPD_MIRRORS == 0 then
		for _, f in ipairs(files) do
			if f.ver ~= K.VERSION then return 0, 0, false, true end
		end
	end
	if #files <= 1 then
		return 0, 0, false, false
	end
	local best = nil
	local canon = nil
	local had_prefix_old = false
	for i = 1, #files do
		local f = files[i]
		if f.is_canon then
			canon = f
		end
		if H.upd_ver_cmp(f.ver_t, K.DUP_GUARD_MIN_VER) < 0 then
			had_prefix_old = true
		end
		if not best then
			best = f
		else
			local cmp = H.upd_ver_cmp(f.ver_t, best.ver_t)
			if cmp > 0 or (cmp == 0 and f.is_canon and not best.is_canon) then
				best = f
			end
		end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if not best or (my_ver_t and H.upd_ver_cmp(best.ver_t, my_ver_t) < 0) then
		return 0, #files, false, false
	end
	local canon_path = sdir .. "/" .. K.UPD_FILE
	local canon_bytes = nil
	local canon_ok = false
	if canon and H.upd_ver_cmp(canon.ver_t, best.ver_t) == 0 then
		local cb = H.upd_read_file(canon.path)
		if cb then
			local ok_c = H.upd_validate_body(cb, canon.ver, false)
			if ok_c then
				canon_ok = true
				canon_bytes = cb
				canon_path = canon.path
			end
		end
	end
	if not canon_ok then
		local src_bytes = H.upd_read_file(best.path)
		if src_bytes and H.upd_validate_script(src_bytes, best.ver) then
			if src_bytes:sub(1, 3) == "\239\187\191" then
				src_bytes = src_bytes:sub(4)
			end
			local cur_canon, cur_err = H.upd_read_file(canon_path)
			if cur_canon ~= nil or cur_err == nil or H.upd_is_not_found_err(cur_err) then
				if H.upd_write_file(canon_path, src_bytes, cur_canon) and H.upd_read_file(canon_path) == src_bytes then
					canon_ok = true
					canon_bytes = src_bytes
				end
			end
		end
	end
	if not canon_ok or not canon_bytes then
		return 0, #files - 1, false, false
	end
	local removed = 0
	local locked = 0
	local kept_diff = false
	for i = 1, #files do
		local f = files[i]
		if (not H.upd_same_path(f.path, canon_path)) and (not f.is_canon) then
			local vcmp = H.upd_ver_cmp(f.ver_t, best.ver_t)
			local fbytes = H.upd_read_file(f.path)
			local safe_to_remove = false
			if vcmp == 0 and fbytes ~= nil and fbytes == canon_bytes then
				safe_to_remove = true
			end
			if not safe_to_remove then
				kept_diff = true
				if Log and type(Log.Write) == "function" then
					Log.Write("[" .. K.SCRIPT_TITLE .. "] Preserved differing file at same version: " .. f.name .. " (" .. f.ver .. ")")
				end
			else
				if H.upd_path_safe(f.path) and os and type(os.remove) == "function" then
					os.remove(f.path)
				end
				local after_rm, rm_err = H.upd_read_file(f.path)
				if after_rm == nil and (rm_err == nil or H.upd_is_not_found_err(rm_err)) then
					removed = removed + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[" .. K.SCRIPT_TITLE .. "] Removed duplicate script: " .. f.name .. " (" .. f.ver .. ")")
					end
				else
					locked = locked + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[" .. K.SCRIPT_TITLE .. "] Failed to remove duplicate script: " .. f.name)
					end
				end
			end
		end
	end
	local need_reload = had_prefix_old or (my_ver_t ~= nil and H.upd_ver_cmp(best.ver_t, my_ver_t) > 0)
	return removed, locked, need_reload, kept_diff
end

do
	local inst_key = "__" .. K.DB_KEY .. "_inst"
	local scan_key = "__" .. K.DB_KEY .. "_scan"
	local cb_mgr = _G and _G["CallbacksManager"]
	local load_gen = (type(cb_mgr) == "table" and tonumber(cb_mgr.load_count)) or 0
	local now_clk = (os and type(os.clock) == "function") and os.clock() or 0
	local prev = _G and _G[inst_key] or nil
	local same_pass = type(prev) == "table" and prev.loaded == false and prev.gen == load_gen and math.abs(now_clk - (prev.at or 0)) < 15.0
	if same_pass then
		prev.blocked = (prev.blocked or 0) + 1
		if Log and type(Log.Write) == "function" then
			Log.Write("[" .. K.SCRIPT_TITLE .. "] Skipped duplicate instance (" .. K.VERSION .. "), primary " .. tostring(prev.ver or "") .. " is already active")
		end
		return {}
	end
	local scan = _G and _G[scan_key] or nil
	local disk_files = nil
	if type(scan) == "table" and scan.gen == load_gen and math.abs(now_clk - (scan.at or 0)) < 15.0 and type(scan.files) == "table" then
		disk_files = scan.files
	else
		disk_files = H.upd_scan_files(true)
		if _G then
			_G[scan_key] = { gen = load_gen, at = now_clk, files = disk_files }
		end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if #K.UPD_MIRRORS > 0 and my_ver_t and #disk_files >= 2 then
		for i = 1, #disk_files do
			local f = disk_files[i]
			if f.compiled == true and H.upd_ver_cmp(f.ver_t, my_ver_t) > 0 then
				if Log and type(Log.Write) == "function" then
					Log.Write("[" .. K.SCRIPT_TITLE .. "] Yielding " .. K.VERSION .. " to newer file " .. f.name .. " (" .. f.ver .. ")")
				end
				return {}
			end
		end
	end
	local prev_menu = Menu and type(Menu.Find) == "function" and (Menu.Find("Heroes", "Hero List", K.TAB_NAME, "Main Settings", K.FINGERPRINT_KEY, "bp_enable") or Menu.Find("Heroes", "Hero List", K.TAB_NAME, L("bp_page_main"), K.FINGERPRINT_KEY, "bp_enable")) ~= nil
	if prev_menu and #disk_files >= 2 then
		local shim_inst = { gen = load_gen, loaded = false, ver = K.VERSION, at = now_clk, cleanup_only = true }
		if _G then
			_G[inst_key] = shim_inst
		end
		local shim_done = false
		local shim_reload_at = nil
		return {
			OnScriptsLoaded = function()
				shim_inst.loaded = true
				if shim_done then
					return
				end
				shim_done = true
				if _G then
					_G[scan_key] = nil
				end
				local removed, locked, _, kept_diff = H.upd_consolidate_files()
				if kept_diff and Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("bp_upd_toast_dup_diff"), K.VERSION), 7.0)
				end
				if removed > 0 then
					H.upd_kv_set("dup_cleaned", tostring(removed))
					local now_ts = (os and type(os.time) == "function") and os.time() or 0
					local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
					if now_ts == 0 or (now_ts - last_ts) >= 60 then
						shim_reload_at = ((os and type(os.clock) == "function") and os.clock() or 0) + 1.0
					elseif Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("bp_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
					end
				elseif locked > 0 and Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("bp_upd_toast_dedup_lock"), locked), 9.0)
				end
			end,
			OnUpdateEx = function()
				if not shim_reload_at then
					return
				end
				local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
				if in_game or (H.upd_any_other_downloading and H.upd_any_other_downloading()) then
					return
				end
				local clk = (os and type(os.clock) == "function") and os.clock() or 0
				if clk >= shim_reload_at then
					shim_reload_at = nil
					local now_ts = (os and type(os.time) == "function") and os.time() or 0
					if now_ts > 0 then
						H.upd_kv_set("dup_reload_at", now_ts)
					end
					if Engine and type(Engine.ReloadScriptSystem) == "function" then
						Engine.ReloadScriptSystem()
					end
				end
			end,
		}
	end
	if _G then
		_G[inst_key] = { gen = load_gen, loaded = false, ver = K.VERSION, at = now_clk, cleanup_only = false }
	end
end

local ui = {}
local cfg = {}

do
	local hero_tab = UI.Create("Heroes", "Hero List", K.TAB_NAME)
	local names = {
		old = { "bp_page_main", "bp_page_hook", "bp_page_items", "bp_page_display" },
		en = { "Combo", "Hook", "Items", "Display" },
		ru = { "Комбо", "Хук", "Предметы", "Экран" },
	}
	local current = localization.GetLanguage()
	local live_pages={}
	for i,name in ipairs({"Main Settings", "Combo Settings", "Panel Settings"}) do
		live_pages[i]=hero_tab:Create(name)
		live_pages[i]:Visible(true)
	end
	local archive = hero_tab:Create("bp_page_main")
	archive:Visible(false)
	local schema = archive:Create("bp_profile_layout", Enum.GroupSide.Left)
	local imported = schema:Switch("bp_tabs_migrated", false)
	local russian = schema:Switch("bp_tabs_ru", false)
	local native = schema:Switch("bp_native_layout", false)
	local previous = imported:Get() and (russian:Get() and "ru" or "en") or "old"
	local initialized = schema:Switch("bp_quick_initialized_v1", false)
	local backup = schema.Input and schema:Input("bp_quick_backup_v1","")
	local quick = {
		min_conf=45, lead_ms=90, step_cap=180,
		approach_limit=1600, target_lock_ms=90, min_move=12,
		arcane_mana=true, fast_q=true, approach=true, approach_q=true, approach_combo=true,
		prefer_blink=true, blink_combo=true, edge_blink=true, pull_step=true,
		phase_pull=true, edge_r=true, early_break=true, after_aim=true,
		edge_snipe=true, turn_reaim=true, stop_cancel=true,
		entry_mode=0, walk_mode=0
	}

	local initial=quick
	if previous~="old" and not initialized:Get() and backup then
		initial=setmetatable({
			min_conf=65,lead_ms=0,step_cap=120,approach_limit=800,
			target_lock_ms=180,min_move=25,arcane_mana=false
		},{__index=quick})
	end

	local function build_menu(ui, page_names, visible)
		hero_tab:Image(K.HERO_ICON)

		local p_main = visible and live_pages[1] or page_names == names.old and archive or hero_tab:Create(page_names[1])
		local p_hook = visible and live_pages[2] or hero_tab:Create(page_names[2])
		local p_items = visible and p_main or hero_tab:Create(page_names[3])
		local p_disp = visible and live_pages[3] or hero_tab:Create(page_names[4])
		if not visible then
			for _,page in ipairs({p_main,p_hook,p_items,p_disp}) do page:Visible(false) end
		end

		local left,right = Enum.GroupSide.Left,Enum.GroupSide.Right
		local g_main = p_main:Create("bp_group_main", left)
		local g_items = p_items:Create("bp_group_items", visible and right or left)
		local g_extras = p_items:Create("bp_group_extras", visible and left or right)
		local g_safety = visible and p_main:Create("bp_group_safety", right)
		local g_bal = p_hook:Create("bp_group_ballistics", left)
		local g_combo = (visible and p_hook or p_main):Create("bp_group_combo", right)
		local g_targets = visible and p_hook:Create("bp_group_target", left) or g_combo
		local g_timed = p_hook:Create("bp_group_timed", right)
		local g_vis = p_disp:Create("bp_group_visuals", left)
		local g_marks = visible and p_disp:Create("bp_group_marks", right)
		if visible then
			local review = p_disp:Create("bp_group_review", left)
			local timing = p_disp:Create("bp_group_timing", right)
			ui.review_group,ui.timing_group = review,timing
			ui.qlog_aim = review:Label("bp_qlog_aim","\u{f05b}")
			ui.qlog_aim:ToolTip("bp_qlog_tip")
			ui.qlog_pause = review:Label("bp_qlog_pause","\u{f017}")
			ui.qlog_pause:ToolTip("bp_qlog_tip")
			ui.qlog_cancel = review:Label("bp_qlog_cancel","\u{f04d}")
			ui.qlog_cancel:ToolTip("bp_qlog_tip")
			ui.replay_entry = review:Label("bp_replay_entry","\u{f05b}")
			ui.replay_entry:ToolTip("bp_replay_entry_tip")
			ui.replay_retry = review:Label("bp_replay_retry","\u{f01e}")
			ui.replay_retry:ToolTip("bp_replay_retry_tip")
			ui.replay_step = review:Label("bp_replay_step","\u{f554}")
			ui.replay_step:ToolTip("bp_replay_step_tip")
			ui.replay_forward = review:Label("bp_replay_forward","\u{f017}")
			ui.replay_forward:ToolTip("bp_replay_forward_tip")
			ui.replay_phase = review:Label("bp_replay_phase","\u{f017}")
			ui.replay_phase:ToolTip("bp_replay_cast_tip")
			ui.replay_channel = review:Label("bp_replay_channel","\u{f0e7}")
			ui.replay_channel:ToolTip("bp_replay_cast_tip")
			ui.replay_gap = review:Label("bp_replay_gap","\u{f0c1}")
			ui.replay_gap:ToolTip("bp_replay_gap_tip")
			ui.guard = timing:Label("bp_guard","\u{f3ed}")
			ui.guard:ToolTip("bp_guard_tip")
			ui.guard_edge = timing:Label("bp_guard_edge","\u{f017}")
			ui.guard_edge:ToolTip("bp_guard_edge_tip")
			ui.replay_command = timing:Label("bp_replay_command","\u{f11c}")
			ui.replay_command:ToolTip("bp_replay_other_tip")
			ui.replay_other = timing:Label("bp_replay_other","\u{f074}")
			ui.replay_other:ToolTip("bp_replay_other_tip")
			ui.guard_range = timing:Label("bp_guard_range","\u{f05b}")
	ui.guard_range:ToolTip("bp_guard_range_tip")
	ui.guard_foreign = timing:Label("bp_replay_ext_r","\u{f11c}")
	ui.guard_foreign:ToolTip("bp_replay_ext_tip")
	ui.guard_boots = timing:Label("bp_replay_boots","\u{f554}")
	ui.guard_boots:ToolTip("bp_replay_boots_tip")
	ui.guard_budget = timing:Label("bp_guard_budget","\u{f017}")
	ui.guard_budget:ToolTip("bp_guard_budget_tip")
	ui.guard_eul = timing:Label("bp_replay_eul","\u{f252}")
	ui.guard_eul:ToolTip("bp_replay_eul_tip")
		else
			for _,group in ipairs({g_main,g_items,g_extras,g_bal,g_combo,g_timed,g_vis}) do
				if group.SearchHidden then group:SearchHidden(true) end
			end
		end

		ui.enable = g_main:Switch("bp_enable", true, "\u{f011}")
		ui.enable:ToolTip("bp_enable_tip")
		local g_extra = ui.enable:Gear("bp_gear_extra")
		ui.quick_apply = g_extra:Button("bp_quick_apply", function() end)
		ui.quick_apply:Icon("\u{f0e7}")
		ui.quick_apply:ToolTip("bp_quick_apply_tip")
		ui.quick_restore = g_extra:Button("bp_quick_restore", function() end)
		ui.quick_restore:Icon("\u{f0e2}")
		ui.quick_restore:ToolTip("bp_quick_restore_tip")
		ui.quick_restore:Visible(false)
		if visible then
			ui.review_enabled = g_extra:Switch("bp_review_enabled", false, "\u{f017}")
			ui.review_enabled:ToolTip("bp_review_enabled_tip")
			ui.renewal = g_extra:Label("bp_renewal", "\u{f05a}")
			ui.renewal:ToolTip("bp_renewal_tip")
			ui.renewal:Visible(false)
		end
		ui.debug_trace = g_extra:Switch("bp_debug_trace", false, "\u{f188}")
		ui.debug_trace:ToolTip("bp_debug_trace_tip")
		ui.trace_orders = g_extra:Switch("bp_trace_orders", true, "\u{f03a}")
		ui.trace_orders:ToolTip("bp_trace_orders_tip")
		ui.invis_safe = (g_safety or g_extra):Switch("bp_invis_safe", true, "\u{f070}")
		ui.invis_safe:ToolTip("bp_invis_safe_tip")

		ui.warn_pudge = g_main:Label("bp_warn_pudge", "\u{f071}")
		ui.warn_pudge:ToolTip("bp_warn_pudge_tip")
		ui.warn_pudge:Visible(false)
		ui.warn_ks = (visible and g_extra or g_main):Label("bp_warn_ks", "\u{f05a}")
		ui.warn_ks:ToolTip("bp_warn_ks_tip")
		ui.warn_ks:Visible(false)

		ui.combo_key = g_main:Bind("bp_combo_key", Enum.ButtonCode.KEY_NONE, "\u{f0e7}")
		ui.combo_key:ShowInBindIsland(false)
		ui.combo_key:Disabled(true)
		ui.combo_key:ToolTip("bp_combo_key_tip")
		ui.combo_key:MouseBinding(true)

		ui.enemy_key = g_main:Bind("bp_enemy_key", Enum.ButtonCode.KEY_NONE, "\u{f05b}")
		ui.enemy_key:ShowInBindIsland(false)
		ui.enemy_key:Disabled(true)
		ui.enemy_key:ToolTip("bp_enemy_key_tip")
		ui.enemy_key:MouseBinding(true)

		ui.ally_key = g_main:Bind("bp_ally_key", Enum.ButtonCode.KEY_NONE, "\u{f21e}")
		ui.ally_key:ShowInBindIsland(false)
		ui.ally_key:Disabled(true)
		ui.ally_key:ToolTip("bp_ally_key_tip")
		ui.ally_key:MouseBinding(true)
		ui.entry_mode = g_main:Combo("bp_entry_mode", { "bp_entry_smart", "bp_entry_r_first", "bp_entry_q_first" }, initial.entry_mode)
		ui.entry_mode:Icon("\u{f074}")
		ui.entry_mode:ToolTip("bp_entry_mode_tip")

		ui.combo_abilities = g_main:MultiSelect("bp_combo_abilities", K.MS_DEFAULTS.abilities, true)
		ui.combo_abilities:DragAllowed(false)
		ui.combo_abilities:Image(K.HOOK_ICON)
		ui.combo_abilities:ToolTip("bp_combo_abilities_tip")

		ui.auto_combo_lbl = g_main:Label("bp_gear_auto_combo", "\u{f01e}")
		local g_ac = ui.auto_combo_lbl:Gear("bp_gear_auto_combo")
		ui.after_aim = g_ac:Switch("bp_after_aim", initial.after_aim, "\u{f05b}")
		ui.after_aim:ToolTip("bp_after_aim_tip")
		ui.cover_gap = g_ac:Switch("bp_cover_gap", false, "panorama/images/items/sheepstick_png.vtex_c")
		ui.cover_gap:ToolTip("bp_cover_gap_tip")
		ui.fast_q = g_ac:Switch("bp_fast_q", initial.fast_q, K.HOOK_ICON)
		ui.fast_q:ToolTip("bp_fast_q_tip")
		ui.after_manual = g_ac:Switch("bp_after_manual", true, "\u{f25a}")
		ui.after_manual:ToolTip("bp_after_manual_tip")
		ui.after_block = g_ac:Switch("bp_after_block", true, "\u{f3ed}")
		ui.after_block:ToolTip("bp_after_block_tip")

		ui.approach = g_combo:Switch("bp_approach", initial.approach, "\u{f554}")
		ui.approach:ToolTip("bp_approach_tip")
		local g_ap = ui.approach:Gear("bp_gear_approach")
		ui.approach_q = g_ap:Switch("bp_approach_q", initial.approach_q, "\u{f05b}")
		ui.approach_q:ToolTip("bp_approach_q_tip")
		ui.approach_combo = g_ap:Switch("bp_approach_combo", initial.approach_combo, "\u{f0e7}")
		ui.approach_combo:ToolTip("bp_approach_combo_tip")
		ui.approach_limit = g_ap:Slider("bp_approach_limit", 150, 1600, initial.approach_limit, "%d")
		ui.approach_limit:Icon("\u{f554}")
		ui.approach_limit:ToolTip("bp_approach_limit_tip")
		ui.prefer_blink = g_ap:Switch("bp_prefer_blink", initial.prefer_blink, "panorama/images/items/blink_png.vtex_c")
		ui.prefer_blink:ToolTip("bp_prefer_blink_tip")
		ui.blink_combo = g_combo:Switch("bp_blink_combo", initial.blink_combo, "panorama/images/items/blink_png.vtex_c")
		ui.blink_combo:ToolTip("bp_blink_combo_tip")
		local g_bk = ui.blink_combo:Gear("bp_gear_blink")
		ui.edge_blink = g_bk:Switch("bp_edge_blink", initial.edge_blink, "\u{f140}")
		ui.edge_blink:ToolTip("bp_edge_blink_tip")
		ui.arcane_mana = g_bk:Switch("bp_arcane_mana", initial.arcane_mana, "panorama/images/items/arcane_blink_png.vtex_c")
		ui.arcane_mana:ToolTip("bp_arcane_mana_tip")
		ui.blink_margin = g_bk:Slider("bp_blink_margin", 15, 100, 40, "%d")
		ui.blink_margin:Icon("\u{f140}")
		ui.blink_margin:ToolTip("bp_blink_margin_tip")
		ui.blink_tower = g_bk:Switch("bp_blink_tower", false, "\u{f1ad}")
		ui.blink_tower:ToolTip("bp_blink_tower_tip")
		ui.blink_max_outnum = g_bk:Slider("bp_blink_max_outnum", 0, 5, 2, "%d")
		ui.blink_max_outnum:Icon("\u{f0c0}")
		ui.blink_max_outnum:ToolTip("bp_blink_max_outnum_tip")
		ui.close_q = g_bk:Switch("bp_close_q", false, "\u{f05b}")
		ui.close_q:ToolTip("bp_close_q_tip")

		ui.pull_step = g_combo:Switch("bp_pull_step", initial.pull_step, K.DISM_ICON)
		ui.pull_step:ToolTip("bp_pull_step_tip")
		local g_pl = ui.pull_step:Gear("bp_gear_pull")
		ui.pre_step = g_pl:Switch("bp_pre_step", true, "\u{f554}")
		ui.pre_step:ToolTip("bp_pre_step_tip")
		ui.flight_ms = g_pl:Slider("bp_flight_ms", 180, 320, 300, "%d")
		ui.flight_ms:Icon("\u{f554}")
		ui.flight_ms:ToolTip("bp_flight_ms_tip")
		ui.lead_ms = g_pl:Slider("bp_lead_ms", 0, 90, initial.lead_ms, "%d")
		ui.lead_ms:Icon("\u{f017}")
		ui.lead_ms:ToolTip("bp_lead_ms_tip")
		ui.phase_pull = g_pl:Switch("bp_phase_pull", initial.phase_pull, "panorama/images/items/phase_boots_png.vtex_c")
		ui.phase_pull:ToolTip("bp_phase_pull_tip")
		ui.step_cap = g_pl:Slider("bp_step_cap", 20, 180, initial.step_cap, "%d")
		ui.step_cap:Icon("\u{f554}")
		ui.step_cap:ToolTip("bp_step_cap_tip")
		ui.edge_r = g_pl:Switch("bp_edge_r", initial.edge_r, "\u{f0e7}")
		ui.edge_r:ToolTip("bp_edge_r_tip")

		ui.walk_mode = g_combo:Combo("bp_walk_mode", { "bp_walk_hitrun", "bp_walk_orb", "bp_walk_atk", "bp_walk_off" }, initial.walk_mode)
		ui.walk_mode:Icon("\u{f554}")
		ui.walk_mode:ToolTip("bp_walk_mode_tip")
		local g_wk = ui.walk_mode:Gear("bp_gear_walk")
		ui.attack_inset = g_wk:Slider("bp_attack_inset", 0, 120, 20, "%d")
		ui.attack_inset:Icon("\u{f05b}")
		ui.attack_inset:ToolTip("bp_attack_inset_tip")
		ui.keep_inset = g_wk:Slider("bp_keep_inset", 0, 120, 50, "%d")
		ui.keep_inset:Icon("\u{f337}")
		ui.keep_inset:ToolTip("bp_keep_inset_tip")
		ui.min_move = g_wk:Slider("bp_min_move", 10, 100, initial.min_move, "%d")
		ui.min_move:Icon("\u{f554}")
		ui.min_move:ToolTip("bp_min_move_tip")

		ui.bodyblock = g_combo:Switch("bp_bodyblock", false, "\u{f3ed}")
		ui.bodyblock:ToolTip("bp_bodyblock_tip")
		local g_bb = ui.bodyblock:Gear("bp_gear_bodyblock")
		ui.bb_style = g_bb:Combo("bp_bb_style", { "bp_bb_aggressive", "bp_bb_optimal", "bp_bb_smooth" }, 1)
		ui.bb_style:Icon("\u{f126}")
		ui.bb_style:ToolTip("bp_bb_style_tip")
		ui.bb_hits = g_bb:Switch("bp_bb_hits", true, "\u{f0e7}")
		ui.bb_hits:ToolTip("bp_bb_hits_tip")

		ui.cursor_radius = g_targets:Slider("bp_cursor_radius", 250, 1200, 650, "%d")
		ui.cursor_radius:Icon("\u{f140}")
		ui.cursor_radius:ToolTip("bp_cursor_radius_tip")

		ui.target_lock_ms = g_targets:Slider("bp_target_lock_ms", 0, 400, initial.target_lock_ms, "%d")
		ui.target_lock_ms:Icon("\u{f023}")
		ui.target_lock_ms:ToolTip("bp_target_lock_ms_tip")

		ui.extra_targets = g_targets:Label("bp_extra_targets", "\u{f0c0}")
		ui.extra_targets:ToolTip("bp_extra_targets_tip")
		local g_et = ui.extra_targets:Gear("bp_gear_targets")
		ui.extra_bear = g_et:Switch("bp_extra_bear", true, "panorama/images/heroes/icons/npc_dota_hero_lone_druid_png.vtex_c")
		ui.extra_bear:ToolTip("bp_extra_bear_tip")
		ui.extra_tempest = g_et:Switch("bp_extra_tempest", true, "panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c")
		ui.extra_tempest:ToolTip("bp_extra_tempest_tip")
		ui.extra_venge = g_et:Switch("bp_extra_venge", false, "panorama/images/heroes/icons/npc_dota_hero_vengefulspirit_png.vtex_c")
		ui.extra_venge:ToolTip("bp_extra_venge_tip")

		ui.min_conf = g_bal:Slider("bp_min_conf", 35, 90, initial.min_conf, "%d")
		ui.min_conf:Icon("\u{f201}")
		ui.min_conf:ToolTip("bp_min_conf_tip")
		local g_pred = ui.min_conf:Gear("bp_gear_pred")
		ui.fast_cap = g_pred:Slider("bp_fast_cap", 100, 800, 320, "%d")
		ui.fast_cap:Icon("\u{f017}")
		ui.fast_cap:ToolTip("bp_fast_cap_tip")
		ui.weave = (visible and g_bal or g_pred):Switch("bp_weave",true,"\u{f074}")
		ui.weave:ToolTip("bp_weave_tip")
		ui.weave_exit = (visible and ui.weave:Gear("bp_gear_weave") or g_pred):Switch("bp_weave_exit",true,"\u{f061}")
		ui.weave_exit:ToolTip("bp_weave_exit_tip")
		ui.cover_stop = g_pred:Switch("bp_cover_stop",true,"\u{f140}")
		ui.cover_stop:ToolTip("bp_cover_stop_tip")
		ui.arc = g_pred:Switch("bp_arc",true,"\u{f021}")
		ui.arc:ToolTip("bp_arc_tip")
		ui.fog_predict = g_pred:Switch("bp_fog_predict", true, "\u{f06e}")
		ui.fog_predict:ToolTip("bp_fog_predict_tip")
		ui.wall_slide = g_pred:Switch("bp_wall_slide", true, "\u{f1bb}")
		ui.wall_slide:ToolTip("bp_wall_slide_tip")
		ui.ally_skip_chan = (visible and g_timed or g_pred):Switch("bp_ally_skip_chan", true, "\u{f05e}")
		ui.ally_skip_chan:ToolTip("bp_ally_skip_chan_tip")

		ui.edge_snipe = g_bal:Switch("bp_edge_snipe", initial.edge_snipe, "\u{f0d0}")
		ui.edge_snipe:ToolTip("bp_edge_snipe_tip")
		local g_cor = ui.edge_snipe:Gear("bp_gear_corridor")
		ui.obs_safety = g_cor:Slider("bp_obs_safety", 4, 24, 12, "%d")
		ui.obs_safety:Icon("\u{f132}")
		ui.obs_safety:ToolTip("bp_obs_safety_tip")
		ui.dying_creep = g_cor:Switch("bp_dying_creep", true, "\u{f06d}")
		ui.dying_creep:ToolTip("bp_dying_creep_tip")
		ui.clump_enemy = g_cor:Switch("bp_clump_enemy", true, "\u{f0c0}")
		ui.clump_enemy:ToolTip("bp_clump_enemy_tip")
		ui.pango_safe = g_cor:Switch("bp_pango_safe", true, "\u{f132}")
		ui.pango_safe:ToolTip("bp_pango_safe_tip")

		ui.stop_cancel = g_bal:Switch("bp_stop_cancel", initial.stop_cancel, "\u{f04d}")
		ui.stop_cancel:ToolTip("bp_stop_cancel_tip")
		local g_can = ui.stop_cancel:Gear("bp_gear_cancel")
		ui.turn_reaim = g_can:Switch("bp_turn_reaim", initial.turn_reaim, "\u{f021}")
		ui.turn_reaim:ToolTip("bp_turn_reaim_tip")
		ui.cancel_margin = g_can:Slider("bp_cancel_margin", 80, 135, 112, "%d")
		ui.cancel_margin:Icon("\u{f05e}")
		ui.cancel_margin:ToolTip("bp_cancel_margin_tip")
		ui.never_manual = g_can:Switch("bp_never_manual", true, "\u{f25a}")
		ui.never_manual:ToolTip("bp_never_manual_tip")

		ui.timed_sync = (visible and g_bal or g_timed):Switch("bp_timed_sync", true, "\u{f017}")
		ui.timed_sync:ToolTip("bp_timed_sync_tip")
		local g_tm = ui.timed_sync:Gear("bp_gear_timed")
		ui.timed_stasis = g_tm:Switch("bp_timed_stasis", true, "\u{f110}")
		ui.timed_stasis:ToolTip("bp_timed_stasis_tip")
		ui.timed_tp = g_tm:Switch("bp_timed_tp", true, "\u{f3c5}")
		ui.timed_tp:ToolTip("bp_timed_tp_tip")
		ui.auto_tp = g_tm:Switch("bp_auto_tp", false, "\u{f0e7}")
		ui.auto_tp:ToolTip("bp_auto_tp_tip")
		ui.timed_reincarn = g_tm:Switch("bp_timed_reincarn", true, "\u{f0e2}")
		ui.timed_reincarn:ToolTip("bp_timed_reincarn_tip")
		ui.atos_sync = g_tm:Switch("bp_atos_sync", true, "panorama/images/items/rod_of_atos_png.vtex_c")
		ui.atos_sync:ToolTip("bp_atos_sync_tip")

		ui.protect_team_cc = g_timed:Switch("bp_protect_team_cc", true, "\u{f132}")
		ui.protect_team_cc:ToolTip("bp_protect_team_cc_tip")

		ui.save_risk = g_timed:Combo("bp_save_risk", { "bp_save_risk_warn", "bp_save_risk_block" }, 0)
		ui.save_risk:Icon("\u{f071}")
		ui.save_risk:ToolTip("bp_save_risk_tip")

		ui.reserve_r = (g_safety or g_timed):Switch("bp_reserve_r", true, "\u{f043}")
		ui.reserve_r:ToolTip("bp_reserve_r_tip")
		local g_res = ui.reserve_r:Gear("bp_gear_reserve")
		ui.reserve_extra = g_res:Slider("bp_reserve_extra", 0, 300, 0, "%d")
		ui.reserve_extra:Icon("\u{f043}")
		ui.reserve_extra:ToolTip("bp_reserve_extra_tip")

		ui.badges = (g_marks or g_items):Switch("bp_badges", true, "\u{f00a}")
		ui.badges:ToolTip("bp_badges_tip")
		local g_badge = ui.badges:Gear("bp_gear_badge")
		ui.badge_ctrl = g_badge:Switch("bp_badge_ctrl", true, "\u{f11c}")
		ui.badge_ctrl:ToolTip("bp_badge_ctrl_tip")
		ui.items_enable = g_items:Switch("bp_items_enable", true, "\u{f0b1}")
		ui.items_enable:ToolTip("bp_items_enable_tip")
		local g_cast = ui.items_enable:Gear("bp_gear_combat")
		ui.shield_channel = g_cast:Switch("bp_shield_channel", true, "panorama/images/items/shivas_guard_png.vtex_c")
		ui.shield_channel:ToolTip("bp_shield_channel_tip")
		ui.grenade_hp = g_cast:Slider("bp_grenade_hp", 10, 80, 40, "%d%%")
		ui.grenade_hp:Icon("\u{f004}")
		ui.grenade_hp:ToolTip("bp_grenade_hp_tip")
		ui.enemy_items = g_items:Switch("bp_enemy_items", false, "\u{f05b}")
		ui.enemy_items:ToolTip("bp_enemy_items_tip")
		ui.combo_items = g_items:MultiSelect("bp_combo_items", K.MS_DEFAULTS.combo_items, not visible)
		ui.combo_items:Image("panorama/images/items/black_king_bar_png.vtex_c")
		ui.combo_items:ToolTip("bp_combo_items_tip")

		ui.linken_enable = g_items:Switch("bp_linken_enable", true, "panorama/images/items/sphere_png.vtex_c")
		ui.linken_enable:ToolTip("bp_linken_enable_tip")
		local g_lk = ui.linken_enable:Gear("bp_gear_linken")
		ui.linken_items = g_lk:MultiSelect("bp_linken_items", K.MS_DEFAULTS.linken_items, true)
		ui.linken_items:Image("panorama/images/items/sphere_png.vtex_c")
		ui.linken_items:DragAllowed(true)
		ui.linken_items:ToolTip("bp_linken_items_tip")
		ui.early_break = g_lk:Switch("bp_early_break", initial.early_break, "panorama/images/items/diffusal_blade_png.vtex_c")
		ui.early_break:ToolTip("bp_early_break_tip")
		ui.reflect_safe = g_lk:Switch("bp_reflect_safe", true, "panorama/images/items/lotus_orb_png.vtex_c")
		ui.reflect_safe:ToolTip("bp_reflect_safe_tip")

		ui.neutrals_enable = g_items:Switch("bp_neutrals_enable", true, "panorama/images/items/minotaur_horn_png.vtex_c")
		ui.neutrals_enable:ToolTip("bp_neutrals_enable_tip")
		local g_nt = ui.neutrals_enable:Gear("bp_gear_neutrals")
		ui.neutral_items = g_nt:MultiSelect("bp_neutral_items", K.MS_DEFAULTS.neutral_items, true)
		ui.neutral_items:Image("panorama/images/items/minotaur_horn_png.vtex_c")
		ui.neutral_items:ToolTip("bp_neutral_items_tip")

		ui.team_items = g_items:MultiSelect("bp_team_items", K.MS_DEFAULTS.team_items, false)
		ui.team_items:Image("panorama/images/items/guardian_greaves_png.vtex_c")
		ui.team_items:ToolTip("bp_team_items_tip")
		ui.team_items_lbl = g_items:Label("bp_gear_team", "\u{f013}")
		local g_tm_it = ui.team_items_lbl:Gear("bp_gear_team")
		ui.team_min_allies = g_tm_it:Slider("bp_team_min_allies", 1, 5, 2, "%d")
		ui.team_min_allies:Icon("\u{f0c0}")
		ui.team_min_allies:ToolTip("bp_team_min_allies_tip")
		ui.item_hp_thresh = g_tm_it:Slider("bp_item_hp_thresh", 15, 70, 35, "%d%%")
		ui.item_hp_thresh:Icon("\u{f004}")
		ui.item_hp_thresh:ToolTip("bp_item_hp_thresh_tip")

		ui.anti_rubick = (g_safety or g_extras):Switch("bp_anti_rubick", true, K.RUBICK_ICON)
		ui.anti_rubick:ToolTip("bp_anti_rubick_tip")
		local g_rb = ui.anti_rubick:Gear("bp_gear_rubick")
		ui.rubick_mode = g_rb:Combo("bp_rubick_mode", { "bp_rubick_flick", "bp_rubick_warn" }, 0)
		ui.rubick_mode:Icon("\u{f132}")
		ui.rubick_mode:ToolTip("bp_rubick_mode_tip")

		ui.dism_rot = g_extras:Switch("bp_dism_rot", true, K.ROT_ICON)
		ui.dism_rot:ToolTip("bp_dism_rot_tip")
		local g_dr = ui.dism_rot:Gear("bp_gear_dism_rot")
		ui.dism_rot_hp = g_dr:Slider("bp_dism_rot_hp", 5, 80, 20, "%d%%")
		ui.dism_rot_hp:Icon("\u{f004}")
		ui.dism_rot_hp:ToolTip("bp_dism_rot_hp_tip")
		ui.dism_rot_off = g_dr:Switch("bp_dism_rot_off", true, "\u{f05e}")
		ui.dism_rot_off:ToolTip("bp_dism_rot_off_tip")

		ui.rot_combo = g_extras:Switch("bp_rot_combo", true, K.ROT_ICON)
		ui.rot_combo:ToolTip("bp_rot_combo_tip")
		local g_rc = ui.rot_combo:Gear("bp_gear_rot_combo")
		ui.rot_on_hp = g_rc:Slider("bp_rot_on_hp", 10, 80, 25, "%d%%")
		ui.rot_on_hp:Icon("\u{f004}")
		ui.rot_on_hp:ToolTip("bp_rot_on_hp_tip")
		ui.rot_off_hp = g_rc:Slider("bp_rot_off_hp", 5, 70, 15, "%d%%")
		ui.rot_off_hp:Icon("\u{f004}")
		ui.rot_off_hp:ToolTip("bp_rot_off_hp_tip")
		ui.flesh_heap_auto = g_rc:Switch("bp_flesh_heap_auto", true, K.HEAP_ICON)
		ui.flesh_heap_auto:ToolTip("bp_flesh_heap_auto_tip")

		ui.draw_enable = g_vis:Switch("bp_draw_enable", true, "\u{f06e}")
		ui.draw_enable:ToolTip("bp_draw_enable_tip")
		ui.draw_line = g_vis:Switch("bp_draw_line", true, "panorama/images/spellicons/pudge_meat_hook_png.vtex_c")
		ui.draw_line:ToolTip("bp_draw_line_tip")
		ui.draw_range = g_vis:Switch("bp_draw_range", false, "\u{f1ce}")
		ui.draw_range:ToolTip("bp_draw_range_tip")
		ui.draw_timed = g_vis:Switch("bp_draw_timed", true, "\u{f017}")
		ui.draw_timed:ToolTip("bp_draw_timed_tip")
		ui.draw_combo_hud = g_vis:Switch("bp_draw_combo_hud", true, "panorama/images/items/blink_png.vtex_c")
		ui.draw_combo_hud:ToolTip("bp_draw_combo_hud_tip")
		ui.hide_under_menu = g_vis:Switch("bp_hide_under_menu", true, "\u{f070}")
		ui.hide_under_menu:ToolTip("bp_hide_under_menu_tip")

		local g_upd = visible and #K.UPD_MIRRORS == 0 and g_extra or p_disp:Create("bp_group_update", right)
		if not visible and g_upd.SearchHidden then g_upd:SearchHidden(true) end
		ui.upd_mode = g_upd:Combo("bp_upd_mode", { "bp_upd_m_ask", "bp_upd_m_auto", "bp_upd_m_off" }, 0)
		ui.upd_mode:Icon("\u{f021}")
		ui.upd_mode:ToolTip("bp_upd_mode_tip")
		ui.upd_status = g_upd:Label("bp_upd_status_lbl", "\u{f05a}")
		ui.upd_check = g_upd:Button("bp_upd_check", function() end)
		ui.upd_check:Icon("\u{f019}")
		ui.upd_check:ToolTip("bp_upd_check_tip")
		if #K.UPD_MIRRORS > 0 then
			ui.upd_changelog = g_upd:Button("bp_upd_changelog", function() end)
			ui.upd_changelog:Icon("\u{f15c}")
			ui.upd_changelog:ToolTip("bp_upd_changelog_tip")
		end
		ui.upd_reload = g_upd:Button("bp_upd_reload", function() end)
		ui.upd_reload:Icon("\u{f2f1}")
		ui.upd_reload:ToolTip("bp_upd_reload_tip")
		ui.upd_reload:Visible(false)
	if #K.UPD_MIRRORS == 0 then
		ui.upd_mode:Visible(false)
		ui.upd_check:Visible(false)
	end
	end

	local function transfer(old, dest)
		for key, w in pairs(old) do
			local next_w = dest[key]
			if next_w and w.Get and next_w.Set then
				if w.Buttons then
					next_w:Set(w:Buttons())
				elseif w.ListEnabled then
					local defaults = K.MS_DEFAULTS[key == "combo_abilities" and "abilities" or key]
					if defaults and w.List and next_w.Update then
						local ordered, used = {}, {}
						local function insert(id)
							if used[id] then return end
							for _, row in ipairs(defaults) do
								if row[1] == id then
									used[id] = true
									ordered[#ordered + 1] = { id, row[2], w:Get(id) == true }
									return
								end
							end
						end
						for _, id in ipairs(w:List()) do insert(id) end
						for _, row in ipairs(defaults) do insert(row[1]) end
						next_w:Update(ordered, key ~= "team_items" and key ~= "combo_items", true)
					else
						next_w:Set(w:ListEnabled())
					end
				else
					local value = w:Get()
					if value ~= nil then next_w:Set(value) end
				end
			end
		end
	end

	local source
	if not native:Get() then
		source = {}
		build_menu(source, names[previous], false)
	end
	build_menu(ui, names[current], true)
	if source then
		transfer(source, ui)
		russian:Set(current == "ru")
		imported:Set(true)
		native:Set(true)
	end
	ui.review_enabled:SetCallback(function()
		local on = ui.review_enabled:Get() == true
		for _,group in ipairs({ui.review_group,ui.timing_group}) do
			group:Visible(on)
			if group.SearchHidden then group:SearchHidden(not on) end
		end
		ui.debug_trace:Visible(on or ui.debug_trace:Get() == true)
		ui.trace_orders:Visible(on)
	end,true)
	if not initialized:Get() and previous=="old" then
		local blank=true
		for _,bind in ipairs({ui.combo_key,ui.enemy_key,ui.ally_key}) do
			local first,second=bind:Buttons()
			if (first or 0)>0 or (second or 0)>0 then blank=false break end
		end
		if blank and Enum.ButtonCode.KEY_MOUSE5 and Enum.ButtonCode.KEY_MOUSE4 then
			ui.combo_key:Set(Enum.ButtonCode.KEY_MOUSE5)
			ui.enemy_key:Set(Enum.ButtonCode.KEY_MOUSE4)
		end
	end

	local fields={}
	for key in pairs(quick) do fields[#fields+1]=key end
	table.sort(fields)
	local function unpack_settings(raw)
		if type(raw)~="string" or raw=="" or #raw>192 then return end
		local values={}
		local index=0
		for token in (raw..","):gmatch("([^,]*),") do
			index=index+1
			local key=fields[index]
			if not key then return end
			if type(quick[key])=="boolean" then
				if token~="0" and token~="1" then return end
				values[key]=token=="1"
			else
				if not token:match("^%d%d?%d?%d?$") then return end
				values[key]=tonumber(token)
			end
		end
		if index==#fields then return values end
	end
	local function write_settings(values)
		for _,key in ipairs(fields) do
			if ui[key]:Get()~=values[key] then ui[key]:Set(values[key]) end
		end
	end
	local function apply_quick()
		local values,changed={},false
		for i,key in ipairs(fields) do
			local v=ui[key]:Get()
			if type(v)~=type(quick[key]) then return end
			if v~=quick[key] then changed=true end
			values[i]=type(v)=="boolean" and (v and "1" or "0") or tostring(math.floor(v))
		end
		if not changed then return true end
		if not backup then return end
		local saved=table.concat(values,",")
		backup:Set(saved)
		if backup:Get()~=saved then return end
		write_settings(quick)
		ui.quick_restore:Visible(true)
		return true
	end
	if not initialized:Get() then
		if previous=="old" or apply_quick() then initialized:Set(true) end
	end
	ui.quick_apply:Visible(backup~=nil)
	ui.quick_apply:SetCallback(function() if apply_quick() then initialized:Set(true) end end)
	ui.quick_restore:Visible(backup~=nil and unpack_settings(backup:Get())~=nil)
	ui.quick_restore:SetCallback(function()
		local saved=backup and unpack_settings(backup:Get())
		if not saved then return end
		write_settings(saved)
		backup:Set("")
		ui.quick_restore:Visible(false)
	end)
end

local state = {
	upd = {
		st = "idle",
		latest = nil,
		err = nil,
		start_clock = os.clock(),
		busy_since = 0,
		next_tick = 0,
		last_tick = 0,
		first = true,
		reload_at = nil,
		pending_reload = false,
		notified = nil,
		auto_shown = nil,
		last_lang = nil,
		last_mode = nil,
		checked_latest = false,
		dup_warn = nil,
		dup_reload_at = nil,
		layout_cache = nil,
		card_open = false,
		card_mode = "whatsnew",
		card_opened_at = 0,
		card_rect = nil,
		btns = {},
		mouse_down = false,
		press_btn_id = nil,
		remote_notes = nil,
		post_checked = false,
		scroll = 0,
		max_scroll = 0,
		req_id = 0,
		auto_deferred_ver = nil,
	},
	is_hero_active = false,
	binds_hero_sig = nil,
	last_sim_tick = nil,
	last_sim_now = nil,
	last_game_time = nil,
	last_user_input_at = -10.0,
	last_order_at = -10.0,
	trackers = {},
	tp_particles = {},
	recent_tps = {},
	reincarn = {},
	reincarn_by_pidx = {},
	dash_particles = {},
	dying_proj = {},
	dying_handles = {},
	linear_atos = {},
	p_classify_cache = {},
	p_classify_count = 0,
	obs_pool = {},
	obs_count = 0,
	tree_cache = { x = 0, y = 0, t = -99, count = 0, xs = {}, ys = {} },
	pending_cast = { active = false },
	active_cast = { in_phase = false },
	edge_mem = {},
	last_sol = nil,
	enemy_was_down = false,
	ally_was_down = false,
	combo_was_down = false,
	hold_start_t = 0,
	hold_mode = nil,
	self_settle_until = 0,
	manual_hook_until = 0,
	manual_pause_until = 0,
	last_pudge_x = nil,
	last_pudge_y = nil,
	last_cast_time = -10,
	last_trace_sig = nil,
	last_trace_at = -10,
	trace_rate_count = 0,
	trace_rate_win = -10,
	last_cleanup_t = -10,
	syn_check_at = 0,
	syn_pudge_on = false,
	syn_ks_on = false,
	combo = {
		target = nil,
		lock_until = 0,
		blink_pending = nil,
		blink_preview = nil,
		break_pending = nil,
		pulled = nil,
		pull_step_pos = nil,
		atk_windup_until = 0,
		atk_next_t = 0,
		last_move_t = -10,
		last_item_t = -10,

		invis_fade_t = -10,
		was_invis = false,
		hold_after_invis = false,
	},
	rot = {
		owned = false,
		manual = false,
		manual_sent_at = nil,
		init_checked = false,
		pending_state = nil,
		pending_until = 0,
		reason = nil,
		flick_off_due = false,
		flick_off_at = 0,
		flick_on_due = false,
		flick_on_at = 0,
		flick_restore_on = false,
	},
	rubick = {
		hero = nil,
		checked = false,
		last_stealable = nil,
		last_cast_t = -10,
		alert_until = -10,
		last_flick_t = -10,
		confirmed = false,
		hook_cd_prev = nil,
		r_cd_prev = nil,
		prot_hook_t = -10,
		prot_hook_cd_end = nil,
		prot_r_t = -10,
		prot_r_cd_end = nil,
	},
	hud = {
		timer_txt = {},
		timers = {}, timer_count = 0, slots = {},
	},
}

local R = {
	font_b = nil,
	font_n = nil,
	imgs = {},
	tsz_cache = {},
	tsz_count = 0,
	ring_cos = {},
	ring_sin = {},
	ring_pts = {},
	ring_vis = {},
	style_col = nil,
	style_t = -99,
	tmp_vec = Vector(0, 0, 0),
}

do
	local segs = 32
	for i = 0, segs - 1 do
		local a = (i / segs) * (math.pi * 2.0)
		R.ring_cos[i + 1] = math.cos(a)
		R.ring_sin[i + 1] = math.sin(a)
		R.ring_pts[i + 1] = Vec2(0, 0)
	end
end

function H.sync_cfg()
	cfg.enable = ui.enable:Get() == true
	if state.hud.inventory then state.hud.inventory.sample = -1e9 end
	cfg.approach = ui.approach:Get() == true
	cfg.approach_q = ui.approach_q:Get() == true
	cfg.approach_combo = ui.approach_combo:Get() == true
	cfg.approach_limit = ui.approach_limit:Get()
	cfg.prefer_blink = ui.prefer_blink:Get() == true
	cfg.edge_blink = ui.edge_blink:Get() == true
	cfg.arcane_mana = ui.arcane_mana:Get() == true
	cfg.lead_ms = ui.lead_ms:Get()
	cfg.phase_pull = ui.phase_pull:Get() == true
	cfg.early_break = ui.early_break:Get() == true
	cfg.trace_orders = ui.trace_orders:Get() == true
	cfg.cover_gap = ui.cover_gap:Get() == true
	cfg.fast_q = ui.fast_q:Get() == true
	cfg.shield_channel = ui.shield_channel:Get() == true
	cfg.grenade_hp = ui.grenade_hp:Get()
	cfg.debug_trace = ui.debug_trace:Get() == true
	cfg.invis_safe = ui.invis_safe:Get() == true
	cfg.entry_mode = ui.entry_mode:Get() or 0
	cfg.after_aim = ui.after_aim:Get() == true
	cfg.after_manual = ui.after_manual:Get() == true
	cfg.after_block = ui.after_block:Get() == true
	cfg.blink_combo = ui.blink_combo:Get() == true
	cfg.blink_margin = ui.blink_margin:Get() or 40
	cfg.blink_tower = ui.blink_tower:Get() == true
	cfg.blink_max_outnum = ui.blink_max_outnum:Get() or 2
	cfg.close_q = ui.close_q:Get() == true
	cfg.pull_step = ui.pull_step:Get() == true
	cfg.pre_step = ui.pre_step:Get() == true
	cfg.flight_ms = ui.flight_ms:Get() or 300
	cfg.step_cap = ui.step_cap:Get() or 180
	cfg.edge_r = ui.edge_r:Get() == true
	cfg.walk_mode = ui.walk_mode:Get() or 0
	cfg.bodyblock = ui.bodyblock:Get() == true
	cfg.bb_style = ui.bb_style:Get() or 1
	cfg.bb_hits = ui.bb_hits:Get() == true
	cfg.attack_inset = ui.attack_inset:Get() or 20
	cfg.keep_inset = ui.keep_inset:Get() or 50
	cfg.min_move = ui.min_move:Get() or 12
	cfg.cursor_radius = ui.cursor_radius:Get() or 650
	cfg.target_lock_ms = ui.target_lock_ms:Get() or 90
	cfg.extra_bear = ui.extra_bear:Get() == true
	cfg.extra_tempest = ui.extra_tempest:Get() == true
	cfg.extra_venge = ui.extra_venge:Get() == true
	cfg.min_conf = ui.min_conf:Get() or 45
	cfg.fast_cap = ui.fast_cap:Get() or 320
	cfg.weave = ui.weave:Get() == true
	cfg.weave_exit = cfg.weave and ui.weave_exit:Get() == true
	cfg.cover_stop = ui.cover_stop:Get() == true
	cfg.arc = ui.arc:Get() == true
	cfg.fog_predict = ui.fog_predict:Get() == true
	cfg.wall_slide = ui.wall_slide:Get() == true
	cfg.ally_skip_chan = ui.ally_skip_chan:Get() == true
	cfg.edge_snipe = ui.edge_snipe:Get() == true
	cfg.obs_safety = ui.obs_safety:Get() or 12
	cfg.dying_creep = ui.dying_creep:Get() == true
	cfg.clump_enemy = ui.clump_enemy:Get() == true
	cfg.pango_safe = ui.pango_safe:Get() == true
	cfg.stop_cancel = ui.stop_cancel:Get() == true
	cfg.turn_reaim = ui.turn_reaim:Get() == true
	cfg.cancel_margin = ui.cancel_margin:Get() or 112
	cfg.never_manual = ui.never_manual:Get() == true
	cfg.timed_sync = ui.timed_sync:Get() == true
	cfg.timed_stasis = ui.timed_stasis:Get() == true
	cfg.timed_tp = ui.timed_tp:Get() == true
	cfg.auto_tp = ui.auto_tp:Get() == true
	cfg.timed_reincarn = ui.timed_reincarn:Get() == true
	cfg.atos_sync = ui.atos_sync:Get() == true
	cfg.protect_team_cc = ui.protect_team_cc:Get() == true
	cfg.save_risk = ui.save_risk:Get() or 0
	cfg.reserve_r = ui.reserve_r:Get() == true
	cfg.reserve_extra = ui.reserve_extra:Get() or 0
	cfg.items_enable = ui.items_enable:Get() == true
	cfg.enemy_items = ui.enemy_items:Get() == true
	cfg.linken_enable = ui.linken_enable:Get() == true
	cfg.reflect_safe = ui.reflect_safe:Get() == true
	cfg.neutrals_enable = ui.neutrals_enable:Get() == true
	cfg.team_min_allies = ui.team_min_allies:Get() or 2
	cfg.item_hp_thresh = ui.item_hp_thresh:Get() or 35
	cfg.anti_rubick = ui.anti_rubick:Get() == true
	cfg.rubick_mode = ui.rubick_mode:Get() or 0
	cfg.dism_rot = ui.dism_rot:Get() == true
	cfg.dism_rot_hp = ui.dism_rot_hp:Get() or 20
	cfg.dism_rot_off = ui.dism_rot_off:Get() == true
	cfg.rot_combo = ui.rot_combo:Get() == true
	cfg.rot_off_hp = ui.rot_off_hp:Get() or 15
	cfg.rot_on_hp = math.max(ui.rot_on_hp:Get() or 25, cfg.rot_off_hp + 1)
	cfg.flesh_heap_auto = ui.flesh_heap_auto:Get() == true
	cfg.badges = ui.badges:Get() == true
	cfg.badge_ctrl = ui.badge_ctrl:Get() == true
	cfg.draw_enable = ui.draw_enable:Get() == true
	cfg.draw_line = ui.draw_line:Get() == true
	cfg.draw_range = ui.draw_range:Get() == true
	cfg.draw_timed = ui.draw_timed:Get() == true
	cfg.draw_combo_hud = ui.draw_combo_hud:Get() == true
	cfg.hide_under_menu = ui.hide_under_menu:Get() == true
	cfg.upd_mode = ui.upd_mode:Get() or 0
end

local function refresh_disabled()
	H.sync_cfg()
	local on = cfg.enable

	ui.debug_trace:Disabled(not on)
	ui.approach:Disabled(not (on))
	ui.approach_q:Disabled(not (on and cfg.approach))
	ui.approach_combo:Disabled(not (on and cfg.approach))
	ui.approach_limit:Disabled(not (on and cfg.approach))
	ui.prefer_blink:Disabled(not (on and cfg.approach and cfg.approach_combo and cfg.blink_combo))
	ui.edge_blink:Disabled(not (on and cfg.blink_combo))
	ui.arcane_mana:Disabled(not (on and cfg.blink_combo))
	ui.lead_ms:Disabled(not (on and cfg.edge_r and cfg.pull_step))
	ui.phase_pull:Disabled(not (on and cfg.pull_step and cfg.items_enable))
	ui.early_break:Disabled(not (on and cfg.linken_enable))
	ui.trace_orders:Disabled(not on)
	ui.shield_channel:Disabled(not (on and cfg.items_enable))
	ui.grenade_hp:Disabled(not (on and cfg.items_enable))
	ui.invis_safe:Disabled(not on)
	ui.entry_mode:Disabled(not on)
	ui.combo_abilities:Disabled(not on)
	ui.cover_gap:Disabled(not on)
	ui.fast_q:Disabled(not on)
	ui.after_aim:Disabled(not on)
	ui.after_manual:Disabled(not on)
	ui.after_block:Disabled(not on)

	local bk_on = on and cfg.blink_combo
	ui.blink_combo:Disabled(not on)
	ui.blink_margin:Disabled(not bk_on)
	ui.blink_tower:Disabled(not (on and (cfg.blink_combo or (cfg.pull_step and cfg.pre_step))))
	ui.blink_max_outnum:Disabled(not (on and (cfg.blink_combo or cfg.neutrals_enable)))
	ui.close_q:Disabled(not on)

	local pl_on = on and cfg.pull_step
	ui.pull_step:Disabled(not on)
	ui.step_cap:Disabled(not pl_on)
	ui.pre_step:Disabled(not pl_on)
	ui.flight_ms:Disabled(not (pl_on and cfg.pre_step))
	ui.edge_r:Disabled(not on)

	local wk_on = on and cfg.walk_mode ~= 3
	ui.walk_mode:Disabled(not on)
	ui.attack_inset:Disabled(not wk_on)
	ui.keep_inset:Disabled(not (on and cfg.walk_mode == 0))
	ui.bodyblock:Disabled(not (on and cfg.walk_mode == 0))
	ui.bb_style:Disabled(not on)
	ui.bb_hits:Disabled(not on)
	ui.min_move:Disabled(not wk_on)

	ui.cursor_radius:Disabled(not on)
	ui.target_lock_ms:Disabled(not on)
	ui.extra_bear:Disabled(not on)
	ui.extra_tempest:Disabled(not on)
	ui.extra_venge:Disabled(not on)

	ui.min_conf:Disabled(not on)
	ui.fast_cap:Disabled(not on or cfg.min_conf<=45)
	ui.weave:Disabled(not on)
	ui.weave_exit:Disabled(not (on and cfg.weave))
	ui.cover_stop:Disabled(not on)
	ui.arc:Disabled(not on)
	ui.fog_predict:Disabled(not on)
	ui.wall_slide:Disabled(not on)
	ui.ally_skip_chan:Disabled(not on)

	ui.edge_snipe:Disabled(not on)
	ui.obs_safety:Disabled(not on)
	ui.dying_creep:Disabled(not on)
	ui.clump_enemy:Disabled(not on)
	ui.pango_safe:Disabled(not on)

	local can_on = on and cfg.stop_cancel
	ui.stop_cancel:Disabled(not on)
	ui.turn_reaim:Disabled(not can_on)
	ui.cancel_margin:Disabled(not can_on)
	ui.never_manual:Disabled(not can_on)

	local tm_on = on and cfg.timed_sync
	ui.timed_sync:Disabled(not on)
	ui.timed_stasis:Disabled(not tm_on)
	ui.timed_tp:Disabled(not tm_on)
	ui.auto_tp:Disabled(not (tm_on and cfg.timed_tp))
	ui.timed_reincarn:Disabled(not tm_on)
	ui.atos_sync:Disabled(not tm_on)
	ui.protect_team_cc:Disabled(not on)
	ui.save_risk:Disabled(not on)
	ui.reserve_r:Disabled(not on)
	ui.reserve_extra:Disabled(not (on and cfg.reserve_r))

	local it_on = on and cfg.items_enable
	ui.items_enable:Disabled(not on)
	ui.enemy_items:Disabled(not on)
	ui.combo_items:Disabled(not (it_on or (on and cfg.blink_combo)))
	ui.linken_enable:Disabled(not on)
	ui.linken_items:Disabled(not (on and cfg.linken_enable))
	ui.reflect_safe:Disabled(not on)
	ui.neutrals_enable:Disabled(not on)
	ui.neutral_items:Disabled(not (on and cfg.neutrals_enable))
	ui.team_items:Disabled(not on)
	if ui.team_items_lbl and ui.team_items_lbl.Disabled then ui.team_items_lbl:Disabled(not on) end
	ui.team_min_allies:Disabled(not on)
	ui.item_hp_thresh:Disabled(not on)

	ui.anti_rubick:Disabled(not on)
	ui.rubick_mode:Disabled(not (on and cfg.anti_rubick))

	local dr_on = on and cfg.dism_rot
	ui.dism_rot:Disabled(not on)
	ui.dism_rot_hp:Disabled(not dr_on)
	ui.dism_rot_off:Disabled(not dr_on)

	local rc_on = on and cfg.rot_combo
	ui.rot_combo:Disabled(not on)
	ui.rot_on_hp:Disabled(not rc_on)
	ui.rot_off_hp:Disabled(not rc_on)
	ui.flesh_heap_auto:Disabled(not on)

	local vis_on = on and cfg.draw_enable
	ui.badges:Disabled(not vis_on)
	ui.badge_ctrl:Disabled(not (vis_on and cfg.badges))
	ui.draw_enable:Disabled(not on)
	ui.draw_line:Disabled(not vis_on)
	ui.draw_range:Disabled(not vis_on)
	ui.draw_timed:Disabled(not vis_on)
	ui.draw_combo_hud:Disabled(not vis_on)
	ui.hide_under_menu:Disabled(not vis_on)

	state.binds_hero_sig = nil
	if H.sync_hero_binds then H.sync_hero_binds(Heroes.GetLocal()) end
end

function H.refresh_neutral_order()
	cfg.neutral_order = ui.neutral_items:ListEnabled() or {}
	state.combo.neutral_id = nil
	state.combo.neutral_scan_at = 0
end

function H.refresh_neutral_tips()
	local language = localization.GetLanguage()
	if state.tips_lang == language then return end
	state.tips_lang = language
	if type(ui.neutral_items.UpdateToolTips) ~= "function" then return end
	local tips = {}
	for _, row in ipairs(K.MS_DEFAULTS.neutral_items) do
		local id = row[1]
		tips[id] = L("bp_nt_" .. id:sub(6))
	end
	ui.neutral_items:UpdateToolTips(tips)
end

do
	local cb_refresh = function() refresh_disabled() end
	local cb_sync = function() H.sync_cfg() end
	local refresh_widgets = {
		ui.approach, ui.approach_combo, ui.debug_trace, ui.edge_r, ui.min_conf, ui.pre_step, ui.weave,
		ui.enable, ui.blink_combo, ui.pull_step, ui.walk_mode, ui.edge_snipe,
		ui.stop_cancel, ui.timed_sync, ui.timed_tp, ui.reserve_r, ui.items_enable,
		ui.linken_enable, ui.neutrals_enable, ui.anti_rubick,
		ui.dism_rot, ui.rot_combo, ui.draw_enable, ui.badges,
	}
	for i = 1, #refresh_widgets do
		if refresh_widgets[i] and refresh_widgets[i].SetCallback then
			refresh_widgets[i]:SetCallback(cb_refresh)
		end
	end
	local sync_widgets = {
		ui.fast_q, ui.cover_gap, ui.approach_q, ui.approach_limit, ui.prefer_blink, ui.edge_blink, ui.arcane_mana, ui.lead_ms, ui.flight_ms, ui.phase_pull, ui.early_break, ui.trace_orders, ui.shield_channel, ui.grenade_hp, ui.enemy_items,
		ui.invis_safe, ui.entry_mode, ui.after_aim, ui.after_manual, ui.after_block,
		ui.blink_margin, ui.blink_tower, ui.blink_max_outnum, ui.close_q, ui.step_cap,
		ui.attack_inset, ui.keep_inset, ui.bodyblock, ui.bb_style, ui.bb_hits, ui.min_move, ui.cursor_radius,
		ui.target_lock_ms, ui.extra_bear, ui.extra_tempest, ui.extra_venge,
		ui.fast_cap, ui.weave_exit, ui.arc, ui.cover_stop, ui.fog_predict, ui.wall_slide, ui.ally_skip_chan,
		ui.obs_safety, ui.dying_creep, ui.clump_enemy, ui.pango_safe, ui.turn_reaim,
		ui.cancel_margin, ui.never_manual, ui.timed_stasis, ui.auto_tp, ui.timed_reincarn,
		ui.atos_sync, ui.protect_team_cc, ui.save_risk, ui.reserve_extra, ui.reflect_safe,
		ui.team_min_allies, ui.item_hp_thresh, ui.rubick_mode,
		ui.dism_rot_hp, ui.dism_rot_off, ui.rot_on_hp, ui.rot_off_hp, ui.flesh_heap_auto,
		ui.badge_ctrl, ui.draw_line,
		ui.draw_range, ui.draw_timed, ui.draw_combo_hud, ui.hide_under_menu,
		ui.upd_mode,
	}
	for i = 1, #sync_widgets do
		if sync_widgets[i] and sync_widgets[i].SetCallback then
			sync_widgets[i]:SetCallback(cb_sync)
		end
	end
end

refresh_disabled()
ui.neutral_items:SetCallback(H.refresh_neutral_order, true)

local script = {}

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dist2d_xy(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

function H.dist2d_sq_xy(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return dx * dx + dy * dy
end

function H.dist2d(a, b)
	if not a or not b then return 999999.0 end
	local dx, dy = a.x - b.x, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

function H.norm2d(dx, dy)
	local len = math.sqrt(dx * dx + dy * dy)
	if len <= 1e-6 then
		return 0.0, 0.0, 0.0
	end
	local inv = 1.0 / len
	return dx * inv, dy * inv, len
end

function H.point_to_ray_2d(px, py, ox, oy, dx, dy)
	local rx, ry = px - ox, py - oy
	local proj_s = rx * dx + ry * dy
	local perp = math.abs(rx * (-dy) + ry * dx)
	return proj_s, perp
end

function H.ray_circle_interval(ox, oy, dx, dy, s_min, s_max, cx, cy, rad)
	if s_max < s_min or rad <= 0.0 then
		return false, 0.0, 0.0
	end
	local s, perp = H.point_to_ray_2d(cx, cy, ox, oy, dx, dy)
	if perp > rad then
		return false, 0.0, 0.0
	end
	local h = math.sqrt(math.max(0.0, rad * rad - perp * perp))
	local lo = math.max(s_min, s - h)
	local hi = math.min(s_max, s + h)
	if lo > hi then
		return false, 0.0, 0.0
	end
	return true, lo, hi
end

function H.angle_diff(a, b)
	local d = (a - b) % (math.pi * 2.0)
	if d > math.pi then
		d = d - math.pi * 2.0
	end
	return d
end

function H.ground_z(x, y, fallback_z)
	if World and type(World.GetGroundZ) == "function" then
		local z = World.GetGroundZ(x, y)
		if type(z) == "number" and z > -8000.0 and z < 8000.0 then
			return z
		end
	end
	return fallback_z or 128.0
end

function H.is_valid_npc(e)
	if not e then return false end
	if Entity and Entity.IsEntity and not Entity.IsEntity(e) then return false end
	if Entity and Entity.IsNPC and not Entity.IsNPC(e) then return false end
	return true
end

function H.is_valid_ability(ab)
	if not ab then return false end
	if Entity and Entity.IsAbility and not Entity.IsAbility(ab) then return false end
	return true
end

function H.trace(tag, msg)
	if not cfg.debug_trace then
		return
	end
	local now = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0.0
	if now - (state.trace_rate_win or -10.0) >= 1.0 then
		state.trace_rate_win = now
		state.trace_rate_count = 0
	end
	local sig = tostring(tag) .. ":" .. tostring(msg)
	if state.last_trace_sig == sig and now-(state.last_trace_at or -10)<0.12 then
		return
	end
	if (tag == "SKIP" or tag == "WAIT") and (state.trace_rate_count or 0) >= 4 then
		return
	end
	state.last_trace_sig = sig
	state.last_trace_at = now
	state.trace_rate_count = (state.trace_rate_count or 0) + 1
	if Log and type(Log.Write) == "function" then
		Log.Write(string.format("[PudgePro][TRACE] t=%.3f %s", now, sig))
	end
end

function H.ensure_render()
	if not R.font_b then
		R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
		R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	end
end

function H.img(path)
	if not path then return nil end
	local h = R.imgs[path]
	if h == nil then
		h = Render.LoadImage and Render.LoadImage(path) or 0
		R.imgs[path] = h
	end
	return h ~= 0 and h or nil
end

function H.text_size(font, sz, txt)
	local k = (font == R.font_b and "b:" or "n:") .. tostring(sz) .. ":" .. tostring(txt)
	local v = R.tsz_cache[k]
	if v then return v end
	if R.tsz_count > 512 then
		R.tsz_cache = {}
		R.tsz_count = 0
	end
	v = Render.TextSize(font, sz, txt)
	R.tsz_cache[k] = v
	R.tsz_count = R.tsz_count + 1
	return v
end

function H.contrast_text(bg, preferred)
	local function linear(v)
		v = v / 255
		return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
	end
	local function luminance(c)
		return linear(c.r) * 0.2126 + linear(c.g) * 0.7152 + linear(c.b) * 0.0722
	end
	local a, b = luminance(bg), luminance(preferred)
	if (math.max(a, b) + 0.05) >= 4.5 * (math.min(a, b) + 0.05) then
		return Color(preferred.r, preferred.g, preferred.b, 255)
	end
	return a >= 0.179 and Color(0, 0, 0, 255) or Color(255, 255, 255, 255)
end

function H.fade(c, amount)
	return Color(c.r, c.g, c.b, math.floor(c.a * amount + 0.5))
end

function H.primary_color()
	local clk = os.clock()
	if R.style_col and clk >= R.style_t and clk - R.style_t < 0.15 then return R.style_col end
	local function read(name, fallback)
		local c = Menu and Menu.Style and Menu.Style(name)
		if c and c.r and c.g and c.b and (not c.a or c.a > 0) then return c end
		return fallback
	end
	local bg = read("main_background", Color(19, 21, 28, 255))
	local surface = read("group_background", bg)
	local ac = read("primary", Color(95, 190, 210, 255))
	local fg = read("active_widgets_text", Color(240, 244, 250, 255))
	R.style_t, R.style_col = clk, ac
	local function alpha(c, mult)
		return Color(c.r,c.g,c.b,math.floor((c.a or 255)*mult+0.5))
	end
	R.badge_bg = alpha(bg,0.92)
	R.badge_fill = alpha(ac,0.16)
	R.badge_edge = alpha(ac,0.58)
	R.badge_off = read("primary_widgets_text", fg)
	R.bg = Color(bg.r, bg.g, bg.b, 248)
	R.surface = Color(surface.r, surface.g, surface.b, 246)
	R.ink = H.contrast_text(R.bg, fg)
	R.subtitle = H.contrast_text(R.bg, read("section_group_text", fg))
	R.surface_ink = H.contrast_text(R.surface, fg)
	R.key_ink = H.contrast_text(R.surface, ac)
	R.button_ink = H.contrast_text(ac, read("primary_widgets_text", fg))
	R.outline = read("outline", H.fade(R.ink, 0.18))
	R.rule = H.fade(R.ink, 0.14)
	R.aim = Color(ac.r, ac.g, ac.b, 225)
	R.faint = Color(ac.r, ac.g, ac.b, 80)
	R.ok = ac
	R.warn = read("primary_widgets_text", fg)
	R.danger = read("healthbar_enemy", ac)
	R.shadow = Color(0, 0, 0, 120)
	R.arrow_shadow = H.fade(H.contrast_text(R.surface_ink, R.shadow), 0.78)
	R.scale = H.clamp((Menu.Scale and Menu.Scale() or 100) / 100, 0.8, 1.6)
	return R.style_col
end

function H.bind_pair_down(bind_w)
	if not bind_w or type(bind_w.IsDown) ~= "function" then
		return false
	end
	if (state.hud.press or (state.upd.card_open and (state.upd.mouse_down or state.upd.sb_drag))) and bind_w.Buttons then
		local key, other = bind_w:Buttons()
		local m1 = Enum.ButtonCode.KEY_MOUSE1
		if key == m1 or other == m1 then
			local alt = (key == m1) and other or key
			if not (alt and alt ~= 0 and alt ~= m1 and Input.IsKeyDown and Input.IsKeyDown(alt)) then
				return false
			end
		end
	end
	local down = bind_w:IsDown() == true
	if state.lifted and state.lifted[bind_w] then
		if not down then state.lifted[bind_w] = nil end
		return false
	end
	return down
end

function H.sync_hero_binds(me)
	local is_hero = cfg.enable and me ~= nil and H.is_valid_npc(me) and NPC.GetUnitName(me) == K.HERO_NAME
	local active = cfg.enable and is_hero
	local editable = cfg.enable and (me == nil or is_hero)
	local sig = (active and 1 or 0) + (editable and 2 or 0)
	if state.binds_hero_sig == sig then return active end
	local function apply(bind, label)
		bind:ShowInBindIsland(false)
		bind:Properties(L(label))
		bind:Disabled(not editable)
		if active then bind:ShowInBindIsland(true) end
	end
	apply(ui.combo_key, "bp_bind_combo_name")
	apply(ui.enemy_key, "bp_bind_enemy_name")
	apply(ui.ally_key, "bp_bind_ally_name")
	state.binds_hero_sig = sig
	return active
end

function H.check_switch_on(w)
	if not w or type(w.Get) ~= "function" then
		return nil
	end
	if type(w.Type) == "function" and Enum.WidgetType and Enum.WidgetType.MenuSwitch then
		if w:Type() ~= Enum.WidgetType.MenuSwitch then
			return nil
		end
	end
	local v = w:Get()
	if type(v) ~= "boolean" then
		return nil
	end
	return v
end

function H.refresh_synergy_warnings()
	if not Menu or type(Menu.Opened) ~= "function" then
		return
	end
	if not Menu.Opened() then
		if state.syn_pudge_on and ui.warn_pudge then
			state.syn_pudge_on = false
			ui.warn_pudge:Visible(false)
		end
		if state.syn_ks_on and ui.warn_ks then
			state.syn_ks_on = false
			ui.warn_ks:Visible(false)
		end
		if state.syn_renewal_on then
			state.syn_renewal_on = false
			ui.renewal:Visible(false)
		end
		return
	end
	local clk = (os and type(os.clock) == "function") and os.clock() or 0.0
	if clk < (state.syn_check_at or 0.0) then
		return
	end
	state.syn_check_at = clk + 0.75
	local wp = false
	local wk = false
	local renewal = false
	if type(Menu.Find) == "function" then
		local p_en = Menu.Find("Heroes", "Hero List", "Pudge", "Main Settings", "Hero Settings", "Enable")
		if H.check_switch_on(p_en) == true then
			wp = true
		end
		local k_en = Menu.Find("General", "Main", "Kill Stealer", "Main", "Main Settings", "Enable")
		if H.check_switch_on(k_en) == true then
			wk = true
		end
		renewal = H.check_switch_on(Menu.Find("General", "Main", "Auto Control Renewal", "Main", "Main Settings", "Enable")) == true
	end
	state.syn_pudge_on = wp
	state.syn_ks_on = wk
	state.syn_renewal_on = renewal
	ui.renewal:Visible(renewal)
	if ui.warn_pudge then
		ui.warn_pudge:Visible(wp)
	end
	if ui.warn_ks then
		ui.warn_ks:Visible(wk)
	end
end

function H.reset_match_state()
	H.clear_entry()
	state.stopped_binds = nil
	state.rot.sent_on_at = nil
	state.shields,state.r_guard=nil,nil
	state.qlog=nil
	state.lifted,state.end_hold=nil,nil
	state.combo.own_step,state.combo.own_r=nil,nil
	state.is_hero_active = false
	state.binds_hero_sig = nil
	state.last_sim_tick = nil
	state.walk_x, state.walk_y, state.walk_vx, state.walk_vy, state.walk_at = nil, nil, 0, 0, nil
	state.last_sim_now = nil
	state.hero_list, state.obstacle_list = nil, nil
	state.hud.timers, state.hud.timer_count = {}, 0
	state.hud.q_range = nil
	state.last_game_time = nil
	state.last_user_input_at = -10.0
	state.last_trace_at,state.last_trace_sig,state.trace_rate_win,state.trace_rate_count = nil,nil,nil,0
	state.last_order_at = -10.0
	state.trackers = {}
	state.tp_particles = {}
	state.recent_tps = {}
	state.reincarn = {}
	state.reincarn_by_pidx = {}
	state.dash_particles = {}
	state.dying_proj = {}
	state.dying_handles = {}
	state.linear_atos = {}
	state.edge_mem = {}
	state.pending_cast = { active = false }
	state.active_cast = { in_phase = false }
	state.last_sol = nil
	state.enemy_was_down = false
	state.ally_was_down = false
	state.combo_was_down = false
	state.hold_start_t = 0
	state.hold_mode = nil
	state.self_settle_until = 0
	state.manual_hook_until = 0
	state.manual_pause_until = 0
	state.last_pudge_x = nil
	state.last_pudge_y = nil
	state.last_cast_time = -10
	state.last_trace_sig = nil
	state.last_trace_at = -10
	state.trace_rate_count = 0
	state.trace_rate_win = -10
	state.last_cleanup_t = -10
	state.tree_cache.t = -99
	state.tree_cache.count = 0
	state.tower_list = nil
	state.combo.target = nil
	state.combo.lock_until = 0
	state.combo.blink_pending = nil
	state.combo.blink_preview = nil
	state.combo.break_pending = nil
	state.combo.pulled = nil
	state.combo.intent, state.combo.intercept, state.combo.r_ack_until = nil, nil, nil
	state.combo.control_target, state.combo.control_until = nil, nil
	state.combo.pull_step_pos = nil
	state.combo.atk_windup_until = 0
	state.combo.atk_next_t = 0
	state.combo.atk_release_t, state.combo.last_goal_x = nil, nil
	state.combo.last_move_t = -10
	state.combo.last_item_t = -10
	state.combo.neutral_id = nil
	state.combo.neutral_scan_at = 0
	state.combo.neutral_pending = nil
	state.combo.item_retry = nil
	state.combo.r_target, state.combo.r_ack_until, state.combo.r_active = nil, nil, nil
	state.hud.aim_until, state.hud.focus = 0, nil
	state.hud.inventory, state.hud.motion = nil, nil
	state.last_hook_was_manual = false
	state.combo.invis_fade_t = -10
	state.combo.was_invis = false
	state.combo.hold_after_invis = false
	state.rot.owned = false
	state.rot.manual = false
	state.rot.manual_sent_at = nil
	state.rot.init_checked = false
	state.rot.pending_state = nil
	state.rot.pending_until = 0
	state.rot.reason = nil
	state.rot.flick_off_due = false
	state.rot.flick_off_at = 0
	state.rot.flick_on_due = false
	state.rot.flick_on_at = 0
	state.rot.flick_restore_on = false
	state.rubick.hero = nil
	state.rubick.checked = false
	state.rubick.last_stealable = nil
	state.rubick.last_cast_t = -10
	state.rubick.alert_until = -10
	state.rubick.last_flick_t = -10
	state.rubick.confirmed = false
	state.rubick.hook_cd_prev = nil
	state.rubick.r_cd_prev = nil
	state.rubick.prot_hook_t = -10
	state.rubick.prot_hook_cd_end = nil
	state.rubick.prot_r_t = -10
	state.rubick.prot_r_cd_end = nil
	state.review, state.review_menu_at, state.combo.opener_target, state.combo.cancel_held=nil,nil,nil,nil
	state.combo.last_heap_t, state.rot.last_toggle_t, state.combo.neutral_retry = nil, nil, nil
	state.combo.entry_walk, state.combo.item_phase, state.combo.r_phase, state.combo.r_sent = nil, nil, nil, nil
	state.combo.r_channel, state.combo.r_phase_at, state.combo.q_end = nil, nil, nil
	state.combo.follow_mod, state.combo.follow_unit, state.combo.channel_start, state.rot.channel_ended = nil,nil,nil,nil
	state.combo.phase_seen, state.combo.last_external_t,state.combo.trace_modules = nil,nil,nil
	state.combo.last_foreign, state.combo.heap_balance, state.combo.heap_commit_until = nil, nil, nil
	state.hud.press, R.hud_helpers = nil, nil
	state.hud.button_down, state.hud.phys_seen = nil, nil
	R.cached_lib, R.hud_retry = nil, nil
	state.hud.timer_txt = {}
	R.tsz_cache = {}
	R.tsz_count = 0
	H.sync_hero_binds(nil)
end

function H.get_latencies()
	local out_lat = 0.03
	local in_lat = 0.03
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local ol = NetChannel.GetAvgLatency(Enum.Flow.FLOW_OUTGOING)
		local il = NetChannel.GetAvgLatency(Enum.Flow.FLOW_INCOMING)
		if type(ol) == "number" and ol >= 0.0 then
			out_lat = H.clamp(ol, 0.005, 0.25)
		end
		if type(il) == "number" and il >= 0.0 then
			in_lat = H.clamp(il, 0.005, 0.25)
		end
	end
	local tick_dt = 0.0333
	if GlobalVars and type(GlobalVars.GetIntervalPerTick) == "function" then
		local iv = GlobalVars.GetIntervalPerTick()
		if type(iv) == "number" and iv > 0.005 and iv < 0.2 then
			tick_dt = iv
		end
	end
	return out_lat, in_lat, tick_dt
end

function H.calc_turn_time(me, ax, ay, az)
	if NPC.GetTimeToFacePosition then
		R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = ax, ay, az
		local t = NPC.GetTimeToFacePosition(me, R.tmp_vec)
		if type(t) == "number" and t >= 0.0 and t < 3.0 then
			return t
		end
	end
	local px, py = Entity.GetAbsOriginXYZ(me)
	local _, yaw_deg = Entity.GetRotationPYR(me)
	if not px or not yaw_deg then
		return 0.0
	end
	local cur_rad = yaw_deg * (math.pi / 180.0)
	local tgt_rad = math.atan(ay - py, ax - px)
	local diff = math.abs(H.angle_diff(tgt_rad, cur_rad))
	local tr = (NPC.GetTurnRate and NPC.GetTurnRate(me)) or K.PUDGE_TURN_RATE_DEF
	if not tr or tr <= 0.1 then
		tr = K.PUDGE_TURN_RATE_DEF
	end
	return diff / (tr * 30.0)
end

function H.cast_reach(me, ab, base)
	local raw = Ability.GetCastRange(ab)
	local bonus = (NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
	if type(raw) ~= "number" or raw < 1 or math.abs(raw - base) < 0.5 or (base == K.HOOK_RANGE_DEF + 100 and raw == K.HOOK_RANGE_DEF) then return base + bonus end
	return raw
end

function H.get_hook_params(me, hook_ab)
	local spd = Ability.GetLevelSpecialValueFor(hook_ab, "hook_speed")
	if type(spd) ~= "number" or spd < 100.0 then
		spd = K.HOOK_SPEED_DEF
	end
	local width = Ability.GetLevelSpecialValueFor(hook_ab, "hook_width")
	if type(width) ~= "number" or width < 20.0 then
		width = K.HOOK_WIDTH_DEF
	end
	local cp = Ability.GetCastPoint(hook_ab, true)
	if type(cp) ~= "number" or cp <= 0.01 then
		cp = K.HOOK_CAST_POINT_DEF
	end
	local base = K.HOOK_RANGE_DEF + (NPC.HasShard(me) and 100.0 or 0.0)
	return spd, width, cp, H.cast_reach(me, hook_ab, base)
end

function H.get_hull(unit)
	if NPC.GetHullRadius then
		local h = NPC.GetHullRadius(unit)
		if type(h) == "number" and h >= 4.0 and h <= 80.0 then
			return h
		end
	end
	return K.HERO_HULL_DEF
end

function H.has_debuff_immune(unit)
	return NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
		or NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
end

function H.is_invuln_or_out(unit)
	return NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
		or NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
end

function H.is_unit_invisible(unit)
	if not unit then return false end
	if NPC.HasState and Enum.ModifierState.MODIFIER_STATE_INVISIBLE then
		return NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_INVISIBLE) == true
	end
	return false
end

function H.is_dodger_mining(me)
	local ds = DODGER_SLEEPS
	if type(ds) == "table" and type(ds.is_destroying_mine) == "function" then
		if ds.is_destroying_mine(me) == true then
			return true
		end
	end
	return false
end

function H.is_channelling_any(unit)
	if not unit then return false end
	local xh = XHelpers and XHelpers.XNPC
	if xh and type(xh.IsChannellingAbilityOrItem) == "function" then
		if xh:IsChannellingAbilityOrItem(unit) == true then
			return true
		end
	end
	if NPC.IsChannellingAbility and NPC.IsChannellingAbility(unit) then
		return true
	end
	if NPC.HasModifier(unit, "modifier_teleporting") then
		return true
	end
	return false
end

function H.is_pudge_busy_synergy(me, hook_ab, now)
	if H.is_dodger_mining(me) then
		return true, "DODGER_MINE"
	end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_COMMAND_RESTRICTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_NIGHTMARED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_TAUNTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_FEARED)
	then
		return true, "DISABLED"
	end
	if H.is_channelling_any(me) or NPC.HasModifier(me, "modifier_pudge_dismember") then
		return true, "CHANNELLING"
	end
	local dism = NPC.GetAbility(me, "pudge_dismember")
	if dism and Ability.IsInAbilityPhase(dism) then
		return true, "DISMEMBER_PHASE"
	end
	if NPC.HasModifier(me, "modifier_pudge_meat_hook") or NPC.HasModifier(me, "modifier_pudge_meat_hook_followthrough") then
		return true, "HOOK_DRAG"
	end
	if now < (state.self_settle_until or 0.0) or NPC.HasAnyModifier(me, K.SELF_SLIDE_MODS) then
		return true, "SELF_SETTLE"
	end
	if now < (state.manual_hook_until or 0.0) then
		return true, "MANUAL_Q"
	end
	if hook_ab and Ability.IsInAbilityPhase(hook_ab) then
		return true, "IN_PHASE"
	end
	if state.pending_cast and state.pending_cast.active then
		return true, "PENDING_CAST"
	end
	return false, nil
end

function H.issue_hook_cast(hook_ab, ax, ay, az)
	state.combo.own_step=nil
	Ability.CastPosition(hook_ab, Vector(ax, ay, az), false, false, true, K.ORDER_ID, false)
	state.last_hook_was_manual = false
	state.last_order_at = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0.0
end

function H.issue_stop(me)
	local pl = Players and Players.GetLocal and Players.GetLocal() or nil
	if pl and Player and Player.PrepareUnitOrders then
		Player.PrepareUnitOrders(
			pl,
			Enum.UnitOrder.DOTA_UNIT_ORDER_STOP,
			nil,
			Vector(0.0, 0.0, 0.0),
			nil,
			Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
			me,
			false,
			false,
			false,
			true,
			K.ORDER_ID
		)
		state.last_order_at = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0.0
		return true
	end
	return false
end

function H.hook_lethal_to_pango(me, hook_ab, target)
	if not hook_ab or not target then return false end
	if NPC.IsKillable and not NPC.IsKillable(target) then return false end
	if NPC.HasAegis and NPC.HasAegis(target) then return false end
	local lvl = Ability.GetLevel(hook_ab) or 0
	if lvl <= 0 then return false end
	local base_dmg = Ability.GetLevelSpecialValueFor(hook_ab, "damage")
	if type(base_dmg) ~= "number" or base_dmg <= 0.0 then
		local t_dmg = { 150.0, 220.0, 290.0, 360.0 }
		base_dmg = t_dmg[lvl] or 150.0
	end
	local amp = (NPC.GetBaseSpellAmp and NPC.GetBaseSpellAmp(me)) or 0.0
	if Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE then
		local mf = Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE
		local bonus_amp = (NPC.GetModifierPropertyHighest and NPC.GetModifierPropertyHighest(me, mf))
			or (NPC.GetModifierProperty and NPC.GetModifierProperty(me, mf)) or 0.0
		if type(bonus_amp) == "number" then
			amp = amp + bonus_amp
		end
	end
	local dmg = base_dmg * (1.0 + amp * 0.01)
	local hp = (Entity.GetHealth(target) or 9999)
	local bar = NPC.GetBarriers and NPC.GetBarriers(target)
	local all_bar = (bar and bar.all and bar.all.current) or 0.0
	return dmg > (hp + all_bar + 25.0)
end

function H.is_pango_unsafe(me, hook_ab, target, tr)
	if not cfg.pango_safe then
		return false
	end
	local is_rolling = (tr and tr.pango_rolling == true) or NPC.HasModifier(target, "modifier_pangolier_gyroshell")
	if not is_rolling then
		return false
	end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE) then
		return false
	end
	if H.hook_lethal_to_pango(me, hook_ab, target) then
		return false
	end
	return true
end

function H.find_dash_cp(u_idx, mname, want_cp0, now, pos_x, pos_y)
	local dps = state.dash_particles
	if not dps then return nil, nil end
	local best_t = -1.0
	local bx, by = nil, nil
	for _, dp in pairs(dps) do
		local ct = dp.created_t or 0.0
		if dp.owner_idx == u_idx and (now - ct) <= 4.5 and (not mname or dp.kind == mname) and ct >= best_t then
			if want_cp0 then
				if mname == "GLIMPSE" and dp.has_cp1 then
					if H.dist2d_sq_xy(pos_x, pos_y, dp.cp1_x, dp.cp1_y) <= (3200.0 * 3200.0) then
						best_t, bx, by = ct, dp.cp1_x, dp.cp1_y
					end
				elseif dp.has_cp0 then
					best_t, bx, by = ct, dp.cp0_x, dp.cp0_y
				end
			elseif dp.has_cp1 then
				if H.dist2d_sq_xy(pos_x, pos_y, dp.cp1_x, dp.cp1_y) <= (3200.0 * 3200.0) then
					best_t, bx, by = ct, dp.cp1_x, dp.cp1_y
				end
			end
		end
	end
	return bx, by
end

function H.resolve_forced_vec(h, tr, mod, mname, spec, rem, now, hx, hy, yaw_rad, die)
	local kind = spec.kind
	local created = Modifier.GetCreationTime(mod) or now
	local el = math.max(0.0, now - created)
	local dur = (die > created) and (die - created) or (spec.def_dur or 0.50)
	local rem_dur = (rem > 0.01) and rem or math.max(0.02, dur - el)
	local raw_spd = (tr and tr.raw_spd) or 0.0
	local rvx = (tr and tr.vx) or 0.0
	local rvy = (tr and tr.vy) or 0.0
	local ox = (tr and tr.dash_origin_x) or hx
	local oy = (tr and tr.dash_origin_y) or hy
	local traveled = H.dist2d_xy(hx, hy, ox, oy)

	if el >= 0.11 and raw_spd < 30.0 and kind ~= "GYROSHELL" and kind ~= "LASSO_TOW" then
		return false, 0.0, 0.0, 0.0, 0.0, false
	end

	local fx, fy = math.cos(yaw_rad), math.sin(yaw_rad)
	local spd = spec.speed or 800.0
	local max_rem_d = math.max(0.0, (spec.max_dist or 1200.0) - traveled)
	local caster = Modifier.GetCaster(mod)
	local cx, cy = nil, nil
	if caster and H.is_valid_npc(caster) then
		cx, cy = Entity.GetAbsOriginXYZ(caster)
	end

	if kind == "SKEWER" then
		local sk_unit = (caster and H.is_valid_npc(caster)) and caster or h
		local _, syaw = Entity.GetRotationPYR(sk_unit)
		local srad = (syaw or 0.0) * (math.pi / 180.0)
		fx, fy = math.cos(srad), math.sin(srad)
		if raw_spd > 320.0 then
			local vnx, vny = H.norm2d(rvx, rvy)
			if (vnx * fx + vny * fy) > 0.60 then
				fx, fy = vnx, vny
			end
		end
		local sk_ab = NPC.GetAbility(sk_unit, "magnataur_skewer")
		if sk_ab and (Ability.GetLevel(sk_ab) or 0) >= 1 then
			local kvs = Ability.GetLevelSpecialValueFor(sk_ab, "skewer_speed")
			if type(kvs) == "number" and kvs >= 500.0 then
				spd = kvs
			end
		end
		max_rem_d = spd * rem_dur
	elseif kind == "SB_CHARGE" then
		local live_ms = NPC.GetMoveSpeed(h) or 650.0
		spd = math.max(live_ms, raw_spd > 300.0 and raw_spd or 650.0)
		if raw_spd > 120.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
		rem_dur = math.min(rem_dur, 4.0)
		max_rem_d = spd * rem_dur
	elseif kind == "FORCE_SELF" then
		if raw_spd > 450.0 then
			local vnx, vny = H.norm2d(rvx, rvy)
			if (vnx * fx + vny * fy) > 0.45 then
				fx, fy = vnx, vny
			end
		end
		max_rem_d = spd * rem_dur
	elseif kind == "PIKE_THRUST" then
		if raw_spd >= 280.0 then
			fx, fy = H.norm2d(rvx, rvy)
		elseif cx and caster ~= h then
			fx, fy = H.norm2d(hx - cx, hy - cy)
		else
			fx, fy = -fx, -fy
		end
		max_rem_d = spd * rem_dur
	elseif kind == "HARPOON" then
		if cx and caster ~= h then
			local hdx, hdy, hd = H.norm2d(cx - hx, cy - hy)
			fx, fy = hdx, hdy
			local pull_d = H.clamp(hd * (spec.pull_pct or 0.35), spec.min_dist or 100.0, spec.max_dist or 1000.0)
			max_rem_d = math.max(0.0, pull_d - traveled)
			rem_dur = math.min(rem_dur, math.max(0.02, max_rem_d / spd))
		elseif raw_spd > 200.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
	elseif kind == "GYROSHELL" then
		if NPC.HasModifier(h, "modifier_pangolier_rollup") then
			return false, 0.0, 0.0, 0.0, 0.0, false
		end
		spd = math.max(550.0, NPC.GetMoveSpeed(h) or 550.0)
		rem_dur = math.min(rem_dur, 4.0)
		max_rem_d = spd * rem_dur
	elseif kind == "SWASHBUCKLE" then
		if NPC.HasModifier(h, "modifier_pangolier_swashbuckle_attack") and raw_spd < 80.0 then
			return false, 0.0, 0.0, 0.0, 0.0, false
		end
		if raw_spd > 350.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
	elseif kind == "ROLLING_BOULDER" then
		local fast = (raw_spd > 1250.0)
		spd = fast and 1600.0 or 1000.0
		local tot = fast and 1600.0 or 800.0
		max_rem_d = math.max(0.0, tot - traveled)
		if raw_spd > 180.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
		rem_dur = math.min(rem_dur, math.max(0.02, max_rem_d / spd))
	elseif kind == "SLARK_POUNCE" then
		local tot = NPC.HasScepter(h) and (spec.scepter_dist or 900.0) or (spec.max_dist or 700.0)
		spd = tot / math.max(0.25, dur)
		max_rem_d = math.max(0.0, tot - traveled)
		rem_dur = math.min(rem_dur, math.max(0.02, max_rem_d / spd))
	elseif kind == "MARS_SPEAR" then
		if raw_spd > 350.0 then
			fx, fy = H.norm2d(rvx, rvy)
		elseif caster and H.is_valid_npc(caster) then
			local _, cyaw = Entity.GetRotationPYR(caster)
			local crad = (cyaw or 0.0) * (math.pi / 180.0)
			fx, fy = math.cos(crad), math.sin(crad)
		end
		max_rem_d = math.max(0.0, (spec.max_dist or 1200.0) - spd * el)
		rem_dur = math.min(rem_dur, math.max(0.02, max_rem_d / spd))
	elseif kind == "TO_CASTER" then
		if cx and caster ~= h then
			local tdx, tdy, td = H.norm2d(cx - hx, cy - hy)
			fx, fy = tdx, tdy
			max_rem_d = math.min(max_rem_d, math.max(0.0, td - 60.0))
			rem_dur = math.min(rem_dur, math.max(0.02, max_rem_d / spd))
		else
			return false, 0.0, 0.0, 0.0, 0.0, false
		end
	elseif kind == "LASSO_TOW" then
		if cx and caster ~= h then
			local ctr = state.trackers[Entity.GetIndex(caster)]
			if ctr and (ctr.spd or 0.0) > 20.0 then
				return true, ctr.svx, ctr.svy, ctr.spd, rem_dur, false
			end
		end
		return false, 0.0, 0.0, 0.0, 0.0, false
	elseif kind == "PARTICLE_OR_VEL" then
		local cp1x, cp1y = H.find_dash_cp(Entity.GetIndex(h), mname, false, now, hx, hy)
		if cp1x and cp1y then
			local pdx, pdy, pd = H.norm2d(cp1x - hx, cp1y - hy)
			if pd > 25.0 then
				fx, fy = pdx, pdy
				max_rem_d = pd
				rem_dur = math.min(rem_dur, math.max(0.02, pd / spd))
			end
		elseif raw_spd > 200.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
	elseif kind == "ICARUS_DIVE" then
		if raw_spd > 200.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
		rem_dur = math.min(rem_dur, 0.35)
		max_rem_d = spd * rem_dur
	elseif kind == "LINEAR_VEL_OR_YAW" or kind == "KNOCKBACK" then
		if raw_spd > 180.0 then
			fx, fy = H.norm2d(rvx, rvy)
		end
	end

	if kind ~= "SB_CHARGE" and kind ~= "GYROSHELL" then
		rem_dur = math.min(rem_dur, math.max(0.0, max_rem_d / math.max(100.0, spd)))
	end
	if rem_dur <= 0.015 or (fx == 0.0 and fy == 0.0) then
		return false, 0.0, 0.0, 0.0, 0.0, false
	end
	return true, fx * spd, fy * spd, spd, rem_dur, (spec.free_path == true)
end

function H.refresh_unit_mods(h, tr, now, hx, hy, yaw_rad)
	tr.mod_dirty = false
	tr.mod_scan_t = now
	tr.stasis = nil
	tr.snap = nil
	tr.forced = nil
	tr.inst_invuln_until = 0.0
	tr.has_free_path = false
	tr.pango_rolling = false
	tr.ally_prio_cc = false
	tr.protect_team_cc_until = 0.0
	tr.tp_depart_until = 0.0
	tr.def_aeon = false

	local me = Heroes.GetLocal()
	local mods = NPC.GetModifiers(h)
	if mods then
		local best_stasis_rem = 0.0
		for i = 1, #mods do
			local mod = mods[i]
			if mod then
				local mname = Modifier.GetName(mod)
				local st = K.STASIS_MODS[mname]
				local sn = K.SNAP_MODS[mname]
				local fm = K.FORCED_MODS[mname]
				local die = 0.0
				if st or sn or fm or mname == "modifier_teleporting" or K.INSTANT_INVULN_MODS[mname] or K.PROTECT_TEAM_CC_MODS[mname] then
					die = Modifier.GetDieTime(mod) or 0.0
				end
				local rem = die > now and die-now or 0.0
				if st and die > now and rem > best_stasis_rem then
					best_stasis_rem = rem
					tr.stasis = {
						name = mname,
						label = st.label,
						die_time = die,
						drift = st.drift == true,
						early_exit = st.early_exit == true,
					}
				end

				if sn and die > now then
					local ax, ay = H.find_dash_cp(tr.idx, sn, true, now, hx, hy)
					if ax and ay then
						tr.snap = { name = mname, kind = sn, die_time = die, x = ax, y = ay }
					end
				end

				if fm then
					local ok, fvx, fvy, fspd, frem, ffree = H.resolve_forced_vec(h, tr, mod, mname, fm, rem, now, hx, hy, yaw_rad, die)
					if ok then
						tr.forced = {
							name = mname,
							kind = fm.kind,
							vx = fvx,
							vy = fvy,
							spd = fspd,
							end_time = now + frem,
							free_path = ffree,
						}
					end
				end

				if mname == "modifier_teleporting" and die > now then
					if die > tr.tp_depart_until then
						tr.tp_depart_until = die
					end
				end
				if K.FREE_PATH_MODS[mname] then
					tr.has_free_path = true
				end
				if mname == "modifier_pangolier_gyroshell" then
					tr.pango_rolling = true
				end
				if K.INSTANT_INVULN_MODS[mname] then
					local inv_end = (die > now) and die or (now + (H.is_invuln_or_out(h) and 2.0 or 0.25))
					if inv_end > tr.inst_invuln_until then
						tr.inst_invuln_until = inv_end
					end
				end
				if K.ALLY_PRIORITY_CC_MODS[mname] then
					tr.ally_prio_cc = true
				end
				if K.PROTECT_TEAM_CC_MODS[mname] and me then
					local mc = Modifier.GetCaster(mod)
					if mc and H.is_valid_npc(mc) and Entity.IsSameTeam(me, mc) and not Entity.IsSameTeam(me, h) then
						local cc_end = (die > now) and die or (now + 0.5)
						if cc_end > tr.protect_team_cc_until then
							tr.protect_team_cc_until = cc_end
						end
					end
				end
				if mname == "modifier_item_aeon_disk_buff" then tr.def_aeon = true end
			end
		end
	end

	local cc_dur, hex_dur, stun_dur = 0.0, 0.0, 0.0
	if NPC.GetStatesDuration then
		local sd = NPC.GetStatesDuration(h, K.CC_LOCK_STATES, true)
		if type(sd) == "table" then
			local st = Enum.ModifierState
			stun_dur = math.max(tonumber(sd[st.MODIFIER_STATE_STUNNED]) or 0, tonumber(sd[st.MODIFIER_STATE_FROZEN]) or 0)
			cc_dur = math.max(stun_dur, tonumber(sd[st.MODIFIER_STATE_ROOTED]) or 0)
			hex_dur = tonumber(sd[st.MODIFIER_STATE_HEXED]) or 0
		end
	end
	tr.disable_until = now + math.max(stun_dur, hex_dur)
	tr.immobile_until = now + cc_dur
	if cc_dur <= 0.01 then
		if NPC.IsStunned(h)
			or NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_STUNNED)
			or NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_ROOTED)
			or NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_FROZEN)
		then
			cc_dur = 0.45
		end
	end
	if hex_dur <= 0.01 and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_HEXED) then
		hex_dur = 0.45
	end
	tr.hard_cc_until = (cc_dur > 0.01) and (now + cc_dur) or 0.0
	tr.hex_until = (hex_dur > 0.01) and (now + hex_dur) or 0.0
end

function H.refit_reversal(tr,now,dt,vx,vy,raw_s,rev)
	local sample=tr.reversal
	tr.reversal=nil
	if tr.forced or tr.stasis or dt>0.10 or raw_s<150 or raw_s>650 then return end
	if sample and now>sample.t and now-sample.t<=0.10 and raw_s>=0.75*sample.speed and raw_s<=1.25*sample.speed
		and sample.vx*vx+sample.vy*vy>=0.92*sample.speed*raw_s then
		tr.svx,tr.svy=(sample.vx+vx)*0.5,(sample.vy+vy)*0.5
		return true
	end
	if rev and tr.spd>=120 and tr.spd<=650 then tr.reversal={t=now,vx=vx,vy=vy,speed=raw_s} end
	return false
end

function H.record_motion(tr,x,y,now)
	local z=tr.motion
	if not z then
		z={x={},y={},t={},i=0,n=0}
		tr.motion=z
	end
	if z.n>0 then
		local dt=now-z.t[z.i]
		if dt>0.20 or dt<0 or H.dist2d_sq_xy(x,y,z.x[z.i],z.y[z.i])>(dt*700+16)^2 then
			z.n=0
		elseif dt<0.05 then
			return
		end
	end
	local j=z.i%104+1
	z.x[j],z.y[j],z.t[j]=x,y,now
	z.i,z.n=j,math.min(104,z.n+1)
end

function H.motion_at(z,t)
	local j=z.i
	if z.n<2 or t>z.t[j] then return end
	for _=2,z.n do
		local k=(j+102)%104+1
		if z.t[k]<=t then
			local f=(t-z.t[k])/(z.t[j]-z.t[k])
			return z.x[k]+f*(z.x[j]-z.x[k]),z.y[k]+f*(z.y[j]-z.y[k])
		end
		j=k
	end
end

function H.repeating_path(z,now,tx,ty,period,tolerance)
	local x,y=H.motion_at(z,now-period)
	if not x or H.dist2d_sq_xy(tx,ty,x,y)>tolerance*tolerance then return false end
	for i=1,3 do
		local t=now-i*0.15
		local ax,ay=H.motion_at(z,t)
		local bx,by=H.motion_at(z,t-period)
		if not ax or not bx or H.dist2d_sq_xy(ax,ay,bx,by)>tolerance*tolerance then return false end
	end
	return true
end

function H.rhythm_point(m,now,px,py,delay,spd)
	local t=m.tof
	local x,y
	for _=1,3 do
		x,y=H.motion_at(m.z,now+t-m.period)
		if not x then return end
		t=delay+math.max(0,H.dist2d_xy(px,py,x,y)-K.HOOK_START_OFFSET)/spd
	end
	return x,y,t
end

function H.exit_window(m,px,py,tx,ty,now,launch,spd,radius)
	local z,leg=m.z,m.leg
	if not z or not leg or leg<0.24 or m.far-m.near>42 or radius<85 or now-z.t[z.i]>0.085 then return end
	local nx,ny=m.dx,m.dy
	local side=nx*(ty-py)-ny*(tx-px)
	local j,rt,last=z.i,now,side
	local peak,far,n=0,m.far,0
	for i=1,z.n do
		local t=z.t[j]
		if now-t>4.25*leg then break end
		local dt=rt-t
		local ux,uy=z.x[j]-px,z.y[j]-py
		local y,d=nx*uy-ny*ux,nx*ux+ny*uy
		if dt>0.105 or d<200 or math.abs(d-m.dist)>32 then return end
		if dt>0.012 then peak=math.max(peak,math.abs(last-y)/dt) end
		n,far,rt,last=i,math.max(far,d),t,y
		j=(j+102)%104+1
	end
	if n<12 or now-rt<3.8*leg or peak<100 or peak>640 then return end
	local low,high=side,side
	j,rt,last=z.i,now,side
	for i=1,n do
		local t=z.t[j]
		local y=nx*(z.y[j]-py)-ny*(z.x[j]-px)
		local mid,half=(last+y)*0.5,peak*(rt-t)*0.5
		low,high=math.min(low,mid-half),math.max(high,mid+half)
		rt,last=t,y
		j=(j+102)%104+1
	end
	local period=2*(high-low)/peak
	local at=now+launch-period
	if math.abs(period-2*leg)>0.085 or at+0.05>z.t[z.i] then return end
	local x,y=H.motion_at(z,at)
	local ax,ay=H.motion_at(z,at-0.045)
	local bx,by=H.motion_at(z,at+0.045)
	local oldx,oldy=H.motion_at(z,at-period)
	if not x or not ax or not bx or not oldx or H.dist2d_sq_xy(oldx,oldy,x,y)>10^2 then return end
	local vx,vy=(bx-ax)/0.09,(by-ay)/0.09
	local cross,along=nx*vy-ny*vx,nx*vx+ny*vy
	if math.abs(cross)<0.88*peak or math.abs(cross)>peak+5 or math.abs(along)>0.20*math.abs(cross) then return end
	local depth=nx*(x-px)+ny*(y-py)
	local travel=(depth-K.HOOK_START_OFFSET)/(spd-along)
	local dest=nx*(y-py)-ny*(x-px)+cross*travel
	local need=math.abs(dest)-(radius-10)
	if need<=0 or not H.repeating_path(z,now,tx,ty,period,12) then return end
	local pad=math.min(radius-2,(cfg.cancel_margin or 112)+10)
	local lo,hi=(high-pad)/far,(low+pad)/far
	if lo>0 or hi<0 then return end
	local slope=H.clamp((dest<0 and -1 or 1)*(need+4)/depth,lo,hi)
	if math.abs(slope)*m.dist<2 or math.abs(dest-slope*depth)>radius+9 then return end
	local reverse=2*(cross<0 and low or high)-dest
	if math.abs(reverse-slope*depth)>pad-4 then return end
	local dx,dy=H.norm2d(nx-ny*slope,ny+nx*slope)
	return dx,dy,slope*m.dist,math.max(high-slope*far,slope*far-low)
end

function H.weave_fit(z,px,py,tx,ty,now,reach,radius,launch,spd)
	if z.n<9 then return end
	local nx,ny,d=H.norm2d(tx-px,ty-py)
	local lo,hi,lt,ht,sign=0,0,now,now,0
	local a,b,ta,tb,tc
	local near,far=d,d
	local threshold=math.max(15,math.min(24,radius*0.15))
	local j=z.i
	for _=1,z.n do
		local t=z.t[j]
		if now-t>5.2 then break end
		local rx,ry=z.x[j]-px,z.y[j]-py
		local side,depth=nx*ry-ny*rx,nx*rx+ny*ry
		near,far=math.min(near,depth),math.max(far,depth)
		if far-near>260 or near<260 or far>reach then return end
		if side<lo then lo,lt=side,t end
		if side>hi then hi,ht=side,t end
		local value,stamp
		if sign==0 then
			if hi-lo>=threshold then sign=ht<lt and 1 or -1 end
		elseif sign==1 and hi-side>=threshold then
			value,stamp=hi,ht
			sign,lo,lt=-1,side,t
		elseif sign==-1 and side-lo>=threshold then
			value,stamp=lo,lt
			sign,hi,ht=1,side,t
		end
		if value then
			if not a then
				a,ta=value,stamp
			elseif not b then
				b,tb=value,stamp
			elseif tc then
				local leg1,leg2,leg3=ta-tb,tb-tc,tc-stamp
				local period=((ta-tc)+(tb-stamp))*0.5
				local tof=launch+math.max(0,d-K.HOOK_START_OFFSET)/spd
				if math.abs(b-value)>20 or math.min(leg1,leg2,leg3)<0.40
					or math.max(leg1,leg2,leg3)-math.min(leg1,leg2,leg3)>0.115
					or period<tof+0.22 or now-ta>leg1+0.09 or far-near>125
					or not H.repeating_path(z,now,tx,ty,period,28) then return end
				return {kind="RHYTHM",z=z,period=period,tof=tof}
			else
				local leg1,leg2=ta-tb,tb-stamp
				local span=math.abs(a-b)
				if math.min(leg1,leg2)<0.14 or math.max(leg1,leg2)>2.0 or now-ta>math.min(2.0,1.4*leg1+0.12)
					or span<40 or math.abs(b-value)<40 or math.abs(a-value)>math.min(40,span*0.34)
					or (a-b)*(value-b)<=0 then return end
				local low,high=math.min(a,b,value),math.max(a,b,value)
				if low>12 or high< -12 then return end
				local mid=(low+high)*0.5
				local depth_mid=(near+far)*0.5
				local width=(high-low)*0.5+math.abs(mid)*(far-near)/(2*depth_mid)+10
				if width>radius-12 then
					if span<185 or span>410 or math.abs(a-value)>20 then return end
					tc=stamp
				else
					local leg=(leg1+leg2)*0.5
					if math.abs(leg1-leg2)<math.max(0.08,leg*0.16) and math.abs(a-value)<22 then
						local phase=((now-ta+launch)/leg)%2
						local y=a+(b-a)*(1-math.abs(phase-1))
						local v=(phase<1 and b-a or a-b)/leg
						local end_y=y+v*math.max(0,depth_mid-K.HOOK_START_OFFSET)/spd
						local slack=math.min(span*0.30,(radius-width-6)*depth_mid/far)
						local delta=end_y-mid
						local need=math.abs(delta)-(radius-12)
						local oldest=z.i%104+1
						if z.n<104 then oldest=1 end
						if need>0 and need<=slack+18 and slack>0 and now-z.t[oldest]>=4*leg then
							local bias=(delta>0 and 1 or -1)*math.min(slack,need+8)
							mid=mid+bias
							width=width+math.abs(bias)*far/depth_mid
						end
					end
					local dx,dy=H.norm2d(nx*depth_mid-ny*mid,ny*depth_mid+nx*mid)
					return {kind="WEAVE",dx=dx,dy=dy,dist=depth_mid,near=near,far=far,band=width,z=z,leg=math.abs(leg1-leg2)<0.09 and leg or nil}
				end
			end
		end
		j=(j+102)%104+1
	end
end

function H.arc_fit(z,tx,ty,now)
	if z.n<7 then return end
	local x,y,t,j=tx,ty,now,z.i
	local vx,vy,dt,speed,rate
	local last_x,last_y,last_dt
	for _=1,z.n do
		local span=t-z.t[j]
		if span>=0.135 then
			if span>0.245 then return end
			local ux,uy=(x-z.x[j])/span,(y-z.y[j])/span
			local s=math.sqrt(ux*ux+uy*uy)
			if s<135 or s>600 then return end
			if not vx then
				last_x,last_y,last_dt=ux,uy,span
			else
				if math.abs(s-speed)>0.16*speed then return end
				local w=2*math.atan(ux*vy-uy*vx,ux*vx+uy*vy)/(dt+span)
				if math.abs(w)<0.75 or math.abs(w)>4.4 then return end
				if rate then
					if math.abs(w-rate)>0.32*math.abs(rate) then return end
					w=(w+rate)*0.5
					local half=0.5*w*last_dt
					local c,sn=math.cos(half),math.sin(half)
					local k=half/sn
					return {kind="ARC",omega=w,vx=k*(c*last_x-sn*last_y),vy=k*(sn*last_x+c*last_y)}
				end
				rate=w
			end
			vx,vy,dt,speed=ux,uy,span,s
			x,y,t=z.x[j],z.y[j],z.t[j]
		end
		j=(j+102)%104+1
	end
end

function H.arc_point(m,tx,ty,t)
	local theta=m.omega*t
	local a,b=math.sin(theta)/m.omega,(1-math.cos(theta))/m.omega
	return tx+m.vx*a-m.vy*b,ty+m.vy*a+m.vx*b
end

function H.cover_stop_fit(tr,px,py,tx,ty,reach,radius,tof,spd)
	if tr.reversal or tr.spd<65 or tr.spd>620 or (tr.ang_vel<1.6 and tr.juke_score<0.24) then return end
	local nx,ny,d=H.norm2d(tx-px,ty-py)
	local a=nx*tr.vx+ny*tr.vy
	local b=nx*tr.svx+ny*tr.svy
	if math.max(a,b)>=0.65*spd then return end
	local t1,t2=tof*spd/(spd-a),tof*spd/(spd-b)
	local d1,d2=d+a*t1,d+b*t2
	local y1,y2=(nx*tr.vy-ny*tr.vx)*t1,(nx*tr.svy-ny*tr.svx)*t2
	local near,far=math.min(d,d1,d2),math.max(d,d1,d2)
	if near<260 or far>reach or math.max(math.abs(y1),math.abs(y2))<22 then return end
	local left=math.max(-radius/d,(y1-radius)/d1,(y2-radius)/d2)
	local right=math.min(radius/d,(y1+radius)/d1,(y2+radius)/d2)
	if left>right then return end
	local slope=(left+right)*0.5
	local band=math.max(math.abs(slope*d),math.abs(y1-slope*d1),math.abs(y2-slope*d2))
	if band>radius-12 then return end
	local dx,dy=H.norm2d(nx-ny*slope,ny+nx*slope)
	return {kind="WINDOW",dx=dx,dy=dy,dist=(d+d2)*0.5,near=near,far=far,band=band}
end

function H.motion_fit(tr,px,py,tx,ty,now,reach,radius,tof,spd,launch)
	local z=tr.motion
	if not z or z.n<7 or now-z.t[z.i]>0.12 or tr.raw_spd>660 or (tr.raw_spd<75 and tr.spd<45) then return end
	if cfg.weave then
		local m=H.weave_fit(z,px,py,tx,ty,now,reach,radius,launch,spd)
		if m then return m end
	end
	if tr.raw_spd<75 then return end
	if cfg.arc then
		local m=H.arc_fit(z,tx,ty,now)
		if m then return m end
	end
	if cfg.cover_stop then return H.cover_stop_fit(tr,px,py,tx,ty,reach,radius,tof,spd) end
end

function H.update_hero_trackers(me, now)
	local all_h = state.hero_list or Heroes.GetAll()
	if not all_h then return end
	for i = 1, #all_h do
		local h = all_h[i]
		if h and h ~= me and H.is_valid_npc(h) and not NPC.IsIllusion(h) then
			local idx = Entity.GetIndex(h)
			local tr = state.trackers[idx]
			if not tr or tr.hero~=h then
				tr = {
					idx = idx,
					hero = h,
					vx = 0.0,
					vy = 0.0,
					svx = 0.0,
					svy = 0.0,
					spd = 0.0,
					raw_spd = 0.0,
					ang_vel = 0.0,
					face_vel_dot = 1.0,
					juke_score = 0.0,
					mod_dirty = true,
					mod_scan_t = -99.0,
					hard_cc_until = 0.0,
					hex_until = 0.0,
					tp_depart_until = 0.0,
					inst_invuln_until = 0.0,
					protect_team_cc_until = 0.0,
					wind_vx = 0.0,
					wind_vy = 0.0,
				}
				state.trackers[idx] = tr
			end
			tr.hero = h
			local alive = Entity.IsAlive(h)

			if not alive then
				tr.was_alive = false
				tr.vx, tr.vy, tr.svx, tr.svy, tr.spd, tr.raw_spd = 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
				tr.reversal=nil
				tr.stasis, tr.forced, tr.snap = nil, nil, nil
				tr.hard_cc_until, tr.hex_until, tr.tp_depart_until, tr.inst_invuln_until = 0.0, 0.0, 0.0, 0.0
				tr.disable_until, tr.immobile_until = 0, 0
				tr.protect_team_cc_until = 0.0
				tr.atos_land_time, tr.atos_prediction = nil, nil
				tr.prev_t,tr.motion = nil,nil
			else
				local dormant = Entity.IsDormant(h) or (NPC.IsVisible and not NPC.IsVisible(h))
				if dormant then
					tr.motion=nil
					if not tr.fog_entry_t and tr.was_alive then
						tr.fog_entry_t = now
					end
				else
					tr.fog_entry_t = nil
					local hx, hy, hz = Entity.GetAbsOriginXYZ(h)
					if hx and hy then
						local _, yaw_deg = Entity.GetRotationPYR(h)
						local yaw_rad = (yaw_deg or 0.0) * (math.pi / 180.0)
						tr.last_alive_x, tr.last_alive_y, tr.last_alive_z = hx, hy, hz or 128.0
						tr.last_seen_t = now

						if not tr.was_alive or not tr.prev_t or not tr.prev_x then
							tr.prev_x, tr.prev_y, tr.prev_t, tr.prev_yaw = hx, hy, now, yaw_rad
						else
							local dt = now - tr.prev_t
							if dt > 0.35 or dt < 0.0 then
								tr.vx, tr.vy, tr.svx, tr.svy, tr.spd, tr.raw_spd = 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
								tr.reversal=nil
								tr.prev_x, tr.prev_y, tr.prev_t, tr.prev_yaw = hx, hy, now, yaw_rad
							elseif dt >= 0.015 then
								local dx = hx - tr.prev_x
								local dy = hy - tr.prev_y
								local step_d = math.sqrt(dx * dx + dy * dy)
								if step_d > 220.0 and not tr.forced then
									tr.vx, tr.vy, tr.svx, tr.svy, tr.spd, tr.raw_spd = 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
									tr.reversal=nil
									tr.juke_score = math.min(1.0, (tr.juke_score or 0.0) + 0.35)
								else
									local vx = dx / dt
									local vy = dy / dt
									local raw_s = step_d / dt
									tr.vx, tr.vy, tr.raw_spd = vx, vy, raw_s

									if tr.stasis and tr.stasis.drift then
										tr.wind_vx = tr.wind_vx * 0.5 + vx * 0.5
										tr.wind_vy = tr.wind_vy * 0.5 + vy * 0.5
									else
										tr.wind_vx, tr.wind_vy = 0.0, 0.0
									end

									local rev = (tr.svx * vx + tr.svy * vy) < (-0.30 * tr.spd * raw_s) and tr.spd > 80.0 and raw_s > 80.0
									local alpha = rev and 0.65 or 0.48
									if raw_s < 25.0 and tr.spd > 80.0 then
										alpha = 0.72
									end
									if not H.refit_reversal(tr,now,dt,vx,vy,raw_s,rev) then
										tr.svx = tr.svx * (1.0 - alpha) + vx * alpha
										tr.svy = tr.svy * (1.0 - alpha) + vy * alpha
									end
									tr.spd = math.sqrt(tr.svx * tr.svx + tr.svy * tr.svy)

									local ydiff = tr.prev_yaw and math.abs(H.angle_diff(yaw_rad, tr.prev_yaw)) or 0.0
									tr.ang_vel = tr.ang_vel * 0.5 + (ydiff / dt) * 0.5
									if tr.spd > 25.0 then
										local nx, ny = H.norm2d(tr.svx, tr.svy)
										tr.face_vel_dot = math.cos(yaw_rad) * nx + math.sin(yaw_rad) * ny
									else
										tr.face_vel_dot = 1.0
									end

									local js = (tr.juke_score or 0.0) * math.exp(-dt * 1.4)
									if rev then
										js = js + 0.40
									elseif tr.ang_vel > 3.2 then
										js = js + 0.14
									end
									tr.juke_score = H.clamp(js, 0.0, 1.0)
								end
								tr.prev_x, tr.prev_y, tr.prev_t, tr.prev_yaw = hx, hy, now, yaw_rad
							end
						end

						tr.was_alive = true
						if tr.mod_dirty or (now - (tr.mod_scan_t or -99.0)) >= 0.14 then
							H.refresh_unit_mods(h, tr, now, hx, hy, yaw_rad)
						end
						if (cfg.weave or cfg.arc or cfg.cover_stop) and not Entity.IsSameTeam(me,h) and not tr.stasis and not tr.forced
							and (tr.hard_cc_until or 0)<=now and (tr.tp_depart_until or 0)<=now then
							H.record_motion(tr,hx,hy,now)
						else
							tr.motion=nil
						end
					end
				end
			end
		end
	end
end

function H.refresh_local_trees(cx, cy, cz, now)
	local tc = state.tree_cache
	if (now - (tc.t or -99.0)) < 0.15 and H.dist2d_sq_xy(cx, cy, tc.x, tc.y) <= (90.0 * 90.0) then
		return
	end
	tc.t = now
	tc.x = cx
	tc.y = cy
	local cnt = 0
	R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = cx, cy, cz or 128.0
	if Trees and Trees.InRadius then
		local list = Trees.InRadius(R.tmp_vec, 420.0, true)
		if list then
			for i = 1, #list do
				local tx, ty = Entity.GetAbsOriginXYZ(list[i])
				if tx and ty then
					cnt = cnt + 1
					tc.xs[cnt] = tx
					tc.ys[cnt] = ty
				end
			end
		end
	end
	if TempTrees and TempTrees.InRadius then
		local tlist = TempTrees.InRadius(R.tmp_vec, 420.0)
		if tlist then
			for i = 1, #tlist do
				local tx, ty = Entity.GetAbsOriginXYZ(tlist[i])
				if tx and ty then
					cnt = cnt + 1
					tc.xs[cnt] = tx
					tc.ys[cnt] = ty
				end
			end
		end
	end
	tc.count = cnt
end

function H.is_point_blocked(x, y, z, hull)
	if GridNav and GridNav.IsTraversable then
		R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = x, y, z or 128.0
		if GridNav.IsTraversable(R.tmp_vec, 1, 2) == false then
			return true
		end
	end
	local tc = state.tree_cache
	local r_sq = 18.0 + (hull or 24.0) * 0.65
	r_sq = r_sq * r_sq
	for i = 1, (tc.count or 0) do
		local dx = x - tc.xs[i]
		local dy = y - tc.ys[i]
		if (dx * dx + dy * dy) <= r_sq then
			return true
		end
	end
	return false
end

function H.step_trajectory(sx, sy, sz, vx, vy, walk_t, free_path, hull, now)
	if walk_t <= 0.005 or (vx * vx + vy * vy) <= 100.0 then
		return sx, sy
	end
	if free_path or not cfg.wall_slide then
		return sx + vx * walk_t, sy + vy * walk_t
	end
	H.refresh_local_trees(sx, sy, sz, now)
	local steps = 5
	local dt = walk_t / steps
	local cx, cy = sx, sy
	local cvx, cvy = vx, vy
	local wcos = K.WALL_ANGLES_COS
	local wsin = K.WALL_ANGLES_SIN
	for _ = 1, steps do
		local nx = cx + cvx * dt
		local ny = cy + cvy * dt
		if H.dist2d_sq_xy(nx, ny, state.tree_cache.x, state.tree_cache.y) > (310.0 * 310.0) then
			H.refresh_local_trees(cx, cy, sz, now)
		end
		if not H.is_point_blocked(nx, ny, sz, hull) then
			cx, cy = nx, ny
		else
			local slid = false
			for ai = 1, 4 do
				local ca, sa = wcos[ai], wsin[ai]
				local rvx = cvx * ca - cvy * sa
				local rvy = cvx * sa + cvy * ca
				local rx = cx + rvx * dt
				local ry = cy + rvy * dt
				if not H.is_point_blocked(rx, ry, sz, hull) then
					cx, cy = rx, ry
					cvx, cvy = rvx, rvy
					slid = true
					break
				end
			end
			if not slid then
				break
			end
		end
	end
	return cx, cy
end

function H.get_target_state_pos(h, tr, now)
	if not H.is_valid_npc(h) or not Entity.IsAlive(h) then
		return false
	end
	local dormant = Entity.IsDormant(h) or (NPC.IsVisible and not NPC.IsVisible(h))
	if not dormant then
		local hx, hy, hz = Entity.GetAbsOriginXYZ(h)
		if not hx then return false end
		local vx, vy, spd = (tr and tr.svx) or 0.0, (tr and tr.svy) or 0.0, (tr and tr.spd) or 0.0
		if spd <= 18.0 and NPC.IsRunning(h) and tr and (not tr.last_seen_t or (now - tr.last_seen_t) < 0.08) then
			local _, yaw_deg = Entity.GetRotationPYR(h)
			local yaw_rad = (yaw_deg or 0.0) * (math.pi / 180.0)
			local ms = NPC.GetMoveSpeed(h) or 300.0
			if spd < 12.0 then
				vx, vy, spd = math.cos(yaw_rad) * ms * 0.7, math.sin(yaw_rad) * ms * 0.7, ms * 0.7
			end
		end
		return true, hx, hy, hz or 128.0, vx, vy, spd, false, 0.0
	end

	if not cfg.fog_predict or not tr or not tr.last_alive_x then
		return false
	end
	local fog_t0 = tr.fog_entry_t or tr.last_seen_t or now
	local fog_age = now - fog_t0
	if fog_age < 0.0 or fog_age > 1.80 then
		return false
	end

	local bx, by, bz = tr.last_alive_x, tr.last_alive_y, tr.last_alive_z or 128.0
	local damp = math.exp(-0.45 * fog_age)
	local bvx, bvy = (tr.svx or 0.0) * damp, (tr.svy or 0.0) * damp
	local bspd = math.sqrt(bvx * bvx + bvy * bvy)
	local free_p = (tr.has_free_path == true) or (tr.forced and tr.forced.free_path == true)
	local used_ext_pos = false

	local orig_bx, orig_by = bx, by
	local xh = XHelpers and XHelpers.XHero
	if xh and type(xh.GetDormantPosition) == "function" then
		local dp = xh:GetDormantPosition(h)
		if dp and (dp.x ~= 0.0 or dp.y ~= 0.0) and H.dist2d_sq_xy(orig_bx, orig_by, dp.x, dp.y) <= (1200.0 * 1200.0) then
			bx, by, bz = dp.x, dp.y, dp.z or bz
			if H.dist2d_sq_xy(orig_bx, orig_by, dp.x, dp.y) > 4.0 then
				used_ext_pos = true
			end
		end
	end
	if (not used_ext_pos) and Hero and type(Hero.GetLastMaphackPos) == "function" then
		local mp = Hero.GetLastMaphackPos(h)
		if mp and (mp.x ~= 0.0 or mp.y ~= 0.0) and H.dist2d_sq_xy(orig_bx, orig_by, mp.x, mp.y) <= (1200.0 * 1200.0) then
			bx, by, bz = mp.x, mp.y, mp.z or bz
			if H.dist2d_sq_xy(orig_bx, orig_by, mp.x, mp.y) > 4.0 then
				used_ext_pos = true
			end
		end
	end
	if (tr.stasis and tr.stasis.die_time > now) or ((tr.tp_depart_until or 0.0) > now + 0.05) then
		return true, bx, by, bz, 0.0, 0.0, 0.0, true, fog_age
	end
	if used_ext_pos then
		return true, bx, by, bz, bvx, bvy, bspd, true, fog_age
	end
	local mvx, mvy, step_t = tr.svx or 0.0, tr.svy or 0.0, math.min(fog_age, 1.0) * 0.75
	if tr.forced and tr.forced.end_time then
		local total_f = math.max(0.0, tr.forced.end_time - fog_t0)
		if total_f > 0.02 then
			mvx, mvy = tr.forced.vx, tr.forced.vy
			step_t = math.min(fog_age, total_f)
			if now < tr.forced.end_time - 0.02 then
				bvx, bvy, bspd = tr.forced.vx, tr.forced.vy, tr.forced.spd
			else
				bvx, bvy, bspd = 0.0, 0.0, 0.0
			end
		end
	end
	local ex, ey = H.step_trajectory(bx, by, bz, mvx, mvy, step_t, free_p, H.get_hull(h), now)
	return true, ex, ey, bz, bvx, bvy, bspd, true, fog_age
end

function H.swept_sphere_4d(px, py, dx, dy, hspd, t_launch, tau_max, ox, oy, ovx, ovy)
	local h0x = px + dx * K.HOOK_START_OFFSET
	local h0y = py + dy * K.HOOK_START_OFFSET
	local olx = ox + ovx * t_launch
	local oly = oy + ovy * t_launch
	local d0x = olx - h0x
	local d0y = oly - h0y
	local vrx = ovx - hspd * dx
	local vry = ovy - hspd * dy
	local vrsq = vrx * vrx + vry * vry
	if vrsq < 1e-4 then
		return math.sqrt(d0x * d0x + d0y * d0y), 0.0
	end
	local tau_star = H.clamp(-(d0x * vrx + d0y * vry) / vrsq, 0.0, math.max(0.0, tau_max))
	local rx = d0x + vrx * tau_star
	local ry = d0y + vry * tau_star
	return math.sqrt(rx * rx + ry * ry), tau_star
end

function H.swept_sphere_4d_locked(px, py, dx, dy, hspd, t_base, lock_rem, tau_max, tx, ty, vx, vy)
	local lr = math.max(0.0, lock_rem or 0.0)
	local tm = math.max(0.0, tau_max or 0.0)
	if lr <= 0.001 or (vx == 0.0 and vy == 0.0) then
		return H.swept_sphere_4d(px, py, dx, dy, hspd, t_base, tm, tx, ty, vx, vy)
	end
	if lr <= t_base then
		return H.swept_sphere_4d(px, py, dx, dy, hspd, t_base - lr, tm, tx, ty, vx, vy)
	end
	local tau_u = math.min(tm, lr - t_base)
	local d_stat, tau_s = H.swept_sphere_4d(px, py, dx, dy, hspd, t_base, tau_u, tx, ty, 0.0, 0.0)
	if tau_u >= tm - 1e-4 then
		return d_stat, tau_s
	end
	local sd = hspd * tau_u
	local d_mov, tau_m = H.swept_sphere_4d(px + dx * sd, py + dy * sd, dx, dy, hspd, 0.0, tm - tau_u, tx, ty, vx, vy)
	if d_mov < d_stat then
		return d_mov, tau_u + tau_m
	end
	return d_stat, tau_s
end

function H.solve_forced_intercept(px, py, tx, ty, vx, vy, f_rem, launch_d, hook_spd, max_r)
	local rx = tx - px
	local ry = ty - py
	local s0 = K.HOOK_START_OFFSET
	local t_max = launch_d + math.max(0.0, (max_r - s0) / math.max(100.0, hook_spd))
	local seg_hi = math.min(f_rem, t_max)
	if seg_hi >= launch_d then
		local vv = vx * vx + vy * vy
		local h2 = hook_spd * hook_spd
		local a = vv - h2
		local c0 = s0 - hook_spd * launch_d
		local b = rx * vx + ry * vy - hook_spd * c0
		local c = rx * rx + ry * ry - c0 * c0
		local best_t = nil
		if math.abs(a) < 1e-3 then
			if math.abs(b) > 1e-4 then
				local t = -c / (2.0 * b)
				if t >= launch_d and t <= seg_hi then
					best_t = t
				end
			end
		else
			local disc = b * b - a * c
			if disc >= 0.0 then
				local sq = math.sqrt(disc)
				local t1 = (-b - sq) / a
				local t2 = (-b + sq) / a
				if t1 > t2 then t1, t2 = t2, t1 end
				if t1 >= launch_d and t1 <= seg_hi then
					best_t = t1
				elseif t2 >= launch_d and t2 <= seg_hi then
					best_t = t2
				end
			end
		end
		if best_t then
			return true, tx + vx * best_t, ty + vy * best_t, best_t
		end
	end
	local ex = tx + vx * f_rem
	local ey = ty + vy * f_rem
	local ed = H.dist2d_xy(px, py, ex, ey)
	local t_end = launch_d + math.max(0.0, ed - s0) / math.max(100.0, hook_spd)
	if t_end >= f_rem then
		return false, ex, ey, t_end
	end
	return false, tx + vx * math.min(f_rem, t_end), ty + vy * math.min(f_rem, t_end), t_end
end

function H.collect_obstacles(me, excl_target, px, py, max_r, hook_spd, launch_delay, now)
	local list = state.obstacle_list
	local radius = max_r + 360.0
	if not list or state.obs_me ~= me or state.obs_radius ~= radius or state.obs_x ~= px or state.obs_y ~= py then
		list = Entity.GetUnitsInRadius(me, radius, Enum.TeamType.TEAM_BOTH, false, true)
		state.obstacle_list, state.obs_me, state.obs_radius = list, me, radius
		state.obs_x, state.obs_y = px, py
	end
	local oc = 0
	if list then
		for i = 1, #list do
			local u = list[i]
			if u and u ~= me and u ~= excl_target and H.is_valid_npc(u) and Entity.IsAlive(u)
				and not NPC.IsStructure(u) and not NPC.IsWard(u) and not NPC.IsCourier(u)
				and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_UNSELECTABLE)
				and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_NO_HEALTH_BAR)
				and not NPC.HasModifier(u, "modifier_monkey_king_fur_army_soldier")
				and not NPC.HasModifier(u, "modifier_elder_titan_ancestral_spirit")
			then
				local ux, uy = Entity.GetAbsOriginXYZ(u)
				if ux and uy then
					local idx = Entity.GetIndex(u)
					local is_hero = NPC.IsHero(u)
					local is_ill = NPC.IsIllusion(u)
					local is_ally = Entity.IsSameTeam(me, u)
					local is_creep = (not is_hero) and (NPC.IsCreep(u) or NPC.IsNeutral(u))
					local hull = H.get_hull(u)

					local vx, vy, spd = 0.0, 0.0, 0.0
					local invuln_rem = 0.0

					local tr = (is_hero and not is_ill) and state.trackers[idx] or nil
					if tr then
						vx, vy, spd = tr.svx or 0.0, tr.svy or 0.0, tr.spd or 0.0
						if tr.stasis and tr.stasis.die_time > now then
							invuln_rem = tr.stasis.die_time - now
						elseif (tr.inst_invuln_until or 0.0) > now + 0.01 then
							invuln_rem = tr.inst_invuln_until - now
						end
					elseif NPC.IsRunning(u) then
					local _, yaw_deg = Entity.GetRotationPYR(u)
					local yaw_rad = (yaw_deg or 0) * (math.pi / 180.0)
					local fx, fy = math.cos(yaw_rad), math.sin(yaw_rad)
						local ms = NPC.GetMoveSpeed(u) or 325.0
						vx, vy, spd = fx * ms, fy * ms, ms
					end

					if invuln_rem <= 0.0 and H.is_invuln_or_out(u) then
						invuln_rem = 2.0
					end

					oc = oc + 1
					local rec = state.obs_pool[oc]
					if not rec then
						rec = {}
						state.obs_pool[oc] = rec
					end
					rec.unit = u
					rec.idx = idx
				rec.slot, rec.name = oc, nil
					rec.x, rec.y = ux, uy
					rec.vx, rec.vy, rec.spd = vx, vy, spd
					rec.hull = hull
					rec.is_hero = is_hero
					rec.is_ill = is_ill
					rec.is_ally = is_ally
					rec.is_creep = is_creep
				rec.dying_list = (cfg.dying_creep and is_creep and not is_ally) and state.dying_proj[idx] or nil
				rec.hp = rec.dying_list and (Entity.GetHealth(u) or 9999) or nil
					rec.invuln_rem = invuln_rem
				end
			end
		end
	end
	state.obs_count = oc
end

function H.obstacle_name(obs)
	if not obs.name then obs.name = NPC.GetUnitName(obs.unit) or "unit" end
	return obs.name
end

function H.creep_hit_time(pr, obs, now)
	if pr.unit ~= obs.unit or now > (pr.expires or pr.t) then return end
	if pr.eval_at == now and pr.x == obs.x and pr.y == obs.y and pr.vx == obs.vx and pr.vy == obs.vy then
		return pr.predicted
	end
	pr.eval_at, pr.x, pr.y, pr.vx, pr.vy = now, obs.x, obs.y, obs.vx, obs.vy
	pr.predicted = nil
	local dt = now - pr.launched
	local dx, dy = obs.x - pr.tx, obs.y - pr.ty
	if obs.spd <= 15 then
		if dx * dx + dy * dy < 4 then
			pr.predicted = pr.t
		else
			local ax, ay = pr.tx - pr.sx, pr.ty - pr.sy
			local cross = dx * ay - dy * ax
			if cross * cross > 16 * (ax * ax + ay * ay) then return end
			pr.predicted = pr.launched + H.dist2d_xy(pr.sx, pr.sy, obs.x, obs.y) / pr.speed
		end
	elseif dt >= 0.015 then
		local vx, vy = dx / dt, dy / dt
		local ex, ey = vx - obs.vx, vy - obs.vy
		local a = pr.speed * pr.speed - vx * vx - vy * vy
		if a <= 1 or ex * ex + ey * ey >= 40 * 40 then return end
		local rx, ry = pr.tx - pr.sx, pr.ty - pr.sy
		local b = rx * vx + ry * vy
		pr.predicted = pr.launched + (b + math.sqrt(b * b + a * (rx * rx + ry * ry))) / a
	end
	if pr.predicted and pr.predicted > pr.t then
		pr.expires = math.min(pr.predicted, pr.t + 1.5)
	end
	return pr.predicted
end

function H.creep_enter_time(obs, px, py, dx, dy, speed, delay, horizon, radius)
	local rx = obs.x + obs.vx * delay - px - dx * K.HOOK_START_OFFSET
	local ry = obs.y + obs.vy * delay - py - dy * K.HOOK_START_OFFSET
	local ux, uy = dx * speed - obs.vx, dy * speed - obs.vy
	local c = rx * rx + ry * ry - radius * radius
	if c <= 0 then return 0 end
	local a, b = ux * ux + uy * uy, rx * ux + ry * uy
	local disc = b * b - a * c
	if a > 0 and b >= 0 and disc >= 0 then
		return math.min((b - math.sqrt(disc)) / a, horizon)
	end
end

function H.creep_dies_before_time(obs, enter_t, now)
	if not cfg.dying_creep or not obs.dying_list then
		return false
	end
	local plist = obs.dying_list
	local tot = 0.0
	local tick_dt = GlobalVars and type(GlobalVars.GetIntervalPerTick)=="function" and GlobalVars.GetIntervalPerTick()
	if type(tick_dt)~="number" or not (tick_dt>0.005 and tick_dt<0.2) then tick_dt=0.0333 end
	local cutoff = enter_t - math.max(0.01, tick_dt)
	for i = 1, #plist do
		local pr = plist[i]
		local hit = H.creep_hit_time(pr, obs, now)
		if hit and hit >= now and hit < cutoff then
			tot = tot + pr.dmg
		end
	end
	return obs.hp <= tot
end

function H.is_corridor_clear(px, py, ax, ay, hook_spd, hook_width, max_r, safety_margin, t_launch, tgt_x, tgt_y, tgt_hull, strict_phys, is_ally_mode, lock_target, me, hook_ab, now, first, allow_unit)
	local dx, dy, aim_d = H.norm2d(ax - px, ay - py)
	if aim_d < 1e-3 then
		return false, "zero_dir", -1.0, nil
	end
	local r_catch = hook_width + (tgt_hull or K.HERO_HULL_DEF)
	local hit_tgt, s_enter_tgt = H.ray_circle_interval(px, py, dx, dy, K.HOOK_START_OFFSET, max_r, tgt_x or ax, tgt_y or ay, r_catch - 2.0)
	if not hit_tgt then
		return false, "no_reach", -1.0, nil
	end
	local s_tgt = (tgt_x - px) * dx + (tgt_y - py) * dy
	local s_latch = s_enter_tgt
	local inv_hspd = 1.0 / math.max(100.0, hook_spd)
	local tau_hit = math.max(0.0, s_latch - K.HOOK_START_OFFSET) * inv_hspd
	local launch_d = math.max(0.0, t_launch or 0.30)
	local min_clr = 9999.0
	local hsp_x = px + dx * 24.0
	local hsp_y = py + dy * 24.0
	local oc = state.obs_count or 0
	local allow_clump = (not is_ally_mode) and (not lock_target) and cfg.clump_enemy
	local t_now = now or ((GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0.0)

	if s_latch <= K.HOOK_START_OFFSET + 2.0 then
		local h0x = px + dx * K.HOOK_START_OFFSET
		local h0y = py + dy * K.HOOK_START_OFFSET
		local d_tgt0 = H.dist2d_xy(tgt_x or ax, tgt_y or ay, h0x, h0y)
		for i = 1, oc do
			local obs = state.obs_pool[i]
			local skip_hero = false
			if allow_unit and obs.unit == allow_unit and (obs.invuln_rem or 0.0) <= 0.0 then
				skip_hero = true
			elseif allow_clump and obs.is_hero and (not obs.is_ill) and (not obs.is_ally) and (obs.invuln_rem or 0.0) <= 0.0 then
				local tr_o = state.trackers[obs.idx]
				if not H.is_pango_unsafe(me, hook_ab, obs.unit, tr_o) then
					skip_hero = true
				end
			end
			if not skip_hero then
				local inv_end = obs.invuln_rem or 0.0
				local vuln_now = (inv_end <= 0.0) or (launch_d >= inv_end - 0.02)
				if vuln_now then
					local olx = obs.x + obs.vx * launch_d
					local oly = obs.y + obs.vy * launch_d
					local ps0 = (olx - px) * dx + (oly - py) * dy
					local sp_r0 = hook_width + obs.hull + (strict_phys and 2.0 or 4.0)
					local in_sp0 = (ps0 > -68.0) and (H.dist2d_sq_xy(olx, oly, hsp_x, hsp_y) <= sp_r0 * sp_r0)
					if ps0 > -12.0 or in_sp0 then
						local enter_t = t_now + launch_d
						if not obs.dying_list or not H.creep_dies_before_time(obs, enter_t, t_now) then
							local d_obs0 = H.dist2d_xy(olx, oly, h0x, h0y)
							if (obs.is_ally or obs.is_creep) and obs.spd > 15.0 then
								local d_st0 = H.dist2d_xy(obs.x, obs.y, h0x, h0y)
								if d_st0 < d_obs0 then d_obs0 = d_st0 end
							end
							local tie_pad = obs.is_ally and 10.0 or (strict_phys and 4.0 or 6.0)
							local clr0 = math.max(d_obs0 - sp_r0, d_obs0 - (d_tgt0 + tie_pad))
							if d_obs0 <= sp_r0 and d_obs0 <= (d_tgt0 + tie_pad) then
								return false, H.obstacle_name(obs), clr0, obs
							end
							if clr0 < min_clr then min_clr = clr0 end
						end
					end
				end
			end
		end
		return true, nil, min_clr, nil
	end

	local perp_nx, perp_ny = -dy, dx

	local ally_sw = math.min(max_r, s_latch + 24.0)
	local enemy_sw = math.min(max_r, s_latch + (strict_phys and 2.0 or 4.0))
	local ally_tau = math.max(tau_hit, math.max(0.0, ally_sw - K.HOOK_START_OFFSET) * inv_hspd)
	local enemy_tau = math.max(tau_hit, math.max(0.0, enemy_sw - K.HOOK_START_OFFSET) * inv_hspd)
	for i = 1, oc do
		local slot = i
		if first then
			if i==1 then slot=first elseif i==first then slot=1 end
		end
		local obs = state.obs_pool[slot]
		local skip_clump = false
		if allow_unit and obs.unit == allow_unit and (obs.invuln_rem or 0.0) <= 0.0 then
			skip_clump = true
		elseif allow_clump and obs.is_hero and (not obs.is_ill) and (not obs.is_ally) and (obs.invuln_rem or 0.0) <= 0.0 then
			local tr_o = state.trackers[obs.idx]
			if not H.is_pango_unsafe(me, hook_ab, obs.unit, tr_o) then
				skip_clump = true
			end
		end
		if not skip_clump then
			local is_ally = obs.is_ally
			local eff_vx, eff_vy = obs.vx, obs.vy
			local tau_sw = is_ally and ally_tau or enemy_tau

			local d4d, tau_star = H.swept_sphere_4d(px, py, dx, dy, hook_spd, launch_d, tau_sw, obs.x, obs.y, eff_vx, eff_vy)
			local lat0 = (obs.x - px) * perp_nx + (obs.y - py) * perp_ny
			if obs.spd > 15.0 and (is_ally or (obs.is_creep and math.abs(lat0) <= (hook_width + obs.hull + 36.0))) then
				local dq, tq = H.swept_sphere_4d(px, py, dx, dy, hook_spd, launch_d, tau_sw, obs.x, obs.y, obs.vx * 0.25, obs.vy * 0.25)
				if dq < d4d then d4d, tau_star, eff_vx, eff_vy = dq, tq, obs.vx * 0.25, obs.vy * 0.25 end
				local d0, t0 = H.swept_sphere_4d(px, py, dx, dy, hook_spd, launch_d, tau_sw, obs.x, obs.y, 0.0, 0.0)
				if d0 < d4d then d4d, tau_star, eff_vx, eff_vy = d0, t0, 0.0, 0.0 end
			end

			local t_eff = launch_d + tau_star
			local oxs = obs.x + eff_vx * t_eff
			local oys = obs.y + eff_vy * t_eff
			local obs_r = hook_width + obs.hull
			local s_sw = is_ally and ally_sw or enemy_sw
			local obs_max_s = s_sw + obs_r + 64.0
			local inv_end = obs.invuln_rem or 0.0
			local skip = false
			if inv_end > 0.0 or obs.dying_list then
				local hit_obs, s_enter_obs, s_exit_obs = H.ray_circle_interval(px, py, dx, dy, K.HOOK_START_OFFSET, s_sw, oxs, oys, obs_r + 2.0)
				if inv_end > 0.0 then
					local exit_abs = t_now + launch_d + (hit_obs and math.max(0.0, s_exit_obs - K.HOOK_START_OFFSET) * inv_hspd or tau_star)
					skip = (exit_abs - t_now) < (inv_end - 0.04)
				end
				if not skip and obs.dying_list then
					local entry
					if obs.spd > 15.0 then
						entry = H.creep_enter_time(obs, px, py, dx, dy, hook_spd, launch_d, tau_sw, obs_r + 2.0)
					end
					if not entry then
						entry = hit_obs and math.max(0.0, s_enter_obs - K.HOOK_START_OFFSET) * inv_hspd or tau_star
					end
					skip = H.creep_dies_before_time(obs, t_now + launch_d + entry, t_now)
				end
			end
			if not skip then
				local proj_s = (oxs - px) * dx + (oys - py) * dy
				local near_sp = (proj_s > -68.0) and (proj_s <= 24.0) and (H.dist2d_sq_xy(oxs, oys, hsp_x, hsp_y) <= (obs_r + 4.0) * (obs_r + 4.0))
				local in_front = (proj_s > -12.0) or near_sp

				if in_front and proj_s <= obs_max_s then
					local sigma = 0.0
					local eff_safety = math.max(0.0, safety_margin or 12.0)
					local spd_f = H.clamp(obs.spd / 320.0, 0.0, 1.25)
					local ally_sigma = 0.0
					if is_ally then
						ally_sigma = math.min(48.0, 14.0 + 32.0 * t_eff)
					end
					if strict_phys then
						eff_safety = math.min(eff_safety, 6.0)
						if is_ally then
							sigma = ally_sigma * 0.70
						elseif obs.spd > 20.0 then
							sigma = math.min(10.0, 8.0 * spd_f * t_eff)
						end
					elseif proj_s < 0.0 then
						sigma = is_ally and (ally_sigma * 0.80) or 0.0
						if not is_ally then eff_safety = math.min(4.0, eff_safety) end
					elseif proj_s > s_latch then
						local taper = math.max(0.50, H.clamp((s_tgt - proj_s) / math.max(24.0, r_catch), 0.0, 1.0))
						eff_safety = is_ally and eff_safety or (eff_safety * taper)
						if obs.spd > 15.0 then
							sigma = math.min(18.0, 14.0 * spd_f * t_eff) * taper
						end
						if is_ally then sigma = math.max(sigma, ally_sigma) end
					else
						if obs.spd > 15.0 then
							sigma = math.min(20.0, 15.0 * spd_f * t_eff) + (obs.is_hero and 6.0 or 0.0)
						elseif obs.is_hero and not is_ally then
							sigma = math.min(12.0, 6.0 + 6.0 * t_eff)
						end
						if is_ally then sigma = math.max(sigma, ally_sigma) end
					end
					local blk_r = obs_r + eff_safety + sigma
					local clr = d4d - blk_r
					if clr < min_clr then min_clr = clr end
					if clr <= 0.0 then
						return false, H.obstacle_name(obs), clr, obs
					end
				end
			end
		end
	end
	return true, nil, min_clr, nil
end

function H.find_edge_snipe(px, py, ipx, ipy, ipz, hook_spd, hook_w, max_r, safety, launch_d, tgt_hull, tgt_idx, is_ally_mode, lock_target, me, hook_ab, now, allow_unit)
	local clr_ok, blk_name, clr0, blk_obs = H.is_corridor_clear(
		px, py, ipx, ipy, hook_spd, hook_w, max_r, safety, launch_d, ipx, ipy, tgt_hull, false, is_ally_mode, lock_target, me, hook_ab, now, nil, allow_unit
	)
	if clr_ok then
		return true, ipx, ipy, ipz, 0.0, clr0, nil, nil
	end
	if not cfg.edge_snipe then
		return false, ipx, ipy, ipz, 0.0, clr0, blk_name, blk_obs
	end

	local dx, dy, dist = H.norm2d(ipx - px, ipy - py)
	if dist < 20.0 then
		return false, ipx, ipy, ipz, 0.0, clr0, blk_name, blk_obs
	end
	local perp_x, perp_y = -dy, dx
	local max_off = math.min(hook_w + tgt_hull - 16.0, math.max(18.0, (cfg.cancel_margin or 112.0) - 4.0))
	local mem = state.edge_mem[tgt_idx]
	local pref_sign = 1.0
	if mem and (now - (mem.t or 0.0)) <= 0.45 and math.abs(mem.off or 0.0) > 1.0 then
		pref_sign = (mem.off >= 0.0) and 1.0 or -1.0
	end

	local best_off, best_ax, best_ay, best_clr = nil, nil, nil, -9999.0
	for oi = 1, #K.EDGE_COARSE do
		local mag = math.min(K.EDGE_COARSE[oi], max_off)
		for si = 1, 2 do
			local sign = (si == 1) and pref_sign or -pref_sign
			local off = sign * mag
			local cx = ipx + perp_x * off
			local cy = ipy + perp_y * off
			local rdx, rdy, rdist = H.norm2d(cx - px, cy - py)
			if rdist > max_r and rdist > 1.0 then
				cx = px + rdx * max_r
				cy = py + rdy * max_r
			end
			if rdist >= 20.0 then
				local ok, _, cval = H.is_corridor_clear(
					px, py, cx, cy, hook_spd, hook_w, max_r, safety, launch_d, ipx, ipy, tgt_hull, false, is_ally_mode, lock_target, me, hook_ab, now, blk_obs and blk_obs.slot, allow_unit
				)
				if ok then
					best_off, best_ax, best_ay, best_clr = off, cx, cy, cval
					break
				end
			end
		end
		if best_off then break end
		if mag >= max_off - 0.5 then break end
	end

	if best_off then
		local sign = (best_off >= 0.0) and 1.0 or -1.0
		for di = 1, #K.EDGE_REFINE_DELTAS do
			local noff = H.clamp(math.abs(best_off) + K.EDGE_REFINE_DELTAS[di], 12.0, max_off) * sign
			local cx = ipx + perp_x * noff
			local cy = ipy + perp_y * noff
			local rdx, rdy, rdist = H.norm2d(cx - px, cy - py)
			if rdist > max_r and rdist > 1.0 then
				cx = px + rdx * max_r
				cy = py + rdy * max_r
			end
			if rdist >= 20.0 then
				local ok, _, cval = H.is_corridor_clear(
					px, py, cx, cy, hook_spd, hook_w, max_r, safety, launch_d, ipx, ipy, tgt_hull, false, is_ally_mode, lock_target, me, hook_ab, now, blk_obs and blk_obs.slot, allow_unit
				)
				if ok and cval > best_clr then
					best_off, best_ax, best_ay, best_clr = noff, cx, cy, cval
				end
			end
		end
		state.edge_mem[tgt_idx] = { off = best_off, t = now }
		return true, best_ax, best_ay, H.ground_z(best_ax, best_ay, ipz), best_off, best_clr, nil, nil
	end

	if dist <= 190.0 then
		for i = 1, 4 do
			local mag = K.NEAR_ANG_MAG[i] * pref_sign
			local ca = K.NEAR_ANG_COS[i]
			local sa = K.NEAR_ANG_SIN[i] * pref_sign
			local adx = dx * ca - dy * sa
			local ady = dx * sa + dy * ca
			local reach = math.min(max_r, math.max(120.0, dist))
			local cx = px + adx * reach
			local cy = py + ady * reach
			local ok, _, cval = H.is_corridor_clear(
				px, py, cx, cy, hook_spd, hook_w, max_r, safety, launch_d, ipx, ipy, tgt_hull, false, is_ally_mode, lock_target, me, hook_ab, now, blk_obs and blk_obs.slot, allow_unit
			)
			if ok then
				local sgn_off = (mag >= 0.0) and 40.0 or -40.0
				state.edge_mem[tgt_idx] = { off = sgn_off, t = now }
				return true, cx, cy, H.ground_z(cx, cy, ipz), sgn_off, cval, nil, nil
			end
		end
	end

	return false, ipx, ipy, ipz, 0.0, clr0, blk_name, blk_obs
end

function H.should_wait_creep_gap(px, py, ax, ay, blk_obs, hook_w)
	if not blk_obs or not blk_obs.is_creep or blk_obs.spd < 40.0 then
		return false
	end
	local dx, dy, dist = H.norm2d(ax - px, ay - py)
	if dist < 20.0 then return false end
	local pnx, pny = -dy, dx
	local lat = (blk_obs.x - px) * pnx + (blk_obs.y - py) * pny
	local lat_v = blk_obs.vx * pnx + blk_obs.vy * pny
	if lat * lat_v > 0.0 and math.abs(lat_v) >= 40.0 then
		local need_clear = math.max(0.0, (hook_w + blk_obs.hull + 16.0) - math.abs(lat))
		if (need_clear / math.abs(lat_v)) <= 0.35 then
			return true
		end
	end
	return false
end

function H.resolve_tp_pos(rec, now)
	if not rec then return nil, nil, nil end
	local rx, ry, rz = rec.x, rec.y, rec.z
	if rec.target_unit and H.is_valid_npc(rec.target_unit) and Entity.IsAlive(rec.target_unit) then
		local ux, uy, uz = Entity.GetAbsOriginXYZ(rec.target_unit)
		if ux then
			local rem_tp = math.max(0.0, (rec.arrival_time or now) - now)
			local utr = state.trackers[Entity.GetIndex(rec.target_unit)]
			if utr and (utr.spd or 0.0) > 15.0 and rem_tp > 0.02 then
				rx, ry, rz = ux + (utr.svx or 0.0) * rem_tp, uy + (utr.svy or 0.0) * rem_tp, uz or 128.0
			elseif NPC.IsRunning and NPC.IsRunning(rec.target_unit) and rem_tp > 0.02 then
				local _, yaw_deg = Entity.GetRotationPYR(rec.target_unit)
				local yrad = (yaw_deg or 0.0) * (math.pi / 180.0)
				local ms = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(rec.target_unit)) or 300.0
				rx, ry, rz = ux + math.cos(yrad) * ms * rem_tp, uy + math.sin(yrad) * ms * rem_tp, uz or 128.0
			else
				rx, ry, rz = ux, uy, uz or 128.0
			end
		end
	end
	return rx, ry, rz
end

function H.tp_allow_carrier(me, hook_ab, rec)
	if not cfg.clump_enemy or not rec or not rec.target_unit then return nil end
	local u = rec.target_unit
	if not H.is_valid_npc(u) or not Entity.IsAlive(u) or Entity.IsSameTeam(me, u) then return nil end
	if not NPC.IsHero(u) or NPC.IsIllusion(u) or H.is_invuln_or_out(u) then return nil end
	if H.is_pango_unsafe(me, hook_ab, u, state.trackers[Entity.GetIndex(u)]) then return nil end
	return u
end

function H.solve_world_timed_target(me, px, py, pz, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, cur_x, cur_y, cur_r, now, is_auto_tp)
	if not cfg.timed_sync then
		return nil
	end
	local net_d = out_lat + 0.5 * tick_dt
	local cands = {}

	if cfg.timed_tp then
		for p_idx, rec in pairs(state.tp_particles) do
			if now > (rec.expires or 0.0) then
				state.tp_particles[p_idx] = nil
			elseif not (is_auto_tp and rec.label == "SOLAR") then
				local rx, ry, rz = H.resolve_tp_pos(rec, now)
				if rx and ry then
					local dp = H.dist2d_xy(px, py, rx, ry)
					local dc = cur_x and H.dist2d_xy(cur_x, cur_y, rx, ry) or dp
					local r_lim = cur_r or 99999.0
					local skip_landed_far = false
					if rec.landed and rec.source and H.is_valid_npc(rec.source) and not Entity.IsDormant(rec.source) then
						local rsx, rsy = Entity.GetAbsOriginXYZ(rec.source)
						if rsx and H.dist2d_xy(rsx, rsy, rx, ry) > 260.0 then
							skip_landed_far = true
						end
					end
					if (not skip_landed_far) and dp <= (max_r + hook_w) and dc <= r_lim then
						local hull = (rec.source and H.is_valid_npc(rec.source)) and H.get_hull(rec.source) or K.HERO_HULL_DEF
						local rem_arr = rec.arrival_time - now
						local t_turn = H.calc_turn_time(me, rx, ry, rz or pz)
						local s_hit = math.max(K.HOOK_START_OFFSET, math.min(dp, max_r))
						local tau = math.max(0.0, s_hit - K.HOOK_START_OFFSET) / hook_spd
						local t_hook = t_turn + cast_pt + net_d + tau
						local delta = rem_arr - t_hook
						if delta >= -0.14 and delta <= 6.5 then
							cands[#cands + 1] = {
								kind = "TP_ARRIVAL",
								tp_idx = p_idx,
								rec = rec,
								target = rec.source,
								tx = rx,
								ty = ry,
								tz = rz or pz,
								hull = hull,
								arrival_time = rec.arrival_time,
								rem = rem_arr,
								t_turn = t_turn,
								t_hook = t_hook,
								delta = delta,
								label = rec.label or "TP",
								d_pudge = dp,
								dc = dc,
								is_rdy = (delta <= 0.015),
							}
						end
					end
				end
			end
		end
	end

	if cfg.timed_reincarn then
		for r_idx, rec in pairs(state.reincarn) do
			local age_r = now - (rec.created or now)
			if (now - rec.arrival_time) > 0.35 or (age_r > 0.35 and rec.hero and H.is_valid_npc(rec.hero) and Entity.IsAlive(rec.hero)) then
				state.reincarn[r_idx] = nil
				if rec.p_track_idx then state.reincarn_by_pidx[rec.p_track_idx] = nil end
			elseif rec.x and rec.y then
				local dp = H.dist2d_xy(px, py, rec.x, rec.y)
				local dc = cur_x and H.dist2d_xy(cur_x, cur_y, rec.x, rec.y) or dp
				local r_lim = cur_r or 99999.0
				if dp <= (max_r + hook_w) and dc <= r_lim then
					local rem_arr = rec.arrival_time - now
					local t_turn = H.calc_turn_time(me, rec.x, rec.y, rec.z or pz)
					local s_hit = math.max(K.HOOK_START_OFFSET, math.min(dp, max_r))
					local tau = math.max(0.0, s_hit - K.HOOK_START_OFFSET) / hook_spd
					local t_hook = t_turn + cast_pt + net_d + tau
					local delta = rem_arr - t_hook
					if delta >= -0.14 and delta <= 5.5 then
						cands[#cands + 1] = {
							kind = "REINCARN",
							is_reincarn = true,
							target = rec.hero,
							tx = rec.x,
							ty = rec.y,
							tz = rec.z or pz,
							hull = K.HERO_HULL_DEF,
							arrival_time = rec.arrival_time,
							rem = rem_arr,
							t_turn = t_turn,
							t_hook = t_hook,
							delta = delta,
							label = rec.label or "AEGIS",
							d_pudge = dp,
							dc = dc,
							is_rdy = (delta <= 0.015),
						}
					end
				end
			end
		end
	end

	if #cands == 0 then return nil end
	table.sort(cands, function(a, b)
		if a.is_rdy ~= b.is_rdy then return a.is_rdy end
		return a.dc < b.dc
	end)

	local safety = cfg.obs_safety or 12.0
	local first_sol, wait_sol = nil, nil
	local max_eval = math.min(#cands, 3)
	for ci = 1, max_eval do
		local best = cands[ci]
		local launch_d = (best.t_turn or 0.0) + cast_pt + net_d
		local tgt_valid = (best.target and H.is_valid_npc(best.target)) and best.target or nil
		local allow_unit = best.rec and H.tp_allow_carrier(me, hook_ab, best.rec) or nil
		H.collect_obstacles(me, tgt_valid, px, py, max_r, hook_spd, launch_d, now)
		local e_idx = tgt_valid and Entity.GetIndex(tgt_valid) or -1
		local ok, ax, ay, az, edge_off, clr, blk_name, blk_obs = H.find_edge_snipe(
			px, py, best.tx, best.ty, best.tz, hook_spd, hook_w, max_r, safety, launch_d, best.hull, e_idx, false, true, me, hook_ab, now, allow_unit
		)
		local sol = {
			target = tgt_valid,
			tp_idx = best.tp_idx,
			allow_unit = allow_unit,
			lock_target = true,
			is_reincarn = best.is_reincarn == true,
			is_ally = false,
			intent = best.kind,
			tx = best.tx,
			ty = best.ty,
			tz = best.tz,
			ip_x = best.tx,
			ip_y = best.ty,
			aim_x = ax,
			aim_y = ay,
			aim_z = az,
			edge_sign = edge_off,
			clearance = clr,
			blk_name = blk_name,
			blk_x = blk_obs and blk_obs.x or nil,
			blk_y = blk_obs and blk_obs.y or nil,
			d_pudge = best.d_pudge,
			timed_rem = best.rem,
			delta = best.delta,
			t_turn = best.t_turn or 0.0,
			cast_pt = cast_pt,
			confidence = 100,
			status = "TIMED_WAIT",
			is_timed_holding = false,
			should_fire = false,
		}
		if not first_sol then first_sol = sol end
		if not ok then
			sol.status = H.should_wait_creep_gap(px, py, ax, ay, blk_obs, hook_w) and "WAIT_GAP" or "BLOCKED"
		elseif best.delta > 0.010 then
			sol.status = "TIMED_WAIT"
			sol.is_timed_holding = true
			if not wait_sol then wait_sol = sol end
		elseif best.delta >= -0.14 then
			sol.status = "READY"
			sol.should_fire = true
			return sol
		end
	end
	return wait_sol or first_sol
end

function H.predicted_root_time(target, tr, now, defense)
	local land = tr and tr.atos_land_time
	if not land or land <= now or not cfg.timed_sync or not cfg.atos_sync then return end
	local def = defense or H.read_defense(target)
	if def.invuln or def.bkb then return end
	local rec = tr.atos_prediction
	if rec and rec.time == land and rec.area then
		if rec.x then
			local x, y = Entity.GetAbsOriginXYZ(target)
			if not x then return end
			local dt = math.max(0, land - math.max(now, tr.immobile_until or now))
			if NPC.IsRunning(target) and dt > 0 then
				x = x + (tr.svx or tr.vx or 0) * dt
				y = y + (tr.svy or tr.vy or 0) * dt
			end
			if H.dist2d_sq_xy(x, y, rec.x, rec.y) > rec.radius * rec.radius then return end
		end
	elseif def.linken or def.counter or def.mirror or (def.sphere_cd and def.sphere_cd <= land - now) then
		return
	end
	return land
end

function H.hook_reach(range, width, hull)
	return range + width + hull - 18.0
end

function H.solve_hook_for_hero(me, px, py, pz, target, is_ally, lock_target, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_elapsed, now)
	if not H.is_valid_npc(target) then
		return nil
	end
	local t_idx = Entity.GetIndex(target)
	local tr = state.trackers[t_idx]
	local ok_pos, tx, ty, tz, vx, vy, cur_spd, in_fog, fog_age = H.get_target_state_pos(target, tr, now)
	if not ok_pos then
		return nil
	end

	local hull = H.get_hull(target)
	local r_catch = hook_w + hull
	local d_now = H.dist2d_xy(px, py, tx, ty)
	local safety = cfg.obs_safety or 12.0
	local net_d = out_lat + 0.5 * tick_dt

	if (not is_ally) and H.is_pango_unsafe(me, hook_ab, target, tr) then
		return { target = target, status = "BLOCKED", blk_name = "pango_roll", tx = tx, ty = ty, tz = tz, ip_x = tx, ip_y = ty, aim_x = tx, aim_y = ty, aim_z = tz, confidence = 0 }
	end

	local is_timed = false
	local rem_stasis = 0.0
	local stasis_label = nil
	local snap_x, snap_y, snap_die = nil, nil, nil
	if cfg.timed_sync and tr then
		if cfg.timed_stasis and tr.stasis and tr.stasis.die_time > now then
			rem_stasis = tr.stasis.die_time - now
			if not (tr.stasis.early_exit and rem_stasis <= 0.35) then
				is_timed = true
				stasis_label = tr.stasis.label
			end
		elseif tr.snap and tr.snap.die_time > now then
			is_timed = true
			rem_stasis = tr.snap.die_time - now
			stasis_label = tr.snap.kind
			snap_x, snap_y, snap_die = tr.snap.x, tr.snap.y, tr.snap.die_time
			tx, ty = snap_x, snap_y
			vx, vy, cur_spd = 0.0, 0.0, 0.0
		end
	end

	if is_timed then
		local dx_s, dy_s = tx, ty
		if tr and tr.stasis and tr.stasis.drift then
			dx_s = tx + (tr.wind_vx or 0.0) * rem_stasis
			dy_s = ty + (tr.wind_vy or 0.0) * rem_stasis
		end
		local dp_s = H.dist2d_xy(px, py, dx_s, dy_s)
		if dp_s > (max_r + r_catch - 14.0) then
			return { target = target, status = "OUT_OF_RANGE", tx = dx_s, ty = dy_s, tz = tz, ip_x = dx_s, ip_y = dy_s, aim_x = dx_s, aim_y = dy_s, aim_z = tz, confidence = 0 }
		end
		local t_trn = H.calc_turn_time(me, dx_s, dy_s, tz)
		local s_hit = math.max(K.HOOK_START_OFFSET, math.min(dp_s - 12.0, max_r))
		local t_hit = t_trn + cast_pt + net_d + math.max(0.0, s_hit - K.HOOK_START_OFFSET) / hook_spd
		local delta = rem_stasis - t_hit
		local launch_d = t_trn + cast_pt + net_d
		H.collect_obstacles(me, target, px, py, max_r, hook_spd, launch_d, now)
		local clr_ok, ax, ay, az, edge_off, clr, blk_name, blk_obs = H.find_edge_snipe(
			px, py, dx_s, dy_s, tz, hook_spd, hook_w, max_r, safety, launch_d, hull, t_idx, is_ally, true, me, hook_ab, now
		)
		local sol = {
			target = target,
			is_ally = is_ally,
			lock_target = (lock_target == true),
			intent = stasis_label or "STASIS",
			tx = tx,
			ty = ty,
			tz = tz,
			ip_x = dx_s,
			ip_y = dy_s,
			aim_x = ax,
			aim_y = ay,
			aim_z = az,
			snap_x = snap_x,
			snap_y = snap_y,
			snap_die = snap_die,
			edge_sign = edge_off,
			clearance = clr,
			blk_name = blk_name,
			blk_x = blk_obs and blk_obs.x or nil,
			blk_y = blk_obs and blk_obs.y or nil,
			d_pudge = dp_s,
			timed_rem = rem_stasis,
			delta = delta,
			t_turn = t_trn,
			cast_pt = cast_pt,
			r_catch = r_catch,
			confidence = 100,
			status = "TIMED_WAIT",
			is_timed_holding = false,
			should_fire = false,
		}
		if not clr_ok then
			sol.status = H.should_wait_creep_gap(px, py, ax, ay, blk_obs, hook_w) and "WAIT_GAP" or "BLOCKED"
			return sol
		end
		if delta > 0.015 then
			sol.status = "TIMED_WAIT"
			sol.is_timed_holding = true
			return sol
		elseif delta >= -0.14 then
			sol.status = "READY"
			sol.should_fire = true
			return sol
		end
	end

	if (not is_timed) and H.is_invuln_or_out(target) then
		return { target = target, status = "TIMED_WAIT", timed_rem = 0.25, tx = tx, ty = ty, tz = tz, ip_x = tx, ip_y = ty, aim_x = tx, aim_y = ty, aim_z = tz, confidence = 0 }
	end

	local tp_dep_rem = (cfg.timed_sync and cfg.timed_tp and tr and (tr.tp_depart_until or 0.0) > now) and (tr.tp_depart_until - now) or nil
	local is_tp_dep = (not is_ally) and tp_dep_rem ~= nil and tp_dep_rem > 0.05

	local hard_cc_rem = (tr and (tr.hard_cc_until or 0.0) > now) and (tr.hard_cc_until - now) or 0.0
	local is_channelling = H.is_channelling_any(target) and not is_ally
	local is_locked = (hard_cc_rem > 0.05) or is_tp_dep or is_channelling
	local free_p = (tr and tr.has_free_path == true) or false
	local intent = "MOVING"

	local f_rem = (tr and tr.forced and tr.forced.end_time and tr.forced.end_time > now) and (tr.forced.end_time - now) or 0.0
	if is_tp_dep then
		intent = "INTERRUPT_TP"
		vx, vy, cur_spd = 0.0, 0.0, 0.0
	elseif tr and tr.forced and f_rem > 0.02 then
		intent = "FORCED"
		vx, vy, cur_spd = tr.forced.vx, tr.forced.vy, tr.forced.spd
		free_p = tr.forced.free_path == true
	elseif is_locked and hard_cc_rem <= 0.0 then
		vx, vy, cur_spd = 0.0, 0.0, 0.0
		intent = "LOCKED"
	end

	local atos_land = H.predicted_root_time(target, tr, now)
	local lock_rem = (intent ~= "FORCED" and is_locked) and ((hard_cc_rem > 0.0) and hard_cc_rem or 1.5) or 0.0

	local ipx, ipy = tx, ty
	local t_trn = H.calc_turn_time(me, tx, ty, tz)
	local launch_d = t_trn + cast_pt + net_d
	local est_tof = launch_d + math.max(0.0, d_now - K.HOOK_START_OFFSET) / hook_spd
	local forced_hit_ok = true

	local motion
	if tr and not is_ally and not in_fog and not is_locked and not is_timed and not atos_land
		and intent=="MOVING" and d_now>360 and (cfg.weave or cfg.arc or cfg.cover_stop) then
		motion=H.motion_fit(tr,px,py,tx,ty,now,max_r,math.min(r_catch,cfg.cancel_margin or 112),est_tof,hook_spd,launch_d)
	end
	if motion and motion.kind=="RHYTHM" then
		local x,y=H.rhythm_point(motion,now,px,py,launch_d,hook_spd)
		if x then
			local turn=H.calc_turn_time(me,x,y,tz)
			x,y=H.rhythm_point(motion,now,px,py,turn+cast_pt+net_d,hook_spd)
		end
		if x then motion.x,motion.y=x,y else motion=nil end
	end
	if motion and motion.kind=="ARC" then
		local t=est_tof
		for i=1,3 do
			local ax,ay=H.arc_point(motion,tx,ty,t)
			local turn=H.calc_turn_time(me,ax,ay,tz)
			t=turn+cast_pt+net_d+math.max(0,H.dist2d_xy(px,py,ax,ay)-K.HOOK_START_OFFSET)/hook_spd
		end
		if math.abs(t*motion.omega)>3.4 then motion=nil end
		if motion and cfg.wall_slide and not free_p then
			H.refresh_local_trees(tx,ty,tz,now)
			for i=1,5 do
				local x,y=H.arc_point(motion,tx,ty,t*i/5)
				if H.is_point_blocked(x,y,tz,hull) then motion=nil break end
			end
		end
		if motion then motion.tof=t end
	end
	if motion then
		if motion.band then
			ipx,ipy=px+motion.dx*motion.dist,py+motion.dy*motion.dist
		elseif motion.kind=="RHYTHM" then
			ipx,ipy=motion.x,motion.y
		else
			ipx,ipy=H.arc_point(motion,tx,ty,motion.tof)
		end
		t_trn=H.calc_turn_time(me,ipx,ipy,tz)
		launch_d=t_trn+cast_pt+net_d
		est_tof=launch_d+math.max(0,H.dist2d_xy(px,py,ipx,ipy)-K.HOOK_START_OFFSET)/hook_spd
	elseif intent == "FORCED" and tr and tr.forced then
		local ok_fi, fx_i, fy_i, ft_i = H.solve_forced_intercept(px, py, tx, ty, vx, vy, f_rem, launch_d, hook_spd, max_r)
		ipx, ipy, est_tof = fx_i, fy_i, ft_i
		forced_hit_ok = ok_fi
		t_trn = H.calc_turn_time(me, ipx, ipy, tz)
		launch_d = t_trn + cast_pt + net_d
		ok_fi, fx_i, fy_i, ft_i = H.solve_forced_intercept(px, py, tx, ty, vx, vy, f_rem, launch_d, hook_spd, max_r)
		ipx, ipy, est_tof = fx_i, fy_i, ft_i
		forced_hit_ok = ok_fi
	elseif (not is_tp_dep) and cur_spd > 15.0 then
		for _ = 1, 3 do
			local walk_t = math.max(0.0, est_tof - lock_rem)
			if atos_land then
				walk_t = math.min(walk_t, math.max(0.0, atos_land - now))
			end
			if tr and (not tr.forced) and tr.ang_vel and tr.ang_vel > 3.2 and (tr.face_vel_dot or 1.0) < 0.45 then
				walk_t = walk_t * 0.65
			end
			ipx, ipy = H.step_trajectory(tx, ty, tz, vx, vy, walk_t, free_p, hull, now)
			local nd = H.dist2d_xy(px, py, ipx, ipy)
			t_trn = H.calc_turn_time(me, ipx, ipy, tz)
			launch_d = t_trn + cast_pt + net_d
			est_tof = launch_d + math.max(0.0, nd - K.HOOK_START_OFFSET) / hook_spd
		end
	end

	if (not is_ally) and cfg.protect_team_cc and tr and (tr.protect_team_cc_until or 0.0) > now then
		local t_cc_rem = tr.protect_team_cc_until - now
		local t_first = launch_d + math.max(0.0, math.max(K.HOOK_START_OFFSET, H.dist2d_xy(px, py, ipx, ipy) - r_catch) - K.HOOK_START_OFFSET) / hook_spd
		if t_first < (t_cc_rem - tick_dt) then
			return { target = target, status = "TEAM_CC", timed_rem = t_cc_rem, tx = tx, ty = ty, tz = tz, ip_x = ipx, ip_y = ipy, aim_x = ipx, aim_y = ipy, aim_z = tz, r_catch = r_catch, confidence = 0 }
		end
	end

	local d_ip = H.dist2d_xy(px, py, ipx, ipy)
	if is_tp_dep then
		local t_tp_reach = launch_d + math.max(0.0, d_ip - (r_catch - 14.0)) / hook_spd
		if t_tp_reach > (tp_dep_rem - 0.025) then
			return { target = target, status = "OUT_OF_RANGE", tx = tx, ty = ty, tz = tz, ip_x = ipx, ip_y = ipy, aim_x = ipx, aim_y = ipy, aim_z = tz, confidence = 0 }
		end
	end

	local max_reach = H.hook_reach(max_r, hook_w, hull)
	if d_ip > max_reach then
		return { target = target, status = "OUT_OF_RANGE", tx = tx, ty = ty, tz = tz, ip_x = ipx, ip_y = ipy, aim_x = ipx, aim_y = ipy, aim_z = tz, confidence = 0 }
	end

	local aim_dist = math.min(max_r, math.max(120.0, d_ip))
	local ddx, ddy = H.norm2d(ipx - px, ipy - py)
	if ddx == 0.0 and ddy == 0.0 then
		ddx, ddy = H.norm2d(tx - px, ty - py)
	end
	if ddx == 0.0 and ddy == 0.0 then
		local _, my_deg = Entity.GetRotationPYR(me)
		local mr = (my_deg or 0.0) * (math.pi / 180.0)
		ddx, ddy = math.cos(mr), math.sin(mr)
	end
	local aim_x = px + ddx * aim_dist
	local aim_y = py + ddy * aim_dist

	H.collect_obstacles(me, target, px, py, max_r, hook_spd, launch_d, now)
	local clr_ok,out_ax,out_ay,out_az,edge_off,clr,blk_name,blk_obs
	if motion and motion.band then
		local check=math.min(max_r,motion.far+motion.band)
		clr_ok,blk_name,clr,blk_obs=H.is_corridor_clear(px,py,aim_x,aim_y,hook_spd,hook_w,max_r,safety,launch_d,
			px+motion.dx*check,py+motion.dy*check,hull,false,false,true,me,hook_ab,now)
		out_ax,out_ay,out_az,edge_off=aim_x,aim_y,tz,0
	else
		clr_ok,out_ax,out_ay,out_az,edge_off,clr,blk_name,blk_obs=H.find_edge_snipe(
			px,py,ipx,ipy,tz,hook_spd,hook_w,max_r,safety,launch_d,hull,t_idx,is_ally,lock_target,me,hook_ab,now)
	end

	if clr_ok and cfg.weave_exit and motion and motion.kind=="WEAVE" and motion.leg then
		local dx,dy,shift,envelope=H.exit_window(motion,px,py,tx,ty,now,launch_d,hook_spd,r_catch)
		if dx then
			local sx,sy=px+dx*aim_dist,py+dy*aim_dist
			local turn=H.calc_turn_time(me,sx,sy,tz)
			if turn<=t_trn+0.5*tick_dt then
				local delay=turn+cast_pt+net_d
				local check=math.min(max_r,motion.far+envelope)
				local pass,_,margin=H.is_corridor_clear(px,py,sx,sy,hook_spd,hook_w,max_r,safety,delay,
					px+dx*check,py+dy*check,hull,false,false,true,me,hook_ab,now)
				if pass then
					motion.base_x,motion.base_y=motion.dx,motion.dy
					motion.dx,motion.dy,motion.shift,motion.envelope=dx,dy,shift,envelope
					aim_x,aim_y,ipx,ipy=sx,sy,sx,sy
					out_ax,out_ay,clr=sx,sy,margin
					t_trn,launch_d=turn,delay
					est_tof=delay+math.max(0,d_ip-K.HOOK_START_OFFSET)/hook_spd
				end
			end
		end
	end
	if clr_ok and edge_off == 0.0 then
		out_ax, out_ay, out_az = aim_x, aim_y, H.ground_z(aim_x, aim_y, tz)
	elseif clr_ok and H.dist2d_xy(px, py, out_ax, out_ay) < 120.0 then
		local ex, ey = H.norm2d(out_ax - px, out_ay - py)
		if ex ~= 0.0 or ey ~= 0.0 then
			out_ax = px + ex * 120.0
			out_ay = py + ey * 120.0
			out_az = H.ground_z(out_ax, out_ay, tz)
		end
	end

	local conf = 95
	local base_thresh = cfg.min_conf or 45
	local eff_thresh = base_thresh
	local is_curved_dive = (intent == "FORCED" and tr and tr.forced and tr.forced.kind == "ICARUS_DIVE")
	if motion then
		if motion.band then
			conf=math.floor((motion.kind=="WEAVE" and 92 or 83)-24*motion.band/r_catch)
		elseif motion.kind=="RHYTHM" then
			conf=69
		else
			conf=math.floor(85-6*math.abs(motion.omega*est_tof))
		end
		local ramp=H.clamp((hold_elapsed or 0)/math.max(0.08,(cfg.fast_cap or 320)*0.001),0,1)
		eff_thresh=math.floor(base_thresh-math.max(0,base_thresh-45)*ramp)
	elseif is_locked or is_tp_dep or d_now <= 185.0 or cur_spd <= 22.0
		or (intent == "FORCED" and forced_hit_ok and not is_curved_dive)
		or (lock_rem >= math.max(0.0, est_tof - 0.04))
	then
		conf = 100
		if intent == "MOVING" and cur_spd <= 22.0 then intent = "STATIC" end
		if is_locked and intent == "MOVING" then intent = "LOCKED" end
	else
		local score = 92.0
		if is_curved_dive or (intent == "FORCED" and not forced_hit_ok) then
			score = 52.0
		end
		if atos_land and (atos_land - now) <= (est_tof + 0.08) then
			score = math.min(96.0, score + 6.0)
		end
		if tr then
			score = score - math.min(24.0, (tr.ang_vel or 0.0) * 6.0)
			if (tr.face_vel_dot or 1.0) < 0.70 then
				score = score - (0.70 - tr.face_vel_dot) * 28.0
			end
			score = score - (tr.juke_score or 0.0) * 22.0
		end
		score = score - math.min(18.0, math.max(0.0, est_tof - 0.45) * 20.0)
		if in_fog then
			score = score - math.min(22.0, (fog_age or 0.0) * 14.0)
		end
		if clr_ok and clr > 28.0 then
			score = score + 6.0
		end
		conf = math.floor(H.clamp(score, 10.0, 99.0))
		local cap_s = math.max(0.08, (cfg.fast_cap or 320) * 0.001)
		local ramp = H.clamp((hold_elapsed or 0.0) / cap_s, 0.0, 1.0)
		eff_thresh = math.floor(base_thresh - math.max(0.0, base_thresh - 45.0) * ramp)
	end

	local sol = {
		target = target,
		is_ally = is_ally,
		lock_target = (lock_target == true),
		intent = intent,
		tx = tx,
		ty = ty,
		tz = tz,
		ip_x = ipx,
		ip_y = ipy,
		aim_x = out_ax,
		aim_y = out_ay,
		aim_z = out_az,
		edge_sign = edge_off,
		clearance = clr,
		blk_name = blk_name,
		blk_x = blk_obs and blk_obs.x or nil,
		blk_y = blk_obs and blk_obs.y or nil,
		d_pudge = d_ip,
		vx = vx,
		vy = vy,
		spd = cur_spd,
		atos_land_time = atos_land,
		t_turn = t_trn,
		cast_pt = cast_pt,
		r_catch = r_catch,
		confidence = conf,
		eff_thresh = eff_thresh,
		model = motion and motion.kind,
		motion = motion,
		should_fire = false,
	}

	if not clr_ok then
		sol.status = H.should_wait_creep_gap(px, py, out_ax, out_ay, blk_obs, hook_w) and "WAIT_GAP" or "BLOCKED"
		return sol
	end
	if not motion and not is_ally and not in_fog and not is_locked and not atos_land and intent=="MOVING"
		and d_now>500 and tr and tr.reversal and now-tr.reversal.t<=math.min(0.06,1.5*tick_dt) then
		sol.status,sol.recheck="WAIT_CONF",true
		return sol
	end
	if conf >= eff_thresh then
		sol.status = "READY"
		sol.should_fire = true
	else
		sol.status = "WAIT_CONF"
	end
	return sol
end

function H.enemy_candidate(me, u, allow_fog, extras_only)
	if not u or u == me or not H.is_valid_npc(u) or Entity.IsSameTeam(me,u) or not Entity.IsAlive(u)
		or (not allow_fog and Entity.IsDormant(u)) or NPC.HasModifier(u,"modifier_monkey_king_fur_army_soldier") then return false end
	if (NPC.GetUnitName(u) or ""):find("lone_druid_bear",1,true) then return cfg.extra_bear end
	if NPC.HasModifier(u,"modifier_arc_warden_tempest_double") then return cfg.extra_tempest end
	if NPC.HasModifier(u,"modifier_vengefulspirit_command_aura_illusion") then return cfg.extra_venge end
	return not extras_only and NPC.IsHero(u) and not NPC.IsIllusion(u)
end

function H.extra_target_distance(me,u,x,y,radius,best,locked,weight)
	if not u or u==me or not H.is_valid_npc(u) or Entity.IsDormant(u) then return end
	local ux,uy = Entity.GetAbsOriginXYZ(u)
	if not ux then return end
	local d = H.dist2d_xy(x,y,ux,uy)
	if d > radius then return end
	if u == locked then d = d * weight end
	if d < best and H.enemy_candidate(me,u,false,true) then return d,ux,uy end
end

function H.pick_best_enemy(me, px, py, cur_x, cur_y, cur_r, max_r, hook_w, now)
	local all_h = state.hero_list or Heroes.GetAll()
	if not all_h then return nil end
	local best_h = nil
	local best_score = 999999.0
	local cur_locked = state.last_sol and (not state.last_sol.is_ally) and state.last_sol.target or nil
	local search = max_r + math.max(hook_w + 180, cfg.approach and cfg.approach_q and cfg.approach_limit or 0)

	for i = 1, #all_h do
		local h = all_h[i]
		if H.enemy_candidate(me,h,true) then
			local tr = state.trackers[Entity.GetIndex(h)]
			local ok, tx, ty = H.get_target_state_pos(h, tr, now)
			if ok then
				local dc = H.dist2d_xy(cur_x, cur_y, tx, ty)
				local dp = H.dist2d_xy(px, py, tx, ty)
				if dc <= cur_r and dp <= search then
					local score = dc
					if h == cur_locked then
						score = score * 0.80
					end
					if tr and (tr.hard_cc_until or 0.0) > now + 0.15 then
						score = score * 0.88
					end
					if tr and (tr.tp_depart_until or 0.0) > now + 0.15 then
						score = score * 0.72
					end
					if score < best_score then
						best_score = score
						best_h = h
					end
				end
			end
		end
	end
	if best_score>0 and cfg.extra_bear and Entity and Entity.GetUnitsInRadius then
		local units = Entity.GetUnitsInRadius(me, math.max(max_r + 300,search), Enum.TeamType.TEAM_ENEMY, false, true)
		if units then
			for i = 1, #units do
				local u = units[i]
				local sc,ux,uy = H.extra_target_distance(me,u,cur_x,cur_y,cur_r,best_score,cur_locked,0.80)
				if sc and H.dist2d_xy(px,py,ux,uy) <= search then
					best_score,best_h = sc,u
				end
			end
		end
	end
	return best_h
end

function H.count_heroes_around(me, wx, wy, rad, first_enemy)
	local all_h = state.hero_list or Heroes.GetAll()
	local enemies, allies = 0, 0
	if not all_h then return 0, 0 end
	local r2 = rad * rad
	for i = 1, #all_h do
		local h = all_h[i]
		if h and h ~= me and H.is_valid_npc(h) and Entity.IsAlive(h) and not NPC.IsIllusion(h) and not Entity.IsDormant(h) and not NPC.HasModifier(h, "modifier_monkey_king_fur_army_soldier") then
			local hx, hy = Entity.GetAbsOriginXYZ(h)
			if hx and H.dist2d_sq_xy(wx, wy, hx, hy) <= r2 then
				if Entity.IsSameTeam(me, h) then
					allies = allies + 1
				else
					if first_enemy then return 1, allies end
					enemies = enemies + 1
				end
			end
		end
	end
	return enemies, allies
end

function H.is_inside_enemy_tower(me, wx, wy, pad)
	if not Towers or type(Towers.GetAll) ~= "function" then
		return false
	end
	local list = state.tower_list
	if not list then
		list = Towers.GetAll()
		state.tower_list = list
	end
	if not list then return false end
	for i = 1, #list do
		local t = list[i]
		if t and H.is_valid_npc(t) and Entity.IsAlive(t) and not Entity.IsSameTeam(me, t) then
			local tx, ty = Entity.GetAbsOriginXYZ(t)
			if tx then
				local tr = (NPC.GetAttackRange and NPC.GetAttackRange(t) or 700.0) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(t) or 0.0) + (pad or 0.0)
				if H.dist2d_sq_xy(wx, wy, tx, ty) <= tr * tr then
					return true
				end
			end
		end
	end
	return false
end

function H.pick_best_ally(me, px, py, cur_x, cur_y, cur_r, max_r, hook_w, now)
	local all_h = state.hero_list or Heroes.GetAll()
	if not all_h then return nil end
	local skip_chan = cfg.ally_skip_chan
	local best_h = nil
	local best_score = 999999.0

	for i = 1, #all_h do
		local h = all_h[i]
		if h and h ~= me and H.is_valid_npc(h) and Entity.IsSameTeam(me, h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) and not NPC.HasModifier(h, "modifier_monkey_king_fur_army_soldier") then
			local hx, hy = Entity.GetAbsOriginXYZ(h)
			if hx and hy then
				local dc = H.dist2d_xy(cur_x, cur_y, hx, hy)
				local dp = H.dist2d_xy(px, py, hx, hy)
				if dc <= cur_r and dp <= (max_r + hook_w + 120.0) then
					if skip_chan and (H.is_channelling_any(h)) and dc > 140.0 then
					else
						local tr = state.trackers[Entity.GetIndex(h)]
						local score = dc
						if tr and tr.ally_prio_cc then
							score = score * 0.40
						elseif (tr and (tr.hard_cc_until or 0.0) > now + 0.20) or NPC.IsStunned(h) then
							score = score * 0.62
						end
						local mhp = Entity.GetMaxHealth(h) or 1
						local hp_pct = (Entity.GetHealth(h) or mhp) / math.max(1, mhp)
						if hp_pct <= 0.35 then
							score = score * 0.72
						end
						if score < best_score then
							best_score = score
							best_h = h
						end
					end
				end
			end
		end
	end
	return best_h
end

function H.q_wait(key,now)
	if state.hold_mode~="ENEMY" and state.hold_mode~="COMBO" then return end
	local q=state.qlog
	if not q then q={} state.qlog=q end
	if q.reason~=key or not q.last or now<q.last or now-q.last>0.15 then q.start=now end
	q.reason,q.last=key,now
end

function H.q_decision(sol,now)
	if not sol then H.q_wait("bp_qlog_none",now) return end
	local s=sol.status
	if s=="WAIT_CONF" then H.q_wait(sol.recheck and "bp_qlog_turn" or "bp_qlog_move",now)
	elseif s=="BLOCKED" or s=="WAIT_GAP" then H.q_wait("bp_qlog_block",now)
	elseif s=="OUT_OF_RANGE" then H.q_wait("bp_qlog_reach",now)
	elseif s=="READY" then H.q_wait("bp_qlog_ready",now)
	else H.q_wait("bp_qlog_time",now) end
end

function H.q_order(sol)
	local q=state.qlog or {}
	state.qlog=q
	q.aim=sol.motion and sol.motion.shift and "bp_weave_exit" or sol.model=="RHYTHM" and "bp_qlog_rhythm" or sol.model=="WEAVE" and "bp_weave" or sol.model=="ARC" and "bp_arc" or sol.model=="WINDOW" and "bp_cover_stop"
		or sol.intent=="STATIC" and "bp_qlog_still" or sol.intent=="MOVING" and "bp_qlog_normal" or "bp_qlog_special"
	q.cancel=nil
end

function H.arm_pending_cast(me, hook_ab, sol, now, was_auto_tp, mode_tag)
	if mode_tag=="ENEMY" or mode_tag=="COMBO_Q" then H.q_order(sol) end
	state.combo.entry_walk = nil
	local px, py = Entity.GetAbsOriginXYZ(me)
	local dx, dy = H.norm2d(sol.aim_x - px, sol.aim_y - py)
	local tr = (sol.target and H.is_valid_npc(sol.target)) and state.trackers[Entity.GetIndex(sol.target)] or nil
	state.pending_cast = {
		active = true,
		target = sol.target,
		tp_idx = sol.tp_idx,
		is_reincarn = sol.is_reincarn == true,
		was_auto_tp = was_auto_tp == true,
		is_ally = sol.is_ally == true,
		lock_target = (sol.lock_target ~= false),
		allow_unit = sol.allow_unit,
		mode_tag = mode_tag or "ENEMY",
		aim_x = sol.aim_x,
		aim_y = sol.aim_y,
		aim_z = sol.aim_z,
		ip_x = sol.ip_x or sol.aim_x,
		ip_y = sol.ip_y or sol.aim_y,
		snap_x = sol.snap_x,
		snap_y = sol.snap_y,
		snap_die = sol.snap_die,
		dir_x = dx,
		dir_y = dy,
		launch_tx = sol.tx,
		launch_ty = sol.ty,
		launch_vx = (tr and tr.svx) or sol.vx or 0.0,
		launch_vy = (tr and tr.svy) or sol.vy or 0.0,
		atos_land_time = sol.atos_land_time,
		intent = sol.intent,
		motion = sol.motion,
		edge_sign = sol.edge_sign or 0.0,
		first_t = now,
		order_t = now,
		cast_issue_t = now,
		init_turn_t = sol.t_turn or 0.12,
		cast_pt = sol.cast_pt or 0.30,
		stream_t = now,
		stream_count = 0,
		juke_ticks = 0,
	}
	state.last_cast_time = now
	local out, _, tick = H.get_latencies()
	local speed = H.get_hook_params(me, hook_ab)
	local flight = H.dist2d_xy(px, py, sol.aim_x, sol.aim_y) / speed
	local due = now + (sol.t_turn or 0.12) + (sol.cast_pt or 0.3) + out + flight
	state.combo.intent = { target = sol.target, rescue = sol.is_ally, issued = now, speed = speed,
		owner = not was_auto_tp and state.hold_mode or nil, cast = state.pending_cast,
		expires = math.max(now + 2.2, due + 0.35), watch_until = due + math.max(0.16, out + 3 * tick) }
	H.issue_hook_cast(hook_ab, sol.aim_x, sol.aim_y, sol.aim_z)
	H.trace("CAST", string.format("%s %s -> %.0fu conf=%d edge=%.0f", tostring(mode_tag), tostring(sol.model or sol.intent), sol.d_pudge or 0, sol.confidence or 100, sol.edge_sign or 0))
end

function H.trigger_stop(me, mode_label, reason, now)
	if H.is_channelling_any(me) or H.is_dodger_mining(me) or NPC.HasModifier(me, "modifier_pudge_dismember") then
		return
	end
	if H.issue_stop(me) then
		local shot=state.combo.intent
		if shot and state.qlog and (shot.owner=="ENEMY" or shot.owner=="COMBO") then
			state.qlog.reason,state.qlog.last=nil,nil
			state.qlog.cancel=reason:find("JUKE",1,true) and "bp_qlog_cut"
				or reason:find("OBS:",1,true) and "bp_qlog_obstacle" or "bp_qlog_cancel"
		end
		state.combo.intent = nil
		state.last_sol, state.hud.aim_until = nil, 0
		H.trace("CANCEL", tostring(mode_label) .. " | " .. tostring(reason))
	end
end

function H.check_cast_corridor_strict(me, hook_ab, c, px, py, excl, ref_x, ref_y, hull, hook_spd, hook_w, max_r, dt_spawn, now)
	if c.motion and c.motion.band then
		local check=math.min(max_r,c.motion.far+(c.motion.envelope or c.motion.band))
		ref_x,ref_y=px+c.dir_x*check,py+c.dir_y*check
	end
	H.collect_obstacles(me, excl, px, py, max_r, hook_spd, dt_spawn, now)
	local strict_safety = math.min(cfg.obs_safety or 12.0, 6.0)
	local ok, blk = H.is_corridor_clear(
		px, py, c.aim_x, c.aim_y, hook_spd, hook_w, max_r, strict_safety, dt_spawn, ref_x, ref_y, hull, true, c.is_ally, c.lock_target ~= false, me, hook_ab, now, nil, c.allow_unit
	)
	return (not ok), blk
end

function H.eval_juke_against_cast(c, me, px, py, target, hook_spd, hook_w, max_r, t_base, now)
	if c.snap_x and c.snap_y and c.snap_die and c.snap_die > now then
		local hull = H.get_hull(target)
		local r_catch = hook_w + hull
		local s_raw, perp_raw = H.point_to_ray_2d(c.snap_x, c.snap_y, px, py, c.dir_x, c.dir_y)
		local ui_tol = cfg.cancel_margin or 112.0
		local r_tol = H.clamp(ui_tol, 72.0, r_catch - 2.0)
		local min_s = K.HOOK_START_OFFSET - r_catch + 10.0
		local oor = (s_raw < min_s) or (s_raw > max_r + r_catch - 14.0)
		return oor, (perp_raw > r_tol), perp_raw, s_raw, min_s, r_catch
	end

	local idx = Entity.GetIndex(target)
	local tr = state.trackers[idx]
	local ok_p, tx, ty, tz, vx, vy, spd = H.get_target_state_pos(target, tr, now)
	if not ok_p then
		return false, false, 0.0
	end
	local hull = H.get_hull(target)
	local r_catch = hook_w + hull
	local cc_rem = (tr and (tr.hard_cc_until or 0.0) > now) and (tr.hard_cc_until - now) or 0.0
	local tp_rem = (c.intent == "INTERRUPT_TP" and tr and (tr.tp_depart_until or 0.0) > now) and (tr.tp_depart_until - now) or 0.0
	local is_locked = (cc_rem > 0.05) or (tp_rem > 0.05)
	local lock_rem = is_locked and math.max(cc_rem, tp_rem) or 0.0
	local free_p = (tr and tr.has_free_path == true) or (tr and tr.forced and tr.forced.free_path == true) or false
	local f_rem = (tr and tr.forced and tr.forced.end_time and tr.forced.end_time > now) and (tr.forced.end_time - now) or 0.0
	if f_rem > 0.02 then
		vx, vy, spd = tr.forced.vx, tr.forced.vy, tr.forced.spd
		is_locked = false
		lock_rem = 0.0
	end
	local approx_d = H.dist2d_xy(px, py, tx, ty)
	local rem_tof = t_base + math.max(0.0, approx_d - K.HOOK_START_OFFSET) / hook_spd
	if is_locked and lock_rem >= rem_tof - 0.04 then
		vx, vy, spd = 0.0, 0.0, 0.0
	end
	if c.motion and tr and f_rem<=0 and not is_locked and not tr.fog_entry_t and not tr.stasis then
		local band=c.motion
		if band.kind=="WEAVE" and cfg.weave then
			local ahead,side=H.point_to_ray_2d(tx,ty,px,py,band.base_x or c.dir_x,band.base_y or c.dir_y)
			if side<=band.band+3 and ahead>=band.near-45 and ahead<=math.min(max_r,band.far+45) then
				return false,false,side,ahead,0,r_catch
			end
		elseif band.kind=="RHYTHM" and cfg.weave and tr.motion==band.z and H.repeating_path(band.z,now,tx,ty,band.period,32) then
			local x,y=H.rhythm_point(band,now,px,py,t_base,hook_spd)
			if x then
				local ahead,side=H.point_to_ray_2d(x,y,px,py,c.dir_x,c.dir_y)
				return ahead<0 or ahead>max_r+r_catch-14,side>math.min(cfg.cancel_margin or 112,r_catch-2),side,ahead,0,r_catch
			end
		elseif band.kind=="ARC" and cfg.arc and tr.motion and tr.raw_spd>=75 then
			local arc=H.arc_fit(tr.motion,tx,ty,now)
			if arc and math.abs(arc.omega-band.omega)<0.35*math.abs(band.omega) then
				local t=rem_tof
				local ahead,side
				for i=1,3 do
					local ax,ay=H.arc_point(arc,tx,ty,t)
					ahead,side=H.point_to_ray_2d(ax,ay,px,py,c.dir_x,c.dir_y)
					t=t_base+math.max(0,ahead-K.HOOK_START_OFFSET)/hook_spd
				end
				return ahead<0 or ahead>max_r+r_catch-14,side>math.min(cfg.cancel_margin or 112,r_catch-2),side,ahead,0,r_catch
			end
		end
	end
	local walk_tof = math.max(0.0, rem_tof - lock_rem)
	if f_rem > 0.02 then
		walk_tof = math.min(walk_tof, f_rem)
	end
	local root = c.atos_land_time and c.atos_land_time > now and H.predicted_root_time(target, tr, now)
	if root then
		walk_tof = math.min(walk_tof, math.max(0.0, root - now - lock_rem))
	end
	local pred_x, pred_y = tx, ty
	if spd > 15.0 and walk_tof > 0.005 then
		pred_x, pred_y = H.step_trajectory(tx, ty, tz, vx, vy, walk_tof, free_p, hull, now)
	end
	local s_raw, perp_raw = H.point_to_ray_2d(pred_x, pred_y, px, py, c.dir_x, c.dir_y)
	local d4d
	if f_rem > 0.02 then
		local t_arr = t_base + math.max(0.0, s_raw - K.HOOK_START_OFFSET) / hook_spd
		if t_arr >= f_rem then
			d4d = perp_raw
		else
			d4d = H.swept_sphere_4d(px, py, c.dir_x, c.dir_y, hook_spd, t_base, f_rem, tx, ty, vx, vy)
		end
	else
		d4d = H.swept_sphere_4d_locked(
			px, py, c.dir_x, c.dir_y, hook_spd, t_base, lock_rem,
			math.max(0.05, (max_r - K.HOOK_START_OFFSET) / hook_spd), tx, ty, vx, vy
		)
	end
	local eff_miss = root and math.min(d4d, perp_raw) or d4d
	local ui_tol = cfg.cancel_margin or 112.0
	local r_tol = H.clamp(ui_tol, 72.0, r_catch - 2.0)
	local min_s = K.HOOK_START_OFFSET - r_catch + 10.0
	local oor = (s_raw < min_s) or (s_raw > max_r + r_catch - 14.0)
	return oor, (eff_miss > r_tol), eff_miss, s_raw, min_s, r_catch
end

function H.is_timed_intent(intent)
	return intent == "EUL" or intent == "WIND_WAKER" or intent == "TORNADO" or intent == "CYCLONE"
		or intent == "ASTRAL" or intent == "DISRUPTION" or intent == "PHASE_SHIFT"
		or intent == "NIGHTMARE" or intent == "SONG" or intent == "STASIS"
		or intent == "GLIMPSE" or intent == "SOF" or intent == "TP_ARRIVAL" or intent == "REINCARN"
end

function H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, reason, is_obs, now)
	local min_rem = is_obs and (out_lat + tick_dt * 0.5) or (out_lat + tick_dt)
	if rem_server <= min_rem then
		return false
	end
	H.trigger_stop(me, "CastPhase", reason, now)
	ac.cancel_requested = true
	return true
end

function H.try_turn_reaim(me, hook_ab, pc, px, py, pz, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now, urgent_blk)
	if not cfg.turn_reaim then
		return false
	end
	if (pc.stream_count or 0) >= 2 or pc.tp_idx or pc.is_reincarn or not pc.target or not H.is_valid_npc(pc.target) then
		return false
	end
	if (not urgent_blk) and (now - (pc.stream_t or 0.0)) < 0.050 then
		return false
	end
	local tx, ty = Entity.GetAbsOriginXYZ(pc.target)
	if not tx then return false end
	if not urgent_blk then
		local dt_iss = math.max(0.0, now - (pc.cast_issue_t or now))
		local ex = (pc.launch_tx or tx) + (pc.launch_vx or 0.0) * dt_iss
		local ey = (pc.launch_ty or ty) + (pc.launch_vy or 0.0) * dt_iss
		if H.dist2d_xy(tx, ty, ex, ey) <= 42.0 then
			return false
		end
	end
	local re = H.solve_hook_for_hero(me, px, py, pz, pc.target, pc.is_ally, pc.lock_target ~= false, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now)
	if not re or re.is_timed_holding then
		if not urgent_blk and re and re.is_timed_holding then
			H.trigger_stop(me, "TurnPhase", "TURN_TIMED", now)
			pc.active = false
			return true
		end
		return false
	end
	local min_shift = urgent_blk and 16.0 or 48.0
	if re.should_fire and ((pc.edge_sign or 0.0) * (re.edge_sign or 0.0)) >= -1.0 and H.dist2d_xy(re.aim_x, re.aim_y, pc.aim_x, pc.aim_y) > min_shift then
		local tr = state.trackers[Entity.GetIndex(pc.target)]
		pc.aim_x, pc.aim_y, pc.aim_z = re.aim_x, re.aim_y, re.aim_z
		pc.ip_x, pc.ip_y = re.ip_x, re.ip_y
		pc.motion = re.motion
		if pc.mode_tag=="ENEMY" or pc.mode_tag=="COMBO_Q" then H.q_order(re) end
		pc.dir_x, pc.dir_y = H.norm2d(re.aim_x - px, re.aim_y - py)
		pc.edge_sign = re.edge_sign or 0.0
		pc.launch_tx, pc.launch_ty = tx, ty
		pc.launch_vx = (tr and tr.svx) or re.vx or 0.0
		pc.launch_vy = (tr and tr.svy) or re.vy or 0.0
		pc.stream_count = (pc.stream_count or 0) + 1
		pc.stream_t = now
		pc.order_t = now
		pc.cast_issue_t = now
		state.last_sol = re
		H.issue_hook_cast(hook_ab, re.aim_x, re.aim_y, re.aim_z)
		return true
	end
	return false
end

function H.tick_cast_guard(me, hook_ab, new_sim_tick, now)
	local in_phase = Ability.IsInAbilityPhase(hook_ab)
	local ac = state.active_cast
	local pc = state.pending_cast
	local out_lat, in_lat, tick_dt = H.get_latencies()
	local hook_spd, hook_w, cast_pt, max_r = H.get_hook_params(me, hook_ab)
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	if not px then return end
	local hold_el = (state.hold_start_t and state.hold_start_t > 0.0) and math.max(0.0, now - state.hold_start_t) or 0.40

	if in_phase then
		if not ac.in_phase then
			if pc.active then
				state.active_cast = {
					in_phase = true,
					is_ours = true,
					target = pc.target,
					tp_idx = pc.tp_idx,
					is_reincarn = pc.is_reincarn,
					was_auto_tp = pc.was_auto_tp,
					is_ally = pc.is_ally,
					lock_target = (pc.lock_target ~= false),
					allow_unit = pc.allow_unit,
					aim_x = pc.aim_x,
					aim_y = pc.aim_y,
					aim_z = pc.aim_z,
					ip_x = pc.ip_x,
					ip_y = pc.ip_y,
					snap_x = pc.snap_x,
					snap_y = pc.snap_y,
					snap_die = pc.snap_die,
					dir_x = pc.dir_x,
					dir_y = pc.dir_y,
					atos_land_time = pc.atos_land_time,
					intent = pc.intent,
					motion = pc.motion,
					edge_sign = pc.edge_sign,
					cast_pt = cast_pt,
					start_time = now,
					juke_ticks = 0,
					cancel_requested = false,
				}
				pc.active = false
			else
				state.active_cast = { in_phase = true, is_ours = false, start_time = now }
			end
			ac = state.active_cast
		end

		if not ac.is_ours or ac.cancel_requested then
			return
		end
		if cfg.never_manual and now < (state.manual_hook_until or 0.0) then
			return
		end
		if not cfg.stop_cancel then
			return
		end
		local rem_server = (ac.cast_pt or 0.30) - (now - (ac.start_time or now)) - math.min(in_lat, 0.055)
		local obs_can_stop = rem_server > (out_lat + tick_dt * 0.5)
		if not obs_can_stop then return end
		local juke_can_stop = rem_server > (out_lat + tick_dt)
		local dt_spawn = math.max(0.0, (ac.cast_pt or 0.30) - (now - (ac.start_time or now)))

		if ac.tp_idx then
			local rec = state.tp_particles[ac.tp_idx]
			if not rec then
				H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "TP_CANCELLED", false, now)
				return
			end
			local rx, ry = H.resolve_tp_pos(rec, now)
			rx, ry = rx or ac.ip_x, ry or ac.ip_y
			if rec.landed and rec.source and H.is_valid_npc(rec.source) and not Entity.IsDormant(rec.source) then
				local lsx, lsy = Entity.GetAbsOriginXYZ(rec.source)
				if lsx and H.dist2d_xy(lsx, lsy, rx, ry) > 260.0 then
					H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "TP_LANDED_FAR", false, now)
					return
				end
			end
			ac.allow_unit = H.tp_allow_carrier(me, hook_ab, rec)
			local thull = (rec.source and H.is_valid_npc(rec.source)) and H.get_hull(rec.source) or K.HERO_HULL_DEF
			local blk, bname = H.check_cast_corridor_strict(me, hook_ab, ac, px, py, rec.source, rx, ry, thull, hook_spd, hook_w, max_r, dt_spawn, now)
			if blk then
				H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "OBS:" .. tostring(bname), true, now)
				return
			end
			if juke_can_stop and not rec.landed then
				local dp = H.dist2d_xy(px, py, rx, ry)
				local s_tp = math.max(K.HOOK_START_OFFSET, math.min(dp, max_r))
				local delta = (rec.arrival_time - now) - (dt_spawn + math.max(0.0, s_tp - K.HOOK_START_OFFSET) / hook_spd)
				local s_raw, perp_raw = H.point_to_ray_2d(rx, ry, px, py, ac.dir_x, ac.dir_y)
				local r_tol = H.clamp(cfg.cancel_margin or 112.0, 72.0, hook_w + thull - 2.0)
				if delta < -0.22 or delta > 0.10 or perp_raw > r_tol or s_raw > (max_r + hook_w + thull - 14.0) then
					H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "TP_DRIFT", false, now)
				end
			end
			return
		end

		local target = ac.target
		if not target or not H.is_valid_npc(target) then return end
		if ac.is_reincarn and not Entity.IsAlive(target) then
			local blk, bname = H.check_cast_corridor_strict(me, hook_ab, ac, px, py, target, ac.ip_x, ac.ip_y, K.HERO_HULL_DEF, hook_spd, hook_w, max_r, dt_spawn, now)
			if blk then H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "REINCARN_OBS:" .. tostring(bname), true, now) end
			return
		end
		if not Entity.IsAlive(target) then
			H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "TARGET_DIED", false, now)
			return
		end

		local thull = H.get_hull(target)
		local blk, bname = H.check_cast_corridor_strict(me, hook_ab, ac, px, py, target, ac.ip_x, ac.ip_y, thull, hook_spd, hook_w, max_r, dt_spawn, now)
		if blk then
			H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "OBS:" .. tostring(bname), true, now)
			return
		end

		local tr = state.trackers[Entity.GetIndex(target)]
		if tr and tr.mod_dirty then
			local tx, ty = Entity.GetAbsOriginXYZ(target)
			local _, yd = Entity.GetRotationPYR(target)
			if tx then H.refresh_unit_mods(target, tr, now, tx, ty, (yd or 0.0) * (math.pi / 180.0)) end
		end
		if juke_can_stop then
			if (not ac.is_ally) and cfg.protect_team_cc and tr and (tr.protect_team_cc_until or 0.0) > now then
				local t_cc_rem = tr.protect_team_cc_until - now
				local t_first = dt_spawn + math.max(0.0, math.max(K.HOOK_START_OFFSET, H.dist2d_xy(px, py, ac.ip_x, ac.ip_y) - (hook_w + thull)) - K.HOOK_START_OFFSET) / hook_spd
				if t_first < (t_cc_rem - tick_dt) then
					H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "TEAM_CC", false, now)
					return
				end
			end
			if tr and tr.stasis and tr.stasis.die_time > now then
				local t_c = dt_spawn + math.max(0.0, H.dist2d_xy(px, py, ac.ip_x, ac.ip_y) - K.HOOK_START_OFFSET) / hook_spd
				if (t_c + 0.055) < (tr.stasis.die_time - now) then
					H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "STASIS_POP:" .. tostring(tr.stasis.name), false, now)
					return
				end
			elseif tr and (tr.inst_invuln_until or 0.0) > now + 0.05 then
				local t_c = dt_spawn + math.max(0.0, H.dist2d_xy(px, py, ac.ip_x, ac.ip_y) - K.HOOK_START_OFFSET) / hook_spd
				if (t_c + 0.055) < (tr.inst_invuln_until - now) then
					H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "INVULN_POP", false, now)
					return
				end
			elseif ac.intent == "INTERRUPT_TP" and ((not tr) or (tr.tp_depart_until or 0.0) <= now) then
				H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "TP_DEPART_CANCELLED", false, now)
				return
			end
			if (not H.is_timed_intent(ac.intent)) and H.is_invuln_or_out(target) then
				H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, "INVULN_OUT", false, now)
				return
			end

			if new_sim_tick then
				local oor, juked, miss, s_raw, _, r_catch = H.eval_juke_against_cast(ac, me, px, py, target, hook_spd, hook_w, max_r, dt_spawn, now)
				if oor or juked then
					ac.juke_ticks = (ac.juke_ticks or 0) + 1
					if ac.juke_ticks >= 2 or miss > (hook_w + thull + 85.0) or (oor and s_raw and s_raw > (max_r + (r_catch or 124.0) + 45.0)) then
						H.cancel_cast_phase(me, ac, rem_server, out_lat, tick_dt, oor and "OUT_OF_RANGE" or string.format("JUKE_%.0fu", miss or 0), false, now)
					end
				else
					ac.juke_ticks = 0
				end
			end
		end
		return
	end

	if ac.in_phase and ac.is_ours and not ac.cancel_requested and state.combo.intent and state.combo.intent.target==ac.target then
		state.combo.intent.phase_end=now
	end
	ac.in_phase = false
	if not pc.active then return end

	local max_turn_window = H.clamp((pc.init_turn_t or 0.14) + out_lat + in_lat + 0.16, 0.25, 0.58)
	if (now - (pc.first_t or now)) > max_turn_window or not Ability.IsCastable(hook_ab, NPC.GetMana(me)) then
		pc.active = false
		return
	end
	if not cfg.stop_cancel then return end
	if (now - (pc.order_t or now)) < 0.012 then return end

	local rem_turn = H.calc_turn_time(me, pc.aim_x, pc.aim_y, pc.aim_z or pz)
	local still_turning = rem_turn > (out_lat + in_lat + 0.045)
	local dt_obs = rem_turn + cast_pt + out_lat + 0.5 * tick_dt
	local thull = (pc.target and H.is_valid_npc(pc.target)) and H.get_hull(pc.target) or K.HERO_HULL_DEF

	local ref_x, ref_y = pc.ip_x, pc.ip_y
	local tp_rec_p = pc.tp_idx and state.tp_particles[pc.tp_idx] or nil
	if tp_rec_p then
		local rpx, rpy = H.resolve_tp_pos(tp_rec_p, now)
		if rpx and rpy then ref_x, ref_y = rpx, rpy end
		pc.allow_unit = H.tp_allow_carrier(me, hook_ab, tp_rec_p)
	end
	local blk, bname = H.check_cast_corridor_strict(me, hook_ab, pc, px, py, pc.target, ref_x, ref_y, thull, hook_spd, hook_w, max_r, dt_obs, now)
	if blk then
		if still_turning and new_sim_tick and H.try_turn_reaim(me, hook_ab, pc, px, py, pz, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now, true) then
			return
		end
		H.trigger_stop(me, "TurnPhase", "OBS:" .. tostring(bname), now)
		pc.active = false
		return
	end

	if rem_turn <= (out_lat + 0.025) and (now - (pc.first_t or now)) < (out_lat + in_lat + 0.045) then
		return
	end

	if pc.tp_idx then
		local rec = tp_rec_p
		if not rec then
			H.trigger_stop(me, "TurnPhase", "TP_CANCELLED", now)
			pc.active = false
		elseif rec.landed and rec.source and H.is_valid_npc(rec.source) and not Entity.IsDormant(rec.source) then
			local lsx, lsy = Entity.GetAbsOriginXYZ(rec.source)
			if lsx and H.dist2d_xy(lsx, lsy, ref_x, ref_y) > 260.0 then
				H.trigger_stop(me, "TurnPhase", "TP_LANDED_FAR", now)
				pc.active = false
			end
		end
		return
	end

	local target = pc.target
	if not target or not H.is_valid_npc(target) or ((not pc.is_reincarn) and not Entity.IsAlive(target)) then
		H.trigger_stop(me, "TurnPhase", "TARGET_DEAD", now)
		pc.active = false
		return
	end

	local tr_p = state.trackers[Entity.GetIndex(target)]
	if tr_p and tr_p.mod_dirty then
		local mpx, mpy = Entity.GetAbsOriginXYZ(target)
		local _, myd = Entity.GetRotationPYR(target)
		if mpx then H.refresh_unit_mods(target, tr_p, now, mpx, mpy, (myd or 0.0) * (math.pi / 180.0)) end
	end
	if not pc.is_reincarn then
		if (not pc.is_ally) and cfg.protect_team_cc and tr_p and (tr_p.protect_team_cc_until or 0.0) > now then
			local t_cc_rem = tr_p.protect_team_cc_until - now
			local t_first = dt_obs + math.max(0.0, math.max(K.HOOK_START_OFFSET, H.dist2d_xy(px, py, pc.ip_x, pc.ip_y) - (hook_w + thull)) - K.HOOK_START_OFFSET) / hook_spd
			if t_first < (t_cc_rem - tick_dt) then
				H.trigger_stop(me, "TurnPhase", "TEAM_CC", now)
				pc.active = false
				return
			end
		end
		if tr_p and tr_p.stasis and tr_p.stasis.die_time > now then
			local t_c = dt_obs + math.max(0.0, H.dist2d_xy(px, py, pc.ip_x, pc.ip_y) - K.HOOK_START_OFFSET) / hook_spd
			if (t_c + 0.055) < (tr_p.stasis.die_time - now) then
				H.trigger_stop(me, "TurnPhase", "STASIS_POP:" .. tostring(tr_p.stasis.name), now)
				pc.active = false
				return
			end
		elseif tr_p and (tr_p.inst_invuln_until or 0.0) > now + 0.05 then
			local t_c = dt_obs + math.max(0.0, H.dist2d_xy(px, py, pc.ip_x, pc.ip_y) - K.HOOK_START_OFFSET) / hook_spd
			if (t_c + 0.055) < (tr_p.inst_invuln_until - now) then
				H.trigger_stop(me, "TurnPhase", "INVULN_POP", now)
				pc.active = false
				return
			end
		elseif pc.intent == "INTERRUPT_TP" and ((not tr_p) or (tr_p.tp_depart_until or 0.0) <= now) then
			H.trigger_stop(me, "TurnPhase", "TP_DEPART_CANCELLED", now)
			pc.active = false
			return
		end
		if (not H.is_timed_intent(pc.intent)) and H.is_invuln_or_out(target) then
			H.trigger_stop(me, "TurnPhase", "INVULN_OUT", now)
			pc.active = false
			return
		end
	end

	if still_turning and H.try_turn_reaim(me, hook_ab, pc, px, py, pz, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now, false) then
		return
	end

	if new_sim_tick and (not pc.is_reincarn) then
		local oor, juked, miss = H.eval_juke_against_cast(pc, me, px, py, target, hook_spd, hook_w, max_r, dt_obs, now)
		if oor or juked then
			pc.juke_ticks = (pc.juke_ticks or 0) + 1
			if pc.juke_ticks >= 2 or miss > (hook_w + thull + 90.0) then
				H.trigger_stop(me, "TurnPhase", oor and "OUT_OF_RANGE" or "JUKE", now)
				pc.active = false
			end
		else
			pc.juke_ticks = 0
		end
	end
end

function H.run_hook_mode(me, hook_ab, mode, just_pressed, now, locked_tgt)
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	if not px then return false end
	local hook_spd, hook_w, cast_pt, max_r = H.get_hook_params(me, hook_ab)
	local out_lat, _, tick_dt = H.get_latencies()
	local hold_el = math.max(0.0, now - (state.hold_start_t or now))
	local sol = nil

	if mode == "COMBO_Q" and locked_tgt then
		sol = H.solve_hook_for_hero(me, px, py, pz, locked_tgt, false, true, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now)
	elseif mode == "ENEMY" then
		local cur_pos = Input.GetWorldCursorPos()
		if not cur_pos then return false end
		local cur_r = cfg.cursor_radius or 650.0
		local w_sol = H.solve_world_timed_target(me, px, py, pz, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, cur_pos.x, cur_pos.y, cur_r, now, false)
		local enemy = H.pick_best_enemy(me, px, py, cur_pos.x, cur_pos.y, cur_r, max_r, hook_w, now)
		local h_sol = enemy and H.solve_hook_for_hero(me, px, py, pz, enemy, false, false, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now) or nil
		if w_sol and (w_sol.should_fire or (not h_sol) or (not h_sol.should_fire and (w_sol.d_pudge or 9999) <= (h_sol.d_pudge or 9999))) then
			sol = w_sol
		else
			sol = h_sol or w_sol
		end
	elseif mode == "ALLY" then
		local cur_pos = Input.GetWorldCursorPos()
		if not cur_pos then return false end
		local cur_r = cfg.cursor_radius or 650.0
		local ally = H.pick_best_ally(me, px, py, cur_pos.x, cur_pos.y, cur_r, max_r, hook_w, now)
		if ally then
			sol = H.solve_hook_for_hero(me, px, py, pz, ally, true, true, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, hold_el, now)
			if sol and sol.should_fire and (cfg.save_risk == 0 or cfg.save_risk == 1) then
				local en_a, _ = H.count_heroes_around(me, sol.tx or px, sol.ty or py, 550.0)
				local en_p, _ = H.count_heroes_around(me, px, py, 550.0)
				local tw_p = H.is_inside_enemy_tower(me, px, py, 0.0)
				local tw_a = H.is_inside_enemy_tower(me, sol.tx or px, sol.ty or py, 0.0)
				if (en_p > en_a) or (tw_p and not tw_a) then
					sol.save_risk = true
					if cfg.save_risk == 1 then
						sol.should_fire = false
						sol.status = "SAVE_RISK"
					end
				end
			end
		end
	elseif mode == "AUTO_TP" then
		sol = H.solve_world_timed_target(me, px, py, pz, hook_ab, hook_spd, hook_w, cast_pt, max_r, out_lat, tick_dt, nil, nil, nil, now, true)
	end

	state.last_sol = sol
	state.hud.aim_until = now + 0.12
	if sol and sol.should_fire and (now - (state.last_cast_time or -10.0)) >= 0.14 then
		H.arm_pending_cast(me, hook_ab, sol, now, mode == "AUTO_TP", mode)
		return true
	end
	if mode=="ENEMY" or mode=="COMBO_Q" then H.q_decision(sol,now) end
	if sol and sol.status == "OUT_OF_RANGE" and sol.target and mode == "ENEMY" and cfg.approach and cfg.approach_q then
		local target = sol.target
		if H.enemy_candidate(me,target) then
			local x,y = Entity.GetAbsOriginXYZ(target)
			if x then
				local dist = H.dist2d_xy(px,py,x,y)
				local predicted = sol.ip_x and H.dist2d_xy(px,py,sol.ip_x,sol.ip_y) or dist
				local reach = max_r - math.min(240,math.max(0,predicted-dist))
				if predicted > max_r and dist > reach and H.approach_target(me,target,reach,now,"Q",hook_w+H.get_hull(target)-18) then return true end
			end
		end
	end
	if sol and sol.status ~= "READY" then
		H.trace("SKIP", tostring(mode) .. " " .. tostring(sol.status))
	end
	return false
end

K.RANGE_EPS = 0.000001

function H.combo_ab_enabled(ab_name)
	if not ui.combo_abilities or type(ui.combo_abilities.Get) ~= "function" then
		return true
	end
	return ui.combo_abilities:Get(ab_name) == true
end

function H.get_dismember_range(me, r_ab)
	if not r_ab then return 0.0 end
	return H.cast_reach(me, r_ab, 200)
end

function H.get_rot_radius(me, rot_ab)
	local rad = 250.0
	if rot_ab then
		local v = Ability.GetLevelSpecialValueFor(rot_ab, "rot_radius")
		if type(v) == "number" and v >= 150.0 then
			rad = v
		end
	end
	if NPC.HasScepter and NPC.HasScepter(me) and rad < 400.0 then
		rad = rad + 200.0
	end
	if NPC.GetModifierProperty and Enum.ModifierFunction then
		local aoe_c = Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT and NPC.GetModifierProperty(me, Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT) or 0.0
		local aoe_s = Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT_STACKING and NPC.GetModifierProperty(me, Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT_STACKING) or 0.0
		local aoe_p = Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_PERCENTAGE and NPC.GetModifierProperty(me, Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_PERCENTAGE) or 0.0
		if type(aoe_c) == "number" then rad = rad + aoe_c end
		if type(aoe_s) == "number" then rad = rad + aoe_s end
		if type(aoe_p) == "number" and aoe_p > 0.0 then rad = rad * (1.0 + aoe_p * 0.01) end
	end
	return rad
end

do
	K.item_roles, K.item_keys, K.team_ids = {}, {}, {}
	for _, role in ipairs({"combo_items", "linken_items", "team_items", "neutral_items"}) do
		for _, row in ipairs(K.MS_DEFAULTS[role]) do
			local id = row[1]
			local routes = K.item_roles[id] or {}
			routes[#routes + 1] = role
			K.item_roles[id], K.item_keys[id] = routes, id
			if role=="team_items" then K.team_ids[id]=true end
		end
	end
	for _, id in ipairs(K.BLINK_ITEMS) do K.item_keys[id] = "item_blink" end
	K.item_keys.item_dagon = "item_dagon_5"
	for lv = 1, 5 do K.item_keys["item_dagon_" .. lv] = "item_dagon_5" end
end

function H.route_open(role, id)
	if role == "combo_items" then
		if id == "item_blink" then
			return cfg.blink_combo and cfg.entry_mode ~= 2 and H.combo_ab_enabled("pudge_dismember")
		end
		return cfg.items_enable
	elseif role == "linken_items" then
		return cfg.linken_enable and H.combo_ab_enabled("pudge_dismember") and not K.FORBIDDEN_LINKEN_BREAKERS[id]
	elseif role == "neutral_items" then
		return cfg.neutrals_enable
	end
	return role == "team_items"
end

function H.permitted(role, id)
	return H.route_open(role, id) and ui[role]:Get(id) == true
end

function H.item_ready_to_send(me, role, id, it)
	if not it or not H.is_valid_ability(it) or not H.permitted(role, id) then return false end
	local name = Ability.GetName(it)
	return name and K.item_keys[name] == id and NPC.GetItem(me, name, true) == it
end

function H.item_badge_state(id)
	local roles = K.item_roles[id]
	local use, available = 0, 0
	if roles then
		for i, role in ipairs(roles) do
			if H.route_open(role, id) then
				available = available | (1 << i)
				if ui[role]:Get(id) then use = use | (1 << i) end
			end
		end
	end
	return use, available
end

function H.saved_badge_mask(id)
	local saved = state.hud.saved_masks
	if not saved then
		saved = {}
		state.hud.saved_masks = saved
	end
	if saved[id] == nil then
		local prior = math.tointeger(H.upd_kv_get("inv_" .. id, 0)) or 0
		local roles = K.item_roles[id]
		saved[id] = prior > 0 and roles and (prior & ((1 << (#roles + 1)) - 2)) or 0
	end
	return saved[id]
end

function H.flip_item(id)
	local mask, available = H.item_badge_state(id)
	if available == 0 then return end
	local enable = mask == 0
	if enable then
		mask = H.saved_badge_mask(id)
		if mask == 0 then mask = available & -available end
	else
		state.hud.saved_masks = state.hud.saved_masks or {}
		state.hud.saved_masks[id] = mask
		H.upd_kv_set("inv_" .. id, mask)
	end
	for i, role in ipairs(K.item_roles[id]) do
		if (mask & (1 << i)) ~= 0 and ui[role]:Get(id) ~= enable then
			ui[role]:Set(id, enable)
		end
	end
end

function H.pending_break(now)
	local c = state.combo
	local b = c.break_pending
	if b and now < b.expires and H.permitted("linken_items", b.id) then return b end
	c.break_pending = nil
end

function H.inventory_for_action(me)
	if type(NPC.GetItemByIndex)~="function" then return nil end
	local bag = state.combo.available
	if not bag then bag={} state.combo.available=bag end
	for k in pairs(bag) do bag[k]=nil end
	for slot=0,5 do
		local item=NPC.GetItemByIndex(me,slot)
		if item then
			if not H.is_valid_ability(item) then return nil end
			local name=Ability.GetName(item)
			if not name or name=="" then return nil end
			local id=K.item_keys[name] or name
			bag[id]=true
			if K.team_ids[id] then bag.team=true end
		end
	end
	return bag
end

function H.get_item_handle(me, name)
	if name == "item_dagon_5" then
		for lv = 5, 1, -1 do
			local nm = (lv == 1) and "item_dagon" or ("item_dagon_" .. tostring(lv))
			local it = NPC.GetItem(me, nm, true)
			if it then return it, nm end
		end
		return nil, name
	end
	return NPC.GetItem(me, name, true), name
end

function H.is_item_castable_now(me, item, mana_budget, before_ring)
	if not item or not H.is_valid_ability(item) then
		return false
	end
	if Item and type(Item.IsItemEnabled) == "function" and not Item.IsItemEnabled(item) then
		return false
	end
	if Ability.IsHidden and Ability.IsHidden(item) then
		return false
	end
	if Ability.IsActivated and not Ability.IsActivated(item) then
		return false
	end
	local status = -1
	if Ability.CanBeExecuted then status = Ability.CanBeExecuted(item) end
	if status ~= -1 then
		local no_mana = Enum.AbilityCastResult and Enum.AbilityCastResult.NO_MANA or 14
		if not before_ring or status ~= no_mana then return false end
		local cost = Ability.GetManaCost(item) or 0
		if before_ring >= cost or mana_budget < cost or (Ability.GetCooldown(item) or 0) > 0 then return false end
	end
	if not Ability.IsCastable(item, mana_budget) then
		return false
	end
	return true
end

function H.get_mana_reserve(me, r_ab, skip_r_reserve)
	local base = 0.0
	if skip_r_reserve or not cfg.reserve_r or not r_ab or not H.combo_ab_enabled("pudge_dismember") then
		return 0.0
	end
	if (Ability.GetLevel(r_ab) or 0) <= 0 then
		return 0.0
	end
	if (Ability.GetCooldown(r_ab) or 0.0) <= 1.2 then
		base = (Ability.GetManaCost(r_ab) or 100.0) + (cfg.reserve_extra or 0.0)
	end
	return base
end

K.target_base = {
	item_blood_grenade=900, item_essence_distiller=850, item_abyssal_blade=175, item_bloodthorn=900,
	item_brick=600, item_crimson_guard=1200, item_crippling_crossbow=700, item_cyclone=550,
	item_dagon=640, item_dagon_2=640, item_dagon_3=640, item_dagon_4=640,
	item_dagon_5=640, item_diffusal_blade=600, item_disperser=600, item_ethereal_blade=800,
	item_fallen_sky=1200, item_force_staff=550, item_glimmer_cape=600, item_gungir=1100,
	item_harpoon=700, item_heavens_halberd=500, item_heavy_blade=700, item_hurricane_pike=650,
	item_lotus_orb=900, item_mana_draught=650, item_mekansm=1200, item_nullifier=900,
	item_orchid=900, item_pipe=1200, item_polliwog_charm=1000, item_psychic_headband=650,
	item_rod_of_atos=1100, item_seeds_of_serenity=350, item_sheepstick=800, item_solar_crest=1000,
	item_spirit_vessel=750, item_urn_of_shadows=750, item_veil_of_discord=900,
}

function H.get_item_range(me,item,fallback)
	local nm = Ability.GetName(item)
	if nm=="item_hurricane_pike" or nm=="item_force_staff" then
		local pike=nm=="item_hurricane_pike"
		local range=Ability.GetLevelSpecialValueFor(item,pike and "cast_range_enemy" or "enemy_cast_range")
		if not range or range<1 then range=pike and 425 or 850 end
		return range + ((NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0)
	end
	return H.cast_reach(me,item,K.target_base[nm] or fallback or 600)
end

K.item_group = {
	item_urn_of_shadows="urn",item_spirit_vessel="urn",item_essence_distiller="urn",
	item_orchid="orchid",item_bloodthorn="orchid",item_diffusal_blade="diffusal",item_disperser="diffusal",
	item_gungir="atos",item_rod_of_atos="atos",item_hurricane_pike="force",item_force_staff="force",
	item_ancient_janggo="janggo",item_boots_of_bearing="janggo"
}

function H.item_wait(id,now)
	local recent=state.combo.item_retry
	return recent and now<(recent[K.item_group[id] or id] or -1e9)
end

function H.item_sent(id,item,now)
	local c=state.combo
	local out,inc,tick=H.get_latencies()
	local cast=Ability.GetCastPoint(item,true) or 0
	if id=="item_blood_grenade" and cast<=0 then cast=0.20 end
	if not c.item_retry then c.item_retry={} end
	local group = K.item_group[id]
	local wait_dur = H.clamp(out+inc+3*tick,group and 0.26 or 0.18,0.40)
	if id == "item_blood_grenade" then wait_dur = math.max(0.55, wait_dur) end
	c.item_retry[group or id]=now+cast+wait_dur
	c.last_item_t,state.last_order_at=now,now
	if cast>0.01 then c.item_phase={it=item,expires=now+cast+out+2*tick} end
	if cfg.debug_trace then H.trace("ITEM",id) end
end

function H.grenade_point(me,it,target,d,px,py,tx,ty,now)
	if state.combo.pulled or state.combo.blink_pending or H.pending_break(now) or d<240 or not NPC.IsHero(target) then return end
	local charge=Item.GetCurrentCharges(it) or 0
	if charge<=0 then return end
	local cost=Ability.GetHealthCost and Ability.GetHealthCost(it) or 0
	if cost<1 then cost=75 end
	local lost = charge==1 and H.neutral_value(it,"bonus_health",50) or 0
	local hp=(Entity.GetHealth(me) or 0)-cost-lost
	if hp<=0 or hp*100<cfg.grenade_hp*math.max(1,(Entity.GetMaxHealth(me) or 0)-lost) then return end
	local speed=H.neutral_value(it,"speed",1100)
	local out,_,tick=H.get_latencies()
	local t=out+tick+math.max(0.20,Ability.GetCastPoint(it,true) or 0)+d/speed
	local tr=state.trackers[Entity.GetIndex(target)]
	local vx,vy=0,0
	if tr and NPC.IsRunning(target) and (tr.immobile_until or 0)<now+t then
		vx,vy=tr.svx or 0,tr.svy or 0
		if vx*vx+vy*vy>600*600 then return end
	end
	local x,y=tx+t*vx,ty+t*vy
	local range=H.get_item_range(me,it,900)
	local rad=H.neutral_value(it,"radius",300)
	local pred_d=H.dist2d_xy(px,py,x,y)
	if pred_d>range then
		if pred_d>range+math.max(0.0,rad-40.0) then return end
		local nx,ny=H.norm2d(x-px,y-py)
		x,y=px+nx*range,py+ny*range
	end
	return x,y
end

local watched_shields={
	modifier_item_sphere_target="linken",
	modifier_item_lotus_orb_active="lotus",
	modifier_antimage_counterspell="counter",
	modifier_antimage_counterspell_ally="counter",
	modifier_eul_cyclone="cyclone"
}

function H.shield_event(unit,mod,name,add)
	if not watched_shields[name] then return end
	local idx=Entity.GetIndex(unit)
	local all=state.shields
	if not all then
		if not add then return end
		all={}
		state.shields=all
	end
	local rec=all[idx]
	if add then
		if not rec or rec.unit~=unit then rec={unit=unit} all[idx]=rec end
		local now=GameRules.GetGameTime()
		local die=Modifier.GetDieTime(mod) or 0
		rec[name]={mod=mod,until_t=die>now and die or now+0.10}
	elseif rec and rec.unit==unit and rec[name] and rec[name].mod==mod then
		rec[name]=nil
	end
end

local function shield_on(target,rec,name)
	if NPC.HasModifier(target,name) or NPC.GetModifier(target,name) then return true end
	local x=rec and rec[name]
	if x and x.until_t>GameRules.GetGameTime() then return true end
	if x then rec[name]=nil end
	return false
end

local function sphere_cooldown(target)
	local it=NPC.GetItem(target,"item_sphere",true)
	if not it or not H.is_valid_ability(it) or (Item.IsItemEnabled and not Item.IsItemEnabled(it)) then return end
	if NPC.GetItemByIndex then
		local active=false
		for i=0,5 do
			if NPC.GetItemByIndex(target,i)==it then active=true break end
		end
		if not active then return end
	end
	return Ability.GetCooldown(it)
end

function H.read_defense(target)
	local idx = Entity.GetIndex(target)
	local tr = state.trackers[idx]
	local rec=state.shields and state.shields[idx]
	if rec and rec.unit~=target then rec=nil end
	local sphere=sphere_cooldown(target)
	local linken = (NPC.IsLinkensProtected and NPC.IsLinkensProtected(target)) or shield_on(target,rec,"modifier_item_sphere_target") or (sphere~=nil and sphere<=0)
	local mirror = (NPC.IsMirrorProtected and NPC.IsMirrorProtected(target)) or false
	local lotus = shield_on(target,rec,"modifier_item_lotus_orb_active")
	local counter = shield_on(target,rec,"modifier_antimage_counterspell") or shield_on(target,rec,"modifier_antimage_counterspell_ally")
	local cyclone = shield_on(target,rec,"modifier_eul_cyclone")
	local xh = XHelpers and XHelpers.XNPC
	if (not counter) and xh and type(xh.IsAbsorbsSpells) == "function" then
		counter = xh:IsAbsorbsSpells(target) == true
	end
	local bkb = H.has_debuff_immune(target)
	local invuln = cyclone or H.is_invuln_or_out(target)
	local aeon = (tr and tr.def_aeon == true) or (NPC.HasModifier and NPC.HasModifier(target, "modifier_item_aeon_disk_buff") == true) or false
	return {
		linken = linken,
		sphere_cd=sphere, cyclone=cyclone,
		mirror = mirror,
		lotus = lotus,
		counter = counter,
		reflect = mirror or lotus or counter,
		bkb = bkb,
		invuln = invuln,
		aeon = aeon,
	}
end

function H.pick_combo_target(me, px, py, cur_x, cur_y, now)
	local cur_r = cfg.cursor_radius or 650.0
	local c = state.combo
	if H.enemy_candidate(me,c.target) then
		if now <= (c.lock_until or 0.0) then
			local tx, ty = Entity.GetAbsOriginXYZ(c.target)
			if tx and H.dist2d_xy(cur_x, cur_y, tx, ty) <= (cur_r + 120.0) then
				return c.target
			end
		end
	end
	local all_h = state.hero_list or Heroes.GetAll()
	if not all_h then return nil end
	local best = nil
	local best_dc = 999999.0
	for i = 1, #all_h do
		local h = all_h[i]
		if H.enemy_candidate(me,h) then
			local hx, hy = Entity.GetAbsOriginXYZ(h)
			if hx then
				local dc = H.dist2d_xy(cur_x, cur_y, hx, hy)
				if dc <= cur_r then
					local sc = dc
					if h == c.target then sc = sc * 0.82 end
					if sc < best_dc then
						best_dc = sc
						best = h
					end
				end
			end
		end
	end
	if best_dc>0 and cfg.extra_bear and Entity and Entity.GetUnitsInRadius then
		local units = Entity.GetUnitsInRadius(me, cur_r + 1600.0, Enum.TeamType.TEAM_ENEMY, false, true)
		if units then
			for i = 1, #units do
				local u = units[i]
				local sc = H.extra_target_distance(me,u,cur_x,cur_y,cur_r,best_dc,c.target,0.82)
				if sc then best_dc,best=sc,u end
			end
		end
	end
	if c.bb_target and c.bb_target ~= best then H.clear_block_path(c, false) end
	if c.post_hook_bb and c.post_hook_bb.target ~= best then c.post_hook_bb = nil end
	c.target = best
	if best then
		c.lock_until = now + (cfg.target_lock_ms or 90) * 0.001
	end
	return best
end

local instant_breaker = {item_orchid=true,item_bloodthorn=true,item_diffusal_blade=true,item_disperser=true,
	item_sheepstick=true,item_heavens_halberd=true,item_dagon_5=true,item_abyssal_blade=true}

function H.break_flight_time(target, dist, speed, now)
	local pull = state.combo.pulled
	local closing = 0
	if pull and pull.target == target and pull.seen and not pull.landed
		and pull.motion_at and now - pull.motion_at < 0.05 then
		closing = pull.v_pull or 0
	end
	return dist / (speed + closing)
end

function H.try_break_linkens(me, target, r_ab, now, early)
	if not cfg.linken_enable then
		return false
	end
	local def = H.read_defense(target)
	if not def.linken then
		state.combo.break_pending = nil
		return false
	end
	if def.invuln or def.reflect then
		return false, "WAIT_REFLECT"
	end
	local bp = H.pending_break(now)
	if bp and bp.target == target and now < (bp.expires or 0.0) then
		return true, "BREAK"
	end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false, nil
	end
	local px, py = Entity.GetAbsOriginXYZ(me)
	local tx, ty = Entity.GetAbsOriginXYZ(target)
	if not px or not tx then return false, nil end
	local d = H.dist2d_xy(px, py, tx, ty)
	local mana = NPC.GetMana(me) or 0.0
	local r_cost = (r_ab and (Ability.GetLevel(r_ab) or 0) > 0 and (Ability.GetCooldown(r_ab) or 0.0) <= 1.2) and (Ability.GetManaCost(r_ab) or 100.0) or 0.0
	local extra_res = cfg.reserve_r and (cfg.reserve_extra or 0.0) or 0.0
	local order_list = nil
	if ui.linken_items then
		if type(ui.linken_items.ListEnabled) == "function" then
			order_list = ui.linken_items:ListEnabled()
		elseif type(ui.linken_items.List) == "function" then
			order_list = ui.linken_items:List()
		end
	end
	if not order_list then return false, nil end

	local out_lat = H.get_latencies()
	for i = 1, #order_list do
		local nm = order_list[i]
		if (not early or instant_breaker[nm]) and (not def.bkb or nm=="item_abyssal_blade" or nm=="item_nullifier") and not H.item_wait(nm,now) and not K.FORBIDDEN_LINKEN_BREAKERS[nm] and nm ~= "pudge_dismember" and H.permitted("linken_items", nm) then
			local item = H.get_item_handle(me, nm)
			if item and H.is_item_castable_now(me, item, mana) then
				local icost = Ability.GetManaCost(item) or 0.0
				if mana >= (icost + r_cost + extra_res) then
					local irng = H.get_item_range(me, item, 600.0)
					if d <= irng then
						local proj_spd = nil
						if nm == "item_rod_of_atos" then proj_spd = 1500.0
						elseif nm == "item_nullifier" then proj_spd = H.neutral_value(item,"projectile_speed",1800)
						elseif nm == "item_ethereal_blade" then proj_spd = H.neutral_value(item,"projectile_speed",1400)
						elseif nm == "item_harpoon" then proj_spd = H.neutral_value(item,"projectile_speed",2000) end
						local wait_dur = proj_spd and (d / proj_spd + out_lat + 0.15) or (out_lat + 0.25)
					if not H.item_ready_to_send(me, "linken_items", nm, item) then return false end
						Ability.CastTarget(item, target, false, false, true, K.ORDER_ID)
					H.item_sent(nm,item,now)
					state.combo.break_pending = {target = target, id = nm, item = item, expires = now + wait_dur,
						earliest = proj_spd and now + H.break_flight_time(target, d, proj_spd, now) or nil}
						state.last_order_at = now
						H.trace("BREAK", nm)
						return true, "BREAK"
					end
				end
			end
		end
	end
	return false, nil
end

function H.has_linken_breaker_in_range(me, land_dist, r_ab, bkb, now)
	if not cfg.linken_enable or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) or not ui.linken_items then
		return false
	end
	local order_list = (type(ui.linken_items.ListEnabled) == "function") and ui.linken_items:ListEnabled() or nil
	if not order_list then return false end
	local mana = NPC.GetMana(me) or 0.0
	local r_cost = (r_ab and (Ability.GetLevel(r_ab) or 0) > 0 and (Ability.GetCooldown(r_ab) or 0.0) <= 1.2) and (Ability.GetManaCost(r_ab) or 100.0) or 0.0
	local extra_res = cfg.reserve_r and (cfg.reserve_extra or 0.0) or 0.0
	for i = 1, #order_list do
		local nm = order_list[i]
		if (not bkb or nm=="item_abyssal_blade" or nm=="item_nullifier") and not H.item_wait(nm,now) and not K.FORBIDDEN_LINKEN_BREAKERS[nm] and nm ~= "pudge_dismember" and H.permitted("linken_items", nm) then
			local item = H.get_item_handle(me, nm)
			if item and H.is_item_castable_now(me, item, mana) then
				local icost = Ability.GetManaCost(item) or 0.0
				if mana >= (icost + r_cost + extra_res) and H.get_item_range(me, item, 600.0) >= land_dist then
					return true
				end
			end
		end
	end
	return false
end

function H.mark_guard(reason,stop)
	local g=state.r_guard
	if cfg.debug_trace and (not g or reason~=g.key or stop~=g.stop) then H.trace("HIT","R_GUARD "..reason) end
	if not g then g={} state.r_guard=g end
	g.key,g.stop,g.at=reason,stop,GameRules.GetGameTime()
end

function H.r_hazard(def,remaining)
	if def.cyclone then return "bp_guard_eul" end
	if def.invuln then return "bp_guard_immune" end
	if def.lotus then return "bp_guard_lotus" end
	if def.counter then return "bp_guard_counter" end
	if def.mirror then return "bp_guard_mirror" end
	if def.linken or (def.sphere_cd and def.sphere_cd<=remaining) then return "bp_guard_linken" end
end

function H.check_owned_r_order(data)
	if data.order~=Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET or not data.target or not data.ability then return true end
	local c=state.combo
	local pending=c.own_r and c.r_target==data.target and c.r_ack_until and not c.r_phase and not c.r_channel
	if c.sending_r~=data.target and not pending then return true end
	local me=Heroes.GetLocal()
	if not me or (data.npc and data.npc~=me) or (data.player and data.player~=Players.GetLocal())
		or not H.is_valid_ability(data.ability) or Ability.GetName(data.ability)~="pudge_dismember" then return true end
	if not H.live_unit(data.target) then
		if c.sending_r then c.veto_r=true end
		return false
	end
	local cp=Ability.GetCastPoint(data.ability,true) or 0
	local reason=H.r_hazard(H.read_defense(data.target),cp>0 and cp or 0.30)
	if not reason then return true end
	if c.sending_r then c.veto_r=true
	else c.own_r,c.r_ack_until,c.r_sent,c.r_target=nil,nil,nil,nil end
	H.mark_guard(reason)
	return false
end

function H.stop_protected_r(me,r,now)
	local c=state.combo
	if not c.own_r or not r or not c.r_sent or not c.r_target or c.r_channel or not H.live_unit(c.r_target)
		or H.is_dodger_mining(me) or H.dismember_active(me,r) or H.is_channelling_any(me)
		or NPC.HasModifier(me,"modifier_pudge_dismember") or (Ability.GetCooldown(r) or 0)>0 then return end
	local phase=Ability.IsInAbilityPhase(r)
	if not phase and (c.r_phase or not c.r_ack_until or now>=c.r_ack_until) then return end
	local cp=Ability.GetCastPoint(r,true) or 0
	if cp<=0 then cp=0.30 end
	local out=H.get_latencies()
	local left=phase and cp-math.max(0,now-(c.r_phase_at or now)) or cp+out
	local reason=H.r_hazard(H.read_defense(c.r_target),left)
	if not reason or not H.issue_stop(me) then return end
	H.mark_guard(reason,true)
	c.own_r=nil
	if state.review then state.review.missed=reason end
	H.trace("HIT","R_STOP "..reason)
	return true
end

function H.try_cast_dismember(me, r_ab, target, now, lead)
	if not r_ab or not H.combo_ab_enabled("pudge_dismember") then
		return false, nil
	end
	if not target or not H.is_valid_npc(target) or not Entity.IsAlive(target) or Entity.IsDormant(target) then
		return false, nil
	end
	if (Ability.GetLevel(r_ab) or 0) <= 0 or (Ability.IsHidden and Ability.IsHidden(r_ab)) or (Ability.IsActivated and not Ability.IsActivated(r_ab)) then
		return false, nil
	end
	if Ability.CanBeExecuted and Ability.CanBeExecuted(r_ab) ~= -1 then
		return false, nil
	end
	local mana = NPC.GetMana(me) or 0.0
	if not Ability.IsCastable(r_ab, mana) then
		return false, nil
	end
	local px, py = Entity.GetAbsOriginXYZ(me)
	local tx, ty = Entity.GetAbsOriginXYZ(target)
	if not px or not tx then return false, nil end
	local r_rng = H.get_dismember_range(me, r_ab)
	if H.dist2d_xy(px, py, tx, ty) > r_rng + (lead or 0) + K.RANGE_EPS then
		return false, nil
	end
	local def = H.read_defense(target)
	local out,incoming,tick = H.get_latencies()
	local cp=Ability.GetCastPoint(r_ab,true) or 0
	if cp<=0 then cp=0.30 end
	local turn=H.calc_turn_time(me,tx,ty,128) or 0
	local reason=H.r_hazard(def,cp+turn+out+tick)
	if reason then
		if reason=="bp_guard_linken" and def.linken and not lead and H.try_break_linkens(me,target,r_ab,now) then
			H.mark_guard("bp_guard_break")
			return false,"BREAK"
		end
		H.mark_guard(reason)
		return false,def.reflect and "WAIT_REFLECT" or nil
	end
	local pending=H.pending_break(now)
	if pending and pending.target==target then
		if pending.earliest and now<pending.earliest and not (def.sphere_cd and def.sphere_cd>0) then
			H.mark_guard("bp_guard_break")
			return false,"BREAK"
		end
		state.combo.break_pending=nil
	end
	local c=state.combo
	c.sending_r,c.veto_r=target,nil
	Ability.CastTarget(r_ab, target, false, false, true, K.ORDER_ID)
	c.sending_r=nil
	if c.veto_r then c.veto_r=nil return false,"WAIT_REFLECT" end
	state.r_guard=nil
	state.combo.entry_walk = nil
	state.combo.own_step,state.combo.own_r=nil,state.hold_mode
	state.combo.r_target = target
	state.last_order_at = now
	state.combo.r_sent = now
	local rec=state.review
	if not rec or rec.target~=target or rec.channel or not (state.combo.pulled or state.combo.blink_pending) then
		rec={kind="direct",target=target}
		state.review=rec
	end
	rec.first_order=rec.first_order or rec.order or now
	rec.order,rec.phase,rec.missed,rec.cancelled=now,nil,nil,nil
	rec.distance,rec.reach,rec.cast_point=H.dist2d_xy(px,py,tx,ty),r_rng,cp
	state.combo.r_ack_until = now + H.clamp(out + incoming + 2*tick + turn + (lead and 0.04 or 0), 0.09, 0.52)
	if not state.combo.pulled then state.combo.q_end = nil end
	if cfg.debug_trace then
		H.trace("COMBO", string.format("R_CAST d=%.0f raw=%s bonus=%.0f range=%.0f", H.dist2d_xy(px,py,tx,ty),
			tostring(Ability.GetCastRange(r_ab)), (NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0, r_rng))
	end
	return true, "CAST"
end

function H.find_blink_item(me)
	if not H.permitted("combo_items", "item_blink") then return nil, 0 end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED) then
		return nil, 0.0
	end
	local mana = NPC.GetMana(me) or 0.0
	for i = 1, #K.BLINK_ITEMS do
		local nm = K.BLINK_ITEMS[i]
		local item = NPC.GetItem(me, nm, true)
		if item and H.is_item_castable_now(me, item, mana) then
			local rng = Ability.GetLevelSpecialValueFor(item, "blink_range")
			if type(rng) ~= "number" or rng < 400.0 then
				rng = (nm == "item_arcane_blink") and 1400.0 or 1200.0
			end
			local effective = Ability.GetCastRange(item)
			local bonus = (NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
			if effective and bonus > 0 and math.abs(effective-rng-bonus) < 0.5 then rng = effective end
			return item, rng
		end
	end
	return nil, 0.0
end

function H.is_blink_spot_safe(me, bx, by, bz)
	H.refresh_local_trees(bx, by, bz, (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0.0)
	if H.is_point_blocked(bx, by, bz, K.HERO_HULL_DEF) then
		return false
	end
	if (not cfg.blink_tower) and H.is_inside_enemy_tower(me, bx, by, 25.0) then
		return false
	end
	local en, al = H.count_heroes_around(me, bx, by, 700.0)
	if (en - (al + 1)) > (cfg.blink_max_outnum or 2) then
		return false
	end
	return true
end

function H.approach_target(me, target, reach, now, reason, catch_pad)
	local c = state.combo
	if not cfg.approach or not H.enemy_candidate(me,target) or reach <= 0 or H.is_invuln_or_out(target)
		or c.r_active or c.r_ack_until or H.pending_break(now) or state.pending_cast.active
		or (c.intent and now <= c.intent.watch_until) or (c.pulled and not c.pulled.landed)
		or NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_ROOTED) or H.is_channelling_any(me) then return false end
	if state.hold_mode == "COMBO" then
		if not cfg.approach_combo or cfg.walk_mode >= 2 then return false end
	elseif state.hold_mode ~= "ENEMY" or not cfg.approach_q then return false end
	local x,y,z = Entity.GetAbsOriginXYZ(me)
	local tx,ty = Entity.GetAbsOriginXYZ(target)
	if not x or not tx then return false end
	if reason == "R" and NPC.IsRunning and NPC.IsRunning(target) then
		local tr = state.trackers[Entity.GetIndex(target)]
		if tr and (tr.spd or 0.0) > 15.0 then
			tx, ty = tx + (tr.svx or 0.0) * 0.20, ty + (tr.svy or 0.0) * 0.20
		end
	end
	local nx,ny,d = H.norm2d(tx-x,ty-y)
	local gap = d-reach
	if gap <= 0 or gap > cfg.approach_limit then return false end
	if (c.atk_windup_until and now < c.atk_windup_until) or (NPC.IsAttacking(me) and c.atk_release_t and now < c.atk_release_t) then return true end
	local last = c.entry_walk
	if last and last.target == target and last.reason == reason then
		local dedup_r = (reason == "R" and NPC.IsRunning and NPC.IsRunning(target)) and 0.15 or 0.38
		if now-last.time < 0.095 then return true end
		if now-last.time < dedup_r and NPC.IsRunning(me) and H.dist2d_sq_xy(x,y,last.x,last.y)>60*60
			and (last.nx*nx+last.ny*ny)>0.985 then return true end
	end
	local length = math.min(420,gap + (reason == "R" and 38 or 55))
	local sx, sy, sz = x+nx*length, y+ny*length, z or 128
	H.refresh_local_trees(x,y,sz,now)
	for i=1,math.ceil(length/48) do
		local step = math.min(length,i*48)
		if H.is_point_blocked(x+nx*step,y+ny*step,sz,K.HERO_HULL_DEF) then return state.hold_mode ~= "COMBO" end
	end
	if reason == "BLINK" and not cfg.blink_tower and H.is_inside_enemy_tower(me,sx,sy,25) and not H.is_inside_enemy_tower(me,x,y,0) then return true end
	NPC.MoveTo(me,Vector(sx,sy,H.ground_z(sx,sy,sz)),false,false,false,true,K.ORDER_ID,false)
	H.own_step(me,now,length)
	c.entry_walk = {target=target,reason=reason,time=now,nx=nx,ny=ny,x=sx,y=sy,reach=math.min(d-0.01,reach+(catch_pad or 0))}
	c.last_move_t, state.last_order_at = now,now
	if cfg.debug_trace then H.trace("APPROACH",string.format("%s id=%d d=%.0f range=%.0f",reason,Entity.GetIndex(target),d,reach)) end
	return true
end

function H.reached_entry(me, x, y, now)
	local c=state.combo
	local w=c.entry_walk
	if not w or not x or c.pulled or c.blink_pending or c.r_active or c.r_ack_until or c.intent or state.pending_cast.active then return false end
	if not cfg.approach or now-w.time>0.60 or not H.enemy_candidate(me,w.target) then
		c.entry_walk=nil
		return false
	end
	local tx,ty=Entity.GetAbsOriginXYZ(w.target)
	if not tx or H.dist2d_sq_xy(x,y,tx,ty)>w.reach*w.reach then return false end
	c.entry_walk=nil
	return true
end

function H.arcane_pays_r(me, item, r)
	if not cfg.arcane_mana or not item or not r or Ability.GetName(item) ~= "item_arcane_blink"
		or not H.combo_ab_enabled("pudge_dismember") or (Ability.GetLevel(r) or 0) < 1
		or not Ability.CanBeExecuted or not Enum.AbilityCastResult or not Enum.AbilityCastResult.NO_MANA
		or Ability.CanBeExecuted(r) ~= Enum.AbilityCastResult.NO_MANA or (Ability.GetCooldown(r) or 0) > 0 then return false end
	local gain = Ability.GetLevelSpecialValueFor(item,"mana_amount") or 0
	if gain <= 0 then return false end
	local need = (Ability.GetManaCost(r) or 0) + (cfg.reserve_r and cfg.reserve_extra or 0)
	return math.min(NPC.GetMaxMana(me) or 0,(NPC.GetMana(me) or 0)+gain) >= need
end

function H.find_safe_blink_point(me, target, r_rng, blink_rng)
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	local tx, ty, tz = Entity.GetAbsOriginXYZ(target)
	if not px or not tx then return end
	local nx, ny, dist = H.norm2d(tx - px, ty - py)
	local reach = blink_rng - 4
	local preferred = r_rng - (cfg.blink_margin or 40)
	local edge = cfg.edge_blink and r_rng or preferred
	if cfg.edge_blink and dist > reach+edge then reach = math.min(blink_rng,dist-edge+1) end
	local near = math.max(64, H.get_hull(me) + H.get_hull(target) + 16)
	local back = math.max(near, dist - reach)
	if dist <= r_rng or back > edge + K.RANGE_EPS then return end
	local z = tz or pz or 128
	local function test(x, y)
		if H.dist2d_sq_xy(x,y,px,py) > reach * reach + 0.01 or H.dist2d_sq_xy(x,y,tx,ty) > edge * edge + 0.01 then return end
		if H.is_blink_spot_safe(me,x,y,z) then return x,y,H.ground_z(x,y,z) end
	end
	local x,y = tx-nx*back,ty-ny*back
	local bx,by,bz = test(x,y)
	if bx then return bx,by,bz end
	local farther = math.min(preferred, back+40)
	if farther > back+1 then
		bx,by,bz = test(tx-nx*farther,ty-ny*farther)
		if bx then return bx,by,bz end
	end
	local offset = 48.0
	if reach >= offset and edge >= offset then
		local along = math.min(dist - back, math.sqrt(reach * reach - offset * offset))
		if (dist - along)^2 + offset * offset > edge * edge then
			local axis = (reach * reach - edge * edge + dist * dist) / (2 * dist)
			offset = math.min(offset, math.sqrt(math.max(0, reach * reach - axis * axis)) - 0.5)
			if offset >= K.HERO_HULL_DEF then
				along = math.min(dist - back, math.sqrt(reach * reach - offset * offset))
			end
		end
		if offset >= K.HERO_HULL_DEF and (dist - along)^2 + offset * offset <= edge * edge then
			local lx, ly = px + nx * along, py + ny * along
			bx, by, bz = test(lx - ny * offset, ly + nx * offset)
			if bx then return bx, by, bz end
			bx, by, bz = test(lx + ny * offset, ly - nx * offset)
			if bx then return bx, by, bz end
		end
	end
	if preferred > farther+1 and preferred > back then
		bx,by,bz = test(tx-nx*preferred,ty-ny*preferred)
		if bx then return bx,by,bz end
	end
	if edge > back+1 and edge > preferred then return test(tx-nx*edge,ty-ny*edge) end
end

function H.check_blink_pending(me, r_ab, now)
	local c = state.combo
	local bp = c.blink_pending
	if not bp then return false end
	if now > bp.expires or not H.enemy_candidate(me,bp.target) or not r_ab or not H.combo_ab_enabled("pudge_dismember") then
		c.blink_pending, c.blink_preview = nil, nil
		return false
	end
	local px,py = Entity.GetAbsOriginXYZ(me)
	local tx,ty = Entity.GetAbsOriginXYZ(bp.target)
	if not bp.arrived and px and tx then
		local moved = H.dist2d_xy(px,py,bp.start_x,bp.start_y)
		local spent = H.is_valid_ability(bp.item) and (Ability.GetCooldown(bp.item) or 0) > 0.1
		if not spent and not H.permitted("combo_items", "item_blink") then
			c.blink_pending, c.blink_preview = nil, nil
			return false
		end
		local expected = H.dist2d_xy(bp.x,bp.y,bp.start_x,bp.start_y)
		local err = H.dist2d_xy(px,py,bp.x,bp.y)
		if spent and moved >= math.min(120,expected*0.60) and (err <= 140 or
			(moved >= expected*0.80 and H.dist2d_xy(px,py,tx,ty) <= H.get_dismember_range(me,r_ab))) then
			bp.arrived = now
			if state.review and state.review.kind=="blink" then state.review.start=now end
			bp.expires = now + 0.28
			c.blink_preview = nil
			if cfg.debug_trace then H.trace("COMBO",string.format("BLINK_LAND dt=%.3f d=%.0f",now-bp.sent,H.dist2d_xy(px,py,tx,ty))) end
		end
	end
	if not bp.arrived then return true end
	if not px or not tx then return true end
	c.target = bp.target
	if H.is_pudge_busy_synergy(me, NPC.GetAbility(me,"pudge_meat_hook"), now) then return true end
	local range = H.get_dismember_range(me,r_ab)
	local dist = H.dist2d_xy(px,py,tx,ty)
	if dist > range + K.RANGE_EPS then
		if dist <= range + 120 then
			H.approach_target(me,bp.target,range,now,"R")
			return true
		end
		c.blink_pending = nil
		return false
	end
	local cast, why = H.try_cast_dismember(me,r_ab,bp.target,now)
	if cast then
		c.blink_pending = nil
		if cfg.debug_trace then H.trace("COMBO",string.format("BLINK_R dt=%.3f after_land=%.3f",now-bp.sent,now-bp.arrived)) end
	elseif why == "BREAK" and c.break_pending then
		bp.expires = math.max(bp.expires, c.break_pending.expires)
	elseif why == "WAIT_REFLECT" then
		c.blink_pending = nil
	end
	return true
end

function H.live_unit(unit)
	return unit and H.is_valid_npc(unit) and Entity.IsAlive(unit) and not Entity.IsDormant(unit)
end

function H.hook_contact(me, unit, mod, now, source)
	if not mod or not H.live_unit(unit) or me == unit then return end
	local c = state.combo
	if (c.pulled and c.pulled.mod == mod) or (c.intercept and c.intercept.unit == unit and now < c.intercept.expires) then return end
	local caster = Modifier.GetCaster(mod)
	if caster and caster ~= me then return end
	local shot = c.intent
	if shot and now > shot.expires then shot, c.intent = nil, nil end
	if not caster then
		local ability = Modifier.GetAbility and Modifier.GetAbility(mod)
		if ability then
			if ability ~= NPC.GetAbility(me, "pudge_meat_hook") then return end
		elseif not (shot and shot.target == unit and now <= shot.watch_until and NPC.HasModifier(me, "modifier_pudge_meat_hook_followthrough")) then
			return
		end
	end
	if shot and shot.cancelled then
		c.intent,c.pulled,c.pull_step_pos=nil,nil,nil
		c.intercept={unit=unit,mod=mod,expires=now+1.8}
		return
	end
	if not H.enemy_candidate(me,unit) then
		if shot and not (shot.rescue and shot.target == unit) then
			c.intent, c.target, state.last_sol, state.hud.aim_until = nil, nil, nil, 0
			c.intercept = { unit = unit, expires = now + 1.8 }
			H.trace("HIT", "UNEXPECTED_UNIT")
		end
		return
	end
	c.intent, c.pull_step_pos, state.last_sol = nil, nil, nil
	state.pending_cast.active = false
	state.active_cast.is_ours = false
	state.hud.aim_until = 0
	if shot and (shot.rescue or (shot.target and shot.target ~= unit)) then
		c.intercept, c.pulled, c.target = { unit = unit, expires = now + 1.8 }, nil, nil
		H.trace("HIT", "UNEXPECTED_TARGET")
		return
	end
	if c.pulled and c.pulled.target == unit and not c.pulled.landed then return end
	local vx, vy = Entity.GetAbsOriginXYZ(unit)
	c.q_end, c.follow_mod, c.follow_unit, c.entry_walk = nil,mod,unit,nil
	state.review={kind="q",start=now,target=unit,step=shot and shot.step,forward=shot and shot.forward}
	local hx,hy=Entity.GetAbsOriginXYZ(me)
	c.pulled = {target = unit, mod = mod, hit_t = now, home_x=hx, home_y=hy, prev_gap=hx and vx and H.dist2d_xy(hx,hy,vx,vy), prev_x = vx, prev_y = vy, last_d_t = now,
		seen = source == "poll", v_pull = shot and shot.speed or K.HOOK_SPEED_DEF, attempts = 0, is_manual = not shot and state.last_hook_was_manual == true}
	c.intercept, c.blink_pending, c.blink_preview = nil, nil, nil
	if state.hold_mode == "COMBO" then c.target = unit end
	H.trace("HIT", "OWN_HOOK_LATCH " .. source)
end

function H.watch_hook(me, hook, now)
	local c, shot = state.combo, state.combo.intent
	if not shot then return end
	if now > shot.expires then
		c.intent = nil
		return
	end
	if not shot.rescue and H.live_unit(shot.target) then
		local mod = NPC.GetModifier(shot.target, "modifier_pudge_meat_hook")
		if mod then H.hook_contact(me, shot.target, mod, now, "poll") end
	end
	if not c.intent or not hook then return end
	local cooldown=(Ability.GetCooldown(hook) or 0)>0
	if cooldown or NPC.HasModifier(me, "modifier_pudge_meat_hook_followthrough") then
		shot.launched = true
		local cast=shot.cast
		if not shot.launch_t and cast and shot.owner and not shot.cancelled and not shot.rescue
			and not Ability.IsInAbilityPhase(hook) and now>=cast.cast_issue_t+cast.cast_pt and (cooldown or shot.phase_end) then
			local px,py=Entity.GetAbsOriginXYZ(me)
			if px then
				shot.launch_t,shot.dx,shot.dy=shot.phase_end or now,cast.dir_x,cast.dir_y
				shot.source=cooldown and "cooldown" or "followthrough"
				shot.ox,shot.oy=px+cast.dir_x*K.HOOK_START_OFFSET,py+cast.dir_y*K.HOOK_START_OFFSET
			end
		end
	elseif not shot.cancelled and not shot.launched and now > shot.issued + 0.2 and not state.pending_cast.active and not state.active_cast.in_phase then
		c.intent = nil
	end
end

function H.observe_pull_end(mod,now)
	local c = state.combo
	if mod and mod == c.follow_mod then
		if state.review and state.review.kind=="q" and state.review.target==c.follow_unit then state.review.pull_end=now end
		c.follow_mod,c.follow_unit,c.q_end = nil,nil,now
		if cfg.debug_trace then H.trace("HIT","PULL_END gap="..(c.channel_start and string.format("%.3f",c.channel_start-now) or "unknown")) end
	end
end

function H.hook_landed(pl, now)
	if pl.landed then return end
	local out, incoming, tick = H.get_latencies()
	pl.landed = now + H.clamp(out + incoming + 3 * tick, 0.18, 0.32)
	pl.checked, state.combo.pull_step_pos = false, nil
	H.observe_pull_end(pl.mod,now)
end

function H.edge_changed(me, ab, pl, now)
	if not pl.checked then return true end
	if not ab or not H.live_unit(pl.target) or state.combo.r_ack_until or state.combo.r_active then return false end
	if pl.blocked or pl.wait_exec or pl.wait_move then return true end
	if not pl.outside or now == pl.probed then return false end
	pl.probed = now
	local x,y = Entity.GetAbsOriginXYZ(me)
	local tx,ty = Entity.GetAbsOriginXYZ(pl.target)
	if not x or not tx then return false end
	local d2=H.dist2d_sq_xy(x,y,tx,ty)
	if d2<=pl.outside*pl.outside then return true end
	if cfg.lead_ms<=0 or not cfg.edge_r or not cfg.pull_step or pl.landed or pl.early or not pl.seen then return false end
	return d2<=(pl.outside+100)^2 and (not pl.last_d_t or now-pl.last_d_t>0.015 or (pl.motion_at and now-pl.motion_at<0.05))
end

function H.dismember_active(me, ab)
	if not ab or Ability.IsInAbilityPhase(ab) then return false end
	return (Ability.IsChannelling and Ability.IsChannelling(ab))
		or (NPC.GetChannellingAbility and NPC.GetChannellingAbility(me)==ab)
end

function H.track_dismember(me, ab, now)
	local c = state.combo
	if H.dismember_active(me,ab) then
		if not c.r_channel then
			if cfg.debug_trace then H.trace("HIT",string.format("R_CHANNEL from_order=%.3f phase=%.3f gap=%s",
				c.r_sent and now-c.r_sent or -1,c.r_phase_at and now-c.r_phase_at or -1,
				c.q_end and string.format("%.3f",now-c.q_end) or "unknown")) end
			c.channel_start = now
			if state.review and c.r_target and state.review.target==c.r_target then state.review.channel=now end
			c.r_channel = true
		end
		c.own_step,c.own_r=nil,nil
		c.r_active, c.r_phase, c.r_phase_at = true,nil,nil
		c.pulled, c.pull_step_pos, c.intent, c.r_ack_until, c.blink_pending, c.blink_preview = nil,nil,nil,nil,nil,nil
		return
	end
	if ab and Ability.IsInAbilityPhase(ab) then
		if not c.r_phase then
			c.r_phase_at = now
			if state.review and c.r_target and state.review.target==c.r_target then state.review.phase=now end
			if cfg.debug_trace then H.trace("HIT",string.format("R_PHASE from_order=%.3f",c.r_sent and now-c.r_sent or -1)) end
		end
		c.r_active, c.r_phase, c.r_ack_until, c.pull_step_pos = true, true, nil, nil
		c.phase_seen = now
		return
	end
	if c.r_phase and ab and (Ability.GetCooldown(ab) or 0)>0 and now-(c.phase_seen or now)<0.075 then return end
	if c.r_channel then
		if cfg.debug_trace then H.trace("HIT",string.format("R_END duration=%.3f",now-(c.channel_start or now))) end
		state.rot.channel_ended = true
	elseif c.r_phase or (c.r_ack_until and now>=c.r_ack_until) then
		if state.review and c.r_target and state.review.target==c.r_target then
			state.review.missed=c.r_phase and "bp_replay_interrupted" or "bp_replay_no_ack"
		end
		if cfg.debug_trace then H.trace("HIT",c.r_phase and "R_PHASE_INTERRUPTED" or "R_NO_ACK") end
	else
		return
	end
	c.r_active,c.r_channel,c.r_phase,c.r_phase_at,c.r_sent,c.r_ack_until,c.r_target = nil,nil,nil,nil,nil,nil,nil
	c.own_r=nil
	c.channel_start,c.q_end = nil,nil
end

function H.cover_hook_gap(me,v,pl,d,rng,ab,now)
	if not cfg.cover_gap or pl.cover or not pl.seen or not pl.motion_at or now-pl.motion_at>0.05
		or not pl.sent or H.pending_break(now) or not H.permitted("combo_items","item_sheepstick")
		or H.item_wait("item_sheepstick",now) or NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_MUTED) then return false end
	local out,_,tick=H.get_latencies()
	local before=(d-rng)/(pl.v_pull+(NPC.GetMoveSpeed(me) or 0))
	if before<out+tick or before>out+tick+0.10 then return false end
	local x,y=Entity.GetAbsOriginXYZ(v)
	if not x or not pl.home_x then return false end
	local left=H.dist2d_xy(pl.home_x,pl.home_y,x,y)/pl.v_pull
	local cp=Ability.GetCastPoint(ab,true) or 0
	if cp<=0 then cp=0.30 end
	if left>before+cp+out or left<=out+tick or (Ability.GetCooldown(ab) or 0)>before then return false end
	local def=H.read_defense(v)
	if def.invuln or def.reflect or def.bkb or def.linken then return false end
	local tr=state.trackers[Entity.GetIndex(v)]
	if tr and (tr.disable_until or 0)>now+before+cp+out then return false end
	local it=NPC.GetItem(me,"item_sheepstick",true)
	local mana=NPC.GetMana(me) or 0
	if not H.is_item_castable_now(me,it,mana) or d>H.get_item_range(me,it,800) or (Ability.GetCastPoint(it,true) or 0)>0.01 then return false end
	if mana<(Ability.GetManaCost(it) or 0)+(Ability.GetManaCost(ab) or 0)+(cfg.reserve_r and cfg.reserve_extra or 0) then return false end
	if not H.item_ready_to_send(me,"combo_items","item_sheepstick",it) then return false end
	pl.cover=true
	Ability.CastTarget(it,v,false,false,true,K.ORDER_ID)
	H.item_sent("item_sheepstick",it,now)
	H.trace("HIT","PULL_HEX")
	return true
end

function H.pull_disabled(me)
	return NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_COMMAND_RESTRICTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_NIGHTMARED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_TAUNTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_FEARED)
end

function H.observe_forward(me,x,y,now)
	local c=state.combo
	local step=c.own_step
	if not step or not step.x or now<=step.sent then return end
	local rec=c.intent or (c.pulled and state.review)
	if not rec or not rec.step or rec.forward or now>step.expires then step.x=nil return end
	local dx,dy=x-step.x,y-step.y
	local along=dx*step.nx+dy*step.ny
	local cross=math.abs(dx*step.ny-dy*step.nx)
	local limit=(NPC.GetMoveSpeed(me) or 0)*(now-step.sent+0.07)+12
	if dx*dx+dy*dy>limit*limit then step.x=nil return end
	if along>=3 and cross<=math.max(4,along*0.50) then
		rec.forward=now
		step.x=nil
		if cfg.debug_trace then H.trace("HIT",string.format("MOVE_OBSERVED delay=%.3f",now-rec.step)) end
	end
end

function H.direct_step(me,sx,sy,pz,safe,now,px,py)
	local goal = Vector(sx,sy,H.ground_z(sx,sy,pz))
	local player = Players.GetLocal()
	local direct = Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION
	if direct and player and Player.PrepareUnitOrders then
		Player.PrepareUnitOrders(player,direct,nil,goal,nil,Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
			me,false,false,false,true,K.ORDER_ID,false)
	else
		NPC.MoveTo(me,goal,false,false,false,true,K.ORDER_ID,false)
	end
	H.own_step(me,now,safe)
	local step=state.combo.own_step
	step.x,step.y,step.nx,step.ny=px,py,(sx-px)/safe,(sy-py)/safe
	state.last_order_at=now
	return goal
end

function H.hook_projectile(shot,data)
	local cast=shot.cast
	if not cast or not shot.owner or shot.cancelled or shot.rescue or shot.step or shot.handle
		or not data.origin or not data.velocity or not data.source or data.source~=Heroes.GetLocal() then return end
	local name=string.lower(tostring(data.fullName or "").." "..tostring(data.name or ""))
	if not name:find("pudge",1,true) or not name:find("hook",1,true) then return end
	local dx,dy,speed=H.norm2d(data.velocity.x,data.velocity.y)
	if speed<100 or dx*cast.dir_x+dy*cast.dir_y<0.98 then return end
	local now=GameRules.GetGameTime()
	if now>shot.watch_until then return end
	shot.launched,shot.launch_t,shot.handle,shot.source=true,now,data.handle,"projectile"
	shot.ox,shot.oy,shot.dx,shot.dy,shot.speed=data.origin.x,data.origin.y,dx,dy,speed
end

function H.try_flight_step(me,hook,r,shot,now)
	if not cfg.pull_step or not cfg.pre_step or not shot.launch_t or shot.step or shot.cancelled or shot.destroyed
		or shot.overridden or shot.rescue or shot.owner~=state.hold_mode or (shot.owner=="ENEMY" and not cfg.after_aim)
		or not hook or not r or not H.combo_ab_enabled("pudge_dismember") or not shot.cast
		or state.pending_cast.active or state.active_cast.in_phase or H.is_timed_intent(shot.cast.intent)
		or now<(state.self_settle_until or 0) or now<=shot.launch_t or state.last_order_at==now then return end
	local target=shot.target
	if not H.enemy_candidate(me,target) or Entity.IsDormant(target) or (NPC.IsVisible and not NPC.IsVisible(target))
		or H.is_invuln_or_out(target) or NPC.HasModifier(target,"modifier_pudge_meat_hook") then return end
	local px,py,pz=Entity.GetAbsOriginXYZ(me)
	local tx,ty=Entity.GetAbsOriginXYZ(target)
	if not px or not tx then return end
	local ox,oy,dx,dy=shot.ox,shot.oy,shot.dx,shot.dy
	if not ox or H.dist2d_sq_xy(ox,oy,px,py)>100^2 then return end
	local along=H.point_to_ray_2d(tx,ty,ox,oy,dx,dy)
	if along<700 then return end
	local traveled=(now-shot.launch_t)*shot.speed
	local speed=NPC.GetMoveSpeed(me) or 0
	if H.pull_disabled(me) or NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_ROOTED) or speed<20 then
		shot.locked=true
		return
	end
	if shot.locked then shot.unlocked=true end
	shot.locked=nil
	if NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_SILENCED) or (Ability.GetLevel(r) or 0)<1
		or not Ability.IsCastable(r,NPC.GetMana(me)) or (Ability.CanBeExecuted and Ability.CanBeExecuted(r)~=-1) then return end
	local _,width,_,reach=H.get_hook_params(me,hook)
	local hull=H.get_hull(target)
	local tr=state.trackers[Entity.GetIndex(target)]
	local vx,vy=tr and tr.svx or 0,tr and tr.svy or 0
	local eta=(along-traveled-width-hull)/math.max(100,shot.speed-vx*dx-vy*dy)
	local window=shot.unlocked and 0.32 or 0.18
	if along>=1200 and not NPC.IsRunning(target) and vx*vx+vy*vy<35*35 and not H.pending_break(now) then
		window=math.max(window,cfg.flight_ms*0.001)
	end
	if eta<=0 or eta>window then return end
	if eta>0.18 then
		local def=H.read_defense(target)
		if def.linken or def.reflect then return end
	end
	local ix,iy=tx+vx*eta,ty+vy*eta
	local sx,side=H.point_to_ray_2d(ix,iy,ox,oy,dx,dy)
	if side>width+hull-20 or sx>reach+width+hull-24 or traveled>=reach then return end
	local tipx,tipy=ox+dx*(traveled-K.HOOK_START_OFFSET),oy+dy*(traveled-K.HOOK_START_OFFSET)
	H.collect_obstacles(me,target,px,py,reach,shot.speed,0,now)
	if not H.is_corridor_clear(tipx,tipy,tipx+dx*reach,tipy+dy*reach,shot.speed,width,reach-traveled+K.HOOK_START_OFFSET,
		6,0,ix,iy,hull,true,false,true,me,hook,now) then return end
	local out,_,tick=H.get_latencies()
	local length=H.clamp(speed*(eta+out+tick+0.04),32,eta>0.18 and along>=1350 and 144 or 104)
	local nx,ny=H.norm2d(ix-px,iy-py)
	local x,y,z=px+nx*length,py+ny*length,pz or 128
	H.refresh_local_trees(px,py,z,now)
	for i=1,math.ceil(length/32) do
		local check=math.min(i*32,length)
		if H.is_point_blocked(px+nx*check,py+ny*check,z,K.HERO_HULL_DEF) then return end
	end
	if not cfg.blink_tower and H.is_inside_enemy_tower(me,x,y,25) and not H.is_inside_enemy_tower(me,px,py,0) then return end
	H.direct_step(me,x,y,z,length,now,px,py)
	shot.step=now
	if cfg.debug_trace then H.trace("HIT",string.format("FLIGHT_STEP eta=%.3f len=%.0f source=%s",eta,length,shot.source)) end
end

function H.close_hook_gap(me, pl, px, py, pz, vx, vy, gap, now)
	if pl.landed or pl.attempts >= 3 then return end
	local nx, ny, d = H.norm2d(vx-px,vy-py)
	local speed, pull = NPC.GetMoveSpeed(me) or 0, pl.v_pull
	local keep = H.get_hull(me) + H.get_hull(pl.target) + 16
	if speed < 20 then pl.wait_move=true return end
	if d <= keep + 12 then return end
	local out, incoming, tick = H.get_latencies()
	if pl.attempts > 0 then
		local dx, dy = px-pl.sample_x, py-pl.sample_y
		local along, cross = nx*dx + ny*dy, math.abs(nx*dy-ny*dx)
		local wrong_way = cross > 6 and cross > math.max(0,along) or along < -5
		if along >= 3 and not wrong_way then
			pl.last_progress = now
			pl.sample_x, pl.sample_y = px,py
		end
		if not pl.resume and now < pl.retry_at then return end
		local next_pos = state.combo.pull_step_pos
		local near_goal = next_pos and H.dist2d_xy(px,py,next_pos.x,next_pos.y) < math.max(32,speed*(out+tick)+16)
		local stalled = now - (pl.last_progress or pl.sent) >= math.max(2*tick,0.075)
		if not pl.resume and not wrong_way and not near_goal and not stalled then return end
		if not pl.resume and pl.attempts == 2 and not pl.last_progress and not wrong_way then return end
	elseif now < (pl.retry_at or -1e9) then
		return
	end
	local face = math.max(0,H.calc_turn_time(me,vx,vy,pz) or 0)
	local start = out + tick + face
	if gap <= pull * start and pl.attempts == 0 then return end
	local travel = speed * math.max(0,(gap - pull*start)/(speed+pull))
	local length = math.min(d-keep,travel + math.max(cfg.step_cap or 180, speed*(out+tick)+24))
	if length < 12 then return end
	H.refresh_local_trees(px,py,pz,now)
	local safe = 0
	for i = 1, math.ceil(length/32) do
		local test = math.min(length,i*32)
		if H.is_point_blocked(px+nx*test,py+ny*test,pz,K.HERO_HULL_DEF) then break end
		safe = test
	end
	if safe < 12 then pl.retry_at = now+0.08 return end
	local sx, sy = px+nx*safe, py+ny*safe
	local goal=H.direct_step(me,sx,sy,pz,safe,now,px,py)
	if state.review and state.review.kind=="q" and not state.review.step then state.review.step=now end
	pl.attempts = pl.attempts + 1
	pl.sent, pl.sample_x, pl.sample_y = now,px,py
	pl.retry_at = now + face + math.max(0.08,out+incoming+tick)
	state.combo.pull_step_pos = {x=sx,y=sy,z=goal.z}
	if cfg.debug_trace then
		H.trace("COMBO",string.format("PULL_STEP #%d %.0fu gap=%.0f speed=%.0f",pl.attempts,safe,gap,speed))
	end
end

function H.r_unavailable(me, r_ab)
	if not r_ab or (Ability.GetLevel(r_ab) or 0) <= 0 or not H.combo_ab_enabled("pudge_dismember") then
		return true
	end
	if (Ability.GetCooldown(r_ab) or 0.0) > 0.6 then
		return true
	end
	if (NPC.GetMana(me) or 0.0) < (Ability.GetManaCost(r_ab) or 0.0) then
		return true
	end
	return false
end

function H.handle_pulled_victim(me, r_ab, now, allow_continue)
	local pl = state.combo.pulled
	if not pl then
		state.combo.pull_step_pos = nil
		return false
	end
	local v = pl.target
	if not H.enemy_candidate(me,v) then
		state.combo.pulled = nil
		state.combo.pull_step_pos = nil
		return false
	end
	if not pl.landed then
		local live = NPC.GetModifier(v, "modifier_pudge_meat_hook")
		if live == pl.mod then pl.seen = true
		elseif pl.seen and not live then H.hook_landed(pl, now) end
	end
	if pl.landed and not pl.recovery_checked then
		pl.recovery_checked = true
		if allow_continue and state.hold_mode == "ENEMY" and cfg.after_aim and not pl.is_manual
			and r_ab and not H.r_unavailable(me, r_ab) then
			local cd = Ability.GetCooldown(r_ab) or 0
			if cd > 0 then
				local _, _, tick = H.get_latencies()
				pl.wait_deadline = math.min(pl.hit_t + 1.8, now + cd + 2 * tick)
			end
		end
	end
	local r_unavail = H.r_unavailable(me, r_ab)
	local want_post_bb = cfg.after_block and r_unavail and (state.hold_mode == "COMBO" or state.hold_mode == "ENEMY") and (not pl.is_manual or cfg.after_manual)
	if want_post_bb and pl.landed then
		local vtr = state.trackers[Entity.GetIndex(v)]
		if vtr then vtr.vx, vtr.vy, vtr.svx, vtr.svy, vtr.forced = 0.0, 0.0, 0.0, 0.0, false end
		state.combo.post_hook_bb = { target = v, mode = state.hold_mode, expires = now + 5.0 }
		state.combo.pulled = nil
		state.combo.pull_step_pos = nil
		return false
	end
	local can_wait = pl.wait_deadline and now <= pl.wait_deadline and allow_continue
		and state.hold_mode == "ENEMY" and cfg.after_aim and not r_unavail
	if (pl.landed and now > pl.landed and not can_wait) or now - pl.hit_t > 1.8 or Entity.IsSameTeam(me, v) then
		local vtr = state.trackers[Entity.GetIndex(v)]
		if vtr and pl.landed then vtr.vx, vtr.vy, vtr.svx, vtr.svy, vtr.forced = 0.0, 0.0, 0.0, 0.0, false end
		state.combo.pulled = nil
		state.combo.pull_step_pos = nil
		return false
	end
	if not allow_continue then
		if not pl.skip_logged and cfg.debug_trace then
			pl.skip_logged = true
			H.trace("HIT", "PULL_SKIP mode=" .. tostring(state.hold_mode) .. " after_aim=" .. tostring(cfg.after_aim))
		end
		return false
	end
	if not r_ab or (Ability.GetLevel(r_ab) or 0) <= 0 then
		return not pl.landed
	end
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	local vx, vy = Entity.GetAbsOriginXYZ(v)
	if not px or not vx then return false end
	local d = H.dist2d_xy(px, py, vx, vy)
	if pl.last_d_t and now > pl.last_d_t + 0.015 then
		if pl.prev_x and pl.prev_y then
			local nx, ny = H.norm2d(vx - px, vy - py)
			local speed = ((pl.prev_x - vx) * nx + (pl.prev_y - vy) * ny) / (now - pl.last_d_t)
			pl.motion_at,pl.closing=nil,nil
			local dt=now-pl.last_d_t
			if dt<=0.10 and speed>=400 and speed<=2600 then
				local closing=pl.prev_gap and (pl.prev_gap-d)/dt or speed
				pl.v_pull,pl.motion_at=speed,now
				pl.closing=H.clamp(closing,0,speed+math.max(0,NPC.GetMoveSpeed(me) or 0))
			end
		end
		pl.prev_x,pl.prev_y,pl.last_d_t,pl.prev_gap=vx,vy,now,d
	end

	local disabled = H.pull_disabled(me)
	local r_rng = H.get_dismember_range(me, r_ab)
	pl.outside = d > r_rng and r_rng or nil
	if not H.combo_ab_enabled("pudge_dismember") or (Ability.GetCooldown(r_ab) or 0) > 0.6 then
		if not pl.skip_logged and cfg.debug_trace then
			pl.skip_logged = true
			H.trace("HIT", "PULL_SKIP R_DISABLED_OR_COOLDOWN")
		end
		return not pl.landed
	end
	if disabled or H.is_channelling_any(me) or NPC.HasModifier(me, "modifier_pudge_dismember") then
		if not pl.blocked and cfg.debug_trace then H.trace("HIT", string.format("PULL_LOCKED d=%.0f",d)) end
		pl.blocked = true
		return true
	end
	pl.resume=pl.blocked or pl.wait_move
	pl.blocked,pl.wait_exec,pl.wait_move=false,false,false
	local lead
	if d > r_rng and cfg.edge_r and cfg.pull_step and cfg.lead_ms>0 and pl.motion_at and now-pl.motion_at<0.05
		and not pl.landed and not pl.early and pl.seen and not H.pending_break(now) then
		local out,_,tick = H.get_latencies()
		local advance = math.min(100,pl.v_pull*cfg.lead_ms*0.001,(pl.closing or pl.v_pull)*(out+tick))
		if d-r_rng <= advance and not H.read_defense(v).linken then lead = advance end
	end
	if d <= r_rng or lead then
		state.combo.pull_step_pos = nil
		if (cfg.edge_r or (pl.landed and not NPC.HasModifier(me, "modifier_pudge_meat_hook_followthrough")))
			and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED) then
			local ok, result = H.try_cast_dismember(me, r_ab, v, now, lead)
			pl.wait_exec = not ok
			if ok and lead then pl.early = true end
			if ok then
				if cfg.debug_trace then H.trace("HIT", string.format("EDGE_R %.0f/%.0f +%.3fs", d, r_rng, now - pl.hit_t)) end
			elseif result == "BREAK" and pl.landed and state.combo.break_pending then
				pl.landed = math.min(pl.hit_t + 1.8, math.max(pl.landed, state.combo.break_pending.expires))
			elseif cfg.debug_trace and not pl.reported_wait then
				pl.reported_wait = true
				H.trace("HIT", string.format("EDGE_WAIT d=%.0f r=%.0f mana=%.0f exec=%s reason=%s",d,r_rng,NPC.GetMana(me) or 0,
					tostring(Ability.CanBeExecuted and Ability.CanBeExecuted(r_ab)), tostring(result or "not_ready")))
			end
		end
		return true
	end
	if pl.landed then
		if cfg.pull_step and d <= r_rng+110 then H.approach_target(me,v,r_rng,now,"R") end
		return true
	end
	if cfg.pull_step and (NPC.GetMana(me) or 0) >= (Ability.GetManaCost(r_ab) or 0) then
		if NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_ROOTED) or NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_SILENCED) then
			pl.wait_move=true
			return true
		end
		if H.cover_hook_gap(me,v,pl,d,r_rng,r_ab,now) then return true end
		if cfg.early_break and cfg.linken_enable and (pl.sent or d-r_rng<=410) and d-r_rng > 160 and not H.pending_break(now) and H.read_defense(v).linken then
			if H.try_break_linkens(me,v,r_ab,now,true) then pl.retry_at=now return true end
		end
		H.close_hook_gap(me, pl, px, py, pz or 128, vx, vy, d - r_rng, now)
		if cfg.phase_pull and not pl.boots and pl.sent and now>pl.sent and d-r_rng>410 and not H.pending_break(now)
			and H.permitted("combo_items","item_phase_boots") and not NPC.HasState(me,Enum.ModifierState.MODIFIER_STATE_MUTED) then
			local it=NPC.GetItem(me,"item_phase_boots",true)
			if H.is_item_castable_now(me,it,NPC.GetMana(me)) and H.item_ready_to_send(me,"combo_items","item_phase_boots",it) then
				Ability.CastNoTarget(it,false,false,true,K.ORDER_ID)
			local step = state.combo.own_step
			if step and step.mode == state.hold_mode and step.sent == state.last_order_at and now < step.expires then
				step.phase_sent = now
			end
				pl.boots,state.last_order_at=true,now
				if state.review and state.review.kind=="q" and state.review.target==v then state.review.phase_boots=now end
				H.trace("HIT","PULL_PHASE_BOOTS")
			end
		end
	end
	return true
end

function H.active_neutral(me, now)
	local c = state.combo
	local id = c.neutral_id
	if id then
		local it = NPC.GetItem(me, id, true)
		if it and H.is_valid_ability(it) and Ability.GetName(it) == id then return id, it end
		c.neutral_id = nil
	elseif now < (c.neutral_scan_at or 0) then
		return nil
	end
	c.neutral_scan_at = now + 0.15
	local ids = cfg.neutral_order
	for i = 1, #ids do
		local nm = ids[i]
		local it = NPC.GetItem(me, nm, true)
		if it and H.is_valid_ability(it) and Ability.GetName(it) == nm then
			c.neutral_id = nm
			return nm, it
		end
	end
end

function H.neutral_value(it, key, fallback)
	local v = Ability.GetLevelSpecialValueFor(it, key)
	if type(v) == "number" and v > 0 then return v end
	return fallback
end

function H.try_neutral(me, target, d, now, def, mana, reserve, hp, px, py, pz, tx, ty, tz)
	local c = state.combo
	if not cfg.neutrals_enable or not cfg.neutral_order or #cfg.neutral_order == 0 then return false end
	if c.blink_pending or c.pulled or H.pending_break(now) then return false end
	local id, it = H.active_neutral(me, now)
	if not it or not H.permitted("neutral_items", id) or not H.is_item_castable_now(me, it, mana) then return false end
	if c.neutral_pending == it and now < (c.neutral_retry or 0) then return false end
	if Item and Item.RequiresCharges and Item.RequiresCharges(it) and (Item.GetCurrentCharges(it) or 0) <= 0 then return false end
	local price = Ability.GetManaCost(it) or 0
	if price > 0 and mana < reserve + price then return false end
	local recipient, x, y, z
	if id == "item_brick" or id == "item_crippling_crossbow" then
		if def.bkb or def.invuln or def.linken or def.aeon or (cfg.reflect_safe and def.reflect) then return false end
		if d > H.get_item_range(me, it, id == "item_brick" and 600 or 700) then return false end
		recipient = target
	elseif id == "item_polliwog_charm" then
		if hp > 70 or d > 1000 then return false end
		recipient = me
	elseif id == "item_seeds_of_serenity" then
		if hp > 70 or d > H.neutral_value(it, "radius", 400) or NPC.IsRunning(me) then return false end
		x, y, z = px, py, pz
	elseif id == "item_fallen_sky" then
		if def.bkb or d <= 250 or d > H.get_item_range(me, it, 1200) then return false end
		if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED) or NPC.IsRunning(target) then return false end
		if not H.is_blink_spot_safe(me, tx, ty, tz or pz or 128) then return false end
		x, y, z = tx, ty, tz
	elseif id == "item_heavy_blade" then
		if NPC.HasModifier(me, "modifier_rod_of_atos_debuff") or NPC.HasModifier(me, "modifier_item_rod_of_atos_debuff") then
			x, y, z = px, py, pz
		elseif not def.bkb and d <= H.get_item_range(me, it, 700)
			and (NPC.HasModifier(target, "modifier_ghost_state") or NPC.HasModifier(target, "modifier_item_glimmer_cape_fade") or NPC.HasModifier(target, "modifier_item_aeon_disk_buff")) then
			x, y, z = tx, ty, tz
		else
			return false
		end
	elseif id == "item_mana_draught" then
		local max_mp = NPC.GetMaxMana(me) or 0
		local restore = H.neutral_value(it, "mana_restore", 90) + max_mp * H.neutral_value(it, "mana_restore_pct", 3) * 0.01
		if d < 650 or max_mp - mana < restore or NPC.IsAttacking(me) then return false end
		if H.count_heroes_around(me, px, py, 600) > 0 then return false end
	elseif id == "item_ash_legion_shield" then
		if d > math.min(650, H.neutral_value(it, "block_radius", 800)) or (hp > 80 and d > 300) then return false end
	elseif id == "item_kobold_cup" then
		if d <= 250 or d > H.neutral_value(it, "buff_radius", 1000) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return false end
	elseif id == "item_jidi_pollen_bag" then
		if def.bkb or d > H.neutral_value(it, "debuff_radius", 900) then return false end
	elseif id == "item_idol_of_screeauk" then
		if d > 700 then return false end
	elseif id == "item_minotaur_horn" then
		if d > 600 or H.has_debuff_immune(me) then return false end
	elseif id == "item_demonicon" then
		if d > 900 then return false end
	elseif id == "item_metamorphic_mandible" then
		if hp < 60 or d < 500 or d > 1000 or not NPC.IsRunning(target) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return false end
	elseif id == "item_riftshadow_prism" then
		if hp < 60 or d > 650 then return false end
	else
		return false
	end
	if not H.item_ready_to_send(me, "neutral_items", id, it) then return false end
	if recipient then
		Ability.CastTarget(it, recipient, false, false, true, K.ORDER_ID)
	elseif x then
		Ability.CastPosition(it, Vector(x, y, z or pz or 128), false, false, true, K.ORDER_ID, false)
	else
		Ability.CastNoTarget(it, false, false, true, K.ORDER_ID)
	end
	c.neutral_pending, c.neutral_retry = it, now + 0.25
	c.last_item_t, state.last_order_at = now, now
	H.trace("NEUTRAL_ORDER", id)
	return true
end

function H.remaining_mana(me,now)
	local mana=NPC.GetMana(me) or 0
	local c=state.combo
	if c.heap_balance then
		if now<c.heap_commit_until and mana>c.heap_balance then return c.heap_balance end
		c.heap_balance,c.heap_commit_until=nil,nil
	end
	return mana
end

function H.use_soul_ring(me, ring, now)
	if not H.item_ready_to_send(me, "combo_items", "item_soul_ring", ring) then return false end
	Ability.CastNoTarget(ring, false, false, true, K.ORDER_ID)
	H.item_sent("item_soul_ring", ring, now)
	return true
end

function H.plan_soul_ring(me, target, d, mana, reserve, q_cost, now)
	if not H.permitted("combo_items", "item_soul_ring") or H.item_wait("item_soul_ring", now) then return end
	local it = NPC.GetItem(me, "item_soul_ring", true)
	if not H.is_item_castable_now(me, it, mana) then return end
	local cost = Ability.GetHealthCost and Ability.GetHealthCost(it) or 0
	if (Entity.GetHealth(me) or 0) <= (cost > 0 and cost or 170) then return end
	local boosted = mana + H.neutral_value(it, "mana_gain", 170)
	local need = reserve
	local q = NPC.GetAbility(me, "pudge_meat_hook")
	local single = state.hold_mode == "ENEMY"
	local hook_planned = false
	local ready = q and (single or H.combo_ab_enabled("pudge_meat_hook")) and (Ability.GetLevel(q) or 0) > 0
		and now >= (state.manual_hook_until or 0) and not state.combo.pulled
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
		and (not Ability.IsHidden or not Ability.IsHidden(q)) and (not Ability.IsActivated or Ability.IsActivated(q))
		and (Ability.GetCooldown(q) or 0) <= 0
	if ready then
		local status = -1
		if Ability.CanBeExecuted then status = Ability.CanBeExecuted(q) end
		local no_mana = Enum.AbilityCastResult and Enum.AbilityCastResult.NO_MANA or 14
		local cost_q = Ability.GetManaCost(q) or 0
		ready = (status == -1 or status == no_mana) and boosted >= cost_q
			and (status == no_mana or Ability.IsCastable(q, boosted))
		if ready then
			local _, width, _, range = H.get_hook_params(me, q)
			local attack = (NPC.GetAttackRange and NPC.GetAttackRange(me) or 175) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(me) or 0)
			local close = math.max(H.get_dismember_range(me, NPC.GetAbility(me, "pudge_dismember")), attack)
			hook_planned = d <= H.hook_reach(range, width, H.get_hull(target)) and (single or cfg.close_q or d > close)
			if hook_planned and mana < cost_q then return it, boosted, true end
		end
	end
	if not hook_planned then
		if d > 900 then return end
		need = math.max(0, need - q_cost)
	end
	if d <= 600 and cfg.flesh_heap_auto and H.combo_ab_enabled("pudge_flesh_heap")
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED) then
		local heap = NPC.GetAbility(me, "pudge_flesh_heap")
		if heap and (Ability.GetLevel(heap) or 0) > 0 and (Ability.GetCooldown(heap) or 0) <= 1.2 then
			need = need + (Ability.GetManaCost(heap) or 0)
		end
	end
	if mana < need and (d <= 900 or hook_planned) then return it, boosted, true end
	if d <= 900 and not (cfg.fast_q and hook_planned) then return it, boosted, false end
end

K.bloodstone_damage_items = {"item_dagon_5", "item_ethereal_blade", "item_spirit_vessel", "item_essence_distiller", "item_urn_of_shadows"}

function H.bloodstone_damage(me, target, d, r, mana, now, px, py, tx, ty, hp_pct, def, probe, q_reserved)
	local rot = NPC.GetAbility(me, "pudge_rot")
	local single = state.hold_mode == "ENEMY"
	local silenced = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
	if rot and (Ability.GetLevel(rot) or 0) > 0 then
		local manual = state.rot.manual
		local active = Ability.GetToggleState(rot) and (manual or not state.rot.owned or hp_pct > cfg.rot_off_hp)
		local post = state.combo.post_hook_bb
		local allow = not single or (post and post.target == target and cfg.after_block and now < post.expires)
		local auto = allow and not manual and not silenced and hp_pct > cfg.rot_on_hp and cfg.rot_combo and H.combo_ab_enabled("pudge_rot")
		if active or auto or (state.rot.pending_state == true and hp_pct > cfg.rot_off_hp) then
			local reach = H.get_rot_radius(me, rot) + H.get_hull(target)
			if d <= reach or (active and H.count_heroes_around(me, px, py, reach, true) > 0) then return true end
			if not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED) and cfg.walk_mode < 2 and NPC.IsRunning(me) then
				local nx, ny = H.norm2d(tx - px, ty - py)
				local closing = (state.walk_vx or 0) * nx + (state.walk_vy or 0) * ny
				if closing > 0 and d - reach <= closing * 0.6 then return true end
			end
		end
	end
	if not silenced then
		local q = NPC.GetAbility(me, "pudge_meat_hook")
		local rr = H.get_dismember_range(me, r)
		local attack = (NPC.GetAttackRange and NPC.GetAttackRange(me) or 175) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(me) or 0)
		if q and (single or H.combo_ab_enabled("pudge_meat_hook")) and (Ability.GetLevel(q) or 0) > 0
			and (single or cfg.close_q or d > math.max(rr, attack)) and now >= (state.manual_hook_until or 0)
			and (Ability.GetCooldown(q) or 0) <= 1.2 and mana >= (Ability.GetManaCost(q) or 0) then return true end
		if not single and r and H.combo_ab_enabled("pudge_dismember") and (Ability.GetLevel(r) or 0) > 0
			and (Ability.GetCooldown(r) or 0) <= 1.2 and mana >= (Ability.GetManaCost(r) or 0)
			and d <= rr + 110 and not H.r_hazard(def, 0.30) then return true end
	end
	if probe("item_shivas_guard", "self", 850, nil, false, false, mana) then return true end
	if not q_reserved and probe("item_blood_grenade", "point", 900, nil, false, true, mana) then return true end
	for _, id in ipairs(K.bloodstone_damage_items) do
		if probe(id, "target", K.target_base[id], nil, true, true, mana) then return true end
	end
	return false
end

function H.try_combo_items(me, target, r_ab, d, now, in_channel, pending_q_cost, defer_phase, bag)
	if (not cfg.items_enable and (in_channel or not cfg.neutrals_enable)) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false
	end
	local credit = state.combo.ring_credit
	if (now - (state.combo.last_item_t or -10.0)) < 0.045 then
		if not credit or credit.time ~= state.combo.last_item_t or credit.target ~= target
			or credit.mode ~= state.hold_mode or now <= credit.time or (NPC.GetMana(me) or 0) < credit.required then
			return false
		end
	end
	state.combo.ring_credit = nil
	local def = H.read_defense(target)
	if def.invuln then
		return false
	end
	local mana = H.remaining_mana(me,now)
	local mhp = Entity.GetMaxHealth(me) or 1
	local hp_pct = (Entity.GetHealth(me) or mhp) * 100.0 / math.max(1, mhp)
	local res = H.get_mana_reserve(me, r_ab, in_channel) + (pending_q_cost or 0)
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	local tx, ty, tz = Entity.GetAbsOriginXYZ(target)
	if not px or not tx then return false end

	local ring, budget, urgent
	if not in_channel and hp_pct > 30 and cfg.items_enable and (not bag or bag.item_soul_ring) then
		ring, budget, urgent = H.plan_soul_ring(me, target, d, mana, res, pending_q_cost or 0, now)
		if urgent and H.use_soul_ring(me, ring, now) then return true end
	end
	local function cast_item(nm, kind, max_r, hp_gate, skip_reflect, skip_bkb, probe_mana)
		if bag and not bag[nm] then return false end
		local hard = nm == "item_sheepstick" or nm == "item_abyssal_blade"
		local root = nm == "item_rod_of_atos" or nm == "item_gungir"
		if not H.permitted("combo_items", nm) then return false end
		local item = H.get_item_handle(me, nm)
		if not item or not H.is_item_castable_now(me, item, probe_mana or budget or mana, not probe_mana and ring and mana) then return false end
		if H.item_wait(nm,now) then return false end
		if K.item_group[nm]=="urn" and (not NPC.IsHero(target) or not Item or not Item.GetCurrentCharges or (Item.GetCurrentCharges(item) or 0)<=0) then
			return false
		end
		local icost = Ability.GetManaCost(item) or 0.0
		if probe_mana and icost > 0 and probe_mana < icost + res then return false end
		local need_ring = icost > 0 and mana < icost + res
		if need_ring and (not ring or budget < icost + res) then return false end
		if hp_gate and hp_pct > hp_gate then return false end
		if hard or root then
			local c = state.combo
			if c.control_target == target and now < (c.control_until or 0) then return false end
			local tr = state.trackers[Entity.GetIndex(target)]
			if tr then
				local out, _, tick = H.get_latencies()
				local lead = out + tick + (Ability.GetCastPoint(item, true) or 0) + H.calc_turn_time(me, tx, ty, tz or pz)
				local busy_until = tr.disable_until or 0
				if root then
					if H.predicted_root_time(target, tr, now, def) then return false end
					busy_until = math.max(busy_until, tr.immobile_until or 0)
					if nm == "item_rod_of_atos" then lead = lead + d / 1500 end
				end
				if busy_until > now + lead then return false end
			end
		end
		local ax, ay = tx, ty
		if kind == "self" or kind == "self_target" then
			if d > (max_r or 650.0) then return false end
			if nm == "item_bloodstone" and not H.bloodstone_damage(me, target, d, r_ab, mana - icost, now,
				px, py, tx, ty, hp_pct, def, cast_item, (pending_q_cost or 0) > 0) then return false end
		elseif kind == "target" then
			if skip_bkb and def.bkb then return false end
			if skip_reflect and cfg.reflect_safe and def.reflect then return false end
			if def.linken or d > H.get_item_range(me, item, max_r or 600.0) then return false end
		elseif kind == "point" then
			if skip_bkb and def.bkb then return false end
			local irng = H.get_item_range(me, item, max_r or 1100.0)
			if nm == "item_blood_grenade" then
				if d > irng + 220.0 then return false end
				ax, ay = H.grenade_point(me, item, target, d, px, py, tx, ty, now)
				if not ax then return false end
			elseif d > irng then return false end
		else
			return false
		end
		if not H.item_ready_to_send(me, "combo_items", nm, item) then return false end
		if probe_mana then return true end
		if need_ring then
			if not H.use_soul_ring(me, ring, now) then return false end
			state.combo.ring_credit = {time = now, target = target, mode = state.hold_mode, required = res + icost}
			return true
		end
		if kind == "self" then
			Ability.CastNoTarget(item, false, false, true, K.ORDER_ID)
		elseif kind == "self_target" then
			Ability.CastTarget(item, me, false, false, true, K.ORDER_ID)
		elseif kind == "target" then
			Ability.CastTarget(item, target, false, false, true, K.ORDER_ID)
		else
			Ability.CastPosition(item, Vector(ax, ay, tz or pz or 128.0), false, false, true, K.ORDER_ID, false)
		end
		state.combo.last_item_t = now
		if hard or root then
			local out, _, tick = H.get_latencies()
			state.combo.control_target = target
			state.combo.control_until = now + math.max(0.15, out + 2 * tick)
		end
		H.item_sent(nm,item,now)
		return true
	end

	if in_channel then
		if not cfg.shield_channel then return false end
		if cast_item("item_shivas_guard", "self", 900.0) then return true end
		if cast_item("item_blade_mail", "self", 700.0, cfg.item_hp_thresh + 25.0) then return true end
		return false
	end

	if hp_pct <= (cfg.item_hp_thresh or 35.0) + 15.0 then
		if cast_item("item_bloodstone", "self", 500.0) then return true end
	end
	if hp_pct <= (cfg.item_hp_thresh or 35.0) then
		if cast_item("item_satanic", "self", 350.0) then return true end
		if cast_item("item_blade_mail", "self", 650.0) then return true end
		if cast_item("item_lotus_orb", "self_target", 650.0) then return true end
		if cast_item("item_glimmer_cape", "self_target", 650.0) then return true end
	end
	if d <= 550.0 and (not H.has_debuff_immune(me)) then
		if cast_item("item_black_king_bar", "self", 550.0) then return true end
	end
	if H.try_neutral(me, target, d, now, def, mana, res, hp_pct, px, py, pz, tx, ty, tz) then return true end
	if not cfg.items_enable then return false end
	if cast_item("item_sheepstick", "target", 800.0, nil, true, true) then return true end
	if cast_item("item_abyssal_blade", "target", 175.0, nil, true, false) then return true end
	if cast_item("item_bloodthorn", "target", 900.0, nil, true, true) then return true end
	if cast_item("item_orchid", "target", 900.0, nil, true, true) then return true end
	if cast_item("item_nullifier", "target", 900.0, nil, true, true) then return true end
	if cast_item("item_rod_of_atos", "target", 1100.0, nil, true, true) then return true end
	if cast_item("item_gungir", "point", 1100.0, nil, false, true) then return true end
	if cast_item("item_diffusal_blade", "target", 600.0, nil, true, true) then return true end
	if cast_item("item_disperser", "target", 600.0, nil, true, true) then return true end
	if cast_item("item_heavens_halberd", "target", 500.0, nil, true, true) then return true end
	if cast_item("item_shivas_guard", "self", 850.0) then return true end
	if cast_item("item_veil_of_discord", "self", 900.0) then return true end
	if cast_item("item_ethereal_blade", "target", 800.0, nil, true, true) then return true end
	if cast_item("item_dagon_5", "target", 640.0, nil, true, true) then return true end
	if cast_item("item_spirit_vessel", "target", 750.0, nil, true, true) then return true end
	if cast_item("item_essence_distiller","target",850,nil,true,true) then return true end
	if (not bag or bag.item_essence_distiller) and (not def.bkb) and (not def.linken) and (not (cfg.reflect_safe and def.reflect))
		and H.permitted("combo_items", "item_essence_distiller") and not H.item_wait("item_essence_distiller", now) then
		local ed_it = H.get_item_handle(me, "item_essence_distiller")
		if ed_it and H.is_item_castable_now(me, ed_it, mana) and Item and Item.GetCurrentCharges and (Item.GetCurrentCharges(ed_it) or 0) > 0
			and NPC.IsHero(target) and NPC.IsRunning and NPC.IsRunning(target) then
			local ed_rng = H.get_item_range(me, ed_it, 850.0)
			local ed_cost = Ability.GetManaCost(ed_it) or 0.0
			if d > ed_rng and d <= ed_rng + 360.0 and (ed_cost <= 0 or mana >= ed_cost + res)
				and H.item_ready_to_send(me, "combo_items", "item_essence_distiller", ed_it) then
				local enx, eny = H.norm2d(tx - px, ty - py)
				Ability.CastPosition(ed_it, Vector(px + enx * ed_rng, py + eny * ed_rng, tz or pz or 128.0), false, false, true, K.ORDER_ID, false)
				state.combo.last_item_t = now
				H.item_sent("item_essence_distiller", ed_it, now)
				return true
			end
		end
	end
	if cast_item("item_urn_of_shadows", "target", 750.0, nil, true, true) then return true end
	if cast_item("item_harpoon", "target", 700.0, nil, true, true) then return true end
	if (not bag or bag.item_blood_grenade) and (pending_q_cost or 0)==0 and H.permitted("combo_items","item_blood_grenade") then
		local q=NPC.GetAbility(me,"pudge_meat_hook")
		local ready=q and H.combo_ab_enabled("pudge_meat_hook") and (Ability.GetLevel(q) or 0)>0 and Ability.IsCastable(q,mana)
		if not ready and cast_item("item_blood_grenade","point",900,nil,false,true) then return true end
	end
	if state.combo.bb_active and (state.combo.bb_phase == "BLOCK" or state.combo.bb_phase == "OVERTAKE") then
		defer_phase = true
	end
	if not defer_phase and d > 220.0 and d < 1200.0 and cast_item("item_phase_boots", "self", 1200.0) then return true end

	return false
end

function H.chase_geom(me, target, px, py, tx, ty, now)
	local c = state.combo
	local my_hull = H.get_hull(me)
	local t_hull = H.get_hull(target)
	local touch = my_hull + t_hull
	local my_ms = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(me)) or 300.0
	local tidx = Entity.GetIndex and Entity.GetIndex(target) or nil
	local tr = tidx and state.trackers[tidx] or nil
	local vx = tr and (tr.svx or tr.vx) or 0.0
	local vy = tr and (tr.svy or tr.vy) or 0.0
	local v_spd = math.sqrt(vx * vx + vy * vy)
	local target_running = (NPC.IsRunning and NPC.IsRunning(target)) == true
	local _, tyaw_deg
	if Entity.GetRotationPYR then _, tyaw_deg = Entity.GetRotationPYR(target) end
	local has_yaw = type(tyaw_deg) == "number"
	local fx, fy = 0.0, 0.0
	if has_yaw then
		local yrad = tyaw_deg * (math.pi / 180.0)
		fx, fy = math.cos(yrad), math.sin(yrad)
	end
	if target_running or v_spd >= 40.0 then
		c.bb_target = target
		c.bb_last_move_t = now
	end
	local latched = (not target_running) and v_spd < 40.0 and c.bb_target == target
		and (now - (c.bb_last_move_t or -10.0)) <= 0.35 and has_yaw
	local moving, ux, uy, t_spd = false, 0.0, 0.0, 0.0
	if v_spd >= 40.0 and (target_running or (v_spd >= 90.0 and v_spd <= 600.0)) then
		moving, ux, uy, t_spd = true, vx / v_spd, vy / v_spd, v_spd
	elseif (target_running or latched) and has_yaw then
		moving, ux, uy, t_spd = true, fx, fy, (NPC.GetMoveSpeed and NPC.GetMoveSpeed(target)) or 300.0
	end
	local bx, by = ux, uy
	if moving and has_yaw and (target_running or latched) and not (tr and tr.forced) then
		bx, by = fx, fy
	end
	local to_x, to_y = H.norm2d(tx - px, ty - py)
	local away_spd = moving and (t_spd * (ux * to_x + uy * to_y)) or 0.0
	local sx, sy = -by, bx
	local rx, ry = px - tx, py - ty
	local ms_no_col = Enum and Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_NO_UNIT_COLLISION
	local ms_fly = Enum and Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_FLYING
	local phased = (NPC.HasState and ((ms_no_col and NPC.HasState(target, ms_no_col)) or (ms_fly and NPC.HasState(target, ms_fly)))) == true
	local me_phased = (NPC.HasState and ms_no_col and NPC.HasState(me, ms_no_col)) == true
	local g = c._chase_g
	if not g then g = {} c._chase_g = g end
	g.t_hull = t_hull
	g.touch = touch
	g.my_ms = my_ms
	g.tr = tr
	g.moving = moving
	g.t_spd = t_spd
	g.bx = bx
	g.by = by
	g.sx = sx
	g.sy = sy
	g.away_spd = away_spd
	g.along_b = rx * bx + ry * by
	g.lat_b = rx * sx + ry * sy
	g.phased = phased
	g.me_phased = me_phased
	g.latched = latched
	return g
end

function H.calc_hero_block_point(me, target, g, px, py, tx, ty, gz, now)
	local c = state.combo
	local rx, ry = px - tx, py - ty
	local dist = math.sqrt(rx * rx + ry * ry)
	local cos_a = (dist > 0.0001) and H.clamp((rx * g.bx + ry * g.by) / dist, -1.0, 1.0) or 1.0
	local angle_deg = math.deg(math.acos(cos_a))
	if angle_deg > 90.0 then
		if g.my_ms <= g.t_spd + 8.0 then
			c.bb_side = nil
			return nil, nil, "CHASE", angle_deg
		end
		if c.bb_side ~= 1.0 and c.bb_side ~= -1.0 then
			c.bb_side = (g.lat_b >= 0.0) and 1.0 or -1.0
		elseif (g.lat_b * c.bb_side) < -24.0 then
			c.bb_side = -c.bb_side
		end
		local cos45 = 0.70710678118655
		local side = c.bb_side
		local s = side * cos45
		local gx = tx + (g.bx * cos45 - g.by * s) * 200.0
		local gy = ty + (g.bx * s + g.by * cos45) * 200.0
		if H.is_point_blocked(gx, gy, gz, K.HERO_HULL_DEF) then
			side = -side
			s = side * cos45
			gx = tx + (g.bx * cos45 - g.by * s) * 200.0
			gy = ty + (g.bx * s + g.by * cos45) * 200.0
			if H.is_point_blocked(gx, gy, gz, K.HERO_HULL_DEF) then
				c.bb_side = nil
				return nil, nil, "CHASE", angle_deg
			end
			c.bb_side = side
		end
		return gx, gy, "FLANK", angle_deg
	end
	c.bb_side = nil
	local style = cfg.bb_style or 1
	local lead = (style == 0) and 0.0 or ((style == 2) and 70.0 or 30.0)
	local distance = 72.0 + g.touch + lead
	local ms_diff = g.t_spd - g.my_ms
	if ms_diff > 0.0 then
		distance = distance + ms_diff * 0.34
	end
	local phase = "BLOCK"
	if angle_deg > 30.0 then
		phase = "OVERTAKE"
		distance = distance + 400.0
	end
	distance = distance + math.max(0.0, dist * 0.75 - 200.0)
	local cos10 = 0.98480775301221
	local sin10 = 0.17364817766693
	local x1, y1 = tx + g.bx * distance, ty + g.by * distance
	local x2 = tx + (g.bx * cos10 + g.by * sin10) * distance
	local y2 = ty + (-g.bx * sin10 + g.by * cos10) * distance
	local x3 = tx + (g.bx * cos10 - g.by * sin10) * distance
	local y3 = ty + (g.bx * sin10 + g.by * cos10) * distance
	local d1 = H.dist2d_sq_xy(x1, y1, px, py)
	local d2 = H.dist2d_sq_xy(x2, y2, px, py)
	local d3 = H.dist2d_sq_xy(x3, y3, px, py)
	if d2 > d1 then
		x1, x2, y1, y2, d1, d2 = x2, x1, y2, y1, d2, d1
	end
	if d3 > d1 then
		x1, x3, y1, y3, d1, d3 = x3, x1, y3, y1, d3, d1
	end
	if d3 > d2 then
		x2, x3, y2, y3, d2, d3 = x3, x2, y3, y2, d3, d2
	end
	if not H.is_point_blocked(x1, y1, gz, K.HERO_HULL_DEF) then
		return x1, y1, phase, angle_deg
	end
	if not H.is_point_blocked(x2, y2, gz, K.HERO_HULL_DEF) then
		return x2, y2, phase, angle_deg
	end
	if not H.is_point_blocked(x3, y3, gz, K.HERO_HULL_DEF) then
		return x3, y3, phase, angle_deg
	end
	local short_d = math.max(g.touch + 28.0, distance * 0.50)
	local sx_p, sy_p = tx + g.bx * short_d, ty + g.by * short_d
	if not H.is_point_blocked(sx_p, sy_p, gz, K.HERO_HULL_DEF) then
		return sx_p, sy_p, phase, angle_deg
	end
	local mx_p, my_p = (tx + x1) * 0.5, (ty + y1) * 0.5
	if not H.is_point_blocked(mx_p, my_p, gz, K.HERO_HULL_DEF) then
		return mx_p, my_p, phase, angle_deg
	end
	return tx, ty, phase, angle_deg
end

function H.clear_block_path(c, end_follow)
	c.bb_active, c.bb_phase, c.bb_goal, c.bb_target = nil, nil, nil, nil
	c.bb_side, c.bb_weave, c.bb_last_move_t = nil, nil, nil
	if end_follow then c.post_hook_bb = nil end
end

function H.run_walk_and_attack(me, target, d, now, rot_ab, force_block)
	local wm = cfg.walk_mode or 0
	local c = state.combo
	if wm >= 2 then
		H.clear_block_path(c, false)
		if wm == 3 then return false end
		force_block = false
	elseif force_block then
		wm = 0
	end
	local atk_r = (NPC.GetAttackRange and NPC.GetAttackRange(me) or 175.0) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(me) or 0.0)
	local attacking = NPC.IsAttacking and NPC.IsAttacking(me)
	if now < (c.atk_windup_until or 0.0) then
		if (not attacking) and c.atk_order_t and (now - c.atk_order_t) > 0.16 and d > atk_r + 65.0 then
			c.atk_windup_until = 0.0
			c.atk_release_t = nil
		else
			return true
		end
	end
	if attacking and c.atk_release_t and now < c.atk_release_t then
		return true
	end
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	local tx, ty, tz = Entity.GetAbsOriginXYZ(target)
	if not px or not tx then return false end
	local g = H.chase_geom(me, target, px, py, tx, ty, now)
	local block_wanted = force_block or ((wm == 0) and (cfg.bodyblock == true))
	local max_bb_d = force_block and 550.0 or 320.0
	local can_block = block_wanted and g.moving and (not g.phased)
	local bb_engaged = can_block and (not g.me_phased) and d <= max_bb_d and (g.my_ms > g.t_spd + 8.0 or g.along_b >= -15.0)
	local disarmed = NPC.HasState and NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	local atk_ready = (not disarmed) and (now >= (c.atk_next_t or 0.0)) and (not H.is_invuln_or_out(target))
	local can_atk = atk_ready and d <= atk_r + 10.0
	if can_atk and wm == 0 and g.moving then
		local spa = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 1.4
		local turn_t = H.calc_turn_time(me, tx, ty, pz) or 0.0
		local windup = H.clamp(spa * 0.295, 0.12, 0.52) + turn_t
		local r_ab_rot = rot_ab or (NPC.GetAbility and NPC.GetAbility(me, "pudge_rot"))
		local has_rot_ab = r_ab_rot and (Ability.GetLevel(r_ab_rot) or 0) > 0
		local rot_r = has_rot_ab and H.get_rot_radius(me, r_ab_rot) or 250.0
		local rot_reach = rot_r + g.t_hull
		local rot_on = (r_ab_rot and Ability.GetToggleState and Ability.GetToggleState(r_ab_rot) == true) or false
		local mhp = Entity.GetMaxHealth(me) or 1
		local hp_pct = (Entity.GetHealth(me) or mhp) * 100.0 / math.max(1, mhp)
		local rot_want = cfg.rot_combo and H.combo_ab_enabled("pudge_rot")
		local rot_mode = rot_on or (rot_want and has_rot_ab and hp_pct > (cfg.rot_off_hp or 15.0))
		local tr = g.tr
		local immobile = tr and (((tr.disable_until or 0.0) > now + windup) or ((tr.immobile_until or 0.0) > now + windup))
		local raw_dmg = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(me)) or (NPC.GetTrueDamage and NPC.GetTrueDamage(me)) or 70.0
		local arm_m = (NPC.GetArmorDamageMultiplier and NPC.GetArmorDamageMultiplier(target)) or 1.0
		local killable = (Entity.GetHealth(target) or 9999.0) <= raw_dmg * arm_m * 1.15
		local rdx, rdy = px - tx, py - ty
		local rdist = math.sqrt(rdx * rdx + rdy * rdy)
		local rcos = (rdist > 0.0001) and H.clamp((rdx * g.bx + rdy * g.by) / rdist, -1.0, 1.0) or 1.0
		local ang = math.deg(math.acos(rcos))
		local safe_front_hit = (cfg.bb_hits == true) and (ang <= 30.0) and (g.along_b >= g.touch + 42.0) and (g.t_spd * windup < (g.along_b - g.touch - 18.0))
		if not immobile and not killable then
			if bb_engaged and (force_block or rot_mode) and (not safe_front_hit) and (ang <= 90.0 or g.away_spd >= -35.0) then
				can_atk = false
			elseif g.away_spd > 45.0 and g.along_b < -5.0 then
				local out_l, _, tk = H.get_latencies()
				local d_after = d + g.away_spd * windup
				local close_cap = math.max(g.touch + 42.0, atk_r - math.min(cfg.attack_inset or 20.0, 45.0))
				if rot_mode then
					local rot_buf = math.max(35.0, g.away_spd * (out_l + tk) + 18.0)
					can_atk = (d <= close_cap) and (d_after <= rot_reach - rot_buf) and (g.my_ms >= g.away_spd - 10.0 or d <= g.touch + 48.0)
				else
					can_atk = (d <= close_cap) and (d_after <= atk_r + g.touch + 55.0)
				end
			end
		end
	end
	if can_atk then
		local pl = Players and Players.GetLocal and Players.GetLocal() or nil
		if pl and Player and Player.AttackTarget then
			Player.AttackTarget(pl, me, target, false, false, true, K.ORDER_ID, false)
			local out_lat, _, tick = H.get_latencies()
			local spa = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 1.4
			local turn_t = H.calc_turn_time(me, tx, ty, pz) or 0.0
			local est_wind = H.clamp(spa * 0.295, 0.12, 0.55) + turn_t + out_lat + tick
			c.atk_order_t = now
			c.bb_active = false
			c.bb_phase = nil
			c.bb_goal = nil
			c.atk_next_t = now + math.max(0.25, spa)
			c.atk_windup_until = now + est_wind
			c.atk_release_t = c.atk_windup_until
			state.last_order_at = now
			return true
		end
	end
	if (c.pulled and not c.pulled.landed) or wm == 2 or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED) then
		c.bb_active = false
		c.bb_phase = nil
		c.bb_goal = nil
		return false
	end
	local min_mv = cfg.min_move or 12.0
	local goal_x, goal_y = nil, nil
	local used_bb = false
	if wm == 0 then
		if bb_engaged then
			local gz = tz or pz or 128.0
			H.refresh_local_trees(px, py, gz, now)
			local bx_g, by_g, bb_phase = H.calc_hero_block_point(me, target, g, px, py, tx, ty, gz, now)
			if bx_g and by_g then
				used_bb = true
				c.bb_active = true
				c.bb_phase = bb_phase
				goal_x, goal_y = bx_g, by_g
				if not c.bb_goal then c.bb_goal = {} end
				c.bb_goal.x, c.bb_goal.y, c.bb_goal.z = goal_x, goal_y, gz
			end
		end
		if not used_bb then
			c.bb_active = false
			c.bb_side = nil
			c.bb_weave = nil
			c.bb_phase = nil
			c.bb_goal = nil
			if g.moving then
				local gz = tz or pz or 128.0
				H.refresh_local_trees(px, py, gz, now)
				if g.away_spd < -35.0 and d <= g.touch + 35.0 then
					goal_x, goal_y = tx, ty
				else
					local t_lead = H.clamp(d / math.max(180.0, g.my_ms + 140.0), 0.25, 0.70)
					local lead = H.clamp(g.t_spd * t_lead, 80.0, 260.0)
					if g.away_spd < -35.0 then
						lead = math.min(lead, math.max(0.0, d - g.touch))
					end
					goal_x, goal_y = tx + g.bx * lead, ty + g.by * lead
				end
				if H.is_point_blocked(goal_x, goal_y, gz, K.HERO_HULL_DEF) then
					local mx, my = (tx + goal_x) * 0.5, (ty + goal_y) * 0.5
					if not H.is_point_blocked(mx, my, gz, K.HERO_HULL_DEF) then
						goal_x, goal_y = mx, my
					else
						goal_x, goal_y = tx, ty
					end
				end
			else
				local stick = math.max(0.0, 50.0 - (cfg.keep_inset or 50.0))
				if d > math.max(g.touch + 48.0, stick + min_mv) then
					if stick <= 1.0 then
						goal_x, goal_y = tx, ty
					else
						local nx, ny = H.norm2d(px - tx, py - ty)
						goal_x, goal_y = tx + nx * stick, ty + ny * stick
					end
				end
			end
		end
	elseif wm == 1 then
		c.bb_active = false
		c.bb_side = nil
		c.bb_phase = nil
		c.bb_goal = nil
		local cur_pos = Input.GetWorldCursorPos()
		if cur_pos then
			goal_x, goal_y = cur_pos.x, cur_pos.y
		end
	end
	local style = cfg.bb_style or 1
	local base_cd = (style == 0) and 0.033 or ((style == 2) and 0.095 or 0.034)
	local base_shift = (style == 0) and 8.0 or ((style == 2) and 20.0 or 14.0)
	local big_turn = c.bb_active and c.last_goal_x and goal_x and H.dist2d_sq_xy(goal_x, goal_y, c.last_goal_x, c.last_goal_y) >= 1024.0
	local move_cd
	if c.bb_active then
		if force_block then
			move_cd = big_turn and math.min(base_cd, 0.034) or base_cd
		else
			move_cd = big_turn and math.min(base_cd, 0.034) or math.max(base_cd, 0.085)
		end
	else
		move_cd = (wm == 0 and g.moving) and 0.095 or 0.10
	end
	if (now - (c.last_move_t or -10.0)) < move_cd then
		return false
	end
	local step_min = c.bb_active and 12.0 or min_mv
	if goal_x and goal_y and H.dist2d_xy(px, py, goal_x, goal_y) >= step_min then
		if not big_turn then
			local min_shift = c.bb_active and (force_block and base_shift or math.max(base_shift, 12.0)) or ((wm == 0 and g.moving) and math.max(14.0, min_mv) or min_mv)
			local dedup_win = c.bb_active and ((style == 2) and 0.16 or 0.11) or ((wm == 0 and g.moving) and 0.16 or 0.24)
			if c.last_goal_x and (now - c.last_move_t) < dedup_win and NPC.IsRunning(me)
				and H.dist2d_sq_xy(goal_x, goal_y, c.last_goal_x, c.last_goal_y) < min_shift * min_shift then
				return false
			end
		end
		c.last_goal_x, c.last_goal_y = goal_x, goal_y
		NPC.MoveTo(me, Vector(goal_x, goal_y, tz or pz or 128.0), false, false, false, true, K.ORDER_ID, false)
		H.own_step(me, now, H.dist2d_xy(px, py, goal_x, goal_y))
		c.last_move_t = now
		state.last_order_at = now
		return true
	end
	return false
end

function H.tick_team_items(me, now, reserve, bag)
	if (bag and not bag.team) or not ui.team_items or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false
	end
	if (now - (state.combo.last_item_t or -10.0)) < 0.12 then
		return false
	end
	local px, py = Entity.GetAbsOriginXYZ(me)
	if not px then return false end
	local allies_tot
	local min_ally_hp = 100.0
	local mhp = Entity.GetMaxHealth(me) or 1
	local hp_pct = (Entity.GetHealth(me) or mhp) * 100.0 / math.max(1, mhp)
	local mana = math.max(0,H.remaining_mana(me,now)-(reserve or 0))
	local min_a = cfg.team_min_allies or 2
	local hp_gate = cfg.item_hp_thresh or 35.0
	local function scan_allies()
		if allies_tot then return allies_tot > 0 end
		local en, al = H.count_heroes_around(me, px, py, 800.0)
		if en <= 0 then allies_tot = 0 return false end
		allies_tot = al + 1
		local all_h = state.hero_list or Heroes.GetAll()
		if all_h then
			for ai = 1, #all_h do
				local h = all_h[ai]
				if h and h ~= me and H.is_valid_npc(h) and Entity.IsSameTeam(me, h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) and not NPC.HasModifier(h, "modifier_monkey_king_fur_army_soldier") then
					local hx, hy = Entity.GetAbsOriginXYZ(h)
					if hx and H.dist2d_sq_xy(px, py, hx, hy) <= 640000.0 then
						local hm = Entity.GetMaxHealth(h) or 1
						local hp_h = ((Entity.GetHealth(h) or hm) / math.max(1, hm)) * 100.0
						if hp_h < min_ally_hp then min_ally_hp = hp_h end
					end
				end
			end
		end
		return true
	end
	local list = K.TEAM_AOE_ITEMS
	for i = 1, #list do
		local nm = list[i]
		if (not bag or bag[nm]) and H.permitted("team_items", nm) then
			local it = NPC.GetItem(me, nm, true)
			if it and H.is_item_castable_now(me, it, mana) then
				if not scan_allies() then return false end
				local min_hp_any = math.min(hp_pct, min_ally_hp)
				local need = (allies_tot >= min_a and (min_hp_any <= 75.0 or nm == "item_ancient_janggo" or nm == "item_boots_of_bearing")) or (min_hp_any <= hp_gate)
				if need and not H.item_wait(nm,now) and H.item_ready_to_send(me, "team_items", nm, it) then
					Ability.CastNoTarget(it, false, false, true, K.ORDER_ID)
					H.item_sent(nm,it,now)
					state.last_order_at = now
					return true
				end
			end
		end
	end
	if (not bag or bag.item_solar_crest) and H.permitted("team_items", "item_solar_crest") then
		local sc = NPC.GetItem(me, "item_solar_crest", true)
		if sc and not H.item_wait("item_solar_crest",now) and H.is_item_castable_now(me, sc, mana) then
			if not scan_allies() then return false end
			local s_hp = hp_gate + 15.0
			local s_tgt = (hp_pct <= s_hp) and me or nil
			if s_tgt then s_hp = hp_pct end
			local sc_rng = H.get_item_range(me, sc, 1000.0)
			local all_h = state.hero_list or Heroes.GetAll()
			if all_h then
				for i = 1, #all_h do
					local h = all_h[i]
					if h and h ~= me and H.is_valid_npc(h) and Entity.IsSameTeam(me, h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) and not NPC.HasModifier(h, "modifier_monkey_king_fur_army_soldier") then
						local hx, hy = Entity.GetAbsOriginXYZ(h)
						if hx and H.dist2d_xy(px, py, hx, hy) <= sc_rng then
							local hm = Entity.GetMaxHealth(h) or 1
							local hp_h = ((Entity.GetHealth(h) or hm) / math.max(1, hm)) * 100.0
							if hp_h <= s_hp then
								s_hp = hp_h
								s_tgt = h
							end
						end
					end
				end
			end
			if s_tgt and H.item_ready_to_send(me, "team_items", "item_solar_crest", sc) then
				Ability.CastTarget(sc, s_tgt, false, false, true, K.ORDER_ID)
				H.item_sent("item_solar_crest",sc,now)
				state.last_order_at = now
				return true
			end
		end
	end
	if (not bag or bag.item_glimmer_cape) and H.permitted("team_items", "item_glimmer_cape") then
		local gc = NPC.GetItem(me, "item_glimmer_cape", true)
		if gc and not H.item_wait("item_glimmer_cape",now) and H.is_item_castable_now(me, gc, mana) then
			if not scan_allies() then return false end
			local g_tgt = nil
			local g_hp = hp_gate
			if hp_pct <= g_hp and not H.is_unit_invisible(me) then
				g_tgt = me
				g_hp = hp_pct
			end
			local all_h = state.hero_list or Heroes.GetAll()
			if all_h then
				for i = 1, #all_h do
					local h = all_h[i]
					if h and h ~= me and H.is_valid_npc(h) and Entity.IsSameTeam(me, h) and Entity.IsAlive(h) and not Entity.IsDormant(h) and not NPC.IsIllusion(h) and not H.is_unit_invisible(h) and not NPC.HasModifier(h, "modifier_monkey_king_fur_army_soldier") then
						local hx, hy = Entity.GetAbsOriginXYZ(h)
						if hx and H.dist2d_xy(px, py, hx, hy) <= H.get_item_range(me,gc,600) then
							local hm = Entity.GetMaxHealth(h) or 1
							local hp_h = ((Entity.GetHealth(h) or hm) / math.max(1, hm)) * 100.0
							if hp_h <= g_hp then
								g_hp = hp_h
								g_tgt = h
							end
						end
					end
				end
			end
			if g_tgt and H.item_ready_to_send(me, "team_items", "item_glimmer_cape", gc) then
				Ability.CastTarget(gc, g_tgt, false, false, true, K.ORDER_ID)
				H.item_sent("item_glimmer_cape",gc,now)
				state.last_order_at = now
				return true
			end
		end
	end
	return false
end

function H.find_enemy_rubick(me)
	local rh = state.rubick.hero
	if rh and H.is_valid_npc(rh) then
		return rh
	end
	local now = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0.0
	if state.rubick.checked and (now - (state.rubick.last_check_t or -10.0)) < 3.0 then
		return nil
	end
	state.rubick.checked = true
	state.rubick.last_check_t = now
	state.rubick.hero = nil
	local all_h = state.hero_list or Heroes.GetAll()
	if not all_h then return nil end
	for i = 1, #all_h do
		local h = all_h[i]
		if h and not Entity.IsSameTeam(me, h) and NPC.GetUnitName(h) == "npc_dota_hero_rubick" then
			state.rubick.hero = h
			return h
		end
	end
	return nil
end

function H.mark_rubick_stealable(me, spell_name, now, confirmed, rot_ab, hook_ab, r_ab)
	if not confirmed or not cfg.anti_rubick or not (state.rubick.hero or (me and H.find_enemy_rubick(me))) then return end
	if spell_name == "pudge_meat_hook" then
		local hcd = hook_ab and (Ability.GetCooldown(hook_ab) or 0.0) or 0.0
		if hcd > 0.5 and state.rubick.prot_hook_cd_end and math.abs((now + hcd) - state.rubick.prot_hook_cd_end) <= 0.35 then
			return
		end
		if (now - (state.rubick.prot_hook_t or -10.0)) <= 0.65 then
			if hcd > 0.5 and not state.rubick.prot_hook_cd_end then
				state.rubick.prot_hook_cd_end = now + hcd
			end
			return
		end
	elseif spell_name == "pudge_dismember" then
		local rcd = r_ab and (Ability.GetCooldown(r_ab) or 0.0) or 0.0
		if rcd > 0.5 and state.rubick.prot_r_cd_end and math.abs((now + rcd) - state.rubick.prot_r_cd_end) <= 0.35 then
			return
		end
		if (now - (state.rubick.prot_r_t or -10.0)) <= 0.65 then
			if rcd > 0.5 and not state.rubick.prot_r_cd_end then
				state.rubick.prot_r_cd_end = now + rcd
			end
			return
		end
	end
	if state.rubick.last_stealable == spell_name and state.rubick.confirmed then
		return
	end
	state.rubick.last_stealable = spell_name
	state.rubick.last_cast_t = now
	state.rubick.confirmed = true
	if rot_ab then
		if (GameRules and GameRules.IsPaused and GameRules.IsPaused())
			or (Input and Input.IsInputCaptured and Input.IsInputCaptured())
			or (Menu and Menu.Opened and Menu.Opened())
			or (Input and Input.IsPopupOpen and Input.IsPopupOpen()) then
			return
		end
		H.tick_anti_rubick(me, rot_ab, now, hook_ab, r_ab)
	end
end

function H.observe_rubick_casts(me, hook_ab, r_ab, now)
	local hcd = hook_ab and (Ability.GetCooldown(hook_ab) or 0.0) or 0.0
	local rcd = r_ab and (Ability.GetCooldown(r_ab) or 0.0) or 0.0
	local hp = state.rubick.hook_cd_prev
	local rp = state.rubick.r_cd_prev
	if hp == nil then
		state.rubick.hook_cd_prev = hcd
	else
		if hp > 0.5 and hcd <= 0.1 then
			state.rubick.prot_hook_cd_end = nil
			state.rubick.prot_hook_t = -10
		elseif cfg.anti_rubick and hcd > 0.5 and (hp <= 0.1 or hcd > hp + 0.5) and H.find_enemy_rubick(me) then
			H.mark_rubick_stealable(me, "pudge_meat_hook", now, true, nil, hook_ab, r_ab)
		end
		state.rubick.hook_cd_prev = hcd
	end
	if rp == nil then
		state.rubick.r_cd_prev = rcd
	else
		if rp > 0.5 and rcd <= 0.1 then
			state.rubick.prot_r_cd_end = nil
			state.rubick.prot_r_t = -10
		elseif cfg.anti_rubick and rcd > 0.5 and (rp <= 0.1 or rcd > rp + 0.5) and H.find_enemy_rubick(me) then
			H.mark_rubick_stealable(me, "pudge_dismember", now, true, nil, hook_ab, r_ab)
		end
		state.rubick.r_cd_prev = rcd
	end
end

function H.tick_anti_rubick(me, rot_ab, now, hook_ab, r_ab)
	local has_rot_work = state.rot.flick_on_due or state.rot.flick_off_due or state.rot.pending_state ~= nil
	if not cfg.anti_rubick and not has_rot_work then return false end
	if not cfg.anti_rubick then
		state.rot.flick_on_due = false
		state.rot.flick_restore_on = false
		state.rubick.last_stealable = nil
		state.rubick.confirmed = false
	end
	if not has_rot_work and not state.rubick.last_stealable then return false end
	local has_rot = rot_ab and (Ability.GetLevel(rot_ab) or 0) > 0
	local rot_on = false
	local disabled = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_COMMAND_RESTRICTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
	local mhp = Entity.GetMaxHealth(me) or 1
	local hp_pct = (Entity.GetHealth(me) or mhp) * 100.0 / math.max(1, mhp)
	local invis_blk = cfg.invis_safe and H.is_unit_invisible(me)
	local in_dism = H.dismember_active(me, r_ab)
	if has_rot then
		rot_on = (Ability.GetToggleState and Ability.GetToggleState(rot_ab) == true) or false
		if not state.rot.init_checked then
			state.rot.init_checked = true
			if rot_on and not state.rot.owned and not state.rot.sent_on_at then
				state.rot.manual = true
			end
		end
		if state.rot.pending_state ~= nil then
			if rot_on == state.rot.pending_state then
				state.rot.owned = rot_on
				state.rot.pending_state = nil
			elseif now >= (state.rot.pending_until or 0.0) then
				state.rot.pending_state = nil
			end
		end
		if state.rot.flick_on_due and now >= (state.rot.flick_on_at or 0.0) then
			if state.rot.manual or now > (state.rot.flick_on_at or 0.0) + 0.35 then
				state.rot.flick_on_due = false
				state.rot.flick_restore_on = false
			elseif (not rot_on) and (not disabled) and hp_pct > 12.0 and (not invis_blk)
				and (now - (state.rot.last_toggle_t or -10.0)) >= 0.036 then
				Ability.Toggle(rot_ab, false, false, true, K.ORDER_ID)
				state.rot.flick_on_due = false
				state.rubick.last_stealable = nil
				state.rubick.confirmed = false
				state.rot.owned = true
				state.rot.manual = false
				state.rot.pending_state = true
				state.rot.pending_until = now + 0.20
				state.rot.sent_on_at = now
				state.rot.last_toggle_t = now
				state.last_order_at = now
				if (not state.rot.flick_restore_on) and not (in_dism and cfg.dism_rot) then
					state.rot.flick_off_due = true
					state.rot.flick_off_at = now + 0.07
				end
				state.rot.flick_restore_on = false
				H.trace("RUBICK", "ROT_CYCLE_ON")
				return true
			end
		end
		if state.rot.flick_off_due and now >= (state.rot.flick_off_at or 0.0) then
			if in_dism and cfg.dism_rot then
				state.rot.flick_off_due = false
			elseif rot_on and state.rot.owned and (not state.rot.manual) and (not disabled)
				and (now - (state.rot.last_toggle_t or -10.0)) >= 0.036 then
				Ability.Toggle(rot_ab, false, false, true, K.ORDER_ID)
				state.rot.flick_off_due = false
				state.rot.reason = nil
				state.rot.pending_state = false
				state.rot.pending_until = now + 0.20
				state.rot.last_toggle_t = now
				state.last_order_at = now
				H.trace("RUBICK", "ROT_FLICK_END")
				return true
			elseif (not rot_on) and now >= (state.rot.flick_off_at or 0.0) + 0.15 then
				state.rot.flick_off_due = false
			end
		end
	end
	if not cfg.anti_rubick then return false end
	local rub = H.find_enemy_rubick(me)
	if not rub or not Entity.IsAlive(rub) then return false end
	local last_sp = state.rubick.last_stealable
	if not last_sp then return false end
	if (not state.rubick.confirmed) and (now - (state.rubick.last_cast_t or -10.0)) > 6.0 then
		state.rubick.last_stealable = nil
		return false
	end
	local steal = NPC.GetAbility(rub, "rubick_spell_steal")
	local steal_lvl = steal and (Ability.GetLevel(steal) or 0) or 0
	local rub_lvl = (NPC.GetCurrentLevel and NPC.GetCurrentLevel(rub)) or 0
	if steal_lvl <= 0 and rub_lvl < 6 then
		return false
	end
	local tr = state.trackers[Entity.GetIndex(rub)]
	local rx, ry = nil, nil
	if not Entity.IsDormant(rub) then
		rx, ry = Entity.GetAbsOriginXYZ(rub)
	elseif tr and tr.last_seen_t and (now - tr.last_seen_t) <= 4.0 then
		rx, ry = tr.last_alive_x, tr.last_alive_y
	end
	local px, py = Entity.GetAbsOriginXYZ(me)
	if px and rx and ((not steal) or (Ability.GetCooldown(steal) or 0.0) <= 2.0) then
		local base = (NPC.HasScepter and NPC.HasScepter(rub)) and 1400 or 1000
		local steal_rng = steal and math.max(base, H.cast_reach(rub, steal, base)) or base
		if H.dist2d_xy(px, py, rx, ry) <= steal_rng + 500.0 then
			state.rubick.alert_until = now + 2.0
		end
	end
	if cfg.rubick_mode == 1 then
		return false
	end
	if (hook_ab and Ability.IsInAbilityPhase(hook_ab))
		or (r_ab and Ability.IsInAbilityPhase(r_ab))
		or (state.pending_cast and state.pending_cast.active)
	then
		return false
	end
	if (not has_rot) or state.rot.manual or state.rot.pending_state ~= nil or state.rot.flick_on_due then
		return false
	end
	if (now - (state.rot.last_toggle_t or -10.0)) < 0.036 then
		return false
	end
	if disabled or invis_blk or hp_pct <= 12.0 then
		return false
	end
	if (not state.rubick.confirmed) and (now - (state.rubick.last_flick_t or -10.0)) < 0.8 then
		return false
	end
	if state.rubick.confirmed and (now - (state.rubick.last_flick_t or -10.0)) < 0.05 then
		return false
	end
	if not rot_on then
		Ability.Toggle(rot_ab, false, false, true, K.ORDER_ID)
		state.rubick.last_flick_t = now
		if last_sp == "pudge_meat_hook" then
			local hcd = hook_ab and (Ability.GetCooldown(hook_ab) or 0.0) or 0.0
			state.rubick.prot_hook_t = now
			state.rubick.prot_hook_cd_end = (hcd > 0.5) and (now + hcd) or nil
		elseif last_sp == "pudge_dismember" then
			local rcd = r_ab and (Ability.GetCooldown(r_ab) or 0.0) or 0.0
			state.rubick.prot_r_t = now
			state.rubick.prot_r_cd_end = (rcd > 0.5) and (now + rcd) or nil
		end
		state.rubick.last_stealable = nil
		state.rubick.confirmed = false
		state.rot.last_toggle_t = now
		state.rot.owned = true
		state.rot.manual = false
		state.rot.pending_state = true
		state.rot.pending_until = now + 0.20
		state.rot.sent_on_at = now
		if not (in_dism and cfg.dism_rot) then
			state.rot.flick_off_due = true
			state.rot.flick_off_at = now + 0.07
		end
		state.last_order_at = now
		H.trace("RUBICK", "ROT_FLICK")
		return true
	end
	if in_dism and cfg.dism_rot then
		return false
	end
	Ability.Toggle(rot_ab, false, false, true, K.ORDER_ID)
	state.rubick.last_flick_t = now
	if last_sp == "pudge_meat_hook" then
		local hcd = hook_ab and (Ability.GetCooldown(hook_ab) or 0.0) or 0.0
		state.rubick.prot_hook_t = now
		state.rubick.prot_hook_cd_end = (hcd > 0.5) and (now + hcd) or nil
	elseif last_sp == "pudge_dismember" then
		local rcd = r_ab and (Ability.GetCooldown(r_ab) or 0.0) or 0.0
		state.rubick.prot_r_t = now
		state.rubick.prot_r_cd_end = (rcd > 0.5) and (now + rcd) or nil
	end
	state.rot.flick_on_due = true
	state.rot.flick_on_at = now + 0.045
	state.rot.flick_restore_on = (state.rot.owned and state.rot.reason == "COMBO")
	state.rot.pending_state = false
	state.rot.pending_until = now + 0.20
	state.rot.last_toggle_t = now
	state.last_order_at = now
	H.trace("RUBICK", "ROT_CYCLE_OFF")
	return true
end

function H.tick_rot_and_heap(me, dism_ab, rot_ab, heap_ab, combo_target, combo_held, now)
	local mhp = Entity.GetMaxHealth(me) or 1
	local hp_pct = (Entity.GetHealth(me) or mhp) * 100.0 / math.max(1, mhp)
	local px, py = Entity.GetAbsOriginXYZ(me)
	if not px then return end
	local invis_blk = cfg.invis_safe and H.is_unit_invisible(me)

	local in_dism = H.dismember_active(me,dism_ab)

	if rot_ab and (Ability.GetLevel(rot_ab) or 0) > 0 then
		local rot_on = (Ability.GetToggleState and Ability.GetToggleState(rot_ab) == true) or false
		if not state.rot.init_checked then
			state.rot.init_checked = true
			if rot_on and not state.rot.owned and not state.rot.sent_on_at then
				state.rot.manual = true
			end
		end
		if state.rot.pending_state ~= nil then
			if rot_on == state.rot.pending_state then
				state.rot.owned = rot_on
				state.rot.pending_state = nil
			elseif now >= (state.rot.pending_until or 0.0) then
				state.rot.pending_state = nil
			end
		end
		if rot_on and not state.rot.owned and not state.rot.manual and state.rot.sent_on_at
			and now >= state.rot.sent_on_at and now - state.rot.sent_on_at <= 0.85 then
			state.rot.owned = true
		end
		if rot_on then
			state.rot.manual_sent_at = nil
		elseif state.rot.pending_state == nil then
			state.rot.owned = false
			if not (state.rot.manual_sent_at and (now - state.rot.manual_sent_at) <= 0.45) then
				state.rot.manual = false
				state.rot.manual_sent_at = nil
			end
		end

		if state.rot.channel_ended then
			state.rot.channel_ended = nil
			if not cfg.dism_rot_off and rot_on and state.rot.owned and hp_pct > math.max(cfg.dism_rot_hp,cfg.rot_off_hp) then
				state.rot.owned,state.rot.manual,state.rot.pending_state = false,true,nil
			end
		end
		local want_on = false
		local reason = nil

		if state.rot.flick_on_due then
			reason = "RUBICK"
		elseif state.rot.flick_off_due then
			if now >= (state.rot.flick_off_at or 0.0) then
				state.rot.flick_off_due = false
				want_on = false
			else
				want_on = true
				reason = "RUBICK"
			end
		end

		if (not reason) and cfg.dism_rot and in_dism then
			if hp_pct > (cfg.dism_rot_hp or 20.0) then
				want_on = true
				reason = "DISM"
			else
				want_on = false
				reason = "DISM_LOW_HP"
			end
		end

		if (not reason) and combo_held and combo_target and cfg.rot_combo and H.combo_ab_enabled("pudge_rot") and H.enemy_candidate(me,combo_target) and now <= (state.combo.lock_until or 0) then
			local tx, ty = Entity.GetAbsOriginXYZ(combo_target)
			if tx then
				local r_w = H.get_rot_radius(me, rot_ab)
				local t_hull = H.get_hull(combo_target)
				local eff_r = r_w + t_hull
				local d = H.dist2d_xy(px, py, tx, ty)
				local tr = state.trackers[Entity.GetIndex(combo_target)]
				local to_x, to_y = H.norm2d(tx - px, ty - py)
				local t_away = (tr and NPC.IsRunning and NPC.IsRunning(combo_target)) and ((tr.svx or tr.vx or 0.0) * to_x + (tr.svy or tr.vy or 0.0) * to_y) or 0.0
			local my_close = (state.walk_vx or 0) * to_x + (state.walk_vy or 0) * to_y
			if not NPC.IsRunning or not NPC.IsRunning(me) then my_close = 0 end
			local closing_spd = my_close - t_away
				local out_lat, _, tick = H.get_latencies()
				local on_lead = (closing_spd > 20.0) and math.min(28.0, closing_spd * (out_lat + tick + 0.04)) or 0.0
				local on_r = eff_r + on_lead
				local has_rot = (NPC.HasModifier and NPC.HasModifier(combo_target, "modifier_pudge_rot") == true) or false
				local keep_r = eff_r + 65.0
				if closing_spd >= 20.0 then keep_r = math.max(keep_r, eff_r + 115.0) end
				if has_rot then keep_r = math.max(keep_r, eff_r + 95.0) end
				if rot_on and state.rot.owned and hp_pct > (cfg.rot_off_hp or 15.0) and d <= keep_r then
					want_on = true
					reason = "COMBO"
				elseif hp_pct > (cfg.rot_on_hp or 25.0) and d <= on_r and not invis_blk then
					want_on = true
					reason = "COMBO"
				end
			end
		end

		if (not state.rot.manual) and (not state.rot.flick_on_due) and state.rot.pending_state == nil and (now - (state.rot.last_toggle_t or -10.0)) >= 0.036 then
			if want_on and not rot_on and (not invis_blk or reason == "DISM") then
				Ability.Toggle(rot_ab, false, false, true, K.ORDER_ID)
				state.rubick.last_stealable = nil
				state.rubick.confirmed = false
				state.rot.pending_state = true
				state.rot.pending_until = now + 0.40
				state.rot.sent_on_at = now
				state.rot.last_toggle_t = now
				state.rot.owned = true
				state.rot.reason = reason
				state.last_order_at = now
				H.trace("ROT", "ON:" .. tostring(reason))
			elseif (not want_on) and rot_on and state.rot.owned then
				local skip_off = (in_dism and not cfg.dism_rot_off and hp_pct > (cfg.dism_rot_hp or 20.0))
				if not skip_off then
					Ability.Toggle(rot_ab, false, false, true, K.ORDER_ID)
					state.rot.pending_state = false
					state.rot.pending_until = now + 0.40
					state.rot.last_toggle_t = now
					state.rot.reason = nil
					state.last_order_at = now
					H.trace("ROT", "OFF")
				end
			end
		end
	end

	if not in_dism then
		if invis_blk then return end
		if not combo_held and hp_pct>70.0 and not (rot_ab and Ability.GetToggleState and Ability.GetToggleState(rot_ab)==true) then return end
	end
	if cfg.flesh_heap_auto and heap_ab and (not in_dism or state.last_order_at ~= now) and H.combo_ab_enabled("pudge_flesh_heap")
		and (now - (state.combo.last_heap_t or -10.0)) >= 0.12
		and (Ability.GetLevel(heap_ab) or 0) > 0
		and (not Ability.CanBeExecuted or Ability.CanBeExecuted(heap_ab) == -1)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_COMMAND_RESTRICTED)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
	then
		local mana = NPC.GetMana(me) or 0.0
		local res = H.get_mana_reserve(me, dism_ab, in_dism)
		local single_q = state.hold_mode=="ENEMY" or state.hold_mode=="ALLY"
		if not in_dism and not state.combo.pulled and (single_q or (combo_held and H.combo_ab_enabled("pudge_meat_hook"))) then
			local q = NPC.GetAbility(me, "pudge_meat_hook")
			if q and (Ability.GetLevel(q) or 0) > 0 and Ability.IsCastable(q, mana) then
				local in_reach = false
				if not single_q and res>0 and combo_target and H.is_valid_npc(combo_target) then
					local tx, ty = Entity.GetAbsOriginXYZ(combo_target)
					in_reach = tx and H.dist2d_xy(px, py, tx, ty) <= H.get_dismember_range(me, dism_ab)
				end
				if not in_reach then res = res + (Ability.GetManaCost(q) or 0) end
			end
		end
		local hcost = Ability.GetManaCost(heap_ab) or 65.0
		if Ability.IsCastable(heap_ab, mana) and mana >= (hcost + res) then
			if in_dism or H.count_heroes_around(me, px, py, 600.0, true)>0 then
				Ability.CastNoTarget(heap_ab, false, false, true, K.ORDER_ID)
				state.rubick.last_stealable = nil
				state.rubick.confirmed = false
				state.combo.last_heap_t = now
				local out,inc,tick=H.get_latencies()
				state.combo.heap_balance,state.combo.heap_commit_until=mana-hcost,now+H.clamp(out+inc+tick,0.07,0.18)
				state.last_order_at = now
				H.trace("COMBO", "FLESH_HEAP")
			end
		end
	end
end

function H.run_combo_mode(me, hook_ab, r_ab, rot_ab, heap_ab, just_pressed, now)
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	local cur_pos = Input.GetWorldCursorPos()
	if not px or not cur_pos then
		if state.rot.owned and not H.pull_disabled(me) and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED) then
			H.emergency_rot_off(me, rot_ab, now, false)
		end
		return
	end
	state.combo.blink_preview = nil

	local busy, busy_reason = H.is_pudge_busy_synergy(me, hook_ab, now)
	local hook_ft = (busy and busy_reason == "HOOK_DRAG" and not NPC.HasModifier(me, "modifier_pudge_meat_hook"))
	if busy and not hook_ft then
		return
	end

	local target = H.pick_combo_target(me, px, py, cur_pos.x, cur_pos.y, now)
	if not target then
		H.tick_rot_and_heap(me,r_ab,rot_ab,heap_ab,nil,true,now)
		if state.last_order_at~=now then H.tick_anti_rubick(me,rot_ab,now,hook_ab,r_ab) end
		return
	end

	local tx, ty, tz = Entity.GetAbsOriginXYZ(target)
	if not tx then return end
	local d = H.dist2d_xy(px, py, tx, ty)
	local r_rng = H.get_dismember_range(me, r_ab)
	local atk_r = (NPC.GetAttackRange and NPC.GetAttackRange(me) or 175.0) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(me) or 0.0)
	local r_ready = r_ab and H.combo_ab_enabled("pudge_dismember") and (Ability.GetLevel(r_ab) or 0) > 0
		and (not Ability.CanBeExecuted or Ability.CanBeExecuted(r_ab) == -1) and Ability.IsCastable(r_ab, NPC.GetMana(me) or 0.0)
	local q_ready = hook_ab and H.combo_ab_enabled("pudge_meat_hook") and (Ability.GetLevel(hook_ab) or 0) > 0
		and (not Ability.CanBeExecuted or Ability.CanBeExecuted(hook_ab) == -1) and Ability.IsCastable(hook_ab, NPC.GetMana(me) or 0.0)
		and (now >= (state.manual_hook_until or 0.0))

	local entry = cfg.entry_mode or 0
	local in_close = (d <= math.max(atk_r, r_rng))

	if r_ready and d <= r_rng then
		local r_ok, r_st = H.try_cast_dismember(me, r_ab, target, now)
		if r_ok or r_st == "BREAK" then
			return
		end
	end

	local blink_allowed = entry ~= 2 and H.permitted("combo_items", "item_blink")
	local r_arcane_ok = cfg.arcane_mana and r_ab and H.combo_ab_enabled("pudge_dismember") and (Ability.GetLevel(r_ab) or 0) > 0 and (Ability.GetCooldown(r_ab) or 0.0) <= 0.0
	local blink_item, blink_rng
	if blink_allowed and d > r_rng and (r_ready or r_arcane_ok) then blink_item, blink_rng = H.find_blink_item(me) end
	local blink_reach
	if blink_item and (r_ready or H.arcane_pays_r(me,blink_item,r_ab)) then
		local def = H.read_defense(target)
		local r_cp = (r_ab and Ability.GetCastPoint(r_ab, true)) or 0.0
		if r_cp <= 0.0 then r_cp = 0.30 end
		local out_l, _, tk = H.get_latencies()
		local will_linken = def.linken or (def.sphere_cd ~= nil and def.sphere_cd <= (r_cp + out_l + 2.0 * tk + 0.05))
		local budget = cfg.edge_blink and 0 or (cfg.blink_margin or 40) + 4
		local limit = blink_rng + r_rng - budget
		if not def.invuln and not def.reflect then
			if not will_linken then blink_reach = limit end
			if d <= limit + K.RANGE_EPS then
				if def.linken and cfg.linken_enable and H.try_break_linkens(me,target,r_ab,now) then return end
				local bx,by,bz = H.find_safe_blink_point(me,target,r_rng,blink_rng)
				if bx and by and (not will_linken or H.has_linken_breaker_in_range(me,H.dist2d_xy(bx,by,tx,ty),r_ab,def.bkb,now))
					and H.item_ready_to_send(me,"combo_items","item_blink",blink_item) then
					state.combo.entry_walk,state.combo.own_step=nil,nil
					state.review = {kind="blink",target=target}
					state.combo.blink_preview = {x=bx,y=by,z=bz}
					state.combo.blink_pending = {item=blink_item,target=target,start_x=px,start_y=py,x=bx,y=by,sent=now,expires=now+0.35}
					state.last_order_at = now
					Ability.CastPosition(blink_item,Vector(bx,by,bz),false,false,true,K.ORDER_ID,false)
					if cfg.debug_trace then H.trace("COMBO",string.format("BLINK_TO_R id=%d d=%.0f gap=%.0f",Entity.GetIndex(target),d,H.dist2d_xy(bx,by,tx,ty))) end
					return
				end
			end
		end
	end
	if cfg.approach and cfg.approach_combo and cfg.walk_mode < 2 and d > r_rng then
		local q_reach = 0
		if q_ready then local _,_,_,range = H.get_hook_params(me,hook_ab) q_reach=range end
		if blink_reach and d > blink_reach and (d > q_reach or (cfg.prefer_blink and d-blink_reach <= 180)) then
			if not q_ready and d-blink_reach>cfg.approach_limit then return end
			if H.approach_target(me,target,blink_reach,now,"BLINK") then return end
		elseif r_ready and (entry == 1 or not q_ready) and d <= r_rng + 120 and not blink_item then
			H.tick_rot_and_heap(me, r_ab, rot_ab, heap_ab, target, true, now)
			if H.approach_target(me,target,r_rng,now,"R") then return end
		end
	end

	H.tick_rot_and_heap(me,r_ab,rot_ab,heap_ab,target,true,now)
	if state.last_order_at~=now then H.tick_anti_rubick(me,rot_ab,now,hook_ab,r_ab) end
	local allow_q = (not hook_ft) and q_ready and not (in_close and r_ready) and (not in_close or cfg.close_q)
	if entry == 1 and r_ready and d <= r_rng + 120.0 then allow_q = false end
	local attempt_q = allow_q and (now - (state.last_cast_time or -10.0)) >= 0.14
	local c=state.combo
	local prioritized=cfg.fast_q and c.opener_target==target and now<(c.opener_until or 0)
	if attempt_q and (entry==2 or prioritized) and H.run_hook_mode(me,hook_ab,"COMBO_Q",just_pressed,now,target) then
		c.opener_target=nil
		return
	end
	local pending_q_cost = 0
	if allow_q and cfg.reserve_r then
		local _, width, _, q_range = H.get_hook_params(me, hook_ab)
		if d <= H.hook_reach(q_range, width, H.get_hull(target)) then pending_q_cost = Ability.GetManaCost(hook_ab) or 0 end
	end
	local defer_phase = cfg.fast_q and cfg.phase_pull and r_ready and attempt_q
		and not (state.last_sol and state.last_sol.target==target and not state.last_sol.should_fire)
	local bag = H.inventory_for_action(me)
	if H.try_combo_items(me, target, r_ab, d, now, false, pending_q_cost, defer_phase, bag)
		or H.tick_team_items(me,now,H.get_mana_reserve(me,r_ab,false)+pending_q_cost,bag) then
		if allow_q then c.opener_target,c.opener_until=target,now+0.60 end
		return
	end
	if attempt_q and entry ~= 2 and not prioritized then
		if H.run_hook_mode(me, hook_ab, "COMBO_Q", just_pressed, now, target) then
			return
		end
	end

	if allow_q and cfg.approach and cfg.approach_combo then
		local sol = state.last_sol
		local _,width,_,range = H.get_hook_params(me,hook_ab)
		if sol and sol.target == target and sol.status == "OUT_OF_RANGE" and sol.ip_x then
			range = range-math.min(240,math.max(0,H.dist2d_xy(px,py,sol.ip_x,sol.ip_y)-d))
		end
		if d > range and (d-range>cfg.approach_limit or H.approach_target(me,target,range,now,"Q",width+H.get_hull(target)-18)) then return end
	end
	local pbb = c.post_hook_bb
	if pbb then
		if (not cfg.after_block) or r_ready or now >= pbb.expires or (not H.enemy_candidate(me, pbb.target)) then
			H.clear_block_path(c, true)
			pbb = nil
		elseif pbb.target == target and d > 650.0 then
			H.clear_block_path(c, true)
			pbb = nil
		end
	end
	local force_bb = (pbb ~= nil and pbb.target == target)
	H.run_walk_and_attack(me, target, d, now, rot_ab, force_bb)
end

function H.pick_enemy_item_target(me, px, py, cur_x, cur_y, now)
	local cur_r = cfg.cursor_radius or 650.0
	local sol = state.last_sol
	local locked = (sol and (not sol.is_ally) and now <= (state.hud.aim_until or 0.0) + 0.15) and sol.target or nil
	local all_h = state.hero_list or Heroes.GetAll()
	if not all_h then return nil end
	local best = nil
	local best_dc = 999999.0
	for i = 1, #all_h do
		local h = all_h[i]
		if H.enemy_candidate(me, h) then
			local hx, hy = Entity.GetAbsOriginXYZ(h)
			if hx then
				local dc = H.dist2d_xy(cur_x, cur_y, hx, hy)
				if dc <= cur_r then
					local sc = dc
					if h == locked then sc = sc * 0.80 end
					if sc < best_dc then
						best_dc = sc
						best = h
					end
				end
			end
		end
	end
	if best_dc > 0 and cfg.extra_bear and Entity and Entity.GetUnitsInRadius then
		local units = Entity.GetUnitsInRadius(me, cur_r + 1600.0, Enum.TeamType.TEAM_ENEMY, false, true)
		if units then
			for i = 1, #units do
				local u = units[i]
				local sc = H.extra_target_distance(me, u, cur_x, cur_y, cur_r, best_dc, locked, 0.80)
				if sc then best_dc, best = sc, u end
			end
		end
	end
	return best
end

function H.try_enemy_hook_items(me, hook_ab, r_ab, now, q_ready, q_attempt, chosen_target)
	if not cfg.enemy_items or state.last_order_at == now then return false end
	if H.is_dodger_mining(me) or H.pull_disabled(me)
		or now < (state.manual_hook_until or 0.0)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED)
		or H.is_channelling_any(me) or NPC.HasModifier(me, "modifier_pudge_dismember")
		or NPC.HasModifier(me, "modifier_pudge_meat_hook")
		or NPC.HasModifier(me, "modifier_pudge_meat_hook_followthrough")
		or now < (state.self_settle_until or 0.0)
		or NPC.HasAnyModifier(me, K.SELF_SLIDE_MODS)
		or (hook_ab and Ability.IsInAbilityPhase(hook_ab))
		or (r_ab and Ability.IsInAbilityPhase(r_ab))
		or (state.pending_cast and state.pending_cast.active)
	then
		return false
	end
	local px, py = Entity.GetAbsOriginXYZ(me)
	if not px then return false end
	local target = chosen_target
	if target then
		if not H.enemy_candidate(me, target) then return false end
	else
		local cur_pos = Input.GetWorldCursorPos()
		if not cur_pos then return false end
		target = H.pick_enemy_item_target(me, px, py, cur_pos.x, cur_pos.y, now)
	end
	if not target then return false end
	local tx, ty = Entity.GetAbsOriginXYZ(target)
	if not tx then return false end
	local d = H.dist2d_xy(px, py, tx, ty)
	local pending_q_cost = 0
	if hook_ab and (Ability.GetLevel(hook_ab) or 0) > 0 and (Ability.GetCooldown(hook_ab) or 0.0) <= 1.2 then
		pending_q_cost = Ability.GetManaCost(hook_ab) or 0
	end
	local r_ready = cfg.after_aim and r_ab and H.combo_ab_enabled("pudge_dismember") and (Ability.GetLevel(r_ab) or 0) > 0
		and (not Ability.CanBeExecuted or Ability.CanBeExecuted(r_ab) == -1) and Ability.IsCastable(r_ab, NPC.GetMana(me) or 0.0)
	local defer_phase = cfg.fast_q and cfg.phase_pull and r_ready and q_attempt
		and not (state.last_sol and state.last_sol.target == target and not state.last_sol.should_fire)
	local bag = H.inventory_for_action(me)
	if H.try_combo_items(me, target, r_ab, d, now, false, pending_q_cost, defer_phase, bag)
		or H.tick_team_items(me, now, H.get_mana_reserve(me, r_ab, false) + pending_q_cost, bag) then
		if q_ready then
			state.combo.opener_target = target
			state.combo.opener_until = now + 0.60
		end
		return true
	end
	return false
end

function H.run_enemy_mode(me, hook_ab, r_ab, rot_ab, heap_ab, mode_just, now)
	local has_q = hook_ab and (Ability.GetLevel(hook_ab) or 0) > 0
	local busy, reason = H.is_pudge_busy_synergy(me, hook_ab, now)
	local hook_ft = (busy and reason == "HOOK_DRAG" and not NPC.HasModifier(me, "modifier_pudge_meat_hook"))
	local can_exec = has_q and ((not Ability.CanBeExecuted) or (Ability.CanBeExecuted(hook_ab) == -1))
	local q_ready = has_q and (not busy) and can_exec and Ability.IsCastable(hook_ab, NPC.GetMana(me))
	local c = state.combo
	local pbb = c.post_hook_bb
	if pbb then
		if (not cfg.after_block) or pbb.mode ~= "ENEMY" or now >= pbb.expires or (not H.r_unavailable(me, r_ab)) or (not H.enemy_candidate(me, pbb.target)) then
			H.clear_block_path(c, true)
			pbb = nil
		end
	end
	if pbb and (not q_ready) and ((not busy) or hook_ft) then
		local px, py = Entity.GetAbsOriginXYZ(me)
		local tx, ty = Entity.GetAbsOriginXYZ(pbb.target)
		local pbb_d = (px and tx) and H.dist2d_xy(px, py, tx, ty) or 9999.0
		if pbb_d <= 650.0 then
			c.lock_until = math.max(c.lock_until or 0.0, now + 0.15)
			H.tick_rot_and_heap(me, r_ab, rot_ab, heap_ab, pbb.target, true, now)
			if state.last_order_at ~= now then
				H.tick_anti_rubick(me, rot_ab, now, hook_ab, r_ab)
			end
			if cfg.enemy_items and state.last_order_at ~= now
				and H.try_enemy_hook_items(me, hook_ab, r_ab, now, false, false, pbb.target) then
				return
			end
			H.run_walk_and_attack(me, pbb.target, pbb_d, now, rot_ab, true)
			return
		end
		H.clear_block_path(c, true)
	end
	H.tick_rot_and_heap(me, r_ab, rot_ab, heap_ab, nil, false, now)
	if state.last_order_at ~= now then
		H.tick_anti_rubick(me, rot_ab, now, hook_ab, r_ab)
	end
	if not q_ready then
		if has_q then
			local key = reason == "HOOK_DRAG" and "bp_qlog_flight"
				or (Ability.GetCooldown(hook_ab) or 0) > 0 and "bp_qlog_cd"
				or (NPC.GetMana(me) or 0) < (Ability.GetManaCost(hook_ab) or 0) and "bp_qlog_mana"
				or "bp_qlog_busy"
			H.q_wait(key, now)
		end
		if cfg.enemy_items then
			H.try_enemy_hook_items(me, hook_ab, r_ab, now, false, false)
		end
		return
	end
	if not cfg.enemy_items then
		H.run_hook_mode(me, hook_ab, "ENEMY", mode_just, now)
		return
	end
	local q_attempt = (now - (state.last_cast_time or -10.0)) >= 0.14
	local entry = cfg.entry_mode or 0
	local px, py = Entity.GetAbsOriginXYZ(me)
	local cur_pos = Input.GetWorldCursorPos()
	local unified_tgt = nil
	if px and cur_pos then
		local _, hook_w, _, max_r = H.get_hook_params(me, hook_ab)
		unified_tgt = H.pick_best_enemy(me, px, py, cur_pos.x, cur_pos.y, cfg.cursor_radius or 650.0, max_r, hook_w, now)
	end
	local prioritized = false
	if cfg.fast_q and c.opener_target and now < (c.opener_until or 0) then
		if unified_tgt then
			prioritized = (unified_tgt == c.opener_target)
		elseif px and cur_pos and H.enemy_candidate(me, c.opener_target) then
			prioritized = H.pick_enemy_item_target(me, px, py, cur_pos.x, cur_pos.y, now) == c.opener_target
		end
	end
	local q_tried = false
	if q_attempt and (entry == 2 or prioritized) then
		q_tried = true
		if H.run_hook_mode(me, hook_ab, "ENEMY", mode_just, now) then
			c.opener_target = nil
			return
		end
	end
	if H.try_enemy_hook_items(me, hook_ab, r_ab, now, true, q_attempt, unified_tgt) then
		return
	end
	if not q_tried then
		H.run_hook_mode(me, hook_ab, "ENEMY", mode_just, now)
	end
end

function H.draw_world_circle(wx, wy, wz, radius, col, thickness)
	local pts = R.ring_pts
	local vis_tbl = R.ring_vis
	local cos_lut = R.ring_cos
	local sin_lut = R.ring_sin
	local count = #pts
	local all_ok = true
	for i = 1, count do
		R.tmp_vec.x = wx + radius * cos_lut[i]
		R.tmp_vec.y = wy + radius * sin_lut[i]
		R.tmp_vec.z = wz
		local s, vis = Render.WorldToScreen(R.tmp_vec)
		if vis and s then
			pts[i].x = s.x
			pts[i].y = s.y
			vis_tbl[i] = true
		else
			vis_tbl[i] = false
			all_ok = false
		end
	end
	if all_ok then
		Render.PolyLine(pts, col, thickness or 1.5)
	else
		local th = thickness or 1.5
		for i = 1, count do
			local ni = (i == count) and 1 or (i + 1)
			if vis_tbl[i] and vis_tbl[ni] then
				Render.Line(pts[i], pts[ni], col, th)
			end
		end
	end
end

local TIMER_TAG_KEYS = {
	TP = "bp_tm_tp",
	SOLAR = "bp_tm_solar",
	AEGIS = "bp_tm_aegis",
	REINCARN = "bp_tm_reincarn",
	EUL = "bp_tm_eul",
	WIND_WAKER = "bp_tm_wind",
	TORNADO = "bp_tm_tornado",
	CYCLONE = "bp_tm_cyclone",
	ASTRAL = "bp_tm_astral",
	DISRUPTION = "bp_tm_disrupt",
	PHASE_SHIFT = "bp_tm_phase",
	NIGHTMARE = "bp_tm_nightmare",
	SONG = "bp_tm_song",
	CC = "bp_tm_cc",
}

function H.get_cached_timer_text(tag, rem)
	local lang = localization.GetLanguage()
	local tenth = math.floor(math.max(0.0, rem) * 10.0 + 0.5)
	local key = tostring(lang) .. ":" .. tostring(tag) .. ":" .. tostring(tenth)
	local s = state.hud.timer_txt[key]
	if not s then
		if not state.hud.timer_txt.__n then state.hud.timer_txt.__n = 0 end
		if state.hud.timer_txt.__n > 128 then
			state.hud.timer_txt = { __n = 0 }
		end
		local lkey = TIMER_TAG_KEYS[tag]
		local loc_tag = lkey and L(lkey) or L("bp_tm_cc")
		s = string.format(L("bp_sec_fmt"), loc_tag, tenth * 0.1)
		state.hud.timer_txt[key] = s
		state.hud.timer_txt.__n = state.hud.timer_txt.__n + 1
	end
	return s
end

function H.queue_timer(tag, x, y, z, due, now, window)
	if not x or not y or not due or due <= now or due - now > window then return end
	local h = state.hud
	local n, list = h.timer_count, h.timers
	if n >= 8 and list[n].due <= due then return end
	local i = math.min(n + 1, 8)
	local row = list[i] or {}
	while i > 1 and list[i-1].due > due do
		list[i] = list[i-1]
		i = i - 1
	end
	list[i] = row
	row.x, row.y, row.z, row.due, row.tag = x, y, (z or 128) + 90, due, tag
	h.timer_count = math.min(8, n + 1)
end

function H.prepare_world_hud(me, hook, now)
	local h = state.hud
	h.timer_count, h.q_range = 0, nil
	if not cfg.draw_enable or (Menu.VisualsIsEnabled and not Menu.VisualsIsEnabled()) then return end
	if cfg.draw_range and hook and (Ability.GetLevel(hook) or 0) > 0 then
		local _, _, _, range = H.get_hook_params(me, hook)
		h.q_range = range
	end
	if not cfg.draw_timed then return end
	for _, rec in pairs(state.tp_particles) do
		local tx, ty, tz = H.resolve_tp_pos(rec, now)
		H.queue_timer(rec.label or "TP", tx, ty, tz, rec.arrival_time, now, 7)
	end
	for _, rec in pairs(state.reincarn) do
		H.queue_timer(rec.label or "AEGIS", rec.x, rec.y, rec.z, rec.arrival_time, now, 5.5)
	end
	for _, tr in pairs(state.trackers) do
		if tr.stasis and tr.hero and H.is_valid_npc(tr.hero) and Entity.IsAlive(tr.hero) and not Entity.IsDormant(tr.hero) then
			H.queue_timer(tr.stasis.label or "CC", tr.last_alive_x, tr.last_alive_y, tr.last_alive_z, tr.stasis.die_time, now, 4.5)
		end
	end
end

function H.draw_event_timers(scr, now)
	local h = state.hud
	local shown = 0
	local size = math.floor(11 * R.scale + 0.5)
	for i = 1, h.timer_count do
		if shown == 5 then break end
		local row = h.timers[i]
		local left = row.due - now
		if left > 0 then
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = row.x, row.y, row.z
			local at, ok = Render.WorldToScreen(R.tmp_vec)
			if at and ok then
				local label = H.get_cached_timer_text(row.tag, left)
				local dim = H.text_size(R.font_b, size, label)
				local w, height = math.ceil(dim.x + 16 * R.scale), math.ceil(dim.y + 9 * R.scale)
				local x, y = math.floor(at.x - w * 0.5), math.floor(at.y - height)
				local j = 1
				while j <= shown and y >= 2 do
					local box = h.slots[j]
					if x < box.x + box.w + 3 and x + w + 3 > box.x and y < box.y + box.h + 3 and y + height + 3 > box.y then
						y, j = box.y - height - 3, 1
					else
						j = j + 1
					end
				end
				if x >= 2 and y >= 2 and x + w < scr.x - 2 and y + height < scr.y - 2 then
					shown = shown + 1
					local slot = h.slots[shown] or {}
					slot.x, slot.y, slot.w, slot.h = x, y, w, height
					h.slots[shown] = slot
					local line = math.max(1, math.floor((w - 10) * math.min(1, left)))
					Render.FilledRect(Vec2(x,y), Vec2(x+w,y+height), R.surface, 5, Enum.DrawFlags.RoundCornersAll)
					Render.FilledRect(Vec2(x+5,y+height-2), Vec2(x+5+line,y+height), left <= 0.65 and R.ok or R.aim, 1)
					Render.Text(R.font_b, size, label, Vec2(x+math.floor((w-dim.x)*0.5), y+math.floor((height-dim.y-2)*0.5)), R.surface_ink)
				end
			end
		end
	end
end

function H.mouse_xy()
	local x, y = Input.GetCursorPos()
	if type(x) == "number" then return x, y end
	if x then return x.x, x.y end
end

function H.inside(r, x, y)
	return r and x and y and x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h
end

function H.ctrl()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL) or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL)
end

function H.center_label(label, cx, cy, size, ink, max_width)
	local width = H.text_size(R.font_b, size, label)
	if max_width and width.x > max_width then
		size = math.max(8, math.floor(size * max_width / width.x))
		width = H.text_size(R.font_b, size, label)
	end
	Render.Text(R.font_b, size, label, Vec2(math.floor(cx - width.x/2 + 0.5), math.floor(cy - width.y/2 + 0.5)), ink)
end

function H.owned_hud(me)
	if not me or not H.live_unit(me) or NPC.GetUnitName(me) ~= K.HERO_NAME then return false end
	local player = Players.GetLocal()
	if not player or not Player.GetSelectedUnits then return false end
	local units = Player.GetSelectedUnits(player)
	if type(units) ~= "table" or #units ~= 1 or units[1] ~= me then return false end
	local lib = LIB_HEROES_DATA
	if not lib then return false end
	local info = lib.my_hero
	local ref = info and info.hud_unit
	if ref ~= nil then
		if type(ref) == "number" then
			if ref ~= Entity.GetIndex(me) then return false end
		elseif ref ~= me and (type(ref) ~= "table" or ref.ref ~= me) then
			return false
		end
	end
	local helpers = lib.helpers
	if R.cached_lib ~= lib then R.cached_lib, R.hud_helpers, R.hud_retry = lib, nil, nil end
	if not helpers or type(helpers.is_local_hero_hud) ~= "function" then
		local now = GameRules.GetGameTime()
		if type(lib.get_helpers) == "function" and (not R.hud_retry or now >= R.hud_retry) then
			R.hud_helpers = lib.get_helpers()
			R.hud_retry = now + 0.25
		end
		helpers = R.hud_helpers
	end
	if helpers and type(helpers.is_local_hero_hud) == "function" then
		return helpers.is_local_hero_hud(false) == true
	end
	return ref ~= nil
end

function H.overlay_enabled()
	return cfg.enable and cfg.draw_enable and state.is_hero_active and not state.upd.card_open
		and not Menu.Opened() and not Input.IsInputCaptured() and not (Input.IsPopupOpen and Input.IsPopupOpen())
		and (not Menu.VisualsIsEnabled or Menu.VisualsIsEnabled())
end

function H.slot_bounds(slot, scr, refresh)
	local neutral = slot > 5 or slot < 0
	local manager = HudOverlayManager
	if type(manager) ~= "table" and type(manager) ~= "userdata" then manager = nil end
	local a, b, panel
	if manager and manager.GetInventorySlotPanel and slot >= 0 and slot ~= 16 then
		panel = manager:GetInventorySlotPanel(slot)
	end
	if panel and type(panel) ~= "table" and type(panel) ~= "userdata" then return end
	if panel and ((panel.IsValid and not panel:IsValid()) or (panel.IsVisible and not panel:IsVisible())) then return end
	if manager and manager.GetInventorySlotBounds and (not neutral or panel) then
		a, b = manager:GetInventorySlotBounds(slot, refresh)
	end
	if not panel and (type(a) ~= "table" and type(a) ~= "userdata") and Panorama and Panorama.GetPanelByName then
		if neutral then
			panel = Panorama.GetPanelByName("inventory_neutral_slot", false) or Panorama.GetPanelByName("NeutralItemSlot", false)
		end
		if not panel and slot >= 0 and slot ~= 16 then
			local hud = Panorama.GetPanelByPath and Panorama.GetPanelByPath({"DotaHud","Hud","HUDElements","lower_hud"})
			if hud and hud:IsValid() and not hud:IsVisible() then return end
			local name = "inventory_slot_" .. slot
			panel = (hud and hud:IsValid() and hud:FindChildTraverse(name)) or Panorama.GetPanelByName(name,false)
		end
	end
	if panel and type(panel) ~= "table" and type(panel) ~= "userdata" then return end
	if panel and ((panel.IsValid and not panel:IsValid()) or (panel.IsVisible and not panel:IsVisible())) then return end
	local x, y, w, h
	if a and (type(a) == "userdata" or type(a) == "table") then
		x, y = a.x, a.y
		if b and (type(b) == "userdata" or type(b) == "table") and x and y then
			w, h = b.x, b.y
			if w and h and w > x and h > y then w, h = w - x, h - y end
		elseif type(a) == "table" then
			w, h = a.w or a.width, a.h or a.height
		end
	end
	if not (x and y and w and h) and panel and panel.GetBounds then
		local rect = panel:GetBounds(true)
		if rect then x, y, w, h = rect.x, rect.y, rect.w, rect.h end
	end
	if not (x and y and w and h) or w < 24 or h < 22 or w > scr.x * 0.12 or h > scr.y * 0.14
		or x < 0 or y < scr.y * 0.50 or x + w > scr.x + 1 or y + h > scr.y + 1 then return end
	return {x=x, y=y, w=w, h=h}
end

function H.badge_rect(bounds, scr)
	local fs = math.max(9, math.floor(scr.y / 102))
	local on = H.text_size(R.font_b, fs, L("bp_badge_on"))
	local off = H.text_size(R.font_b, fs, L("bp_badge_off"))
	local bw = math.max(30, math.floor(math.max(on.x, off.x) + 10))
	local bh = math.max(16, math.floor(math.max(on.y, off.y) + 5))
	if bw+2>bounds.w or bh+2>bounds.h then return nil end
	local x,y=math.floor(bounds.x+bounds.w-bw-1),math.floor(bounds.y+1)
	local function origin(dim)
		return Vec2(x+math.floor((bw-dim.x)/2),y+math.floor((bh-dim.y)/2))
	end
	return {x=x, y=y, w=bw, h=bh, fs=fs, a=Vec2(x,y), b=Vec2(x+bw,y+bh), on=origin(on), off=origin(off)}
end

function H.slot_item(me, slot)
	if slot == -1 then
		for _, row in ipairs(K.MS_DEFAULTS.neutral_items) do
			local it = NPC.GetItem(me, row[1], true)
			if it and H.is_valid_ability(it) and Ability.GetName(it) == row[1] then return it, row[1] end
		end
		return
	end
	local it = NPC.GetItemByIndex(me, slot)
	if not it or not H.is_valid_ability(it) then return end
	local name = Ability.GetName(it)
	local id = K.item_keys[name]
	if not id then return end
	local neutral = K.item_roles[id][1] == "neutral_items"
	if neutral ~= (slot > 5) or (neutral and NPC.GetItem(me, name, true) ~= it) then return end
	return it, id
end

function H.refresh_badges(me, scr, now)
	local inv = state.hud.inventory
	if not inv or inv.w ~= scr.x or inv.h ~= scr.y or inv.scale ~= R.scale or now < inv.seen then
		inv = { w=scr.x, h=scr.y, scale=R.scale, on=L("bp_badge_on"), off=L("bp_badge_off"), sample=-1e9, measure=-1e9, neutral=-1e9, buttons={}, bounds={} }
		state.hud.inventory = inv
	end
	inv.seen = now
	if now < inv.sample then return inv.buttons end
	inv.sample = now + 0.08
	local measure = now >= inv.measure
	if measure then inv.measure, inv.bounds = now + 0.8, {} end
	if now >= inv.neutral then
		inv.neutral, inv.extra = now + 0.48, nil
		local equipped, id = H.slot_item(me, -1)
		inv.equipped, inv.equipped_id = equipped, id
		if equipped then
			inv.extra = -1
			for i = 9, 19 do
				if i ~= 16 and NPC.GetItemByIndex(me, i) == equipped then inv.extra = i break end
			end
		end
	end
	local list = inv.buttons
	for i = 0, 6 do
		local slot = i < 6 and i or inv.extra
		local it, id
		if slot == -1 then
			if NPC.GetItem(me, inv.equipped_id, true) == inv.equipped then it, id = inv.equipped, inv.equipped_id end
		elseif slot then it, id = H.slot_item(me, slot) end
		local old = list[i]
		if it then
			local r = inv.bounds[slot]
			if r == nil then
				r = H.slot_bounds(slot, scr, true) or false
				inv.bounds[slot] = r
				if not r and cfg.debug_trace and not inv.missing then
					inv.missing = true
					H.trace("HUD", "MISSING_SLOT " .. tostring(slot) .. " " .. id)
				end
			end
			if r then
				if not old or old.it ~= it or old.bounds ~= r or old.id ~= id then
					old = {id=id, it=it, slot=slot, bounds=r, rect=H.badge_rect(r,scr), owner=me}
				end
				if old.rect then old.mask, old.available = H.item_badge_state(id) else old=nil end
			else
				old = nil
			end
		else
			old = nil
		end
		list[i] = old
	end
	return list
end

function H.draw_badges(me, scr, now)
	if not cfg.badges or not LIB_HEROES_DATA or not H.overlay_enabled() or not H.owned_hud(me) then
		state.hud.inventory = nil
		if state.hud.press then state.hud.press.cancelled = true end
		return
	end
	local list = H.refresh_badges(me, scr, now)
	local inv = state.hud.inventory
	local mx,my = H.mouse_xy()
	local tip
	for i = 0, 6 do
		local row = list[i]
		if row then
			local r = row.rect
			local hover, on = H.inside(r, mx, my), row.mask ~= 0
			local a,b = r.a,r.b
			local flags = Enum.DrawFlags.RoundCornersAll
			Render.FilledRect(a,b,R.badge_bg,3,flags)
			if on then Render.FilledRect(a,b,R.badge_fill,3,flags) end
			Render.Rect(a,b,hover and R.style_col or (on and R.badge_edge or R.outline),3,flags,1)
			Render.Text(R.font_b,r.fs,on and inv.on or inv.off,on and r.on or r.off,on and R.style_col or R.badge_off)
			if hover and not on then
				local saved = H.saved_badge_mask(row.id)
				if row.available == 0 or (saved ~= 0 and (saved & row.available) == 0) then tip = row end
			end
		end
	end
	if not tip then return end
	local saved = H.saved_badge_mask(tip.id)
	local roles = K.item_roles[tip.id]
	local role = roles[1]
	for i, candidate in ipairs(roles) do
		if (saved & (1 << i)) ~= 0 then role = candidate break end
	end
	local key = tip.id == "item_blink" and "bp_blink_combo" or (role == "neutral_items" and "bp_neutrals_enable" or (role == "linken_items" and "bp_linken_enable" or "bp_items_enable"))
	if tip.id == "item_blink" and cfg.entry_mode == 2 then key = "bp_entry_mode"
	elseif (tip.id == "item_blink" or role == "linken_items") and not H.combo_ab_enabled("pudge_dismember") then key = "bp_combo_abilities" end
	local text = L("bp_badge_config") .. "  /  " .. L(key)
	local fs = math.floor(12 * R.scale)
	local tw = H.text_size(R.font_b, fs, text).x + 18
	local tx, ty = H.clamp(math.floor(mx - tw/2), 3, scr.x-tw-3), math.max(3, tip.rect.y-fs-18)
	Render.FilledRect(Vec2(tx,ty), Vec2(tx+tw,ty+fs+10), R.surface, 6)
	H.center_label(text, tx+tw/2, ty+(fs+10)/2, fs, R.surface_ink)
end

function script.OnUnitInventoryUpdated(unit)
	if state.is_hero_active and unit == Heroes.GetLocal() then
		state.hud.inventory = nil
		local p = state.hud.press
		if p and not p.cancelled then
			local it, id = H.slot_item(unit, p.slot)
			if it ~= p.it or id ~= p.id then p.cancelled = true end
		end
		state.combo.neutral_scan_at, state.combo.neutral_id = 0, nil
	end
end

function H.badge_modifiers()
	return (not cfg.badge_ctrl or H.ctrl())
		and not Input.IsKeyDown(Enum.ButtonCode.KEY_LALT) and not Input.IsKeyDown(Enum.ButtonCode.KEY_RALT)
		and not Input.IsKeyDown(Enum.ButtonCode.KEY_LSHIFT) and not Input.IsKeyDown(Enum.ButtonCode.KEY_RSHIFT)
end

function H.badge_dragged(p, x, y)
	return not H.inside(p.rect, x, y) or H.dist2d_sq_xy(x, y, p.down_x, p.down_y) > p.drag_sq
end

function H.same_badge_bounds(a, b)
	return a and b and math.abs(a.x - b.x) <= 1 and math.abs(a.y - b.y) <= 1
		and math.abs(a.w - b.w) <= 1 and math.abs(a.h - b.h) <= 1
end

function H.badge_poll(check_bounds)
	local h = state.hud
	if not h.button_down then return end
	if not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		if h.phys_seen then h.button_down, h.phys_seen = nil, nil end
		return
	end
	h.phys_seen = true
	local p = h.press
	if not p or p.cancelled then return end
	local x, y = H.mouse_xy()
	local scr = Render.ScreenSize()
	if not cfg.badges or not H.overlay_enabled() or not H.badge_modifiers()
		or not scr or p.w ~= scr.x or p.h ~= scr.y or H.badge_dragged(p, x, y) then
		p.cancelled = true
		return
	end
	local me = Heroes.GetLocal()
	if me ~= p.owner or not H.owned_hud(me) then p.cancelled = true return end
	local item, id = H.slot_item(me, p.slot)
	if item ~= p.it or id ~= p.id or (check_bounds and not H.same_badge_bounds(H.slot_bounds(p.slot, scr, true), p.bounds)) then
		p.cancelled = true
	end
end

function H.hud_input(data)
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	local h = state.hud
	local up = data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP
	local down = data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN
	if not up and not down then return true end
	if down then
		if not state.is_hero_active then return true end
		local held = Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)
		if h.button_down and h.phys_seen and held then return h.press == nil end
		h.button_down, h.phys_seen = true, held
		h.press = nil
		if not cfg.badges or not H.overlay_enabled() then h.inventory = nil return true end
		if not H.badge_modifiers() then return true end
		local me = Heroes.GetLocal()
		if not H.owned_hud(me) then h.inventory = nil return true end
		local x, y = H.mouse_xy()
		local scr = Render.ScreenSize()
		local inv = h.inventory
		if not inv or not scr or inv.w ~= scr.x or inv.h ~= scr.y then return true end
		for i = 0, 6 do
			local row = inv.buttons[i]
			if row and row.owner == me and H.inside(row.rect, x, y) then
				local it, id = H.slot_item(me, row.slot)
				if not it or it ~= row.it or id ~= row.id then h.inventory = nil return true end
				local bounds = H.slot_bounds(row.slot, scr, true)
				local old = row.bounds
				if not H.same_badge_bounds(bounds, old)
					or not H.inside(H.badge_rect(bounds, scr), x, y) then
					h.inventory = nil
					return true
				end
				local drag = math.max(4, math.floor(5 * (R.scale or 1) + 0.5))
				h.press = {owner = me, slot = row.slot, it = it, id = id, bounds = bounds, rect = row.rect,
					down_x = x, down_y = y, drag_sq = drag * drag, w = scr.x, h = scr.y}
				return false
			end
		end
		return true
	end
	h.button_down, h.phys_seen = nil, nil
	local p = h.press
	if not p then return true end
	h.press = nil
	if not cfg.badges then return true end
	if p.cancelled then return false end
	if H.overlay_enabled() and H.badge_modifiers() then
		local me = Heroes.GetLocal()
		local scr = Render.ScreenSize()
		local inv = h.inventory
		if me and me == p.owner and H.owned_hud(me) and scr and scr.x == p.w and scr.y == p.h then
			local it, id = H.slot_item(me, p.slot)
			local bounds = H.slot_bounds(p.slot, scr, true)
			local old = p.bounds
			local x, y = H.mouse_xy()
			if it and it == p.it and id == p.id and H.same_badge_bounds(bounds, old) and not H.badge_dragged(p, x, y)
				and H.inside(H.badge_rect(bounds, scr), x, y) then
				H.flip_item(p.id)
				if inv then inv.sample = -1e9 end
			else
				h.inventory = nil
			end
		else
			h.inventory = nil
		end
	end
	return false
end

function H.hud_icon(path, key, x, y, d)
	local img = H.img(path)
	local a, b = Vec2(x,y), Vec2(x+d,y+d)
	if img and Render.Image then
		Render.Image(img, a, Vec2(d,d), R.white, 4)
	else
		Render.FilledRect(a, b, R.surface, 4)
		H.center_label(key, x+d/2, y+d/2, math.floor(d*0.52), R.surface_ink)
	end
	return a,b
end

function H.draw_alert(me, px, py, pz, now)
	local c = state.combo
	local key, icon
	if now < (state.rubick.alert_until or -1e9) then
		key, icon = "bp_hud_rubick", K.RUBICK_ICON
	elseif state.hold_mode and c.intercept and (not c.intercept.released) and now < c.intercept.expires then
		key, icon = "bp_hud_intercept", K.HOOK_ICON
	elseif state.hold_mode == "ALLY" and state.last_sol and state.last_sol.save_risk then
		key, icon = "bp_hud_save_warn", K.HOOK_ICON
	end
	if not key then return end
	R.tmp_vec.x,R.tmp_vec.y,R.tmp_vec.z = px,py,pz
	local v, visible = Render.WorldToScreen(R.tmp_vec)
	if not visible or not v then return end
	local text, fs = L(key), math.floor(11 * R.scale + 0.5)
	local dim = H.text_size(R.font_b,fs,text)
	local size = math.ceil(dim.y + 4)
	local x,y = math.floor(v.x-(dim.x+size+14)/2),math.floor(v.y+28*R.scale)
	Render.FilledRect(Vec2(x,y),Vec2(x+dim.x+size+14,y+size+4),R.surface,4)
	H.hud_icon(icon,"!",x+2,y+2,size)
	Render.Text(R.font_b,fs,text,Vec2(x+size+7,y+4),R.surface_ink)
end

function H.aim_point(now)
	local c, held = state.combo, state.hold_mode
	if held ~= "COMBO" and held ~= "ENEMY" and held ~= "ALLY" then return end
	local v, phase, color
	local shot, pl, cast = c.intent, c.pulled, state.active_cast
	if held == "ALLY" and (c.r_target or pl or (shot and not shot.rescue)) then return end
	if c.r_target and (c.r_active or now < (c.r_ack_until or 0)) then
		v, phase, color = c.r_target, "bite", R.ok
	elseif pl and (now <= (pl.landed or (pl.hit_t + 1.8)) or (pl.wait_deadline and now <= pl.wait_deadline)) then
		v, phase, color = pl.target, "pull", R.ok
	elseif c.intercept and now < c.intercept.expires then
		return
	elseif shot and now <= shot.watch_until and (shot.launched or (not state.pending_cast.active and not cast.in_phase)) then
		v, phase, color = shot.target, "flight", R.style_col
	elseif cast.in_phase and cast.is_ours then
		return cast.aim_x, cast.aim_y, cast.aim_z, "aim", R.style_col, cast.target
	elseif state.pending_cast.active and shot then
		local pc = state.pending_cast
		return pc.aim_x, pc.aim_y, pc.aim_z, "aim", R.style_col, pc.target
	elseif held == "ENEMY" and cfg.after_block and c.post_hook_bb and c.post_hook_bb.mode == held
		and now < c.post_hook_bb.expires and c.bb_active and c.bb_target == c.post_hook_bb.target then
		v, phase, color = c.bb_target, "lock", R.style_col
	elseif state.last_sol and now < (state.hud.aim_until or 0) then
		local sol = state.last_sol
		local col = sol.status == "READY" and R.style_col or (sol.status == "BLOCKED" and R.danger or R.warn)
		return sol.aim_x, sol.aim_y, sol.aim_z, "aim", col, sol.target
	elseif held == "COMBO" and (c.blink_pending or now <= (c.lock_until or 0)) then
		v, phase, color = c.blink_pending and c.blink_pending.target or c.target, "lock", R.style_col
	end
	if not H.live_unit(v) then return end
	local x,y,z = Entity.GetAbsOriginXYZ(v)
	return x,y,z,phase,color,v
end

function H.draw_focus(px, py, pz, now)
	local h = state.hud
	local x, y, z, phase, tint, unit = H.aim_point(now)
	if not x or not y or (unit and (not H.is_valid_npc(unit) or not Entity.IsAlive(unit))) then h.focus, h.motion = nil, nil return end
	h.focus = unit
	if not cfg.draw_line then return end
	R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = x, y, (z or pz)+12
	local dest, visible = Render.WorldToScreen(R.tmp_vec)
	if not dest or not visible then return end
	local motion = h.motion
	if not motion or motion.unit ~= unit or now < motion.start then
		motion = {unit=unit, start=now}
		h.motion = motion
	end
	local s = R.scale
	local wave = math.sin((now-motion.start)*5.5)
	local r = math.max(10, (16 + 5 * math.exp(-17*(now-motion.start)) + wave)*s)
	R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = px, py, pz+12
	local src, ok = Render.WorldToScreen(R.tmp_vec)
	if src and ok then
		local dx, dy, len = H.norm2d(dest.x-src.x,dest.y-src.y)
		local span = len - r - 18*s
		if span > 8*s then
			local a = Vec2(src.x+dx*14*s,src.y+dy*14*s)
			local b = Vec2(dest.x-dx*(r+4*s),dest.y-dy*(r+4*s))
			Render.Line(a,b,R.shade,4*s)
			Render.Line(a,b,tint,2*s)
			if span > 22*s then
				local n = math.min(4,math.ceil(span/(110*s)))
				local t = ((now-motion.start) * 1.9) % 1
				for i=0,n-1 do
					local u = 8*s + (span-12*s)*(i+t)/n
					local ax, ay = a.x+dx*u, a.y+dy*u
					local tip = Vec2(ax,ay)
					local left = Vec2(ax-(dx*7+dy*4)*s,ay-(dy*7-dx*4)*s)
					local right = Vec2(ax-(dx*7-dy*4)*s,ay-(dy*7+dx*4)*s)
					Render.Line(left,tip,R.arrow_shadow,4*s)
					Render.Line(right,tip,R.arrow_shadow,4*s)
					Render.Line(left,tip,R.surface_ink,1.8*s)
					Render.Line(right,tip,R.surface_ink,1.8*s)
				end
			end
		end
	end
	for i=0,3 do
		local angle = i*90+13+wave*7
		Render.Circle(dest,r,R.shade,5*s,angle,0.18,true,24)
		Render.Circle(dest,r,tint,2.5*s,angle,0.18,true,24)
	end
	local badge = math.floor(17*s+0.5)
	local ix, iy = math.floor(dest.x-badge/2), math.floor(dest.y-r-badge-2)
	local bite = phase == "bite" or phase == "pull"
	H.hud_icon(bite and K.DISM_ICON or K.HOOK_ICON, bite and "R" or "Q", ix, iy, badge)
	Render.Rect(Vec2(ix,iy),Vec2(ix+badge,iy+badge),tint,4)
	return
end


function H.draw_world_visuals(me)
	local h = state.hud
	local now = GameRules.GetGameTime()
	local world = state.hold_mode or (cfg.draw_range and h.q_range)
		or (cfg.draw_timed and (h.timer_count or 0)>0) or now < (state.rubick.alert_until or -1e9)
	if not world then
		h.focus,h.motion=nil,nil
		if not cfg.badges or not LIB_HEROES_DATA then
			h.inventory = nil
			if h.press then h.press.cancelled = true end
			return
		end
	end
	H.ensure_render()
	H.primary_color()
	R.white = R.white or Color(255,255,255,255)
	R.shade = R.shade or Color(8,10,15,184)
	local scr = Render.ScreenSize()
	if not world then H.draw_badges(me,scr,now) return end
	local px, py, pz = Entity.GetAbsOriginXYZ(me)
	if not px then return end
	if cfg.draw_range and state.hud.q_range then
		H.draw_world_circle(px, py, pz or 128, state.hud.q_range, R.faint, 1.25)
	end
	if cfg.draw_timed then H.draw_event_timers(scr, now) end

	if cfg.draw_combo_hud then
		local bp = state.combo.blink_preview
		if bp and state.hold_mode == "COMBO" then
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = px, py, pz or 128.0
			local s1, v1 = Render.WorldToScreen(R.tmp_vec)
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = bp.x, bp.y, bp.z or pz or 128.0
			local s2, v2 = Render.WorldToScreen(R.tmp_vec)
		local bc = R.aim
			if v1 and v2 and s1 and s2 then
				Render.Line(s1, s2, bc, 2.0)
			end
			if v2 and s2 then
				local d = math.floor(18 * R.scale)
				H.hud_icon("panorama/images/items/blink_png.vtex_c","B",math.floor(s2.x-d/2),math.floor(s2.y-d/2),d)
			end
		end
		local ps = state.combo.pull_step_pos
		if ps and state.combo.pulled then
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = px, py, pz or 128.0
			local s1, v1 = Render.WorldToScreen(R.tmp_vec)
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = ps.x, ps.y, ps.z or pz or 128.0
			local s2, v2 = Render.WorldToScreen(R.tmp_vec)
			if v1 and v2 and s1 and s2 then
				Render.Line(s1, s2, R.aim, 2.5)
				local dx, dy, len = H.norm2d(s2.x - s1.x, s2.y - s1.y)
				if len > 6 then
					Render.Line(s2, Vec2(s2.x - dx*7 - dy*4, s2.y - dy*7 + dx*4), R.ok, 2)
					Render.Line(s2, Vec2(s2.x - dx*7 + dy*4, s2.y - dy*7 - dx*4), R.ok, 2)
				end
			end
		end
		local c = state.combo
		local bbg = c.bb_goal
		local post = c.post_hook_bb
		if c.bb_active and bbg and not c.r_active and not c.r_ack_until and not c.pulled
			and not c.blink_pending and not state.pending_cast.active and not state.active_cast.in_phase
			and ((state.hold_mode == "COMBO" and c.bb_target == c.target)
				or (state.hold_mode == "ENEMY" and post and post.mode == "ENEMY" and cfg.after_block
					and post.target == c.bb_target and now < post.expires))
			and H.live_unit(c.bb_target) then
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = px, py, pz or 128.0
			local s1, v1 = Render.WorldToScreen(R.tmp_vec)
			R.tmp_vec.x, R.tmp_vec.y, R.tmp_vec.z = bbg.x, bbg.y, bbg.z or pz or 128.0
			local s2, v2 = Render.WorldToScreen(R.tmp_vec)
			local bc = (state.combo.bb_phase == "FLANK") and R.warn or ((state.combo.bb_phase == "OVERTAKE") and R.aim or R.ok)
			if v1 and v2 and s1 and s2 then
				Render.Line(s1, s2, bc, 1.5)
			end
			if v2 and s2 then
				Render.FilledCircle(s2, 4.0 * R.scale, bc)
			end
		end
	end

	H.draw_focus(px, py, pz or 128, now)
	H.draw_alert(me, px, py, pz or 128, now)
	H.draw_badges(me, scr, now)
end

function H.classify_particle(raw)
	local cached = state.p_classify_cache[raw]
	if cached ~= nil then
		return cached
	end
	local s = string.lower(raw)
	local res = false
	if string.find(s, "teleport_end", 1, true) then
		res = { kind = "TP_END" }
	elseif string.find(s, "solar_guardian_landing", 1, true) then
		res = { kind = "SOLAR" }
	elseif string.find(s, "aegis_timer", 1, true) then
		res = { kind = "AEGIS" }
	elseif string.find(s, "reincarnat", 1, true) then
		res = { kind = "REINCARN" }
	elseif string.find(s, "x_marks", 1, true) or string.find(s, "kunkka_spell_x_spot", 1, true) then
		res = { kind = "DASH", d_kind = "X_MARK", snap = true }
	elseif string.find(s, "glimpse_targetend", 1, true) then
		res = { kind = "DASH", d_kind = "GLIMPSE", snap = true }
	elseif string.find(s, "sleight_of_fist_caster", 1, true) then
		res = { kind = "DASH", d_kind = "SOF", snap = false }
	elseif string.find(s, "timber_chain", 1, true) then
		res = { kind = "DASH", d_kind = "modifier_shredder_timber_chain", snap = false }
	elseif string.find(s, "rattletrap_hookshot", 1, true) then
		res = { kind = "DASH", d_kind = "modifier_rattletrap_hookshot", snap = false }
	elseif string.find(s, "grappling_claw", 1, true) then
		res = { kind = "DASH", d_kind = "modifier_kez_grappling_claw_movement", snap = false }
	end
	if state.p_classify_count < 2048 then
		state.p_classify_cache[raw] = res
		state.p_classify_count = state.p_classify_count + 1
	end
	return res
end

function H.resolve_particle_hero(data)
	local e = data.entity
	if H.is_valid_npc(e) and NPC.IsHero(e) and not NPC.IsIllusion(e) then
		return e
	end
	local m = data.entityForModifiers
	if H.is_valid_npc(m) and NPC.IsHero(m) and not NPC.IsIllusion(m) then
		return m
	end
	if type(data.entity_id) == "number" and data.entity_id >= 0 and Entity and Entity.Get then
		local ge = Entity.Get(data.entity_id)
		if H.is_valid_npc(ge) and NPC.IsHero(ge) and not NPC.IsIllusion(ge) then
			return ge
		end
	end
	if type(data.entity_for_modifiers_id) == "number" and data.entity_for_modifiers_id >= 0 and Entity and Entity.Get then
		local gm = Entity.Get(data.entity_for_modifiers_id)
		if H.is_valid_npc(gm) and NPC.IsHero(gm) and not NPC.IsIllusion(gm) then
			return gm
		end
	end
	return nil
end

function H.resolve_tp_base_dur(unit)
	if not unit or not H.is_valid_npc(unit) then
		return 3.00, false
	end
	if NPC.GetItem(unit, "item_travel_boots_2", true) then
		return 2.00, true
	end
	if NPC.GetItem(unit, "item_travel_boots", true) then
		return 3.00, true
	end
	if NPC.GetUnitName(unit) == "npc_dota_hero_tinker" then
		local keen = NPC.GetAbility(unit, "tinker_keen_teleport")
		if keen then
			local ct = Ability.GetLevelSpecialValueFor(keen, "channel_time_tooltip")
			if type(ct) == "number" and ct >= 1.5 and ct <= 4.0 then
				return ct, true
			end
		end
		return 3.00, true
	end
	return 3.00, false
end

function H.cleanup_stale(now)
	if (now - (state.last_cleanup_t or -10.0)) < 1.5 then
		return
	end
	state.last_cleanup_t = now
	for idx, plist in pairs(state.dying_proj) do
		for i = #plist, 1, -1 do
			if (plist[i].expires or plist[i].t or 0.0) < now then
				if plist[i].handle then state.dying_handles[plist[i].handle] = nil end
				table.remove(plist, i)
			end
		end
		if #plist == 0 then
			state.dying_proj[idx] = nil
		end
	end
	for idx, d in pairs(state.dash_particles) do
		if (now - (d.created_t or 0.0)) > 5.0 then
			state.dash_particles[idx] = nil
		end
	end
	for idx, rec in pairs(state.tp_particles) do
		if now > (rec.expires or 0.0) then
			state.tp_particles[idx] = nil
		end
	end
	for idx, rec in pairs(state.reincarn) do
		if (now - (rec.arrival_time or 0.0)) > 0.5 then
			state.reincarn[idx] = nil
			if rec.p_track_idx then
				state.reincarn_by_pidx[rec.p_track_idx] = nil
			end
		end
	end
end

function H.upd_script_path()
	local sdir = H.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local info = debug.getinfo(1, "S")
		local src = info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and not H.upd_is_browser_dup_name(base) and H.upd_read_file(cand) ~= nil then
				return cand
			end
		end
	end
	local files = H.upd_scan_files(true)
	if #files == 1 and not H.upd_is_browser_dup_name(files[1].name) then
		return files[1].path
	end
	if sdir then
		return sdir .. "/" .. K.UPD_FILE
	end
	return nil
end

function H.upd_refresh_ui()
	if not ui.upd_status then
		return
	end
	local u = state.upd
	local st = u.st
	local cur = K.VERSION
	local lat = u.latest or cur
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	local text = cur
	if (u.dup_warn or 0) > 0 then
		text = string.format(L("bp_upd_st_dup"), cur, u.dup_warn)
	elseif #K.UPD_MIRRORS == 0 then
		text = string.format(L("bp_upd_st_local"), cur)
	elseif u.checked_latest then
		text = string.format(L("bp_upd_st_idle"), cur)
	elseif mode == 2 then
		text = string.format(L("bp_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(L("bp_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(L("bp_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(L("bp_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(L("bp_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(L("bp_upd_st_err"), cur)
	elseif st == "nowrite" then
		text = string.format(L("bp_upd_st_nowrite"), lat)
	elseif st == "manual" then
		text = string.format(L("bp_upd_st_manual"), lat)
	end
	u.last_lang = localization.GetLanguage()
	u.last_mode = mode
	ui.upd_status:ForceLocalization(text)
	if ui.upd_reload then
		ui.upd_reload:Visible(u.pending_reload == true or u.dup_reload_at ~= nil)
	end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		url = url .. "?t=" .. tostring(math.floor(os.time()))
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then return end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local url = urls[idx]
	if not url then
		on_done(false, "no_url")
		return
	end
	local settled = false
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-" .. K.DB_KEY } }, function(res)
		if settled then return end
		settled = true
		if is_stale_fn and is_stale_fn() then return end
		local body = res and res.response or nil
		local ok = res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0
		if ok and validate_fn then
			ok = validate_fn(body) == true
		end
		if ok then
			on_done(true, body)
			return
		end
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			local err = res and (res.error_message or tostring(res.code or "err")) or "err"
			on_done(false, err)
		end
	end, K.DB_KEY .. "_upd_" .. tostring(idx))
	if sent == false and not settled then
		settled = true
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			on_done(false, "send_fail")
		end
	end
end

function H.upd_fetch_ver(sources, idx, timeout_sec, cv_t, best_vt, last_err, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then
		return
	end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local src = sources[idx]
	if not src or type(src.url) ~= "string" then
		if best_vt then
			on_done(true, best_vt)
		else
			on_done(false, last_err or "no_url")
		end
		return
	end
	local url = src.url
	if src.bust and os and type(os.time) == "function" then
		url = url .. "?t=" .. tostring(math.floor(os.time()))
	end
	local next_is_fresh = sources[idx + 1] ~= nil and sources[idx + 1].fresh == true
	local function advance(next_best, next_err)
		if src.fresh and (not next_is_fresh) and next_best and cv_t and H.upd_ver_cmp(next_best, cv_t) > 0 then
			on_done(true, next_best)
			return
		end
		if idx < #sources then
			H.upd_fetch_ver(sources, idx + 1, timeout_sec, cv_t, next_best, next_err, on_done, is_stale_fn)
		elseif next_best then
			on_done(true, next_best)
		else
			on_done(false, next_err or "ver")
		end
	end
	local settled = false
	local sent = HTTP.Request("GET", url, {
		timeout = timeout_sec or 4,
		headers = {
			["User-Agent"] = "Umbrella-" .. K.DB_KEY,
			["Cache-Control"] = "no-cache",
		},
	}, function(res)
		if settled then
			return
		end
		settled = true
		if is_stale_fn and is_stale_fn() then
			return
		end
		local body = res and res.response or nil
		local vt = nil
		if res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0 then
			vt = H.upd_extract_ver(body, src.kind)
		end
		local next_best = best_vt
		local next_err = last_err
		if vt then
			if not next_best or H.upd_ver_cmp(vt, next_best) > 0 then
				next_best = vt
			end
		else
			next_err = res and (res.error_message or tostring(res.code or "ver")) or "ver"
		end
		advance(next_best, next_err)
	end, K.DB_KEY .. "_updv_" .. tostring(idx))
	if sent == false and not settled then
		settled = true
		advance(best_vt, last_err or "send_fail")
	end
end

function H.upd_parse_changelog(body, target_ver)
	if type(body) ~= "string" or #body == 0 then return nil end
	local ru_list, en_list = {}, {}
	local tgt_v = H.upd_parse_ver(target_ver)
	local in_target = false
	local matched_any = false
	local saw_hdr = false
	local cur_lang = nil
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			local hv = H.upd_parse_ver(hdr)
			if hv then
				saw_hdr = true
			end
			if tgt_v and hv and H.upd_ver_cmp(hv, tgt_v) == 0 then
				in_target = true
				matched_any = true
				cur_lang = nil
			elseif not tgt_v and not matched_any then
				in_target = true
				matched_any = true
				cur_lang = nil
			elseif in_target then
				break
			end
		elseif in_target or ((not matched_any) and (not saw_hdr) and (not tgt_v)) then
			local low = line:lower()
			if low == "ru:" then
				cur_lang = "ru"
			elseif low == "en:" then
				cur_lang = "en"
			elseif cur_lang and (line:sub(1, 1) == "-" or line:sub(1, 1) == "*") then
				local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
				if item ~= "" then
					local dst = (cur_lang == "ru") and ru_list or en_list
					if #dst < 6 then dst[#dst + 1] = item end
				end
			end
		end
	end
	if #ru_list == 0 and #en_list == 0 then return nil end
	if #ru_list == 0 then ru_list = en_list end
	if #en_list == 0 then en_list = ru_list end
	return { ru = ru_list, en = en_list }
end

function H.upd_fetch_changelog(target_ver, on_done, is_stale_fn)
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt")
	end
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt")
	end
	H.upd_fetch(urls, 1, 6, function(body)
		return type(body) == "string" and #body > 0 and not body:find("^%s*<") and H.upd_parse_changelog(body, target_ver) ~= nil
	end, function(ok, body)
		if ok then on_done(H.upd_parse_changelog(body, target_ver)) else on_done(nil) end
	end, is_stale_fn)
end

function H.upd_open_card(mode)
	local u = state.upd
	u.card_open = true
	u.card_mode = mode or "whatsnew"
	u.card_opened_at = os.clock()
	u.mouse_down = false
	u.press_btn_id = nil
	u.scroll = 0
	u.max_scroll = 0
	u.sb_rect = nil
	u.sb_drag = nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
	local lines = {}
	local cur = ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and Render.TextSize(font, fsz, cand).x > max_w then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = cand
		end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	if #lines == 0 then lines[1] = "" end
	return lines
end

function H.upd_notes_for_card()
	local u = state.upd
	local lang = localization.GetLanguage()
	local is_ru = (lang == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then return list end
		end
		return { L("bp_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then return local_list end
	return K.CHANGELOG.en or { L("bp_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u = state.upd
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
	end
	local is_ru = (localization.GetLanguage() == "ru")
	local hist = K.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for i = 1, #hist do
			local e = hist[i]
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then
				out[#out + 1] = { ver = e.ver, items = list }
			end
		end
		if #out > 0 then return out end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
	local lang = localization.GetLanguage()
	local c = u.layout_cache
	if c and c.mode == u.card_mode and c.latest == u.latest and c.notes == u.remote_notes and c.lang == lang and c.text_w == text_w and c.font_n == R.font_n and c.font_b == R.font_b then
		return c
	end
	local sections = H.upd_sections_for_card()
	local multi_ver = (#sections > 1)
	local wrapped_secs = {}
	local y = 0
	for s_i = 1, #sections do
		local sec = sections[s_i]
		local s_items = sec.items or {}
		local sy0 = y
		local v_lbl = tostring(sec.ver or "")
		local vpw = 0
		if multi_ver then
			vpw = Render.TextSize(R.font_b, 11, v_lbl).x + 12
			y = y + 24
		end
		local w_bullets = {}
		for b_i = 1, #s_items do
			local lines = H.upd_wrap_lines(R.font_n, 13, s_items[b_i], text_w)
			local bh = #lines * 17
			local by0 = y
			w_bullets[#w_bullets + 1] = { lines = lines, bh = bh, y0 = by0, y1 = by0 + bh }
			y = y + bh + 6
		end
		if multi_ver and s_i < #sections then y = y + 8 end
		wrapped_secs[#wrapped_secs + 1] = { ver = v_lbl, vpw = vpw, y0 = sy0, y1 = y, bullets = w_bullets }
	end
	c = {
		mode = u.card_mode, latest = u.latest, notes = u.remote_notes, lang = lang,
		text_w = text_w, font_n = R.font_n, font_b = R.font_b,
		multi_ver = multi_ver, content_h = y, sections = wrapped_secs,
	}
	u.layout_cache = c
	return c
end

function H.upd_dl_mark(active)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if not has_db then return end
	local k = "__better_dl_" .. K.DB_KEY
	if active then
		local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(os.clock())
		db[k] = tostring(now_ep)
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) ~= "string" or idx_s == "" then
			db["__better_uc_ids"] = K.DB_KEY
		elseif not (("," .. idx_s .. ","):find("," .. K.DB_KEY .. ",", 1, true)) then
			db["__better_uc_ids"] = idx_s .. "," .. K.DB_KEY
		end
	elseif db[k] ~= nil then
		db[k] = nil
	end
end

function H.upd_any_other_downloading()
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if not has_db then return false end
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(os.clock())
	local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "pudge_pro" }
	local idx_s = db["__better_uc_ids"]
	if type(idx_s) == "string" and idx_s ~= "" then
		for tok in idx_s:gmatch("[^,]+") do
			if tok ~= "" then ids[#ids + 1] = tok end
		end
	end
	local seen = {}
	for i = 1, #ids do
		local id = ids[i]
		if id ~= K.DB_KEY and not seen[id] then
			seen[id] = true
			local raw = db["__better_dl_" .. id]
			local ts = tonumber(raw)
			if ts and math.abs(now_ep - ts) <= 15 then
				return true
			elseif ts and math.abs(now_ep - ts) > 30 then
				db["__better_dl_" .. id] = nil
			end
		end
	end
	return false
end

function H.upd_install(target_ver, manual)
	local u = state.upd
	if u.st == "downloading" and (os.clock() - (u.busy_since or 0)) <= 125 then return end
	local cv_t = H.upd_parse_ver(K.VERSION)
	local tv_t = H.upd_parse_ver(target_ver)
	if not cv_t or not tv_t or H.upd_ver_cmp(tv_t, cv_t) <= 0 then return end
	if not H.upd_has_compiler() then
		u.st = "manual"
		u.err = "no_compiler"
		u.latest = target_ver
		u.pending_reload = false
		u.reload_at = nil
		u.auto_deferred_ver = nil
		H.upd_dl_mark(false)
		H.upd_refresh_ui()
		if (manual or u.notified ~= target_ver) and Render and type(Render.CenteredNotification) == "function" then
			u.notified = target_ver
			Render.CenteredNotification(string.format(L("bp_upd_toast_manual"), target_ver), 6.0)
		end
		return
	end
	local start_path = H.upd_script_path()
	local start_bytes, start_err = nil, nil
	if start_path then
		start_bytes, start_err = H.upd_read_file(start_path)
		if start_bytes == nil and start_err ~= nil and not H.upd_is_not_found_err(start_err) then
			u.st = "nowrite"
			u.err = "unreadable"
			u.latest = target_ver
			H.upd_dl_mark(false)
			H.upd_refresh_ui()
			return
		end
		if start_bytes ~= nil then
			local l_ok, l_info = H.upd_validate_body(start_bytes, nil, false)
			if l_ok and l_info and H.upd_ver_cmp(l_info.ver_t, tv_t) > 0 then
				u.st = "nowrite"
				u.err = "newer_local"
				u.latest = target_ver
				H.upd_dl_mark(false)
				H.upd_refresh_ui()
				return
			end
		end
	end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "downloading"
	u.busy_since = os.clock()
	u.latest = target_ver
	u._dl_hb_at = u.busy_since
	H.upd_dl_mark(true)
	H.upd_refresh_ui()
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE)
	end
	H.upd_fetch(urls, 1, 15, function(body)
		return H.upd_validate_script(body, target_ver)
	end, function(ok, body)
		if u.req_id ~= my_id then return end
		H.upd_dl_mark(false)
		if not ok then
			u.st = "err"
			u.err = tostring(body or "dl")
			H.upd_refresh_ui()
			return
		end
		if not H.upd_has_compiler() then
			u.st = "manual"
			u.err = "no_compiler"
			u.pending_reload = false
			u.reload_at = nil
			u.auto_deferred_ver = nil
			H.upd_refresh_ui()
			return
		end
		if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
		if not manual then
			local cur_mode_chk = ui.upd_mode and ui.upd_mode:Get() or 0
			if cur_mode_chk == 2 then
				u.st = u.pending_reload and "ready" or "idle"
				u.auto_deferred_ver = nil
				H.upd_refresh_ui()
				return
			elseif cur_mode_chk ~= 1 then
				u.st = "avail"
				u.auto_deferred_ver = nil
				H.upd_refresh_ui()
				return
			end
			local in_game_chk = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			if in_game_chk then
				u.auto_deferred_ver = target_ver
				u.st = "avail"
				H.upd_refresh_ui()
				return
			end
		end
		local path = start_path or H.upd_script_path()
		local cur_bytes, cur_err = nil, nil
		if path then
			cur_bytes, cur_err = H.upd_read_file(path)
			if start_bytes ~= nil then
				if cur_bytes == nil or cur_bytes ~= start_bytes then
					u.st = "nowrite"
					u.err = "changed"
					H.upd_refresh_ui()
					return
				end
			elseif cur_bytes ~= nil then
				u.st = "nowrite"
				u.err = "changed"
				H.upd_refresh_ui()
				return
			elseif cur_err ~= nil and not H.upd_is_not_found_err(cur_err) then
				u.st = "nowrite"
				u.err = "unreadable"
				H.upd_refresh_ui()
				return
			end
		end
		local wrote = path ~= nil and H.upd_write_file(path, body, start_bytes) and H.upd_read_file(path) == body
		if not wrote and (path == nil or (start_bytes == nil and H.upd_is_not_found_err(start_err))) then
			local fname = (path and path:match("([^/]+)$")) or K.UPD_FILE
			local rel_path = "scripts/" .. fname
			if not path or not H.upd_same_path(path, rel_path) then
				local rb, re = H.upd_read_file(rel_path)
				if rb == nil and (re == nil or H.upd_is_not_found_err(re)) then
					if H.upd_write_file(rel_path, body, nil) and H.upd_read_file(rel_path) == body then
						path = rel_path
						wrote = true
					end
				end
			end
		end
		if not wrote then
			u.st = "nowrite"
			u.err = "write"
			H.upd_refresh_ui()
			return
		end
		local all_files = H.upd_scan_files(true)
		for i = 1, #all_files do
			local f = all_files[i]
			if (not H.upd_same_path(f.path, path)) and (not f.is_canon) then
				local fb = H.upd_read_file(f.path)
				if fb and (fb == body or (start_bytes ~= nil and fb == start_bytes)) then
					if H.upd_path_safe(f.path) and os and type(os.remove) == "function" then
						os.remove(f.path)
					end
				end
			end
		end
		H.upd_kv_set("upd_post_ver", target_ver)
		u.st = "ready"
		u.installed_ver = target_ver
		u.pending_reload = true
		u.auto_deferred_ver = nil
		local in_game_now = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
		local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
		local auto_reload = (not manual) and (cur_mode == 1)
		u.reload_at = auto_reload and (os.clock() + 1.5) or nil
		if u.card_open then u.card_mode = "ready" end
		H.upd_refresh_ui()
		if Render and type(Render.CenteredNotification) == "function" then
			local toast_key = (auto_reload and not in_game_now) and "bp_upd_toast_ready" or "bp_upd_toast_ready_manual"
			Render.CenteredNotification(string.format(L(toast_key), target_ver), 5.0)
		end
	end, function() return u.req_id ~= my_id end)
end

function H.upd_check(manual)
	local u = state.upd
	local clk = os.clock()
	if u.st == "downloading" and (clk - (u.busy_since or 0)) <= 125 then return end
	if u.st == "checking" and (clk - (u.busy_since or 0)) <= 30 then return end
	local has_ver_src = type(K.UPD_VER_SOURCES) == "table" and #K.UPD_VER_SOURCES > 0
	local has_mirrors = type(K.UPD_MIRRORS) == "table" and #K.UPD_MIRRORS > 0
	if not has_ver_src and not has_mirrors then
		if manual and Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("bp_upd_toast_local"), K.VERSION), 4.0)
		end
		return
	end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then return end
	local cv_t = H.upd_parse_ver(K.VERSION)
	if not cv_t then
		u.st = "err"
		u.err = "ver"
		H.upd_refresh_ui()
		return
	end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "checking"
	u.busy_since = clk
	H.upd_refresh_ui()
	local sources = {}
	if has_ver_src then
		for i = 1, #K.UPD_VER_SOURCES do
			sources[#sources + 1] = K.UPD_VER_SOURCES[i]
		end
	else
		for i = 1, #K.UPD_MIRRORS do
			local m = K.UPD_MIRRORS[i]
			sources[#sources + 1] = { name = m.name, url = m.base .. "main/version.txt", kind = "text", bust = m.bust == true, fresh = m.bust == true }
		end
	end
	H.upd_fetch_ver(sources, 1, 4, cv_t, nil, nil, function(ok, rv_t)
		if u.req_id ~= my_id then return end
		if not ok or type(rv_t) ~= "table" then
			u.st = "err"
			u.err = tostring(rv_t or "ver")
			H.upd_refresh_ui()
			return
		end
		local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
		if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
			u.checked_latest = true
			u.st = u.pending_reload and "ready" or "idle"
			H.upd_refresh_ui()
			if manual and not u.pending_reload and Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("bp_upd_toast_latest"), K.VERSION), 4.0)
			end
			return
		end
		local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
		if not manual and cur_mode == 2 then
			u.auto_deferred_ver = nil
			u.st = u.pending_reload and "ready" or "idle"
			H.upd_refresh_ui()
			return
		end
		local inst_vt = u.installed_ver and H.upd_parse_ver(u.installed_ver) or nil
		if u.pending_reload and inst_vt and H.upd_ver_cmp(rv_t, inst_vt) <= 0 then
			u.st = "ready"
			H.upd_refresh_ui()
			return
		end
		u.latest = rv
		local has_comp = H.upd_has_compiler()
		if not has_comp then
			u.auto_deferred_ver = nil
			u.st = "manual"
			H.upd_refresh_ui()
			if not manual and cur_mode == 1 then
				if u.notified ~= rv then
					u.notified = rv
					if Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("bp_upd_toast_manual"), rv), 6.0)
					end
				end
				return
			end
			H.upd_fetch_changelog(rv, function(notes)
				if u.req_id ~= my_id then return end
				u.remote_notes = notes
				local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
				local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
				if manual or ((not in_game) and rv ~= skip_ver and u.auto_shown ~= rv) then
					u.auto_shown = rv
					H.upd_open_card("avail")
				elseif u.notified ~= rv then
					u.notified = rv
					if Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("bp_upd_toast_manual"), rv), 6.0)
					end
				end
			end, function()
				return u.req_id ~= my_id
			end)
			return
		end
		if not manual and cur_mode == 1 then
			local in_game_now = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			if in_game_now then
				u.auto_deferred_ver = rv
				u.st = "avail"
				H.upd_refresh_ui()
				if u.notified ~= rv then
					u.notified = rv
					if Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("bp_upd_toast_avail"), rv), 6.0)
					end
				end
				return
			end
			H.upd_install(rv, false)
			return
		end
		u.st = "avail"
		H.upd_refresh_ui()
		H.upd_fetch_changelog(rv, function(notes)
			if u.req_id ~= my_id then return end
			u.remote_notes = notes
			local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
			local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			if manual or ((not in_game) and rv ~= skip_ver and u.auto_shown ~= rv) then
				u.auto_shown = rv
				H.upd_open_card("avail")
			elseif u.notified ~= rv then
				u.notified = rv
				if Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("bp_upd_toast_avail"), rv), 6.0)
				end
			end
		end, function()
			return u.req_id ~= my_id
		end)
	end, function()
		return u.req_id ~= my_id
	end)
end

function H.upd_dedup_on_load()
	local inst_key = "__" .. K.DB_KEY .. "_inst"
	local scan_key = "__" .. K.DB_KEY .. "_scan"
	local inst = _G and _G[inst_key] or nil
	if type(inst) == "table" then inst.loaded = true end
	if _G then _G[scan_key] = nil end
	local u = state.upd
	local removed, locked, need_reload, kept_diff = H.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if kept_diff and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(L("bp_upd_toast_dup_diff"), K.VERSION), 7.0)
	end
	if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(L("bp_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 then
		if need_reload then
			H.upd_kv_set("dup_cleaned", tostring(removed))
			local now_ts = (os and type(os.time) == "function") and os.time() or 0
			local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
			if now_ts == 0 or (now_ts - last_ts) >= 60 then
				u.dup_reload_at = os.clock() + 1.0
				u.pending_reload = true
			elseif Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("bp_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("bp_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not u.dup_reload_at then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("bp_upd_toast_dedup"), prev_cleaned, K.UPD_FILE), 7.0)
		end
	end
end

function H.upd_tick()
	local u = state.upd
	local clk = os.clock()
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local lang = localization.GetLanguage()
	local cur_mode_ui = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= cur_mode_ui then
		H.upd_refresh_ui()
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		local pv = tostring(H.upd_kv_get("upd_post_ver", "") or "")
		if pv == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done")
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		if H.upd_any_other_downloading() then
			u.dup_reload_at = clk + 1.0
			return
		end
		u.dup_reload_at = nil
		local now_ts = (os and type(os.time) == "function") and os.time() or 0
		if now_ts > 0 then H.upd_kv_set("dup_reload_at", now_ts) end
		H.upd_dl_mark(false)
		H.upd_stack_clear()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
		return
	end
	if u.st == "downloading" and (clk - (u._dl_hb_at or 0)) >= 1.5 then
		u._dl_hb_at = clk
		H.upd_dl_mark(true)
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		if cur_mode_ui ~= 1 then
			u.reload_at = nil
		elseif not in_game then
			if H.upd_any_other_downloading() then
				u.reload_at = clk + 1.0
				return
			end
			u.reload_at = nil
			H.upd_dl_mark(false)
			H.upd_stack_clear()
			if Engine and type(Engine.ReloadScriptSystem) == "function" then
				Engine.ReloadScriptSystem()
			end
			return
		end
	end
	if u.st == "checking" and (clk - (u.busy_since or 0)) > 30 then
		u.req_id = (u.req_id or 0) + 1
		u.st = "err"
		u.err = "timeout"
		H.upd_refresh_ui()
	elseif u.st == "downloading" and (clk - (u.busy_since or 0)) > 125 then
		u.req_id = (u.req_id or 0) + 1
		u.st = "err"
		u.err = "timeout"
		H.upd_dl_mark(false)
		H.upd_refresh_ui()
	end
	if cur_mode_ui == 2 then
		u.auto_deferred_ver = nil
		return
	end
	if #K.UPD_MIRRORS == 0 then return end
	if u.auto_deferred_ver then
		if cur_mode_ui ~= 1 then
			u.auto_deferred_ver = nil
		elseif not H.upd_has_compiler() then
			u.auto_deferred_ver = nil
			u.st = "manual"
			H.upd_refresh_ui()
		elseif (not in_game) and (not u.pending_reload) and u.st ~= "downloading" then
			local dv = u.auto_deferred_ver
			u.auto_deferred_ver = nil
			H.upd_install(dv, false)
			return
		end
	end
	if u.first then
		if clk - u.start_clock >= 2.0 then
			u.first = false
			u.next_tick = clk + K.UPD_CHECK_SEC
			H.upd_check(false)
		end
	elseif clk >= u.next_tick then
		u.next_tick = clk + K.UPD_CHECK_SEC
		H.upd_check(false)
	end
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	local u = state.upd
	u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if accent_fill == "primary" then
		local boost = hov and 18 or 0
		bg = Color(math.min(255, ac.r + boost), math.min(255, ac.g + boost), math.min(255, ac.b + boost), math.floor((hov and 245 or 220) * e))
		bdr = Color(math.min(255, ac.r + 25), math.min(255, ac.g + 25), math.min(255, ac.b + 25), math.floor(235 * e))
		txt = H.fade(R.button_ink, (255) / 255 * e)
	elseif accent_fill == "soft" then
		bg = H.fade(R.ink, ((hov and 26 or 14)) / 255 * e)
		bdr = H.fade(R.ink, ((hov and 48 or 24)) / 255 * e)
		txt = H.fade(R.ink, (245) / 255 * e)
	else
		bg = H.fade(R.ink, ((hov and 16 or 6)) / 255 * e)
		bdr = H.fade(R.ink, ((hov and 30 or 12)) / 255 * e)
		txt = H.fade(R.subtitle, ((hov and 245 or 200)) / 255 * e)
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	local tsz = H.text_size(R.font_b, 12, label)
	Render.Text(R.font_b, 12, label, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), txt)
end

function H.upd_stack_clear()
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" and reg[K.DB_KEY] ~= nil then
		reg[K.DB_KEY] = nil
	end
	local u = state.upd
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and (not u or u._stack_db_at ~= 0) then
		if db["__better_uc_" .. K.DB_KEY] ~= nil then
			db["__better_uc_" .. K.DB_KEY] = nil
		end
	end
	if u then
		u._stack_db_at = 0
		u._stack_db_h = 0
		u._stack_op_ep = 0
	end
end

function H.upd_stack_collect(clk)
	local out = {}
	local seen = {}
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db then
		local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "pudge_pro", K.DB_KEY }
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) == "string" and idx_s ~= "" then
			for tok in idx_s:gmatch("[^,]+") do
				if tok ~= "" then ids[#ids + 1] = tok end
			end
		end
		for i = 1, #ids do
			local id = ids[i]
			if not seen[id] then
				local raw = db["__better_uc_" .. id]
				if type(raw) == "string" and raw ~= "" then
					local hs, os_s, ts_s = raw:match("^(%d+)|([%d%.]+)|(%d+)$")
					local h_v, op_v, ts_v = tonumber(hs), tonumber(os_s), tonumber(ts_s)
					if h_v and op_v and ts_v and math.abs(now_ep - ts_v) <= 3 then
						seen[id] = true
						out[#out + 1] = { id = id, h = h_v, opened_at = op_v }
					elseif ts_v and math.abs(now_ep - ts_v) > 8 then
						db["__better_uc_" .. id] = nil
					end
				end
			end
		end
	end
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" then
		for k, v in pairs(reg) do
			if type(v) == "table" and (clk - (v.ts or 0)) <= 0.45 then
				if not seen[v.id] then
					seen[v.id] = true
					out[#out + 1] = { id = v.id, h = v.h or 260, opened_at = v.opened_at or 0 }
				end
			else
				reg[k] = nil
			end
		end
	end
	table.sort(out, function(a, b)
		if a.opened_at ~= b.opened_at then
			return (a.opened_at or 0) < (b.opened_at or 0)
		end
		return tostring(a.id) < tostring(b.id)
	end)
	return out
end

function H.upd_stack_pos(w, h, scr, clk)
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local op_ep = state.upd and state.upd._stack_op_ep
	if not op_ep or op_ep <= 0 then
		op_ep = now_ep
		if state.upd then state.upd._stack_op_ep = op_ep end
	end
	if _G then
		if type(_G.__better_upd_cards) ~= "table" then
			_G.__better_upd_cards = {}
		end
		_G.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = w, h = h, opened_at = op_ep, ts = clk }
	end
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and state.upd then
		local h_i = math.floor(h)
		if (clk - (state.upd._stack_db_at or 0)) >= 0.45 or state.upd._stack_db_h ~= h_i then
			if (state.upd._stack_db_at or 0) == 0 then
				local idx_s = db["__better_uc_ids"]
				local cur_i = (type(idx_s) == "string") and idx_s or ""
				if not ("," .. cur_i .. ","):find("," .. K.DB_KEY .. ",", 1, true) then
					db["__better_uc_ids"] = (cur_i == "") and K.DB_KEY or (cur_i .. "," .. K.DB_KEY)
				end
			end
			state.upd._stack_db_at = clk
			state.upd._stack_db_h = h_i
			db["__better_uc_" .. K.DB_KEY] = string.format("%d|%.2f|%d", h_i, op_ep, now_ep)
		end
	end
	local list = H.upd_stack_collect(clk)
	if #list == 0 then
		return math.max(12, math.floor(scr.x - w - 20)), 64
	end
	local col = 0
	local y_cur = 64
	for i = 1, #list do
		local it = list[i]
		if it.id == K.DB_KEY then
			if y_cur > 64 and (y_cur + h) > (scr.y - 24) then
				col = col + 1
				y_cur = 64
			end
			break
		end
		local ih = it.h or 260
		if y_cur > 64 and (y_cur + ih) > (scr.y - 24) then
			col = col + 1
			y_cur = 64
		end
		y_cur = y_cur + ih + 12
	end
	return math.max(12, math.floor(scr.x - w - 20 - col * (w + 14))), y_cur
end

function H.upd_is_top_card(clk)
	local list = H.upd_stack_collect(clk)
	if #list == 0 then return true end
	return list[#list].id == K.DB_KEY
end

function H.upd_draw_card()
	local u = state.upd
	if not u.card_open then
		if u.card_rect ~= nil then
			H.upd_stack_clear()
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
			u.press_btn_id = nil
		end
		return
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if in_game and u.card_mode == "done" then
		u.card_open = false
		H.upd_stack_clear()
		u.card_rect = nil
		u.btns = {}
		u.sb_rect = nil
		u.sb_drag = nil
		u.press_btn_id = nil
		return
	end
	H.ensure_render()
	local scr = Render.ScreenSize()
	local ac = H.primary_color()
	local clk = os.clock()
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local inv_t = 1 - t
	local e = 1 - inv_t * inv_t * inv_t

	local w = 368
	local pad = 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local wrapped_secs = layout.sections
	local multi_ver = layout.multi_ver
	local content_h = layout.content_h
	local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
	local view_h = math.min(content_h, max_view_h)
	u.max_scroll = math.max(0, content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)

	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local is_manual = (u.st == "manual") and is_avail
	local extra_h = (is_dl or is_ready or is_manual) and 28 or 0
	local header_h = 46
	local footer_h = 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px, py_s = H.upd_stack_pos(w, h, scr, clk)
	local py = math.floor(py_s + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(110 * e)), 12, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), H.fade(R.bg, e), 10, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), H.fade(R.outline, e), 10, Enum.DrawFlags.RoundCornersAll, 1)

	local ih = H.img(K.HERO_ICON)
	local ix = px + pad
	local iy = py + pad + 2
	if ih then
		Render.Image(ih, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end

	local tx = ix + 34
	Render.Text(R.font_b, 14, L("bp_upd_card_title"), Vec2(tx, py + pad - 1), H.fade(R.ink, (255) / 255 * e))
	local sub_key = "bp_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then
		sub_key = "bp_upd_card_sub_done"
	elseif is_avail then
		sub_key = "bp_upd_card_sub_avail"
	end
	Render.Text(R.font_n, 12, L(sub_key), Vec2(tx, py + pad + 17), H.fade(R.subtitle, (230) / 255 * e))

	local pill_text = K.VERSION
	local pill_col = H.fade(H.contrast_text(R.bg, ac), e)
	local pill_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	if is_avail or is_dl then
		pill_text = K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)
	elseif is_ready or u.card_mode == "done" then
		pill_text = tostring(u.latest or K.VERSION)

	end
	local psz = H.text_size(R.font_b, 11, pill_text)
	local pw = psz.x + 14
	local ph = 20
	local cx = px + w - pad - 20
	local cy = py + pad + 1
	local pbx = cx - pw - 8
	local pby = cy + 1
	Render.FilledRect(Vec2(pbx, pby), Vec2(pbx + pw, pby + ph), pill_bg, 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, pill_text, Vec2(pbx + 7, pby + 3), pill_col)

	local xhov = Input.IsCursorInRect(cx, cy, 20, 20)
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), H.fade(R.ink, ((xhov and 30 or 12)) / 255 * e), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, "X", Vec2(cx + 6, cy + 3), H.fade(R.ink, ((xhov and 255 or 200)) / 255 * e))

	local div_y = py + pad + header_h
	Render.FilledRect(Vec2(px + pad, div_y), Vec2(px + w - pad, div_y + 1), H.fade(R.ink, (16) / 255 * e))

	local body_top = div_y + 10
	local body_bot = body_top + view_h
	if (u.max_scroll or 0) > 0 and content_h > 0 then
		local trk_x = px + w - 12
		local trk_y0 = body_top + 2
		local trk_h = math.max(24, view_h - 4)
		local th_h = math.max(24, math.floor(trk_h * (view_h / content_h)))
		local travel = math.max(1, trk_h - th_h)
		if u.sb_drag then
			if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
				local _, cur_my = Input.GetCursorPos()
				local new_ty = H.clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
				u.scroll = H.clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
			else
				u.sb_drag = nil
			end
		end
		local th_y = trk_y0 + math.floor(travel * ((u.scroll or 0) / u.max_scroll))
		u.sb_rect = {
			x = trk_x - 8, y = trk_y0 - 4, w = 20, h = trk_h + 8,
			trk_x = trk_x, trk_y0 = trk_y0, trk_h = trk_h, th_y = th_y, th_h = th_h, travel = travel,
		}
	else
		u.sb_rect = nil
		u.sb_drag = nil
	end
	local scroll_px = math.floor(u.scroll or 0)
	local base_y = body_top - scroll_px
	local vis_top = scroll_px - 24
	local vis_bot = scroll_px + view_h + 24
	local col_cur_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	local col_cur_fg = pill_col
	local col_old_bg = H.fade(R.ink, 16 / 255 * e)
	local col_old_fg = H.fade(R.subtitle, 225 / 255 * e)
	local col_rule = H.fade(R.ink, 14 / 255 * e)
	local col_dot = Color(ac.r, ac.g, ac.b, math.floor(235 * e))
	local col_txt = H.fade(R.ink, (245) / 255 * e)
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	for s_i = 1, #wrapped_secs do
		local sec = wrapped_secs[s_i]
		if sec.y0 > vis_bot then break end
		if sec.y1 >= vis_top then
			if multi_ver then
				local sy = base_y + sec.y0
				if sy + 20 >= body_top and sy <= body_bot then
					local vpw = sec.vpw
					local is_cur_v = (s_i == 1)
					Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + vpw, sy + 18), is_cur_v and col_cur_bg or col_old_bg, 4, Enum.DrawFlags.RoundCornersAll)
					Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), is_cur_v and col_cur_fg or col_old_fg)
					Render.FilledRect(Vec2(px + pad + vpw + 8, sy + 9), Vec2(px + w - pad - 10, sy + 10), col_rule)
				end
			end
			local w_bullets = sec.bullets
			for b_i = 1, #w_bullets do
				local b = w_bullets[b_i]
				if b.y0 > vis_bot then break end
				if b.y1 >= vis_top then
					local by = base_y + b.y0
					Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
					local lines = b.lines
					for j = 1, #lines do
						local ly = by + (j - 1) * 17
						if ly + 17 >= body_top and ly <= body_bot then
							Render.Text(R.font_n, 13, lines[j], Vec2(px + pad + 14, ly), col_txt)
						end
					end
				end
			end
		end
	end
	Render.PopClip()

	if u.sb_rect then
		local sb = u.sb_rect
		local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
		Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), H.fade(R.ink, (sb_hov and 28 or 18) / 255 * e), 3, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
	end

	local fy_base = body_bot
	if is_dl then
		Render.Text(R.font_n, 12, L("bp_upd_card_dl"), Vec2(px + pad, fy_base), H.fade(R.subtitle, 240 / 255 * e))
		local bar_y = fy_base + 17
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), H.fade(R.ink, 20 / 255 * e), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local travel = bar_w - seg_w
		local phase = (clk * 1.4) % 1
		local sx = px + pad + math.floor(travel * phase)
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("bp_upd_card_ready"), Vec2(px + pad, fy_base + 4), H.fade(H.contrast_text(R.bg, ac), e))
	elseif is_manual then
		Render.Text(R.font_n, 12, L("bp_upd_card_manual"), Vec2(px + pad, fy_base + 4), H.fade(R.subtitle, 240 / 255 * e))
	end

	local fy = py + h - pad - footer_h
	local inner_w = w - pad * 2
	if is_ready then
		local bw1 = math.floor((inner_w - 8) * 0.6)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, L("bp_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, L("bp_upd_btn_later"), "soft", e, ac)
	elseif is_manual then
		local bw1 = math.floor((inner_w - 8) * 0.5)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("later", px + pad, fy, bw1, footer_h, L("bp_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + 8, fy, bw2, footer_h, L("bp_upd_btn_skip"), "ghost", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, L("bp_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, L("bp_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, L("bp_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, L("bp_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_find_btn_at(btns, mx, my)
	for i = 1, #btns do
		local b = btns[i]
		if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
			return b.id
		end
	end
	return nil
end

function H.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if not H.upd_is_top_card(os.clock()) then return true end
		u.reload_at = nil
		u.card_open = false
		u.press_btn_id = nil
		u.mouse_down = false
		u.sb_drag = nil
		H.upd_stack_clear()
		return false
	end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local is_scroll_up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
		or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_scroll_down = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
		or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (is_scroll_up or is_scroll_down) and inside then
		if (u.max_scroll or 0) > 0 then
			local step = is_scroll_up and -42 or 42
			u.scroll = H.clamp((u.scroll or 0) + step, 0, u.max_scroll)
		end
		return false
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local sb = u.sb_rect
		if sb and (u.max_scroll or 0) > 0 and mx >= sb.x and mx <= sb.x + sb.w and my >= sb.y and my <= sb.y + sb.h then
			if my >= sb.th_y and my <= sb.th_y + sb.th_h then
				u.sb_drag = { grab = my - sb.th_y }
			else
				local new_ty = H.clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
				u.scroll = H.clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
				u.sb_drag = { grab = sb.th_h * 0.5 }
			end
			u.mouse_down = true
			u.press_btn_id = nil
			return false
		end
		if inside then
			u.mouse_down = true
			u.press_btn_id = H.upd_find_btn_at(u.btns, mx, my)
			return false
		end
		u.press_btn_id = nil
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then
			u.sb_drag = nil
			u.mouse_down = false
			u.press_btn_id = nil
			return false
		end
		if not u.mouse_down then return true end
		local down_id = u.press_btn_id
		u.mouse_down = false
		u.press_btn_id = nil
		if inside and down_id then
			local up_id = H.upd_find_btn_at(u.btns, mx, my)
			if up_id == down_id then
				if up_id == "close" or up_id == "later" or up_id == "ok" then
					u.reload_at = nil
					u.card_open = false
					H.upd_stack_clear()
				elseif up_id == "skip" then
					if u.latest then H.upd_kv_set("upd_skip_ver", u.latest) end
					u.reload_at = nil
					u.card_open = false
					H.upd_stack_clear()
				elseif up_id == "update" then
					if u.latest then H.upd_install(u.latest, true) end
				elseif up_id == "reload" then
					local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
					if not in_game then
						u.reload_at = nil
						H.upd_dl_mark(false)
						if Engine and type(Engine.ReloadScriptSystem) == "function" then
							H.upd_stack_clear()
							Engine.ReloadScriptSystem()
						end
					end
				end
			end
		end
		return false
	end
	return true
end

if ui.upd_check then
	ui.upd_check:SetCallback(function() H.upd_check(true) end)
end
if ui.upd_changelog then
	ui.upd_changelog:SetCallback(function()
		local u = state.upd
		if u.card_open then
			u.card_open = false
			u.press_btn_id = nil
			H.upd_stack_clear()
			return
		end
		local mode = u.pending_reload and "ready" or ((u.st == "avail" or u.st == "manual") and "avail" or "whatsnew")
		H.upd_open_card(mode)
	end)
end
if ui.upd_reload then
	ui.upd_reload:SetCallback(function()
		local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
		if in_game then return end
		state.upd.reload_at = nil
		H.upd_dl_mark(false)
		H.upd_stack_clear()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
	end)
end
localization.OnLanguageChanged(function()
	state.binds_hero_sig, state.tips_lang, state.hud.inventory = nil, nil, nil
	H.sync_hero_binds(Heroes.GetLocal())
	H.upd_refresh_ui()
end)
H.sync_hero_binds(nil)
H.upd_refresh_ui()

function H.is_own_bind(key)
	if not key or key == 0 then return false end
	for _,w in ipairs({ui.combo_key,ui.enemy_key,ui.ally_key}) do
		if w and w.Buttons then
			local first,second=w:Buttons()
			if key==first or key==second then return true end
		end
	end
	return false
end

function H.trace_external_order(me,data,ability,now,human,identified)
	if not cfg.trace_orders then return end
	local c = state.combo
	local phase = c.r_channel and "CHANNEL" or c.r_phase and "PHASE" or c.r_ack_until and "R_SENT"
		or c.pulled and "PULL" or c.blink_pending and "BLINK" or c.intent and "HOOK" or c.entry_walk and state.hold_mode and "APPROACH"
	if not phase then return end
	local id = identified and tostring(data.identifier):sub(1,56):gsub("[^%w_.%-]","_") or "unknown"
	if state.review and phase~="APPROACH" and phase~="HOOK" then
		local U,order=Enum.UnitOrder,data.order
		local cmd
		if ability then
			cmd=ability:gsub("^item_",""):gsub("^pudge_",""):gsub("_"," "):gsub("(%a)([%w]*)",function(a,b) return a:upper()..b end)
		elseif order and (order==U.DOTA_UNIT_ORDER_MOVE_TO_POSITION or order==U.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION or order==U.DOTA_UNIT_ORDER_MOVE_TO_TARGET) then
			cmd="bp_replay_move"
		elseif order and (order==U.DOTA_UNIT_ORDER_ATTACK_TARGET or order==U.DOTA_UNIT_ORDER_ATTACK_MOVE) then
			cmd="bp_replay_attack"
		elseif order and (order==U.DOTA_UNIT_ORDER_STOP or order==U.DOTA_UNIT_ORDER_HOLD_POSITION) then
			cmd="bp_replay_stop"
		end
		state.review.foreign,state.review.command=id,cmd
	end
	if not cfg.debug_trace then return end
	local sig = phase.."/"..id.."/"..tostring(data.order).."/"..tostring(ability)
	if c.last_foreign==sig and now-(c.last_external_t or -10)<0.12 then return end
	c.last_foreign,c.last_external_t = sig,now
	H.trace("ORDER",string.format("%s unit=%d input=%s queue=%s",sig,Entity.GetIndex(me),tostring(human),tostring(data.queue==true)))
end

function H.trace_modules()
	if not cfg.debug_trace or not cfg.trace_orders or not CallbacksManager then return end
	local slots = CallbacksManager.callbacks_identifiers
	if type(slots) ~= "table" then return end
	local check = {KillStealer=true,Orbwalker=true,ProcastDamage=true,dodger=true,auto_disabler=true,ItemsManager=true}
	local names = {}
	for _,slot in pairs(slots) do
		if type(slot)=="table" then
			for id in pairs(slot) do
				if check[id] then names[#names+1]=id check[id]=nil end
			end
		end
	end
	table.sort(names)
	H.trace("REGISTERED",table.concat(names,","))
end

function H.own_step(me,now,length)
	local ttl=H.clamp(length/math.max(100,NPC.GetMoveSpeed(me) or 0)+0.20,0.22,1.8)
	state.combo.own_step={mode=state.hold_mode,sent=now,expires=now+ttl}
end

function H.release_hold(me,hook,r,now,mode)
	local c=state.combo
	local shot,pl,step=c.intent,c.pulled,c.own_step
	if shot and shot.owner==mode then
		shot.cancelled=true
		state.pending_cast.active=false
		state.active_cast.is_ours=false
	end
	if pl and not pl.landed and pl.mod then
		c.intercept={unit=pl.target,mod=pl.mod,expires=pl.hit_t+1.8,released=true}
	end
	c.pulled,c.pull_step_pos,c.break_pending,c.blink_pending=nil,nil,nil,nil
	c.atk_release_t,c.last_goal_x,c.target=nil,nil,nil
	H.clear_block_path(c, true)
	c.atk_order_t, c.ring_credit = nil, nil
	local phase=r and Ability.IsInAbilityPhase(r)
	local cancel_r=c.own_r==mode and (phase or (not c.r_phase and c.r_ack_until and now<c.r_ack_until))
	local cancel_walk = step and step.mode == mode and (step.phase_sent or step.sent) == state.last_order_at and now < step.expires
		and not phase and not c.r_active and not c.r_ack_until and not c.item_phase
	c.own_step,c.own_r=nil,nil
	if not (cancel_r or cancel_walk) or c.r_channel or H.dismember_active(me,r) or H.is_channelling_any(me)
		or NPC.HasModifier(me,"modifier_pudge_dismember") or H.is_dodger_mining(me)
		or (hook and Ability.IsInAbilityPhase(hook)) then return false end
	if not H.issue_stop(me) then return false end
	if cancel_r and state.review then state.review.cancelled=now end
	H.trace("CANCEL",cancel_r and "RELEASE_R" or "RELEASE_MOVE")
	return true
end

function H.held_except(bind, released)
	if not bind.Buttons then return bind:IsDown() end
	local a, b = bind:Buttons()
	return (a and a ~= 0 and a ~= released and Input.IsKeyDown(a, true))
		or (b and b ~= 0 and b ~= released and Input.IsKeyDown(b, true))
end

function H.update_stopped_binds(mode, released)
	local held = state.stopped_binds
	if not held then return end
	local any = false
	for bind, stopped_mode in pairs(held) do
		if H.held_except(bind, released) then
			any = true
			if mode == stopped_mode then state.combo.cancel_held = mode end
		else
			held[bind] = nil
		end
	end
	if not any then state.stopped_binds = nil end
end

function H.hold_key_event(data)
	if not state.is_hero_active or not data.key or data.key==0 then return end
	local up=data.event==Enum.EKeyEvent.EKeyEvent_KEY_UP
	if up and state.stopped_binds then H.update_stopped_binds(nil, data.key) end
	if not up and not (state.lifted and data.event==Enum.EKeyEvent.EKeyEvent_KEY_DOWN) then return end
	local mode=state.hold_mode
	local w=mode=="COMBO" and ui.combo_key or mode=="ENEMY" and ui.enemy_key or mode=="ALLY" and ui.ally_key
	if not up then
		for bind in pairs(state.lifted) do
			local a,b=bind:Buttons()
			if a==data.key or b==data.key then state.lifted[bind]=nil end
		end
	elseif w and w.Buttons then
		local a,b=w:Buttons()
		if a~=data.key and b~=data.key then return end
		local other=a==data.key and b or a
		if other and other~=0 and other~=data.key and Input.IsKeyDown and Input.IsKeyDown(other) then return end
		state.lifted=state.lifted or {}
		state.lifted[w]=true
		state.end_hold=true
	end
end

function H.clear_entry()
	local c=state.combo
	state.lifted,state.end_hold=nil,nil
	c.own_r,c.own_step=nil,nil
	c.opener_target,c.cancel_held,c.heap_balance,c.heap_commit_until=nil,nil,nil,nil
	c.blink_preview,c.entry_walk,c.item_phase,c.r_phase,c.r_sent,c.r_phase_at,c.r_channel = nil,nil,nil,nil,nil,nil,nil
	c.pull_step_pos,c.follow_unit,c.follow_mod,c.channel_start,c.q_end = nil,nil,nil,nil,nil
	H.clear_block_path(c, true)
	c.atk_order_t, c.ring_credit = nil, nil
	state.rot.channel_ended=nil
end

function H.emergency_rot_off(me,rot,now,force)
	local st=state.rot
	if not rot or not st.owned or st.manual then return end
	if not Ability.GetToggleState(rot) then
		if st.pending_state==false then
			st.owned,st.pending_state=false,nil
		end
		return
	end
	if not force then
		local hp = (Entity.GetHealth(me) or 0) * 100
		local max_hp = math.max(1, Entity.GetMaxHealth(me) or 1)
		if hp > math.max(cfg.rot_off_hp, cfg.dism_rot_hp) * max_hp then return end
		if hp > math.min(cfg.rot_off_hp, cfg.dism_rot_hp) * max_hp then
			local channel = H.dismember_active(me, NPC.GetAbility(me, "pudge_dismember"))
			if hp > (channel and cfg.dism_rot_hp or cfg.rot_off_hp) * max_hp then return end
		end
	end
	if st.pending_state==false and now<(st.pending_until or 0) then return end
	Ability.Toggle(rot,false,false,true,K.ORDER_ID)
	st.pending_state,st.pending_until,st.last_toggle_t=false,now+0.20,now
	state.last_order_at=now
	H.trace("ROT","SAFETY_OFF")
end

function script.OnUpdate()
	local me = Heroes.GetLocal()
	if state.hud.button_down then H.badge_poll() end
	if not cfg.enable and state.rot.owned and me and H.live_unit(me) and NPC.GetUnitName(me)==K.HERO_NAME and not GameRules.IsPaused() then
		H.emergency_rot_off(me,NPC.GetAbility(me,"pudge_rot"),GameRules.GetGameTime(),true)
	end
	if not H.sync_hero_binds(me) then
		if state.is_hero_active == false then return end
		state.is_hero_active = false
		state.hold_mode = nil
		state.pending_cast.active = false
		state.active_cast.in_phase = false
		state.enemy_was_down = false
		state.ally_was_down = false
		state.combo_was_down = false
		state.combo.pulled, state.combo.break_pending, state.combo.blink_pending = nil, nil, nil
		state.combo.target, state.last_sol = nil, nil
		state.combo.intent, state.combo.intercept, state.combo.r_ack_until = nil, nil, nil
		H.clear_entry()
		state.combo.r_target, state.combo.r_active, state.hud.focus, state.hud.inventory = nil, nil, nil, nil
		return
	end
	state.is_hero_active = true
	if not Entity.IsAlive(me) then
		state.hold_mode = nil
		state.pending_cast.active = false
		state.active_cast.in_phase = false
		state.combo.pulled = nil
		state.combo.intent, state.combo.intercept, state.combo.r_ack_until = nil, nil, nil
		H.clear_entry()
		state.combo.r_target, state.combo.r_active, state.hud.focus, state.hud.inventory = nil, nil, nil, nil
		state.combo.blink_pending = nil
		state.combo.break_pending = nil
		state.rot.owned = false
		state.rot.manual = false
		state.rot.pending_state = nil
		return
	end
	if GameRules.IsPaused() then
		return
	end

	local now = GameRules.GetGameTime()
	if state.last_game_time and (now + 5.0) < state.last_game_time then
		H.reset_match_state()
		state.is_hero_active = true
		H.sync_hero_binds(me)
	end
	state.last_game_time = now

	local captured = Input.IsInputCaptured()
		or (Menu and Menu.Opened and Menu.Opened())
		or (Input.IsPopupOpen and Input.IsPopupOpen())
	if captured then
		local cap_rot = NPC.GetAbility(me, "pudge_rot")
		local cap_r = NPC.GetAbility(me, "pudge_dismember")
		H.emergency_rot_off(me, cap_rot, now, not H.dismember_active(me, cap_r))
		state.pending_cast.active = false
		state.active_cast.is_ours = false
		state.combo.blink_pending = nil
		state.combo.blink_preview = nil
		state.combo.pull_step_pos = nil
		state.combo.pulled, state.combo.break_pending, state.combo.target = nil, nil, nil
		state.last_sol = nil
		state.combo.intent, state.combo.intercept, state.combo.r_ack_until = nil, nil, nil
		H.clear_entry()
		state.combo.r_target, state.combo.r_active, state.hud.focus = nil, nil, nil
		state.enemy_was_down = H.bind_pair_down(ui.enemy_key)
		state.ally_was_down = H.bind_pair_down(ui.ally_key)
		state.combo_was_down = H.bind_pair_down(ui.combo_key)
		state.hold_mode = nil
		return
	end

	local mx, my = Entity.GetAbsOriginXYZ(me)
	if mx and my then
		if state.combo.own_step then H.observe_forward(me,mx,my,now) end
		if state.last_pudge_x and H.dist2d_xy(mx, my, state.last_pudge_x, state.last_pudge_y) > 200.0 then
			if not state.combo.blink_pending then
				state.self_settle_until = math.max(state.self_settle_until or 0.0, now + 0.045)
				state.pending_cast.active = false
				state.active_cast.is_ours = false
			end
		end
		state.last_pudge_x, state.last_pudge_y = mx, my
	end

	local srv_tick = (GlobalVars and type(GlobalVars.GetServerTick) == "function") and GlobalVars.GetServerTick() or nil
	local new_sim_tick
	if srv_tick and srv_tick > 0 then
		new_sim_tick = (srv_tick ~= state.last_sim_tick) or (state.last_sim_now == nil) or (now < state.last_sim_now) or ((now - state.last_sim_now) >= 0.04)
	else
		new_sim_tick = (state.last_sim_now == nil) or ((now - state.last_sim_now) >= 0.015) or (now < state.last_sim_now)
	end
	if new_sim_tick then
		state.last_sim_tick = srv_tick
		local dt = state.walk_at and now - state.walk_at or 0
		state.walk_vx, state.walk_vy = 0, 0
		if mx and my and state.walk_x and dt > 0.005 and dt <= 0.12 then
			local vx, vy = (mx - state.walk_x) / dt, (my - state.walk_y) / dt
			if vx * vx + vy * vy <= 750 * 750 then state.walk_vx, state.walk_vy = vx, vy end
		end
		state.walk_x, state.walk_y, state.walk_at = mx, my, now
		state.last_sim_now = now
		state.hero_list = Heroes.GetAll()
		state.obstacle_list = nil
		state.tower_list = nil
		H.update_hero_trackers(me, now)
		H.cleanup_stale(now)
	end

	local invis_now = H.is_unit_invisible(me)
	if invis_now and not state.combo.was_invis then
		state.combo.invis_fade_t = now
		if state.hold_mode ~= nil then
			state.combo.hold_after_invis = true
		end
	elseif not invis_now then
		state.combo.hold_after_invis = false
	end
	state.combo.was_invis = invis_now

	local hook_ab = NPC.GetAbility(me, "pudge_meat_hook")
	if new_sim_tick then H.prepare_world_hud(me, hook_ab, now) end
	local r_ab = NPC.GetAbility(me, "pudge_dismember")
	local rot_ab = NPC.GetAbility(me, "pudge_rot")

	local ally_down = H.bind_pair_down(ui.ally_key)
	local enemy_down = H.bind_pair_down(ui.enemy_key)
	local combo_down = H.bind_pair_down(ui.combo_key)

	local just_ally = ally_down and not state.ally_was_down
	local just_enemy = enemy_down and not state.enemy_was_down
	local just_combo = combo_down and not state.combo_was_down

	state.ally_was_down = ally_down
	state.enemy_was_down = enemy_down
	state.combo_was_down = combo_down

	if just_combo or just_enemy or just_ally then
		state.combo.hold_after_invis = false
		state.manual_pause_until = 0.0
	end

	local active_mode = nil
	local mode_just = false
	if ally_down then
		active_mode, mode_just = "ALLY", just_ally
	elseif enemy_down then
		active_mode, mode_just = "ENEMY", just_enemy
	elseif combo_down then
		active_mode, mode_just = "COMBO", just_combo
	end

	local stopped=false
	if active_mode ~= state.hold_mode or state.end_hold then
		local previous=state.hold_mode
		if previous=="COMBO" or previous=="ENEMY" or previous=="ALLY" then
			stopped=H.release_hold(me,hook_ab,r_ab,now,previous)
		end
		if state.end_hold and active_mode then mode_just=true end
		state.end_hold=nil
		state.combo.entry_walk,state.combo.cancel_held,state.combo.opener_target = nil,nil,nil
		if cfg.debug_trace and active_mode then H.trace_modules() end
		if (active_mode=="COMBO" or active_mode=="ENEMY") and state.qlog then
			state.qlog.reason,state.qlog.last,state.qlog.cancel=nil,nil,nil
		end
		state.hold_mode = active_mode
		state.hold_start_t = active_mode and now or 0.0
		state.combo.blink_preview = nil
		state.last_sol = nil
		state.hud.aim_until = 0
		if not active_mode and state.combo.intercept and not state.combo.intercept.mod then state.combo.intercept=nil end
		if active_mode ~= "COMBO" and active_mode ~= "ENEMY" then
			state.combo.post_hook_bb = nil
		end
		if active_mode ~= "COMBO" then
			state.combo.target = nil
			state.combo.atk_release_t, state.combo.last_goal_x = nil, nil
			state.combo.blink_pending = nil

		end
	end
	if state.stopped_binds then H.update_stopped_binds(active_mode) end

	if hook_ab and (Ability.GetLevel(hook_ab) or 0) > 0 then
		if H.is_dodger_mining(me) or H.is_channelling_any(me) or NPC.HasModifier(me, "modifier_pudge_dismember") then
			state.pending_cast.active = false
			state.active_cast.is_ours = false
		elseif state.pending_cast.active or state.active_cast.in_phase or Ability.IsInAbilityPhase(hook_ab) then
			H.tick_cast_guard(me, hook_ab, new_sim_tick, now)
		end
	end

	local combo = state.combo
	if new_sim_tick then
		local post = combo.post_hook_bb
		if post and (not cfg.after_block or active_mode ~= post.mode or now >= post.expires or not H.live_unit(post.target)) then
			H.clear_block_path(combo, true)
		elseif combo.bb_active and ((active_mode == "ENEMY" and not post) or not H.live_unit(combo.bb_target)) then
			H.clear_block_path(combo, false)
		end
	end
	H.observe_rubick_casts(me, hook_ab, r_ab, now)
	if (state.rubick.last_stealable or state.rot.flick_on_due or state.rot.flick_off_due or state.rot.pending_state ~= nil) and not stopped then
		H.tick_anti_rubick(me, rot_ab, now, hook_ab, r_ab)
	end
	if not stopped and combo.own_r and H.stop_protected_r(me,r_ab,now) then return end
	if new_sim_tick or combo.r_ack_until or combo.r_active or combo.pulled or combo.blink_pending then H.track_dismember(me, r_ab, now) end
	if stopped then return end
	if combo.intent and (new_sim_tick or mode_just or (active_mode and combo.intent.launched and combo.intent.probed ~= now)) then
		combo.intent.probed = now
		H.watch_hook(me, hook_ab, now)
	end
	local react = (active_mode == "COMBO" and combo.blink_pending) or (active_mode and cfg.pre_step and cfg.pull_step and combo.intent and combo.intent.locked and not combo.intent.cancelled and not combo.intent.destroyed and not combo.intent.overridden)
		or (not new_sim_tick and combo.pulled and active_mode and H.edge_changed(me, r_ab, combo.pulled, now))
	if not new_sim_tick and not mode_just and not react then
		if not combo.entry_walk or not (active_mode=="COMBO" or active_mode=="ENEMY") or not H.reached_entry(me,mx,my,now) then return end
	end

	if H.is_dodger_mining(me) then
		H.emergency_rot_off(me, rot_ab, now, false)
		H.q_wait("bp_qlog_dodge",now)
		return
	end
	local manual_stop = active_mode and combo.cancel_held == active_mode
	if manual_stop or now < (state.manual_pause_until or 0.0) then
		H.emergency_rot_off(me, rot_ab, now, manual_stop and not combo.r_channel and not H.is_channelling_any(me))
		H.q_wait("bp_qlog_input", now)
		return
	end
	if combo.intercept then
		local guard = combo.intercept
		if now >= guard.expires or not H.is_valid_npc(guard.unit) or not Entity.IsAlive(guard.unit) then
			combo.intercept = nil
		elseif active_mode == "COMBO" or active_mode == "ENEMY" then
			H.emergency_rot_off(me, rot_ab, now, false)
			return
		end
	end
	if combo.r_ack_until or combo.r_phase then H.q_wait("bp_qlog_busy",now) return end
	local heap_ab = NPC.GetAbility(me, "pudge_flesh_heap")
	if combo.r_channel then
		if active_mode=="ENEMY" then H.q_wait("bp_qlog_channel",now) end
		local allow_ch_items = active_mode=="COMBO" or (active_mode=="ENEMY" and cfg.enemy_items)
		local ct=combo.r_target or combo.target
		if not ct and allow_ch_items and mx then
			local cp=Input.GetWorldCursorPos()
			if cp then
				ct = active_mode=="COMBO" and H.pick_combo_target(me,mx,my,cp.x,cp.y,now) or H.pick_enemy_item_target(me,mx,my,cp.x,cp.y,now)
			end
		end
		H.tick_rot_and_heap(me,r_ab,rot_ab,heap_ab,ct,active_mode=="COMBO",now)
		if allow_ch_items and cfg.shield_channel and state.last_order_at~=now and H.enemy_candidate(me,ct) then
			local x,y=Entity.GetAbsOriginXYZ(ct)
			if mx and x then H.try_combo_items(me,ct,r_ab,H.dist2d_xy(mx,my,x,y),now,true) end
		end
		return
	end
	if H.is_channelling_any(me) or NPC.HasModifier(me,"modifier_pudge_dismember") then
		H.emergency_rot_off(me, rot_ab, now, false)
		H.q_wait("bp_qlog_channel",now)
		return
	end
	if hook_ab and Ability.IsInAbilityPhase(hook_ab) then return end
	if state.rot.owned and (combo.blink_pending or combo.intent) then H.emergency_rot_off(me,rot_ab,now,false) end
	if combo.item_phase then
		local busy=combo.item_phase
		if H.is_valid_ability(busy.it) and (Ability.IsInAbilityPhase(busy.it) or (now<busy.expires and (Ability.GetCooldown(busy.it) or 0)<=0)) then return end
		combo.item_phase=nil
	end
	if cfg.invis_safe and invis_now and combo.hold_after_invis then
		if state.rot.owned and not H.pull_disabled(me) and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED) then
			H.emergency_rot_off(me, rot_ab, now, false)
		end
		H.q_wait("bp_qlog_hide", now)
		return
	end
	if active_mode == "COMBO" and state.combo.blink_pending and H.check_blink_pending(me, r_ab, now) then
		return
	end
	if state.combo.pulled then
		state.combo.pulled.checked = true
		local cont = (active_mode == "COMBO") or (active_mode == "ENEMY" and cfg.after_aim)
		if state.combo.pulled.is_manual and not cfg.after_manual then
			if now - state.combo.pulled.hit_t > 1.8 or not H.is_valid_npc(state.combo.pulled.target) then
				state.combo.pulled, state.combo.pull_step_pos = nil, nil
			elseif active_mode == "COMBO" or active_mode == "ENEMY" then
				return
			end
			cont = false
		end
		if H.handle_pulled_victim(me, r_ab, now, cont) then
			if state.last_order_at ~= now and not combo.r_ack_until and not combo.r_phase then
				local pl_now = state.combo.pulled
				local r_unavail = H.r_unavailable(me, r_ab)
				local want_pull_rot = pl_now and pl_now.target and H.enemy_candidate(me, pl_now.target) and r_unavail
					and (active_mode == "COMBO" or (active_mode == "ENEMY" and cfg.after_block))
				if want_pull_rot and mx then
					local vx, vy = Entity.GetAbsOriginXYZ(pl_now.target)
					local rot_on_d = H.get_rot_radius(me, rot_ab) + H.get_hull(pl_now.target) + 32.0
					if vx and H.dist2d_xy(mx, my, vx, vy) <= rot_on_d then
						combo.lock_until = math.max(combo.lock_until or 0.0, now + 0.15)
						H.tick_rot_and_heap(me, r_ab, rot_ab, r_unavail and heap_ab or nil, pl_now.target, true, now)
					else
						H.emergency_rot_off(me, rot_ab, now, false)
					end
				else
					H.emergency_rot_off(me, rot_ab, now, false)
				end
			end
			return
		end
	end
	if combo.intent and combo.intent.launched and now <= combo.intent.watch_until and (active_mode == "COMBO" or active_mode=="ENEMY") then
		H.try_flight_step(me,hook_ab,r_ab,combo.intent,now)
		return
	end
	if state.pending_cast.active or state.active_cast.in_phase then return end
	if active_mode=="COMBO" then
		H.run_combo_mode(me,hook_ab,r_ab,rot_ab,heap_ab,mode_just,now)
		return
	end
	if active_mode=="ENEMY" then
		H.run_enemy_mode(me,hook_ab,r_ab,rot_ab,heap_ab,mode_just,now)
		return
	end
	H.tick_rot_and_heap(me,r_ab,rot_ab,heap_ab,nil,false,now)
	if state.last_order_at~=now then H.tick_anti_rubick(me,rot_ab,now,hook_ab,r_ab) end

	local auto_tp = cfg.timed_sync and cfg.timed_tp and cfg.auto_tp and not (cfg.invis_safe and invis_now)
	if not active_mode and not auto_tp then state.last_sol = nil return end
	if not hook_ab or (Ability.GetLevel(hook_ab) or 0) <= 0 then
		return
	end
	local busy = H.is_pudge_busy_synergy(me, hook_ab, now)
	local can_exec = (not Ability.CanBeExecuted) or (Ability.CanBeExecuted(hook_ab) == -1)
	if busy or not can_exec or not Ability.IsCastable(hook_ab, NPC.GetMana(me)) then
		return
	end

	if active_mode == "ALLY" then
		H.run_hook_mode(me, hook_ab, active_mode, mode_just, now)
	elseif auto_tp then
		H.run_hook_mode(me, hook_ab, "AUTO_TP", false, now)
	end
end

function script.OnPrepareUnitOrders(data)
	if not data or not state.is_hero_active then return true end
	if data.identifier == K.ORDER_ID then return H.check_owned_r_order(data) end
	local me = Heroes.GetLocal()
	if not me or (data.npc and data.npc ~= me) or (data.player and data.player ~= Players.GetLocal()) then return true end
	local now = GameRules.GetGameTime()
	local id = data.identifier
	local identified = id ~= nil and id ~= "" and id ~= 0 and id ~= "0" and id ~= false
	local is_human = not identified and (now - (state.last_user_input_at or -10.0)) <= 0.32
	local is_ab = data.ability ~= nil and H.is_valid_ability(data.ability)
	local aname = is_ab and Ability.GetName(data.ability) or nil
	local c=state.combo
	local bp=c.blink_pending
	if bp and bp.item==data.ability and not is_human and now-bp.sent<=0.12 and data.position
		and H.dist2d_sq_xy(data.position.x,data.position.y,bp.x,bp.y)<=16 then return true end
	H.trace_external_order(me,data,aname,now,is_human,identified)
	if data.queue then return true end
	local preserve_r = c.own_r and c.r_phase and not c.r_channel and identified
		and data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET
		and (aname == "item_shivas_guard" or aname == "item_phase_boots")
		and not H.is_dodger_mining(me) and not H.is_channelling_any(me)
	if preserve_r then
		local r = NPC.GetAbility(me, "pudge_dismember")
		preserve_r = r and H.is_valid_ability(r) and Ability.IsInAbilityPhase(r)
	end
	c.own_step = nil
	if not preserve_r then c.own_r = nil end
	if c.pulled and c.pulled.landed and not preserve_r then
		c.pulled.wait_deadline, c.pulled.recovery_checked = nil, true
	end
	if c.intent then c.intent.overridden = true end

	if aname == "pudge_rot" then
		if not (Ability.GetToggleState and Ability.GetToggleState(data.ability) == true) then
			state.rubick.last_stealable = nil
			state.rubick.confirmed = false
		end
		state.rot.manual = true
		state.rot.manual_sent_at = now
		state.rot.owned = false
		state.rot.pending_state = nil
		state.rot.sent_on_at = nil
		state.rot.flick_on_due = false
		state.rot.flick_off_due = false
		return true
	end
	if aname == "pudge_flesh_heap" and Ability.IsCastable(data.ability, NPC.GetMana(me)) then
		state.rubick.last_stealable = nil
		state.rubick.confirmed = false
		return true
	end
	if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION and aname == "pudge_meat_hook" then
		state.manual_hook_until = now + 0.55
		state.last_hook_was_manual = true
		state.combo.intent, state.combo.intercept = nil, nil
		state.pending_cast.active = false
		state.active_cast.is_ours = false
	elseif aname == "pudge_dismember" then
		H.mark_guard("bp_guard_other")
		c.blink_pending,c.blink_preview,c.pulled,c.pull_step_pos = nil,nil,nil,nil
		c.r_sent,c.r_ack_until,c.r_target=now,now+0.19,data.target
		local v=state.review
		if v and v.kind=="q" and v.start and data.target and v.target==data.target and not v.channel
		and now>=v.start and now-v.start<1.8 and ((not v.pull_end and c.follow_unit==data.target) or (v.pull_end and now-v.pull_end<=0.32)) then
			if not v.order then
				v.order=now
				local cp=Ability.GetCastPoint(data.ability,true)
				if cp and cp>0 then v.cast_point=cp end
			end
			if cfg.trace_orders and not v.external_r then
				v.external_r=now
				v.external_tag=identified and tostring(id):sub(1,56):gsub("[^%w_.%-]","_") or "unknown"
			end
		else
			state.review={kind="direct",target=data.target,order=now}
		end
		if cfg.trace_orders then
			state.review.command="Dismember"
			state.review.foreign=identified and tostring(id):sub(1,56):gsub("[^%w_.%-]","_") or "unknown"
		end
		state.pending_cast.active = false
		state.active_cast.is_ours = false
	elseif aname == "item_blink" or aname == "item_overwhelming_blink" or aname == "item_arcane_blink" or aname == "item_swift_blink"
		or aname == "item_force_staff" or aname == "item_hurricane_pike" or aname == "item_harpoon"
	then
		state.self_settle_until = math.max(state.self_settle_until or 0.0, now + 0.08)
		state.pending_cast.active = false
		state.active_cast.is_ours = false
	elseif data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET_TREE
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_RUNE
	then
		state.pending_cast.active = false
		state.active_cast.is_ours = false
	elseif data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET then
		local compat = aname and K.COMPAT_INSTANT_CASTS[aname] == true
		if not compat and is_ab and Ability.GetBehavior and Enum.AbilityBehavior and Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_IMMEDIATE then
			local beh = Ability.GetBehavior(data.ability)
			if type(beh) == "number" and (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_IMMEDIATE) ~= 0 then
				compat = true
			end
		end
		if not compat then
			state.pending_cast.active = false
			state.active_cast.is_ours = false
		end
	elseif data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_TARGET
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE
	then
		state.pending_cast.active = false
		state.active_cast.is_ours = false
		if is_human then
			state.manual_pause_until = now + 0.20
			c.blink_pending,c.blink_preview,c.entry_walk = nil,nil,nil
			if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION then
				c.pulled,c.pull_step_pos,c.intent,c.r_ack_until,c.break_pending = nil,nil,nil,nil,nil
				c.cancel_held=state.hold_mode
				H.clear_block_path(c, true)
				c.atk_order_t = nil
				local held = state.stopped_binds or {}
				if H.bind_pair_down(ui.combo_key) then held[ui.combo_key] = "COMBO" end
				if H.bind_pair_down(ui.enemy_key) then held[ui.enemy_key] = "ENEMY" end
				if H.bind_pair_down(ui.ally_key) then held[ui.ally_key] = "ALLY" end
				state.stopped_binds = held
			end
		end
	end
	return true
end

function script.OnUnitAnimation(data)
	if not state.is_hero_active or not data or not data.unit then return end
	local me = Heroes.GetLocal()
	if not me or data.unit ~= me then return end
	local sname = string.lower(tostring(data.sequenceName or ""))
	if sname:find("attack", 1, true) then
		local now = GameRules.GetGameTime()
		local c = state.combo
		if (c.bb_active or c.post_hook_bb ~= nil or (state.hold_mode == "COMBO" and (cfg.walk_mode or 0) == 0)) and (not c.atk_order_t or (now - c.atk_order_t) > 0.65) then
			return
		end
		local cp = tonumber(data.castpoint) or 0.40
		local rate = math.max(0.25, tonumber(data.playbackRate) or 1.0)
		local wind = H.clamp(cp / rate, 0.12, 0.85)
		local _, _, tick = H.get_latencies()
		c.atk_windup_until = now + wind + tick
		if cp > 0 and (state.hold_mode == "COMBO" or c.post_hook_bb ~= nil) then
			c.atk_release_t = c.atk_windup_until
		else
			c.atk_release_t = nil
		end
	end
end

function script.OnModifierCreate(npc, mod)
	if not state.is_hero_active or not npc or not mod then return end
	local mname = Modifier.GetName(mod)
	if mname=="modifier_eul_cyclone" then
		local v=state.review
		if v and v.kind=="q" and v.target==npc and not v.channel and not v.cyclone and v.start then
			local t=GameRules.GetGameTime()
			if t>=v.start and t-v.start<=1.8 and (not v.pull_end or t-v.pull_end<=0.50) then v.cyclone=t end
		end
	end
	H.shield_event(npc,mod,mname,true)
	if cfg.anti_rubick and mname == "modifier_pudge_meat_hook_followthrough" then
		local me = Heroes.GetLocal()
		if me and npc == me then
			H.mark_rubick_stealable(me, "pudge_meat_hook", GameRules.GetGameTime(), true, NPC.GetAbility(me, "pudge_rot"), NPC.GetAbility(me, "pudge_meat_hook"), NPC.GetAbility(me, "pudge_dismember"))
		end
	end
	if not K.DIRTY_MODS[mname] then return end
	local now = GameRules.GetGameTime()
	local me = Heroes.GetLocal()
	if mname == "modifier_pudge_meat_hook" and me then H.hook_contact(me, npc, mod, now, "event") end
	local idx = Entity.GetIndex(npc)
	local tr = state.trackers[idx]
	if tr then
		tr.mod_dirty = true
		local tag = K.TRACKED_MODS[mname]
		if tag == "DASH" or tag == "X_MARK" or tag == "GLIMPSE" or tag == "SOF" then
			local hx, hy = Entity.GetAbsOriginXYZ(npc)
			if hx and hy then
				tr.dash_origin_x, tr.dash_origin_y = hx, hy
			end
		end
		if tag == "INVULN" or tag == "INVULN_DASH" then
			local die = Modifier.GetDieTime(mod) or 0.0
			local inv_end = (die > now) and die or (now + (H.is_invuln_or_out(npc) and 2.0 or 0.35))
			if inv_end > (tr.inst_invuln_until or 0.0) then
				tr.inst_invuln_until = inv_end
			end
		end
	end
end

function script.OnModifierDestroy(npc, mod)
	if not state.is_hero_active or not npc or not mod then return end
	local mname = Modifier.GetName(mod)
	H.shield_event(npc,mod,mname,false)
	local pl = state.combo.pulled
	if mname == "modifier_pudge_meat_hook" and state.combo.follow_unit==npc then H.observe_pull_end(mod,GameRules.GetGameTime()) end
	if mname == "modifier_pudge_meat_hook" and pl and pl.target == npc and pl.mod == mod then
		H.hook_landed(pl, GameRules.GetGameTime())
	end
	if mname == "modifier_pudge_meat_hook" and state.combo.intercept and state.combo.intercept.unit == npc then
		state.combo.intercept = nil
	end
	if not K.DIRTY_MODS[mname] then return end
	local tr = state.trackers[Entity.GetIndex(npc)]
	if tr then tr.mod_dirty = true end
end

function script.OnModifierUpdate(npc, mod)
	if not state.is_hero_active or not npc or not mod then return end
	local mname = Modifier.GetName(mod)
	H.shield_event(npc,mod,mname,true)
	if not K.DIRTY_MODS[mname] then return end
	local tr = state.trackers[Entity.GetIndex(npc)]
	if tr then tr.mod_dirty = true end
end

function script.OnProjectile(data)
	if not state.is_hero_active or not data then return end
	local bp = state.combo.break_pending
	local own_break = bp and bp.earliest and not bp.measured and not data.isAttack
		and bp.target == data.target and bp.item == data.ability
	if not own_break and not (cfg.dying_creep and data.isAttack) and not (cfg.timed_sync and cfg.atos_sync) then return end
	local tgt = data.target
	if not H.is_valid_npc(tgt) or not Entity.IsAlive(tgt) then return end
	local me = Heroes.GetLocal()
	if not me then return end
	local src = data.source
	if own_break and src == me then
		local speed = tonumber(data.moveSpeed)
		local now = GameRules.GetGameTime()
		if speed and speed >= 100 and speed <= 10000 and now < bp.expires then
			local sx, sy = Entity.GetAbsOriginXYZ(me)
			local tx, ty = Entity.GetAbsOriginXYZ(tgt)
			if sx and tx then
				bp.measured = true
				bp.earliest = now + H.break_flight_time(tgt, H.dist2d_xy(sx, sy, tx, ty), speed, now)
				bp.expires = math.max(bp.expires, bp.earliest + 0.15)
			end
		end
		return
	end

	if cfg.dying_creep and data.isAttack and NPC.IsCreep(tgt) and not Entity.IsSameTeam(me, tgt) and src and H.is_valid_npc(src) then
		local hnd = data.handle
		if hnd and state.dying_handles[hnd] then
			return
		end
		local sx, sy = Entity.GetAbsOriginXYZ(src)
		local tx, ty = Entity.GetAbsOriginXYZ(tgt)
		if sx and tx then
			local now = GameRules.GetGameTime()
			local spd = math.max(100.0, tonumber(data.moveSpeed) or 1200.0)
			local hit_t = now + math.max(0.02, H.dist2d_xy(sx, sy, tx, ty) / spd)
			local raw_d = NPC.GetTrueDamage and NPC.GetTrueDamage(src) or 22.0
			local arm_m = (NPC.GetArmorDamageMultiplier and NPC.GetArmorDamageMultiplier(tgt)) or 1.0
			local dmg = raw_d * arm_m
			local idx = Entity.GetIndex(tgt)
			local plist = state.dying_proj[idx]
			if not plist then
				plist = {}
				state.dying_proj[idx] = plist
			else
				for i = #plist, 1, -1 do
					if (plist[i].expires or plist[i].t or 0.0) < now then
						if plist[i].handle then state.dying_handles[plist[i].handle] = nil end
						table.remove(plist, i)
					end
				end
			end
			if #plist < 8 then
				plist[#plist + 1] = {
					t = hit_t, dmg = dmg, handle = hnd, unit = tgt, launched = now,
					sx = sx, sy = sy, tx = tx, ty = ty, speed = spd
				}
				if hnd then state.dying_handles[hnd] = true end
			end
		end
		return
	end

	if cfg.timed_sync and cfg.atos_sync and NPC.IsHero(tgt) and not NPC.IsIllusion(tgt) and not Entity.IsSameTeam(me, tgt) then
		local aname = (data.ability and H.is_valid_ability(data.ability)) and Ability.GetName(data.ability) or tostring(data.name or "")
		local low = string.lower(aname)
		if string.find(low, "atos", 1, true) or string.find(low, "gungir", 1, true) or string.find(low, "gleipnir", 1, true) then
			if src and H.is_valid_npc(src) and Entity.IsSameTeam(me, src) then
				local sx, sy = Entity.GetAbsOriginXYZ(src)
				local tx, ty = Entity.GetAbsOriginXYZ(tgt)
				if sx and tx then
					local now = GameRules.GetGameTime()
					local spd = math.max(100.0, tonumber(data.moveSpeed) or 1200.0)
					local land_t = now + math.max(0.02, H.dist2d_xy(sx, sy, tx, ty) / spd)
					local tr = state.trackers[Entity.GetIndex(tgt)]
					if tr then
						if not tr.atos_land_time or tr.atos_land_time <= now or land_t < tr.atos_land_time then
							tr.atos_land_time = land_t
							tr.atos_prediction = {time = land_t, area = not low:find("atos", 1, true)}
						end
					end
				end
			end
		end
	end
end

function script.OnLinearProjectileCreate(data)
	if not state.is_hero_active or not data then return end
	if state.combo.intent and cfg.pre_step then H.hook_projectile(state.combo.intent,data) end
	if cfg.anti_rubick and data.source then
		local me = Heroes.GetLocal()
		if me and data.source == me then
			local raw_h = string.lower(tostring(data.fullName or "") .. " " .. tostring(data.name or ""))
			if raw_h:find("pudge", 1, true) and raw_h:find("hook", 1, true) then
				H.mark_rubick_stealable(me, "pudge_meat_hook", GameRules.GetGameTime(), true, NPC.GetAbility(me, "pudge_rot"), NPC.GetAbility(me, "pudge_meat_hook"), NPC.GetAbility(me, "pudge_dismember"))
			end
		end
	end
	if not cfg.timed_sync or not cfg.atos_sync then return end
	local raw = tostring(data.fullName or data.name or "")
	local low = string.lower(raw)
	if not (string.find(low, "gungir", 1, true) or string.find(low, "gleipnir", 1, true)) then return end
	local me = Heroes.GetLocal()
	if not me or not data.source or not H.is_valid_npc(data.source) or not Entity.IsSameTeam(me, data.source) then return end
	if not data.origin or not data.velocity then return end
	local vx, vy = data.velocity.x or 0.0, data.velocity.y or 0.0
	local spd = math.sqrt(vx * vx + vy * vy)
	if spd < 100.0 then return end
	local now = GameRules.GetGameTime()
	local dist_l = data.distance
	if not dist_l or dist_l <= 0 then return end
	local land_t = now + H.clamp(dist_l / spd, 0.02, 1.6)
	local dx, dy = vx / spd, vy / spd
	local dest_x = data.origin.x + dx * dist_l
	local dest_y = data.origin.y + dy * dist_l
	local it = NPC.GetItem(data.source, "item_gungir", true)
	local radius = it and H.is_valid_ability(it) and H.neutral_value(it, "radius_tooltip", 400.0) or 400.0
	local affected = {}
		local all_h = state.hero_list or Heroes.GetAll()
	if all_h then
		for i = 1, #all_h do
			local h = all_h[i]
			if h and not Entity.IsSameTeam(me, h) and Entity.IsAlive(h) and not NPC.IsIllusion(h) and not Entity.IsDormant(h) then
				local hx, hy = Entity.GetAbsOriginXYZ(h)
				if hx and H.dist2d_sq_xy(hx, hy, dest_x, dest_y) <= radius * radius then
					local idx = Entity.GetIndex(h)
					local tr = state.trackers[idx]
					if tr then
						if not tr.atos_land_time or tr.atos_land_time <= now or land_t < tr.atos_land_time
							or not H.predicted_root_time(h, tr, now) then
							tr.atos_land_time = land_t
							tr.atos_prediction = {time = land_t, area = true, x = dest_x, y = dest_y, radius = radius, handle = data.handle}
							affected[#affected + 1] = idx
						end
					end
				end
			end
		end
	end
	if data.handle and #affected > 0 then
		state.linear_atos[data.handle] = { land_t = land_t, ids = affected }
	end
end

function script.OnLinearProjectileDestroy(data)
	if not data or not data.handle then return end
	local shot=state.combo.intent
	if shot and shot.handle==data.handle then shot.destroyed=true end
	local rec = state.linear_atos[data.handle]
	if rec then
		state.linear_atos[data.handle] = nil
		for i = 1, #rec.ids do
			local tr = state.trackers[rec.ids[i]]
			if tr and tr.atos_land_time == rec.land_t and tr.atos_prediction and tr.atos_prediction.handle == data.handle then
				tr.atos_land_time, tr.atos_prediction = nil, nil
			end
		end
	end
end

function script.OnNpcDying(npc)
	if not state.is_hero_active or not npc or not cfg.timed_sync or not cfg.timed_reincarn then return end
	local me = Heroes.GetLocal()
	if not me or Entity.IsSameTeam(me, npc) or not NPC.IsHero(npc) or NPC.IsIllusion(npc) then return end
	local wk_ready = false
	if NPC.GetUnitName(npc) == "npc_dota_hero_skeleton_king" then
		local ab = NPC.GetAbility(npc, "skeleton_king_reincarnation")
		if ab and (Ability.GetLevel(ab) or 0) >= 1 and (Ability.GetCooldown(ab) or 0.0) <= 0.1 and Ability.IsOwnersManaEnough(ab) then
			wk_ready = true
		end
	end
	local has_aegis = (not wk_ready) and NPC.HasAegis and NPC.HasAegis(npc)
	if not has_aegis and not wk_ready then return end
	local now = GameRules.GetGameTime()
	local idx = Entity.GetIndex(npc)
	local tr = state.trackers[idx]
	local dx, dy, dz = Entity.GetAbsOriginXYZ(npc)
	if not dx and tr then dx, dy, dz = tr.last_alive_x, tr.last_alive_y, tr.last_alive_z end
	if dx and dy then
		local dur = wk_ready and 3.00 or 5.00
		local prev = state.reincarn[idx]
		if prev and (now - (prev.created or 0.0)) <= 1.0 then
			prev.x, prev.y, prev.z = dx, dy, dz or 128.0
			return
		end
		state.reincarn[idx] = {
			hero = npc,
			x = dx,
			y = dy,
			z = dz or 128.0,
			created = now,
			arrival_time = now + dur,
			label = wk_ready and "REINCARN" or "AEGIS",
		}
	end
end

function script.OnParticleCreate(data)
	if not state.is_hero_active or not data or not data.index then return end
	local raw = data.fullName or data.name
	if type(raw) ~= "string" or raw == "" then return end
	local pinfo = H.classify_particle(raw)
	if not pinfo then return end
	local me = Heroes.GetLocal()
	if not me then return end
	local now = GameRules.GetGameTime()
	local kind = pinfo.kind

	if kind == "TP_END" then
		local owner = H.resolve_particle_hero(data)
		if owner and not Entity.IsSameTeam(me, owner) then
			local init_dur, no_pen = H.resolve_tp_base_dur(owner)
			state.tp_particles[data.index] = {
				idx = data.index, source = owner, created = now,
				arrival_time = now + init_dur, expires = now + 9.5,
				x = nil, y = nil, z = nil, cp = nil, target_unit = nil,
				calibrated = false, no_pen = no_pen, label = "TP",
			}
		end
	elseif kind == "SOLAR" then
		local owner = H.resolve_particle_hero(data)
		if owner and not Entity.IsSameTeam(me, owner) then
			state.tp_particles[data.index] = {
				idx = data.index, source = owner, created = now,
				arrival_time = now + 2.50, expires = now + 4.5,
				x = nil, y = nil, z = nil, cp = nil, target_unit = nil,
				calibrated = true, no_pen = true, label = "SOLAR",
			}
		end
	elseif kind == "AEGIS" or kind == "REINCARN" then
		local owner = H.resolve_particle_hero(data)
		if owner and not Entity.IsSameTeam(me, owner) then
			local idx = Entity.GetIndex(owner)
			local tr = state.trackers[idx]
			local ox, oy, oz = Entity.GetAbsOriginXYZ(owner)
			if not ox and tr then ox, oy, oz = tr.last_alive_x, tr.last_alive_y, tr.last_alive_z end
			local prev = state.reincarn[idx]
			if prev and prev.p_track_idx and prev.p_track_idx ~= data.index then
				state.reincarn_by_pidx[prev.p_track_idx] = nil
			end
			local dur = (kind == "REINCARN") and 3.00 or 5.00
			local rec = {
				hero = owner, x = ox, y = oy, z = oz or 128.0,
				created = (prev and (now - (prev.created or 0.0)) <= 1.0) and prev.created or now,
				arrival_time = (prev and (now - (prev.created or 0.0)) <= 1.0) and prev.arrival_time or (now + dur),
				p_track_idx = data.index,
				label = (kind == "REINCARN") and "REINCARN" or "AEGIS",
			}
			state.reincarn[idx] = rec
			state.reincarn_by_pidx[data.index] = rec
		end
	elseif kind == "DASH" then
		local owner_idx = nil
		if pinfo.snap then
			local mod_e = data.entityForModifiers
			if H.is_valid_npc(mod_e) and NPC.IsHero(mod_e) then
				owner_idx = Entity.GetIndex(mod_e)
			elseif type(data.entity_for_modifiers_id) == "number" and data.entity_for_modifiers_id >= 0 and Entity and Entity.Get then
				local ge = Entity.Get(data.entity_for_modifiers_id)
				if H.is_valid_npc(ge) and NPC.IsHero(ge) then owner_idx = Entity.GetIndex(ge) end
			end
		else
			local owner = H.resolve_particle_hero(data)
			if owner then owner_idx = Entity.GetIndex(owner) end
		end
		state.dash_particles[data.index] = {
			kind = pinfo.d_kind, owner_idx = owner_idx, created_t = now,
			has_cp0 = false, cp0_x = 0.0, cp0_y = 0.0,
			has_cp1 = false, cp1_x = 0.0, cp1_y = 0.0,
		}
	end
end

function H.handle_particle_pos(data)
	if not state.is_hero_active or not data or not data.index then return end
	local idx = data.index
	local dp,rec,rc = state.dash_particles[idx],state.tp_particles[idx],state.reincarn_by_pidx[idx]
	if not dp and not rec and not rc then return end
	local pos=data.position
	if not pos then return end
	local px,py,pz = pos.x,pos.y,pos.z
	if px==0.0 and py==0.0 then return end
	if dp then
		if data.controlPoint == 0 then
			dp.cp0_x, dp.cp0_y, dp.has_cp0 = px, py, true
		elseif data.controlPoint == 1 or (dp.kind == "GLIMPSE" and data.controlPoint == 2) then
			dp.cp1_x, dp.cp1_y, dp.has_cp1 = px, py, true
		end
		return
	end

	if rec then
		if data.controlPoint == 0 or (data.controlPoint == 5 and rec.cp ~= 0) then
			rec.x, rec.y, rec.z = px, py, H.ground_z(px, py, pz)
			rec.cp = data.controlPoint
			if data.controlPoint == 0 and not rec.calibrated and rec.label ~= "SOLAR" then
				rec.calibrated = true
				local base_dur, no_pen = H.resolve_tp_base_dur(rec.source)
				if no_pen then rec.no_pen = true end
				local dur = base_dur
				if (not rec.target_unit) and (not rec.no_pen) then
					local now = GameRules.GetGameTime()
					local priors = 0
					for i = #state.recent_tps, 1, -1 do
						local old = state.recent_tps[i]
						if (now - old.t) > 25.0 then
							table.remove(state.recent_tps, i)
						elseif old.idx ~= data.index and H.dist2d_sq_xy(px, py, old.x, old.y) <= (1150.0 * 1150.0) then
							priors = priors + 1
						end
					end
					if priors == 1 then dur = 5.00
					elseif priors == 2 then dur = 5.50
					elseif priors == 3 then dur = 6.00
					elseif priors >= 4 then dur = 6.50 end
					state.recent_tps[#state.recent_tps + 1] = { x = px, y = py, t = rec.created, idx = data.index }
				end
				rec.arrival_time = rec.created + dur
			end
		end
		return
	end

	if rc and data.controlPoint == 0 then
		rc.x, rc.y, rc.z = px, py, H.ground_z(px, py, pz)
	end
end

function script.OnParticleUpdate(data)
	H.handle_particle_pos(data)
end

function script.OnParticleUpdateFallback(data)
	H.handle_particle_pos(data)
end

function script.OnParticleUpdateEntity(data)
	if not state.is_hero_active or not data or not data.index then return end
	local dp = state.dash_particles[data.index]
	if dp and H.is_valid_npc(data.entity) and NPC.IsHero(data.entity) and not NPC.IsIllusion(data.entity) then
		if not dp.owner_idx and data.controlPoint == 0 then
			dp.owner_idx = Entity.GetIndex(data.entity)
		end
		if data.controlPoint == 1 then
			local ex, ey = Entity.GetAbsOriginXYZ(data.entity)
			if ex then dp.cp1_x, dp.cp1_y, dp.has_cp1 = ex, ey, true end
		end
	end
	local rec = state.tp_particles[data.index]
	if rec and data.controlPoint == 5 and H.is_valid_npc(data.entity) then
		rec.target_unit = data.entity
		if rec.label ~= "SOLAR" then
			local udur = H.resolve_tp_base_dur(rec.source)
			rec.arrival_time = rec.created + udur
			rec.no_pen = true
			for i = #state.recent_tps, 1, -1 do
				if state.recent_tps[i].idx == data.index then
					table.remove(state.recent_tps, i)
				end
			end
		end
		local ux, uy, uz = Entity.GetAbsOriginXYZ(data.entity)
		if ux then rec.x, rec.y, rec.z = ux, uy, uz or 128.0 end
	end
end

function script.OnParticleDestroy(data)
	if not data or not data.index then return end
	local tp_rec = state.tp_particles[data.index]
	if tp_rec then
		local now = GameRules.GetGameTime()
		if now >= (tp_rec.arrival_time - 0.15) then
			tp_rec.landed = true
			tp_rec.expires = math.min(tp_rec.expires or (now + 0.50), now + 0.50)
		else
			state.tp_particles[data.index] = nil
			for i = #state.recent_tps, 1, -1 do
				if state.recent_tps[i].idx == data.index then
					table.remove(state.recent_tps, i)
				end
			end
		end
	end
	if state.reincarn_by_pidx[data.index] then
		state.reincarn_by_pidx[data.index] = nil
	end
	if state.dash_particles[data.index] then
		state.dash_particles[data.index] = nil
	end
end

function script.OnEntityCreate(entity)
	if not state.is_hero_active or not entity then return end
	if not Entity.IsNPC or Entity.IsNPC(entity) then
		state.obstacle_list = nil
		state.hero_list = nil
	end
end

function script.OnEntityDestroy(entity)
	state.obstacle_list = nil
	state.hero_list = nil
	if not entity or not Entity or not Entity.GetIndex then return end
	local idx = Entity.GetIndex(entity)
	if idx then
		if state.shields and state.shields[idx] and state.shields[idx].unit==entity then state.shields[idx]=nil end
		local plist = state.dying_proj[idx]
		if plist then
			for i = 1, #plist do
				if plist[i].handle then state.dying_handles[plist[i].handle] = nil end
			end
			state.dying_proj[idx] = nil
		end
		state.trackers[idx] = nil
		state.edge_mem[idx] = nil
		if state.reincarn[idx] and state.reincarn[idx].p_track_idx then
			state.reincarn_by_pidx[state.reincarn[idx].p_track_idx] = nil
		end
		state.reincarn[idx] = nil
		for p_idx, rec in pairs(state.tp_particles) do
			if rec.source == entity or rec.target_unit == entity then
				state.tp_particles[p_idx] = nil
			end
		end
		if state.combo.target == entity then
			state.combo.target = nil
		end
	if state.review and state.review.target==entity then state.review.target=nil end
	if state.combo.entry_walk and state.combo.entry_walk.target==entity then state.combo.entry_walk=nil end
	if state.combo.follow_unit==entity then state.combo.follow_unit,state.combo.follow_mod=nil,nil end
	if state.combo.intercept and state.combo.intercept.unit == entity then state.combo.intercept = nil end
	if state.combo.control_target == entity then state.combo.control_target = nil end
		if state.combo.blink_pending and state.combo.blink_pending.target == entity then
			state.combo.blink_pending = nil
		end
		if state.combo.break_pending and state.combo.break_pending.target == entity then
			state.combo.break_pending = nil
		end
		if state.pending_cast and state.pending_cast.target == entity then
			state.pending_cast.active = false
			state.pending_cast.target = nil
		end
		if state.active_cast and state.active_cast.target == entity then
			state.active_cast.is_ours = false
			state.active_cast.target = nil
		end
		if state.last_sol and state.last_sol.target == entity then
			state.last_sol = nil
		end
		local shot = state.combo.intent
		if shot and shot.target == entity then
			shot.target, shot.cancelled, shot.locked = nil, true, nil
		end
		if state.combo.ring_credit and state.combo.ring_credit.target == entity then state.combo.ring_credit = nil end
		if state.combo.r_target == entity then state.combo.r_target = nil end
		if state.combo.pulled and state.combo.pulled.target == entity then
			state.combo.pulled = nil
			state.combo.pull_step_pos = nil
		end
	if state.combo.post_hook_bb and state.combo.post_hook_bb.target == entity then
		H.clear_block_path(state.combo, true)
	elseif state.combo.bb_target == entity then
		H.clear_block_path(state.combo, false)
	end
		if state.rubick.hero == entity then
			state.rubick.hero = nil
			state.rubick.checked = false
			state.rubick.last_check_t = -10.0
		end
	end
end

function script.OnDraw()
	if not state.is_hero_active then return end
	if state.hud.button_down then H.badge_poll(true) end
	if not cfg.draw_enable or (Menu.VisualsIsEnabled and not Menu.VisualsIsEnabled()) or (cfg.hide_under_menu and Menu.Opened()) then state.hud.inventory = nil return end
	local me = Heroes.GetLocal()
	if not me or not H.is_valid_npc(me) or not Entity.IsAlive(me) then return end
	H.draw_world_visuals(me)
end

function script.OnFrame()
	H.upd_draw_card()
end

function H.show_last_combo()
	if not Menu.Opened() or not ui.review_enabled:Get() then state.review_menu_at=nil return end
	local now=os.clock()
	if state.review_menu_at and now<state.review_menu_at then return end
	state.review_menu_at=now+0.20
	local v=state.review
	local function show(label,key,a,b)
		local line=L(key)
		if a and b then line=line.."   "..tostring(math.floor(1000*math.abs(a-b)+0.5)).." "..L("bp_replay_ms")
		elseif key~="bp_replay_direct" and key~="bp_replay_entry" then line=line.."   -" end
		label:ForceLocalization(line)
	end
	local first=not v and "bp_replay_entry" or v.kind=="q" and "bp_replay_q" or v.kind=="blink" and "bp_replay_blink" or "bp_replay_direct"
	local q=state.qlog
	ui.qlog_aim:Visible(q~=nil and q.aim~=nil)
	ui.qlog_pause:Visible(q~=nil and q.reason~=nil)
	ui.qlog_cancel:Visible(q~=nil and q.cancel~=nil)
	if q and q.cancel then ui.qlog_cancel:ForceLocalization(L(q.cancel)) end
	if q and q.aim then ui.qlog_aim:ForceLocalization(L("bp_qlog_aim").."   "..L(q.aim)) end
	if q and q.reason then
		local ms=math.floor((q.last-q.start)*1000+0.5)
		ui.qlog_pause:ForceLocalization(L("bp_qlog_pause").."   "..L(q.reason)..(ms>0 and "  "..ms.." "..L("bp_replay_ms") or ""))
	end
	local initial = v and (v.first_order or v.order)
	show(ui.replay_entry,first,initial,v and v.start)
	local retry = initial and v.order and v.order > initial
	ui.replay_retry:Visible(retry == true)
	if retry then show(ui.replay_retry,"bp_replay_retry",v.order,initial) end
	for _,row in ipairs({ui.replay_phase,ui.replay_channel}) do row:Visible(v~=nil) end
	ui.replay_gap:Visible(v~=nil and v.kind=="q")
	local g=state.r_guard
	ui.guard:Visible(g~=nil)
	if g then ui.guard:ForceLocalization(L(g.key)..(g.stop and " · "..L("bp_guard_stop") or "")) end
	local edge=v and v.kind=="q" and v.phase and v.pull_end~=nil
	ui.guard_edge:Visible(edge==true)
	if edge then show(ui.guard_edge,v.phase>v.pull_end and "bp_guard_late" or "bp_guard_edge",v.pull_end,v.phase) end
	local qr=v and v.kind=="q"
	local ext=qr and cfg.trace_orders and v.external_r~=nil
	ui.guard_foreign:Visible(ext==true)
	if ext then
		local id=v.external_tag=="unknown" and L("bp_replay_unknown") or v.external_tag
		local ms=math.floor(1000*(v.external_r-v.start)+0.5)
		ui.guard_foreign:ForceLocalization(L("bp_replay_ext_r").."   "..ms.." "..L("bp_replay_ms").." · "..id:sub(1,18))
	end
	local boots=qr and v.phase_boots~=nil
	ui.guard_boots:Visible(boots==true)
	if boots then show(ui.guard_boots,"bp_replay_boots",v.phase_boots,v.start) end
	local range=qr and v.distance~=nil
	ui.guard_range:Visible(range==true)
	if range then ui.guard_range:ForceLocalization(string.format("%s   %.0f / %.0f",L("bp_guard_range"),v.distance,v.reach)) end
	local missing=edge and v.cast_point and not v.channel and not v.cancelled and v.phase+v.cast_point-v.pull_end
	ui.guard_budget:Visible(missing and missing>=0.001 or false)
	if missing and missing>=0.001 then show(ui.guard_budget,"bp_guard_budget",missing,0) end
	local cyclone=qr and v.cyclone~=nil
	ui.guard_eul:Visible(cyclone==true)
	if cyclone then
		if v.pull_end and v.cyclone>=v.pull_end then show(ui.guard_eul,"bp_replay_eul",v.cyclone,v.pull_end)
		else ui.guard_eul:ForceLocalization(L("bp_guard_cyclone")) end
	end
	ui.replay_step:Visible(v~=nil and v.kind=="q" and v.step~=nil)
	ui.replay_forward:Visible(v~=nil and v.kind=="q" and v.step~=nil)
	if v and v.kind=="q" and v.step and v.start then
		show(ui.replay_forward,"bp_replay_forward",v.forward,v.step)
		show(ui.replay_step,v.step<v.start and "bp_replay_before" or "bp_replay_step",v.step,v.start)
	end
	ui.replay_other:Visible(v~=nil and cfg.trace_orders)
	ui.replay_command:Visible(v~=nil and v.command~=nil and cfg.trace_orders)
	if v then
		local cmd=v.command
		if cmd and cfg.trace_orders then
			if cmd:sub(1,10)=="bp_replay_" then cmd=L(cmd) end
			ui.replay_command:ForceLocalization(L("bp_replay_command").."   "..cmd)
		end
		show(ui.replay_phase,"bp_replay_phase",v.phase,v.order)
		if v.cancelled and not v.channel then ui.replay_channel:ForceLocalization(L("bp_replay_cancel"))
		elseif v.missed and not v.channel then ui.replay_channel:ForceLocalization(L(v.missed))
		else show(ui.replay_channel,"bp_replay_channel",v.channel,v.phase) end
		local early=v.channel and v.pull_end and v.channel<v.pull_end
		show(ui.replay_gap,early and "bp_replay_overlap" or "bp_replay_gap",v.channel,v.pull_end)
		local who=v.foreign
		if who=="unknown" then who=L("bp_replay_unknown") end
		ui.replay_other:ForceLocalization(L("bp_replay_other").."   "..(who and who:sub(1,20) or "-"))
	end
end

function script.OnUpdateEx()
	H.upd_tick()
	H.show_last_combo()
	H.refresh_synergy_warnings()
	if Menu.Opened() and state.tips_lang == nil then H.refresh_neutral_tips() end
end

function script.OnKeyEvent(data)
	if data then H.hold_key_event(data) end
	if not H.hud_input(data) then return false end
	if data and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local captured = (Input.IsInputCaptured and Input.IsInputCaptured())
			or (Menu and Menu.Opened and Menu.Opened())
			or (Input.IsPopupOpen and Input.IsPopupOpen())
		if not captured and GameRules and type(GameRules.GetGameTime) == "function" then
			if state.is_hero_active and not H.is_own_bind(data.key) then state.last_user_input_at = GameRules.GetGameTime() end
		end
	end
	if not H.upd_on_key(data) then
		return false
	end
	return true
end

function script.OnGameEnd()
	H.reset_match_state()
end

function script.OnScriptsLoaded()
	H.sync_hero_binds(Heroes.GetLocal())
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
end

return script
