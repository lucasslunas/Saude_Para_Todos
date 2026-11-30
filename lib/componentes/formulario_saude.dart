import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const azulSaude = Color(0xFF1E5EFE);
const azulSaudeEscuro = Color(0xFF9ABCFF);
const verdeAviso = Color(0xFF22633E);
const vermelhoAviso = Color(0xFF9F303A);
const ambarAviso = Color(0xFF79520C);

ThemeData temaDoAplicativo(Brightness brilho) {
  final escuro = brilho == Brightness.dark;
  final azul = escuro ? azulSaudeEscuro : azulSaude;
  final contraste = escuro ? const Color(0xFF102446) : Colors.white;
  final cores = ColorScheme.fromSeed(
    seedColor: azulSaude,
    brightness: brilho,
  ).copyWith(primary: azul, onPrimary: contraste);
  return ThemeData(
    useMaterial3: true,
    brightness: brilho,
    colorScheme: cores,
    primaryColor: azulSaude,
    scaffoldBackgroundColor: escuro
        ? const Color(0xFF0F172A)
        : const Color(0xFFF8F9FA),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: azul,
      selectionHandleColor: azul,
      selectionColor: azul.withValues(alpha: 0.25),
    ),
    snackBarTheme: const SnackBarThemeData(
      contentTextStyle: TextStyle(color: Colors.white, fontSize: 14),
      actionTextColor: Colors.white,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: escuro ? const Color(0xFF1E293B) : Colors.white,
      dialHandColor: azul,
      hourMinuteColor: WidgetStateColor.resolveWith(
        (estados) => estados.contains(WidgetState.selected)
            ? azul
            : cores.surfaceContainer,
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
        (estados) => estados.contains(WidgetState.selected)
            ? contraste
            : cores.onSurface,
      ),
      inputDecorationTheme: InputDecorationTheme(
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: azul, width: 2),
        ),
      ),
    ),
  );
}

class AvisoSaude extends SnackBar {
  const AvisoSaude({
    super.key,
    required super.content,
    super.backgroundColor = verdeAviso,
    super.action,
    super.duration,
  }) : super(
         behavior: SnackBarBehavior.floating,
         margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
         padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
         shape: const RoundedRectangleBorder(
           borderRadius: BorderRadius.all(Radius.circular(12)),
         ),
         elevation: 2,
       );
}

SystemUiOverlayStyle barrasDoFormulario(ThemeData tema) {
  final icones = tema.brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icones,
    statusBarBrightness: tema.brightness,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: tema.scaffoldBackgroundColor,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icones,
    systemNavigationBarContrastEnforced: false,
  );
}

/// Reserva uma área para a ação enquanto os campos rolam acima do teclado.
class FolhaFormulario extends StatelessWidget {
  const FolhaFormulario({super.key, required this.campos, required this.acao});
  final List<Widget> campos;
  final Widget acao;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barrasDoFormulario(tema),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, area) {
              final fixar =
                  area.maxHeight >=
                  160 * MediaQuery.textScalerOf(context).scale(1);
              final botao = Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: SizedBox(width: double.infinity, child: acao),
              );
              final corpo = SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: campos,
                      ),
                    ),
                    if (!fixar) botao,
                  ],
                ),
              );
              if (!fixar) return corpo;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: corpo),
                  botao,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
