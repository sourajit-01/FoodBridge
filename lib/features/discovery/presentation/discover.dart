import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/config.dart';
import '../../../core/services/location.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';

class Listings extends ConsumerStatefulWidget {
  const Listings({
    super.key,
    required this.mode,
    this.focus = false,
    this.recommended = false,
  });
  final String mode;
  final bool focus, recommended;
  @override
  ConsumerState<Listings> createState() => _ListingsState();
}

class _ListingsState extends ConsumerState<Listings> {
  final search = TextEditingController();
  late String sort = widget.recommended ? 'match' : 'recent';
  String? category, diet;
  bool verified = false, map = false, fetching = false, more = true;
  int offset = 0;
  double? lat, lng;
  num? km, minimum;
  int? hours;
  String term = '';
  Timer? debounce;
  List<Json> extra = [];
  bool get discovery => widget.mode == 'discover';
  Json get filters => {
    'q': term,
    'sort': sort,
    if (category != null) 'category': category,
    if (diet != null) 'diet': diet,
    if (verified) 'verified': true,
    if (km != null) 'km': km,
    if (minimum != null) 'minimum': minimum,
    if (hours != null) 'hours': hours,
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
  };
  String get action => widget.mode == 'history' ? 'mine' : widget.mode;
  void reset(VoidCallback adjust) => setState(() {
    adjust();
    offset = 0;
    extra = [];
    more = true;
    fetching = false;
  });
  @override
  void didUpdateWidget(covariant Listings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recommended != widget.recommended) {
      reset(() => sort = widget.recommended ? 'match' : 'recent');
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void searchChanged(String value) {
    debounce?.cancel();
    debounce = Timer(
      const Duration(milliseconds: 300),
      () => reset(() => term = value.trim()),
    );
  }

  Future<void> nextPage() async {
    final snapshot = query(action, filters);
    setState(() => fetching = true);
    try {
      final page = rows(
        await ref.read(gatewayProvider)!.read(action, {
          ...filters,
          'offset': offset + 20,
        }),
      );
      if (mounted && snapshot == query(action, filters)) {
        setState(() {
          extra.addAll(page);
          offset += 20;
          more = page.length == 20;
        });
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted && snapshot == query(action, filters)) {
        setState(() => fetching = false);
      }
    }
  }

  Future<void> useLocation() async {
    try {
      final p = await locate();
      if (mounted) {
        reset(() {
          lat = p.latitude;
          lng = p.longitude;
          sort = 'distance';
        });
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  Future<void> openFilters() async {
    String? selection = diet;
    var checked = verified;
    var sorting = sort;
    num? range = km, quantity = minimum;
    int? window = hours;
    final receiver = ref.read(meProvider).value?.role == Role.ngo;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .75,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Search filters',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 13),
                DropdownButtonFormField(
                  initialValue: sorting,
                  decoration: const InputDecoration(labelText: 'Sort by'),
                  items: [
                    const DropdownMenuItem(
                      value: 'recent',
                      child: Text('Recently posted'),
                    ),
                    const DropdownMenuItem(
                      value: 'distance',
                      child: Text('Distance'),
                    ),
                    const DropdownMenuItem(
                      value: 'urgency',
                      child: Text('Pickup urgency'),
                    ),
                    if (receiver)
                      const DropdownMenuItem(
                        value: 'match',
                        child: Text('Best match'),
                      ),
                  ],
                  onChanged: (v) => update(() => sorting = v!),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField(
                  initialValue: selection ?? 'all',
                  decoration: const InputDecoration(
                    labelText: 'Dietary preference',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All')),
                    DropdownMenuItem(value: 'veg', child: Text('Vegetarian')),
                    DropdownMenuItem(
                      value: 'non',
                      child: Text('Non-vegetarian'),
                    ),
                  ],
                  onChanged: (v) =>
                      update(() => selection = v == 'all' ? null : v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<num>(
                  initialValue: range ?? 0,
                  decoration: const InputDecoration(
                    labelText: 'Distance (requires a location)',
                  ),
                  items: [
                    for (final i in [0, 5, 15, 30])
                      DropdownMenuItem(
                        value: i,
                        child: Text(i == 0 ? 'Any distance' : 'Within $i km'),
                      ),
                  ],
                  onChanged: (v) => update(() => range = v == 0 ? null : v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<num>(
                  initialValue: quantity ?? 0,
                  decoration: const InputDecoration(
                    labelText: 'Minimum listing quantity',
                  ),
                  items: [
                    for (final i in [0, 5, 10, 25])
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          i == 0 ? 'Any quantity' : '$i+ (listing units)',
                        ),
                      ),
                  ],
                  onChanged: (v) => update(() => quantity = v == 0 ? null : v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField(
                  initialValue: window ?? 0,
                  decoration: const InputDecoration(
                    labelText: 'Pickup deadline',
                  ),
                  items: [
                    for (final i in [0, 1, 2, 4])
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          i == 0 ? 'Any deadline' : 'Within $i hours',
                        ),
                      ),
                  ],
                  onChanged: (v) => update(() => window = v == 0 ? null : v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Verified donors only'),
                  value: checked,
                  onChanged: (v) => update(() => checked = v),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Apply filters'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (apply == true && mounted) {
      reset(() {
        diet = selection;
        verified = checked;
        sort = sorting;
        km = range;
        minimum = quantity;
        hours = window;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(meProvider).value?.role;
    final request = query(action, filters);
    final state = ref.watch(queryProvider(request));
    final title = switch (widget.mode) {
      'discover' =>
        role == Role.volunteer ? 'Pickup opportunities' : 'Discover food',
      'saved' => 'Saved donations',
      'history' => 'Donation history',
      _ => switch (role) {
        Role.volunteer => 'My deliveries',
        Role.ngo => 'My requests',
        _ => 'My donations',
      },
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (discovery)
            IconButton(
              tooltip: 'Use current location',
              onPressed: useLocation,
              icon: const Icon(Icons.my_location_outlined),
            ),
          if (discovery)
            IconButton(
              tooltip: map ? 'Show list' : 'Show map',
              onPressed: () => setState(() => map = !map),
              icon: Icon(map ? Icons.view_list_outlined : Icons.map_outlined),
            ),
        ],
      ),
      body: PageList(
        refresh: () async {
          reset(() {});
          final _ = await ref.refresh(queryProvider(request).future);
        },
        children: [
          TextField(
            controller: search,
            autofocus: widget.focus,
            onChanged: searchChanged,
            decoration: InputDecoration(
              hintText: 'Search food or neighborhoods',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: discovery
                  ? IconButton(
                      onPressed: openFilters,
                      tooltip: 'Search filters',
                      icon: const Icon(Icons.tune_rounded),
                    )
                  : null,
            ),
          ),
          if (discovery) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final type in [null, ...categories])
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: ChoiceChip(
                        label: Text(type ?? 'All food'),
                        selected: category == type,
                        onSelected: (_) => reset(() => category = type),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          AsyncPanel(
            value: state,
            onRetry: () => ref.invalidate(queryProvider(request)),
            builder: (data) {
              final first = rows(data);
              final distinct = {
                for (final row in [...first, ...extra]) row['id']: row,
              };
              final list = distinct.values
                  .map(Donation.new)
                  .where(
                    (d) => widget.mode == 'history' ? d.stage.terminal : true,
                  )
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data['offline'] == true)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Tag(
                        'Cached results',
                        icon: Icons.cloud_off_outlined,
                      ),
                    ),
                  if (sort == 'match')
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Tag(
                        'Recommended for your organization',
                        icon: Icons.auto_awesome_outlined,
                      ),
                    ),
                  if (map)
                    SizedBox(height: 340, child: ListingMap(donations: list)),
                  if (list.isEmpty)
                    Empty(
                      'No donations found',
                      sort == 'match'
                          ? 'Add your organization’s GPS, demand, and capacity, or browse all listings.'
                          : 'Try a different search or check again later.',
                      icon: Icons.search_off_outlined,
                      action: sort == 'match' ? 'Show all listings' : null,
                      onTap: () => reset(() => sort = 'recent'),
                    ),
                  if (!map)
                    for (final d in list) ...[
                      DonationTile(d, discover: discovery),
                      if (sort == 'match' && d.value('match_reason').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 0, 6, 9),
                          child: Text(d.value('match_reason')),
                        ),
                    ],
                  if (first.length == 20 && more && !map)
                    OutlinedButton(
                      onPressed: fetching ? null : nextPage,
                      child: Text(fetching ? 'Loading…' : 'Load more'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class ListingMap extends StatelessWidget {
  const ListingMap({super.key, required this.donations});
  final List<Donation> donations;
  @override
  Widget build(BuildContext context) {
    if (!Config.maps || kIsWeb) {
      return const Empty(
        'Map unavailable',
        'Use the listing view to browse food by neighborhood. Maps are available in configured Android and iOS builds.',
        icon: Icons.map_outlined,
      );
    }
    final mapped = donations
        .where((d) => d.json['lat'] is num && d.json['lng'] is num)
        .toList();
    if (mapped.isEmpty) {
      return const Empty(
        'No map locations',
        'These listings use neighborhood or manual pickup addresses.',
        icon: Icons.location_off_outlined,
      );
    }
    LatLng point(Donation d) => LatLng(
      (d.json['lat'] as num).toDouble(),
      (d.json['lng'] as num).toDouble(),
    );
    const cluster = ClusterManagerId('food');
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: point(mapped.first),
          zoom: 12,
        ),
        clusterManagers: {ClusterManager(clusterManagerId: cluster)},
        markers: {
          for (final d in mapped)
            Marker(
              markerId: MarkerId(d.id),
              clusterManagerId: cluster,
              position: point(d),
              infoWindow: InfoWindow(
                title: d.title,
                snippet: d.area,
                onTap: () => context.push('/donation/${d.id}'),
              ),
            ),
        },
      ),
    );
  }
}
