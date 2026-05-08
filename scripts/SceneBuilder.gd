class_name SceneBuilder
extends RefCounted
## Constrói uma cena Godot (.tscn) a partir dos dados de uma dungeon
## exportada. A cena resultante é auto-suficiente: pode ser aberta no
## editor, instanciada em outro projeto ou usada diretamente em tempo
## de execução.
##
## Estrutura da cena gerada:
##
##   DungeonScene (Node2D)                         raiz da cena
##   ├── TileMapLayer                              renderização + colisão
##   ├── SpawnPoints (Node2D)                      agrupador
##   │   ├── EntranceSpawn (Marker2D)              posição da entrada do jogador
##   │   ├── ExitSpawn (Marker2D)                  posição do objetivo final
##   │   ├── EnemySpawn_0 (Marker2D)               spawn de inimigo
##   │   ├── EnemySpawn_1 (Marker2D)
##   │   ├── TreasureChest_0 (Marker2D)            tesouro
##   │   ├── Trap_0 (Marker2D)                     armadilha
##   │   └── Item_0 (Marker2D)                     item comum
##   └── RoomBounds (Node2D)                       informação topológica
##       ├── Room_0 (Area2D)                       área com metadata da sala
##       └── ...
##
## Cada spawn/marker tem metadata descritiva:
##   - spawn_type: "enemy" | "treasure" | "trap" | "item" | "entrance" | "exit"
##   - room_id: int  (qual sala contém o marker)
##
## Cada Area2D de Room_N tem metadata:
##   - room_id: int
##   - room_type: "combat" | "treasure" | "puzzle" | "rest" | "entrance" | "boss"
##   - template_id: string
##   - depth_from_entrance: int
##   - connections: Array[int]
##
## A raiz (DungeonScene) tem metadata com a seed e dimensões originais,
## permitindo auditoria e reprodução.

## Tamanho de cada tile em pixels na cena gerada.
## 32 é o padrão da maioria dos jogos 2D em Godot.
const TILE_PIXEL_SIZE: int = 32

## Exporta a dungeon como PackedScene (.tscn) no caminho especificado.
## Retorna OK em sucesso ou código de erro de ResourceSaver.
## Constrói e salva uma cena .tscn a partir dos dados de uma dungeon.
##
## Parâmetros:
##   dungeon_data: dicionário no formato exportado por DungeonExporter
##   output_path:  caminho .tscn de destino
##   with_player:  se true, instancia um Player (res://scenes/player.tscn)
##                 posicionado sobre o EntranceSpawn. Útil para o "Modo
##                 Teste de Mapa" do Viewer. Default false para preservar
##                 a portabilidade da cena (jogos derivados podem instanciar
##                 seus próprios atores sobre os Marker2D).
##
## Retorna OK em sucesso ou um código de erro do ResourceSaver.
static func build_and_save_scene(
	dungeon_data: Dictionary,
	output_path: String,
	with_player: bool = false
) -> int:
	var root: Node2D = _build_root(dungeon_data)
	if root == null:
		push_error("Não foi possível construir a raiz da cena")
		return ERR_CANT_CREATE

	# Modo "Teste de Mapa": adiciona o player de teste posicionado sobre
	# o EntranceSpawn. Se o player.tscn não estiver disponível, segue
	# sem ele em vez de falhar — permite que a cena sirva mesmo em
	# projetos onde o asset foi removido.
	if with_player:
		_attach_test_player(root, dungeon_data)

	# Empacota a árvore de nós num PackedScene gravável
	var packed: PackedScene = PackedScene.new()
	var pack_err: int = packed.pack(root)
	if pack_err != OK:
		push_error("Falha ao empacotar a cena: %d" % pack_err)
		root.queue_free()
		return pack_err

	var save_err: int = ResourceSaver.save(packed, output_path)

	# Libera a árvore temporária; o PackedScene já tem cópia serializada
	root.queue_free()
	return save_err

## Caminho da PackedScene do player de teste. Constante em vez de literal
## espalhado para facilitar futura troca por outro asset.
const PLAYER_SCENE_PATH: String = "res://scenes/player.tscn"

