class Event {
  final String id;
  final String title;
  final String description;
  final DateTime startDate;
  final DateTime endDate;
  final String locationName;
  final String address;
  final String city;
  final double? latitude;
  final double? longitude;
  final List<String> category;
  final String cost;
  final String url;
  final String scope; // 'community' or 'major'
  final List<String> targetCommunities; // e.g. ['South Asian', 'Indian', 'Bangladeshi'] or ['General']

  Event({
    required this.id,
    required this.title,
    required this.description,
    required this.startDate,
    required this.endDate,
    required this.locationName,
    required this.address,
    required this.city,
    this.latitude,
    this.longitude,
    required this.category,
    required this.cost,
    required this.url,
    this.scope = 'community',
    this.targetCommunities = const ['General'],
  });

  factory Event.fromJson(Map<String, dynamic> json) {
    // Parse categories safely
    List<String> parsedCategories = [];
    if (json['category'] != null) {
      if (json['category'] is List) {
        parsedCategories = List<String>.from(json['category']);
      } else if (json['category'] is String) {
        parsedCategories = [json['category']];
      }
    }

    // Parse target communities safely
    List<String> parsedTargetCommunities = [];
    if (json['target_communities'] != null) {
      if (json['target_communities'] is List) {
        parsedTargetCommunities = List<String>.from(json['target_communities']);
      } else if (json['target_communities'] is String) {
        parsedTargetCommunities = [json['target_communities']];
      }
    }
    if (parsedTargetCommunities.isEmpty) {
      parsedTargetCommunities = ['General'];
    }

    return Event(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      startDate: DateTime.tryParse(json['start_date'] ?? '') ?? DateTime.now(),
      endDate: DateTime.tryParse(json['end_date'] ?? '') ?? DateTime.now(),
      locationName: json['location_name'] ?? '',
      address: json['address'] ?? '',
      city: json['city'] ?? '',
      latitude: json['latitude'] != null ? (json['latitude'] as num).toDouble() : null,
      longitude: json['longitude'] != null ? (json['longitude'] as num).toDouble() : null,
      category: parsedCategories,
      cost: json['cost'] ?? '',
      url: json['url'] ?? '',
      scope: json['scope'] ?? 'community',
      targetCommunities: parsedTargetCommunities,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'start_date': startDate.toIso8601String().substring(0, 10),
      'end_date': endDate.toIso8601String().substring(0, 10),
      'location_name': locationName,
      'address': address,
      'city': city,
      'latitude': latitude,
      'longitude': longitude,
      'category': category,
      'cost': cost,
      'url': url,
      'scope': scope,
      'target_communities': targetCommunities,
    };
  }
}

class Place {
  final String id;
  final String title;
  final String description;
  final String address;
  final String city;
  final double latitude;
  final double longitude;
  final String category; // e.g. Explore, Food, Stay
  final String cost;
  final String? imagePath;
  final String? subCategory; // e.g. "Italian", "Indian" (for Food) or "Luxury", "Budget" (for Stay)
  final int? rank;
  final bool? isManual;

  Place({
    required this.id,
    required this.title,
    required this.description,
    required this.address,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.category,
    required this.cost,
    this.imagePath,
    this.subCategory,
    this.rank,
    this.isManual,
  });

  factory Place.fromJson(Map<String, dynamic> json, String defaultCategory) {
    return Place(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      address: json['address'] ?? '',
      city: json['city'] ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 43.6532,
      longitude: (json['longitude'] as num?)?.toDouble() ?? -79.3832,
      category: json['category'] ?? defaultCategory,
      cost: json['cost'] ?? '',
      imagePath: json['image_path'],
      subCategory: json['sub_category'],
      rank: json['rank'] as int?,
      isManual: json['is_manual'] as bool?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'address': address,
      'city': city,
      'latitude': latitude,
      'longitude': longitude,
      'category': category,
      'cost': cost,
      'image_path': imagePath,
      'sub_category': subCategory,
      'rank': rank,
      'is_manual': isManual,
    };
  }
}

class SubwayExit {
  final String stationName;
  final String line;
  final String exitName;
  final String recommendedCar;
  final String blueprintDetails;

  SubwayExit({
    required this.stationName,
    required this.line,
    required this.exitName,
    required this.recommendedCar,
    required this.blueprintDetails,
  });
}
