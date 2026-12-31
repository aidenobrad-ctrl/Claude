class_name Cheats
## Cheat codes, typed in Settings. Each can be used as often as you like.

const FLAT := {"wow3456": 20000}
const MAX_ALL := "free2121"       # tops the credits up to what is left to buy


## Tries a code. Returns {ok, text}: whether it worked, and what to tell the player.
static func enter(typed: String) -> Dictionary:
	# Phone keyboards like to add a capital at the start and a space at the end.
	var code := typed.replace(" ", "").to_lower()
	var gain := 0
	if code == MAX_ALL:
		var cost := Catalog.cost_to_max(Save.owned)
		if cost == 0:
			return {"ok": true, "text": "Every car is already maxed out"}
		gain = cost - Save.credits
		if gain <= 0:
			return {"ok": true, "text": "You already have enough to max every car"}
	elif FLAT.has(code):
		gain = FLAT[code]
	else:
		return {"ok": false, "text": "Type a code first" if code == "" else "That code does not work"}
	Save.credits += gain
	Save.save_game()
	Save.changed.emit()
	print("split second: code worked, +", gain)   # ci/smoke.sh looks for this
	return {"ok": true, "text": "+%s CR" % Ui.commas(gain) + ("   Enough to buy and max every car" if code == MAX_ALL else "")}
