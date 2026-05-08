class_name DungeonExporter
extends RefCounted
## Serialização de dungeons geradas para formatos consumíveis externamente.
##
## Formatos suportados:
##   - JSON  : portátil (qualquer linguagem/engine), descrito em docs/FORMAT.md
##   - TRES  : Godot Resource nativo, carregável via load() em outros projetos
##
## A estrutura serializada inclui:
##   1. Metadata (seed, dimensões, versão do formato, timestamp)
##   2. Grid de tipos de célula (matriz 2D de inteiros)
##   3. Matriz de colisão (matriz 2D de booleans — true = bloqueia passagem)
##   4. Lista de salas com tipo, retângulo, template usado e povoamento
##   5. Lista de arestas (conexões entre salas)
##   6. Estatísticas agregadas

const FORMAT_VERSION: String = "1.0.0"

## Exporta a dungeon completa como JSON (retorna a string serializada).
## Use save_json_to_file() para gravar em disco.
static func to_json(
	grid: Array,
	graph: DungeonGraph,
	metrics: Dictionary,
	seed_value: int,
	map_size: Vector2i
) -> String:
	var data: Dictionary = _build_export_dict(grid, graph, metrics, seed_value, map_size)
	return JSON.stringify(data, "\t")

## Grava a dungeon como arquivo JSON no caminho especificado.
## Retorna OK em sucesso, ou um código de erro de FileAccess.
static func save_json_to_file(
	path: String,
	grid: Array,
	graph: DungeonGraph,
	metrics: Dictionary,
	seed_value: int,
	map_size: Vector2i
) -> int:
	var json_text: String = to_json(grid, graph, metrics, seed_value, map_size)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(json_text)
	file.close()
	return OK

## Exporta a dungeon como Godot Resource (.tres).
## Carregável em outros projetos Godot via `load("res://caminho.tres")`.
static func save_resource_to_file(
	path: String,
	grid: Array,
	graph: DungeonGraph,
	metrics: Dictionary,
	seed_value: int,
	map_size: Vector2i
) -> int:
	var resource: Resource = Resource.new()
	resource.set_meta("dungeon_data", _build_export_dict(grid, graph, metrics, seed_value, map_size))
	var err: int = ResourceSaver.save(resource, path)
	return err

# ==========================================================================
# INTERNO — construção do dicionário serializável
# ==========================================================================

static func _build_export_dict(
	grid: Array,
	graph: DungeonGraph,
	metrics: Dictionary,
	seed_value: int,
	map_size: Vector2i
) -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"metadata": _build_metadata(metrics, seed_value, map_size),
		"grid": _serialize_grid(grid),
		"collision_mask": _build_collision_mask(grid),
		"cell_legend": _build_cell_legend(),
		"rooms": _serialize_rooms(graph),
		"edges": _serialize_edges(graph),
		"statistics": _serialize_statistics(metrics)
	}

static func _build_metadata(metrics: Dictionary, seed_value: int, map_size: Vector2i) -> Dictionary:
	return {
		"seed": seed_value,
		"map_width": map_size.x,
		"map_height": map_size.y,
		"generation_time_ms": metrics.get("generation_time_ms", 0),
		"generated_at": Time.get_datetime_string_from_system(),
		"generator_info": {
			"name": "Hybrid BSP+Graph Dungeon Generator",
			"source": "TCC UNAERP 2025 - João Pedro Ferreira Beirigo"
		}
	}

## Grid de tipos de célula como array 2D de inteiros.
## Consulte "cell_legend" na estrutura para mapear inteiros → tipos.
static func _serialize_grid(grid: Array) -> Array:
	var out: Array = []
	for row in grid:
		var line: Array = []
		for cell in row:
			line.append(int(cell))
		out.append(line)
	return out

## Matriz de colisão: true = bloqueado (parede/vazio), false = caminhável.
## Permite que o consumidor implemente colisões sem precisar entender os
## tipos semânticos — útil para engines não-Godot.
static func _build_collision_mask(grid: Array) -> Array:
	var out: Array = []
	for row in grid:
		var line: Array = []
		for cell in row:
			# Todas as células walkable são false (não bloqueiam);
			# apenas EMPTY e WALL bloqueiam.
			var blocks: bool = (cell == Config.CellType.EMPTY \
				or cell == Config.CellType.WALL)
			line.append(blocks)
		out.append(line)
	return out

