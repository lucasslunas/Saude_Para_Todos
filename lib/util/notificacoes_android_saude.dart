import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart' show FlutterTimezone;
import 'package:timezone/data/latest_all.dart' as dados;
import 'package:timezone/timezone.dart' as tz;

class NotificacoesAndroidSaude {
  NotificacoesAndroidSaude._();
  static final instancia = NotificacoesAndroidSaude._();
  final plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _inicializacao;
  bool _pronto = false;

  Future<void> _inicializarNotificacoes() async {
    dados.initializeTimeZones();

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('ic_lembrete_saude');

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );

    final pronto = await plugin.initialize(initSettings);
    if (pronto != true) {
      throw StateError('Não foi possível inicializar as notificações.');
    }
  }

  Future<void> _prepararPlugin() async {
    if (_pronto) {
      return;
    }
    final preparo = _inicializacao ??= _inicializarNotificacoes();
    try {
      await preparo;
      _pronto = true;
    } finally {
      if (identical(_inicializacao, preparo)) {
        _inicializacao = null;
      }
    }
  }

  bool get disponivel =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin get android {
    final implementacao = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (implementacao == null) {
      throw StateError('Notificações do Android indisponíveis.');
    }
    return implementacao;
  }

  Future<void> preparar(
    AndroidNotificationChannel canal, {
    required bool solicitar,
  }) async {
    if (!disponivel) {
      throw StateError(
        'O agendamento local desta tela está disponível no Android.',
      );
    }
    await _prepararPlugin();
    final plataforma = android;
    if (await plataforma.areNotificationsEnabled() != true) {
      if (solicitar) {
        await plataforma.requestNotificationsPermission();
      }
      if (await plataforma.areNotificationsEnabled() != true) {
        throw StateError(
          'Permita as notificações em Informações do app > Notificações.',
        );
      }
    }
    await plataforma.createNotificationChannel(canal);
    final canais = await plataforma.getNotificationChannels();
    if (canais != null &&
        canais.any(
          (c) => c.id == canal.id && c.importance == Importance.none,
        )) {
      throw StateError(
        'Ative o canal ${canal.name} em Informações do app > Notificações.',
      );
    }
  }

  Future<void> permitirHorarioExato({required bool solicitar}) async {
    final plataforma = android;
    if (await plataforma.canScheduleExactNotifications() == true) {
      return;
    }
    if (solicitar) {
      await plataforma.requestExactAlarmsPermission();
    }
    if (await plataforma.canScheduleExactNotifications() != true) {
      throw StateError(
        'Permita Alarmes e lembretes no acesso especial do Android e tente de novo.',
      );
    }
  }

  Future<tz.Location> fusoDoAparelho() async {
    final fuso = await FlutterTimezone.getLocalTimezone();
    final nome = fuso.identifier;
    try {
      return tz.getLocation(nome);
    } on tz.LocationNotFoundException {
      // Alguns aparelhos devolvem um deslocamento fixo aceito pelo Android/ZoneId.
      final partes = RegExp(
        r'^(?:UTC|GMT)([+-])(\d{2}):(\d{2})$',
      ).firstMatch(nome);
      if (partes != null) {
        final horas = int.parse(partes.group(2)!);
        final minutos = int.parse(partes.group(3)!);
        if (horas <= 18 && minutos < 60 && (horas != 18 || minutos == 0)) {
          final sinal = partes.group(1) == '-' ? -1 : 1;
          final deslocamento =
              sinal * Duration(hours: horas, minutes: minutos).inMilliseconds;
          return tz.Location(nome, [], [], [
            tz.TimeZone(deslocamento, isDst: false, abbreviation: nome),
          ]);
        }
      }
      throw StateError(
        'O fuso horário do Android ($nome) não foi reconhecido. Confira Data e hora.',
      );
    }
  }

  Future<T> etapa<T>(String nome, Future<T> Function() operacao) async {
    try {
      return await operacao();
    } catch (erro) {
      throw StateError('$nome. ${motivoDoAviso(erro)}');
    }
  }

  bool acessoExatoNegado(PlatformException e) =>
      e.code == 'exact_alarms_not_permitted' ||
      (e.message ?? '').contains('SCHEDULE_EXACT_ALARM');

  Future<AndroidScheduleMode> modoDisponivel({required bool solicitar}) async {
    final plataforma = android;
    final exato = await etapa('Verificar o acesso a alarmes exatos', () async {
      if (await plataforma.canScheduleExactNotifications() == true) {
        return true;
      }
      if (solicitar) {
        try {
          await plataforma.requestExactAlarmsPermission();
        } on PlatformException catch (e) {
          if (!acessoExatoNegado(e)) {
            rethrow;
          }
        }
      }
      return await plataforma.canScheduleExactNotifications() == true;
    });
    return exato
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  String motivoDoAviso(Object erro) {
    if (erro is StateError) {
      return erro.message;
    }
    if (erro is MissingPluginException) {
      return 'A integração Android está indisponível. Instale a compilação atualizada do app.';
    }
    if (erro is PlatformException) {
      if (erro.code == 'exact_alarms_not_permitted') {
        return 'Permita Alarmes e lembretes no acesso especial do Android.';
      }
      if (erro.code == 'invalid_icon') {
        return 'O APK não encontrou o ícone do lembrete (invalid_icon). Confira o arquivo ic_lembrete_saude.xml na compilação.';
      }
      final bruto = erro.message?.trim();
      final mensagem =
          (bruto != null && bruto.isNotEmpty
                  ? bruto
                  : (erro.details is String ? erro.details as String : ''))
              .trim()
              .split('\n')
              .first
              .trim();
      final detalhe = mensagem.length > 240
          ? '${mensagem.substring(0, 240)}…'
          : mensagem;
      final resposta = detalhe.isEmpty
          ? 'O Android devolveu “${erro.code}” sem detalhe adicional.'
          : 'Android (${erro.code}): $detalhe';
      if (RegExp(
        r'TypeToken|type argument|generic signature|JsonIOException',
        caseSensitive: false,
      ).hasMatch(mensagem)) {
        return '$resposta Verifique a versão do plugin e as regras de release usadas no APK.';
      }
      return resposta;
    }
    final detalhe = erro.toString().split('\n').first;
    return detalhe.length > 200 ? '${detalhe.substring(0, 200)}…' : detalhe;
  }
}
