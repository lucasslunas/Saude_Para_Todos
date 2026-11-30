import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import '../componentes/campos_do_perfil.dart';
import '../util/perfil_de_saude.dart';
import '../util/rotina_do_alarme.dart';

class SosTela extends StatelessWidget {
  const SosTela({super.key, this.auth, this.banco});
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  Widget build(BuildContext context) {
    final autenticacao = auth ?? FirebaseAuth.instance;
    return StreamBuilder<User?>(
      stream: autenticacao.authStateChanges(),
      initialData: autenticacao.currentUser,
      builder: (context, snapshot) {
        final uid = snapshot.data?.uid;
        return _FichaSos(
          key: ValueKey(uid),
          uid: uid,
          auth: autenticacao,
          banco: banco ?? FirebaseFirestore.instance,
        );
      },
    );
  }
}

class _FichaSos extends StatefulWidget {
  final String? uid;
  const _FichaSos({
    super.key,
    required this.uid,
    required this.auth,
    required this.banco,
  });
  final FirebaseAuth auth;
  final FirebaseFirestore banco;

  @override
  State<_FichaSos> createState() => _FichaSosState();
}

class _FichaSosState extends State<_FichaSos> {
  final Color azulPrincipal = const Color(0xFF1E5EFE);
  final Color vermelhoSos = const Color(0xFFE11D48);
  final Color verdeWhats = const Color(0xFF16A34A);

  static bool _tutorialExibido = false;

  String _nome = 'Nome não informado';
  List<String> _condicoes = [];
  String get _condicaoPrincipal => _condicoes.firstOrNull ?? 'Não informada';
  DateTime? _nascimento;
  String _tipoSanguineo = 'Não definido';
  String _alergias = 'Nenhuma registrada';
  String _contatoNome = 'Não definido';
  String _contatoTelefone = '';
  bool _podeEditar = false;
  String? _avisoFicha = 'Carregando o cartão médico…';
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _assinaturaFicha;

  bool get _mesmaConta =>
      widget.uid != null && widget.auth.currentUser?.uid == widget.uid;