## Anexa um nó Player (instância de player.tscn) à raiz da cena, posicionado
## sobre a sala de entrada. Operação silenciosa: se o asset não puder ser
## carregado ou se não existir EntranceSpawn, apenas registra um aviso e
## retorna sem afetar o restante da cena.
static func _attach_test_player(root: Node2D, data: Dictionary) -> void:
	var player_pscene: PackedScene = load(PLAYER_SCENE_PATH) as PackedScene
	if player_pscene == null:
		push_warning("with_player=true mas %s não pôde ser carregado." % PLAYER_SCENE_PATH)
		return

	var player_inst: Node = player_pscene.instantiate()
	if player_inst == null:
		push_warning("Falha ao instanciar %s" % PLAYER_SCENE_PATH)
		return

	# Localiza posição inicial: centro da sala de entrada.
	# Em casos patológicos (sem sala de entrada), faz fallback para (0,0)
	# em coordenadas de mundo, o que pode parecer estranho mas é seguro.
	var spawn_pos: Vector2 = _entrance_world_position(data)
	if player_inst is Node2D:
		(player_inst as Node2D).position = spawn_pos

	player_inst.name = "Player"
	root.add_child(player_inst)
	# Owner = root é necessário para que a serialização inclua o nó.
	# Como player_inst é uma cena instanciada, basta setar o owner do
	# nó-raiz dela; os filhos internos preservam sua "instance" como
	# referência ao .tscn original (gerando ext_resource no .tscn final).
	player_inst.owner = root

## Retorna a posição em coordenadas de mundo do centro da sala de entrada,
## que é onde o EntranceSpawn é colocado no _build_spawn_points. Replica
## a lógica para não depender da ordem de construção dos containers.
static func _entrance_world_position(data: Dictionary) -> Vector2:
	for rd in data.get("rooms", []):
		if String(rd.get("type", "")) == "entrance":
			var c: Dictionary = rd.get("center", {})
			return _grid_to_world(int(c.get("x", 0)), int(c.get("y", 0)))
	# Fallback: centro do mapa
	var meta: Dictionary = data.get("metadata", {})
	var mw: int = int(meta.get("map_width", 0))
	var mh: int = int(meta.get("map_height", 0))
	return _grid_to_world(mw / 2, mh / 2)

# ==========================================================================
# CONSTRUÇÃO DA ÁRVORE DE NÓS
# ==========================================================================

static func _build_root(data: Dictionary) -> Node2D:
	var metadata: Dictionary = data.get("metadata", {})
	var grid: Array = data.get("grid", [])
	if grid.is_empty() or not (grid[0] is Array):
		push_error("Grid inválido no dungeon_data")
		return null

	var map_w: int = int(metadata.get("map_width", grid[0].size()))
	var map_h: int = int(metadata.get("map_height", grid.size()))

	# ---- Nó raiz ----
	var root: Node2D = Node2D.new()
	root.name = "DungeonScene"
	# Metadata auditável — preserva a proveniência da cena
	root.set_meta("seed", int(metadata.get("seed", 0)))
	root.set_meta("map_width", map_w)
	root.set_meta("map_height", map_h)
	root.set_meta("tile_size", TILE_PIXEL_SIZE)
	root.set_meta("format_version", String(data.get("format_version", "1.0.0")))
	root.set_meta("source", "Generated by TCC Dungeon Generator")

	# IMPORTANTE: para PackedScene.pack() funcionar, todos os filhos precisam
	# ter owner = root. Caso contrário, a serialização os ignora silenciosamente.

	# ---- Fundo marrom (replica o plano de fundo do gerador) ----
	var background: ColorRect = _build_background(map_w, map_h)
	root.add_child(background)
	background.owner = root

	# ---- Camada de tiles (renderização) ----
	var tile_layer: TileMapLayer = _build_tilemap_layer(grid, map_w, map_h)
	root.add_child(tile_layer)
	tile_layer.owner = root

	# ---- Colisão (todas as paredes + bordas de corredores) ----
	# Inclui: toda célula WALL + toda célula EMPTY adjacente a CORRIDOR.
	# Isso impede o jogador de sair por qualquer parede interna/externa
	# e também de escapar pelas bordas laterais de corredores abertos.
	var walls_body: StaticBody2D = _build_walls_collision(grid, map_w, map_h)
	root.add_child(walls_body)
	_set_owner_recursive(walls_body, root)

	# ---- Pontos de spawn ----
	var spawn_container: Node2D = _build_spawn_points(data)
	root.add_child(spawn_container)
	_set_owner_recursive(spawn_container, root)

	# ---- Bounds das salas (metadata topológica) ----
	var rooms_container: Node2D = _build_room_bounds(data)
	root.add_child(rooms_container)
	_set_owner_recursive(rooms_container, root)

	return root

## Seta recursivamente o owner de um nó e todos os seus descendentes.
## PackedScene.pack() só serializa nós cujo owner == root, então este
## passo é obrigatório para que a cena gerada contenha a árvore completa.
static func _set_owner_recursive(node: Node, owner: Node) -> void:
	node.owner = owner
	for child in node.get_children():
		_set_owner_recursive(child, owner)

