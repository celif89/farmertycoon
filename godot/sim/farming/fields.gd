class_name Fields
extends RefCounted
## Pole: zagony 8×8 m na działkach i łąki – odpowiednik src/sim/farming/fields.js.
## Zagon: orka → siew → (nawożenie, odchwaszczanie) → zbiór. Wzrost zależy od pory roku i wilgotności,
## plon – od żyzności (płodozmian, nawóz), chwastów, suszy i szkód (grad, przymrozek, dziki).


static func _clamp(v: float, a: float, b: float) -> float:
	return maxf(a, minf(b, v))


static func _r2(v: float) -> float:
	return J.round(v * 1000.0) / 1000.0


## Pole obiektu jako prawda/fałsz jak w JS (obiekt może być null).
static func _flag(o: Variant, key: String) -> bool:
	return o != null and J.truthy(o.get(key))


static func _arr(v: Variant) -> Array:
	return v if v != null else []


static func crop_def(data: Dictionary, crop_id) -> Variant:
	if crop_id == null:
		return null
	return data.crops.crops.get(crop_id)


## Bok zagonu w metrach: pole 8 m, grządka w ogródku 2 m (etap 5).
static func bed_size(data: Dictionary, bed) -> float:
	return data.crops.garden.size if _flag(bed, "garden") else data.crops.bed.size


## Ile „pełnych zagonów 8×8” to ten zagon (grządka 2×2 = 1/16).
static func bed_area_factor(data: Dictionary, bed) -> float:
	var k: float = bed_size(data, bed) / data.crops.bed.size
	return k * k


## Koszt nasion na ten zagon (grządka – ułamek, ale nie mniej niż minSeedCost).
static func seed_cost_for(data: Dictionary, bed, crop_id) -> Variant:
	var c: Variant = crop_def(data, crop_id)
	if not _flag(bed, "garden"):
		return c.seedCost
	var G: Dictionary = data.crops.garden
	return maxf(G.minSeedCost, J.round(c.seedCost * G.seedFactor * 100.0) / 100.0)


## Czy roślina na zagonie teraz kwitnie (dla pszczół): rodzaj miodu albo null.
static func bed_blooming(data: Dictionary, bed) -> Variant:
	var c: Variant = crop_def(data, bed.crop) if J.truthy(bed.get("crop")) else null
	if c == null or not J.truthy(c.get("blooms")) or bed.damage > 0.8:
		return null
	return c.blooms.honey if bed.growth >= c.blooms.from and bed.growth <= c.blooms.to else null


## opts: { garden: true } – grządka 2×2 w ogródku, { cover: id } – pod folią szklarni, { patch: true } – zagonek startowy.
static func create_bed(state: Dictionary, data: Dictionary, plot_id, x, z, opts = {}) -> Dictionary:
	var B: Dictionary = data.crops.bed
	var bed := {"id": SimState.next_id(state, "bed"), "plotId": plot_id, "x": x, "z": z}
	if J.truthy(opts.get("garden")):
		bed["garden"] = true
	if J.truthy(opts.get("cover")):
		bed["cover"] = opts.cover
	if J.truthy(opts.get("patch")):
		bed["patch"] = true
	J.assign(bed, {
		"soil": "grass", # grass | plowed | sown | stubble
		"crop": null, "growth": 0.0, "moisture": 0.5, "fertility": B.startFertility, "weeds": 0.1,
		"weedSum": 0.0, "days": 0.0, "dryDays": 0.0, "damage": 0.0, "overripe": 0.0,
		"lastCrop": null, "sownDay": null, "readyDay": null, "fertilizedAt": null,
	})
	return bed


static func find_bed(farm, bed_id) -> Variant:
	if farm == null or farm.get("beds") == null:
		return null
	for b in farm.beds:
		if J.eq(b.id, bed_id):
			return b
	return null


## Faza wzrostu: -1 brak uprawy, 0 kiełki, 1 młode rośliny, 2 dojrzewanie, 3 gotowe.
static func bed_phase(data: Dictionary, bed) -> float:
	if not J.truthy(bed.get("crop")):
		return -1.0
	var at: Array = data.crops.bed.phaseAt
	var p := 0.0
	for i in at.size():
		if bed.growth >= at[i]:
			p = float(i)
	return p


static func is_ready(bed) -> bool:
	return J.truthy(bed.get("crop")) and bed.growth >= 1.0


