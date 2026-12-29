class_name RelicText
extends RefCounted
## 详情和技能悬浮提示共用同一数值。最后一行保留给代价或限制。
static func description(id: String, rule: Dictionary) -> Array:
	var n := int(rule.percent)
	match id:
		"sundown":
			return [I18n.f("Bound strikes  +%d%%",[n]),
				I18n.t("In Bloodthirst, unleash a bound skill at once."),
				I18n.t("Its direct hits ignore the new Weakness penalty."),
				I18n.t("Forfeit all remaining Bloodthirst, even on a miss.")]
		"defiance":
			return [I18n.f("Weakness heavies  +%d%%",[n]),
				I18n.f("Spend %d%% of remaining Weakness per heavy.",[rule.spend]),
				I18n.t("Charged and aerial heavies both work."),
				I18n.t("Weakness still reduces final damage.")]
		"thirst":
			return [I18n.f("Bloodthirst  +%s s",[I18n.num(n/100.0,2)]),
				I18n.t("Release and hit with a heavy during Bloodthirst."),
				I18n.t("Once per swing, up to the original duration."),
				I18n.t("Lose Bloodthirst life steal.")]
		"volley":
			return [I18n.f("Triple shot  ·  %d%% each",[n]),
				I18n.t("Bind a shot with no base Aim cost to a star."),
				I18n.t("Each hit splits into three. Echo splits first."),
				I18n.f("Costs %d Aim. No extra Aim per hit.",[rule.cost])]
		"deadeye":
			return [I18n.f("Overdraw  +%d%% per step",[n]),
				I18n.t("Aim spenders drain the whole gauge."),
				I18n.f("One step per %d Aim above the base cost.",[rule.cost]),
				I18n.t("No bonus for a partial step. Excess is lost.")]
		"skyhunt":
			return [I18n.f("Aerial shots  +%d%%",[n]),
				I18n.t("Fire Twin Fangs downwards from the air."),
				I18n.t("Aerial shots cost no Aim."),
				I18n.f("Ground spenders cost +%d Aim, up to max.",[rule.cost])]
		"redline":
			return [I18n.f("Overheated shots  ·  %d%%",[n]),
				I18n.t("Use heat-free attacks during Overheat."),
				I18n.t("Vents keep their original effect."),
				I18n.f("Spend %s s. Must leave some Overheat.",[I18n.num(rule.burn_ms/1000.0,2)])]
		"condenser":
			return [I18n.f("Vent  ·  %s s per second",[I18n.num(n/100.0,2)]),
				I18n.t("Vent early to cut other attack cooldowns."),
				I18n.t("Only class attacks. Excludes both vents."),
				I18n.f("Vent attacks deal %d%% damage.",[rule.power])]
		"backfire":
			return [I18n.f("Pressure Cannon  ·  %d%%",[n]),
				I18n.t("Firing fills the furnace and triggers Overheat."),
				I18n.t("Follow with basics or vent immediately."),
				I18n.t("Original heat cost and Overheat lock still apply.")]
		"twins":
			return [I18n.t("Double sigils"),
				I18n.t("Each element grants one extra sigil on cast."),
				I18n.t("Original colors first. The cap does not change."),
				I18n.f("These skills cost +%d%% MP, even at the cap.",[n])]
		"archive":
			return [I18n.f("Burst power  ·  %d%%",[n]),
				I18n.t("Spend only the oldest sigils needed to burst."),
				I18n.t("Keep the rest with their remaining time."),
				I18n.t("Only spent colors count toward the weave.")]
		"prismink":
			return [I18n.f("Extra matching sigil  +%d%%",[n]),
				I18n.t("Single draws take all sigils of the chosen color."),
				I18n.t("Equipment can still select the newest color."),
				I18n.t("Other colors remain. No bonus for one sigil.")]
	return []

static func skill(p: Player, def: SkillDef, chart: StarBook) -> String:
	if def.type != SkillDef.Type.ATTACK or def.owner_class != chart.jewels.job:
		return ""
	for id: String in chart.jewels.sockets.values():
		if not RelicDB.catalog.has(id):
			continue
		var rule := chart.legend(id)
		if rule.is_empty():
			continue
		var applies := false
		match id:
			"sundown": applies = chart.form_for(def.id) != ""
			"volley": applies = chart.form_for(def.id) != "" and not def.costs_special()
			"deadeye": applies = def.costs_special()
			"skyhunt": applies = BowRelics.air_allowed(p,def) or def.costs_special()
			"redline": applies = SteamRelics.burn(chart,def) > 0
			"condenser": applies = def.quench
			"backfire": applies = def.discharge
			"twins": applies = not def.elements.is_empty()
			"archive": applies = def.bursts_sigils
			"prismink": applies = def.spend_sigil
		if applies:
			var lines := description(id,rule)
			var text: String = JewelDB.title(id)+"  ·  "+lines[0]
			if id in ["sundown","deadeye","condenser"]:
				text += "\n"+lines[1]
			elif id == "skyhunt" and def.id == rule.air_skill:
				text += "\n"+lines[1]
			return text
	return ""
