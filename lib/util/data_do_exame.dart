/// Lê o dia civil gravado pela tela de exames, com ou sem o horário.
DateTime? dataDoExame(String valor) {
  final partes = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(?:às\s+)?\d{1,2}:\d{2})?$',
  ).firstMatch(valor.trim());
  if (partes == null) return null;

  final dia = int.parse(partes[1]!);
  final mes = int.parse(partes[2]!);
  final ano = int.parse(partes[3]!);
  final data = DateTime(ano, mes, dia);
  if (data.year != ano || data.month != mes || data.day != dia) return null;
  return data;
}
