class_name DungeonGenerator
extends RefCounted
## Gerador procedural híbrido de dungeons.
## Implementa o pipeline descrito na seção 3.5 da monografia.
## As fases são expostas publicamente (phase_*) para permitir execução
## passo-a-passo animada no modo de depuração.

# === PARÂMETROS DE ENTRADA (seção 3.4.2) ===
var seed_value: int
var map_size: Vector2i
var min_room_size: int
var max_room_size: int
var min_partition_size: int
var loop_probability: float
var max_bsp_depth: int

# === ESTADO DA GERAÇÃO ===
var rng: RandomNumberGenerator
var grid: Array              # Matriz Cell[y][x]
var bsp_root: BSPNode
var graph: DungeonGraph
var template_library: TemplateLibrary
var metrics: Dictionary = {}

# Timing interno
var _start_time: int = 0

func _init() -> void:
	rng = RandomNumberGenerator.new()
	graph = DungeonGraph.new()
	template_library = TemplateLibrary.new()

func configure(
	p_seed: int = 0,
	p_map_size: Vector2i = Vector2i(Config.DEFAULT_MAP_WIDTH, Config.DEFAULT_MAP_HEIGHT),
	p_min_room: int = Config.DEFAULT_MIN_ROOM_SIZE,
	p_max_room: int = Config.DEFAULT_MAX_ROOM_SIZE,
	p_min_partition: int = Config.DEFAULT_MIN_PARTITION_SIZE,
	p_loop_prob: float = Config.DEFAULT_LOOP_PROBABILITY,
	p_max_depth: int = Config.DEFAULT_MAX_BSP_DEPTH
) -> void:
	seed_value = p_seed if p_seed != 0 else randi()
	map_size = p_map_size
	min_room_size = p_min_room
	max_room_size = p_max_room
	min_partition_size = p_min_partition
	loop_probability = p_loop_prob
	max_bsp_depth = p_max_depth

## Executa todas as fases em sequência (modo rápido).
## A ORDEM correta é:
##   1. Init → 2. BSP → 3. Instanciação → 4. Grafo/Corredores →
##   5. População semântica → 6. Atribuição de templates → 7. Escavação das salas
## (Os templates só podem ser escolhidos após sabermos o tipo semântico da sala.)
func generate() -> Dictionary:
	phase_initialize()
	phase_bsp()
	phase_instantiate_rooms()
	if graph.room_count() == 0:
		push_warning("Nenhuma sala foi gerada. Ajuste os parâmetros.")
		metrics = _compute_metrics(Time.get_ticks_msec() - _start_time)
		return {"grid": grid, "graph": graph, "metrics": metrics, "success": false}
	phase_build_graph_only()
	phase_populate_semantic()
	phase_assign_templates()
	phase_carve_rooms()
	phase_carve_corridors_only()
	phase_mark_special_cells()
	phase_fix_isolated_pockets()
	phase_mark_doors()
	phase_populate_interior()
	phase_decorate()
	return phase_finalize()

# ============================================================
# FASES PÚBLICAS — permitem execução passo-a-passo
# ============================================================

## FASE 1 — Inicialização: prepara RNG e aloca o grid.
func phase_initialize() -> void:
	_start_time = Time.get_ticks_msec()
	rng.seed = seed_value
	graph = DungeonGraph.new()
	grid = []
	for y in range(map_size.y):
		var row: Array = []
		for x in range(map_size.x):
			row.append(Config.CellType.EMPTY)
		grid.append(row)

## FASE 2 — Particionamento BSP: divide o espaço recursivamente.
func phase_bsp() -> void:
	var margin: int = 1
	bsp_root = BSPNode.new(Rect2i(
		margin, margin,
		map_size.x - 2 * margin,
		map_size.y - 2 * margin
	))
	bsp_root.split(min_partition_size, max_bsp_depth, rng)

## FASE 3 — Seleção e instanciação das salas (só define retângulo, sem template).
## O template será escolhido depois, quando soubermos o tipo semântico.
func phase_instantiate_rooms() -> void:
	var leaves: Array[BSPNode] = bsp_root.get_all_leaves()
	var next_room_id: int = 0

	for leaf in leaves:
		var padding: int = 1
		var max_w: int = min(leaf.rect.size.x - 2 * padding, max_room_size)
		var max_h: int = min(leaf.rect.size.y - 2 * padding, max_room_size)

		if max_w < min_room_size or max_h < min_room_size:
			continue

		var w: int = rng.randi_range(min_room_size, max_w)
		var h: int = rng.randi_range(min_room_size, max_h)
		var x: int = leaf.rect.position.x + padding + rng.randi_range(0, leaf.rect.size.x - 2 * padding - w)
		var y: int = leaf.rect.position.y + padding + rng.randi_range(0, leaf.rect.size.y - 2 * padding - h)

		var room_rect: Rect2i = Rect2i(x, y, w, h)
		# Tipo COMBAT é só o default; será reatribuído na fase semântica
		var room: Room = Room.new(next_room_id, room_rect, Config.RoomType.COMBAT)
		# Note: template_id permanece "" aqui; será atribuído após a fase semântica

		graph.add_room(room)
		leaf.room = room
		next_room_id += 1

