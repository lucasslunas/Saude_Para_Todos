import '../componentes/formulario_saude.dart';
import '../componentes/ajuda_da_tela.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../util/perfil_de_saude.dart';

class DicasTela extends StatefulWidget {
  const DicasTela({super.key, this.auth, this.banco});
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  State<DicasTela> createState() => _DicasTelaState();
}

class _DicasTelaState extends State<DicasTela> {
  final Color azulPrincipal = const Color(0xFF1E5EFE);

  FirebaseAuth get _auth => widget.auth ?? FirebaseAuth.instance;
  FirebaseFirestore get _banco => widget.banco ?? FirebaseFirestore.instance;
  List<String> _condicoes = [];
  Set<String> _categoriasDoPerfil = {};
  String? _uidFavoritos;
  String _filtroAtual = 'Todas';
  String _termoBusca = '';
  List<String> _favoritas = [];
  bool _carregando = true;

  final TextEditingController _buscaController = TextEditingController();

  final List<Map<String, dynamic>> _todasDicas = [
    // --- DIABETES ---
    {
      'id': 'd1',
      'categoria': 'Diabetes',
      'icone': Icons.water_drop,
      'titulo': 'Associe carboidratos a fibras e proteínas',
      'texto':
          'Acompanhar pães ou frutas com queijos magros, ovos ou sementes torna a digestão mais lenta e evita subidas bruscas da glicemia.',
    },
    {
      'id': 'd2',
      'categoria': 'Diabetes',
      'icone': Icons.restaurant,
      'titulo': 'Inicie as refeições pelas saladas',
      'texto':
          'Comer folhas e legumes antes dos carboidratos cria uma barreira natural de fibras que suaviza a curva glicêmica após o almoço ou jantar.',
    },
    {
      'id': 'd3',
      'categoria': 'Diabetes',
      'icone': Icons.health_and_safety,
      'titulo': 'Atenção diária com a saúde dos pés',
      'texto':
          'Observe se há pequenas feridas ou calosidades, enxugue bem entre os dedos após lavar e utilize calçados confortáveis e fechados.',
    },
    {
      'id': 'd4',
      'categoria': 'Diabetes',
      'icone': Icons.medical_services,
      'titulo': 'Combine um plano para episódios de glicose baixa',
      'texto':
          'Converse com sua equipe de saúde sobre como reconhecer a glicose baixa, seguir o seu plano de cuidados e saber quando pedir ajuda. Compartilhe esse plano com quem acompanha você.',
    },
    {
      'id': 'd5',
      'categoria': 'Diabetes',
      'icone': Icons.timer,
      'titulo': 'Cuidado com o jejum prolongado',
      'texto':
          'Ficar muitas horas sem comer pode desregular a glicemia e causar picos na refeição seguinte. Mantenha horários regulares.',
    },

    // --- HIPERTENSÃO ---
    {
      'id': 'h1',
      'categoria': 'Hipertensão',
      'icone': Icons.no_meals,
      'titulo': 'Reduza o sal de forma inteligente',
      'texto':
          'Substitua o sal refinado por temperos naturais como alho, cebola, orégano, manjericão e alecrim para dar sabor à comida sem subir a pressão.',
    },
    {
      'id': 'h2',
      'categoria': 'Hipertensão',
      'icone': Icons.directions_walk,
      'titulo': 'Exercícios aeróbicos são grandes aliados',
      'texto':
          'Caminhadas de 30 minutos por dia ajudam a dilatar os vasos sanguíneos e reduzem a pressão arterial em repouso ao longo do tempo.',
    },
    {
      'id': 'h3',
      'categoria': 'Hipertensão',
      'icone': Icons.coffee,
      'titulo': 'Moderação no consumo de cafeína',
      'texto':
          'Café, energéticos e chás escuros (como chá preto e mate) podem causar picos de pressão em pessoas sensíveis. Limite o consumo diário.',
    },
    {
      'id': 'h4',
      'categoria': 'Hipertensão',
      'icone': Icons.self_improvement,
      'titulo': 'Gerenciamento do estresse diário',
      'texto':
          'O estresse crônico libera adrenalina e cortisol, que contraem os vasos. Pratique respiração profunda ou meditação para relaxar.',
    },
    {
      'id': 'h5',
      'categoria': 'Hipertensão',
      'icone': Icons.monitor_heart,
      'titulo': 'Cuidado ao medir a pressão em casa',
      'texto':
          'Esvazie a bexiga, repouse por 5 minutos, não fale durante a medição e apoie o braço na altura do coração para um resultado preciso.',
    },

    // --- COLESTEROL ALTO ---
    {
      'id': 'c1',
      'categoria': 'Colesterol Alto',
      'icone': Icons.set_meal,
      'titulo': 'Aumente o consumo de gorduras boas',
      'texto':
          'Abacate, azeite de oliva extravirgem, castanhas e peixes (como sardinha e salmão) ajudam a elevar o HDL (colesterol "bom").',
    },
    {
      'id': 'c2',
      'categoria': 'Colesterol Alto',
      'icone': Icons.fastfood,
      'titulo': 'Evite as gorduras trans e saturadas',
      'texto':
          'Reduza o consumo de biscoitos recheados, margarinas, frituras de imersão e cortes de carne com gordura aparente.',
    },
    {
      'id': 'c3',
      'categoria': 'Colesterol Alto',
      'icone': Icons.grass,
      'titulo': 'O poder da aveia no café da manhã',
      'texto':
          'A aveia contém betaglucana, uma fibra solúvel que age como uma "esponja" no intestino, ajudando a eliminar o colesterol ruim (LDL).',
    },
    {
      'id': 'c4',
      'categoria': 'Colesterol Alto',
      'icone': Icons.local_drink,
      'titulo': 'Cuidado com o excesso de álcool',
      'texto':
          'Bebidas alcoólicas, mesmo o vinho, quando consumidas em excesso, podem elevar os triglicerídeos e sobrecarregar o fígado.',
    },
    {
      'id': 'c5',
      'categoria': 'Colesterol Alto',
      'icone': Icons.egg_alt,
      'titulo': 'O ovo não é o grande vilão',
      'texto':
          'O colesterol presente na gema tem pouco impacto no colesterol do sangue para a maioria das pessoas. O perigo real são as frituras que o acompanham.',
    },

    {
      'id': 'asma1',
      'categoria': 'Asma',
      'icone': Icons.assignment_outlined,
      'titulo': 'Guarde seu plano de ação para a asma',
      'texto':
          'Peça à equipe de saúde um plano por escrito sobre o que fazer quando os sintomas piorarem. Deixe-o em um lugar fácil de encontrar.',
    },
    {
      'id': 'asma2',
      'categoria': 'Asma',
      'icone': Icons.air,
      'titulo': 'Revise o uso do inalador',
      'texto':
          'Leve seu inalador à consulta e mostre como você o utiliza. A equipe pode conferir a técnica com você.',
    },
    {
      'id': 'renal1',
      'categoria': 'Doença renal crônica',
      'icone': Icons.event_note,
      'titulo': 'Organize seus exames de acompanhamento',
      'texto':
          'Anote na agenda a data dos exames solicitados e leve os resultados à consulta para conversar sobre a função dos rins.',
    },
    {
      'id': 'renal2',
      'categoria': 'Doença renal crônica',
      'icone': Icons.medication_outlined,
      'titulo': 'Leve a lista de medicamentos à consulta',
      'texto':
          'Inclua na lista os medicamentos e suplementos que você usa. A equipe pode conferir quais são adequados para você.',
    },

    // --- ROTINA GERAL ---
    {
      'id': 'g1',
      'categoria': 'Rotina Geral',
      'icone': Icons.medication,
      'titulo': 'Confira como tomar cada medicamento',
      'texto':
          'Consulte as instruções da sua prescrição e da bula. Se tiver dúvidas sobre tomar um medicamento com alimentos ou bebidas, pergunte à equipe de saúde ou ao farmacêutico.',
    },
    {
      'id': 'g2',
      'categoria': 'Rotina Geral',
      'icone': Icons.bedtime,
      'titulo': 'Qualidade do sono e equilíbrio hormonal',
      'texto':
          'Noites bem dormidas reduzem a liberação de cortisol, ajudando tanto na estabilidade da pressão quanto na sensibilidade à insulina.',
    },
    {
      'id': 'g3',
      'categoria': 'Rotina Geral',
      'icone': Icons.local_drink,
      'titulo': 'Converse sobre a sua hidratação',
      'texto':
          'Se sua equipe orientou uma quantidade de líquidos por dia, siga essa orientação. Na consulta, pergunte como incluí-la na sua rotina.',
    },
    {
      'id': 'g4',
      'categoria': 'Rotina Geral',
      'icone': Icons.medical_information,
      'titulo': 'Leve seu histórico para as consultas',
      'texto':
          'Apresente a lista de medicações e exames registrados no aplicativo sempre que passar em avaliação médica para evitar interações.',
    },
    {
      'id': 'g5',
      'categoria': 'Rotina Geral',
      'icone': Icons.alarm,
      'titulo': 'Respeite a janela de horário dos remédios',
      'texto':
          'Tome os medicamentos de uso contínuo sempre na mesma faixa de horário para manter a concentração no sangue estável.',
    },
  ];

