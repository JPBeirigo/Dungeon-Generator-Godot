class_name BSPNode
extends RefCounted
## Nó da árvore BSP (Binary Space Partitioning).
## Implementa particionamento binário recursivo do espaço (seção 2.2.1).
## Cada nó representa uma subdivisão retangular do mapa.

var rect: Rect2i         # Área do nó
var left: BSPNode        # Filho esquerdo (ou superior)
var right: BSPNode       # Filho direito (ou inferior)
var room: Room           # Sala gerada dentro desta folha (apenas em folhas)
var is_leaf_node: bool:  # True se este nó não foi subdividido
	get: return left == null and right == null

func _init(p_rect: Rect2i) -> void:
	rect = p_rect
	left = null
	right = null
	room = null

## Divide o nó recursivamente até atingir profundidade máxima ou tamanho mínimo.
## Retorna true se conseguiu dividir, false caso contrário.
func split(min_size: int, max_depth: int, rng: RandomNumberGenerator, current_depth: int = 0) -> bool:
	if not is_leaf_node:
		return false

	if current_depth >= max_depth:
		return false

	# Decide orientação do corte (horizontal ou vertical)
	# Tenta balancear baseado na proporção do retângulo
	var split_horizontal: bool
	var ratio: float = float(rect.size.x) / float(rect.size.y)

	if ratio > 1.25:
		split_horizontal = false  # Muito largo: corte vertical
	elif ratio < 0.8:
		split_horizontal = true   # Muito alto: corte horizontal
	else:
		split_horizontal = rng.randf() < 0.5

	# Verifica se há espaço suficiente para dividir
	var max_dim: int = rect.size.y if split_horizontal else rect.size.x
	if max_dim < min_size * 2:
		# Tenta a outra orientação
		split_horizontal = not split_horizontal
		max_dim = rect.size.y if split_horizontal else rect.size.x
		if max_dim < min_size * 2:
			return false  # Não há espaço suficiente

	# Calcula ponto de corte (com alguma variação para evitar simetria)
	var split_pos: int = rng.randi_range(min_size, max_dim - min_size)

	if split_horizontal:
		# Corte horizontal: dois retângulos empilhados
		left = BSPNode.new(Rect2i(
			rect.position.x,
			rect.position.y,
			rect.size.x,
			split_pos
		))
		right = BSPNode.new(Rect2i(
			rect.position.x,
			rect.position.y + split_pos,
			rect.size.x,
			rect.size.y - split_pos
		))
	else:
		# Corte vertical: dois retângulos lado a lado
		left = BSPNode.new(Rect2i(
			rect.position.x,
			rect.position.y,
			split_pos,
			rect.size.y
		))
		right = BSPNode.new(Rect2i(
			rect.position.x + split_pos,
			rect.position.y,
			rect.size.x - split_pos,
			rect.size.y
		))

	# Recursão nos filhos
	left.split(min_size, max_depth, rng, current_depth + 1)
	right.split(min_size, max_depth, rng, current_depth + 1)

	return true

## Percorre a árvore e retorna todas as folhas (nós sem filhos)
func get_all_leaves() -> Array[BSPNode]:
	var leaves: Array[BSPNode] = []
	_collect_leaves(leaves)
	return leaves

func _collect_leaves(leaves: Array[BSPNode]) -> void:
	if is_leaf_node:
		leaves.append(self)
	else:
		if left != null:
			left._collect_leaves(leaves)
		if right != null:
			right._collect_leaves(leaves)
