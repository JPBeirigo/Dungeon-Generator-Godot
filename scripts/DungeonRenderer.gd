class_name DungeonRenderer
extends Node2D
## Módulo de visualização da dungeon gerada (Módulo 3 da arquitetura).
## Renderiza o grid e sobrepõe informações de debug (grafo, partições BSP).

var grid: Array = []
var graph: DungeonGraph = null
var bsp_root: BSPNode = null
var tile_size: int = Config.TILE_SIZE

# Flags de visualização
var show_grid: bool = true
var show_graph_overlay: bool = true
var show_room_labels: bool = true
var show_bsp_partitions: bool = false
var show_template_labels: bool = false  # Nome do template em cada sala

# Durante a animação, só uma parte das arestas do grafo pode estar pronta
# para desenho. Este inteiro limita quantas arestas são desenhadas.
# -1 = todas (padrão). Usado pelo modo animado.
var graph_edges_limit: int = -1
# Quantas salas do grafo desenhar (limite)
var graph_rooms_limit: int = -1
# Quantos cortes BSP desenhar (em ordem BFS). -1 = todos.
var bsp_cuts_limit: int = -1

func set_dungeon_data(p_grid: Array, p_graph: DungeonGraph, p_bsp_root: BSPNode = null) -> void:
	grid = p_grid
	graph = p_graph
	bsp_root = p_bsp_root
	graph_edges_limit = -1
	graph_rooms_limit = -1
	bsp_cuts_limit = -1
	queue_redraw()

## Atualiza apenas o grid (usado no modo animado para mostrar progresso).
func update_grid(p_grid: Array) -> void:
	grid = p_grid
	queue_redraw()

## Define a árvore BSP a ser renderizada (usado na animação antes do grid completo).
func set_bsp_root(p_bsp_root: BSPNode) -> void:
	bsp_root = p_bsp_root
	queue_redraw()

## Define o grafo sem mudar o grid (usado durante a animação).
func set_graph(p_graph: DungeonGraph, edges_limit: int = -1, rooms_limit: int = -1) -> void:
	graph = p_graph
	graph_edges_limit = edges_limit
	graph_rooms_limit = rooms_limit
	queue_redraw()

## Define quantos cortes BSP devem ser desenhados (em ordem BFS).
## Usado pela animação granular, onde cada split aparece progressivamente.
func set_bsp_cuts_limit(limit: int) -> void:
	bsp_cuts_limit = limit
	queue_redraw()

func _draw() -> void:
	if grid.is_empty() and bsp_root == null:
		return

	# 1. Células do grid
	if show_grid and not grid.is_empty():
		_draw_grid()

	# 2. Partições BSP (linhas de corte atravessando todo o pai)
	if show_bsp_partitions and bsp_root != null:
		_draw_bsp_cuts(bsp_root)

	# 3. Grafo (nós e arestas)
	if show_graph_overlay and graph != null and graph.room_count() > 0:
		_draw_graph_overlay()

	# 4. Rótulos de tipo de sala (INÍCIO, BOSS, etc.)
	if show_room_labels and graph != null and graph.room_count() > 0:
		_draw_room_labels()

	# 5. Labels de template (ID do template usado)
	if show_template_labels and graph != null and graph.room_count() > 0:
		_draw_template_labels()

