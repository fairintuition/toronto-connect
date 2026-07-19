import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../src/theme/app_theme.dart';
import '../../src/services/api_service.dart';
import '../../src/services/location_service.dart';
import '../models/models.dart';
import 'sync_settings_sheet.dart';

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final ApiService _apiService = ApiService();
  final LocationService _locationService = LocationService();

  late Future<List<Event>> _eventsFuture;
  Position? _currentPosition;

  // Dual track: 'community' or 'major'
  String _activeScope = 'community'; 

  // City selector: 'All' or specific city
  String _selectedCity = 'All';
  
  // Target Community selector: 'All' or specific community/culture group
  String _selectedCommunity = 'All';

  // Search & Filters
  String _searchQuery = '';
  DateTime? _selectedDate;
  bool _sortByProximity = false;
  bool _showHistory = false;

  final List<String> _citiesList = [
    'All',
    'Toronto',
    'Mississauga',
    'Brampton',
    'Vaughan',
    'Markham',
    'Richmond Hill',
    'Oakville',
    'Burlington',
  ];

  final List<String> _communitiesList = [
    'All',
    'Bangladeshi',
    'Indian',
    'Chinese',
    'Black',
    'Filipino',
    'Middle Eastern',
    'Latin American',
    'South Asian',
    'East Asian',
    'Italian',
    'Greek',
    'Caribbean',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _eventsFuture = _apiService.fetchEvents();
    _initUserLocation();
  }

  Future<void> _initUserLocation() async {
    final pos = await _locationService.getCurrentLocation();
    if (mounted) {
      setState(() {
        _currentPosition = pos;
      });
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.primary,
              onPrimary: Colors.white,
              surface: AppTheme.surface,
              onSurface: AppTheme.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GTA Community & Events Board'),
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
                    _eventsFuture = _apiService.fetchEvents();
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
          // 1. Dual-Track Sub-Tabs (Community vs Major)
          _buildScopeSelector(),
          const SizedBox(height: 12),

          // 2. Search & Calendar
          _buildSearchAndDateHeader(),
          const SizedBox(height: 10),

          // 3. City Community Filter
          _buildCitySelectorChips(),
          const SizedBox(height: 10),

          // Target Community / Culture Filter (Only show or prioritize when scope is community)
          _buildCommunitySelectorChips(),
          const SizedBox(height: 8),

          // 4. Proximity Switch
          _buildProximityToggle(),
          const SizedBox(height: 4),

          // 5. Events List View
          Expanded(
            child: FutureBuilder<List<Event>>(
              future: _eventsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                } else if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Text(
                        'No upcoming events found matching criteria.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ),
                  );
                }

                final rawEvents = snapshot.data!;
                final filteredEvents = _applyFilters(rawEvents);

                // Apply proximity sorting if active
                final finalEvents = (_sortByProximity && _currentPosition != null)
                    ? _locationService.rankByProximity<Event>(
                        items: filteredEvents,
                        userLat: _currentPosition!.latitude,
                        userLng: _currentPosition!.longitude,
                        getLat: (e) => e.latitude,
                        getLng: (e) => e.longitude,
                      )
                    : filteredEvents;

                if (finalEvents.isEmpty) {
                  return const Center(
                    child: Text(
                      'No matching events found. Try clearing filters.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  itemCount: finalEvents.length,
                  itemBuilder: (context, index) {
                    final event = finalEvents[index];
                    return _buildEventListItem(event);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeSelector() {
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
            _buildScopeButton('community', 'Local Community', Icons.diversity_3_rounded),
            _buildScopeButton('major', 'Major GTA Events', Icons.star_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildScopeButton(String scope, String label, IconData icon) {
    final isActive = _activeScope == scope;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _activeScope = scope;
            _selectedCity = 'All'; // Reset city filters on swap
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? AppTheme.surfaceGlass : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isActive ? Border.all(color: AppTheme.border, width: 0.5) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: isActive ? AppTheme.primary : AppTheme.textSecondary),
              const SizedBox(width: 6),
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

  Widget _buildSearchAndDateHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              onChanged: (val) {
                setState(() {
                  _searchQuery = val;
                });
              },
              decoration: InputDecoration(
                hintText: _activeScope == 'community'
                    ? 'Search local neighborhood leagues, markets...'
                    : 'Search stadium sports, stadium gigs, arenas...',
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
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _selectDate(context),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _selectedDate != null ? AppTheme.primary.withOpacity(0.2) : AppTheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _selectedDate != null ? AppTheme.primary : AppTheme.border,
                  width: 1,
                ),
              ),
              child: Icon(
                Icons.calendar_month_rounded,
                color: _selectedDate != null ? AppTheme.primary : AppTheme.textSecondary,
                size: 22,
              ),
            ),
          ),
          if (_selectedDate != null) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: () {
                setState(() {
                  _selectedDate = null;
                });
              },
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Colors.redAccent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: Colors.white, size: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCitySelectorChips() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select Community / City:',
            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _citiesList.map((city) {
                final isSelected = _selectedCity == city;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ChoiceChip(
                    label: Text(city == 'All' ? 'All Communities' : city),
                    selected: isSelected,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() {
                          _selectedCity = city;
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
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunitySelectorChips() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select Target Cultural Community:',
            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _communitiesList.map((comm) {
                final isSelected = _selectedCommunity == comm;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ChoiceChip(
                    label: Text(comm == 'All' ? 'All Groups' : comm),
                    selected: isSelected,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() {
                          _selectedCommunity = comm;
                        });
                      }
                    },
                    selectedColor: AppTheme.accent.withOpacity(0.2),
                    backgroundColor: AppTheme.surface,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? AppTheme.accent : AppTheme.textSecondary,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                      side: BorderSide(
                        color: isSelected ? AppTheme.accent : AppTheme.border,
                        width: 1,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProximityToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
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
          Row(
            children: [
              Icon(Icons.history_rounded, 
                  size: 14, 
                  color: _showHistory ? AppTheme.accent : AppTheme.textSecondary),
              const SizedBox(width: 4),
              const Text(
                'Past 3 Months',
                style: TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.bold),
              ),
              Transform.scale(
                scale: 0.8,
                child: Switch.adaptive(
                  value: _showHistory,
                  activeColor: AppTheme.accent,
                  onChanged: (val) {
                    setState(() {
                      _showHistory = val;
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

  List<Event> _applyFilters(List<Event> events) {
    List<Event> results = List.from(events);

    // Filter out past/expired events based on local date (unless _showHistory is enabled)
    if (!_showHistory) {
      final now = DateTime.now();
      final todayMidnight = DateTime(now.year, now.month, now.day);
      results = results.where((e) {
        final normalizedEventEnd = DateTime(e.endDate.year, e.endDate.month, e.endDate.day);
        return normalizedEventEnd.isAfter(todayMidnight) || normalizedEventEnd.isAtSameMomentAs(todayMidnight);
      }).toList();
    }

    // 1. Filter by Scope (community vs major)
    results = results.where((e) => e.scope == _activeScope).toList();

    // 2. Filter by selected City/Community
    if (_selectedCity != 'All') {
      results = results.where((e) => e.city.toLowerCase() == _selectedCity.toLowerCase()).toList();
    }

    // Filter by selected Target Cultural Community
    if (_selectedCommunity != 'All') {
      results = results.where((e) => e.targetCommunities.any((tc) => tc.toLowerCase().trim() == _selectedCommunity.toLowerCase().trim())).toList();
    }

    // 3. Search query filter
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      results = results.where((e) =>
          e.title.toLowerCase().contains(query) ||
          e.description.toLowerCase().contains(query) ||
          e.locationName.toLowerCase().contains(query) ||
          e.targetCommunities.any((tc) => tc.toLowerCase().contains(query))).toList();
    }

    // 4. Date filter (happening on or after selected date)
    if (_selectedDate != null) {
      final normalizedSelected = DateTime(_selectedDate!.year, _selectedDate!.month, _selectedDate!.day);
      results = results.where((e) {
        final normalizedEventEnd = DateTime(e.endDate.year, e.endDate.month, e.endDate.day);
        return normalizedEventEnd.isAfter(normalizedSelected) || normalizedEventEnd.isAtSameMomentAs(normalizedSelected);
      }).toList();
    }

    return results;
  }

  Widget _buildEventListItem(Event event) {
    String distanceText = '';
    if (_currentPosition != null && event.latitude != null && event.longitude != null) {
      double dist = _locationService.calculateDistance(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        event.latitude!,
        event.longitude!,
      );
      distanceText = '${dist.toStringAsFixed(1)} km';
    }

    return GestureDetector(
      onTap: () => _showEventDetailsModal(event, distanceText),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12.0),
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.glassDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
             Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8.0,
                    runSpacing: 4.0,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                      if (event.targetCommunities.isNotEmpty && event.targetCommunities.first != 'General')
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            event.targetCommunities.join(', '),
                            style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                ),
                if (distanceText.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Text(
                    distanceText,
                    style: const TextStyle(color: AppTheme.primary, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              event.title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              event.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Date: ${event.startDate.toIso8601String().substring(5, 10)} to ${event.endDate.toIso8601String().substring(5, 10)}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                ),
                Text(
                  event.cost,
                  style: const TextStyle(fontSize: 12, color: AppTheme.primary, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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
                (() {
                  final bool hasValidUrl = event.url.isNotEmpty &&
                      event.url.toLowerCase().trim() != 'null' &&
                      event.url.toLowerCase().trim() != 'none' &&
                      event.url.toLowerCase().trim() != 'n/a' &&
                      !event.url.toLowerCase().trim().startsWith('no official');

                  if (hasValidUrl) {
                    return Row(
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
                    );
                  } else {
                    return SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _openDirections(event),
                        icon: const Icon(Icons.map_rounded, size: 16, color: AppTheme.secondary),
                        label: const Text('Get Directions (No Official Website)', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.secondary, fontSize: 14)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: AppTheme.secondary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    );
                  }
                })(),
              ],
            ),
          ),
        );
      },
    );
  }
}
