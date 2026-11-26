extends RefCounted

const STEP := 0.12
const DAY_LENGTH := 96.0
const SEASON_DAYS := 5
const HOME_CAPACITY := 4
const STORE_CAPACITY := 64
const TENT_STORE_CAPACITY := 24
const IMMIGRATION_THRESHOLD := 65
const FIRST_HOUSE_COST := {"logs": 5, "stone": 3}
const HOUSE_COST := {"logs": 5, "planks": 3, "stone": 2}
# Each area has a nearby clearing and a reserve beyond the village's building plots.
const GATHER_AREAS := [
	{"kind":"logs", "plots":[Vector2(-10,-5),Vector2(-10,-10),Vector2(0,-15)], "capacity":36, "daily":6, "target":12, "seconds":4.0, "action":"Hogger trær"},
	{"kind":"stone", "plots":[Vector2(0,-5),Vector2(-10,5),Vector2(-10,-15)], "capacity":30, "daily":4, "target":8, "seconds":4.4, "action":"Samler stein"},
	{"kind":"fruit", "plots":[Vector2(-5,5),Vector2(5,5),Vector2(-5,15)], "capacity":24, "daily":8, "target":8, "seconds":3.2, "action":"Sanker bær"}
]
const GATHER_FOCI := ["auto", "logs", "stone", "fruit"]
const CAMP_SPOTS := [Vector2(-1.65, 1.48), Vector2(-0.60, 1.87), Vector2(0.64, 1.77), Vector2(1.52, 0.90)]
const SEASONS := ["Vår", "Sommer", "Høst", "Vinter"]
const FOOD := ["fish", "fruit", "bread"]
const SAVE_PATH := "user://lindehavn_v1.save"
const SPINE_X := 2.5
const RESOURCE_NAMES := {
	"logs": "Tømmer", "planks": "Planker", "firewood": "Ved",
	"grain": "Korn", "flour": "Mel", "bread": "Brød", "ale": "Øl",
	"stone": "Stein", "ore": "Jernmalm", "iron": "Jern", "tools": "Verktøy",
	"wool": "Ull", "clothes": "Klær", "fish": "Fisk", "fruit": "Frukt og bær"
}
const FAMILY_NAMES := [
	"Furu", "Lind", "Berg", "Dahl", "Mo", "Eik", "Lund", "Solberg",
	"Holm", "Bakke", "Sæter", "Tveit", "Haugen", "Strand", "Vik", "Li"
]

var buildings: Array = []
var citizens: Array = []
var stock: Dictionary = {}
var day := 1
var happiness := 78
var households: Array = []
var catalog: Dictionary
var latest_event := ""
var revision := 0
var gather_focus := "auto"
var _gather_sites: Array[Dictionary] = []
var _by_id: Dictionary = {}
var _families: Dictionary = {}
var _clock := 0.0
var _remainder := 0.0
var _next_building := 1
var _next_citizen := 1


func _init() -> void:
	catalog = {
		"tent": _entry("Nybyggertelt", "Leir", {}, {}, {}, 0, 0, "Et midlertidig hjem for de fire nybyggerne. Provianten ligger her til et lagerhus står klart. Teltet pakkes sammen når gruppen både har hus og lager."),
		"house": _entry("Stuehus", "Byliv", HOUSE_COST, {}, {}, 0, 0, "Et hjem for fire. Familien henter mat, klær og ved på lageret."),
		"storehouse": _entry("Lagerhus", "Byliv", {"logs": 8, "planks": 5, "stone": 4}, {}, {}, 0, 0, "Rommer 64 av hver vare. Et lager nær arbeidsplassene korter ned transporten."),
		"well": _entry("Brønn", "Byliv", {"logs": 2, "stone": 5}, {}, {}, 0, 0, "Gir gode vannforhold i en krets rundt brønnen."),
		"tavern": _entry("Vertshus", "Byliv", {"planks": 6, "stone": 4}, {"ale": 1}, {}, 1, 8, "Skjenker øl og sørger for underholdning for familiene i nærheten."),
		"woodcutter": _entry("Tømmerhogger", "Råstoff", {"logs": 4, "stone": 2}, {}, {"logs": 6}, 1, 11, "Hogger og kvister stokker. Tømmer går til bygninger, planker og fyringsved."),
		"woodpile": _entry("Vedkløyver", "Håndverk", {"logs": 3, "stone": 2}, {"logs": 2}, {"firewood": 8}, 1, 8, "Kløyver tømmer til fyringsved for hus, bakerovn og smelteovn."),
		"sawmill": _entry("Sagbruk", "Håndverk", {"logs": 6, "stone": 3}, {"logs": 3}, {"planks": 6}, 1, 10, "Sager tømmer til byggeplanker."),
		"farm": _entry("Kornåker", "Mat og drikke", {"logs": 4, "stone": 1}, {}, {"grain": 6}, 1, 13, "Dyrker korn til mølle og bryggeri. Vinteren gir langsommere avling."),
		"mill": _entry("Vindmølle", "Mat og drikke", {"logs": 6, "planks": 5, "stone": 4}, {"grain": 3}, {"flour": 5}, 1, 11, "Maler kornet til mel for bakeren."),
		"bakery": _entry("Bakeri", "Mat og drikke", {"planks": 5, "stone": 5}, {"flour": 3, "firewood": 1}, {"bread": 8}, 1, 10, "Baker brød av mel i en vedfyrt ovn."),
		"brewery": _entry("Bryggeri", "Mat og drikke", {"planks": 6, "stone": 3}, {"grain": 3, "firewood": 1}, {"ale": 5}, 1, 13, "Brygger øl av korn. Vertshuset henter ølet fra lageret."),
		"fishery": _entry("Fiskerbu", "Mat og drikke", {"logs": 4, "planks": 2}, {}, {"fish": 6}, 1, 12, "Forsyner familiene med fersk fisk gjennom hele året."),
		"orchard": _entry("Frukthage", "Mat og drikke", {"logs": 4, "stone": 1}, {}, {"fruit": 5}, 1, 13, "Gir epler fra vår til høst. Trærne hviler om vinteren."),
		"quarry": _entry("Steinbrudd", "Råstoff", {"logs": 5, "planks": 2}, {}, {"stone": 5}, 1, 14, "Bryter bygningsstein. Gode verktøy øker utbyttet."),
		"ironmine": _entry("Jerngruve", "Råstoff", {"logs": 6, "planks": 4, "stone": 3}, {}, {"ore": 5}, 1, 15, "Henter opp jernmalm. Gode verktøy øker utbyttet."),
		"smelter": _entry("Smeltehytte", "Håndverk", {"planks": 6, "stone": 7}, {"ore": 3, "firewood": 2}, {"iron": 3}, 1, 13, "Smelter jernmalm til jern med fyringsved."),
		"smithy": _entry("Smie", "Håndverk", {"planks": 6, "stone": 5}, {"iron": 2, "logs": 1}, {"tools": 3}, 1, 12, "Smir verktøy til steinbrudd og jerngruver."),
		"sheepfold": _entry("Sauegård", "Råstoff", {"logs": 6, "planks": 2}, {}, {"wool": 5}, 1, 15, "Holder sauer og leverer ull til skredderen."),
		"tailor": _entry("Skredder", "Håndverk", {"logs": 4, "planks": 4}, {"wool": 3}, {"clothes": 3}, 1, 11, "Syr ullklær til familiene. Ett klesskift varer i åtte dager.")
	}