## Dicionário de tradução dos inteiros do grid para strings legíveis.
## Útil para documentação e debug.
static func _build_cell_legend() -> Dictionary:
	return {
		str(Config.CellType.EMPTY):    "empty",
		str(Config.CellType.FLOOR):    "floor",
		str(Config.CellType.WALL):     "wall",
		str(Config.CellType.DOOR):     "door",
		str(Config.CellType.CORRIDOR): "corridor",
		str(Config.CellType.ENTRANCE): "entrance",
		str(Config.CellType.EXIT):     "exit",
		str(Config.CellType.ENEMY):    "enemy_spawn",
		str(Config.CellType.TREASURE): "treasure",
		str(Config.CellType.TRAP):     "trap",
		str(Config.CellType.ITEM):     "item",
		str(Config.CellType.RUBBLE):   "rubble"
	}

static func _serialize_rooms(graph: DungeonGraph) -> Array:
	var out: Array = []
	if graph == null:
		return out
	for room in graph.rooms:
		out.append({
			"id": room.id,
			"type": _room_type_to_string(room.room_type),
			"template_id": room.template_id,
			"rect": {
				"x": room.rect.position.x,
				"y": room.rect.position.y,
				"width": room.rect.size.x,
				"height": room.rect.size.y
			},
			"center": {
				"x": room.get_center().x,
				"y": room.get_center().y
			},
			"depth_from_entrance": room.depth,
			"connections": room.connections.duplicate(),
			"contents": {
				"enemies": _vec_array_to_dicts(room.enemy_positions),
				"treasures": _vec_array_to_dicts(room.treasure_positions),
				"traps": _vec_array_to_dicts(room.trap_positions),
				"items": _vec_array_to_dicts(room.item_positions)
			}
		})
	return out

static func _serialize_edges(graph: DungeonGraph) -> Array:
	var out: Array = []
	if graph == null:
		return out
	for edge in graph.edges:
		out.append({
			"from_room": int(edge[0]),
			"to_room": int(edge[1])
		})
	return out

static func _serialize_statistics(metrics: Dictionary) -> Dictionary:
	var room_type_dist: Dictionary = {}
	var raw_dist: Dictionary = metrics.get("room_type_distribution", {})
	for key in raw_dist:
		room_type_dist[_room_type_to_string(int(key))] = raw_dist[key]

	return {
		"room_count": metrics.get("room_count", 0),
		"edge_count": metrics.get("edge_count", 0),
		"loops_added": metrics.get("loops_added", 0),
		"average_degree": metrics.get("average_degree", 0.0),
		"max_depth": metrics.get("max_depth", 0),
		"average_depth": metrics.get("average_depth", 0.0),
		"connectivity_ratio": metrics.get("connectivity_ratio", 0.0),
		"is_fully_connected": metrics.get("is_connected", false),
		"floor_ratio": metrics.get("floor_ratio", 0.0),
		"corridor_ratio": metrics.get("corridor_ratio", 0.0),
		"door_count": metrics.get("door_count", 0),
		"total_enemies": metrics.get("total_enemies", 0),
		"total_treasures": metrics.get("total_treasures", 0),
		"total_traps": metrics.get("total_traps", 0),
		"total_items": metrics.get("total_items", 0),
		"room_type_entropy_bits": metrics.get("room_type_entropy", 0.0),
		"room_type_distribution": room_type_dist,
		"unique_templates_used": metrics.get("unique_templates_used", 0)
	}

# ==========================================================================
# HELPERS
# ==========================================================================

static func _room_type_to_string(room_type: int) -> String:
	if room_type >= 0 and room_type < Config.RoomType.size():
		return Config.RoomType.keys()[room_type].to_lower()
	return "unknown"

static func _vec_array_to_dicts(arr: Array) -> Array:
	var out: Array = []
	for v in arr:
		out.append({"x": v.x, "y": v.y})
	return out
