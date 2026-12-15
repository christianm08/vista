import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/service_launcher.dart';
import '../theme.dart';
import '../widgets/availability.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import 'shell.dart' show EmptyState, VistaLoading;

/// I miei servizi: chiave TMDB e scelta dei servizi di streaming che
/// l'utente ha (filtrano Scopri e mettono in evidenza "Disponibile su:").
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  final _key = TextEditingController();
  late final TextEditingController _filterCtl = TextEditingController()
    ..addListener(() => setState(() => _filter = _filterCtl.text.trim()));
  bool _checking = false;
  String? _keyError;
  Future<List<WatchProvider>>? _providers;
  String _filter = '';

  @override
  void dispose() {
    _key.dispose();
    _filterCtl.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final k = _key.text.trim();
    if (k.isEmpty) return;
    setState(() {
      _checking = true;
      _keyError = null;
    });
    try {
      await AppScope.of(context).tmdb.setKey(k);
      _key.clear();
      _providers = null;
    } on TmdbException catch (e) {
      _keyError = e.message;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = VistaLayout.of(context);
    final t = Theme.of(context).textTheme;
    final g = layout.gutter;
    return Scaffold(
      // TV: area sicura a sinistra e a destra.
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: layout.safe.left),
        child: ListenableBuilder(
          listenable: Listenable.merge([app.tmdb.client, app.user]),
          builder: (context, _) {
            final ready = app.tmdb.ready;
            if (ready) _providers ??= app.tmdb.providers();
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        g - VistaSpace.s8,
                        VistaSpace.s12,
                        g,
                        VistaSpace.s8,
                      ),
                      child: Row(
                        children: [
                          VistaIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Indietro',
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: VistaSpace.s16),
                          Text('I miei servizi', style: t.headlineSmall),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: g),
                  sliver: SliverToBoxAdapter(child: _keyCard(context, ready)),
                ),
                if (ready)
                  SliverToBoxAdapter(
                    child: FutureBuilder<List<WatchProvider>>(
                      future: _providers,
                      builder: (context, snap) {
                        if (snap.hasError) {
                          final e = snap.error;
                          return Padding(
                            padding: EdgeInsets.all(g),
                            child: EmptyState.error(
                              title: 'Non riesco a caricare i servizi',
                              message: e is TmdbException
                                  ? e.message
                                  : 'Controlla la connessione e riprova.',
                              onAction: () => setState(() => _providers = null),
                            ),
                          );
                        }
                        if (!snap.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(VistaSpace.s48),
                            child: VistaLoading(),
                          );
                        }
                        return _grid(
                          context,
                          layout,
                          mainProviders(snap.data!),
                        );
                      },
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      g,
                      VistaSpace.s24,
                      g,
                      VistaSpace.s48,
                    ),
                    child: Text(
                      'Questo prodotto usa l\'API di TMDB ma non è approvato né certificato da TMDB. '
                      'I dati sulla disponibilità nei servizi sono forniti da JustWatch.',
                      style: t.bodySmall?.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _keyCard(BuildContext context, bool ready) {
    final t = Theme.of(context).textTheme;
    final tmdb = AppScope.of(context).tmdb;
    return VistaPanel(
      radius: VistaRadius.card,
      padding: const EdgeInsets.all(VistaSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ready ? Icons.check_circle_rounded : Icons.key_rounded,
                color: ready ? VistaColors.accent : VistaColors.textSecondary,
              ),
              const SizedBox(width: VistaSpace.s12),
              Expanded(
                child: Text(
                  ready ? 'TMDB collegato' : 'Collega TMDB',
                  style: t.titleMedium,
                ),
              ),
              if (ready && tmdb.userKey)
                VistaButton.tonal(
                  label: 'Togli la chiave',
                  onPressed: () async {
                    await tmdb.removeKey();
                    setState(() => _providers = null);
                  },
                ),
            ],
          ),
          const SizedBox(height: VistaSpace.s8),
          Text(
            ready
                ? 'Film, serie, locandine, cast e disponibilità arrivano da TMDB. '
                      'Puoi sostituire la chiave quando vuoi.'
                : 'TMDB è il database gratuito di film e serie usato da Plex e da molte app. '
                      'Crea un account su themoviedb.org, poi in Impostazioni → API copia la '
                      '"Chiave API" o il "Token di accesso in lettura" e incollalo qui.',
            style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
          ),
          const SizedBox(height: VistaSpace.s12),
          Row(
            children: [
              Expanded(
                child: TvTextField(
                  controller: _key,
                  hint: ready
                      ? 'Nuova chiave TMDB (facoltativa)'
                      : 'Chiave API o token TMDB',
                  obscure: true,
                  autofocus: !ready,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveKey(),
                ),
              ),
              const SizedBox(width: VistaSpace.s12),
              VistaButton.primary(
                label: _checking ? 'Verifico…' : 'Salva',
                onPressed: _checking ? null : _saveKey,
              ),
            ],
          ),
          if (_keyError != null) ...[
            const SizedBox(height: VistaSpace.s8),
            Text(
              _keyError!,
              style: t.bodyMedium?.copyWith(color: VistaColors.error),
            ),
          ],
          if (!ready) ...[
            const SizedBox(height: VistaSpace.s8),
            Align(
              alignment: Alignment.centerLeft,
              child: VistaButton.tonal(
                label: 'Apri themoviedb.org',
                icon: Icons.open_in_new_rounded,
                onPressed: () =>
                    openLink('https://www.themoviedb.org/settings/api'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _grid(
    BuildContext context,
    VistaLayout layout,
    List<WatchProvider> all,
  ) {
    final t = Theme.of(context).textTheme;
    final user = AppScope.of(context).user;
    final mine = user.services.toSet();
    final g = layout.gutter;
    final f = _filter.toLowerCase();
    final list = [
      for (final p in all)
        if (f.isEmpty || p.name.toLowerCase().contains(f)) p,
    ];
    final tileW = layout.compact
        ? VistaSize.providerTileCompact
        : VistaSize.providerTile;
    return Padding(
      padding: EdgeInsets.fromLTRB(g, VistaSpace.s24, g, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mine.isEmpty
                      ? 'Quali servizi hai?'
                      : 'Hai scelto ${mine.length} servizi',
                  style: t.titleMedium,
                ),
              ),
              SizedBox(
                width: layout.compact
                    ? VistaSize.filterFieldCompact
                    : VistaSize.filterField,
                child: TvTextField(
                  controller: _filterCtl,
                  hint: 'Filtra',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: VistaSize.iconSmall,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: VistaSpace.s4),
          Text(
            'Scopri mostrerà i loro cataloghi e "Disponibile su" li metterà per primi.',
            style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
          ),
          const SizedBox(height: VistaSpace.s16),
          Wrap(
            spacing: VistaSpace.s16,
            runSpacing: VistaSpace.s16,
            children: [
              for (final p in list)
                SizedBox(
                  width: tileW,
                  child: VistaFocusable(
                    radius: VistaRadius.card,
                    fill: mine.contains(p.id)
                        ? VistaColors.surfaceSelected
                        : VistaColors.surface,
                    semanticLabel: p.name,
                    onTap: () {
                      final next = [...user.services];
                      next.contains(p.id) ? next.remove(p.id) : next.add(p.id);
                      user.setServices(next);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(VistaSpace.s12),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ProviderLogo(p, size: VistaSize.providerLogo),
                              if (mine.contains(p.id))
                                const Positioned(
                                  right: -VistaSpace.s8,
                                  top: -VistaSpace.s8,
                                  child: Icon(
                                    Icons.check_circle_rounded,
                                    color: VistaColors.accent,
                                    size: VistaSize.icon,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: VistaSpace.s8),
                          Text(
                            p.name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodySmall?.copyWith(
                              color: mine.contains(p.id)
                                  ? VistaColors.text
                                  : VistaColors.textBody,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
