extends Node2D
## VIEWER — carrega e renderiza dungeons exportadas em JSON.
##
## Esta cena é INDEPENDENTE do pipeline de geração. Ela demonstra que
## o formato de exportação é auto-suficiente: qualquer projeto que
## implemente um parser do JSON pode consumir as dungeons geradas.
##
## A única classe compartilhada com o gerador é DungeonRenderer — e mesmo
## essa poderia ser substituída por qualquer outro renderizador que saiba
## ler um Array[Array[int]]. A separação é intencional: este é o "cliente"
## do exportador, e vive num fluxo próprio.

@onready var world_root: Node2D = $WorldRoot
@onready var renderer: Node2D = $WorldRoot/Renderer
@onready var status_label: Label = $UI/StatusLabel
@onready var info_panel: RichTextLabel = $UI/InfoPanel/VBox/InfoText
@onready var open_btn: Button = $UI/ControlPanel/VBox/OpenButton
@onready var build_scene_btn: Button = $UI/ControlPanel/VBox/BuildSceneButton
@onready var test_map_btn: Button = $UI/ControlPanel/VBox/TestMapButton
@onready var back_btn: Button = $UI/ControlPanel/VBox/BackButton
@onready var recenter_btn: Button = $UI/ControlPanel/VBox/RecenterButton
@onready var graph_toggle: CheckBox = $UI/ControlPanel/VBox/GraphToggle
@onready var template_label_toggle: CheckBox = $UI/ControlPanel/VBox/TemplateLabelToggle
@onready var open_dialog: FileDialog = $UI/OpenDialog
@onready var save_scene_dialog: FileDialog = $UI/SaveSceneDialog

# Estado
var current_data: Dictionary = {}
var current_grid: Array = []
var current_graph: DungeonGraph = null  # reconstruído a partir do JSON

# Caminho da última cena .tscn de teste gerada nesta sessão.
# Quando preenchido, o botão "Testar mapa" é habilitado.
# Cenas geradas em modo teste vão para user:// (path estável e gravável)
# para que possam ser carregadas em runtime pelo TestPlay.
const TEST_SCENE_PATH: String = "user://_dungeon_test_scene.tscn"
var test_scene_ready: bool = false

# Pan & zoom (espelha a lógica do Main.gd)
const MIN_SCALE: float = 0.25
const MAX_SCALE: float = 6.0
const LEFT_PANEL_WIDTH: float = 260.0
const RIGHT_PANEL_WIDTH: float = 310.0
const TOP_MARGIN: float = 54.0
const BOTTOM_MARGIN: float = 50.0

var is_panning: bool = false
var pan_start_mouse: Vector2
var pan_start_pos: Vector2

func _ready() -> void:
	renderer.tile_size = Config.TILE_SIZE
	_connect_ui()
	test_map_btn.disabled = true  # só fica disponível após gerar uma cena de teste
	status_label.text = "Clique em 'Abrir arquivo…' para carregar uma dungeon exportada."
	_fit_world_to_available_area()

func _connect_ui() -> void:
	open_btn.pressed.connect(_on_open_pressed)
	build_scene_btn.pressed.connect(_on_build_scene_pressed)
	test_map_btn.pressed.connect(_on_test_map_pressed)
	back_btn.pressed.connect(_on_back_pressed)
	recenter_btn.pressed.connect(_on_recenter_pressed)
	graph_toggle.toggled.connect(_on_graph_toggled)
	template_label_toggle.toggled.connect(_on_template_labels_toggled)
	open_dialog.file_selected.connect(_on_file_selected)
	save_scene_dialog.file_selected.connect(_on_save_scene_selected)
	get_viewport().size_changed.connect(_on_viewport_resized)

# ==========================================================================
# IMPORTAÇÃO
# ==========================================================================

func _on_open_pressed() -> void:
	open_dialog.popup_centered()

func _on_file_selected(path: String) -> void:
	var ext: String = path.get_extension().to_lower()
	var data: Dictionary
	if ext == "tres":
		data = _load_from_resource(path)
	else:
		data = _load_from_json(path)

	if data.is_empty():
		status_label.text = "Erro: arquivo inválido ou corrompido."
		return

	_display_dungeon(data)

