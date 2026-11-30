import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AjudaDaTela extends StatefulWidget {
  const AjudaDaTela({
    super.key,
    required this.chave,
    required this.titulo,
    required this.texto,
  });
  final String chave, titulo, texto;
  @override
  State<AjudaDaTela> createState() => _AjudaDaTelaState();
}

class _AjudaDaTelaState extends State<AjudaDaTela> {
  bool _aberta = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final preferencias = await SharedPreferences.getInstance();
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          preferencias.getBool(widget.chave) == true) {
        return;
      }
      await _mostrar();
    });
  }

  Future<void> _mostrar() async {
    if (_aberta) return;
    _aberta = true;
    final chave = widget.chave;
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogo) => AlertDialog(
          scrollable: true,
          title: Text(widget.titulo),
          content: Text(widget.texto),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogo),
              child: const Text('Entendi!'),
            ),
          ],
        ),
      );
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.setBool(chave, true);
    } finally {
      _aberta = false;
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: widget.titulo,
    onPressed: _mostrar,
    icon: const Icon(Icons.help_outline),
  );
}
