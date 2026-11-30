import 'data_do_exame.dart';

const limiteEstoqueBaixo = 5;
const horaSemHorario = 9;

String localDoExame(Object? valor) {
  final local = (valor ?? '').toString().trim();
  return local.toLowerCase() == 'local a definir' ? '' : local;
}

enum TipoAgenda {
  exame('Exame ou consulta'),
  tarefa('Tarefa'),
  lembrete('Lembrete'),
  compra('Compra'),
  dataImportante('Data importante');

  const TipoAgenda(this.rotulo);
  final String rotulo;
  bool get temConclusao => this == tarefa || this == compra || this == exame;
}

String chaveDia(DateTime data) =>
    '${data.year.toString().padLeft(4, '0')}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';

String diaBrasileiro(DateTime data) =>
    '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year}';

String horaDaAgenda(int minuto) =>
    '${(minuto ~/ 60).toString().padLeft(2, '0')}:${(minuto % 60).toString().padLeft(2, '0')}';

int? minutoDoExame(String texto) {
  final hora = RegExp(
    r'\s(?:às\s+)?(\d{1,2}):(\d{2})$',
  ).firstMatch(texto.trim());
  if (hora == null) {
    return null;
  }
  final h = int.parse(hora[1]!);
  final m = int.parse(hora[2]!);
  return h < 24 && m < 60 ? h * 60 + m : null;
}

// -1 desliga o aviso. Valores desconhecidos recebem o padrão do tipo.
const opcoesDeAviso = <int, String>{
  -1: 'Sem aviso',
  0: 'No horário',
  30: '30 minutos antes',
  60: '1 hora antes',
  1440: '1 dia antes',
};
int avisoDaAgenda(Object? valor, int padrao) =>
    opcoesDeAviso.containsKey(valor) ? valor as int : padrao;

class ItemAgenda {
  const ItemAgenda({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.dia,
    required this.minuto,
    required this.antecedencia,
    this.local = '',
    this.concluido = false,
    this.medicacaoId,
  });

  final String id, titulo, local;
  final TipoAgenda tipo;
  final DateTime dia;
  final int? minuto;
  final int antecedencia;
  final bool concluido;
  final String? medicacaoId;

  static ItemAgenda? ler(String origem, String id, Map<String, dynamic> dados) {
    final exame = origem == 'exames';
    final bruto = (dados[exame ? 'data' : 'dia'] ?? '').toString();
    DateTime? dia;
    if (exame) {
      dia = dataDoExame(bruto);
    } else {
      final partes = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(bruto);
      if (partes != null) {
        dia = dataDoExame('${partes[3]}/${partes[2]}/${partes[1]}');
      }
    }
    if (dia == null) {
      return null;
    }
    final minutoBruto = exame ? minutoDoExame(bruto) : dados['minuto'];
    final minuto = minutoBruto is int && minutoBruto >= 0 && minutoBruto < 1440
        ? minutoBruto
        : null;
    final tipo = exame
        ? TipoAgenda.exame
        : TipoAgenda.values.firstWhere(
            (t) => t != TipoAgenda.exame && t.name == dados['tipo'],
            orElse: () => TipoAgenda.lembrete,
          );
    final titulo = (dados[exame ? 'nome' : 'titulo'] ?? '').toString().trim();
    return ItemAgenda(
      id: id,
      tipo: tipo,
      titulo: titulo.isEmpty ? tipo.rotulo : titulo,
      dia: dia,
      minuto: minuto,
      antecedencia: avisoDaAgenda(dados['antecedenciaMin'], 0),
      local: exame ? localDoExame(dados['local']) : '',
      concluido: tipo.temConclusao && dados['concluido'] == true,
      medicacaoId: dados['medicacaoId'] is String
          ? dados['medicacaoId'] as String
          : null,
    );
  }

  static int comparar(ItemAgenda a, ItemAgenda b) {
    var ordem = a.dia.compareTo(b.dia);
    if (ordem != 0) {
      return ordem;
    }
    ordem = (a.minuto ?? 1440).compareTo(b.minuto ?? 1440);
    if (ordem != 0) {
      return ordem;
    }
    ordem = a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase());
    return ordem != 0 ? ordem : a.id.compareTo(b.id);
  }
}