## Czy w tę porę roku można pracować w polu (zimą ziemia zamarznięta).
static func can_work_fields(state: Dictionary, data: Dictionary, minute = null) -> bool:
	if minute == null:
		minute = state.time.minute
	return J.includes(data.crops.bed.workSeasons, GameTime.calendar_of(minute, data).season.id)


## Czy można siać: pora roku uprawy; pod folią – o każdej porze; na grządce nie ma zbóż ani rzepaku.
static func can_sow(state: Dictionary, data: Dictionary, crop_id, minute = null, bed = null) -> bool:
	if minute == null:
		minute = state.time.minute
	var c: Variant = crop_def(data, crop_id)
	if c == null:
		return false
	if _flag(bed, "garden") and J.truthy(c.get("fieldOnly")):
		return false
	if _flag(bed, "cover"):
		return true
	return J.includes(c.sowSeasons, GameTime.calendar_of(minute, data).season.id)


## Czy na tym zagonie można dziś pracować (zimą ziemia zamarznięta – ale nie w szklarni).
static func can_work_bed(state: Dictionary, data: Dictionary, bed, minute = null) -> bool:
	if minute == null:
		minute = state.time.minute
	return _flag(bed, "cover") or can_work_fields(state, data, minute)


## Przybliżony dzień zbioru (bez pogody – zakładamy dobrą wilgotność). Null = nie zdąży przed zimą.
static func estimate_ready_day(state: Dictionary, data: Dictionary, crop_id, from_day = null, growth = 0.0) -> Variant:
	if from_day == null:
		from_day = GameTime.day_of(state.time.minute, data)
	var c: Variant = crop_def(data, crop_id)
	var B: Dictionary = data.crops.bed
	var g: float = growth
	var d: float = from_day
	while d < from_day + 80.0:
		var season: String = GameTime.calendar_of(GameTime.day_start_minute(d, data), data).season.id
		if season == "winter" and not J.truthy(c.get("winterHardy")) and g > 0.0:
			return null
		g += J.nz(B.seasonGrowth.get(season), 0.0) / c.growDays
		if g >= 1.0:
			return d + 1.0
		d += 1.0
	return null


# ---------- doba ----------
## O północy: wilgotność wg wczorajszej pogody, wzrost, chwasty, susza, przejrzałe plony, zima.
## Zwraca listę zdarzeń o zagonach.
static func beds_midnight(state: Dictionary, data: Dictionary, farm, yesterday, events) -> void:
	var B: Dictionary = data.crops.bed
	var cal := GameTime.calendar_of(state.time.minute, data) # nowy dzień
	var prev_season: String = GameTime.calendar_of(state.time.minute - 1.0, data).season.id
	var y_type: Variant = yesterday.get("type") if yesterday != null else null
	var w_type: Variant = data.weather.types.get(y_type if y_type != null else "cloudy")
	var G: Dictionary = data.crops.garden
	for bed in _arr(farm.get("beds")):
		# grządki wysychają szybciej; pod folią deszcz nie podlewa – trzeba konewką
		var rain: float = 0.0
		if not J.truthy(bed.get("cover")):
			rain = J.nz(w_type.get("moisture") if w_type != null else null, 0.0)
		var dry_base: float = G.cover.dryPerDay if J.truthy(bed.get("cover")) else (G.dryPerDay if J.truthy(bed.get("garden")) else 0.0)
		var dry: float = Params.param(data, farm, "soilDry", dry_base)
		bed.moisture = _clamp(_r2(bed.moisture + rain - dry), 0.0, 1.0)
		# etap 5.1: linia kroplująca / deszczownia trzyma wilgoć, ściółka spowalnia chwasty (automation.json)
		var farm_auto: Variant = farm.get("auto")
		var auto: Variant = farm_auto.get("garden" if J.truthy(bed.get("garden")) else "field") if farm_auto != null else null
		var wet: Variant = Automation.auto_moisture(data, auto)
		if J.truthy(wet) and bed.moisture < wet:
			bed.moisture = wet
		var weed_k: float = Automation.auto_factor(data, auto, "weedsFactor")
		if not J.truthy(bed.get("crop")):
			if bed.soil != "grass":
				bed.weeds = _clamp(_r2(bed.weeds + B.weedsPerDay * 0.5 * weed_k), 0.0, 1.0)
			continue
		var c: Variant = crop_def(data, bed.crop)
		var sg_table: Dictionary = G.cover.seasonGrowth if J.truthy(bed.get("cover")) else B.seasonGrowth
		var sg: float = J.nz(sg_table.get(prev_season), 0.0)
		# truskawki owocują tylko wiosną i latem – poza tym rosną do „prawie gotowe”
		var hold_back: bool = J.truthy(c.get("perennial")) and not J.includes(c.perennial.fruitSeasons, prev_season) and bed.growth >= 0.9
		if hold_back:
			sg = 0.0
		if sg > 0.0 and bed.growth < 1.0:
			var is_dry: bool = bed.moisture < B.dryThreshold
			if is_dry:
				bed.dryDays += 1.0
			bed.growth = _r2(minf(1.0, bed.growth + (sg / c.growDays) * (B.dryGrowthFactor if is_dry else 1.0)))
			var rain_bonus: float = B.weedsRainBonus if J.truthy(Weather.is_rainy(data, y_type)) else 0.0
			bed.weeds = _clamp(_r2(bed.weeds + (B.weedsPerDay + rain_bonus) * weed_k), 0.0, 1.0)
			bed.weedSum = _r2(bed.weedSum + bed.weeds)
			bed.days += 1.0
			if bed.growth >= 1.0 and not J.truthy(bed.get("readyDay")):
				bed.readyDay = cal.day
				events.append({"type": "cropReady", "farmId": farm.id, "bedId": bed.id, "crop": bed.crop})
		elif bed.growth >= 1.0:
			# gotowe i niezebrane – po kilku dniach traci na jakości
			if cal.day - J.nz(bed.get("readyDay"), cal.day) > B.holdDays:
				bed.overripe = _clamp(_r2(bed.overripe + B.overripeLossPerDay), 0.0, 0.9)
		# nadeszła zima: uprawy nieodporne giną pod śniegiem
		if cal.season.id == "winter" and prev_season != "winter" and not J.truthy(c.get("winterHardy")) and not J.truthy(bed.get("cover")):
			events.append({"type": "cropLost", "farmId": farm.id, "bedId": bed.id, "crop": bed.crop, "reason": "winter"})
			_clear_bed(bed, "stubble")