func _draw_grid() -> void:
	var floor_color: Color = Config.CELL_COLORS[Config.CellType.FLOOR]
	var corridor_color: Color = Config.CELL_COLORS[Config.CellType.CORRIDOR]
	var wall_color: Color = Config.CELL_COLORS[Config.CellType.WALL]

	var grid_h: int = grid.size()
	var _grid_w: int = grid[0].size() if grid_h > 0 else 0

	# ========================================================================
	# PASSE 1 — desenha CHÃO / CORREDOR com variação de tonalidade sutil
	# ========================================================================
	for y in range(grid_h):
		var row: Array = grid[y]
		for x in range(row.size()):
			var cell_type: int = row[x]
			if not _is_walkable(cell_type):
				continue

			var base: Color = floor_color
			if cell_type == Config.CellType.CORRIDOR:
				base = corridor_color

			# Variação determinística de ±4% no brilho
			var jitter: float = (_hash01(x, y) - 0.5) * 0.08
			var tinted: Color = Color(
				clamp(base.r + jitter, 0.0, 1.0),
				clamp(base.g + jitter * 0.9, 0.0, 1.0),
				clamp(base.b + jitter * 0.8, 0.0, 1.0),
				1.0
			)

			draw_rect(
				Rect2(x * tile_size, y * tile_size, tile_size, tile_size),
				tinted, true
			)

	# ========================================================================
	# PASSE 2 — desenha PAREDES com efeito 3D (bloco em alto-relevo)
	# Topo e lado esquerdo claros (luz vindo do canto superior-esquerdo),
	# base e lado direito escuros.
	# ========================================================================
	var wall_light: Color = wall_color.lightened(0.18)
	var wall_dark: Color = wall_color.darkened(0.35)
	var bevel: float = max(1.0, tile_size * 0.12)  # espessura do chanfro

	for y in range(grid_h):
		var row: Array = grid[y]
		for x in range(row.size()):
			if row[x] != Config.CellType.WALL:
				continue

			var px: float = x * tile_size
			var py: float = y * tile_size
			var sz: float = tile_size

			# Corpo principal
			draw_rect(Rect2(px, py, sz, sz), wall_color, true)

			# Chanfro superior (clarinha) — só se a célula acima NÃO for parede
			if _cell_at(x, y - 1) != Config.CellType.WALL:
				draw_rect(Rect2(px, py, sz, bevel), wall_light, true)
			# Chanfro esquerdo (clarinha) — só se a célula à esquerda NÃO for parede
			if _cell_at(x - 1, y) != Config.CellType.WALL:
				draw_rect(Rect2(px, py, bevel, sz), wall_light, true)
			# Chanfro inferior (escura) — só se a célula abaixo NÃO for parede
			if _cell_at(x, y + 1) != Config.CellType.WALL:
				draw_rect(Rect2(px, py + sz - bevel, sz, bevel), wall_dark, true)
			# Chanfro direito (escura) — só se a célula à direita NÃO for parede
			if _cell_at(x + 1, y) != Config.CellType.WALL:
				draw_rect(Rect2(px + sz - bevel, py, bevel, sz), wall_dark, true)

	# ========================================================================
	# PASSE 3 — SOMBRA PROJETADA nas células de chão adjacentes a paredes.
	# Cria sensação de profundidade: chão abaixo/à direita de parede fica
	# um pouco mais escuro na borda.
	# ========================================================================
	var shadow_col: Color = Color(0, 0, 0, 0.25)
	var shadow_w: float = max(1.0, tile_size * 0.15)

	for y in range(grid_h):
		var row: Array = grid[y]
		for x in range(row.size()):
			if not _is_walkable(row[x]):
				continue
			var px: float = x * tile_size
			var py: float = y * tile_size
			# Sombra vinda de cima (parede acima projeta para baixo)
			if _cell_at(x, y - 1) == Config.CellType.WALL:
				draw_rect(Rect2(px, py, tile_size, shadow_w), shadow_col, true)
			# Sombra vinda da esquerda
			if _cell_at(x - 1, y) == Config.CellType.WALL:
				draw_rect(Rect2(px, py, shadow_w, tile_size), shadow_col, true)

	# ========================================================================
	# PASSE 4 — elementos especiais (entrada, saída, porta) e povoados.
	# Desenhados por último para ficarem SOBRE o chão com sombras.
	# ========================================================================
	for y in range(grid_h):
		var row: Array = grid[y]
		for x in range(row.size()):
			var cell_type: int = row[x]
			var rect: Rect2 = Rect2(
				x * tile_size, y * tile_size,
				tile_size, tile_size
			)
			match cell_type:
				Config.CellType.ENEMY:
					_draw_enemy_symbol(rect)
				Config.CellType.TREASURE:
					_draw_treasure_symbol(rect)
				Config.CellType.TRAP:
					_draw_trap_symbol(rect)
				Config.CellType.ITEM:
					_draw_item_symbol(rect)
				Config.CellType.RUBBLE:
					_draw_rubble_symbol(rect, x, y)
				Config.CellType.ENTRANCE:
					_draw_special_cell(rect, Config.CELL_COLORS[Config.CellType.ENTRANCE])
				Config.CellType.EXIT:
					_draw_special_cell(rect, Config.CELL_COLORS[Config.CellType.EXIT])
				Config.CellType.DOOR:
					_draw_door_cell(rect)

