import 'package:flutter/material.dart';

/// Largura abaixo da qual o LifeOS usa o layout de celular.
const compactBreakpoint = 700.0;

/// `true` em telas estreitas (celular em pé, janelas muito estreitas).
bool isCompact(BuildContext context) =>
    MediaQuery.sizeOf(context).width < compactBreakpoint;

/// Largura fixa adaptada: [desktop] em telas largas, [mobile] no celular.
double cw(BuildContext context, double desktop, double mobile) =>
    isCompact(context) ? mobile : desktop;

/// Envolve controles largos (ex.: botões segmentados) em rolagem horizontal
/// no celular, para nunca estourarem a largura da tela.
Widget hScroll(BuildContext context, Widget child) => isCompact(context)
    ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: child)
    : child;

/// Diálogo de edição com o mesmo conteúdo nas duas plataformas:
/// * desktop: [AlertDialog] centralizado, com a largura pedida;
/// * celular: tela cheia, com título e botão de fechar no topo e as ações
///   fixas embaixo.
///
/// Aceita os mesmos parâmetros usados nos `AlertDialog` do app; se o
/// conteúdo vier embrulhado num `SizedBox(width: …)`, essa largura só vale
/// no desktop.
class AdaptiveDialog extends StatelessWidget {
  const AdaptiveDialog({
    super.key,
    this.title,
    required this.content,
    this.actions = const [],
  });

  final Widget? title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    if (!isCompact(context)) {
      return AlertDialog(title: title, content: content, actions: actions);
    }
    final body = content is SizedBox && (content as SizedBox).child != null
        ? (content as SizedBox).child!
        : content;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: title,
          leading: IconButton(
            tooltip: 'Fechar',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: body,
        ),
        bottomNavigationBar: actions.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 4,
                    children: actions,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Linha de campos de formulário: lado a lado no computador; no celular,
/// um embaixo do outro (cada campo com a largura toda). Aceita os mesmos
/// filhos de um `Row` de formulário: `Expanded(...)` e espaçadores
/// `SizedBox(width: …)`.
class AdaptiveRow extends StatelessWidget {
  const AdaptiveRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!isCompact(context)) return Row(children: children);
    final out = <Widget>[];
    for (final c in children) {
      if (c is SizedBox && c.child == null && c.width != null) {
        out.add(const SizedBox(height: 12));
      } else if (c is Expanded) {
        out.add(c.child);
      } else if (c is Flexible) {
        out.add(c.child);
      } else {
        out.add(c);
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}

/// Largura dos cartões de números (Realizado, Saldo, Receitas…): no celular,
/// dois por linha ocupando a largura (página com 24 px de margem e até 16 entre eles).
double statWidth(BuildContext context, double desktop) => isCompact(context)
    ? ((MediaQuery.sizeOf(context).width - 48 - 24) / 2).floorToDouble()
    : desktop;