static func _clear_bed(bed: Dictionary, soil: String) -> void:
	J.assign(bed, {"crop": null, "growth": 0.0, "weedSum": 0.0, "days": 0.0, "dryDays": 0.0, "damage": 0.0, "overripe": 0.0, "sownDay": null, "readyDay": null, "soil": soil})


## Szkoda na zagonach (przymrozek, grad, dziki). filter(bed) → czy dotyczy. Zwraca utracony „udział zagonu”.
static func damage_beds(state: Dictionary, data: Dictionary, farm, range_v, filter, param_name = null) -> Dictionary:
	var lost := 0.0
	var hit: Array = []
	for bed in _arr(farm.get("beds")):
		if not J.truthy(bed.get("crop")) or J.truthy(bed.get("cover")) or not J.truthy(filter.call(bed)):
			continue # szklarnia chroni przed mrozem i gradem
		var d: float = range_v[0] + SimRng.random(state) * (range_v[1] - range_v[0])
		if J.truthy(param_name):
			d = Params.param(data, farm, param_name, d)
		var before: float = bed.damage
		bed.damage = _clamp(_r2(1.0 - (1.0 - bed.damage) * (1.0 - d)), 0.0, 0.95)
		lost += bed.damage - before
		hit.append(bed.id)
	return {"lost": _r2(lost), "beds": hit}


## Przewidywany plon zagonu (bez losowości).
static func expected_yield(state: Dictionary, data: Dictionary, farm, bed) -> float:
	if not J.truthy(bed.get("crop")):
		return 0.0
	var B: Dictionary = data.crops.bed
	var c: Variant = crop_def(data, bed.crop)
	var fert := _clamp(bed.fertility, B.minFertilityFactor, B.maxFertility)
	var rotation: float = B.sameCropFactor if J.eq(bed.get("lastCrop"), bed.crop) else 1.0
	var weeds: float = 1.0 - B.weedYieldLoss * (bed.weedSum / bed.days if J.truthy(bed.days) else bed.weeds)
	var dry: float = maxf(B.minDryFactor, 1.0 - Params.param(data, farm, "dryDayLoss", B.dryDayLoss) * bed.dryDays)
	var growth: float = minf(1.0, bed.growth)
	var area: float = bed_area_factor(data, bed) * (data.crops.garden.yieldFactor if J.truthy(bed.get("garden")) else 1.0)
	var group := "grain" if J.truthy(c.get("grain")) or J.truthy(c.get("fieldOnly")) else ("root" if J.truthy(c.get("root")) else "veg")
	# gleba i cechy świata (farm.mods: yield_grain / yield_root / yield_veg), pszczoły w pobliżu (farm.pollination 0..1)
	var soil: float = Params.param(data, farm, "yield_" + group, 1.0)
	var bees := 1.0
	if J.truthy(c.get("pollinated")):
		var bees_data: Variant = data.get("bees")
		var bonus: float = J.nz(bees_data.get("pollinationBonus") if bees_data != null else null, 0.0)
		bees = 1.0 + bonus * J.nz(farm.get("pollination"), 0.0)
	return c.yield * area * fert * rotation * weeds * dry * (1.0 - bed.damage) * (1.0 - bed.overripe) * Params.param(data, farm, "cropYield", 1.0) * soil * bees * growth


