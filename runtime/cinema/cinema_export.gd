class_name CinemaExport
extends RefCounted
## Exportação real de vídeo (§177–179). Usa o Movie Maker do próprio Godot numa instância
## SEPARADA da FORJA, que abre só a cena de renderização (scenes/cinema_render.tscn) com
## --write-movie e --fixed-fps: a renderização não depende de a cena rodar em tempo real.
##
## Formatos nativos do Godot 4.7: AVI (MJPEG + áudio PCM), OGV (Theora + Vorbis) e sequência
## PNG (+ WAV). MP4/WebM só por conversão com o FFmpeg, se estiver instalado — e é dito assim.
## A resolução do vídeo vem de um arquivo de sobreposição que vale SÓ no modo Movie Maker
## (chaves ".movie"), então o jogo normal nunca é afetado.

const DIR := "user://forja/cinema"
const VIDEOS := "user://forja/cinema/videos"
const WINDOW_CFG := "user://forja/cinema/janela_render.cfg"
const JOB := "user://forja/cinema/trabalho_render.json"
const PROGRESS := "user://forja/cinema/render_progresso.json"
const RENDER_SCENE := "res://scenes/cinema_render.tscn"

const RESOLUCOES := {"480p": [854, 480], "720p": [1280, 720], "1080p": [1920, 1080], "1440p": [2560, 1440], "4K": [3840, 2160]}
const FPS := [24, 25, 30, 50, 60]
const FORMATOS := {"avi": "AVI (nativo, MJPEG)", "ogv": "OGV (nativo, Theora)", "png": "Sequência PNG + WAV (nativo)", "mp4": "MP4 (convertido pelo FFmpeg)", "webm": "WebM (convertido pelo FFmpeg)"}
const QUALIDADES := {"rascunho": "Rascunho (rápido)", "previa": "Prévia (equilibrada)", "final": "Final (melhor qualidade)"}


## Nome seguro para arquivo (letras de qualquer língua, números, espaço, . _ -).
static func safe_name(nome: String) -> String:
	var out := ""
	for ch in nome.strip_edges():
		if (ch >= "0" and ch <= "9") or ch in " .-_" or ch.to_upper() != ch.to_lower():
			out += ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.strip_edges()
	return out if not out.is_empty() else "cinematografica"


## Caminho novo que nunca sobrescreve nada ("Nome.avi", "Nome 2.avi"…). Sequência PNG vai numa
## pasta própria ("Nome/Nome00000000.png").
static func unique_path(nome: String, ext: String, dir: String = VIDEOS) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var base := safe_name(nome)
	var n := 1
	while true:
		var b := base if n == 1 else "%s %d" % [base, n]
		var p := dir.path_join(b).path_join(b + ".png") if ext == "png" else dir.path_join("%s.%s" % [b, ext])
		var taken := DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir.path_join(b))) if ext == "png" else FileAccess.file_exists(p)
		if not taken:
			if ext == "png":
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
			return p
		n += 1
	return ""


## Quantos quadros a produção terá (as cenas escolhidas, em sequência).
static func total_frames(project: Dictionary, scenes: Array, fps: int) -> int:
	var n := 0
	for i in scenes:
		var sc: Dictionary = project.cenas[int(i)]
		n += roundi(float(sc.duracao) * fps)
	return n