## Constrói um ColorRect que cobre todo o retângulo do mapa, com a cor
## de fundo marrom escura do gerador. Fica atrás dos tiles para preencher
## as células EMPTY com a mesma tonalidade das paredes — isso replica
## o visual de "rocha contínua" do gerador original.
static func _build_background(map_w: int, map_h: int) -> ColorRect:
	var bg: ColorRect = ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.16, 0.14, 0.12)  # mesmo tom usado no gerador
	bg.position = Vector2.ZERO
	bg.size = Vector2(map_w * TILE_PIXEL_SIZE, map_h * TILE_PIXEL_SIZE)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ColorRect é um Control, então não afeta a hierarquia de Node2D
	# nem recebe transformações de zoom/pan por padrão — o que é ok
	# quando a cena é instanciada como filha direta da cena do jogo.
	# Mantemos z_index explícito para garantir ordem de desenho.
	bg.z_index = -10
	return bg

# ==========================================================================
# CAMADA DE TILES
# ==========================================================================

## Constrói um TileMapLayer com um TileSet procedural.
## O TileSet tem múltiplas linhas de atlas:
##   Linha 0: tiles "normais" — posições (0,0) a (5,0)
##     0: floor_base  (chão caminhável base — cor sólida)
##     1: wall_base   (tile legado — não usado diretamente)
##     2: corridor_base (corredor base)
##     3: door        (porta)
##     4: entrance    (célula de entrada destacada)
##     5: exit        (célula de saída destacada)
##   Linha 1: 16 variantes de parede 3D — posições (0,1) a (15,1)
##     cada uma corresponde a uma combinação de vizinhos (bitmask NLSO):
##     bit 0=Norte, bit 1=Leste, bit 2=Sul, bit 3=Oeste
##   Linha 2: 6 variantes de chão com ±4% de brilho (0,2) a (5,2)
##   Linha 3: 6 variantes de corredor com ±4% de brilho (0,3) a (5,3)
##
## A variante de floor/corridor para cada célula é escolhida por uma hash
## determinística de (x, y), replicando o efeito de textura sutil do
## gerador original.
const FLOOR_VARIANTS: int = 6
const CORRIDOR_VARIANTS: int = 6

static func _build_tilemap_layer(grid: Array, map_w: int, map_h: int) -> TileMapLayer:
	var layer: TileMapLayer = TileMapLayer.new()
	layer.name = "TileMapLayer"

	var tileset: TileSet = _build_procedural_tileset()
	layer.tile_set = tileset

	# Mapeamento dos tipos não-parede/chão/corredor para a linha 0 do atlas.
	# FLOOR e CORRIDOR usam variantes; os demais têm um único tile.
	var cell_to_atlas: Dictionary = {
		Config.CellType.DOOR:     Vector2i(3, 0),
		Config.CellType.ENTRANCE: Vector2i(4, 0),
		Config.CellType.EXIT:     Vector2i(5, 0)
	}

	for y in range(map_h):
		if y >= grid.size():
			break
		var row: Array = grid[y]
		for x in range(map_w):
			if x >= row.size():
				break
			var cell: int = int(row[x])

			# Paredes (e EMPTY) usam bitmask de vizinhos
			if cell == Config.CellType.WALL or cell == Config.CellType.EMPTY:
				var bitmask: int = _compute_wall_bitmask(grid, x, y, map_w, map_h)
				layer.set_cell(Vector2i(x, y), 0, Vector2i(bitmask, 1))
				continue

			# Chão: escolhe variante pela hash determinística da posição
			# (mesmo efeito do renderer do gerador principal)
			if cell == Config.CellType.FLOOR \
					or cell == Config.CellType.RUBBLE \
					or cell == Config.CellType.ENEMY \
					or cell == Config.CellType.TREASURE \
					or cell == Config.CellType.TRAP \
					or cell == Config.CellType.ITEM:
				var fv: int = _hash_variant(x, y, FLOOR_VARIANTS)
				layer.set_cell(Vector2i(x, y), 0, Vector2i(fv, 2))
				continue

			# Corredor: variantes próprias
			if cell == Config.CellType.CORRIDOR:
				var cv: int = _hash_variant(x, y, CORRIDOR_VARIANTS)
				layer.set_cell(Vector2i(x, y), 0, Vector2i(cv, 3))
				continue

			# Outros (DOOR, ENTRANCE, EXIT)
			if cell_to_atlas.has(cell):
				layer.set_cell(Vector2i(x, y), 0, cell_to_atlas[cell])

	return layer

## Hash determinística de posição que retorna um índice em [0, modulo).
## Mesma fórmula usada no DungeonRenderer para variação sutil de chão.
static func _hash_variant(x: int, y: int, modulo: int) -> int:
	var h: int = (x * 374761393 + y * 668265263) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0x7FFFFFFF
	return h % modulo

