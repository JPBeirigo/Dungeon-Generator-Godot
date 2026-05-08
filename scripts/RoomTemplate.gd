class_name RoomTemplate
extends RefCounted
## Template (Prefab) de sala - componente do vocabulário do designer.
## Representa o conhecimento humano encapsulado (seção 2.3.3 da monografia).
##
## Cada template pode definir seu layout via pattern ASCII com os seguintes
## marcadores:
##
##   '#'  parede estrutural (delimita a sala e obstáculos internos)
##   '.'  chão caminhável
##   ' '  vazio — fora dos limites lógicos da sala (permite formatos
##        não-retangulares como L, cruz, círculo, octógono)
##   'E'  posição garantida de inimigo (apenas salas com combat_allowed)
##   'T'  posição garantida de tesouro
##   'I'  posição garantida de item (poção, suprimento)
##   'X'  posição garantida de armadilha
##   'D'  porta sugerida (sugestão de onde corredores devem se conectar)
##   '@'  âncora / ponto focal (marcado como chão para lógica futura)
##
## Templates sem pattern usam geração procedural padrão: retângulo com paredes.

var id: String
var room_type: int        # Config.RoomType
var min_width: int
var min_height: int
var max_width: int
var max_height: int
var pattern: Array[String]

# === Regras probabilísticas (sistema híbrido) ===
# Após aplicar o pattern (que define o mínimo garantido), o gerador usa
# estes parâmetros para adicionar variação procedural extra.

# Inimigos adicionais além dos marcados com 'E' no pattern
var extra_enemy_density: float
# Armadilhas adicionais
var trap_density: float
# Itens adicionais (poções, suprimentos)
var item_density: float
# Tesouro central automático em salas sem pattern (fallback)
var has_treasure: bool
# Peso relativo na seleção aleatória
var weight: float
# Se true, template pode ser rotacionado 90/180/270°
var allow_rotation: bool

func _init(
	p_id: String,
	p_type: int,
	p_pattern: Array[String],
	p_min_size: Vector2i = Vector2i(6, 6),
	p_max_size: Vector2i = Vector2i(14, 14)
) -> void:
	id = p_id
	room_type = p_type
	pattern = p_pattern
	min_width = p_min_size.x
	min_height = p_min_size.y
	max_width = p_max_size.x
	max_height = p_max_size.y
	extra_enemy_density = 0.0
	trap_density = 0.0
	item_density = 0.0
	has_treasure = false
	weight = 1.0
	allow_rotation = false

## Verifica se o template é compatível com as dimensões fornecidas.
##
## O `min_size` é uma restrição dura: o template só funciona se a sala tiver
## pelo menos essas dimensões.
##
## O `max_size` NÃO é uma restrição — é apenas uma DICA de que o template foi
## projetado para salas até esse tamanho. Em salas maiores, o pattern é
## posicionado centralmente e as bordas viram sala retangular comum.
## Isso garante cobertura total: toda sala ≥ min_size do template funciona.
func fits(width: int, height: int) -> bool:
	# Templates procedurais (sem pattern) precisam só do min_size
	if pattern.size() == 0:
		return width >= min_width and height >= min_height

	# Templates com pattern: precisam caber na sala (considerando rotação)
	var pw: int = _pattern_width()
	var ph: int = pattern.size()

	if pw <= width and ph <= height:
		return true

	# Tenta rotação
	if allow_rotation and ph <= width and pw <= height:
		return true

	return false

## Peso efetivo do template ao selecionar para uma sala.
##
## A fórmula combina três componentes para mitigar a cauda longa
## observada empiricamente (Capítulo 5 da monografia):
##
##   1. peso base (`weight`) declarado pelo designer
##   2. bônus de "size match": templates cujo intervalo [min_size, max_size]
##      centraliza melhor a sala atual recebem peso maior — premia o
##      "encaixe ideal" em vez do "menor que ainda cabe"
##   3. penalidade leve para "sala grande demais" (sala > max_size):
##      o template ainda é elegível, mas perde para alternativas projetadas
##      para o tamanho disponível
##
## Sem essa correção, o BSP — que produz predominantemente folhas
## pequenas — favoreceria sistematicamente os templates mínimos (6×6 a
## 8×8), gerando a concentração de >50% em poucos templates observada
## antes do rebalanceamento.
func effective_weight(width: int, height: int) -> float:
	if width <= 0 or height <= 0:
		return 0.0

	# Caso 1: sala maior que o max declarado — penalidade (mantida do
	# comportamento original; mantém o template como fallback raro).
	if width > max_width or height > max_height:
		return weight * 0.3

	# Caso 2: dentro da faixa [min, max]. Calcula o "size match score"
	# baseado em quão centrado o tamanho da sala está dentro do intervalo
	# declarado do template.
	#
	# Se a sala é exatamente do tamanho mínimo do template → score = 1.0
	# Se a sala é exatamente do tamanho máximo → score = 1.0
	# Se a sala está no centro da faixa do template → score = 1.5 (boost)
	#
	# Templates muito pequenos (max próximo de min) recebem score quase
	# constante; templates com faixa larga recebem boost no centro,
	# distribuindo melhor as escolhas.
	var w_score: float = _size_match_score(width, min_width, max_width)
	var h_score: float = _size_match_score(height, min_height, max_height)
	# Geometric mean para suavizar quando uma dimensão está no extremo
	var match_score: float = sqrt(w_score * h_score)

	return weight * match_score

