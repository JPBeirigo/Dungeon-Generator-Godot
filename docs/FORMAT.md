# Formato de Exportação de Dungeon

Documentação do formato JSON produzido pelo sistema gerador.
Versão do formato: **1.0.0**

## Visão Geral

Uma dungeon exportada é um arquivo JSON contendo:

1. Metadados da geração (seed, dimensões, timestamp)
2. Grid de tipos de célula (matriz 2D de inteiros)
3. Matriz de colisão pré-computada (matriz 2D de booleans)
4. Legenda dos tipos de célula
5. Lista de salas com propriedades e conteúdo
6. Lista de arestas do grafo de conectividade
7. Estatísticas agregadas

O formato é **auto-contido**: todo o necessário para reconstruir o mapa e
popular o jogo está no arquivo, sem dependências externas.

## Estrutura raiz

```json
{
  "format_version": "1.0.0",
  "metadata": { ... },
  "grid": [ [int, ...], ... ],
  "collision_mask": [ [bool, ...], ... ],
  "cell_legend": { "0": "empty", "1": "floor", ... },
  "rooms": [ { ... }, ... ],
  "edges": [ { "from_room": 0, "to_room": 1 }, ... ],
  "statistics": { ... }
}
```

## `metadata`

```json
"metadata": {
  "seed": 1234567,
  "map_width": 80,
  "map_height": 50,
  "generation_time_ms": 87,
  "generated_at": "2026-04-21T14:32:11",
  "generator_info": {
	"name": "Hybrid BSP+Graph Dungeon Generator",
	"source": "TCC UNAERP 2025 - João Pedro Ferreira Beirigo"
  }
}
```

## `grid`

Matriz 2D de inteiros com `map_height` linhas e `map_width` colunas, indexada
como `grid[y][x]`. Cada inteiro corresponde a um tipo de célula — consulte
`cell_legend` para traduzir.

## `collision_mask`

Matriz 2D de booleans com as mesmas dimensões do `grid`. Cada entrada indica
se a célula **bloqueia** movimento:

- `true` = bloqueado (parede ou área fora do mapa)
- `false` = caminhável (chão, corredor, célula com item, etc.)

Permite implementar colisões sem precisar entender os tipos semânticos.
Útil para engines não-Godot.

## `cell_legend`

Mapeamento dos inteiros usados em `grid` para nomes legíveis:

| Inteiro | Nome           | Descrição |
|:-------:|----------------|-----------|
| 0       | `empty`        | Fora do mapa (rocha, void) |
| 1       | `floor`        | Chão de sala caminhável |
| 2       | `wall`         | Parede (bloqueia movimento) |
| 3       | `door`         | Porta entre sala e corredor |
| 4       | `corridor`     | Corredor caminhável |
| 5       | `entrance`     | Ponto de entrada do jogador |
| 6       | `exit`         | Objetivo final (boss/saída) |
| 7       | `enemy_spawn`  | Posição de *spawn* de inimigo |
| 8       | `treasure`     | Tesouro coletável |
| 9       | `trap`         | Armadilha |
| 10      | `item`         | Item comum (poção, suprimento) |
| 11      | `rubble`       | Detritos cosméticos (caminhável) |

Os valores inteiros podem mudar em versões futuras do formato; use sempre
os nomes via `cell_legend` para interpretar.

## `rooms`

Array com cada sala da dungeon. Cada entrada:

```json
{
  "id": 0,
  "type": "combat",
  "template_id": "combat_arena",
  "rect": { "x": 5, "y": 3, "width": 10, "height": 9 },
  "center": { "x": 10, "y": 7 },
  "depth_from_entrance": 2,
  "connections": [1, 3, 5],
  "contents": {
	"enemies":   [{"x": 7, "y": 5}, {"x": 13, "y": 5}],
	"treasures": [],
	"traps":     [{"x": 10, "y": 7}],
	"items":     []
  }
}
```

**Campos:**

- `id` — inteiro único que identifica a sala no grafo
- `type` — um de `entrance`, `combat`, `treasure`, `puzzle`, `rest`, `boss`
- `template_id` — nome do template visual usado (debug, pode ser vazio)
- `rect` — retângulo da sala no `grid` (em coordenadas de célula)
- `center` — coordenada do centro geométrico da sala
- `depth_from_entrance` — distância em saltos (BFS) até a sala de entrada
- `connections` — lista de `id`s das salas adjacentes no grafo
- `contents` — listas de posições de cada tipo de elemento na sala