## Calcula o bitmask de vizinhos-parede para uma célula (x,y).
## Vizinhos considerados: N (acima), L (direita), S (abaixo), O (esquerda).
## Tanto WALL quanto EMPTY contam como "parede" para fins de bitmask, de
## modo que paredes se fundem visualmente com a rocha externa.
## Células fora do grid também contam como parede (bordas do mapa).
static func _compute_wall_bitmask(grid: Array, x: int, y: int, map_w: int, map_h: int) -> int:
	var mask: int = 0
	# Norte
	if _is_wall_at(grid, x, y - 1, map_w, map_h):
		mask |= 1
	# Leste
	if _is_wall_at(grid, x + 1, y, map_w, map_h):
		mask |= 2
	# Sul
	if _is_wall_at(grid, x, y + 1, map_w, map_h):
		mask |= 4
	# Oeste
	if _is_wall_at(grid, x - 1, y, map_w, map_h):
		mask |= 8
	return mask

## True se a célula (x,y) é parede ou área sólida (WALL/EMPTY/fora do grid).
static func _is_wall_at(grid: Array, x: int, y: int, map_w: int, map_h: int) -> bool:
	if x < 0 or x >= map_w or y < 0 or y >= map_h:
		return true
	if y >= grid.size():
		return true
	var row: Array = grid[y]
	if x >= row.size():
		return true
	var c: int = int(row[x])
	return c == Config.CellType.WALL or c == Config.CellType.EMPTY

## Constrói um TileSet procedural com 2 linhas de atlas:
##   Linha 0: 6 tiles "lisos" (floor, wall_base, corridor, door, entrance, exit)
##   Linha 1: 16 variantes de parede com chanfros 3D segundo o bitmask NLSO
##
## O TileSet é inteiramente gerado em código — sem arquivos externos.
## A colisão não é aplicada via TileSet (que teria limitações de API), mas
## sim via StaticBody2D separado, construído por _build_walls_collision.
static func _build_procedural_tileset() -> TileSet:
	var tileset: TileSet = TileSet.new()
	tileset.tile_size = Vector2i(TILE_PIXEL_SIZE, TILE_PIXEL_SIZE)

	var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
	atlas.texture = _generate_atlas_texture()
	atlas.texture_region_size = Vector2i(TILE_PIXEL_SIZE, TILE_PIXEL_SIZE)

	# Linha 0: 6 tiles normais
	for i in range(6):
		atlas.create_tile(Vector2i(i, 0))
	# Linha 1: 16 variantes de parede (bitmask 0..15)
	for i in range(16):
		atlas.create_tile(Vector2i(i, 1))
	# Linha 2: variantes de floor (tonalidade sutil)
	for i in range(FLOOR_VARIANTS):
		atlas.create_tile(Vector2i(i, 2))
	# Linha 3: variantes de corridor (tonalidade sutil)
	for i in range(CORRIDOR_VARIANTS):
		atlas.create_tile(Vector2i(i, 3))

	tileset.add_source(atlas, 0)
	return tileset

# ==========================================================================
# COLISÃO DE PAREDES
# ==========================================================================

## Constrói um único StaticBody2D com colisões em:
##   (a) todas as células WALL (paredes de sala e internas)
##   (b) todas as células EMPTY adjacentes a CORRIDOR (bordas laterais
##       dos corredores — impede que o jogador saia por elas)
##
## O resultado é uma "casca" completa em torno de toda área caminhável:
## o jogador pode andar pelas salas e corredores, mas nunca sai para a
## rocha bruta (EMPTY).
static func _build_walls_collision(grid: Array, map_w: int, map_h: int) -> StaticBody2D:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "WallsCollision"
	body.collision_layer = 1  # bit 1 — ajustável no inspetor pelo consumidor
	body.collision_mask = 0   # o corpo não detecta, só bloqueia

	# RectangleShape2D compartilhado entre todas as células — mais eficiente
	# que uma shape por CollisionShape (que duplicariam o mesmo recurso).
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(TILE_PIXEL_SIZE, TILE_PIXEL_SIZE)

	var shape_count: int = 0
	for y in range(map_h):
		if y >= grid.size():
			break
		var row: Array = grid[y]
		for x in range(map_w):
			if x >= row.size():
				break
			var cell: int = int(row[x])
			var needs_collision: bool = false
			if cell == Config.CellType.WALL:
				# Toda parede bloqueia
				needs_collision = true
			elif cell == Config.CellType.EMPTY:
				# EMPTY só bloqueia se tocar um corredor (evita escape lateral)
				needs_collision = _has_corridor_neighbor(grid, x, y, map_w, map_h)

			if not needs_collision:
				continue

			var cshape: CollisionShape2D = CollisionShape2D.new()
			cshape.name = "Col_%d" % shape_count
			cshape.shape = shape
			cshape.position = _grid_to_world(x, y)
			body.add_child(cshape)
			shape_count += 1

	return body

## True se a célula (x,y) tem pelo menos um vizinho (em 8-conexão) que
## é um CORRIDOR. Usado para decidir se uma célula EMPTY deve receber
## colisão — evitando que o jogador escape pela lateral de um corredor.
static func _has_corridor_neighbor(grid: Array, x: int, y: int, map_w: int, map_h: int) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx: int = x + dx
			var ny: int = y + dy
			if nx < 0 or nx >= map_w or ny < 0 or ny >= map_h:
				continue
			if ny >= grid.size():
				continue
			var row: Array = grid[ny]
			if nx >= row.size():
				continue
			if int(row[nx]) == Config.CellType.CORRIDOR:
				return true
	return false

