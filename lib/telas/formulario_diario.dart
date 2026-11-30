import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../componentes/formulario_saude.dart';
import '../util/perfil_de_saude.dart';

String medidaDoDiario(Object? valor) {
  if (valor == null) return '';
  return valor.toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');
}

class FormularioDiario extends StatefulWidget {
  const FormularioDiario({
    super.key,
    required this.perfil,
    required this.anterior,
  });
  final DocumentReference<Map<String, dynamic>> perfil;
  final Map<String, dynamic>? anterior;
  @override
  State<FormularioDiario> createState() => _FormularioDiarioState();
}

class _FormularioDiarioState extends State<FormularioDiario> {
  late final _perfil = widget.perfil.snapshots();
  late final _nota = TextEditingController(
    text: widget.anterior?['anotacao']?.toString() ?? '',
  );
  late final _glicemia = _controle('glicemiaMgDl');
  late final _sistolica = _controle('pressaoSistolica');
  late final _diastolica = _controle('pressaoDiastolica');
  String? _erro;

  TextEditingController _controle(String chave) =>
      TextEditingController(text: medidaDoDiario(widget.anterior?[chave]));

  @override
  void dispose() {
    for (final controle in [_nota, _glicemia, _sistolica, _diastolica]) {
      controle.dispose();
    }
    super.dispose();
  }

  void _salvar() {
    final texto = _nota.text.trim();
    final bruto = _glicemia.text.trim().replaceAll(',', '.');
    final g = num.tryParse(bruto);
    final s = int.tryParse(_sistolica.text.trim());
    final d = int.tryParse(_diastolica.text.trim());
    String? erro;
    if (bruto.isNotEmpty &&
        (!RegExp(r'^\d+(\.\d+)?$').hasMatch(bruto) ||
            g == null ||
            !g.isFinite ||
            g <= 0)) {
      erro = 'Informe um valor de glicemia maior que zero ou deixe em branco.';
    } else if ((_sistolica.text.isNotEmpty || _diastolica.text.isNotEmpty) &&
        ((s ?? 0) <= 0 || (d ?? 0) <= 0)) {
      erro = 'Preencha os dois valores da pressão ou deixe os dois em branco.';
    } else if (texto.isEmpty && g == null && s == null) {
      erro = 'Escreva uma anotação ou registre uma medição.';
    }
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    final campos = <String, dynamic>{'anotacao': texto};
    void medida(String chave, num? valor) {
      if (valor != null) {
        campos[chave] = valor;
      } else if (widget.anterior?.containsKey(chave) == true) {
        campos[chave] = FieldValue.delete();
      }
    }

    medida('glicemiaMgDl', g);
    medida('pressaoSistolica', s);
    medida('pressaoDiastolica', d);
    FocusScope.of(context).unfocus();
    Navigator.pop(context, campos);
  }

  Widget _pressao(TextEditingController controle, String rotulo) => TextField(
    controller: controle,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(
      labelText: rotulo,
      suffixText: 'mmHg',
      border: const OutlineInputBorder(),
    ),
  );

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _perfil,
    builder: (context, foto) {
      final condicoes = categoriasDeDicas(condicoesDoPerfil(foto.data?.data()));
      final glicemia =
          condicoes.contains('Diabetes') ||
          widget.anterior?['glicemiaMgDl'] != null ||
          _glicemia.text.isNotEmpty;
      final pressao =
          condicoes.contains('Hipertensão') ||
          widget.anterior?['pressaoSistolica'] != null ||
          widget.anterior?['pressaoDiastolica'] != null ||
          _sistolica.text.isNotEmpty ||
          _diastolica.text.isNotEmpty;
      return FolhaFormulario(
        campos: [
          Text(
            widget.anterior == null
                ? 'Como você está se sentindo?'
                : 'Editar registro',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _nota,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Anotação',
              alignLabelWithHint: true,
              hintText: 'Descreva aqui...',
              border: OutlineInputBorder(),
            ),
          ),
          if (foto.hasError)
            const Text('Não foi possível consultar as condições do perfil.'),
          if (glicemia || pressao) ...[
            const SizedBox(height: 16),
            Text(
              'Medições opcionais',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          if (glicemia) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _glicemia,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Glicemia',
                suffixText: 'mg/dL',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          if (pressao) ...[
            const SizedBox(height: 12),
            _pressao(_sistolica, 'Pressão sistólica (máxima)'),
            const SizedBox(height: 12),
            _pressao(_diastolica, 'Pressão diastólica (mínima)'),
          ],
        ],
        acao: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_erro != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _erro!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: _salvar,
              child: const Text('Salvar registro'),
            ),
          ],
        ),
      );
    },
  );
}
