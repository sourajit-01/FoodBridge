import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/location.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';
import '../../notifications/data/push.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(meProvider).value;
    final demo = ref.watch(modeProvider);
    if (member == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final palette = colors(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Profile', 'प्रोफ़ाइल', 'প্রোফাইল')),
      ),
      body: PageList(
        children: [
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  demo ? 'DEMO PROFILE' : 'YOUR FOODBRIDGE PROFILE',
                  style: text.labelSmall?.copyWith(
                    color: palette.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: palette.primaryContainer,
                      foregroundColor: palette.onPrimaryContainer,
                      child: Text(
                        member.name.characters.take(1).join(),
                        style: text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(member.name, style: text.titleLarge),
                          if (member.area.trim().isNotEmpty)
                            Text(
                              member.area,
                              style: text.bodyMedium?.copyWith(
                                color: palette.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Tag(member.role?.label ?? 'FoodBridge'),
              ],
            ),
          ),
          const _ProfileSectionLabel('Your activity'),
          _ProfileLinks([
            ('Saved donations', Icons.bookmark_border, '/saved'),
            ('Donation history', Icons.history, '/history'),
            ('Impact analytics', Icons.insights_outlined, '/impact'),
            ('Achievements', Icons.emoji_events_outlined, '/achievements'),
          ]),
          const _ProfileSectionLabel('Account & support'),
          _ProfileLinks([
            ('Edit profile', Icons.edit_outlined, '/edit'),
            if (member.role == Role.donor || member.role == Role.ngo)
              (
                'Organization verification',
                Icons.verified_user_outlined,
                '/organization',
              ),
            ('Settings', Icons.settings_outlined, '/settings'),
            ('Sustainability assistant', Icons.spa_outlined, '/sustainability'),
            ('Help and support', Icons.help_outline, '/help'),
            if (demo)
              ('Switch demo role', Icons.switch_account_outlined, '/demo'),
          ]),
        ],
      ),
    );
  }
}

class _ProfileSectionLabel extends StatelessWidget {
  const _ProfileSectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(2, 24, 2, 7),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _ProfileLinks extends StatelessWidget {
  const _ProfileLinks(this.links);

  final List<(String, IconData, String)> links;

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
    child: Column(
      children: [
        for (var index = 0; index < links.length; index++) ...[
          if (index > 0)
            Divider(height: 1, color: colors(context).outlineVariant),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 3),
            leading: Icon(links[index].$2, color: colors(context).primary),
            title: Text(links[index].$1),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => links[index].$3 == '/demo'
                ? context.go(links[index].$3)
                : context.push(links[index].$3),
          ),
        ],
      ],
    ),
  );
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  var accountBusy = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(queryProvider(query('me'))).value;
    final demo = ref.watch(modeProvider);
    final theme = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);
    final firebaseLogin =
        !demo &&
        ref.read(cloudProvider) != null &&
        Supabase
                .instance
                .client
                .auth
                .currentUser
                ?.appMetadata['foodbridge_firebase']
            is String;
    Future<void> logout({bool delete = false}) async {
      if (accountBusy) return;
      final g = ref.read(gatewayProvider);
      final accountId = g?.userId;
      if (g == null || accountId == null) {
        toast(context, 'Sign in again to continue.');
        return;
      }
      final cache = ref.read(cacheProvider);
      setState(() => accountBusy = true);
      try {
        if (!demo) {
          final client = Supabase.instance.client;
          if (delete) {
            await client.functions.invoke('delete-account');
          } else {
            await detachPush(g);
          }
          try {
            await cache.clearPrefix('$accountId:');
          } finally {
            await client.auth.signOut(scope: SignOutScope.local);
          }
        } else {
          ref.read(modeProvider.notifier).leave();
        }
        if (context.mounted) context.go('/welcome');
      } on FunctionException catch (e) {
        if (context.mounted) {
          toast(
            context,
            e.status == 401
                ? 'Sign in again before deleting your account.'
                : 'Account deletion could not be completed. Please try again.',
          );
        }
      } catch (e) {
        if (context.mounted) toast(context, friendly(e));
      } finally {
        if (mounted) setState(() => accountBusy = false);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Settings', 'सेटिंग्स', 'সেটিংস')),
      ),
      body: PageList(
        children: [
          DropdownButtonFormField(
            initialValue: theme,
            decoration: InputDecoration(
              labelText: tr(context, 'Appearance', 'रूप', 'চেহারা'),
            ),
            items: const [
              DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
              DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
              DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
            ],
            onChanged: (mode) {
              if (mode != null) ref.read(themeProvider.notifier).change(mode);
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField(
            initialValue: locale.languageCode,
            decoration: InputDecoration(
              labelText: tr(context, 'Language', 'भाषा', 'ভাষা'),
            ),
            items: const [
              DropdownMenuItem(value: 'en', child: Text('English')),
              DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
              DropdownMenuItem(value: 'bn', child: Text('বাংলা')),
            ],
            onChanged: (code) {
              if (code != null) ref.read(localeProvider.notifier).change(code);
            },
          ),
          const SizedBox(height: 13),
          if (me != null)
            SwitchListTile(
              value: me['push_enabled'] != false,
              contentPadding: EdgeInsets.zero,
              title: const Text('Push notification preference'),
              subtitle: const Text(
                'In-app updates stay available in Notifications.',
              ),
              onChanged: (on) async {
                try {
                  await ref.read(gatewayProvider)!.write('preferences', {
                    'push_enabled': on,
                  });
                } catch (e) {
                  if (context.mounted) toast(context, friendly(e));
                }
              },
            ),
          if (!demo)
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final ok = await enablePush(ref.read(gatewayProvider)!);
                  if (context.mounted) {
                    toast(
                      context,
                      ok
                          ? 'Push notifications enabled.'
                          : 'Push is unavailable or permission is disabled.',
                    );
                  }
                } catch (e) {
                  if (context.mounted) toast(context, friendly(e));
                }
              },
              icon: const Icon(Icons.notifications_outlined),
              label: const Text('Allow device notifications'),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            onTap: () => context.push('/help/privacy'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of use'),
            onTap: () => context.push('/help/terms'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: accountBusy ? null : () => logout(),
            child: Text(demo ? 'Exit demo' : 'Sign out'),
          ),
          if (!demo)
            TextButton(
              onPressed: accountBusy
                  ? null
                  : () async {
                      if (await confirm(
                            context,
                            'Delete your account?',
                            firebaseLogin
                                ? 'Your FoodBridge profile and private media will be deleted. Your separate Firebase sign-in stays active until removed by the project administrator.'
                                : 'Your sign-in, profile, and private media will be deleted. Donation and audit records may be retained with identifying fields removed.',
                          ) &&
                          context.mounted) {
                        await logout(delete: true);
                      }
                    },
              child: const Text('Delete account'),
            ),
        ],
      ),
    );
  }
}

