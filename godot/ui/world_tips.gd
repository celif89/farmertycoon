extends RefCounted
## Dymki nad obiektami świata (main.js → tooltipFor + branchWorld.js → branchTooltip) w BBCode dla RichTextLabel.
## Pokazywane po najechaniu myszą (komputer) albo po przytrzymaniu palca (tablet).
## info – to, co widok podał w sygnale (jak userData.pick w JS): {"type", "id", "farmId", …}.

const Processing := preload("res://sim/processing.gd")
const Agromax := preload("res://sim/agromax.gd")
const Glory := preload("res://sim/glory.gd")
const NEW_KINDS := ["hutch", "pigPen", "hive", "beePavilion", "greenhouse", "roadStand"]


static func _tip(t: String) -> String:
	return "\n[font_size=11][color=#7a5e48][i]%s[/i][/color][/font_size]" % t


static func _b(t: String) -> String:
	return "[b]%s[/b]" % t


static func _r(v: Variant) -> String:
	return J.str(J.round(float(v)))


static func _pct(v: Variant) -> String:
	return J.str(J.round(float(v) * 100.0))


## Treść dymka albo "" (nic nie pokazuj).
static func tip_for(ui: Node, info: Dictionary) -> String:
	if Game.sim == null or info.is_empty():
		return ""
	var b: Variant = branch_tip(ui, info)
	if b != null:
		return b
	var sim: Simulation = Game.sim
	var state: Dictionary = sim.state
	var data: Dictionary = Game.data
	var pid: String = sim.player_id()
	var fid: Variant = info.get("farmId")
	var farm: Variant = sim.farm(fid) if fid != null else null
	match str(info.get("type", "")):
		"coop":
			if farm == null:
				return ""
			var coop: Variant = SimState.find_coop(farm, info.get("id"))
			if coop == null:
				return ""
			var n := 0
			for h in farm.animals:
				if h.coopId == coop.id:
					n += 1
			if farm.id != pid:
				return "%s\nPoziom %s, zwierząt: %d%s" % [_b("🐔 Kurnik: %s" % UITexts.bb(farm.owner)), J.str(coop.level), n,
					"\n🤒 Chore kury!" if float(J.nz(coop.get("sickUntil"), 0.0)) > float(state.time.minute) else ""]
			return "%s\nZwierząt: %d · W gnieździe: %s\nKarmnik: %s porcji%s" % [_b("🐔 %s" % ("Karmnik" if info.get("part") == "feeder" else "Kurnik (poziom %s)" % J.str(coop.level))),
				n, UITexts.n_eggs(coop.nest.size()), _r(coop.feeder), _tip("Kliknij, aby otworzyć kurnik")]
		"shop", "krysia":
			return "%s\nSkup jajek (dziś weźmie jeszcze %s), pasza, kury, narzędzia.%s" % [_b("🏪 Sklep spożywczy „U Krysi”"), J.str(Market.shop_egg_room(state, data, sim.player())), _tip("Kliknij, aby handlować")]
		"hen", "roofHen":
			if farm == null:
				return ""
			var a: Variant = null
			for h in farm.animals:
				if h.id == info.get("id"):
					a = h
			if a == null:
				return ""
			var coop: Variant = SimState.find_coop(farm, a.coopId)
			var st: Dictionary = UITexts.animal_status(a, data, coop, state.time.minute)
			var owner: String = "" if farm.id == pid else " · %s" % UITexts.bb(farm.owner)
			var r: Dictionary = UITexts.rarity_info(data, a.breed)
			var tag: String = (" [color=#%s][b]%s[/b][/color]" % [Color(r.color).darkened(0.25).to_html(false), r.name]) if float(r.get("rank", 0)) > 0.0 else ""
			return "%s%s [color=#7a5e48](%s, %s%s)[/color]\n%s%s%s" % [_b(UITexts.bb(a.name)), tag, UITexts.animal_kind(data, a), UITexts.age_text(a.ageDays, data.balance.time.daysPerSeason), owner,
				st.text, "\nPotrzebuje paszy!" if Animals.is_hen_sad(a, data) else "",
				_tip("Kliknij, żeby ją ściągnąć z dachu!" if info.type == "roofHen" else ("Kliknij – karta kury" if farm.id == pid else "Kliknij – ko ko!"))]
		"house":
			return "%s%s" % [_b("🏠 %s" % UITexts.HOUSE_NAMES[int(info.get("index", 0)) % UITexts.HOUSE_NAMES.size()]), _tip("Sąsiedzi. Kupują jajka u Krysi i na targu.")]
		"farmHouse":
			if farm == null:
				return ""
			return "%s\nPoziom %s, reputacja %s%s" % [_b("🏡 %s" % UITexts.bb(farm.name)), J.str(farm.level), _r(farm.reputation), "\n☠️ Zbankrutował" if J.truthy(farm.get("bankrupt")) else ""]
		"farmer":
			if farm == null:
				return ""
			var tot := Goods.stall_total(farm)
			return "%s%s" % [_b(UITexts.bb(farm.owner)), _tip("Handluje na targu (%s szt. na straganie)" % J.str(tot) if tot > 0.0 else "Krząta się po gospodarstwie.")]
		"villager":
			return "%s%s" % [_b(UITexts.VILLAGER_NAMES[int(info.get("seed", 0)) % UITexts.VILLAGER_NAMES.size()]), _tip("Spaceruje po wsi i plotkuje.")]
		"plot":
			var plot_id: String = info.get("plotId", info.get("id", ""))
			var owner: Variant = Land.plot_owner(state, plot_id)
			var p: Dictionary = Land.plot_def(data, plot_id)
			if p.is_empty():
				return ""
			var auc: Variant = state.land.get("auction")
			var auction: bool = auc is Dictionary and auc.get("plotId") == plot_id
			var who: String = ("Twoja działka" if owner == pid else "Właściciel: %s" % UITexts.bb(sim.farm(owner).owner)) if owner != null else ("🔨 Na licytacji!" if auction else "Na sprzedaż: %s" % UITexts.zl(Land.plot_price(data, plot_id)))
			return "%s\n%s m²%s%s\n%s%s" % [_b("🗺️ %s" % p.name), _r(Land.plot_area(data, plot_id)), (", %s" % p.terrain) if p.get("terrain") else "", ", przy drodze" if p.get("roadside") else "", who, _tip("Kliknij, aby zobaczyć szczegóły")]
		"collector":
			return "%s\nKupuje i sprzedaje rasowe kury.%s" % [_b("🚐 Kolekcjoner z miasta"), _tip("Kliknij, aby pohandlować")]
		"helper":
			var hs: Array = sim.player().get("helpers", [])
			var h: Variant = null
			for x in hs:
				if x.name == info.get("name"):
					h = x
			if h == null and hs.size() > 0:
				h = hs[0]
			return "%s\nTwój pomocnik.%s" % [_b("👨‍🌾 %s" % UITexts.bb(h.name)), _tip("Kliknij – grafik pomocników")] if h != null else ""
		"bed":
			if farm == null:
				return ""
			var bed: Variant = Fields.find_bed(farm, info.get("id"))
			if bed == null:
				return ""
			var c: Variant = Fields.crop_def(data, bed.crop) if bed.get("crop") != null else null
			var ph := int(Fields.bed_phase(data, bed))
			var phase: String = UITexts.PHASE_NAMES[ph] if ph >= 0 and ph < 4 else ""
			var what: String = ("%s %s – %s%s" % [c.icon, c.name, phase, "" if Fields.is_ready(bed) else " (%s%%)" % _pct(bed.growth)]) if c != null \
				else {"grass": "Darń – trzeba zaorać", "plowed": "Zaorane – można siać", "stubble": "Ściernisko"}.get(bed.get("soil"), "")
			var mine: bool = farm.id == pid
			return "%s\n%s%s" % [_b("🌾 Zagon%s" % ("" if mine else ": %s" % UITexts.bb(farm.owner))), what,
				("\n💧 %s%% · 🌿 chwasty %s%%%s" % [_pct(bed.moisture), _pct(bed.weeds), _tip("Kliknij – okno pola")]) if mine else ""]
		"meadow":
			if farm == null:
				return ""
			var m: Variant = Fields.find_meadow(farm, info.get("plotId"))
			return "%s\nTrawa: %s%%" % [_b("🌿 Łąka%s" % ("" if farm.id == pid else ": %s" % UITexts.bb(farm.owner))), _pct(m.grass)] if m != null else ""
		"building":
			if farm == null:
				return ""
			var bl: Variant = Livestock.find_building(farm, info.get("id"))
			if bl == null:
				return ""
			var def: Dictionary = Livestock.building_def(data, bl)
			var n := Livestock.beasts_in(farm, bl.id).size()
			var is_shed: bool = bl.type == "cowshed" or bl.type == "pigsty"
			var mine: bool = farm.id == pid
			var text := _b("%s %s%s" % [data.buildings[bl.type].get("icon", ""), def.get("name", data.buildings[bl.type].name), "" if mine else ": %s" % UITexts.bb(farm.owner)])
			if is_shed:
				var c: Dictionary = Herd.herd_counts(farm, bl.id)
				var kind: Array = ["krowa", "krowy", "krów"] if bl.type == "cowshed" else ["świnia", "świnie", "świń"]
				var parts: Array = ["W %s: %s %s" % ["oborze" if bl.type == "cowshed" else "chlewiku", J.str(c.inside), UITexts.plural(float(c.inside), kind[0], kind[1], kind[2])]]
				if float(c.get("pen", 0)) > 0.0:
					parts.append("na wybiegu: %s" % J.str(c.pen))
				if float(c.get("meadow", 0)) > 0.0:
					parts.append("na łące: %s" % J.str(c.meadow))
				if float(c.get("moving", 0)) > 0.0:
					parts.append("w drodze: %s" % J.str(c.moving))
				text += "\n%s\nMiejsc: %d/%s" % [" · ".join(parts), n, J.str(def.capacity)]
				if mine:
					text += "\nŻłób: %s porcji · woda %s%%" % [_r(bl.trough), _pct(bl.water)]
			if mine and J.truthy(data.buildings[bl.type].get("workshop")):
				for s in Processing.slots_of(data, bl):
					if s.job != null:
						var it: Dictionary = data.items[Processing.output_of(data, s.job.recipe)]
						var left: float = s.job.done - state.time.minute
						text += "\n%s %s: %s" % [it.icon, it.name, "gotowe!" if left <= 0.0 else "za " + UITexts.minutes_text(left)]
					else:
						text += "\n🪑 Wolne stanowisko"
			return text + (_tip("Kliknij, aby otworzyć") if mine else "")
		"beast":
			if farm == null:
				return ""
			var a: Variant = null
			for x in farm.get("livestock", []):
				if x.id == info.get("id"):
					a = x
			if a == null:
				return ""
			var br: Variant = Livestock.beast_breed(data, a.breed)
			var inf := ""
			if a.species == "pig":
				inf = "%s kg" % _r(a.weight)
			elif a.role == "cow":
				inf = "%s l mleka dziennie" % J.str(J.round(float(J.nz(a.get("yieldToday"), 0.0)) * 10.0) / 10.0)
			return "%s [color=#7a5e48](%s%s)[/color]\n%s%s%s" % [_b("%s %s" % [UITexts.species_icon(a.species), UITexts.bb(a.name)]), br.name if br != null else "", "" if farm.id == pid else " · %s" % UITexts.bb(farm.owner),
				inf, "\n🤒 chora" if float(J.nz(a.get("sickUntil"), 0.0)) > float(state.time.minute) else "", _tip("Kliknij – karta zwierzęcia") if farm.id == pid else ""]
		"tractor":
			if farm == null:
				return ""
			var t: Variant = farm.get("machines", {}).get("tractor")
			return "%s\nStan: %s%%%s" % [_b("🚜 %s%s" % [data.machines.tractors[t.model].name, "" if farm.id == pid else ": %s" % UITexts.bb(farm.owner)]), _pct(t.condition), " · zepsuty!" if J.truthy(t.get("broken")) else ""] if t is Dictionary else ""
		"regionTrip":
			var trip: Variant = null
			if farm != null and farm.get("region") is Dictionary:
				for x in farm.region.trips:
					if x.vehicle == info.get("id"):
						trip = x
			if trip == null:
				return ""
			var def: Dictionary = data.region.vehicles[trip.vehicle]
			return "%s\n%s W domu o %s.%s" % [_b("%s %s" % [def.icon, def.name]), "Wraca." if trip.arrived else "Jedzie %s." % data.region.villages[trip.village].to,
				GameTime.format_clock(trip.end, data), _tip("Kliknij – mapa okolicy")]
		"town":
			return "%s\nSkup zboża i żywca, paliwo, nawóz, maszyny, mechanik.\n%s%s" % [_b("🏘️ Do miasteczka"), "Teraz otwarte." if Town.is_town_open(state, data) else "Teraz zamknięte.", _tip("Kliknij, aby pojechać")]
		"agromax":
			if info.get("part") == "store":
				var A: Variant = Agromax.of(Game.sim.player())
				var own := "" if A == null else "\nWsie po naszej stronie: %d z %d." % [Agromax.own_villages(data, Game.sim.player()), data.region.order.size()]
				return "%s\nDrzwi otwierają się same, nawet gdy nikt nie prosi.%s%s" % [_b("🏬 AGROMAX"), own, _tip("Kliknij – kto gdzie kupuje") if A != null else ""]
			return "%s\nWidać ją z każdego okna w Kokoszkowie. O to chodziło." % _b("🪧 Tablica AGROMAX-u")
		"monument":
			var G: Variant = Glory.of(Game.sim.player())
			var won: int = G.roads.size() if G != null else 0
			return "%s\n%s%s" % [_b("🗿 Pomnik Gospodarza"), ["Na razie sam cokół. Gołębie już zaklepały miejsca.", "Kura z brązu. Artysta twierdzi, że to orzeł.", "Kura z brązu w kwiatach. Nawet gołębie chodzą na palcach.", "Kura, kwiaty i latarnie. Brakuje tylko złota.",
				"Złota Kura Kokoszkowa. W nocy świeci i budzi koguta."][won], _tip("Kliknij – drogi do potęgi")]
		"milkCans":
			if farm == null:
				return ""
			return "%s\n%s – wóz ze zlewni przyjeżdża o %s:00." % [_b("🥛 Bańki na mleko"), UITexts.qty_text("milk", float(farm.inventory.get("milk", 0.0))), J.str(data.town.dairy.truckHour)]
		_:
			var fl: Variant = UITexts.FLAVOR.get(info.get("type"))
			if fl == null:
				return ""
			var parts: PackedStringArray = str(fl).split(".")
			var rest: PackedStringArray = parts.slice(1)
			return "%s%s" % [_b(parts[0]), _tip(".".join(rest).strip_edges())]
	return ""


