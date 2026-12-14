import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';

class Shell extends ConsumerWidget {
  const Shell({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(meProvider).value;
    if (p?.role == null) return child;
    final role = p!.role!;
    final path = GoRouterState.of(context).uri.path;
    final second = role == Role.donor
        ? '/mine'
        : role == Role.admin
        ? '/admin'
        : '/explore';
    final third = role == Role.donor
        ? '/create'
        : role == Role.admin
        ? '/impact'
        : '/mine';
    final items = [
      (
        '/',
        Icons.home_outlined,
        Icons.home_rounded,
        tr(context, 'Home', 'होम', 'হোম'),
      ),
      (
        second,
        role == Role.donor
            ? Icons.inventory_2_outlined
            : Icons.explore_outlined,
        role == Role.donor ? Icons.inventory_2 : Icons.explore,
        role == Role.donor
            ? tr(context, 'Donations', 'दान', 'দান')
            : role == Role.admin
            ? 'Admin'
            : tr(context, 'Explore', 'खोजें', 'খুঁজুন'),
      ),
      (
        third,
        role == Role.donor ? Icons.add_rounded : Icons.local_shipping_outlined,
        role == Role.donor ? Icons.add_rounded : Icons.local_shipping,
        switch (role) {
          Role.donor => tr(context, 'Create', 'बनाएँ', 'তৈরি'),
          Role.ngo => tr(context, 'Requests', 'अनुरोध', 'অনুরোধ'),
          Role.volunteer => tr(context, 'Deliveries', 'डिलीवरी', 'ডেলিভারি'),
          Role.admin => 'Impact',
        },
      ),
      (
        '/chat',
        Icons.chat_bubble_outline,
        Icons.chat_bubble,
        tr(context, 'Messages', 'संदेश', 'বার্তা'),
      ),
      (
        '/profile',
        Icons.person_outline,
        Icons.person,
        tr(context, 'Profile', 'प्रोफ़ाइल', 'প্রোফাইল'),
      ),
    ];
    final index = items.indexWhere((e) => e.$1 == path);
    final offline = ref.watch(onlineProvider).value == false;
    final messages = rows(ref.watch(queryProvider(query('chat'))).value);
    final unread = messages.fold<int>(
      0,
      (total, m) => total + ((m['unread'] as num?)?.toInt() ?? 0),
    );
    return Scaffold(
      body: Column(
        children: [
          if (offline)
            SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                color: colors(context).errorContainer,
                padding: const EdgeInsets.all(6),
                child: const Text(
                  'Offline · some actions need a connection',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors(context).outlineVariant),
          ),
        ),
        child: NavigationBar(
          height: 65,
          selectedIndex: index < 0 ? 0 : index,
          backgroundColor: colors(context).surfaceContainer,
          indicatorColor: colors(context).primary.withValues(alpha: .15),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) {
            if (role == Role.donor && i == 2) {
              context.push('/create');
              return;
            }
            context.go(items[i].$1);
          },
          destinations: [
            for (var i = 0; i < items.length; i++)
              NavigationDestination(
                icon: i == 2 && role == Role.donor
                    ? Container(
                        width: 37,
                        height: 30,
                        decoration: BoxDecoration(
                          color: colors(context).primary,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          items[i].$2,
                          color: colors(context).onPrimary,
                        ),
                      )
                    : i == 3 && unread > 0
                    ? Badge(label: Text('$unread'), child: Icon(items[i].$2))
                    : Icon(items[i].$2),
                selectedIcon: Icon(items[i].$3),
                label: items[i].$4,
              ),
          ],
        ),
      ),
    );
  }
}

