import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../../src/theme/app_theme.dart';
import '../../src/services/api_service.dart';
import '../../src/services/location_service.dart';
import '../../src/services/weather_service.dart';
import '../models/models.dart';
import 'sync_settings_sheet.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final ApiService _apiService = ApiService();
  final LocationService _locationService = LocationService();

  late Future<Map<String, List<Place>>> _registryFuture;
  Position? _currentPosition;
  
  // Segmented sub-tabs: 'Explore', 'Food', 'Stay'
  String _activeTab = 'Explore'; 
  
  // Search & Filter state
  String _searchQuery = '';
  String _activeFilterTag = 'All';
  String _selectedCity = 'All';
  bool _sortByProximity = false;

  @override
  void initState() {
    super.initState();
    _registryFuture = _apiService.fetchStaticRegistry();
    _initUserLocation();
  }

  Future<void> _initUserLocation() async {
    final pos = await _locationService.getCurrentLocation();
    if (mounted) {
      setState(() {
        _currentPosition = pos;
      });
      Provider.of<WeatherState>(context, listen: false)
          .fetchLiveWeather(pos.latitude, pos.longitude);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GTA Discover Hub'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'Cloud Sync Settings',
            onPressed: () {
              showSyncSettings(context, onSyncCompleted: () {
                if (mounted) {
                  setState(() {
                    _registryFuture = _apiService.fetchStaticRegistry(forceRefresh: true);
                  });
                }
              });
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Tab Selector (Explore, Food, Stay)
          _buildSegmentedTabSelector(),
          const SizedBox(height: 12),

          // 2. Search & Context-Aware Filters
          _buildSearchAndFilters(),
          const SizedBox(height: 12),

          // 3. Main content listing (Ranked by Proximity + Filtered by Search & Subcategory)
          Expanded(
            child: FutureBuilder<Map<String, List<Place>>>(
              future: _registryFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                } else if (snapshot.hasError || !snapshot.hasData) {
                  return const Center(child: Text('Failed to load discover database.'));
                }

                final registry = snapshot.data!;
                final rawPlaces = _getPlacesForActiveTab(registry);
                final filteredPlaces = _applyFilters(rawPlaces);
                
                final finalPlaces = (_sortByProximity && _currentPosition != null)
                    ? _locationService.rankByProximity<Place>(
                        items: filteredPlaces,
                        userLat: _currentPosition!.latitude,
                        userLng: _currentPosition!.longitude,
                        getLat: (p) => p.latitude,
                        getLng: (p) => p.longitude,
                      )
                    : filteredPlaces;

                if (finalPlaces.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Text(
                        'No matches found. Try clearing filters or search queries.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  itemCount: finalPlaces.length,
                  itemBuilder: (context, index) {
                    final place = finalPlaces[index];
                    return _buildPlaceCard(place);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border, width: 0.5),
        ),
        child: Row(
          children: [
            _buildTabButton('Explore', Icons.explore_rounded),
            _buildTabButton('Trip Plans', Icons.map_rounded),
            _buildTabButton('Food', Icons.restaurant_rounded),
            _buildTabButton('Stay', Icons.hotel_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(String label, IconData icon) {
    final isSelected = _activeTab == label;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _activeTab = label;
            _activeFilterTag = 'All'; // Reset tags on tab swap
            _selectedCity = 'All';    // Reset city on tab swap
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.surfaceGlass : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isSelected ? Border.all(color: AppTheme.border, width: 0.5) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: isSelected ? AppTheme.primary : AppTheme.textSecondary),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? AppTheme.textPrimary : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchAndFilters() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search Field
          TextField(
            onChanged: (val) {
              setState(() {
                _searchQuery = val;
              });
            },
            decoration: InputDecoration(
              hintText: 'Search by title, location, or city...',
              hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.textSecondary, size: 20),
              filled: true,
              fillColor: AppTheme.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppTheme.border, width: 1),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppTheme.border, width: 1),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppTheme.primary, width: 1),
              ),
            ),
          ),
          const SizedBox(height: 10),
          
          // Context-aware filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _getContextChips().map((chip) {
                return _buildFilterTag(chip['value']!, chip['label']!);
              }).toList(),
            ),
          ),
          if (_activeTab == 'Stay' || _activeTab == 'Trip Plans' || (_activeTab == 'Explore' && _activeFilterTag == 'Religious Landmarks')) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  'All',
                  'Toronto',
                  'Mississauga',
                  'Brampton',
                  'Vaughan',
                  'Burlington',
                  if (_activeTab == 'Stay' || _activeFilterTag == 'Religious Landmarks') 'Pickering',
                  if (_activeTab == 'Trip Plans' || _activeFilterTag == 'Religious Landmarks') 'Oshawa',
                ].map((city) {
                  final isSelected = _selectedCity == city;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ChoiceChip(
                      label: Text(city == 'All' ? 'All Cities' : city),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _selectedCity = city;
                          });
                        }
                      },
                      selectedColor: AppTheme.primary.withOpacity(0.15),
                      backgroundColor: AppTheme.surface,
                      labelStyle: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                        side: BorderSide(
                          color: isSelected ? AppTheme.primary : AppTheme.border,
                          width: 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 8),
          
          // Proximity Sorting Switch Toggle
          Row(
            children: [
              Icon(Icons.near_me_rounded, 
                  size: 14, 
                  color: _sortByProximity ? AppTheme.secondary : AppTheme.textSecondary),
              const SizedBox(width: 4),
              const Text(
                'Closest distance',
                style: TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.bold),
              ),
              Transform.scale(
                scale: 0.8,
                child: Switch.adaptive(
                  value: _sortByProximity,
                  activeColor: AppTheme.secondary,
                  onChanged: (val) {
                    if (val && _currentPosition == null) {
                      _initUserLocation();
                    }
                    setState(() {
                      _sortByProximity = val;
                    });
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Map<String, String>> _getContextChips() {
    if (_activeTab == 'Explore') {
      return [
        {'value': 'All', 'label': 'All Explore'},
        {'value': 'Landmarks', 'label': 'Landmarks'},
        {'value': 'Nature Trails', 'label': 'Nature Trails'},
        {'value': 'Religious Landmarks', 'label': 'Mosques & Prayer'},
      ];
    } else if (_activeTab == 'Trip Plans') {
      return [
        {'value': 'All', 'label': 'All Plans'},
        {'value': 'Day Trips', 'label': '1-Day Trips'},
        {'value': '3-Day Trips', 'label': '2-3 Day Trips'},
        {'value': '7-Day Trips', 'label': '7-Day Trips'},
      ];
    } else if (_activeTab == 'Food') {
      return [
        {'value': 'All', 'label': 'All Food'},
        {'value': 'South Asian', 'label': 'South Asian'},
        {'value': 'Bangladeshi', 'label': 'Bangladeshi'},
        {'value': 'East Asian', 'label': 'East Asian'},
        {'value': 'Halal District', 'label': 'Halal District'},
        {'value': 'European', 'label': 'European'},
        {'value': 'Mexican', 'label': 'Mexican'},
        {'value': 'Pubs & Patios', 'label': 'Pubs & Patios'},
      ];
    } else {
      // Stay Tab
      return [
        {'value': 'All', 'label': 'All Accommodations'},
        {'value': 'Premium', 'label': 'Premium Hotels'},
        {'value': 'Moderate', 'label': 'Moderate'},
        {'value': 'Budget', 'label': 'Budget'},
      ];
    }
  }

  Widget _buildFilterTag(String tagValue, String label) {
    final isSelected = _activeFilterTag == tagValue;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) {
            setState(() {
              _activeFilterTag = tagValue;
              _selectedCity = 'All'; // Reset city filter on tag change
            });
          }
        },
        selectedColor: AppTheme.secondary.withOpacity(0.2),
        backgroundColor: AppTheme.surface,
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: isSelected ? AppTheme.secondary : AppTheme.textSecondary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
          side: BorderSide(
            color: isSelected ? AppTheme.secondary : AppTheme.border,
            width: 1,
          ),
        ),
      ),
    );
  }

  List<Place> _getPlacesForActiveTab(Map<String, List<Place>> registry) {
    switch (_activeTab) {
      case 'Explore':
        final explore = registry['explore'] ?? [];
        return explore.where((p) =>
            p.subCategory == 'Landmarks' ||
            p.subCategory == 'Nature Trails' ||
            p.subCategory == 'Religious Landmarks').toList();
      case 'Trip Plans':
        final explore = registry['explore'] ?? [];
        final weatherState = Provider.of<WeatherState>(context, listen: false);
        final isCold = weatherState.temperature < 5.0 ||
            weatherState.condition == WeatherCondition.blizzard ||
            weatherState.condition == WeatherCondition.rainy;
        final weatherTag = isCold ? 'cold' : 'warm';
        
        final filtered = explore.where((p) =>
            (p.subCategory?.contains('Trips') ?? false) &&
            p.id.toLowerCase().endsWith('-$weatherTag')).toList();
        if (filtered.isNotEmpty) return filtered;
        return explore.where((p) => p.subCategory?.contains('Trips') ?? false).toList();
      case 'Food':
        return registry['food'] ?? [];
      case 'Stay':
        return registry['stay'] ?? [];
      default:
        return [];
    }
  }

  List<Place> _applyFilters(List<Place> places) {
    List<Place> results = List.from(places);

    // 1. Apply Search Query
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      results = results.where((p) =>
          p.title.toLowerCase().contains(query) ||
          p.address.toLowerCase().contains(query) ||
          p.city.toLowerCase().contains(query)).toList();
    }

    // 2. Apply Sub-category filter
    if (_activeFilterTag != 'All') {
      results = results.where((p) => p.subCategory == _activeFilterTag).toList();
    }

    // 2.5 Apply City Filter (Stay, Trip Plans, or Explore Mosques sub-categories)
    final isMosquesFilter = _activeTab == 'Explore' && _activeFilterTag == 'Religious Landmarks';
    if ((_activeTab == 'Stay' || _activeTab == 'Trip Plans' || isMosquesFilter) && _selectedCity != 'All') {
      results = results.where((p) => p.city.toLowerCase() == _selectedCity.toLowerCase()).toList();
    }

    // 3. Sort by rank (popularity) if available
    results.sort((a, b) {
      final aRank = a.rank ?? 999;
      final bRank = b.rank ?? 999;
      return aRank.compareTo(bRank);
    });

    return results;
  }

  Widget _buildPlaceCard(Place place) {
    final weatherState = Provider.of<WeatherState>(context);
    String proximityText = '';
    if (_currentPosition != null) {
      double dist = _locationService.calculateDistance(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        place.latitude,
        place.longitude,
      );
      proximityText = '${dist.toStringAsFixed(1)} km away';
    }

    Widget? weatherBadge;
    if (place.category.toLowerCase() == 'stay') {
      final isCold = weatherState.temperature < 5.0 || weatherState.condition == WeatherCondition.blizzard;
      final isRainy = weatherState.condition == WeatherCondition.rainy;
      final isWarm = weatherState.temperature >= 15.0 && weatherState.condition == WeatherCondition.sunny;

      final desc = place.description.toLowerCase();
      final hasPool = desc.contains('pool') || desc.contains('waterpark') || desc.contains('slide') || desc.contains('swim');
      final hasPath = desc.contains('path') || desc.contains('union station');
      final hasAirport = desc.contains('airport') || desc.contains('yyz') || desc.contains('terminal');
      final hasLake = desc.contains('lake') || desc.contains('waterfront') || desc.contains('beach') || desc.contains('shore');
      final hasCasino = desc.contains('casino') || desc.contains('gaming');

      if (isCold || isRainy) {
        if (hasPath) {
          weatherBadge = _buildCardBadge('🌧️ PATH Connected', Colors.blueAccent);
        } else if (hasAirport) {
          weatherBadge = _buildCardBadge('✈️ Terminal Indoor Accessible', Colors.tealAccent);
        } else if (hasPool || hasCasino) {
          weatherBadge = _buildCardBadge('❄️ Cozy Indoor Spa/Pool', Colors.lightBlueAccent);
        }
      } else if (isWarm) {
        if (hasLake) {
          weatherBadge = _buildCardBadge('☀️ Waterfront & Scenic', Colors.orangeAccent);
        } else if (hasPool) {
          weatherBadge = _buildCardBadge('☀️ Outdoor/Pool Access', Colors.orangeAccent);
        }
      }
    }

    return GestureDetector(
      onTap: () => _showPlaceDetailsModal(place, proximityText),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12.0),
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.title,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${place.address}, ${place.city}',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (proximityText.isNotEmpty)
                  Text(
                    proximityText,
                    style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600, fontSize: 11),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              place.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (place.subCategory != null)
                  _buildCardBadge(place.subCategory!, AppTheme.secondary),
                const SizedBox(width: 8),
                _buildCardBadge(place.cost, AppTheme.accent),
                if (weatherBadge != null) ...[
                  const SizedBox(width: 8),
                  weatherBadge,
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }

  void _showPlaceDetailsModal(Place place, String proximity) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16191E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          place.category.toUpperCase(),
                          style: const TextStyle(color: AppTheme.primary, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (proximity.isNotEmpty)
                        Text(
                          proximity,
                          style: const TextStyle(color: AppTheme.secondary, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    place.title,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${place.address}, ${place.city}',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: AppTheme.border),
                  const SizedBox(height: 12),
                  Text(
                    place.description,
                    style: const TextStyle(fontSize: 14, height: 1.5, color: AppTheme.textPrimary),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Transit & Access Notes:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.commute, size: 14, color: AppTheme.secondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          place.city == 'Toronto'
                              ? 'Accessible via TTC Subway Line networks.'
                              : 'Requires cross-boundary transfer (TTC to GO Train integration).',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _openDirections(place),
                      icon: const Icon(Icons.map_rounded, size: 16, color: Colors.white),
                      label: const Text('Get Directions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.secondary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openDirections(Place place) async {
    final String query = Uri.encodeComponent('${place.title}, ${place.address}, ${place.city}');
    final Uri url = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$query');
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch directions link');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open directions: $e')),
      );
    }
  }
}
