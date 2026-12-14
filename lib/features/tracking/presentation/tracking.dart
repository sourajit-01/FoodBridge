import 'dart:async';

import '../data/routes.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config.dart';
import '../../../core/services/location.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';
import '../../donations/domain/gateway.dart';
import '../../donations/presentation/flow_ui.dart';

class TrackingPage extends ConsumerStatefulWidget {
  const TrackingPage({super.key, required this.id});
  final String id;
  @override
  ConsumerState<TrackingPage> createState() => _TrackingPageState();
}

class _TrackingPageState extends ConsumerState<TrackingPage>
    with WidgetsBindingObserver {
  StreamSubscription<Position>? sub;
  DateTime? last;
  bool busy = false;
  late final Gateway gateway = ref.read(gatewayProvider)!;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(stop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(stop());
    }
  }

  Future<void> stop() async {
    final stream = sub;
    if (stream == null) return;
    sub = null;
    await stream.cancel();
    try {
      await gateway.write('sharing', {'id': widget.id, 'enabled': false});
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> push(Position p) async {
    final now = DateTime.now();
    if (last != null && now.difference(last!) < const Duration(seconds: 15)) {
      return;
    }
    last = now;
    try {
      await gateway.write('position', {
        'id': widget.id,
        'lat': p.latitude,
        'lng': p.longitude,
      });
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  Future<void> enable() async {
    setState(() => busy = true);
    try {
      final p = await locate();
      if (!mounted) return;
      await gateway.write('sharing', {'id': widget.id, 'enabled': true});
      if (!mounted) {
        await gateway.write('sharing', {'id': widget.id, 'enabled': false});
        return;
      }
      sub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 35,
            ),
          ).listen(
            (p) => unawaited(push(p)),
            onError: (Object e) {
              if (mounted) toast(context, friendly(e));
              unawaited(stop());
            },
          );
      unawaited(push(p));
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = query('detail', {'id': widget.id});
    final state = ref.watch(queryProvider(q));
    final route = ref.watch(deliveryRouteProvider(widget.id)).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Delivery tracking')),
      body: PageList(
        children: [
          AsyncPanel(
            value: state,
            onRetry: () => ref.invalidate(queryProvider(q)),
            builder: (data) {
              final d = Donation(data);
              if (!d.isRenderable) {
                return const Empty(
                  'Donation unavailable',
                  'This listing is not available in the current account.',
                );
              }
              final drop =
                  (data['dropoff'] as Map?)?.cast<String, dynamic>() ?? {};
              final live =
                  (data['tracking'] as Map?)?.cast<String, dynamic>() ?? {};
              LatLng? point(Json item) =>
                  item['lat'] is num && item['lng'] is num
                  ? LatLng(
                      (item['lat'] as num).toDouble(),
                      (item['lng'] as num).toDouble(),
                    )
                  : null;
              final a = point(data), b = point(drop), v = point(live);
              final active =
                  d.stage.index >= Stage.assigned.index &&
                  d.stage.index <= Stage.transit.index;
              final address =
                  d.stage.index >= Stage.picked.index && drop['address'] != null
                  ? drop['address'].toString()
                  : d.value('address');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RescueFlowHeader(
                    eyebrow: 'HANDOFF  /  DELIVERY TRACKING',
                    title: d.title,
                    subtitle: 'Current status: ${d.stage.label}',
                    icon: Icons.route_outlined,
                  ),
                  const SizedBox(height: 16),
                  if (a != null && Config.maps && !kIsWeb)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        height: 270,
                        child: GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: v ?? a,
                            zoom: 13,
                          ),
                          markers: {
                            Marker(
                              markerId: const MarkerId('pickup'),
                              position: a,
                              infoWindow: const InfoWindow(title: 'Pickup'),
                            ),
                            if (b != null)
                              Marker(
                                markerId: const MarkerId('dropoff'),
                                position: b,
                                infoWindow: const InfoWindow(title: 'Drop-off'),
                              ),
                            if (v != null)
                              Marker(
                                markerId: const MarkerId('volunteer'),
                                position: v,
                                infoWindow: const InfoWindow(
                                  title: 'Volunteer',
                                ),
                              ),
                          },
                          polylines: {
                            if (b != null)
                              Polyline(
                                polylineId: const PolylineId('direct'),
                                points: route?.points ?? [a, b],
                                width: 3,
                                color: colors(context).primary,
                                patterns: route == null
                                    ? [PatternItem.dash(12), PatternItem.gap(8)]
                                    : const [],
                              ),
                          },
                        ),
                      ),
                    ),
                  if (route != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Text(
                        '${(route.meters / 1000).toStringAsFixed(1)} km by road · ${(route.seconds / 60).ceil()} min estimated',
                      ),
                    ),
                  if (route == null && a != null && b != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Text(
                        '${(Geolocator.distanceBetween(a.latitude, a.longitude, b.latitude, b.longitude) / 1000).toStringAsFixed(1)} km straight-line distance',
                      ),
                    ),
                  const SizedBox(height: 10),
                  const SectionTitle('Pickup and drop-off'),
                  const SizedBox(height: 8),
                  Surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.trip_origin),
                          title: const Text('Pickup'),
                          subtitle: Text(
                            d.value('address').isEmpty
                                ? d.area
                                : d.value('address'),
                          ),
                        ),
                        if (drop['address'] != null) ...[
                          const Divider(height: 8),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.place_outlined),
                            title: const Text('Drop-off'),
                            subtitle: Text('${drop['address']}'),
                          ),
                        ],
                        if (live['created_at'] != null) ...[
                          const SizedBox(height: 8),
                          RescueFlowNote(
                            icon: Icons.location_searching_outlined,
                            text:
                                'Location updated · ${shortDate(context, DateTime.parse(live['created_at'] as String))}',
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 9),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final uri = Uri.https('www.google.com', '/maps/dir/', {
                          'api': '1',
                          'destination': address,
                        });
                        try {
                          if (!await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              ) &&
                              context.mounted) {
                            toast(context, 'Could not open directions.');
                          }
                        } catch (e) {
                          if (context.mounted) toast(context, friendly(e));
                        }
                      },
                      icon: const Icon(Icons.directions_outlined),
                      label: const Text('Open directions and ETA'),
                    ),
                  ],
                  if (data['is_volunteer'] == true && active) ...[
                    const SizedBox(height: 9),
                    SwitchListTile(
                      value: sub != null,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Share my live location'),
                      subtitle: const Text(
                        'Visible to the donor and receiver while this screen is active.',
                      ),
                      onChanged: busy ? null : (v) => v ? enable() : stop(),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
