import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:saude_para_todos/main.dart';
import 'package:saude_para_todos/telas/autenticacao_tela.dart';
import 'package:saude_para_todos/telas/editar_dados_tela.dart';
import 'package:saude_para_todos/telas/diario_tela.dart';
import 'package:saude_para_todos/telas/preferencias_tela.dart';
import 'package:saude_para_todos/telas/tela_alarmes.dart';
import 'package:saude_para_todos/telas/medicacoes_tela.dart';
import 'package:saude_para_todos/telas/calendario_tela.dart';
import 'package:saude_para_todos/telas/exames_tela.dart';
import 'package:saude_para_todos/telas/chatbot_tela.dart';
import 'package:saude_para_todos/telas/sos_tela.dart';
import 'package:saude_para_todos/telas/dicas_tela.dart';

class TelaPrincipal extends StatefulWidget {
  const TelaPrincipal({super.key, this.auth, this.banco});
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;

  @override
  State<TelaPrincipal> createState() => _TelaPrincipalState();
}

class _TelaPrincipalState extends State<TelaPrincipal> {
  String _primeiroNome = "Carregando...";
  String _email = "...";
  String _avatarTipo = "neutro";

  FirebaseAuth get _auth => widget.auth ?? FirebaseAuth.instance;
  FirebaseFirestore get _banco => widget.banco ?? FirebaseFirestore.instance;
  String? _uidPerfil;
  StreamSubscription<User?>? _conta;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _perfil;

  final Color azulPrincipal = const Color(0xFF1E5EFE);

  @override
  void initState() {
    super.initState();
    _observarPerfil(_auth.currentUser);
    _conta = _auth.authStateChanges().listen(_observarPerfil);
  }

  void _observarPerfil(User? usuario) {
    final uid = usuario?.uid;
    if (!mounted || (uid != null && uid == _uidPerfil)) {
      return;
    }
    _perfil?.cancel();
    setState(() {
      _uidPerfil = uid;
      _email = usuario?.email ?? '';
      _primeiroNome = uid == null ? 'Usuário' : 'Carregando...';
      _avatarTipo = 'neutro';
    });
    if (uid == null) {
      return;
    }
    _perfil = _banco
        .collection('usuarios')
        .doc(uid)
        .snapshots()
        .listen(
          (doc) {
            if (!mounted ||
                _uidPerfil != uid ||
                _auth.currentUser?.uid != uid) {
              return;
            }
            final dados = doc.data();
            final nome = (dados?['nome'] ?? '').toString().trim();
            setState(() {
              _primeiroNome = nome.isEmpty ? 'Paciente' : nome.split(' ').first;
              _avatarTipo = (dados?['avatar_tipo'] ?? 'neutro').toString();
            });
          },
          onError: (Object erro) {
            if (mounted && _uidPerfil == uid && _auth.currentUser?.uid == uid) {
              setState(() {
                _primeiroNome = 'Usuário';
                _avatarTipo = 'neutro';
              });
            }
          },
        );
  }

  @override
  void dispose() {
    _conta?.cancel();
    _perfil?.cancel();
    super.dispose();
  }

  Future<void> _sair() async {
    Navigator.pop(context);
    await _auth.signOut();
    if (!mounted) {
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const AutenticacaoTela()),
    );
  }

  IconData _getIconeAvatar() {
    if (_avatarTipo == 'masculino') {
      return Icons.face;
    }
    if (_avatarTipo == 'feminino') {
      return Icons.face_3;
    }
    return Icons.person;
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color corFundo = Theme.of(context).scaffoldBackgroundColor;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarColor: corFundo,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
        statusBarColor: azulPrincipal,
        statusBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: corFundo,
        appBar: AppBar(
          backgroundColor: azulPrincipal,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text(
            "Saúde Para Todos",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        drawer: Drawer(
          backgroundColor: corFundo,
          surfaceTintColor: Colors.transparent,
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      UserAccountsDrawerHeader(
                        decoration: BoxDecoration(color: azulPrincipal),
                        currentAccountPicture: CircleAvatar(
                          backgroundColor: Colors.white,
                          child: Icon(
                            _getIconeAvatar(),
                            size: 40,
                            color: azulPrincipal,
                          ),
                        ),
                        accountName: Text(
                          _primeiroNome,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        accountEmail: Text(_email),
                      ),
                      ListTile(
                        leading: const Icon(Icons.edit_note),
                        title: const Text("Editar Perfil"),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const EditarDadosTela(),
                            ),
                          );
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.security),
                        title: const Text("Segurança e Acesso"),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const PreferenciasTela(),
                            ),
                          );
                        },
                      ),
                      const Divider(),
                      const Padding(
                        padding: EdgeInsets.only(left: 16, top: 10, bottom: 5),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            "APARÊNCIA",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      ),
                      SwitchListTile(
                        secondary: Icon(
                          isDark ? Icons.dark_mode : Icons.light_mode,
                        ),
                        title: const Text("Modo Escuro"),
                        value: isDark,
                        onChanged: (bool valor) {
                          (MyApp.of(context) as dynamic)?.alternarTema(
                            valor ? ThemeMode.dark : ThemeMode.light,
                          );
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.settings_brightness),
                        title: const Text("Usar padrão do sistema"),
                        onTap: () {
                          (MyApp.of(context) as dynamic)?.alternarTema(
                            ThemeMode.system,
                          );
                          Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 24.0, top: 8.0),
                  child: ListTile(
                    leading: const Icon(Icons.exit_to_app, color: Colors.red),
                    title: const Text(
                      "Sair da Conta",
                      style: TextStyle(color: Colors.red),
                    ),
                    onTap: _sair,
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 30,
                  horizontal: 20,
                ),
                decoration: BoxDecoration(
                  color: azulPrincipal,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(30),
                    bottomRight: Radius.circular(30),
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.favorite, color: Colors.white, size: 48),
                    const SizedBox(height: 10),
                    Text(
                      "Olá, $_primeiroNome!",
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      "Acompanhe sua saúde de perto todos os dias.",
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 15,
                  mainAxisSpacing: 15,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _construirBotao(context, "Meu Diário", Icons.book, () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const DiarioTela(),
                        ),
                      );
                    }),
                    _construirBotao(
                      context,
                      "Alarmes",
                      Icons.notifications_active,
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const TelaAlarmes(),
                          ),
                        );
                      },
                    ),
                    _construirBotao(
                      context,
                      "Medicações",
                      Icons.local_pharmacy,
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const MedicacoesTela(),
                          ),
                        );
                      },
                    ),
                    _construirBotao(
                      context,
                      "Calendário",
                      Icons.calendar_month,
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const CalendarioTela(),
                          ),
                        );
                      },
                    ),
                    _construirBotao(context, "Exames", Icons.biotech, () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ExamesTela(),
                        ),
                      );
                    }),
                    _construirBotao(context, "Chatbot", Icons.smart_toy, () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ChatbotTela(),
                        ),
                      );
                    }),
                    _construirBotao(context, "SOS", Icons.emergency_share, () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const SosTela(),
                        ),
                      );
                    }),
                    _construirBotao(context, "Dicas", Icons.lightbulb, () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const DicasTela(),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirBotao(
    BuildContext context,
    String titulo,
    IconData icone,
    VoidCallback onTap,
  ) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: azulPrincipal.withValues(alpha: 0.08),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark
                      ? azulPrincipal.withValues(alpha: 0.1)
                      : const Color(0xFFEEF4FF),
                  shape: BoxShape.circle,
                ),
                child: Icon(icone, size: 36, color: azulPrincipal),
              ),
              const SizedBox(height: 15),
              Text(
                titulo,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
