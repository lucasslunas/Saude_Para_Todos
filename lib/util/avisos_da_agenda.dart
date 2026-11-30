import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'item_da_agenda.dart';
import 'notificacoes_android_saude.dart';

class AvisosDaAgenda extends ChangeNotifier with WidgetsBindingObserver {
  AvisosDaAgenda({FirebaseAuth? auth, FirebaseFirestore? banco})
    : _auth = auth ?? FirebaseAuth.instance,
      _banco = banco ?? FirebaseFirestore.instance;

  static final instancia = AvisosDaAgenda();
  static const _prefixo = 'saude.agenda.aviso/';
  static const _episodio = 'saude.agenda.estoqueBaixo/';
  static const _canal = AndroidNotificationChannel(
    'agenda_saude',
    'Agenda de saúde',
    description: 'Compromissos e reposição de medicamentos',
    importance: Importance.high,
  );
  static const _detalhes = NotificationDetails(
    android: AndroidNotificationDetails(
      'agenda_saude',
      'Agenda de saúde',
      channelDescription: 'Compromissos e reposição de medicamentos',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_lembrete_saude',
      visibility: NotificationVisibility.private,
    ),
  );
  final FirebaseAuth _auth;
  final FirebaseFirestore _banco;
  final _android = NotificacoesAndroidSaude.instancia;
  final _fontes = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
  StreamSubscription<User?>? _sessao;
  Future<void>? _fila;
  int _geracao = 0;
  String? _uid;
  bool _ativo = false;
  bool aproximado = false;
  final _falhas = <String, String>{};
  String? get mensagem => _falhas.values.isEmpty ? null : _falhas.values.first;
  bool ativoPara(String uid) => _ativo && uid == _uid;
  bool get disponivel => _android.disponivel;
  String _preferencia(String uid) => 'saude.agenda.ativa/$uid';

  // Escritas no inventário local e chamadas ao Android ficam na ordem em que chegaram.
  Future<void> _ordenar(Future<void> Function() acao) {
    final turno = (_fila ?? Future<void>.value()).then((_) => acao());
    final concluido = turno.catchError((Object erro) {});
    _fila = concluido;
    unawaited(
      concluido.then((_) {
        if (identical(_fila, concluido)) {
          _fila = null;
        }
      }),
    );
    return turno;
  }

  void _informar(String fonte, Object erro) {
    _falhas[fonte] = erro is FirebaseException
        ? 'Não foi possível sincronizar $fonte (${erro.code}).'
        : _android.motivoDoAviso(erro);
    notifyListeners();
  }

  void iniciar() {
    if (!disponivel || _sessao != null) {
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _sessao = _auth.authStateChanges().listen((usuario) {
      _recarregar(usuario?.uid);
    }, onError: (Object erro) => _informar('conta', erro));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _sessao != null) {
      _recarregar(_auth.currentUser?.uid);
    }
  }

  void _recarregar(String? uid) {
    final geracao = ++_geracao;
    unawaited(
      _ordenar(() async {
        if (geracao != _geracao) {
          return;
        }
        await _conectar(uid, geracao);
      }).catchError((Object erro) => _informar('agenda', erro)),
    );
  }