## Gera uma textura PNG contendo 6 tiles lado a lado, cada um pintado com
## uma cor sólida extraída do Config.CELL_COLORS original. Esta é a
## "arte" do tileset, minimalista mas suficiente para diferenciar as
## células visualmente.
## Gera uma textura 2D contendo:
##   - Linha 0 (6 tiles): floor, wall_base, corridor, door, entrance, exit
##   - Linha 1 (16 tiles): variantes de parede 3D conforme bitmask NLSO
##
## Tamanho total: (max(6,16) * TILE_PIXEL_SIZE) × (2 * TILE_PIXEL_SIZE)
##              = 16 * 32 × 64 pixels = 512 × 64
##
## As cores usadas são as mesmas do gerador original (Config.CELL_COLORS),
## garantindo coerência visual entre o mapa no viewer e na cena exportada.
static func _generate_atlas_texture() -> ImageTexture:
	var size: int = TILE_PIXEL_SIZE
	var cols: int = 16  # linha 1 usa 16 colunas (maior)
	var total_w: int = size * cols
	var total_h: int = size * 4  # agora 4 linhas: normal, walls, floor-variants, corridor-variants
	var image: Image = Image.create(total_w, total_h, false, Image.FORMAT_RGBA8)

	# ---- LINHA 0: tiles "lisos" ----
	var floor_c: Color = Config.CELL_COLORS[Config.CellType.FLOOR]
	var wall_c: Color = Config.CELL_COLORS[Config.CellType.WALL]
	var corridor_c: Color = Config.CELL_COLORS[Config.CellType.CORRIDOR]
	var door_c: Color = Config.CELL_COLORS[Config.CellType.DOOR]
	var entrance_c: Color = Config.CELL_COLORS[Config.CellType.ENTRANCE]
	var exit_c: Color = Config.CELL_COLORS[Config.CellType.EXIT]

	var row0_colors: Array = [floor_c, wall_c, corridor_c, door_c, entrance_c, exit_c]
	for i in range(6):
		var c: Color = row0_colors[i]
		_paint_lisa_tile(image, i * size, 0, size, c)

	# ---- LINHA 1: 16 variantes de parede 3D ----
	# Bitmask bit 0=N, bit 1=L, bit 2=S, bit 3=O (1 = vizinho é parede).
	# Chanfros aparecem apenas nos lados SEM vizinho-parede:
	#   topo claro se bit N == 0
	#   esquerda clara se bit O == 0
	#   base escura se bit S == 0
	#   direita escura se bit L == 0
	# Assim, blocos adjacentes se fundem naturalmente.
	for bitmask in range(16):
		_paint_wall_tile_3d(image, bitmask * size, size, size, wall_c, bitmask)

	# ---- LINHA 2: variantes de chão com tonalidade sutil ----
	# Distribuímos N variantes igualmente espaçadas de −4% a +4% de brilho,
	# replicando o efeito de textura sutil do renderer principal.
	# Sem bordas — o "contorno" já é dado pelas paredes 3D circundantes.
	for i in range(FLOOR_VARIANTS):
		var t: float = (float(i) / float(max(1, FLOOR_VARIANTS - 1))) - 0.5  # [-0.5, +0.5]
		var jitter: float = t * 0.08  # amplitude ±4%
		var tinted: Color = Color(
			clamp(floor_c.r + jitter, 0.0, 1.0),
			clamp(floor_c.g + jitter * 0.9, 0.0, 1.0),
			clamp(floor_c.b + jitter * 0.8, 0.0, 1.0),
			1.0
		)
		image.fill_rect(Rect2i(i * size, size * 2, size, size), tinted)

	# ---- LINHA 3: variantes de corredor ----
	for i in range(CORRIDOR_VARIANTS):
		var t2: float = (float(i) / float(max(1, CORRIDOR_VARIANTS - 1))) - 0.5
		var jitter2: float = t2 * 0.08
		var tinted2: Color = Color(
			clamp(corridor_c.r + jitter2, 0.0, 1.0),
			clamp(corridor_c.g + jitter2 * 0.9, 0.0, 1.0),
			clamp(corridor_c.b + jitter2 * 0.8, 0.0, 1.0),
			1.0
		)
		image.fill_rect(Rect2i(i * size, size * 3, size, size), tinted2)

	return ImageTexture.create_from_image(image)

