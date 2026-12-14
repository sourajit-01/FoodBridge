import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/location.dart';
import '../../../core/storage/cache.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../domain/donation.dart';
import 'flow_ui.dart';

class CreateDonation extends ConsumerStatefulWidget {
  const CreateDonation({super.key});
  @override
  ConsumerState<CreateDonation> createState() => _CreateDonationState();
}

class _CreateDonationState extends ConsumerState<CreateDonation> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  final images = <String>[];
  int step = 0;
  String category = categories.first, unit = 'servings', id = const Uuid().v4();
  bool veg = true,
      declared = false,
      busy = false,
      loaded = false,
      committed = false;
  double? lat, lng;
  DateTime prepared = DateTime.now().subtract(const Duration(minutes: 30)),
      ready = DateTime.now(),
      deadline = DateTime.now().add(const Duration(hours: 2));
  Timer? saveTimer;
  late final cache = ref.read(cacheProvider);
  late final gateway = ref.read(gatewayProvider)!;
  late final key = '${gateway.userId}:draft';
  static const labels = {
    'title': 'Food name',
    'description': 'Description',
    'quantity': 'Quantity',
    'servings': 'Estimated servings (optional)',
    'storage': 'Storage conditions',
    'packaging': 'Packaging',
    'ingredients': 'Ingredients',
    'allergens': 'Known allergens',
    'handling': 'Handling instructions (optional)',
    'area': 'Neighborhood or city',
    'address': 'Pickup address',
    'contact': 'Pickup contact',
    'instructions': 'Pickup instructions (optional)',
  };
  @override
  void initState() {
    super.initState();
    for (final field in labels.keys) {
      fields[field] = TextEditingController()..addListener(schedule);
    }
    unawaited(restore());
  }

  String value(String k) => fields[k]!.text.trim();
  Future<void> restore() async {
    try {
      final data = await readObject(cache, key);
      if (!mounted) return;
      if (data != null) {
        for (final e in fields.entries) {
          e.value.text = data[e.key]?.toString() ?? '';
        }
        id = data['id'] as String;
        category = data['category'] as String;
        unit = data['unit'] as String;
        veg = data['vegetarian'] == true;
        declared = data['declared'] == true;
        prepared = DateTime.parse(data['prepared'] as String).toLocal();
        ready = DateTime.parse(data['ready'] as String).toLocal();
        deadline = DateTime.parse(data['deadline'] as String).toLocal();
        lat = (data['lat'] as num?)?.toDouble();
        lng = (data['lng'] as num?)?.toDouble();
        images.addAll((data['images'] as List).cast<String>());
      } else {
        fields['area']!.text = ref.read(meProvider).value?.area ?? '';
      }
    } catch (_) {
      if (mounted) toast(context, 'This draft could not be restored.');
    } finally {
      if (mounted) setState(() => loaded = true);
    }
  }

  Json payload({bool draft = false}) => {
    for (final k in labels.keys)
      k: switch (k) {
        'quantity' => draft ? value(k) : num.tryParse(value(k)),
        'servings' => draft ? value(k) : int.tryParse(value(k)),
        _ => value(k),
      },
    'id': id,
    'category': category,
    'unit': unit,
    'vegetarian': veg,
    'declared': declared,
    'lat': lat,
    'lng': lng,
    'prepared': prepared.toUtc().toIso8601String(),
    'ready': ready.toUtc().toIso8601String(),
    'deadline': deadline.toUtc().toIso8601String(),
    'images': List.of(images),
  };
  void schedule() {
    if (!loaded || committed) return;
    saveTimer?.cancel();
    saveTimer = Timer(const Duration(milliseconds: 350), persist);
  }

  Future<void> persist() async {
    try {
      await cache.write(key, jsonEncode(payload(draft: true)));
    } catch (_) {
      if (mounted) toast(context, 'The draft could not be saved.');
    }
  }

  @override
  void dispose() {
    saveTimer?.cancel();
    if (loaded && !committed) unawaited(persist());
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget field(
    String key, {
    int max = 240,
    int min = 2,
    int lines = 1,
    bool numeric = false,
    bool optional = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: fields[key],
        maxLines: lines,
        maxLength: numeric ? null : max,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : null,
        decoration: InputDecoration(labelText: labels[key], counterText: ''),
        validator: (_) {
          final text = value(key);
          if (optional && text.isEmpty) return null;
          if (numeric) {
            final n = key == 'servings'
                ? int.tryParse(text)
                : num.tryParse(text);
            return n == null ||
                    !n.isFinite ||
                    n <= 0 ||
                    n > (key == 'servings' ? 100000 : 10000)
                ? 'Enter a valid positive quantity'
                : null;
          }
          return text.length < min
              ? 'Enter ${labels[key]!.toLowerCase()}'
              : null;
        },
      ),
    );
  }

  Future<void> time(
    String title,
    DateTime date,
    ValueChanged<DateTime> update,
  ) async {
    final today = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (!mounted || day == null) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(date),
      helpText: title,
    );
    if (picked != null && mounted) {
      setState(
        () => update(
          DateTime(day.year, day.month, day.day, picked.hour, picked.minute),
        ),
      );
      schedule();
    }
  }

  Widget dateRow(String label, DateTime value, ValueChanged<DateTime> update) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Surface(
          onTap: () => time(label, value, update),
          child: Row(
            children: [
              const Icon(Icons.schedule_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label),
                    Text(
                      shortDate(context, value),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, size: 16),
            ],
          ),
        ),
      );
  Future<void> addImages() async {
    setState(() => busy = true);
    try {
      final selected = await ImagePicker().pickMultiImage(
        imageQuality: 82,
        maxWidth: 1440,
        limit: 5 - images.length,
      );
      for (final image in selected.take(5 - images.length)) {
        final path = await gateway.upload(
          'donation-media',
          await image.readAsBytes(),
          image.name.split('.').last.toLowerCase(),
        );
        if (!mounted) return;
        setState(() => images.add(path));
        schedule();
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> coordinates() async {
    setState(() => busy = true);
    try {
      final point = await locate();
      if (!mounted) return;
      setState(() {
        lat = point.latitude;
        lng = point.longitude;
      });
      schedule();
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> next() async {
    if (!(form.currentState?.validate() ?? false)) return;
    if (step == 1 || step == 3) {
      final error = DonationRules.review(payload(), DateTime.now());
      if (error != null) {
        toast(context, error);
        return;
      }
    }
    if (step < 3) {
      setState(() => step++);
      schedule();
      return;
    }
    setState(() => busy = true);
    try {
      await gateway.write('publish', payload());
      committed = true;
      saveTimer?.cancel();
      try {
        await cache.clearPrefix(key);
      } catch (_) {
        if (mounted) {
          toast(context, 'Published. The local draft could not be cleared.');
        }
      }
      unawaited(HapticFeedback.mediumImpact());
      if (mounted) {
        context.go('/mine');
        context.push('/donation/$id');
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = [
      'Food details',
      'Food safety',
      'Pickup information',
      'Review and publish',
    ];
    const subtitles = [
      'Describe the food and how much is available to share.',
      'Tell the pickup team how the food was prepared and stored.',
      'Tell the pickup team where to go and how to reach you.',
      'Check the details before making this donation available.',
    ];
    const icons = [
      Icons.restaurant_outlined,
      Icons.fact_check_outlined,
      Icons.place_outlined,
      Icons.outbox_outlined,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create donation'),
        actions: [
          if (loaded)
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      await persist();
                      if (context.mounted) {
                        toast(context, 'Draft saved on this device');
                      }
                    },
              child: const Text('Save draft'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: form,
              child: PageList(
                key: ValueKey(step),
                children: [
                  RescueFlowHeader(
                    eyebrow:
                        'DONATION  /  STEP ${step + 1} OF ${titles.length}',
                    title: titles[step],
                    subtitle: subtitles[step],
                    icon: icons[step],
                  ),
                  const SizedBox(height: 22),
                  if (step == 0) ...[
                    field('title', max: 100, min: 3),
                    field('description', max: 1600, min: 3, lines: 3),
                    DropdownButtonFormField(
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: categories
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (c) {
                        setState(() => category = c!);
                        schedule();
                      },
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(veg ? 'Vegetarian' : 'Non-vegetarian'),
                      value: veg,
                      onChanged: (v) {
                        setState(() => veg = v);
                        schedule();
                      },
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: field('quantity', numeric: true)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField(
                            initialValue: unit,
                            decoration: const InputDecoration(
                              labelText: 'Unit',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'servings',
                                child: Text('Servings'),
                              ),
                              DropdownMenuItem(
                                value: 'kg',
                                child: Text('Kilograms'),
                              ),
                            ],
                            onChanged: (v) {
                              setState(() => unit = v!);
                              schedule();
                            },
                          ),
                        ),
                      ],
                    ),
                    if (unit == 'kg')
                      field('servings', numeric: true, optional: true),
                    if (images.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final image in images)
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 78,
                                    height: 78,
                                    child: FoodImage(image),
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton.filledTonal(
                                    tooltip: 'Remove image',
                                    onPressed: () {
                                      setState(() => images.remove(image));
                                      schedule();
                                    },
                                    icon: const Icon(Icons.close, size: 15),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    if (images.length < 5)
                      OutlinedButton.icon(
                        onPressed: busy ? null : addImages,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text('Add photos (${images.length}/5)'),
                      ),
                  ],
                  if (step == 1) ...[
                    dateRow('Prepared at', prepared, (v) => prepared = v),
                    dateRow(
                      'Available for pickup from',
                      ready,
                      (v) => ready = v,
                    ),
                    dateRow(
                      'Safe pickup deadline',
                      deadline,
                      (v) => deadline = v,
                    ),
                    field('storage'),
                    field('packaging'),
                    field('ingredients', max: 500),
                    field('allergens', max: 500),
                    field('handling', max: 500, optional: true),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: declared,
                      title: const Text(
                        'I confirm the preparation, storage, allergen and handling information is accurate.',
                      ),
                      onChanged: (v) {
                        setState(() => declared = v ?? false);
                        schedule();
                      },
                    ),
                  ],
                  if (step == 2) ...[
                    field('area', max: 100),
                    field('address', max: 300, min: 3),
                    field('contact', max: 100, min: 5),
                    field('instructions', max: 500, optional: true),
                    OutlinedButton.icon(
                      onPressed: busy ? null : coordinates,
                      icon: const Icon(Icons.my_location),
                      label: Text(
                        lat == null
                            ? 'Use current GPS location'
                            : 'Update GPS location',
                      ),
                    ),
                    if (lat != null)
                      Text(
                        'Coordinates set · ${lat!.toStringAsFixed(4)}, ${lng!.toStringAsFixed(4)}',
                      ),
                    const SizedBox(height: 7),
                    RescueFlowNote(
                      icon: Icons.lock_outline,
                      text: 'Your pickup address is shared with the receiver and assigned volunteer after acceptance.',
                    ),
                  ],
                  if (step == 3) ...[
                    if (images.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: SizedBox(
                          height: 180,
                          child: FoodImage(images.first),
                        ),
                      ),
                    const SizedBox(height: 9),
                    Surface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            value('title'),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            '${value('quantity')} $unit · $category · ${veg ? 'Vegetarian' : 'Non-vegetarian'}',
                          ),
                          const Divider(),
                          for (final k in [
                            'description',
                            'storage',
                            'packaging',
                            'ingredients',
                            'allergens',
                            'handling',
                            'area',
                            'address',
                            'contact',
                            'instructions',
                          ])
                            if (value(k).isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text('${labels[k]} · ${value(k)}'),
                              ),
                          const Divider(),
                          Text('Prepared · ${shortDate(context, prepared)}'),
                          Text('Pickup from · ${shortDate(context, ready)}'),
                          Text('Pickup by · ${shortDate(context, deadline)}'),
                          if (value('servings').isNotEmpty)
                            Text('Estimated servings · ${value('servings')}'),
                          if (lat != null)
                            Text(
                              'GPS · ${lat!.toStringAsFixed(4)}, ${lng!.toStringAsFixed(4)}',
                            ),
                          const Text('Handling declaration confirmed'),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 15),
                  FilledButton.icon(
                    onPressed: busy ? null : next,
                    icon: Icon(
                      step == 3 ? Icons.outbox_outlined : Icons.arrow_forward,
                    ),
                    label: Text(
                      busy
                          ? 'Please wait…'
                          : step == 3
                          ? 'Publish donation'
                          : 'Continue',
                    ),
                  ),
                  if (step > 0)
                    TextButton(
                      onPressed: busy ? null : () => setState(() => step--),
                      child: const Text('Previous step'),
                    ),
                ],
              ),
            ),
    );
  }
}