## `edges`

Array de arestas do grafo (cada corredor entre duas salas):

```json
[
  { "from_room": 0, "to_room": 1 },
  { "from_room": 1, "to_room": 2 },
  ...
]
```

Note que o grafo é **não-direcionado**: uma aresta `{from: A, to: B}` é
equivalente a `{from: B, to: A}`. O sistema serializa cada aresta apenas
uma vez.

## `statistics`

Dicionário com métricas agregadas. Campos incluem:

- `room_count`, `edge_count` — contagens básicas do grafo
- `loops_added` — arestas extras além da árvore geradora mínima
- `average_degree`, `max_depth`, `average_depth` — métricas topológicas
- `connectivity_ratio` — razão entre arestas existentes e máximo possível
- `is_fully_connected` — `true` se todas as salas são acessíveis
- `floor_ratio`, `corridor_ratio` — frações do mapa que são caminháveis
- `door_count` — quantidade de portas
- `total_enemies`, `total_treasures`, `total_traps`, `total_items` — totais do povoamento
- `room_type_entropy_bits` — entropia de Shannon da distribuição de tipos
- `room_type_distribution` — contagem por tipo
- `unique_templates_used` — quantos templates distintos foram usados

## Exemplo de consumo em Godot

```gdscript
# Carrega uma dungeon exportada
var file = FileAccess.open("res://dungeons/my_dungeon.json", FileAccess.READ)
var data = JSON.parse_string(file.get_as_text())
file.close()

# Cria o TileMap
var tilemap = TileMap.new()
var grid = data["grid"]
for y in range(grid.size()):
	for x in range(grid[y].size()):
		var cell_type = grid[y][x]
		if cell_type == 1 or cell_type == 4 or cell_type == 5:  # floor/corridor/entrance
			tilemap.set_cell(0, Vector2i(x, y), 0, floor_atlas_coord)
		elif cell_type == 2:  # wall
			tilemap.set_cell(0, Vector2i(x, y), 0, wall_atlas_coord)

# Popula inimigos, tesouros, etc.
for room in data["rooms"]:
	for enemy_pos in room["contents"]["enemies"]:
		var enemy = enemy_scene.instantiate()
		enemy.position = Vector2(enemy_pos["x"], enemy_pos["y"]) * TILE_SIZE
		add_child(enemy)

# Coloca o jogador na entrada
for room in data["rooms"]:
	if room["type"] == "entrance":
		player.position = Vector2(room["center"]["x"], room["center"]["y"]) * TILE_SIZE
		break
```

## Exemplo de consumo em Python

```python
import json

with open("my_dungeon.json") as f:
	data = json.load(f)

print(f"Dungeon seed {data['metadata']['seed']}")
print(f"  {data['statistics']['room_count']} salas, "
	  f"{data['statistics']['total_enemies']} inimigos")

# Encontra a sala de boss
boss_room = next(r for r in data["rooms"] if r["type"] == "boss")
print(f"  Boss na sala {boss_room['id']} (centro: {boss_room['center']})")

# Verifica conectividade com a matriz de colisão
mask = data["collision_mask"]
width = data["metadata"]["map_width"]
height = data["metadata"]["map_height"]
assert len(mask) == height and all(len(row) == width for row in mask)
```

## Versionamento