## Pinta um tile simples com cor sólida e borda escura fina.
## Usado para os tiles lisos da linha 0.
static func _paint_lisa_tile(image: Image, x_start: int, y_start: int, size: int, c: Color) -> void:
	image.fill_rect(Rect2i(x_start, y_start, size, size), c)
	var border: Color = c.darkened(0.35)
	image.fill_rect(Rect2i(x_start, y_start, size, 1), border)                    # topo
	image.fill_rect(Rect2i(x_start, y_start + size - 1, size, 1), border)         # base
	image.fill_rect(Rect2i(x_start, y_start, 1, size), border)                    # esq
	image.fill_rect(Rect2i(x_start + size - 1, y_start, 1, size), border)         # dir

## Pinta um tile de parede com efeito 3D baseado no bitmask de vizinhos.
## Chanfros claros (luz vindo do topo-esquerda) nos lados SEM vizinho;
## chanfros escuros (sombra) nos outros.
static func _paint_wall_tile_3d(image: Image, x_start: int, y_start: int, size: int,
		base: Color, bitmask: int) -> void:
	# Preenche o corpo da parede
	image.fill_rect(Rect2i(x_start, y_start, size, size), base)

	var light: Color = base.lightened(0.22)  # chanfro claro
	var dark: Color = base.darkened(0.35)    # chanfro escuro
	var bevel: int = max(2, int(size * 0.15))  # espessura do chanfro

	var has_north: bool = (bitmask & 1) != 0
	var has_east: bool = (bitmask & 2) != 0
	var has_south: bool = (bitmask & 4) != 0
	var has_west: bool = (bitmask & 8) != 0

	# Chanfro superior (claro) só se NÃO há parede acima
	if not has_north:
		image.fill_rect(Rect2i(x_start, y_start, size, bevel), light)
	# Chanfro esquerdo (claro) só se NÃO há parede à esquerda
	if not has_west:
		image.fill_rect(Rect2i(x_start, y_start, bevel, size), light)
	# Chanfro inferior (escuro) só se NÃO há parede abaixo
	if not has_south:
		image.fill_rect(Rect2i(x_start, y_start + size - bevel, size, bevel), dark)
	# Chanfro direito (escuro) só se NÃO há parede à direita
	if not has_east:
		image.fill_rect(Rect2i(x_start + size - bevel, y_start, bevel, size), dark)

# ==========================================================================
# SPAWN POINTS (markers)
# ==========================================================================

static func _build_spawn_points(data: Dictionary) -> Node2D:
	var container: Node2D = Node2D.new()
	container.name = "SpawnPoints"

	var rooms: Array = data.get("rooms", [])
	var enemy_idx: int = 0
	var treasure_idx: int = 0
	var trap_idx: int = 0
	var item_idx: int = 0
	var entrance_found: bool = false
	var exit_found: bool = false

	for rd in rooms:
		var room_id: int = int(rd.get("id", 0))
		var rtype: String = String(rd.get("type", "combat"))
		var contents: Dictionary = rd.get("contents", {})

		# Markers da sala de entrada e boss: usamos o CENTRO da sala
		# (que é onde está a célula ENTRANCE/EXIT no grid)
		if rtype == "entrance" and not entrance_found:
			var center: Dictionary = rd.get("center", {})
			var m: Marker2D = _make_marker(
				"EntranceSpawn",
				_grid_to_world(int(center.get("x", 0)), int(center.get("y", 0))),
				"entrance",
				room_id
			)
			container.add_child(m)
			entrance_found = true
		elif rtype == "boss" and not exit_found:
			var center2: Dictionary = rd.get("center", {})
			var m2: Marker2D = _make_marker(
				"ExitSpawn",
				_grid_to_world(int(center2.get("x", 0)), int(center2.get("y", 0))),
				"exit",
				room_id
			)
			container.add_child(m2)
			exit_found = true

		# Povoamento interno da sala
		for p in contents.get("enemies", []):
			container.add_child(_make_marker(
				"EnemySpawn_%d" % enemy_idx,
				_grid_to_world(int(p.get("x", 0)), int(p.get("y", 0))),
				"enemy",
				room_id
			))
			enemy_idx += 1
		for p in contents.get("treasures", []):
			container.add_child(_make_marker(
				"TreasureChest_%d" % treasure_idx,
				_grid_to_world(int(p.get("x", 0)), int(p.get("y", 0))),
				"treasure",
				room_id
			))
			treasure_idx += 1
		for p in contents.get("traps", []):
			container.add_child(_make_marker(
				"Trap_%d" % trap_idx,
				_grid_to_world(int(p.get("x", 0)), int(p.get("y", 0))),
				"trap",
				room_id
			))
			trap_idx += 1
		for p in contents.get("items", []):
			container.add_child(_make_marker(
				"Item_%d" % item_idx,
				_grid_to_world(int(p.get("x", 0)), int(p.get("y", 0))),
				"item",
				room_id
			))
			item_idx += 1

	return container

