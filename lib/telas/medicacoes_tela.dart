import '../componentes/foto_do_cadastro.dart';
import '../componentes/formulario_saude.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';

class MedicacoesTela extends StatefulWidget {
  const MedicacoesTela({super.key, this.auth, this.banco});
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  State<MedicacoesTela> createState() => _MedicacoesTelaState();
}

class _MedicacoesTelaState extends State<MedicacoesTela> {
  late final _auth = widget.auth ?? FirebaseAuth.instance;
  late final _banco = widget.banco ?? FirebaseFirestore.instance;
  final Color azulPrincipal = const Color(0xFF1E5EFE);
  static bool _tutorialExibido = false;
  final Set<String> _baixasEmCurso = {};

  final TextEditingController _nomeController = TextEditingController();
  final TextEditingController _dosagemController = TextEditingController();
  final TextEditingController _estoqueController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _fotoBase64Temp = '';

  @override
  void initState() {
    super.initState();
    if (!_tutorialExibido) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mostrarPopupTutorial();
        _tutorialExibido = true;
      });
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _dosagemController.dispose();
    _estoqueController.dispose();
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
            Icon(Icons.local_pharmacy, color: azulPrincipal),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Minhas Medicações',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Cadastre aqui seus medicamentos de uso contínuo, a dosagem e a quantidade restante na caixa.\n\n'
          'Você também pode tirar uma foto da caixa do remédio ou da receita médica para consultar rapidamente quando estiver na farmácia!',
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

  void _abrirFormulario({
    String? docId,
    String? nomeAtual,
    String? dosagemAtual,
    int? estoqueAtual,
    String? fotoAtual,
  }) {
    final conta = _auth.currentUser?.uid;
    if (conta == null) return;
    _nomeController.text = nomeAtual ?? '';
    _dosagemController.text = dosagemAtual ?? '';
    _estoqueController.text = estoqueAtual != null
        ? estoqueAtual.toString()
        : '';
    _fotoBase64Temp = fotoAtual ?? '';
    bool salvando = false;

    bool isDark = Theme.of(context).brightness == Brightness.dark;

    var preparandoFoto = false;
    String? erroDoNome;
    String? erroDoEstoque;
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
                  docId == null
                      ? 'Cadastrar Medicamento'
                      : 'Editar Medicamento',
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
                    labelText: 'Nome do Medicamento',
                    hintText: 'Ex: Sinvastatina / Losartana',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _dosagemController,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: InputDecoration(
                    labelText: 'Dosagem e Frequência',
                    hintText: 'Ex: 20mg • 1 comprimido à noite',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _estoqueController,
                  onChanged: (_) {
                    if (erroDoEstoque != null) {
                      setStateModal(() => erroDoEstoque = null);
                    }
                  },
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: InputDecoration(
                    errorText: erroDoEstoque,
                    labelText: 'Quantidade em estoque (comprimidos)',
                    hintText: 'Ex: 30',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Foto da Caixa ou Receita Médica (Opcional):',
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
                  onPressed: salvando || preparandoFoto
                      ? null
                      : () async {
                          final estoque = _estoqueController.text.trim();
                          setStateModal(() {
                            erroDoNome = _nomeController.text.trim().isEmpty
                                ? 'Informe o nome.'
                                : null;
                            erroDoEstoque =
                                estoque.isNotEmpty &&
                                    (int.tryParse(estoque) ?? -1) < 0
                                ? 'Informe uma quantidade inteira a partir de zero.'
                                : null;
                            salvando =
                                erroDoNome == null && erroDoEstoque == null;
                          });
                          if (!salvando) return;
                          FocusScope.of(modalContext).unfocus();
                          try {
                            await _salvarMedicacao(
                              modalContext,
                              conta,
                              docId,
                              estoqueAtual,
                            );
                          } finally {
                            if (context.mounted) {
                              setStateModal(() => salvando = false);
                            }
                          }
                        },
                  child: Text(
                    docId == null
                        ? 'Salvar Medicamento'
                        : 'Atualizar Medicamento',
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
    );
  }

  Future<void> _salvarMedicacao(
    BuildContext folha,
    String conta,
    String? docId,
    int? estoqueOriginal,
  ) async {
    final nome = _nomeController.text.trim();
    final textoEstoque = _estoqueController.text.trim();
    final estoque = textoEstoque.isEmpty ? 0 : int.tryParse(textoEstoque);
    if (nome.isEmpty || estoque == null || estoque < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text(
            'Informe um nome e uma quantidade inteira a partir de zero.',
          ),
        ),
      );
      return;
    }
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != conta) {
      return;
    }
    final banco = _banco;
    final colecao = banco
        .collection('usuarios')
        .doc(uid)
        .collection('medicacoes');
    final dados = <String, dynamic>{
      'nome': nome,
      'dosagem': _dosagemController.text.trim().isEmpty
          ? 'Uso contínuo'
          : _dosagemController.text.trim(),
      'fotoBase64': _fotoBase64Temp,
      'atualizadoEm': FieldValue.serverTimestamp(),
    };
    try {
      final Future<void> gravacao;
      if (docId == null) {
        gravacao = colecao.doc().set({
          ...dados,
          'estoque': estoque,
          'criadoEm': FieldValue.serverTimestamp(),
        });
      } else if (estoque == estoqueOriginal) {
        // Preserva baixas concorrentes quando a pessoa alterou apenas os outros campos.
        gravacao = colecao.doc(docId).update(dados);
      } else {
        final ref = colecao.doc(docId);
        final salvo = await banco.runTransaction<bool>((tx) async {
          final atual = (await tx.get(ref)).data();
          if (atual == null || (atual['estoque'] ?? 0) != estoqueOriginal) {
            return false;
          }
          tx.update(ref, {...dados, 'estoque': estoque});
          return true;
        });
        if (!salvo) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const AvisoSaude(
                backgroundColor: ambarAviso,
                content: Text(
                  'O estoque mudou. Reabra a medicação para conferir o saldo.',
                ),
              ),
            );
          }
          return;
        }
        gravacao = Future<void>.value();
      }
      // Escritas locais podem aguardar a conexão depois que o editor fecha.
      if (folha.mounted && ModalRoute.of(folha)?.isCurrent == true) {
        Navigator.pop(folha);
      }
      await gravacao;
      if (mounted && _auth.currentUser?.uid == uid) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const AvisoSaude(content: Text('Medicamento salvo.')));
      }
    } on FirebaseException {
      if (!mounted || _auth.currentUser?.uid != uid) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text(
            'Não foi possível salvar a medicação. Confira a conexão e o tamanho da foto.',
          ),
        ),
      );
    }
  }

  Future<void> _consumirUmComprimido(String docId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || !_baixasEmCurso.add(docId)) {
      return;
    }
    final banco = _banco;
    final ref = banco
        .collection('usuarios')
        .doc(uid)
        .collection('medicacoes')
        .doc(docId);
    try {
      final baixou = await banco.runTransaction<bool>((transacao) async {
        final dados = (await transacao.get(ref)).data();
        final estoque = dados?['estoque'];
        if (estoque is! int || estoque <= 0) {
          return false;
        }
        transacao.update(ref, {'estoque': estoque - 1});
        return true;
      });
      if (!mounted) {
        return;
      }
      if (baixou) {
        HapticFeedback.lightImpact();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const AvisoSaude(
            backgroundColor: ambarAviso,
            content: Text('Nenhuma unidade disponível para descontar.'),
          ),
        );
      }
    } on FirebaseException {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text(
            'Não foi possível atualizar o estoque. Verifique a conexão.',
          ),
        ),
      );
    } finally {
      _baixasEmCurso.remove(docId);
    }
  }

  Future<void> _excluirMedicacao(String docId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      await _banco
          .collection('usuarios')
          .doc(uid)
          .collection('medicacoes')
          .doc(docId)
          .delete();
      if (!mounted || _auth.currentUser?.uid != uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text('Medicamento excluído.'),
        ),
      );
    } on FirebaseException {
      if (!mounted || _auth.currentUser?.uid != uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const AvisoSaude(
          backgroundColor: vermelhoAviso,
          content: Text('Não foi possível excluir o medicamento.'),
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
          'Minhas Medicações',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: user == null
          ? const Center(
              child: Text('Faça login para gerenciar suas medicações.'),
            )
          : StreamBuilder<QuerySnapshot>(
              stream: _banco
                  .collection('usuarios')
                  .doc(user.uid)
                  .collection('medicacoes')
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
                        'Nenhum medicamento cadastrado ainda.\nToque em "Nova Medicação" para adicionar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color: isDark ? Colors.white70 : Colors.grey[600],
                        ),
                      ),
                    ),
                  );
                }

                final docs = snapshot.data!.docs;
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final String nome = (data['nome'] ?? '').toString();
                    final String dosagem = (data['dosagem'] ?? '').toString();
                    final int estoque = (data['estoque'] ?? 0) as int;
                    final String fotoBase64 = (data['fotoBase64'] ?? '')
                        .toString();
                    final bool estoqueBaixo = estoque <= 5;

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
                                    radius: 26,
                                    backgroundColor: azulPrincipal.withValues(
                                      alpha: 0.12,
                                    ),
                                    child: Icon(
                                      Icons.medication,
                                      color: azulPrincipal,
                                      size: 28,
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
                                          fontSize: 17,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : const Color(0xFF0F172A),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        dosagem,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.grey[700],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: estoqueBaixo
                                                  ? Colors.red.withValues(
                                                      alpha: 0.15,
                                                    )
                                                  : Colors.green.withValues(
                                                      alpha: 0.15,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              estoqueBaixo
                                                  ? '⚠️ Restam $estoque un.'
                                                  : 'Estoque: $estoque un.',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: estoqueBaixo
                                                    ? Colors.redAccent
                                                    : Colors.green,
                                              ),
                                            ),
                                          ),
                                          TextButton.icon(
                                            onPressed: estoque > 0
                                                ? () => _consumirUmComprimido(
                                                    doc.id,
                                                  )
                                                : null,
                                            icon: const Icon(
                                              Icons.remove_circle_outline,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              '-1 dose',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                          ),
                                        ],
                                      ),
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
                                        dosagemAtual: dosagem,
                                        estoqueAtual: estoque,
                                        fotoAtual: fotoBase64,
                                      );
                                    } else if (valor == 'excluir') {
                                      _excluirMedicacao(doc.id);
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
                                  onPressed: () =>
                                      abrirFoto(context, miniaturaBytes, nome),
                                  icon: Icon(
                                    Icons.zoom_in,
                                    color: azulPrincipal,
                                    size: 20,
                                  ),
                                  label: Text(
                                    'Ver Foto da Caixa / Receita em Tela Cheia',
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
          'Nova Medicação',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
