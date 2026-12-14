import 'package:geolocator/geolocator.dart';

import '../../features/donations/domain/gateway.dart';

Future<Position> locate() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const RuleViolation(
      'Turn on location services or enter the address manually.',
    );
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const RuleViolation(
      'Location permission is unavailable. You can enter the address manually.',
    );
  }
  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 12),
    ),
  );
}