func _entry(title: String, group: String, cost: Dictionary, inputs: Dictionary, outputs: Dictionary, slots: int, duration: float, description: String) -> Dictionary:
	return {"name": title, "category": group, "cost": cost, "inputs": inputs, "outputs": outputs,
		"workers": slots, "duration": duration, "description": description}


func new_game() -> void:
	buildings.clear()
	citizens.clear()
	households.clear()
	_by_id.clear()
	_families.clear()
	stock.clear()
	day = 1
	happiness = 78
	_clock = 0.0
	_remainder = 0.0
	_next_building = 1
	_next_citizen = 1
	for item in RESOURCE_NAMES:
		stock[item] = 0
	var camp := _add_building("tent", Vector2(-5, 0), true)
	_deposit(camp, {"firewood": 4, "fish": 2, "bread": 3})
	var family: Dictionary = _families[camp.id]
	family.pantry = {"fish": 2, "bread": 2, "firewood": 2}
	family.clothing_days = 5
	for i in HOME_CAPACITY:
		_add_citizen(camp)
	_assign_jobs()
	_setup_gather_sites({})
	gather_focus = "auto"
	_refresh_needs()
	latest_event = "Fire nybyggere har slått opp telt ved elven."
	revision += 1


func resource_name(key: String) -> String:
	return RESOURCE_NAMES.get(key, key.capitalize())


func get_catalog() -> Dictionary:
	var buildable := catalog.duplicate()
	buildable.erase("tent")
	return buildable


func get_gather_sites() -> Array[Dictionary]:
	return _gather_sites


func set_gather_focus(kind: String) -> void:
	if kind in GATHER_FOCI:
		gather_focus = kind


func _setup_gather_sites(remaining: Dictionary) -> void:
	_gather_sites.clear()
	for i in GATHER_AREAS.size():
		var area: Dictionary = GATHER_AREAS[i]
		_gather_sites.append({"id": i, "kind": area.kind, "pos": area.plots[0],
			"capacity": area.capacity, "amount": clampi(int(remaining.get(area.kind, area.capacity)),0,area.capacity)})
	_update_clearing_plots(false)
	_update_house_cost()


func _update_house_cost() -> void:
	var has_house := buildings.any(func(b): return b.type == "house")
	catalog.house.cost = HOUSE_COST if has_house else FIRST_HOUSE_COST


func _update_clearing_plots(redirect_workers := true) -> void:
	for site in _gather_sites:
		for point: Vector2 in GATHER_AREAS[site.id].plots:
			if buildings.any(func(b): return b.pos.distance_squared_to(point) < 13.0):
				continue
			if point != site.pos:
				site.pos = point
				if redirect_workers:
					for c in citizens:
						if c.get("gather_id",-1) == site.id and c.phase in ["gather_walk","gather_work","gather_replace"]:
							var phase := "gather_replace" if c.phase == "gather_replace" else "gather_walk"
							_walk_to_clearing(c, site, phase)
			break


func season_index() -> int:
	return floori(float(day - 1) / SEASON_DAYS) % 4


func day_fraction() -> float:
	return _clock / DAY_LENGTH


func get_summary() -> Dictionary:
	var jobs := 0
	var gatherers := 0
	var counts := {}
	for c in citizens:
		if c.job != 0:
			jobs += 1
		if c.phase in ["gather_walk","gather_work","gather_return"]:
			gatherers += 1
	for b in buildings:
		if b.active:
			counts[b.type] = int(counts.get(b.type, 0)) + 1
	var food := _food_total(stock)
	var beds := int(counts.get("house", 0)) * HOME_CAPACITY
	var camp_people := 0
	for family in households:
		if _by_id[family.id].type == "tent":
			camp_people += int(family.members)
	return {"day": day, "season": SEASONS[season_index()], "year": 1 + floori(float(day - 1) / (4 * SEASON_DAYS)),
		"population": citizens.size(), "households": households.size(), "workers": jobs, "gatherers":gatherers,
		"free_beds": beds - (citizens.size() - camp_people), "housing_capacity": beds,
		"immigration_threshold": IMMIGRATION_THRESHOLD, "camp_population": camp_people,
		"unemployed": citizens.size() - jobs, "happiness": happiness, "food": food,
		"firewood": stock.get("firewood", 0), "clothes": stock.get("clothes", 0),
		"food_days": float(food) / maxi(1, citizens.size()), "stock": stock, "buildings": counts}


func get_households() -> Array:
	return households


