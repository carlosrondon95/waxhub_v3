import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/models/collection_stats.dart';
import '/providers/collection_provider.dart';
import '/widgets/common/empty_state.dart';

/// Informe de uso: estadísticas calculadas sobre la colección ya cargada.
class InformeUsoScreen extends StatefulWidget {
  const InformeUsoScreen({super.key});

  @override
  State<InformeUsoScreen> createState() => _InformeUsoScreenState();
}

class _InformeUsoScreenState extends State<InformeUsoScreen> {
  /// Días del periodo; `null` es "siempre".
  static const _periods = <(String, int?)>[
    ('7 días', 7),
    ('30 días', 30),
    ('1 año', 365),
    ('Siempre', null),
  ];

  int? _days = 30;

  @override
  Widget build(BuildContext context) {
    final collection = context.watch<CollectionProvider>();
    final theme = Theme.of(context);

    final Widget body;
    if (collection.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (collection.allRecords.isEmpty) {
      body = const EmptyState(
        icon: Icons.insert_chart_outlined,
        title: 'Aún no hay datos',
        message: 'Añade discos a tu colección para ver tus estadísticas.',
      );
    } else {
      final stats = collection.stats(days: _days);
      final period = _days == null ? 'en total' : 'en el periodo';

      body = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<int?>(
                  showSelectedIcon: false,
                  segments: [
                    for (final (label, days) in _periods)
                      ButtonSegment(value: days, label: Text(label)),
                  ],
                  selected: {_days},
                  onSelectionChanged: (s) => setState(() => _days = s.first),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _Metric(
                    icon: Icons.album_outlined,
                    value: stats.total,
                    label: 'Discos',
                  ),
                  _Metric(
                    icon: Icons.person_outline,
                    value: stats.artists,
                    label: 'Artistas',
                  ),
                  _Metric(
                    icon: Icons.favorite_border,
                    value: stats.favorites,
                    label: 'Favoritos',
                  ),
                  _Metric(
                    icon: Icons.bookmark_border,
                    value: stats.wishlist,
                    label: 'Deseados',
                  ),
                  _Metric(
                    icon: Icons.add_circle_outline,
                    value: stats.addedInPeriod,
                    label: 'Añadidos $period',
                  ),
                  _Metric(
                    icon: Icons.star_border,
                    value: stats.favoritedInPeriod,
                    label: 'Favoritos $period',
                  ),
                ],
              ),
              _Ranking(title: 'Artistas más presentes', entries: stats.topArtists),
              _Ranking(title: 'Géneros', entries: stats.topGenres),
              _Ranking(title: 'Décadas', entries: stats.decades),
              const SizedBox(height: 12),
              Text(
                'Los discos deseados no cuentan en las estadísticas.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Informe de uso')),
      body: SafeArea(child: body),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value, required this.label});

  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 170,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text('$value', style: theme.textTheme.headlineMedium),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista con barras proporcionales. No se pinta si no hay datos.
class _Ranking extends StatelessWidget {
  const _Ranking({required this.title, required this.entries});

  final String title;
  final List<CountEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final max = entries.map((e) => e.count).reduce((a, b) => a > b ? a : b);

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final e in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text('${e.count}', style: theme.textTheme.bodySmall),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: e.count / max,
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
