import 'package:flutter/material.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../app/theme.dart';
import 'responsive.dart';

/// Cabeçalho padrão das páginas.
class PageHeader extends StatelessWidget {
  const PageHeader(
      {super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: (isCompact(context) ? t.titleLarge : t.headlineSmall)
                ?.copyWith(fontWeight: FontWeight.w700)),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(subtitle!,
                style: t.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
      ],
    );
    // Celular: título em cima, ações embaixo (quebrando linha se precisar).
    if (isCompact(context)) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titleBlock,
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [for (final a in actions) hScroll(context, a)],
              ),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(flex: 2, child: titleBlock),
          if (actions.isNotEmpty)
            Flexible(
              flex: 3,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ),
        ],
      ),
    );
  }
}

/// Painel independente do dashboard.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.icon,
  });
  final String title;
  final Widget child;
  final Widget? trailing;
  final IconData? icon;

  /// No celular, botões do cabeçalho do cartão descem para baixo do título
  /// (assim o título não fica espremido); textos curtos, como contadores,
  /// continuam ao lado.
  bool _trailingBelow(BuildContext context) => isCompact(context) && trailing is! Text;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ),
              if (trailing != null && !_trailingBelow(context)) trailing!,
            ]),
            // No celular, botões do cabeçalho do painel descem para baixo do título.
            if (trailing != null && _trailingBelow(context)) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: trailing!),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class AreaDot extends StatelessWidget {
  const AreaDot(this.area, {super.key, this.size = 10});
  final LifeArea area;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration:
            BoxDecoration(color: areaColor(area), shape: BoxShape.circle),
      );
}

/// Seletor de área com a cor da categoria.
class AreaDropdown extends StatelessWidget {
  const AreaDropdown({super.key, required this.value, required this.onChanged});
  final LifeArea value;
  final ValueChanged<LifeArea> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<LifeArea>(
        initialValue: value,
        decoration: const InputDecoration(labelText: 'Área'),
        items: [
          for (final a in LifeArea.values)
            DropdownMenuItem(
              value: a,
              child: Row(children: [
                AreaDot(a),
                const SizedBox(width: 8),
                Text(a.label),
              ]),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}

Future<void> showError(BuildContext context, Object error) async {
  final msg = error is ArgumentError ? '${error.message}' : '$error';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: Theme.of(context).colorScheme.error,
  ));
}

void showInfo(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

Future<bool> confirm(BuildContext context,
    {required String title, required String message, String ok = 'Confirmar'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

/// Campo de data com seletor.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.allowClear = false,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: DateTime(now.year - 10),
          lastDate: DateTime(now.year + 10),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: allowClear && value != null
              ? IconButton(
                  tooltip: 'Limpar',
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () => onChanged(null))
              : const Icon(Icons.event, size: 18),
        ),
        child: Text(value == null
            ? '—'
            : '${value!.day.toString().padLeft(2, '0')}/'
                '${value!.month.toString().padLeft(2, '0')}/${value!.year}'),
      ),
    );
  }
}

/// Campo de horário com seletor.
class TimeField extends StatelessWidget {
  const TimeField(
      {super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: value,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
            labelText: label, suffixIcon: const Icon(Icons.schedule, size: 18)),
        child: Text('${value.hour.toString().padLeft(2, '0')}:'
            '${value.minute.toString().padLeft(2, '0')}'),
      ),
    );
  }
}
