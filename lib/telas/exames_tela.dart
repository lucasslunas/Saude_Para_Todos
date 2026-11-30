import 'dart:async';
import 'dart:convert';
import 'package:saude_para_todos/util/data_do_exame.dart';
import 'package:saude_para_todos/util/item_da_agenda.dart';
import 'dart:typed_data';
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
          resultadoAtual: d['resultado']?.toString(),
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
    _resultadoController.dispose();
    super.dispose();
  }

  void _mostrarPopupTutorial() {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.biotech, color: azulPrincipal),
            const SizedBox(width: 10),
            Text(
              'Exames e Consultas',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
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

  Future<void> _capturarImagem(
    ImageSource origem,
    StateSetter setStateModal,
  ) async {
    try {
      final XFile? imagem = await _picker.pickImage(
        source: origem,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 65,
      );

      if (imagem != null) {
        final Uint8List bytes = await imagem.readAsBytes();
        setStateModal(() {
          _fotoBase64Temp = base64Encode(bytes);
        });
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível acessar a câmera ou galeria.'),
        ),
      );
    }
  }

  void _visualizarFotoTelaCheia(String base64Str, String tituloExame) {
    try {
      final Uint8List bytes = base64Decode(base64Str);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              iconTheme: const IconThemeData(color: Colors.white),
              title: Text(
                tituloExame,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            body: Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      );
    } catch (_) {}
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
    _resultadoController.text = resultadoAtual ?? '';
    _fotoBase64Temp = fotoAtual ?? '';

    bool isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (context, setStateModal) {
            Uint8List? bytesPreview;
            if (_fotoBase64Temp.isNotEmpty) {
              try {
                bytesPreview = base64Decode(_fotoBase64Temp);
              } catch (_) {}
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(modalContext).viewInsets.bottom,
                  left: 20,
                  right: 20,
                  top: 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        docId == null
                            ? 'Agendar Exame / Consulta'
                            : 'Editar Exame',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: _nomeController,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Nome do Exame ou Consulta',
                          hintText: 'Ex: Hemograma Completo / Cardiologista',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _localController,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Local ou médico (opcional)',
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          hintText: 'Ex.: Laboratório Central',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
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
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Data e Horário (Toque para escolher)',
                          hintText: 'Selecionar no calendário',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          suffixIcon: IconButton(
                            icon: Icon(
                              Icons.calendar_month,
                              color: azulPrincipal,
                            ),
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
                            DropdownMenuItem(
                              value: o.key,
                              child: Text(o.value),
                            ),
                        ],
                        onChanged: (v) =>
                            setStateModal(() => antecedencia = v ?? -1),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _resultadoController,
                        maxLines: 2,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Preparo ou Resultado',
                          hintText:
                              'Ex: Jejum de 12h / Colesterol Total: 185 mg/dL',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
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
                              onPressed: () => _capturarImagem(
                                ImageSource.camera,
                                setStateModal,
                              ),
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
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
                              onPressed: () => _capturarImagem(
                                ImageSource.gallery,
                                setStateModal,
                              ),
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                side: BorderSide(color: azulPrincipal),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (bytesPreview != null) ...[
                        const SizedBox(height: 12),
                        Stack(
                          alignment: Alignment.topRight,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.memory(
                                bytesPreview,
                                height: 150,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                              ),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.white,
                              ),
                              onPressed: () {
                                setStateModal(() {
                                  _fotoBase64Temp = '';
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: azulPrincipal,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          onPressed: () => _salvarExame(
                            modalContext,
                            uid,
                            antecedencia,
                            docId: docId,
                          ),
                          child: Text(
                            docId == null
                                ? 'Salvar Agendamento'
                                : 'Atualizar Exame',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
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
        const SnackBar(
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
      'resultado': _resultadoController.text.trim(),
      'fotoBase64': _fotoBase64Temp,
      'atualizadoEm': FieldValue.serverTimestamp(),
    };
    final exames = _banco.collection('usuarios').doc(uid).collection('exames');
    final gravacao = docId == null
        ? exames.doc().set({...dados, 'criadoEm': FieldValue.serverTimestamp()})
        : exames.doc(docId).update(dados);
    final auth = _auth;
    unawaited(
      gravacao.catchError((Object erro) {
        if (mensagens.mounted && auth.currentUser?.uid == uid) {
          mensagens.showSnackBar(
            const SnackBar(
              content: Text(
                'O exame não foi salvo. Confira o acesso e o tamanho da foto.',
              ),
            ),
          );
        }
      }),
    );
    Navigator.pop(folha);
  }

  Future<void> _excluirExame(String docId) async {
    final user = _auth.currentUser;
    if (user != null) {
      await _banco
          .collection('usuarios')
          .doc(user.uid)
          .collection('exames')
          .doc(docId)
          .delete();

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Exame removido com sucesso.')),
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
                    final String resultado = (data['resultado'] ?? '')
                        .toString();
                    final String fotoBase64 = (data['fotoBase64'] ?? '')
                        .toString();

                    Uint8List? miniaturaBytes;
                    if (fotoBase64.isNotEmpty) {
                      try {
                        miniaturaBytes = base64Decode(fotoBase64);
                      } catch (_) {}
                    }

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
                                    onTap: () => _visualizarFotoTelaCheia(
                                      fotoBase64,
                                      nome,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.memory(
                                        miniaturaBytes,
                                        width: 56,
                                        height: 56,
                                        fit: BoxFit.cover,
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
                                      if (resultado.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Obs: $resultado',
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
                            if (miniaturaBytes != null) ...[
                              const Divider(height: 18),
                              SizedBox(
                                width: double.infinity,
                                child: TextButton.icon(
                                  onPressed: () => _visualizarFotoTelaCheia(
                                    fotoBase64,
                                    nome,
                                  ),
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