func inspect_building(id: int) -> Dictionary:
	if not _by_id.has(id):
		return {}
	var b: Dictionary = _by_id[id]
	var result := b.duplicate()
	var definition: Dictionary = catalog[b.type]
	result.merge(definition, false)
	result.workers = b.staff
	result.capacity = definition.workers
	if _families.has(id):
		result.household = _families[id]
	return result


func can_build(kind: String, pos: Vector2) -> String:
	if kind == "tent":
		return "Nybyggerteltet følger med de første nybyggerne."
	if not catalog.has(kind):
		return "Ukjent bygning."
	if not pos.is_finite():
		return "Velg en ledig tomt."
	for b in buildings:
		if maxf(absf(b.pos.x - pos.x), absf(b.pos.y - pos.y)) < 3.8:
			return "Denne tomten er opptatt."
	var missing := PackedStringArray()
	var cost: Dictionary = catalog[kind].cost
	for item in cost:
		var shortfall := int(cost[item]) - int(stock.get(item, 0))
		if shortfall > 0:
			missing.append("%d %s" % [shortfall, resource_name(item).to_lower()])
	if not missing.is_empty():
		return "Mangler " + ", ".join(missing) + "."
	return ""


func build(kind: String, pos: Vector2) -> String:
	var reason := can_build(kind, pos)
	if not reason.is_empty():
		return reason
	var cost: Dictionary = catalog[kind].cost.duplicate()
	for warehouse in _stores_by_distance(pos):
		for item in cost:
			var amount := mini(int(cost[item]), int(warehouse.buffer.get(item, 0)))
			if amount > 0:
				_take(warehouse, {item: amount})
				cost[item] -= amount
	_add_building(kind, pos, false)
	_update_clearing_plots()
	if kind == "house":
		_update_house_cost()
	latest_event = "Grunnarbeidet for %s er i gang." % String(catalog[kind].name).to_lower()
	_assign_jobs()
	revision += 1
	return ""


func set_enabled(id: int, enabled: bool) -> void:
	if not _by_id.has(id):
		return
	var b: Dictionary = _by_id[id]
	if not b.active or int(catalog[b.type].workers) == 0:
		return
	b.enabled = enabled
	b.status = "Venter på arbeider" if enabled else "Arbeidet er stanset"
	_assign_jobs()
	if b.type == "tavern":
		_refresh_needs()
	revision += 1


func _add_building(kind: String, pos: Vector2, ready: bool) -> Dictionary:
	var b := {"id": _next_building, "type": kind, "pos": pos, "active": ready, "enabled": true,
		"progress": 1.0 if ready else 0.0, "status": "I drift" if ready else "Venter på byggmester",
		"staff": 0, "buffer": {}, "service": 0.0, "tool_uses": 0}
	_next_building += 1
	buildings.append(b)
	_by_id[b.id] = b
	if kind in ["house", "tent"] and ready:
		_add_family(b)
	return b


func _add_family(home: Dictionary) -> void:
	var n := households.size()
	var surname: String = FAMILY_NAMES[n % FAMILY_NAMES.size()]
	if n >= FAMILY_NAMES.size():
		surname += " " + str(1 + floori(float(n) / FAMILY_NAMES.size()))
	var family := {"id": home.id, "name": "Familien " + surname, "members": 0,
		"runner": 0, "pantry": {}, "happiness": 78, "needs": {}, "clothing_days": 0,
		"meal_score": 100, "warmth_score": 100, "diet": [FOOD.duplicate(), FOOD.duplicate()]}
	households.append(family)
	_families[home.id] = family


func _add_citizen(home: Dictionary) -> void:
	var family: Dictionary = _families[home.id]
	var offset := Vector2(((_next_citizen % 5) - 2) * 0.19, 0.12 * (_next_citizen % 3))
	var c := {"id": _next_citizen, "home": home.id, "job": 0, "pos": _door(home) + offset,
		"activity": "Hjemme", "carry": {}, "phase": "idle", "route": [], "site": 0,
		"store": 0, "timer": 0.19 * (_next_citizen % 7), "errands": 0}
	if home.type == "tent":
		c.pos = home.pos + CAMP_SPOTS[(_next_citizen - 1) % CAMP_SPOTS.size()]
	else:
		c.pos = Vector2(-14.0, 2.5)
		_walk(c, home, "stroll", "Flytter inn")
	_next_citizen += 1
	citizens.append(c)
	family.members += 1
	if family.runner == 0:
		family.runner = c.id


func _assign_jobs() -> void:
	var slots := {}
	for b in buildings:
		b.staff = 0
		slots[b.id] = (int(catalog[b.type].workers) if b.enabled else 0) if b.active else 1
	var free: Array = []
	for c in citizens:
		if c.job == 0 or int(slots.get(c.job, 0)) == 0:
			c.job = 0
			free.append(c)
		else:
			slots[c.job] -= 1
			_by_id[c.job].staff += 1
	for b in buildings:
		if b.active or slots[b.id] <= 0:
			continue
		if free.is_empty():
			for i in range(citizens.size() - 1, -1, -1):
				var candidate: Dictionary = citizens[i]
				if candidate.job != 0 and _by_id[candidate.job].active:
					_by_id[candidate.job].staff -= 1
					slots[candidate.job] += 1
					candidate.job = 0
					free.append(candidate)
					break
		_fill_slot(b, free, slots)
	for b in buildings:
		if b.active and b.enabled and int(slots[b.id]) > 0:
			_fill_slot(b, free, slots)
		if b.active and int(catalog[b.type].workers) > 0 and b.enabled and b.staff == 0:
			b.status = "Trenger arbeider"


func _fill_slot(b: Dictionary, free: Array, slots: Dictionary) -> void:
	if free.is_empty():
		return
	var best := 0
	var best_distance := INF
	for i in free.size():
		var person: Dictionary = free[i]
		var distance: float = person.pos.distance_squared_to(b.pos)
		if _families[person.home].runner == person.id:
			distance += 1600.0
		if distance < best_distance:
			best_distance = distance
			best = i
	var worker: Dictionary = free.pop_at(best)
	if worker.phase in ["gather_walk","gather_work"]:
		worker.route.clear()
		_wait(worker, 0.0, "På vei til ny oppgave")
	worker.job = b.id
	b.staff += 1
	slots[b.id] -= 1


