extends UIPanel
## Tabela handlu (src/ui/panels/trade.js → tradeTable) – JEDEN komponent dla każdego miejsca: targ (stragan, własna cena)
## i skup w miasteczku (zawsze czynny, automatyczna sprzedaż nadwyżek).
## Kolumny: Towar | Mam | Cena | Trend (14 dni) | Moja cena (targ) | Ilość | Sprzedaj/Wystaw | Popyt (targ) / Auto (skup).
## Filtry kategorii (balance.json → trade.categories), wyszukiwarka, „wszystkie towary”, sortowanie po kliknięciu nagłówka
## (przyklejona pierwsza kolumna, przewijanie w poziomie na wąskim ekranie – widżet ui/widgets/table.gd).
## Kliknięcie nazwy towaru – duży wykres ceny pod tabelą; ⚙️ (skup) – edycja automatycznej sprzedaży.
##
## Plik leży w ui/panels, więc formalnie dziedziczy po UIPanel – nie jest oknem. Użycie (np. okno miasteczka – skup):
##   const TradeKit := preload("res://ui/panels/p1_trade.gd")
##   var tt: Control = TradeKit.create(self, "skup")   # w build(): body.add_child(tt)
##   tt.refresh()                                      # w refresh() okna (przebudowa tylko po zmianie „podpisu”)

const Why := preload("res://ui/why.gd")
const K := preload("res://ui/panels/p1_kit.gd")


