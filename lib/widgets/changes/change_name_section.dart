import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/core/validators.dart';
import '/models/user_profile.dart';
import '/services/user_service.dart';

/// Cambio de nombre de usuario (máximo dos veces; el nombre es único).
class ChangeNameSection extends StatefulWidget {
  const ChangeNameSection({
    super.key,
    required this.profile,
    required this.onSaved,
  });

  final UserProfile profile;
  final Future<void> Function() onSaved;

  @override
  State<ChangeNameSection> createState() => _ChangeNameSectionState();
}

class _ChangeNameSectionState extends State<ChangeNameSection> {
  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl = TextEditingController(text: widget.profile.nombre);
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final newName = _nameCtrl.text.trim();
    if (newName == widget.profile.nombre) {
      showSnack(context, 'Ese ya es tu nombre.');
      return;
    }

    final users = context.read<UserService>();
    setState(() => _saving = true);
    try {
      if (!await users.isNameAvailable(newName)) {
        throw const NameTakenException();
      }
      await users.updateName(newName);
      await widget.onSaved();
      if (!mounted) return;
      final left = widget.profile.remainingNameChanges - 1;
      showSnack(
        context,
        left > 0
            ? 'Nombre actualizado. Te queda $left cambio.'
            : 'Nombre actualizado. Ya no puedes cambiarlo más.',
      );
    } on NameTakenException {
      if (mounted) showSnack(context, 'Ese nombre ya está en uso.', error: true);
    } on Exception catch (e) {
      debugPrint('Error al cambiar el nombre: $e');
      if (mounted) {
        showSnack(context, 'No se pudo cambiar el nombre.', error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headerStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final remaining = widget.profile.remainingNameChanges;

    if (remaining <= 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Nombre de usuario', style: headerStyle),
          const SizedBox(height: 6),
          Text(
            'Ya has usado tus dos cambios de nombre.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cambiar nombre (${remaining == 1 ? 'te queda 1 cambio' : 'te quedan $remaining cambios'})',
          style: headerStyle,
        ),
        const SizedBox(height: 8),
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nuevo nombre',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: Validators.username,
            onFieldSubmitted: (_) => _save(),
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child:
              _saving
                  ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Text('Guardar nombre'),
        ),
      ],
    );
  }
}
