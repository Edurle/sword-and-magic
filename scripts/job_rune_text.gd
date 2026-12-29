class_name JobRuneText
extends RefCounted
## 技能页和符文页共享职业效果说明。试配使用当前职业状态和装备，绝不消费资源。

static func lines(r: Dictionary) -> PackedStringArray:
	var amount := int(r.amount)
	var benefit := ""
	var price := I18n.f("Each hit retains %d%% power.",[int(r.power)])
	match r.id:
		"rally":
			benefit = I18n.f("Outside Bloodthirst and Weakness, the final hit grants %d more Will.",[amount])
		"reckoning":
			benefit = I18n.f("Spend %s s of Bloodthirst to raise final hit power to %d%%.",[I18n.num(amount/1000.0,1),int(r.power)])
			price = I18n.t("Only with time to spare. Dusk cleaver takes priority.")
		"reprieve":
			benefit = I18n.f("Ignore Weakness slowdown. Final hit cuts Weakness by another %s s.",[I18n.num(amount/1000.0,2)])
		"nock":
			benefit = I18n.f("First unshielded hit grants %d extra Aim, once per cast.",[amount])
		"shortdraw":
			benefit = I18n.f("Base Aim cost drops to %d%% before legendary jewels.",[amount])
		"rebate":
			benefit = I18n.f("First unshielded hit refunds %d%% of Aim spent, once per cast.",[amount])
		"kiln":
			benefit = I18n.f("Gain %d extra Heat on release. Overheat still locks skills.",[amount])
		"vent":
			benefit = I18n.f("No Heat gain. Cool by up to %d on release outside Overheat.",[amount])
		"bank":
			benefit = I18n.f("Keep at least %d Heat after discharge or quenching.",[amount])
		"spectrum":
			benefit = I18n.t("Add the opposite of the first sigil if space remains. Fire ↔ Ice, Light ↔ Dark.")
		"cycle":
			benefit = I18n.t("On release, regain the first sigil consumed if space remains.")
		"primer":
			benefit = I18n.f("Burst with %d fewer sigil. Only consumed sigils shape the spell.",[amount])
	return PackedStringArray([benefit,price])

## 决定左右对照使用的资源单位。通用符文也列出同一招原有的回报。
static func resource(p: Player, def: SkillDef, id: String, comparison: String) -> String:
	var r := RuneDB.rule(id)
	match def.owner_class:
		"warrioress":
			if id == "reckoning":
				if WeaponRunes.can_trade(p,r,p.stars,p.stars.form_for(def.id)):
					return I18n.f("Bloodthirst −%s s",[I18n.num(r.amount/1000.0,1)])
				return I18n.t("Not triggered")
			var drive := WeaponRunes.drive(p,def,r)
			if id == "reprieve" or (comparison == "reprieve" and id != "rally"):
				return I18n.f("Weakness −%s s",[I18n.num(drive.get("recover",0.0),2)])
			if id == "rally" or comparison == "rally":
				return I18n.f("Will +%s",[I18n.num(drive.get("will",0))])
		"archer":
			var base := int(def.special.at(maxi(1,p.skills.rank(def.id))))
			var cost := WeaponRunes.cost(p,def,base,r)
			var refund := WeaponRunes.reward(r,cost)
			var gain := def.aim_gain + p.arts.value(def.id,"aim") + refund
			return I18n.f("Spend %d   ·   On hit +%d",[cost,gain])
		"steamwright":
			if not p.stars.legend("backfire").is_empty() and def.discharge:
				return I18n.t("Overheated")
			if def.quench or def.discharge:
				var left := p.arts.value(def.id,"restart") if def.quench else 0
				if def.quench:
					left += roundi(p.max_special*p.special_gauge().overheat.cool_to/100.0)
				if id == "bank":
					left = maxi(left,int(r.amount))
				return I18n.f("Heat left  %d",[mini(left,int(p.max_special))])
			if p.is_overheated():
				return I18n.t("Overheated")
			var spent := int(def.special.at(maxi(1,p.skills.rank(def.id))))
			var net := int(p.cast_gain(def,id))-spent
			if id == "vent":
				return I18n.f("Spend %d   ·   Vent ≤%d",[spent,int(r.amount)])
			return "%+d" % net
		"sorceress":
			if def.bursts_sigils:
				return I18n.f("Need %d   ·   Keep +%d",[ArtisanRunes.need(p,r),int(id == "cycle")])
			if def.spend_sigil:
				return I18n.f("Spend %d   ·   Keep +%d",[maxi(1,SigilRelics.draw_count(p,def)),int(id == "cycle")])
			if not def.elements.is_empty():
				var colors := PackedStringArray()
				for element in def.elements:
					colors.append(I18n.t(ItemDB.ELEMENT_NAMES[element - 1]))
				if not p.stars.legend("twins").is_empty():
					colors.append_array(colors.duplicate())
				if id == "spectrum":
					colors.append(I18n.t(ItemDB.ELEMENT_NAMES[ArtisanRunes.OPPOSITE[def.elements[0]] - 1]))
				var room := p.sigil_rules().max
				if room > 0:
					room -= p.sigil_count()
					if room <= 0:
						return I18n.t("Sigil slots full")
					colors = colors.slice(0,room)
				return " + ".join(colors)
	return "—"