## Dymek dla obiektów etapu 5. Zwraca tekst, "" (nic nie pokazuj) albo null (nie nasz obiekt).
static func branch_tip(_ui: Node, info: Dictionary) -> Variant:
	var sim: Simulation = Game.sim
	var state: Dictionary = sim.state
	var data: Dictionary = Game.data
	var fid: Variant = info.get("farmId")
	var farm: Variant = sim.farm(fid) if fid != null else null
	var mine: bool = fid == sim.player_id()
	var who: String = ": %s" % UITexts.bb(farm.owner) if farm != null and not mine else ""
	match str(info.get("type", "")):
		"bed":
			if farm == null:
				return null
			var bed: Variant = Fields.find_bed(farm, info.get("id"))
			if not (bed is Dictionary) or not bed.get("garden", false):
				return null
			var c: Variant = Fields.crop_def(data, bed.crop) if bed.get("crop") != null else null
			var ph := int(Fields.bed_phase(data, bed))
			var phase: String = ["kiełki", "młode", "dojrzewa", "gotowe do zbioru!"][ph] if ph >= 0 and ph < 4 else ""
			var what: String = ("%s %s – %s%s" % [c.icon, c.name, phase, "" if Fields.is_ready(bed) else " (%s%%)" % _pct(bed.growth)]) if c != null \
				else ("Przekopana – można siać" if bed.get("soil") == "plowed" else "Pusta – trzeba przekopać")
			return "%s\n%s%s" % [_b("🥕 Grządka%s%s" % [" w szklarni" if J.truthy(bed.get("cover")) else "", who]), what,
				("\n💧 %s%% · 🌿 chwasty %s%%%s" % [_pct(bed.moisture), _pct(bed.weeds), _tip("Kliknij – ogródek")]) if mine else ""]
		"building":
			if farm == null:
				return null
			var b: Variant = Livestock.find_building(farm, info.get("id"))
			if b == null or not NEW_KINDS.has(b.type):
				return null
			var D: Dictionary = data.buildings[b.type]
			var def: Dictionary = Livestock.building_def(data, b)
			var inf := ""
			if D.get("species") == "rabbit":
				inf = "Królików: %d/%s%s" % [Rabbits.rabbits_in(farm, b.id).size(), J.str(def.capacity), (" · siano %s · woda %s%%" % [_r(b.trough), _pct(b.water)]) if mine else ""]
			elif D.get("species") == "pig":
				var n := 0
				for a in farm.get("livestock", []):
					if a.get("buildingId") == b.id:
						n += 1
				var sc: Variant = farm.get("scraps")
				inf = "Świnki: %d/%s%s" % [n, J.str(def.capacity), ("\n🪣 Resztki u sąsiadów: %s" % J.str(sc.buckets)) if mine and sc is Dictionary and float(sc.get("buckets", 0)) > 0.0 else ""]
			elif D.get("colonies") != null:
				var honey := 0.0
				var cnt := 0
				for h in farm.get("hives", []):
					if h.get("buildingId") == b.id:
						cnt += 1
						honey += Apiary.hive_honey(h)
				inf = "Rodzin: %d/%s%s" % [cnt, J.str(D.colonies), (" · miodu w ulach ok. %s kg" % J.str(J.round(honey * 10.0) / 10.0)) if mine else ""]
			elif b.type == "greenhouse":
				inf = "Grządki pod folią – szybciej rosną, nie marzną, nie ma ślimaków."
			elif b.type == "roadStand":
				if mine:
					var stand: Dictionary = farm.get("stand", {}) if farm.get("stand") is Dictionary else {}
					var tot := 0.0
					for q in stand.get("items", {}).values():
						tot += float(q)
					inf = "Na ladzie: %s szt. · utarg %s" % [J.str(tot), UITexts.zl(stand.get("earned", 0.0))]
				else:
					inf = "Przechodnie kupują tu jajka, warzywa i miód."
			return "%s\n%s%s" % [_b("%s %s%s" % [D.get("icon", ""), def.get("name", D.name), who]), inf, _tip("Kliknij, aby otworzyć") if mine else ""]
		"tree":
			var t: Variant = Orchard.find_tree(farm, info.get("id")) if farm != null else null
			if t == null:
				return ""
			var K: Variant = Orchard.tree_kind(data, t.kind)
			var season: String = GameTime.calendar_of(state.time.minute, data).season.id
			var st := ""
			if Orchard.is_ripe(t):
				st = "🧺 dojrzałe – ok. %s kg" % _r(t.fruit)
			elif float(t.get("fruit", 0.0)) > 0.0:
				st = "owoce dojrzewają (%s%%)" % _pct(t.get("ripe", 0.0))
			elif J.truthy(Orchard.is_blooming(data, t, season)):
				st = "🌸 kwitnie"
			elif K is Dictionary and float(t.get("age", 0.0)) < float(K.get("matureDays", 0.0)):
				st = "🌱 młode drzewko"
			return "%s%s%s" % [_b("%s %s%s%s" % [K.icon if K is Dictionary else "🌳", K.name if K is Dictionary else "Drzewo", " (stare)" if J.truthy(t.get("old")) else "", who]), ("\n" + st) if st != "" else "", _tip("Kliknij – sad") if mine else ""]
		"feature":
			var f: Variant = null
			if farm != null:
				for x in farm.get("features", []):
					if x.id == info.get("id"):
						f = x
			var fi: Dictionary = UITexts.feature_info(data, f.type if f != null else info.get("kind"))
			var extra: String = ("\nRemont: %s" % UITexts.zl(Starts.ruin_repair_price(data, f))) if f != null and f.type == "ruinedBarn" and mine else ""
			var nm: String = fi.get("name", "")
			return "%s\n%s%s%s" % [_b("%s %s%s" % [fi.get("icon", ""), nm.substr(0, 1).to_upper() + nm.substr(1), who]), fi.get("desc", ""), extra, _tip("Kliknij, aby zobaczyć") if mine else ""]
		"scraps":
			var n := 0
			if farm != null and farm.get("scraps") is Dictionary:
				for h in farm.scraps.get("houses", []):
					if h == info.get("houseId"):
						n += 1
			n = maxi(n, 1)
			return "%s\n%s: %d %s%s" % [_b("🪣 Resztki dla świnki"), house_name(state, info.get("houseId")), n, "wiadro" if n == 1 else "wiadra", _tip("Kliknij – zabierz do koryta") if mine else ""]
		"swarm":
			return "%s\n%s" % [_b("🐝 Rój na drzewie!"), ("Złap go do wolnego ula, zanim odleci." + _tip("Kliknij – łap rój")) if mine else "Rój z pasieki%s." % who]
		"beast":
			if farm == null:
				return null
			var a: Variant = null
			for x in farm.get("livestock", []):
				if x.id == info.get("id"):
					a = x
			if a == null or a.species != "rabbit":
				return null
			var role: String = UITexts.RABBIT_ROLES.get(a.get("role"), "")
			return "%s [color=#7a5e48](%s%s)[/color]%s%s%s" % [_b("🐇 %s" % UITexts.bb(a.name)), role, (" · %s" % UITexts.bb(farm.owner)) if who != "" else "",
				"\n🏃 Uciekł! Kliknij, żeby złapać." if J.truthy(a.get("escaped")) else "", "\n🤒 chory" if float(J.nz(a.get("sickUntil"), 0.0)) > float(state.time.minute) else "", _tip("Kliknij – klatki") if mine else ""]
	return null


## Nazwa domu we wsi (barn.js → houseName).
static func house_name(state: Dictionary, house_id: Variant) -> String:
	var w: Variant = state.get("world")
	if w is Dictionary and w.get("village") is Dictionary:
		for h in w.village.get("houses", []):
			if h.id == house_id:
				return h.name
	return "dom %s" % str(house_id)