## Retorna um score em [1.0, 1.5] indicando quão bem o tamanho da sala
## se encaixa na faixa [min, max] do template.
##   - tamanho == min  → 1.0  (cabe, mas é o limiar)
##   - tamanho == max  → 1.0  (cabe, mas é o limiar superior)
##   - tamanho == (min+max)/2  → 1.5  (encaixe ideal)
##
## A intenção é favorecer templates "feitos para esse tamanho" sobre
## templates pequenos que coincidentemente cabem em salas grandes.
func _size_match_score(actual: int, min_v: int, max_v: int) -> float:
	if max_v <= min_v:
		return 1.0  # Template com faixa degenerada
	# Distância normalizada do actual ao centro da faixa, em [0, 1]
	var center: float = (float(min_v) + float(max_v)) * 0.5
	var half_range: float = (float(max_v) - float(min_v)) * 0.5
	var dist_norm: float = abs(float(actual) - center) / half_range
	dist_norm = clamp(dist_norm, 0.0, 1.0)
	# Inverte: 0 distância → score 1.5, 1 distância → score 1.0
	return 1.0 + 0.5 * (1.0 - dist_norm)

func _pattern_width() -> int:
	var w: int = 0
	for row in pattern:
		w = max(w, row.length())
	return w

## Aplica o template em uma grade, preenchendo a área da sala.
## Retorna dicionário com posições especiais (inimigos, tesouros, portas).
func apply_to_grid(grid: Array, rect: Rect2i, rng: RandomNumberGenerator) -> Dictionary:
	var result: Dictionary = {
		"enemy_positions": [],
		"treasure_positions": [],
		"trap_positions": [],
		"item_positions": [],
		"door_positions": [],
		"anchor_positions": []
	}

	if pattern.size() > 0:
		var chosen_pattern: Array[String] = _pick_rotation_that_fits(rect, rng)
		_apply_pattern(grid, rect, chosen_pattern, result, rng)
	else:
		_apply_default(grid, rect, result, rng)

	return result

## Escolhe uma rotação do pattern que caiba no rect. Se rotação não é permitida
## ou só a orientação original cabe, retorna o pattern original. Corrige o bug
## onde rotações aleatórias podiam estourar os limites da sala (fazendo os
## marcadores ficarem fora da área útil).
func _pick_rotation_that_fits(rect: Rect2i, rng: RandomNumberGenerator) -> Array[String]:
	var orientations: Array = []
	var current: Array[String] = pattern

	if allow_rotation:
		# Gera todas as 4 orientações
		orientations.append(current)
		for i in range(3):
			current = _rotate_pattern_90_cw(current)
			orientations.append(current)
	else:
		orientations.append(pattern)

	# Filtra as que cabem
	var valid: Array = []
	for orient in orientations:
		if _pattern_fits_rect(orient, rect):
			valid.append(orient)

	if valid.is_empty():
		# Nenhuma cabe — retorna a original (pode ter clipping no apply, mas
		# pelo menos o comportamento é consistente)
		return pattern

	if rng == null:
		return valid[0]
	return valid[rng.randi() % valid.size()]

## Verifica se um pattern cabe no retângulo da sala.
func _pattern_fits_rect(pat: Array[String], rect: Rect2i) -> bool:
	var h: int = pat.size()
	var w: int = 0
	for row in pat:
		w = max(w, row.length())
	return w <= rect.size.x and h <= rect.size.y

## Rotaciona um pattern 90° no sentido horário. Preserva todos os marcadores.
func _rotate_pattern_90_cw(src: Array[String]) -> Array[String]:
	if src.is_empty():
		return src
	var h: int = src.size()
	var w: int = 0
	for row in src:
		w = max(w, row.length())

	var out: Array[String] = []
	for new_y in range(w):
		var line: String = ""
		for new_x in range(h):
			# Coord no original: (x, y) = (new_y, h-1 - new_x)
			var old_x: int = new_y
			var old_y: int = h - 1 - new_x
			var row: String = src[old_y]
			var ch: String = row[old_x] if old_x < row.length() else " "
			line += ch
		out.append(line)
	return out