func _stores_by_distance(point: Vector2) -> Array:
	var result: Array = []
	var camp := {}
	for b in buildings:
		if b.active and b.type == "storehouse":
			result.append(b)
		elif b.type == "tent":
			camp = b
	if result.is_empty() and not camp.is_empty():
		result.append(camp)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return point.distance_squared_to(a.pos) < point.distance_squared_to(b.pos))
	return result


func _door(b: Dictionary) -> Vector2:
	return b.pos + Vector2(0.0, 1.55)


func road_segments() -> Array:
	if buildings.size() == 1 and buildings[0].type == "tent":
		return []
	var rows := {}
	var segments: Array = []
	var low := INF
	var high := -INF
	for b in buildings:
		var door := _door(b)
		var street := Vector2(door.x, b.pos.y + 2.5)
		segments.append([door, street])
		var extent: Vector2 = rows.get(street.y, Vector2(SPINE_X, SPINE_X))
		rows[street.y] = Vector2(minf(extent.x, street.x), maxf(extent.y, street.x))
		low = minf(low, street.y)
		high = maxf(high, street.y)
	for z in rows:
		var extent: Vector2 = rows[z]
		if extent.y > extent.x:
			segments.append([Vector2(extent.x, z), Vector2(extent.y, z)])
	if high > low:
		segments.append([Vector2(SPINE_X, low), Vector2(SPINE_X, high)])
	return segments


func _walk(c: Dictionary, b: Dictionary, phase: String, activity: String) -> void:
	var start: Vector2 = c.pos
	var finish := _door(b)
	c.route = []
	if phase == "stroll" and b.type == "tent" and start.distance_to(b.pos) < 3.1:
		# Stagger rests around the entrance; every founder has their own space.
		var corner := (int(c.id) - 1) % CAMP_SPOTS.size()
		finish = b.pos + CAMP_SPOTS[corner]
		finish.y += 0.45 * (int(c.errands) % 2)
		_append_point(c.route, finish, start)
	elif start.distance_to(finish) > 0.22:
		var start_row := floorf((start.y + 0.04) / 5.0) * 5.0 + 2.5
		var end_row: float = b.pos.y + 2.5
		var lane := (int(c.id) % 5 - 2) * 0.065
		_append_point(c.route, Vector2(start.x, start_row + lane), start)
		if absf(start_row - end_row) > 0.4:
			_append_point(c.route, Vector2(SPINE_X + lane, start_row + lane), start)
			_append_point(c.route, Vector2(SPINE_X + lane, end_row + lane), start)
		_append_point(c.route, Vector2(finish.x + lane, end_row + lane), start)
		_append_point(c.route, finish, start)
	c.phase = phase
	c.activity = activity


func _append_point(route: Array, point: Vector2, start: Vector2) -> void:
	var previous: Vector2 = start if route.is_empty() else route.back()
	if previous.distance_to(point) > 0.03:
		route.append(point)


func _deposit(warehouse: Dictionary, bundle: Dictionary) -> void:
	for item in bundle:
		warehouse.buffer[item] = int(warehouse.buffer.get(item, 0)) + int(bundle[item])
		stock[item] = int(stock.get(item, 0)) + int(bundle[item])


func _take(warehouse: Dictionary, bundle: Dictionary) -> void:
	for item in bundle:
		warehouse.buffer[item] -= int(bundle[item])
		stock[item] -= int(bundle[item])


func _has_all(inventory: Dictionary, bundle: Dictionary) -> bool:
	for item in bundle:
		if int(inventory.get(item, 0)) < int(bundle[item]):
			return false
	return true


func _available_items(request: Dictionary, inventory: Dictionary) -> Dictionary:
	var bundle := {}
	for item in request:
		var quantity := mini(int(request[item]), int(inventory.get(item, 0)))
		if quantity > 0:
			bundle[item] = quantity
	return bundle


func _pickup_store(point: Vector2, request: Dictionary) -> Dictionary:
	var nearest_partial := {}
	for warehouse in _stores_by_distance(point):
		if _has_all(warehouse.buffer, request):
			return warehouse
		if nearest_partial.is_empty() and not _available_items(request, warehouse.buffer).is_empty():
			nearest_partial = warehouse
	return nearest_partial


func _receiving_store(point: Vector2, cargo: Dictionary, partial := false) -> Dictionary:
	var nearest_partial := {}
	for warehouse in _stores_by_distance(point):
		if _room_for_cargo(warehouse, cargo):
			return warehouse
		if partial and nearest_partial.is_empty() and not _unloadable(warehouse, cargo).is_empty():
			nearest_partial = warehouse
	return nearest_partial


func _unloadable(warehouse: Dictionary, cargo: Dictionary) -> Dictionary:
	var bundle := {}
	for item in cargo:
		var free_space := _store_capacity(warehouse) - int(warehouse.buffer.get(item, 0))
		var accepted := mini(int(cargo[item]), free_space)
		if accepted > 0:
			bundle[item] = accepted
	return bundle


func _food_total(inventory: Dictionary) -> int:
	var total := 0
	for item in FOOD:
		total += int(inventory.get(item, 0))
	return total


func _heating_need() -> int:
	return [2, 1, 2, 4][season_index()]


func _supply_plan(family: Dictionary, inventory: Dictionary) -> Dictionary:
	var plan := {}
	var pantry: Dictionary = family.pantry
	var wood := clampi(2 * _heating_need() - int(pantry.get("firewood", 0)), 0, int(inventory.get("firewood", 0)))
	if wood > 0:
		plan.firewood = wood
	if family.clothing_days < 2 and int(pantry.get("clothes", 0)) == 0 and int(inventory.get("clothes", 0)) > 0:
		plan.clothes = 1
	var needed := mini(int(family.members) * 2 - _food_total(pantry), 12 - wood)
	for n in maxi(0, needed):
		var choice := ""
		var smallest := 100000
		for i in FOOD.size():
			var item: String = FOOD[(i + family.id) % FOOD.size()]
			var picked := int(plan.get(item, 0))
			var amount := int(pantry.get(item, 0)) + picked
			if picked < int(inventory.get(item, 0)) and amount < smallest:
				smallest = amount
				choice = item
		if choice.is_empty():
			break
		plan[choice] = int(plan.get(choice, 0)) + 1
	return plan


