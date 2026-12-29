extends "res://tests/harness.gd"
## 整套测试的入口(场景 tests/run_tests.tscn)。测试按系统分在 tests/topics/*.gd 里(一个文件一个主题, 都继承 tests/harness.gd: 共用的辅助函数在那里);
## 这里只有整套的次序(SUITE)、按 --only 分到的测试加载对应的主题文件、开头的预热和结尾的收拾。测什么: 看 SUITE 每一组的标题。
## 新加测试: 写进对应主题的文件(没有合适的就新开一个, 放进 tests/topics/ 就算数), 再到 SUITE 里登记。
## 多语言的自动化测试(无头运行, 不需要窗口):
##   godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn
##   调试的时候只跑其中一个(开头的准备和结尾的收拾照旧): 在后面加 -- --only=_test_xxx
##   整套并行跑(几分钟的事缩成十几秒): python3 tools/run_tests.py——次序在下面的 SUITE 里, 每个测试要能单独跑
##   -- --list 列出次序、-- --timing 打出每个测试用了多久, 是给并行的那一层用的
## 作为普通场景启动, 这样编辑器 / 游戏环境与正常运行时完全一致。

## 主题文件的目录: 每个文件一个主题(都继承 tests/harness.gd), 放在这里就算整套的一部分(_index_topics 读原文列出各文件的测试)
const TOPICS_DIR := "res://tests/topics"
## 底座。入口自己也继承它; 这里再拿它当类型用(_topic_of 的返回值、_run_test 里读那个实例的项数)
const Harness := preload("res://tests/harness.gd")

## 测试名 -> 它在哪个主题文件里(读各文件原文的 func 行得到的, 不编译; 见 _index_topics)
var _where: Dictionary = {}
## 加载过的主题文件: 路径 -> 它的实例(挂在场景树里: 辅助函数里的 get_tree() 要用); 编译不过的记 null(见 _topic_of)
var _topics: Dictionary = {}

