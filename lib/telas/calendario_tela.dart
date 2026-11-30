import '../componentes/ajuda_da_tela.dart';
import '../componentes/formulario_saude.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:saude_para_todos/util/avisos_da_agenda.dart';
import 'package:saude_para_todos/util/item_da_agenda.dart';
import 'package:saude_para_todos/util/notificacoes_android_saude.dart';
import 'exames_tela.dart';
import 'formulario_agenda.dart';

const _azul = Color(0xFF1E5EFE);
typedef _Foto = QuerySnapshot<Map<String, dynamic>>;
const _icones = <TipoAgenda, IconData>{
  TipoAgenda.exame: Icons.event,
  TipoAgenda.tarefa: Icons.checklist,
  TipoAgenda.lembrete: Icons.notifications_outlined,
  TipoAgenda.compra: Icons.shopping_bag_outlined,
  TipoAgenda.dataImportante: Icons.event_outlined,
};

class CalendarioTela extends StatefulWidget {
  const CalendarioTela({
    super.key,
    this.auth,
    this.banco,
    this.avisos,
    this.diaInicial,
  });
  final FirebaseAuth? auth;
  final FirebaseFirestore? banco;
  final AvisosDaAgenda? avisos;
  final DateTime? diaInicial;
  @override
  State<CalendarioTela> createState() => _CalendarioTelaState();
}

