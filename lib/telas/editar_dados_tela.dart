import '../componentes/formulario_saude.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../componentes/campos_do_perfil.dart';
import '../util/perfil_de_saude.dart';
import 'package:saude_para_todos/telas/autenticacao_tela.dart';

class EditarDadosTela extends StatefulWidget {
  const EditarDadosTela({super.key, this.auth, this.banco});
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  State<EditarDadosTela> createState() => _EditarDadosTelaState();
}

class _EditarDadosTelaState extends State<EditarDadosTela> {
  final _nomeController = TextEditingController();
  FirebaseAuth get _auth => widget.auth ?? FirebaseAuth.instance;
  FirebaseFirestore get _banco => widget.banco ?? FirebaseFirestore.instance;

  Map<String, dynamic> _original = {};
  String? _uidLido;
  String? _erroLeitura;
  List<String> _condicoes = [];
  DateTime? _nascimento;
  String _avatarSelecionado = 'neutro';
  bool _carregando = true;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  @override
  void dispose() {
    _nomeController.dispose();
    super.dispose();
  }

  Future<void> _carregarDados() async {
    final uid = _auth.currentUser?.uid;
    setState(() {
      _carregando = true;
      _erroLeitura = null;
      _uidLido = null;
    });
    try {
      if (uid == null) {
        throw StateError('Entre na sua conta para editar o perfil.');
      }
      final doc = await _banco.collection('usuarios').doc(uid).get();
      if (!mounted) {
        return;
      }
      if (_auth.currentUser?.uid != uid ||
          (!doc.exists && doc.metadata.isFromCache)) {
        throw StateError('Perfil indisponível neste aparelho.');
      }
      final dados = doc.data() ?? <String, dynamic>{};
      setState(() {
        _uidLido = uid;
        _original = dados;
        _nomeController.text = (dados['nome'] ?? '').toString();
        _condicoes = condicoesDoPerfil(dados);
        _nascimento = nascimentoDoPerfil(dados['dataNascimento']);
        _avatarSelecionado = (dados['avatar_tipo'] ?? 'neutro').toString();
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _erroLeitura = 'Não foi possível carregar o perfil desta conta.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _carregando = false);
      }
    }
  }

  Future<void> _salvar() async {
    final uid = _uidLido;
    if (_salvando || uid == null || _auth.currentUser?.uid != uid) {
      return;
    }
    final nome = _nomeController.text;
    final nascimento = _nascimento;
    final novaData = nascimento == null
        ? null
        : nascimentoParaBanco(nascimento);
    final mudancas = <String, dynamic>{
      if (nome != (_original['nome'] ?? '')) 'nome': nome,
      if (_avatarSelecionado != (_original['avatar_tipo'] ?? 'neutro'))
        'avatar_tipo': _avatarSelecionado,
      if (!listEquals(_condicoes, condicoesDoPerfil(_original)))
        ...camposDasCondicoes(_condicoes),
      if (nascimentoDoPerfil(_original['dataNascimento']) != nascimento)
        'dataNascimento': novaData,
    };
    if (mudancas.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _salvando = true);
    try {
      await _banco
          .collection('usuarios')
          .doc(uid)
          .set(mudancas, SetOptions(merge: true));
      if (mounted && _auth.currentUser?.uid == uid) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const AvisoSaude(content: Text('Perfil atualizado!')));
        Navigator.pop(context);
      }
    } on FirebaseException {
      if (mounted && _auth.currentUser?.uid == uid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const AvisoSaude(
            backgroundColor: vermelhoAviso,
            content: Text('Não foi possível salvar. Tente novamente.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _salvando = false);
      }
    }
  }

  Future<void> _dialogoAlterarSenha(BuildContext formulario) async {
    final senhaController = TextEditingController();
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: formulario,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        title: Text(
          "Nova Senha",
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
        ),
        content: TextField(
          controller: senhaController,
          obscureText: true,
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
          decoration: InputDecoration(
            hintText: "Digite a nova senha",
            hintStyle: TextStyle(
              color: isDark ? Colors.white54 : Colors.black54,
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Cancelar", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await _auth.currentUser?.updatePassword(senhaController.text);

                if (!mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const AvisoSaude(
                    content: Text("Senha alterada com sucesso! 🔒"),
                  ),
                );
              } on FirebaseAuthException {
                if (!mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const AvisoSaude(
                    backgroundColor: vermelhoAviso,
                    content: Text(
                      "Erro: Saia do app, faça login novamente e tente alterar.",
                    ),
                  ),
                );
              }
            },
            child: const Text("Atualizar"),
          ),
        ],
      ),
    );
  }

  Future<void> _dialogoExcluirConta() async {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        title: const Text(
          "Excluir Conta? ⚠️",
          style: TextStyle(color: Colors.red),
        ),
        content: Text(
          "Tem certeza? Isso apagará todos os seus dados e não poderá ser desfeito.",
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Cancelar", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final user = _auth.currentUser;
              if (user != null) {
                try {
                  await _banco.collection('usuarios').doc(user.uid).delete();
                  await user.delete();

                  if (!mounted) return;
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AutenticacaoTela(),
                    ),
                    (Route<dynamic> route) => false,
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const AvisoSaude(
                      backgroundColor: vermelhoAviso,
                      content: Text("Conta excluída."),
                    ),
                  );
                } on FirebaseAuthException {
                  if (!mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const AvisoSaude(
                      backgroundColor: vermelhoAviso,
                      content: Text(
                        "Por segurança, faça login novamente antes de excluir a conta.",
                      ),
                    ),
                  );
                }
              }
            },
            child: const Text(
              "Sim, excluir",
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color corTextoAltoContraste = isDark
        ? Colors.white
        : const Color(0xFF0F172A);

    return FormularioDePerfil(
      margemLateral: 20,
      appBar: AppBar(
        title: const Text(
          "Editar Perfil",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        foregroundColor: isDark ? Colors.white : Colors.black,
        elevation: 0,
      ),
      botao: _carregando || _erroLeitura != null
          ? null
          : ElevatedButton(
              onPressed: _salvando ? null : _salvar,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                _salvando ? 'Salvando…' : 'SALVAR ALTERAÇÕES',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
      corpo: (formulario, botaoEmLinha) => _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erroLeitura != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_erroLeitura!),
                  TextButton(
                    onPressed: _carregarDados,
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            )
          : AbsorbPointer(
              absorbing: _salvando,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Text(
                        "Escolha seu Avatar:",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: corTextoAltoContraste,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 3. Grade com os 3 avatares lado a lado, distribuídos por igual
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _botaoAvatar('neutro', Icons.person, isDark),
                        _botaoAvatar('masculino', Icons.face, isDark),
                        _botaoAvatar('feminino', Icons.face_3, isDark),
                      ],
                    ),
                    const SizedBox(height: 30),

                    // Campos de Texto Adaptados
                    TextField(
                      controller: _nomeController,
                      style: TextStyle(color: corTextoAltoContraste),
                      decoration: InputDecoration(
                        labelText: "Nome",
                        labelStyle: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF1E293B)
                            : Colors.white,
                        border: const OutlineInputBorder(),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    CampoNascimento(
                      valor: _nascimento,
                      onChanged: (data) => setState(() => _nascimento = data),
                    ),
                    const SizedBox(height: 20),
                    CampoCondicoesCronicas(
                      valor: _condicoes,
                      onChanged: (valores) =>
                          setState(() => _condicoes = valores),
                    ),
                    if (botaoEmLinha != null) ...[
                      const SizedBox(height: 30),
                      botaoEmLinha,
                    ],

                    // --- ZONA DE CONFIGURAÇÕES ---
                    const SizedBox(height: 40),
                    Divider(color: isDark ? Colors.white24 : Colors.black26),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        "Segurança da Conta",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: corTextoAltoContraste,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    OutlinedButton.icon(
                      onPressed: () => _dialogoAlterarSenha(formulario),
                      icon: const Icon(Icons.lock_reset, color: Colors.blue),
                      label: const Text(
                        "Alterar Minha Senha",
                        style: TextStyle(
                          color: Colors.blue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        side: const BorderSide(color: Colors.blue),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),

                    OutlinedButton.icon(
                      onPressed: _dialogoExcluirConta,
                      icon: const Icon(Icons.delete_forever, color: Colors.red),
                      label: const Text(
                        "Excluir Conta Permanentemente",
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // 4. Função atualizada para renderizar os 3 tipos corretamente
  Widget _botaoAvatar(String tipo, IconData icone, bool isDark) {
    bool selecionado = _avatarSelecionado == tipo;
    Color corDesabilitada = isDark ? Colors.white38 : Colors.grey;

    String rotulo = "Neutro";
    if (tipo == 'masculino') rotulo = "Masculino";
    if (tipo == 'feminino') rotulo = "Feminino";

    return GestureDetector(
      onTap: () => setState(() => _avatarSelecionado = tipo),
      child: Column(
        children: [
          CircleAvatar(
            radius: 35, // Tamanho sutilmente reduzido para caber os três
            backgroundColor: selecionado
                ? Colors.blue
                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
            child: Icon(
              icone,
              size: 40,
              color: selecionado ? Colors.white : corDesabilitada,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            rotulo,
            style: TextStyle(
              fontWeight: selecionado ? FontWeight.bold : FontWeight.normal,
              color: selecionado ? Colors.blue : corDesabilitada,
            ),
          ),
        ],
      ),
    );
  }
}