## 整套的次序: 一组 = [整套跑的时候打在 === 里的那一句, 这一组里的测试名...], 按这个次序跑, 新加的测试登记在这里。
## 每个测试要能离开前后的测试单独跑(-- --only=它自己): tools/run_tests.py 并行跑的时候它被分到哪个进程、前后是谁都不一定。
## 真要靠着前面测试留下来的局面, 自己开头先摆出来(_test_windows 第一条那样); 开头的预热见 _warm_up
const SUITE: Array = [
	["dungeon layout generation", "_test_layout"],
	["rooms connect by their anchor cells (task 62)", "_test_map_layout"],
	["lanes config", "_test_lanes"],
	["sprite bbox", "_test_bounds"],
	["movement: characters pass through, terrain blocks", "_test_terrain"],
	["hit rule", "_test_hit_rule"],
	["ground range: shapes, config (task 64)", "_test_hit_area_math", "_test_hit_area_config"],
	["ground range: rules, monster AI, HUD (task 64)", "_test_hit_area_rules", "_test_monster_depth", "_test_hit_area_ui"],
	["jump vs low / tall attacks", "_test_jump"],
	["death & respawn", "_test_death_respawn"],
	["dungeon: doors, room change, locked doors, clear", "_test_dungeon", "_test_exit_rules", "_test_exit_walk", "_test_boss_sweep", "_test_bell_phases", "_test_bell_lock", "_test_bell_wave", "_test_bell_cleanup", "_test_bell_room", "_test_bell_scenery"],
	["Sylvana: eight boss encounters", "_test_forest_vines", "_test_forest_jaws", "_test_forest_gust", "_test_forest_blades", "_test_forest_prism", "_test_forest_song", "_test_forest_buds", "_test_forest_mire", "_test_forest_phases", "_test_forest_rooms"],
	["Ignis: eight boss encounters", "_test_ignis_wing", "_test_ignis_tree", "_test_ignis_lamp", "_test_ignis_anvil", "_test_ignis_shell", "_test_ignis_glass", "_test_ignis_raft", "_test_ignis_dragon", "_test_ignis_phases", "_test_ignis_rooms", "_test_ignis_classes", "_test_ignis_heat"],
	["Strum: eight boss encounters", "_test_strum_rod", "_test_strum_wire", "_test_strum_echo", "_test_strum_pole", "_test_strum_core", "_test_strum_rail", "_test_strum_land", "_test_strum_storm", "_test_strum_classes", "_test_strum_current", "_test_strum_phases", "_test_strum_light", "_test_strum_rooms"],
	["Nordheim: eight boss encounters", "_test_frost_wolf", "_test_frost_mine", "_test_frost_orca", "_test_frost_mirror", "_test_frost_count", "_test_frost_wing", "_test_frost_bone", "_test_frost_aurora", "_test_frost_classes", "_test_frost_scatter", "_test_frost_edges", "_test_frost_phases", "_test_frost_ice", "_test_frost_rooms"],
	["Zephyr: eight boss encounters", "_test_sky_chain", "_test_sky_bell", "_test_sky_talon", "_test_sky_mine", "_test_sky_ewer", "_test_sky_garden", "_test_sky_eye", "_test_sky_eagle", "_test_sky_classes", "_test_sky_edges", "_test_sky_phases", "_test_sky_fire", "_test_sky_rooms"],
	["Absus: eight boss encounters", "_test_abyss_gaze", "_test_abyss_acid", "_test_abyss_price", "_test_abyss_hunt", "_test_abyss_prism", "_test_abyss_soul", "_test_abyss_leap", "_test_abyss_listen", "_test_abyss_prison", "_test_abyss_classes", "_test_abyss_cleanup", "_test_abyss_phases", "_test_abyss_fire", "_test_abyss_rooms"],
	["Terra: eight boss encounters", "_test_terra_rewind", "_test_terra_beam", "_test_terra_claws", "_test_terra_gate", "_test_terra_cut", "_test_terra_dial", "_test_terra_record", "_test_terra_replay", "_test_terra_classes", "_test_terra_cleanup", "_test_terra_phases", "_test_terra_light", "_test_terra_rooms"],
	["Boss trophies", "_test_trophy_config", "_test_trophy_odds", "_test_trophy_claim", "_test_trophy_blades", "_test_trophy_dial", "_test_trophy_replay", "_test_trophy_conditions", "_test_trophy_reset", "_test_trophy_bonuses", "_test_trophy_map", "_test_trophy_paths"],
	["Boss imprints", "_test_imprint_config", "_test_imprint_pairs", "_test_imprint_extract", "_test_imprint_apply", "_test_imprint_save", "_test_imprint_combat", "_test_imprint_counter"],
	["Gear links", "_test_link_config", "_test_link_pairs", "_test_link_rise", "_test_link_hunt", "_test_link_echo", "_test_link_flow", "_test_link_reset", "_test_link_resources", "_test_link_preview"],
	["Gear ailments", "_test_reaction_config", "_test_reaction_bleed", "_test_reaction_poison", "_test_reaction_curse", "_test_reaction_frost", "_test_reaction_charge", "_test_reaction_classes", "_test_reaction_safety", "_test_reaction_swap", "_test_reaction_imprint", "_test_reaction_transfer", "_test_reaction_order"],
	["Training hall", "_test_training_config", "_test_training_room", "_test_training_sandbox", "_test_training_damage", "_test_training_ui", "_test_training_jobs"],
	["Training lab", "_test_lab_duels", "_test_lab_reset", "_test_lab_clock", "_test_lab_ailments", "_test_lab_equipment", "_test_lab_controls", "_test_lab_review"],
	["Impact physics", "_test_kinetic_rules", "_test_kinetic_juggle", "_test_kinetic_pickup", "_test_kinetic_guard", "_test_kinetic_wall", "_test_kinetic_collision", "_test_kinetic_exclusions", "_test_kinetic_drills"],
	["Cancel flow", "_test_flow_config", "_test_flow_jobs", "_test_flow_buffer", "_test_flow_miss", "_test_flow_dash", "_test_flow_interrupt", "_test_flow_shot", "_test_flow_final", "_test_flow_log"],
	["Air combat", "_test_aerial_config", "_test_aerial_combo", "_test_aerial_pursuit", "_test_aerial_forms", "_test_aerial_buffer", "_test_aerial_guards", "_test_aerial_interrupt", "_test_aerial_framing"],
	["Constellations", "_test_stars_table", "_test_stars_routes", "_test_stars_choices", "_test_stars_conversion", "_test_stars_repair", "_test_stars_equipment", "_test_stars_slot", "_test_stars_training", "_test_stars_panel", "_test_stars_places"],
	["Stellar impact", "_test_impact_wound", "_test_impact_segments", "_test_impact_safety", "_test_impact_relay", "_test_impact_sources"],
	["Special stars", "_test_special_table", "_test_special_blood", "_test_special_resource", "_test_special_ward", "_test_special_items", "_test_special_drift", "_test_special_live", "_test_special_sandbox", "_test_special_panel"],
	["Kit gear", "_test_kit_gear_capture", "_test_kit_gear_validation", "_test_kit_gear_swap", "_test_kit_gear_space", "_test_kit_gear_missing", "_test_kit_gear_buyback", "_test_kit_gear_duplicates"],
	["Kit skills", "_test_kit_skill_capture", "_test_kit_skill_validation", "_test_kit_skill_changes", "_test_kit_skill_install", "_test_kit_skill_promotion", "_test_kit_skill_loan"],
	["Kit chart", "_test_kit_chart_capture", "_test_kit_chart_graph", "_test_kit_chart_sockets", "_test_kit_chart_requirements", "_test_kit_chart_install", "_test_kit_chart_loan"],
	["Battle loadouts", "_test_kits_slots", "_test_kits_switch", "_test_kits_atomic", "_test_kits_save", "_test_kits_autosave", "_test_kits_practice", "_test_kits_panel", "_test_kits_hall_ui", "_test_kits_classes"],
	["Timed trials", "_test_timed_trial_clock", "_test_timed_trial_damage", "_test_timed_trial_rates", "_test_timed_trial_cost", "_test_timed_trial_poise", "_test_timed_trial_snapshot"],
	["Trial costs", "_test_trial_paid_mana", "_test_trial_paid_blood", "_test_trial_paid_aim", "_test_trial_paid_heat", "_test_trial_paid_sigils", "_test_trial_paid_drive"],
	["Trial comparison", "_test_bench_rounds", "_test_bench_kits", "_test_bench_interrupt", "_test_bench_conditions", "_test_bench_duel", "_test_bench_poise", "_test_bench_events", "_test_bench_text", "_test_bench_ui", "_test_bench_leave"],
	["Gear routes", "_test_gear_routes_trophy", "_test_gear_routes_job", "_test_gear_routes_target", "_test_gear_routes_single", "_test_gear_routes_random", "_test_gear_routes_relic"],
	["Catalog info", "_test_catalog_info_gear", "_test_catalog_info_reaction", "_test_catalog_info_ranges", "_test_catalog_info_floor", "_test_catalog_info_sources", "_test_catalog_info_owned"],
	["Gear goals", "_test_gear_goals_filter", "_test_gear_goals_save", "_test_gear_goals_loot", "_test_gear_goals_redeem"],
	["Catalog panel", "_test_catalog_panel_query", "_test_catalog_panel_jobs", "_test_catalog_panel_sources", "_test_catalog_panel_map", "_test_catalog_panel_browse"],
	["Gear quality", "_test_gear_quality_bounds", "_test_gear_quality_rolls", "_test_gear_quality_sum", "_test_gear_quality_save", "_test_gear_quality_reject", "_test_gear_quality_migrate"],
	["Variable gear UI", "_test_variable_tooltip", "_test_variable_counter", "_test_variable_reroll"],
	["Variable rolls", "_test_variable_rules", "_test_variable_exclusions", "_test_variable_distribution", "_test_variable_specialty", "_test_variable_hunt", "_test_variable_fixed_drop", "_test_variable_purchase", "_test_variable_rewards", "_test_variable_first_roll", "_test_variable_locks", "_test_variable_preview"],
	["Technique affixes", "_test_art_rules", "_test_art_roll", "_test_art_save", "_test_art_totals", "_test_art_text", "_test_art_view"],
	["Equipped skill ranks", "_test_affix_learning", "_test_affix_cast_rank", "_test_affix_rank_kit", "_test_affix_rank_ui"],
	["Extra skill strikes", "_test_affix_echo", "_test_affix_critical", "_test_affix_gate", "_test_affix_rhythm", "_test_affix_reset"],
	["Pact prices", "_test_price_scope", "_test_price_cast", "_test_price_health", "_test_price_blood", "_test_price_hour"],
	["Pact split", "_test_pact_split", "_test_pact_split_fan", "_test_pact_split_volley", "_test_pact_split_return"],
	["Pact affixes", "_test_pact_rules", "_test_pact_roll", "_test_pact_lock", "_test_pact_totals", "_test_pact_direct", "_test_pact_steady", "_test_pact_dot", "_test_pact_catalog", "_test_pact_view"],
	["Surge area", "_test_surge_area_melee", "_test_surge_area_health", "_test_surge_area_shots", "_test_surge_area_field", "_test_surge_area_exclusions"],
	["Surge chain", "_test_surge_chain_direct", "_test_surge_chain_gate", "_test_surge_chain_volley", "_test_surge_chain_reset", "_test_surge_chain_cast"],
	["Surge affixes", "_test_surge_rules", "_test_surge_roll", "_test_surge_dodge", "_test_surge_strike", "_test_surge_gates", "_test_surge_text", "_test_surge_cue", "_test_surge_preview"],
	["White sockets", "_test_white_roll", "_test_white_patterns", "_test_white_trade", "_test_white_space", "_test_white_panel"],
	["Epic marks", "_test_epic_marks_catalog", "_test_epic_marks_hits", "_test_epic_marks_effects"],
	["Gear grades", "_test_grade_pools", "_test_grade_bands", "_test_grade_mechanic", "_test_grade_epics", "_test_grade_forge", "_test_grade_previous", "_test_grade_repair", "_test_grade_sockets"],
	["Runewords", "_test_words_config", "_test_words_exact", "_test_words_starter", "_test_words_guard", "_test_words_trade", "_test_words_space", "_test_words_save", "_test_words_catalog"],
	["Word motion", "_test_word_melee", "_test_word_arrows", "_test_word_fields", "_test_word_volley", "_test_word_preview", "_test_word_pulse"],
	["Word strike", "_test_word_strike_gate", "_test_word_strike_spread", "_test_word_strike_comet"],
	["Word workshop", "_test_word_book", "_test_word_discovery", "_test_word_recreate"],
	["Socket hearts", "_test_hearts_config", "_test_hearts_sources", "_test_hearts_odds", "_test_hearts_loot", "_test_hearts_stats", "_test_hearts_words", "_test_hearts_trade", "_test_hearts_map"],
	["Heart motion", "_test_heart_anvil", "_test_heart_raptor", "_test_heart_ballista", "_test_heart_undertow", "_test_heart_motion_preview"],
	["Heart strike", "_test_heart_strike_briar", "_test_heart_strike_chain", "_test_heart_strike_rift"],
	["Heart workshop", "_test_heart_cards", "_test_heart_pages", "_test_heart_inscribe"],
	["Base attack", "_test_base_attack_forms", "_test_base_attack_control", "_test_base_attack_cancel"],
	["Base support", "_test_base_support_ward", "_test_base_support_buffs", "_test_base_support_cooldowns"],
	["Base panel", "_test_base_workshop", "_test_base_manual", "_test_base_conflicts"],
	["Base traits", "_test_base_schema", "_test_base_quality", "_test_base_priority", "_test_base_jewelry", "_test_base_contact", "_test_base_segments", "_test_base_timers", "_test_base_strike"],
	["Base forge", "_test_base_forge_prices", "_test_base_forge_sockets", "_test_base_forge_commit"],
	["Socket capacity", "_test_socket_capacity_state", "_test_socket_capacity_save", "_test_socket_capacity_upgrade", "_test_socket_capacity_trade"],
	["Forge panel", "_test_forge_projection", "_test_forge_polish", "_test_forge_capacity", "_test_forge_order", "_test_forge_guard"],
	["Smith workshop", "_test_smith_entry", "_test_smith_guard", "_test_smith_cleanup"],
	["Affix workshop", "_test_weave_controls", "_test_refine_controls", "_test_etching_controls", "_test_etching_pages", "_test_affix_review_guard"],
	["Etchings", "_test_etching_rules", "_test_etching_save", "_test_etching_repair", "_test_etching_upgrade"],
	["Affix forge", "_test_affix_forge_weave", "_test_affix_forge_extract", "_test_affix_forge_infuse", "_test_affix_forge_trade"],
	["Affix counter", "_test_affix_counter", "_test_affix_counter_guard", "_test_affix_counter_kits"],
	["Shared chest", "_test_shared_slots", "_test_shared_amounts", "_test_shared_recovery", "_test_bag_index", "_test_shared_controls", "_test_large_counter"],
	["Bag browser", "_test_bag_pages", "_test_bag_search", "_test_bag_drag", "_test_bag_panels"],
	["Unlimited inventory", "_test_bag_growth", "_test_bag_counts", "_test_bag_trade", "_test_bag_save"],
	["Loot filter", "_test_loot_filter_rules", "_test_loot_filter_save", "_test_loot_filter_ground", "_test_loot_filter_panel"],
	["Warehouse labels", "_test_vault_layout", "_test_vault_goods", "_test_vault_locks", "_test_vault_legacy", "_test_vault_ui"],
	["Equipment favorites", "_test_favorite_lock", "_test_favorite_forge", "_test_favorite_save", "_test_favorite_collection"],
	["Favorite browser", "_test_favorite_controls", "_test_favorite_search", "_test_favorite_drop"],
	["Batch salvage", "_test_salvage_safety", "_test_salvage_trade", "_test_salvage_panel", "_test_salvage_favorites"],
	["Gear insight", "_test_insight_panel", "_test_insight_skills", "_test_insight_rules", "_test_insight_safety"],
	["Insight panel", "_test_insight_window", "_test_insight_pages", "_test_insight_access"],
	["Organize panel", "_test_organize_editor", "_test_organize_preview", "_test_organize_town"],
	["Gear organizer", "_test_organizer_rules", "_test_organizer_store", "_test_organizer_failure", "_test_organizer_save", "_test_organizer_journey"],
	["Wish editor", "_test_wish_editor_form", "_test_wish_editor_picker", "_test_wish_editor_lines"],
	["Wish results", "_test_wish_results_owned", "_test_wish_results_sources", "_test_wish_results_empty"],
	["Gear wish", "_test_wish_match", "_test_wish_pool", "_test_wish_skills", "_test_wish_rules"],
	["Gear search", "_test_search_save", "_test_search_sources", "_test_search_drops", "_test_search_editor", "_test_search_navigation"],
	["Gear appraisal", "_test_appraisal_flags", "_test_appraisal_lines", "_test_appraisal_stock", "_test_appraisal_safety"],
	["Loot review", "_test_loot_review_plan", "_test_loot_review_receipt", "_test_loot_review_pages"],
	["Loot settlement", "_test_settlement_scope", "_test_settlement_mixed", "_test_settlement_guard", "_test_settlement_rollback"],
	["Loot panel", "_test_haul_run", "_test_haul_return", "_test_haul_lists", "_test_haul_actions"],
	["Weapon runes", "_test_rune_rally", "_test_rune_reprieve", "_test_rune_reckoning", "_test_rune_sundown", "_test_rune_nock", "_test_rune_nock_volley", "_test_rune_shortdraw", "_test_rune_rebate"],
	["Artisan runes", "_test_rune_kiln", "_test_rune_vent", "_test_rune_bank", "_test_rune_spectrum", "_test_rune_cycle_draw", "_test_rune_cycle_burst", "_test_rune_primer", "_test_rune_windup"],
	["Class runes", "_test_job_rune_table", "_test_job_rune_matrix", "_test_job_rune_save", "_test_job_rune_panel"],
	["Rune motion", "_test_rune_bloom", "_test_rune_tempo", "_test_rune_power", "_test_rune_twin", "_test_rune_speed", "_test_rune_fan"],
	["Rune book", "_test_rune_inscribe", "_test_rune_reset", "_test_rune_save", "_test_rune_repair", "_test_rune_timing", "_test_rune_practice"],
	["Skill runes", "_test_rune_table", "_test_rune_options", "_test_rune_cast", "_test_rune_price", "_test_rune_panel", "_test_rune_equipment", "_test_rune_location"],
	["Gem bonds", "_test_bond_table", "_test_bond_distance", "_test_bond_affixes", "_test_bond_recipe", "_test_bond_cast", "_test_bond_panel", "_test_bond_blocked"],
	["Gem impact", "_test_bond_pull", "_test_bond_burst", "_test_bond_limits", "_test_bond_landing", "_test_bond_relay"],
	["Gem traits", "_test_gem_traits_table", "_test_gem_traits_roll", "_test_gem_traits_stats", "_test_gem_traits_forms", "_test_gem_traits_direct", "_test_gem_traits_volley"],
	["Gem forge", "_test_gem_appraise", "_test_gem_recast", "_test_gem_lock", "_test_gem_snapshots", "_test_gem_facet_save", "_test_gem_facet_repair"],
	["Jewel workshop", "_test_workshop_boss", "_test_workshop_reload", "_test_workshop_practice", "_test_workshop_panel", "_test_workshop_compare"],
	["Jewel rewards", "_test_jewel_boss", "_test_jewel_tiers", "_test_jewel_sources", "_test_jewel_results", "_test_jewel_map"],
	["Star jewels", "_test_gem_table", "_test_gem_polish", "_test_gem_sockets", "_test_gem_convert", "_test_gem_strikes", "_test_gem_cast", "_test_gem_special", "_test_gem_save", "_test_gem_loan", "_test_gem_panel"],
	["Hemlock garnet", "_test_gore_hits", "_test_gore_layers", "_test_gore_filters", "_test_gore_dot"],
	["Aegis heart", "_test_legend_layers", "_test_legend_exclusions", "_test_legend_axe", "_test_legend_launch", "_test_legend_recharge"],
	["Legendary jewels", "_test_legend_table", "_test_legend_forge", "_test_legend_paths", "_test_legend_save", "_test_hour_rates", "_test_hour_cast", "_test_hour_break", "_test_legend_window", "_test_hour_ui"],
	["Job relics", "_test_twins_price", "_test_twins_echo", "_test_archive_weave", "_test_archive_collapse", "_test_prismink_draw", "_test_prismink_mirror", "_test_bow_volley", "_test_bow_chime", "_test_bow_deadeye", "_test_bow_skyhunt", "_test_axe_sundown", "_test_axe_sundown_limits", "_test_axe_defiance", "_test_axe_thirst", "_test_axe_sweep"],
	["Class recipes", "_test_relic_table", "_test_relic_ownership", "_test_relic_reload", "_test_relic_page", "_test_relic_redline", "_test_relic_condenser", "_test_relic_backfire", "_test_relic_journal"],
	["Constellation forms", "_test_star_motion_rules", "_test_star_motion_echo", "_test_star_motion_focus", "_test_star_motion_bind", "_test_star_motion_gear", "_test_star_motion_live"],
	["Combat challenges and personal records", "_test_records_comparison", "_test_records_tracking", "_test_records_challenges", "_test_records_save", "_test_records_run", "_test_records_health", "_test_records_map", "_test_records_result", "_test_records_air", "_test_records_empty"],
	["Combat rating and review", "_test_rating_rules", "_test_rating_variety", "_test_rating_actions", "_test_rating_rhythm", "_test_rating_links", "_test_rating_air", "_test_rating_defense", "_test_rating_counters", "_test_rating_basic", "_test_rating_physics", "_test_rating_environment", "_test_rating_attribution", "_test_rating_run", "_test_rating_ui", "_test_rating_forms"],
	["Interrupts, pursuit and interception", "_test_counter_timing", "_test_counter_pursuit", "_test_counter_armor", "_test_counter_chain", "_test_counter_rewards", "_test_counter_team", "_test_counter_cut", "_test_counter_reject", "_test_counter_return", "_test_counter_drill", "_test_counter_config", "_test_counter_phases", "_test_counter_live", "_test_counter_sources"],
	["Monster windups and danger cues", "_test_tell_config", "_test_tell_timing", "_test_tell_chain", "_test_tell_zone", "_test_tell_answers", "_test_tell_arrows", "_test_tell_drill", "_test_tell_priority", "_test_tell_real", "_test_tell_rite", "_test_tell_flank"],
	["Active defense", "_test_defend_rules", "_test_defend_block", "_test_defend_perfect", "_test_defend_step", "_test_defend_jobs", "_test_defend_stance", "_test_defend_tech", "_test_defend_projectile", "_test_defend_exclusions", "_test_defend_input"],
	["dungeon minimap: landmarks, cardinal links, room badges and gate guidance", "_test_minimap", "_test_chart_rules"],
	["rooms of different sizes: merged ground, camera follow, several doors per side, elite / event rooms", "_test_room_sizes"],
	["camera dead zone: in rooms bigger than a screen the camera only moves once the player leaves the zone around the point it follows", "_test_camera_dead_zone"],
	["camera (task 120): zoom by situation with a buffer, the view never leaving its room, following a jump, the ultimate / kill close-ups, layered parallax backdrops", "_test_camera_rules", "_test_camera_motion", "_test_camera_crossing", "_test_camera_zoom", "_test_camera_jump", "_test_camera_headroom", "_test_camera_closeup", "_test_camera_kill_cam", "_test_backdrop_layers"],
	["battle registry: a freed room leaves no stale entries", "_test_registry"],
	["game flow: town -> area -> dungeon -> back to town", "_test_flow"],
	["town with several districts", "_test_town"],
	["town minimap: the top-right panel in town - district boxes, links that can be walked, gate / shop markers, hovering, following the player and the language", "_test_town_map", "_test_town_gates", "_test_scale_layout"],
	["move speed: the character table's move_speed, every monster's halved speed, how fast the player and monsters really walk", "_test_move_speed"],
	["dungeon level: monsters get stronger with the dungeon's level", "_test_monster_level"],
	["leaving a dungeon while dead", "_test_dead_return"],
	["world map: its config, what a difficulty does to monsters / exp / drops, choosing a dungeon on it", "_test_world_config", "_test_unlock_config", "_test_difficulty", "_test_environment", "_test_falling_bell", "_test_break_walls", "_test_ice_reactions", "_test_region_surfaces", "_test_terrain_rooms", "_test_collapse_routes", "_test_tactics", "_test_monster_ram", "_test_barrel_aim", "_test_monster_oil", "_test_intercept", "_test_scenery_pairs", "_test_guard_screen", "_test_squad_rescue", "_test_side_strike", "_test_squad_rooms", "_test_elite_hunt", "_test_elite_split", "_test_elite_halo", "_test_elite_chain", "_test_elite_lifecycle", "_test_elite_regions", "_test_encounters", "_test_sylvana", "_test_volley", "_test_world_map", "_test_continent_map", "_test_unlock"],
	["town config: the town and its districts read from towns.json, its validation, the fallback town", "_test_town_config"],
	["monsters: the monster table, which monsters a dungeon spawns, what the rooms really contain", "_test_monsters_config", "_test_monster_spawns", "_test_spawn_rules", "_test_spawn_config", "_test_monster_rooms", "_test_spawn_layout"],
	["items: config, inventory rules, gear and consumables, the inventory UI; equipment upgrades: durability / repair, reinforcing, disassembling, sets, expansion", "_test_items_config", "_test_hunts", "_test_ground_art", "_test_skill_hunts", "_test_hunt_tables", "_test_single_drops", "_test_single_links", "_test_hunt_exchange", "_test_hunt_chains", "_test_hunt_claim", "_test_hunt_map", "_test_gear_arts", "_test_build_panel", "_test_build_rules", "_test_build_paths", "_test_necklaces", "_test_consumables_config", "_test_inventory", "_test_items_player", "_test_consumables", "_test_item_ui", "_test_wardrobe", "_test_gear_config", "_test_gear_rules", "_test_gear_battle", "_test_gear_ui"],
	["drops: config, rolling, loot on the ground, picking up, throwing items away, loot left in a room", "_test_drops_config", "_test_drops_roll", "_test_drops_ground", "_test_drops_pickup", "_test_drops_ui", "_test_drops_rooms"],
	["breakables: the config, what rooms place, who can break them, what they drop", "_test_breakables_config", "_test_breakables"],
	["events: the event table and the dungeon configs, event rooms in the scene (the chest, the merchant and its shop in a dungeon, healing, the wager, the order of X), the banner / floating lines / Chinese", "_test_events_config", "_test_events_rules", "_test_events_ui"],
	["skills: config, the skill book, casting / passives / buffs, the skill UI", "_test_skills_config", "_test_skill_book", "_test_skills_player", "_test_skills_ui", "_test_skill_reset"],
	["combo & commands: chaining the basic attacks by mashing the attack key, casting skills by tapping directions", "_test_combo", "_test_axe_dive", "_test_iron_rush", "_test_valor", "_test_axe_break", "_test_axe_drive", "_test_class_kit", "_test_camera_impulse", "_test_damage_stack", "_test_impacts", "_test_skill_links", "_test_finishers", "_test_star_map", "_test_skill_expansion", "_test_skill_roster", "_test_professions", "_test_commands", "_test_command_options"],
	["dash: double-tapping a direction to run, the dash attack (J while dashing), the running jump", "_test_dash"],
	["force cancel & super armor: cutting a basic attack short with a skill, hits that do not interrupt", "_test_cancel_armor"],
	["knockdown: getting launched ends in lying on the ground, getting up is invincible, hitting a downed target", "_test_knockdown"],
	["crit / accuracy / evasion / casting speed: Miss, critical hits, level suppression, motions following attack speed or casting speed", "_test_crit_accuracy"],
	["critical damage: the base is 150% plus the crit_dmg stat for physical and magic alike, and the critical multiplier is the last step of the damage", "_test_crit_damage", "_test_crit_final_config", "_test_crit_final_rules", "_test_crit_final_ui"],
	["damage reduction (task 79): the dmg_reduce stat cuts damage taken by a percentage - after the back-attack / aerial bonuses, before the critical multiplier; capped at combat.damage_reduction.max (75, like DNF); gear / buffs / debuffs / the monster table", "_test_reduction_config", "_test_reduction_rules", "_test_reduction_ui"],
	["combo counter & damage numbers: hits the player's side lands add up under the top-right map and time out (config, rules, UI, Chinese / English); a critical hit's number is red and bigger", "_test_combo_counter"],
	["digit images: damage numbers and the combo count are built from pictures of the digits (data/digits.json) - physical red / magic orange / swallowed by a shield white, critical hits bigger, the combo count pops on every hit, the unit hit / 击 as pictures, whatever is not configured falls back to the font", "_test_digits_config", "_test_digits_rules", "_test_digits_ui"],
	["skill objects: projectiles, fields, summons, debuffs left on enemies, air skills (config, rules, tooltips)", "_test_objects_config", "_test_strike", "_test_projectile_field", "_test_field_art", "_test_debuffs", "_test_summons", "_test_air_skills", "_test_objects_ui"],
	["elements & ailments: elemental strengthening / resistance, status ailments - burn / poison, stun, freeze, root (config, rules, UI)", "_test_elements_config", "_test_ailments_config", "_test_elements", "_test_ailments", "_test_ailments_ui"],
	["shields: absorb shields with a fixed amount (they break when it is used up) - the default amount, how a shield is written in the config (buff skills, buff potions, monster entries), absorbing / breaking / the hit that breaks it, status icons / glow / floating text / tooltips", "_test_shields_config", "_test_shields_rules", "_test_shields_ui"],
	["shields by hits & layers (task 80): a shield that blocks N hits whatever their damage, shields in layers (the outer layer first, the next one starts full) - hits / layers in the config and their validation, rules, status icons / floating text / tooltips", "_test_shield_hits_config", "_test_shield_hits_rules", "_test_shield_hits_ui"],
	["shield sources (task 81): shields from lasting sources - worn gear / learned passives / traits (time, cooldown, when hit, one record per source) and shields carried by a monster's buff - the config and its validation, rules, status strip / tooltips / names above monsters", "_test_shield_sources_config", "_test_shield_sources_rules", "_test_shield_sources_ui"],
	["attack elements (task 82): a hit that carries several elements goes by the best difference of Strengthening against Resistance; attack elements lent by gear / passives / traits / buffs put every attack of the player's on an element - the config and its validation, rules, tooltips / trait window", "_test_element_attack_config", "_test_element_attack_rules", "_test_element_attack_ui"],
	["ailment kinds & stacks (task 83): more status ailments - sleep / petrify / confuse / blind / curse / armor break, the Burn x Freeze thaw, damage over time in layers (stack); the config and its validation, rules, UI", "_test_ailment_kinds_config", "_test_ailment_kinds_rules", "_test_ailment_kinds_ui"],
	["forge advanced (task 84): attack that ignores defense in the damage formula (weapon reinforcement adds it), protection tickets, amplification (red letter, its own table, the amplify book); the config and its validation, rules, UI", "_test_forge_config", "_test_forge_rules", "_test_forge_ui"],
	["affixes (task 85): random affixes on gear - monster drops carry lines by rarity (rare 1 / unique 2 / epic 3 / legendary 4), rerolling the unlocked lines at the forge (DNF's magic seal: lock all but one at most, the rest change at random, for gold and a material); the config and its validation, rules, tooltips / the Reroll page", "_test_affix_config", "_test_affix_rules", "_test_affix_ui"],
	["heat: the steamwright's temperature gauge - damage bands and overheating (config, rules, UI)", "_test_heat_config", "_test_heat_rules", "_test_heat_ui"],
	["sigils: the sorceress's sigils - each elemental spell leaves one, each makes the next spell cost more MP, the powerful spell spends them all (config, rules, UI)", "_test_sigils_config", "_test_sigils_rules", "_test_sigils_ui"],
	["will: the warrioress's Battle Will - basic attacks fill it, full means bloodthirst (damage, speed, lifesteal) then weakness (config, rules, UI)", "_test_will_config", "_test_will_rules", "_test_will_ui"],
	["spine: Spine skeletons for the player and monsters (config, rules) - the runtime is not shipped, these are skipped without it", "_test_anim_base", "_test_spine_config", "_test_spine_rules"],
	["picture: one picture as a monster's look (task 65) - the config, poses / facing / timing / hurt box of a picture, the Sylvana rosters", "_test_picture_config", "_test_picture_anim", "_test_picture_world"],
	["sorceress: the sorceress's task-66 spells - commands as key sequences (heavy key, wait a step, cancel without Force), range tiers, element effects (burn / frost / pierce), the six skills, their looks and UI", "_test_sorceress_config", "_test_sorceress_commands", "_test_sorceress_elements", "_test_sorceress_skills", "_test_sorceress_ui"],
	["skill fx (task 113): the sorceress's effect scenes - painted shapes moved by Godot: the seven scenes and their three shaders (shared include, which uniforms they take, lifetimes, no pure white), SkillFx's clock (a material per instance, t / k / since_beat pushed each physics frame, beat, letting go) and the painted layers following it (flipping pictures, overshoot, late tint, flicker, squash)", "_test_skill_fx_config", "_test_skill_fx_timing", "_test_skill_fx_layer", "_test_skill_fx_rules"],
	["recovery cancel (task 68): once an attack / skill is past its cancel point a direction pressed since it began ends the rest of the motion - walking, dashing out of it, chaining / forced skills still first, buffs and cancel_from: false skills excepted; the config and its validation", "_test_recovery_cancel_config", "_test_recovery_cancel"],
	["cast bars (task 70): moves and skills written with cast_time stand and cast first - the motion starts when the bar is full, hits with a hurt reaction and control ailments break it, armour holds it; monsters announce at the start of the cast; the HUD's cast bar, the tooltip's cast time, the stance line; the config and its validation", "_test_cast_config", "_test_cast_rules", "_test_cast_ui"],
	["underlings (task 72): monsters that call underlings of their own - a summon segment in a monster's move and the underling row (underling: true); team = monsters, strengthened like a spawned monster at its master's level, counted for clearing the room, its own exp / drops, life span / the master's death / stay, a cap per master that is only topped up, spots around the master, tag / status count; the config and its validation", "_test_underling_config", "_test_underling_rules", "_test_underling_ui"],
	["skill triggers, buffs and levels (task 73): monster skills with a trigger - own HP under a line, a mate short of HP, the target airborne / down, after being struck, after the player casts - support segments that buff / heal the caster's side, and per-move levels with [level-1 value, per level] numbers; config, rules, UI", "_test_trigger_config", "_test_trigger_rules", "_test_support_config", "_test_support_rules", "_test_support_ui", "_test_move_level_config", "_test_move_level_rules"],
	["monster positioning (task 74): one post per monster hunting the same target - the first on the target's line, later ones one row off on either side with the sides kept even (flanking / circling behind), switching to the post's row first and closing along it; posts that fit, given up and swapped; striking from a post, narrow / short moves, walls, no post left, obstacles, a changed target; ranged monsters backing off diagonally; the debug overlay's marks; the config and its validation", "_test_ai_config", "_test_ai_posts", "_test_ai_retreat", "_test_ai_ui"],
	["ground range wrap-up (task 75): attack_range derived from the longest move, a class's hurt radius, traps meeting the hurt circle; lunge left out of the strike condition (config, rules)", "_test_reach_config", "_test_reach_rules"],
	["monsters that do not walk (task 76): ai.walk in the monster table (config, rules - no chasing / wandering / posts / backing off, striking in place, summoned ones too) and a hovering picture monster dropping to the ground when knocked down or dead, its box with it", "_test_still_config", "_test_still_rules", "_test_hover_rules"],
	["monster moves carrying the element's effects (task 77): element_effects on a monster's move - a hit on the player / the player's summons rolls the element's own effects (Burn / Frost and Freeze / Stun / piercing a magic shield, a better crit on a burning player), no second roll of an ailment the segment names, moves without it roll nothing; shots, underlings, real moves flagged in memory, a summon's own moves as before; the config and its validation, the UI", "_test_move_effects_config", "_test_move_effects_rules", "_test_move_effects_ui"],
	["monster moves: multi-hit attacks, skills chosen by cooldown / range / weight, ranged monsters, magic monsters, exp in the monster table", "_test_monster_moves_config", "_test_monster_moves"],
	["character: config, exp & levels, attributes, the character UI", "_test_character_config", "_test_character_levels", "_test_regen", "_test_character_stats", "_test_character_ui"],
	["vitals HUD: the bottom row with HP / MP / special ability bars, the special ability gauge and its config", "_test_special_config", "_test_vitals_hud", "_test_battle_hud"],
	["monster tags: name / level / layered HP bar above a monster, the elite / boss big bar, the entry banner", "_test_monster_tags"],
	["clear results: the run log (exp / loot / time), the results window, its three ways out, the world map after a clear", "_test_clear_screen", "_test_cooldown_reset"],
	["cooldown reduction (task 67): Cooldown Reduction / Cooldown Recovery Speed stats and the cap in the config, the cooldown scale (multiplicative / divisive, 70% cap, debuffs stretch), reset-cooldown items and skills, the skill slot cover / tooltip / character window / item tooltip", "_test_cooldown_reduction_config", "_test_cooldown_reduction_rules", "_test_cooldown_reduction_ui"],
	["gold & shops: the config, the wallet, buying / selling / buying back, gold on the ground, the shop window", "_test_shop_data", "_test_gold_ground", "_test_shop_ui", "_test_counters"],
	["quests & achievements: the config (quests / achievements / the NPCs / unlock conditions), the rules (taking / progress / turning in / dailies / caps / past quests / achievements), dungeon events and unlocks, the quest window / tracker / NPC talk, the save", "_test_quests_config", "_test_quests_rules", "_test_quests_battle", "_test_quests_unlock", "_test_quests_ui", "_test_dialogue", "_test_guidance", "_test_chapter", "_test_pacing", "_test_quests_save"],
	["jobs & traits: the class table, advancement & awakening (by quests), skills by class, the command lock, traits (QP / TP) - config and rules", "_test_jobs_config", "_test_jobs_rules", "_test_traits_config", "_test_traits_rules", "_test_skill_lock"],
	["windows: dragging, raising, panels yielding to them, tooltips; the skill tree scrolling; remembered placements", "_test_windows", "_test_skill_tree_scroll", "_test_window_settings"],
	["save: the save file and its checks, autosaving, starting from a save, the character select screen", "_test_gear_save", "_test_reset_save", "_test_save_data", "_test_save_game", "_test_title_screen", "_test_title_roster", "_test_save_slots"],
	["jobs & traits: the UI - the character window's class row, the skill tree by class and the command lock, the trait window, advancement and TP announced, a language switch", "_test_jobs_ui"],
	["settings: the switches and the key bindings (what can be rebound, swapping keys, every action keeps a key, the settings file); the system menu (Esc) and the options window; the dungeon status panel's switch and hotkey", "_test_settings", "_test_system_menu", "_test_status_panel"],
	["i18n: the language list and the translation tables, no untranslated UI string, switching language, remembering the choice", "_test_i18n_tables", "_test_i18n_switch"],
	["i18n: plural strings pick their form by the count; the way numbers are written follows the language", "_test_i18n_plural", "_test_i18n_numbers"],
	# [resources begin]
	["resources: pictures - the visual spec, ArtNode and ArtFx, icons cut from drop pictures, picking a backdrop or music by room", "_test_art", "_test_backdrop", "_test_realm_art", "_test_cloister_art", "_test_stage_floor", "_test_stage_materials", "_test_stage_scroll", "_test_readability"],
	["resources: the obstacle table, pictures for props and gates, obstacles and traps placed in rooms", "_test_obstacles", "_test_traps_config", "_test_traps"],
	["resources: effects - the effect table and which effect plays when; audio - the tables, volumes, playing sounds and voice lines, the music of each place", "_test_fx", "_test_arclight", "_test_audio"],
	["resources: the UI skin (font, cursor, nine-patch panels and buttons, bar fills, the options window volume sliders); drop pictures, icons, gold, portraits and the character screen backdrop", "_test_ui_skin", "_test_drops_art"],
	# [resources end]
]

