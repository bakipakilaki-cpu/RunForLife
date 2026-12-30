class_name Paths
## Ways through Sky Harbor for players who are not steered by a person.

static var _grid := {}              # closed bridge -> AStarGrid2D

static func _map(closed: int) -> AStarGrid2D:
	if not _grid.has(closed):
		var g := AStarGrid2D.new()
		g.region = Rect2i(-58, -56, 118, 114)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.update()
		for x in range(-58, 60):
			for y in range(-56, 58):
				if not Harbor.can_stand(Vector2(x, y), closed):
					g.set_point_solid(Vector2i(x, y))
		_grid[closed] = g
	return _grid[closed]

static func find(from: Vector2, to: Vector2, closed := -1) -> PackedVector2Array:
	var g := _map(closed)
	var a := _free(g, from)
	var b := _free(g, to)
	var way := g.get_point_path(a, b)
	if way.is_empty():
		return way
	way.remove_at(0)
	way.append(to)
	return way

static func _free(g: AStarGrid2D, p: Vector2) -> Vector2i:
	var c := Vector2i(p.round())
	var best := c
	var far := INF
	for x in range(-2, 3):
		for y in range(-2, 3):
			var q := c + Vector2i(x, y)
			if g.is_in_boundsv(q) and not g.is_point_solid(q) and Vector2(q).distance_to(p) < far:
				far = Vector2(q).distance_to(p)
				best = q
	return best