## Lê e parseia um arquivo JSON. Retorna dicionário vazio em caso de erro.
func _load_from_json(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Não foi possível abrir %s" % path)
		return {}
	var text: String = file.get_as_text()
	file.close()

	var parsed = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("JSON inválido em %s" % path)
		return {}
	return parsed

## Lê um arquivo .tres (Godot Resource) — os dados ficam em set_meta.
func _load_from_resource(path: String) -> Dictionary:
	var res: Resource = load(path)
	if res == null:
		push_error("Não foi possível carregar %s" % path)
		return {}
	var data = res.get_meta("dungeon_data", null)
	if data == null or not (data is Dictionary):
		push_error("Resource não contém dungeon_data válido")
		return {}
	return data

# ==========================================================================
# RECONSTRUÇÃO
# ==========================================================================

## Interpreta o Dictionary parseado do JSON e o converte nas estruturas
## internas que o DungeonRenderer espera. Isto é a "prova de conceito":
## mostra que o formato JSON contém todos os dados necessários para
## reconstruir um mapa jogável/renderizável sem nenhuma dependência
## do gerador original.
func _display_dungeon(data: Dictionary) -> void:
	current_data = data

	# Valida versão do formato
	var ver: String = data.get("format_version", "unknown")
	if not ver.begins_with("1."):
		push_warning("Formato %s pode não ser compatível (esperado 1.x)" % ver)

	# Reconstrói o grid como Array[Array[int]]
	current_grid = []
	var raw_grid = data.get("grid", [])
	for row in raw_grid:
		var line: Array = []
		for v in row:
			line.append(int(v))
		current_grid.append(line)

	# Reconstrói o graph (Room + edges) a partir do JSON
	current_graph = _rebuild_graph(data)

	# Alimenta o renderer
	renderer.set_dungeon_data(current_grid, current_graph, null)
	renderer.show_graph_overlay = graph_toggle.button_pressed
	renderer.show_bsp_partitions = false  # não temos essa info no JSON
	renderer.show_template_labels = template_label_toggle.button_pressed
	renderer.queue_redraw()

	_fit_world_to_available_area()
	_display_info(data)

	var seed_val = data.get("metadata", {}).get("seed", "?")
	status_label.text = "Dungeon carregada (seed %s) — %d salas, %d corredores" % [
		str(seed_val),
		data.get("statistics", {}).get("room_count", 0),
		data.get("statistics", {}).get("edge_count", 0)
	]

	# Dungeon carregada: libera o botão de gerar cena .tscn
	build_scene_btn.disabled = false

## Reconstrói DungeonGraph + Rooms a partir do JSON.
## Mapeamento: cada entrada de "rooms" vira um Room; "edges" vira arestas.
## Note que o JSON usa strings para room_type (ex "combat"), e precisamos
## mapear de volta ao enum.
func _rebuild_graph(data: Dictionary) -> DungeonGraph:
	var g: DungeonGraph = DungeonGraph.new()
	var rooms_data: Array = data.get("rooms", [])

	for rd in rooms_data:
		var room_id: int = int(rd.get("id", 0))
		var rect_data: Dictionary = rd.get("rect", {})
		var room_rect: Rect2i = Rect2i(
			int(rect_data.get("x", 0)),
			int(rect_data.get("y", 0)),
			int(rect_data.get("width", 1)),
			int(rect_data.get("height", 1))
		)
		var room_type_int: int = _string_to_room_type(String(rd.get("type", "combat")))

		var room: Room = Room.new(room_id, room_rect, room_type_int)
		room.template_id = String(rd.get("template_id", ""))
		room.depth = int(rd.get("depth_from_entrance", 0))

		# Reconstrói listas de conexões (array de ids)
		var conns_raw = rd.get("connections", [])
		for c in conns_raw:
			room.connections.append(int(c))

		# Reconstrói posições de povoamento (pode ficar vazio, não é essencial
		# para renderização já que as posições também estão no grid)
		var contents: Dictionary = rd.get("contents", {})
		room.enemy_positions = _dicts_to_vec_array(contents.get("enemies", []))
		room.treasure_positions = _dicts_to_vec_array(contents.get("treasures", []))
		room.trap_positions = _dicts_to_vec_array(contents.get("traps", []))
		room.item_positions = _dicts_to_vec_array(contents.get("items", []))

		g.add_room(room)

	# Reconstrói edges
	var edges_data: Array = data.get("edges", [])
	for ed in edges_data:
		var a: int = int(ed.get("from_room", 0))
		var b: int = int(ed.get("to_room", 0))
		# Não chamamos g.add_edge() (que valida e atualiza connections),
		# pois connections já foram populadas acima. Só adicionamos a aresta.
		g.edges.append([a, b])

	return g

func _string_to_room_type(s: String) -> int:
	match s.to_lower():
		"combat": return Config.RoomType.COMBAT
		"treasure": return Config.RoomType.TREASURE
		"puzzle": return Config.RoomType.PUZZLE
		"rest": return Config.RoomType.REST
		"entrance": return Config.RoomType.ENTRANCE
		"boss": return Config.RoomType.BOSS
		_: return Config.RoomType.CORRIDOR

func _dicts_to_vec_array(arr: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in arr:
		if d is Dictionary:
			out.append(Vector2i(int(d.get("x", 0)), int(d.get("y", 0))))
	return out

# ==========================================================================
# EXIBIÇÃO DE INFORMAÇÕES
# ==========================================================================

func _display_info(data: Dictionary) -> void:
	var md: Dictionary = data.get("metadata", {})
	var st: Dictionary = data.get("statistics", {})
	var lines: Array[String] = []

	lines.append("[b]=== ARQUIVO IMPORTADO ===[/b]")
	lines.append("")
	lines.append("[b]Formato:[/b] %s" % String(data.get("format_version", "?")))
	lines.append("[b]Gerado em:[/b] %s" % String(md.get("generated_at", "?")))
	lines.append("")
	lines.append("[b]Seed:[/b] [color=yellow]%s[/color]" % str(md.get("seed", "?")))
	lines.append("[b]Dimensões:[/b] %dx%d" % [
		int(md.get("map_width", 0)), int(md.get("map_height", 0))
	])
	lines.append("[b]Tempo original:[/b] %d ms" % int(md.get("generation_time_ms", 0)))
	lines.append("")
	lines.append("[b]=== ESTRUTURA ===[/b]")
	lines.append("Salas: %d" % int(st.get("room_count", 0)))
	lines.append("Corredores: %d" % int(st.get("edge_count", 0)))
	lines.append("Loops adicionais: %d" % int(st.get("loops_added", 0)))
	lines.append("Conectividade total: %s" % ("SIM" if st.get("is_fully_connected", false) else "NÃO"))
	lines.append("")
	lines.append("[b]=== TOPOLOGIA ===[/b]")
	lines.append("Profundidade máx: %d" % int(st.get("max_depth", 0)))
	lines.append("Profundidade média: %.2f" % float(st.get("average_depth", 0.0)))
	lines.append("")
	lines.append("[b]=== POVOAMENTO ===[/b]")
	lines.append("Inimigos: [color=#f04040]%d[/color]" % int(st.get("total_enemies", 0)))
	lines.append("Tesouros: [color=#ffd833]%d[/color]" % int(st.get("total_treasures", 0)))
	lines.append("Itens: [color=#4de0b8]%d[/color]" % int(st.get("total_items", 0)))
	lines.append("Armadilhas: [color=#c040cc]%d[/color]" % int(st.get("total_traps", 0)))
	lines.append("Portas: %d" % int(st.get("door_count", 0)))
	lines.append("")
	lines.append("[b]=== DISTRIBUIÇÃO ===[/b]")
	var dist: Dictionary = st.get("room_type_distribution", {})
	for key in dist:
		lines.append("  %s: %d" % [String(key), int(dist[key])])
	lines.append("Entropia: %.2f bits" % float(st.get("room_type_entropy_bits", 0.0)))

	info_panel.text = "\n".join(lines)

# ==========================================================================
# CONTROLES
# ==========================================================================

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _on_recenter_pressed() -> void:
	_fit_world_to_available_area()

func _on_graph_toggled(enabled: bool) -> void:
	renderer.show_graph_overlay = enabled
	renderer.queue_redraw()

func _on_template_labels_toggled(enabled: bool) -> void:
	renderer.show_template_labels = enabled
	renderer.queue_redraw()

func _on_viewport_resized() -> void:
	_fit_world_to_available_area()

## Abre o dialog para escolher onde salvar a cena .tscn.
## Sugere nome baseado na seed da dungeon carregada.
func _on_build_scene_pressed() -> void:
	if current_data.is_empty():
		status_label.text = "Carregue uma dungeon antes de gerar a cena."
		return
	var seed_val = current_data.get("metadata", {}).get("seed", 0)
	save_scene_dialog.current_file = "dungeon_scene_%s.tscn" % str(seed_val)
	save_scene_dialog.popup_centered()

## Callback do SaveSceneDialog: constrói e salva a cena via SceneBuilder.
##
## Salva DUAS cenas:
##  1. A cena escolhida pelo usuário (sem player) — neutra, portável,
##     adequada para uso em jogos derivados.
##  2. Uma cópia em user://_dungeon_test_scene.tscn (com player) que
##     fica disponível para o botão "Testar mapa" desta sessão.
##
## A duplicação é intencional: preserva a portabilidade da cena salva
## pelo usuário sem obrigá-lo a reabrir o gerador para testar.
func _on_save_scene_selected(path: String) -> void:
	if current_data.is_empty():
		return

	# 1. Cena neutra para o usuário
	var err: int = SceneBuilder.build_and_save_scene(current_data, path, false)
	if err != OK:
		status_label.text = "Erro ao gerar cena: código %d" % err
		push_error("SceneBuilder.build_and_save_scene retornou %d" % err)
		return

	# 2. Cena com player para o modo teste
	var test_err: int = SceneBuilder.build_and_save_scene(
		current_data, TEST_SCENE_PATH, true
	)
	if test_err == OK:
		test_scene_ready = true
		test_map_btn.disabled = false
		status_label.text = "Cena salva em %s — clique 'Testar mapa' para jogar." % path.get_file()
	else:
		# A cena principal foi salva; só o teste falhou. Comunica mas não
		# trata como erro fatal.
		test_scene_ready = false
		test_map_btn.disabled = true
		status_label.text = "Cena salva em %s (modo teste indisponível)." % path.get_file()
		push_warning("Falha ao gerar cena de teste: %d" % test_err)

## Callback do botão "Testar mapa".
##
## Comporta-se de duas formas:
##  - Se já há uma cena de teste pronta (gerada nesta sessão), entra
##    diretamente no modo teste.
##  - Caso contrário (cenário improvável dado que o botão fica desabilitado),
##    apresenta mensagem orientativa.
##
## A passagem do caminho da cena para a cena TestPlay é feita via o
## autoload TestPlayContext, conforme documentado nesse script.
func _on_test_map_pressed() -> void:
	if not test_scene_ready or not FileAccess.file_exists(TEST_SCENE_PATH):
		status_label.text = "Gere uma cena .tscn primeiro (clique 'Gerar cena Godot')."
		return

	TestPlayContext.scene_path = TEST_SCENE_PATH
	get_tree().change_scene_to_file("res://scenes/TestPlay.tscn")

# ==========================================================================
# PAN & ZOOM (espelham Main.gd)
# ==========================================================================

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion and is_panning:
		var mm: InputEventMouseMotion = event
		world_root.position = pan_start_pos + (mm.position - pan_start_mouse)

func _handle_mouse_button(event: InputEventMouseButton) -> void:
	var mb: InputEventMouseButton = event
	if not mb.pressed and is_panning:
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			is_panning = false
			return

	if not _is_over_map_area(mb.position):
		return

	if mb.pressed:
		match mb.button_index:
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				is_panning = true
				pan_start_mouse = mb.position
				pan_start_pos = world_root.position
			MOUSE_BUTTON_WHEEL_UP:
				_zoom_at(mb.position, 1.15)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_at(mb.position, 1.0 / 1.15)

func _is_over_map_area(pos: Vector2) -> bool:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if pos.x < LEFT_PANEL_WIDTH: return false
	if pos.x > vp.x - RIGHT_PANEL_WIDTH: return false
	if pos.y < TOP_MARGIN: return false
	if pos.y > vp.y - BOTTOM_MARGIN: return false
	return true

func _zoom_at(mouse_pos: Vector2, factor: float) -> void:
	var new_scale: float = clamp(world_root.scale.x * factor, MIN_SCALE, MAX_SCALE)
	var effective: float = new_scale / world_root.scale.x
	var local_point: Vector2 = (mouse_pos - world_root.position) / world_root.scale.x
	world_root.scale = Vector2(new_scale, new_scale)
	world_root.position = mouse_pos - local_point * new_scale

func _fit_world_to_available_area() -> void:
	if current_grid.is_empty():
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var avail_w: float = max(100.0, vp.x - LEFT_PANEL_WIDTH - RIGHT_PANEL_WIDTH - 40.0)
	var avail_h: float = max(100.0, vp.y - TOP_MARGIN - BOTTOM_MARGIN - 40.0)
	var map_w: float = current_grid[0].size() * Config.TILE_SIZE
	var map_h: float = current_grid.size() * Config.TILE_SIZE
	var f: float = min(avail_w / map_w, avail_h / map_h, 3.5)
	f = clamp(f, MIN_SCALE, MAX_SCALE)
	world_root.scale = Vector2(f, f)
	var center_x: float = LEFT_PANEL_WIDTH + avail_w * 0.5 + 20.0
	var center_y: float = TOP_MARGIN + avail_h * 0.5 + 20.0
	world_root.position = Vector2(
		center_x - map_w * f * 0.5,
		center_y - map_h * f * 0.5
	)