class OrganizationPage extends ConsumerStatefulWidget {
  const OrganizationPage({super.key});
  @override
  ConsumerState<OrganizationPage> createState() => _OrganizationPageState();
}

class _OrganizationPageState extends ConsumerState<OrganizationPage> {
  final form = GlobalKey<FormState>();
  final fields = {
    for (final s in ['name', 'area', 'address', 'capacity', 'demand'])
      s: TextEditingController(),
  };
  String? image, category;
  bool busy = false, vegetarian = false;
  double? lat, lng;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> photo() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 87,
    );
    if (x == null || !mounted) return;
    setState(() => busy = true);
    try {
      final result = await ref
          .read(gatewayProvider)!
          .upload(
            'verification-docs',
            await x.readAsBytes(),
            x.name.split('.').last.toLowerCase(),
          );
      if (mounted) setState(() => image = result);
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    if (image == null) {
      toast(context, 'Upload a verification document first.');
      return;
    }
    setState(() => busy = true);
    try {
      await ref.read(gatewayProvider)!.write('organization', {
        for (final key in ['name', 'area', 'address'])
          key: fields[key]!.text.trim(),
        'capacity': num.tryParse(fields['capacity']!.text) ?? 0,
        'demand': num.tryParse(fields['demand']!.text) ?? 0,
        'lat': lat,
        'lng': lng,
        'document': image,
        'category': category,
        'vegetarian_only': vegetarian,
      });
      if (mounted) toast(context, 'Organization submitted for review.');
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = query('me');
    final member = ref.watch(queryProvider(key));
    final ngo = ref.watch(meProvider).value?.role == Role.ngo;
    return Scaffold(
      appBar: AppBar(title: const Text('Organization verification')),
      body: PageList(
        children: [
          AsyncPanel(
            value: member,
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              final organization = (data['organization'] as Map?) ?? {};
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (organization.isNotEmpty)
                    Surface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            organization['name'].toString(),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Tag(
                            organization['verified'] == true
                                ? 'Verified'
                                : organization['verification']?.toString() ??
                                      'Awaiting review',
                          ),
                        ],
                      ),
                    ),
                  if (organization['verification'] != 'pending')
                    Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 10),
                          const Text(
                            'An administrator reviews your document before the organization receives a verified profile.',
                          ),
                          const SizedBox(height: 11),
                          for (final (k, label, max) in [
                            ('name', 'Organization name', 100),
                            ('area', 'Neighborhood or city', 100),
                            ('address', 'Organization address', 300),
                            if (ngo) ...[
                              ('capacity', 'Handling capacity (kg)', 10),
                              ('demand', 'Current requested quantity (kg)', 10),
                            ],
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: TextFormField(
                                controller: fields[k],
                                maxLength: max,
                                decoration: InputDecoration(
                                  labelText: label,
                                  counterText: '',
                                ),
                                keyboardType: max == 10
                                    ? const TextInputType.numberWithOptions(
                                        decimal: true,
                                      )
                                    : null,
                                validator: (v) {
                                  final text = v?.trim() ?? '';
                                  if (max == 10) {
                                    final n = num.tryParse(text);
                                    return text.isNotEmpty &&
                                            (n == null || !n.isFinite || n < 0)
                                        ? 'Enter a valid quantity'
                                        : null;
                                  }
                                  return text.length < (k == 'address' ? 3 : 2)
                                      ? 'Enter $label'
                                      : null;
                                },
                              ),
                            ),
                          if (ngo) ...[
                            DropdownButtonFormField(
                              initialValue: category ?? '',
                              decoration: const InputDecoration(
                                labelText: 'Accepted category',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('All categories'),
                                ),
                                for (final c in categories)
                                  DropdownMenuItem(value: c, child: Text(c)),
                              ],
                              onChanged: (v) => setState(() => category = v),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: vegetarian,
                              title: const Text('Vegetarian food only'),
                              onChanged: (v) => setState(() => vegetarian = v),
                            ),
                          ],
                          OutlinedButton.icon(
                            onPressed: busy
                                ? null
                                : () async {
                                    try {
                                      final p = await locate();
                                      if (mounted) {
                                        setState(() {
                                          lat = p.latitude;
                                          lng = p.longitude;
                                        });
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        toast(context, friendly(e));
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.my_location),
                            label: Text(
                              lat == null
                                  ? 'Set GPS location'
                                  : 'GPS location set',
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: busy ? null : photo,
                            icon: const Icon(Icons.upload_file),
                            label: Text(
                              image == null
                                  ? 'Upload document image'
                                  : 'Replace document image',
                            ),
                          ),
                          const SizedBox(height: 9),
                          FilledButton(
                            onPressed: busy ? null : submit,
                            child: const Text('Submit for review'),
                          ),
                        ],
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

class SupportPage extends ConsumerWidget {
  const SupportPage({super.key, this.section});
  final String? section;
  static const articles = {
    'safety': (
      'Food handling guidelines',
      'Record preparation time, actual storage conditions, ingredients, and known allergens. Keep food in suitable packaging, follow the rules for your area, and coordinate pickup within the declared time. Reject food if the handling history is uncertain. FoodBridge does not certify food safety.',
    ),
    'privacy': (
      'Privacy policy',
      'FoodBridge uses account, donation, and delivery information to coordinate rescues. Exact pickup and drop-off information is shared with authorized participants. Volunteers choose when to share live location. Location samples are scheduled for deletion after seven days. Use Settings to delete your account. Signed media links are short-lived.',
    ),
    'terms': (
      'Terms of use',
      'Provide accurate information and follow food handling, donation, and transport rules in your area. Only accept food you can safely handle and distribute. Use handoff codes in person and report concerns to the platform. The organization operating your deployment is responsible for publishing its legally reviewed production terms.',
    ),
  };
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final article = articles[section];
    if (article != null) {
      return Scaffold(
        appBar: AppBar(title: Text(article.$1)),
        body: PageList(
          children: [
            Text(article.$2, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Help and support')),
      body: PageList(
        children: [
          for (final entry in articles.entries)
            ListTile(
              leading: const Icon(Icons.article_outlined),
              title: Text(entry.value.$1),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/help/${entry.key}'),
            ),
          const SectionTitle('Frequently asked questions'),
          const ExpansionTile(
            title: Text('Who can request food?'),
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'A verified food receiver can request an available listing. The donor decides whether to accept.',
                ),
              ),
            ],
          ),
          const ExpansionTile(
            title: Text('Who can see my pickup address?'),
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'The donor can see it. The accepted receiver and assigned volunteer can see it during the active handoff.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final feedback = await ask(
                context,
                'Send feedback',
                'Your feedback',
                minimum: 5,
                maximum: 1000,
              );
              if (feedback == null || !context.mounted) return;
              try {
                await ref.read(gatewayProvider)!.write('feedback', {
                  'body': feedback,
                });
                if (context.mounted) toast(context, 'Feedback submitted.');
              } catch (e) {
                if (context.mounted) toast(context, friendly(e));
              }
            },
            icon: const Icon(Icons.feedback_outlined),
            label: const Text('Send feedback'),
          ),
        ],
      ),
    );
  }
}

class PartnersPage extends ConsumerWidget {
  const PartnersPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = query('partners');
    return Scaffold(
      appBar: AppBar(title: const Text('Verified food partners')),
      body: PageList(
        children: [
          AsyncPanel(
            value: ref.watch(queryProvider(key)),
            onRetry: () => ref.invalidate(queryProvider(key)),
            builder: (data) {
              final partners = rows(data);
              return partners.isEmpty
                  ? const Empty(
                      'No verified food partners',
                      'Partners appear after an administrator reviews their organization.',
                    )
                  : Column(
                      children: [
                        for (final partner in partners)
                          ListTile(
                            leading: const Icon(Icons.apartment_outlined),
                            title: Text(partner['name'] as String),
                            subtitle: Text(partner['area'] as String),
                            trailing: const Icon(Icons.verified_outlined),
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text(partner['name'] as String),
                                content: Text(
                                  'Verified food receiver · ${partner['area']}',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Close'),
                                  ),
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
