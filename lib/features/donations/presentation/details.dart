import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../verification/presentation/handoff.dart';
import '../domain/donation.dart';
import 'flow_ui.dart';

class DonationDetails extends ConsumerStatefulWidget {
  const DonationDetails({super.key, required this.id});
  final String id;
  @override
  ConsumerState<DonationDetails> createState() => _DonationDetailsState();
}

class _DonationDetailsState extends ConsumerState<DonationDetails> {
  bool busy = false;
  bool? queuedBookmark;
  Timer? ticker;
  Query get key => query('detail', {'id': widget.id});
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  Future<Json?> act(String action, [Json body = const {}]) async {
    setState(() => busy = true);
    try {
      final response = await ref.read(gatewayProvider)!.write(action, {
        'id': widget.id,
        ...body,
      });
      if (mounted) {
        ref.invalidate(queryProvider(key));
        unawaited(HapticFeedback.selectionClick());
      }
      return response;
    } catch (e) {
      if (mounted) toast(context, friendly(e));
      return null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(Donation donation, bool current) async {
    final gateway = ref.read(gatewayProvider)!;
    if (!gateway.demo && ref.read(onlineProvider).value == false) {
      try {
        await ref
            .read(savedOutboxProvider)
            .enqueue(gateway.userId!, donation.id, !current);
        if (mounted) {
          setState(() => queuedBookmark = !current);
          toast(context, 'Bookmark will sync when you reconnect.');
        }
      } catch (e) {
        if (mounted) toast(context, friendly(e));
      }
      return;
    }
    await act('save', {'saved': !current});
    if (mounted) setState(() => queuedBookmark = null);
  }

  Future<void> issue(bool pickup) async {
    final result = await act(pickup ? 'issue_pickup' : 'issue_delivery');
    if (mounted && result?['code'] is String) {
      await showCode(context, result!['code'] as String, pickup);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(queryProvider(key));
    final role = ref.watch(meProvider).value?.role;
    return Scaffold(
      appBar: AppBar(title: const Text('Donation details')),
      body: PageList(
        refresh: () async {
          final _ = await ref.refresh(queryProvider(key).future);
        },
        children: [
          AsyncPanel(
            value: state,
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              final d = Donation(data);
              if (!d.isRenderable) {
                return const Empty(
                  'Donation unavailable',
                  'This listing is not available in the current account.',
                );
              }
              final bookmark = queuedBookmark ?? d.saved;
              final history = (data['history'] as List?)?.cast<Json>() ?? [];
              final newestFirst = history.reversed.toList(growable: false);
              final images = (data['images'] as List?)?.cast<String>() ?? [];
              final threads =
                  (data['conversations'] as List?)?.cast<Json>() ?? [];
              final request = (data['request'] as Map?) ?? {};
              final s = d.stage;
              final donor = data['is_donor'] == true,
                  receiver = data['is_receiver'] == true,
                  volunteer = data['is_volunteer'] == true;
              final within = d.deadline.isAfter(DateTime.now());
              final actions = <Widget>[];
              void button(
                String label,
                VoidCallback action, {
                bool secondary = false,
              }) {
                actions.add(
                  secondary
                      ? OutlinedButton(
                          onPressed: busy ? null : action,
                          child: Text(label),
                        )
                      : FilledButton(
                          onPressed: busy ? null : action,
                          child: Text(label),
                        ),
                );
              }

              if (role == Role.ngo && s == Stage.available && within) {
                button('Request donation', () async {
                  final amount = await ask(
                    context,
                    'Request donation',
                    'Quantity in ${d.value('unit')}',
                    numeric: true,
                    maximum: 10,
                  );
                  if (amount == null || !context.mounted) return;
                  final n = num.tryParse(amount);
                  if (n == null || !n.isFinite || n <= 0 || n > d.quantity) {
                    toast(
                      context,
                      'Enter a quantity within the available amount.',
                    );
                    return;
                  }
                  if (await act('request', {'quantity': n}) != null &&
                      context.mounted) {
                    toast(context, 'Request sent to the donor.');
                  }
                });
              }
              if (donor && s == Stage.requested && within) {
                button('Accept request', () => act('accept'));
                button('Decline request', () => act('reject'), secondary: true);
              }
              if (role == Role.volunteer && s == Stage.accepted && within) {
                button('Accept delivery assignment', () => act('assign'));
              }
              if (volunteer && s == Stage.assigned && within) {
                button('Start pickup', () => act('start'));
              }
              if (donor && s == Stage.pickup && within) {
                button('Generate pickup QR', () => issue(true));
              }
              if (volunteer && s == Stage.pickup && within) {
                button(
                  'Verify pickup',
                  () => context.push('/verify/${d.id}/pickup'),
                );
              }
              if (volunteer && s == Stage.picked) {
                button('Start delivery', () => act('transit'));
              }
              if (receiver && s == Stage.transit) {
                button('Show delivery QR and code', () => issue(false));
              }
              if (volunteer && s == Stage.transit) {
                button(
                  'Verify delivery',
                  () => context.push('/verify/${d.id}/delivery'),
                );
              }
              if (receiver && s == Stage.delivered) {
                button('Confirm delivery', () async {
                  if (await act('complete') != null && context.mounted) {
                    toast(
                      context,
                      'Delivery confirmed. This rescue now counts toward impact.',
                    );
                  }
                });
              }
              if (donor && s.index >= 1 && s.index <= 5) {
                button('Cancel donation', () async {
                  if (await confirm(
                        context,
                        'Cancel this donation?',
                        'The listing will close and participants will receive an update.',
                      ) &&
                      context.mounted) {
                    await act('cancel');
                  }
                }, secondary: true);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RescueFlowHeader(
                    eyebrow: 'DONATION  /  ${s.label.toUpperCase()}',
                    title: d.title,
                    subtitle: '${d.donor} · ${d.area}',
                    icon: Icons.volunteer_activism_outlined,
                  ),
                  const SizedBox(height: 14),
                  if (images.isNotEmpty)
                    SizedBox(
                      height: 205,
                      child: PageView(
                        children: [
                          for (final image in images)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(22),
                              child: FoodImage(image),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      Tag(d.vegetarian ? 'Vegetarian' : 'Non-vegetarian'),
                      if (d.verified)
                        const Tag(
                          'Verified donor',
                          icon: Icons.verified_outlined,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${numLabel(d.quantity)} ${d.value('unit')} · ${d.category}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(d.value('description')),
                        const SizedBox(height: 9),
                        Tag(
                          'Pickup by ${shortDate(context, d.deadline)}',
                          icon: Icons.schedule,
                          warm: true,
                        ),
                        if (within && !s.terminal)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(remaining(d.deadline)),
                          ),
                        if (request.isNotEmpty) ...[
                          const Divider(),
                          Text(
                            'Request · ${request['quantity']} ${d.value('unit')} from ${request['organization'] ?? 'food receiver'}',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (actions.isNotEmpty) ...[
                    const SectionTitle('Next step'),
                    const SizedBox(height: 8),
                    ...actions.map(
                      (action) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: action,
                      ),
                    ),
                  ],
                  if ((donor || receiver || volunteer) &&
                      s.index >= Stage.accepted.index &&
                      !s.terminal) ...[
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/tracking/${d.id}'),
                      icon: const Icon(Icons.route_outlined),
                      label: const Text('Delivery tracking'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const SectionTitle('Food handling and pickup'),
                  const SizedBox(height: 7),
                  Surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (d.value('prepared').isNotEmpty)
                          Text(
                            'Prepared · ${shortDate(context, DateTime.parse(d.value('prepared')))}',
                          ),
                        if (d.value('ready').isNotEmpty)
                          Text(
                            'Available from · ${shortDate(context, DateTime.parse(d.value('ready')))}',
                          ),
                        for (final (field, label) in [
                          ('storage', 'Storage'),
                          ('packaging', 'Packaging'),
                          ('ingredients', 'Ingredients'),
                          ('allergens', 'Allergens'),
                          ('handling', 'Handling'),
                          ('address', 'Pickup address'),
                          ('contact', 'Contact'),
                          ('instructions', 'Pickup instructions'),
                        ])
                          if (d.value(field).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: field == 'allergens'
                                  ? RescueFlowNote(
                                      icon: Icons.info_outline,
                                      text: 'Allergens · ${d.value(field)}',
                                    )
                                  : Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: '$label  ',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          TextSpan(text: d.value(field)),
                                        ],
                                      ),
                                    ),
                            ),
                      ],
                    ),
                  ),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const SectionTitle('Donation timeline'),
                    const SizedBox(height: 8),
                    Surface(
                      child: Column(
                        children: [
                          for (var i = 0; i < newestFirst.length; i++)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor: i == 0
                                    ? colors(context).primaryContainer
                                    : colors(context).surfaceContainerHighest,
                                child: Icon(
                                  i == 0 ? Icons.flag_outlined : Icons.check,
                                  size: 16,
                                  color: i == 0
                                      ? colors(context).onPrimaryContainer
                                      : colors(context).onSurfaceVariant,
                                ),
                              ),
                              title: Text(
                                Stage.values
                                    .byName(newestFirst[i]['stage'] as String)
                                    .label,
                                style: TextStyle(
                                  fontWeight: i == 0
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                shortDate(
                                  context,
                                  DateTime.parse(
                                    newestFirst[i]['created_at'] as String,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  for (final thread in threads)
                    OutlinedButton.icon(
                      onPressed: () => context.push(
                        '/chat/${Uri.encodeComponent(thread['id'] as String)}',
                        extra: thread['name'],
                      ),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: Text('Message ${thread['name']}'),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: busy ? null : () => save(d, bookmark),
                        icon: Icon(
                          bookmark ? Icons.bookmark : Icons.bookmark_border,
                        ),
                        label: Text(bookmark ? 'Saved' : 'Save'),
                      ),
                      if (Config.publicLinks.isNotEmpty &&
                          !ref.read(modeProvider))
                        TextButton.icon(
                          onPressed: () {
                            final link =
                                '${Config.publicLinks.replaceFirst(RegExp(r'/+$'), '')}/donation/${d.id}';
                            SharePlus.instance.share(
                              ShareParams(
                                text: '${d.title} · $link',
                                sharePositionOrigin: const Rect.fromLTWH(
                                  0,
                                  0,
                                  1,
                                  1,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.share_outlined),
                          label: const Text('Share'),
                        ),
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final reason = await ask(
                                  context,
                                  'Report a food safety concern',
                                  'Describe the concern',
                                  minimum: 5,
                                  maximum: 1000,
                                );
                                if (!context.mounted || reason == null) return;
                                if (await act('report', {'reason': reason}) !=
                                        null &&
                                    context.mounted) {
                                  toast(context, 'Report sent for review.');
                                }
                              },
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('Report'),
                      ),
                    ],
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
