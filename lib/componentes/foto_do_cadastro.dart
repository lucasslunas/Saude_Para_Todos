import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Reservamos espaço no documento para os campos de texto e para o Base64.
const limiteDaFoto = 680 * 1024;

Uint8List prepararFoto(Uint8List bytes) {
  if (bytes.isEmpty) throw const FormatException('Arquivo de imagem vazio.');
  if (bytes.length <= limiteDaFoto) return bytes;
  final decodificada = img.decodeImage(bytes);
  if (decodificada == null) {
    throw const FormatException('Formato de imagem inválido.');
  }
  final original = img.bakeOrientation(decodificada);
  final maior = math.max(original.width, original.height);
  var alvo = math.min(2560, maior);
  while (alvo >= 1) {
    final foto = alvo == maior
        ? original
        : img.copyResize(
            original,
            width: original.width >= original.height ? alvo : null,
            height: original.height > original.width ? alvo : null,
            interpolation: img.Interpolation.average,
          );
    // Não transportar miniaturas EXIF ou dados de localização para a nova cópia.
    foto.exif = img.ExifData();
    for (final qualidade in [93, 85, 76]) {
      final jpeg = img.encodeJpg(foto, quality: qualidade);
      if (jpeg.length <= limiteDaFoto) return jpeg;
    }
    alvo = alvo * 3 ~/ 4;
  }
  throw const FormatException('A foto não coube no cadastro.');
}

Uint8List? bytesDaFoto(String valor) {
  if (valor.isEmpty) return null;
  try {
    return base64Decode(valor);
  } on FormatException {
    return null;
  }
}

Future<String?> escolherFoto(
  BuildContext folha,
  ImagePicker picker,
  ImageSource origem,
) async {
  FocusScope.of(folha).unfocus();
  try {
    final arquivo = await picker.pickImage(
      source: origem,
      maxWidth: 2560,
      maxHeight: 2560,
    );
    if (arquivo == null) return null;
    return await compute(_fotoEmBase64, await arquivo.readAsBytes());
  } catch (_) {
    if (folha.mounted && ModalRoute.of(folha)?.isCurrent == true) {
      await showDialog<void>(
        context: folha,
        builder: (c) => AlertDialog(
          title: const Text('Não foi possível usar a foto'),
          content: const Text(
            'Confira a permissão da câmera ou escolha outra imagem na galeria.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    }
    return null;
  }
}

String _fotoEmBase64(Uint8List bytes) => base64Encode(prepararFoto(bytes));

Future<void> abrirFoto(BuildContext context, Uint8List bytes, String titulo) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(titulo),
          ),
          body: SafeArea(
            child: SizedBox.expand(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 8,
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => const Center(
                    child: Text(
                      'Não foi possível abrir esta foto.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

class PreviaDaFoto extends StatelessWidget {
  const PreviaDaFoto({
    super.key,
    required this.bytes,
    required this.titulo,
    required this.remover,
  });
  final Uint8List bytes;
  final String titulo;
  final VoidCallback remover;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Semantics(
        button: true,
        label: 'Ampliar foto',
        child: InkWell(
          onTap: () => abrirFoto(context, bytes, titulo),
          child: SizedBox(
            width: double.infinity,
            height: 180,
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, _, _) =>
                  const Center(child: Text('Foto indisponível')),
            ),
          ),
        ),
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton.icon(
            onPressed: () => abrirFoto(context, bytes, titulo),
            icon: const Icon(Icons.zoom_in),
            label: const Text('Ampliar'),
          ),
          TextButton.icon(
            onPressed: remover,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remover foto'),
          ),
        ],
      ),
    ],
  );
}
