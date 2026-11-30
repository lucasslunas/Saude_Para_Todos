import '../componentes/foto_do_cadastro.dart';
import '../componentes/formulario_saude.dart';
import 'dart:async';
import 'package:saude_para_todos/util/data_do_exame.dart';
import 'package:saude_para_todos/util/item_da_agenda.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';

class ExamesTela extends StatefulWidget {
  const ExamesTela({
    super.key,
    this.diaParaNovo,
    this.exameInicial,
    this.auth,
    this.banco,
  });
  final DateTime? diaParaNovo;
  final QueryDocumentSnapshot<Map<String, dynamic>>? exameInicial;
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  State<ExamesTela> createState() => _ExamesTelaState();
}

class _ExamesTelaState extends State<ExamesTela> {
  final Color azulPrincipal = const Color(0xFF1E5EFE);

  late final _auth = widget.auth ?? FirebaseAuth.instance;
  late final _banco = widget.banco ?? FirebaseFirestore.instance;
  static bool _tutorialExibido = false;

  final TextEditingController _nomeController = TextEditingController();
  final TextEditingController _localController = TextEditingController();
  final TextEditingController _dataController = TextEditingController();
  final _preparoController = TextEditingController();
  final TextEditingController _resultadoController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _fotoBase64Temp = '';