class Dashboard extends ConsumerWidget {
  const Dashboard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(meProvider).value;
    if (member == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final role = member.role;
    if (role == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final demo = ref.watch(modeProvider);
    final mineKey = query(
      role == Role.donor || role == Role.admin ? 'mine' : 'discover',
      role == Role.ngo ? {'sort': 'urgency'} : const {},
    );
    final mine = ref.watch(queryProvider(mineKey));
    final impactQuery = ref.watch(queryProvider(query('impact')));
    final impact = impactQuery.value;
    final roleName = switch (role) {
      Role.donor => 'Donor',
      Role.ngo => 'Food partner',
      Role.volunteer => 'Volunteer',
      Role.admin => 'Administrator',
    };
    final notificationData = rows(
      ref.watch(queryProvider(query('notifications'))).value,
    );
    final notifications = notificationData
        .where((n) => n['read_at'] == null)
        .length;
    final partners = role == Role.donor
        ? ref.watch(queryProvider(query('partners')))
        : null;
    final top = role == Role.donor
        ? '/mine'
        : role == Role.admin
        ? '/admin'
        : '/explore';
    final firstName = member.name.trim().split(RegExp(r'\s+')).first;
    final greeting = tr(context, 'Hello', 'नमस्ते', 'নমস্কার');
    final action = switch (role) {
      Role.donor => ('New donation', Icons.add, '/create'),
      Role.ngo => (
        'Recommended food',
        Icons.explore_outlined,
        '/explore?match=1',
      ),
      Role.volunteer => (
        'Find a pickup',
        Icons.local_shipping_outlined,
        '/explore',
      ),
      Role.admin => ('Admin workspace', Icons.shield_outlined, '/admin'),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Brand(),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: notifications > 0,
              label: Text('$notifications'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 14, left: 3),
            child: ActionChip(
              tooltip: 'Open your profile',
              onPressed: () => context.go('/profile'),
              label: Text(
                member.name.characters.take(1).join().toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              shape: const CircleBorder(),
              padding: const EdgeInsets.all(5),
              backgroundColor: colors(context).surfaceContainerHighest,
              side: BorderSide.none,
            ),
          ),
        ],
      ),
      body: PageList(
        padding: const EdgeInsets.fromLTRB(19, 8, 19, 24),
        refresh: () async {
          await Future.wait([
            ref.refresh(queryProvider(mineKey).future),
            ref.refresh(queryProvider(query('impact')).future),
            if (role == Role.donor)
              ref.refresh(queryProvider(query('partners')).future),
          ]);
        },
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(roleName, style: _eyebrow(colors(context).primary)),
                    if (member.area.trim().isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 15,
                            color: colors(context).onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              member.area,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (demo)
                TextButton(
                  onPressed: () => context.go('/demo'),
                  child: const Tag('DEMO MODE', warm: true),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            firstName.isEmpty ? '$greeting.' : '$greeting, $firstName.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 16),
          _RoleHero(
            role: role,
            label: action.$1,
            icon: action.$2,
            onPressed: () => role == Role.donor
                ? context.push(action.$3)
                : context.go(action.$3),
          ),
          const SizedBox(height: 14),
          if (role != Role.admin)
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => context.go('$top?search=1'),
                borderRadius: BorderRadius.circular(15),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  child: Text(
                    role == Role.donor
                        ? 'Search your donations'
                        : 'Search food or neighborhoods',
                    style: TextStyle(color: colors(context).onSurfaceVariant),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 9,
            runSpacing: 6,
            children: [
              if (role == Role.volunteer)
                OutlinedButton.icon(
                  onPressed: () => context.go('/mine'),
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: const Text('My deliveries'),
                ),
              OutlinedButton.icon(
                onPressed: () => context.push('/history'),
                icon: const Icon(Icons.history, size: 18),
                label: const Text('History'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SectionTitle(
            switch (role) {
              Role.donor => 'Active donations',
              Role.ngo => 'Available food',
              Role.volunteer => 'Pickup opportunities',
              Role.admin => 'Platform activity',
            },
            action: 'View all',
            onTap: () => context.go(top),
          ),
          const SizedBox(height: 6),
          AsyncPanel(
            value: mine,
            onRetry: () => ref.invalidate(queryProvider(mineKey)),
            builder: (data) {
              final active = rows(data)
                  .map(Donation.new)
                  .where((d) => !d.stage.terminal)
                  .take(2)
                  .toList();
              return active.isEmpty
                  ? Empty(
                      role == Role.admin
                          ? 'Open the admin workspace'
                          : 'Nothing active yet',
                      role == Role.donor
                          ? 'New donations will appear here.'
                          : 'Check back for nearby activity.',
                      icon: Icons.inventory_2_outlined,
                    )
                  : Column(
                      children: active
                          .map(
                            (d) => DonationTile(
                              d,
                              discover:
                                  role != Role.donor && role != Role.admin,
                            ),
                          )
                          .toList(),
                    );
            },
          ),
          const SizedBox(height: 18),
          SectionTitle(
            'Community impact',
            action: 'View impact',
            onTap: () => context.push('/impact'),
          ),
          const SizedBox(height: 6),
          _ImpactStrip(impact: impact),
          const SizedBox(height: 16),
          if (role == Role.donor) ...[
            SectionTitle(
              'Verified food partners',
              action: 'See all',
              onTap: () => context.push('/partners'),
            ),
            AsyncPanel(
              value: partners!,
              onRetry: () => ref.invalidate(queryProvider(query('partners'))),
              builder: (data) {
                final list = rows(data);
                return list.isEmpty
                    ? const Empty(
                        'No verified partners yet',
                        'Verified receivers will appear here.',
                      )
                    : Column(
                        children: [
                          for (final p in list.take(2))
                            ListTile(
                              onTap: () => context.push('/partners'),
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: colors(context)
                                    .surfaceContainerHighest,
                                child: Icon(
                                  Icons.apartment,
                                  color: colors(context).primary,
                                ),
                              ),
                              title: Text(p['name'] as String),
                              subtitle: Text(p['area'] as String),
                              trailing: const Icon(Icons.verified_outlined),
                            ),
                        ],
                      );
              },
            ),
            const SizedBox(height: 12),
          ],
          Surface(
            onTap: () => context.push('/achievements'),
            child: const Row(
              children: [
                Icon(Icons.emoji_events_outlined),
                SizedBox(width: 12),
                Expanded(child: Text('Contribution milestones')),
                Icon(Icons.arrow_forward),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _eyebrow(Color color) => TextStyle(
  fontWeight: FontWeight.w800,
  fontSize: 11,
  letterSpacing: 1.1,
  color: color,
);

class _RoleHero extends StatelessWidget {
  const _RoleHero({
    required this.role,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final Role role;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (section, title, body, path) = switch (role) {
      Role.donor => (
        'FOOD TO SHARE',
        'Good food belongs on a plate.',
        tr(
          context,
          'Post surplus food so a nearby partner can collect it.',
          'बचा हुआ खाना पोस्ट करें ताकि पास की संस्था उसे ले जा सके।',
          'উদ্বৃত্ত খাবার পোস্ট করুন, যাতে কাছের কোনো সংস্থা তা সংগ্রহ করতে পারে।',
        ),
        'assets/images/harvest.webp',
      ),
      Role.ngo => (
        'FOR FOOD PARTNERS',
        'Find a donation for your next meal.',
        'Find available food for the people you serve.',
        'assets/images/biryani.webp',
      ),
      Role.volunteer => (
        'FOR VOLUNTEERS',
        'Help good food get there.',
        'Choose a pickup nearby and deliver it to a local partner.',
        'assets/images/community.webp',
      ),
      Role.admin => (
        'PLATFORM OPERATIONS',
        'Keep local food rescues running.',
        'Review platform activity and verify food partners.',
        'assets/images/community.webp',
      ),
    };
    final scheme = colors(context);
    const paper = Color(0xFFFFF6FF);
    const citrus = Color(0xFFFFE38C);
    final (base, accent) = switch (role) {
      Role.donor => (const Color(0xFF382046), const Color(0xFF603675)),
      Role.ngo => (const Color(0xFF33214B), const Color(0xFF51437D)),
      Role.volunteer => (const Color(0xFF41213E), const Color(0xFF663852)),
      Role.admin => (const Color(0xFF2C213C), const Color(0xFF4C3863)),
    };
    final featured = role == Role.donor || role == Role.ngo;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(20, 19, 20, 21),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(section, style: _eyebrow(citrus)),
          const SizedBox(height: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: paper,
              fontSize: featured ? 31 : null,
              height: featured ? 1.10 : 1.04,
              fontWeight: FontWeight.w800,
              letterSpacing: -.8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: const Color(0xFFEDE0F5),
              fontSize: featured ? 16 : null,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 17),
            label: Text(label),
            style: FilledButton.styleFrom(
              backgroundColor: citrus,
              foregroundColor: const Color(0xFF392900),
            ),
          ),
        ],
      ),
    );
    Widget photo() => Image.asset(
      path,
      fit: BoxFit.cover,
      alignment: Alignment.centerRight,
      excludeFromSemantics: true,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(22),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: featured
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      accent,
                      base,
                      role == Role.donor
                          ? const Color(0xFF2A1538)
                          : const Color(0xFF241732),
                    ],
                    stops: const [0, .43, 1],
                  )
                : LinearGradient(
                    colors: [base, accent],
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                  ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 490) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 6, child: content),
                      Expanded(flex: 4, child: photo()),
                    ],
                  ),
                );
              }
              if (featured) {
                final imageHeight = (constraints.maxWidth * .44)
                    .clamp(132.0, 170.0)
                    .toDouble();
                return Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: imageHeight,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0, .52, 1],
                        ).createShader(bounds),
                        child: photo(),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: imageHeight - 35),
                        content,
                      ],
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 90,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        photo(),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                base.withValues(alpha: .65),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  content,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ImpactStrip extends StatelessWidget {
  const _ImpactStrip({required this.impact});

  final Map<String, dynamic>? impact;

  @override
  Widget build(BuildContext context) {
    final scheme = colors(context);
    String amount(String key, [String suffix = '']) {
      final value = impact?[key];
      return value is num ? '${numLabel(value)}$suffix' : '—';
    }

    final light = Theme.of(context).brightness == Brightness.light;
    final entries = [
      (
        Icons.restaurant_menu_outlined,
        amount('servings'),
        'Estimated servings',
        light ? const Color(0xFF85451C) : const Color(0xFFF5B384),
      ),
      (Icons.spa_outlined, amount('kg', ' kg'), 'Food rescued', scheme.primary),
      (
        Icons.handshake_outlined,
        amount('completed'),
        'Completed rescues',
        light ? const Color(0xFF325B6D) : const Color(0xFF9CCADA),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth < 315 ||
            MediaQuery.textScalerOf(context).scale(12) > 16;
        return Surface(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
          child: stack
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0) const Divider(),
                      _metric(context, entries[i]),
                    ],
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < entries.length; i++)
                      Expanded(
                        child: Container(
                          padding: EdgeInsets.only(
                            left: i == 0 ? 0 : 10,
                            right: 4,
                          ),
                          decoration: i == 0
                              ? null
                              : BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color: scheme.outlineVariant,
                                    ),
                                  ),
                                ),
                          child: _metric(context, entries[i]),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Widget _metric(
    BuildContext context,
    (IconData, String, String, Color) entry,
  ) {
    final (icon, amount, label, color) = entry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(height: 6),
        Text(
          amount,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.55),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: colors(context).onSurfaceVariant),
        ),
      ],
    );
  }
}