## Aplica um pattern textual centralizando na sala.
## Se o pattern é menor que a sala, a área ao redor recebe layout padrão
## (retângulo com paredes), garantindo que toda a sala fique utilizável.
## Espaços (' ') no pattern mantêm o layout padrão por baixo — isso permite
## formatos não-retangulares (L, cruz, octógono) sem criar células EMPTY.
func _apply_pattern(
	grid: Array,
	rect: Rect2i,
	pat: Array[String],
	result: Dictionary,
	_rng: RandomNumberGenerator
) -> void:
	var pattern_h: int = pat.size()
	var pattern_w: int = 0
	for row in pat:
		pattern_w = max(pattern_w, row.length())

	# Se a sala é maior que o pattern, aplica primeiro layout padrão
	# (sala retangular normal) em toda a área. O pattern vai sobrescrever
	# a parte central depois.
	var pattern_fills_room: bool = (pattern_w == rect.size.x and pattern_h == rect.size.y)

	if pattern_fills_room:
		# Pattern exatamente do tamanho da sala → área inteira começa EMPTY
		# (permite formatos não-retangulares puros)
		for dy in range(rect.size.y):
			for dx in range(rect.size.x):
				var gx: int = rect.position.x + dx
				var gy: int = rect.position.y + dy
				if _in_grid_bounds(grid, gx, gy):
					grid[gy][gx] = Config.CellType.EMPTY
	else:
		# Pattern menor que a sala → aplica layout padrão de base
		_fill_as_default_room(grid, rect)

	# Centraliza o pattern na sala
	@warning_ignore("integer_division")
	var offset_x: int = (rect.size.x - pattern_w) / 2
	@warning_ignore("integer_division")
	var offset_y: int = (rect.size.y - pattern_h) / 2

	# Aplica o pattern por cima do layout base
	for py in range(pattern_h):
		var row: String = pat[py]
		for px in range(pattern_w):
			var gx: int = rect.position.x + offset_x + px
			var gy: int = rect.position.y + offset_y + py

			if not _in_grid_bounds(grid, gx, gy):
				continue

			var ch: String = " "
			if px < row.length():
				ch = row[px]

			match ch:
				".":
					grid[gy][gx] = Config.CellType.FLOOR
				"#":
					grid[gy][gx] = Config.CellType.WALL
				"E":
					grid[gy][gx] = Config.CellType.FLOOR
					result["enemy_positions"].append(Vector2i(gx, gy))
				"T":
					grid[gy][gx] = Config.CellType.FLOOR
					result["treasure_positions"].append(Vector2i(gx, gy))
				"I":
					grid[gy][gx] = Config.CellType.FLOOR
					result["item_positions"].append(Vector2i(gx, gy))
				"X":
					grid[gy][gx] = Config.CellType.FLOOR
					result["trap_positions"].append(Vector2i(gx, gy))
				"D":
					grid[gy][gx] = Config.CellType.FLOOR
					result["door_positions"].append(Vector2i(gx, gy))
				"@":
					grid[gy][gx] = Config.CellType.FLOOR
					result["anchor_positions"].append(Vector2i(gx, gy))
				" ":
					# Fora dos limites lógicos — mantém EMPTY (já setado acima)
					pass
				_:
					grid[gy][gx] = Config.CellType.FLOOR

## Preenche a sala com layout padrão: retângulo de chão com paredes ao redor.
## Usado quando não há pattern. NÃO preenche inimigos/tesouros aqui — isso é
## responsabilidade do DungeonGenerator.phase_populate_interior().
func _apply_default(
	grid: Array,
	rect: Rect2i,
	_result: Dictionary,
	_rng: RandomNumberGenerator
) -> void:
	_fill_as_default_room(grid, rect)

## Preenche um rect como sala retangular padrão (borda = parede, interior = chão).
## Separado para ser reutilizável quando um pattern é menor que a sala.
func _fill_as_default_room(grid: Array, rect: Rect2i) -> void:
	for y in range(rect.size.y):
		for x in range(rect.size.x):
			var gx: int = rect.position.x + x
			var gy: int = rect.position.y + y
			if not _in_grid_bounds(grid, gx, gy):
				continue
			if x == 0 or y == 0 or x == rect.size.x - 1 or y == rect.size.y - 1:
				grid[gy][gx] = Config.CellType.WALL
			else:
				grid[gy][gx] = Config.CellType.FLOOR

func _in_grid_bounds(grid: Array, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and y < grid.size() and x < grid[0].size()
