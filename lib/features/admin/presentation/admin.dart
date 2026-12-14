import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';

const adminSections = {
  'orgs': ('Organization verification', Icons.verified_user_outlined),
  'users': ('User management', Icons.manage_accounts_outlined),
  'reports': ('Safety reports and disputes', Icons.flag_outlined),
  'donations': ('Active donations', Icons.inventory_2_outlined),
  'audit': ('Administrative audit log', Icons.receipt_long_outlined),
};

class AdminPage extends ConsumerWidget {
  const AdminPage({super.key, this.section});
  final String? section;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(meProvider).value?.role != Role.admin) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Administrator access required.')),
      );
    }
    final page = adminSections[section];
    if (page == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin workspace')),
        body: PageList(
          children: [
            const SizedBox(height: 4),
            for (final entry in adminSections.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Surface(
                  onTap: () => context.push('/admin/${entry.key}'),
                  child: Row(
                    children: [
                      Icon(entry.value.$2, color: colors(context).primary),
                      const SizedBox(width: 11),
                      Expanded(child: Text(entry.value.$1)),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: () => context.push('/impact'),
              icon: const Icon(Icons.insights_outlined),
              label: const Text('Platform impact'),
            ),
          ],
        ),
      );
    }
    final key = query('admin_$section');
    Future<bool> mutate(String action, Json data) async {
      try {
        await ref.read(gatewayProvider)!.write(action, data);
        ref.invalidate(queryProvider(key));
        return true;
      } catch (e) {
        if (context.mounted) toast(context, friendly(e));
        return false;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(page.$1)),
      body: PageList(
        children: [
          AsyncPanel(
            value: ref.watch(queryProvider(key)),
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              final items = rows(data);
              if (items.isEmpty) {
                return const Empty(
                  'No records to review',
                  'New records will appear here.',
                );
              }
              return Column(
                children: [
                  for (final row in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: section == 'donations'
                          ? DonationTile(Donation(row))
                          : Surface(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    (row['name'] ??
                                            row['reason'] ??
                                            row['action'] ??
                                            'Account')
                                        .toString(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(
                                    (row['status'] ??
                                            row['role'] ??
                                            row['created_at'] ??
                                            '')
                                        .toString(),
                                  ),
                                  if (row['note']?.toString().isNotEmpty ==
                                      true)
                                    Text(row['note'].toString()),
                                  if (section == 'orgs') ...[
                                    OutlinedButton(
                                      onPressed: () => showDialog<void>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text(
                                            'Verification document',
                                          ),
                                          content: SizedBox(
                                            width: 340,
                                            height: 240,
                                            child: FoodImage(
                                              row['document'] as String?,
                                              bucket: 'verification-docs',
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      ),
                                      child: const Text('Review document'),
                                    ),
                                    if (row['status'] == 'pending')
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          for (final decision in [
                                            'approve',
                                            'reject',
                                          ])
                                            TextButton(
                                              onPressed: () async {
                                                final note = await ask(
                                                  context,
                                                  '${decision == 'approve' ? 'Approve' : 'Reject'} this organization',
                                                  'Review note',
                                                  minimum: 3,
                                                );
                                                if (note != null &&
                                                    context.mounted) {
                                                  await mutate('admin_review', {
                                                    'id': row['id'],
                                                    'decision': decision,
                                                    'note': note,
                                                  });
                                                }
                                              },
                                              child: Text(
                                                decision == 'approve'
                                                    ? 'Approve'
                                                    : 'Reject',
                                              ),
                                            ),
                                        ],
                                      ),
                                  ],
                                  if (section == 'users' &&
                                      row['role'] != 'admin')
                                    TextButton(
                                      onPressed: () async {
                                        final suspend =
                                            row['suspended'] != true;
                                        if (await confirm(
                                              context,
                                              suspend
                                                  ? 'Suspend this account?'
                                                  : 'Reinstate this account?',
                                              suspend
                                                  ? 'The account will lose access to FoodBridge workflows.'
                                                  : 'The account will regain access to FoodBridge workflows.',
                                            ) &&
                                            context.mounted) {
                                          await mutate('admin_suspend', {
                                            'id': row['id'],
                                            'suspended': suspend,
                                          });
                                        }
                                      },
                                      child: Text(
                                        row['suspended'] == true
                                            ? 'Reinstate account'
                                            : 'Suspend account',
                                      ),
                                    ),
                                  if (section == 'reports' &&
                                      row['status'] == 'open')
                                    TextButton(
                                      onPressed: () async {
                                        final note = await ask(
                                          context,
                                          'Resolve report',
                                          'Resolution',
                                          minimum: 5,
                                          maximum: 1000,
                                        );
                                        if (note != null && context.mounted) {
                                          await mutate('admin_report', {
                                            'id': row['id'],
                                            'note': note,
                                          });
                                        }
                                      },
                                      child: const Text('Resolve report'),
                                    ),
                                  if (row['resolution'] != null)
                                    Text(row['resolution'].toString()),
                                ],
                              ),
                            ),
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
