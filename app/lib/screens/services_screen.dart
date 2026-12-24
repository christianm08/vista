import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/service_launcher.dart';
import '../theme.dart';
import '../widgets/availability.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_page.dart';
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

  /// Già collegato: il campo della chiave si apre solo su richiesta.
  bool _changingKey = false;
  final _changeFocus = FocusNode(debugLabel: 'cambia chiave');
  String? _keyError;
  Future<List<WatchProvider>>? _providers;
  String _filter = '';

  @override
  void dispose() {
    _key.dispose();
    _changeFocus.dispose();
    _filterCtl.dispose();
    super.dispose();
  }

  /// Apre o chiude il campo della chiave; il fuoco segue.
  void _changeKey(bool open) {
    _key.clear();
    // Senza nessuno a fuoco lo prende il campo che compare (autofocus).
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _changingKey = open;
      _keyError = null;
    });
    if (open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _changeFocus.requestFocus();
    });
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
      _changingKey = false;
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
    return VistaPage(
      builder: (context, page) => ListenableBuilder(
        listenable: Listenable.merge([app.tmdb.client, app.user]),
        builder: (context, _) {
          final g = page.left;
          final ready = app.tmdb.ready;
          if (ready) _providers ??= app.tmdb.providers();
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: page.copyWith(bottom: VistaSpace.s16),
                sliver: const SliverToBoxAdapter(
                  child: VistaPageHeader('I miei servizi'),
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
                      return _grid(context, layout, mainProviders(snap.data!));
                    },
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    g,
                    VistaSpace.s24,
                    g,
                    page.bottom,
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
    );
  }

  Widget _keyCard(BuildContext context, bool ready) {
    final t = Theme.of(context).textTheme;
    final layout = VistaLayout.of(context);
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
                ready ? VistaIcons.checkCircle : VistaIcons.key,
                fill: ready ? 1 : 0,
                color: ready ? VistaColors.accent : VistaColors.textSecondary,
              ),
              const SizedBox(width: VistaSpace.s12),
              Expanded(
                child: Text(
                  ready ? 'TMDB collegato' : 'Collega TMDB',
                  style: t.titleMedium,
                ),
              ),
              if (ready && !_changingKey)
                VistaButton.tonal(
                  focusNode: _changeFocus,
                  label: 'Cambia chiave',
                  onPressed: () => _changeKey(true),
                ),
            ],
          ),
          const SizedBox(height: VistaSpace.s8),
          Text(
            ready
                ? 'Film, serie, locandine, cast e disponibilità arrivano da TMDB.'
                : 'TMDB è il database gratuito di film e serie usato da Plex e da molte app. '
                      'Crea un account su themoviedb.org; nelle impostazioni, alla voce API, copia la '
                      '"Chiave API" o il "Token di accesso in lettura" e incollalo qui.',
            style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
          ),
          if (!ready || _changingKey) ...[
            const SizedBox(height: VistaSpace.s12),
            Row(
              children: [
                Expanded(
                  child: TvTextField(
                    controller: _key,
                    hint: 'Chiave API o token TMDB',
                    obscure: true,
                    // Sul telefono la tastiera coprirebbe le istruzioni.
                    autofocus: _changingKey || !layout.compact,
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
            const SizedBox(height: VistaSpace.s12),
            Wrap(
              spacing: VistaSpace.s12,
              runSpacing: VistaSpace.s12,
              children: [
                VistaButton.tonal(
                  label: 'Apri themoviedb.org',
                  icon: VistaIcons.openInNew,
                  onPressed: () =>
                      openLink('https://www.themoviedb.org/settings/api'),
                ),
                if (ready)
                  VistaButton.tonal(
                    label: 'Annulla',
                    onPressed: () => _changeKey(false),
                  ),
                if (ready && tmdb.userKey)
                  VistaButton.tonal(
                    label: 'Togli la mia chiave',
                    onPressed: () async {
                      await tmdb.removeKey();
                      if (!mounted) return;
                      setState(() {
                        _providers = null;
                        _changingKey = false;
                      });
                    },
                  ),
              ],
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
    final g = layout.page().left;
    final f = _filter.toLowerCase();
    final list = [
      for (final p in all)
        if (f.isEmpty || p.name.toLowerCase().contains(f)) p,
    ];
    final filter = TvTextField.search(
      controller: _filterCtl,
      hint: 'Cerca un servizio',
    );
    // Due righe per tutti: un nome lungo non rende la casella più alta.
    final nameHeight =
        MediaQuery.textScalerOf(context).scale(t.bodySmall!.fontSize!) *
        t.bodySmall!.height! *
        2;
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mine.isEmpty
                          ? 'Quali servizi hai?'
                          : 'Hai scelto '
                                '${plural(mine.length, 'servizio', 'servizi')}',
                      style: t.titleMedium,
                    ),
                    const SizedBox(height: VistaSpace.s4),
                    Text(
                      'Scopri mostrerà i loro cataloghi e "Disponibile su" '
                      'li metterà per primi.',
                      style: t.bodySmall?.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!layout.compact) ...[
                const SizedBox(width: VistaSpace.s24),
                SizedBox(width: VistaSize.filterField, child: filter),
              ],
            ],
          ),
          if (layout.compact) ...[
            const SizedBox(height: VistaSpace.s12),
            filter,
          ],
          const SizedBox(height: VistaSpace.s16),
          Wrap(
            spacing: VistaSpace.s16,
            runSpacing: VistaSpace.s16,
            children: [
              for (final (i, p) in list.indexed)
                SizedBox(
                  key: ValueKey(p.id),
                  width: tileW,
                  child: VistaFocusable(
                    autofocus: i == 0 && layout.tv,
                    radius: VistaRadius.card,
                    fill: mine.contains(p.id)
                        ? VistaColors.selected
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
                                    VistaIcons.checkCircle,
                                    fill: 1,
                                    color: VistaColors.accent,
                                    size: VistaSize.icon,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: VistaSpace.s8),
                          SizedBox(
                            height: nameHeight.ceilToDouble(),
                            child: Text(
                              p.name,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(
                                color: mine.contains(p.id)
                                    ? VistaColors.onSelected
                                    : VistaColors.textBody,
                              ),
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