## FASE 3.5 — Desenho físico das salas no grid (separado para animação).
func phase_carve_rooms() -> void:
	for room in graph.rooms:
		carve_single_room(room)

## Escava uma única sala no grid. Usado pela animação granular.
## Guarda no Room as posições de inimigos/tesouros/armadilhas definidas pelo
## template (marcadores garantidos). As células no grid ainda não recebem
## esses tipos — isso acontece em phase_populate_interior(), depois que
## corredores e outros templates já foram aplicados.
func carve_single_room(room: Room) -> void:
	var template: RoomTemplate = null
	if room.template_id != "":
		for t in template_library.all_templates:
			if t.id == room.template_id:
				template = t
				break

	if template == null:
		template = template_library.get_template_for(
			room.room_type,
			room.rect.size.x,
			room.rect.size.y,
			rng
		)

	if template != null:
		var result: Dictionary = template.apply_to_grid(grid, room.rect, rng)
		# Guarda as posições garantidas (definidas pelo pattern) no Room
		room.enemy_positions = _to_vec_array(result.get("enemy_positions", []))
		room.treasure_positions = _to_vec_array(result.get("treasure_positions", []))
		room.trap_positions = _to_vec_array(result.get("trap_positions", []))
		room.item_positions = _to_vec_array(result.get("item_positions", []))
	else:
		_carve_default_room(room.rect)

