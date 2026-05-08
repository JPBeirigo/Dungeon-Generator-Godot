extends Node2D
## Cena principal: gerencia UI, parâmetros, geração (rápida ou animada granular)
## e navegação (pan com botão direito/meio, zoom com roda).

@onready var world_root: Node2D = $WorldRoot
@onready var renderer: DungeonRenderer = $WorldRoot/Renderer
@onready var seed_input: LineEdit = $UI/ControlPanel/VBox/SeedRow/SeedInput
@onready var map_width_slider: HSlider = $UI/ControlPanel/VBox/MapWidthRow/MapWidthSlider
@onready var map_width_label: Label = $UI/ControlPanel/VBox/MapWidthRow/MapWidthValue
@onready var map_height_slider: HSlider = $UI/ControlPanel/VBox/MapHeightRow/MapHeightSlider
@onready var map_height_label: Label = $UI/ControlPanel/VBox/MapHeightRow/MapHeightValue
@onready var loop_prob_slider: HSlider = $UI/ControlPanel/VBox/LoopProbRow/LoopProbSlider
@onready var loop_prob_label: Label = $UI/ControlPanel/VBox/LoopProbRow/LoopProbValue
@onready var max_depth_slider: HSlider = $UI/ControlPanel/VBox/MaxDepthRow/MaxDepthSlider
@onready var max_depth_label: Label = $UI/ControlPanel/VBox/MaxDepthRow/MaxDepthValue
@onready var generate_btn: Button = $UI/ControlPanel/VBox/GenerateButton
@onready var metrics_label: RichTextLabel = $UI/MetricsPanel/VBox/Metrics
@onready var copy_seed_btn: Button = $UI/MetricsPanel/VBox/CopySeedButton
@onready var export_btn: Button = $UI/MetricsPanel/VBox/ExportButton
@onready var open_viewer_btn: Button = $UI/MetricsPanel/VBox/OpenViewerButton
@onready var batch_export_btn: Button = $UI/MetricsPanel/VBox/BatchExportButton
@onready var batch_progress: ProgressBar = $UI/MetricsPanel/VBox/BatchProgressBar
@onready var export_dialog: FileDialog = $UI/ExportDialog
@onready var batch_dialog: FileDialog = $UI/BatchExportDialog
@onready var debug_toggle: CheckBox = $UI/ControlPanel/VBox/DebugToggle
@onready var bsp_toggle: CheckBox = $UI/ControlPanel/VBox/BSPToggle
@onready var template_label_toggle: CheckBox = $UI/ControlPanel/VBox/TemplateLabelToggle
@onready var animation_speed_slider: HSlider = $UI/ControlPanel/VBox/AnimSpeedRow/AnimSpeedSlider
@onready var animation_speed_label: Label = $UI/ControlPanel/VBox/AnimSpeedRow/AnimSpeedValue
@onready var recenter_btn: Button = $UI/ControlPanel/VBox/RecenterButton
@onready var status_label: Label = $UI/StatusLabel

# === Layout (áreas ocupadas pelos painéis) ===
const LEFT_PANEL_WIDTH: int = 270
const RIGHT_PANEL_WIDTH: int = 290
const TOP_MARGIN: int = 62
const BOTTOM_MARGIN: int = 20

# === Zoom ===
const MIN_ZOOM: float = 0.15
const MAX_ZOOM: float = 6.0
const ZOOM_STEP: float = 1.15

# === Estado ===
var generator: DungeonGenerator
var current_result: Dictionary = {}
var is_generating: bool = false
var animate_enabled: bool = true  # Alternável via F2 (não tem checkbox na UI)

# === Pan ===
var is_panning: bool = false
var pan_start_mouse: Vector2
var pan_start_pos: Vector2

func _ready() -> void:
	generator = DungeonGenerator.new()
	_connect_ui()
	_update_slider_labels()
	status_label.text = "Pronto. Clique em GERAR DUNGEON para começar, ou abra o visualizador para importar uma dungeon existente."
	copy_seed_btn.disabled = true
	export_btn.disabled = true

	get_viewport().size_changed.connect(_on_viewport_resized)

