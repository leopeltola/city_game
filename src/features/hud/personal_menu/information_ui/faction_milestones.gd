extends RefCounted
## Display copy by minimum trust. Gameplay systems enforce their own rules.
const PERKS := {
	PlayerData.MAFIA: {
		40: ["10% off at the weapon shop"],
		65: ["Hire thugs"],
	},
	PlayerData.BANKERS: {
		PlayerData.TRUST_MIN: ["Standard bank fees"],
		10: ["Reduced bank fees"],
		35: ["Open a safe deposit box", "Free transfers"],
		60: ["Priority loan approval"],
		85: ["Assault goes straight to bounty"],
	},
}


static func for_faction(faction: StringName) -> Dictionary:
	var groups := {}
	if faction == PlayerData.MAFIA:
		groups[PlayerData.TRUST_MIN] = ["No loans"]
		for threshold in MafiaLoans.LIMITS:
			groups[threshold] = ["Loan limit " + MoneyManager.euros(MafiaLoans.LIMITS[threshold])]
	var perks: Dictionary = PERKS.get(faction, {})
	for threshold in perks:
		if not groups.has(threshold):
			groups[threshold] = []
		groups[threshold].append_array(perks[threshold])
	if not groups.has(PlayerData.TRUST_MIN):
		groups[PlayerData.TRUST_MIN] = []
	groups.sort()
	return groups