## Verifica se a célula tem chão caminhável por baixo (chão, corredor,
## ou qualquer célula povoada que tenha chão visual embaixo).
## Usado para decidir se sombras e variação de tom se aplicam.
func _is_walkable(cell_type: int) -> bool:
	match cell_type:
		Config.CellType.EMPTY, Config.CellType.WALL:
			return false
		_:
			return true

## Retorna o tipo da célula numa posição; se fora dos limites, retorna EMPTY.
func _cell_at(x: int, y: int) -> int:
	if y < 0 or y >= grid.size():
		return Config.CellType.EMPTY
	if x < 0 or x >= grid[0].size():
		return Config.CellType.EMPTY
	return grid[y][x]

## Hash determinística que depende APENAS de (x, y). Usada para variação
## visual estável — mesma posição sempre produz o mesmo valor em [0, 1).
func _hash01(x: int, y: int) -> float:
	var h: int = (x * 374761393 + y * 668265263) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0x7FFFFFFF
	return float(h) / 2147483647.0

## Desenha uma célula especial (ENTRANCE/EXIT): chão por baixo + cor sólida
## central com borda branca para destacar sem cobrir a textura do chão.
func _draw_special_cell(rect: Rect2, color: Color) -> void:
	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var r: float = tile_size * 0.4
	draw_rect(Rect2(cx - r, cy - r, r * 2, r * 2), color, true)
	draw_rect(Rect2(cx - r, cy - r, r * 2, r * 2), Color.WHITE, false, 1.5)

## Desenha uma porta: chão por baixo + marcador de madeira.
func _draw_door_cell(rect: Rect2) -> void:
	var door_color: Color = Config.CELL_COLORS[Config.CellType.DOOR]
	var inset: float = tile_size * 0.15
	var inner: Rect2 = Rect2(
		rect.position.x + inset, rect.position.y + inset,
		rect.size.x - 2 * inset, rect.size.y - 2 * inset
	)
	draw_rect(inner, door_color, true)
	draw_rect(inner, door_color.darkened(0.4), false, 1.0)

## Desenha detritos: chão já foi pintado no Passe 1, agora adiciona
## pedrinhas e rachaduras em posições determinísticas dentro da célula.
func _draw_rubble_symbol(rect: Rect2, gx: int, gy: int) -> void:
	var rubble_col: Color = Config.CELL_COLORS[Config.CellType.RUBBLE]
	# Variação 1: pedrinhas (3-4 pontos escuros)
	var pattern_type: int = int(_hash01(gx * 7, gy * 11) * 3)
	match pattern_type:
		0:
			# Pedrinhas pequenas
			for i in range(3):
				var hx: float = _hash01(gx + i * 13, gy) * 0.7 + 0.15
				var hy: float = _hash01(gx, gy + i * 17) * 0.7 + 0.15
				var cx: float = rect.position.x + rect.size.x * hx
				var cy: float = rect.position.y + rect.size.y * hy
				draw_circle(Vector2(cx, cy), max(1.0, tile_size * 0.08), rubble_col.darkened(0.3))
		1:
			# Rachadura (linha fina zigzag)
			var p1: Vector2 = rect.position + rect.size * Vector2(0.2, 0.3)
			var p2: Vector2 = rect.position + rect.size * Vector2(0.5, 0.5)
			var p3: Vector2 = rect.position + rect.size * Vector2(0.8, 0.7)
			draw_line(p1, p2, rubble_col.darkened(0.4), 1.2)
			draw_line(p2, p3, rubble_col.darkened(0.4), 1.2)
		_:
			# Mancha escura (musgo/umidade)
			var c: Vector2 = rect.position + rect.size * 0.5
			draw_circle(c, tile_size * 0.28, Color(rubble_col.r * 0.7, rubble_col.g * 0.8, rubble_col.b * 0.6, 0.55))

