import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/donations/domain/donation.dart';
import '../../features/donations/domain/gateway.dart';
import '../../shared/providers.dart';

String tr(
  BuildContext context,
  String english, [
  String? hindi,
  String? bengali,
]) => switch (Localizations.localeOf(context).languageCode) {
  'hi' => hindi ?? english,
  'bn' => bengali ?? english,
  _ => english,
};
ColorScheme colors(BuildContext c) => Theme.of(c).colorScheme;
String numLabel(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);
String shortDate(BuildContext c, DateTime d) =>
    '${MaterialLocalizations.of(c).formatShortDate(d.toLocal())} · ${MaterialLocalizations.of(c).formatTimeOfDay(TimeOfDay.fromDateTime(d.toLocal()))}';
String remaining(DateTime d) {
  final left = d.difference(DateTime.now());
  if (left.isNegative) return 'Window ended';
  if (left.inMinutes < 1) return '<1 min left';
  if (left.inHours < 1) return '${left.inMinutes} min left';
  return '${left.inHours}h ${left.inMinutes.remainder(60)}m left';
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

String friendly(Object error) => error is RuleViolation
    ? error.message
    : 'Something went wrong. Please try again.';

class Brand extends StatelessWidget {
  const Brand({
    super.key,
    this.size = 40,
    this.wordmark = true,
    this.onDark = false,
  });
  final double size;
  final bool wordmark, onDark;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(size * .25),
        child: Image.asset(
          'assets/branding/foodbridge.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          excludeFromSemantics: wordmark,
          semanticLabel: 'FoodBridge',
        ),
      ),
      if (wordmark) ...[
        const SizedBox(width: 9),
        Text(
          'FoodBridge',
          style: TextStyle(
            fontSize: 20,
            fontFamily: 'Manrope',
            fontWeight: FontWeight.w800,
            letterSpacing: -.8,
            color: onDark ? Colors.white : colors(context).onSurface,
          ),
        ),
      ],
    ],
  );
}

class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: colors(context).surfaceContainer,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(19),
      side: BorderSide(
        color: colors(context).outlineVariant.withValues(alpha: .72),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.warm = false});
  final String text;
  final IconData? icon;
  final bool warm;
  @override
  Widget build(BuildContext context) {
    final scheme = colors(context);
    final dark = scheme.brightness == Brightness.dark;
    final fg = warm
        ? (dark ? const Color(0xffffce84) : const Color(0xff784601))
        : scheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(100),
        color: warm
            ? (dark ? const Color(0xff4d3719) : const Color(0xffffedd0))
            : scheme.surfaceContainerHighest,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.label, {super.key, this.action, this.onTap});
  final String label;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.titleLarge),
      ),
      if (action != null) TextButton(onPressed: onTap, child: Text(action!)),
    ],
  );
}

class PageList extends StatelessWidget {
  const PageList({
    super.key,
    required this.children,
    this.refresh,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 30),
  });
  final List<Widget> children;
  final Future<void> Function()? refresh;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: children,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: refresh == null
            ? list
            : RefreshIndicator(onRefresh: refresh!, child: list),
      ),
    );
  }
}

class Empty extends StatelessWidget {
  const Empty(
    this.title,
    this.body, {
    super.key,
    this.icon = Icons.inventory_2_outlined,
    this.action,
    this.onTap,
  });
  final String title, body;
  final IconData icon;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Surface(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Column(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: colors(context).surfaceContainerHighest,
            child: Icon(icon, color: colors(context).primary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 5),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors(context).onSurfaceVariant),
          ),
          if (action != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onTap, child: Text(action!)),
          ],
        ],
      ),
    ),
  );
}

class AsyncPanel extends StatelessWidget {
  const AsyncPanel({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
  });
  final AsyncValue<Json> value;
  final VoidCallback onRetry;
  final Widget Function(Json) builder;
  @override
  Widget build(BuildContext context) => value.when(
    skipLoadingOnReload: true,
    data: builder,
    error: (e, _) => Empty(
      'Couldn’t load this page',
      friendly(e),
      icon: Icons.cloud_off_outlined,
      action: 'Try again',
      onTap: onRetry,
    ),
    loading: () => Column(
      children: List.generate(3, (i) {
        final block = Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            height: 60,
            decoration: BoxDecoration(
              color: colors(context).outlineVariant,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        );
        return MediaQuery.disableAnimationsOf(context)
            ? block
            : block
                  .animate(onPlay: (c) => c.repeat(reverse: true))
                  .fade(begin: .35, end: 1, duration: 650.ms);
      }),
    ),
  );
}

final signedImage = FutureProvider.autoDispose
    .family<String, ({String bucket, String path})>((ref, key) async {
      final g = ref.watch(gatewayProvider);
      if (g == null) return '';
      return g.imageUrl(key.bucket, key.path);
    });

class FoodImage extends ConsumerWidget {
  const FoodImage(
    this.path, {
    super.key,
    this.bucket = 'donation-media',
    this.fit = BoxFit.cover,
  });
  final String? path;
  final String bucket;
  final BoxFit fit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fallback = ColoredBox(
      color: colors(context).surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.restaurant_outlined, color: colors(context).primary),
      ),
    );
    final src = path;
    if (src == null || src.isEmpty) return fallback;
    if (src.startsWith('asset:')) {
      return Image.asset(
        'assets/images/${src.substring(6)}.webp',
        fit: fit,
        excludeFromSemantics: true,
      );
    }
    if (src.startsWith('data:image/')) {
      try {
        return Image.memory(
          base64Decode(src.split(',').last),
          fit: fit,
          excludeFromSemantics: true,
        );
      } catch (_) {
        return fallback;
      }
    }
    final url = ref
        .watch(signedImage((bucket: bucket, path: src)))
        .asData
        ?.value;
    return url == null
        ? fallback
        : Image.network(
            url,
            fit: fit,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => fallback,
          );
  }
}

class DonationTile extends StatelessWidget {
  const DonationTile(this.donation, {super.key, this.discover = false});
  final Donation donation;
  final bool discover;
  @override
  Widget build(BuildContext context) {
    final d = donation;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Surface(
        padding: const EdgeInsets.all(10),
        onTap: () => context.push('/donation/${d.id}'),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 76, height: 76, child: FoodImage(d.image)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.title,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    discover
                        ? d.donor
                        : '${numLabel(d.quantity)} ${d.value('unit')} · ${d.category}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors(context).onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      Tag(
                        discover
                            ? '${numLabel(d.quantity)} ${d.value('unit')}'
                            : d.stage.label,
                        icon: discover ? Icons.restaurant_outlined : null,
                        warm: d.stage == Stage.requested,
                      ),
                      if (discover && d.verified)
                        const Tag(
                          'Verified donor',
                          icon: Icons.verified_outlined,
                        ),
                      if (discover && d.distance != null)
                        Tag('${numLabel(d.distance!)} km'),
                      if (discover)
                        Tag(
                          remaining(d.deadline),
                          icon: Icons.schedule,
                          warm: true,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              Icons.chevron_right_rounded,
              color: colors(context).onSurfaceVariant,
              size: 19,
            ),
          ],
        ),
      ),
    );
  }
}
