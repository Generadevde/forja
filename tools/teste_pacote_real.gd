extends SceneTree
## Instala um zip baixado do GitHub numa pasta vazia (conferência manual do atualizador):
##   godot --headless --path . --script res://tools/teste_pacote_real.gd -- <pacote.zip> <pasta>
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(a[1])
	var updater: GDScript = load("res://core/updater.gd")   # carregado depois do autoload Forja
	var r: Dictionary = updater.apply_zip(a[0], a[1], a[1] + "_copia.zip")
	print("resultado: ", r)
	quit(0 if r.ok else 1)