func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_remainder += minf(delta, 6.0)
	while _remainder >= STEP:
		_remainder -= STEP
		_clock += STEP
		for b in buildings:
			if b.service > 0:
				b.service = maxf(0.0, b.service - STEP)
		for c in citizens:
			_update_person(c)
		if _clock >= DAY_LENGTH:
			_clock -= DAY_LENGTH
			_new_day()


func _update_person(c: Dictionary) -> void:
	if not c.route.is_empty():
		var remaining: float = STEP * (2.65 + 0.13 * (int(c.id) % 5))
		while remaining > 0 and not c.route.is_empty():
			var target: Vector2 = c.route[0]
			var distance: float = c.pos.distance_to(target)
			c.pos = c.pos.move_toward(target, remaining)
			if remaining + 0.0001 < distance:
				break
			c.route.pop_front()
			remaining -= distance
		if not c.route.is_empty():
			return
	if c.phase == "idle":
		c.timer -= STEP
		if c.timer <= 0:
			_plan(c)
		return
	if c.phase in ["working", "constructing", "await_space", "gather_work"]:
		c.timer -= STEP
		if c.phase == "constructing":
			var site: Dictionary = _by_id[c.site]
			site.progress = clampf(1.0 - c.timer / 9.0, 0.0, 1.0)
		if c.timer > 0:
			return
	_arrive(c)


func _wait(c: Dictionary, seconds: float, activity: String) -> void:
	c.timer = seconds
	c.phase = "idle"
	c.activity = activity


func _plan(c: Dictionary) -> void:
	var family: Dictionary = _families[c.home]
	if family.runner == c.id:
		var shopping := _supply_plan(family, stock)
		if not shopping.is_empty():
			var warehouse := _pickup_store(_by_id[c.home].pos, shopping)
			if not warehouse.is_empty():
				c.store = warehouse.id
				_walk(c, warehouse, "supply", "Henter husholdningsvarer")
				return
	if c.job != 0:
		var site: Dictionary = _by_id[c.job]
		c.site = site.id
		if not site.active:
			_walk(c, site, "build", "På vei til byggeplassen")
			return
		var recipe: Dictionary = catalog[site.type]
		if not site.buffer.is_empty():
			if _receiving_store(site.pos, site.buffer, true).is_empty():
				site.status = "Lageret er fullt"
				_wait(c, 3.5, "Venter på lagerplass")
			else:
				site.status = "Henter varer fra arbeidsplassen"
				_walk(c, site, "collect_surplus", site.status)
			return
		if not recipe.outputs.is_empty() and _receiving_store(site.pos, recipe.outputs).is_empty():
			site.status = "Lageret er fullt"
			_wait(c, 3.5, "Venter på lagerplass")
			return
		if site.type == "orchard" and season_index() == 3:
			site.status = "Vinterhvile"
			_wait(c, 3.5, "Steller frukttrærne")
			return
		if site.type == "tavern" and site.service > DAY_LENGTH * 0.42:
			site.status = "Skjenker øl"
			_wait(c, 3.5, "Tar imot gjester")
			return
		_continue_work_trip(c, site)
		return
	if _start_gather_trip(c):
		return
	var destinations: Array = [_by_id[c.home]]
	for b in buildings:
		if b.active and b.type in ["well", "storehouse", "tavern"]:
			destinations.append(b)
	c.errands += 1
	var destination: Dictionary = destinations[(int(c.id) + int(c.errands)) % destinations.size()]
	_walk(c, destination, "stroll", "Går gjennom byen")


func _start_gather_trip(c: Dictionary) -> bool:
	# Count other settlers' expected loads so the camp naturally splits work.
	var committed := {}
	for other in citizens:
		if other.phase in ["gather_walk","gather_work","gather_return"]:
			var kind: String = _gather_sites[other.gather_id].kind
			committed[kind] = int(committed.get(kind,0)) + (int(other.carry[kind]) if other.phase=="gather_return" else 2)
	var best := {}
	var best_score := INF
	for site in _gather_sites:
		var kind: String = site.kind
		var pending := int(committed.get(kind,0))
		if site.amount <= 0 or _receiving_store(c.pos,{kind:1}).is_empty():
			continue
		var score := float(stock[kind] + pending) / float(GATHER_AREAS[site.id].target)
		if kind == gather_focus:
			score -= 100.0
		if score < best_score:
			best_score = score
			best = site
	if best.is_empty():
		return false
	c.gather_id = best.id
	_walk_to_clearing(c,best,"gather_walk")
	return true


func _walk_to_clearing(c: Dictionary, site: Dictionary, phase: String) -> void:
	# Approach the near edge of the resource instead of standing inside its mesh.
	var offset := Vector2(-0.58 + 0.36*(int(c.id)%4), 1.12)
	var activity := "Tilbake til funnstedet" if phase=="gather_replace" else str(["På vei til skogen","På vei til steinene","På vei til bærkrattet"][site.id])
	_field_walk(c,site.pos+offset,site.pos.y+2.5,phase,activity)


func _field_walk(c: Dictionary, finish: Vector2, end_row: float, phase: String, activity: String) -> void:
	var start: Vector2 = c.pos
	var start_row := snappedf(start.y-2.5,5.0)+2.5
	var edge_x := snappedf((start.x+finish.x)*0.5-2.5,5.0)+2.5
	c.route = []
	_append_point(c.route,Vector2(start.x,start_row),start)
	if absf(start_row-end_row)>0.1:
		_append_point(c.route,Vector2(edge_x,start_row),start)
		_append_point(c.route,Vector2(edge_x,end_row),start)
	_append_point(c.route,Vector2(finish.x,end_row),start)
	_append_point(c.route,finish,start)
	c.phase = phase
	c.activity = activity


