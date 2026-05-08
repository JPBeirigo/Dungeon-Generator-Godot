class_name TemplateLibrary
extends RefCounted
## Biblioteca de templates de salas.
##
## Povoamento por tipo:
##   COMBAT   → inimigos (pattern 'E' + extra) + itens (loot pós-combate, 'I')
##   BOSS     → inimigos em alta densidade + tesouro central ('T')
##   TREASURE → tesouros ('T') + armadilhas ('X')
##   PUZZLE   → tesouro central ('T') + itens ('I' como recompensa) + armadilhas
##   REST     → itens ('I', suprimentos) — sem inimigos/armadilhas
##   ENTRANCE → sem elementos
##
## GARANTIA: Todo tipo tem ao menos UM template com min_size 6×6, para que
## nenhuma sala precise do fallback procedural _auto.

var templates_by_type: Dictionary = {}
var all_templates: Array[RoomTemplate] = []

func _init() -> void:
	_load_combat_templates()
	_load_treasure_templates()
	_load_puzzle_templates()
	_load_rest_templates()
	_load_entrance_templates()
	_load_boss_templates()

# ==========================================================================
# COMBATE — inimigos + itens (loot) + armadilhas ocasionais
# ==========================================================================

func _load_combat_templates() -> void:
	# Compacto 6x6 garantido
	var small: RoomTemplate = RoomTemplate.new(
		"combat_small", Config.RoomType.COMBAT,
		[
			"######",
			"#E...#",
			"#....#",
			"#..I.#",
			"#...E#",
			"######"
		],
		Vector2i(6, 6), Vector2i(8, 8)
	)
	small.extra_enemy_density = 0.03
	small.weight = 1.47
	small.allow_rotation = true
	register_template(small)

	var arena: RoomTemplate = RoomTemplate.new(
		"combat_arena", Config.RoomType.COMBAT,
		[
			"##########",
			"#........#",
			"#.E....E.#",
			"#...##...#",
			"#...##...#",
			"#....I...#",
			"#.E....E.#",
			"#........#",
			"##########"
		],
		Vector2i(10, 9), Vector2i(14, 12)
	)
	arena.extra_enemy_density = 0.02
	arena.weight = 1.09
	arena.allow_rotation = true
	register_template(arena)

	var pillars: RoomTemplate = RoomTemplate.new(
		"combat_pillars", Config.RoomType.COMBAT,
		[
			"#########",
			"#.#...#.#",
			"#....I..#",
			"#...E...#",
			"#.......#",
			"#...E...#",
			"#..I....#",
			"#.#...#.#",
			"#########"
		],
		Vector2i(9, 9), Vector2i(12, 12)
	)
	pillars.extra_enemy_density = 0.03
	pillars.weight = 0.98
	register_template(pillars)

	var l_shape: RoomTemplate = RoomTemplate.new(
		"combat_l_shape", Config.RoomType.COMBAT,
		[
			"#######    ",
			"#.....#    ",
			"#.E.I.#    ",
			"#.....#####",
			"#.........#",
			"#...E..E..#",
			"#.........#",
			"###########"
		],
		Vector2i(11, 8), Vector2i(14, 11)
	)
	l_shape.weight = 0.6
	l_shape.allow_rotation = true
	register_template(l_shape)

	var corridor_fight: RoomTemplate = RoomTemplate.new(
		"combat_corridor", Config.RoomType.COMBAT,
		[
			"##############",
			"#.E........E.#",
			"#.##########.#",
			"#.....I......#",
			"#.##########.#",
			"#.E........E.#",
			"##############"
		],
		Vector2i(14, 7), Vector2i(14, 9)
	)
	corridor_fight.weight = 0.46
	corridor_fight.allow_rotation = true
	register_template(corridor_fight)

	var octagon: RoomTemplate = RoomTemplate.new(
		"combat_octagon", Config.RoomType.COMBAT,
		[
			"  #####  ",
			" #.....# ",
			"#...E...#",
			"#...I...#",
			"#.E...E.#",
			"#...I...#",
			"#...E...#",
			" #.....# ",
			"  #####  "
		],
		Vector2i(9, 9), Vector2i(12, 12)
	)
	octagon.weight = 0.54
	register_template(octagon)

	# Arena grande — para salas 15x13+
	var grand_arena: RoomTemplate = RoomTemplate.new(
		"combat_grand_arena", Config.RoomType.COMBAT,
		[
			"################",
			"#..............#",
			"#.E..........E.#",
			"#..............#",
			"#....######....#",
			"#....#....#....#",
			"#..E.#.I..#.E..#",
			"#....#....#....#",
			"#....######....#",
			"#..............#",
			"#.E..........E.#",
			"#..............#",
			"################"
		],
		Vector2i(16, 13), Vector2i(20, 16)
	)
	grand_arena.extra_enemy_density = 0.02
	grand_arena.weight = 1.12
	grand_arena.allow_rotation = true
	register_template(grand_arena)

	# Salão pilares duplo — para salas alongadas grandes
	var great_hall: RoomTemplate = RoomTemplate.new(
		"combat_great_hall", Config.RoomType.COMBAT,
		[
			"##################",
			"#.E....I.....I.E.#",
			"#................#",
			"#..##..####..##..#",
			"#..##..####..##..#",
			"#................#",
			"#..E..........E..#",
			"#................#",
			"#..##..####..##..#",
			"#..##..####..##..#",
			"#................#",
			"#.E....I.....I.E.#",
			"##################"
		],
		Vector2i(18, 13), Vector2i(20, 15)
	)
	great_hall.extra_enemy_density = 0.02
	great_hall.weight = 0.84
	register_template(great_hall)

	# === 10 NOVAS VARIANTES DE COMBATE ===

	# Sala duplo-pátio: dois grupos com obstáculo central
	var dual_yard: RoomTemplate = RoomTemplate.new(
		"combat_dual_yard", Config.RoomType.COMBAT,
		[
			"############",
			"#.E......E.#",
			"#..........#",
			"#...####...#",
			"#...#..#...#",
			"#.I.#..#.I.#",
			"#...#..#...#",
			"#...####...#",
			"#..........#",
			"#.E......E.#",
			"############"
		],
		Vector2i(12, 11), Vector2i(14, 13)
	)
	dual_yard.weight = 1.12
	dual_yard.allow_rotation = true
	register_template(dual_yard)

	# Túnel de combate: corredor longo com nichos laterais
	var combat_tunnel: RoomTemplate = RoomTemplate.new(
		"combat_tunnel", Config.RoomType.COMBAT,
		[
			"##############",
			"#.E.E.E.E.E..#",
			"#............#",
			"#............#",
			"#..I......I..#",
			"##############"
		],
		Vector2i(14, 6), Vector2i(18, 7)
	)
	combat_tunnel.weight = 0.57
	combat_tunnel.extra_enemy_density = 0.02
	combat_tunnel.allow_rotation = true
	register_template(combat_tunnel)

	# Diamante: formato losango com inimigos nas pontas
	var diamond: RoomTemplate = RoomTemplate.new(
		"combat_diamond", Config.RoomType.COMBAT,
		[
			"   ####   ",
			"  #....#  ",
			" #..E...# ",
			"#...I....#",
			"#.E....E.#",
			"#....I...#",
			" #...E..# ",
			"  #....#  ",
			"   ####   "
		],
		Vector2i(10, 9), Vector2i(12, 11)
	)
	diamond.weight = 0.87
	register_template(diamond)

	# Sala em T: dois braços com inimigos
	var t_shape: RoomTemplate = RoomTemplate.new(
		"combat_t_shape", Config.RoomType.COMBAT,
		[
			"##############",
			"#.E.E....E.E.#",
			"#.....I......#",
			"###...E....###",
			"  #........#  ",
			"  #..E.E...#  ",
			"  ##########  "
		],
		Vector2i(14, 7), Vector2i(16, 9)
	)
	t_shape.weight = 0.64
	t_shape.allow_rotation = true
	register_template(t_shape)

	# Sala com fosso: parede interna criando 2 áreas
	var pit: RoomTemplate = RoomTemplate.new(
		"combat_pit", Config.RoomType.COMBAT,
		[
			"############",
			"#.E......E.#",
			"#..........#",
			"#..######..#",
			"#..#....#..#",
			"#.I#.E..#I.#",
			"#..#....#..#",
			"#..######..#",
			"#..........#",
			"#.E......E.#",
			"############"
		],
		Vector2i(12, 11), Vector2i(14, 13)
	)
	pit.weight = 0.87
	register_template(pit)

	# Compacta 7×7 com inimigos em cruz
	var cross_combat: RoomTemplate = RoomTemplate.new(
		"combat_cross", Config.RoomType.COMBAT,
		[
			"#######",
			"#..E..#",
			"#.....#",
			"#E.I.E#",
			"#.....#",
			"#..E..#",
			"#######"
		],
		Vector2i(7, 7), Vector2i(9, 9)
	)
	cross_combat.weight = 0.91
	register_template(cross_combat)

	# Galpão alongado com pilares duplos
	var warehouse: RoomTemplate = RoomTemplate.new(
		"combat_warehouse", Config.RoomType.COMBAT,
		[
			"################",
			"#.E....E....E..#",
			"#..............#",
			"#.##..##..##..##",
			"#.##..##..##..##",
			"#..............#",
			"#.E.I......I.E.#",
			"#..............#",
			"#.##..##..##..##",
			"#.##..##..##..##",
			"#..............#",
			"#.E....E....E..#",
			"################"
		],
		Vector2i(16, 13), Vector2i(20, 15)
	)
	warehouse.weight = 0.7
	warehouse.allow_rotation = true
	register_template(warehouse)

	# Praça quadrada média 9x9
	var plaza: RoomTemplate = RoomTemplate.new(
		"combat_plaza", Config.RoomType.COMBAT,
		[
			"#########",
			"#.E...E.#",
			"#.......#",
			"#..###..#",
			"#..#I#..#",
			"#..###..#",
			"#.......#",
			"#.E...E.#",
			"#########"
		],
		Vector2i(9, 9), Vector2i(11, 11)
	)
	plaza.weight = 0.98
	register_template(plaza)

	# Antecâmara fina e alta com fileiras de inimigos
	var antechamber: RoomTemplate = RoomTemplate.new(
		"combat_antechamber", Config.RoomType.COMBAT,
		[
			"########",
			"#.E..E.#",
			"#......#",
			"#..II..#",
			"#......#",
			"#.E..E.#",
			"#......#",
			"#..II..#",
			"#......#",
			"#.E..E.#",
			"########"
		],
		Vector2i(8, 11), Vector2i(10, 14)
	)
	antechamber.weight = 0.6
	antechamber.allow_rotation = true
	register_template(antechamber)

	# Coliseu pequeno: arredondado nas bordas
	var mini_colosseum: RoomTemplate = RoomTemplate.new(
		"combat_mini_colosseum", Config.RoomType.COMBAT,
		[
			"  ########  ",
			" #........# ",
			"#..E....E..#",
			"#..........#",
			"#....II....#",
			"#..E....E..#",
			"#..........#",
			"#..E....E..#",
			" #........# ",
			"  ########  "
		],
		Vector2i(12, 10), Vector2i(14, 12)
	)
	mini_colosseum.weight = 0.82
	mini_colosseum.extra_enemy_density = 0.02
	register_template(mini_colosseum)

