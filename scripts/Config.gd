extends Node
## Constantes globais do sistema de geração procedural.
## Autoload: Config

# === TIPOS DE CÉLULA (conforme seção 3.4.1 da monografia) ===
enum CellType {
	EMPTY,    # Espaço vazio (fora do mapa)
	FLOOR,    # Chão - área caminhável
	WALL,     # Parede - delimita áreas
	DOOR,     # Porta - conexão entre salas
	CORRIDOR, # Corredor - conecta salas
	ENTRANCE, # Ponto inicial
	EXIT,     # Ponto final
	ENEMY,    # Posição de inimigo
	TREASURE, # Posição de tesouro/item
	TRAP,     # Armadilha
	ITEM,     # Item comum (poção, suprimento, recurso)
	RUBBLE    # Detritos / rachaduras decorativas (cosmético, caminhável)
}

# === TIPOS DE SALA (Vocabulário de Templates - seção 2.3.3) ===
enum RoomType {
	COMBAT,     # Sala de combate
	TREASURE,   # Sala de tesouro
	PUZZLE,     # Sala de puzzle
	REST,       # Sala de repouso
	ENTRANCE,   # Sala inicial
	BOSS,       # Sala do chefe (final)
	CORRIDOR    # Conexão
}

# === CORES PARA VISUALIZAÇÃO (debug/depuração) ===
# Paleta orgânica / roguelike clássico — tons terrosos com contraste suficiente
const CELL_COLORS = {
	CellType.EMPTY:    Color(0.16, 0.14, 0.12),   # Igual ao fundo (rocha)
	CellType.FLOOR:    Color(0.48, 0.42, 0.36),   # Terra clara
	CellType.WALL:     Color(0.22, 0.19, 0.17),   # Terra escura
	CellType.DOOR:     Color(0.78, 0.54, 0.22),   # Madeira
	CellType.CORRIDOR: Color(0.36, 0.31, 0.27),   # Terra média (pedra)
	CellType.ENTRANCE: Color(0.22, 0.78, 0.32),
	CellType.EXIT:     Color(0.82, 0.22, 0.22),
	# Elementos povoados - ficam sobre chão, com cor forte e símbolo distintivo
	CellType.ENEMY:    Color(0.95, 0.25, 0.25),   # Vermelho forte
	CellType.TREASURE: Color(1.00, 0.85, 0.20),   # Amarelo-ouro
	CellType.TRAP:     Color(0.75, 0.25, 0.80),   # Roxo
	CellType.ITEM:     Color(0.30, 0.85, 0.70),   # Verde-ciano
	CellType.RUBBLE:   Color(0.38, 0.34, 0.30)    # Cinza-terra (detritos)
}

const ROOM_TYPE_COLORS = {
	RoomType.COMBAT:   Color(0.80, 0.30, 0.30, 0.4),
	RoomType.TREASURE: Color(0.90, 0.80, 0.20, 0.4),
	RoomType.PUZZLE:   Color(0.30, 0.50, 0.80, 0.4),
	RoomType.REST:     Color(0.30, 0.70, 0.40, 0.4),
	RoomType.ENTRANCE: Color(0.20, 0.80, 0.30, 0.4),
	RoomType.BOSS:     Color(0.60, 0.20, 0.60, 0.4),
	RoomType.CORRIDOR: Color(0.35, 0.30, 0.25, 0.4)
}

# === PARÂMETROS PADRÃO DE GERAÇÃO (seção 3.4.2) ===
const DEFAULT_MAP_WIDTH: int = 80
const DEFAULT_MAP_HEIGHT: int = 50
const DEFAULT_MIN_ROOM_SIZE: int = 6
const DEFAULT_MAX_ROOM_SIZE: int = 20
const DEFAULT_MIN_PARTITION_SIZE: int = 10
const DEFAULT_LOOP_PROBABILITY: float = 0.15
const DEFAULT_MAX_BSP_DEPTH: int = 5

# === CONFIGURAÇÕES VISUAIS ===
const TILE_SIZE: int = 12  # Tamanho do tile em pixels na visualização
