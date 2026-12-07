import 'package:flutter/material.dart';
import 'package:lifeos_core/lifeos_core.dart';

import 'widgets.dart';
import 'responsive.dart';

/// Formulários declarativos usados pelos diálogos dos módulos.
sealed class FieldSpec {
  const FieldSpec();
}

class TextSpec extends FieldSpec {
  const TextSpec(this.key, this.label,
      {this.initial = '', this.required = false, this.lines = 1, this.hint, this.number = false});
  final String key;
  final String label;
  final String initial;
  final bool required;
  final int lines;
  final String? hint;

  /// Valida como número (aceita vírgula decimal); o valor devolvido é `double?`.
  final bool number;
}

class DateSpec extends FieldSpec {
  const DateSpec(this.key, this.label, {this.initial, this.required = false});
  final String key;
  final String label;
  final DateTime? initial;
  final bool required;
}

class TimeSpec extends FieldSpec {
  const TimeSpec(this.key, this.label, {required this.initial});
  final String key;
  final String label;
  final TimeOfDay initial;
}

class ChoiceSpec<T> extends FieldSpec {
  const ChoiceSpec(this.key, this.label, {required this.options, required this.initial});
  final String key;
  final String label;
  final Map<T, String> options;
  final T initial;
}

class WeekdaysSpec extends FieldSpec {
  const WeekdaysSpec(this.key, this.label, {this.initial = const {}});
  final String key;
  final String label;
  final Set<int> initial;
}

class BoolSpec extends FieldSpec {
  const BoolSpec(this.key, this.label, {this.initial = false, this.subtitle});
  final String key;
  final String label;
  final bool initial;
  final String? subtitle;
}

/// Linha com vários campos lado a lado.
class RowSpec extends FieldSpec {
  const RowSpec(this.children);
  final List<FieldSpec> children;
}

class NoteSpec extends FieldSpec {
  const NoteSpec(this.text);
  final String text;
}

double? parseNumber(String s) {
  final t = s.trim();
  if (t.contains(',')) {
    return double.tryParse(t.replaceAll('.', '').replaceAll(',', '.'));
  }
  return double.tryParse(t);
}

/// Mostra o formulário e devolve os valores (ou `null` se cancelado).
/// Texto → String; número → double?; data → DateTime?; hora → TimeOfDay;
/// escolha → T; dias da semana → Set<int>; booleano → bool.
Future<Map<String, Object?>?> showFormDialog(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  String? Function(Map<String, Object?> values)? validate,
  String okLabel = 'Salvar',
  double width = 520,
  VoidCallback? onDelete,
}) =>
    showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _FormDialog(
          title: title,
          fields: fields,
          validate: validate,
          okLabel: okLabel,
          width: width,
          onDelete: onDelete),
    );

class _FormDialog extends StatefulWidget {
  const _FormDialog({
    required this.title,
    required this.fields,
    required this.validate,
    required this.okLabel,
    required this.width,
    required this.onDelete,
  });
  final String title;
  final List<FieldSpec> fields;
  final String? Function(Map<String, Object?>)? validate;
  final String okLabel;
  final double width;
  final VoidCallback? onDelete;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _form = GlobalKey<FormState>();
  final _values = <String, Object?>{};
  final _controllers = <String, TextEditingController>{};
  final _textSpecs = <String, TextSpec>{};