## Cria um Marker2D com um placeholder visual (Sprite2D) filho indicando
## o tipo. O placeholder usa cores e formas distintas que combinam com
## a legenda do gerador — inimigo=círculo vermelho, tesouro=losango dourado,
## item=triângulo ciano, armadilha=X roxo, entrada=círculo verde, saída=
## círculo vermelho escuro. O jogo consumidor pode trocar esses placeholders
## por suas próprias cenas (inimigos reais, baús, etc) e o filho visual
## pode ser removido/substituído.
static func _make_marker(node_name: String, pos: Vector2, spawn_type: String, room_id: int) -> Marker2D:
	var m: Marker2D = Marker2D.new()
	m.name = node_name
	m.position = pos
	m.set_meta("spawn_type", spawn_type)
	m.set_meta("room_id", room_id)

	# Filho visual (Sprite2D com textura procedural)
	var placeholder: Sprite2D = Sprite2D.new()
	placeholder.name = "Placeholder"
	placeholder.texture = _get_placeholder_texture(spawn_type)
	# Um pouco menor que o tile para deixar respirar visualmente
	var s: float = float(TILE_PIXEL_SIZE) * 0.75 / float(PLACEHOLDER_SIZE)
	placeholder.scale = Vector2(s, s)
	m.add_child(placeholder)

	return m

## Tamanho base (em pixels) das texturas de placeholder antes do scale.
## Usar 24px dá boa resolução sem consumir muita memória.
const PLACEHOLDER_SIZE: int = 24

## Cache estático das texturas de placeholder — cada tipo é gerado uma
## vez e reutilizado. Garante que todas as instâncias do mesmo tipo
## compartilham a mesma textura na memória.
static var _placeholder_cache: Dictionary = {}

static func _get_placeholder_texture(spawn_type: String) -> ImageTexture:
	if _placeholder_cache.has(spawn_type):
		return _placeholder_cache[spawn_type]
	var tex: ImageTexture = _generate_placeholder(spawn_type)
	_placeholder_cache[spawn_type] = tex
	return tex

## Gera a textura de placeholder para um tipo de spawn. Cada tipo tem
## cor e forma próprias, inspiradas nos símbolos usados no gerador.
static func _generate_placeholder(spawn_type: String) -> ImageTexture:
	var size: int = PLACEHOLDER_SIZE
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))  # fundo transparente

	match spawn_type:
		"enemy":
			# Círculo vermelho preenchido com contorno escuro
			_draw_filled_circle(img, size / 2, size / 2, size / 2 - 2,
				Color(0.95, 0.25, 0.25), Color(0.4, 0.05, 0.05))
		"treasure":
			# Losango dourado
			_draw_diamond(img, size / 2, size / 2, size / 2 - 2,
				Color(1.0, 0.85, 0.20), Color(0.4, 0.3, 0.0))
		"item":
			# Triângulo verde-ciano apontando para cima
			_draw_triangle_up(img, size / 2, size / 2, size / 2 - 2,
				Color(0.30, 0.85, 0.70), Color(0.05, 0.3, 0.25))
		"trap":
			# X roxo (duas linhas cruzadas espessas)
			_draw_cross_x(img, size / 2, size / 2, size / 2 - 3,
				Color(0.75, 0.25, 0.80))
		"entrance":
			# Círculo verde brilhante com borda branca
			_draw_filled_circle(img, size / 2, size / 2, size / 2 - 2,
				Color(0.22, 0.78, 0.32), Color.WHITE)
		"exit":
			# Círculo vermelho escuro com borda branca
			_draw_filled_circle(img, size / 2, size / 2, size / 2 - 2,
				Color(0.82, 0.22, 0.22), Color.WHITE)
		_:
			# Default: ponto branco pequeno
			_draw_filled_circle(img, size / 2, size / 2, 3,
				Color.WHITE, Color.BLACK)

	return ImageTexture.create_from_image(img)

## Desenha um círculo preenchido com contorno. Usa a equação x²+y² ≤ r²
## pixel a pixel (implementação simples, adequada ao tamanho pequeno).
static func _draw_filled_circle(img: Image, cx: int, cy: int, radius: int,
		fill: Color, border: Color) -> void:
	var r2: int = radius * radius
	var outer_r2: int = (radius + 1) * (radius + 1)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var dx: int = x - cx
			var dy: int = y - cy
			var dist2: int = dx * dx + dy * dy
			if dist2 <= r2 - 2 * radius:
				img.set_pixel(x, y, fill)
			elif dist2 <= outer_r2:
				img.set_pixel(x, y, border)

## Desenha um losango preenchido (diamond) com contorno.
## Abrangência: |dx| + |dy| ≤ r
static func _draw_diamond(img: Image, cx: int, cy: int, radius: int,
		fill: Color, border: Color) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var d: int = abs(x - cx) + abs(y - cy)
			if d < radius:
				img.set_pixel(x, y, fill)
			elif d <= radius:
				img.set_pixel(x, y, border)