func _ready() -> void:
	_trace = get_node_or_null("/root/TestTrace")
	_run.call_deferred()

func _run() -> void:
	# -- --list: 只把整套的次序列出来(一行一个: 测试名 + Tab + 它那一组的标题), 什么都不读、不动任何文件、不跑
	if _flag_wanted("--list"):
		for group in SUITE:
			for i in range(1, group.size()):
				print("%s\t%s" % [group[i], group[0]])
		get_tree().quit(0)
		return
	# 测试里的断言都是英文: 语言定成英文, 存档换成测试自己的文件(不动玩家真正的设置)。多语言的测试见 _test_i18n_*
	I18n.save_path = "user://tests_settings.cfg"
	I18n._reset()
	I18n.set_locale("en")
	# 镜头钉在 zoom 1、击杀特写关着(推拉 / 慢动作会把按老规则写的断言搅乱); 考镜头的测试自己解开(见 CameraRig.test_mode)
	CameraRig.test_mode = true
	# 存档也在测试自己的目录里: 不动玩家真正的进度, 开头和结尾都清空。读坏存档是测试里故意干的, 不往日志里打警告
	SaveDB.dir = "user://tests_save"
	SaveDB.slot = "1"
	SaveDB.quiet = true
	SaveDB.erase()
	# 窗口拖到哪儿了记在设置文件里(UiWindow): 也换成测试自己的文件, 开头和结尾都清掉, 上一次跑测试拖过的位置不带进来
	UiWindow.save_path = "user://tests_window.cfg"
	_wipe_window_layout()
	# 设置的开关和按键(Settings, 记在设置文件里)也换成测试自己的文件: 开头和结尾都清掉, 上一次跑测试改过的开关 / 按键不带进来
	Settings.save_path = "user://tests_options.cfg"
	Settings._reset()
	_wipe_options()
	# 左上角的说明面板是开发时才有的(Game.dev_mode, 命令行带 -- --dev 才开): 测试里用到它的几项按"开发"跑。这里不带命令行参数, 默认是关着的, 顺手考一下开关本身
	_check(not Game.dev_mode and Game.dev_mode_from(PackedStringArray(["--dev"])) and not Game.dev_mode_from(PackedStringArray(["dev", "--debug"])),
		"DEV MODE: off unless -- --dev is on the command line")
	Game.dev_mode = true
	_warm_up()
	# 进程里的第一个测试从这里起步, 和排在后面的测试一样是从 process_frame 醒来接着跑的(_ready 里 call_deferred 起步的那种,
	# _spawn() 之后那一帧 _process 还没轮到新场景: 经验条那种每帧写的值读到的还是 0)
	await get_tree().process_frame
	_where = _index_topics()   # 测试在哪个主题文件里: 读各文件的原文, 不编译
	var only := _only_test()
	if not only.is_empty():
		for name in only:   # -- --only=_test_a,_test_b: 依次只跑这几个
			print("=== only %s ===" % name)
			await _run_test(name)   # 名字写错了 / 它所在的文件编译不过: _run_test 报出来接着跑下一个
		_print_timings()
		_finish()
		return
	for group in SUITE:
		print("=== %s ===" % group[0])
		for i in range(1, group.size()):
			await _run_test(group[i])
	_print_timings()
	_finish()


