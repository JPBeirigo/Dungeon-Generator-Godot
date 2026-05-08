class_name Room
extends RefCounted
## Representa uma sala individual na dungeon.
## Cada sala é um nó no grafo de conectividade (seção 3.4 da monografia).

var id: int                  # Identificador único no grafo
var rect: Rect2i             # Retângulo que delimita a sala no grid
var room_type: int           # Tipo da sala (Config.RoomType)
var template_id: String      # ID do template usado (se houver)
var connections: Array[int]  # IDs das salas conectadas (arestas do grafo)
var visited: bool = false    # Flag auxiliar para algoritmos de busca
var depth: int = 0           # Distância em saltos até a entrada

# Povoamento interno da sala (preenchido pelo DungeonGenerator)
var enemy_positions: Array[Vector2i] = []
var treasure_positions: Array[Vector2i] = []
var trap_positions: Array[Vector2i] = []
var item_positions: Array[Vector2i] = []

func _init(p_id: int, p_rect: Rect2i, p_type: int = Config.RoomType.COMBAT) -> void:
	id = p_id
	rect = p_rect
	room_type = p_type
	template_id = ""
	connections = []

## Retorna o centro da sala em coordenadas inteiras
func get_center() -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(
		rect.position.x + rect.size.x / 2,
		rect.position.y + rect.size.y / 2
	)

## Retorna a área total da sala
func get_area() -> int:
	return rect.size.x * rect.size.y

## Verifica se a sala contém um ponto
func contains_point(point: Vector2i) -> bool:
	return rect.has_point(point)

## Adiciona conexão com outra sala (bidirecional deve ser gerenciado externamente)
func add_connection(other_id: int) -> void:
	if not connections.has(other_id) and other_id != id:
		connections.append(other_id)

## Verifica se está conectada a outra sala
func is_connected_to(other_id: int) -> bool:
	return connections.has(other_id)

func _to_string() -> String:
	return "Room[id=%d, type=%s, rect=%s, conns=%s]" % [
		id,
		Config.RoomType.keys()[room_type] if room_type < Config.RoomType.size() else "?",
		rect,
		connections
	]