func _connect_ui() -> void:
	generate_btn.pressed.connect(_on_generate_pressed)
	recenter_btn.pressed.connect(_on_recenter_pressed)
	copy_seed_btn.pressed.connect(_on_copy_seed_pressed)
	export_btn.pressed.connect(_on_export_pressed)
	open_viewer_btn.pressed.connect(_on_open_viewer_pressed)
	batch_export_btn.pressed.connect(_on_batch_export_pressed)
	export_dialog.file_selected.connect(_on_export_file_selected)
	batch_dialog.dir_selected.connect(_on_batch_dir_selected)
	map_width_slider.value_changed.connect(func(_v): _update_slider_labels())
	map_height_slider.value_changed.connect(func(_v): _update_slider_labels())
	loop_prob_slider.value_changed.connect(func(_v): _update_slider_labels())
	max_depth_slider.value_changed.connect(func(_v): _update_slider_labels())
	animation_speed_slider.value_changed.connect(func(_v): _update_slider_labels())
	debug_toggle.toggled.connect(_on_debug_toggled)
	bsp_toggle.toggled.connect(_on_bsp_toggled)
	template_label_toggle.toggled.connect(_on_template_labels_toggled)

func _update_slider_labels() -> void:
	map_width_label.text = str(int(map_width_slider.value))
	map_height_label.text = str(int(map_height_slider.value))
	loop_prob_label.text = "%.2f" % loop_prob_slider.value
	max_depth_label.text = str(int(max_depth_slider.value))
	animation_speed_label.text = "%.2f s" % animation_speed_slider.value

# ==========================================================================
# INPUT HANDLING
# ==========================================================================

func _input(event: InputEvent) -> void:
	# Atalhos de teclado: só processa quando nenhum campo de texto está focado,
	# para não conflitar com digitação da seed.
	var focused: Control = get_viewport().gui_get_focus_owner()
	var is_typing: bool = focused is LineEdit or focused is TextEdit

	if not is_typing:
		if event.is_action_pressed("regenerate"):
			_on_generate_pressed()
			return
		if event.is_action_pressed("toggle_debug"):
			debug_toggle.button_pressed = not debug_toggle.button_pressed
			_on_debug_toggled(debug_toggle.button_pressed)
			return
		if event.is_action_pressed("toggle_animation"):
			animate_enabled = not animate_enabled
			var state_text: String = "ativada" if animate_enabled else "desativada"
			status_label.text = "Animação %s (F2)" % state_text
			return

	# Eventos de mouse
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion and is_panning:
		var mm: InputEventMouseMotion = event
		world_root.position = pan_start_pos + (mm.position - pan_start_mouse)

