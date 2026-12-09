extends ForjaTest
## Expansão Gráfica — etapa 1 (identidade): paleta da interface do documento, estilos visuais como
## recurso da biblioteca aplicados ao ambiente (só apresentação), palco do menu que reage à
## criação sem mudar nada nela, e pausa do cenário escondido.


func test_paleta_da_interface() -> void:
	eq(Style.BG.to_html(false), "100d14", "fundo principal #100D14")
	eq(Style.PANEL.to_html(false), "211b28", "painéis #211B28")
	eq(Style.PANEL_2.to_html(false), "302633", "superfícies #302633")
	eq(Style.ACCENT.to_html(false), "ff365b", "primária #FF365B")
	eq(Style.ACCENT_2.to_html(false), "ff598c", "energia #FF598C")
	eq(Style.TEXT.to_html(false), "fff0f5", "destaques claros #FFF0F5")
	eq(Style.PURPLE.to_html(false), "7759b8", "roxo dimensional #7759B8")
	eq(Style.CYAN.to_html(false), "54cde6", "ciano #54CDE6")
	eq(Style.GOLD.to_html(false), "e5bb69", "dourado #E5BB69")
	# Texto claro sobre o fundo tem contraste alto (acessibilidade).
	var l1 := Style.TEXT.get_luminance() + 0.05
	var l2 := Style.BG.get_luminance() + 0.05
	check(l1 / l2 > 7.0, "contraste texto/fundo > 7:1 (%.1f)" % (l1 / l2))


func test_estilos_visuais() -> void:
	var reg := make_registry()
	var styles := reg.list("estilo_visual")
	check(styles.size() >= 6, "seis estilos base (%d)" % styles.size())
	for d in styles:
		eq(Array(DefTypes.validate(d)), [], "%s válido" % d.nome)
	var bad := DefTypes.new_def("estilo_visual", "Ruim")
	bad.paleta = {"x": "não é cor"}
	check(not DefTypes.validate(bad).is_empty(), "cor inválida recusada")
	# Aplicar um estilo muda o ambiente de verdade.
	var parent := Node3D.new()
	var plain := ArenaBuilder.environment(parent, {"cores": {}})
	var dark := reg.get_def("base:estilo.fantasia_sombria")
	var styled := ArenaBuilder.environment(parent, {"cores": {}, "estilo": dark})
	var e0: Environment = plain.ambiente
	var e1: Environment = styled.ambiente
	eq(e1.fog_light_color.to_html(false), str(dark.luz.neblina).trim_prefix("#").to_lower(), "névoa com a cor do estilo")
	near(e1.fog_density, e0.fog_density * float(dark.luz.neblina_densidade), 0.000001, "densidade multiplicada")
	near(e1.adjustment_saturation, float(dark.luz.saturacao), 0.001, "saturação do estilo")
	near((styled.sol as DirectionalLight3D).light_energy, float(dark.luz.sol_energia), 0.001, "sol do estilo")
	near((styled.sol as DirectionalLight3D).rotation_degrees.x, -float(dark.luz.sol_altura), 0.01, "altura do sol")
	# No mundo aberto a névoa base é outra; o estilo multiplica a de lá.
	var ow0: Environment = ArenaBuilder.environment(parent, {"cores": {}}, true).ambiente
	var ow1: Environment = ArenaBuilder.environment(parent, {"cores": {}, "estilo": dark}, true).ambiente
	near(ow1.fog_density, ow0.fog_density * float(dark.luz.neblina_densidade), 0.000001, "mundo aberto: mesma regra")
	parent.free()
	# Um universo seu pode usar um estilo; o exemplo continua somente leitura.
	var r := UniverseSession.create_empty(reg, "Terra Cinza")
	var u := reg.get_raw(str(r.id)).duplicate(true)
	u.estilo_visual = "base:estilo.fantasia_sombria"
	check(reg.save_def(u).ok, "universo com estilo salvo")
	eq(str(reg.get_def(str(r.id)).estilo_visual), "base:estilo.fantasia_sombria", "estilo guardado no universo")


func test_pedestal_reage_a_criacao() -> void:
	var reg := make_registry()
	var jhon := reg.get_def("base:entidade.jhon_black")
	eq(CreationStage.preset_for(jhon, reg), "energia", "Jhon: energia (Energia Vermelha)")
	eq(CreationStage.power_color(jhon, reg).to_html(false), "ff2238", "cor da Energia Vermelha")
	eq(CreationStage.preset_for(reg.get_def("base:entidade.habitante"), reg), "comum", "sem poder: neutro")
	eq(CreationStage.preset_for(reg.get_def("base:entidade.ampulheta"), reg), "temporal", "arquétipo do tempo: temporal")
	eq(CreationStage.preset_for(reg.get_def("base:entidade.brasa_geada"), reg), "fogo", "brasa e geada: fogo")
	var fire := {"poderes": [{"nome": "Chama Insone", "tags": ["gerado"], "cor": "#ff5a1a"}]}
	eq(CreationStage.preset_for(fire, reg), "fogo", "poder embutido de chama")
	var ice := {"poderes": [{"nome": "Cristal Frio", "gerado_por": {"tema": "geada"}}]}
	eq(CreationStage.preset_for(ice, reg), "gelo", "tema geada: gelo")
	var old := {"tags": ["gerado", "entidade_antiga"], "poderes": []}
	eq(CreationStage.preset_for(old, reg), "ancestral", "entidade antiga: símbolos")
	# O palco monta, mostra e pausa sem mexer na definição.
	var st := CreationStage.new()
	st.build("templo")
	var before := JSON.stringify(jhon)
	st.show_creation(jhon, reg)
	eq(st.reacao, "energia", "reação aplicada")
	eq(JSON.stringify(jhon), before, "a definição não muda (só aparência)")
	st.show_creation(fire, reg)
	eq(st.reacao, "fogo", "troca de criação troca a reação")
	st.set_paused(true)
	var parts := st.find_children("*", "CPUParticles3D", true, false)
	check(not parts.is_empty() and parts.all(func(p: CPUParticles3D) -> bool: return p.speed_scale == 0.0), "cenário escondido fica parado")
	st.set_paused(false)
	check(parts.all(func(p: CPUParticles3D) -> bool: return p.speed_scale == 1.0), "e volta")
	st.free()
