extends Node

## TestPlayContext — Singleton de contexto para o Modo Teste de Mapa.
##
## Serve como ponte entre o Viewer e a cena TestPlay: o Viewer escreve
## o caminho da .tscn que deseja testar, troca para a cena TestPlay,
## e esta lê o caminho aqui no _ready.
##
## Alternativas consideradas:
##  - Signal bus: complexo demais para um único valor.
##  - Argumentos via change_scene_to_packed: a API change_scene_to_file
##    do Godot 4 não suporta passagem de argumentos para a próxima cena.
##  - Arquivo temporário em user://: persistiria desnecessariamente.
##
## Padrão típico de uso:
##   TestPlayContext.scene_path = "/path/to/dungeon.tscn"
##   get_tree().change_scene_to_file("res://scenes/TestPlay.tscn")

var scene_path: String = ""
