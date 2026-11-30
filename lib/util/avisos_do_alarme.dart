import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'exclusao_do_alarme.dart';
import 'notificacoes_android_saude.dart';
import 'rotina_do_alarme.dart';

class AvisosDoAlarme {
  static final _android = NotificacoesAndroidSaude.instancia;
  static Future<void>? _fila;

  // Reserva IDs e instala os alarmes em ordem, inclusive se a solicitação anterior falhar.
  static Future<T> emFila<T>(Future<T> Function() executar) async {
    final anterior = _fila;
    final atual = Completer<void>();
    _fila = atual.future;
    try {
      if (anterior != null) {
        await anterior;
      }
      return await executar();
    } finally {
      atual.complete();
      if (identical(_fila, atual.future)) {
        _fila = null;
      }
    }
  }

  static AndroidNotificationChannel canal(bool vibrar, bool som) {
    final padrao = vibrar && som;
    final modo = som ? 'Som' : 'Sem som';
    final nome = padrao
        ? 'Lembretes de Medicamentos'
        : 'Lembretes · $modo${vibrar ? ' e vibração' : ' sem vibração'}';
    final id = padrao
        ? 'canal_alarmes_saude'
        : 'canal_alarmes_saude_s${som ? 1 : 0}_v${vibrar ? 1 : 0}';
    return AndroidNotificationChannel(
      id,
      nome,
      description: 'Avisos programados na tela Meus Alarmes',
      importance: Importance.max,
      playSound: som,
      enableVibration: vibrar,
    );
  }

  static NotificationDetails detalhes(AndroidNotificationChannel canal) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          canal.id,
          canal.name,
          channelDescription: canal.description,
          icon: 'ic_lembrete_saude',
          importance: Importance.max,
          priority: Priority.high,
          playSound: canal.playSound,
          enableVibration: canal.enableVibration,
        ),
      );

  static int _id(String chave) {
    // Hash determinístico de 31 bits. A agenda reserva os negativos.
    var hash = 5381;
    for (final unidade in chave.codeUnits) {
      hash = ((hash * 33) ^ unidade) & 0x7fffffff;
    }
    return hash;
  }

  static Future<List<AvisoAgendado>> pendentes() async {
    final pedidos = await _android.etapa(
      'Ler os alarmes salvos no Android',
      _android.android.pendingNotificationRequests,
    );
    return [for (final p in pedidos) (id: p.id, origem: p.payload)];
  }

  static Future<AndroidScheduleMode> disparar({
    required int id,
    required String titulo,
    required String texto,
    required tz.TZDateTime data,
    required NotificationDetails detalhes,
    required AndroidScheduleMode modo,
    DateTimeComponents? repetir,
    String? origem,
  }) async {
    Future<void> enviar(AndroidScheduleMode modo) =>
        _android.plugin.zonedSchedule(
          id,
          titulo,
          texto,
          data,
          detalhes,
          payload: origem,
          androidScheduleMode: modo,
          matchDateTimeComponents: repetir,
        );
    try {
      await enviar(modo);
      return modo;
    } on PlatformException catch (e) {
      // O acesso especial pode mudar depois da consulta e antes do AlarmManager.
      if (modo != AndroidScheduleMode.exactAllowWhileIdle ||
          !_android.acessoExatoNegado(e)) {
        rethrow;
      }
      await enviar(AndroidScheduleMode.inexactAllowWhileIdle);
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
  }

  static Future<({bool exato, List<int> anteriores})> agendar({
    required String caminho,
    required int idLegado,
    required RotinaDoAlarme rotina,
    required bool Function() contaAtual,
    required bool solicitar,
  }) => emFila(() async {
    if (rotina.dias.isEmpty) {
      throw StateError('Escolha pelo menos um dia para o alarme.');
    }
    final c = canal(rotina.vibrar, rotina.som);
    await _android.etapa(
      'Preparar notificações',
      () => _android.preparar(c, solicitar: solicitar),
    );
    var modo = await _android.modoDisponivel(solicitar: solicitar);
    final zona = await _android.etapa(
      'Ler o fuso do celular',
      _android.fusoDoAparelho,
    );
    final agora = tz.TZDateTime.now(zona);
    final todos = await pendentes();
    final anteriores = {
      for (final a in todos)
        if (pertenceAoAlarme(a, caminho: caminho, idAntigo: idLegado)) a.id,
    };
    final ocupados = {
      for (final a in todos)
        if (!anteriores.contains(a.id)) a.id,
    };
    final tentados = <int>{};
    final escolhidos = <int>{};
    // Dias diferentes têm pedidos independentes. Alterações usam IDs novos antes de retirar a série antiga.
    final partes = jsonEncode([
      caminho,
      rotina.titulo,
      rotina.descricao,
      rotina.horaTexto,
      c.id,
    ]);
    try {
      for (final dia in rotina.diaria ? [0] : rotina.dias) {
        if (!contaAtual()) {
          throw StateError('A conta mudou durante o agendamento.');
        }
        var id = _id('$partes/$dia');
        while (ocupados.contains(id) || escolhidos.contains(id)) {
          id = (id + 1) & 0x7fffffff;
        }
        escolhidos.add(id);
        final delta = dia == 0 ? 0 : (dia - agora.weekday + 7) % 7;
        tz.TZDateTime horario(int offset) => tz.TZDateTime(
          zona,
          agora.year,
          agora.month,
          agora.day + offset,
          rotina.horario.hour,
          rotina.horario.minute,
        );
        var data = horario(delta);
        if (!data.isAfter(agora)) {
          data = horario(delta + (dia == 0 ? 1 : 7));
        }
        tentados.add(id);
        modo = await _android.etapa(
          'Programar o horário no Android',
          () => disparar(
            id: id,
            titulo: rotina.titulo,
            texto: rotina.descricao.isEmpty
                ? 'Abra o Saúde Para Todos para confirmar o lembrete.'
                : rotina.descricao,
            data: data,
            detalhes: detalhes(c),
            modo: modo,
            origem: caminho,
            repetir: dia == 0
                ? DateTimeComponents.time
                : DateTimeComponents.dayOfWeekAndTime,
          ),
        );
      }
      final registrados = await pendentes();
      final confirmados = {
        for (final p in registrados)
          if (p.origem == caminho) p.id,
      };
      if (!confirmados.containsAll(escolhidos)) {
        throw StateError(
          'O Android não confirmou todos os horários. Tente reagendar.',
        );
      }
      if (!contaAtual()) {
        throw StateError('A conta mudou durante o agendamento.');
      }
      for (final id in anteriores.difference(escolhidos)) {
        await _android.etapa(
          'Remover o horário anterior',
          () => _android.android.cancel(id),
        );
      }
    } catch (erro) {
      Object? falha;
      for (final id in tentados.difference(anteriores)) {
        try {
          await _android.android.cancel(id);
        } catch (e) {
          falha = e;
        }
      }
      if (falha != null) {
        throw StateError(
          '${_android.motivoDoAviso(erro)} Confira os avisos deste aparelho: ${_android.motivoDoAviso(falha)}',
        );
      }
      rethrow;
    }
    return (
      exato: modo == AndroidScheduleMode.exactAllowWhileIdle,
      anteriores: anteriores.toList(),
    );
  });
}
