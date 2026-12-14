import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';

class DeliveryRoute {
  const DeliveryRoute(this.points, this.meters, this.seconds);
  final List<LatLng> points;
  final int meters, seconds;

  static List<LatLng> decode(String polyline) {
    final points = <LatLng>[];
    var index = 0, north = 0, east = 0;
    int number() {
      var number = 0, shift = 0;
      while (index < polyline.length && shift < 30) {
        final part = polyline.codeUnitAt(index++) - 63;
        if (part < 0 || part > 63) break;
        number |= (part & 31) << shift;
        if (part < 32) return number.isOdd ? ~(number >> 1) : number >> 1;
        shift += 5;
      }
      throw const FormatException('Invalid route geometry');
    }

    while (index < polyline.length) {
      north += number();
      east += number();
      points.add(LatLng(north / 100000, east / 100000));
    }
    return points;
  }
}

final deliveryRouteProvider = FutureProvider.autoDispose
    .family<DeliveryRoute?, String>((ref, id) async {
      if (!Config.maps || ref.watch(modeProvider) || !Config.configured) {
        return null;
      }
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token == null) return null;
      final client = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 10),
          sendTimeout: const Duration(seconds: 4),
        ),
      );
      ref.onDispose(() => client.close(force: true));
      try {
        final response = await client.post<Json>(
          '${Config.url}/functions/v1/delivery-route',
          data: {'id': id},
          options: Options(
            headers: {'authorization': 'Bearer $token', 'apikey': Config.key},
          ),
        );
        final route = response.data?['route'] as Json?;
        final encoded = route?['polyline']?['encodedPolyline'] as String?;
        final meters = route?['distanceMeters'] as int?;
        final seconds = double.tryParse(
          (route?['duration'] as String? ?? '').replaceFirst(RegExp(r's$'), ''),
        );
        if (encoded == null || meters == null || seconds == null) return null;
        return DeliveryRoute(
          DeliveryRoute.decode(encoded),
          meters,
          seconds.ceil(),
        );
      } on DioException {
        return null;
      } on FormatException {
        return null;
      }
    });
