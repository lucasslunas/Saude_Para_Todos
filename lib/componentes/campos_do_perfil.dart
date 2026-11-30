import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'formulario_saude.dart';

import '../util/perfil_de_saude.dart';

const _azulSaude = Color(0xFF1E5EFE);
const _azulClaro = Color(0xFF9ABCFF);
const _painelEscuro = Color(0xFF1E293B);

Color azulDeFocoDoPerfil(Brightness brilho) =>
    brilho == Brightness.dark ? azulSaudeEscuro : azulSaude;

class FormularioDePerfil extends StatelessWidget {
  const FormularioDePerfil({
    super.key,
    this.appBar,
    this.botao,
    this.margemLateral = 16,
    required this.corpo,
  });

  final PreferredSizeWidget? appBar;
  final Widget? botao;
  final double margemLateral;
  final Widget Function(BuildContext context, Widget? botaoEmLinha) corpo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final azul = azulDeFocoDoPerfil(tema.brightness);
    final tela = MediaQuery.of(context);
    final teclado = tela.viewInsets.bottom;
    final alturaLivre =
        tela.size.height -
        tela.padding.top -
        teclado -
        (appBar?.preferredSize.height ?? 0);
    // Em janelas muito baixas, deixe o botão rolar para dar espaço ao campo.
    final fixarBotao =
        botao != null &&
        teclado > 0 &&
        alturaLivre >= kMinInteractiveDimension * 2 + tela.textScaler.scale(24);

    return Theme(
      data: tema.copyWith(
        textSelectionTheme: tema.textSelectionTheme.copyWith(
          cursorColor: azul,
          selectionHandleColor: azul,
          selectionColor: azul.withValues(alpha: 0.25),
        ),
        inputDecorationTheme: tema.inputDecorationTheme.copyWith(
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: azul, width: 2),
          ),
          errorMaxLines: 4,
        ),
      ),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barrasDoFormulario(tema),
        child: Scaffold(
          appBar: appBar,
          resizeToAvoidBottomInset: true,
          backgroundColor: tema.scaffoldBackgroundColor,
          body: SafeArea(
            top: appBar == null,
            child: Builder(
              builder: (context) => corpo(context, fixarBotao ? null : botao),
            ),
          ),
          bottomNavigationBar: fixarBotao
              ? Padding(
                  padding: EdgeInsets.only(bottom: teclado),
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    minimum: EdgeInsets.fromLTRB(
                      margemLateral,
                      4,
                      margemLateral,
                      8,
                    ),
                    child: botao!,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

ThemeData _temaDosSeletores(BuildContext context) {
  final tema = Theme.of(context);
  final escuro = tema.brightness == Brightness.dark;
  final painel = escuro ? _painelEscuro : Colors.white;
  final cores = tema.colorScheme.copyWith(
    primary: escuro ? _azulClaro : _azulSaude,
    onPrimary: escuro ? const Color(0xFF122548) : Colors.white,
    surface: painel,
    surfaceContainerHigh: painel,
    surfaceContainerHighest: escuro
        ? const Color(0xFF28384C)
        : const Color(0xFFF1F5F9),
    onSurface: escuro ? Colors.white : const Color(0xFF0F172A),
    onSurfaceVariant: escuro ? Colors.white70 : const Color(0xFF475569),
  );
  return tema.copyWith(
    colorScheme: cores,
    datePickerTheme: tema.datePickerTheme.copyWith(
      backgroundColor: painel,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: escuro ? const Color(0xFF243C68) : _azulSaude,
      headerForegroundColor: Colors.white,
    ),
    dialogTheme: tema.dialogTheme.copyWith(
      backgroundColor: painel,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

/// Atualiza a idade na meia-noite local e ao voltar para o aplicativo.
class IdadeDoPerfil extends StatefulWidget {
  const IdadeDoPerfil({
    super.key,
    required this.nascimento,
    required this.builder,
    this.agora = DateTime.now,
  });

  final DateTime nascimento;
  final Widget Function(String idade) builder;
  final DateTime Function() agora;

  @override
  State<IdadeDoPerfil> createState() => _IdadeDoPerfilState();
}

class _IdadeDoPerfilState extends State<IdadeDoPerfil>
    with WidgetsBindingObserver {
  Timer? _viradaDoDia;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _marcarMeiaNoite();
  }

  void _marcarMeiaNoite() {
    _viradaDoDia?.cancel();
    final agora = widget.agora().toLocal();
    final amanha = DateTime(agora.year, agora.month, agora.day + 1);
    _viradaDoDia = Timer(amanha.difference(agora), _atualizar);
  }

  void _atualizar() {
    setState(() {});
    _marcarMeiaNoite();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _atualizar();
    }
  }

  @override
  void dispose() {
    _viradaDoDia?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anos = idadeEmAnos(widget.nascimento, widget.agora().toLocal());
    return anos == null
        ? const SizedBox.shrink()
        : widget.builder(idadePorExtenso(anos));
  }
}

class CampoNascimento extends StatelessWidget {
  const CampoNascimento({
    super.key,
    required this.valor,
    required this.onChanged,
  });

  final DateTime? valor;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final data = valor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CampoDeEscolha(
          rotulo: 'Data de nascimento (opcional)',
          conteudo: data == null
              ? 'DD/MM/AAAA'
              : MaterialLocalizations.of(context).formatCompactDate(data),
          icone: Icons.calendar_month_outlined,
          onTap: () async {
            final hoje = DateUtils.dateOnly(DateTime.now());
            final resultado = await showDatePicker(
              context: context,
              firstDate: DateTime(1),
              lastDate: hoje,
              initialDate: data != null && !data.isAfter(hoje) ? data : hoje,
              initialDatePickerMode: DatePickerMode.year,
              helpText: 'Data de nascimento',
              fieldLabelText: 'Data de nascimento',
              fieldHintText: 'DD/MM/AAAA',
              errorFormatText: 'Digite uma data válida.',
              errorInvalidText: 'Escolha hoje ou uma data anterior.',
              builder: (context, calendario) =>
                  Theme(data: _temaDosSeletores(context), child: calendario!),
            );
            if (resultado != null && context.mounted) {
              onChanged(resultado);
            }
          },
        ),
        if (data != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              IdadeDoPerfil(
                nascimento: data,
                builder: (idade) => Text('Idade atual: $idade'),
              ),
              TextButton(
                onPressed: () => onChanged(null),
                style: TextButton.styleFrom(
                  foregroundColor:
                      Theme.of(context).brightness == Brightness.dark
                      ? _azulClaro
                      : _azulSaude,
                ),
                child: const Text('Remover data'),
              ),
            ],
          ),
      ],
    );
  }
}

