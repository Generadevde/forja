class_name PlanetShading
extends RefCounted
## Material único do chão do planeta (chunks, árvores e horizonte): mesma cor (vertex color sRGB,
## convertida para linear onde o renderizador ilumina em linear) e mesma luz em qualquer renderizador. Assim o horizonte e os
## chunks não mudam de tom na emenda. O horizonte ainda pode "abrir" um círculo onde os chunks
## detalhados estão (focus/inner).

static var _shaders: Dictionary = {}


static func code(cull: String, cutout: bool) -> String:
	var s := "shader_type spatial;\nrender_mode cull_%s, specular_disabled;\n" % cull
	s += "uniform vec3 focus = vec3(0.0);\nuniform float inner = 0.0;\nuniform bool linear_space = true;\nvarying vec3 wpos;\n"
	s += "void vertex() {\n\twpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n}\n"
	s += "void fragment() {\n"
	if cutout:
		s += "\tif (inner > 0.0 && length(wpos.xz - focus.xz) < inner) {\n\t\tdiscard;\n\t}\n"
	s += "\tvec3 c = COLOR.rgb;\n"
	s += "\tALBEDO = linear_space ? mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045))) : c;\n"
	s += "\tROUGHNESS = 0.94;\n}\n"
	return s


static func material(cull: String = "back", cutout: bool = false) -> ShaderMaterial:
	var key := "%s:%s" % [cull, cutout]
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = code(cull, cutout)
		_shaders[key] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[key]
	# Forward+/Mobile iluminam em espaço linear; o de compatibilidade, em sRGB (como o StandardMaterial3D).
	m.set_shader_parameter("linear_space", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	return m
