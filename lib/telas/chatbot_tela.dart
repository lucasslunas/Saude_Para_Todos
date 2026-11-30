import 'package:flutter/material.dart';

class ChatbotTela extends StatefulWidget {
  const ChatbotTela({super.key});

  @override
  State<ChatbotTela> createState() => _ChatbotTelaState();
}

class _ChatbotTelaState extends State<ChatbotTela> {
  final Color azulPrincipal = const Color(0xFF1E5EFE);
  final TextEditingController _msgController = TextEditingController();

  final _rolagem = ScrollController();

  static bool _tutorialExibido = false;

  final List<_ItemMensagem> _mensagens = [
    const _ItemMensagem(
      'Olá! Sou o assistente virtual do Saúde Para Todos. Como posso ajudar você hoje?',
      true,
    ),
  ];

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
            Icon(Icons.smart_toy, color: azulPrincipal),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Assistente Virtual',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Tire dúvidas rápidas sobre como usar seus alarmes, controlar o estoque de medicamentos, agendar exames ou acionar o botão SOS.',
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

  @override
  void dispose() {
    _rolagem.dispose();
    _msgController.dispose();
    super.dispose();
  }

  void _mostrarUltima() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_rolagem.hasClients) {
        _rolagem.animateTo(
          _rolagem.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _enviarMensagem(String texto) {
    if (texto.trim().isEmpty) {
      return;
    }

    setState(() {
      _mensagens.add(_ItemMensagem(texto.trim(), false));
      _msgController.clear();
    });

    _mostrarUltima();
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) {
        return;
      }
      _gerarRespostaBot(texto.toLowerCase());
    });
  }

  void _gerarRespostaBot(String input) {
    String resposta =
        'Posso ajudar com dúvidas sobre: "alarmes", "medicações", "exames", "emergência/SOS" ou "dicas". Sobre qual deles você quer saber?';

    if (input.contains('alarme') ||
        input.contains('lembrete') ||
        input.contains('horário')) {
      resposta =
          'Em "Alarmes", crie um lembrete e permita notificações no aparelho. Para atualizar o estoque ao confirmar, toque em Vincular medicação e escolha o item. Só há desconto quando existe uma unidade disponível.';
    } else if (input.contains('medica') ||
        input.contains('remédio') ||
        input.contains('estoque')) {
      resposta =
          'Em "Medicações", você registra a dosagem e quantos comprimidos restam na caixa. Quando o estoque chegar a 5 unidades ou menos, o app exibe um alerta vermelho.';
    } else if (input.contains('exame') ||
        input.contains('consulta') ||
        input.contains('calendário')) {
      resposta =
          'Na tela "Exames", escolha a data pelo seletor de calendário e o seu exame aparecerá automaticamente na tela "Calendário".';
    } else if (input.contains('emergência') ||
        input.contains('sos') ||
        input.contains('sangue') ||
        input.contains('anjo')) {
      resposta =
          'Em "SOS", consulte o cartão da sua conta. No celular, uma ficha já carregada pode ficar disponível sem internet. Você também pode abrir o discador ou revisar um resumo no WhatsApp antes de enviar.';
    } else if (input.contains('nascimento') ||
        RegExp(r'\bidade\b').hasMatch(input) ||
        input.contains('editar perfil') ||
        input.contains('alterar dados') ||
        input.contains('condições crônicas') ||
        input.contains('doenças crônicas')) {
      resposta =
          'No menu lateral, toque em "Editar Perfil". Em "Data de nascimento", escolha ou digite a data para ver sua idade. Em "Condições crônicas", marque suas opções ou escreva outra condição. Depois, toque em "Salvar alterações".';
    } else if (input.contains('dica') ||
        RegExp(r'\basma\b').hasMatch(input) ||
        input.contains('renal') ||
        input.contains('hipertensão') ||
        input.contains('colesterol') ||
        input.contains('pressão') ||
        input.contains('diabetes')) {
      resposta =
          'Em "Dicas", você pode filtrar por condição. Se seu perfil tem dicas para mais de uma condição, elas aparecem juntas em "Minhas condições". Toque em "Todas" para ver as outras dicas.';
    } else if (input.contains('olá') ||
        input.contains('oi') ||
        input.contains('bom dia') ||
        input.contains('boa tarde')) {
      resposta =
          'Olá! Posso ajudar a encontrar uma função do Saúde Para Todos. O que você quer fazer?';
    }

    final acompanhar =
        !_rolagem.hasClients || _rolagem.position.extentAfter < 100;
    setState(() => _mensagens.add(_ItemMensagem(resposta, true)));
    if (acompanhar) _mostrarUltima();
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: azulPrincipal,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Assistente Virtual',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                _botaoSugestao('Como funcionam os alarmes?', isDark),
                _botaoSugestao('Controle de estoque', isDark),
                _botaoSugestao('Cartão SOS e Sangue', isDark),
                _botaoSugestao('Exames e Calendário', isDark),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              controller: _rolagem,
              padding: const EdgeInsets.all(16),
              itemCount: _mensagens.length,
              itemBuilder: (context, index) {
                final _ItemMensagem msg = _mensagens[index];
                final bool isBot = msg.isBot;

                return Align(
                  alignment: isBot
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isBot
                          ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                          : azulPrincipal,
                      borderRadius: BorderRadius.circular(16).copyWith(
                        bottomLeft: isBot
                            ? const Radius.circular(0)
                            : const Radius.circular(16),
                        bottomRight: !isBot
                            ? const Radius.circular(0)
                            : const Radius.circular(16),
                      ),
                    ),
                    child: Text(
                      msg.texto,
                      style: TextStyle(
                        color: isBot
                            ? (isDark ? Colors.white : Colors.black87)
                            : Colors.white,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8.0),
            color: isDark ? const Color(0xFF0F172A) : Colors.white,
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgController,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Digite sua dúvida...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                      ),
                      onSubmitted: _enviarMensagem,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.send, color: azulPrincipal),
                    onPressed: () => _enviarMensagem(_msgController.text),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _botaoSugestao(String texto, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        label: Text(
          texto,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : azulPrincipal,
          ),
        ),
        backgroundColor: isDark
            ? const Color(0xFF1E293B)
            : azulPrincipal.withValues(alpha: 0.1),
        onPressed: () => _enviarMensagem(texto),
      ),
    );
  }
}

class _ItemMensagem {
  final String texto;
  final bool isBot;

  const _ItemMensagem(this.texto, this.isBot);
}
