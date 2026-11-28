import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/auth_errors.dart';
import '/core/constants.dart';
import '/core/feedback.dart';
import '/core/image_utils.dart';
import '/core/validators.dart';
import '/models/user_profile.dart';
import '/services/bff_client.dart';
import '/services/user_service.dart';
import '/widgets/changes/change_email_section.dart';
import '/widgets/changes/change_name_section.dart';
import '/widgets/changes/change_password_section.dart';
import '/widgets/common/centered_card.dart';
import '/widgets/common/cover_image.dart';
import '/widgets/common/empty_state.dart';

class InformationAccountScreen extends StatefulWidget {
  const InformationAccountScreen({super.key});

  @override
  State<InformationAccountScreen> createState() =>
      _InformationAccountScreenState();
}

class _InformationAccountScreenState extends State<InformationAccountScreen> {
  late final UserService _users = context.read<UserService>();

  UserProfile? _profile;
  bool _loadFailed = false;
  bool _savingAvatar = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      final profile = await _users.loadProfile();
      if (mounted) setState(() => _profile = profile);
    } on Exception {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _changeAvatar() async {
    final PreparedImage? image;
    try {
      image = await pickPreparedImage(maxSide: Limits.avatarMaxSide);
    } on ImageException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
      return;
    } on Exception {
      if (mounted) showSnack(context, 'No se pudo abrir la galería.', error: true);
      return;
    }
    if (image == null || !mounted) return;

    setState(() => _savingAvatar = true);
    try {
      await _users.updateAvatar(image.bytes, image.contentType);
      await _load();
      if (mounted) showSnack(context, 'Foto de perfil actualizada.');
    } on Exception catch (e) {
      if (mounted) showSnack(context, describeError(e), error: true);
    } finally {
      if (mounted) setState(() => _savingAvatar = false);
    }
  }

  Future<void> _deleteAccount() async {
    final profile = _profile;
    if (profile == null) return;

    final sure = await confirmDialog(
      context,
      title: 'Eliminar cuenta',
      message:
          'Se borrarán tu perfil, tus discos, tus listas y tus imágenes. '
          'Esta acción no se puede deshacer.',
      confirmLabel: 'Eliminar cuenta',
      destructive: true,
    );
    if (!sure || !mounted) return;

    // Firebase exige haber iniciado sesión hace poco para borrar la cuenta.
    String? password;
    if (!profile.isGoogle) {
      password = await promptDialog(
        context,
        title: 'Confirma tu contraseña',
        label: 'Contraseña',
        confirmLabel: 'Eliminar',
        obscure: true,
        validator: Validators.required,
      );
      if (password == null || !mounted) return;
    }

    setState(() => _deleting = true);
    try {
      if (password != null) {
        await _users.reauthenticateWithPassword(password);
      } else {
        await _users.reauthenticateWithGoogle();
      }
      // Al desaparecer el usuario, el router vuelve a la pantalla de acceso.
      await _users.deleteAccount();
    } on FirebaseAuthException catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e.code), error: true);
    } on Exception {
      if (mounted) {
        showSnack(context, 'No se pudo eliminar la cuenta.', error: true);
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;

    final Widget body;
    if (_loadFailed) {
      body = EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo cargar tu cuenta',
        actionLabel: 'Reintentar',
        onAction: _load,
      );
    } else if (profile == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = CenteredCard(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Semantics(
                button: true,
                label: 'Cambiar foto de perfil',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _savingAvatar ? null : _changeAvatar,
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      SizedBox(
                        width: 120,
                        height: 120,
                        child:
                            (profile.avatarUrl ?? '').isEmpty
                                ? CircleAvatar(
                                  backgroundColor:
                                      theme.colorScheme.surfaceContainerHighest,
                                  child: const Icon(Icons.person, size: 60),
                                )
                                : CoverImage(
                                  url: profile.avatarUrl!,
                                  size: 120,
                                  radius: 60,
                                ),
                      ),
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: theme.colorScheme.primary,
                        child:
                            _savingAvatar
                                ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                                : const Icon(
                                  Icons.camera_alt,
                                  size: 16,
                                  color: Colors.white,
                                ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              profile.nombre,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            Text(
              profile.email,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            ChangeNameSection(profile: profile, onSaved: _load),
            if (profile.isGoogle)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(
                  'Tu cuenta usa Google para iniciar sesión: el correo y la '
                  'contraseña se gestionan desde tu cuenta de Google.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else ...[
              const SizedBox(height: 24),
              ChangeEmailSection(currentEmail: profile.email),
              const SizedBox(height: 24),
              const ChangePasswordSection(),
            ],
            const Divider(height: 48),
            OutlinedButton.icon(
              onPressed: _deleting ? null : _deleteAccount,
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
                side: BorderSide(color: theme.colorScheme.error),
                minimumSize: const Size.fromHeight(50),
              ),
              icon:
                  _deleting
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.delete_forever_outlined),
              label: const Text('Eliminar cuenta'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Información de la cuenta')),
      body: body,
    );
  }
}