  Future<void> configurar(String uid, bool ligar) => _ordenar(() async {
    if (!disponivel || _auth.currentUser?.uid != uid) {
      throw StateError('Entre na conta no Android para configurar os avisos.');
    }
    if (ligar) {
      await _android.preparar(_canal, solicitar: true);
      try {
        await _android.permitirHorarioExato(solicitar: true);
      } on StateError {
        // O Android permite avisos aproximados mesmo sem acesso a horários exatos.
      }
    }
    if (_auth.currentUser?.uid != uid) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_preferencia(uid), ligar)) {
      throw StateError('Não foi possível guardar sua preferência.');
    }
    await _conectar(uid, ++_geracao);
  });

  Future<void> _conectar(String? uid, int geracao) async {
    // A geração já invalida os callbacks anteriores. A limpeza de um canal
    // do Firestore não deve atrasar o cancelamento dos avisos da conta anterior.
    for (final fonte in _fontes) {
      unawaited(fonte.cancel().catchError((Object _) {}));
    }
    _fontes.clear();
    _falhas.clear();
    _uid = uid;
    _ativo = false;
    aproximado = false;
    final prefs = await SharedPreferences.getInstance();
    final ligar = uid != null && prefs.getBool(_preferencia(uid)) == true;
    // Cancela só os IDs da Agenda. Os alarmes diários e o teste do sino usam outros IDs.
    for (final chave in prefs.getKeys().where((k) => k.startsWith(_prefixo))) {
      if (!ligar || !chave.startsWith('$_prefixo$uid/')) {
        await _remover(prefs, chave);
      }
    }
    if (geracao != _geracao || _auth.currentUser?.uid != uid) {
      return;
    }
    if (uid == null || !ligar) {
      notifyListeners();
      return;
    }
    _ativo = true;
    notifyListeners();
    final perfil = _banco.collection('usuarios').doc(uid);
    for (final origem in ['exames', 'agenda', 'medicacoes']) {
      final stream = perfil
          .collection(origem)
          .snapshots(includeMetadataChanges: true);
      _fontes.add(
        stream.listen(
          (foto) {
            unawaited(
              _ordenar(() async {
                if (geracao != _geracao || _auth.currentUser?.uid != uid) {
                  return;
                }
                try {
                  await _sincronizar(uid, origem, foto, prefs, geracao);
                  _falhas.remove(origem);
                } catch (erro) {
                  _informar(origem, erro);
                }
                notifyListeners();
              }),
            );
          },
          onError: (Object erro) {
            if (geracao == _geracao) {
              _informar(origem, erro);
            }
          },
        ),
      );
    }
  }

  Future<void> _remover(SharedPreferences prefs, String chave) async {
    final registro = prefs.getStringList(chave);
    if (registro == null) {
      return;
    }
    final id = int.parse(registro.first);
    await _android.plugin.cancel(id);
    if (!await prefs.remove(chave)) {
      throw StateError('Não foi possível atualizar os avisos locais.');
    }
  }

  Future<int> _reservar(SharedPreferences prefs, String chave) async {
    final anterior = prefs.getStringList(chave);
    if (anterior != null) {
      return int.parse(anterior.first);
    }
    final ocupados = {
      for (final k in prefs.getKeys().where((k) => k.startsWith(_prefixo)))
        int.parse(prefs.getStringList(k)!.first),
    };
    var id = -3 - (chave.hashCode & 0x3fffffff);
    while (ocupados.contains(id)) {
      id = id == -0x80000000 ? -3 : id - 1;
    }
    if (!await prefs.setStringList(chave, ['$id', 'pendente'])) {
      throw StateError('Não foi possível reservar o aviso.');
    }
    return id;
  }

  Future<void> _sincronizar(
    String uid,
    String origem,
    QuerySnapshot<Map<String, dynamic>> foto,
    SharedPreferences prefs,
    int geracao,
  ) async {
    final prefixo = '$_prefixo$uid/$origem/';
    final presentes = {for (final doc in foto.docs) '$prefixo${doc.id}'};
    final removidos = {
      for (final c in foto.docChanges)
        if (c.type == DocumentChangeType.removed) '$prefixo${c.doc.id}',
    };
    for (final chave in prefs.getKeys().where((k) => k.startsWith(prefixo))) {
      if (removidos.contains(chave) ||
          (!foto.metadata.isFromCache && !presentes.contains(chave))) {
        await _remover(prefs, chave);
      }
    }
    final prefixoEpisodio = '$_episodio$uid/';
    if (origem == 'medicacoes') {
      for (final chave in prefs.getKeys().where(
        (k) => k.startsWith(prefixoEpisodio),
      )) {
        final referencia = '$prefixo${chave.substring(prefixoEpisodio.length)}';
        if (removidos.contains(referencia) ||
            (!foto.metadata.isFromCache && !presentes.contains(referencia))) {
          await prefs.remove(chave);
        }
      }
    }
    if (foto.docs.isEmpty) {
      return;
    }
    // Revogar o canal não impede o cancelamento de lembretes que foram editados ou concluídos.
    final itens = <ItemAgenda>[];
    final baixos = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    for (final doc in foto.docs) {
      final chave = '$prefixo${doc.id}';
      if (origem == 'medicacoes') {
        final qtd = doc.data()['estoque'];
        if (qtd is int && qtd >= 0 && qtd <= limiteEstoqueBaixo) {
          if (prefs.getBool('$prefixoEpisodio${doc.id}') != true) {
            baixos.add(doc);
          }
        } else {
          await _remover(prefs, chave);
          await prefs.remove('$prefixoEpisodio${doc.id}');
        }
      } else {
        final item = ItemAgenda.ler(origem, doc.id, doc.data());
        if (item == null || item.concluido || item.antecedencia < 0) {
          await _remover(prefs, chave);
        } else {
          itens.add(item);
        }
      }
    }
    if (baixos.isEmpty && itens.isEmpty) {
      return;
    }
    try {
      await _android.preparar(_canal, solicitar: false);
    } catch (_) {
      for (final item in itens) {
        final chave = '$prefixo${item.id}';
        final anterior = prefs.getStringList(chave);
        if (anterior != null &&
            anterior.length >= 3 &&
            anterior[2] != _conteudo(item)) {
          await _remover(prefs, chave);
        }
      }
      rethrow;
    }
    for (final doc in baixos) {
      if (geracao != _geracao || _auth.currentUser?.uid != uid) {
        return;
      }
      final chave = '$prefixo${doc.id}';
      final id = await _reservar(prefs, chave);
      final qtd = doc.data()['estoque'] as int;
      final nome = (doc.data()['nome'] ?? 'Medicamento').toString();
      await _android.plugin.show(
        id,
        'Reposição de medicamento',
        '$nome · ${qtd == 0 ? 'sem unidades em estoque' : '$qtd em estoque'}. Abra o calendário para programar a compra.',
        _detalhes,
        payload: chave,
      );
      if (!await prefs.setBool('$prefixoEpisodio${doc.id}', true)) {
        throw StateError('Não foi possível registrar o alerta de estoque.');
      }
    }
    if (itens.isEmpty) {
      return;
    }
    final fuso = await _android.fusoDoAparelho();
    final agora = tz.TZDateTime.now(fuso);
    final exato =
        await _android.android.canScheduleExactNotifications() == true;
    aproximado = !exato;
    final pendentes = {
      for (final p in await _android.plugin.pendingNotificationRequests())
        p.id: p.payload,
    };
    for (final item in itens) {
      if (geracao != _geracao || _auth.currentUser?.uid != uid) {
        return;
      }
      final min = item.minuto ?? horaSemHorario * 60;
      final alvo = tz.TZDateTime(
        fuso,
        item.dia.year,
        item.dia.month,
        item.dia.day,
        min ~/ 60,
        min % 60,
      );
      final antecipado = item.antecedencia == 1440
          ? tz.TZDateTime(
              fuso,
              item.dia.year,
              item.dia.month,
              item.dia.day - 1,
              min ~/ 60,
              min % 60,
            )
          : alvo.subtract(Duration(minutes: item.antecedencia));
      final chave = '$prefixo${item.id}';
      final idAnterior = prefs.getStringList(chave);
      final conteudo = _conteudo(item);
      final antecipadoJaProgramado =
          idAnterior != null &&
          idAnterior.length >= 4 &&
          idAnterior[2] == conteudo &&
          idAnterior[3] == '${antecipado.millisecondsSinceEpoch}';
      // Dentro da antecedência, um compromisso novo ainda pode avisar no próprio horário.
      final disparo =
          !antecipado.isAfter(agora) &&
              alvo.isAfter(agora) &&
              !antecipadoJaProgramado
          ? alvo
          : antecipado;
      final assinatura = jsonEncode([
        chave,
        item.titulo,
        item.tipo.name,
        fuso.name,
        disparo.millisecondsSinceEpoch,
        exato,
      ]);
      final id = idAnterior == null ? null : int.parse(idAnterior.first);
      if (id != null && pendentes[id] == assinatura) {
        continue;
      }
      if (!disparo.isAfter(agora)) {
        // Nunca entrega avisos retroativos. Remove um horário antigo que ainda poderia disparar.
        if (id != null &&
            (pendentes.containsKey(id) ||
                idAnterior![1] != assinatura ||
                agora.difference(alvo).inDays >= 7)) {
          await _remover(prefs, chave);
        }
        continue;
      }
      final reservado = id ?? await _reservar(prefs, chave);
      await _android.plugin.zonedSchedule(
        reservado,
        item.titulo,
        '${item.tipo.rotulo} · ${diaBrasileiro(item.dia)}${item.minuto == null ? '' : ' às ${horaDaAgenda(min)}'}.',
        disparo,
        _detalhes,
        payload: assinatura,
        androidScheduleMode: exato
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
      if (!await prefs.setStringList(chave, [
        '$reservado',
        assinatura,
        conteudo,
        '${disparo.millisecondsSinceEpoch}',
      ])) {
        throw StateError('Não foi possível registrar o horário do aviso.');
      }
    }
  }

  String _conteudo(ItemAgenda item) => jsonEncode([
    item.titulo,
    item.tipo.name,
    chaveDia(item.dia),
    item.minuto,
    item.antecedencia,
  ]);

  @override
  void dispose() {
    ++_geracao;
    WidgetsBinding.instance.removeObserver(this);
    _sessao?.cancel();
    for (final fonte in _fontes) {
      fonte.cancel();
    }
    super.dispose();
  }
}