## Desenha um triângulo preenchido apontando para cima.
## Vértice superior em (cx, cy - radius), base inferior de
## (cx - radius, cy + radius*0.7) a (cx + radius, cy + radius*0.7).
static func _draw_triangle_up(img: Image, cx: int, cy: int, radius: int,
		fill: Color, border: Color) -> void:
	var base_y: int = cy + int(radius * 0.7)
	var top_y: int = cy - radius
	for y in range(top_y, base_y + 1):
		# Para cada linha, largura aumenta linearmente
		var t: float = float(y - top_y) / float(base_y - top_y)
		var half: int = int(t * radius)
		for x in range(cx - half, cx + half + 1):
			if x < 0 or x >= img.get_width() or y < 0 or y >= img.get_height():
				continue
			# Borda nas extremidades
			if x == cx - half or x == cx + half or y == top_y or y == base_y:
				img.set_pixel(x, y, border)
			else:
				img.set_pixel(x, y, fill)

## Desenha um X (duas linhas diagonais espessas).
static func _draw_cross_x(img: Image, cx: int, cy: int, radius: int,
		color: Color) -> void:
	var thickness: int = 2
	for i in range(-radius, radius + 1):
		for t in range(-thickness, thickness + 1):
			# Diagonal \
			var x1: int = cx + i
			var y1: int = cy + i + t
			if x1 >= 0 and x1 < img.get_width() and y1 >= 0 and y1 < img.get_height():
				img.set_pixel(x1, y1, color)
			# Diagonal /
			var x2: int = cx + i
			var y2: int = cy - i + t
			if x2 >= 0 and x2 < img.get_width() and y2 >= 0 and y2 < img.get_height():
				img.set_pixel(x2, y2, color)

# ==========================================================================
# ROOM BOUNDS (metadata topológica como Area2D)
# ==========================================================================

## Para cada sala, cria um Area2D com forma retangular cobrindo seu
## território no mapa, com metadata completa. Isso permite que o jogo
## consumidor detecte quando o jogador entra/sai de uma sala e use a
## metadata para lógica (ex: "tocar música diferente em salas de boss").
## Para cada sala, cria um Node2D posicionado no seu canto superior-esquerdo,
## com metadata completa. O jogo consumidor pode usar a metadata (rect,
## room_type, connections, depth) para implementar lógica de progresso,
## mini-mapa, música contextual, etc.
##
## Se o consumidor quiser detecção automática (body_entered / body_exited),
## basta substituir estes Node2D por Area2D + CollisionShape no editor —
## os dados permanecem iguais.
static func _build_room_bounds(data: Dictionary) -> Node2D:
	var container: Node2D = Node2D.new()
	container.name = "RoomBounds"

	var rooms: Array = data.get("rooms", [])
	for rd in rooms:
		var rect_data: Dictionary = rd.get("rect", {})
		var rx: int = int(rect_data.get("x", 0))
		var ry: int = int(rect_data.get("y", 0))
		var rw: int = int(rect_data.get("width", 1))
		var rh: int = int(rect_data.get("height", 1))

		var node: Node2D = Node2D.new()
		node.name = "Room_%d" % int(rd.get("id", 0))
		# Posiciona no canto superior-esquerdo do rect (em pixels)
		node.position = Vector2(rx * TILE_PIXEL_SIZE, ry * TILE_PIXEL_SIZE)
		# Metadata para o jogo consumidor
		node.set_meta("room_id", int(rd.get("id", 0)))
		node.set_meta("room_type", String(rd.get("type", "combat")))
		node.set_meta("template_id", String(rd.get("template_id", "")))
		node.set_meta("depth_from_entrance", int(rd.get("depth_from_entrance", 0)))
		node.set_meta("connections", rd.get("connections", []))
		# Dimensões do retângulo (em células de grid, não pixels) —
		# permite ao consumidor reconstruir o rect exato se precisar
		node.set_meta("rect_cells", {
			"x": rx, "y": ry, "width": rw, "height": rh
		})
		node.set_meta("rect_pixels", {
			"width": rw * TILE_PIXEL_SIZE,
			"height": rh * TILE_PIXEL_SIZE
		})

		container.add_child(node)
	return container

# ==========================================================================
# HELPERS
# ==========================================================================

## Converte coordenadas de grid (células) para coordenadas de mundo (pixels).
## A célula (x, y) do grid ocupa o quadrado [x*TS .. (x+1)*TS) × [y*TS .. (y+1)*TS)
## em pixels. Markers são posicionados no CENTRO da célula.
static func _grid_to_world(gx: int, gy: int) -> Vector2:
	return Vector2(
		(float(gx) + 0.5) * TILE_PIXEL_SIZE,
		(float(gy) + 0.5) * TILE_PIXEL_SIZE
	)
