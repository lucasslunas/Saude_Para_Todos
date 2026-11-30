/// Retorna a quantidade que deve ser somada ao estoque da medicação vinculada.
int variacaoDoEstoque({
  required int estoque,
  required bool confirmar,
  required bool debitouNaConfirmacao,
}) {
  if (estoque < 0) throw const FormatException('Estoque inválido');
  if (confirmar) return estoque > 0 ? -1 : 0;
  return debitouNaConfirmacao ? 1 : 0;
}
