import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:responsive_framework/responsive_framework.dart';

import '/core/feedback.dart';
import '/core/validators.dart';
import '/models/artist_result.dart';
import '/models/release_result.dart';
import '/models/vinyl_record.dart';
import '/providers/record_form_controller.dart';
import '/services/bff_client.dart';
import '/widgets/common/cover_image.dart';

/// Formulario de disco. Lee su estado de un [RecordFormController] propio de
/// la pantalla. Buscar en Discogs autocompleta, pero ningún campo lo exige.
class RecordForm extends StatefulWidget {
  const RecordForm({super.key});

  @override
  State<RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<RecordForm> {
  final _formKey = GlobalKey<FormState>();

  Future<void> _save() async {
    final form = context.read<RecordFormController>();
    if (!_formKey.currentState!.validate()) return;

    if (form.isDuplicate) {
      final proceed = await confirmDialog(
        context,
        title: 'Disco repetido',
        message: 'Ya tienes esta edición guardada. ¿Quieres añadirla otra vez?',
        confirmLabel: 'Añadir igualmente',
      );
      if (!proceed || !mounted) return;
    }

    final error = await form.save();
    if (!mounted) return;
    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }
    showSnack(
      context,
      form.isEditing ? 'Cambios guardados.' : 'Disco añadido.',
    );
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed('coleccion');
    }
  }

  Future<void> _refresh() async {
    final error = await context.read<RecordFormController>().refreshFromDiscogs();
    if (!mounted) return;
    showSnack(
      context,
      error ?? 'Datos actualizados desde Discogs.',
      error: error != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = context.watch<RecordFormController>();
    final theme = Theme.of(context);
    final wide = ResponsiveBreakpoints.of(context).largerThan(MOBILE);
    final busy = form.isSaving || form.isLoadingDetail;

    Widget pair(Widget a, Widget b) =>
        wide
            ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: a),
                const SizedBox(width: 12),
                Expanded(child: b),
              ],
            )
            : Column(children: [a, const SizedBox(height: 12), b]);

    return Form(
      key: _formKey,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!form.isEditing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Escribe el artista y elige el disco para rellenar la '
                    'ficha desde Discogs, o complétala a mano.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              if (form.isLoadingDetail)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(),
                ),
              pair(_ArtistField(form: form), _TitleField(form: form)),
              const SizedBox(height: 12),
              pair(
                TextFormField(
                  controller: form.genre,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Género',
                    prefixIcon: Icon(Icons.music_note),
                  ),
                ),
                TextFormField(
                  controller: form.year,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Año',
                    prefixIcon: Icon(Icons.calendar_today),
                    counterText: '',
                  ),
                  validator: Validators.year,
                ),
              ),
              const SizedBox(height: 12),
              pair(
                TextFormField(
                  controller: form.label,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Sello',
                    prefixIcon: Icon(Icons.library_music),
                  ),
                ),
                TextFormField(
                  controller: form.origin,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Procedencia',
                    hintText: 'Dónde lo conseguiste',
                    prefixIcon: Icon(Icons.store_mall_directory),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: form.notes,
                maxLines: null,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'Notas',
                  prefixIcon: Icon(Icons.notes),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              SegmentedButton<RecordStatus>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: RecordStatus.coleccion,
                    icon: Icon(Icons.album_outlined),
                    label: Text('En mi colección'),
                  ),
                  ButtonSegment(
                    value: RecordStatus.deseado,
                    icon: Icon(Icons.bookmark_border),
                    label: Text('Lo quiero'),
                  ),
                ],
                selected: {form.estado},
                onSelectionChanged: (s) => form.setStatus(s.first),
              ),
              const SizedBox(height: 20),
              _CoverPicker(form: form, enabled: !busy),
              if (form.tracklist.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Tracklist: ${form.tracklist.length} pistas',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (form.isEditing && form.canRefreshFromDiscogs)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: busy ? null : _refresh,
                    icon: const Icon(Icons.sync),
                    label: const Text('Actualizar desde Discogs'),
                  ),
                ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: busy ? null : _save,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child:
                    form.isSaving
                        ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : Text(
                          form.isEditing ? 'Guardar cambios' : 'Guardar disco',
                        ),
              ),
              const SizedBox(height: 12),
              Text(
                'Datos de discos proporcionados por Discogs.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _suggestionsError(BuildContext context, Object error) => Padding(
  padding: const EdgeInsets.all(12),
  child: Text(describeError(error)),
);

class _ArtistField extends StatelessWidget {
  const _ArtistField({required this.form});

  final RecordFormController form;

  @override
  Widget build(BuildContext context) {
    return TypeAheadField<ArtistResult>(
      controller: form.artist,
      hideOnEmpty: true,
      debounceDuration: const Duration(milliseconds: 400),
      suggestionsCallback: form.searchArtists,
      errorBuilder: _suggestionsError,
      builder:
          (context, controller, focusNode) => TextFormField(
            controller: controller,
            focusNode: focusNode,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Artista',
              prefixIcon: const Icon(Icons.person),
              suffixIcon:
                  form.selectedArtist == null
                      ? null
                      : const Tooltip(
                        message: 'Artista de Discogs seleccionado',
                        child: Icon(Icons.check_circle_outline),
                      ),
            ),
            validator: Validators.required,
            onChanged: form.onArtistChanged,
          ),
      itemBuilder: (_, a) => ListTile(dense: true, title: Text(a.name)),
      onSelected: form.selectArtist,
    );
  }
}

class _TitleField extends StatelessWidget {
  const _TitleField({required this.form});

  final RecordFormController form;

  @override
  Widget build(BuildContext context) {
    return TypeAheadField<ReleaseResult>(
      controller: form.title,
      hideOnEmpty: true,
      debounceDuration: const Duration(milliseconds: 400),
      suggestionsCallback: form.searchReleases,
      errorBuilder: _suggestionsError,
      builder:
          (context, controller, focusNode) => TextFormField(
            controller: controller,
            focusNode: focusNode,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Título',
              prefixIcon: const Icon(Icons.album),
              helperText:
                  form.selectedArtist == null
                      ? null
                      : 'Escribe para ver sus vinilos en Discogs',
            ),
            validator: Validators.required,
          ),
      itemBuilder:
          (_, r) => ListTile(
            dense: true,
            leading: CoverImage(url: r.thumb ?? '', size: 40, radius: 4),
            title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: r.subtitle.isEmpty ? null : Text(r.subtitle),
          ),
      onSelected: (release) async {
        final error = await form.selectRelease(release);
        if (error != null && context.mounted) {
          showSnack(context, error, error: true);
        }
      },
    );
  }
}

class _CoverPicker extends StatelessWidget {
  const _CoverPicker({required this.form, required this.enabled});

  final RecordFormController form;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final error = await form.pickCover();
    if (error != null && context.mounted) {
      showSnack(context, error, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final picked = form.pickedCover;

    return Row(
      children: [
        SizedBox(
          width: 120,
          height: 120,
          child:
              picked != null
                  ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      picked.bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  )
                  : CoverImage(url: form.coverUrl, size: 120),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: enabled ? () => _pick(context) : null,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(form.hasCover ? 'Cambiar portada' : 'Elegir portada'),
              ),
              if (form.hasCover)
                TextButton.icon(
                  onPressed: enabled ? form.removeCover : null,
                  icon: const Icon(Icons.close),
                  label: const Text('Quitar portada'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
