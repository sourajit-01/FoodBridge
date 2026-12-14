import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';

class ChatList extends ConsumerWidget {
  const ChatList({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = query('chat');
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: PageList(
        children: [
          AsyncPanel(
            value: ref.watch(queryProvider(key)),
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              final messages = rows(data);
              if (messages.isEmpty) {
                return const Empty(
                  'No conversations yet',
                  'Conversations open when a request is accepted or a volunteer joins.',
                  icon: Icons.chat_bubble_outline,
                );
              }
              return Column(
                children: [
                  for (final m in messages)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: colors(context)
                            .surfaceContainerHighest,
                        child: const Icon(Icons.forum_outlined),
                      ),
                      title: Text(m['name']?.toString() ?? 'Participant'),
                      subtitle: Text(m['title']?.toString() ?? ''),
                      trailing: m['unread'] is num && (m['unread'] as num) > 0
                          ? Badge(label: Text('${m['unread']}'))
                          : const Icon(Icons.chevron_right),
                      onTap: () => context.push(
                        '/chat/${Uri.encodeComponent(m['id'] as String)}',
                        extra: m['name'],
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

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key, required this.id, this.title});
  final String id;
  final String? title;
  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final text = TextEditingController();
  final older = <Json>[];
  int offset = 0;
  bool busy = false, loading = false, more = true;
  String? pendingId, attachment;
  DateTime? typing, lastRead;
  Query get key => query('messages', {'id': widget.id});
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> loadOlder() async {
    setState(() => loading = true);
    try {
      final result = rows(
        await ref.read(gatewayProvider)!.read('messages', {
          'id': widget.id,
          'offset': offset + 50,
        }),
      );
      if (mounted) {
        setState(() {
          older.addAll(result);
          offset += 50;
          more = result.length == 50;
        });
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> quiet(String verb) async {
    try {
      await ref.read(gatewayProvider)!.write(verb, {'id': widget.id});
    } catch (_) {}
  }

  void signal(String input) {
    final now = DateTime.now();
    if (input.trim().isNotEmpty &&
        (typing == null ||
            now.difference(typing!) > const Duration(seconds: 4))) {
      typing = now;
      unawaited(quiet('typing'));
    }
  }

  Future<void> attach() async {
    final chosen = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 1440,
    );
    if (chosen == null || !mounted) return;
    setState(() => busy = true);
    try {
      final uploaded = await ref
          .read(gatewayProvider)!
          .upload(
            'chat-media',
            await chosen.readAsBytes(),
            chosen.name.split('.').last.toLowerCase(),
          );
      if (mounted) setState(() => attachment = uploaded);
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final body = text.text.trim();
    if (busy || body.isEmpty && attachment == null) return;
    setState(() => busy = true);
    pendingId ??= const Uuid().v4();
    try {
      await ref.read(gatewayProvider)!.write('message', {
        'id': widget.id,
        'message_id': pendingId,
        'body': body,
        'attachment': attachment,
      });
      if (mounted) {
        text.clear();
        setState(() {
          attachment = null;
          pendingId = null;
        });
        ref.invalidate(queryProvider(key));
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(queryProvider(key));
    ref.listen(queryProvider(key), (_, next) {
      final latest = rows(next.asData?.value)
          .where((m) => m['mine'] != true)
          .lastOrNull;
      final stamp = DateTime.tryParse(latest?['created_at']?.toString() ?? '');
      if (stamp != null && (lastRead == null || stamp.isAfter(lastRead!))) {
        lastRead = stamp;
        unawaited(quiet('read_chat'));
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? 'Conversation'),
        actions: [
          IconButton(
            tooltip: 'Report conversation',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () async {
              final reason = await ask(
                context,
                'Report conversation',
                'Describe the concern',
                minimum: 5,
                maximum: 1000,
              );
              if (reason == null || !mounted) return;
              try {
                await ref.read(gatewayProvider)!.write('report_chat', {
                  'id': widget.id,
                  'reason': reason,
                });
                if (context.mounted) toast(context, 'Report sent for review.');
              } catch (e) {
                if (context.mounted) toast(context, friendly(e));
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageList(
              children: [
                AsyncPanel(
                  value: state,
                  onRetry: () => ref.invalidate(queryProvider(key)),
                  builder: (data) {
                    final recent = rows(data);
                    final unique = {
                      for (final item in [...older, ...recent])
                        item['id']: item,
                    };
                    final list = unique.values.toList()
                      ..sort(
                        (a, b) => a['created_at'].toString().compareTo(
                          b['created_at'].toString(),
                        ),
                      );
                    final peer = (data['peer'] as Map?) ?? {};
                    final read = DateTime.tryParse(
                      peer['last_read']?.toString() ?? '',
                    );
                    if (list.isEmpty) {
                      return const Empty(
                        'Start the conversation',
                        'Share pickup details or ask a question.',
                        icon: Icons.chat_bubble_outline,
                      );
                    }
                    return Column(
                      children: [
                        if (recent.length == 50 && more)
                          TextButton(
                            onPressed: loading ? null : loadOlder,
                            child: Text(
                              loading ? 'Loading…' : 'Load older messages',
                            ),
                          ),
                        for (final m in list)
                          Align(
                            alignment: m['mine'] == true
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 320,
                                ),
                                child: Surface(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (m['attachment'] is String)
                                        SizedBox(
                                          width: 220,
                                          height: 150,
                                          child: FoodImage(
                                            m['attachment'] as String,
                                            bucket: 'chat-media',
                                          ),
                                        ),
                                      if ((m['body'] ?? '')
                                          .toString()
                                          .isNotEmpty)
                                        Text(m['body'].toString()),
                                      const SizedBox(height: 5),
                                      Text(
                                        '${shortDate(context, DateTime.parse(m['created_at'] as String))}${m['mine'] == true && read != null && !read.isBefore(DateTime.parse(m['created_at'] as String)) ? ' · Read' : ''}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (peer['typing'] == true)
                          const Padding(
                            padding: EdgeInsets.only(top: 5),
                            child: Text('Typing…'),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          if (attachment != null) const Text('Image ready to send'),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 5, 9, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: busy ? null : attach,
                    tooltip: 'Attach image',
                    icon: const Icon(Icons.image_outlined),
                  ),
                  Expanded(
                    child: TextField(
                      controller: text,
                      readOnly: busy,
                      maxLength: 2000,
                      onChanged: signal,
                      onSubmitted: (_) => send(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message',
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: busy ? null : send,
                    tooltip: 'Send message',
                    icon: const Icon(Icons.send_outlined),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