  @override
  void initState() {
    super.initState();
    void init(FieldSpec f) {
      switch (f) {
        case TextSpec():
          _controllers[f.key] = TextEditingController(text: f.initial);
          _textSpecs[f.key] = f;
        case DateSpec():
          _values[f.key] = f.initial;
        case TimeSpec():
          _values[f.key] = f.initial;
        case ChoiceSpec():
          _values[f.key] = f.initial;
        case WeekdaysSpec():
          _values[f.key] = {...f.initial};
        case BoolSpec():
          _values[f.key] = f.initial;
        case RowSpec():
          f.children.forEach(init);
        case NoteSpec():
          break;
      }
    }

    widget.fields.forEach(init);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _build(FieldSpec f) {
    switch (f) {
      case TextSpec():
        return TextFormField(
          controller: _controllers[f.key],
          maxLines: f.lines,
          keyboardType: f.number ? TextInputType.number : null,
          decoration: InputDecoration(labelText: f.label, hintText: f.hint),
          validator: (v) {
            final t = (v ?? '').trim();
            if (f.required && t.isEmpty) return 'Obrigatório';
            if (f.number && t.isNotEmpty && parseNumber(t) == null) return 'Número inválido';
            return null;
          },
        );
      case DateSpec():
        return DateField(
          label: f.label,
          value: _values[f.key] as DateTime?,
          allowClear: !f.required,
          onChanged: (d) => setState(() => _values[f.key] = d),
        );
      case TimeSpec():
        return TimeField(
          label: f.label,
          value: _values[f.key]! as TimeOfDay,
          onChanged: (t) => setState(() => _values[f.key] = t),
        );
      case ChoiceSpec():
        return _choice(f);
      case WeekdaysSpec():
        final set = _values[f.key]! as Set<int>;
        return Align(
          alignment: Alignment.centerLeft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(weekdayShortPt[d]!),
                  selected: set.contains(d),
                  onSelected: (sel) => setState(() {
                    if (sel) {
                      set.add(d);
                    } else {
                      set.remove(d);
                    }
                  }),
                ),
            ]),
          ]),
        );
      case BoolSpec():
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          subtitle: f.subtitle == null ? null : Text(f.subtitle!),
          value: _values[f.key]! as bool,
          onChanged: (v) => setState(() => _values[f.key] = v),
        );
      case RowSpec() when isCompact(context):
        return Column(children: [
          for (var i = 0; i < f.children.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _build(f.children[i]),
          ],
        ]);
      case RowSpec():
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < f.children.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: _build(f.children[i])),
          ],
        ]);
      case NoteSpec():
        return Align(
          alignment: Alignment.centerLeft,
          child: Text(f.text,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        );
    }
  }

  Widget _choice<T>(ChoiceSpec<T> f) => DropdownButtonFormField<T>(
        initialValue: _values[f.key] as T,
        isExpanded: true,
        decoration: InputDecoration(labelText: f.label),
        items: [
          for (final e in f.options.entries)
            DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) => setState(() => _values[f.key] = v),
      );

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final out = <String, Object?>{..._values};
    for (final e in _controllers.entries) {
      final spec = _textSpecs[e.key]!;
      out[e.key] = spec.number
          ? (e.value.text.trim().isEmpty ? null : parseNumber(e.value.text))
          : e.value.text.trim();
    }
    final error = widget.validate?.call(out);
    if (error != null) {
      showError(context, ArgumentError(error));
      return;
    }
    Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: widget.width,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final f in widget.fields) ...[
                _build(f),
                const SizedBox(height: 12),
              ],
            ]),
          ),
        ),
      ),
      actions: [
        if (widget.onDelete != null)
          TextButton.icon(
            onPressed: () async {
              final ok = await confirm(context,
                  title: 'Excluir?', message: 'Esta ação não pode ser desfeita.', ok: 'Excluir');
              if (ok && context.mounted) {
                Navigator.pop(context);
                widget.onDelete!();
              }
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Excluir'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _submit, child: Text(widget.okLabel)),
      ],
    );
  }
}

TimeOfDay toTimeOfDay(LocalTime t) => TimeOfDay(hour: t.hour % 24, minute: t.minute);
LocalTime toLocalTime(TimeOfDay t) => LocalTime(t.hour, t.minute);
DateTime atTime(DateTime day, TimeOfDay t) =>
    DateTime(day.year, day.month, day.day, t.hour, t.minute);

/// Executa uma ação de repositório mostrando erros de forma amigável.
Future<bool> runAction(BuildContext context, Future<void> Function() action,
    {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showInfo(context, success);
    return true;
  } catch (e) {
    if (context.mounted) await showError(context, e);
    return false;
  }
}
