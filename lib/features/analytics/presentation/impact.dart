import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';

class ImpactPage extends ConsumerStatefulWidget {
  const ImpactPage({super.key});
  @override
  ConsumerState<ImpactPage> createState() => _ImpactPageState();
}

class _ImpactPageState extends ConsumerState<ImpactPage> {
  bool week = false, community = false;
  final impactCard = GlobalKey();

  Future<void> shareCard() async {
    final boundary = impactCard.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    try {
      final picture = await boundary.toImage(pixelRatio: 2);
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      if (bytes == null || !mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: ['foodbridge-impact.png'],
          sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
        ),
      );
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = query('impact', {
      'period': week ? 'week' : 'month',
      'scope': community ? 'community' : 'personal',
    });
    final demo = ref.watch(modeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('FoodBridge impact')),
      body: PageList(
        children: [
          if (demo)
            const Align(
              alignment: Alignment.centerLeft,
              child: Tag('DEMO DATA', warm: true),
            ),
          const SizedBox(height: 8),
          Text(
            'Every rescue counts.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('This week'),
                selected: week,
                onSelected: (_) => setState(() => week = true),
              ),
              ChoiceChip(
                label: const Text('Last 30 days'),
                selected: !week,
                onSelected: (_) => setState(() => week = false),
              ),
              FilterChip(
                label: const Text('Community'),
                selected: community,
                onSelected: (v) => setState(() => community = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AsyncPanel(
            value: ref.watch(queryProvider(key)),
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              num n(String key) => data[key] as num? ?? 0;
              final trend = (data['trend'] as List? ?? []);
              final closed = n('closed');
              final done = n('completed');
              final scheme = colors(context);
              final metrics = [
                ('Food rescued', '${numLabel(n('kg'))} kg', Icons.spa_outlined),
                (
                  'Estimated servings',
                  numLabel(n('servings')),
                  Icons.restaurant_outlined,
                ),
                ('Completed rescues', numLabel(done), Icons.task_alt_outlined),
                (
                  'Contributing volunteers',
                  numLabel(n('volunteers')),
                  Icons.directions_bike_outlined,
                ),
                (
                  'Verified NGO partners',
                  numLabel(n('partners')),
                  Icons.apartment_outlined,
                ),
                (
                  'Recorded delivery distance',
                  '${numLabel(n('km'))} km',
                  Icons.route_outlined,
                ),
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data['offline'] == true)
                    const Tag('Cached results', icon: Icons.cloud_off_outlined),
                  RepaintBoundary(
                    key: impactCard,
                    child: ColoredBox(
                      color: scheme.surface,
                      child: Surface(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Brand(),
                            const SizedBox(height: 8),
                            Text(
                              "${demo ? 'Demo · ' : ''}${community ? 'Community' : 'Personal'} impact · ${week ? '7' : '30'} days",
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            for (final (label, value, icon) in metrics.take(3))
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(icon, color: scheme.primary),
                                title: Text(label),
                                trailing: Text(
                                  value,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: shareCard,
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Share impact card'),
                  ),
                  const SizedBox(height: 10),
                  for (final (label, value, icon) in metrics.skip(3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Surface(
                        child: Row(
                          children: [
                            Icon(icon, color: scheme.primary),
                            const SizedBox(width: 11),
                            Expanded(child: Text(label)),
                            Text(
                              value,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  if (trend.isNotEmpty) ...[
                    const SectionTitle('Completed rescues by UTC day'),
                    const SizedBox(height: 7),
                    Surface(
                      child: SizedBox(
                        height: 130,
                        child: LineChart(
                          LineChartData(
                            minY: 0,
                            borderData: FlBorderData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                color: scheme.primary,
                                barWidth: 3,
                                isCurved: false,
                                spots: [
                                  for (var i = 0; i < trend.length; i++)
                                    FlSpot(
                                      i.toDouble(),
                                      (trend[i]['total'] as num).toDouble(),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Surface(
                      child: SizedBox(
                        height: 120,
                        child: BarChart(
                          BarChartData(
                            borderData: FlBorderData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            barGroups: [
                              for (var i = 0; i < trend.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: (trend[i]['total'] as num)
                                          .toDouble(),
                                      width: 12,
                                      color: scheme.primary,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ] else
                    const Empty(
                      'No completed rescues in this period',
                      'Verified deliveries appear after the receiver confirms the handoff.',
                      icon: Icons.insights_outlined,
                    ),
                  if (closed > 0) ...[
                    const SizedBox(height: 12),
                    Surface(
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            height: 120,
                            child: PieChart(
                              PieChartData(
                                centerSpaceRadius: 30,
                                sectionsSpace: 0,
                                sections: [
                                  if (done > 0)
                                    PieChartSectionData(
                                      value: done.toDouble(),
                                      color: scheme.primary,
                                      showTitle: false,
                                      radius: 12,
                                    ),
                                  if (closed > done)
                                    PieChartSectionData(
                                      value: (closed - done).toDouble(),
                                      color: scheme.outlineVariant,
                                      showTitle: false,
                                      radius: 12,
                                    ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '${(100 * done / closed).round()}% of closed donations completed',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Text(
                    'If a donor provides no serving estimate for a weight-based donation, FoodBridge estimates one serving per 0.45 kg. Weight totals include weight-based listings.',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Estimated greenhouse-gas indicator · ${numLabel(n('kg') * 2.5)} kg CO₂e using an illustrative 2.5 kg CO₂e per kg of food. Actual impact varies; this is a scenario estimate.',
                  ),
                  const SizedBox(height: 10),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class AchievementsPage extends ConsumerWidget {
  const AchievementsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = query('achievements');
    final month = ref
        .watch(queryProvider(query('impact', {'scope': 'community'})))
        .value;
    final communityRescues = (month?['completed'] as num?)?.toInt();
    final done =
        (ref.watch(queryProvider(query('impact'))).value?['completed']
                    as num? ??
                0)
            .toDouble();
    return Scaffold(
      appBar: AppBar(title: const Text('Achievements')),
      body: PageList(
        children: [
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Monthly rescue goal',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '${done.toInt()} of 5 verified rescues in the last 30 days',
                ),
                const SizedBox(height: 9),
                LinearProgressIndicator(value: (done / 5).clamp(0, 1)),
              ],
            ),
          ),
          if (communityRescues != null) ...[
            const SizedBox(height: 13),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Community rescue challenge',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$communityRescues of 50 verified community rescues in the last 30 days',
                  ),
                  const SizedBox(height: 9),
                  LinearProgressIndicator(
                    value: (communityRescues / 50).clamp(0, 1),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 13),
          AsyncPanel(
            value: ref.watch(queryProvider(key)),
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) => Column(
              children: [
                for (final item in rows(data))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: colors(context).surfaceContainerHighest,
                      child: Icon(
                        item['created_at'] == null
                            ? Icons.lock_outline
                            : Icons.emoji_events_outlined,
                        color: colors(context).primary,
                      ),
                    ),
                    title: Text(item['name'] as String),
                    subtitle: Text('${item['threshold']} verified rescues'),
                    trailing: item['created_at'] == null
                        ? null
                        : const Icon(Icons.check_circle_outline),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
