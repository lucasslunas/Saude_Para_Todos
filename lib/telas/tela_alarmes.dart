import '../componentes/formulario_saude.dart';
import 'dart:async';
import 'package:flutter/services.dart'
    show HapticFeedback, Clipboard, ClipboardData;
import '../util/rotina_do_alarme.dart';
import '../util/avisos_do_alarme.dart';
import 'editor_do_alarme.dart';

import 'package:saude_para_todos/util/notificacoes_android_saude.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:saude_para_todos/util/estoque_da_dose.dart';
import 'package:saude_para_todos/util/exclusao_do_alarme.dart';

typedef _RefAlarme = DocumentReference<Map<String, dynamic>>;

class TelaAlarmes extends StatefulWidget {
  const TelaAlarmes({super.key, this.auth, this.firestore});

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;

  @override
  State<TelaAlarmes> createState() => _TelaAlarmesState();
}

class _TelaAlarmesState extends State<TelaAlarmes> with WidgetsBindingObserver {
  Timer? _relogio;
  late final FirebaseAuth _auth = widget.auth ?? FirebaseAuth.instance;
  late final FirebaseFirestore _firestore =
      widget.firestore ?? FirebaseFirestore.instance;
  final Color azulPrincipal = const Color(0xFF1E5EFE);

  static bool _dialogoJaExibido = false;
  final Set<String> _confirmacoesEmCurso = {};
  static final Map<String, Object> _ultimaAlteracaoDeAviso = {};
  static final Map<String, Completer<void>> _ajustesDeAvisoEmCurso = {};
  bool _dialogoDeExclusaoAberto = false;
  // A gravação pode continuar mesmo se a pessoa sair e voltar à tela.
  static final Set<String> _exclusoesEmCurso = {};
  String? _uidComRevisaoAgendada;
  String? _uidDoStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _streamAlarmes;
  bool _testandoAvisos = false;

  String? _ultimoErro, _uidDoErro, _uidDoInventario;
  Map<String, int>? _avisosPorCaminho;
  Set<int> _legados = {};
  int _consultaInventario = 0;

  Future<void> _lerInventario(String uid) async {
    if (!_usaAlarmesLocais || !mounted || _auth.currentUser?.uid != uid) {
      return;
    }
    final consulta = ++_consultaInventario;
    Map<String, int>? contagens;
    final legados = <int>{};
    try {
      final pedidos = await _avisosNoAparelho();
      contagens = {};
      for (final p in pedidos) {
        final origem = p.origem;
        if (origem == null || origem.isEmpty) {
          legados.add(p.id);
        } else {
          contagens[origem] = (contagens[origem] ?? 0) + 1;
        }
      }
    } catch (_) {
      contagens = null;
    }
    if (mounted &&
        _auth.currentUser?.uid == uid &&
        consulta == _consultaInventario) {
      setState(() {
        _uidDoInventario = uid;
        _avisosPorCaminho = contagens;
        _legados = legados;
      });
    }
  }

