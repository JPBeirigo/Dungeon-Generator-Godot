extends Node2D

## TestPlay — Modo "Teste de Mapa"
##
## Carrega uma cena .tscn de dungeon (gerada via SceneBuilder com
## with_player=true) e a apresenta em janela de teste, permitindo ao
## usuário percorrer o mapa com o player. Contém HUD mínimo com botão
## "Voltar" e atalho de tecla ESC para retornar ao Viewer.
##
## A cena .tscn de destino é informada via singleton TestPlayContext,
## que é populado pelo Viewer antes da troca de cena. Se o singleton
## estiver vazio (cenário inesperado), exibe mensagem de erro e oferece
## o botão de retorno.

@onready var content_root: Node2D = $ContentRoot
@onready var status_label: Label = $UI/HUD/StatusLabel
@onready var back_button: Button = $UI/HUD/BackButton

var loaded_scene_path: String = ""

func _ready() -> void:
	back_button.pressed.connect(_return_to_viewer)

	# Recupera o caminho da cena a testar via autoload TestPlayContext.
	# O autoload é a forma mais simples de comunicação entre cenas em
	# Godot — alternativas (signal bus, parâmetros via meta) seriam
	# mais complexas para o caso de um único caminho.
	loaded_scene_path = TestPlayContext.scene_path
	TestPlayContext.scene_path = ""  # consome o valor

	if loaded_scene_path.is_empty():
		_show_error("Nenhuma cena de teste informada.")
		return

	if not FileAccess.file_exists(loaded_scene_path):
		_show_error("Arquivo não encontrado: %s" % loaded_scene_path.get_file())
		return

	var packed: PackedScene = load(loaded_scene_path) as PackedScene
	if packed == null:
		_show_error("Falha ao carregar a cena .tscn.")
		return

	var instance: Node = packed.instantiate()
	if instance == null:
		_show_error("Falha ao instanciar a cena.")
		return

	content_root.add_child(instance)
	status_label.text = "Testando: %s   |   Setas/WASD: mover   |   ESC: voltar" % \
		loaded_scene_path.get_file()


func _unhandled_input(event: InputEvent) -> void:
	# ESC sempre retorna ao Viewer. Importante usar _unhandled_input
	# para que o input não seja consumido por outros nós antes.
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			_return_to_viewer()


func _return_to_viewer() -> void:
	get_tree().change_scene_to_file("res://scenes/Viewer.tscn")


func _show_error(msg: String) -> void:
	status_label.text = "Erro: %s   |   ESC ou clique Voltar." % msg
	push_error(msg)
