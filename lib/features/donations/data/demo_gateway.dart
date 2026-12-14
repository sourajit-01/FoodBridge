import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/storage/cache.dart';
import '../domain/donation.dart';
import '../domain/gateway.dart';

class DemoGateway implements Gateway {
  DemoGateway(this.cache);
  final Cache cache;
  final _changes = StreamController<void>.broadcast();
  Role? _role;
  Json _data = {};
  Future<void> open() async {
    _data = await readObject(cache, 'demo.snapshot.v1') ?? _seed();
  }

  void select(Role? role) {
    _role = role;
    _changes.add(null);
  }

  @override
  bool get demo => true;
  @override
  String? get userId => _role?.name;
  @override
  Stream<void> get changes => _changes.stream;
  List<Json> get _donations => (_data['donations'] as List).cast<Json>();
  List<Json> get _messages => (_data['messages'] as List).cast<Json>();
  Json _profile(Role role) => (_data['profiles'] as Json)[role.name] as Json;
  String get _who => userId ?? 'donor';
  static const _partners = [
    {
      'id': 'annapurna',
      'name': 'Annapurna Foundation',
      'area': 'Koramangala',
      'verified': true,
    },
    {
      'id': 'community',
      'name': 'Bengaluru Food Bank',
      'area': 'Indiranagar',
      'verified': true,
    },
  ];

  Json _seed() {
    final now = DateTime.now();
    String at(int minutes) =>
        now.add(Duration(minutes: minutes)).toUtc().toIso8601String();
    Json make(
      String id,
      String title,
      String category,
      String asset,
      int servings,
      int minutes,
      String stage,
      String donor,
    ) => {
      'id': id,
      'title': title,
      'description':
          'Carefully packed surplus food ready for pickup in Bengaluru.',
      'category': category,
      'vegetarian': true,
      'quantity': servings,
      'unit': 'servings',
      'servings': servings,
      'prepared': at(-60),
      'ready': at(-5),
      'deadline': at(minutes),
      'created_at': at(-20),
      'stage': stage,
      'images': ['asset:$asset'],
      'area': 'Indiranagar, Bengaluru',
      'address': '12th Main Road, Indiranagar',
      'contact': 'FoodBridge demo kitchen',
      'storage': 'Held covered',
      'packaging': 'Sealed containers',
      'ingredients': 'See package label',
      'allergens': 'Ask the demo donor',
      'donor_name': donor,
      'donor_id': 'donor',
      'verified': true,
      'lat': 12.97,
      'lng': 77.64,
      'distance_km': 2.4,
      'history': <Json>[
        {'stage': stage, 'created_at': at(-20)},
      ],
    };
    return {
      'profiles': {
        'donor': {
          'id': 'donor',
          'role': 'donor',
          'name': 'Aarav Mehta',
          'area': 'Indiranagar, Bengaluru',
        },
        'ngo': {
          'id': 'ngo',
          'role': 'ngo',
          'name': 'Meera Shah',
          'area': 'Koramangala, Bengaluru',
          'organization': {
            'name': 'Annapurna Foundation',
            'verified': true,
            'verification': 'approved',
          },
        },
        'volunteer': {
          'id': 'volunteer',
          'role': 'volunteer',
          'name': 'Nisha Rao',
          'area': 'Bengaluru',
        },
        'admin': {
          'id': 'admin',
          'role': 'admin',
          'name': 'Demo Administrator',
          'area': 'Bengaluru',
        },
      },
      'messages': [],
      'saved': <String, dynamic>{},
      'notifications': [],
      'donations': [
        make(
          'demo-biryani',
          'Vegetable biryani',
          'Prepared meals',
          'biryani',
          32,
          160,
          'available',
          'The Green Table',
        ),
        make(
          'demo-bread',
          'Fresh sourdough loaves',
          'Bakery',
          'bread',
          18,
          300,
          'available',
          'Neighbourhood Bakehouse',
        ),
        {
          ...make(
            'demo-produce',
            'Seasonal produce box',
            'Fresh produce',
            'community',
            24,
            110,
            'accepted',
            'The Green Table',
          ),
          'receiver_id': 'ngo',
          'request': {'quantity': 24, 'organization': 'Annapurna Foundation'},
        },
        {
          ...make(
            'demo-completed',
            'Weekend pantry rescue',
            'Fresh produce',
            'community',
            48,
            -100,
            'completed',
            'The Green Table',
          ),
          'receiver_id': 'ngo',
          'volunteer_id': 'volunteer',
          'completed_at': at(-240),
        },
      ],
      'reports': [],
      'verifications': [],
      'audit': [],
      'codes': <String, dynamic>{},
    };
  }