## tests/topics/ 里每个文件定义了哪些测试: {测试名: 路径}。读的是原文里顶格的 func _test_ 行(不编译), 所以哪个文件写坏了也要等到真用它的时候才报
func _index_topics() -> Dictionary:
	var where: Dictionary = {}
	for file in DirAccess.get_files_at(TOPICS_DIR):
		if not file.ends_with(".gd"):
			continue
		var path := TOPICS_DIR + "/" + file
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if not line.begins_with("func _test_"):
				continue
			var name := line.substr(5, line.find("(") - 5)
			if not name.is_valid_identifier():
				continue
			if where.has(name):
				push_error("测试 %s 在 %s 和 %s 里定义了两遍" % [name, where[name], path])
			where[name] = path
	return where

## 跑 path 这个主题文件里的测试的实例: 这个进程第一次用到它才 load(别的主题写坏了不连累这里), 实例挂在场景树里。
## 文件编译不过的返回 null(引擎已经报了; 记下来, 后面不再试)
func _topic_of(path: String) -> Harness:
	if not _topics.has(path):
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			_topics[path] = null
		else:
			var node: Harness = script.new()
			add_child(node)
			_topics[path] = node
	return _topics[path]

## 跑一个测试, 记下它用了几秒(-- --timing 的时候末尾打出来: tools/run_tests.py 下一次按这些数分给各个进程)。
## 有追踪器的时候(拷出来的那一份工程里): 这个测试跑的时候进过哪些函数, 跑完打一行 TRACE——tools/test_map.py 按它记"哪个测试依赖哪些函数"
## 检查的项数记在那个主题实例身上(_check 是它继承来的), 跑完并到这里的总数里。
## 名字写错了 / 它所在的文件编译不过: 记一项失败、接着跑下一个(不记的话退出码是 0, 干等着也不知道)
func _run_test(name: String) -> void:
	var path: String = _where.get(name, "")
	if path.is_empty():
		_checks += 1
		_failures += 1
		print("  FAIL  %s: 没有这个测试(次序看 tools/run_tests.py --list)" % name)
		return
	var owner := _topic_of(path)
	if owner == null:
		_checks += 1
		_failures += 1
		print("  FAIL  %s: %s 编译不过" % [name, path])
		return
	var t0 := Time.get_ticks_usec()
	if _trace != null:
		_trace.begin()
	await owner.call(name)
	_times.append([name, (Time.get_ticks_usec() - t0) / 1000000.0])
	_checks += owner._checks
	_failures += owner._failures
	owner._checks = 0
	owner._failures = 0
	if _trace != null:
		_trace.dump(name)