## Círculo vermelho para inimigo
func _draw_enemy_symbol(rect: Rect2) -> void:
	var center: Vector2 = rect.position + rect.size * 0.5
	var radius: float = tile_size * 0.35
	var color: Color = Config.CELL_COLORS[Config.CellType.ENEMY]
	draw_circle(center, radius, color)
	draw_arc(center, radius, 0, TAU, 16, Color(0.3, 0, 0), 1.0)

## Losango amarelo/dourado para tesouro
func _draw_treasure_symbol(rect: Rect2) -> void:
	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var r: float = tile_size * 0.38
	var color: Color = Config.CELL_COLORS[Config.CellType.TREASURE]
	var points: PackedVector2Array = [
		Vector2(cx, cy - r),
		Vector2(cx + r, cy),
		Vector2(cx, cy + r),
		Vector2(cx - r, cy)
	]
	draw_colored_polygon(points, color)
	# Contorno escuro para destaque
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(0.4, 0.3, 0), 1.0)

## X roxo para armadilha
func _draw_trap_symbol(rect: Rect2) -> void:
	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var r: float = tile_size * 0.35
	var color: Color = Config.CELL_COLORS[Config.CellType.TRAP]
	# Duas linhas formando o X
	draw_line(Vector2(cx - r, cy - r), Vector2(cx + r, cy + r), color, 2.2)
	draw_line(Vector2(cx - r, cy + r), Vector2(cx + r, cy - r), color, 2.2)

## Triângulo verde-ciano para item (poção/suprimento/recurso)
func _draw_item_symbol(rect: Rect2) -> void:
	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var r: float = tile_size * 0.38
	var color: Color = Config.CELL_COLORS[Config.CellType.ITEM]
	# Triângulo apontando para cima
	var points: PackedVector2Array = [
		Vector2(cx, cy - r),
		Vector2(cx + r * 0.87, cy + r * 0.5),
		Vector2(cx - r * 0.87, cy + r * 0.5)
	]
	draw_colored_polygon(points, color)
	# Contorno escuro
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(0.05, 0.3, 0.25), 1.0)

## Desenha as LINHAS DE CORTE do BSP atravessando todo o retângulo pai.
## Em ordem BFS (raiz primeiro, depois filhos), respeitando bsp_cuts_limit
## para permitir animação progressiva dos splits.
func _draw_bsp_cuts(root: BSPNode) -> void:
	if root == null:
		return

	# Coleta nós internos em ordem BFS (primeiro a raiz, depois filhos, etc.)
	var internal_nodes: Array[BSPNode] = []
	var leaves: Array[BSPNode] = []
	var queue: Array[BSPNode] = [root]
	while not queue.is_empty():
		var current: BSPNode = queue.pop_front()
		if current.is_leaf_node:
			leaves.append(current)
		else:
			internal_nodes.append(current)
			if current.left != null:
				queue.append(current.left)
			if current.right != null:
				queue.append(current.right)

	# Quantos cortes desenhar
	var cuts_to_draw: int = internal_nodes.size()
	if bsp_cuts_limit >= 0:
		cuts_to_draw = min(bsp_cuts_limit, internal_nodes.size())

	# Desenha os cortes (linhas de divisão)
	var cut_color: Color = Color(0.1, 1.0, 1.0, 0.85)
	var line_width: float = 2.5
	for i in range(cuts_to_draw):
		_draw_single_cut(internal_nodes[i], cut_color, line_width)

	# Desenha bordas sutis das folhas (só se todos os cortes foram desenhados)
	if cuts_to_draw >= internal_nodes.size():
		for leaf in leaves:
			var rect: Rect2 = Rect2(
				leaf.rect.position.x * tile_size + 1,
				leaf.rect.position.y * tile_size + 1,
				leaf.rect.size.x * tile_size - 2,
				leaf.rect.size.y * tile_size - 2
			)
			draw_rect(rect, Color(0, 0.9, 1.0, 0.20), false, 1.0)

