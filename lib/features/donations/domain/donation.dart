typedef Json = Map<String, dynamic>;

enum Role {
  donor('Food donor'),
  ngo('Food receiver'),
  volunteer('Volunteer'),
  admin('Administrator');

  const Role(this.label);
  final String label;
}

enum Stage {
  draft('Draft'),
  available('Available'),
  requested('Requested'),
  accepted('Accepted'),
  assigned('Volunteer assigned'),
  pickup('Pickup in progress'),
  picked('Picked up'),
  transit('In transit'),
  delivered('Delivered'),
  completed('Completed'),
  cancelled('Cancelled'),
  expired('Expired');

  const Stage(this.label);
  final String label;
  bool get terminal => [completed, cancelled, expired].contains(this);
}

class Member {
  Member(Json json)
    : id = json['id'] as String,
      name = json['name'] as String? ?? '',
      area = json['area'] as String? ?? '',
      suspended = json['suspended'] == true,
      role = Role.values.where((r) => r.name == json['role']).firstOrNull;
  final String id, name, area;
  final bool suspended;
  final Role? role;
}

class Donation {
  const Donation(this.json);
  final Json json;
  String get id => value('id');
  String get title => value('title');
  String get donor => value('donor_name');
  String get area => value('area');
  String get category => value('category');
  String get donorId => value('donor_id');
  String get receiverId => value('receiver_id');
  String get volunteerId => value('volunteer_id');
  bool get verified => json['verified'] == true;
  bool get vegetarian => json['vegetarian'] == true;
  bool get saved => json['saved'] == true;
  num get quantity => json['quantity'] as num? ?? 0;
  num? get distance => json['distance_km'] as num?;
  bool get isRenderable =>
      id.isNotEmpty &&
      Stage.values.any((stage) => stage.name == value('stage')) &&
      DateTime.tryParse(value('deadline')) != null;
  Stage get stage => Stage.values.byName(value('stage'));
  DateTime get deadline => DateTime.parse(value('deadline')).toLocal();
  String? get image => (json['images'] as List?)?.cast<String>().firstOrNull;
  String value(String field) => json[field]?.toString() ?? '';
}

const categories = [
  'Prepared meals',
  'Bakery',
  'Fresh produce',
  'Packaged food',
  'Other',
];

class DonationRules {
  static String? review(Json detail, DateTime now) {
    final prepared = DateTime.tryParse(detail['prepared']?.toString() ?? '');
    final ready = DateTime.tryParse(detail['ready']?.toString() ?? '');
    final deadline = DateTime.tryParse(detail['deadline']?.toString() ?? '');
    if (prepared == null ||
        prepared.isAfter(now) ||
        ready == null ||
        deadline == null ||
        !deadline.isAfter(now) ||
        !deadline.isAfter(ready) ||
        ready.isBefore(prepared)) {
      return 'Check preparation time, pickup availability, and the future pickup deadline.';
    }
    if (detail['declared'] != true) {
      return 'Confirm the food handling declaration.';
    }
    return null;
  }
}
