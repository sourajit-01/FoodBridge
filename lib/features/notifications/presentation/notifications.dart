import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';

class NotificationPage extends ConsumerWidget {
  const NotificationPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = query('notifications');
    Future<void> mark([String? id]) async {
      try {
        await ref.read(gatewayProvider)!.write('notification_read', {
          'id': ?id,
        });
      } catch (e) {
        if (context.mounted) toast(context, friendly(e));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () => mark(),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: PageList(
        refresh: () async {
          final _ = await ref.refresh(queryProvider(key).future);
        },
        children: [
          AsyncPanel(
            value: ref.watch(queryProvider(key)),
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              final list = rows(data);
              return list.isEmpty
                  ? const Empty(
                      'You’re all caught up',
                      'Requests, pickup reminders, and delivery updates will appear here.',
                      icon: Icons.notifications_none,
                    )
                  : Column(
                      children: [
                        for (final n in list)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: colors(context)
                                  .surfaceContainerHighest,
                              child: Icon(
                                n['read_at'] == null
                                    ? Icons.notifications_active_outlined
                                    : Icons.notifications_none,
                              ),
                            ),
                            title: Text(n['title'] as String),
                            subtitle: Text(n['body'] as String),
                            trailing: n['read_at'] == null
                                ? const Badge()
                                : null,
                            onTap: () async {
                              if (n['read_at'] == null) {
                                await mark(n['id'] as String);
                              }
                              if (context.mounted && n['donation_id'] != null) {
                                context.push('/donation/${n['donation_id']}');
                              }
                            },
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
