import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../services/location_service.dart';
import '../services/weather_service.dart';
import '../theme/app_theme.dart';

class EssentialLocation {
  final String id;
  final String title;
  final String brand;
  final String address;
  final String city;
  final double latitude;
  final double longitude;
  final String category; // 'medicine', 'grocery', 'shopping'
  final String phone;

  EssentialLocation({
    required this.id,
    required this.title,
    required this.brand,
    required this.address,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.category,
    required this.phone,
  });
}

class EssentialsScreen extends StatefulWidget {
  const EssentialsScreen({super.key});

  @override
  State<EssentialsScreen> createState() => _EssentialsScreenState();
}

class _EssentialsScreenState extends State<EssentialsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final LocationService _locationService = LocationService();
  Position? _currentPosition;
  double _userHeading = 0.0; // Simulated user heading in degrees (can be rotated manually)
  String _searchQuery = '';
  bool _sortByProximity = false;
  LocationPermission? _permissionStatus;
  StreamSubscription<CompassEvent>? _compassSubscription;
  double? _deviceHeading;
  bool _wasNorthAligned = false;
  bool _wasQiblaAligned = false;

  // Medicine Sub-tab State (0: Map View, 1: List View)
  int _medicineSubTabIndex = 0;
  EssentialLocation? _selectedPharmacyOnMap;
  List<EssentialLocation> _dynamicPharmacies = [];
  bool _isLoadingDynamicPharmacies = false;

  // Grocery Sub-tab State (0: Map View, 1: List View)
  int _grocerySubTabIndex = 0;
  EssentialLocation? _selectedGroceryOnMap;
  List<EssentialLocation> _dynamicGroceries = [];
  bool _isLoadingDynamicGroceries = false;

  // Malls & Superstores Sub-tab State (0: Map View, 1: List View)
  int _shoppingSubTabIndex = 0;
  EssentialLocation? _selectedShoppingOnMap;
  List<EssentialLocation> _dynamicShopping = [];
  bool _isLoadingDynamicShopping = false;

  BitmapDescriptor? _customUserLocationIcon;
  static const String _googleApiKey = 'AIzaSyDrCOekREYG9lNMlatePLQvOq-5sYghCm8';

  // Baseline GTA data lists
  final List<EssentialLocation> _locations = [
    // --- MEDICINE / PHARMACIES ---
    EssentialLocation(
      id: 'shoppers-univ-24h',
      title: 'Shoppers Drug Mart (24-Hour)',
      brand: 'Shoppers Drug Mart',
      address: '700 University Ave',
      city: 'Toronto',
      latitude: 43.6601,
      longitude: -79.3905,
      category: 'medicine',
      phone: '+1 416-597-2224',
    ),
    EssentialLocation(
      id: 'shoppers-yonge-24h',
      title: 'Shoppers Drug Mart (24-Hour)',
      brand: 'Shoppers Drug Mart',
      address: '2500 Yonge St',
      city: 'Toronto',
      latitude: 43.7126,
      longitude: -79.3995,
      category: 'medicine',
      phone: '+1 416-484-8844',
    ),
    EssentialLocation(
      id: 'shoppers-sq1',
      title: 'Shoppers Drug Mart - Square One',
      brand: 'Shoppers Drug Mart',
      address: '100 City Centre Dr',
      city: 'Mississauga',
      latitude: 43.5932,
      longitude: -79.6425,
      category: 'medicine',
      phone: '+1 905-270-1234',
    ),
    EssentialLocation(
      id: 'rexall-brampton-hospital',
      title: 'Rexall Pharmacy - Brampton Civic',
      brand: 'Rexall',
      address: '2100 Bovaird Dr E',
      city: 'Brampton',
      latitude: 43.7431,
      longitude: -79.7225,
      category: 'medicine',
      phone: '+1 905-793-1111',
    ),
    EssentialLocation(
      id: 'shoppers-vaughan-mills',
      title: 'Shoppers Drug Mart - Vaughan Mills',
      brand: 'Shoppers Drug Mart',
      address: '1 Caldari Rd',
      city: 'Vaughan',
      latitude: 43.8260,
      longitude: -79.5385,
      category: 'medicine',
      phone: '+1 905-761-1234',
    ),
    EssentialLocation(
      id: 'rexall-burlington-mall',
      title: 'Rexall Pharmacy - Burlington Centre',
      brand: 'Rexall',
      address: '777 Guelph Line',
      city: 'Burlington',
      latitude: 43.3421,
      longitude: -79.7905,
      category: 'medicine',
      phone: '+1 905-637-2222',
    ),
    EssentialLocation(
      id: 'shoppers-pickering-tc',
      title: 'Shoppers Drug Mart - Pickering TC',
      brand: 'Shoppers Drug Mart',
      address: '1355 Kingston Rd',
      city: 'Pickering',
      latitude: 43.8378,
      longitude: -79.0862,
      category: 'medicine',
      phone: '+1 905-839-2222',
    ),
    EssentialLocation(
      id: 'shoppers-oshawa-centre',
      title: 'Shoppers Drug Mart - Oshawa Centre',
      brand: 'Shoppers Drug Mart',
      address: '419 King St W',
      city: 'Oshawa',
      latitude: 43.8931,
      longitude: -78.8825,
      category: 'medicine',
      phone: '+1 905-576-1212',
    ),
    EssentialLocation(
      id: 'oakville-hospital-pharmacy',
      title: 'Oakville Trafalgar Memorial Hospital Pharmacy',
      brand: 'Rexall / Hospital',
      address: '3001 Hospital Gate',
      city: 'Oakville',
      latitude: 43.4325,
      longitude: -79.7562,
      category: 'medicine',
      phone: '+1 905-845-2571',
    ),

    // --- GROCERIES ---
    EssentialLocation(
      id: 'grocer-iqbal-foods',
      title: 'Iqbal Halal Foods',
      brand: 'Iqbal Halal Foods',
      address: '2 Thorncliffe Park Dr',
      city: 'Toronto',
      latitude: 43.7042,
      longitude: -79.3458,
      category: 'grocery',
      phone: '+1 416-467-1111',
    ),
    EssentialLocation(
      id: 'grocer-freshco-mississauga',
      title: 'FreshCo - Erin Mills',
      brand: 'FreshCo',
      address: '3200 Erin Mills Pkwy',
      city: 'Mississauga',
      latitude: 43.5412,
      longitude: -79.6821,
      category: 'grocery',
      phone: '+1 905-820-2222',
    ),
    EssentialLocation(
      id: 'grocer-ample-markham',
      title: 'Ample Food Market (Halal)',
      brand: 'Ample Food Market',
      address: '9418 Markham Rd',
      city: 'Markham',
      latitude: 43.8965,
      longitude: -79.2635,
      category: 'grocery',
      phone: '+1 905-201-1112',
    ),
    EssentialLocation(
      id: 'grocer-nofrills-ny',
      title: 'No Frills - Ellerslie',
      brand: 'No Frills',
      address: '85 Ellerslie Ave',
      city: 'North York',
      latitude: 43.7681,
      longitude: -79.4162,
      category: 'grocery',
      phone: '+1 416-222-3333',
    ),
    EssentialLocation(
      id: 'grocer-metro-vaughan',
      title: 'Metro Vaughan',
      brand: 'Metro',
      address: '150 Corelli Blvd',
      city: 'Vaughan',
      latitude: 43.8115,
      longitude: -79.4532,
      category: 'grocery',
      phone: '+1 905-811-1234',
    ),
    EssentialLocation(
      id: 'grocer-fortinos-brampton',
      title: 'Fortinos Brampton Central',
      brand: 'Fortinos',
      address: '35 Worthington Ave',
      city: 'Brampton',
      latitude: 43.6825,
      longitude: -79.7912,
      category: 'grocery',
      phone: '+1 905-495-2222',
    ),
    EssentialLocation(
      id: 'grocer-freshco-burlington',
      title: 'FreshCo Burlington Central',
      brand: 'FreshCo',
      address: '400 Central Pkwy W',
      city: 'Burlington',
      latitude: 43.3325,
      longitude: -79.8052,
      category: 'grocery',
      phone: '+1 905-634-1111',
    ),
    EssentialLocation(
      id: 'grocer-bluesky-pickering',
      title: 'Blue Sky Supermarket',
      brand: 'Blue Sky Supermarket',
      address: '1805 Pickering Pkwy',
      city: 'Pickering',
      latitude: 43.8422,
      longitude: -79.0621,
      category: 'grocery',
      phone: '+1 905-420-1111',
    ),
    EssentialLocation(
      id: 'grocer-nofrills-oshawa',
      title: 'No Frills Oshawa East',
      brand: 'No Frills',
      address: '1812 King St E',
      city: 'Oshawa',
      latitude: 43.9052,
      longitude: -78.8152,
      category: 'grocery',
      phone: '+1 905-579-2222',
    ),

    // --- SHOPPING MALLS & CHAINS ---
    EssentialLocation(
      id: 'mall-eaton-centre',
      title: 'CF Toronto Eaton Centre',
      brand: 'Cadillac Fairview',
      address: '220 Yonge St',
      city: 'Toronto',
      latitude: 43.6544,
      longitude: -79.3807,
      category: 'shopping',
      phone: '+1 416-598-8560',
    ),
    EssentialLocation(
      id: 'mall-yorkdale',
      title: 'Yorkdale Shopping Centre',
      brand: 'Oxford Properties',
      address: '3401 Dufferin St',
      city: 'Toronto',
      latitude: 43.7254,
      longitude: -79.4526,
      category: 'shopping',
      phone: '+1 416-789-3261',
    ),
    EssentialLocation(
      id: 'mall-stc',
      title: 'Scarborough Town Centre (STC)',
      brand: 'Oxford Properties',
      address: '300 Borough Dr',
      city: 'Toronto',
      latitude: 43.7752,
      longitude: -79.2576,
      category: 'shopping',
      phone: '+1 416-296-0296',
    ),
    EssentialLocation(
      id: 'mall-fairview',
      title: 'CF Fairview Mall',
      brand: 'Cadillac Fairview',
      address: '1800 Sheppard Ave E',
      city: 'Toronto',
      latitude: 43.7778,
      longitude: -79.3444,
      category: 'shopping',
      phone: '+1 416-491-0151',
    ),
    EssentialLocation(
      id: 'mall-square-one',
      title: 'Square One Shopping Centre',
      brand: 'Oxford Properties',
      address: '100 City Centre Dr',
      city: 'Mississauga',
      latitude: 43.5932,
      longitude: -79.6425,
      category: 'shopping',
      phone: '+1 905-270-7777',
    ),
    EssentialLocation(
      id: 'chain-costco-mississauga',
      title: 'Costco Wholesale Mississauga',
      brand: 'Costco',
      address: '1560 Dundas St East',
      city: 'Mississauga',
      latitude: 43.6062,
      longitude: -79.6025,
      category: 'shopping',
      phone: '+1 905-896-1212',
    ),
    EssentialLocation(
      id: 'mall-bramalea',
      title: 'Bramalea City Centre',
      brand: 'Morguard',
      address: '25 Peel Centre Dr',
      city: 'Brampton',
      latitude: 43.7152,
      longitude: -79.7225,
      category: 'shopping',
      phone: '+1 905-793-4682',
    ),
    EssentialLocation(
      id: 'mall-vaughan-mills',
      title: 'Vaughan Mills Mall',
      brand: 'Ivanhoé Cambridge',
      address: '1 Caldari Rd',
      city: 'Vaughan',
      latitude: 43.8260,
      longitude: -79.5385,
      category: 'shopping',
      phone: '+1 905-879-2110',
    ),
    EssentialLocation(
      id: 'mall-mapleview',
      title: 'Mapleview Shopping Centre',
      brand: 'Ivanhoé Cambridge',
      address: '900 Maple Ave',
      city: 'Burlington',
      latitude: 43.3321,
      longitude: -79.8105,
      category: 'shopping',
      phone: '+1 905-681-2900',
    ),
    EssentialLocation(
      id: 'mall-pickering-tc',
      title: 'Pickering Town Centre',
      brand: 'OPGI',
      address: '1355 Kingston Rd',
      city: 'Pickering',
      latitude: 43.8378,
      longitude: -79.0862,
      category: 'shopping',
      phone: '+1 905-831-6066',
    ),
    EssentialLocation(
      id: 'mall-oshawa-centre',
      title: 'Oshawa Centre',
      brand: 'Ivanhoé Cambridge',
      address: '419 King St W',
      city: 'Oshawa',
      latitude: 43.8931,
      longitude: -78.8825,
      category: 'shopping',
      phone: '+1 905-686-6466',
    ),
  ];

  // Emergency contact list
  final List<Map<String, String>> _emergencyContacts = [
    {
      'title': 'Emergency services',
      'subtitle': 'Immediate police, fire, or medical dispatch',
      'number': '911',
      'icon': 'emergency_share',
      'type': 'critical',
    },
    {
      'title': 'Health Connect Ontario (Telehealth)',
      'subtitle': '24/7 access to free professional medical advice',
      'number': '811',
      'icon': 'health_safety',
      'type': 'support',
    },
    {
      'title': 'Ontario Poison Centre',
      'subtitle': 'Poison ingestion advice and critical responses',
      'number': '+1 800-268-9017',
      'icon': 'medical_services',
      'type': 'critical',
    },
    {
      'title': 'Toronto Police Non-Emergency',
      'subtitle': 'To report incidents in Toronto where threat is not immediate',
      'number': '+1 416-808-2222',
      'icon': 'local_police',
      'type': 'support',
    },
    {
      'title': 'Peel Regional Police Non-Emergency',
      'subtitle': 'Non-emergencies in Mississauga and Brampton',
      'number': '+1 905-453-3311',
      'icon': 'local_police',
      'type': 'support',
    },
    {
      'title': 'York Regional Police Non-Emergency',
      'subtitle': 'Non-emergencies in Vaughan, Markham, and Richmond Hill',
      'number': '+1 866-876-5423',
      'icon': 'local_police',
      'type': 'support',
    },
    {
      'title': 'Community Resources & Information',
      'subtitle': 'Free local government community resources database',
      'number': '211',
      'icon': 'info',
      'type': 'support',
    },
    {
      'title': 'City Services (Toronto/GTA)',
      'subtitle': 'For municipal queries, road reports, and service disruptions',
      'number': '311',
      'icon': 'location_city',
      'type': 'support',
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {}); // Force rebuild when tab changes to refresh search/proximity switch display
      }
    });
    _resolveLocation();
    _initCompass();
    _initUserLocationIcon();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _compassSubscription?.cancel();
    super.dispose();
  }

  void _initCompass() {
    try {
      _compassSubscription = FlutterCompass.events?.listen((CompassEvent event) {
        if (mounted) {
          setState(() {
            _deviceHeading = event.heading;
          });
        }
      });
    } catch (e) {
      debugPrint("Compass sensor error: $e");
    }
  }

  // Paint large, highly-visible custom blue location pulse icon with white navigation arrow for user GPS position
  Future<void> _initUserLocationIcon() async {
    try {
      final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(pictureRecorder);
      const double size = 150.0; // Large 150x150 resolution for maximum visibility

      // 1. Large translucent glowing pulse halo
      final Paint auraPaint = Paint()
        ..color = const Color(0x55007AFF)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(const Offset(size / 2, size / 2), 68.0, auraPaint);

      // 2. Bold white outer border ring
      final Paint whiteRingPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      canvas.drawCircle(const Offset(size / 2, size / 2), 46.0, whiteRingPaint);

      // 3. Vibrant Apple Blue Core Circle
      final Paint blueCorePaint = Paint()
        ..color = const Color(0xFF007AFF)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(const Offset(size / 2, size / 2), 36.0, blueCorePaint);

      // 4. Center white location navigation arrow symbol (heading pointer)
      final Path arrowPath = Path();
      const double centerX = size / 2;
      const double centerY = size / 2;
      arrowPath.moveTo(centerX, centerY - 18.0); // Top tip
      arrowPath.lineTo(centerX + 12.0, centerY + 14.0); // Bottom right
      arrowPath.lineTo(centerX, centerY + 8.0); // Inner notch
      arrowPath.lineTo(centerX - 12.0, centerY + 14.0); // Bottom left
      arrowPath.close();

      final Paint arrowPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      canvas.drawPath(arrowPath, arrowPaint);

      final ui.Image image = await pictureRecorder.endRecording().toImage(size.toInt(), size.toInt());
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null && mounted) {
        setState(() {
          _customUserLocationIcon = BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
        });
      }
    } catch (e) {
      debugPrint('Error creating custom user location icon: $e');
    }
  }

  Future<void> _resolveLocation() async {
    final status = await Geolocator.checkPermission();
    final pos = await _locationService.getCurrentLocation();
    if (mounted) {
      setState(() {
        _permissionStatus = status;
        _currentPosition = pos;
      });
      _fetchDynamicPharmacies(pos.latitude, pos.longitude);
      _fetchDynamicGroceries(pos.latitude, pos.longitude);
      _fetchDynamicShopping(pos.latitude, pos.longitude);
    }
  }

  // Fetch real-time live pharmacy locations surrounding user GPS via Google Places API (Multi-Keyword Fusion)
  Future<void> _fetchDynamicPharmacies(double lat, double lng) async {
    if (_isLoadingDynamicPharmacies) return;
    setState(() {
      _isLoadingDynamicPharmacies = true;
    });

    final List<String> urls = [
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&type=pharmacy&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&keyword=Shoppers+Drug+Mart&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&keyword=Rexall+pharmacy&key=$_googleApiKey',
    ];

    final Map<String, EssentialLocation> uniqueMap = {};

    try {
      for (final urlStr in urls) {
        final url = Uri.parse(urlStr);
        final response = await http.get(url);
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['status'] == 'OK' && data['results'] != null) {
            final List results = data['results'];
            for (final place in results) {
              final String placeId = place['place_id'] ?? '';
              if (placeId.isNotEmpty && !uniqueMap.containsKey(placeId)) {
                final loc = place['geometry']['location'];
                final String name = place['name'] ?? 'Pharmacy';
                final String address = place['vicinity'] ?? place['formatted_address'] ?? 'Nearby Pharmacy';

                String brand = 'Pharmacy';
                final nameLower = name.toLowerCase();
                if (nameLower.contains('shoppers')) {
                  brand = 'Shoppers Drug Mart';
                } else if (nameLower.contains('rexall')) {
                  brand = 'Rexall';
                } else if (nameLower.contains('guardian')) {
                  brand = 'Guardian Pharmacy';
                } else if (nameLower.contains('walmart')) {
                  brand = 'Walmart Pharmacy';
                } else if (nameLower.contains('costco')) {
                  brand = 'Costco Pharmacy';
                } else if (nameLower.contains('ida') || nameLower.contains('i.d.a')) {
                  brand = 'I.D.A. Pharmacy';
                } else if (nameLower.contains('remedysrx')) {
                  brand = 'Remedy\'sRx';
                } else if (nameLower.contains('pharma')) {
                  brand = 'Pharma Choice';
                }

                final String city = address.contains(',') ? address.split(',').last.trim() : 'GTA';
                final double plat = (loc['lat'] as num).toDouble();
                final double plng = (loc['lng'] as num).toDouble();

                uniqueMap[placeId] = EssentialLocation(
                  id: placeId,
                  title: name,
                  brand: brand,
                  address: address,
                  city: city,
                  latitude: plat,
                  longitude: plng,
                  category: 'medicine',
                  phone: '+1 416-555-0199',
                );
              }
            }
          }
        }
      }

      final List<EssentialLocation> fetched = uniqueMap.values.toList();
      // Sort strictly by distance from user lat/lng
      fetched.sort((a, b) {
        final distA = _locationService.calculateDistance(lat, lng, a.latitude, a.longitude);
        final distB = _locationService.calculateDistance(lat, lng, b.latitude, b.longitude);
        return distA.compareTo(distB);
      });

      if (mounted && fetched.isNotEmpty) {
        setState(() {
          _dynamicPharmacies = fetched;
          _selectedPharmacyOnMap = fetched.first;
        });
      }
    } catch (e) {
      debugPrint('Error fetching Google Places pharmacies: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingDynamicPharmacies = false;
        });
      }
    }
  }

  // Get active medicine locations (dynamic Places API or baseline)
  List<EssentialLocation> _getMedicineLocations() {
    if (_dynamicPharmacies.isNotEmpty) {
      return _dynamicPharmacies;
    }
    return _locations.where((l) => l.category == 'medicine').toList();
  }

  // Fetch real-time live grocery store locations surrounding user GPS via Google Places API (Multi-Keyword Fusion)
  Future<void> _fetchDynamicGroceries(double lat, double lng) async {
    if (_isLoadingDynamicGroceries) return;
    setState(() {
      _isLoadingDynamicGroceries = true;
    });

    final List<String> urls = [
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&type=supermarket&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&type=grocery_or_supermarket&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&keyword=FreshCo+No+Frills+Metro+Walmart+Loblaws+Food+Basics+Sobeys&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=8000&keyword=supermarket+grocery&key=$_googleApiKey',
    ];

    final Map<String, EssentialLocation> uniqueMap = {};

    try {
      for (final urlStr in urls) {
        final url = Uri.parse(urlStr);
        final response = await http.get(url);
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['status'] == 'OK' && data['results'] != null) {
            final List results = data['results'];
            for (final place in results) {
              final String placeId = place['place_id'] ?? '';
              if (placeId.isNotEmpty && !uniqueMap.containsKey(placeId)) {
                final loc = place['geometry']['location'];
                final String name = place['name'] ?? 'Grocery Store';
                final String address = place['vicinity'] ?? place['formatted_address'] ?? 'Nearby Grocery';

                String brand = 'Supermarket';
                final nameLower = name.toLowerCase();
                if (nameLower.contains('freshco') || nameLower.contains('fresh co')) {
                  brand = 'FreshCo';
                } else if (nameLower.contains('no frills') || nameLower.contains('nofrills')) {
                  brand = 'No Frills';
                } else if (nameLower.contains('metro')) {
                  brand = 'Metro';
                } else if (nameLower.contains('loblaw')) {
                  brand = 'Loblaws';
                } else if (nameLower.contains('food basics')) {
                  brand = 'Food Basics';
                } else if (nameLower.contains('sobeys')) {
                  brand = 'Sobeys';
                } else if (nameLower.contains('walmart')) {
                  brand = 'Walmart Supercentre';
                } else if (nameLower.contains('costco')) {
                  brand = 'Costco Wholesale';
                } else if (nameLower.contains('t&t') || nameLower.contains('t & t')) {
                  brand = 'T&T Supermarket';
                } else if (nameLower.contains('nations')) {
                  brand = 'Nations Fresh Foods';
                } else if (nameLower.contains('al-premium') || nameLower.contains('al premium')) {
                  brand = 'Al-Premium Supermarket';
                } else if (nameLower.contains('farm boy')) {
                  brand = 'Farm Boy';
                } else if (nameLower.contains('longo')) {
                  brand = 'Longo\'s';
                } else if (nameLower.contains('valumart') || nameLower.contains('valu-mart')) {
                  brand = 'Valu-mart';
                }

                final String city = address.contains(',') ? address.split(',').last.trim() : 'GTA';
                final double plat = (loc['lat'] as num).toDouble();
                final double plng = (loc['lng'] as num).toDouble();

                uniqueMap[placeId] = EssentialLocation(
                  id: placeId,
                  title: name,
                  brand: brand,
                  address: address,
                  city: city,
                  latitude: plat,
                  longitude: plng,
                  category: 'grocery',
                  phone: '+1 416-555-0188',
                );
              }
            }
          }
        }
      }

      final List<EssentialLocation> fetched = uniqueMap.values.toList();
      // Sort strictly by distance from user lat/lng
      fetched.sort((a, b) {
        final distA = _locationService.calculateDistance(lat, lng, a.latitude, a.longitude);
        final distB = _locationService.calculateDistance(lat, lng, b.latitude, b.longitude);
        return distA.compareTo(distB);
      });

      if (mounted && fetched.isNotEmpty) {
        setState(() {
          _dynamicGroceries = fetched;
        });
      }
    } catch (e) {
      debugPrint('Error fetching Google Places groceries: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingDynamicGroceries = false;
        });
      }
    }
  }

  // Get active grocery locations (dynamic Places API or baseline)
  List<EssentialLocation> _getGroceryLocations() {
    if (_dynamicGroceries.isNotEmpty) {
      return _dynamicGroceries;
    }
    return _locations.where((l) => l.category == 'grocery').toList();
  }

  // Fetch real-time live Malls & Superstores locations surrounding user GPS via Google Places API (Multi-Keyword Fusion)
  Future<void> _fetchDynamicShopping(double lat, double lng) async {
    if (_isLoadingDynamicShopping) return;
    setState(() {
      _isLoadingDynamicShopping = true;
    });

    final List<String> urls = [
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=12000&type=shopping_mall&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=12000&keyword=Costco+Wholesale&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=12000&keyword=Walmart+Supercentre&key=$_googleApiKey',
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json?location=$lat,$lng&radius=12000&keyword=Canadian+Tire+IKEA+Home+Depot+Best+Buy&key=$_googleApiKey',
    ];

    final Map<String, EssentialLocation> uniqueMap = {};

    try {
      for (final urlStr in urls) {
        final url = Uri.parse(urlStr);
        final response = await http.get(url);
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['status'] == 'OK' && data['results'] != null) {
            final List results = data['results'];
            for (final place in results) {
              final String placeId = place['place_id'] ?? '';
              if (placeId.isNotEmpty && !uniqueMap.containsKey(placeId)) {
                final loc = place['geometry']['location'];
                final String name = place['name'] ?? 'Superstore';
                final String address = place['vicinity'] ?? place['formatted_address'] ?? 'Nearby Mall / Superstore';

                String brand = 'Shopping Mall & Superstore';
                final nameLower = name.toLowerCase();
                if (nameLower.contains('costco')) {
                  brand = 'Costco Wholesale';
                } else if (nameLower.contains('walmart')) {
                  brand = 'Walmart Supercentre';
                } else if (nameLower.contains('canadian tire')) {
                  brand = 'Canadian Tire';
                } else if (nameLower.contains('home depot')) {
                  brand = 'The Home Depot';
                } else if (nameLower.contains('ikea')) {
                  brand = 'IKEA';
                } else if (nameLower.contains('best buy')) {
                  brand = 'Best Buy';
                } else if (nameLower.contains('mall') || nameLower.contains('centre') || nameLower.contains('center') || nameLower.contains('square') || nameLower.contains('plaza')) {
                  brand = 'Shopping Mall';
                }

                final String city = address.contains(',') ? address.split(',').last.trim() : 'GTA';
                final double plat = (loc['lat'] as num).toDouble();
                final double plng = (loc['lng'] as num).toDouble();

                uniqueMap[placeId] = EssentialLocation(
                  id: placeId,
                  title: name,
                  brand: brand,
                  address: address,
                  city: city,
                  latitude: plat,
                  longitude: plng,
                  category: 'shopping',
                  phone: '+1 416-555-0177',
                );
              }
            }
          }
        }
      }

      final List<EssentialLocation> fetched = uniqueMap.values.toList();
      // Sort strictly by distance from user lat/lng
      fetched.sort((a, b) {
        final distA = _locationService.calculateDistance(lat, lng, a.latitude, a.longitude);
        final distB = _locationService.calculateDistance(lat, lng, b.latitude, b.longitude);
        return distA.compareTo(distB);
      });

      if (mounted && fetched.isNotEmpty) {
        setState(() {
          _dynamicShopping = fetched;
        });
      }
    } catch (e) {
      debugPrint('Error fetching Google Places Malls & Superstores: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingDynamicShopping = false;
        });
      }
    }
  }

  // Get active shopping/malls locations (dynamic Places API or baseline)
  List<EssentialLocation> _getShoppingLocations() {
    if (_dynamicShopping.isNotEmpty) {
      return _dynamicShopping;
    }
    return _locations.where((l) => l.category == 'shopping').toList();
  }

  // Calculate bearing to Kaaba (Mecca) in degrees from True North
  double _getQiblaAngle() {
    final lat = _currentPosition?.latitude ?? LocationService.defaultLatitude;
    final lng = _currentPosition?.longitude ?? LocationService.defaultLongitude;

    const double meccaLat = 21.422487;
    const double meccaLng = 39.826206;

    // Convert degrees to radians
    double phi1 = lat * math.pi / 180.0;
    double lambda1 = lng * math.pi / 180.0;
    double phi2 = meccaLat * math.pi / 180.0;
    double lambda2 = meccaLng * math.pi / 180.0;

    double dLng = lambda2 - lambda1;

    double y = math.sin(dLng);
    double x = math.cos(phi1) * math.tan(phi2) - math.sin(phi1) * math.cos(dLng);

    double qiblaRad = math.atan2(y, x);
    double qiblaDeg = qiblaRad * 180.0 / math.pi;

    return (qiblaDeg + 360.0) % 360.0;
  }

  // Build interactive listing page based on category
  Widget _buildCategoryList(String category) {
    final userLat = _currentPosition?.latitude ?? LocationService.defaultLatitude;
    final userLng = _currentPosition?.longitude ?? LocationService.defaultLongitude;

    // Filter by category
    var filtered = category == 'medicine'
        ? _getMedicineLocations()
        : category == 'grocery'
            ? _getGroceryLocations()
            : category == 'shopping'
                ? _getShoppingLocations()
                : _locations.where((l) => l.category == category).toList();

    // Filter by query
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where((l) =>
              l.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.city.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.brand.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
    }

    final List<EssentialLocation> sorted;
    if (_sortByProximity && _currentPosition != null) {
      sorted = _locationService.rankByProximity<EssentialLocation>(
        items: filtered,
        userLat: userLat,
        userLng: userLng,
        getLat: (l) => l.latitude,
        getLng: (l) => l.longitude,
      );
    } else {
      sorted = List.from(filtered);
      sorted.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    if (sorted.isEmpty) {
      return Center(
        child: Text(
          'No listings found.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: sorted.length,
      itemBuilder: (context, index) {
        final loc = sorted[index];
        final distance = _locationService.calculateDistance(
          userLat,
          userLng,
          loc.latitude,
          loc.longitude,
        );

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openDirections('${loc.title}, ${loc.address}, ${loc.city}'),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.title,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 16),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          loc.address,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        Text(
                          loc.city,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: Theme.of(context).primaryColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${distance.toStringAsFixed(1)} km away',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).primaryColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.phone, color: Colors.green),
                        onPressed: () => _callNumber(loc.phone),
                      ),
                      IconButton(
                        icon: const Icon(Icons.directions, color: AppTheme.secondary),
                        onPressed: () => _openDirections('${loc.title}, ${loc.address}, ${loc.city}'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Launch Google Maps directions using address/destination query (matching Events & Home screens)
  Future<void> _openDirections(String destination) async {
    final query = Uri.encodeComponent(destination);
    final url = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$query');
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Google Maps directions.')),
        );
      }
    }
  }

  // Dial number
  Future<void> _callNumber(String number) async {
    final cleanNum = number.replaceAll(' ', '').replaceAll('-', '');
    final url = Uri.parse('tel:$cleanNum');
    if (!await launchUrl(url)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not trigger call.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final weatherState = Provider.of<WeatherState>(context);
    final activeColor = weatherState.weatherColor;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'GTA Essentials',
          style: Theme.of(context).textTheme.displayMedium,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: activeColor,
          labelColor: activeColor,
          unselectedLabelColor: AppTheme.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(text: 'Medicine', icon: Icon(Icons.local_pharmacy)),
            Tab(text: 'Groceries', icon: Icon(Icons.shopping_basket)),
            Tab(text: 'Malls & Superstores', icon: Icon(Icons.shopping_bag)),
            Tab(text: 'Emergency', icon: Icon(Icons.phone_in_talk)),
            Tab(text: 'Qibla Compass', icon: Icon(Icons.explore)),
          ],
        ),
      ),
      body: Column(
        children: [
          // Filter out Emergency and Qibla from showing the search query box
          ValueListenableBuilder<int>(
            valueListenable: ValueNotifier<int>(_tabController.index),
            builder: (context, val, _) {
              if (_tabController.index == 3 || _tabController.index == 4) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(left: 16, right: 16, top: 12),
                child: TextField(
                  onChanged: (text) {
                    setState(() {
                      _searchQuery = text;
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search by brand or city...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: AppTheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border, width: 1),
                    ),
                  ),
                ),
              );
            },
          ),
          if (_tabController.index == 0 || _tabController.index == 1 || _tabController.index == 2)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.near_me,
                          size: 16,
                          color: _sortByProximity ? activeColor : AppTheme.textSecondary),
                      const SizedBox(width: 8),
                      Text(
                        'Sort by Proximity (Nearest First)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _sortByProximity ? activeColor : AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Switch(
                    value: _sortByProximity,
                    onChanged: (val) {
                      setState(() {
                        _sortByProximity = val;
                      });
                    },
                    activeColor: activeColor,
                  ),
                ],
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildMedicineView(activeColor),
                _buildGroceryView(activeColor),
                _buildShoppingView(activeColor),
                _buildEmergencyView(),
                _buildQiblaCompass(activeColor),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Render Emergencies Directory Tab
  Widget _buildEmergencyView() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _emergencyContacts.length,
      itemBuilder: (context, index) {
        final contact = _emergencyContacts[index];
        final isCritical = contact['type'] == 'critical';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isCritical ? Colors.redAccent.withOpacity(0.4) : AppTheme.border,
              width: 1.5,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            title: Row(
              children: [
                Text(
                  contact['title']!,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isCritical ? Colors.redAccent : AppTheme.textPrimary,
                      ),
                ),
                if (isCritical) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'CRITICAL',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  contact['subtitle']!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  contact['number']!,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
              ],
            ),
            trailing: CircleAvatar(
              backgroundColor: isCritical ? Colors.redAccent.withOpacity(0.15) : AppTheme.border,
              child: IconButton(
                icon: Icon(
                  Icons.phone,
                  color: isCritical ? Colors.redAccent : Colors.green,
                  size: 20,
                ),
                onPressed: () => _callNumber(contact['number']!),
              ),
            ),
          ),
        );
      },
    );
  }

  // Render Medicine tab with 2 sub-tabs: Map View vs List View
  Widget _buildMedicineView(Color activeColor) {
    return Column(
      children: [
        // Sub-tabs Toggle Header (Map View vs List View)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _medicineSubTabIndex = 0;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _medicineSubTabIndex == 0 ? activeColor.withOpacity(0.18) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: _medicineSubTabIndex == 0 ? Border.all(color: activeColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.map_outlined,
                            size: 18,
                            color: _medicineSubTabIndex == 0 ? activeColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Map View',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _medicineSubTabIndex == 0 ? activeColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _medicineSubTabIndex = 1;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _medicineSubTabIndex == 1 ? activeColor.withOpacity(0.18) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: _medicineSubTabIndex == 1 ? Border.all(color: activeColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.format_list_bulleted,
                            size: 18,
                            color: _medicineSubTabIndex == 1 ? activeColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'List View',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _medicineSubTabIndex == 1 ? activeColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Body Content (Map or List)
        Expanded(
          child: _medicineSubTabIndex == 0
              ? _buildPharmacyMapView(activeColor)
              : _buildCategoryList('medicine'),
        ),
      ],
    );
  }

  // Interactive Pharmacy Map Sub-tab View
  Widget _buildPharmacyMapView(Color activeColor) {
    final userLat = _currentPosition?.latitude ?? LocationService.defaultLatitude;
    final userLng = _currentPosition?.longitude ?? LocationService.defaultLongitude;

    // Filter locations for medicine matching search query
    var filtered = _getMedicineLocations();
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where((l) =>
              l.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.city.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.brand.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
    }

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'No pharmacies found matching search query.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    // Reset selected pharmacy if it is no longer in filtered results
    if (_selectedPharmacyOnMap != null && !filtered.contains(_selectedPharmacyOnMap)) {
      _selectedPharmacyOnMap = null;
    }

    final Set<Marker> markers = filtered.map((loc) {
      final isSelected = _selectedPharmacyOnMap?.id == loc.id;
      return Marker(
        markerId: MarkerId(loc.id),
        position: LatLng(loc.latitude, loc.longitude),
        icon: isSelected
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen)
            : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        infoWindow: InfoWindow(
          title: loc.title,
          snippet: '${loc.brand} • ${loc.city}',
        ),
        onTap: () {
          setState(() {
            _selectedPharmacyOnMap = loc;
          });
        },
      );
    }).toSet();

    // Add User Current Location Custom Pulse Dot Marker Pin
    markers.add(
      Marker(
        markerId: const MarkerId('user_current_location'),
        position: LatLng(userLat, userLng),
        icon: _customUserLocationIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(
          title: '📍 Your Current Location',
          snippet: 'You are here',
        ),
      ),
    );

    return Stack(
      children: [
        // Google Maps View with smooth gesture panning & zooming
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: LatLng(_selectedPharmacyOnMap?.latitude ?? userLat, _selectedPharmacyOnMap?.longitude ?? userLng),
            zoom: 12.0,
          ),
          markers: markers,
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          zoomControlsEnabled: true,
          mapToolbarEnabled: false,
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
          },
        ),

        // Selected Pharmacy Card Sheet at bottom of map (only when a marker is tapped)
        if (_selectedPharmacyOnMap != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: _buildPharmacyMapInfoCard(_selectedPharmacyOnMap!, userLat, userLng, activeColor),
          ),
      ],
    );
  }

  // Selected Pharmacy Info Card on Map
  Widget _buildPharmacyMapInfoCard(
    EssentialLocation loc,
    double userLat,
    double userLng,
    Color activeColor,
  ) {
    final distance = _locationService.calculateDistance(
      userLat,
      userLng,
      loc.latitude,
      loc.longitude,
    );

    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: AppTheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: activeColor.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.local_pharmacy, color: activeColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loc.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 16),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${loc.brand} • ${loc.city}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: AppTheme.textSecondary,
                  onPressed: () {
                    setState(() {
                      _selectedPharmacyOnMap = null;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              loc.address,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: activeColor,
                ),
                const SizedBox(width: 4),
                Text(
                  '${distance.toStringAsFixed(1)} km away',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: activeColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.phone, size: 16),
                    label: const Text('Call'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textPrimary,
                      side: const BorderSide(color: AppTheme.border),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _callNumber(loc.phone),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.directions, size: 16),
                    label: const Text('Directions'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activeColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _openDirections('${loc.title}, ${loc.address}, ${loc.city}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Render Grocery tab with 2 sub-tabs: Map View vs List View
  Widget _buildGroceryView(Color activeColor) {
    return Column(
      children: [
        // Sub-tabs Toggle Header (Map View vs List View)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _grocerySubTabIndex = 0;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _grocerySubTabIndex == 0 ? activeColor.withOpacity(0.18) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: _grocerySubTabIndex == 0 ? Border.all(color: activeColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.map_outlined,
                            size: 18,
                            color: _grocerySubTabIndex == 0 ? activeColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Map View',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _grocerySubTabIndex == 0 ? activeColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _grocerySubTabIndex = 1;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _grocerySubTabIndex == 1 ? activeColor.withOpacity(0.18) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: _grocerySubTabIndex == 1 ? Border.all(color: activeColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.format_list_bulleted,
                            size: 18,
                            color: _grocerySubTabIndex == 1 ? activeColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'List View',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _grocerySubTabIndex == 1 ? activeColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Body Content (Map or List)
        Expanded(
          child: _grocerySubTabIndex == 0
              ? _buildGroceryMapView(activeColor)
              : _buildCategoryList('grocery'),
        ),
      ],
    );
  }

  // Interactive Grocery Map Sub-tab View
  Widget _buildGroceryMapView(Color activeColor) {
    final userLat = _currentPosition?.latitude ?? LocationService.defaultLatitude;
    final userLng = _currentPosition?.longitude ?? LocationService.defaultLongitude;

    // Filter locations for groceries matching search query
    var filtered = _getGroceryLocations();
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where((l) =>
              l.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.city.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.brand.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
    }

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'No grocery stores found matching search query.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    // Reset selected grocery if it is no longer in filtered results
    if (_selectedGroceryOnMap != null && !filtered.contains(_selectedGroceryOnMap)) {
      _selectedGroceryOnMap = null;
    }

    final Set<Marker> markers = filtered.map((loc) {
      final isSelected = _selectedGroceryOnMap?.id == loc.id;
      return Marker(
        markerId: MarkerId(loc.id),
        position: LatLng(loc.latitude, loc.longitude),
        icon: isSelected
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen)
            : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        infoWindow: InfoWindow(
          title: loc.title,
          snippet: '${loc.brand} • ${loc.city}',
        ),
        onTap: () {
          setState(() {
            _selectedGroceryOnMap = loc;
          });
        },
      );
    }).toSet();

    // Add User Current Location Custom Pulse Dot Marker Pin
    markers.add(
      Marker(
        markerId: const MarkerId('user_current_location'),
        position: LatLng(userLat, userLng),
        icon: _customUserLocationIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(
          title: '📍 Your Current Location',
          snippet: 'You are here',
        ),
      ),
    );

    return Stack(
      children: [
        // Google Maps View with smooth gesture panning & zooming
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: LatLng(_selectedGroceryOnMap?.latitude ?? userLat, _selectedGroceryOnMap?.longitude ?? userLng),
            zoom: 12.0,
          ),
          markers: markers,
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          zoomControlsEnabled: true,
          mapToolbarEnabled: false,
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
          },
        ),

        // Selected Grocery Card Sheet at bottom of map (only when a marker is tapped)
        if (_selectedGroceryOnMap != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: _buildGroceryMapInfoCard(_selectedGroceryOnMap!, userLat, userLng, activeColor),
          ),
      ],
    );
  }

  // Selected Grocery Info Card on Map
  Widget _buildGroceryMapInfoCard(
    EssentialLocation loc,
    double userLat,
    double userLng,
    Color activeColor,
  ) {
    final distance = _locationService.calculateDistance(
      userLat,
      userLng,
      loc.latitude,
      loc.longitude,
    );

    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: AppTheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: activeColor.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.shopping_cart_outlined, color: activeColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loc.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 16),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${loc.brand} • ${loc.city}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: AppTheme.textSecondary,
                  onPressed: () {
                    setState(() {
                      _selectedGroceryOnMap = null;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              loc.address,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: activeColor,
                ),
                const SizedBox(width: 4),
                Text(
                  '${distance.toStringAsFixed(1)} km away',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: activeColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.phone, size: 16),
                    label: const Text('Call'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textPrimary,
                      side: const BorderSide(color: AppTheme.border),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _callNumber(loc.phone),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.directions, size: 16),
                    label: const Text('Directions'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activeColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _openDirections('${loc.title}, ${loc.address}, ${loc.city}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  // Render Malls & Superstores tab with 2 sub-tabs: Map View vs List View
  Widget _buildShoppingView(Color activeColor) {
    return Column(
      children: [
        // Sub-tabs Toggle Header (Map View vs List View)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _shoppingSubTabIndex = 0;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _shoppingSubTabIndex == 0 ? activeColor.withOpacity(0.18) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: _shoppingSubTabIndex == 0 ? Border.all(color: activeColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.map_outlined,
                            size: 18,
                            color: _shoppingSubTabIndex == 0 ? activeColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Map View',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _shoppingSubTabIndex == 0 ? activeColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _shoppingSubTabIndex = 1;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _shoppingSubTabIndex == 1 ? activeColor.withOpacity(0.18) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: _shoppingSubTabIndex == 1 ? Border.all(color: activeColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.format_list_bulleted,
                            size: 18,
                            color: _shoppingSubTabIndex == 1 ? activeColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'List View',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _shoppingSubTabIndex == 1 ? activeColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Body Content (Map or List)
        Expanded(
          child: _shoppingSubTabIndex == 0
              ? _buildShoppingMapView(activeColor)
              : _buildCategoryList('shopping'),
        ),
      ],
    );
  }

  // Interactive Malls & Superstores Map Sub-tab View
  Widget _buildShoppingMapView(Color activeColor) {
    final userLat = _currentPosition?.latitude ?? LocationService.defaultLatitude;
    final userLng = _currentPosition?.longitude ?? LocationService.defaultLongitude;

    // Filter locations for shopping matching search query
    var filtered = _getShoppingLocations();
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where((l) =>
              l.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.city.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              l.brand.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();
    }

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'No malls or superstores found matching search query.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    // Reset selected shopping location if it is no longer in filtered results
    if (_selectedShoppingOnMap != null && !filtered.contains(_selectedShoppingOnMap)) {
      _selectedShoppingOnMap = null;
    }

    final Set<Marker> markers = filtered.map((loc) {
      final isSelected = _selectedShoppingOnMap?.id == loc.id;
      return Marker(
        markerId: MarkerId(loc.id),
        position: LatLng(loc.latitude, loc.longitude),
        icon: isSelected
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen)
            : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
        infoWindow: InfoWindow(
          title: loc.title,
          snippet: '${loc.brand} • ${loc.city}',
        ),
        onTap: () {
          setState(() {
            _selectedShoppingOnMap = loc;
          });
        },
      );
    }).toSet();

    // Add User Current Location Custom Pulse Dot Marker Pin
    markers.add(
      Marker(
        markerId: const MarkerId('user_current_location'),
        position: LatLng(userLat, userLng),
        icon: _customUserLocationIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(
          title: '📍 Your Current Location',
          snippet: 'You are here',
        ),
      ),
    );

    return Stack(
      children: [
        // Google Maps View with smooth gesture panning & zooming
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: LatLng(_selectedShoppingOnMap?.latitude ?? userLat, _selectedShoppingOnMap?.longitude ?? userLng),
            zoom: 12.0,
          ),
          markers: markers,
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          zoomControlsEnabled: true,
          mapToolbarEnabled: false,
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
          },
        ),

        // Selected Shopping Card Sheet at bottom of map (only when a marker is tapped)
        if (_selectedShoppingOnMap != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: _buildShoppingMapInfoCard(_selectedShoppingOnMap!, userLat, userLng, activeColor),
          ),
      ],
    );
  }

  // Selected Shopping Info Card on Map
  Widget _buildShoppingMapInfoCard(
    EssentialLocation loc,
    double userLat,
    double userLng,
    Color activeColor,
  ) {
    final distance = _locationService.calculateDistance(
      userLat,
      userLng,
      loc.latitude,
      loc.longitude,
    );

    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: AppTheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: activeColor.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.shopping_bag_outlined, color: activeColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loc.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 16),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${loc.brand} • ${loc.city}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: AppTheme.textSecondary,
                  onPressed: () {
                    setState(() {
                      _selectedShoppingOnMap = null;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              loc.address,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: activeColor,
                ),
                const SizedBox(width: 4),
                Text(
                  '${distance.toStringAsFixed(1)} km away',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: activeColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.phone, size: 16),
                    label: const Text('Call'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textPrimary,
                      side: const BorderSide(color: AppTheme.border),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _callNumber(loc.phone),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.directions, size: 16),
                    label: const Text('Directions'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activeColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _openDirections('${loc.title}, ${loc.address}, ${loc.city}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildQiblaCompass(Color activeColor) {
    final qiblaAngle = _getQiblaAngle();
    final double heading = _deviceHeading ?? _userHeading;
    final userHeadingRad = heading * math.pi / 180.0;
    final qiblaAngleRad = qiblaAngle * math.pi / 180.0;

    final lat = _currentPosition?.latitude ?? LocationService.defaultLatitude;
    final lng = _currentPosition?.longitude ?? LocationService.defaultLongitude;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (_permissionStatus == LocationPermission.denied || _permissionStatus == LocationPermission.deniedForever)
            Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Card(
                color: Colors.redAccent.withOpacity(0.1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Colors.redAccent, width: 1),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Location Permission Required',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.redAccent,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'This app is currently using Union Station coordinates by default. To display accurate Qibla directions and nearest essential lists from your current location, please enable location permission in your device settings.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.settings, size: 16),
                        label: const Text('Open App Settings'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () async {
                          await Geolocator.openAppSettings();
                          _resolveLocation();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Text(
            'Keep your phone flat. Rotate until the green indicator aligns with the top pointer to face Mecca.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),

          // Large Apple-style digital heading readout
          _buildHeadingReadout(activeColor),
          const SizedBox(height: 28),
          
          // Rotating visual Compass dial (Drag-to-Rotate supported when sensor is inactive)
          GestureDetector(
            onPanUpdate: _deviceHeading != null ? null : (details) {
              final size = MediaQuery.of(context).size.width - 48;
              final center = size / 2;
              final dx = details.localPosition.dx - center;
              final dy = details.localPosition.dy - center;
              double angle = math.atan2(dy, dx) * 180.0 / math.pi;
              // Align touch 90-deg offset so N is at top
              angle = (angle + 90.0 + 360.0) % 360.0;
              setState(() {
                _userHeading = angle;
              });
            },
            child: _buildCompassDial(activeColor, qiblaAngle),
          ),
          const SizedBox(height: 24),

          // Facing Qibla Status Glow Bar
          _buildAlignmentStatusRow(heading, qiblaAngle),
          const SizedBox(height: 20),

          // Detail cards with calculations
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Kibla Direction (Bearing):'),
                      Text(
                        '${qiblaAngle.toStringAsFixed(1)}° NE',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.greenAccent,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Current Location:'),
                      Text(
                        '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Text(
                    'Note: From North America, the shortest path on a spherical Earth (Great Circle) points Northeast (~54.7° NE), which is the correct Qibla direction, unlike the Southeast path seen on flat map projections.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Large digital heading readout matching Apple style
  Widget _buildHeadingReadout(Color activeColor) {
    final double heading = _deviceHeading ?? _userHeading;
    final String directionText = _getCardinalDirection(heading);

    return Column(
      children: [
        Text(
          '${heading.toStringAsFixed(0)}° $directionText',
          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                fontSize: 56,
                fontWeight: FontWeight.w200, // Thin modern font like Apple
                letterSpacing: -1,
              ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _deviceHeading != null ? Colors.greenAccent.withOpacity(0.1) : AppTheme.border.withOpacity(0.5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _deviceHeading != null ? Colors.greenAccent.withOpacity(0.3) : AppTheme.border,
              width: 1,
            ),
          ),
          child: Text(
            _deviceHeading != null ? 'DEVICE COMPASS SENSOR ACTIVE' : 'SIMULATED COMPASS (DRAG DIAL TO ROTATE)',
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              color: _deviceHeading != null ? Colors.greenAccent : AppTheme.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  // Circular Compass Dial
  Widget _buildCompassDial(Color activeColor, double qiblaAngle) {
    final double heading = _deviceHeading ?? _userHeading;
    final headingRad = heading * math.pi / 180.0;

    return Stack(
      alignment: Alignment.center,
      children: [
        // Stationary Top Pointer line (12 o'clock, showing current heading orientation)
        Positioned(
          top: 0,
          child: Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: Colors.redAccent,
              borderRadius: BorderRadius.circular(2),
              boxShadow: [
                BoxShadow(
                  color: Colors.redAccent.withOpacity(0.5),
                  blurRadius: 4,
                ),
              ],
            ),
          ),
        ),

        // Rotating Dial Ring
        Transform.rotate(
          angle: -headingRad,
          child: Container(
            width: 270,
            height: 270,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.surfaceGlass,
              border: Border.all(
                color: AppTheme.border.withOpacity(0.6),
                width: 2.5,
              ),
            ),
            child: Stack(
              children: [
                // Degree ticks every 30 degrees (like Apple compass)
                ...List.generate(12, (index) {
                  final angle = index * 30.0;
                  final angleRad = angle * math.pi / 180.0;
                  final isCardinal = index % 3 == 0; // N, E, S, W

                  return Transform.rotate(
                    angle: angleRad,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        margin: const EdgeInsets.only(top: 4.0),
                        width: isCardinal ? 2.5 : 1.0,
                        height: isCardinal ? 12 : 8,
                        color: isCardinal ? AppTheme.textPrimary : AppTheme.textSecondary.withOpacity(0.4),
                      ),
                    ),
                  );
                }),

                // Cardinal text labels N, E, S, W
                _buildCardinalLabel('N', 0, activeColor, isBold: true),
                _buildCardinalLabel('E', 90, AppTheme.textPrimary),
                _buildCardinalLabel('S', 180, AppTheme.textSecondary),
                _buildCardinalLabel('W', 270, AppTheme.textSecondary),

                // Numbers inside dial (30, 60, 120, 150, 210, 240, 300, 330)
                _buildDegreeLabel('30', 30),
                _buildDegreeLabel('60', 60),
                _buildDegreeLabel('120', 120),
                _buildDegreeLabel('150', 150),
                _buildDegreeLabel('210', 210),
                _buildDegreeLabel('240', 240),
                _buildDegreeLabel('300', 300),
                _buildDegreeLabel('330', 330),

                // Qibla (Kaaba) Green Marker on the rotating ring
                Transform.rotate(
                  angle: qiblaAngle * math.pi / 180.0,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      margin: const EdgeInsets.only(top: 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.place,
                            color: Colors.greenAccent,
                            size: 26,
                          ),
                          const SizedBox(height: 1),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.greenAccent.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'KIBLA',
                              style: TextStyle(
                                fontSize: 7,
                                fontWeight: FontWeight.bold,
                                color: Colors.greenAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Center level indicator crosshair
        Center(
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: AppTheme.background,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  // Cardinal direction labels (N, E, S, W)
  Widget _buildCardinalLabel(String label, double angle, Color color, {bool isBold = false}) {
    return Transform.rotate(
      angle: angle * math.pi / 180.0,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 18.0),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  // Degree labels inside the dial (30, 60, etc.)
  Widget _buildDegreeLabel(String label, double angle) {
    return Transform.rotate(
      angle: angle * math.pi / 180.0,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 34.0),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: AppTheme.textSecondary.withOpacity(0.6),
            ),
          ),
        ),
      ),
    );
  }

  // Facing Qibla Status Bar Indicator
  Widget _buildAlignmentStatusRow(double heading, double qiblaAngle) {
    // Check difference in angle (normalized -180 to 180)
    double diff = ((heading - qiblaAngle + 180) % 360) - 180;
    bool isAligned = diff.abs() < 2.5;

    // Check North alignment
    double northDiff = ((heading + 180) % 360) - 180;
    bool isNorthAligned = northDiff.abs() < 2.5;

    // Trigger haptic feedback on edge triggers
    if (isAligned && !_wasQiblaAligned) {
      HapticFeedback.mediumImpact();
    } else if (isNorthAligned && !_wasNorthAligned) {
      HapticFeedback.lightImpact();
    }

    // Update trackers in a post-frame callback
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _wasQiblaAligned = isAligned;
        _wasNorthAligned = isNorthAligned;
      }
    });

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: isAligned ? Colors.greenAccent.withOpacity(0.12) : AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAligned ? Colors.greenAccent.withOpacity(0.4) : AppTheme.border,
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isAligned ? Icons.verified : Icons.sync,
            color: isAligned ? Colors.greenAccent : AppTheme.textSecondary,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            isAligned ? 'FACING KIBLA (MECCA)' : 'ROTATE PHONE TO ALIGN GREEN ARROW',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.1,
              color: isAligned ? Colors.greenAccent : AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  String _getCardinalDirection(double heading) {
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW', 'N'];
    int index = ((heading + 22.5) % 360) ~/ 45;
    return directions[index];
  }
}
