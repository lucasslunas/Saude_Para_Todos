/// Opções do cadastro e da edição. Os nomes também identificam as categorias em Dicas.
const condicoesCronicas = <String>[
  'Diabetes',
  'Hipertensão',
  'Colesterol Alto',
  'Asma',
  'Doença renal crônica',
];

String chaveDaCondicao(String valor) =>
    valor.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String _nomeDaCondicao(String valor) {
  final chave = chaveDaCondicao(valor);
  for (final nome in condicoesCronicas) {
    if (chaveDaCondicao(nome) == chave) {
      return nome;
    }
  }
  return switch (chave) {
    'hipertensao' ||
    'hipertensão arterial' ||
    'hipertensao arterial' => 'Hipertensão',
    'doenca renal cronica' || 'drc' => 'Doença renal crônica',
    _ => valor.trim(),
  };
}

List<String> condicoesSemRepeticao(Iterable<String> nomes) {
  final resultado = <String>[];
  final vistos = <String>{};
  for (final nome in nomes) {
    final valor = _nomeDaCondicao(nome);
    if (valor.isNotEmpty && vistos.add(chaveDaCondicao(valor))) {
      resultado.add(valor);
    }
  }
  return resultado;
}

List<String> condicoesDoPerfil(Map<String, dynamic>? dados) {
  final lista = dados?['doencasCronicas'];
  if (lista is List) {
    final validas = condicoesSemRepeticao(lista.whereType<String>());
    if (lista.isEmpty || validas.isNotEmpty) {
      return validas;
    }
  }
  final antiga = dados?['doencaCronica'];
  return antiga is String ? condicoesSemRepeticao([antiga]) : [];
}

Map<String, dynamic> camposDasCondicoes(Iterable<String> nomes) {
  final condicoes = condicoesSemRepeticao(nomes);
  return {
    'doencasCronicas': condicoes,
    // Versões anteriores do app leem apenas a primeira condição.
    'doencaCronica': condicoes.firstOrNull,
  };
}

Set<String> categoriasDeDicas(Iterable<String> condicoes) {
  final categorias = <String>{};
  for (final nome in condicoes) {
    final categoria = switch (chaveDaCondicao(nome)) {
      'diabetes tipo 1' ||
      'diabetes tipo 2' ||
      'diabetes mellitus tipo 1' ||
      'diabetes mellitus tipo 2' => 'Diabetes',
      _ => _nomeDaCondicao(nome),
    };
    if (condicoesCronicas.contains(categoria)) {
      categorias.add(categoria);
    }
  }
  return categorias;
}

// A data de nascimento é um dia do calendário, sem hora ou fuso.
String nascimentoParaBanco(DateTime data) =>
    '${data.year.toString().padLeft(4, '0')}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';

DateTime? nascimentoDoPerfil(Object? valor, {DateTime? hoje}) {
  if (valor is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(valor)) {
    return null;
  }
  final data = DateTime.tryParse(valor);
  if (data == null ||
      data.year < 1 ||
      nascimentoParaBanco(data) != valor ||
      idadeEmAnos(data, hoje ?? DateTime.now()) == null) {
    return null;
  }
  return data;
}

int? idadeEmAnos(DateTime nascimento, DateTime hoje) {
  var anos = hoje.year - nascimento.year;
  if (hoje.month < nascimento.month ||
      (hoje.month == nascimento.month && hoje.day < nascimento.day)) {
    anos--;
  }
  return anos < 0 ? null : anos;
}

String idadePorExtenso(int anos) => anos == 1 ? '1 ano' : '$anos anos';
