class_name DungeonGraph
extends RefCounted
## Grafo de conectividade da dungeon (seção 3.4 da monografia).
## Cada nó do grafo representa uma sala; cada aresta, um corredor.
## Implementa Teoria dos Grafos para garantir conectividade lógica antes
## da renderização física, conforme descrito por Dormeshan (2013).

var rooms: Array[Room] = []
var edges: Array = []  # Array de pares [id1, id2]

## Adiciona uma sala ao grafo
func add_room(room: Room) -> void:
	rooms.append(room)

## Cria uma aresta entre duas salas (conexão bidirecional)
func add_edge(id1: int, id2: int) -> bool:
	if id1 == id2:
		return false

	# Verifica se já existe
	for edge in edges:
		if (edge[0] == id1 and edge[1] == id2) or (edge[0] == id2 and edge[1] == id1):
			return false

	edges.append([id1, id2])

	# Atualiza as listas de adjacência das salas
	var r1: Room = get_room_by_id(id1)
	var r2: Room = get_room_by_id(id2)
	if r1 != null and r2 != null:
		r1.add_connection(id2)
		r2.add_connection(id1)
		return true

	return false

func get_room_by_id(id: int) -> Room:
	for r in rooms:
		if r.id == id:
			return r
	return null

func room_count() -> int:
	return rooms.size()

func edge_count() -> int:
	return edges.size()

## Cria uma Árvore Geradora Mínima (MST) conectando todas as salas.
## Usa o algoritmo de Prim, baseado na distância euclidiana entre centros.
## Garante conectividade total com número mínimo de arestas (N-1).
func build_mst() -> void:
	if rooms.is_empty():
		return

	# Reseta arestas existentes
	edges.clear()
	for r in rooms:
		r.connections.clear()

	var in_tree: Array[int] = [rooms[0].id]
	var not_in_tree: Array[int] = []
	for i in range(1, rooms.size()):
		not_in_tree.append(rooms[i].id)

	while not not_in_tree.is_empty():
		var best_dist: float = INF
		var best_from: int = -1
		var best_to: int = -1

		for from_id in in_tree:
			var from_room: Room = get_room_by_id(from_id)
			for to_id in not_in_tree:
				var to_room: Room = get_room_by_id(to_id)
				var d: float = from_room.get_center().distance_squared_to(to_room.get_center())
				if d < best_dist:
					best_dist = d
					best_from = from_id
					best_to = to_id

		if best_from == -1:
			break

		add_edge(best_from, best_to)
		in_tree.append(best_to)
		not_in_tree.erase(best_to)

## Adiciona arestas extras aleatoriamente para criar ciclos (loops).
## Quanto maior o loop_probability, mais o mapa se distancia de uma árvore
## perfeita e ganha complexidade de navegação (parâmetro da seção 3.4.2).
func add_random_loops(loop_probability: float, rng: RandomNumberGenerator) -> int:
	var added: int = 0
	var max_attempts: int = rooms.size() * 2

	for i in range(max_attempts):
		if rng.randf() > loop_probability:
			continue

		var idx1: int = rng.randi_range(0, rooms.size() - 1)
		var idx2: int = rng.randi_range(0, rooms.size() - 1)

		if idx1 == idx2:
			continue

		var r1: Room = rooms[idx1]
		var r2: Room = rooms[idx2]

		# Só cria loop se as salas não forem muito distantes (evita corredores longos)
		var dist: float = r1.get_center().distance_to(r2.get_center())
		if dist > 25.0:
			continue

		if not r1.is_connected_to(r2.id):
			if add_edge(r1.id, r2.id):
				added += 1

	return added

## Verifica se o grafo é conectado usando DFS.
## Critério de jogabilidade fundamental (seção 2.5.1).
## Nome escolhido para evitar conflito com Object.is_connected(signal, callable).
func is_fully_connected() -> bool:
	if rooms.is_empty():
		return true

	for r in rooms:
		r.visited = false

	var stack: Array[Room] = [rooms[0]]
	rooms[0].visited = true
	var count: int = 1

	while not stack.is_empty():
		var current: Room = stack.pop_back()
		for conn_id in current.connections:
			var neighbor: Room = get_room_by_id(conn_id)
			if neighbor != null and not neighbor.visited:
				neighbor.visited = true
				count += 1
				stack.push_back(neighbor)

	return count == rooms.size()

## Calcula distância em saltos (BFS) da sala de entrada até cada sala.
## Usado para distribuir conteúdo baseado em distância (ex: boss no final).
func compute_depths(start_id: int) -> void:
	for r in rooms:
		r.depth = -1

	var start: Room = get_room_by_id(start_id)
	if start == null:
		return

	start.depth = 0
	var queue: Array[Room] = [start]

	while not queue.is_empty():
		var current: Room = queue.pop_front()
		for conn_id in current.connections:
			var neighbor: Room = get_room_by_id(conn_id)
			if neighbor != null and neighbor.depth == -1:
				neighbor.depth = current.depth + 1
				queue.append(neighbor)

## Retorna a sala com maior profundidade (mais distante da entrada).
## Usada para posicionar o objetivo final (boss/saída).
func get_deepest_room() -> Room:
	var deepest: Room = null
	var max_depth: int = -1
	for r in rooms:
		if r.depth > max_depth:
			max_depth = r.depth
			deepest = r
	return deepest

## Retorna o caminho mais curto entre duas salas como Array[int] (IDs).
## Inclui origem e destino. Array vazio se não há caminho.
## Usa BFS por adjacência (todas as arestas têm peso igual).
func find_shortest_path(from_id: int, to_id: int) -> Array[int]:
	var result: Array[int] = []
	if from_id == to_id:
		result.append(from_id)
		return result

	# BFS guardando predecessores
	var predecessor: Dictionary = {}  # id → id do predecessor
	var visited: Dictionary = {from_id: true}
	var queue: Array[int] = [from_id]
	var found: bool = false

	while not queue.is_empty():
		var current: int = queue.pop_front()
		if current == to_id:
			found = true
			break
		var room: Room = get_room_by_id(current)
		if room == null:
			continue
		for conn_id in room.connections:
			if not visited.has(conn_id):
				visited[conn_id] = true
				predecessor[conn_id] = current
				queue.append(conn_id)

	if not found:
		return result

	# Reconstrói o caminho de trás pra frente
	var path: Array[int] = []
	var cursor: int = to_id
	path.append(cursor)
	while predecessor.has(cursor):
		cursor = predecessor[cursor]
		path.append(cursor)

	# Inverte para ficar origem → destino
	path.reverse()
	return path