## 各张表先按真的配置读一遍。整套按次序跑的时候, 排在前面的测试早就把它们读进来了; --only 单独跑的那一个、并行跑的时候
## 每个进程排头的那一个是进程里的第一个: 先把某张表换成探针再生成场景的测试(掉落 / 怪物的走位那些), 不预热的话
## MonsterDB / WorldDB / SkillDB 要到那时才第一次读、对着探针表校验, 报一片没用处的警告(单独跑 _test_drops_ground 是 52 条、
## _test_ai_posts 是 356 条)。次序同重读配置的那一条(被问到的先读); 新加一张表在这儿补一行
func _warm_up() -> void:
	for db in [CharacterDB, ItemDB, GearDB, AilmentDB, MonsterDB, DropDB, SkillDB, JobDB, TraitDB, QuestDB, AchievementDB, WorldDB, TownDB, ShopDB,
			EventDB, BreakableDB, ObstacleDB, TrapDB, FxDB, AudioDB, VoiceDB, DigitDB, SkinDB]:
		db.ensure_loaded()

## -- --timing: 每个测试用了多久(测试名 + Tab + 秒), 打在汇总那一行的前面
func _print_timings() -> void:
	if not _flag_wanted("--timing"):
		return
	print("=== timings (s) ===")
	for t in _times:
		print("%s\t%.3f" % [t[0], t[1]])

