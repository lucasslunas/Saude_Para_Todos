typedef AvisoAgendado = ({int id, String? origem});

/// Versões antigas agendavam pelo ID numérico, sem preencher o payload.
bool pertenceAoAlarme(
  AvisoAgendado aviso, {
  required String caminho,
  required int idAntigo,
  Iterable<int> idsConhecidos = const [],
}) {
  final origem = aviso.origem;
  if (origem != null && origem.isNotEmpty) return origem == caminho;
  return aviso.id == idAntigo || idsConhecidos.contains(aviso.id);
}

/// Um erro do aparelho não impede a remoção do registro. Um erro do banco
/// volta ao chamador, que pode restabelecer um aviso silenciado enquanto
/// aguardava a resposta. O retorno indica se o cancelamento local terminou.
Future<bool> excluirRegistroESilenciar({
  required Future<void> Function() excluirRegistro,
  required Future<void> Function() silenciar,
  required bool silenciarEnquantoAguarda,
}) async {
  var silenciou = false;
  Future<void> tentarSilenciar() async {
    try {
      await silenciar();
      silenciou = true;
    } catch (_) {
      // A pendência local permite tentar novamente após a confirmação do banco.
    }
  }

  await Future.wait<void>([
    Future<void>.sync(excluirRegistro),
    if (silenciarEnquantoAguarda) tentarSilenciar(),
  ]);
  if (!silenciou) await tentarSilenciar();
  return silenciou;
}