## Zbiór: zwraca { item, qty, weights? } i czyści zagon (ściernisko, spadek żyzności).
static func harvest_bed(state: Dictionary, data: Dictionary, farm, bed) -> Dictionary:
	var c: Variant = crop_def(data, bed.crop)
	var B: Dictionary = data.crops.bed
	var noise: float = 1.0 + (SimRng.random(state) * 2.0 - 1.0) * B.yieldNoise
	var exp_v: float = expected_yield(state, data, farm, bed) * noise
	var out := {"item": c.item, "crop": bed.crop, "qty": 0.0}
	if J.truthy(c.get("pumpkin")):
		# mała grządka w ogródku też da choć jedną dynię (gdy coś urosło); k – jak dobrze urosło względem normy dla tej powierzchni
		var n: float = maxf(1.0 if exp_v > 0.02 else 0.0, J.round(exp_v))
		var k: float = exp_v / maxf(0.01, c.yield * bed_area_factor(data, bed))
		var weights: Array = []
		out["weights"] = weights
		for _i in int(n):
			var w: float = c.pumpkin.minKg + SimRng.random(state) * (c.pumpkin.maxKg - c.pumpkin.minKg)
			w *= 0.7 + 0.5 * minf(1.3, k)
			if SimRng.random(state) < c.pumpkin.giantChance:
				w *= c.pumpkin.giantFactor
			weights.append(J.round(w * 10.0) / 10.0)
		out.qty = n
	else:
		out.qty = maxf(0.0, J.round(exp_v))
	bed.fertility = _clamp(_r2(bed.fertility - c.drain * (0.4 if J.truthy(c.get("perennial")) else 1.0)), 0.2, B.maxFertility)
	if J.truthy(c.get("perennial")):
		# truskawki zostają: odrastają do następnego zbioru
		J.assign(bed, {"growth": c.perennial.regrow, "readyDay": null, "overripe": 0.0, "damage": 0.0, "weedSum": 0.0, "days": 0.0, "dryDays": 0.0})
		return out
	bed.lastCrop = bed.crop
	_clear_bed(bed, "stubble")
	return out


static func plow_bed(bed) -> void:
	_clear_bed(bed, "plowed")
	bed.weeds = 0.03


static func sow_bed(state: Dictionary, data: Dictionary, bed, crop_id) -> void:
	bed.crop = crop_id
	bed.soil = "sown"
	bed.growth = 0.0
	bed.sownDay = GameTime.day_of(state.time.minute, data)
	bed.readyDay = null
	bed.weedSum = 0.0
	bed.days = 0.0
	bed.dryDays = 0.0
	bed.damage = 0.0
	bed.overripe = 0.0


static func fertilize_bed(state: Dictionary, data: Dictionary, bed, kind) -> void:
	var f: Dictionary = data.crops.fertilizers[kind]
	bed.fertility = _clamp(_r2(bed.fertility + f.fertility), 0.0, data.crops.bed.maxFertility)
	bed.weeds = _clamp(_r2(bed.weeds + f.weeds), 0.0, 1.0)
	bed.fertilizedAt = GameTime.day_of(state.time.minute, data)


static func weed_bed(bed) -> void:
	bed.weeds = 0.0


# ---------- łąki ----------
## Powierzchnia łąki = działka bez budynków i zagonów.
static func meadow_area(state: Dictionary, data: Dictionary, farm, plot_id) -> float:
	var area: float = Land.plot_area(data, plot_id)
	for b in _arr(farm.get("beds")):
		if J.eq(b.plotId, plot_id) and not J.truthy(b.get("cover")):
			var s := bed_size(data, b)
			area -= s * s
	for b in _arr(farm.get("buildings")):
		if not J.eq(b.plotId, plot_id):
			continue
		var r: Array = Land.kind_footprint(data, b.type, b.level, b.x, b.z, b.rot)
		area -= (r[2] - r[0]) * (r[3] - r[1])
	for c in farm.coops:
		if not J.eq(c.plotId, plot_id):
			continue
		var r: Array = Land.rotate_rect(data.buildings.coop.levels[int(c.level) - 1].footprint, c.x, c.z, c.rot)
		area -= (r[2] - r[0]) * (r[3] - r[1])
	return maxf(0.0, area)