## Converte Array não-tipada em Array[Vector2i] (o retorno do template usa Array
## comum porque vem de um Dictionary).
func _to_vec_array(src: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for v in src:
		out.append(v)
	return out

## FASE 4.1 — Só constrói o grafo (sem escavar). Útil para animação.
func phase_build_graph_only() -> void:
	graph.build_mst()
	var loops_added: int = graph.add_random_loops(loop_probability, rng)
	metrics["loops_added"] = loops_added

## FASE 4.2 — Só escava os corredores (após grafo já existir).
func phase_carve_corridors_only() -> void:
	for edge in graph.edges:
		carve_single_corridor(edge)

## Escava um único corredor (uma aresta do grafo). Usado pela animação granular.
func carve_single_corridor(edge: Array) -> void:
	var r1: Room = graph.get_room_by_id(edge[0])
	var r2: Room = graph.get_room_by_id(edge[1])
	if r1 != null and r2 != null:
		_carve_corridor(r1.get_center(), r2.get_center())

## Calcula as células que um corredor atravessaria (sem modificar o grid).
## Usado pela animação célula-por-célula. O ponto de canto é determinístico
## para garantir que a animação e a escavação final produzam o mesmo traçado.
func corridor_cells_for_edge(edge: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var r1: Room = graph.get_room_by_id(edge[0])
	var r2: Room = graph.get_room_by_id(edge[1])
	if r1 == null or r2 == null:
		return cells

	var from: Vector2i = r1.get_center()
	var to: Vector2i = r2.get_center()

	# O sorteio deve ser determinístico — consumimos do mesmo RNG
	# para manter a seed reprodutível entre modos (instantâneo vs animado).
	var horizontal_first: bool = rng.randf() < 0.5
	var corner: Vector2i
	if horizontal_first:
		corner = Vector2i(to.x, from.y)
	else:
		corner = Vector2i(from.x, to.y)

	_append_line_cells(cells, from, corner)
	_append_line_cells(cells, corner, to)
	return cells

## Escava uma única célula de corredor (respeitando as regras de parede/porta).
## Usado pela animação quando queremos escavar um corredor célula a célula.
func carve_corridor_cell(pos: Vector2i) -> void:
	_carve_corridor_cell(pos.x, pos.y)

func _append_line_cells(out: Array[Vector2i], from: Vector2i, to: Vector2i) -> void:
	if from.x == to.x:
		var start: int = min(from.y, to.y)
		var finish: int = max(from.y, to.y)
		for y in range(start, finish + 1):
			out.append(Vector2i(from.x, y))
	elif from.y == to.y:
		var start: int = min(from.x, to.x)
		var finish: int = max(from.x, to.x)
		for x in range(start, finish + 1):
			out.append(Vector2i(x, from.y))

## FASE 5 — População semântica: atribui tipo (entrance, boss, etc.) a cada sala.
## NÃO marca as células ENTRANCE/EXIT ainda; isso é feito depois da escavação.
func phase_populate_semantic() -> void:
	if graph.room_count() == 0:
		return

	var entrance_room: Room = graph.rooms[0]
	for r in graph.rooms:
		var c: Vector2i = r.get_center()
		var ec: Vector2i = entrance_room.get_center()
		if c.x + c.y < ec.x + ec.y:
			entrance_room = r

	entrance_room.room_type = Config.RoomType.ENTRANCE
	graph.compute_depths(entrance_room.id)

	var boss_room: Room = graph.get_deepest_room()
	if boss_room != null and boss_room.id != entrance_room.id:
		boss_room.room_type = Config.RoomType.BOSS

	var candidate_rooms: Array[Room] = []
	for r in graph.rooms:
		if r.room_type == Config.RoomType.COMBAT:
			candidate_rooms.append(r)

	candidate_rooms.shuffle()

	var total: int = graph.room_count()
	var n_treasure: int = max(1, int(total * 0.15))
	var n_puzzle: int = int(total * 0.10)
	var n_rest: int = int(total * 0.15)

	var idx: int = 0
	for i in range(min(n_treasure, candidate_rooms.size() - idx)):
		candidate_rooms[idx].room_type = Config.RoomType.TREASURE
		idx += 1
	for i in range(min(n_puzzle, candidate_rooms.size() - idx)):
		candidate_rooms[idx].room_type = Config.RoomType.PUZZLE
		idx += 1
	for i in range(min(n_rest, candidate_rooms.size() - idx)):
		candidate_rooms[idx].room_type = Config.RoomType.REST
		idx += 1

## FASE 7 — Marca as células ENTRANCE e EXIT no grid.
## Deve ser chamada APÓS a escavação, senão essas marcas são sobrescritas.
func phase_mark_special_cells() -> void:
	var entrance_room: Room = null
	var boss_room: Room = null
	for r in graph.rooms:
		if r.room_type == Config.RoomType.ENTRANCE:
			entrance_room = r
		elif r.room_type == Config.RoomType.BOSS:
			boss_room = r

	if entrance_room != null:
		var ec: Vector2i = entrance_room.get_center()
		if _is_in_bounds(ec):
			grid[ec.y][ec.x] = Config.CellType.ENTRANCE

	if boss_room != null:
		var bc: Vector2i = boss_room.get_center()
		if _is_in_bounds(bc):
			grid[bc.y][bc.x] = Config.CellType.EXIT

## FASE 7.5 — Conecta bolsões de chão isolados dentro de cada sala.
## Alguns templates (especialmente os pequenos centralizados em salas maiores)
## criam áreas de chão cercadas por paredes que não têm conexão com o chão
## principal da sala. Essa fase detecta essas áreas via BFS e abre uma
## passagem em UMA parede para conectá-las.
##
## IMPORTANTE: um componente só é considerado 'bolsão isolado' se NÃO tiver
## acesso externo — ou seja, não toca uma porta (DOOR) nem está adjacente
## a um corredor (CORRIDOR) fora do retângulo da sala. Componentes que já
## têm acesso externo são deixados em paz, mesmo que estejam visualmente
## separados do componente principal dentro da sala.
func phase_fix_isolated_pockets() -> void:
	for room in graph.rooms:
		_fix_pockets_in_room(room)

## Localiza componentes conexos de chão dentro do retângulo da sala.
## Conecta ao componente principal APENAS os componentes sem acesso externo
## (que não tocam porta nem corredor adjacente).
func _fix_pockets_in_room(room: Room) -> void:
	var r: Rect2i = room.rect
	# Dimensões locais (0..r.size.x-1, 0..r.size.y-1)
	var lw: int = r.size.x
	var lh: int = r.size.y
	if lw < 3 or lh < 3:
		return

	# Matriz local de component_id (-1 = parede ou não-visitado)
	var comp_id: Array = []
	for i in range(lh):
		var row: Array = []
		for j in range(lw):
			row.append(-1)
		comp_id.append(row)

	# Descobre componentes de chão dentro do rect da sala.
	# NÃO sai do retângulo (salas adjacentes não "unem" artificialmente).
	var components: Array = []       # Array[Array[Vector2i]] em coords GLOBAIS
	var has_access: Array = []       # bool por componente: tem acesso externo?
	var next_id: int = 0

	for ly in range(lh):
		for lx in range(lw):
			if comp_id[ly][lx] != -1:
				continue
			var gx0: int = r.position.x + lx
			var gy0: int = r.position.y + ly
			if not _is_floor_like(gx0, gy0):
				continue
			# BFS iniciando daqui
			var comp: Array[Vector2i] = []
			var queue: Array = [[lx, ly]]
			comp_id[ly][lx] = next_id
			var component_has_access: bool = false

			while not queue.is_empty():
				var pair: Array = queue.pop_front()
				var cx: int = pair[0]
				var cy: int = pair[1]
				var ggx: int = r.position.x + cx
				var ggy: int = r.position.y + cy
				comp.append(Vector2i(ggx, ggy))

				# Se essa célula é porta, o componente tem acesso
				if grid[ggy][ggx] == Config.CellType.DOOR:
					component_has_access = true

				# Verifica vizinhos para duas coisas:
				# (1) expandir o BFS dentro do rect
				# (2) detectar corredor imediatamente FORA do rect
				for dir in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var nx: int = cx + dir[0]
					var ny: int = cy + dir[1]
					# Se o vizinho está FORA do rect, testa se é corredor
					if nx < 0 or nx >= lw or ny < 0 or ny >= lh:
						var outside_x: int = r.position.x + nx
						var outside_y: int = r.position.y + ny
						if _is_in_bounds(Vector2i(outside_x, outside_y)):
							var outside_cell: int = grid[outside_y][outside_x]
							if outside_cell == Config.CellType.CORRIDOR \
									or outside_cell == Config.CellType.DOOR:
								component_has_access = true
						continue
					# Vizinho dentro do rect: expansão normal do BFS
					if comp_id[ny][nx] != -1:
						continue
					var gn_x: int = r.position.x + nx
					var gn_y: int = r.position.y + ny
					if _is_floor_like(gn_x, gn_y):
						comp_id[ny][nx] = next_id
						queue.append([nx, ny])

			components.append(comp)
			has_access.append(component_has_access)
			next_id += 1

	if components.size() <= 1:
		return  # nada a fazer

	# Identifica os componentes 'principais' (que têm acesso externo).
	# Se nenhum tem acesso, elege o maior como principal.
	var main_components: Array = []
	for i in range(components.size()):
		if has_access[i]:
			main_components.append(components[i])

	if main_components.is_empty():
		# Caso degenerado: nenhum componente tem acesso externo.
		# Isso só ocorre se a sala está totalmente desconectada do mapa,
		# o que não deveria acontecer. Elege o maior como principal.
		var largest_idx: int = 0
		for i in range(1, components.size()):
			if components[i].size() > components[largest_idx].size():
				largest_idx = i
		main_components.append(components[largest_idx])

	# Une todos os componentes com acesso num único 'principal' (para a
	# função de conexão). Eles já são acessíveis — o que importa é achar
	# uma célula próxima dentre eles para conectar os bolsões.
	var unified_main: Array[Vector2i] = []
	for mc in main_components:
		for cell in mc:
			unified_main.append(cell)

	# Para cada componente SEM acesso externo, abre passagem até o principal
	for i in range(components.size()):
		if has_access[i]:
			continue  # já acessível, não mexe
		if components[i] == main_components[0] and main_components.size() == 1 \
				and not has_access[i]:
			# Foi eleito como principal no caso degenerado — não há ninguém
			# para conectar a ele. Pula.
			continue
		_connect_pocket(components[i], unified_main)

## Abre uma passagem (transforma parede em chão) entre o bolsão e o componente
## principal. Escolhe o par (célula do bolsão, célula do principal) com menor
## distância manhattan, e escava uma linha reta entre eles.
func _connect_pocket(pocket: Array, main_comp: Array) -> void:
	var best_a: Vector2i = pocket[0]
	var best_b: Vector2i = main_comp[0]
	var best_dist: int = 1_000_000

	for a in pocket:
		for b in main_comp:
			var d: int = abs(a.x - b.x) + abs(a.y - b.y)
			if d < best_dist:
				best_dist = d
				best_a = a
				best_b = b

	# Escava linha em L entre best_a e best_b. As células intermediárias
	# provavelmente são paredes — viram chão. Cruzamentos com outras paredes
	# também viram chão (não porta, porque é DENTRO da sala).
	_open_line_in_room(best_a, Vector2i(best_b.x, best_a.y))
	_open_line_in_room(Vector2i(best_b.x, best_a.y), best_b)

## Converte células ao longo de uma linha ortogonal para FLOOR, se forem WALL.
## Preserva portas, inimigos, tesouros etc. que por acaso estejam no caminho.
func _open_line_in_room(from: Vector2i, to: Vector2i) -> void:
	var dx: int = sign(to.x - from.x)
	var dy: int = sign(to.y - from.y)
	var cx: int = from.x
	var cy: int = from.y
	# Segurança contra loop infinito
	var safety: int = 0
	while (cx != to.x or cy != to.y) and safety < 1000:
		if _is_in_bounds(Vector2i(cx, cy)):
			if grid[cy][cx] == Config.CellType.WALL:
				grid[cy][cx] = Config.CellType.FLOOR
		if cx != to.x:
			cx += dx
		elif cy != to.y:
			cy += dy
		safety += 1
	# Garante a célula final
	if _is_in_bounds(to) and grid[to.y][to.x] == Config.CellType.WALL:
		grid[to.y][to.x] = Config.CellType.FLOOR

## Retorna true se a célula é chão ou uma variante caminhável.
## Usado pelo flood-fill: bolsões de qualquer tipo caminhável são candidatos.
func _is_floor_like(x: int, y: int) -> bool:
	if not _is_in_bounds(Vector2i(x, y)):
		return false
	var c: int = grid[y][x]
	return c == Config.CellType.FLOOR \
		or c == Config.CellType.CORRIDOR \
		or c == Config.CellType.DOOR \
		or c == Config.CellType.ENTRANCE \
		or c == Config.CellType.EXIT

## FASE 8 — Povoamento interno (sistema híbrido).
## Para cada sala:
##   (1) Aplica as posições garantidas pelo pattern (já estão no Room)
##   (2) Adiciona elementos extras conforme as densidades do template
##       (extra_enemy_density, trap_density, item_density, has_treasure)
## Respeita as restrições por tipo de sala.
func phase_populate_interior() -> void:
	for room in graph.rooms:
		var template: RoomTemplate = _find_template(room.template_id)

		# ─── 1. Valida e aplica posições garantidas do pattern ───

		# Inimigos só em COMBAT e BOSS
		if not _is_combat_like(room.room_type):
			room.enemy_positions.clear()
		# Itens só em COMBAT, PUZZLE e REST
		if not _items_allowed(room.room_type):
			room.item_positions.clear()
		# Armadilhas nas salas permitidas
		if not _traps_allowed(room.room_type):
			room.trap_positions.clear()

		for pos in room.enemy_positions:
			if _is_in_bounds(pos) and grid[pos.y][pos.x] == Config.CellType.FLOOR:
				grid[pos.y][pos.x] = Config.CellType.ENEMY

		for pos in room.treasure_positions:
			if _is_in_bounds(pos) and grid[pos.y][pos.x] == Config.CellType.FLOOR:
				grid[pos.y][pos.x] = Config.CellType.TREASURE

		for pos in room.trap_positions:
			if _is_in_bounds(pos) and grid[pos.y][pos.x] == Config.CellType.FLOOR:
				grid[pos.y][pos.x] = Config.CellType.TRAP

		for pos in room.item_positions:
			if _is_in_bounds(pos) and grid[pos.y][pos.x] == Config.CellType.FLOOR:
				grid[pos.y][pos.x] = Config.CellType.ITEM

		# ─── 2. Povoamento probabilístico extra ───
		if template == null:
			continue

		var free_cells: Array[Vector2i] = _collect_free_floor_cells(room)
		free_cells.shuffle()

		# Inimigos extras — só em COMBAT e BOSS
		if template.extra_enemy_density > 0.0 and _is_combat_like(room.room_type):
			var n_enemies: int = int(free_cells.size() * template.extra_enemy_density)
			for i in range(min(n_enemies, free_cells.size())):
				var pos: Vector2i = free_cells.pop_back()
				grid[pos.y][pos.x] = Config.CellType.ENEMY
				room.enemy_positions.append(pos)

		# Armadilhas extras — em COMBAT, PUZZLE, TREASURE
		if template.trap_density > 0.0 and _traps_allowed(room.room_type):
			var n_traps: int = int(free_cells.size() * template.trap_density)
			for i in range(min(n_traps, free_cells.size())):
				var pos: Vector2i = free_cells.pop_back()
				grid[pos.y][pos.x] = Config.CellType.TRAP
				room.trap_positions.append(pos)

		# Itens extras — em COMBAT, PUZZLE, REST
		if template.item_density > 0.0 and _items_allowed(room.room_type):
			var n_items: int = int(free_cells.size() * template.item_density)
			for i in range(min(n_items, free_cells.size())):
				var pos: Vector2i = free_cells.pop_back()
				grid[pos.y][pos.x] = Config.CellType.ITEM
				room.item_positions.append(pos)

		# Tesouro garantido: se o template marca has_treasure, a sala é BOSS
		# ou TREASURE, e ainda não há tesouro, tenta colocar. Tenta o centro
		# primeiro, depois qualquer célula livre como fallback.
		var must_have_treasure: bool = template.has_treasure or _treasure_required(room.room_type)
		if must_have_treasure and room.treasure_positions.is_empty():
			var placed: bool = _place_treasure_anywhere(room, free_cells)
			if not placed:
				# Última tentativa: qualquer célula livre da sala (mesmo se
				# free_cells acabou). Refaz a coleta.
				var retry: Array[Vector2i] = _collect_free_floor_cells(room)
				retry.shuffle()
				_place_treasure_anywhere(room, retry)

## Tenta colocar um tesouro na sala. Prefere o centro; senão, qualquer célula
## livre. Retorna true se conseguiu colocar.
func _place_treasure_anywhere(room: Room, free_cells: Array[Vector2i]) -> bool:
	var center: Vector2i = room.get_center()
	if _is_in_bounds(center) and grid[center.y][center.x] == Config.CellType.FLOOR:
		grid[center.y][center.x] = Config.CellType.TREASURE
		room.treasure_positions.append(center)
		return true
	# Fallback: pega qualquer célula livre
	if not free_cells.is_empty():
		var pos: Vector2i = free_cells.pop_back()
		grid[pos.y][pos.x] = Config.CellType.TREASURE
		room.treasure_positions.append(pos)
		return true
	return false

## Retorna true se a sala pode ter inimigos (apenas combate e boss)
func _is_combat_like(room_type: int) -> bool:
	return room_type == Config.RoomType.COMBAT or room_type == Config.RoomType.BOSS

## Retorna true se a sala pode ter armadilhas
func _traps_allowed(room_type: int) -> bool:
	return room_type == Config.RoomType.COMBAT \
		or room_type == Config.RoomType.PUZZLE \
		or room_type == Config.RoomType.TREASURE

## Retorna true se a sala pode ter itens (combat: loot, rest: suprimentos,
## puzzle: recompensa)
func _items_allowed(room_type: int) -> bool:
	return room_type == Config.RoomType.COMBAT \
		or room_type == Config.RoomType.PUZZLE \
		or room_type == Config.RoomType.REST

## Tipos de sala que devem OBRIGATORIAMENTE ter tesouro, mesmo que o template
## não marque has_treasure explicitamente.
func _treasure_required(room_type: int) -> bool:
	return room_type == Config.RoomType.TREASURE \
		or room_type == Config.RoomType.BOSS

## Coleta todas as células de chão LIVRES (não ocupadas por elementos)
## dentro dos limites da sala. Útil para povoamento probabilístico.
func _collect_free_floor_cells(room: Room) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(room.rect.size.y):
		for x in range(room.rect.size.x):
			var gx: int = room.rect.position.x + x
			var gy: int = room.rect.position.y + y
			if not _is_in_bounds(Vector2i(gx, gy)):
				continue
			if grid[gy][gx] == Config.CellType.FLOOR:
				out.append(Vector2i(gx, gy))
	return out

## Busca template registrado pelo ID
func _find_template(template_id: String) -> RoomTemplate:
	if template_id == "":
		return null
	for t in template_library.all_templates:
		if t.id == template_id:
			return t
	return null

## FASE 6 — Atribui templates a cada sala usando seu tipo semântico já definido.
## Deve ser chamada APÓS phase_populate_semantic().
func phase_assign_templates() -> void:
	for room in graph.rooms:
		var template: RoomTemplate = template_library.get_template_for(
			room.room_type,
			room.rect.size.x,
			room.rect.size.y,
			rng
		)
		if template != null:
			room.template_id = template.id

## FASE 9 — Decoração cosmética do mapa.
## Espalha detritos (RUBBLE) em algumas células de chão/corredor, de forma
## DETERMINÍSTICA (usa hash de posição + seed), sem consumir o RNG principal.
## Detritos são puramente visuais: não afetam jogabilidade nem colisão.
func phase_decorate() -> void:
	# Probabilidade de uma célula elegível virar detrito
	var rubble_prob_floor: float = 0.025      # 2.5% em salas
	var rubble_prob_corridor: float = 0.04    # 4% em corredores (mais "abandonado")

	for y in range(grid.size()):
		for x in range(grid[0].size()):
			var cell: int = grid[y][x]
			var prob: float = 0.0
			if cell == Config.CellType.FLOOR:
				prob = rubble_prob_floor
			elif cell == Config.CellType.CORRIDOR:
				prob = rubble_prob_corridor
			else:
				continue

			# Hash determinística de (x, y, seed) → float em [0, 1)
			if _deterministic_hash01(x, y) < prob:
				grid[y][x] = Config.CellType.RUBBLE

## Gera um valor pseudo-aleatório em [0, 1) a partir de (x, y, seed_value).
## É determinístico: dada a mesma seed, a mesma posição sempre produz o
## mesmo valor. Usa uma mistura simples de xorshift-like hash.
func _deterministic_hash01(x: int, y: int) -> float:
	var h: int = seed_value
	h = (h ^ (x * 374761393)) & 0x7FFFFFFF
	h = (h ^ (y * 668265263)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0x7FFFFFFF
	return float(h) / 2147483647.0

## FASE FINAL — calcula métricas e devolve o resultado empacotado.
func phase_finalize() -> Dictionary:
	var elapsed: int = Time.get_ticks_msec() - _start_time
	metrics = _compute_metrics(elapsed)
	return {
		"grid": grid,
		"graph": graph,
		"metrics": metrics,
		"success": true
	}

# ============================================================
# FUNÇÕES INTERNAS (escavação e métricas)
# ============================================================

func _carve_default_room(rect: Rect2i) -> void:
	for y in range(rect.size.y):
		for x in range(rect.size.x):
			var gx: int = rect.position.x + x
			var gy: int = rect.position.y + y
			if gy < 0 or gy >= grid.size() or gx < 0 or gx >= grid[0].size():
				continue
			if x == 0 or y == 0 or x == rect.size.x - 1 or y == rect.size.y - 1:
				grid[gy][gx] = Config.CellType.WALL
			else:
				grid[gy][gx] = Config.CellType.FLOOR

func _carve_corridor(from: Vector2i, to: Vector2i) -> void:
	var horizontal_first: bool = rng.randf() < 0.5
	var corner: Vector2i
	if horizontal_first:
		corner = Vector2i(to.x, from.y)
	else:
		corner = Vector2i(from.x, to.y)
	_carve_line(from, corner)
	_carve_line(corner, to)

func _carve_line(from: Vector2i, to: Vector2i) -> void:
	var x0: int = from.x
	var y0: int = from.y
	var x1: int = to.x
	var y1: int = to.y

	if x0 == x1:
		var start: int = min(y0, y1)
		var finish: int = max(y0, y1)
		for y in range(start, finish + 1):
			_carve_corridor_cell(x0, y)
	elif y0 == y1:
		var start: int = min(x0, x1)
		var finish: int = max(x0, x1)
		for x in range(start, finish + 1):
			_carve_corridor_cell(x, y0)

## FASE 8 — Identifica células CORRIDOR que são realmente portas (transições
## legítimas entre corredor e sala) e as promove a DOOR.
##
## Algoritmo em duas etapas:
##
## ETAPA 1 — identifica candidatas a DOOR:
##   uma célula CORRIDOR vira candidata se:
##   (a) está dentro do retângulo de alguma sala, E
##   (b) tem pelo menos um vizinho 4-conectado do tipo FLOOR, E
##   (c) tem pelo menos um vizinho 4-conectado do tipo CORRIDOR
##
## ETAPA 2 — consolida portas contíguas:
##   quando várias candidatas são vizinhas (formam uma "fenda" espessa),
##   mantém apenas UMA delas como DOOR (a primeira da componente conectada)
##   e converte as demais em CORRIDOR. Isso evita ver 3-4 portas
##   amarelas consecutivas onde logicamente há apenas uma abertura.
##
## Resultado: tipicamente 2 portas por corredor (entrada na sala A + entrada
## na sala B), totalizando ~2 × edge_count portas no mapa.
func phase_mark_doors() -> void:
	# Mapa espacial célula→sala (célula fora de qualquer sala = -1)
	var cell_to_room: Array = []
	for y in range(grid.size()):
		var row: Array = []
		for x in range(grid[0].size()):
			row.append(-1)
		cell_to_room.append(row)

	for room in graph.rooms:
		var r: Rect2i = room.rect
		for dy in range(r.size.y):
			for dx in range(r.size.x):
				var gx: int = r.position.x + dx
				var gy: int = r.position.y + dy
				if gy >= 0 and gy < cell_to_room.size() \
						and gx >= 0 and gx < cell_to_room[0].size():
					cell_to_room[gy][gx] = room.id

	# ETAPA 1: identifica candidatas a porta
	var candidates: Array = []  # Array[Vector2i]
	var is_candidate: Dictionary = {}  # "x,y" → true (para lookup rápido)

	for y in range(grid.size()):
		for x in range(grid[0].size()):
			if grid[y][x] != Config.CellType.CORRIDOR:
				continue
			if cell_to_room[y][x] == -1:
				continue
			var has_floor: bool = false
			var has_corr: bool = false
			for dir in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nx: int = x + dir[0]
				var ny: int = y + dir[1]
				if ny < 0 or ny >= grid.size():
					continue
				if nx < 0 or nx >= grid[0].size():
					continue
				var nc: int = grid[ny][nx]
				if nc == Config.CellType.FLOOR:
					has_floor = true
				elif nc == Config.CellType.CORRIDOR:
					has_corr = true
				if has_floor and has_corr:
					break
			if has_floor and has_corr:
				candidates.append(Vector2i(x, y))
				is_candidate["%d,%d" % [x, y]] = true

	# ETAPA 2: para cada componente conexo de candidatas, promove apenas
	# UMA a DOOR e converte as outras em CORRIDOR simples.
	var visited: Dictionary = {}
	for c in candidates:
		var key: String = "%d,%d" % [c.x, c.y]
		if visited.has(key):
			continue
		# BFS sobre candidatas contíguas (8-conectado para capturar
		# "fendas" diagonais como uma única abertura)
		var component: Array = []
		var queue: Array = [c]
		visited[key] = true
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_front()
			component.append(cur)
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var nx: int = cur.x + dx
					var ny: int = cur.y + dy
					var nkey: String = "%d,%d" % [nx, ny]
					if visited.has(nkey):
						continue
					if not is_candidate.has(nkey):
						continue
					visited[nkey] = true
					queue.append(Vector2i(nx, ny))

		# Promove apenas a primeira célula da componente a DOOR; as demais
		# ficam como CORRIDOR. A "primeira" é escolhida como a de menor
		# coordenada (determinístico para a mesma seed).
		component.sort_custom(func(a, b): return (a.y * 10000 + a.x) < (b.y * 10000 + b.x))
		for i in range(component.size()):
			var p: Vector2i = component[i]
			if i == 0:
				grid[p.y][p.x] = Config.CellType.DOOR
			# else: já é CORRIDOR, não mexe

func _carve_corridor_cell(x: int, y: int) -> void:
	if x < 0 or y < 0 or y >= grid.size() or x >= grid[0].size():
		return

	var current: int = grid[y][x]
	match current:
		Config.CellType.EMPTY:
			grid[y][x] = Config.CellType.CORRIDOR
		Config.CellType.WALL:
			# Toda parede atravessada vira CORRIDOR. A identificação do
			# que é DOOR (transição legítima corredor ↔ sala) é feita
			# em phase_mark_doors(), depois da escavação completa.
			grid[y][x] = Config.CellType.CORRIDOR
		Config.CellType.FLOOR:
			pass
		_:
			pass

func _is_in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.y < grid.size() and p.x < grid[0].size()

func _compute_metrics(elapsed_ms: int) -> Dictionary:
	var m: Dictionary = {}

	m["seed"] = seed_value
	m["generation_time_ms"] = elapsed_ms
	m["map_width"] = map_size.x
	m["map_height"] = map_size.y
	m["room_count"] = graph.room_count()
	m["edge_count"] = graph.edge_count()
	m["is_connected"] = graph.is_fully_connected()
	m["loops_added"] = metrics.get("loops_added", 0)
	
	@warning_ignore("integer_division")
	var max_edges: int = graph.room_count() * (graph.room_count() - 1) / 2
	m["connectivity_ratio"] = float(graph.edge_count()) / float(max(1, max_edges))

	var floor_count: int = 0
	@warning_ignore("unused_variable")
	var wall_count: int = 0
	var corridor_count: int = 0
	var door_count: int = 0
	for row in grid:
		for cell in row:
			match cell:
				# Qualquer célula caminhável conta como área de chão
				Config.CellType.FLOOR, Config.CellType.ENTRANCE, Config.CellType.EXIT, \
				Config.CellType.ENEMY, Config.CellType.TREASURE, Config.CellType.TRAP, \
				Config.CellType.ITEM, Config.CellType.RUBBLE:
					floor_count += 1
				Config.CellType.WALL:
					wall_count += 1
				Config.CellType.CORRIDOR:
					corridor_count += 1
				Config.CellType.DOOR:
					door_count += 1

	var total_cells: int = map_size.x * map_size.y
	m["floor_ratio"] = float(floor_count) / float(total_cells)
	m["corridor_ratio"] = float(corridor_count) / float(total_cells)
	m["door_count"] = door_count

	var type_counts: Dictionary = {}
	for r in graph.rooms:
		type_counts[r.room_type] = type_counts.get(r.room_type, 0) + 1

	var entropy: float = 0.0
	var n: float = float(graph.room_count())
	if n > 0:
		for t in type_counts:
			var p: float = float(type_counts[t]) / n
			if p > 0:
				entropy -= p * log(p) / log(2.0)
	m["room_type_entropy"] = entropy
	m["room_type_distribution"] = type_counts

	# Distribuição de templates usados (métrica de variedade visual)
	var template_counts: Dictionary = {}
	for r in graph.rooms:
		if r.template_id != "":
			template_counts[r.template_id] = template_counts.get(r.template_id, 0) + 1
	m["template_distribution"] = template_counts
	m["unique_templates_used"] = template_counts.size()
	m["templates_available"] = template_library.count()

	# === Métricas de povoamento interno ===
	var total_enemies: int = 0
	var total_treasures: int = 0
	var total_traps: int = 0
	var total_items: int = 0
	for r in graph.rooms:
		total_enemies += r.enemy_positions.size()
		total_treasures += r.treasure_positions.size()
		total_traps += r.trap_positions.size()
		total_items += r.item_positions.size()
	m["total_enemies"] = total_enemies
	m["total_treasures"] = total_treasures
	m["total_traps"] = total_traps
	m["total_items"] = total_items

	var depth_sum: int = 0
	var max_depth: int = 0
	for r in graph.rooms:
		if r.depth >= 0:
			depth_sum += r.depth
			max_depth = max(max_depth, r.depth)
	m["average_depth"] = float(depth_sum) / float(max(1, graph.room_count()))
	m["max_depth"] = max_depth

	var degree_sum: int = 0
	for r in graph.rooms:
		degree_sum += r.connections.size()
	m["average_degree"] = float(degree_sum) / float(max(1, graph.room_count()))

	return m