func _return_gather_load(c: Dictionary) -> void:
	var warehouse := _receiving_store(c.pos,c.carry,true)
	if warehouse.is_empty():
		_walk_to_clearing(c,_gather_sites[c.gather_id],"gather_replace")
		return
	c.store = warehouse.id
	_field_walk(c,_door(warehouse),warehouse.pos.y+2.5,"gather_return","Bærer bærene tilbake" if _gather_sites[c.gather_id].kind=="fruit" else "Bærer materialer tilbake")


func _outstanding_inputs(site: Dictionary, cargo: Dictionary) -> Dictionary:
	var required: Dictionary = catalog[site.type].inputs
	if site.type in ["ironmine", "quarry"] and site.tool_uses <= 0 and stock.tools > 0:
		required = {"tools": 1}
	var outstanding := {}
	for item in required:
		var amount := int(required[item]) - int(cargo.get(item, 0))
		if amount > 0:
			outstanding[item] = amount
	return outstanding


func _continue_work_trip(c: Dictionary, site: Dictionary) -> void:
	var request := _outstanding_inputs(site, c.carry)
	if request.is_empty():
		site.status = "På vei til arbeid"
		_walk(c, site, "start_work", "På vei til arbeid" if c.carry.is_empty() else "Bærer råvarer til arbeidsplassen")
		return
	if _has_all(stock, request):
		var warehouse := _pickup_store(c.pos, request)
		if not warehouse.is_empty():
			c.store = warehouse.id
			site.status = "Henter råvarer"
			_walk(c, warehouse, "ingredients", "Henter råvarer")
			return
	var missing := PackedStringArray()
	for item in request:
		if int(stock.get(item, 0)) < int(request[item]):
			missing.append(resource_name(item).to_lower())
	site.status = "Venter på " + ", ".join(missing)
	if c.carry.is_empty():
		_wait(c, 2.5, site.status)
	else:
		_send_to_store(c)


func _arrive(c: Dictionary) -> void:
	var family: Dictionary = _families[c.home]
	match c.phase:
		"gather_walk":
			var area: Dictionary = GATHER_AREAS[c.gather_id]
			c.phase = "gather_work"
			c.timer = area.seconds
			c.activity = area.action
		"gather_work":
			var site: Dictionary = _gather_sites[c.gather_id]
			var quantity := mini(2,int(site.amount))
			if quantity == 0:
				_wait(c,0.4,"Ser etter et nytt funnsted")
				return
			site.amount -= quantity
			c.carry = {site.kind:quantity}
			_return_gather_load(c)
		"gather_return":
			var warehouse: Dictionary = _by_id[c.store]
			var accepted := _unloadable(warehouse,c.carry)
			_deposit(warehouse,accepted)
			var item: String = _gather_sites[c.gather_id].kind
			var left := int(c.carry[item])-int(accepted.get(item,0))
			if left > 0:
				c.carry[item] = left
				_return_gather_load(c)
			else:
				c.carry = {}
				_wait(c,0.5,"Har levert til teltet" if warehouse.type=="tent" else "Har levert til lageret")
		"gather_replace":
			var site: Dictionary = _gather_sites[c.gather_id]
			site.amount = mini(site.capacity,int(site.amount)+int(c.carry[site.kind]))
			c.carry = {}
			_wait(c,1.5,"Lageret er fullt")
		"supply":
			var warehouse: Dictionary = _by_id[c.store]
			c.carry = _available_items(_supply_plan(family, stock), warehouse.buffer)
			_take(warehouse, c.carry)
			_walk(c, _by_id[c.home], "home", "Bærer varer hjem")
		"home":
			for item in c.carry:
				family.pantry[item] = int(family.pantry.get(item, 0)) + int(c.carry[item])
			c.carry = {}
			_wait(c, 1.5, "Legger varer i spiskammeret")
		"ingredients":
			var warehouse: Dictionary = _by_id[c.store]
			var b: Dictionary = _by_id[c.site]
			if not b.enabled or c.job != c.site:
				if c.carry.is_empty():
					_wait(c, 1.0, "Venter på ny oppgave")
				else:
					_send_to_store(c)
				return
			var taken := _available_items(_outstanding_inputs(b, c.carry), warehouse.buffer)
			_take(warehouse, taken)
			for item in taken:
				c.carry[item] = int(c.carry.get(item, 0)) + int(taken[item])
			_continue_work_trip(c, b)
		"start_work":
			var b: Dictionary = _by_id[c.site]
			if not b.enabled or c.job != c.site:
				if not c.carry.is_empty():
					_send_to_store(c)
				else:
					_wait(c, 0.3, "Venter på ny oppgave")
				return
			if c.carry.has("tools"):
				b.tool_uses = 9
			c.carry = {}
			c.phase = "working"
			c.activity = "Arbeider"
			c.timer = float(catalog[b.type].duration) * (1.15 - 0.002 * happiness)
			if b.type == "farm" and season_index() == 3:
				c.timer *= 2.5
			b.status = "I produksjon"
		"working":
			var b: Dictionary = _by_id[c.site]
			c.carry = catalog[b.type].outputs.duplicate()
			if b.tool_uses > 0 and not c.carry.is_empty():
				var item: String = c.carry.keys()[0]
				c.carry[item] += 2
				b.tool_uses -= 1
			if b.type == "tavern":
				b.service = DAY_LENGTH * 1.3
				_refresh_needs()
			if not c.carry.is_empty():
				if b.enabled:
					b.status = "Leverer til lageret"
				_send_to_store(c)
			else:
				_wait(c, 0.5, "Ved arbeidsplassen")
		"deposit":
			var warehouse: Dictionary = _by_id[c.store]
			var accepted := _unloadable(warehouse, c.carry)
			_deposit(warehouse, accepted)
			for item in accepted:
				c.carry[item] -= int(accepted[item])
				if c.carry[item] == 0:
					c.carry.erase(item)
			if c.carry.is_empty():
				_wait(c, 0.6, "Losser på lageret")
			else:
				_send_to_store(c)
		"return_surplus":
			var site: Dictionary = _by_id[c.site]
			for item in c.carry:
				site.buffer[item] = int(site.buffer.get(item, 0)) + int(c.carry[item])
			c.carry = {}
			_wait(c, 0.6, "Setter varer på arbeidsplassen")
		"collect_surplus":
			var site: Dictionary = _by_id[c.site]
			if site.enabled and c.job == c.site and not site.buffer.is_empty():
				c.carry = site.buffer.duplicate()
				site.buffer.clear()
				_send_to_store(c)
			else:
				_wait(c, 0.6, "Venter på ny oppgave")
		"await_space":
			# Older saves may resume a carrier who was waiting at a full warehouse.
			_send_to_store(c)
		"build":
			var b: Dictionary = _by_id[c.site]
			if b.active or c.job != c.site:
				_wait(c, 0.5, "Venter på ny oppgave")
				return
			b.status = "Under oppføring"
			c.phase = "constructing"
			c.activity = "Tømrer"
			c.timer = 9.0 * (1.0 - float(b.progress))
		"constructing":
			var b: Dictionary = _by_id[c.site]
			b.active = true
			b.progress = 1.0
			b.status = "I drift"
			latest_event = "%s står ferdig." % catalog[b.type].name
			if b.type in ["house", "storehouse"]:
				_finish_settlement_building(b)
			_assign_jobs()
			_refresh_needs()
			revision += 1
			_wait(c, 0.6, "Fullførte byggearbeidet")
		"stroll":
			_wait(c, 4.0 + int(c.id) % 7, "Tar en hvil")