class _CalendarioTelaState extends State<CalendarioTela> {
  late final _auth = widget.auth ?? FirebaseAuth.instance;
  late final _sessao = _auth.authStateChanges();
  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final escuro = tema.brightness == Brightness.dark;
    final painel = escuro ? const Color(0xFF1E293B) : Colors.white;
    final cores = tema.colorScheme.copyWith(
      primary: escuro ? const Color(0xFF9ABCFF) : _azul,
      onPrimary: escuro ? const Color(0xFF122548) : Colors.white,
      surface: painel,
      primaryContainer: escuro
          ? const Color(0xFF243C68)
          : const Color(0xFFDFE8FF),
      onSurface: escuro ? Colors.white : const Color(0xFF0F172A),
    );
    return Theme(
      data: tema.copyWith(
        colorScheme: cores,
        scaffoldBackgroundColor: escuro
            ? tema.scaffoldBackgroundColor
            : const Color(0xFFF8F9FA),
        cardTheme: CardThemeData(
          color: painel,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      child: StreamBuilder<User?>(
        stream: _sessao,
        initialData: _auth.currentUser,
        builder: (context, s) {
          final uid = s.data?.uid;
          if (s.hasError || uid == null) {
            return Scaffold(
              appBar: AppBar(
                backgroundColor: _azul,
                foregroundColor: Colors.white,
                centerTitle: true,
                title: const Text(
                  'Calendário',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              body: const Center(
                child: Text('Faça login para consultar sua agenda.'),
              ),
            );
          }
          return _AgendaDoUsuario(
            key: ValueKey(uid),
            uid: uid,
            auth: _auth,
            banco: widget.banco ?? FirebaseFirestore.instance,
            avisos: widget.avisos ?? AvisosDaAgenda.instancia,
            diaInicial: widget.diaInicial,
          );
        },
      ),
    );
  }
}

class _AgendaDoUsuario extends StatefulWidget {
  const _AgendaDoUsuario({
    super.key,
    required this.uid,
    required this.auth,
    required this.banco,
    required this.avisos,
    this.diaInicial,
  });
  final String uid;
  final FirebaseAuth auth;
  final FirebaseFirestore banco;
  final AvisosDaAgenda avisos;
  final DateTime? diaInicial;
  @override
  State<_AgendaDoUsuario> createState() => _AgendaDoUsuarioState();
}

class _AgendaDoUsuarioState extends State<_AgendaDoUsuario> {
  late DateTime _dia = DateUtils.dateOnly(widget.diaInicial ?? DateTime.now());
  late final _perfil = widget.banco.collection('usuarios').doc(widget.uid);
  final _assinaturas = <StreamSubscription<_Foto>>[];
  final _fotos = <String, _Foto>{};
  final _falhas = <String, String>{};
  final _rolagem = ScrollController();
  bool _configurando = false;
  bool get _mesmaConta => mounted && widget.auth.currentUser?.uid == widget.uid;

  @override
  void initState() {
    super.initState();
    for (final fonte in ['exames', 'agenda', 'medicacoes']) {
      _ouvir(fonte);
    }
  }

  void _ouvir(String fonte) {
    _assinaturas.add(
      _perfil
          .collection(fonte)
          .snapshots()
          .listen(
            (foto) {
              if (_mesmaConta) {
                setState(() {
                  _fotos[fonte] = foto;
                  _falhas.remove(fonte);
                });
              }
            },
            onError: (Object erro) {
              if (_mesmaConta) {
                setState(() {
                  _fotos.remove(fonte);
                  _falhas[fonte] = erro is FirebaseException
                      ? erro.code
                      : 'indisponível';
                });
              }
            },
          ),
    );
  }

  @override
  void dispose() {
    _rolagem.dispose();
    for (final s in _assinaturas) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _configurar() async {
    if (_configurando) {
      return;
    }
    final estavaAtivo = widget.avisos.ativoPara(widget.uid);
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Avisos da agenda'),
        content: Text(
          widget.avisos.mensagem ??
              (estavaAtivo && widget.avisos.aproximado
                  ? 'Os avisos estão ativos com horário aproximado. Você pode permitir horários exatos em Alarmes e lembretes no Android.'
                  : 'Receba avisos de compromissos e de medicamentos com até 5 unidades. Você escolhe a antecedência em cada compromisso.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Fechar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              estavaAtivo ? 'Desativar neste celular' : 'Ativar neste celular',
            ),
          ),
        ],
      ),
    );
    if (!_mesmaConta || confirmou != true) {
      return;
    }
    setState(() => _configurando = true);
    try {
      await widget.avisos.configurar(widget.uid, !estavaAtivo);
      if (_mesmaConta) {
        _mensagem(
          estavaAtivo
              ? 'Avisos da agenda desativados.'
              : 'Avisos da agenda ativados neste celular.',
        );
      }
    } catch (erro) {
      if (_mesmaConta) {
        _mensagem(
          NotificacoesAndroidSaude.instancia.motivoDoAviso(erro),
          vermelhoAviso,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _configurando = false);
      }
    }
  }

  void _mensagem(String texto, [Color cor = verdeAviso]) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(AvisoSaude(content: Text(texto), backgroundColor: cor));
  }

  void _acompanhar(
    Future<void> escrita, {
    required String sucesso,
    Color cor = verdeAviso,
  }) {
    final mensageiro = ScaffoldMessenger.of(context);
    final auth = widget.auth;
    final uid = widget.uid;
    unawaited(
      escrita.then<void>(
        (_) {
          if (mensageiro.mounted && auth.currentUser?.uid == uid) {
            mensageiro
              ..hideCurrentSnackBar()
              ..showSnackBar(
                AvisoSaude(content: Text(sucesso), backgroundColor: cor),
              );
          }
        },
        onError: (Object erro) {
          if (mensageiro.mounted && auth.currentUser?.uid == uid) {
            final motivo = erro is FirebaseException ? ' (${erro.code})' : '';
            mensageiro.showSnackBar(
              AvisoSaude(
                backgroundColor: vermelhoAviso,
                content: Text(
                  'Não foi possível salvar a alteração na agenda$motivo.',
                ),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _adicionar() async {
    final tipo = await showModalBottomSheet<TipoAgenda>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tipo in TipoAgenda.values)
                ListTile(
                  leading: Icon(_icones[tipo]),
                  title: Text(tipo.rotulo),
                  onTap: () => Navigator.pop(context, tipo),
                ),
            ],
          ),
        ),
      ),
    );
    if (!_mesmaConta || tipo == null) {
      return;
    }
    if (tipo == TipoAgenda.exame) {
      await _exame();
    } else {
      await _editar(tipo);
    }
  }

  Future<void> _exame([String? id]) async {
    final docs = _fotos['exames']?.docs ?? [];
    final doc = id == null ? null : docs.where((d) => d.id == id).firstOrNull;
    if (id != null && doc == null) {
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ExamesTela(
          diaParaNovo: id == null ? _dia : null,
          exameInicial: doc,
          auth: widget.auth,
          banco: widget.banco,
        ),
      ),
    );
  }

