import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/features/tracking/data/routes.dart';

void main() {
  test('route geometry decodes Google encoded polyline points', () {
    final points = DeliveryRoute.decode('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(points.map((point) => (point.latitude, point.longitude)), [
      (38.5, -120.2),
      (40.7, -120.95),
      (43.252, -126.453),
    ]);
    expect(() => DeliveryRoute.decode('x'), throwsFormatException);
  });
}