## 命令行 -- --xxx 有没有带(用户参数, -- 之后的那一些)
func _flag_wanted(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()

## 命令行 -- --only=_test_xxx(几个用逗号隔开): 只跑这一个 / 这几个(开头 / 结尾的准备和收拾照旧, 调试的时候不用等整套跑完)。没写返回 []
func _only_test() -> PackedStringArray:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return PackedStringArray(arg.trim_prefix("--only=").split(",", false))
	return PackedStringArray()

## 清掉记着窗口位置的设置文件(和测试的存档一样是测试自己的文件)
func _wipe_window_layout() -> void:
	if FileAccess.file_exists(UiWindow.save_path):
		DirAccess.remove_absolute(UiWindow.save_path)

## 整套跑完(或者只跑的那一个跑完): 收拾测试动过的文件, 写最后一行, 退出码 0 / 1
func _finish() -> void:
	SaveDB.erase()
	_wipe_window_layout()
	Settings.reset_options()
	Settings.reset_keys()
	Settings._reset()
	_wipe_options()
	# 声音都停掉, 等音频线程把停掉的几个收走再退(还在响 / 刚停就退, 退出时会报音频对象泄漏); 走在总结那一行的前面, 日志的末行还是它
	await Sound.silence(get_tree())
	print("=== %d checks, %d failures ===" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
