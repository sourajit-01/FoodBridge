import 'dart:math' as math;

double? matchScore({
  required double distanceKm,
  required double minutesLeft,
  required double quantity,
  required double demand,
  required double capacity,
  required bool compatible,
  required bool volunteerNearby,
  double pickupLeadMinutes = 20,
}) {
  if (!compatible ||
      minutesLeft <= pickupLeadMinutes ||
      capacity < quantity ||
      quantity <= 0 ||
      demand <= 0 ||
      distanceKm < 0 ||
      distanceKm > 30) {
    return null;
  }
  final distance = 1 - distanceKm / 30;
  final urgency = 1 - ((minutesLeft - pickupLeadMinutes) / 360).clamp(0, 1);
  final fit = math.min(quantity, demand) / math.max(quantity, demand);
  final utilization = quantity / capacity;
  return .30 * distance +
      .25 * urgency +
      .20 * fit +
      .15 * utilization +
      .10 * (volunteerNearby ? 1 : 0);
}
