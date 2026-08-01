import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class ApiService {
  // OCI Pre-Authenticated Request (PAR) URLs
  static const String eventsParUrl = 
      'https://objectstorage.ca-toronto-1.oraclecloud.com/p/L42b1jEa1uelX523Sh533lFO4s3rHLmhu9JviWMTC6YIhI0kIzif6f7MlrYVl5gs/n/yzxhdgd0d9gz/b/toronto_connect_bucket/o/gta_events.json';
  
  static const String staticRegistryParUrl = 
      'https://objectstorage.ca-toronto-1.oraclecloud.com/p/gi5526iz3cVyiCp0gf1BaOCGpsLGUeOPwE1Tg4IW3IOSVFPadIHMoppoQOftQ2xz/n/yzxhdgd0d9gz/b/toronto_connect_bucket/o/gta_static_registry.json';

  // Cache keys
  static const String _eventsCacheKey = 'cached_gta_events';
  static const String _staticCacheKey = 'cached_gta_static_registry';
  static const String _lastEventsFetchKey = 'last_events_fetch_time';
  static const String _lastStaticFetchKey = 'last_static_fetch_time';

  // Get last sync time of either dataset (whichever was updated most recently)
  Future<DateTime?> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final eventsTimeStr = prefs.getString(_lastEventsFetchKey);
    final staticTimeStr = prefs.getString(_lastStaticFetchKey);
    
    DateTime? eventsTime = eventsTimeStr != null ? DateTime.tryParse(eventsTimeStr) : null;
    DateTime? staticTime = staticTimeStr != null ? DateTime.tryParse(staticTimeStr) : null;
    
    if (eventsTime != null && staticTime != null) {
      return eventsTime.isAfter(staticTime) ? eventsTime : staticTime;
    }
    return eventsTime ?? staticTime;
  }

  // Force clean local cache
  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_eventsCacheKey);
    await prefs.remove(_staticCacheKey);
    await prefs.remove(_lastEventsFetchKey);
    await prefs.remove(_lastStaticFetchKey);
  }

  // Check if a cache has expired (older than 1 hour)
  Future<bool> _isCacheExpired(String cacheKey, String timestampKey) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedData = prefs.getString(cacheKey);
    if (cachedData == null) return true; // No cache exists

    final lastFetchStr = prefs.getString(timestampKey);
    if (lastFetchStr == null) return true; // No fetch time recorded

    final lastFetch = DateTime.tryParse(lastFetchStr);
    if (lastFetch == null) return true;

    final difference = DateTime.now().difference(lastFetch);
    return difference.inHours >= 1; // Expired if 1 hour has elapsed
  }

  // Fetch events from OCI Object Storage
  Future<List<Event>> fetchEvents({bool forceRefresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final expired = await _isCacheExpired(_eventsCacheKey, _lastEventsFetchKey);

    if (!forceRefresh && !expired) {
      final cachedData = prefs.getString(_eventsCacheKey);
      if (cachedData != null) {
        try {
          final List<dynamic> data = json.decode(cachedData);
          return data.map((item) => Event.fromJson(item)).toList();
        } catch (_) {}
      }
    }

    try {
      final response = await http.get(Uri.parse(eventsParUrl)).timeout(const Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(utf8.decode(response.bodyBytes));
        
        // Cache response and update timestamp
        await prefs.setString(_eventsCacheKey, response.body);
        await prefs.setString(_lastEventsFetchKey, DateTime.now().toIso8601String());
        
        return data.map((item) => Event.fromJson(item)).toList();
      } else {
        throw Exception('Failed to load events from OCI: ${response.statusCode}');
      }
    } catch (e) {
      print('Network fetch failed for events, checking cache: $e');
      return _loadCachedEvents();
    }
  }

  // Load events from local cache (or fallback to basic mock lists if cache empty)
  Future<List<Event>> _loadCachedEvents() async {
    final prefs = await SharedPreferences.getInstance();
    final cachedData = prefs.getString(_eventsCacheKey);
    
    if (cachedData != null) {
      try {
        final List<dynamic> data = json.decode(cachedData);
        return data.map((item) => Event.fromJson(item)).toList();
      } catch (_) {}
    }
    
    // Return offline mock fallback events if cache is clean
    return _getMockFallbackEvents();
  }

  // Fetch static explorer registry (Explore, Food, Stay)
  Future<Map<String, List<Place>>> fetchStaticRegistry({bool forceRefresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final expired = await _isCacheExpired(_staticCacheKey, _lastStaticFetchKey);

    if (!forceRefresh && !expired) {
      final cachedData = prefs.getString(_staticCacheKey);
      if (cachedData != null) {
        try {
          final Map<String, dynamic> data = json.decode(cachedData);
          return _parseStaticRegistry(data);
        } catch (_) {}
      }
    }

    try {
      final response = await http.get(Uri.parse(staticRegistryParUrl)).timeout(const Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(utf8.decode(response.bodyBytes));
        
        // Cache response and update timestamp
        await prefs.setString(_staticCacheKey, response.body);
        await prefs.setString(_lastStaticFetchKey, DateTime.now().toIso8601String());
        
        return _parseStaticRegistry(data);
      } else {
        throw Exception('Failed to load static registry from OCI: ${response.statusCode}');
      }
    } catch (e) {
      print('Network fetch failed for static registry, checking cache: $e');
      return _loadCachedStaticRegistry();
    }
  }

  // Load static registry from local cache or mock fallbacks
  Future<Map<String, List<Place>>> _loadCachedStaticRegistry() async {
    final prefs = await SharedPreferences.getInstance();
    final cachedData = prefs.getString(_staticCacheKey);
    
    if (cachedData != null) {
      try {
        final Map<String, dynamic> data = json.decode(cachedData);
        return _parseStaticRegistry(data);
      } catch (_) {}
    }
    
    // Offline local fallback
    return _getMockFallbackStaticRegistry();
  }

  // Helper parser for static data (Explore, Food, Stay)
  Map<String, List<Place>> _parseStaticRegistry(Map<String, dynamic> data) {
    final List<dynamic> exploreData = data['explore'] ?? [];
    final List<dynamic> foodData = data['food'] ?? [];
    final List<dynamic> stayData = data['stay'] ?? [];

    return {
      'explore': exploreData.map((item) => Place.fromJson(item, 'Explore')).toList(),
      'food': foodData.map((item) => Place.fromJson(item, 'Food')).toList(),
      'stay': stayData.map((item) => Place.fromJson(item, 'Stay')).toList(),
    };
  }

  // Offline mock event fallbacks (Real GTA events)
  List<Event> _getMockFallbackEvents() {
    final now = DateTime.now();
    return [
      Event(
        id: 'toronto-jazz-festival-2026',
        title: 'Toronto Jazz Festival',
        description: 'A premier jazz festival featuring international and local artists across Nathan Phillips Square and Yorkville.',
        startDate: now.add(const Duration(days: 2)),
        endDate: now.add(const Duration(days: 10)),
        locationName: 'Nathan Phillips Square',
        address: '100 Queen St W',
        city: 'Toronto',
        latitude: 43.6535,
        longitude: -79.3841,
        category: ['Cultural', 'Music'],
        cost: 'Free Admission',
        url: 'https://torontojazz.com',
        scope: 'major',
      ),
      Event(
        id: 'mississauga-italfest-2026',
        title: 'Mississauga Italfest',
        description: 'Celebrating Italian heritage and culture with food vendors, live music, and family activities in Celebration Square.',
        startDate: now.add(const Duration(days: 4)),
        endDate: now.add(const Duration(days: 5)),
        locationName: 'Mississauga Celebration Square',
        address: '300 City Centre Dr',
        city: 'Mississauga',
        latitude: 43.5886,
        longitude: -79.6444,
        category: ['Cultural', 'Food', 'Community'],
        cost: 'Free',
        url: 'https://mississaugaitalfest.com',
        scope: 'major',
      ),
      Event(
        id: 'brampton-cricket-championship',
        title: 'GTA Community Cricket Finals',
        description: 'Cheer on local clubs competing in the final match of the annual GT20 community cricket championship.',
        startDate: now.add(const Duration(days: 6)),
        endDate: now.add(const Duration(days: 6)),
        locationName: 'CAA Centre Grounds',
        address: '7575 Kennedy Rd S',
        city: 'Brampton',
        latitude: 43.6622,
        longitude: -79.6974,
        category: ['Sports', 'Community'],
        cost: 'Free',
        url: 'https://bramptoncricket.ca',
        scope: 'community',
      ),
      Event(
        id: 'vaughan-food-market',
        title: 'Vaughan Night Food Market',
        description: 'A dynamic outdoor night market showing local vendors, carnival games, and community performances.',
        startDate: now.add(const Duration(days: 8)),
        endDate: now.add(const Duration(days: 9)),
        locationName: 'Vaughan Metropolitan Centre Plaza',
        address: '3150 Highway 7',
        city: 'Vaughan',
        latitude: 43.7942,
        longitude: -79.5268,
        category: ['Food', 'Community'],
        cost: 'Free Entry',
        url: 'https://vaughan.ca',
        scope: 'community',
      ),
      Event(
        id: 'caribana-grand-parade',
        title: 'Toronto Caribbean Carnival Grand Parade',
        description: 'A stunning display of masqueraders, steelpan bands, and Caribbean culture along Lakeshore Blvd.',
        startDate: now.add(const Duration(days: 12)),
        endDate: now.add(const Duration(days: 13)),
        locationName: 'Exhibition Place / Lakeshore',
        address: '100 Princes\' Blvd',
        city: 'Toronto',
        latitude: 43.6332,
        longitude: -79.4186,
        category: ['Cultural', 'Music'],
        cost: '\$20',
        url: 'https://torontocaribbeancarnival.com',
        scope: 'major',
      ),
      Event(
        id: 'coldplay-rogers-centre',
        title: 'Coldplay: Music of the Spheres Tour',
        description: 'International music group Coldplay live in concert performing stadium spectacles at the Rogers Centre.',
        startDate: now.add(const Duration(days: 15)),
        endDate: now.add(const Duration(days: 16)),
        locationName: 'Rogers Centre',
        address: '1 Blue Jays Way',
        city: 'Toronto',
        latitude: 43.6414,
        longitude: -79.3894,
        category: ['Music'],
        cost: '\$120+',
        url: 'https://rogerscentre.com',
        scope: 'major',
      ),
      Event(
        id: 'brampton-farmers-market',
        title: 'Brampton Downtown Farmers Market',
        description: 'Weekly local community market gathering organic produce, home-baked bread, and local makers.',
        startDate: now.add(const Duration(days: 1)),
        endDate: now.add(const Duration(days: 1)),
        locationName: 'Gage Park',
        address: '45 Main St S',
        city: 'Brampton',
        latitude: 43.6853,
        longitude: -79.7595,
        category: ['Food', 'Community'],
        cost: 'Free Entry',
        url: 'https://brampton.ca',
        scope: 'community',
      ),
      Event(
        id: 'mississauga-movies-square',
        title: 'Celebration Square Outdoor Film Screenings',
        description: 'Pack a lawn chair and join local neighbors for a community screening of family-friendly blockbusters.',
        startDate: now.add(const Duration(days: 3)),
        endDate: now.add(const Duration(days: 3)),
        locationName: 'Mississauga Celebration Square',
        address: '300 City Centre Dr',
        city: 'Mississauga',
        latitude: 43.5886,
        longitude: -79.6444,
        category: ['Community', 'Family'],
        cost: 'Free',
        url: 'https://mississauga.ca',
        scope: 'community',
      ),
      Event(
        id: 'markham-youth-cricket',
        title: 'Markham Junior T20 League Openings',
        description: 'Local neighborhood clubs clash for the season-opening matches of the youth community cricket leagues.',
        startDate: now.add(const Duration(days: 5)),
        endDate: now.add(const Duration(days: 5)),
        locationName: 'Milne Dam Conservation Park',
        address: '8251 McCowan Rd',
        city: 'Markham',
        latitude: 43.8640,
        longitude: -79.2780,
        category: ['Sports', 'Community'],
        cost: 'Free',
        url: 'https://markhamcricket.ca',
        scope: 'community',
      ),
      Event(
        id: 'vaughan-charity-run',
        title: 'Vaughan City Hospital 5K Run',
        description: 'Annual local community fundraising run to support healthcare facilities across York Region.',
        startDate: now.add(const Duration(days: 7)),
        endDate: now.add(const Duration(days: 7)),
        locationName: 'Mackenzie Vaughan Hospital grounds',
        address: '3200 Major Mackenzie Dr W',
        city: 'Vaughan',
        latitude: 43.8672,
        longitude: -79.5532,
        category: ['Community', 'Sports'],
        cost: '\$30 registration',
        url: 'https://vaughan5k.ca',
        scope: 'community',
      ),
      Event(
        id: 'oakville-waterfront-concerts',
        title: 'Oakville Waterfront Concert Series',
        description: 'Live community bands perform classical and jazz sets overlooking the Oakville Harbor under the stars.',
        startDate: now.add(const Duration(days: 10)),
        endDate: now.add(const Duration(days: 10)),
        locationName: 'Lakeside Park Bandstand',
        address: '144 Front St',
        city: 'Oakville',
        latitude: 43.4435,
        longitude: -79.6705,
        category: ['Community', 'Music'],
        cost: 'Free',
        url: 'https://oakville.ca',
        scope: 'community',
      ),
      Event(
        id: 'oshawa-peony-festival-2026',
        title: 'Oshawa Peony Festival',
        description: 'Vibrant local floral festival displaying over 300 peony types, garden clinics, crafts, and food stalls.',
        startDate: now.add(const Duration(days: 9)),
        endDate: now.add(const Duration(days: 11)),
        locationName: 'Oshawa Valley Botanical Gardens',
        address: '155 Gladstone Ave',
        city: 'Oshawa',
        latitude: 43.9030,
        longitude: -78.8710,
        category: ['Community', 'Cultural'],
        cost: 'Free',
        url: 'https://oshawa.ca',
        scope: 'community',
      ),
      Event(
        id: 'burlington-sound-of-music-2026',
        title: 'Burlington Sound of Music Festival',
        description: 'Canada\'s largest free waterfront music festival, featuring rock, pop, and country bands in Spencer Smith Park.',
        startDate: now.add(const Duration(days: 14)),
        endDate: now.add(const Duration(days: 17)),
        locationName: 'Spencer Smith Park',
        address: '1400 Lakeshore Rd',
        city: 'Burlington',
        latitude: 43.3220,
        longitude: -79.7990,
        category: ['Music', 'Cultural'],
        cost: 'Free',
        url: 'https://soundofmusic.ca',
        scope: 'major',
      ),
      Event(
        id: 'whitby-ribfest-2026',
        title: 'Whitby Ribfest & Music Festival',
        description: 'Award-winning ribbers, craft beers, midway rides, and live bands gather at Whitby waterfront Victoria Fields.',
        startDate: now.add(const Duration(days: 18)),
        endDate: now.add(const Duration(days: 20)),
        locationName: 'Victoria Fields',
        address: '345 Watson St W',
        city: 'Whitby',
        latitude: 43.8560,
        longitude: -78.9400,
        category: ['Food', 'Music'],
        cost: 'Free Entry',
        url: 'https://whitbyribfest.com',
        scope: 'major',
      ),
    ];
  }

  // Offline mock static registry fallbacks
  Map<String, List<Place>> _getMockFallbackStaticRegistry() {
    return {
      'explore': [
        Place(
          id: 'niagara-falls',
          title: 'Niagara Falls & Clifton Hill',
          description: 'Canada\'s most iconic natural wonder. Marvel at the breathtaking Horseshoe Falls and explore the vibrant Clifton Hill district.',
          address: '6650 Niagara River Pkwy',
          city: 'Niagara Falls',
          latitude: 43.0896,
          longitude: -79.0849,
          category: 'Explore',
          cost: 'Free (Viewing)',
          subCategory: 'Landmarks',
          rank: 1,
        ),
        Place(
          id: 'cn-tower',
          title: 'CN Tower',
          description: 'Defining the Toronto skyline, the 553m CN Tower is Canada\'s premier landmark offering sweeping glass floors and lookouts.',
          address: '290 Bremner Blvd',
          city: 'Toronto',
          latitude: 43.6426,
          longitude: -79.3871,
          category: 'Explore',
          cost: '\$45',
          subCategory: 'Landmarks',
          rank: 2,
        ),
        Place(
          id: 'ripleys-aquarium',
          title: 'Ripley\'s Aquarium of Canada',
          description: 'Walk through underwater viewing tunnels featuring sharks, sawfish, jellyfish, and interactive touch tanks.',
          address: '288 Bremner Blvd',
          city: 'Toronto',
          latitude: 43.6421,
          longitude: -79.3863,
          category: 'Explore',
          cost: '\$44',
          subCategory: 'Landmarks',
          rank: 3,
        ),
        Place(
          id: 'casa-loma',
          title: 'Casa Loma Castle',
          description: 'Explore Toronto\'s majestic gothic revival castle, featuring 98 rooms, secret passages, towers, and beautiful estate gardens.',
          address: '1 Austin Terrace',
          city: 'Toronto',
          latitude: 43.6780,
          longitude: -79.4094,
          category: 'Explore',
          cost: '\$40',
          subCategory: 'Landmarks',
          rank: 4,
        ),
        Place(
          id: 'distillery-district',
          title: 'The Distillery Historic District',
          description: 'A charming pedestrian-only village featuring the largest collection of Victorian-era industrial architecture, art galleries, and cafes.',
          address: '55 Mill St',
          city: 'Toronto',
          latitude: 43.6503,
          longitude: -79.3596,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Landmarks',
          rank: 5,
        ),
        Place(
          id: 'royal-ontario-museum',
          title: 'Royal Ontario Museum (ROM)',
          description: 'Canada\'s largest museum showcasing art, culture, and natural history, wrapped in the iconic futuristic \'Michael Lee-Chin Crystal\' architecture.',
          address: '100 Queens Park',
          city: 'Toronto',
          latitude: 43.6677,
          longitude: -79.3948,
          category: 'Explore',
          cost: '\$23',
          subCategory: 'Landmarks',
          rank: 6,
        ),
        Place(
          id: 'aga-khan-museum',
          title: 'Aga Khan Museum',
          description: 'A masterpiece of modern architecture hosting Islamic art and culture, set within serene parklands and reflecting pools.',
          address: '77 Wynford Dr',
          city: 'Toronto',
          latitude: 43.7250,
          longitude: -79.3320,
          category: 'Explore',
          cost: '\$20',
          subCategory: 'Landmarks',
          rank: 7,
        ),
        Place(
          id: 'art-gallery-of-ontario',
          title: 'Art Gallery of Ontario (AGO)',
          description: 'One of North America\'s most distinguished art museums, featuring a stunning wood-and-glass facade designed by Frank Gehry.',
          address: '317 Dundas St W',
          city: 'Toronto',
          latitude: 43.6536,
          longitude: -79.3925,
          category: 'Explore',
          cost: '\$30',
          subCategory: 'Landmarks',
          rank: 8,
        ),
        Place(
          id: 'toronto-zoo',
          title: 'Toronto Zoo',
          description: 'Explore Canada\'s largest zoo, spanning 710 acres in Scarborough with over 5,000 animals grouped by geographic regions.',
          address: '2000 Meadowvale Rd',
          city: 'Toronto',
          latitude: 43.8201,
          longitude: -79.1829,
          category: 'Explore',
          cost: '\$29',
          subCategory: 'Landmarks',
          rank: 9,
        ),
        Place(
          id: 'mississauga-square',
          title: 'Celebration Square',
          description: 'Mississauga\'s premier public plaza hosting massive community cultural food festivals, concerts, and winter ice skating.',
          address: '300 City Centre Dr',
          city: 'Mississauga',
          latitude: 43.5886,
          longitude: -79.6444,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Landmarks',
          rank: 10,
        ),
        Place(
          id: 'thermea-spa-whitby',
          title: 'Thermea Spa Village',
          description: 'Massive outdoor Scandinavian thermotherapy wellness village featuring thermal baths, saunas, and massage pavilions in Whitby.',
          address: '4015 Cochrane St',
          city: 'Whitby',
          latitude: 43.9100,
          longitude: -78.9600,
          category: 'Explore',
          cost: '\$115',
          subCategory: 'Landmarks',
          rank: 11,
        ),
        Place(
          id: 'parkwood-estate-oshawa',
          title: 'Parkwood Estate National Historic Site',
          description: 'Stunning 55-room heritage grand mansion and architectural formal gardens of auto entrepreneur RS McLaughlin in Oshawa.',
          address: '270 Simcoe St N',
          city: 'Oshawa',
          latitude: 43.9030,
          longitude: -78.8680,
          category: 'Explore',
          cost: '\$15',
          subCategory: 'Landmarks',
          rank: 12,
        ),
        Place(
          id: 'canada-wonderland',
          title: 'Canada\'s Wonderland Day Trip',
          description: 'Canada\'s premier theme park featuring massive coasters like Leviathan, Yukon Striker, and a large water park in Vaughan.',
          address: '1 Canada\'s Wonderland Dr',
          city: 'Vaughan',
          latitude: 43.8430,
          longitude: -79.5390,
          category: 'Explore',
          cost: '\$54',
          subCategory: 'Day Trips',
          rank: 13,
        ),
        Place(
          id: 'toronto-islands-ferry',
          title: 'Toronto Islands Day Trip',
          description: 'Take a short ferry ride to a car-free island paradise featuring sandy beaches, bike rentals, and boardwalks.',
          address: '9 Queens Quay West',
          city: 'Toronto',
          latitude: 43.6401,
          longitude: -79.3780,
          category: 'Explore',
          cost: '\$9 ferry',
          subCategory: 'Day Trips',
          rank: 14,
        ),
        Place(
          id: 'pickering-museum-village',
          title: 'Pickering Museum Day Trip',
          description: 'Step back in time at this living history museum featuring 19 heritage buildings, gardens, and blacksmith shops.',
          address: '2365 Concession Road 6',
          city: 'Pickering',
          latitude: 43.9160,
          longitude: -79.0720,
          category: 'Explore',
          cost: '\$10',
          subCategory: 'Day Trips',
          rank: 15,
        ),
        Place(
          id: 'caledon-badlands-drive',
          title: 'Caledon Badlands 3-Day Trip',
          description: 'Explore the spectacular exposed red-shale hills of Caledon, combined with local farmers markets and hiking trails.',
          address: '1739 Olde Base Line Rd',
          city: 'Caledon',
          latitude: 43.7580,
          longitude: -79.9400,
          category: 'Explore',
          cost: 'Free',
          subCategory: '3-Day Trips',
          rank: 16,
        ),
        Place(
          id: 'niagara-escarpment-tour',
          title: 'Niagara Escarpment 7-Day Road Trip',
          description: 'Grand scenic tour spanning the GTA boundaries, showcasing local wineries, conservation forests, and historic mills.',
          address: 'Halton Hills Drive',
          city: 'Halton Hills',
          latitude: 43.6300,
          longitude: -79.9000,
          category: 'Explore',
          cost: 'Free access',
          subCategory: '7-Day Trips',
          rank: 17,
        ),
        Place(
          id: 'scarborough-bluffs',
          title: 'Scarborough Bluffs Park',
          description: 'Scenic white geological cliffs stretching 15km along the waterfront, offering beach hikes and parks.',
          address: '1 Bluffers Park Rd',
          city: 'Toronto',
          latitude: 43.7032,
          longitude: -79.2274,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Nature Trails',
          rank: 18,
        ),
        Place(
          id: 'port-credit-lighthouse',
          title: 'Port Credit Harbor & Lighthouse',
          description: 'Beautiful waterfront harbor walk featuring boutiques, cafes, and scenic marina lookouts in Mississauga.',
          address: '105 Lakeshore Rd W',
          city: 'Mississauga',
          latitude: 43.5515,
          longitude: -79.5855,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Nature Trails',
          rank: 19,
        ),
        Place(
          id: 'milne-dam-park',
          title: 'Milne Dam Conservation Park',
          description: 'Huge park in Markham containing wetlands, picnic sites, suspension bridge, and forest birdwatching trails.',
          address: '8251 McCowan Rd',
          city: 'Markham',
          latitude: 43.8640,
          longitude: -79.2780,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Nature Trails',
          rank: 20,
        ),
        Place(
          id: 'frenchmans-bay-pickering',
          title: 'Frenchman\'s Bay Waterfront',
          description: 'Nautical village harbor in Pickering featuring boardwalk strolls, yacht club vistas, beaches, and local shops.',
          address: '505 Liverpool Rd',
          city: 'Pickering',
          latitude: 43.8150,
          longitude: -79.0820,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Nature Trails',
          rank: 21,
        ),
        Place(
          id: 'lakeview-park-oshawa',
          title: 'Lakeview Park & Beach',
          description: 'Beautiful mature waterfront park in Oshawa featuring sand beaches, historical museums, and connections to the Waterfront Trail.',
          address: '55 Lakeview Park Ave',
          city: 'Oshawa',
          latitude: 43.8580,
          longitude: -78.8250,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Nature Trails',
          rank: 22,
        ),
        Place(
          id: 'high-park-toronto',
          title: 'High Park Trails & Gardens',
          description: 'Toronto\'s premier municipal park featuring beautiful cherry blossom walks, nature trails, Grenadier Pond, and a zoo.',
          address: '1873 Bloor St W',
          city: 'Toronto',
          latitude: 43.6468,
          longitude: -79.4629,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Nature Trails',
          rank: 23,
        ),
        Place(
          id: 'islamic-foundation-toronto',
          title: 'Islamic Foundation of Toronto',
          description: 'One of the oldest and largest Islamic centers in Canada, featuring a beautiful large domed mosque. Serves daily prayers and holds large Friday (Jummah) congregations. Highly transit accessible.',
          address: '441 Nugget Ave',
          city: 'Toronto',
          latitude: 43.7992,
          longitude: -79.2435,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 30,
        ),
        Place(
          id: 'isna-canada-mosque',
          title: 'ISNA Canada Mosque',
          description: 'A prominent Islamic center in Mississauga offering complete prayer facilities, daily congregations, and community services. Highly welcoming to visitors.',
          address: '2200 South Sheridan Way',
          city: 'Mississauga',
          latitude: 43.5186,
          longitude: -79.6582,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 31,
        ),
        Place(
          id: 'jami-mosque-toronto',
          title: 'Jami Mosque Toronto',
          description: 'A historic mosque located in the west end of Toronto. Originally a church, it is historically the first mosque established in Toronto, offering five daily prayers.',
          address: '56 Boustead Ave',
          city: 'Toronto',
          latitude: 43.6473,
          longitude: -79.4531,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 32,
        ),
        Place(
          id: 'sayeda-khadija-centre',
          title: 'Sayeda Khadija Centre',
          description: 'A vibrant and welcoming Islamic center in Mississauga offering regular spiritual lectures, five daily prayers, and Friday Jummah services.',
          address: '7150 Edwards Blvd',
          city: 'Mississauga',
          latitude: 43.6450,
          longitude: -79.6890,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 33,
        ),
        Place(
          id: 'brampton-islamic-centre',
          title: 'Brampton Islamic Centre',
          description: 'A major mosque serving the Muslim community in Brampton, offering daily prayers, Islamic lectures, and Friday congregations.',
          address: '65 Malta Ave',
          city: 'Brampton',
          latitude: 43.6660,
          longitude: -79.7288,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 34,
        ),
        Place(
          id: 'jaffari-community-centre',
          title: 'Jaffari Community Centre',
          description: 'A massive, state-of-the-art Shia community center and mosque in Thornhill/Vaughan. Includes indoor recreation, library, and spacious prayer halls.',
          address: '9000 Bathurst St',
          city: 'Vaughan',
          latitude: 43.8340,
          longitude: -79.4670,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 35,
        ),
        Place(
          id: 'al-mahdi-islamic-centre',
          title: 'Al-Mahdi Islamic Centre',
          description: 'A local Islamic center in Pickering serving the Muslim community in the Durham region, offering regular prayers and congregation events.',
          address: '2276 Brock Rd',
          city: 'Pickering',
          latitude: 43.8745,
          longitude: -79.0832,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          rank: 36,
        ),
        Place(
          id: 'mosque-jame-abu-bakr-siddique',
          title: 'Jame Abu Bakr Siddique Masjid (SMA)',
          description: 'Scarborough Muslim Association\'s mosque, serving as a major religious, educational, and social hub. Offers daily prayers and large Friday congregations. Google Rating: 4.8★',
          address: '2665 Lawrence Ave E',
          city: 'Toronto',
          latitude: 43.7548,
          longitude: -79.2665,
          category: 'Explore',
          cost: 'Free',
          subCategory: 'Religious Landmarks',
          isManual: true,
          rank: 37,
        ),
      ],
      'food': [
        Place(
          id: 'tandoori-flame',
          title: 'Tandoori Flame',
          description: 'North America\'s largest Indian buffet, located in Brampton, showcasing multiple live tandoor stations and 150+ items. Google Rating: 4.1★',
          address: '8150 Dixie Rd',
          city: 'Brampton',
          latitude: 43.6841,
          longitude: -79.6974,
          category: 'Food',
          cost: '\$30',
          subCategory: 'South Asian',
        ),
        Place(
          id: 'guru-lukshmi',
          title: 'Guru Lukshmi',
          description: 'Renowned Mississauga spot serving exceptionally crispy, traditional South Indian dosas, idlis, and sambar. Google Rating: 4.6★',
          address: '7070 Saint Barbara Blvd',
          city: 'Mississauga',
          latitude: 43.6582,
          longitude: -79.7210,
          category: 'Food',
          cost: '\$15',
          subCategory: 'South Asian',
        ),
        Place(
          id: 'lahore-tikka-house',
          title: 'Lahore Tikka House',
          description: 'A bustling East-end cultural landmark serving authentic tandoori sizzlers, seekh kababs, and traditional kulfi. Google Rating: 4.0★',
          address: '1365 Gerrard St E',
          city: 'Toronto',
          latitude: 43.6720,
          longitude: -79.3225,
          category: 'Food',
          cost: '\$22',
          subCategory: 'South Asian',
        ),
        Place(
          id: 'karahi-point-finch',
          title: 'Karahi Point',
          description: 'Renowned for its Lahore-style sizzling chicken and goat karahis cooked in fresh ginger, garlic, and spices. Google Rating: 4.3★',
          address: '2201 Finch Ave W',
          city: 'Toronto',
          latitude: 43.7542,
          longitude: -79.5447,
          category: 'Food',
          cost: '\$22',
          subCategory: 'South Asian',
        ),
        Place(
          id: 'ghoroaa-prime',
          title: 'Ghoroaa Prime Restaurant',
          description: 'Legendary Danforth venue serving authentic Bangladeshi kacchi biryani, bhuna khichuri, and traditional fish curries. Google Rating: 4.2★',
          address: '3010 Danforth Ave',
          city: 'Toronto',
          latitude: 43.6908,
          longitude: -79.2882,
          category: 'Food',
          cost: '\$15',
          subCategory: 'Bangladeshi',
        ),
        Place(
          id: 'premium-sweets-scarborough',
          title: 'Premium Sweets & Restaurant',
          description: 'Famous upscale Bangladeshi dining spot serving authentic regional curries, singaras, and premium traditional mishti (sweets). Google Rating: 4.1★',
          address: '1961 Lawrence Ave E',
          city: 'Toronto',
          latitude: 43.7431,
          longitude: -79.2942,
          category: 'Food',
          cost: '\$20',
          subCategory: 'Bangladeshi',
        ),
        Place(
          id: 'sultans-dine-danforth',
          title: 'Sultans Dine',
          description: 'Renowned Bangladeshi venue famous for its rich and aromatic mutton kacchi biryani, chicken roast, and traditional borhani. Google Rating: 4.1★',
          address: '2962 Danforth Ave',
          city: 'Toronto',
          latitude: 43.6902,
          longitude: -79.2908,
          category: 'Food',
          cost: '\$16',
          subCategory: 'Bangladeshi',
        ),
        Place(
          id: 'pai-thai-toronto',
          title: 'Pai Northern Thai Kitchen',
          description: 'Award-winning, incredibly popular downtown restaurant serving authentic Northern Thai curries, pad thai, and street food. Google Rating: 4.6★',
          address: '18 Duncan St',
          city: 'Toronto',
          latitude: 43.6479,
          longitude: -79.3887,
          category: 'Food',
          cost: '\$25',
          subCategory: 'East Asian',
        ),
        Place(
          id: 'congee-queen-markham',
          title: 'Congee Queen',
          description: 'Popular spot serving premium Chinese congee, Cantonese noodles, duck dishes, and spicy General Tao chicken. Google Rating: 4.3★',
          address: '2900 Steeles Ave E',
          city: 'Markham',
          latitude: 43.8120,
          longitude: -79.3520,
          category: 'Food',
          cost: '\$18',
          subCategory: 'East Asian',
        ),
        Place(
          id: 'spoon-and-fork',
          title: 'Spoon & Fork',
          description: 'Vibrant all-you-can-taste Japanese sushi, dim sum, and Thai cuisine featuring digital ordering tables in Vaughan. Google Rating: 4.2★',
          address: '1300 Portage Pkwy',
          city: 'Vaughan',
          latitude: 43.7932,
          longitude: -79.5290,
          category: 'Food',
          cost: '\$38',
          subCategory: 'East Asian',
        ),
        Place(
          id: 'sansotei-ramen-dundas',
          title: 'Sansotei Ramen',
          description: 'Exceptionally popular Japanese noodle house famous for its rich, creamy tonkotsu pork bone broth and fresh thick ramen noodles. Google Rating: 4.5★',
          address: '179 Dundas St W',
          city: 'Toronto',
          latitude: 43.6548,
          longitude: -79.3858,
          category: 'Food',
          cost: '\$16',
          subCategory: 'East Asian',
        ),
        Place(
          id: 'paramount-mississauga',
          title: 'Paramount Fine Foods',
          description: 'Popular Halal venue serving freshly baked pita bread, chicken shawarma wraps, and traditional Middle Eastern charcoal grills. Google Rating: 4.1★',
          address: '1290 Eglinton Ave E',
          city: 'Mississauga',
          latitude: 43.6210,
          longitude: -79.6540,
          category: 'Food',
          cost: '\$20',
          subCategory: 'Halal District',
        ),
        Place(
          id: 'tabule-midtown',
          title: 'Tabule Lebanese Restaurant',
          description: 'Highly rated, chic restaurant serving premium Halal-friendly Lebanese cuisine, outstanding hummus, and skewered meats. Google Rating: 4.6★',
          address: '2009 Yonge St',
          city: 'Toronto',
          latitude: 43.6997,
          longitude: -79.3973,
          category: 'Food',
          cost: '\$25',
          subCategory: 'Halal District',
        ),
        Place(
          id: 'roman-zaman-mississauga',
          title: 'Roman Zaman',
          description: 'Authentic Syrian restaurant featuring traditional Middle Eastern decor, famous for cherry kababs, mixed grills, and fresh hot bread. Google Rating: 4.3★',
          address: '325 Central Pkwy W',
          city: 'Mississauga',
          latitude: 43.5795,
          longitude: -79.6455,
          category: 'Food',
          cost: '\$24',
          subCategory: 'Halal District',
        ),
        Place(
          id: 'terroni-queen-west',
          title: 'Terroni Italian Restaurant',
          description: 'Iconic, bustling Queen West restaurant serving thin-crust Southern Italian wood-fired pizzas and fresh handmade pastas. Google Rating: 4.3★',
          address: '720 Queen St W',
          city: 'Toronto',
          latitude: 43.6462,
          longitude: -79.4095,
          category: 'Food',
          cost: '\$30',
          subCategory: 'European',
        ),
        Place(
          id: 'scaramouche-restaurant',
          title: 'Scaramouche upscale French/European',
          description: 'Sophisticated upscale French-European fine dining known for its outstanding coconut cream pie and panoramic skyline views. Google Rating: 4.7★',
          address: '1 Benvenuto Pl',
          city: 'Toronto',
          latitude: 43.6814,
          longitude: -79.4005,
          category: 'Food',
          cost: '\$75',
          subCategory: 'European',
        ),
        Place(
          id: 'gusto-101-toronto',
          title: 'Gusto 101',
          description: 'Trendy Southern Italian trattoria serving freshly tossed pasta, wood-fired pizza, and house wines on a retractable rooftop patio. Google Rating: 4.4★',
          address: '101 Portland St',
          city: 'Toronto',
          latitude: 43.6450,
          longitude: -79.4026,
          category: 'Food',
          cost: '\$25',
          subCategory: 'European',
        ),
        Place(
          id: 'el-catrin-distillery',
          title: 'El Catrin Destileria',
          description: 'Lively Mexican venue in Toronto\'s historic Distillery District, serving premium mezcal cocktails and gourmet street tacos on a giant heated patio. Google Rating: 4.3★',
          address: '18 Tank House Lane',
          city: 'Toronto',
          latitude: 43.6503,
          longitude: -79.3596,
          category: 'Food',
          cost: '\$28',
          subCategory: 'Mexican',
        ),
        Place(
          id: 'la-carnita-downtown',
          title: 'La Carnita Street Tacos',
          description: 'Vibrant street-art-themed spot serving gourmet tacos, freshly fried churros, and premium craft margaritas. Google Rating: 4.2★',
          address: '104 John St',
          city: 'Toronto',
          latitude: 43.6469,
          longitude: -79.3907,
          category: 'Food',
          cost: '\$22',
          subCategory: 'Mexican',
        ),
        Place(
          id: 'campechano-adelaide',
          title: 'Campechano Taqueria',
          description: 'Highly regarded, cozy Mexican spot serving authentic street-style steak, pork, and fish tacos on fresh house-pressed corn tortillas. Google Rating: 4.5★',
          address: '504 Adelaide St W',
          city: 'Toronto',
          latitude: 43.6453,
          longitude: -79.4013,
          category: 'Food',
          cost: '\$18',
          subCategory: 'Mexican',
        ),
        Place(
          id: 'amsterdam-brewhouse',
          title: 'Amsterdam BrewHouse Patio',
          description: 'Massive lakeside craft brewery patio on the Toronto waterfront, serving local craft beers, pub burgers, and wood-fired pizzas. Google Rating: 4.4★',
          address: '245 Queens Quay W',
          city: 'Toronto',
          latitude: 43.6385,
          longitude: -79.3845,
          category: 'Food',
          cost: '\$20',
          subCategory: 'Pubs & Patios',
        ),
        Place(
          id: 'port-restaurant-pickering',
          title: 'Port Restaurant & Patio',
          description: 'Chic waterfront restaurant overlooking Frenchman\'s Bay in Pickering, serving fresh seafood, local draft taps, and cocktails. Google Rating: 4.4★',
          address: '1289 Wharf St',
          city: 'Pickering',
          latitude: 43.8155,
          longitude: -79.0825,
          category: 'Food',
          cost: '\$32',
          subCategory: 'Pubs & Patios',
        ),
        Place(
          id: 'son-of-a-peach-burlington',
          title: 'Son of a Peach Pizzeria',
          description: 'Trendy Burlington spot serving premium gourmet wood-fired pizzas, local craft beers, and covered garden patio tables. Google Rating: 4.5★',
          address: '2049 Pine St',
          city: 'Burlington',
          latitude: 43.3250,
          longitude: -79.7995,
          category: 'Food',
          cost: '\$18',
          subCategory: 'Pubs & Patios',
        ),
      ],
      'stay': [
        Place(
          id: 'fairmont-royal-york',
          title: 'Fairmont Royal York',
          description: 'A legendary, landmark luxury hotel located directly opposite Union Station. Directly connected to the indoor PATH network and Union Station transit hub. Google Rating: 4.5★',
          address: '100 Front St W',
          city: 'Toronto',
          latitude: 43.6457,
          longitude: -79.3815,
          category: 'Stay',
          cost: '\$350',
          subCategory: 'Premium',
        ),
        Place(
          id: 'ritz-carlton-toronto',
          title: 'The Ritz-Carlton Toronto',
          description: 'Luxury hotel overlooking Lake Ontario, featuring a premium Spa My Blend by Clarins, an indoor saltwater pool, and Italian dining. Google Rating: 4.6★',
          address: '181 Wellington St W',
          city: 'Toronto',
          latitude: 43.6450,
          longitude: -79.3870,
          category: 'Stay',
          cost: '\$550',
          subCategory: 'Premium',
        ),
        Place(
          id: 'pickering-casino-resort',
          title: 'Pickering Casino Resort Hotel',
          description: 'Premium modern casino resort featuring a heated indoor pool, live concert theatre, multiple dining outlets, and gaming. Google Rating: 4.2★',
          address: '888 Durham Live Ave',
          city: 'Pickering',
          latitude: 43.8290,
          longitude: -79.0340,
          category: 'Stay',
          cost: '\$220',
          subCategory: 'Premium',
        ),
        Place(
          id: 'four-seasons-toronto',
          title: 'Four Seasons Hotel Toronto',
          description: 'Sophisticated luxury hotel in Yorkville featuring an indoor swimming pool, a full-service spa, and French dining by Daniel Boulud. Google Rating: 4.7★',
          address: '60 Yorkville Ave',
          city: 'Toronto',
          latitude: 43.6721,
          longitude: -79.3904,
          category: 'Stay',
          cost: '\$650',
          subCategory: 'Premium',
        ),
        Place(
          id: 'chelsea-hotel',
          title: 'Chelsea Hotel Toronto',
          description: 'Spacious family hotel in the heart of downtown Toronto featuring a heated indoor family pool with a corkscrew water slide. Google Rating: 4.0★',
          address: '33 Gerrard St W',
          city: 'Toronto',
          latitude: 43.6591,
          longitude: -79.3831,
          category: 'Stay',
          cost: '\$190',
          subCategory: 'Moderate',
        ),
        Place(
          id: 'sheraton-gateway-yyz',
          title: 'Sheraton Gateway YYZ',
          description: 'Premium airport hotel directly connected to YYZ Terminal 3 via climate-controlled walkway, featuring an indoor pool and fitness centre. Google Rating: 4.2★',
          address: 'Toronto Pearson International Airport Terminal 3',
          city: 'Mississauga',
          latitude: 43.6818,
          longitude: -79.6125,
          category: 'Stay',
          cost: '\$280',
          subCategory: 'Moderate',
        ),
        Place(
          id: 'aloft-vaughan-mills',
          title: 'Aloft Vaughan Mills',
          description: 'Modern trendy hotel featuring a lively Re:mix lounge, indoor pool, and quick access to Vaughan Mills shopping mall. Google Rating: 4.2★',
          address: '151 Bass Pro Mills Dr',
          city: 'Vaughan',
          latitude: 43.7960,
          longitude: -79.5385,
          category: 'Stay',
          cost: '\$180',
          subCategory: 'Moderate',
        ),
        Place(
          id: 'waterfront-hotel-burlington',
          title: 'Waterfront Hotel Downtown Burlington',
          description: 'Chic modern hotel situated directly on Lake Ontario shores in Spencer Smith Park, overlooking the Burlington Pier. Google Rating: 4.2★',
          address: '2020 Lakeshore Rd',
          city: 'Burlington',
          latitude: 43.3210,
          longitude: -79.7980,
          category: 'Stay',
          cost: '\$195',
          subCategory: 'Moderate',
        ),
        Place(
          id: 'hilton-garden-inn-brampton',
          title: 'Hilton Garden Inn Toronto/Brampton',
          description: 'Featuring modern rooms, an indoor pool, on-site restaurant, and proximity to Brampton\'s corporate parks. Google Rating: 4.1★',
          address: '2648 Steeles Ave E',
          city: 'Brampton',
          latitude: 43.7381,
          longitude: -79.6974,
          category: 'Stay',
          cost: '\$170',
          subCategory: 'Moderate',
        ),
        Place(
          id: 'hi-toronto-hostel',
          title: 'HI Toronto Hostel',
          description: 'A highly social budget option offering shared dorm rooms and guided city walks in downtown Toronto. Google Rating: 4.0★',
          address: '76 Church St',
          city: 'Toronto',
          latitude: 43.6502,
          longitude: -79.3745,
          category: 'Stay',
          cost: '\$65',
          subCategory: 'Budget',
        ),
        Place(
          id: 'super-8-brampton',
          title: 'Super 8 by Wyndham Brampton',
          description: 'Simple budget motel offering free breakfast, pool access, and quick transit links to central GTA highways. Google Rating: 3.8★',
          address: '30 Clark Blvd',
          city: 'Brampton',
          latitude: 43.6930,
          longitude: -79.7280,
          category: 'Stay',
          cost: '\$115',
          subCategory: 'Budget',
        ),
        Place(
          id: 'days-inn-toronto-east-lakeview',
          title: 'Days Inn by Wyndham Toronto East Lakeview',
          description: 'Convenient budget motel offering free parking, breakfast, and easy access to Toronto\'s lakefront boardwalk. Google Rating: 3.7★',
          address: '2151 Kingston Rd',
          city: 'Toronto',
          latitude: 43.6982,
          longitude: -79.2554,
          category: 'Stay',
          cost: '\$110',
          subCategory: 'Budget',
        ),
        Place(
          id: 'monte-carlo-inn-airport-suites',
          title: 'Monte Carlo Inn Airport Suites',
          description: 'Affordable comfort suites near YYZ Pearson Airport, offering complimentary breakfast and airport shuttles. Google Rating: 3.9★',
          address: '7035 Edwards Blvd',
          city: 'Mississauga',
          latitude: 43.6492,
          longitude: -79.6890,
          category: 'Stay',
          cost: '\$125',
          subCategory: 'Budget',
        ),
      ],
    };
  }
}
