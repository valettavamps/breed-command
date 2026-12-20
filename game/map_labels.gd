extends RefCounted
## Campaign label-plate placement. Visual layout only.

const PIN_RADIUS := 10.0
const GAP := 3.0


static func plate_size(text: String, font_size: int, min_w: float, max_w: float, height: float) -> Vector2:
	var font := ThemeDB.fallback_font
	var w := min_w
	if font != null:
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 12.0
	w = clampf(w, min_w, max_w)
	return Vector2(w, height)


static func layout(pins: Array, bounds: Rect2, blocked: Array = [], min_w := 78.0, max_w := 168.0, plate_h := 22.0, font_size := 11, pin_radius := 10.0) -> Array:
	var placed: Array = []
	var out: Array = []
	for pin in pins:
		var row: Dictionary = pin
		var at: Vector2 = row.get("at", Vector2.ZERO)
		var name := str(row.get("name", ""))
		var size := plate_size(name, font_size, min_w, max_w, plate_h)
		var plate := _best_plate(at, size, bounds, blocked, placed, pins, pin_radius)
		placed.append(plate)
		out.append({
			"id": str(row.get("id", "")),
			"name": name,
			"at": at,
			"plate": plate,
		})
	_separate(out, bounds, blocked, pins, pin_radius)
	return out


static func overlap_count(plates: Array) -> int:
	var n := 0
	for i in plates.size():
		var a: Rect2 = plates[i]
		for j in range(i + 1, plates.size()):
			var b: Rect2 = plates[j]
			if a.grow(-0.5).intersects(b.grow(-0.5)):
				n += 1
	return n


static func plates_of(rows: Array) -> Array:
	var plates: Array = []
	for row in rows:
		plates.append((row as Dictionary).get("plate", Rect2()))
	return plates


static func _best_plate(at: Vector2, size: Vector2, bounds: Rect2, blocked: Array, placed: Array, pins: Array, pin_radius: float) -> Rect2:
	var candidates: Array = _candidates(at, size, pin_radius)
	var best := _clamp_plate(candidates[0], bounds)
	var best_score := 1.0e9
	for cand in candidates:
		var plate := _clamp_plate(cand, bounds)
		var score := _score(plate, at, placed, blocked, pins, pin_radius)
		if score < best_score:
			best_score = score
			best = plate
			if score <= 0.0:
				return plate
	return best


static func _candidates(at: Vector2, size: Vector2, pin_radius: float) -> Array:
	var w := size.x
	var h := size.y
	var gap := pin_radius + GAP
	return [
		Rect2(at.x - w * 0.5, at.y - gap - h, w, h),
		Rect2(at.x - w * 0.5, at.y + gap, w, h),
		Rect2(at.x + gap, at.y - h * 0.5, w, h),
		Rect2(at.x - gap - w, at.y - h * 0.5, w, h),
		Rect2(at.x + gap, at.y - gap - h, w, h),
		Rect2(at.x - gap - w, at.y - gap - h, w, h),
		Rect2(at.x + gap, at.y + gap, w, h),
		Rect2(at.x - gap - w, at.y + gap, w, h),
		Rect2(at.x - w * 0.5, at.y - gap - h - 18.0, w, h),
		Rect2(at.x - w * 0.5, at.y + gap + 18.0, w, h),
		Rect2(at.x + gap + 18.0, at.y - h * 0.5, w, h),
		Rect2(at.x - gap - w - 18.0, at.y - h * 0.5, w, h),
	]


static func _clamp_plate(plate: Rect2, bounds: Rect2) -> Rect2:
	var x := plate.position.x
	var y := plate.position.y
	if x < bounds.position.x:
		x = bounds.position.x
	if y < bounds.position.y:
		y = bounds.position.y
	if x + plate.size.x > bounds.position.x + bounds.size.x:
		x = bounds.position.x + bounds.size.x - plate.size.x
	if y + plate.size.y > bounds.position.y + bounds.size.y:
		y = bounds.position.y + bounds.size.y - plate.size.y
	return Rect2(x, y, plate.size.x, plate.size.y)


static func _score(plate: Rect2, at: Vector2, placed: Array, blocked: Array, pins: Array, pin_radius: float) -> float:
	var score := plate.get_center().distance_to(at) * 0.02
	for other in placed:
		var hit := plate.intersection(other)
		if hit.size.x > 0.0 and hit.size.y > 0.0:
			score += 80.0 + hit.size.x * hit.size.y
	for block in blocked:
		var hit_b: Rect2 = plate.intersection(block)
		if hit_b.size.x > 0.0 and hit_b.size.y > 0.0:
			score += 120.0 + hit_b.size.x * hit_b.size.y
	for pin in pins:
		var pin_at: Vector2 = (pin as Dictionary).get("at", Vector2.ZERO)
		var pin_rect := Rect2(pin_at.x - pin_radius, pin_at.y - pin_radius, pin_radius * 2.0, pin_radius * 2.0)
		var hit_p := plate.intersection(pin_rect)
		if hit_p.size.x > 0.0 and hit_p.size.y > 0.0:
			score += 90.0 + hit_p.size.x * hit_p.size.y
	return score


static func pin_overlap_count(rows: Array, pin_radius := 10.0) -> int:
	var n := 0
	for row in rows:
		var plate: Rect2 = (row as Dictionary).get("plate", Rect2())
		for pin in rows:
			var at: Vector2 = (pin as Dictionary).get("at", Vector2.ZERO)
			var pin_rect := Rect2(at.x - pin_radius, at.y - pin_radius, pin_radius * 2.0, pin_radius * 2.0)
			if plate.grow(-0.5).intersects(pin_rect):
				n += 1
	return n


static func _separate(rows: Array, bounds: Rect2, blocked: Array, pins: Array, pin_radius: float) -> void:
	for _pass in 8:
		var moved := false
		for i in rows.size():
			var a: Rect2 = rows[i]["plate"]
			for j in rows.size():
				if i == j:
					continue
				var b: Rect2 = rows[j]["plate"]
				if not a.grow(-0.5).intersects(b.grow(-0.5)):
					continue
				var push := (a.get_center() - b.get_center())
				if push.length() < 0.1:
					push = Vector2(0, -1 if i < j else 1)
				push = push.normalized() * 6.0
				a.position += push
				a = _clamp_plate(a, bounds)
				rows[i]["plate"] = a
				moved = true
			for block in blocked:
				var hit: Rect2 = a.intersection(block)
				if hit.size.x > 0.0 and hit.size.y > 0.0:
					if a.get_center().x >= (block as Rect2).get_center().x:
						a.position.x += hit.size.x + GAP
					else:
						a.position.x -= hit.size.x + GAP
					a = _clamp_plate(a, bounds)
					rows[i]["plate"] = a
					moved = true
			for pin in pins:
				var pin_at: Vector2 = (pin as Dictionary).get("at", Vector2.ZERO)
				var pin_rect := Rect2(pin_at.x - pin_radius, pin_at.y - pin_radius, pin_radius * 2.0, pin_radius * 2.0)
				var hit_p := a.intersection(pin_rect)
				if hit_p.size.x > 0.0 and hit_p.size.y > 0.0:
					var away := a.get_center() - pin_at
					if away.length() < 0.1:
						away = Vector2(0, -1)
					a.position += away.normalized() * (pin_radius + GAP)
					a = _clamp_plate(a, bounds)
					rows[i]["plate"] = a
					moved = true
		if not moved:
			return