  @override
  void initState() {
    super.initState();
    _inicializarDados();
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  Future<void> _inicializarDados() async {
    final prefs = await SharedPreferences.getInstance();

    List<String> condicoes = [];
    final user = _auth.currentUser;
    final uid = user?.uid;
    final favoritaram = uid == null
        ? <String>[]
        : (prefs.getStringList('dicas_favoritas_$uid') ?? <String>[]);
    if (user != null) {
      try {
        final doc = await _banco.collection('usuarios').doc(user.uid).get();
        if (doc.exists) {
          condicoes = condicoesDoPerfil(doc.data());
        }
      } catch (_) {}
    }

    if (mounted && _auth.currentUser?.uid == uid) {
      setState(() {
        _uidFavoritos = uid;
        _favoritas = favoritaram;
        _condicoes = condicoes;
        _categoriasDoPerfil = categoriasDeDicas(condicoes);
        _filtroAtual = switch (_categoriasDoPerfil.length) {
          0 => 'Todas',
          1 => _categoriasDoPerfil.single,
          _ => 'Minhas condições',
        };
        _carregando = false;
      });
    }
  }

  Future<void> _alternarFavorito(String id) async {
    final uid = _uidFavoritos;
    if (uid == null || _auth.currentUser?.uid != uid) return;
    setState(() {
      if (_favoritas.contains(id)) {
        _favoritas.remove(id);
      } else {
        _favoritas.add(id);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('dicas_favoritas_$uid', _favoritas);
  }

  List<Map<String, dynamic>> _getDicasFiltradas() {
    List<Map<String, dynamic>> lista = _todasDicas;

    // Filtro por categoria (Chips)
    if (_filtroAtual == 'Favoritas') {
      lista = lista.where((d) => _favoritas.contains(d['id'])).toList();
    } else if (_filtroAtual == 'Minhas condições') {
      lista = lista
          .where((d) => _categoriasDoPerfil.contains(d['categoria']))
          .toList();
    } else if (_filtroAtual != 'Todas') {
      lista = lista.where((d) => d['categoria'] == _filtroAtual).toList();
    }

    // Filtro por texto digitado na busca
    if (_termoBusca.isNotEmpty) {
      final termo = _termoBusca.toLowerCase();
      lista = lista.where((d) {
        final titulo = d['titulo'].toString().toLowerCase();
        final texto = d['texto'].toString().toLowerCase();
        return titulo.contains(termo) || texto.contains(termo);
      }).toList();
    }

    return lista;
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color corFundo = Theme.of(context).scaffoldBackgroundColor;
    final dicas = _getDicasFiltradas();

    return Scaffold(
      backgroundColor: corFundo,
      appBar: AppBar(
        actions: const [
          AjudaDaTela(
            chave: 'ajuda.dicas.v1',
            titulo: 'Como usar as dicas',
            texto:
                'As condições do perfil ajudam a organizar as dicas. Use a busca ou os filtros para encontrar um assunto. Toque na estrela para guardar a dica em Favoritas ou no ícone de cópia para copiar o texto.',
          ),
        ],
        backgroundColor: azulPrincipal,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Dicas de Saúde',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: _carregando
          ? Center(child: CircularProgressIndicator(color: azulPrincipal))
          : Column(
              children: [
                // Banner de Destaque
                if (_condicoes.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 16,
                    ),
                    color: azulPrincipal.withValues(alpha: 0.1),
                    child: Row(
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          color: azulPrincipal,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Condições do perfil: ${_condicoes.join(' • ')}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: azulPrincipal,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Campo de Busca
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: TextField(
                    controller: _buscaController,
                    onChanged: (valor) => setState(() => _termoBusca = valor),
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Buscar orientação (ex: sódio, aveia, sono)...',
                      hintStyle: TextStyle(
                        color: isDark ? Colors.white54 : Colors.grey[500],
                      ),
                      prefixIcon: Icon(Icons.search, color: azulPrincipal),
                      filled: true,
                      fillColor: isDark
                          ? const Color(0xFF1E293B)
                          : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),

                // Filtros (Chips)
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _construirChip('Todas'),
                      _construirChip('Favoritas', icone: Icons.star),
                      if (_categoriasDoPerfil.length > 1)
                        _construirChip('Minhas condições'),
                      for (final categoria in condicoesCronicas)
                        _construirChip(categoria),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Lista de Dicas
                Expanded(
                  child: dicas.isEmpty
                      ? Center(
                          child: Text(
                            'Nenhuma dica encontrada.',
                            style: TextStyle(
                              color: isDark ? Colors.white54 : Colors.grey[600],
                            ),
                          ),
                        )
                      : ListView.builder(
                          // CORREÇÃO AQUI: bottom: 80 evita que o último card fique atrás da barra de navegação!
                          padding: const EdgeInsets.only(
                            left: 16,
                            right: 16,
                            top: 8,
                            bottom: 80,
                          ),
                          itemCount: dicas.length,
                          itemBuilder: (context, index) {
                            final dica = dicas[index];
                            final id = dica['id'];
                            final bool isFav = _favoritas.contains(id);

                            return Card(
                              elevation: 0,
                              margin: const EdgeInsets.only(bottom: 12),
                              color: isDark
                                  ? const Color(0xFF1E293B)
                                  : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: azulPrincipal
                                              .withValues(alpha: 0.1),
                                          child: Icon(
                                            dica['icone'],
                                            color: azulPrincipal,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                dica['categoria'],
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: azulPrincipal,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                dica['titulo'],
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold,
                                                  color: isDark
                                                      ? Colors.white
                                                      : Colors.black87,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          icon: Icon(
                                            isFav
                                                ? Icons.star
                                                : Icons
                                                      .star_border, // Correção do Icons.favorite maiúsculo
                                            color: isFav
                                                ? Colors.amber
                                                : (isDark
                                                      ? Colors.white54
                                                      : Colors.grey),
                                          ),
                                          onPressed: () =>
                                              _alternarFavorito(id),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          icon: Icon(
                                            Icons.copy,
                                            color: isDark
                                                ? Colors.white54
                                                : Colors.grey,
                                          ),
                                          onPressed: () {
                                            Clipboard.setData(
                                              ClipboardData(
                                                text:
                                                    '${dica['titulo']}\n${dica['texto']}',
                                              ),
                                            );
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const AvisoSaude(
                                                content: Text('Dica copiada!'),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      dica['texto'],
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.5,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.grey[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _construirChip(String rotulo, {IconData? icone}) {
    final selecionado = _filtroAtual == rotulo;
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(rotulo),
            if (icone != null) ...[
              const SizedBox(width: 4),
              Icon(
                icone,
                size: 16,
                color: selecionado ? Colors.white : Colors.amber,
              ),
            ],
          ],
        ),
        selected: selecionado,
        selectedColor: azulPrincipal,
        labelStyle: TextStyle(
          color: selecionado
              ? Colors.white
              : (isDark ? Colors.white70 : Colors.black87),
          fontWeight: selecionado ? FontWeight.bold : FontWeight.normal,
        ),
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        side: BorderSide(
          color: selecionado
              ? azulPrincipal
              : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
        ),
        onSelected: (bool selected) {
          if (selected) {
            setState(() => _filtroAtual = rotulo);
          }
        },
      ),
    );
  }
}
