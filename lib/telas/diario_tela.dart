import 'formulario_diario.dart';
import '../componentes/formulario_saude.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

final _glicemiaNaNota = RegExp(
  r'^glicemia\s*[:·]?\s*(\d+(?:[.,]\d+)?)\s*mg\s*/\s*dl$',
  caseSensitive: false,
);
final _pressaoNaNota = RegExp(
  r'^press[ãa]o\s+arterial\s*[:·]?\s*(\d+)\s*/\s*(\d+)\s*mm\s*hg$',
  caseSensitive: false,
);
final _rotuloNaNota = RegExp(
  r'^(?:glicemia|press[ãa]o\s+arterial)\s*[:·]?$',
  caseSensitive: false,
);
final _unidadeNaNota = RegExp(
  r'^(?:mg\s*/\s*dl|mm\s*hg)$',
  caseSensitive: false,
);

Map<String, num>? _medidaNaNota(String trecho) {
  final glicemia = _glicemiaNaNota.firstMatch(trecho.trim());
  if (glicemia != null) {
    final valor = num.tryParse(glicemia[1]!.replaceAll(',', '.'));
    if (valor == null || !valor.isFinite || valor <= 0) return null;
    return {'glicemiaMgDl': valor};
  }
  final pressao = _pressaoNaNota.firstMatch(trecho.trim());
  if (pressao == null) return null;
  final sistolica = int.tryParse(pressao[1]!);
  final diastolica = int.tryParse(pressao[2]!);
  if (sistolica == null ||
      sistolica <= 0 ||
      diastolica == null ||
      diastolica <= 0) {
    return null;
  }
  return {'pressaoSistolica': sistolica, 'pressaoDiastolica': diastolica};
}

/// Prepara a leitura e a edição de anotações antigas sem gravar no Firestore.
Map<String, dynamic> leituraDoDiario(Map<String, dynamic> registro) {
  final nota = registro['anotacao'];
  if (nota is! String || nota.isEmpty) return registro;
  final linhas = nota.split(RegExp(r'\r\n?|\n'));
  final medidas = <String, num>{};
  final removidas = <int>{};
  var fimAnterior = -1;
  for (var i = 0; i < linhas.length; i++) {
    var linha = linhas[i].trim();
    var fim = i;
    if (_rotuloNaNota.hasMatch(linha)) {
      var proxima = i + 1;
      while (proxima < linhas.length && linhas[proxima].trim().isEmpty) {
        proxima++;
      }
      if (proxima == linhas.length) continue;
      linha = '$linha ${linhas[proxima].trim()}';
      fim = proxima;
    }
    var partes = linha.split('|').map(_medidaNaNota).toList();
    if (partes.last == null &&
        fim + 1 < linhas.length &&
        _unidadeNaNota.hasMatch(linhas[fim + 1].trim())) {
      fim++;
      partes = ('$linha ${linhas[fim].trim()}')
          .split('|')
          .map(_medidaNaNota)
          .toList();
    }
    if (partes.any((p) => p == null)) continue;
    for (final parte in partes.whereType<Map<String, num>>()) {
      for (final campo in parte.entries) {
        // Duas leituras do mesmo tipo podem representar horários diferentes.
        if (medidas.containsKey(campo.key)) return registro;
        final existente = registro[campo.key];
        if (existente != null &&
            num.tryParse(existente.toString().replaceAll(',', '.')) !=
                campo.value) {
          return registro;
        }
        medidas[campo.key] = campo.value;
      }
    }
    final soEspaco = linhas
        .getRange(fimAnterior + 1, i)
        .every((l) => l.trim().isEmpty);
    final inicio = soEspaco ? fimAnterior + 1 : i;
    for (var n = inicio; n <= fim; n++) {
      removidas.add(n);
    }
    fimAnterior = fim;
    i = fim;
  }
  if (medidas.isEmpty) return registro;
  final texto = [
    for (var i = 0; i < linhas.length; i++)
      if (!removidas.contains(i)) linhas[i],
  ].join('\n').trim();
  return {...registro, ...medidas, 'anotacao': texto};
}

class DiarioTela extends StatefulWidget {
  const DiarioTela({super.key, this.auth, this.banco});
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  State<DiarioTela> createState() => _DiarioTelaState();
}

class _DiarioTelaState extends State<DiarioTela> {
  final Color azulPrincipal = const Color(0xFF1E5EFE);