func _finish_settlement_building(completed: Dictionary) -> void:
	var camp := {}
	var has_warehouse := false
	for b in buildings:
		if b.type == "tent":
			camp = b
		elif b.type == "storehouse" and b.active:
			has_warehouse = true
	if completed.type == "house":
		if camp.is_empty() or not _families.has(camp.id):
			_add_family(completed)
		else:
			# Relocate the existing household, including pantry, clothing and jobs.
			var family: Dictionary = _families[camp.id]
			_families.erase(camp.id)
			family.id = completed.id
			_families[completed.id] = family
			for c in citizens:
				if c.home == camp.id:
					c.home = completed.id
					if c.phase in ["home", "stroll"]:
						_walk(c, completed, c.phase, "På vei til det nye hjemmet")
			camp.status = "Midlertidig varelager"
			latest_event = "Nybyggerne har flyttet inn i sitt første stuehus."
	if camp.is_empty():
		return
	if completed.type == "storehouse":
		# A newly completed warehouse is empty and can fit the entire camp stock.
		var supplies: Dictionary = camp.buffer.duplicate()
		_take(camp, supplies)
		_deposit(completed, supplies)
		for c in citizens:
			if c.store == camp.id:
				c.store = completed.id
				if c.phase == "gather_return":
					_return_gather_load(c)
				elif c.phase in ["deposit", "supply", "ingredients"]:
					_walk(c, completed, c.phase, c.activity)
	if has_warehouse and not _families.has(camp.id):
		buildings.erase(camp)
		_by_id.erase(camp.id)


func _send_to_store(c: Dictionary) -> void:
	var nearest := _receiving_store(c.pos, c.carry, true)
	if nearest.is_empty():
		_walk(c, _by_id[c.site], "return_surplus", "Bærer overskuddet tilbake")
		return
	c.store = nearest.id
	_walk(c, nearest, "deposit", "Frakter varer til lageret")


func _room_for_cargo(warehouse: Dictionary, cargo: Dictionary) -> bool:
	for item in cargo:
		if int(warehouse.buffer.get(item, 0)) + int(cargo[item]) > _store_capacity(warehouse):
			return false
	return true


func _store_capacity(warehouse: Dictionary) -> int:
	return TENT_STORE_CAPACITY if warehouse.type == "tent" else STORE_CAPACITY


func _new_day() -> void:
	day += 1
	for site in _gather_sites:
		if site.kind != "fruit" or season_index() != 3:
			site.amount = mini(site.capacity, int(site.amount) + int(GATHER_AREAS[site.id].daily))
	for family in households:
		if family.members <= 0:
			continue
		var pantry: Dictionary = family.pantry
		var menu: Array = []
		var portions := 0
		for n in family.members:
			for j in FOOD.size():
				var item: String = FOOD[(n + j + day + int(family.id)) % FOOD.size()]
				if int(pantry.get(item, 0)) > 0:
					pantry[item] -= 1
					if not menu.has(item):
						menu.append(item)
					portions += 1
					break
		family.diet.append(menu)
		while family.diet.size() > 2:
			family.diet.pop_front()
		family.meal_score = roundi(100.0 * portions / float(family.members))
		var fuel := mini(int(pantry.get("firewood", 0)), _heating_need())
		pantry.firewood = int(pantry.get("firewood", 0)) - fuel
		family.warmth_score = roundi(100.0 * fuel / _heating_need())
		family.clothing_days = maxi(0, family.clothing_days - 1)
		if family.clothing_days == 0 and int(pantry.get("clothes", 0)) > 0:
			pantry.clothes -= 1
			family.clothing_days = 8
	_refresh_needs()
	if happiness >= IMMIGRATION_THRESHOLD:
		for family in households:
			var home: Dictionary = _by_id[family.id]
			if home.type != "house" or not home.active or family.members >= HOME_CAPACITY:
				continue
			_add_citizen(home)
			latest_event = "En ny innbygger har flyttet inn hos %s." % String(family.name).to_lower()
			_assign_jobs()
			_refresh_needs()
			break
	revision += 1