class CampoCondicoesCronicas extends StatelessWidget {
  const CampoCondicoesCronicas({
    super.key,
    required this.valor,
    required this.onChanged,
  });

  final List<String> valor;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) => _CampoDeEscolha(
    rotulo: 'Condições crônicas',
    conteudo: valor.isEmpty ? 'Selecionar condições' : valor.join(' • '),
    icone: Icons.arrow_drop_down,
    onTap: () async {
      final escolhidas = await showDialog<List<String>>(
        context: context,
        builder: (context) => Theme(
          data: _temaDosSeletores(context),
          child: _SeletorDeCondicoes(selecionadas: valor),
        ),
      );
      if (escolhidas != null && context.mounted) {
        onChanged(escolhidas);
      }
    },
  );
}

class _CampoDeEscolha extends StatelessWidget {
  const _CampoDeEscolha({
    required this.rotulo,
    required this.conteudo,
    required this.icone,
    required this.onTap,
  });

  final String rotulo;
  final String conteudo;
  final IconData icone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final escuro = tema.brightness == Brightness.dark;
    final raio = BorderRadius.circular(8);
    final borda = OutlineInputBorder(
      borderRadius: raio,
      borderSide: const BorderSide(color: Colors.blue),
    );
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: raio,
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: rotulo,
            floatingLabelStyle: TextStyle(
              color: escuro ? _azulClaro : Colors.blue.shade800,
            ),
            constraints: const BoxConstraints(minHeight: 58),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 16,
            ),
            filled: escuro,
            fillColor: _painelEscuro,
            border: borda,
            enabledBorder: borda,
            suffixIcon: Icon(icone, color: Colors.blue),
          ),
          child: Text(
            conteudo,
            style: tema.textTheme.titleMedium?.copyWith(
              color: escuro ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }
}

class _SeletorDeCondicoes extends StatefulWidget {
  const _SeletorDeCondicoes({required this.selecionadas});
  final List<String> selecionadas;

  @override
  State<_SeletorDeCondicoes> createState() => _SeletorDeCondicoesState();
}

class _SeletorDeCondicoesState extends State<_SeletorDeCondicoes> {
  final _outra = TextEditingController();
  late final List<String> _escolhidas = [...widget.selecionadas];
  late final List<String> _opcoes = condicoesSemRepeticao([
    ...condicoesCronicas,
    ...widget.selecionadas,
  ]);

  void _adicionarOutra() {
    final valores = condicoesSemRepeticao([_outra.text]);
    if (valores.isEmpty) {
      return;
    }
    final nome = valores.single;
    setState(() {
      final chave = chaveDaCondicao(nome);
      final reconhecido = _opcoes.firstWhere(
        (opcao) => chaveDaCondicao(opcao) == chave,
        orElse: () => nome,
      );
      if (!_opcoes.contains(reconhecido)) {
        _opcoes.add(reconhecido);
      }
      if (!_escolhidas.contains(reconhecido)) {
        _escolhidas.add(reconhecido);
      }
      _outra.clear();
    });
  }

  @override
  void dispose() {
    _outra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Condições crônicas'),
    scrollable: true,
    contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in _opcoes)
            CheckboxListTile(
              title: Text(item),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _escolhidas.contains(item),
              onChanged: (marcado) => setState(() {
                if (marcado == true) {
                  _escolhidas.add(item);
                } else {
                  _escolhidas.remove(item);
                }
              }),
            ),
          TextField(
            controller: _outra,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Outra condição',
              suffixIcon: IconButton(
                tooltip: 'Adicionar condição',
                icon: const Icon(Icons.add),
                onPressed: _adicionarOutra,
              ),
            ),
            onSubmitted: (_) => _adicionarOutra(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          _adicionarOutra();
          Navigator.pop(context, _escolhidas);
        },
        child: const Text('Confirmar'),
      ),
    ],
  );
}