## Desenha a linha de corte de um único nó interno (divisão entre seus dois filhos).
func _draw_single_cut(node: BSPNode, color: Color, width: float) -> void:
	var l: Rect2i = node.left.rect
	var r: Rect2i = node.right.rect

	if l.position.x == r.position.x and l.size.x == r.size.x:
		# Corte HORIZONTAL (filhos empilhados verticalmente)
		var cut_y: int = l.position.y + l.size.y
		var x1: int = node.rect.position.x
		var x2: int = node.rect.position.x + node.rect.size.x
		draw_line(
			Vector2(x1 * tile_size, cut_y * tile_size),
			Vector2(x2 * tile_size, cut_y * tile_size),
			color, width
		)
	elif l.position.y == r.position.y and l.size.y == r.size.y:
		# Corte VERTICAL (filhos lado a lado)
		var cut_x: int = l.position.x + l.size.x
		var y1: int = node.rect.position.y
		var y2: int = node.rect.position.y + node.rect.size.y
		draw_line(
			Vector2(cut_x * tile_size, y1 * tile_size),
			Vector2(cut_x * tile_size, y2 * tile_size),
			color, width
		)

func _draw_graph_overlay() -> void:
	var rooms_to_draw: int = graph.rooms.size()
	if graph_rooms_limit >= 0:
		rooms_to_draw = min(graph_rooms_limit, graph.rooms.size())

	var edges_to_draw: int = graph.edges.size()
	if graph_edges_limit >= 0:
		edges_to_draw = min(graph_edges_limit, graph.edges.size())

	# Calcula o conjunto de arestas do caminho principal (entrada → boss).
	# É feito aqui (e não em cache) porque o grafo pode mudar entre frames
	# durante a animação; é barato (BFS pequeno).
	var critical_edges: Dictionary = _compute_critical_edges()

	# ---- Arestas ----
	# Desenha primeiro as arestas comuns, depois as críticas por cima
	# (para que o caminho principal fique destacado mesmo em cruzamentos).
	var normal_color: Color = Color(1, 1, 0.3, 0.35)
	var normal_width: float = 1.8
	var critical_color: Color = Color(0.3, 1.0, 0.5, 0.95)
	var critical_width: float = 3.5

	# Passe 1: arestas normais
	for i in range(edges_to_draw):
		var edge = graph.edges[i]
		if _is_edge_critical(edge, critical_edges):
			continue  # pula, será desenhada no passe 2
		var r1: Room = graph.get_room_by_id(edge[0])
		var r2: Room = graph.get_room_by_id(edge[1])
		if r1 == null or r2 == null:
			continue
		var p1: Vector2 = Vector2(r1.get_center()) * tile_size + Vector2(tile_size, tile_size) * 0.5
		var p2: Vector2 = Vector2(r2.get_center()) * tile_size + Vector2(tile_size, tile_size) * 0.5
		draw_line(p1, p2, normal_color, normal_width)

	# Passe 2: arestas críticas (caminho principal) por cima
	for i in range(edges_to_draw):
		var edge = graph.edges[i]
		if not _is_edge_critical(edge, critical_edges):
			continue
		var r1: Room = graph.get_room_by_id(edge[0])
		var r2: Room = graph.get_room_by_id(edge[1])
		if r1 == null or r2 == null:
			continue
		var p1: Vector2 = Vector2(r1.get_center()) * tile_size + Vector2(tile_size, tile_size) * 0.5
		var p2: Vector2 = Vector2(r2.get_center()) * tile_size + Vector2(tile_size, tile_size) * 0.5
		draw_line(p1, p2, critical_color, critical_width)

	# ---- Nós ----
	for i in range(rooms_to_draw):
		var room: Room = graph.rooms[i]
		var center: Vector2 = Vector2(room.get_center()) * tile_size + Vector2(tile_size, tile_size) * 0.5
		var node_color: Color = Config.ROOM_TYPE_COLORS.get(room.room_type, Color.WHITE)
		node_color.a = 1.0

		var radius: float = 5.0
		if room.room_type == Config.RoomType.ENTRANCE or room.room_type == Config.RoomType.BOSS:
			radius = 7.0

		draw_circle(center, radius, node_color)
		draw_arc(center, radius, 0, TAU, 16, Color.BLACK, 1.5)

