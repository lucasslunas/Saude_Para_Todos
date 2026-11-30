import 'package:flutter/material.dart';
import 'package:saude_para_todos/util/item_da_agenda.dart';

class FormularioAgenda extends StatefulWidget {
  const FormularioAgenda({
    super.key,
    required this.dia,
    required this.tipo,
    this.item,
    this.nomeDaMedicacao,
  });
  final DateTime dia;
  final TipoAgenda tipo;
  final ItemAgenda? item;
  final String? nomeDaMedicacao;

  @override
  State<FormularioAgenda> createState() => _FormularioAgendaState();
}

class _FormularioAgendaState extends State<FormularioAgenda> {
  final _form = GlobalKey<FormState>();
  late final _titulo = TextEditingController(
    text:
        widget.item?.titulo ??
        (widget.nomeDaMedicacao == null
            ? ''
            : 'Comprar ${widget.nomeDaMedicacao}'),
  );
  late DateTime _dia = widget.dia;
  late int? _minuto = widget.item?.minuto;
  late int _aviso = widget.item?.antecedencia ?? 0;

  @override
  void dispose() {
    _titulo.dispose();
    super.dispose();
  }

  Future<void> _escolherDia() async {
    final agora = DateTime.now();
    final primeiro = DateTime(agora.year - 1);
    final ultimo = DateTime(agora.year + 2, 12, 31);
    final data = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: _dia.isBefore(primeiro) ? _dia : primeiro,
      lastDate: _dia.isAfter(ultimo) ? _dia : ultimo,
    );
    if (mounted && data != null) {
      setState(() => _dia = data);
    }
  }

  Future<void> _escolherHora() async {
    final m = _minuto;
    final hora = await showTimePicker(
      context: context,
      initialTime: m == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (mounted && hora != null) {
      setState(() => _minuto = hora.hour * 60 + hora.minute);
    }
  }

  void _salvar() {
    if (!(_form.currentState?.validate() ?? false)) {
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'tipo': widget.tipo.name,
      'titulo': _titulo.text.trim(),
      'dia': chaveDia(_dia),
      'minuto': _minuto,
      'antecedenciaMin': _aviso,
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.tipo.rotulo,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _titulo,
                maxLength: 160,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Título',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Informe o que deseja lembrar.'
                    : null,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: const Text('Data'),
                subtitle: Text(diaBrasileiro(_dia)),
                onTap: _escolherDia,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: const Text('Horário'),
                subtitle: Text(
                  _minuto == null ? 'Sem horário' : horaDaAgenda(_minuto!),
                ),
                trailing: _minuto == null
                    ? null
                    : IconButton(
                        tooltip: 'Remover horário',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _minuto = null),
                      ),
                onTap: _escolherHora,
              ),
              DropdownButtonFormField<int>(
                initialValue: _aviso,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Aviso da agenda',
                  helperText: _minuto == null && _aviso >= 0
                      ? 'Sem horário, a referência é 09:00.'
                      : null,
                ),
                items: [
                  for (final o in opcoesDeAviso.entries)
                    DropdownMenuItem(value: o.key, child: Text(o.value)),
                ],
                onChanged: (v) => setState(() => _aviso = v ?? -1),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _salvar,
                icon: const Icon(Icons.check),
                label: const Text('Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
