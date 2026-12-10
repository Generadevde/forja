extends SceneTree
## Gera um WAV com todos os sons de referência da FORJA (síntese procedural), um depois do outro,
## para escuta humana (Anexo VIII; resposta 7.1). Uso:
##   godot --headless --path . --script res://tools/audio_amostras.gd -- tools/_saida/forja_sons.wav


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "tools/_saida/forja_sons_referencia.wav"
	var all := PackedFloat32Array()
	var gap := PackedFloat32Array()
	gap.resize(int(AudioSynth.RATE * 0.45))
	var order := []
	for p in AudioSynth.PRESETS:
		for v in 2:
			all.append_array(AudioSynth.render(p, v))
			all.append_array(gap)
		order.append(p)
	for l in AudioSynth.LOOPS:
		var lw := AudioSynth.loop(l)
		var n := lw.data.size() / 2
		var pcm := PackedFloat32Array()
		pcm.resize(n)
		for i in n:
			pcm[i] = lw.data.decode_s16(i * 2) / 32767.0
		all.append_array(pcm)
		all.append_array(pcm)          # duas voltas: a emenda do laço não deve aparecer
		all.append_array(gap)
		order.append(l + " (laço)")
	var wav := AudioSynth.to_wav(all)
	var path := out if out.is_absolute_path() or out.begins_with("res://") or out.begins_with("user://") else ProjectSettings.globalize_path("res://").path_join(out)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := wav.save_to_wav(path)
	print("amostras: %s (%.1f s) — %s, cada um duas vezes: %s" % [path, wav.get_length(), error_string(err), ", ".join(order)])
	quit()