static func write_window_cfg(w: int, h: int) -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var f := FileAccess.open(WINDOW_CFG, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	# Só no modo Movie Maker (feature "movie"): o jogo normal não lê estas chaves.
	f.store_string("[display]\n\nwindow/size/window_width_override.movie=%d\nwindow/size/window_height_override.movie=%d\n" % [w, h])
	f.close()
	return OK


## Prepara o trabalho (cópia da produção neste instante: editar depois não muda o vídeo) e
## devolve os argumentos da instância de renderização.
static func prepare(project: Dictionary, scenes: Array, opts: Dictionary) -> Dictionary:
	var fps := int(opts.get("fps", project.get("config", {}).get("fps", 30)))
	var res: Array = opts.get("resolucao", project.get("config", {}).get("resolucao", [1280, 720]))
	var fmt := str(opts.get("formato", "avi"))
	var native := fmt if fmt in ["avi", "ogv", "png"] else "avi"
	var out := unique_path(str(opts.get("nome", project.get("nome", "filme"))), native)
	var frames := total_frames(project, scenes, fps)
	if frames <= 0:
		return {"ok": false, "erro": "nada para renderizar"}
	var err := write_window_cfg(int(res[0]), int(res[1]))
	if err != OK:
		return {"ok": false, "erro": "não consegui gravar a configuração da janela (%s)" % error_string(err)}
	var job := {"projeto": project.duplicate(true), "cenas": scenes, "fps": fps, "qualidade": str(opts.get("qualidade", "final")),
		"saida": out, "formato_final": fmt, "quadros": frames, "criado_em": DefTypes.now_iso()}
	var r := AtomicFile.write_json(JOB, job)
	if r != OK:
		return {"ok": false, "erro": "não consegui gravar o trabalho (%s)" % error_string(r)}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	var args := PackedStringArray()
	if not OS.has_feature("template"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	var rm := str(opts.get("renderizador", ""))
	if not rm.is_empty():
		args.append_array(["--rendering-method", rm])
	args.append_array(["--write-movie", ProjectSettings.globalize_path(out), "--fixed-fps", str(fps),
		"--quit-after", str(frames + 1), "--disable-vsync", RENDER_SCENE, "--", "--forja-cinema", JOB])
	return {"ok": true, "args": args, "saida": out, "quadros": frames, "fps": fps, "resolucao": res, "formato": fmt}


static func launch(prep: Dictionary) -> int:
	return OS.create_process(OS.get_executable_path(), prep.args)


static func read_progress() -> Dictionary:
	var r := AtomicFile.read_json(PROGRESS)
	return r.data if r.ok and typeof(r.data) == TYPE_DICTIONARY else {}


# ------------------------------------------------------------------ conferência do resultado

## Lê o cabeçalho de um AVI e CONTA os quadros de vídeo gravados (não confia só no cabeçalho).
static func inspect_avi(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "erro": "arquivo não encontrado: %s" % path}
	if f.get_length() < 64 or f.get_buffer(4).get_string_from_ascii() != "RIFF":
		return {"ok": false, "erro": "não é um arquivo RIFF"}
	f.get_32()
	if f.get_buffer(4).get_string_from_ascii() != "AVI ":
		return {"ok": false, "erro": "não é AVI"}
	var info := {"ok": false, "quadros": 0, "largura": 0, "altura": 0, "fps": 0.0, "quadros_cabecalho": 0, "tamanho_bytes": f.get_length()}
	var counted := 0
	_walk(f, f.get_length(), info, [0])
	counted = int(info.get("_contados", 0))
	info.erase("_contados")
	info.quadros = counted if counted > 0 else int(info.quadros_cabecalho)
	info.duracao = float(info.quadros) / float(info.fps) if float(info.fps) > 0.0 else 0.0
	info.ok = int(info.quadros) > 0 and int(info.largura) > 0
	if not info.ok:
		info.erro = "AVI sem quadros de vídeo"
	return info


static func _walk(f: FileAccess, end: int, info: Dictionary, depth: Array) -> void:
	while f.get_position() + 8 <= end:
		var id := f.get_buffer(4).get_string_from_ascii()
		var size := f.get_32()
		var start := f.get_position()
		if id == "LIST":
			f.get_buffer(4)
			_walk(f, mini(start + size, end), info, depth)
		elif id == "avih" and size >= 40:
			var us := f.get_32()
			f.get_32(); f.get_32(); f.get_32()
			info.quadros_cabecalho = f.get_32()
			f.get_32(); f.get_32(); f.get_32()
			info.largura = f.get_32()
			info.altura = f.get_32()
			if us > 0:
				info.fps = 1000000.0 / float(us)
		elif id == "strh" and size >= 28:
			var kind := f.get_buffer(4).get_string_from_ascii()
			if kind == "vids":
				f.get_buffer(4); f.get_32(); f.get_32(); f.get_32()
				var scale := f.get_32()
				var rate := f.get_32()
				if scale > 0:
					info.fps = float(rate) / float(scale)
		elif id.ends_with("dc") or id.ends_with("db"):
			info._contados = int(info.get("_contados", 0)) + 1
		f.seek(start + size + (size & 1))


## AVI mínimo e válido (para testar o leitor sem renderizar).
static func write_test_avi(path: String, frames: int, w: int, h: int, fps: int) -> Error:
	var movi := PackedByteArray()
	for i in frames:
		var data := PackedByteArray([0xFF, 0xD8, 0xFF, 0xD9])
		movi.append_array("00dc".to_ascii_buffer())
		movi.append_array(_u32(data.size()))
		movi.append_array(data)
	var avih := PackedByteArray()
	for v in [1000000 / fps, 0, 0, 0x10, frames, 0, 1, 0, w, h, 0, 0, 0, 0]:
		avih.append_array(_u32(int(v)))
	var strh := "vids".to_ascii_buffer() + "MJPG".to_ascii_buffer()
	for v in [0, 0, 0, 1, fps, 0, frames, 0, 0xFFFFFFFF, 0]:
		strh.append_array(_u32(int(v)))
	strh.append_array(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]))
	var strl := "strl".to_ascii_buffer() + _chunk("strh", strh)
	var hdrl := "hdrl".to_ascii_buffer() + _chunk("avih", avih) + _chunk("LIST", strl)
	var body := "AVI ".to_ascii_buffer() + _chunk("LIST", hdrl) + _chunk("LIST", "movi".to_ascii_buffer() + movi)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(_chunk("RIFF", body))
	f.close()
	return OK


