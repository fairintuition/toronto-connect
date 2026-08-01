import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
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
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _resolveLocation() async {
    final status = await Geolocator.checkPermission();
    final pos = await _locationService.getCurrentLocation();
    if (mounted) {
      setState(() {
        _permissionStatus = status;
        _currentPosition = pos;
      });
    }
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
    var filtered = _locations.where((l) => l.category == category).toList();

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
                      onPressed: () => _openMaps(loc.latitude, loc.longitude),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Launch maps navigation to location
  Future<void> _openMaps(double lat, double lng) async {
    final url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open maps.')),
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
            Tab(text: 'Qibla Compass', icon: Icon(Icons.explore)),
            Tab(text: 'Medicine', icon: Icon(Icons.local_pharmacy)),
            Tab(text: 'Groceries', icon: Icon(Icons.shopping_basket)),
            Tab(text: 'Malls & Costco', icon: Icon(Icons.shopping_bag)),
            Tab(text: 'Emergency', icon: Icon(Icons.phone_in_talk)),
          ],
        ),
      ),
      body: Column(
        children: [
          // Filter out Qibla and Emergency from showing the search query box
          ValueListenableBuilder<int>(
            valueListenable: ValueNotifier<int>(_tabController.index),
            builder: (context, val, _) {
              if (_tabController.index == 0 || _tabController.index == 4) {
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
          if (_tabController.index == 1 || _tabController.index == 2 || _tabController.index == 3)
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
                _buildQiblaCompass(activeColor),
                _buildCategoryList('medicine'),
                _buildCategoryList('grocery'),
                _buildCategoryList('shopping'),
                _buildEmergencyView(),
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

  // Render Interactive Qibla Compass Tab
  Widget _buildQiblaCompass(Color activeColor) {
    final qiblaAngle = _getQiblaAngle();
    final userHeadingRad = _userHeading * math.pi / 180.0;
    final qiblaAngleRad = qiblaAngle * math.pi / 180.0;

    // Relative angle of Mecca from current phone simulated direction
    final relativeAngleRad = qiblaAngleRad - userHeadingRad;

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
            'Qibla direction finder based on GPS coordinates. Drag or rotate dial to align True North (N).',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          
          // Drag-to-Rotate visual Compass
          GestureDetector(
            onPanUpdate: (details) {
              // Calculate delta angle based on pan position relative to center
              final size = MediaQuery.of(context).size.width - 48;
              final center = size / 2;
              final dx = details.localPosition.dx - center;
              final dy = details.localPosition.dy - center;
              double angle = math.atan2(dy, dx) * 180.0 / math.pi;
              angle = (angle + 360.0) % 360.0;
              setState(() {
                _userHeading = angle;
              });
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer Dial (Rotates based on simulated phone heading)
                Transform.rotate(
                  angle: -userHeadingRad,
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.surfaceGlass,
                      border: Border.all(color: AppTheme.border, width: 2),
                    ),
                    child: Stack(
                      children: [
                        // Compass labels
                        Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              'N',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: activeColor,
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: Text(
                              'S',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8.0),
                            child: Text(
                              'W',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child: Text(
                              'E',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        
                        // Diagonal ticks indicators
                        Center(
                          child: Container(
                            width: 140,
                            height: 140,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppTheme.border.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Qibla pointer needle pointing to Kaaba (rotates dynamically relative to compass)
                Transform.rotate(
                  angle: relativeAngleRad,
                  child: SizedBox(
                    width: 230,
                    height: 230,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Indicator Arrow pointing to Mecca
                        Align(
                          alignment: Alignment.topCenter,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.place,
                                color: Colors.greenAccent,
                                size: 28,
                              ),
                              const SizedBox(height: 2),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.greenAccent.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'KIBLA',
                                  style: TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.greenAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Circular center pin
                        Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(
                            color: Colors.greenAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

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
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Simulated Heading:'),
                      Text(
                        '${_userHeading.toStringAsFixed(0)}°',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: activeColor,
                        ),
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
}