  @override
  Future<Json> read(String action, [Json args = const {}]) async {
    final role = _role;
    if (role == null) throw const RuleViolation('Choose a demo role.');
    Json view(Json d) => {
      ...d,
      'is_donor': role == Role.donor,
      'is_receiver': d['receiver_id'] == _who,
      'is_volunteer': d['volunteer_id'] == _who,
      'saved': (_data['saved'] as Json)['$_who:${d['id']}'] == true,
      'conversations': [
        if (d['receiver_id'] != null && [Role.donor, Role.ngo].contains(role))
          {
            'id': '${d['id']}:donor:ngo',
            'name': _profile(
              role == Role.donor ? Role.ngo : Role.donor,
            )['name'],
          },
        if (d['volunteer_id'] != null &&
            [Role.ngo, Role.volunteer].contains(role))
          {
            'id': '${d['id']}:ngo:volunteer',
            'name': _profile(
              role == Role.ngo ? Role.volunteer : Role.ngo,
            )['name'],
          },
        if (d['volunteer_id'] != null &&
            [Role.donor, Role.volunteer].contains(role))
          {
            'id': '${d['id']}:donor:volunteer',
            'name': _profile(
              role == Role.donor ? Role.volunteer : Role.donor,
            )['name'],
          },
      ],
      if (role != Role.donor &&
          ![d['receiver_id'], d['volunteer_id']].contains(_who)) ...{
        'address': null,
        'contact': null,
        'instructions': null,
      },
    };
    bool visible(Json d) =>
        [d['donor_id'], d['receiver_id'], d['volunteer_id']].contains(_who) ||
        role == Role.admin ||
        role == Role.ngo && d['stage'] == 'available' ||
        role == Role.volunteer && d['stage'] == 'accepted';
    switch (action) {
      case 'me':
        return _profile(role);
      case 'detail':
        final d = _donations.where((d) => d['id'] == args['id']).firstOrNull;
        if (d == null || !visible(d)) {
          throw const RuleViolation('This donation is unavailable.');
        }
        return view(d);
      case 'mine':
      case 'discover':
      case 'saved':
      case 'admin_donations':
        final order = args['sort'];
        final list = _donations
            .where((d) {
              if (action == 'mine' &&
                  ![
                    d['donor_id'],
                    d['receiver_id'],
                    d['volunteer_id'],
                  ].contains(_who)) {
                return false;
              }
              if (action == 'saved' &&
                  (!visible(d) ||
                      (_data['saved'] as Json)['$_who:${d['id']}'] != true)) {
                return false;
              }
              if (action == 'discover' &&
                  (d['stage'] !=
                          (role == Role.volunteer ? 'accepted' : 'available') ||
                      !Donation(d).deadline.isAfter(DateTime.now()))) {
                return false;
              }
              if (action == 'admin_donations' && Donation(d).stage.terminal) {
                return false;
              }
              if (args['category'] != null &&
                  args['category'] != d['category']) {
                return false;
              }
              if (args['verified'] == true && d['verified'] != true) {
                return false;
              }
              if (args['diet'] != null &&
                  (args['diet'] == 'veg') != d['vegetarian']) {
                return false;
              }
              if (args['minimum'] is num &&
                  Donation(d).quantity < (args['minimum'] as num)) {
                return false;
              }
              if (args['hours'] is int &&
                  Donation(d).deadline.difference(DateTime.now()).inMinutes >
                      (args['hours'] as int) * 60) {
                return false;
              }
              if (args['km'] is num &&
                  (Donation(d).distance ?? 999) > (args['km'] as num)) {
                return false;
              }
              final term = (args['q'] as String? ?? '').toLowerCase();
              return '${d['title']} ${d['area']}'.toLowerCase().contains(term);
            })
            .map(view)
            .toList();
        if (order == 'urgency') {
          list.sort(
            (a, b) => Donation(a).deadline.compareTo(Donation(b).deadline),
          );
        }
        if (order == 'distance') {
          list.sort(
            (a, b) => (Donation(a).distance ?? 999).compareTo(
              Donation(b).distance ?? 999,
            ),
          );
        }
        if (order == 'match') {
          for (final d in list) {
            d['match_reason'] =
                'Demo recommendation based on distance and pickup window.';
          }
        }
        return {
          'items': list.skip(args['offset'] as int? ?? 0).take(20).toList(),
        };
      case 'partners':
        return {'items': _partners};
      case 'notifications':
        return {
          'items': (_data['notifications'] as List)
              .cast<Json>()
              .where((n) => n['owner'] == _who)
              .toList(),
        };
      case 'impact':
        final finished = _donations
            .where(
              (d) =>
                  d['stage'] == 'completed' &&
                  (args['scope'] == 'community' ||
                      [
                        d['donor_id'],
                        d['receiver_id'],
                        d['volunteer_id'],
                      ].contains(_who)),
            )
            .toList();
        final servings = finished.fold<num>(
          0,
          (sum, d) => sum + (Donation(d).json['servings'] as num? ?? 0),
        );
        final kg = finished
            .where((d) => d['unit'] == 'kg')
            .fold<num>(0, (sum, d) => sum + Donation(d).quantity);
        return {
          'completed': finished.length,
          'servings': servings,
          'kg': kg,
          'partners': 2,
          'closed': finished.length,
          'volunteers': finished.isEmpty ? 0 : 1,
          'trend': finished.isEmpty
              ? []
              : [
                  {
                    'day': DateTime.now().toString().substring(0, 10),
                    'total': finished.length,
                  },
                ],
        };
      case 'achievements':
        final impact = await read('impact');
        return {
          'items': [
            for (final (name, target) in [
              ('First Rescue', 1),
              ('Food Hero', 5),
              ('Community Champion', 15),
              if (role == Role.donor) ('Zero Waste Warrior', 30),
              if (role == Role.volunteer) ('Helping Hands', 5),
              ('Sustainability Ambassador', 50),
            ])
              {
                'name': name,
                'threshold': target,
                'created_at': (impact['completed'] as int) >= target
                    ? DateTime.now().toIso8601String()
                    : null,
              },
          ],
        };
      case 'chat':
        return {
          'items': [
            for (final d in _donations.where(visible))
              for (final m in (view(d)['conversations'] as List).cast<Json>())
                {...m, 'title': d['title'], 'unread': 0},
          ],
        };
      case 'messages':
        final id = args['id'] as String;
        if (!id.split(':').skip(1).contains(_who)) {
          throw const RuleViolation('Conversation unavailable.');
        }
        return {
          'items': _messages
              .where((m) => m['thread'] == id)
              .map((m) => {...m, 'mine': m['sender'] == _who})
              .toList(),
          'peer': {},
        };
      case 'admin_users':
        return {'items': (_data['profiles'] as Json).values.toList()};
      case 'admin_orgs':
        return {'items': _data['verifications']};
      case 'admin_reports':
        return {'items': _data['reports']};
      case 'admin_audit':
        return {'items': _data['audit']};
    }
    return {'items': []};
  }