class TradeTable extends VBoxContainer:
	var panel: UIPanel
	var place := "market"
	var cat := "all"
	var query := ""
	var show_all := false
	var open_item := ""   # towar z rozwiniętym wykresem
	var edit_auto := ""   # towar z otwartą edycją automatycznej sprzedaży
	var qty := {}         # wpisane ilości (przetrwają odświeżenie tabeli)
	var chips: HFlowContainer
	var search: LineEdit
	var all_check: CheckBox
	var table: Control
	var empty_note: Label
	var detail: VBoxContainer
	var foot: Label
	var _sig := ""
	var _chips_sig := ""
	var _detail_sig := ""
	var _quick := 0          # skrót stanu z ostatniego sprawdzenia
	var _rows_by_item := {}
	var _ctx := {}
	var _rendering := false  # w trakcie przebudowy (usunięte pole ceny traci fokus – nie wysyłamy wtedy polecenia)

	func _data() -> Dictionary:
		return Game.data

	func setup(p: UIPanel, p_place: String, initial_cat: String) -> void:
		panel = p
		place = p_place
		cat = initial_cat
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 6)
		# narzędzia: kategorie, szukaj, „wszystkie towary”
		chips = HFlowContainer.new()
		chips.name = "Chips"
		chips.add_theme_constant_override("h_separation", 4)
		chips.add_theme_constant_override("v_separation", 4)
		add_child(chips)
		var tools := HBoxContainer.new()
		tools.add_theme_constant_override("separation", 10)
		add_child(tools)
		search = LineEdit.new()
		search.placeholder_text = "🔍 Szukaj…"
		search.clear_button_enabled = true
		search.custom_minimum_size.x = 180
		search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		search.text_changed.connect(func(t: String) -> void:
			query = t.strip_edges().to_lower()
			_sig = ""
			refresh())
		tools.add_child(search)
		all_check = CheckBox.new()
		all_check.text = "wszystkie towary"
		all_check.focus_mode = Control.FOCUS_NONE
		all_check.toggled.connect(func(on: bool) -> void:
			show_all = on
			_sig = ""
			refresh())
		tools.add_child(all_check)
		var touch: bool = UIRoot.instance != null and UIRoot.instance.touch
		table = UIKit.table(_columns(), {"row_height": 46.0 if touch else 34.0, "key": "item"})
		add_child(table)
		empty_note = UIKit.para("", "Note")
		add_child(empty_note)
		detail = VBoxContainer.new()
		detail.add_theme_constant_override("separation", 6)
		add_child(detail)
		foot = UIKit.para("", "Note")
		add_child(foot)

	func _columns() -> Array:
		var d := _data()
		var price_of := func(r: Dictionary) -> float: return float(J.nz(r.market if place == "market" else r.skup, 0.0))
		var cols: Array = [
			{"id": "name", "title": "Towar", "width": 178.0, "sort": func(r: Dictionary) -> String: return str(d.items[r.item].name).to_lower()},
			{"id": "have", "title": "Mam", "width": 92.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return float(r.have) + float(r.onStall)},
		]
		if place == "market":
			cols.append({"id": "price", "title": "Cena", "width": 112.0, "align": "right", "desc_first": true, "sort": price_of})
			cols.append({"id": "trend", "title": "Trend", "width": 92.0, "desc_first": true, "sort": func(r: Dictionary) -> float: return TradeTable.trend_of(r)})
			cols.append({"id": "mine", "title": "Moja cena", "width": 240.0, "sortable": false})
			cols.append({"id": "qty", "title": "Ilość", "width": 96.0, "sortable": false})
			cols.append({"id": "go", "title": "", "width": 186.0, "sortable": false})
			cols.append({"id": "demand", "title": "Popyt", "width": 66.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return float(J.nz(r.demandLeft, -1.0))})
		else:
			cols.append({"id": "price", "title": "Skup", "width": 118.0, "align": "right", "desc_first": true, "sort": price_of})
			cols.append({"id": "trend", "title": "Trend", "width": 92.0, "desc_first": true, "sort": func(r: Dictionary) -> float: return TradeTable.trend_of(r)})
			cols.append({"id": "qty", "title": "Ilość", "width": 96.0, "sortable": false})
			cols.append({"id": "go", "title": "", "width": 150.0, "sortable": false})
			cols.append({"id": "auto", "title": "Auto", "width": 60.0, "sortable": false})
		return cols

	## Zmiana ceny względem ceny sprzed tygodnia (do strzałki ▲ ▼ i sortowania).
	static func trend_of(r: Dictionary) -> float:
		var h: Array = r.history
		if h.is_empty() or r.market == null:
			return 0.0
		var ref := float(h[maxi(0, h.size() - 7)].price)
		return float(r.market) / ref - 1.0 if ref > 0.0 else 0.0

	func _price_of(r: Dictionary) -> Variant:
		return r.market if place == "market" else r.skup

	static func fmt_qty(item: String, n: float) -> String:
		return J.str(J.round(n * 10.0) / 10.0) if item == "milk" else J.str(floorf(n))

	## Gracz właśnie pisze w polu tabeli – nie przebudowujemy jej pod palcem.
	func _typing() -> bool:
		var vp := get_viewport()
		if vp == null:
			return false
		var f := vp.gui_get_focus_owner()
		return f != null and f is LineEdit and f != search and is_ancestor_of(f)

	func refresh() -> void:
		if Game.sim == null or panel == null or _rendering:
			return
		var state: Dictionary = Game.sim.state
		var d := _data()
		var farm: Dictionary = Game.sim.player()
		# nic się nie ruszyło od ostatniego razu – nie liczymy cen wszystkich towarów 4 razy na sekundę
		var q := [floorf(float(state.time.minute) / 10.0), farm.inventory, farm.cash, farm.stall, farm.get("autoSell"), farm.animals.size(), farm.get("livestock", []).size(),
			farm.get("holding", []).size(), table.get("sort_col"), table.get("sort_desc")].hash()
		if _sig != "" and q == _quick:
			return
		_quick = q
		var forecast: bool = place == "market" and float(Params.param(d, farm, "marketForecast", 0.0)) >= 1.0
		_ctx = {
			"canTrade": place != "market" or (Market.is_market_open(state) and Progression.is_unlocked(d, farm, "market")),
			"forecast": forecast,
		}
		var all_rows: Array = Trade.trade_rows(state, d, farm)
		var rows: Array = all_rows.filter(func(r: Dictionary) -> bool: return place == "skup" or r.market != null)
		var sig_rows: Array = rows.map(func(r: Dictionary) -> Array: return [r.have, r.onStall, _price_of(r), r.ownPrice, r.demandLeft, r.auto, r.history.size()])
		var s := JSON.stringify([cat, query, show_all, open_item, edit_auto, _ctx, sig_rows, table.get("sort_col"), table.get("sort_desc")])
		if s == _sig:
			return
		if _sig != "" and _typing():
			_quick = 0
			return
		_sig = s
		_rendering = true
		_render(rows, state, farm)
		_rendering = false

	func _render(rows: Array, state: Dictionary, farm: Dictionary) -> void:
		var d := _data()
		_render_chips(rows)
		var list: Array = rows.filter(func(r: Dictionary) -> bool:
			return (cat == "all" or r.cat == cat) and (show_all or query != "" or float(r.have) > 0.0 or float(r.onStall) > 0.0 or r.auto != null or open_item == r.item))
		if query != "":
			list = list.filter(func(r: Dictionary) -> bool: return str(d.items[r.item].name).to_lower().contains(query))
		# domyślnie: najcenniejsze na górze (ilość × cena); kliknięty nagłówek sortuje po swojemu
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (float(a.have) + float(a.onStall)) * float(J.nz(_price_of(a), 0.0)) > (float(b.have) + float(b.onStall)) * float(J.nz(_price_of(b), 0.0)))
		_rows_by_item = {}
		for r in rows:
			_rows_by_item[r.item] = r
		table.call("set_rows", list, _cell, _row_sig)
		UIKit.set_text(empty_note, "" if not list.is_empty() else ("Nic nie pasuje." if show_all or query != ""
			else "Nie masz nic do sprzedania w tej kategorii (zaznacz „wszystkie towary”, żeby zobaczyć ceny)."))
		UIKit.set_visible(empty_note, list.is_empty())
		_render_detail(state, farm)
		UIKit.set_text(foot, "Kupujący wybierają tańsze stragany (trochę wolą gospodarzy z dobrą reputacją). Sprzedaż ponad dzisiejszy popyt zbija cenę. Niesprzedany towar wraca po targu do magazynu, zwierzęta zostają w budynkach."
			if place == "market" else "Skup kupuje wszystko – zawsze i bez limitu, ale taniej niż targ. Kliknij nazwę towaru, żeby zobaczyć wykres ceny; ⚙️ – automatyczna sprzedaż nadwyżek.")

	## Wszystko, co widać w wierszu – gdy się nie zmieni, wiersz zostaje.
	func _row_sig(r: Dictionary) -> Array:
		return [r.have, r.onStall, r.market, r.skup, r.ownPrice, r.demandLeft, r.auto, r.history.hash(), _ctx, open_item == r.item, edit_auto == r.item]

	func _render_chips(rows: Array) -> void:
		var d := _data()
		var counts := {}
		for r in rows:
			if float(r.have) > 0.0 or float(r.onStall) > 0.0:
				counts[r.cat] = int(counts.get(r.cat, 0)) + 1
		var cs := JSON.stringify([counts, cat])
		if cs == _chips_sig:
			return
		_chips_sig = cs
		UIKit.clear(chips)
		var cats: Array = [{"id": "all", "name": "Wszystko", "icon": "📦"}]
		cats.append_array(d.balance.trade.categories)
		for c in cats:
			var n := 0
			if c.id == "all":
				for v in counts.values():
					n += int(v)
			else:
				n = int(counts.get(c.id, 0))
			var id: String = c.id
			var b := UIKit.button("%s %s%s" % [c.icon, c.name, (" %d" % n) if n > 0 else ""], func() -> void:
				cat = id
				_sig = ""
				refresh(), "primary small" if cat == id else "soft small", str(c.name))
			chips.add_child(b)

	# ---------- komórki ----------

	func _cell(r: Dictionary, col: String) -> Variant:
		var node: Control = _cell_node(r, col)
		if node != null and float(r.have) <= 0.0 and float(r.onStall) <= 0.0 and col != "name":
			node.modulate.a = 0.6
		return node

	func _hbox(sep: int = 3, right: bool = false) -> HBoxContainer:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", sep)
		if right:
			h.alignment = BoxContainer.ALIGNMENT_END
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.mouse_filter = Control.MOUSE_FILTER_PASS
		return h

	func _small(text: String, variant: String = "Note") -> Label:
		var l := UIKit.label(text, variant)
		l.add_theme_font_size_override("font_size", 11)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return l

	func _cell_node(r: Dictionary, col: String) -> Control:
		var d := _data()
		var item: String = r.item
		var def: Dictionary = d.items[item]
		var unit := UITexts.unit_of(item)
		match col:
			"name":
				var h := _hbox(2)
				var b := UIKit.button("%s %s" % [def.get("icon", ""), def.get("name", item)], func() -> void:
					open_item = "" if open_item == item else item
					_sig = ""
					refresh()
					if open_item != "":
						K.scroll_to(detail), "soft small" if open_item == item else "ghost small", "Pokaż wykres ceny")
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.clip_text = true
				b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.add_theme_font_override("font", UITheme.font("extrabold"))
				h.add_child(b)
				if r.auto != null:
					var tag := _small("🤖", "")
					tag.tooltip_text = _auto_text(r)
					tag.mouse_filter = Control.MOUSE_FILTER_STOP
					h.add_child(tag)
				return h
			"have":
				var h := _hbox(3, true)
				h.add_child(UIKit.label(fmt_qty(item, float(r.have)), "Bold"))
				if float(r.onStall) > 0.0:
					h.add_child(_small("+%s na str." % J.str(r.onStall)))
				return h
			"price":
				var v := VBoxContainer.new()
				v.add_theme_constant_override("separation", -2)
				v.alignment = BoxContainer.ALIGNMENT_CENTER
				var h := _hbox(1, true)
				v.add_child(h)
				var price: Variant = _price_of(r)
				if place == "market":
					h.add_child(UIKit.label(UITexts.zl(r.market), "Bold"))
					h.add_child(_small("/" + unit))
					if _ctx.get("forecast", false):
						var fc: Variant = Market.forecast_price(Game.sim.state, d, item)
						if fc != null:
							var f := _small("🔮 " + UITexts.zl(fc.price))
							f.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
							f.tooltip_text = "🔮 Prognoza na najbliższy targ (Czytanie rynku)"
							f.mouse_filter = Control.MOUSE_FILTER_STOP
							v.add_child(f)
				else:
					h.add_child(UIKit.label(UITexts.zl(price) if float(J.nz(price, 0.0)) > 0.0 else "—", "Bold"))
					h.add_child(_small("/szt." if J.truthy(r.animal) else "/" + unit))
					if J.truthy(r.market):
						var m := _small("targ " + UITexts.zl(r.market))
						m.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
						v.add_child(m)
				return v
			"trend":
				var h := _hbox(2)
				var hist: Array = r.history
				if hist.is_empty():
					h.add_child(_small("—"))
				else:
					var vals: Array = hist.map(func(x: Dictionary) -> float: return float(x.price))
					vals.append(float(J.nz(r.market, J.nz(_price_of(r), 0.0))))
					var sp := UIKit.sparkline(vals, Color("#a0602e"), Vector2(64, 20))
					sp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					h.add_child(sp)
				var t := trend_of(r)
				if absf(t) >= 0.03:
					var arrow := UIKit.label("▲" if t > 0.0 else "▼", "NoteGood" if t > 0.0 else "NoteWarn")
					arrow.tooltip_text = "%s%s%% w tydzień" % ["+" if t > 0.0 else "", J.str(J.round(t * 100.0))]
					arrow.mouse_filter = Control.MOUSE_FILTER_STOP
					h.add_child(arrow)
				return h
			"mine":
				return _mine_cell(r)
			"qty":
				var sb := SpinBox.new()
				sb.min_value = 0.5 if item == "milk" else 1.0
				sb.step = 0.5 if item == "milk" else 1.0
				sb.max_value = 1000000.0
				sb.value = float(qty.get(item, maxf(1.0, floorf(float(r.have)))))
				sb.custom_minimum_size.x = 86
				sb.select_all_on_focus = true
				sb.alignment = HORIZONTAL_ALIGNMENT_CENTER
				sb.value_changed.connect(func(v: float) -> void: qty[item] = v)
				sb.set_meta("item", item)
				return sb
			"go":
				return _go_cell(r)
			"demand":
				var l := UIKit.label(J.str(r.demandLeft) if r.demandLeft != null else "—", "Note")
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				l.tooltip_text = "Ile jeszcze dziś kupią"
				l.mouse_filter = Control.MOUSE_FILTER_STOP
				return l
			"auto":
				var on := r.auto != null
				return UIKit.button("🤖" if on else "⚙️", func() -> void:
					edit_auto = "" if edit_auto == item else item
					_sig = ""
					refresh()
					if edit_auto != "":
						K.scroll_to(detail), "primary tiny" if on else ("soft tiny" if edit_auto == item else "tiny"), _auto_text(r) if on else "Automatyczna sprzedaż nadwyżek")
		return null

	## „Moja cena”: −5%, pole ceny, +5%, cena rynkowa.
	func _mine_cell(r: Dictionary) -> Control:
		var d := _data()
		var item: String = r.item
		var h := _hbox(3)
		var own: bool = r.ownPrice != null
		var step: float = d.balance.trade.stepPct
		var ask: float = float(J.nz(r.ask, 0.0))
		var set_price := func(p: Variant) -> void: panel.dispatch({"type": "marketSetPrice", "item": item, "price": p})
		h.add_child(UIKit.button("−5%", func() -> void: set_price.call(J.round(ask * (1.0 - step) * 100.0) / 100.0), "tiny", "Taniej o 5%"))
		var ed := LineEdit.new()
		ed.text = "%.2f" % ask
		ed.custom_minimum_size.x = 62
		ed.alignment = HORIZONTAL_ALIGNMENT_CENTER
		ed.select_all_on_focus = true
		ed.tooltip_text = "Twoja cena na straganie (zł/%s) – wpisz i naciśnij Enter" % UITexts.unit_of(item)
		ed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var submit := func(t: String) -> void:
			if _rendering or table.get("dropping"):
				return
			var v := t.strip_edges().replace(",", ".").to_float()
			if v > 0.0 and absf(v - ask) >= 0.005:
				set_price.call(J.round(v * 100.0) / 100.0)
		ed.text_submitted.connect(submit)
		ed.focus_exited.connect(func() -> void:
			if is_instance_valid(ed):
				submit.call(ed.text))
		h.add_child(ed)
		h.add_child(UIKit.button("+5%", func() -> void: set_price.call(J.round(ask * (1.0 + step) * 100.0) / 100.0), "tiny", "Drożej o 5%"))
		h.add_child(UIKit.button("rynkowa" if own else "✓ rynk.", func() -> void: set_price.call(null), "tiny" if own else "primary tiny",
			"Wróć do ceny rynkowej" if own else "Sprzedajesz po cenie rynkowej"))
		return h

	## Przycisk(i) sprzedaży: targ – Wystaw / Wszystko / ↩, skup – Sprzedaj / Wszystko.
	func _go_cell(r: Dictionary) -> Control:
		var item: String = r.item
		var have := float(r.have)
		var h := _hbox(3)
		var want := func() -> float:
			var v := float(qty.get(item, maxf(1.0, floorf(have))))
			var n := v if item == "milk" else floorf(v)
			return maxf(0.0, minf(have, n))
		if place == "market":
			var can: bool = _ctx.get("canTrade", false)
			var lst := UIKit.button("Wystaw", func() -> void:
				var n: float = want.call()
				if n > 0.0:
					panel.dispatch({"type": "marketList", "item": item, "qty": n}), "primary tiny", "Wystaw na stragan")
			var all := UIKit.button("Wszystko", func() -> void:
				if have > 0.0:
					panel.dispatch({"type": "marketList", "item": item, "qty": floorf(have)}), "tiny")
			var back := UIKit.button("↩", func() -> void: panel.dispatch({"type": "marketWithdraw", "item": item}), "tiny", "Zabierz ze straganu")
			var why := [Why.when(not can, UITexts.error_text("marketClosed")), Why.when(have < 1.0, "Nie masz tego towaru w magazynie.")]
			UIKit.gate(lst, why)
			UIKit.gate(all, why)
			UIKit.gate(back, [Why.when(float(r.onStall) <= 0.0, "Nic z tego nie leży na straganie.")])
			h.add_child(lst)
			h.add_child(all)
			h.add_child(back)
		else:
			var price := float(J.nz(r.skup, 0.0))
			var sell := UIKit.button("Sprzedaj", func() -> void:
				var n: float = want.call()
				if n > 0.0:
					panel.dispatch({"type": "skupSell", "item": item, "qty": n}), "primary tiny")
			var all := UIKit.button("Wszystko", func() -> void:
				if have > 0.0:
					panel.dispatch({"type": "skupSell", "item": item, "qty": have if item == "milk" else floorf(have)}), "tiny")
			var why := [Why.when(have <= 0.0, "Nie masz tego towaru w magazynie."), Why.when(have > 0.0 and not (price > 0.0), "Skup tego teraz nie przyjmuje.")]
			UIKit.gate(sell, why)
			UIKit.gate(all, why)
			h.add_child(sell)
			h.add_child(all)
		return h

	func _auto_text(r: Dictionary) -> String:
		var a: Variant = r.auto
		if a == null:
			return ""
		return "Automatycznie: ponad %s %s → %s" % [J.str(a.get("keep", 0.0)), UITexts.unit_of(r.item), "na targ" if a.get("to") == "market" else "do skupu"]

	# ---------- wykres i automatyczna sprzedaż (pod tabelą) ----------

	func _render_detail(state: Dictionary, farm: Dictionary) -> void:
		var d := _data()
		var ds := var_to_str([open_item, edit_auto, _rows_by_item.get(open_item), _rows_by_item.get(edit_auto), GameTime.day_of(state.time.minute, d), farm.get("helpers", []).size() > 0])
		if ds == _detail_sig:
			return
		_detail_sig = ds
		UIKit.clear(detail)
		if open_item != "" and _rows_by_item.has(open_item):
			var r: Dictionary = _rows_by_item[open_item]
			var def: Dictionary = d.items[open_item]
			var box := UIKit.boxed(detail, "Inset")
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", 4)
			box.add_child(v)
			var head := _hbox(6)
			v.add_child(head)
			var t := UIKit.label("📈 %s %s" % [def.get("icon", ""), def.get("name", open_item)], "Heading")
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(t)
			head.add_child(UIKit.button("✕", func() -> void:
				open_item = ""
				_sig = ""
				refresh(), "ghost tiny", "Zwiń wykres"))
			var cal := GameTime.calendar_of(state.time.minute, d)
			var fc: Variant = null
			if r.market != null and float(Params.param(d, farm, "marketForecast", 0.0)) >= 1.0:
				fc = Market.forecast_price(state, d, open_item)
			if fc != null and float(fc.day) <= float(cal.day):
				fc = null
			var hist: Array = r.history
			if not hist.is_empty():
				var ch := UIKit.price_chart(hist, {"day": cal.day, "price": float(J.nz(r.market, J.nz(_price_of(r), 0.0)))}, fc)
				ch.custom_minimum_size.y = 150
				v.add_child(ch)
			var txt := ("%s: tylko skup (%s/%s)." % [def.get("name", open_item), UITexts.zl(r.skup), UITexts.unit_of(open_item)]) if r.market == null \
				else "%s: cena targowa %s, skup płaci %s. Wykres – ceny z ostatnich 14 dni%s; zielone słupki – dni, gdy coś sprzedano." % [def.get("name", open_item), UITexts.zl(r.market), UITexts.zl(r.skup), " i prognoza" if fc != null else ""]
			v.add_child(UIKit.para(txt, "Note"))
		if edit_auto != "" and _rows_by_item.has(edit_auto):
			_auto_editor(_rows_by_item[edit_auto], farm)

	func _auto_editor(r: Dictionary, farm: Dictionary) -> void:
		var d := _data()
		var item: String = r.item
		var a: Dictionary = r.auto if r.auto != null else {"keep": 0.0, "to": "skup"}
		var box := UIKit.boxed(detail, "ChipGold")
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		box.add_child(v)
		v.add_child(UIKit.label("🤖 Automatyczna sprzedaż: %s" % UITexts.item_label(d, item), "Bold"))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 4)
		v.add_child(row)
		row.add_child(_mid_label("zostaw"))
		var keep := SpinBox.new()
		keep.min_value = 0
		keep.max_value = 1000000
		keep.value = float(a.get("keep", 0.0))
		keep.custom_minimum_size.x = 90
		keep.select_all_on_focus = true
		row.add_child(keep)
		row.add_child(_mid_label("%s, nadwyżkę sprzedawaj" % UITexts.unit_of(item)))
		var to := OptionButton.new()
		to.focus_mode = Control.FOCUS_NONE
		to.add_item("do skupu (codziennie)")
		to.set_item_metadata(0, "skup")
		if r.market != null:
			to.add_item("na targ (w dni targowe)")
			to.set_item_metadata(1, "market")
			if a.get("to") == "market":
				to.select(1)
		row.add_child(to)
		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		row.add_child(btns)
		btns.add_child(UIKit.button("Zapisz", func() -> void:
			keep.apply()
			panel.dispatch({"type": "setAutoSell", "item": item, "keep": maxf(0.0, floorf(keep.value)), "to": str(to.get_item_metadata(to.selected))})
			edit_auto = ""
			_sig = ""
			refresh(), "primary small"))
		if r.auto != null:
			btns.add_child(UIKit.button("Wyłącz", func() -> void:
				panel.dispatch({"type": "setAutoSell", "item": item, "to": null})
				edit_auto = ""
				_sig = ""
				refresh(), "small"))
		btns.add_child(UIKit.button("Anuluj", func() -> void:
			edit_auto = ""
			_sig = ""
			refresh(), "ghost small"))
		var fee: Dictionary = d.balance.trade
		var helper: bool = farm.get("helpers", []).size() > 0
		v.add_child(UIKit.para(("Sprzedaje Twój pomocnik – bez prowizji (do skupu o %s:00)." % J.str(fee.autoSellHour)) if helper
			else "Nie masz pomocnika – sprzedaje pośrednik: prowizja %s%% od skupu, %s za dzień na targu." % [J.str(J.round(float(fee.brokerFee) * 100.0)), UITexts.zl(fee.brokerMarketFee)], "Note"))

	func _mid_label(t: String) -> Label:
		var l := UIKit.label(t)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return l


## Nowa tabela handlu dla okna `panel`. place: "market" | "skup"; initial_cat – id kategorii (domyślnie wszystko).
static func create(panel: UIPanel, place: String, initial_cat: String = "all") -> Control:
	var t := TradeTable.new()
	t.name = "TradeTable"
	t.setup(panel, place, initial_cat)
	return t