  final _canalTeste = AvisosDoAlarme.canal(true, true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _relogio = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });

    if (!_dialogoJaExibido) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mostrarDialogoBemVindo();
        }
        _dialogoJaExibido = true;
      });
    }
  }

  @override
  void dispose() {
    _relogio?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        unawaited(_lerInventario(uid));
      }
      setState(() {});
    }
  }

  final _android = NotificacoesAndroidSaude.instancia;
  FlutterLocalNotificationsPlugin get _notificationsPlugin => _android.plugin;
  bool get _usaAlarmesLocais => _android.disponivel;
  AndroidFlutterLocalNotificationsPlugin get _avisosAndroid => _android.android;

  int _gerarIdNotificacao(String docId) {
    return docId.hashCode & 0x7FFFFFFF;
  }

  Future<List<AvisoAgendado>> _avisosNoAparelho() => AvisosDoAlarme.pendentes();

  Future<({bool exato, List<int> anteriores})> _agendar(
    String uid,
    String id,
    RotinaDoAlarme rotina, {
    bool solicitar = true,
  }) => AvisosDoAlarme.agendar(
    caminho: 'usuarios/$uid/alarmes/$id',
    idLegado: _gerarIdNotificacao(id),
    rotina: rotina,
    contaAtual: () => _auth.currentUser?.uid == uid,
    solicitar: solicitar,
  );

  void _falha(String uid, String mensagem) {
    if (!mounted || _auth.currentUser?.uid != uid) {
      return;
    }
    setState(() {
      _ultimoErro = mensagem;
      _uidDoErro = uid;
    });
    _avisar(
      uid,
      mensagem,
      cor: vermelhoAviso,
      acao: SnackBarAction(
        label: 'Detalhes',
        onPressed: () => _verFalha(mensagem),
      ),
    );
  }

  void _verFalha(String mensagem) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Diagnóstico do alarme'),
        content: SingleChildScrollView(child: SelectableText(mensagem)),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: mensagem));
              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
            },
            child: const Text('Copiar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> _testarNoAparelho(String uid) async {
    if (_testandoAvisos) {
      return;
    }
    setState(() => _testandoAvisos = true);
    var imediatoEnviado = false;
    try {
      final detalhes = AvisosDoAlarme.detalhes(_canalTeste);
      await _android.etapa(
        'Preparar o teste',
        () => _android.preparar(_canalTeste, solicitar: true),
      );
      await _android.etapa(
        'Exibir o aviso imediato',
        () => _notificationsPlugin.show(
          -1,
          'Teste imediato do Saúde Para Todos',
          'As notificações estão aparecendo neste celular.',
          detalhes,
        ),
      );
      imediatoEnviado = true;
      final modo = await _android.modoDisponivel(solicitar: true);
      final zona = await _android.etapa(
        'Ler o fuso do celular',
        _android.fusoDoAparelho,
      );
      final usado = await _android.etapa(
        'Programar o teste de um minuto',
        () => AvisosDoAlarme.disparar(
          id: -2,
          titulo: 'Teste agendado do Saúde Para Todos',
          texto: 'Aviso de teste programado para um minuto depois.',
          data: tz.TZDateTime.now(zona).add(const Duration(minutes: 1)),
          detalhes: detalhes,
          modo: modo,
        ),
      );
      if (!(await _avisosNoAparelho()).any((p) => p.id == -2)) {
        throw StateError(
          'O pedido de teste não apareceu entre os avisos pendentes do Android.',
        );
      }
      if (mounted) {
        setState(() => _ultimoErro = null);
      }
      _avisar(
        uid,
        usado == AndroidScheduleMode.exactAllowWhileIdle
            ? 'Confira o primeiro aviso na barra de notificações. Bloqueie a tela para conferir o segundo em um minuto.'
            : 'Aviso imediato enviado. O segundo tem horário aproximado e pode atrasar. Para pontualidade, permita Alarmes e lembretes.',
      );
    } catch (erro) {
      final etapa = imediatoEnviado
          ? 'O aviso imediato foi enviado. O teste agendado falhou.'
          : 'O teste imediato falhou.';
      _falha(uid, '$etapa ${_android.motivoDoAviso(erro)}');
    } finally {
      if (mounted) {
        setState(() => _testandoAvisos = false);
      }
    }
  }

  Future<void> _cancelarNotificacao(
    String uid,
    String docId, {
    List<int> idsConhecidos = const [],
  }) => AvisosDoAlarme.emFila(() async {
    if (!_usaAlarmesLocais) {
      return;
    }
    final avisos = await _avisosNoAparelho();
    final caminho = 'usuarios/$uid/alarmes/$docId';
    final idAntigo = _gerarIdNotificacao(docId);
    final ids = {
      for (final aviso in avisos)
        if (pertenceAoAlarme(
          aviso,
          caminho: caminho,
          idAntigo: idAntigo,
          idsConhecidos: idsConhecidos,
        ))
          aviso.id,
    };
    // Um aviso pode já estar na bandeja e ter saído da lista de agendados.
    for (final id in [...idsConhecidos, idAntigo]) {
      if (!avisos.any((aviso) => aviso.id == id)) {
        ids.add(id);
      }
    }
    for (final id in ids) {
      await _avisosAndroid.cancel(id);
    }
  });

  String _obterDataHoje() {
    final agora = DateTime.now();
    return '${agora.year}-${agora.month.toString().padLeft(2, '0')}-${agora.day.toString().padLeft(2, '0')}';
  }

  void _mostrarDialogoBemVindo() {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color corFundoDialog = isDark ? const Color(0xFF1E293B) : Colors.white;
    Color corTextoPrinc = isDark ? Colors.white : Colors.black87;
    Color corTextoSec = isDark ? Colors.white70 : Colors.black87;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: corFundoDialog,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.auto_awesome, color: azulPrincipal),
              const SizedBox(width: 8),
              Text(
                'Bem-vindo(a)!',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: corTextoPrinc,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Este é o seu Gerenciador de Alarmes.',
                style: TextStyle(color: corTextoSec),
              ),
              const SizedBox(height: 16),
              Text(
                'Aqui você pode registrar os horários dos seus medicamentos e atividades para acompanhar sua rotina de saúde.',
                style: TextStyle(color: corTextoSec),
              ),
              const SizedBox(height: 16),
              Text(
                'Vincule um medicamento ao lembrete para descontar uma unidade disponível ao confirmar a dose. Lembretes de atividades também podem ser confirmados.',
                style: TextStyle(color: corTextoSec),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: azulPrincipal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Entendi!'),
            ),
          ],
        );
      },
    );
  }

  Future<VinculoAlarme?> _escolherMedicacao(BuildContext origem, String uid) {
    final lista = _firestore
        .collection('usuarios')
        .doc(uid)
        .collection('medicacoes');
    return showDialog<VinculoAlarme>(
      context: origem,
      builder: (dialogo) => AlertDialog(
        title: const Text('Vínculo com o estoque'),
        content: SizedBox(
          width: double.maxFinite,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: lista.orderBy('nome').snapshots(),
            builder: (context, snapshot) {
              return ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    title: const Text('Somente lembrete'),
                    onTap: () => Navigator.pop(dialogo, (
                      id: null,
                      nome: '',
                      rotulo: 'Somente lembrete',
                    )),
                  ),
                  if (snapshot.hasError)
                    const Text('Não foi possível carregar os medicamentos.')
                  else if (!snapshot.hasData)
                    const Center(child: CircularProgressIndicator())
                  else
                    for (final doc in snapshot.data!.docs)
                      Builder(
                        builder: (context) {
                          final dados = doc.data();
                          final nome = (dados['nome'] ?? '').toString();
                          final dose = (dados['dosagem'] ?? '').toString();
                          return ListTile(
                            title: Text(nome),
                            subtitle: dose.isEmpty ? null : Text(dose),
                            onTap: () => Navigator.pop(dialogo, (
                              id: doc.id,
                              nome: nome,
                              rotulo: dose.isEmpty ? nome : '$nome · $dose',
                            )),
                          );
                        },
                      ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  Future<void> _editarAlarme(
    String uid, [
    _RefAlarme? ref,
    Map<String, dynamic>? dados,
  ]) async {
    if (_auth.currentUser?.uid != uid) {
      return;
    }
    final novo = ref == null;
    final anterior = novo
        ? RotinaDoAlarme(titulo: '', horario: TimeOfDay.now())
        : RotinaDoAlarme.ler(dados!);
    final ativo = dados?['ativo'] == true;
    String? acao;
    final rotina = await showModalBottomSheet<RotinaDoAlarme>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: _tema(context).colorScheme.surface,
      builder: (ctx) => Theme(
        data: _tema(ctx),
        child: EditorDoAlarme(
          rotuloAnterior:
              anterior.medicacaoId != null && anterior.medicacaoRotulo.isEmpty
              ? _firestore
                    .collection('usuarios')
                    .doc(uid)
                    .collection('medicacoes')
                    .doc(anterior.medicacaoId)
                    .snapshots()
                    .map((doc) {
                      final d = doc.data();
                      if (d == null) {
                        return null;
                      }
                      return [d['nome'], d['dosagem']]
                          .whereType<String>()
                          .where((v) => v.trim().isNotEmpty)
                          .join(' · ');
                    })
              : null,
          inicial: anterior,
          novo: novo,
          escolherMedicacao: (c) => _escolherMedicacao(c, uid),
          excluir: novo
              ? null
              : () {
                  acao = 'excluir';
                  Navigator.pop(ctx);
                },
          reagendar: ativo && _usaAlarmesLocais
              ? () {
                  acao = 'reagendar';
                  Navigator.pop(ctx);
                }
              : null,
        ),
      ),
    );
    if (!mounted ||
        _auth.currentUser?.uid != uid ||
        _exclusoesEmCurso.contains(ref?.path)) {
      return;
    }
    if (ref != null && acao == 'excluir') {
      await _confirmarExclusao(uid, ref, anterior.titulo, anterior.horaTexto);
      return;
    }
    if (ref != null && acao == 'reagendar') {
      await _definirAviso(
        uid: uid,
        docId: ref.id,
        ativar: true,
        rotina: anterior,
        atualizarCadastro: false,
      );
      return;
    }
    if (rotina == null) {
      return;
    }
    if (ref == null) {
      await _salvarAlarmeNoFirebase(uid, rotina);
      return;
    }
    await _definirAviso(
      uid: uid,
      docId: ref.id,
      ativar: ativo,
      rotina: rotina,
      configuracaoAnterior: anterior,
    );
  }

  Future<void> _salvarAlarmeNoFirebase(
    String uid,
    RotinaDoAlarme rotina,
  ) async {
    final ref = _firestore
        .collection('usuarios')
        .doc(uid)
        .collection('alarmes')
        .doc();
    try {
      final cadastro = ref.set({
        ...rotina.toMap(),
        'ativo': false,
        'ultimaConfirmacao': '',
        'criadoEm': FieldValue.serverTimestamp(),
      });
      // O Firestore enfileira o cadastro antes da atualização de 'ativo'.
      // O celular pode agendar mesmo enquanto o servidor aguarda conexão.
      await Future.wait<void>([
        cadastro,
        _definirAviso(uid: uid, docId: ref.id, ativar: true, rotina: rotina),
      ]);
    } on FirebaseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const AvisoSaude(
            backgroundColor: vermelhoAviso,
            content: Text('Não foi possível salvar o lembrete.'),
          ),
        );
      }
      return;
    }
  }

  Future<void> _definirAviso({
    required String uid,
    required String docId,
    required bool ativar,
    required RotinaDoAlarme rotina,
    bool atualizarCadastro = true,
    RotinaDoAlarme? configuracaoAnterior,
  }) async {
    if (_auth.currentUser?.uid != uid) {
      return;
    }
    final ref = _firestore
        .collection('usuarios')
        .doc(uid)
        .collection('alarmes')
        .doc(docId);
    if (_exclusoesEmCurso.contains(ref.path) ||
        _ajustesDeAvisoEmCurso.containsKey(ref.path)) {
      return;
    }
    final alteracao = Object();
    var ajusteLocal = Completer<void>();
    _ajustesDeAvisoEmCurso[ref.path] = ajusteLocal;
    _ultimaAlteracaoDeAviso[ref.path] = alteracao;
    var agendou = false;
    var avisosAnteriores = <int>[];
    try {
      var exato = true;
      if (ativar) {
        if (configuracaoAnterior != null) {
          avisosAnteriores = await _idsLocaisDoAlarme(ref);
        }
        final resultado = await _agendar(uid, docId, rotina);
        avisosAnteriores = resultado.anteriores;
        exato = resultado.exato;
        agendou = true;
      } else if (_usaAlarmesLocais && configuracaoAnterior == null) {
        avisosAnteriores = await _idsLocaisDoAlarme(ref);
        await _cancelarNotificacao(uid, docId, idsConhecidos: avisosAnteriores);
      }
      if (_auth.currentUser?.uid != uid) {
        if (agendou) {
          await _cancelarNotificacao(uid, docId);
        }
        return;
      }
      final gravacao = atualizarCadastro
          ? ref.update({
              if (configuracaoAnterior != null)
                ...rotina.toMap()
              else
                'ativo': ativar,
            })
          : Future<void>.value();
      ajusteLocal.complete();
      _ajustesDeAvisoEmCurso.remove(ref.path);
      if (mounted) {
        setState(() => _ultimoErro = null);
      }
      _avisar(
        uid,
        ativar
            ? 'Lembrete agendado neste celular para ${rotina.horaTexto}. ${rotina.repeticao}.${exato ? '' : ' Horário aproximado. Para pontualidade, permita Alarmes e lembretes.'}'
            : (configuracaoAnterior != null
                  ? 'Alterações salvas. O alarme está desativado.'
                  : 'Aviso desativado neste celular.'),
      );
      unawaited(_lerInventario(uid));
      await gravacao;
    } catch (erro) {
      if (!identical(_ultimaAlteracaoDeAviso[ref.path], alteracao)) {
        return;
      }
      // Após liberar o botão, uma exclusão pode ter substituído esta alteração.
      if (_exclusoesEmCurso.contains(ref.path)) {
        return;
      }
      if (ajusteLocal.isCompleted) {
        ajusteLocal = Completer<void>();
        _ajustesDeAvisoEmCurso[ref.path] = ajusteLocal;
      }
      var cancelamentoPendente = false;
      if (agendou) {
        try {
          await _cancelarNotificacao(uid, docId);
        } catch (_) {
          cancelamentoPendente = true;
        }
      }
      if (erro is FirebaseException) {
        if (avisosAnteriores.isNotEmpty) {
          try {
            await _conciliarAviso(uid, ref, avisosAnteriores);
          } catch (_) {
            _falha(
              uid,
              'O Firebase recusou a alteração (${erro.code}). Confira a conexão e toque em Reagendar neste celular.',
            );
            return;
          }
        }
        _avisar(
          uid,
          cancelamentoPendente
              ? 'O Firebase recusou a atualização e o aviso ainda pode tocar neste celular.'
              : 'A atualização do lembrete falhou no Firebase (${erro.code}). Confira seu cadastro.',
          cor: vermelhoAviso,
        );
      } else {
        var complemento = '';
        if (configuracaoAnterior != null && avisosAnteriores.isNotEmpty) {
          try {
            await _agendar(uid, docId, configuracaoAnterior, solicitar: false);
          } catch (_) {
            complemento =
                ' Confira o agendamento anterior após corrigir a falha.';
          }
        }
        _falha(
          uid,
          '${ativar ? 'Falha ao agendar.' : 'Falha ao desativar.'} ${_android.motivoDoAviso(erro)}$complemento',
        );
      }
    } finally {
      if (!ajusteLocal.isCompleted) {
        ajusteLocal.complete();
      }
      if (identical(_ajustesDeAvisoEmCurso[ref.path], ajusteLocal)) {
        _ajustesDeAvisoEmCurso.remove(ref.path);
      }
      if (identical(_ultimaAlteracaoDeAviso[ref.path], alteracao)) {
        unawaited(_lerInventario(uid));
        _ultimaAlteracaoDeAviso.remove(ref.path);
      }
    }
  }

  // Confirma a dose hoje e integra automaticamente com o estoque de Medicações
  Future<void> _alternarConfirmacaoHoje(String docId, bool tomadoHoje) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null ||
        _exclusoesEmCurso.contains('usuarios/$uid/alarmes/$docId') ||
        !_confirmacoesEmCurso.add(docId)) {
      return;
    }
    final hoje = _obterDataHoje();
    final perfil = _firestore.collection('usuarios').doc(uid);
    final alarme = perfil.collection('alarmes').doc(docId);
    final confirmar = !tomadoHoje;
    try {
      final feedback = await _firestore.runTransaction<(String, Color)>((
        transacao,
      ) async {
        final dados = (await transacao.get(alarme)).data();
        if (dados == null) {
          return ('Este lembrete foi removido.', ambarAviso);
        }
        if (confirmar &&
            !RotinaDoAlarme.ler(dados).dias.contains(DateTime.now().weekday)) {
          return ('Este alarme não está programado para hoje.', ambarAviso);
        }
        if (confirmar && dados['ativo'] != true) {
          return ('O lembrete está desativado.', ambarAviso);
        }
        final jaConfirmado = dados['ultimaConfirmacao'] == hoje;
        if (jaConfirmado == confirmar) {
          return (
            confirmar
                ? 'Este lembrete já está confirmado hoje.'
                : 'Este lembrete já está pendente.',
            confirmar ? verdeAviso : ambarAviso,
          );
        }

        // Ao desfazer, só devolvemos a unidade à medicação efetivamente debitada.
        final idMed = confirmar
            ? dados['medicacaoId']
            : dados['medicacaoDebitadaId'];
        String? debitoEfetuado;
        String mensagem = confirmar
            ? 'Lembrete confirmado hoje.'
            : 'Confirmação desfeita.';
        if (idMed is String && idMed.isNotEmpty) {
          final medicamento = perfil.collection('medicacoes').doc(idMed);
          final ficha = (await transacao.get(medicamento)).data();
          if (ficha == null) {
            mensagem += ' O medicamento vinculado foi removido.';
          } else {
            final estoque = ficha['estoque'];
            if (estoque is! int) {
              throw const FormatException('Estoque inválido');
            }
            final variacao = variacaoDoEstoque(
              estoque: estoque,
              confirmar: confirmar,
              debitouNaConfirmacao: dados['medicacaoDebitadaId'] == idMed,
            );
            if (variacao == 0) {
              mensagem += ' Estoque zerado. Nenhuma unidade foi descontada.';
            } else {
              transacao.update(medicamento, {'estoque': estoque + variacao});
              if (confirmar) {
                debitoEfetuado = idMed;
              }
              mensagem += confirmar
                  ? ' Uma unidade descontada.'
                  : ' Uma unidade devolvida.';
            }
          }
        }
        transacao.update(alarme, {
          'ultimaConfirmacao': confirmar ? hoje : '',
          'medicacaoDebitadaId': debitoEfetuado,
        });
        return (mensagem, confirmar ? verdeAviso : ambarAviso);
      });
      if (!mounted || _auth.currentUser?.uid != uid) {
        return;
      }
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        AvisoSaude(content: Text(feedback.$1), backgroundColor: feedback.$2),
      );
    } on FirebaseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const AvisoSaude(
            backgroundColor: vermelhoAviso,
            content: Text(
              'Não foi possível atualizar o lembrete. Verifique a conexão e tente novamente.',
            ),
          ),
        );
      }
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const AvisoSaude(
            backgroundColor: ambarAviso,
            content: Text(
              'Confira o estoque na tela de Medicações antes de confirmar.',
            ),
          ),
        );
      }
    } finally {
      _confirmacoesEmCurso.remove(docId);
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _listaDeAlarmes(String uid) {
    if (_uidDoStream != uid || _streamAlarmes == null) {
      _uidDoStream = uid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_lerInventario(uid));
        }
      });
      _streamAlarmes = _firestore
          .collection('usuarios')
          .doc(uid)
          .collection('alarmes')
          .orderBy('criadoEm', descending: true)
          .snapshots(includeMetadataChanges: true);
    }
    return _streamAlarmes!;
  }

  void _avisar(
    String uid,
    String mensagem, {
    SnackBarAction? acao,
    Color cor = verdeAviso,
  }) {
    if (!mounted || _auth.currentUser?.uid != uid) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AvisoSaude(content: Text(mensagem), action: acao, backgroundColor: cor),
      );
  }

  static const _prefixoPendencia = 'saude.exclusaoAlarme/';

  Future<void> _conciliarAviso(
    String uid,
    _RefAlarme ref,
    List<int> anteriores,
  ) async {
    final atual = await ref.get(const GetOptions(source: Source.server));
    if (atual.metadata.hasPendingWrites || _auth.currentUser?.uid != uid) {
      throw StateError('A exclusão ainda aguarda confirmação.');
    }
    final dados = atual.data();
    if (dados == null) {
      await _cancelarNotificacao(uid, ref.id, idsConhecidos: anteriores);
    } else if (dados['ativo'] == true && anteriores.isNotEmpty) {
      await _agendar(uid, ref.id, RotinaDoAlarme.ler(dados), solicitar: false);
    }
  }

  Future<void> _retomarPendencias(String uid) async {
    if (!_usaAlarmesLocais || _auth.currentUser?.uid != uid) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final alarmes = _firestore
          .collection('usuarios')
          .doc(uid)
          .collection('alarmes');
      final prefixo = '$_prefixoPendencia${alarmes.path}/';
      final chaves = prefs
          .getKeys()
          .where((chave) => chave.startsWith(prefixo))
          .toList();
      for (final chave in chaves) {
        if (_auth.currentUser?.uid != uid) {
          return;
        }
        final ref = alarmes.doc(chave.substring(prefixo.length));
        if (!_exclusoesEmCurso.add(ref.path)) {
          continue;
        }
        try {
          final ids = (prefs.getStringList(chave) ?? [])
              .map(int.parse)
              .toList();
          await _conciliarAviso(uid, ref, ids);
          await prefs.remove(chave);
        } catch (_) {
          _avisar(
            uid,
            'Há um aviso do aparelho a conferir.',
            cor: ambarAviso,
            acao: SnackBarAction(
              label: 'Tentar de novo',
              onPressed: () => _retomarPendencias(uid),
            ),
          );
        } finally {
          _exclusoesEmCurso.remove(ref.path);
          if (mounted) {
            setState(() {});
          }
        }
      }
    } catch (_) {
      // A leitura das pendências locais pode ser repetida ao reabrir a tela.
    }
  }

  Future<void> _confirmarExclusao(
    String uid,
    _RefAlarme ref,
    String titulo,
    String hora,
  ) async {
    if (_dialogoDeExclusaoAberto ||
        _auth.currentUser?.uid != uid ||
        _exclusoesEmCurso.contains(ref.path)) {
      return;
    }
    _dialogoDeExclusaoAberto = true;
    bool confirmou;
    try {
      confirmou = await mostrarDialogoDeExclusaoDoAlarme(context, titulo, hora);
    } finally {
      _dialogoDeExclusaoAberto = false;
    }
    if (!confirmou ||
        !mounted ||
        _auth.currentUser?.uid != uid ||
        !_exclusoesEmCurso.add(ref.path)) {
      return;
    }
    setState(() {});
    try {
      // Um agendamento já iniciado deve terminar antes de cancelarmos o aviso.
      await _ajustesDeAvisoEmCurso[ref.path]?.future;
      _ultimaAlteracaoDeAviso.remove(ref.path);
      if (_auth.currentUser?.uid != uid) {
        return;
      }
      await _excluirAlarme(uid, ref);
    } finally {
      _exclusoesEmCurso.remove(ref.path);
      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<List<int>> _idsLocaisDoAlarme(_RefAlarme ref) async {
    final avisos = await _avisosNoAparelho();
    final idAntigo = _gerarIdNotificacao(ref.id);
    return [
      for (final aviso in avisos)
        if (pertenceAoAlarme(aviso, caminho: ref.path, idAntigo: idAntigo))
          aviso.id,
    ];
  }

  Future<void> _excluirAlarme(String uid, _RefAlarme ref) async {
    final anteriores = <int>[];
    SharedPreferences? prefs;
    final chave = '$_prefixoPendencia${ref.path}';
    var pendenciaSalva = false;
    if (_usaAlarmesLocais) {
      try {
        anteriores.addAll(await _idsLocaisDoAlarme(ref));
      } catch (_) {
        // Sem inventário, o cancelamento local será tentado depois da gravação.
      }
      try {
        prefs = await SharedPreferences.getInstance();
        pendenciaSalva = await prefs.setStringList(chave, [
          for (final id in anteriores) id.toString(),
        ]);
      } catch (_) {
        // O Firebase ainda pode remover o registro se o armazenamento local falhar.
      }
    }
    if (_auth.currentUser?.uid != uid) {
      return;
    }
    final espera = Timer(
      const Duration(seconds: 2),
      () => _avisar(
        uid,
        'Aguardando o Firebase confirmar a exclusão.',
        cor: ambarAviso,
      ),
    );
    Future<void> cancelar() =>
        _cancelarNotificacao(uid, ref.id, idsConhecidos: anteriores);
    Future<void> limparPendencia() async {
      if (!pendenciaSalva) {
        return;
      }
      try {
        await prefs?.remove(chave);
      } catch (_) {
        // Repetir a conciliação no próximo acesso é seguro.
      }
    }

    try {
      final silenciou = await excluirRegistroESilenciar(
        excluirRegistro: ref.delete,
        silenciar: cancelar,
        silenciarEnquantoAguarda: pendenciaSalva && anteriores.isNotEmpty,
      );
      if (silenciou) {
        await limparPendencia();
        _avisar(uid, 'Alarme excluído.', cor: vermelhoAviso);
      } else {
        void informarPendenciaLocal() {
          _avisar(
            uid,
            'Alarme excluído da conta. O aviso ainda pode tocar neste aparelho.',
            cor: vermelhoAviso,
            acao: SnackBarAction(
              label: 'Tentar de novo',
              onPressed: () async {
                try {
                  await cancelar();
                  await limparPendencia();
                  _avisar(uid, 'Aviso cancelado neste aparelho.');
                } catch (_) {
                  informarPendenciaLocal();
                }
              },
            ),
          );
        }

        informarPendenciaLocal();
      }
    } catch (erro) {
      final mensagem =
          erro is FirebaseException && erro.code == 'permission-denied'
          ? 'Sua conta não tem permissão para excluir este alarme.'
          : 'Não foi possível excluir o alarme. Confira a conexão e tente de novo.';
      var avisoPendente = false;
      if (pendenciaSalva &&
          anteriores.isNotEmpty &&
          _auth.currentUser?.uid == uid) {
        try {
          await _conciliarAviso(uid, ref, anteriores);
        } catch (_) {
          avisoPendente = true;
        }
      }
      if (!avisoPendente && _auth.currentUser?.uid == uid) {
        await limparPendencia();
      }
      _avisar(
        uid,
        avisoPendente
            ? '$mensagem Confira também o aviso deste aparelho.'
            : mensagem,
        cor: vermelhoAviso,
        acao: avisoPendente
            ? SnackBarAction(
                label: 'Verificar',
                onPressed: () => _retomarPendencias(uid),
              )
            : null,
      );
    } finally {
      espera.cancel();
    }
  }

  ThemeData _tema(BuildContext context) {
    final base = Theme.of(context);
    final escuro = base.brightness == Brightness.dark;
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: escuro ? const Color(0xFF9ABCFF) : azulPrincipal,
        onPrimary: escuro ? const Color(0xFF102446) : Colors.white,
        surface: escuro ? const Color(0xFF1E293B) : Colors.white,
        surfaceContainerHighest: escuro
            ? const Color(0xFF344254)
            : const Color(0xFFEAF0F7),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: _tema(context),
    child: Builder(builder: _conteudo),
  );

  Widget _conteudo(BuildContext context) {
    final user = _auth.currentUser;
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    Color corFundo = isDark
        ? Theme.of(context).scaffoldBackgroundColor
        : const Color(0xFFF8FAFC);
    Color corCard = isDark ? const Color(0xFF1E293B) : Colors.white;
    Color corTextoPrinc = isDark ? Colors.white : Colors.black87;
    Color corTextoSec = isDark ? Colors.white70 : Colors.grey[600]!;

    final String dataHoje = _obterDataHoje();

    return Scaffold(
      backgroundColor: corFundo,
      appBar: AppBar(
        title: const Text(
          'Meus Alarmes',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (user != null && _usaAlarmesLocais)
            IconButton(
              tooltip: 'Testar notificações neste celular',
              onPressed: _testandoAvisos
                  ? null
                  : () => _testarNoAparelho(user.uid),
              icon: const Icon(Icons.notifications_active_outlined),
            ),
        ],
        centerTitle: true,
        backgroundColor: azulPrincipal,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: user == null
          ? Center(
              child: Text(
                'Por favor, faça login para ver seus alarmes.',
                style: TextStyle(color: corTextoPrinc),
              ),
            )
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              key: ValueKey(user.uid),
              stream: _listaDeAlarmes(user.uid),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Não foi possível carregar seus alarmes.'),
                  );
                }
                if (snapshot.hasData && _usaAlarmesLocais) {
                  final metadados = snapshot.data!.metadata;
                  if (metadados.isFromCache || metadados.hasPendingWrites) {
                    _uidComRevisaoAgendada = null;
                  } else if (_uidComRevisaoAgendada != user.uid) {
                    _uidComRevisaoAgendada = user.uid;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        _retomarPendencias(user.uid);
                      }
                    });
                  }
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: CircularProgressIndicator(color: azulPrincipal),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Text(
                        'Nenhum alarme configurado ainda.\nClique em "Novo Lembrete" para começar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: corTextoSec, fontSize: 16),
                      ),
                    ),
                  );
                }

                final alarmes = snapshot.data!.docs;

                return Column(
                  children: [
                    if (_ultimoErro != null && _uidDoErro == user.uid)
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: const Text('Última falha do alarme'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _verFalha(_ultimoErro!),
                      ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        itemCount: alarmes.length,
                        itemBuilder: (context, index) {
                          final alarme = alarmes[index];
                          final docId = alarme.id;
                          final dados = alarme.data();
                          final excluindo = _exclusoesEmCurso.contains(
                            alarme.reference.path,
                          );

                          final rotina = RotinaDoAlarme.ler(dados);
                          final ativo = dados['ativo'] == true;
                          final confirmado =
                              dados['ultimaConfirmacao'] == dataHoje;
                          final agora = DateTime.now();
                          final devido = rotina.dias.contains(agora.weekday);
                          final corDestaque = isDark
                              ? Colors.lightBlueAccent
                              : azulPrincipal;
                          final corHora = ativo ? corDestaque : corTextoSec;
                          void editar() =>
                              _editarAlarme(user.uid, alarme.reference, dados);
                          void excluir() => _confirmarExclusao(
                            user.uid,
                            alarme.reference,
                            rotina.titulo,
                            rotina.horaTexto,
                          );
                          final vistos =
                              (_avisosPorCaminho?[alarme.reference.path] ?? 0) +
                              (_legados.contains(_gerarIdNotificacao(docId))
                                  ? 1
                                  : 0);
                          final conferir =
                              ativo &&
                              _usaAlarmesLocais &&
                              _uidDoInventario == user.uid &&
                              (_avisosPorCaminho == null ||
                                  vistos !=
                                      (rotina.diaria ? 1 : rotina.dias.length));
                          final permiteEditar = !excluindo;
                          return Card(
                            key: ValueKey(alarme.reference.path),
                            margin: const EdgeInsets.only(bottom: 12),
                            color: ativo && !isDark
                                ? const Color(0xFFF1F5FF)
                                : corCard,
                            surfaceTintColor: Colors.transparent,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                              side: BorderSide(
                                color: ativo
                                    ? corDestaque.withValues(alpha: .28)
                                    : corTextoSec.withValues(alpha: .16),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: permiteEditar ? editar : null,
                              onLongPress: permiteEditar ? excluir : null,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  12,
                                  12,
                                  10,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            ativo
                                                ? (conferir
                                                      ? 'Conferir neste celular'
                                                      : rotina.quando(agora))
                                                : 'Desativado',
                                            style: TextStyle(
                                              color: corTextoSec,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Editar ${rotina.titulo}',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 20,
                                          ),
                                          color: corHora,
                                          onPressed: permiteEditar
                                              ? editar
                                              : null,
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            rotina.horaTexto,
                                            style: TextStyle(
                                              fontSize: 40,
                                              height: 1.05,
                                              fontWeight: FontWeight.w600,
                                              color: corHora,
                                              letterSpacing: -1,
                                            ),
                                          ),
                                        ),
                                        Switch(
                                          value: ativo,
                                          activeThumbColor: Colors.white,
                                          activeTrackColor: azulPrincipal,
                                          onChanged: permiteEditar
                                              ? (v) => _definirAviso(
                                                  uid: user.uid,
                                                  docId: docId,
                                                  ativar: v,
                                                  rotina: rotina,
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      rotina.titulo,
                                      style: TextStyle(
                                        color: corTextoPrinc,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 17,
                                      ),
                                    ),
                                    if (rotina.descricao.isNotEmpty)
                                      Text(
                                        rotina.descricao,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    Text(
                                      rotina.repeticao,
                                      style: TextStyle(color: corTextoSec),
                                    ),
                                    if (conferir)
                                      TextButton.icon(
                                        key: ValueKey('agendar-$docId'),
                                        onPressed: permiteEditar
                                            ? () => _definirAviso(
                                                uid: user.uid,
                                                docId: docId,
                                                ativar: true,
                                                rotina: rotina,
                                                atualizarCadastro: false,
                                              )
                                            : null,
                                        icon: const Icon(
                                          Icons.alarm_add_outlined,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'Agendar neste celular',
                                        ),
                                      ),
                                    if (confirmado || ativo && devido)
                                      TextButton.icon(
                                        onPressed: permiteEditar
                                            ? () => _alternarConfirmacaoHoje(
                                                docId,
                                                confirmado,
                                              )
                                            : null,
                                        style: TextButton.styleFrom(
                                          foregroundColor: confirmado
                                              ? Colors.green.shade700
                                              : corDestaque,
                                        ),
                                        icon: Icon(
                                          confirmado
                                              ? Icons.check_circle
                                              : Icons.check_circle_outline,
                                          size: 19,
                                        ),
                                        label: Text(
                                          confirmado
                                              ? 'Confirmado hoje · Desfazer'
                                              : rotina.medicacaoId == null
                                              ? 'Confirmar atividade'
                                              : 'Confirmar dose',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: azulPrincipal,
        foregroundColor: Colors.white,
        elevation: 4,
        onPressed: user == null ? null : () => _editarAlarme(user.uid),
        icon: const Icon(Icons.add),
        label: const Text(
          'Novo Lembrete',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

Future<bool> mostrarDialogoDeExclusaoDoAlarme(
  BuildContext context,
  String titulo,
  String hora,
) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialogo) => AlertDialog(
          title: const Text('Excluir alarme?'),
          content: Text('Deseja excluir “$titulo” ($hora)?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogo, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogo).colorScheme.error,
                foregroundColor: Theme.of(dialogo).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogo, true),
              child: const Text('Excluir'),
            ),
          ],
        ),
      ) ??
      false;
}
