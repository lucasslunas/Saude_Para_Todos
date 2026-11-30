import 'package:flutter/material.dart' show TimeOfDay;

const diasDaSemana = <int>[7, 1, 2, 3, 4, 5, 6];
const nomesDosDias = <String>[
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
  'Domingo',
];
const diasAbreviados = <String>[
  'Seg',
  'Ter',
  'Qua',
  'Qui',
  'Sex',
  'Sáb',
  'Dom',
];

class RotinaDoAlarme {
  const RotinaDoAlarme({
    required this.titulo,
    required this.horario,
    this.dias = diasDaSemana,
    this.vibrar = true,
    this.som = true,
    this.descricao = '',
    this.medicacaoId,
    this.medicacaoRotulo = '',
  });

  final String titulo, descricao, medicacaoRotulo;
  final String? medicacaoId;
  final TimeOfDay horario;
  final List<int> dias;
  final bool vibrar, som;

  factory RotinaDoAlarme.ler(Map<String, dynamic> dados) {
    final brutos = dados['diasSemana'];
    final dias = brutos is List
        ? diasDaSemana.where(brutos.contains).toList()
        : diasDaSemana;
    return RotinaDoAlarme(
      titulo: (dados['titulo'] ?? 'Lembrete').toString(),
      descricao: (dados['descricao'] ?? '').toString(),
      horario: _lerHorario(dados),
      dias: dias,
      vibrar: dados['vibrar'] != false,
      som: dados['som'] != false,
      medicacaoId: dados['medicacaoId'] is String ? dados['medicacaoId'] : null,
      medicacaoRotulo: (dados['medicacaoRotulo'] ?? '').toString(),
    );
  }

  static TimeOfDay _lerHorario(Map<String, dynamic> dados) {
    final h = dados['horaInt'], m = dados['minutoInt'];
    if (h is int && m is int && h >= 0 && h < 24 && m >= 0 && m < 60) {
      return TimeOfDay(hour: h, minute: m);
    }
    final partes = RegExp(
      r'(\d{1,2})\s*:\s*(\d{2})\s*([ap]m)?',
      caseSensitive: false,
    ).firstMatch((dados['hora'] ?? '').toString());
    if (partes != null) {
      var h = int.parse(partes[1]!);
      final m = int.parse(partes[2]!);
      final periodo = partes[3]?.toLowerCase();
      if (periodo != null) {
        h = h % 12 + (periodo == 'pm' ? 12 : 0);
      }
      if (h < 24 && m < 60) {
        return TimeOfDay(hour: h, minute: m);
      }
    }
    return const TimeOfDay(hour: 8, minute: 0);
  }

  String get horaTexto =>
      '${horario.hour.toString().padLeft(2, '0')}:${horario.minute.toString().padLeft(2, '0')}';
  bool get diaria => dias.length == 7;
  String get repeticao {
    if (diaria) {
      return 'Todos os dias';
    }
    if (dias.isEmpty) {
      return 'Escolha os dias';
    }
    if (dias.length == 5 && !dias.contains(6) && !dias.contains(7)) {
      return 'Seg a sex';
    }
    return diasDaSemana
        .where(dias.contains)
        .map((d) => diasAbreviados[d - 1])
        .join(' · ');
  }

  Map<String, dynamic> toMap() => {
    'titulo': titulo,
    'descricao': descricao,
    'hora': horaTexto,
    'horaInt': horario.hour,
    'minutoInt': horario.minute,
    'diasSemana': diasDaSemana.where(dias.contains).toList(),
    'vibrar': vibrar,
    'som': som,
    'medicacaoId': medicacaoId,
    'medicacaoRotulo': medicacaoRotulo,
  };

  DateTime? proxima(DateTime agora) {
    for (var delta = 0; delta <= 7; delta++) {
      final data = DateTime(
        agora.year,
        agora.month,
        agora.day + delta,
        horario.hour,
        horario.minute,
      );
      if (data.isAfter(agora) && dias.contains(data.weekday)) {
        return data;
      }
    }
    return null;
  }

  String quando(DateTime agora) {
    final data = proxima(agora);
    if (data == null) {
      return 'Sem dia programado';
    }
    final diasAte = DateTime.utc(
      data.year,
      data.month,
      data.day,
    ).difference(DateTime.utc(agora.year, agora.month, agora.day)).inDays;
    if (diasAte == 0) {
      return 'Hoje';
    }
    if (diasAte == 1) {
      return 'Amanhã';
    }
    return nomesDosDias[data.weekday - 1];
  }
}
