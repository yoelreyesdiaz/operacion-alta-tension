extends Node
## Arranque del ejecutable de prueba «Nivel 2»: empieza directo en el Capítulo 2 (Zona 2),
## con lo que Leo trae del Capítulo 1, sin pasar por el menú ni por la Zona 1.
## Se usa como escena principal sólo al exportar ese ejecutable (ver herramientas en LEEME).


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	GameState.reset()
	Inventory.reset()
	PowerGrid.reset()
	Quest.reset()
	GameState.flags["intro"] = true
	for tool: String in ["multimetro", "destornillador", "bitacora", "diagrama"]:
		Inventory.add(tool)
	GameState.goto(GameState.CAP2)