O campo `format_version` segue [SemVer](https://semver.org/):

- `MAJOR` — mudança incompatível na estrutura (ex: renomear campos, remover seções)
- `MINOR` — adição de campos opcionais sem quebrar consumidores antigos
- `PATCH` — correções de bugs na serialização

Consumidores robustos devem checar `format_version` e aceitar versões
`MAJOR` iguais à que foram escritos para esperar.

## Cena Godot gerada (.tscn)

Além do JSON portátil, o Viewer pode gerar uma cena Godot `.tscn` pronta
para ser instanciada em qualquer projeto Godot 4.x. Essa cena é construída
pela classe `SceneBuilder` a partir dos mesmos dados do JSON.

### Estrutura da cena

```
DungeonScene (Node2D)               raiz, com metadata da seed
├── TileMapLayer                    tiles renderizáveis (sem colisão)
├── WallsCollision (StaticBody2D)   todas as paredes + bordas de corredor
│   ├── Col_0 (CollisionShape2D)
│   └── ...
├── SpawnPoints (Node2D)            agrupador de markers
│   ├── EntranceSpawn (Marker2D)
│   ├── ExitSpawn (Marker2D)
│   ├── EnemySpawn_0..N (Marker2D)
│   ├── TreasureChest_0..N (Marker2D)
│   ├── Trap_0..N (Marker2D)
│   └── Item_0..N (Marker2D)
└── RoomBounds (Node2D)
	├── Room_0 (Node2D)             apenas metadata, sem colisão
	├── Room_1 (Node2D)
	└── ...
```

### Metadata disponível

Cada marker de spawn tem:
- `spawn_type`: `"enemy"`, `"treasure"`, `"trap"`, `"item"`, `"entrance"`, `"exit"`
- `room_id`: inteiro identificando qual sala contém o marker

Cada `Room_N` (Node2D) tem:
- `room_id`: identificador único
- `room_type`: tipo semântico (`combat`, `treasure`, `boss` etc.)
- `template_id`: nome do template usado
- `depth_from_entrance`: distância topológica
- `connections`: lista de IDs das salas adjacentes
- `rect_cells`: dicionário `{x, y, width, height}` em coordenadas de célula
- `rect_pixels`: dicionário `{width, height}` em pixels

A posição do Node2D corresponde ao canto superior-esquerdo da sala em pixels.
Se o consumidor precisar de detecção automática de entrada/saída
(body_entered / body_exited), basta substituir este Node2D por uma Area2D
com CollisionShape2D no editor — os dados continuam iguais.

O nó raiz `DungeonScene` tem:
- `seed`: semente usada na geração
- `map_width`, `map_height`: dimensões em células
- `tile_size`: tamanho de cada tile em pixels (32 por padrão)
- `format_version`: versão do formato JSON origem
- `source`: string identificando o gerador

### TileSet procedural

O TileSet incluído na cena é gerado **em código**, sem dependência de
arquivos de textura externos. Contém 6 tiles em cores sólidas (chão,
parede, corredor, porta, entrada, saída).

Para substituir pelas texturas do seu jogo:
1. Abra a cena no editor da Godot
2. Selecione o `TileMapLayer`
3. No inspetor, clique em `Tile Set` → substitua pela sua própria
4. As coordenadas de atlas (0,0) a (5,0) mapeiam aos tipos na ordem:
   floor, wall, corridor, door, entrance, exit

### Colisão

A cena contém um único nó `WallsCollision` (StaticBody2D) com todas as
colisões do mapa. A estratégia é cobrir completamente o contorno da área
caminhável:

- **Todas as células WALL** recebem um CollisionShape2D do tamanho do
  tile. Isso bloqueia o jogador contra qualquer parede — tanto as
  externas quanto as paredes internas dos templates.
- **Células EMPTY adjacentes a CORRIDOR** também recebem colisão. Isso
  evita que o jogador escape pelas bordas laterais dos corredores, que
  são espaços caminháveis cercados por áreas não-escavadas.

O StaticBody2D tem `collision_layer = 1` e `collision_mask = 0` por
padrão (bloqueia mas não detecta). Para adequar ao esquema do seu
jogo, edite essas propriedades no inspetor.

Todas as formas compartilham um único `RectangleShape2D` em memória via
referência de recurso, evitando duplicação.

### Uso em um jogo consumidor

```gdscript
extends Node2D

func _ready() -> void:
	# Carrega a cena gerada
	var dungeon_scene = load("res://imported/dungeon_scene_42.tscn")
	var dungeon = dungeon_scene.instantiate()
	add_child(dungeon)

	# Posiciona o jogador na entrada
	var entrance = dungeon.get_node("SpawnPoints/EntranceSpawn")
	$Player.position = entrance.global_position

	# Substitui os markers de inimigo por inimigos reais
	var spawns = dungeon.get_node("SpawnPoints")
	for child in spawns.get_children():
		if child.get_meta("spawn_type") == "enemy":
			var enemy = preload("res://enemies/Goblin.tscn").instantiate()
			enemy.global_position = child.global_position
			add_child(enemy)
			child.queue_free()

	# Detecta em qual sala o jogador está (via rect de cada Room_N)
	var rooms_container = dungeon.get_node("RoomBounds")
	for room_node in rooms_container.get_children():
		if room_node.get_meta("room_type") == "boss":
			print("Sala do boss em ", room_node.position)
			# Se quiser detecção automática, substitua este Node2D por
			# uma Area2D + CollisionShape2D no editor da Godot
```
