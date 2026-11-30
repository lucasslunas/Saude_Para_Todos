import 'package:flutter/material.dart';
import '../util/rotina_do_alarme.dart';

typedef VinculoAlarme = ({String? id, String nome, String rotulo});

class EditorDoAlarme extends StatefulWidget {
  const EditorDoAlarme({
    super.key,
    required this.inicial,
    required this.novo,
    required this.escolherMedicacao,
    this.rotuloAnterior,
    this.excluir,
    this.reagendar,
  });
  final RotinaDoAlarme inicial;
  final bool novo;
  final Stream<String?>? rotuloAnterior;
  final Future<VinculoAlarme?> Function(BuildContext) escolherMedicacao;
  final VoidCallback? excluir, reagendar;
  @override
  State<EditorDoAlarme> createState() => _EditorDoAlarmeState();
}

class _EditorDoAlarmeState extends State<EditorDoAlarme> {
  final _form = GlobalKey<FormState>();
  late final _titulo = TextEditingController(text: widget.inicial.titulo);
  late final _descricao = TextEditingController(text: widget.inicial.descricao);
  late var _hora = widget.inicial.horario;
  late final _dias = widget.inicial.dias.toSet();
  late var _vibrar = widget.inicial.vibrar;
  late var _som = widget.inicial.som;
  late var _id = widget.inicial.medicacaoId;
  late var _rotulo = widget.inicial.medicacaoRotulo;
  bool _faltouDia = false;

  @override
  void dispose() {
    _titulo.dispose();
    _descricao.dispose();
    super.dispose();
  }

  Future<void> _escolherHora() async {
    final valor = await showTimePicker(
      context: context,
      initialTime: _hora,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (valor != null && mounted) {
      setState(() => _hora = valor);
    }
  }

  Future<void> _vincular() async {
    final valor = await widget.escolherMedicacao(context);
    if (!mounted || valor == null) {
      return;
    }
    setState(() {
      _id = valor.id;
      _rotulo = valor.id == null ? '' : valor.rotulo;
      if (_titulo.text.trim().isEmpty) {
        _titulo.text = valor.nome;
      }
    });
  }

  void _salvar() {
    final valido = _form.currentState!.validate();
    setState(() => _faltouDia = _dias.isEmpty);
    if (!valido || _dias.isEmpty) {
      return;
    }
    Navigator.pop(
      context,
      RotinaDoAlarme(
        titulo: _titulo.text.trim(),
        descricao: _descricao.text.trim(),
        horario: _hora,
        dias: diasDaSemana.where(_dias.contains).toList(),
        vibrar: _vibrar,
        som: _som,
        medicacaoId: _id,
        medicacaoRotulo: _rotulo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.novo ? 'Novo lembrete' : 'Editar alarme',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          alignment: Alignment.centerLeft,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: _escolherHora,
                        child: Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatTimeOfDay(_hora, alwaysUse24HourFormat: true),
                          style: TextStyle(
                            fontSize: 46,
                            color: cores.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _escolherHora,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Alterar hora'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Repetir nos dias',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 5),
                LayoutBuilder(
                  builder: (ctx, limites) {
                    final largura = limites.maxWidth / 7;
                    return Row(
                      children: [
                        for (final d in diasDaSemana)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: _dias.contains(d),
                              label: nomesDosDias[d - 1],
                              child: Tooltip(
                                message: nomesDosDias[d - 1],
                                excludeFromSemantics: true,
                                child: InkWell(
                                  key: ValueKey('semana-$d'),
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => setState(() {
                                    if (!_dias.add(d)) {
                                      _dias.remove(d);
                                    }
                                    _faltouDia = false;
                                  }),
                                  child: Container(
                                    height: 48,
                                    alignment: Alignment.center,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: _dias.contains(d)
                                          ? cores.primary
                                          : cores.surfaceContainerHighest,
                                    ),
                                    child: ExcludeSemantics(
                                      child: Text(
                                        largura >= 49
                                            ? diasAbreviados[d - 1]
                                            : diasAbreviados[d - 1][0],
                                        style: TextStyle(
                                          color: _dias.contains(d)
                                              ? cores.onPrimary
                                              : cores.onSurface,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                if (_faltouDia)
                  Text(
                    'Escolha pelo menos um dia da semana.',
                    style: TextStyle(color: cores.error),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _titulo,
                  decoration: const InputDecoration(
                    labelText: 'Medicamento ou atividade',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Informe o nome do lembrete.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descricao,
                  decoration: const InputDecoration(
                    labelText: 'Descrição (opcional)',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                  minLines: 1,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.link, color: cores.primary),
                  title: Text(
                    _id == null ? 'Vincular medicação' : 'Alterar medicação',
                  ),
                  subtitle: StreamBuilder<String?>(
                    stream:
                        _id != null &&
                            _id == widget.inicial.medicacaoId &&
                            _rotulo.isEmpty
                        ? widget.rotuloAnterior
                        : null,
                    builder: (ctx, s) => Text(
                      _id == null
                          ? 'Somente lembrete'
                          : _rotulo.isNotEmpty
                          ? _rotulo
                          : (s.data?.isNotEmpty == true
                                ? s.data!
                                : 'Medicação vinculada ao estoque'),
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _vincular,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.notifications_outlined),
                  title: const Text('Som padrão'),
                  value: _som,
                  onChanged: (v) => setState(() => _som = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.vibration),
                  title: const Text('Vibrar'),
                  value: _vibrar,
                  onChanged: (v) => setState(() => _vibrar = v),
                ),
                if (widget.reagendar != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: widget.reagendar,
                      icon: const Icon(Icons.update),
                      label: const Text('Reagendar neste celular'),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    if (widget.excluir != null)
                      TextButton(
                        onPressed: widget.excluir,
                        style: TextButton.styleFrom(
                          foregroundColor: cores.error,
                        ),
                        child: const Text('Excluir'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: _salvar,
                      child: const Text('Salvar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