  @override
  void initState() {
    super.initState();
    if (widget.diaParaNovo != null || widget.exameInicial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        final doc = widget.exameInicial;
        if (doc != null &&
            doc.reference.parent.parent?.id != _auth.currentUser?.uid) {
          Navigator.of(context).maybePop();
          return;
        }
        final d = doc?.data() ?? {};
        _abrirFormulario(
          docId: doc?.id,
          nomeAtual: d['nome']?.toString(),
          localAtual: d['local']?.toString(),
          preparoAtual: d['preparo']?.toString(),
          resultadoAtual: d['resultadoExame']?.toString(),
          observacaoAnterior: d['resultado']?.toString(),
          fotoAtual: d['fotoBase64']?.toString(),
          avisoAtual: d['antecedenciaMin'],
          dataAtual: doc == null
              ? diaBrasileiro(widget.diaParaNovo!)
              : d['data']?.toString(),
          voltarAoCalendario: true,
        );
      });
    } else if (!_tutorialExibido) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mostrarPopupTutorial();
        _tutorialExibido = true;
      });
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _localController.dispose();
    _dataController.dispose();
    _preparoController.dispose();
    _resultadoController.dispose();
    super.dispose();
  }

  void _mostrarPopupTutorial() {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.biotech, color: azulPrincipal),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Exames e Consultas',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Aqui você agenda seus exames laboratoriais e consultas médicas.\n\n'
          'Você pode anexar uma foto do pedido médico ou do resultado do exame e consultar seus compromissos diretamente no Calendário!',
          style: TextStyle(
            color: isDark ? Colors.white70 : Colors.black87,
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: azulPrincipal,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendi!'),
          ),
        ],
      ),
    );
  }

  Future<void> _selecionarDataHora(BuildContext modalContext) async {
    final DateTime agora = DateTime.now();
    final lida = dataDoExame(_dataController.text) ?? agora;
    final primeira = DateTime(agora.year - 1);
    final ultima = DateTime(agora.year + 2, 12, 31);
    final inicio = lida.isBefore(primeira)
        ? primeira
        : lida.isAfter(ultima)
        ? ultima
        : lida;
    final minutoAnterior = minutoDoExame(_dataController.text);
    final DateTime? dataEscolhida = await showDatePicker(
      context: modalContext,
      initialDate: inicio,
      firstDate: DateTime(agora.year - 1),
      lastDate: DateTime(agora.year + 2, 12, 31),
    );

    if (dataEscolhida == null) {
      return;
    }

    if (!modalContext.mounted) {
      return;
    }

    final TimeOfDay? horaEscolhida = await showTimePicker(
      context: modalContext,
      initialTime: minutoAnterior == null
          ? TimeOfDay.now()
          : TimeOfDay(hour: minutoAnterior ~/ 60, minute: minutoAnterior % 60),
    );

    if (!modalContext.mounted) {
      return;
    }
    final String dia = dataEscolhida.day.toString().padLeft(2, '0');
    final String mes = dataEscolhida.month.toString().padLeft(2, '0');
    final String ano = dataEscolhida.year.toString();

    if (horaEscolhida != null) {
      final String hora = horaEscolhida.hour.toString().padLeft(2, '0');
      final String min = horaEscolhida.minute.toString().padLeft(2, '0');
      _dataController.text = '$dia/$mes/$ano às $hora:$min';
    } else {
      _dataController.text = '$dia/$mes/$ano';
    }
  }

  void _abrirFormulario({
    String? docId,
    String? nomeAtual,
    String? localAtual,
    String? dataAtual,
    String? resultadoAtual,
    String? preparoAtual,
    String? observacaoAnterior,
    String? fotoAtual,
    Object? avisoAtual,
    bool voltarAoCalendario = false,
  }) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return;
    }
    var antecedencia = avisoDaAgenda(avisoAtual, 0);
    _nomeController.text = nomeAtual ?? '';
    _localController.text = localDoExame(localAtual);
    _dataController.text = dataAtual == 'Data a definir' ? '' : dataAtual ?? '';
    _preparoController.text = preparoAtual ?? '';
    _resultadoController.text = resultadoAtual ?? '';
    _fotoBase64Temp = fotoAtual ?? '';

    bool isDark = Theme.of(context).brightness == Brightness.dark;

    var preparandoFoto = false;
    String? erroDoNome;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (context, setStateModal) {
            Future<void> anexar(ImageSource origem) async {
              if (preparandoFoto) return;
              setStateModal(() => preparandoFoto = true);
              try {
                final foto = await escolherFoto(modalContext, _picker, origem);
                if (foto != null &&
                    context.mounted &&
                    ModalRoute.of(context)?.isCurrent == true) {
                  setStateModal(() => _fotoBase64Temp = foto);
                }
              } finally {
                if (context.mounted) {
                  setStateModal(() => preparandoFoto = false);
                }
              }
            }

            final bytesPreview = bytesDaFoto(_fotoBase64Temp);

            return FolhaFormulario(
              campos: [
                Text(
                  docId == null ? 'Agendar Exame / Consulta' : 'Editar Exame',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: _nomeController,
                  onChanged: (_) {
                    if (erroDoNome != null) {
                      setStateModal(() => erroDoNome = null);
                    }
                  },
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: InputDecoration(
                    errorText: erroDoNome,
                    labelText: 'Nome do Exame ou Consulta',
                    hintText: 'Ex: Hemograma Completo / Cardiologista',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _localController,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: InputDecoration(
                    labelText: 'Local ou médico (opcional)',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: 'Ex.: Laboratório Central',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _dataController,
                  readOnly: true,
                  onTap: () => _selecionarDataHora(modalContext),
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: InputDecoration(
                    labelText: 'Data e Horário (Toque para escolher)',
                    hintText: 'Selecionar no calendário',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    suffixIcon: IconButton(
                      icon: Icon(Icons.calendar_month, color: azulPrincipal),
                      onPressed: () => _selecionarDataHora(modalContext),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: antecedencia,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Aviso da agenda',
                    helperText:
                        'Ative os avisos no sino do Calendário. Sem horário, a referência é 09:00.',
                    helperMaxLines: 2,
                  ),
                  items: [
                    for (final o in opcoesDeAviso.entries)
                      DropdownMenuItem(value: o.key, child: Text(o.value)),
                  ],
                  onChanged: (v) => setStateModal(() => antecedencia = v ?? -1),
                ),
                const SizedBox(height: 12),

                if (observacaoAnterior != null &&
                    observacaoAnterior.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Observação do cadastro anterior\n$observacaoAnterior',
                    ),
                  ),
                for (final campo in [
                  (
                    controle: _preparoController,
                    rotulo: 'Preparo ou orientações (opcional)',
                  ),
                  (
                    controle: _resultadoController,
                    rotulo: 'Resultado do exame ou consulta (opcional)',
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: campo.controle,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: campo.rotulo,
                        alignLabelWithHint: true,
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF1E293B)
                            : Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Anexar Foto do Pedido ou Resultado (Opcional):',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: preparandoFoto
                            ? null
                            : () => anexar(ImageSource.camera),
                        icon: Icon(
                          Icons.camera_alt,
                          color: azulPrincipal,
                          size: 20,
                        ),
                        label: Text(
                          'Câmera',
                          style: TextStyle(
                            color: isDark ? Colors.white : azulPrincipal,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: azulPrincipal),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: preparandoFoto
                            ? null
                            : () => anexar(ImageSource.gallery),
                        icon: Icon(
                          Icons.photo_library,
                          color: azulPrincipal,
                          size: 20,
                        ),
                        label: Text(
                          'Galeria',
                          style: TextStyle(
                            color: isDark ? Colors.white : azulPrincipal,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: azulPrincipal),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (preparandoFoto)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Preparando foto',
                  ),
                if (bytesPreview != null) ...[
                  const SizedBox(height: 12),
                  PreviaDaFoto(
                    bytes: bytesPreview,
                    titulo: _nomeController.text.trim().isEmpty
                        ? 'Foto anexada'
                        : _nomeController.text.trim(),
                    remover: () => setStateModal(() => _fotoBase64Temp = ''),
                  ),
                ],
              ],
              acao: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: azulPrincipal,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  onPressed: preparandoFoto
                      ? null
                      : () {
                          if (_nomeController.text.trim().isEmpty) {
                            setStateModal(
                              () => erroDoNome =
                                  'Informe o nome do exame ou da consulta.',
                            );
                            return;
                          }
                          _salvarExame(
                            modalContext,
                            uid,
                            antecedencia,
                            docId: docId,
                          );
                        },
                  child: Text(
                    docId == null ? 'Salvar Agendamento' : 'Atualizar Exame',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      if (voltarAoCalendario &&
          mounted &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    });
  }

  void _salvarExame(
    BuildContext folha,
    String uid,
    int antecedencia, {
    String? docId,
  }) {
    if (ModalRoute.of(folha)?.isCurrent != true ||
        _auth.currentUser?.uid != uid) {
      return;
    }
    final mensagens = ScaffoldMessenger.of(context);
    final nome = _nomeController.text.trim();
    if (nome.isEmpty) {
      mensagens.showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text('Informe o nome do exame ou da consulta.'),
        ),
      );
      return;
    }
    final dados = <String, dynamic>{
      'nome': nome,
      'local': localDoExame(_localController.text),
      'data': _dataController.text.trim(),
      'antecedenciaMin': antecedencia,
      'preparo': _preparoController.text.trim(),
      'resultadoExame': _resultadoController.text.trim(),
      'fotoBase64': _fotoBase64Temp,
      'atualizadoEm': FieldValue.serverTimestamp(),
    };
    final exames = _banco.collection('usuarios').doc(uid).collection('exames');
    final gravacao = docId == null
        ? exames.doc().set({
            ...dados,
            'concluido': false,
            'criadoEm': FieldValue.serverTimestamp(),
          })
        : exames.doc(docId).update(dados);
    final auth = _auth;
    unawaited(
      gravacao.then<void>(
        (_) {
          if (mensagens.mounted && auth.currentUser?.uid == uid) {
            mensagens
              ..hideCurrentSnackBar()
              ..showSnackBar(const AvisoSaude(content: Text('Exame salvo.')));
          }
        },
        onError: (Object erro) {
          if (mensagens.mounted && auth.currentUser?.uid == uid) {
            mensagens.showSnackBar(
              const AvisoSaude(
                backgroundColor: vermelhoAviso,
                content: Text(
                  'O exame não foi salvo. Confira o acesso e o tamanho da foto.',
                ),
              ),
            );
          }
        },
      ),
    );
    FocusScope.of(folha).unfocus();
    Navigator.pop(folha);
  }

  Future<void> _confirmarExame(String id, bool realizado) =>
      _alterarExame(id, realizado: realizado);

  Future<void> _excluirExame(String id) => _alterarExame(id);

  Future<void> _alterarExame(String id, {bool? realizado}) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final ref = _banco
        .collection('usuarios')
        .doc(uid)
        .collection('exames')
        .doc(id);
    try {
      if (realizado == null) {
        await ref.delete();
      } else {
        await ref.update({'concluido': realizado});
      }
      if (!mounted || _auth.currentUser?.uid != uid) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AvisoSaude(
            backgroundColor: realizado == null
                ? vermelhoAviso
                : realizado
                ? verdeAviso
                : ambarAviso,
            content: Text(
              realizado == null
                  ? 'Exame excluído.'
                  : realizado
                  ? 'Realização confirmada.'
                  : 'Confirmação desfeita.',
            ),
          ),
        );
    } on FirebaseException {
      if (!mounted || _auth.currentUser?.uid != uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text('Não foi possível atualizar o exame.'),
        ),
      );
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
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Exames e Consultas',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: user == null
          ? const Center(child: Text('Faça login para continuar.'))
          : StreamBuilder<QuerySnapshot>(
              stream: _banco
                  .collection('usuarios')
                  .doc(user.uid)
                  .collection('exames')
                  .orderBy('criadoEm', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: CircularProgressIndicator(color: azulPrincipal),
                  );
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Text(
                        'Nenhum exame ou consulta agendado.\nToque em "Novo Exame" para registrar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color: isDark ? Colors.white70 : Colors.grey[600],
                        ),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: snapshot.data!.docs.length,
                  itemBuilder: (context, index) {
                    final doc = snapshot.data!.docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final String nome = (data['nome'] ?? '').toString();
                    final String dataHora = (data['data'] ?? '').toString();
                    final String local = localDoExame(data['local']);
                    final realizado = data['concluido'] == true;
                    final preparo = (data['preparo'] ?? '').toString();
                    final anterior = (data['resultado'] ?? '').toString();
                    final String resultado = (data['resultadoExame'] ?? '')
                        .toString();
                    final String fotoBase64 = (data['fotoBase64'] ?? '')
                        .toString();

                    final miniaturaBytes = bytesDaFoto(fotoBase64);

                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 12),
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (miniaturaBytes != null)
                                  GestureDetector(
                                    onTap: () => abrirFoto(
                                      context,
                                      miniaturaBytes,
                                      nome,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.memory(
                                        miniaturaBytes,
                                        width: 56,
                                        height: 56,
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  )
                                else
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: azulPrincipal.withValues(
                                      alpha: 0.15,
                                    ),
                                    child: Icon(
                                      Icons.biotech,
                                      color: azulPrincipal,
                                    ),
                                  ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        nome,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        [
                                              dataHora.isEmpty
                                                  ? 'Sem data'
                                                  : dataHora,
                                              local,
                                            ]
                                            .where((p) => p.isNotEmpty)
                                            .join(' • '),
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black54,
                                        ),
                                      ),
                                      if (anterior.isNotEmpty)
                                        Text('Observação anterior · $anterior'),
                                      if (preparo.isNotEmpty)
                                        Text('Preparo · $preparo'),
                                      if (resultado.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Resultado · $resultado',
                                          style: const TextStyle(
                                            color: Colors.green,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  icon: Icon(
                                    Icons.more_vert,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black87,
                                  ),
                                  color: isDark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                  onSelected: (valor) {
                                    if (valor == 'editar') {
                                      _abrirFormulario(
                                        docId: doc.id,
                                        nomeAtual: nome,
                                        localAtual: local,
                                        avisoAtual: data['antecedenciaMin'],
                                        dataAtual: dataHora,
                                        preparoAtual: preparo,
                                        observacaoAnterior: anterior,
                                        resultadoAtual: resultado,
                                        fotoAtual: fotoBase64,
                                      );
                                    } else if (valor == 'excluir') {
                                      _excluirExame(doc.id);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    PopupMenuItem(
                                      value: 'editar',
                                      child: Text(
                                        'Editar',
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black,
                                        ),
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'excluir',
                                      child: Text(
                                        'Excluir',
                                        style: TextStyle(
                                          color: Colors.red,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: realizado
                                    ? (isDark
                                          ? const Color(0xFF90D8A4)
                                          : verdeAviso)
                                    : null,
                              ),
                              onPressed: () =>
                                  _confirmarExame(doc.id, !realizado),
                              icon: Icon(
                                realizado
                                    ? Icons.check_circle
                                    : Icons.check_circle_outline,
                              ),
                              label: Text(
                                realizado
                                    ? 'Realizado · Desfazer'
                                    : 'Confirmar realização',
                              ),
                            ),
                            if (miniaturaBytes != null) ...[
                              const Divider(height: 18),
                              SizedBox(
                                width: double.infinity,
                                child: TextButton.icon(
                                  onPressed: () =>
                                      abrirFoto(context, miniaturaBytes, nome),
                                  icon: Icon(
                                    Icons.zoom_in,
                                    color: azulPrincipal,
                                    size: 20,
                                  ),
                                  label: Text(
                                    'Ver Pedido Médico / Laudo em Tela Cheia',
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.lightBlueAccent
                                          : azulPrincipal,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: azulPrincipal,
        onPressed: () => _abrirFormulario(),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Novo Exame',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