static func find_meadow(farm, plot_id) -> Variant:
	for m in _arr(farm.get("meadows")):
		if J.eq(m.plotId, plot_id):
			return m
	return null


## Łączna „trawa do wypasu” w m² (powierzchnia × trawa).
static func pasture_available(state: Dictionary, data: Dictionary, farm) -> float:
	var s := 0.0
	for m in _arr(farm.get("meadows")):
		s = s + meadow_area(state, data, farm, m.plotId) * m.grass
	return s


static func meadows_midnight(state: Dictionary, data: Dictionary, farm) -> void:
	var prev := GameTime.calendar_of(state.time.minute - 1.0, data)
	var year: float = GameTime.calendar_of(state.time.minute, data).year
	var g0: float = J.nz(data.crops.meadow.growth.get(prev.season.id), 0.0)
	var g: float = Params.param(data, farm, "meadowGrowth", g0) if g0 > 0.0 else g0
	for m in _arr(farm.get("meadows")):
		m.grass = _clamp(_r2(m.grass + g), 0.0, 1.0)
		if not J.eq(m.get("year"), year):
			m.year = year
			m.cuts = 0.0


## Wypas: krowy zjadają trawę z łąk (proporcjonalnie). Zwraca, jaką część potrzeb pokryto (0..1).
static func graze_meadows(state: Dictionary, data: Dictionary, farm, cows) -> float:
	if not J.truthy(cows) or farm.get("meadows") == null or farm.meadows.size() == 0:
		return 0.0
	var M: Dictionary = data.crops.meadow
	var need: float = cows * M.grazePerCowM2
	var avail := pasture_available(state, data, farm)
	if avail <= 0.0:
		return 0.0
	var share := minf(1.0, avail / need)
	var eat := need * share
	for m in farm.meadows:
		var area := meadow_area(state, data, farm, m.plotId)
		if area <= 0.0:
			continue
		var part: float = (area * m.grass) / avail
		m.grass = _clamp(_r2(m.grass - (eat * part) / area), 0.0, 1.0)
	return share


## Ile kostek siana da skoszenie łąki teraz.
static func mow_yield(state: Dictionary, data: Dictionary, farm, meadow) -> float:
	var M: Dictionary = data.crops.meadow
	return floorf((meadow_area(state, data, farm, meadow.plotId) / 100.0) * meadow.grass * M.balesPer100m2 * Params.param(data, farm, "cropYield", 1.0))


## Czy łąkę można teraz kosić: { ok, reason }.
static func can_mow(state: Dictionary, data: Dictionary, farm, meadow) -> Dictionary:
	var M: Dictionary = data.crops.meadow
	var cal := GameTime.calendar_of(state.time.minute, data)
	if not J.includes(M.mowSeasons, cal.season.id):
		return {"ok": false, "reason": "notMowSeason"}
	var cuts: Variant = meadow.get("cuts")
	if cuts != null and cuts >= M.cutsPerYear and J.eq(meadow.get("year"), cal.year):
		return {"ok": false, "reason": "mownEnough"}
	if meadow.grass < M.minGrassToMow:
		return {"ok": false, "reason": "grassTooShort"}
	return {"ok": true}


## Pozycje zagonów, które zmieszczą się na działce (siatka co rozmiar zagonu + ścieżka).
static func bed_layout(state: Dictionary, data: Dictionary, farm, plot_id, can_place_fn) -> Array:
	var size: float = data.crops.bed.size
	var gap := 1.0
	var rect: Array = data.map.plots[plot_id].rect
	var out: Array = []
	var z: float = rect[1] + 1.0 + size / 2.0
	while z + size / 2.0 <= rect[3] - 1.0:
		var x: float = rect[0] + 1.0 + size / 2.0
		while x + size / 2.0 <= rect[2] - 1.0:
			if J.truthy(can_place_fn.call({"plotId": plot_id, "x": x, "z": z, "kind": "bed"}).ok):
				out.append({"x": x, "z": z})
			x += size + gap
		z += size + gap
	return out
