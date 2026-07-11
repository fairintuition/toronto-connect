import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../src/theme/app_theme.dart';
import '../../src/services/api_service.dart';
import '../../src/services/weather_service.dart';
import '../models/models.dart';
import 'sync_settings_sheet.dart';
import 'profile_preferences_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _apiService = ApiService();
  late Future<List<Event>> _eventsFuture;
  late Future<Map<String, List<Place>>> _placesFuture;

  // Toggle Mode: 0 = Visitor, 1 = Resident
  int _activeDashboardMode = 0;
  int _selectedItineraryDays = 1; // 1, 3, or 7 days

  String _userPrefCity = 'Toronto';
  List<String> _userPrefCommunities = ['General'];
  bool _preferencesLoaded = false;

  @override
  void initState() {
    super.initState();
    _eventsFuture = _apiService.fetchEvents();
    _placesFuture = _apiService.fetchStaticRegistry();
    _loadUserPreferences();
  }

  Future<void> _loadUserPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _userPrefCity = prefs.getString('user_profile_city') ?? 'Toronto';
        _userPrefCommunities = prefs.getStringList('user_profile_communities') ?? ['General'];
        if (_userPrefCommunities.isEmpty) {
          _userPrefCommunities = ['General'];
        }
        _preferencesLoaded = true;
      });
    }
  }

  Future<void> _launchLegacyTransitionLink() async {
    final Uri url = Uri.parse('https://fairintuition.com/toronto-connect-upgrade');
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch transition URL');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open link: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final weatherState = Provider.of<WeatherState>(context);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Application Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Toronto Connect',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                          ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.person_pin_rounded),
                          tooltip: 'Personalization Settings',
                          onPressed: () {
                            showProfilePreferences(context, onSaved: () {
                              _loadUserPreferences();
                            });
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.sync),
                          tooltip: 'Cloud Sync Settings',
                          onPressed: () {
                            showSyncSettings(context, onSyncCompleted: () {
                              if (mounted) {
                                setState(() {
                                  _eventsFuture = _apiService.fetchEvents();
                                  _placesFuture = _apiService.fetchStaticRegistry();
                                });
                              }
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 1. Weather Telemetry Header
                _buildWeatherHeader(weatherState),
                const SizedBox(height: 16),

                // Personalized Recommendations
                _buildPersonalizedEventsSection(weatherState),

                // 2. Visitor / Resident Dashboard Toggle
                _buildDashboardToggle(weatherState),
                const SizedBox(height: 20),

                // 3. Legacy Migration Promo Card
                _buildPromoCard(),
                const SizedBox(height: 24),

                // 4. Dynamic Dashboard Content
                _activeDashboardMode == 0 
                    ? _buildVisitorDashboard(weatherState) 
                    : _buildResidentDashboard(weatherState),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWeatherHeader(WeatherState weatherState) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(
        borderColor: weatherState.weatherColor.withOpacity(0.3),
      ),
      child: Row(
        children: [
          Icon(
            weatherState.weatherIcon,
            color: weatherState.weatherColor,
            size: 40,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${weatherState.temperature.toStringAsFixed(1)}°C — ${weatherState.conditionLabel}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  weatherState.weatherBannerNotice,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              weatherState.cycleWeather();
            },
            icon: Icon(Icons.refresh_rounded, color: weatherState.weatherColor),
            tooltip: 'Simulate Weather Change',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardToggle(WeatherState weatherState) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border, width: 0.5),
      ),
      child: Row(
        children: [
          _buildToggleOption(0, 'Visitor Guide', Icons.card_travel_rounded, weatherState.weatherColor),
          _buildToggleOption(1, 'GTA Resident', Icons.people_alt_rounded, weatherState.weatherColor),
        ],
      ),
    );
  }

  Widget _buildToggleOption(int index, String label, IconData icon, Color activeColor) {
    final isActive = _activeDashboardMode == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _activeDashboardMode = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? activeColor.withOpacity(0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isActive ? Border.all(color: activeColor.withOpacity(0.3), width: 0.5) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isActive ? activeColor : AppTheme.textSecondary),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isActive ? AppTheme.textPrimary : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPromoCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -20,
            bottom: -20,
            child: Icon(
              Icons.upgrade_rounded,
              size: 140,
              color: Colors.white.withOpacity(0.15),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FIFA World Cup Legacy User?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'The legacy tournament app will expire soon. Transition directly to Toronto Connect for evergreen GTA guides and local events!',
                  style: TextStyle(
                    color: Color(0xFFEEEEEE),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _launchLegacyTransitionLink,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppTheme.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  ),
                  child: const Text(
                    'Get New App Info',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- VISITOR TRACK DASHBOARD ---
  Widget _buildVisitorDashboard(WeatherState weatherState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildItineraryGenerator(weatherState),
        const SizedBox(height: 24),
        const Text(
          'Featured GTA Landmarks',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        _buildPlacesCarousel('explore'),
      ],
    );
  }

  Widget _buildItineraryGenerator(WeatherState weatherState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Dynamic Itinerary Planner',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _buildItineraryToggle(1, '1-Day Layover'),
            const SizedBox(width: 8),
            _buildItineraryToggle(3, '3-Day Explorer'),
            const SizedBox(width: 8),
            _buildItineraryToggle(7, '7-Day Grand GTA'),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.glassDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$_selectedItineraryDays-Day Plan Overview',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  if (weatherState.forceIndoorPathRoute)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.accent.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: AppTheme.accent, width: 0.5),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: AppTheme.accent, size: 12),
                          SizedBox(width: 4),
                          Text(
                            'PATH Active',
                            style: TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                _getItineraryDescription(weatherState.forceIndoorPathRoute),
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              const Divider(color: AppTheme.border, height: 1),
              const SizedBox(height: 12),
              _buildItineraryStop(
                'Stop 1', 
                _selectedItineraryDays == 1 ? 'Union Station & Financial District' : 'Downtown Core & CN Tower', 
                'Transit hub layover access. Route uses indoor PATH network connections.',
                Icons.train_rounded,
              ),
              _buildItineraryStop(
                'Stop 2', 
                _selectedItineraryDays == 1 ? 'Eaton Centre Mall' : 'St. Lawrence Market / Distillery District', 
                _selectedItineraryDays == 1 ? 'Fully accessible underground shopping and eateries.' : 'Cultural shopping & historical walks.',
                Icons.shopping_bag_rounded,
              ),
              if (_selectedItineraryDays > 1)
                _buildItineraryStop(
                  'Stop 3', 
                  'Scarborough Bluffs / East-End Food Matrix', 
                  'Scenic park walks and multi-cultural culinary exploration.',
                  Icons.restaurant_rounded,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildItineraryToggle(int days, String label) {
    final isSelected = _selectedItineraryDays == days;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedItineraryDays = days;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primary : AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? Colors.transparent : AppTheme.border,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : AppTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItineraryStop(String step, String title, String subtitle, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.border, width: 1),
            ),
            child: Icon(icon, color: AppTheme.secondary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$step: $title',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getItineraryDescription(bool forceIndoor) {
    if (forceIndoor) {
      switch (_selectedItineraryDays) {
        case 1:
          return 'Transit-locked layout utilizing the Union Station and Eaton Centre subterranean tunnels to stay warm and dry.';
        case 3:
          return 'Covers downtown highlights and subway-connected museums/galleries utilizing underground PATH routes where possible.';
        case 7:
          return 'Comprehensive GTA itinerary emphasizing subway, indoor malls, and covered hubs across Toronto and Mississauga.';
        default:
          return '';
      }
    } else {
      switch (_selectedItineraryDays) {
        case 1:
          return 'Quick layout connecting Union Station to harbor trails, waterfront cafes, and Toronto Island ferry.';
        case 3:
          return 'Expands to the east end (Distillery District) and north (Vaughan Metropolitan Centre / York Region transit routes).';
        case 7:
          return 'Full GTA scope: includes scenic drives to Scarborough Bluffs, Caledon nature trails, and Mississauga Celebration Square.';
        default:
          return '';
      }
    }
  }

  // --- RESIDENT TRACK DASHBOARD ---
  Widget _buildResidentDashboard(WeatherState weatherState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Community & Cultural Events',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Dynamic sports, neighborhood festivals, and ethnic community events.',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 12),
        _buildResidentEventsList(),
        const SizedBox(height: 24),
        const Text(
          'Discover Local Things to Do',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        _buildPlacesCarousel('explore'),
      ],
    );
  }

  Widget _buildResidentEventsList() {
    return FutureBuilder<List<Event>>(
      future: _eventsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
          return Container(
            height: 120,
            alignment: Alignment.center,
            decoration: AppTheme.glassDecoration(),
            child: const Text('No active local events found in registry.'),
          );
        }

        // Filter events of interest to residents (Sports, Community, Cultural)
        final events = snapshot.data!;
        
        return SizedBox(
          height: 180,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: events.length,
            itemBuilder: (context, index) {
              final event = events[index];
              return _buildEventCard(event);
            },
          ),
        );
      },
    );
  }

  Widget _buildEventCard(Event event) {
    return GestureDetector(
      onTap: () => _showEventDetailsModal(event, ""),
      child: Container(
        width: 260,
        margin: const EdgeInsets.only(right: 12.0),
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.glassDecoration(),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.secondary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  event.city,
                  style: const TextStyle(color: AppTheme.secondary, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
              if (event.category.isNotEmpty)
                Text(
                  event.category.first,
                  style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.bold),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            event.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            event.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Date: ${event.startDate.toIso8601String().substring(5, 10)}',
                style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
              ),
              Expanded(
                child: Text(
                  event.cost,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primary),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

  Widget _buildPlacesCarousel(String categoryKey) {
    return FutureBuilder<Map<String, List<Place>>>(
      future: _placesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 140,
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError || !snapshot.hasData) {
          return const SizedBox(
            height: 100,
            child: Center(child: Text('Failed to load local registry.')),
          );
        }

        final places = snapshot.data![categoryKey] ?? [];

        return SizedBox(
          height: 150,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: places.length,
            itemBuilder: (context, index) {
              final place = places[index];
              return _buildPlaceCard(place);
            },
          ),
        );
      },
    );
  }

  Widget _buildPlaceCard(Place place) {
    return Container(
      width: 220,
      margin: const EdgeInsets.only(right: 12.0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  place.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              Text(
                place.city,
                style: const TextStyle(color: AppTheme.secondary, fontSize: 9, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            place.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                place.subCategory ?? '',
                style: const TextStyle(fontSize: 10, color: AppTheme.secondary, fontWeight: FontWeight.w600),
              ),
              Text(
                place.cost,
                style: const TextStyle(fontSize: 10, color: AppTheme.primary, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalizedEventsSection(WeatherState weatherState) {
    if (!_preferencesLoaded) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<List<Event>>(
      future: _eventsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 100,
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
          return const SizedBox.shrink();
        }

        final allEvents = snapshot.data!;
        
        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final tomorrowEnd = DateTime(now.year, now.month, now.day, 23, 59, 59).add(const Duration(days: 1));

        // Filter events matching user city AND target communities AND date range (Today or Tomorrow)
        final personalizedEvents = allEvents.where((e) {
          final matchesCity = e.city.toLowerCase().trim() == _userPrefCity.toLowerCase().trim();
          if (!matchesCity) return false;

          final isTodayOrTomorrow = e.startDate.isBefore(tomorrowEnd) && e.endDate.isAfter(todayStart);
          if (!isTodayOrTomorrow) return false;

          if (_userPrefCommunities.contains('General')) {
            return true;
          }
          return e.targetCommunities.any((tc) => _userPrefCommunities.contains(tc)) || 
                 e.targetCommunities.contains('General');
        }).toList();

        List<Event> displayEvents = List.from(personalizedEvents);
        bool isShowingUpcoming = false;

        // Fall back to future events in the next 14 days if no matches for today/tomorrow
        if (displayEvents.isEmpty) {
          displayEvents = allEvents.where((e) {
            final matchesCity = e.city.toLowerCase().trim() == _userPrefCity.toLowerCase().trim();
            if (!matchesCity) return false;

            final isFuture = e.endDate.isAfter(todayStart);
            if (!isFuture) return false;

            if (_userPrefCommunities.contains('General')) {
              return true;
            }
            return e.targetCommunities.any((tc) => _userPrefCommunities.contains(tc)) || 
                   e.targetCommunities.contains('General');
          }).toList();
          isShowingUpcoming = true;
        }

        if (displayEvents.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: AppTheme.accent, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      isShowingUpcoming ? 'Recommended For You' : 'For You Today & Tomorrow',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {
                    showProfilePreferences(context, onSaved: () {
                      _loadUserPreferences();
                    });
                  },
                  child: const Text('Edit Preferences', style: TextStyle(fontSize: 12, color: AppTheme.primary, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 180,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: displayEvents.length,
                itemBuilder: (context, index) {
                  final event = displayEvents[index];
                  return _buildEventCard(event);
                },
              ),
            ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }

  Future<void> _launchEventLink(String urlStr) async {
    if (urlStr.isEmpty) return;
    final Uri url = Uri.parse(urlStr);
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch event link');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open link: $e')),
      );
    }
  }

  Future<void> _openDirections(Event event) async {
    String query;
    if (event.latitude != null && event.longitude != null && event.latitude != 0.0 && event.longitude != 0.0) {
      query = 'destination=${event.latitude},${event.longitude}';
    } else {
      query = 'destination=${Uri.encodeComponent('${event.title}, ${event.address}, ${event.city}')}';
    }
    final Uri url = Uri.parse('https://www.google.com/maps/dir/?api=1&$query');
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

  void _showEventDetailsModal(Event event, String distance) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16191E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6.0,
                        runSpacing: 6.0,
                        children: [
                          ...event.category.map((cat) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              cat.toUpperCase(),
                              style: const TextStyle(color: AppTheme.primary, fontSize: 9, fontWeight: FontWeight.bold),
                            ),
                          )),
                          if (event.targetCommunities.isNotEmpty && event.targetCommunities.first != 'General')
                            ...event.targetCommunities.map((tc) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.accent.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                tc.toUpperCase(),
                                style: const TextStyle(color: AppTheme.accent, fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            )),
                        ],
                      ),
                    ),
                    if (distance.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Text(
                        '$distance away',
                        style: const TextStyle(color: AppTheme.secondary, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  event.title,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '${event.locationName} — ${event.address}, ${event.city}',
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 14),
                const Divider(color: AppTheme.border),
                const SizedBox(height: 10),
                Text(
                  event.description,
                  style: const TextStyle(fontSize: 14, height: 1.5, color: AppTheme.textPrimary),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(Icons.calendar_today_rounded, size: 14, color: AppTheme.secondary),
                    const SizedBox(width: 8),
                    Text(
                      'Dates: ${event.startDate.toIso8601String().substring(0, 10)} to ${event.endDate.toIso8601String().substring(0, 10)}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.attach_money_rounded, size: 14, color: AppTheme.accent),
                    const SizedBox(width: 8),
                    Text(
                      'Cost: ${event.cost}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _launchEventLink(event.url),
                        icon: const Icon(Icons.launch_rounded, size: 16),
                        label: const Text('Event Site', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openDirections(event),
                        icon: const Icon(Icons.map_rounded, size: 16, color: AppTheme.secondary),
                        label: const Text('Get Directions', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.secondary, fontSize: 13)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: AppTheme.secondary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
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
}