## Constrói um dicionário com as arestas do caminho mais curto da entrada
## até o boss. Chave: "a-b" onde a < b. Valor: true.
## Retorna dicionário vazio se não houver entrada, boss ou caminho.
func _compute_critical_edges() -> Dictionary:
	var out: Dictionary = {}
	if graph == null or graph.room_count() < 2:
		return out

	var entrance_id: int = -1
	var boss_id: int = -1
	for r in graph.rooms:
		if r.room_type == Config.RoomType.ENTRANCE and entrance_id == -1:
			entrance_id = r.id
		elif r.room_type == Config.RoomType.BOSS and boss_id == -1:
			boss_id = r.id

	if entrance_id == -1 or boss_id == -1:
		return out

	var path: Array[int] = graph.find_shortest_path(entrance_id, boss_id)
	for i in range(path.size() - 1):
		var a: int = min(path[i], path[i + 1])
		var b: int = max(path[i], path[i + 1])
		out["%d-%d" % [a, b]] = true
	return out

func _is_edge_critical(edge, critical_edges: Dictionary) -> bool:
	var a: int = min(int(edge[0]), int(edge[1]))
	var b: int = max(int(edge[0]), int(edge[1]))
	return critical_edges.has("%d-%d" % [a, b])

func _draw_room_labels() -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 10

	var rooms_to_draw: int = graph.rooms.size()
	if graph_rooms_limit >= 0:
		rooms_to_draw = min(graph_rooms_limit, graph.rooms.size())

	for i in range(rooms_to_draw):
		var room: Room = graph.rooms[i]
		var center_grid: Vector2i = room.get_center()
		var center: Vector2 = Vector2(center_grid) * tile_size + Vector2(tile_size, tile_size) * 0.5

		var label: String = _get_room_label(room.room_type)
		if label == "":
			continue

		draw_string(font, center + Vector2(1, 1) + Vector2(-6, 18),
			label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, Color.BLACK)
		draw_string(font, center + Vector2(-6, 18),
			label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, Color.WHITE)

func _get_room_label(room_type: int) -> String:
	match room_type:
		Config.RoomType.ENTRANCE: return "INÍCIO"
		Config.RoomType.BOSS:     return "BOSS"
		Config.RoomType.TREASURE: return "TESOURO"
		Config.RoomType.PUZZLE:   return "PUZZLE"
		Config.RoomType.REST:     return "REPOUSO"
		Config.RoomType.COMBAT:   return ""
		_: return ""

## Desenha o ID do template usado em cada sala, acima do rótulo de tipo.
## Útil para depuração e avaliação da variedade.
func _draw_template_labels() -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 9

	var rooms_to_draw: int = graph.rooms.size()
	if graph_rooms_limit >= 0:
		rooms_to_draw = min(graph_rooms_limit, graph.rooms.size())

	for i in range(rooms_to_draw):
		var room: Room = graph.rooms[i]
		if room.template_id == "":
			continue

		var center_grid: Vector2i = room.get_center()
		var center: Vector2 = Vector2(center_grid) * tile_size + Vector2(tile_size, tile_size) * 0.5
		# Acima do label de tipo
		var offset: Vector2 = Vector2(-6, -8)
		draw_string(font, center + Vector2(1, 1) + offset,
			room.template_id, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, Color.BLACK)
		draw_string(font, center + offset,
			room.template_id, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, Color(0.7, 0.9, 1.0))

func get_render_size() -> Vector2:
	if grid.is_empty():
		return Vector2.ZERO
	return Vector2(grid[0].size() * tile_size, grid.size() * tile_size)

## Conta quantos nós internos (cortes) existem na árvore BSP.
## Usado pelo Main para dimensionar a animação.
func count_bsp_internal_nodes(root: BSPNode) -> int:
	if root == null:
		return 0
	var count: int = 0
	var queue: Array[BSPNode] = [root]
	while not queue.is_empty():
		var current: BSPNode = queue.pop_front()
		if not current.is_leaf_node:
			count += 1
			if current.left != null:
				queue.append(current.left)
			if current.right != null:
				queue.append(current.right)
	return count