func _handle_mouse_button(mb: InputEventMouseButton) -> void:
	# Release de botão de pan deve sempre ser processado (para parar o pan),
	# mesmo que o mouse esteja sobre a UI no momento do release.
	if not mb.pressed and is_panning:
		match mb.button_index:
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				is_panning = false
				return

	# Pressionamentos só são processados se o mouse está sobre a área do mapa
	# (evita interferir com cliques em botões/sliders da UI).
	if mb.pressed and _is_over_map_area(mb.position):
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom_at(mb.position, ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_at(mb.position, 1.0 / ZOOM_STEP)
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				is_panning = true
				pan_start_mouse = mb.position
				pan_start_pos = world_root.position

## Testa se a posição (em pixels de viewport) está na área do mapa,
## ou seja, fora dos painéis laterais, barra de título e rodapé.
func _is_over_map_area(pos: Vector2) -> bool:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if pos.x < LEFT_PANEL_WIDTH:
		return false
	if pos.x > vp.x - RIGHT_PANEL_WIDTH:
		return false
	if pos.y < TOP_MARGIN:
		return false
	if pos.y > vp.y - BOTTOM_MARGIN:
		return false
	return true

## Zoom com o ponto sob o cursor fixo.
func _zoom_at(mouse_pos: Vector2, factor: float) -> void:
	var old_scale: float = world_root.scale.x
	var new_scale: float = clamp(old_scale * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(new_scale, old_scale):
		return
	var world_point_before: Vector2 = (mouse_pos - world_root.position) / old_scale
	world_root.scale = Vector2(new_scale, new_scale)
	world_root.position = mouse_pos - world_point_before * new_scale

# ==========================================================================
# CALLBACKS DA UI
# ==========================================================================

func _on_generate_pressed() -> void:
	if is_generating:
		return
	_generate_dungeon()

func _on_recenter_pressed() -> void:
	_fit_world_to_available_area()

func _on_debug_toggled(enabled: bool) -> void:
	renderer.show_graph_overlay = enabled
	renderer.show_room_labels = enabled
	renderer.queue_redraw()

func _on_bsp_toggled(enabled: bool) -> void:
	renderer.show_bsp_partitions = enabled
	renderer.queue_redraw()

func _on_template_labels_toggled(enabled: bool) -> void:
	renderer.show_template_labels = enabled
	renderer.queue_redraw()

func _on_viewport_resized() -> void:
	_fit_world_to_available_area()

func _on_copy_seed_pressed() -> void:
	if current_result.is_empty():
		return
	var seed_val: int = int(current_result.get("metrics", {}).get("seed", 0))
	DisplayServer.clipboard_set(str(seed_val))
	status_label.text = "Seed %d copiada para a área de transferência." % seed_val

## Abre o diálogo de arquivo para escolher onde salvar a dungeon.
## Sugere nome default baseado na seed atual.
func _on_export_pressed() -> void:
	if current_result.is_empty():
		status_label.text = "Nenhuma dungeon para exportar. Gere uma primeiro."
		return
	var seed_val: int = int(current_result.get("metrics", {}).get("seed", 0))
	export_dialog.current_file = "dungeon_%d.json" % seed_val
	export_dialog.popup_centered()

## Callback do FileDialog: salva no formato escolhido (JSON ou TRES
## baseado na extensão do arquivo selecionado).
func _on_export_file_selected(path: String) -> void:
	if current_result.is_empty():
		return
	var seed_val: int = int(current_result.get("metrics", {}).get("seed", 0))
	var size: Vector2i = Vector2i(
		int(map_width_slider.value),
		int(map_height_slider.value)
	)
	var err: int = OK
	var extension: String = path.get_extension().to_lower()
	if extension == "tres":
		err = DungeonExporter.save_resource_to_file(
			path,
			current_result["grid"],
			current_result["graph"],
			current_result["metrics"],
			seed_val,
			size
		)
	else:
		# Default: JSON (mesmo se o usuário digitou outra extensão)
		err = DungeonExporter.save_json_to_file(
			path,
			current_result["grid"],
			current_result["graph"],
			current_result["metrics"],
			seed_val,
			size
		)
	if err == OK:
		status_label.text = "Dungeon exportada para %s" % path.get_file()
	else:
		status_label.text = "Erro ao exportar: código %d" % err

## Abre a cena do Viewer, que permite importar um JSON/TRES externo e
## visualizá-lo. Demonstra que o formato exportado é auto-suficiente.
func _on_open_viewer_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/Viewer.tscn")

## Abre o diálogo para escolher pasta de destino do lote.
func _on_batch_export_pressed() -> void:
	if is_generating:
		return
	batch_dialog.popup_centered()

## Callback do BatchExportDialog: gera 200 dungeons e exporta para a pasta.
## Cada arquivo é nomeado dungeon_<seed>.json. Os parâmetros usados são
## os atualmente configurados na UI — assim o usuário pode comparar lotes
## com diferentes configurações.
func _on_batch_dir_selected(dir_path: String) -> void:
	await _run_batch_export(dir_path, 200)

func _run_batch_export(dir_path: String, count: int) -> void:
	is_generating = true
	generate_btn.disabled = true
	export_btn.disabled = true
	batch_export_btn.disabled = true
	copy_seed_btn.disabled = true
	open_viewer_btn.disabled = true

	batch_progress.visible = true
	batch_progress.max_value = count
	batch_progress.value = 0

	# Coleta parâmetros atuais da UI
	var map_size: Vector2i = Vector2i(
		int(map_width_slider.value),
		int(map_height_slider.value)
	)
	var max_depth: int = int(max_depth_slider.value)
	var loop_prob: float = loop_prob_slider.value

	# RNG dedicado para escolher seeds. Se o campo de seed na UI tiver
	# um valor numérico, ele é usado como SEED-MASTER, garantindo que
	# o mesmo conjunto de seeds seja gerado em execuções subsequentes.
	# Isso permite comparações experimentais controladas (mesmo conjunto
	# de seeds com diferentes configurações de pesos/parâmetros).
	# Se vazio, randomiza normalmente.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var master_seed_text: String = seed_input.text.strip_edges()
	if master_seed_text.is_valid_int():
		rng.seed = int(master_seed_text)
		print("[batch] Usando seed-master fixa: %d (lote reproduzível)" % rng.seed)
	else:
		rng.randomize()
		print("[batch] Usando seed-master aleatória: %d" % rng.seed)

	var success_count: int = 0
	var fail_count: int = 0
	var start_ms: int = Time.get_ticks_msec()

	for i in range(count):
		var seed_val: int = rng.randi()
		var gen: DungeonGenerator = DungeonGenerator.new()
		gen.seed_value = seed_val
		gen.map_size = map_size
		gen.min_room_size = Config.DEFAULT_MIN_ROOM_SIZE
		gen.max_room_size = Config.DEFAULT_MAX_ROOM_SIZE
		gen.min_partition_size = Config.DEFAULT_MIN_PARTITION_SIZE
		gen.loop_probability = loop_prob
		gen.max_bsp_depth = max_depth

		var result: Dictionary = gen.generate()
		if result.get("success", false):
			var path: String = "%s/dungeon_%d.json" % [dir_path, seed_val]
			var err: int = DungeonExporter.save_json_to_file(
				path,
				result["grid"], result["graph"], result["metrics"],
				seed_val, map_size
			)
			if err == OK:
				success_count += 1
			else:
				fail_count += 1
		else:
			fail_count += 1

		# Cede controle à UI a cada 5 gerações
		if (i + 1) % 5 == 0 or i == count - 1:
			batch_progress.value = i + 1
			status_label.text = "Exportando lote: %d/%d (%d ok, %d falhas)" % [
				i + 1, count, success_count, fail_count
			]
			await get_tree().process_frame

	var elapsed_s: float = float(Time.get_ticks_msec() - start_ms) / 1000.0
	status_label.text = "Lote exportado: %d arquivos em %.1f s — %s" % [
		success_count, elapsed_s, dir_path
	]

	batch_progress.visible = false
	is_generating = false
	generate_btn.disabled = false
	export_btn.disabled = (current_result.is_empty())
	batch_export_btn.disabled = false
	copy_seed_btn.disabled = (current_result.is_empty())
	open_viewer_btn.disabled = false

# ==========================================================================
# GERAÇÃO
# ==========================================================================

func _generate_dungeon() -> void:
	var seed_text: String = seed_input.text.strip_edges()
	var seed_value: int = 0
	if seed_text != "":
		if seed_text.is_valid_int():
			seed_value = int(seed_text)
		else:
			seed_value = seed_text.hash()

	generator.configure(
		seed_value,
		Vector2i(int(map_width_slider.value), int(map_height_slider.value)),
		Config.DEFAULT_MIN_ROOM_SIZE,
		Config.DEFAULT_MAX_ROOM_SIZE,
		Config.DEFAULT_MIN_PARTITION_SIZE,
		loop_prob_slider.value,
		int(max_depth_slider.value)
	)

	if animate_enabled:
		_generate_animated()
	else:
		_generate_instant()

## Geração instantânea (modo rápido).
func _generate_instant() -> void:
	current_result = generator.generate()
	renderer.set_dungeon_data(
		current_result["grid"],
		current_result["graph"],
		generator.bsp_root
	)
	_display_metrics(current_result["metrics"])
	_fit_world_to_available_area()
	status_label.text = ""
	copy_seed_btn.disabled = false
	export_btn.disabled = false

## Geração animada, com a nova ordem do pipeline:
## 1. Inicialização → 2. BSP → 3. Posicionamento de salas →
## 4. Grafo/corredores lógicos → 5. População semântica →
## 6. Atribuição de templates → 7. Escavação → 8. Marcação especial
func _generate_animated() -> void:
	is_generating = true
	generate_btn.disabled = true
	copy_seed_btn.disabled = true
	var delay: float = animation_speed_slider.value
	var per_step: float = max(0.04, delay * 0.15)

	# Habilita BSP durante a animação
	var original_bsp_toggle: bool = bsp_toggle.button_pressed
	bsp_toggle.set_pressed_no_signal(true)
	renderer.show_bsp_partitions = true

	# === FASE 1: Inicialização ===
	status_label.text = "[Fase 1/7] Inicializando grid vazio…"
	generator.phase_initialize()
	renderer.set_dungeon_data(generator.grid, null, null)
	_fit_world_to_available_area()
	await get_tree().create_timer(delay).timeout

	# === FASE 2: BSP — cada corte individualmente ===
	generator.phase_bsp()
	renderer.set_bsp_root(generator.bsp_root)
	var total_cuts: int = renderer.count_bsp_internal_nodes(generator.bsp_root)
	status_label.text = "[Fase 2/7] Particionando espaço: 0/%d cortes" % total_cuts
	renderer.set_bsp_cuts_limit(0)
	await get_tree().create_timer(per_step).timeout
	for i in range(total_cuts):
		renderer.set_bsp_cuts_limit(i + 1)
		status_label.text = "[Fase 2/7] Particionando espaço: %d/%d cortes" % [i + 1, total_cuts]
		await get_tree().create_timer(per_step).timeout
	await get_tree().create_timer(delay * 0.5).timeout

	# === FASE 3: Posicionamento lógico das salas (nós do grafo) ===
	generator.phase_instantiate_rooms()
	var total_rooms: int = generator.graph.room_count()

	if total_rooms == 0:
		status_label.text = "Nenhuma sala gerada. Ajuste os parâmetros."
		_restore_animation_state(original_bsp_toggle)
		return

	status_label.text = "[Fase 3/7] Posicionando salas: 0/%d" % total_rooms
	renderer.set_graph(generator.graph, 0, 0)
	await get_tree().create_timer(per_step).timeout
	for i in range(total_rooms):
		renderer.set_graph(generator.graph, 0, i + 1)
		status_label.text = "[Fase 3/7] Posicionando salas: %d/%d" % [i + 1, total_rooms]
		await get_tree().create_timer(per_step).timeout
	await get_tree().create_timer(delay * 0.5).timeout

	# === FASE 4: Conectividade lógica — arestas uma por vez ===
	generator.phase_build_graph_only()
	var total_edges: int = generator.graph.edge_count()
	status_label.text = "[Fase 4/7] Conectando grafo: 0/%d arestas" % total_edges
	renderer.set_graph(generator.graph, 0, -1)
	await get_tree().create_timer(per_step).timeout
	for i in range(total_edges):
		renderer.set_graph(generator.graph, i + 1, -1)
		status_label.text = "[Fase 4/7] Conectando grafo: %d/%d arestas" % [i + 1, total_edges]
		await get_tree().create_timer(per_step).timeout
	await get_tree().create_timer(delay * 0.5).timeout

	# === FASE 5: População semântica (tipos de sala) ===
	status_label.text = "[Fase 5/7] Atribuindo tipos semânticos…"
	generator.phase_populate_semantic()
	renderer.queue_redraw()
	await get_tree().create_timer(delay).timeout

	# === FASE 6: Escolha de templates por sala ===
	status_label.text = "[Fase 6/7] Selecionando templates…"
	generator.phase_assign_templates()
	renderer.queue_redraw()  # labels dos templates podem aparecer agora
	await get_tree().create_timer(delay).timeout

	# === FASE 7a: Escavação das salas (uma por vez) ===
	status_label.text = "[Fase 7/7] Escavando salas: 0/%d" % total_rooms
	for i in range(total_rooms):
		generator.carve_single_room(generator.graph.rooms[i])
		renderer.update_grid(generator.grid)
		status_label.text = "[Fase 7/7] Escavando salas: %d/%d" % [i + 1, total_rooms]
		await get_tree().create_timer(per_step).timeout
	await get_tree().create_timer(delay * 0.3).timeout

	# === FASE 7b: Escavação dos corredores, célula por célula ===
	# Primeiro calculamos TODAS as sequências de células, consumindo o RNG
	# na mesma ordem que o modo instantâneo, para preservar o determinismo.
	var corridor_sequences: Array = []
	var total_corridor_cells: int = 0
	for edge in generator.graph.edges:
		var cells: Array[Vector2i] = generator.corridor_cells_for_edge(edge)
		corridor_sequences.append(cells)
		total_corridor_cells += cells.size()

	# Delay por célula: usa uma fração menor do que por corredor, senão a
	# animação de corredores fica tão lenta quanto a das salas.
	var corridor_cell_delay: float = max(0.008, per_step * 0.2)

	status_label.text = "[Fase 7/7] Escavando corredores: 0/%d" % total_edges
	var cells_done: int = 0
	for i in range(total_edges):
		var seq: Array = corridor_sequences[i]
		for cell_pos in seq:
			generator.carve_corridor_cell(cell_pos)
			cells_done += 1
			# Atualiza UI em intervalos (não a cada célula, para não sobrecarregar)
			if cells_done % 2 == 0 or cells_done == total_corridor_cells:
				renderer.update_grid(generator.grid)
				await get_tree().create_timer(corridor_cell_delay).timeout

		status_label.text = "[Fase 7/7] Escavando corredores: %d/%d" % [i + 1, total_edges]

	# Garante que o último redesenho captura as últimas células
	renderer.update_grid(generator.grid)

	# Marcação das células especiais (entrada/saída)
	generator.phase_mark_special_cells()
	renderer.update_grid(generator.grid)
	await get_tree().create_timer(delay * 0.3).timeout

	# Conecta bolsões de chão isolados dentro das salas
	status_label.text = "Conectando áreas isoladas…"
	generator.phase_fix_isolated_pockets()
	renderer.update_grid(generator.grid)
	await get_tree().create_timer(delay * 0.5).timeout

	# Identifica portas legítimas entre corredores e salas
	status_label.text = "Identificando portas…"
	generator.phase_mark_doors()
	renderer.update_grid(generator.grid)
	await get_tree().create_timer(delay * 0.3).timeout

	# === Fase final: povoamento interno (inimigos, tesouros, armadilhas) ===
	status_label.text = "Povoando interior das salas…"
	generator.phase_populate_interior()
	renderer.update_grid(generator.grid)
	await get_tree().create_timer(delay).timeout

	# === Decoração cosmética ===
	status_label.text = "Adicionando detalhes decorativos…"
	generator.phase_decorate()
	renderer.update_grid(generator.grid)
	await get_tree().create_timer(delay * 0.5).timeout

	# === Finalização ===
	current_result = generator.phase_finalize()
	_display_metrics(current_result["metrics"])
	_restore_animation_state(original_bsp_toggle)
	status_label.text = "Geração concluída (seed %d)." % int(current_result["metrics"].get("seed", 0))
	copy_seed_btn.disabled = false
	export_btn.disabled = false

func _restore_animation_state(original_bsp_toggle: bool) -> void:
	bsp_toggle.set_pressed_no_signal(original_bsp_toggle)
	renderer.show_bsp_partitions = original_bsp_toggle
	renderer.queue_redraw()
	is_generating = false
	generate_btn.disabled = false

# ==========================================================================
# UTILITÁRIOS
# ==========================================================================

## Ajusta a posição e escala do WorldRoot para que o grid caiba na área
## central entre os painéis laterais.
func _fit_world_to_available_area() -> void:
	var render_size: Vector2 = renderer.get_render_size()
	if render_size.x <= 0 or render_size.y <= 0:
		return

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var available: Vector2 = Vector2(
		max(1.0, viewport_size.x - LEFT_PANEL_WIDTH - RIGHT_PANEL_WIDTH),
		max(1.0, viewport_size.y - TOP_MARGIN - BOTTOM_MARGIN)
	)

	var scale_factor: float = min(available.x / render_size.x, available.y / render_size.y)
	scale_factor = clamp(scale_factor, MIN_ZOOM, MAX_ZOOM)

	world_root.scale = Vector2(scale_factor, scale_factor)
	var available_center: Vector2 = Vector2(
		LEFT_PANEL_WIDTH + available.x * 0.5,
		TOP_MARGIN + available.y * 0.5
	)
	var scaled_map_size: Vector2 = render_size * scale_factor
	world_root.position = available_center - scaled_map_size * 0.5

func _display_metrics(m: Dictionary) -> void:
	var text: String = "[b][color=#88ccff]=== MÉTRICAS DA GERAÇÃO ===[/color][/b]\n\n"

	text += "[b]Identificação[/b]\n"
	text += "Seed: [color=#ffcc44]%d[/color]\n" % m.get("seed", 0)
	text += "Tempo: [color=#88ff88]%d ms[/color]\n" % m.get("generation_time_ms", 0)
	text += "Dimensões: %dx%d\n\n" % [m.get("map_width", 0), m.get("map_height", 0)]

	text += "[b]Estrutura do Grafo[/b]\n"
	text += "Salas (nós): %d\n" % m.get("room_count", 0)
	text += "Corredores (arestas): %d\n" % m.get("edge_count", 0)
	text += "Loops adicionais: %d\n" % m.get("loops_added", 0)
	text += "Grau médio: %.2f\n" % m.get("average_degree", 0.0)
	text += "Conectividade total: %s\n" % (
		"[color=#88ff88]SIM[/color]" if m.get("is_connected", false)
		else "[color=#ff6666]NÃO[/color]"
	)
	text += "Índice conectividade: %.3f\n\n" % m.get("connectivity_ratio", 0.0)

	text += "[b]Topologia[/b]\n"
	text += "Profundidade máx.: %d\n" % m.get("max_depth", 0)
	text += "Profundidade média: %.2f\n\n" % m.get("average_depth", 0.0)

	text += "[b]Densidade[/b]\n"
	text += "Área de chão: %.1f%%\n" % (m.get("floor_ratio", 0.0) * 100.0)
	text += "Área de corredor: %.1f%%\n" % (m.get("corridor_ratio", 0.0) * 100.0)
	text += "Portas: %d\n\n" % m.get("door_count", 0)

	text += "[b]Povoamento[/b]\n"
	text += "Inimigos: [color=#ff6060]%d[/color]\n" % m.get("total_enemies", 0)
	text += "Tesouros: [color=#ffdd40]%d[/color]\n" % m.get("total_treasures", 0)
	text += "Itens: [color=#5ce8c0]%d[/color]\n" % m.get("total_items", 0)
	text += "Armadilhas: [color=#cc66ff]%d[/color]\n\n" % m.get("total_traps", 0)

	text += "[b]Diversidade[/b]\n"
	text += "Entropia (tipos): %.3f bits\n" % m.get("room_type_entropy", 0.0)
	var dist: Dictionary = m.get("room_type_distribution", {})
	for t in dist:
		var type_name: String = Config.RoomType.keys()[t] if t < Config.RoomType.size() else "?"
		text += "  %s: %d\n" % [type_name, dist[t]]

	text += "\n[b]Templates[/b]\n"
	text += "Disponíveis: %d\n" % m.get("templates_available", 0)
	text += "Usados (únicos): %d\n" % m.get("unique_templates_used", 0)
	var tdist: Dictionary = m.get("template_distribution", {})
	# Ordena por frequência (aparece os mais usados primeiro)
	var keys: Array = tdist.keys()
	keys.sort_custom(func(a, b): return tdist[a] > tdist[b])
	for tid in keys:
		text += "  %s: %d\n" % [tid, tdist[tid]]

	metrics_label.text = text