func _refresh_needs() -> void:
	var total := 0
	var people := 0
	for family in households:
		var home: Dictionary = _by_id[family.id]
		var diet_types := {}
		for menu in family.diet:
			for item in menu:
				diet_types[item] = true
		var needs := {"food": family.meal_score, "variety": roundi(100.0 * diet_types.size() / FOOD.size()),
			"heat": family.warmth_score, "clothing": 100 if family.clothing_days > 0 else 0,
			"water": 0, "entertainment": 0}
		for b in buildings:
			if not b.active:
				continue
			var distance: float = b.pos.distance_to(home.pos)
			if b.type == "well":
				needs.water = maxi(needs.water, clampi(roundi(150 - distance * 5), 0, 100))
			if b.type == "tavern" and b.enabled and b.service > 0:
				needs.entertainment = maxi(needs.entertainment, clampi(roundi(145 - distance * 4), 0, 100))
		family.needs = needs
		family.happiness = roundi((31 * needs.food + 15 * needs.variety + 18 * needs.heat +
			13 * needs.clothing + 12 * needs.water + 11 * needs.entertainment) / 100.0)
		total += int(family.happiness) * int(family.members)
		people += int(family.members)
		home.status = "%d av %d plasser" % [family.members, HOME_CAPACITY]
	happiness = roundi(float(total) / maxi(1, people))


func save_game() -> bool:
	var remaining := {}
	for site in _gather_sites:
		remaining[site.kind] = site.amount
	var snapshot := {"version": 1, "buildings": buildings, "citizens": citizens, "households": households,
		"stock": stock, "day": day, "clock": _clock, "remainder": _remainder,
		"next_building": _next_building, "next_citizen": _next_citizen, "latest_event": latest_event,
		"gather_focus":gather_focus, "gather_remaining":remaining}
	# File writes in a web export sync to IndexedDB asynchronously. Commit the
	# same safe, object-free snapshot before returning to a player who may reload.
	if OS.has_feature("web"):
		var encoded := Marshalls.variant_to_base64(snapshot, false)
		var saved = JavaScriptBridge.eval("try { localStorage.setItem('lindehavn.save.v1','%s'); true } catch(e) { false }" % encoded, true)
		if saved == true:
			return true
	var file := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(snapshot)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return false
	var directory := DirAccess.open("user://")
	if directory == null:
		return false
	var target := SAVE_PATH.get_file()
	if directory.file_exists(target):
		if directory.file_exists(target + ".bak"):
			directory.remove(target + ".bak")
		if directory.rename(target, target + ".bak") != OK:
			return false
	if directory.rename(target + ".tmp", target) == OK:
		return true
	if directory.file_exists(target + ".bak"):
		directory.rename(target + ".bak", target)
	return false


func load_game() -> bool:
	if OS.has_feature("web"):
		var encoded = JavaScriptBridge.eval("try { localStorage.getItem('lindehavn.save.v1') } catch(e) { null }", true)
		if encoded is String and encoded.length() > 0:
			if _restore(Marshalls.base64_to_variant(encoded, false)):
				return true
	for path in [SAVE_PATH, SAVE_PATH + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		if _restore(file.get_var(false)):
			return true
	return false


func _restore(data: Variant) -> bool:
	if data is not Dictionary or data.get("version") != 1:
		return false
	if not data.has_all(["buildings", "citizens", "households", "stock", "day", "clock", "next_building", "next_citizen"]):
		return false
	if not _valid_snapshot(data):
		return false
	buildings = data.buildings
	citizens = data.citizens
	households = data.households
	stock = data.stock
	day = data.day
	_clock = data.clock
	_remainder = data.get("remainder", 0.0)
	_next_building = data.next_building
	_next_citizen = data.next_citizen
	latest_event = data.get("latest_event", "")
	_by_id.clear()
	_families.clear()
	for b in buildings:
		_by_id[b.id] = b
	for family in households:
		_families[family.id] = family
	gather_focus = data.get("gather_focus","auto")
	if gather_focus not in GATHER_FOCI:
		gather_focus = "auto"
	_setup_gather_sites(data.get("gather_remaining",{}))
	_refresh_needs()
	revision += 1
	return true


func _valid_snapshot(data: Dictionary) -> bool:
	if data.buildings is not Array or data.citizens is not Array or data.households is not Array or data.stock is not Dictionary:
		return false
	if data.get("gather_remaining",{}) is not Dictionary or data.get("gather_focus","auto") is not String:
		return false
	var ids := {}
	var homes := {}
	var has_store := false
	for b in data.buildings:
		if b is not Dictionary or not b.has_all(["id", "type", "pos", "active", "enabled", "buffer", "progress", "service", "tool_uses"]):
			return false
		if not catalog.has(b.type) or b.pos is not Vector2 or ids.has(b.id):
			return false
		ids[b.id] = b
		has_store = has_store or (b.type in ["storehouse", "tent"] and b.active)
	for family in data.households:
		if family is not Dictionary or not family.has_all(["id", "members", "runner", "pantry", "diet", "clothing_days", "meal_score", "warmth_score"]):
			return false
		if not ids.has(family.id) or ids[family.id].type not in ["house", "tent"]:
			return false
		homes[family.id] = true
	for c in data.citizens:
		if c is not Dictionary or not c.has_all(["home", "id", "job", "pos", "carry", "phase", "route", "timer", "site", "store", "errands"]):
			return false
		if not homes.has(c.home) or c.pos is not Vector2:
			return false
		for ref in [c.job, c.site, c.store]:
			if ref != 0 and not ids.has(ref):
				return false
		if c.phase in ["gather_walk","gather_work","gather_return","gather_replace"]:
			var index = c.get("gather_id",-1)
			if index is not int or index < 0 or index >= GATHER_AREAS.size():
				return false
			if c.phase in ["gather_return","gather_replace"] and int(c.carry.get(GATHER_AREAS[index].kind,0)) <= 0:
				return false
			if c.phase == "gather_return" and c.store == 0:
				return false
	return has_store and not homes.is_empty() and data.stock.has_all(RESOURCE_NAMES.keys())
