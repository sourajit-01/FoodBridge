import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/core/storage/cache.dart';
import 'package:foodbridge/features/donations/data/demo_gateway.dart';
import 'package:foodbridge/features/donations/domain/donation.dart';
import 'package:foodbridge/features/donations/domain/gateway.dart';
import 'package:foodbridge/features/matching/domain/matching.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('safety and capacity gate recommendation scores', () {
    double? score(
      double distance,
      double capacity,
      double minutes, {
      bool compatible = true,
    }) => matchScore(
      distanceKm: distance,
      minutesLeft: minutes,
      quantity: 10,
      demand: 10,
      capacity: capacity,
      compatible: compatible,
      volunteerNearby: true,
    );
    expect(score(2, 20, 60), greaterThan(score(12, 20, 60)!));
    expect(score(2, 9, 60), isNull);
    expect(score(2, 20, 20), isNull);
    expect(score(2, 20, 60, compatible: false), isNull);
  });
  test('expired published donation fails validation', () {
    final now = DateTime.utc(2026, 5, 1, 12);
    final payload = {
      'prepared': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'ready': now.subtract(const Duration(minutes: 30)).toIso8601String(),
      'deadline': now.toIso8601String(),
      'declared': true,
    };
    expect(DonationRules.review(payload, now), isNotNull);
    payload['deadline'] = now.add(const Duration(minutes: 1)).toIso8601String();
    expect(DonationRules.review(payload, now), isNull);
  });
  test('persistent demo repository runs a role-separated handoff and rejects replay', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = BrowserCache(await SharedPreferences.getInstance());
    final gateway = DemoGateway(cache);
    await gateway.open();
    final id = {'id': 'demo-biryani'};
    gateway.select(Role.ngo);
    await gateway.write('request', {...id, 'quantity': 30});
    gateway.select(Role.donor);
    await gateway.write('accept', id);
    gateway.select(Role.volunteer);
    await gateway.write('assign', id);
    await gateway.write('start', id);
    gateway.select(Role.donor);
    final qr = await gateway.write('issue_pickup', id);
    gateway.select(Role.volunteer);
    expect(
      (await gateway.write('verify_pickup', {...id, 'code': 'wrong'}))['error'],
      isNotNull,
    );
    await gateway.write('verify_pickup', {...id, 'code': qr['code']});
    await expectLater(
      gateway.write('verify_pickup', {...id, 'code': qr['code']}),
      throwsA(isA<RuleViolation>()),
    );
    await gateway.write('transit', id);
    gateway.select(Role.ngo);
    final otp = await gateway.write('issue_delivery', id);
    gateway.select(Role.volunteer);
    await gateway.write('verify_delivery', {...id, 'code': otp['code']});
    gateway.select(Role.ngo);
    await gateway.write('complete', id);
    final reopened = DemoGateway(cache);
    await reopened.open();
    reopened.select(Role.ngo);
    expect(Donation(await reopened.read('detail', id)).stage, Stage.completed);
    expect((await reopened.read('impact'))['completed'], 2);
  });
}