  Future<void> _editar(
    TipoAgenda tipo, {
    ItemAgenda? item,
    String? medicacaoId,
    String? nome,
  }) async {
    final dados = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FormularioAgenda(
        dia: item?.dia ?? _dia,
        tipo: tipo,
        item: item,
        nomeDaMedicacao: nome,
      ),
    );
    if (!_mesmaConta || dados == null) {
      return;
    }
    final agenda = _perfil.collection('agenda');
    final lembrarSino =
        dados['antecedenciaMin'] != -1 &&
        widget.avisos.disponivel &&
        !widget.avisos.ativoPara(widget.uid);
    final gravacao = item == null
        ? agenda.doc().set({
            ...dados,
            'concluido': false,
            'medicacaoId': ?medicacaoId,
          })
        : agenda.doc(item.id).update(dados);
    _acompanhar(
      gravacao,
      sucesso: lembrarSino
          ? 'Compromisso salvo. Ative os avisos no sino do calendário.'
          : 'Compromisso salvo.',
    );
    final escolhido = ItemAgenda.ler('agenda', item?.id ?? '', dados)!.dia;
    setState(() => _dia = escolhido);
  }

  Future<void> _excluir(ItemAgenda item) async {
    final aceitou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir compromisso?'),
        content: Text(item.titulo),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (aceitou == true && _mesmaConta) {
      _acompanhar(
        _documento(item).delete(),
        sucesso: 'Compromisso excluído.',
        cor: vermelhoAviso,
      );
    }
  }

  Future<void> _irParaData() async {
    final ano = DateTime.now().year;
    final d = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: DateTime(math.min(ano - 1, _dia.year)),
      lastDate: DateTime(math.max(ano + 2, _dia.year), 12, 31),
    );
    if (mounted && d != null) {
      setState(() => _dia = d);
    }
  }

  void _mudarMes(int passo) {
    final hoje = DateTime.now();
    final mes = DateTime(_dia.year, _dia.month + passo);
    setState(
      () => _dia = mes.year == hoje.year && mes.month == hoje.month
          ? DateUtils.dateOnly(hoje)
          : mes,
    );
  }

  DocumentReference<Map<String, dynamic>> _documento(ItemAgenda item) => _perfil
      .collection(item.tipo == TipoAgenda.exame ? 'exames' : 'agenda')
      .doc(item.id);

  Widget _cartao(ItemAgenda item) {
    final subtitulo = [
      if (item.tipo != TipoAgenda.exame) item.tipo.rotulo,
      '${diaBrasileiro(item.dia)}${item.minuto == null ? ' · Sem horário' : ' às ${horaDaAgenda(item.minuto!)}'}',
      if (item.local.isNotEmpty) item.local,
      if (item.concluido)
        item.tipo == TipoAgenda.exame ? 'Realizado' : 'Concluída',
    ].join(' · ');
    void editar() {
      if (item.tipo == TipoAgenda.exame) {
        _exame(item.id);
      } else {
        _editar(item.tipo, item: item);
      }
    }

    return Card(
      key: ValueKey('item-${item.tipo.name}-${item.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: item.tipo.temConclusao
            ? Checkbox(
                value: item.concluido,
                semanticLabel: 'Concluir ${item.titulo}',
                activeColor: verdeAviso,
                onChanged: (v) => _acompanhar(
                  _documento(item).update({'concluido': v == true}),
                  sucesso: v == true
                      ? 'Realização confirmada.'
                      : 'Confirmação desfeita.',
                  cor: v == true ? verdeAviso : ambarAviso,
                ),
              )
            : CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Icon(
                  _icones[item.tipo],
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
        title: Text(
          item.titulo,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            decoration: item.concluido ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Text(subtitulo),
        onTap: editar,
        trailing: PopupMenuButton<String>(
          tooltip: 'Opções de ${item.titulo}',
          onSelected: (acao) {
            if (acao == 'editar') {
              editar();
            } else {
              _excluir(item);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'editar', child: Text('Editar')),
            PopupMenuItem(value: 'excluir', child: Text('Excluir')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final agenda = <String, List<ItemAgenda>>{};
    final compras = <String, ItemAgenda>{};
    for (final fonte in ['exames', 'agenda']) {
      for (final doc
          in _fotos[fonte]?.docs ??
              <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
        final item = ItemAgenda.ler(fonte, doc.id, doc.data());
        if (item == null) {
          continue;
        }
        (agenda[chaveDia(item.dia)] ??= []).add(item);
        if (!item.concluido &&
            item.tipo == TipoAgenda.compra &&
            item.medicacaoId != null) {
          final anterior = compras[item.medicacaoId!];
          if (anterior == null || ItemAgenda.comparar(item, anterior) < 0) {
            compras[item.medicacaoId!] = item;
          }
        }
      }
    }
    final itens = agenda[chaveDia(_dia)] ?? <ItemAgenda>[];
    itens.sort(ItemAgenda.comparar);
    final agora = DateTime.now();
    final hoje = DateUtils.dateOnly(agora);
    final minutoAgora = agora.hour * 60 + agora.minute;
    final proximos = agenda.values.expand((grupo) => grupo).where((item) {
      if (item.concluido || DateUtils.isSameDay(item.dia, _dia)) return false;
      return item.dia.isAfter(hoje) ||
          (DateUtils.isSameDay(item.dia, hoje) &&
              (item.minuto == null || item.minuto! >= minutoAgora));
    }).toList()..sort(ItemAgenda.comparar);
    final baixos =
        (_fotos['medicacoes']?.docs ?? []).where((doc) {
          final n = doc.data()['estoque'];
          return n is int && n >= 0 && n <= limiteEstoqueBaixo;
        }).toList()..sort(
          (a, b) => '${a.data()['nome']}'.compareTo('${b.data()['nome']}'),
        );
    final ano = DateTime.now().year;
    final cores = Theme.of(context).colorScheme;
    final pendente = [
      'agenda',
      'exames',
    ].any((k) => !_fotos.containsKey(k) && !_falhas.containsKey(k));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _azul,
        foregroundColor: Colors.white,
        title: const Text(
          'Calendário',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          const AjudaDaTela(
            chave: 'ajuda.calendario.v1',
            titulo: 'Como usar o calendário',
            texto:
                'Toque em um dia para ver o que está marcado ou em Adicionar para agendar. Os pontos indicam os dias com compromisso.\n\nA lista de próximos compromissos inclui outros meses. Toque em um item para abrir seu dia. Confirme a realização pela caixa de seleção e use o sino para configurar avisos.',
          ),
          if (widget.avisos.disponivel)
            ListenableBuilder(
              listenable: widget.avisos,
              builder: (context, _) => IconButton(
                tooltip: 'Avisos da agenda',
                onPressed: _configurando ? null : _configurar,
                icon: Icon(
                  widget.avisos.ativoPara(widget.uid)
                      ? Icons.notifications_active
                      : Icons.notifications_outlined,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          controller: _rolagem,
          padding: EdgeInsets.zero,
          children: [
            Material(
              color: cores.surface,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        loc.formatFullDate(_dia),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pendente ||
                                    _falhas.containsKey('exames') ||
                                    _falhas.containsKey('agenda')
                                ? 'Compromissos do dia'
                                : '${itens.length} ${itens.length == 1 ? 'compromisso' : 'compromissos'}',
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _adicionar,
                          icon: const Icon(Icons.add),
                          label: const Text('Adicionar'),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _irParaData,
                              iconAlignment: IconAlignment.end,
                              style: TextButton.styleFrom(
                                foregroundColor: cores.onSurfaceVariant,
                              ),
                              label: Text(
                                loc.formatMonthYear(_dia),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              icon: const Icon(Icons.arrow_drop_down),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Mês anterior',
                          icon: const Icon(Icons.chevron_left),
                          onPressed: _dia.isAfter(DateTime(ano - 1, 1, 31))
                              ? () => _mudarMes(-1)
                              : null,
                        ),
                        IconButton(
                          tooltip: 'Próximo mês',
                          icon: const Icon(Icons.chevron_right),
                          onPressed: _dia.isBefore(DateTime(ano + 2, 12))
                              ? () => _mudarMes(1)
                              : null,
                        ),
                      ],
                    ),
                    _GradeDoMes(
                      dia: _dia,
                      agenda: agenda,
                      escolher: (d) => setState(() => _dia = d),
                    ),
                    Row(
                      children: [
                        const SizedBox(width: 8),
                        Icon(Icons.circle, size: 7, color: cores.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Dia com compromisso',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(
                            () => _dia = DateUtils.dateOnly(DateTime.now()),
                          ),
                          child: const Text('Hoje'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pendente) const LinearProgressIndicator(),
                  for (final f in _falhas.entries)
                    Text('Não foi possível carregar ${f.key} (${f.value}).'),
                  if (!pendente &&
                      itens.isEmpty &&
                      !_falhas.containsKey('agenda') &&
                      !_falhas.containsKey('exames'))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'Nenhum compromisso para este dia.',
                          style: TextStyle(color: cores.onSurfaceVariant),
                        ),
                      ),
                    ),
                  for (final item in itens) _cartao(item),
                  if (proximos.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Próximos compromissos',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final item in proximos)
                      Card(
                        child: ListTile(
                          key: ValueKey('proximo-${item.tipo.name}-${item.id}'),
                          leading: Icon(
                            _icones[item.tipo],
                            color: cores.primary,
                          ),
                          title: Text(item.titulo),
                          subtitle: Text(
                            '${diaBrasileiro(item.dia)} · ${item.minuto == null ? 'Sem horário' : horaDaAgenda(item.minuto!)}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            setState(() => _dia = item.dia);
                            if (_rolagem.hasClients) _rolagem.jumpTo(0);
                          },
                        ),
                      ),
                  ],
                  if (baixos.isNotEmpty) ...[
                    const Divider(),
                    Text(
                      'Medicamentos para repor',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final doc in baixos)
                      Builder(
                        builder: (context) {
                          final nome = (doc.data()['nome'] ?? 'Medicamento')
                              .toString();
                          final compra = compras[doc.id];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.inventory_2_outlined),
                            title: Text(nome),
                            subtitle: Text(
                              '${doc.data()['estoque']} em estoque',
                            ),
                            trailing: IconButton(
                              tooltip: compra == null
                                  ? 'Programar compra de $nome'
                                  : 'Ver compra de $nome',
                              icon: Icon(
                                compra == null
                                    ? Icons.add_shopping_cart
                                    : Icons.event_available,
                              ),
                              onPressed: () {
                                if (compra == null) {
                                  _editar(
                                    TipoAgenda.compra,
                                    medicacaoId: doc.id,
                                    nome: nome,
                                  );
                                } else {
                                  setState(() => _dia = compra.dia);
                                }
                              },
                            ),
                          );
                        },
                      ),
                  ],
                  if (widget.avisos.disponivel)
                    ListenableBuilder(
                      listenable: widget.avisos,
                      builder: (context, _) {
                        final falha = widget.avisos.mensagem;
                        if (falha == null) {
                          return const SizedBox.shrink();
                        }
                        return ListTile(
                          leading: const Icon(Icons.notifications_off_outlined),
                          title: Text(falha),
                          onTap: _configurar,
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GradeDoMes extends StatelessWidget {
  const _GradeDoMes({
    required this.dia,
    required this.agenda,
    required this.escolher,
  });
  final DateTime dia;
  final Map<String, List<ItemAgenda>> agenda;
  final ValueChanged<DateTime> escolher;
  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final loc = MaterialLocalizations.of(context);
    final inicio = DateTime(dia.year, dia.month);
    final vazio = (inicio.weekday % 7 - loc.firstDayOfWeekIndex + 7) % 7;
    final ultimo = DateTime(dia.year, dia.month + 1, 0).day;
    final altura = math.max(
      52.0,
      MediaQuery.textScalerOf(context).scale(18) + 31,
    );
    final hoje = DateTime.now();
    return Table(
      children: [
        TableRow(
          children: [
            for (var i = 0; i < 7; i++)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    loc.narrowWeekdays[(loc.firstDayOfWeekIndex + i) % 7],
                  ),
                ),
              ),
          ],
        ),
        for (var linha = 0; linha < (ultimo + vazio + 6) ~/ 7; linha++)
          TableRow(
            children: [
              for (var coluna = 0; coluna < 7; coluna++)
                Builder(
                  builder: (context) {
                    final numero = linha * 7 + coluna - vazio + 1;
                    if (numero < 1 || numero > ultimo) {
                      return SizedBox(height: altura);
                    }
                    final data = DateTime(dia.year, dia.month, numero);
                    final chave = chaveDia(data);
                    final n = agenda[chave]?.length ?? 0;
                    final selecionado = DateUtils.isSameDay(dia, data);
                    final atual = DateUtils.isSameDay(data, hoje);
                    final corMarcador = cores.primary;
                    return Semantics(
                      key: ValueKey('dia-$chave'),
                      button: true,
                      selected: selecionado,
                      onTap: () => escolher(data),
                      label:
                          '${loc.formatFullDate(data)}${atual ? ', hoje' : ''}, $n ${n == 1 ? 'compromisso' : 'compromissos'}',
                      child: ExcludeSemantics(
                        child: InkWell(
                          onTap: () => escolher(data),
                          borderRadius: BorderRadius.circular(30),
                          child: SizedBox(
                            height: altura,
                            child: LayoutBuilder(
                              builder: (ctx, c) {
                                final diametro = math.min(
                                  c.maxWidth - 2,
                                  altura - 15,
                                );
                                return Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned.fill(
                                      bottom: 14,
                                      child: Center(
                                        child: Container(
                                          width: diametro,
                                          height: diametro,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: selecionado ? _azul : null,
                                            border: atual && !selecionado
                                                ? Border.all(color: corMarcador)
                                                : null,
                                          ),
                                          child: Text(
                                            '$numero',
                                            style: TextStyle(
                                              color: selecionado
                                                  ? Colors.white
                                                  : cores.onSurface,
                                              fontWeight: n > 0
                                                  ? FontWeight.w700
                                                  : FontWeight.normal,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (n > 0)
                                      Positioned(
                                        bottom: 0,
                                        child: Container(
                                          height: 12,
                                          alignment: Alignment.center,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.circle,
                                                key: ValueKey('marca-$chave'),
                                                size: 7,
                                                color: corMarcador,
                                              ),
                                              if (n > 1)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 2,
                                                      ),
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      '$n',
                                                      style: TextStyle(
                                                        color: corMarcador,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }
}