static func _u32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v & 0xFFFFFFFF)
	return b


static func _chunk(id: String, data: PackedByteArray) -> PackedByteArray:
	var out := id.to_ascii_buffer() + _u32(data.size()) + data
	if data.size() % 2 == 1:
		out.append(0)
	return out


## Confere o arquivo pronto, qualquer formato. Para OGV/MP4/WebM usa o ffprobe se houver.
static func inspect(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if ext == "avi":
		return inspect_avi(path)
	if ext == "png":
		var dir := path.get_base_dir()
		var base := path.get_file().get_basename()
		var n := 0
		while FileAccess.file_exists(dir.path_join("%s%08d.png" % [base, n])):
			n += 1
		return {"ok": n > 0, "quadros": n, "erro": "" if n > 0 else "nenhum quadro PNG"}
	if not FileAccess.file_exists(path):
		return {"ok": false, "erro": "arquivo não encontrado"}
	var probe := ffprobe_path()
	if probe.is_empty():
		var f := FileAccess.open(path, FileAccess.READ)
		return {"ok": f != null and f.get_length() > 1024, "quadros": -1, "tamanho_bytes": f.get_length() if f != null else 0, "nota": "sem ffprobe: só o tamanho foi conferido"}
	var out := []
	OS.execute(probe, ["-v", "error", "-count_frames", "-select_streams", "v:0", "-show_entries", "stream=nb_read_frames,width,height,r_frame_rate", "-of", "default=noprint_wrappers=1", ProjectSettings.globalize_path(path)], out)
	var d := {"ok": false}
	for line in str(out[0] if not out.is_empty() else "").split("\n"):
		var kv := line.split("=")
		if kv.size() == 2:
			d[kv[0]] = kv[1]
	var fr := str(d.get("r_frame_rate", "0/1")).split("/")
	return {"ok": int(d.get("nb_read_frames", 0)) > 0, "quadros": int(d.get("nb_read_frames", 0)), "largura": int(d.get("width", 0)), "altura": int(d.get("height", 0)),
		"fps": float(fr[0]) / maxf(float(fr[1]) if fr.size() > 1 else 1.0, 1.0)}


# ------------------------------------------------------------------ FFmpeg (opcional)

static func _which(cmd: String) -> String:
	var out := []
	var tool := "where" if OS.get_name() == "Windows" else "which"
	if OS.execute(tool, [cmd], out) != 0 or out.is_empty():
		return ""
	return str(out[0]).strip_edges().split("\n")[0]


static func ffmpeg_path() -> String:
	return _which("ffmpeg")


static func ffprobe_path() -> String:
	return _which("ffprobe")


## Argumentos para converter o AVI nativo (com o áudio dele) em MP4 ou WebM.
static func convert_args(src: String, dst: String, kind: String) -> PackedStringArray:
	var a := PackedStringArray(["-y", "-loglevel", "error", "-i", ProjectSettings.globalize_path(src)])
	if kind == "webm":
		a.append_array(["-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "32", "-c:a", "libopus"])
	else:
		a.append_array(["-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-movflags", "+faststart"])
	a.append(ProjectSettings.globalize_path(dst))
	return a