  final List<String> _opcoesSangue = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
    'Não sei',
  ];

  @override
  void initState() {
    super.initState();
    _carregarFichaMedica();
    if (!_tutorialExibido) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mostrarPopupTutorial();
        }
        _tutorialExibido = true;
      });
    }
  }

  @override
  void dispose() {
    _assinaturaFicha?.cancel();
    super.dispose();
  }

  void _carregarFichaMedica() {
    final uid = widget.uid;
    if (uid == null) {
      _avisoFicha = 'Entre na sua conta para consultar o cartão médico.';
      return;
    }
    _assinaturaFicha = widget.banco
        .collection('usuarios')
        .doc(uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (doc) {
            if (!mounted || !_mesmaConta) {
              return;
            }
            final dados = doc.data() ?? <String, dynamic>{};
            final semFichaLocal = !doc.exists && doc.metadata.isFromCache;
            setState(() {
              _nome = (dados['nome'] ?? 'Nome não informado').toString();
              _condicoes = condicoesDoPerfil(dados);
              _nascimento = nascimentoDoPerfil(dados['dataNascimento']);
              _tipoSanguineo = (dados['tipoSanguineo'] ?? 'Não sei').toString();
              _alergias = (dados['alergias'] ?? 'Nenhuma registrada')
                  .toString();
              _contatoNome = (dados['contatoEmergenciaNome'] ?? 'Não definido')
                  .toString();
              _contatoTelefone = (dados['contatoEmergenciaTel'] ?? '')
                  .toString();
              _podeEditar = !semFichaLocal;
              if (semFichaLocal) {
                _avisoFicha =
                    'A ficha desta conta ainda não está disponível neste aparelho.';
              } else if (doc.metadata.hasPendingWrites) {
                _avisoFicha = 'Alterações aguardando sincronização.';
              } else if (doc.metadata.isFromCache) {
                _avisoFicha =
                    'Exibindo a última ficha disponível neste aparelho.';
              } else {
                _avisoFicha = null;
              }
            });
          },
          onError: (Object erro) {
            if (!mounted || !_mesmaConta) {
              return;
            }
            setState(() {
              _podeEditar = false;
              _avisoFicha = 'Não foi possível atualizar a ficha desta conta.';
            });
          },
        );
  }

  Future<void> _gravarFicha(String uid, Map<String, String> campos) async {
    if (!_mesmaConta || uid != widget.uid) {
      return;
    }
    try {
      await widget.banco
          .collection('usuarios')
          .doc(uid)
          .set(campos, SetOptions(merge: true));
      if (!mounted || !_mesmaConta) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cartão médico atualizado.')),
      );
    } on FirebaseException {
      if (!mounted || !_mesmaConta) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível salvar o cartão médico.'),
        ),
      );
    }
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
            Icon(Icons.emergency_share, color: vermelhoSos),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Emergência e Ficha',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Mantenha o seu Tipo Sanguíneo, Alergias e Contato de Emergência (Anjo) sempre atualizados.\n\n'
          'Os botões abrem o discador ou preparam uma mensagem para seu contato. No WhatsApp, você confere o texto antes de enviar.',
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

  void _editarFichaMedica() {
    if (!_mesmaConta || !_podeEditar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aguarde a ficha desta conta antes de editá-la.'),
        ),
      );
      return;
    }
    final uid = widget.uid!;
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    String sangueTemp = _opcoesSangue.contains(_tipoSanguineo)
        ? _tipoSanguineo
        : 'Não sei';
    final alergiasCtrl = TextEditingController(
      text: _alergias == 'Nenhuma registrada' ? '' : _alergias,
    );
    final contatoNomeCtrl = TextEditingController(
      text: _contatoNome == 'Não definido' ? '' : _contatoNome,
    );
    final contatoTelCtrl = TextEditingController(text: _contatoTelefone);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateModal) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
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
                        'Atualizar Cartão de Emergência',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Tipo Sanguíneo:',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _opcoesSangue.map((tipo) {
                          final selecionado = sangueTemp == tipo;
                          return ChoiceChip(
                            label: Text(tipo),
                            selected: selecionado,
                            selectedColor: vermelhoSos,
                            labelStyle: TextStyle(
                              color: selecionado
                                  ? Colors.white
                                  : (isDark ? Colors.white : Colors.black87),
                              fontWeight: FontWeight.bold,
                            ),
                            onSelected: (_) {
                              setStateModal(() => sangueTemp = tipo);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: alergiasCtrl,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Alergias a medicamentos ou alimentos',
                          hintText: 'Ex: Dipirona, Penicilina, Nenhuma',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: contatoNomeCtrl,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Nome do Contato de Emergência (Anjo)',
                          hintText: 'Ex: Maria (Mãe / Esposa)',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: contatoTelCtrl,
                        keyboardType: TextInputType.phone,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                        decoration: InputDecoration(
                          labelText: 'WhatsApp / Telefone com DDD',
                          hintText: 'Ex: 19999999999',
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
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
                          onPressed: () {
                            FocusScope.of(context).unfocus();

                            final novasAlergias =
                                alergiasCtrl.text.trim().isEmpty
                                ? 'Nenhuma registrada'
                                : alergiasCtrl.text.trim();
                            final novoNomeContato =
                                contatoNomeCtrl.text.trim().isEmpty
                                ? 'Não definido'
                                : contatoNomeCtrl.text.trim();
                            final novoTelContato = contatoTelCtrl.text.trim();

                            if (!mounted || !_mesmaConta || widget.uid != uid) {
                              return;
                            }
                            final campos = {
                              'tipoSanguineo': sangueTemp,
                              'alergias': novasAlergias,
                              'contatoEmergenciaNome': novoNomeContato,
                              'contatoEmergenciaTel': novoTelContato,
                            };
                            Navigator.pop(context);
                            unawaited(_gravarFicha(uid, campos));
                          },
                          child: const Text(
                            'Salvar Ficha Médica',
                            style: TextStyle(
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
    );
  }

  String _formatarNumeroWhatsApp(String telefoneBruto) {
    final apenasDigitos = telefoneBruto.replaceAll(RegExp(r'[^0-9]'), '');
    if (apenasDigitos.isEmpty) {
      return '';
    }
    if (apenasDigitos.startsWith('55') && apenasDigitos.length >= 12) {
      return apenasDigitos;
    }
    return '55$apenasDigitos';
  }

  Future<void> _enviarMensagemWhatsAppAnjo({required bool modoSocorro}) async {
    if (!_mesmaConta || !_podeEditar) {
      return;
    }
    // CORREÇÃO: Esconde o teclado caso o usuário clique direto no WhatsApp após focar num campo de texto
    FocusScope.of(context).unfocus();

    if (_contatoTelefone.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cadastre o telefone com DDD do seu Anjo primeiro!'),
          backgroundColor: Colors.orange,
        ),
      );
      _editarFichaMedica();
      return;
    }

    final String foneWhats = _formatarNumeroWhatsApp(_contatoTelefone);
    if (!RegExp(r'^55[0-9]{10,11}$').hasMatch(foneWhats)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Informe o telefone completo com DDD (ex: 19999999999).',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      _editarFichaMedica();
      return;
    }

    String mensagem = '';

    if (modoSocorro) {
      mensagem =
          '🚨 *ALERTA SOS - SAÚDE PARA TODOS*\n'
          'Olá $_contatoNome, preciso de ajuda agora!\n\n'
          '*Paciente:* $_nome\n'
          '*Condição principal:* $_condicaoPrincipal\n'
          '*Tipo Sanguíneo:* $_tipoSanguineo\n'
          '*Alergias:* $_alergias';
    } else {
      final user = widget.auth.currentUser;
      int tomadosHoje = 0;
      int totalAtivos = 0;
      bool totaisDisponiveis = false;

      if (user != null) {
        try {
          final agora = DateTime.now();
          final String hoje =
              '${agora.year}-${agora.month.toString().padLeft(2, '0')}-${agora.day.toString().padLeft(2, '0')}';
          final snap = await widget.banco
              .collection('usuarios')
              .doc(user.uid)
              .collection('alarmes')
              .get();

          totaisDisponiveis =
              !snap.metadata.isFromCache && !snap.metadata.hasPendingWrites;
          for (final doc in snap.docs) {
            final data = doc.data();
            if (data['ativo'] == true &&
                RotinaDoAlarme.ler(data).dias.contains(agora.weekday)) {
              totalAtivos++;
              if (data['ultimaConfirmacao'] == hoje) {
                tomadosHoje++;
              }
            }
          }
        } on FirebaseException {
          totaisDisponiveis = false;
        }
      }

      final resumo = totaisDisponiveis
          ? 'Lembretes confirmados hoje: $tomadosHoje de $totalAtivos programados para hoje.'
          : 'Total de lembretes de hoje indisponível.';
      mensagem =
          '💙 *Resumo Diário - Saúde Para Todos*\n'
          'Olá $_contatoNome, segue meu acompanhamento de hoje:\n\n'
          '*Paciente:* $_nome\n'
          '*Condição principal:* $_condicaoPrincipal | *Sangue:* $_tipoSanguineo\n'
          '*Alergias:* $_alergias\n'
          '$resumo';
    }

    if (!mounted || !_mesmaConta) {
      return;
    }
    HapticFeedback.mediumImpact();

    final Uri urlWhats = Uri.parse(
      'https://wa.me/$foneWhats?text=${Uri.encodeComponent(mensagem)}',
    );

    try {
      final abriu = await launchUrl(
        urlWhats,
        mode: LaunchMode.externalApplication,
      );
      if (abriu) {
        return;
      }
    } catch (_) {
      // O usuário ainda pode copiar a mensagem se escolher essa opção.
    }
    if (!mounted || !_mesmaConta) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Não foi possível abrir o WhatsApp.'),
        action: SnackBarAction(
          label: 'Copiar texto',
          onPressed: () {
            if (mounted && _mesmaConta) {
              Clipboard.setData(ClipboardData(text: mensagem));
            }
          },
        ),
      ),
    );
  }

  Future<void> _ligarDireto(String titulo, String numero) async {
    HapticFeedback.heavyImpact();
    final String numeroLimpo = numero.replaceAll(RegExp(r'[^0-9+]'), '');

    final Uri uriTelefone = Uri(scheme: 'tel', path: numeroLimpo);

    try {
      final bool abriuDiscador = await launchUrl(
        uriTelefone,
        mode: LaunchMode.externalApplication,
      );
      if (abriuDiscador) {
        return;
      }
    } catch (_) {}

    if (!mounted) {
      return;
    }

    showDialog(
      context: context,
      builder: (context) {
        bool isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.phone_in_talk, color: vermelhoSos, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'Não foi possível abrir o discador. O número é $numeroLimpo.\n\n'
            'Mantenha o seu Cartão Médico aberto na tela para leitura rápida pela equipe de socorro.',
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: vermelhoSos,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color corCard = isDark ? const Color(0xFF1E293B) : Colors.white;
    Color corTextoPrinc = isDark ? Colors.white : const Color(0xFF0F172A);
    Color corTextoSec = isDark ? Colors.white70 : Colors.grey[700]!;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: vermelhoSos,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'SOS e Ficha Médica',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_note, color: Colors.white),
            tooltip: 'Editar Cartão',
            onPressed: _podeEditar ? _editarFichaMedica : null,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_avisoFicha != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_avisoFicha!),
              ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: corCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: vermelhoSos.withValues(alpha: 0.4),
                  width: 2,
                ),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: vermelhoSos.withValues(alpha: 0.08),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CARTÃO DE IDENTIFICAÇÃO MÉDICA',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                                color: vermelhoSos,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _nome,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: corTextoPrinc,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: _editarFichaMedica,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: vermelhoSos,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.bloodtype,
                                color: Colors.white,
                                size: 22,
                              ),
                              Text(
                                _tipoSanguineo,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  if (_nascimento case final nascimento?) ...[
                    IdadeDoPerfil(
                      nascimento: nascimento,
                      builder: (idade) => _itemFicha(
                        icone: Icons.cake_outlined,
                        rotulo: 'Idade',
                        valor: idade,
                        corTextoPrinc: corTextoPrinc,
                        corTextoSec: corTextoSec,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _itemFicha(
                    icone: Icons.medical_information,
                    rotulo: 'Condições crônicas',
                    valor: _condicoes.isEmpty
                        ? 'Não informadas'
                        : _condicoes.join(' • '),
                    corTextoPrinc: corTextoPrinc,
                    corTextoSec: corTextoSec,
                  ),
                  const SizedBox(height: 12),
                  _itemFicha(
                    icone: Icons.warning_amber_rounded,
                    rotulo: 'Alergias Conhecidas',
                    valor: _alergias,
                    corTextoPrinc: corTextoPrinc,
                    corTextoSec: corTextoSec,
                  ),
                  const SizedBox(height: 12),
                  _itemFicha(
                    icone: Icons.contact_phone,
                    rotulo: 'Contato de Emergência (Anjo)',
                    valor: _contatoTelefone.isEmpty
                        ? _contatoNome
                        : '$_contatoNome • $_contatoTelefone',
                    corTextoPrinc: corTextoPrinc,
                    corTextoSec: corTextoSec,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _podeEditar ? _editarFichaMedica : null,
                          icon: Icon(
                            Icons.edit,
                            color: azulPrincipal,
                            size: 18,
                          ),
                          label: Text(
                            'Editar Ficha',
                            style: TextStyle(
                              color: azulPrincipal,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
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
                          onPressed: _podeEditar
                              ? () => _enviarMensagemWhatsAppAnjo(
                                  modoSocorro: false,
                                )
                              : null,
                          icon: Icon(
                            Icons.send_to_mobile,
                            color: verdeWhats,
                            size: 18,
                          ),
                          label: Text(
                            'Resumo no Whats',
                            style: TextStyle(
                              color: verdeWhats,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: verdeWhats),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'Acionamento Rápido de Socorro',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: corTextoPrinc,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: vermelhoSos,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.local_hospital, size: 28),
              label: const Text(
                'LIGAR SAMU (192)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _ligarDireto('SAMU - Emergência Médica', '192'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange[800],
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.fire_truck, size: 26),
              label: const Text(
                'LIGAR BOMBEIROS (193)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _ligarDireto('Corpo de Bombeiros', '193'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: verdeWhats,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.chat, size: 26),
              label: Text(
                _contatoTelefone.isEmpty
                    ? 'CONFIGURAR WHATSAPP DO ANJO'
                    : 'SOS WHATSAPP: ${_contatoNome.toUpperCase()}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: _podeEditar
                  ? () => _enviarMensagemWhatsAppAnjo(modoSocorro: true)
                  : null,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: azulPrincipal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.phone_forwarded, size: 26),
              label: Text(
                _contatoTelefone.isEmpty
                    ? 'CADASTRAR TELEFONE DO ANJO'
                    : 'LIGAR PARA ${_contatoNome.toUpperCase()}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: !_podeEditar
                  ? null
                  : () {
                      if (!_mesmaConta) {
                        return;
                      }
                      if (_contatoTelefone.isEmpty) {
                        _editarFichaMedica();
                      } else {
                        _ligarDireto(
                          'Contato: $_contatoNome',
                          _contatoTelefone,
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemFicha({
    required IconData icone,
    required String rotulo,
    required String valor,
    required Color corTextoPrinc,
    required Color corTextoSec,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, color: azulPrincipal, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rotulo, style: TextStyle(fontSize: 12, color: corTextoSec)),
              const SizedBox(height: 2),
              Text(
                valor,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: corTextoPrinc,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