  static bool _tutorialExibido = false;
  late final _auth = widget.auth ?? FirebaseAuth.instance;
  late final _banco = widget.banco ?? FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    if (!_tutorialExibido) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mostrarPopupTutorial();
        }
      });
    }
  }

  void _mostrarPopupTutorial() {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          scrollable: true,
          backgroundColor: Theme.of(
            context,
          ).scaffoldBackgroundColor, // Fundo adaptável
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.auto_awesome, color: azulPrincipal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Bem-vindo(a)!",
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                ),
              ),
            ],
          ),
          content: Text(
            "Este é o seu Diário de Saúde.\n\n"
            "Aqui você pode registrar sintomas, humores e acompanhar sua evolução diária.\n\n"
            "Se o seu perfil inclui diabetes ou hipertensão, você também pode registrar glicemia ou pressão. As medições são opcionais.",
            style: TextStyle(
              fontSize: 16,
              height: 1.5,
              color: isDark
                  ? Colors.white70
                  : Colors.black87, // Texto adaptável
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: azulPrincipal,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                setState(() => _tutorialExibido = true);
                Navigator.of(context).pop();
              },
              child: const Text(
                "Entendi!",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _abrirFormulario({
    String? docId,
    Map<String, dynamic>? anterior,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final perfil = _banco.collection('usuarios').doc(uid);
    final dados = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => FormularioDiario(perfil: perfil, anterior: anterior),
    );
    if (dados == null || !mounted || _auth.currentUser?.uid != uid) return;
    final diario = perfil.collection('diario');
    try {
      if (docId == null) {
        await diario.add({
          ...dados,
          'data_registro': FieldValue.serverTimestamp(),
        });
      } else {
        await diario.doc(docId).update({
          ...dados,
          'data_edicao': FieldValue.serverTimestamp(),
        });
      }
      _aviso(uid, 'Registro salvo.', verdeAviso);
    } on FirebaseException {
      _aviso(uid, 'Não foi possível salvar o registro.', vermelhoAviso);
    }
  }

  void _aviso(String uid, String texto, Color cor) {
    if (!mounted || _auth.currentUser?.uid != uid) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(AvisoSaude(content: Text(texto), backgroundColor: cor));
  }

  Future<void> _excluirRegistro(String docId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      await _banco
          .collection('usuarios')
          .doc(uid)
          .collection('diario')
          .doc(docId)
          .delete();
      _aviso(uid, 'Registro excluído.', vermelhoAviso);
    } on FirebaseException {
      _aviso(uid, 'Não foi possível excluir o registro.', vermelhoAviso);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: azulPrincipal,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Meu Diário",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: user == null
          ? const Center(child: Text("Usuário não autenticado."))
          : StreamBuilder<QuerySnapshot>(
              stream: _banco
                  .collection('usuarios')
                  .doc(user.uid)
                  .collection('diario')
                  .orderBy('data_registro', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Não foi possível carregar suas anotações.'),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Text(
                      "Nenhum registro encontrado.",
                      style: TextStyle(
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF0F172A),
                      ),
                    ),
                  );
                }

                final registros = snapshot.data!.docs;
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                  itemCount: registros.length,
                  itemBuilder: (context, index) {
                    final doc = registros[index];
                    final data = leituraDoDiario(
                      doc.data() as Map<String, dynamic>,
                    );
                    final registro = data['data_registro'];
                    String dataExibida = 'Data indisponível';
                    if (registro is Timestamp) {
                      final dataLocal = registro.toDate().toLocal();
                      final dia = MaterialLocalizations.of(
                        context,
                      ).formatCompactDate(dataLocal);
                      final hora = TimeOfDay.fromDateTime(
                        dataLocal,
                      ).format(context);
                      dataExibida = '$dia às $hora';
                    } else if (doc.metadata.hasPendingWrites) {
                      dataExibida = 'Aguardando sincronização';
                    }

                    return _CartaoDoRegistro(
                      dados: data,
                      dataExibida: dataExibida,
                      editar: () =>
                          _abrirFormulario(docId: doc.id, anterior: data),
                      excluir: () => _excluirRegistro(doc.id),
                    );
                  },
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormulario(),
        backgroundColor: azulPrincipal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          "Novo Registro",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _CartaoDoRegistro extends StatelessWidget {
  const _CartaoDoRegistro({
    required this.dados,
    required this.dataExibida,
    required this.editar,
    required this.excluir,
  });

  final Map<String, dynamic> dados;
  final String dataExibida;
  final VoidCallback editar;
  final VoidCallback excluir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final nota = dados['anotacao']?.toString() ?? '';
    final glicemia = dados['glicemiaMgDl'];
    final sistolica = dados['pressaoSistolica'];
    final diastolica = dados['pressaoDiastolica'];
    final medidas = [
      if (glicemia != null)
        _Medicao(
          rotulo: 'Glicemia',
          valor: medidaDoDiario(glicemia),
          unidade: 'mg/dL',
        ),
      if (sistolica != null && diastolica != null)
        _Medicao(
          rotulo: 'Pressão arterial',
          valor: '$sistolica/$diastolica',
          unidade: 'mmHg',
        ),
    ];
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: tema.brightness == Brightness.dark
          ? const Color(0xFF1E293B)
          : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.article_outlined, color: cores.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    dataExibida,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: cores.onSurfaceVariant,
                    ),
                  ),
                ),
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Opções do registro',
                  icon: const Icon(Icons.more_vert),
                  onSelected: (acao) => acao(),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: editar, child: const Text('Editar')),
                    PopupMenuItem(
                      value: excluir,
                      child: Text(
                        'Excluir',
                        style: TextStyle(color: cores.error),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (medidas.isNotEmpty)
              LayoutBuilder(
                builder: (context, area) {
                  const espaco = 8.0;
                  final minima =
                      140 * MediaQuery.textScalerOf(context).scale(16) / 16;
                  final metade = (area.maxWidth - espaco) / 2;
                  final largura = medidas.length == 2 && metade >= minima
                      ? metade
                      : area.maxWidth;
                  return Wrap(
                    spacing: espaco,
                    runSpacing: espaco,
                    children: [
                      for (final medida in medidas)
                        SizedBox(width: largura, child: medida),
                    ],
                  );
                },
              ),
            if (nota.isNotEmpty) ...[
              if (medidas.isNotEmpty) const SizedBox(height: 12),
              Text(
                nota,
                style: tema.textTheme.bodyLarge?.copyWith(height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Medicao extends StatelessWidget {
  const _Medicao({
    required this.rotulo,
    required this.valor,
    required this.unidade,
  });
  final String rotulo;
  final String valor;
  final String unidade;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tema.colorScheme.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rotulo,
                style: tema.textTheme.labelLarge?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  text: valor,
                  children: [
                    TextSpan(
                      text: ' $unidade',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                style: tema.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