  @override
  Future<Json> write(String action, [Json args = const {}]) async {
    final role = _role;
    if (role == null) throw const RuleViolation('Choose a demo role.');
    final stamp = DateTime.now().toUtc().toIso8601String();
    final id = args['id']?.toString() ?? '';
    final d = _donations.where((e) => e['id'] == id).firstOrNull;
    final original = d?['stage'];
    Json result = {'ok': true};
    switch (action) {
      case 'profile':
        _profile(role).addAll(args);
      case 'preferences':
        _profile(role)['push_enabled'] = args['push_enabled'];
      case 'organization':
        _profile(role)['organization'] = {...args, 'verification': 'pending'};
        (_data['verifications'] as List).insert(0, {
          ...args,
          'id': stamp,
          'role': role.name,
          'status': 'pending',
        });
      case 'publish':
        if (role != Role.donor) {
          throw const RuleViolation('Only donors can publish.');
        }
        final error = DonationRules.review(args, DateTime.now());
        if (error != null) throw RuleViolation(error);
        if (d == null) {
          _donations.insert(0, {
            ...args,
            'created_at': stamp,
            'stage': 'available',
            'donor_id': _who,
            'donor_name': 'The Green Table',
            'verified': true,
            'history': <Json>[
              {'stage': 'available', 'created_at': stamp},
            ],
          });
        }
        result = {'id': id};
      case 'message':
        if (!id.split(':').skip(1).contains(_who)) {
          throw const RuleViolation('Conversation unavailable.');
        }
        if (!_messages.any((m) => m['id'] == args['message_id'])) {
          _messages.add({
            'id': args['message_id'],
            'thread': id,
            'sender': _who,
            'body': args['body'],
            'attachment': args['attachment'],
            'created_at': stamp,
          });
        }
      case 'notification_read':
        for (final n in (_data['notifications'] as List).cast<Json>()) {
          if (n['owner'] == _who && (id.isEmpty || n['id'] == id)) {
            n['read_at'] = stamp;
          }
        }
      case 'report' || 'report_chat':
        (_data['reports'] as List).add({
          'id': stamp,
          'reason': args['reason'],
          'status': 'open',
        });
      case 'admin_review' || 'admin_report' || 'admin_suspend':
        if (role != Role.admin) {
          throw const RuleViolation('Administrator access required.');
        }
        if (action == 'admin_suspend') {
          (_data['profiles'] as Json)[id]['suspended'] = args['suspended'];
        } else if (action == 'admin_report') {
          (_data['reports'] as List)
              .cast<Json>()
              .firstWhere((e) => e['id'] == id)
              .addAll({'status': 'resolved', 'resolution': args['note']});
        } else {
          final row = (_data['verifications'] as List).cast<Json>().firstWhere(
            (e) => e['id'] == id,
          );
          row['status'] = args['decision'] == 'approve'
              ? 'approved'
              : 'rejected';
          (_data['profiles'] as Json)[row['role']]['organization'].addAll({
            'verified': row['status'] == 'approved',
            'verification': row['status'],
          });
        }
        (_data['audit'] as List).insert(0, {
          'action': action,
          'created_at': stamp,
          'target_id': id,
        });
      case 'feedback' ||
          'read_chat' ||
          'typing' ||
          'register_device' ||
          'remove_device':
        return result;
      default:
        if (d == null) throw const RuleViolation('Donation unavailable.');
        final stage = Donation(d).stage;
        void setStage(Stage value) => d['stage'] = value.name;
        if ([
              Stage.available,
              Stage.requested,
              Stage.accepted,
              Stage.assigned,
              Stage.pickup,
            ].contains(stage) &&
            !Donation(d).deadline.isAfter(DateTime.now()) &&
            !['save', 'report'].contains(action)) {
          throw const RuleViolation('The safe pickup deadline has passed.');
        }
        switch (action) {
          case 'save':
            (_data['saved'] as Json)['$_who:$id'] = args['saved'];
          case 'request' when role == Role.ngo && stage == Stage.available:
            final amount = args['quantity'] as num? ?? 0;
            if (amount <= 0 || amount > Donation(d).quantity) {
              throw const RuleViolation('Enter an available quantity.');
            }
            d['receiver_id'] = 'ngo';
            d['request'] = {
              'quantity': amount,
              'organization': 'Annapurna Foundation',
            };
            setStage(Stage.requested);
          case 'accept' when role == Role.donor && stage == Stage.requested:
            d['quantity'] = (d['request'] as Json)['quantity'];
            setStage(Stage.accepted);
          case 'reject' when role == Role.donor && stage == Stage.requested:
            d.remove('receiver_id');
            d.remove('request');
            setStage(Stage.available);
          case 'assign' when role == Role.volunteer && stage == Stage.accepted:
            d['volunteer_id'] = 'volunteer';
            setStage(Stage.assigned);
          case 'start'
              when role == Role.volunteer &&
                  d['volunteer_id'] == _who &&
                  stage == Stage.assigned:
            setStage(Stage.pickup);
          case 'transit'
              when role == Role.volunteer &&
                  d['volunteer_id'] == _who &&
                  stage == Stage.picked:
            setStage(Stage.transit);
          case 'complete'
              when role == Role.ngo &&
                  d['receiver_id'] == _who &&
                  stage == Stage.delivered:
            d['completed_at'] = stamp;
            d['sharing'] = false;
            setStage(Stage.completed);
          case 'cancel'
              when role == Role.donor && stage.index >= 1 && stage.index <= 5:
            d['sharing'] = false;
            setStage(Stage.cancelled);
          case 'sharing'
              when role == Role.volunteer &&
                  stage.index >= 4 &&
                  stage.index <= 7:
            d['sharing'] = args['enabled'];
            if (args['enabled'] == false) d.remove('tracking');
          case 'position' when role == Role.volunteer && d['sharing'] == true:
            d['tracking'] = {
              'lat': args['lat'],
              'lng': args['lng'],
              'created_at': stamp,
            };
          case 'issue_pickup' when role == Role.donor && stage == Stage.pickup:
            (_data['codes'] as Json)['$id:pickup'] = {
              'code': 'rescue-demo-pickup',
              'expiry': DateTime.now()
                  .add(const Duration(minutes: 10))
                  .toIso8601String(),
              'attempts': 0,
            };
            result = {'code': 'rescue-demo-pickup'};
          case 'issue_delivery' when role == Role.ngo && stage == Stage.transit:
            (_data['codes'] as Json)['$id:delivery'] = {
              'code': '482917',
              'expiry': DateTime.now()
                  .add(const Duration(minutes: 10))
                  .toIso8601String(),
              'attempts': 0,
            };
            result = {'code': '482917'};
          case 'verify_pickup' || 'verify_delivery' when role == Role.volunteer:
            final pickup = action == 'verify_pickup';
            if (stage != (pickup ? Stage.pickup : Stage.transit)) {
              throw const RuleViolation('Verification unavailable.');
            }
            final key = '$id:${pickup ? 'pickup' : 'delivery'}';
            final code = (_data['codes'] as Json)[key] as Json?;
            if (code == null ||
                (code['attempts'] as int) >= 5 ||
                DateTime.parse(code['expiry'] as String)
                    .isBefore(DateTime.now())) {
              return {'error': 'Ask for a fresh verification code.'};
            }
            if (code['code'] != args['code']) {
              code['attempts'] = (code['attempts'] as int) + 1;
              result = {'error': 'The code did not match.'};
            } else {
              (_data['codes'] as Json).remove(key);
              setStage(pickup ? Stage.picked : Stage.delivered);
            }
          default:
            throw const RuleViolation(
              'This action is unavailable for your role or status.',
            );
        }
    }
    if (d != null && original != d['stage']) {
      (d['history'] as List).add({'stage': d['stage'], 'created_at': stamp});
      for (final target in [
        d['donor_id'],
        d['receiver_id'],
        d['volunteer_id'],
      ].whereType<String>().toSet()) {
        (_data['notifications'] as List).insert(0, {
          'id': '$stamp:$target',
          'owner': target,
          'donation_id': d['id'],
          'title': Donation(d).stage.label,
          'body': d['title'],
          'created_at': stamp,
        });
      }
    }
    await cache.write('demo.snapshot.v1', jsonEncode(_data));
    _changes.add(null);
    return result;
  }

  @override
  Future<String> upload(
    String bucket,
    Uint8List image,
    String extension,
  ) async {
    if (image.lengthInBytes > 5 * 1024 * 1024 ||
        !['jpg', 'png', 'jpeg', 'webp'].contains(extension)) {
      throw const RuleViolation('Choose a JPG, PNG or WebP under 5 MB.');
    }
    return 'data:image/${extension == 'jpg' ? 'jpeg' : extension};base64,${base64Encode(image)}';
  }

  @override
  Future<String> imageUrl(String bucket, String path) async => path;
}