# ==========================================================================
# TESOURO — tesouros + armadilhas (sem inimigos)
# ==========================================================================

func _load_treasure_templates() -> void:
	# Compacto 6x6 garantido
	var small: RoomTemplate = RoomTemplate.new(
		"treasure_small", Config.RoomType.TREASURE,
		[
			"######",
			"#....#",
			"#.T..#",
			"#....#",
			"#..X.#",
			"######"
		],
		Vector2i(6, 6), Vector2i(8, 8)
	)
	small.weight = 1.23
	small.allow_rotation = true
	register_template(small)

	var vault: RoomTemplate = RoomTemplate.new(
		"treasure_vault", Config.RoomType.TREASURE,
		[
			"#######",
			"#..X..#",
			"#.###.#",
			"#.#T#.#",
			"#.#.#.#",
			"#..X..#",
			"#######"
		],
		Vector2i(7, 7), Vector2i(9, 9)
	)
	vault.weight = 0.91
	register_template(vault)

	var gallery: RoomTemplate = RoomTemplate.new(
		"treasure_gallery", Config.RoomType.TREASURE,
		[
			"#############",
			"#T.#.....#.T#",
			"#..#..X..#..#",
			"##.#.....#.##",
			"#.....T.....#",
			"##.#.....#.##",
			"#..#..X..#..#",
			"#T.#.....#.T#",
			"#############"
		],
		Vector2i(13, 9), Vector2i(14, 11)
	)
	gallery.weight = 0.65
	register_template(gallery)

	var chamber: RoomTemplate = RoomTemplate.new(
		"treasure_chamber", Config.RoomType.TREASURE,
		[
			"########",
			"#......#",
			"#..T...#",
			"#......#",
			"#..X...#",
			"########"
		],
		Vector2i(8, 6), Vector2i(10, 8)
	)
	chamber.weight = 0.98
	chamber.allow_rotation = true
	register_template(chamber)

	var crypt: RoomTemplate = RoomTemplate.new(
		"treasure_crypt", Config.RoomType.TREASURE,
		[
			"###########",
			"#.........#",
			"#.T.....T.#",
			"#....X....#",
			"#....T....#",
			"#....X....#",
			"#.T.....T.#",
			"#.........#",
			"###########"
		],
		Vector2i(11, 9), Vector2i(13, 11)
	)
	crypt.weight = 0.54
	crypt.trap_density = 0.02
	register_template(crypt)

	# Salão do tesouro grande — câmara cerimonial com múltiplos tesouros
	var grand_hoard: RoomTemplate = RoomTemplate.new(
		"treasure_grand_hoard", Config.RoomType.TREASURE,
		[
			"################",
			"#T.X........X.T#",
			"#..............#",
			"#..T........T..#",
			"#..............#",
			"#......TT......#",
			"#......TT......#",
			"#..............#",
			"#..T........T..#",
			"#..............#",
			"#T.X........X.T#",
			"################"
		],
		Vector2i(16, 12), Vector2i(18, 14)
	)
	grand_hoard.weight = 0.66
	register_template(grand_hoard)

	# === 10 NOVAS VARIANTES DE TESOURO ===

	# Cofre central com 4 armadilhas guardando
	var inner_vault: RoomTemplate = RoomTemplate.new(
		"treasure_inner_vault", Config.RoomType.TREASURE,
		[
			"#########",
			"#.......#",
			"#.X...X.#",
			"#...T...#",
			"#...T...#",
			"#.X...X.#",
			"#.......#",
			"#########"
		],
		Vector2i(9, 8), Vector2i(11, 10)
	)
	inner_vault.weight = 1.0
	register_template(inner_vault)

	# Galeria longa: corredor com tesouros nas paredes laterais
	var long_gallery: RoomTemplate = RoomTemplate.new(
		"treasure_long_gallery", Config.RoomType.TREASURE,
		[
			"##############",
			"#T..T..T..T.T#",
			"#............#",
			"#X..X..X..X.X#",
			"##############"
		],
		Vector2i(14, 5), Vector2i(18, 6)
	)
	long_gallery.weight = 0.5
	long_gallery.allow_rotation = true
	register_template(long_gallery)

	# Cripta com armadilhas em cruz
	var cross_crypt: RoomTemplate = RoomTemplate.new(
		"treasure_cross_crypt", Config.RoomType.TREASURE,
		[
			"#########",
			"#...X...#",
			"#.T...T.#",
			"#X..T..X#",
			"#.T...T.#",
			"#...X...#",
			"#########"
		],
		Vector2i(9, 7), Vector2i(11, 9)
	)
	cross_crypt.weight = 0.73
	cross_crypt.trap_density = 0.02
	register_template(cross_crypt)

	# Mini cofre 6×6 garantido
	var tiny_vault: RoomTemplate = RoomTemplate.new(
		"treasure_tiny_vault", Config.RoomType.TREASURE,
		[
			"######",
			"#X..X#",
			"#.TT.#",
			"#.TT.#",
			"#X..X#",
			"######"
		],
		Vector2i(6, 6), Vector2i(7, 7)
	)
	tiny_vault.weight = 0.98
	register_template(tiny_vault)

	# Tesouro em pilares: tesouros entre colunas
	var pillared: RoomTemplate = RoomTemplate.new(
		"treasure_pillared", Config.RoomType.TREASURE,
		[
			"############",
			"#T........T#",
			"#..#....#..#",
			"#..#.T..#..#",
			"#..#....#..#",
			"#..#.T..#..#",
			"#..#....#..#",
			"#T........T#",
			"############"
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	pillared.weight = 0.76
	register_template(pillared)

	# Câmara em octógono pequena
	var small_octagon: RoomTemplate = RoomTemplate.new(
		"treasure_small_octagon", Config.RoomType.TREASURE,
		[
			" ##### ",
			"#.....#",
			"#.X.X.#",
			"#..T..#",
			"#.X.X.#",
			"#.....#",
			" ##### "
		],
		Vector2i(7, 7), Vector2i(9, 9)
	)
	small_octagon.weight = 0.91
	register_template(small_octagon)

	# Reserva com armadilhas alternadas
	var trap_reserve: RoomTemplate = RoomTemplate.new(
		"treasure_trap_reserve", Config.RoomType.TREASURE,
		[
			"##########",
			"#T.X.T.X.#",
			"#.X.T.X.T#",
			"#T.X.T.X.#",
			"#.X.T.X.T#",
			"##########"
		],
		Vector2i(10, 6), Vector2i(12, 7)
	)
	trap_reserve.weight = 0.41
	trap_reserve.trap_density = 0.04
	trap_reserve.allow_rotation = true
	register_template(trap_reserve)

	# Câmara dupla: dois compartimentos com tesouros
	var double_chamber: RoomTemplate = RoomTemplate.new(
		"treasure_double_chamber", Config.RoomType.TREASURE,
		[
			"##############",
			"#T..X##X..T..#",
			"#.....##.....#",
			"#..T..##..T..#",
			"#.....##.....#",
			"#T..X##X..T..#",
			"##############"
		],
		Vector2i(14, 7), Vector2i(16, 9)
	)
	double_chamber.weight = 0.55
	register_template(double_chamber)

	# Tesouro arena: grande sala aberta com tesouros nas quinas
	var treasure_arena: RoomTemplate = RoomTemplate.new(
		"treasure_arena", Config.RoomType.TREASURE,
		[
			"############",
			"#T........T#",
			"#..........#",
			"#...X..X...#",
			"#....TT....#",
			"#...X..X...#",
			"#..........#",
			"#T........T#",
			"############"
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	treasure_arena.weight = 0.87
	register_template(treasure_arena)

	# Sala em L com tesouros
	var l_treasure: RoomTemplate = RoomTemplate.new(
		"treasure_l_shape", Config.RoomType.TREASURE,
		[
			"############",
			"#T........T#",
			"#.X......X.#",
			"#..........#",
			"######....##",
			"     #....#",
			"     #.T..#",
			"     #....#",
			"     ######"
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	l_treasure.weight = 0.65
	l_treasure.allow_rotation = true
	register_template(l_treasure)

# ==========================================================================
# PUZZLE — tesouro central + itens (recompensa) + armadilhas
# ==========================================================================

func _load_puzzle_templates() -> void:
	# Compacto 6x6 garantido
	var small_6: RoomTemplate = RoomTemplate.new(
		"puzzle_small", Config.RoomType.PUZZLE,
		[
			"######",
			"#.#..#",
			"#..T.#",
			"#.#..#",
			"#..X.#",
			"######"
		],
		Vector2i(6, 6), Vector2i(8, 8)
	)
	small_6.weight = 1.06
	small_6.allow_rotation = true
	register_template(small_6)

	var medium: RoomTemplate = RoomTemplate.new(
		"puzzle_medium", Config.RoomType.PUZZLE,
		[
			"#######",
			"#..X..#",
			"#.#.#.#",
			"#.ITI.#",
			"#.#.#.#",
			"#..X..#",
			"#######"
		],
		Vector2i(7, 7), Vector2i(9, 9)
	)
	medium.weight = 1.09
	medium.allow_rotation = true
	register_template(medium)

	var maze: RoomTemplate = RoomTemplate.new(
		"puzzle_maze", Config.RoomType.PUZZLE,
		[
			"##########",
			"#........#",
			"#.#.##.#.#",
			"#.#.X..#.#",
			"#....T...#",
			"#.#..X.#.#",
			"#.#.##.#.#",
			"#...I....#",
			"##########"
		],
		Vector2i(10, 9), Vector2i(12, 11)
	)
	maze.weight = 0.98
	maze.allow_rotation = true
	register_template(maze)

	var checker: RoomTemplate = RoomTemplate.new(
		"puzzle_checker", Config.RoomType.PUZZLE,
		[
			"###########",
			"#.X.....X.#",
			"#.#.#.#.#.#",
			"#.........#",
			"#.#.#T#.#.#",
			"#....I....#",
			"#.#.#.#.#.#",
			"#.X.....X.#",
			"###########"
		],
		Vector2i(11, 9), Vector2i(13, 11)
	)
	checker.weight = 0.76
	register_template(checker)

	var cross: RoomTemplate = RoomTemplate.new(
		"puzzle_cross", Config.RoomType.PUZZLE,
		[
			"   #####   ",
			"   #...#   ",
			"####.X.####",
			"#....I....#",
			"#....T....#",
			"#....I....#",
			"####.X.####",
			"   #...#   ",
			"   #####   "
		],
		Vector2i(11, 9), Vector2i(13, 11)
	)
	cross.weight = 0.87
	register_template(cross)

	# Grande labirinto — puzzle complexo para salas grandes
	var grand_labyrinth: RoomTemplate = RoomTemplate.new(
		"puzzle_grand_labyrinth", Config.RoomType.PUZZLE,
		[
			"################",
			"#..X.........X.#",
			"#.####.####.##.#",
			"#.#..I....#....#",
			"#.#.##.##.#.##.#",
			"#...#.....#..#.#",
			"#.#.#..T..#.##.#",
			"#.#.#.....#..#.#",
			"#.#.##.##.#.##.#",
			"#.#....I..#....#",
			"#.####.####.##.#",
			"#..X.........X.#",
			"################"
		],
		Vector2i(16, 13), Vector2i(18, 15)
	)
	grand_labyrinth.weight = 0.84
	grand_labyrinth.allow_rotation = true
	register_template(grand_labyrinth)

	# === 10 NOVAS VARIANTES DE PUZZLE ===

	# Quartos pequenos conectados por gargalos
	var rooms_chain: RoomTemplate = RoomTemplate.new(
		"puzzle_rooms_chain", Config.RoomType.PUZZLE,
		[
			"##############",
			"#X..#....#..X#",
			"#.I.#.T..#.I.#",
			"#...#....#...#",
			"##.######.####",
			"#X..#.X..#..X#",
			"#.I.#....#.I.#",
			"#...#....#...#",
			"##############"
		],
		Vector2i(14, 9), Vector2i(16, 11)
	)
	rooms_chain.weight = 0.54
	register_template(rooms_chain)

	# Espiral compacta
	var spiral: RoomTemplate = RoomTemplate.new(
		"puzzle_spiral", Config.RoomType.PUZZLE,
		[
			"##########",
			"#........#",
			"#.######.#",
			"#.#....#.#",
			"#.#.##.#.#",
			"#.#.#T.#I#",
			"#.#.####.#",
			"#.#......#",
			"#.########",
			"#........#",
			"##########"
		],
		Vector2i(10, 11), Vector2i(12, 13)
	)
	spiral.weight = 0.7
	spiral.allow_rotation = true
	register_template(spiral)

	# Hub central com 4 pequenas câmaras
	var hub: RoomTemplate = RoomTemplate.new(
		"puzzle_hub", Config.RoomType.PUZZLE,
		[
			"##############",
			"#.I.######.I.#",
			"#...#....#...#",
			"#####.X..#####",
			"#.....T......#",
			"#####.X..#####",
			"#...#....#...#",
			"#.I.######.I.#",
			"##############"
		],
		Vector2i(14, 9), Vector2i(16, 11)
	)
	hub.weight = 0.65
	register_template(hub)

	# Câmara segmentada por paredes parciais
	var segments: RoomTemplate = RoomTemplate.new(
		"puzzle_segments", Config.RoomType.PUZZLE,
		[
			"############",
			"#I..X.....I#",
			"#####...####",
			"#....X.....#",
			"####...#####",
			"#.....X....#",
			"#####...####",
			"#I.....X..I#",
			"#......T...#",
			"############"
		],
		Vector2i(12, 10), Vector2i(14, 12)
	)
	segments.weight = 0.7
	segments.allow_rotation = true
	register_template(segments)

	# Pequena 6×7 garantida
	var puzzle_tiny: RoomTemplate = RoomTemplate.new(
		"puzzle_tiny", Config.RoomType.PUZZLE,
		[
			"######",
			"#I..X#",
			"#.T..#",
			"#.##.#",
			"#X..I#",
			"######"
		],
		Vector2i(6, 6), Vector2i(7, 7)
	)
	puzzle_tiny.weight = 0.9
	register_template(puzzle_tiny)

	# Anel: parede interna formando dois corredores concêntricos
	var ring: RoomTemplate = RoomTemplate.new(
		"puzzle_ring", Config.RoomType.PUZZLE,
		[
			"############",
			"#X........X#",
			"#.########.#",
			"#.#......#.#",
			"#.#.X..T.#.#",
			"#.#......#.#",
			"#.########.#",
			"#X........X#",
			"############"
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	ring.weight = 0.65
	register_template(ring)

	# Sala-tabuleiro: padrão alternado
	var board: RoomTemplate = RoomTemplate.new(
		"puzzle_board", Config.RoomType.PUZZLE,
		[
			"#########",
			"#.X.I.X.#",
			"#X.X.X.X#",
			"#.X.T.X.#",
			"#X.X.X.X#",
			"#.X.I.X.#",
			"#########"
		],
		Vector2i(9, 7), Vector2i(11, 9)
	)
	board.weight = 0.46
	register_template(board)

	# Diagonal: corredor diagonal através da sala
	var diagonal: RoomTemplate = RoomTemplate.new(
		"puzzle_diagonal", Config.RoomType.PUZZLE,
		[
			"############",
			"#I.........#",
			"#.##.......#",
			"#..##......#",
			"#...##.T...#",
			"#....##....#",
			"#.....##...#",
			"#......##..#",
			"#.......##.#",
			"#........I#",
			"############"
		],
		Vector2i(12, 11), Vector2i(13, 12)
	)
	diagonal.weight = 0.5
	diagonal.allow_rotation = true
	register_template(diagonal)

	# Câmara de 4 quadrantes com tesouro central
	var quadrants: RoomTemplate = RoomTemplate.new(
		"puzzle_quadrants", Config.RoomType.PUZZLE,
		[
			"##########",
			"#I..#..I.#",
			"#...#....#",
			"##.######",
			"#....T...#",
			"##.######",
			"#...#....#",
			"#I..#..I.#",
			"##########"
		],
		Vector2i(10, 9), Vector2i(12, 10)
	)
	quadrants.weight = 0.65
	register_template(quadrants)

	# Mini-labirinto 8×8
	var mini_labyrinth: RoomTemplate = RoomTemplate.new(
		"puzzle_mini_labyrinth", Config.RoomType.PUZZLE,
		[
			"########",
			"#I.....#",
			"#.####.#",
			"#.#..#.#",
			"#.#.T#.#",
			"#.#..##.",
			"#......#",
			"########"
		],
		Vector2i(8, 8), Vector2i(10, 10)
	)
	mini_labyrinth.weight = 0.7
	mini_labyrinth.allow_rotation = true
	register_template(mini_labyrinth)

# ==========================================================================
# REPOUSO — suprimentos (itens), sem elementos hostis
# ==========================================================================

func _load_rest_templates() -> void:
	# Compacto 6x6 garantido
	var small: RoomTemplate = RoomTemplate.new(
		"rest_small", Config.RoomType.REST,
		[
			"######",
			"#....#",
			"#.I..#",
			"#.@..#",
			"#..I.#",
			"######"
		],
		Vector2i(6, 6), Vector2i(8, 8)
	)
	small.weight = 1.47
	small.allow_rotation = true
	register_template(small)

	var simple: RoomTemplate = RoomTemplate.new(
		"rest_simple", Config.RoomType.REST, [],
		Vector2i(7, 7), Vector2i(10, 10)
	)
	simple.item_density = 0.04
	simple.weight = 1.09
	register_template(simple)

	var shrine: RoomTemplate = RoomTemplate.new(
		"rest_shrine", Config.RoomType.REST,
		[
			"#########",
			"#.I...I.#",
			"#..###..#",
			"#..#@#..#",
			"#..###..#",
			"#.I...I.#",
			"#########"
		],
		Vector2i(9, 7), Vector2i(11, 9)
	)
	shrine.weight = 0.82
	register_template(shrine)

	var camp: RoomTemplate = RoomTemplate.new(
		"rest_camp", Config.RoomType.REST,
		[
			" #######  ",
			"##..I..#  ",
			"#...@..###",
			"#........#",
			"#...I....#",
			"##......##",
			" ########"
		],
		Vector2i(10, 7), Vector2i(12, 9)
	)
	camp.weight = 0.55
	camp.allow_rotation = true
	register_template(camp)

	# Santuário grande — abadia com âncora central e suprimentos abundantes
	var sanctuary: RoomTemplate = RoomTemplate.new(
		"rest_sanctuary", Config.RoomType.REST,
		[
			"###############",
			"#.I.........I.#",
			"#.............#",
			"#...########..#",
			"#...#......#..#",
			"#...#..I...#..#",
			"#...#..@...#..#",
			"#...#..I...#..#",
			"#...#......#..#",
			"#...########..#",
			"#.............#",
			"#.I.........I.#",
			"###############"
		],
		Vector2i(15, 13), Vector2i(17, 15)
	)
	sanctuary.item_density = 0.02
	sanctuary.weight = 0.7
	register_template(sanctuary)

	# === 10 NOVAS VARIANTES DE REPOUSO ===

	# Pousada: cama central com itens ao redor
	var inn: RoomTemplate = RoomTemplate.new(
		"rest_inn", Config.RoomType.REST,
		[
			"#########",
			"#I.....I#",
			"#.......#",
			"#..@@@..#",
			"#..@@@..#",
			"#.......#",
			"#I.....I#",
			"#########"
		],
		Vector2i(9, 8), Vector2i(11, 10)
	)
	inn.weight = 1.0
	register_template(inn)

	# Acampamento simples 6×6
	var bedroll: RoomTemplate = RoomTemplate.new(
		"rest_bedroll", Config.RoomType.REST,
		[
			"######",
			"#I..I#",
			"#.@@.#",
			"#.@@.#",
			"#I..I#",
			"######"
		],
		Vector2i(6, 6), Vector2i(7, 7)
	)
	bedroll.weight = 0.98
	register_template(bedroll)

	# Capela com altar central
	var chapel: RoomTemplate = RoomTemplate.new(
		"rest_chapel", Config.RoomType.REST,
		[
			"  #####  ",
			" #.....# ",
			"#...I...#",
			"#.......#",
			"#...@...#",
			"#.......#",
			"#...I...#",
			" #.....# ",
			"  #####  "
		],
		Vector2i(9, 9), Vector2i(11, 11)
	)
	chapel.weight = 0.76
	register_template(chapel)

	# Sala alongada com fogueiras alinhadas
	var hall_of_rest: RoomTemplate = RoomTemplate.new(
		"rest_hall", Config.RoomType.REST,
		[
			"##############",
			"#I.I.I.I.I.I.#",
			"#............#",
			"#............#",
			"#I.I.I.I.I.I.#",
			"##############"
		],
		Vector2i(14, 6), Vector2i(16, 7)
	)
	hall_of_rest.weight = 0.49
	hall_of_rest.allow_rotation = true
	register_template(hall_of_rest)

	# Refúgio em L
	var refuge: RoomTemplate = RoomTemplate.new(
		"rest_refuge", Config.RoomType.REST,
		[
			"############",
			"#I........I#",
			"#..........#",
			"#...@@.....#",
			"#..........#",
			"#####......#",
			"    #.....I#",
			"    #......#",
			"    ########"
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	refuge.weight = 0.54
	refuge.allow_rotation = true
	register_template(refuge)

	# Salão circular pequeno
	var rotunda: RoomTemplate = RoomTemplate.new(
		"rest_rotunda", Config.RoomType.REST,
		[
			" ##### ",
			"#.....#",
			"#.I.I.#",
			"#..@..#",
			"#.I.I.#",
			"#.....#",
			" ##### "
		],
		Vector2i(7, 7), Vector2i(9, 9)
	)
	rotunda.weight = 0.91
	register_template(rotunda)

	# Despensa: muitos itens em prateleiras
	var storage: RoomTemplate = RoomTemplate.new(
		"rest_storage", Config.RoomType.REST,
		[
			"##########",
			"#IIIIIIII#",
			"#........#",
			"#.######.#",
			"#.#....#.#",
			"#.#.@..#.#",
			"#.#....#.#",
			"#.######.#",
			"#........#",
			"#IIIIIIII#",
			"##########"
		],
		Vector2i(10, 11), Vector2i(12, 13)
	)
	storage.item_density = 0.03
	storage.weight = 0.58
	register_template(storage)

	# Acampamento médio com tendas
	var camp_med: RoomTemplate = RoomTemplate.new(
		"rest_camp_medium", Config.RoomType.REST,
		[
			"############",
			"#I........I#",
			"#..##..##..#",
			"#..##.@##..#",
			"#..##..##..#",
			"#..........#",
			"#I........I#",
			"############"
		],
		Vector2i(12, 8), Vector2i(14, 10)
	)
	camp_med.weight = 0.7
	register_template(camp_med)

	# Mini santuário 7×7
	var mini_shrine: RoomTemplate = RoomTemplate.new(
		"rest_mini_shrine", Config.RoomType.REST,
		[
			"#######",
			"#.....#",
			"#.I.I.#",
			"#..@..#",
			"#.I.I.#",
			"#.....#",
			"#######"
		],
		Vector2i(7, 7), Vector2i(8, 8)
	)
	mini_shrine.weight = 0.91
	register_template(mini_shrine)

	# Vila de descanso: dois quartos separados
	var lodge: RoomTemplate = RoomTemplate.new(
		"rest_lodge", Config.RoomType.REST,
		[
			"#############",
			"#I...#......#",
			"#.@..#..@..I#",
			"#....#......#",
			"#....#......#",
			"#I.@.#..I...#",
			"#####....####",
			"    #....#",
			"    ######"
		],
		Vector2i(13, 9), Vector2i(15, 10)
	)
	lodge.weight = 0.43
	register_template(lodge)

# ==========================================================================
# ENTRADA — sem elementos
# ==========================================================================

func _load_entrance_templates() -> void:
	# Compacto 6x6 garantido
	var small: RoomTemplate = RoomTemplate.new(
		"entrance_small", Config.RoomType.ENTRANCE,
		[
			"######",
			"#....#",
			"#....#",
			"#.@..#",
			"#....#",
			"######"
		],
		Vector2i(6, 6), Vector2i(8, 8)
	)
	small.weight = 1.23
	small.allow_rotation = true
	register_template(small)

	var hall: RoomTemplate = RoomTemplate.new(
		"entrance_hall", Config.RoomType.ENTRANCE, [],
		Vector2i(7, 7), Vector2i(10, 10)
	)
	hall.weight = 1.09
	register_template(hall)

	var vestibule: RoomTemplate = RoomTemplate.new(
		"entrance_vestibule", Config.RoomType.ENTRANCE,
		[
			"##########",
			"#........#",
			"#........#",
			"#...@....#",
			"#........#",
			"#........#",
			"##########"
		],
		Vector2i(10, 7), Vector2i(12, 9)
	)
	vestibule.weight = 1.0
	register_template(vestibule)

	var courtyard: RoomTemplate = RoomTemplate.new(
		"entrance_courtyard", Config.RoomType.ENTRANCE,
		[
			"##########",
			"#.#....#.#",
			"#........#",
			"#...@....#",
			"#........#",
			"#.#....#.#",
			"##########"
		],
		Vector2i(10, 7), Vector2i(13, 10)
	)
	courtyard.weight = 0.73
	register_template(courtyard)

	# Átrio grandioso — entrada imponente para dungeons grandes
	var atrium: RoomTemplate = RoomTemplate.new(
		"entrance_atrium", Config.RoomType.ENTRANCE,
		[
			"##############",
			"#............#",
			"#..#......#..#",
			"#............#",
			"#......@.....#",
			"#............#",
			"#..#......#..#",
			"#............#",
			"##############"
		],
		Vector2i(14, 9), Vector2i(17, 12)
	)
	atrium.weight = 0.65
	register_template(atrium)

	# === 10 NOVAS VARIANTES DE ENTRADA ===

	# Entrada arqueada
	var arch: RoomTemplate = RoomTemplate.new(
		"entrance_arch", Config.RoomType.ENTRANCE,
		[
			"#######",
			"#.....#",
			"#..@..#",
			"#.....#",
			"##...##",
			"##...##"
		],
		Vector2i(7, 6), Vector2i(9, 7)
	)
	arch.weight = 0.82
	arch.allow_rotation = true
	register_template(arch)

	# Pórtico com colunas duplas
	var portico: RoomTemplate = RoomTemplate.new(
		"entrance_portico", Config.RoomType.ENTRANCE,
		[
			"############",
			"#..........#",
			"#.##....##.#",
			"#.##.@..##.#",
			"#.##....##.#",
			"#..........#",
			"############"
		],
		Vector2i(12, 7), Vector2i(14, 9)
	)
	portico.weight = 0.64
	register_template(portico)

	# Galeria de entrada
	var gallery_entrance: RoomTemplate = RoomTemplate.new(
		"entrance_gallery", Config.RoomType.ENTRANCE,
		[
			"###############",
			"#.............#",
			"#..@..........#",
			"#.............#",
			"###############"
		],
		Vector2i(15, 5), Vector2i(18, 6)
	)
	gallery_entrance.weight = 0.5
	gallery_entrance.allow_rotation = true
	register_template(gallery_entrance)

	# Mini-vestíbulo 6×6
	var foyer: RoomTemplate = RoomTemplate.new(
		"entrance_foyer", Config.RoomType.ENTRANCE,
		[
			"######",
			"#....#",
			"#.@..#",
			"#....#",
			"#....#",
			"######"
		],
		Vector2i(6, 6), Vector2i(7, 7)
	)
	foyer.weight = 0.98
	register_template(foyer)

	# Salão de boas-vindas
	var welcome_hall: RoomTemplate = RoomTemplate.new(
		"entrance_welcome_hall", Config.RoomType.ENTRANCE,
		[
			"#############",
			"#...........#",
			"#...........#",
			"#.....@.....#",
			"#...........#",
			"#...........#",
			"#############"
		],
		Vector2i(13, 7), Vector2i(15, 9)
	)
	welcome_hall.weight = 0.82
	register_template(welcome_hall)

	# Praça circular com fonte central
	var fountain_plaza: RoomTemplate = RoomTemplate.new(
		"entrance_fountain", Config.RoomType.ENTRANCE,
		[
			" ######## ",
			"#........#",
			"#........#",
			"#...##...#",
			"#..#@@#..#",
			"#...##...#",
			"#........#",
			"#........#",
			" ######## "
		],
		Vector2i(10, 9), Vector2i(12, 11)
	)
	fountain_plaza.weight = 0.76
	register_template(fountain_plaza)

	# Câmara em T (entrada com dois corredores laterais)
	var t_entrance: RoomTemplate = RoomTemplate.new(
		"entrance_t_shape", Config.RoomType.ENTRANCE,
		[
			"############",
			"#..........#",
			"#....@.....#",
			"###....#####",
			"  #....#   ",
			"  #....#   ",
			"  ######   "
		],
		Vector2i(12, 7), Vector2i(14, 9)
	)
	t_entrance.weight = 0.46
	t_entrance.allow_rotation = true
	register_template(t_entrance)

	# Entrada irregular: dois nichos
	var niches: RoomTemplate = RoomTemplate.new(
		"entrance_niches", Config.RoomType.ENTRANCE,
		[
			"############",
			"#..........#",
			"##........##",
			"##...@....##",
			"##........##",
			"#..........#",
			"############"
		],
		Vector2i(12, 7), Vector2i(14, 8)
	)
	niches.weight = 0.64
	register_template(niches)

	# Pequena com colunas
	var pillar_entry: RoomTemplate = RoomTemplate.new(
		"entrance_pillars", Config.RoomType.ENTRANCE,
		[
			"########",
			"#......#",
			"#.#..#.#",
			"#..@...#",
			"#.#..#.#",
			"#......#",
			"########"
		],
		Vector2i(8, 7), Vector2i(10, 9)
	)
	pillar_entry.weight = 0.82
	register_template(pillar_entry)

	# Entrada cerimonial: dois andares de degraus
	var ceremonial: RoomTemplate = RoomTemplate.new(
		"entrance_ceremonial", Config.RoomType.ENTRANCE,
		[
			"##############",
			"#............#",
			"#............#",
			"###........###",
			"  #........#  ",
			"  #...@....#  ",
			"  #........#  ",
			"  ##########  "
		],
		Vector2i(14, 8), Vector2i(16, 10)
	)
	ceremonial.weight = 0.5
	ceremonial.allow_rotation = true
	register_template(ceremonial)

# ==========================================================================
# BOSS — inimigos + tesouro
# ==========================================================================

func _load_boss_templates() -> void:
	# Compacto (mínimo 7x7 porque boss precisa ter espaço de luta)
	var small: RoomTemplate = RoomTemplate.new(
		"boss_small", Config.RoomType.BOSS,
		[
			"########",
			"#......#",
			"#.E..E.#",
			"#......#",
			"#..EE..#",
			"#......#",
			"#..T...#",
			"########"
		],
		Vector2i(8, 8), Vector2i(10, 10)
	)
	small.extra_enemy_density = 0.05
	small.weight = 1.3
	small.allow_rotation = true
	register_template(small)

	# Variante para 6x6 e 7x7 — boss pequeno (ainda assim intimidante)
	var tiny: RoomTemplate = RoomTemplate.new(
		"boss_tiny", Config.RoomType.BOSS,
		[
			"#######",
			"#E...E#",
			"#.....#",
			"#..E..#",
			"#.....#",
			"#..T..#",
			"#######"
		],
		Vector2i(7, 7), Vector2i(8, 8)
	)
	tiny.extra_enemy_density = 0.04
	tiny.weight = 0.91
	tiny.allow_rotation = true
	register_template(tiny)

	# Boss 6x6 — extremamente apertado mas garantido
	var micro: RoomTemplate = RoomTemplate.new(
		"boss_micro", Config.RoomType.BOSS,
		[
			"######",
			"#E..E#",
			"#....#",
			"#..E.#",
			"#.T..#",
			"######"
		],
		Vector2i(6, 6), Vector2i(6, 6)
	)
	micro.weight = 0.65
	register_template(micro)

	var arena: RoomTemplate = RoomTemplate.new(
		"boss_arena", Config.RoomType.BOSS,
		[
			"##############",
			"#............#",
			"#............#",
			"#....E.E.....#",
			"#............#",
			"#.....EE.....#",
			"#............#",
			"#....E.E.....#",
			"#............#",
			"#.....T......#",
			"#............#",
			"##############"
		],
		Vector2i(12, 10), Vector2i(16, 14)
	)
	arena.extra_enemy_density = 0.04
	arena.weight = 1.05
	register_template(arena)

	var throne: RoomTemplate = RoomTemplate.new(
		"boss_throne", Config.RoomType.BOSS,
		[
			"#################",
			"#.#...........#.#",
			"#.#....E.E....#.#",
			"#...............#",
			"#......EEE......#",
			"#...............#",
			"#.#....E.E....#.#",
			"#.#....T.....#.#",
			"#.#...........#.#",
			"#################"
		],
		Vector2i(13, 10), Vector2i(17, 12)
	)
	throne.extra_enemy_density = 0.03
	throne.weight = 0.7
	register_template(throne)

	var octagon: RoomTemplate = RoomTemplate.new(
		"boss_octagon", Config.RoomType.BOSS,
		[
			"   ########   ",
			"  #........#  ",
			" #...E..E...# ",
			"#............#",
			"#....EEEE....#",
			"#.....T......#",
			"#....EEEE....#",
			"#............#",
			" #...E..E...# ",
			"  #........#  ",
			"   ########   "
		],
		Vector2i(12, 11), Vector2i(14, 13)
	)
	octagon.extra_enemy_density = 0.02
	octagon.weight = 0.62
	register_template(octagon)

	# Coliseu — câmara do chefe final em escala grandiosa
	var colosseum: RoomTemplate = RoomTemplate.new(
		"boss_colosseum", Config.RoomType.BOSS,
		[
			"   ##############   ",
			"  #..............#  ",
			" #................# ",
			"#..E..........E..#",
			"#....E.E..E.E....#",
			"#..................#",
			"#........EE........#",
			"#.......EEEE.......#",
			"#........EE........#",
			"#..................#",
			"#....E.E..E.E....#",
			"#..E.....T.....E..#",
			" #................# ",
			"  #..............#  ",
			"   ##############   "
		],
		Vector2i(18, 15), Vector2i(20, 17)
	)
	colosseum.extra_enemy_density = 0.02
	colosseum.weight = 0.62
	register_template(colosseum)

	# === 10 NOVAS VARIANTES DE BOSS ===

	# Sala do trono em T
	var throne_t: RoomTemplate = RoomTemplate.new(
		"boss_throne_t", Config.RoomType.BOSS,
		[
			"#############",
			"#...........#",
			"#...E...E...#",
			"#...........#",
			"###.......###",
			"  #.E.T.E.#  ",
			"  #.......#  ",
			"  ###...###  ",
			"    #...#    ",
			"    #####    "
		],
		Vector2i(13, 10), Vector2i(15, 12)
	)
	throne_t.weight = 0.58
	throne_t.allow_rotation = true
	register_template(throne_t)

	# Câmara compacta 7×7
	var compact_boss: RoomTemplate = RoomTemplate.new(
		"boss_compact", Config.RoomType.BOSS,
		[
			"#######",
			"#E...E#",
			"#.....#",
			"#..T..#",
			"#.....#",
			"#E...E#",
			"#######"
		],
		Vector2i(7, 7), Vector2i(9, 9)
	)
	compact_boss.weight = 1.0
	register_template(compact_boss)

	# Cathedral: nave longa com colunas
	var cathedral: RoomTemplate = RoomTemplate.new(
		"boss_cathedral", Config.RoomType.BOSS,
		[
			"################",
			"#.E............#",
			"#..............#",
			"#.##..##..##..##",
			"#.##.E##E.##..##",
			"#..............#",
			"#......T.......#",
			"#..............#",
			"#.##.E##E.##..##",
			"#.##..##..##..##",
			"#..............#",
			"#.E............#",
			"################"
		],
		Vector2i(16, 13), Vector2i(20, 15)
	)
	cathedral.weight = 0.56
	cathedral.extra_enemy_density = 0.02
	register_template(cathedral)

	# Coliseu pequeno com tribunas
	var arena_round: RoomTemplate = RoomTemplate.new(
		"boss_arena_round", Config.RoomType.BOSS,
		[
			"  ########  ",
			" #........# ",
			"#..E....E..#",
			"#..........#",
			"#....TT....#",
			"#..E....E..#",
			"#..........#",
			" #........# ",
			"  ########  "
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	arena_round.weight = 0.65
	register_template(arena_round)

	# Sala dual: dois espaços conectados
	var dual_chamber: RoomTemplate = RoomTemplate.new(
		"boss_dual_chamber", Config.RoomType.BOSS,
		[
			"###############",
			"#.E.E.....E.E.#",
			"#.............#",
			"#.....TT......#",
			"#.............#",
			"#.E.E.....E.E.#",
			"###############"
		],
		Vector2i(15, 7), Vector2i(17, 9)
	)
	dual_chamber.weight = 0.46
	register_template(dual_chamber)

	# Câmara em diamante
	var boss_diamond: RoomTemplate = RoomTemplate.new(
		"boss_diamond", Config.RoomType.BOSS,
		[
			"   ####   ",
			"  #....#  ",
			" #..E...# ",
			"#...T....#",
			"#.E.T..E.#",
			"#...T....#",
			" #..E...# ",
			"  #....#  ",
			"   ####   "
		],
		Vector2i(10, 9), Vector2i(12, 11)
	)
	boss_diamond.weight = 0.54
	register_template(boss_diamond)

	# Sala enorme com 4 grupos de inimigos
	var quad_groups: RoomTemplate = RoomTemplate.new(
		"boss_quad_groups", Config.RoomType.BOSS,
		[
			"################",
			"#.E.E.....E.E..#",
			"#.E.E.....E.E..#",
			"#..............#",
			"#..............#",
			"#......TT......#",
			"#......TT......#",
			"#..............#",
			"#..............#",
			"#.E.E.....E.E..#",
			"#.E.E.....E.E..#",
			"################"
		],
		Vector2i(16, 12), Vector2i(20, 15)
	)
	quad_groups.weight = 0.53
	register_template(quad_groups)

	# Mini-trono 8×8
	var mini_throne: RoomTemplate = RoomTemplate.new(
		"boss_mini_throne", Config.RoomType.BOSS,
		[
			"########",
			"#E....E#",
			"#......#",
			"#..TT..#",
			"#..TT..#",
			"#......#",
			"#E....E#",
			"########"
		],
		Vector2i(8, 8), Vector2i(10, 10)
	)
	mini_throne.weight = 0.9
	register_template(mini_throne)

	# Sala em cruz: braços longos
	var cross_boss: RoomTemplate = RoomTemplate.new(
		"boss_cross", Config.RoomType.BOSS,
		[
			"   ####   ",
			"   #..#   ",
			"   #E.#   ",
			"####..####",
			"#.E....E.#",
			"#...TT...#",
			"#.E....E.#",
			"####..####",
			"   #E.#   ",
			"   #..#   ",
			"   ####   "
		],
		Vector2i(10, 11), Vector2i(12, 13)
	)
	cross_boss.weight = 0.58
	register_template(cross_boss)

	# Câmara final: hexágono alongado
	var hex_chamber: RoomTemplate = RoomTemplate.new(
		"boss_hex_chamber", Config.RoomType.BOSS,
		[
			"  ########  ",
			" #........# ",
			"#..E....E..#",
			"#..........#",
			"#.E..TT..E.#",
			"#..........#",
			"#..E....E..#",
			" #........# ",
			"  ########  "
		],
		Vector2i(12, 9), Vector2i(14, 11)
	)
	hex_chamber.weight = 0.54
	register_template(hex_chamber)

# ==========================================================================
# INFRAESTRUTURA
# ==========================================================================

func register_template(template: RoomTemplate) -> void:
	all_templates.append(template)
	if not templates_by_type.has(template.room_type):
		templates_by_type[template.room_type] = []
	templates_by_type[template.room_type].append(template)

## Seleciona template do tipo. Com max_size agora sendo só uma dica (não
## restrição dura), todo template de min_size compatível é candidato, mas
## templates "superdimensionados" para a sala têm peso reduzido.
func get_template_for(
	room_type: int,
	width: int,
	height: int,
	rng: RandomNumberGenerator
) -> RoomTemplate:
	var candidates: Array[RoomTemplate] = []

	if templates_by_type.has(room_type):
		for t in templates_by_type[room_type]:
			if t.fits(width, height):
				candidates.append(t)

	if not candidates.is_empty():
		return _weighted_choice(candidates, width, height, rng)

	return _build_fallback_template(room_type)

func _build_fallback_template(room_type: int) -> RoomTemplate:
	var type_name: String = Config.RoomType.keys()[room_type].to_lower() \
		if room_type < Config.RoomType.size() else "unknown"
	var fallback: RoomTemplate = RoomTemplate.new(
		type_name + "_auto", room_type, [],
		Vector2i(1, 1), Vector2i(999, 999)
	)

	match room_type:
		Config.RoomType.COMBAT:
			fallback.extra_enemy_density = 0.08
			fallback.item_density = 0.03
		Config.RoomType.TREASURE:
			fallback.has_treasure = true
			fallback.trap_density = 0.02
		Config.RoomType.PUZZLE:
			fallback.has_treasure = true
			fallback.trap_density = 0.03
			fallback.item_density = 0.03
		Config.RoomType.REST:
			fallback.item_density = 0.05
		Config.RoomType.ENTRANCE:
			pass
		Config.RoomType.BOSS:
			fallback.has_treasure = true
			fallback.extra_enemy_density = 0.12

	return fallback

func _weighted_choice(candidates: Array[RoomTemplate], width: int, height: int, rng: RandomNumberGenerator) -> RoomTemplate:
	var total_weight: float = 0.0
	for t in candidates:
		total_weight += t.effective_weight(width, height)
	var r: float = rng.randf() * total_weight
	var acc: float = 0.0
	for t in candidates:
		acc += t.effective_weight(width, height)
		if r <= acc:
			return t
	return candidates[0]

func count() -> int:
	return all_templates.size()

func count_by_type(room_type: int) -> int:
	if not templates_by_type.has(room_type):
		return 0
	return templates_by_type[room_type].size()
