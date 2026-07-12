import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';

class ProfilePreferencesSheet extends StatefulWidget {
  final VoidCallback onSaved;

  const ProfilePreferencesSheet({super.key, required this.onSaved});

  @override
  State<ProfilePreferencesSheet> createState() => _ProfilePreferencesSheetState();
}

class _ProfilePreferencesSheetState extends State<ProfilePreferencesSheet> {
  final List<String> _cities = [
    'Toronto',
    'Mississauga',
    'Brampton',
    'Vaughan',
    'Markham',
    'Richmond Hill',
    'Oakville',
    'Burlington',
    'Pickering',
    'Oshawa',
  ];

  final List<String> _communitiesList = [
    'General',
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

  String _selectedCity = 'Toronto';
  List<String> _selectedCommunities = ['General'];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _selectedCity = prefs.getString('user_profile_city') ?? 'Toronto';
      _selectedCommunities = prefs.getStringList('user_profile_communities') ?? ['General'];
      if (_selectedCommunities.isEmpty) {
        _selectedCommunities = ['General'];
      }
      _isLoading = false;
    });
  }

  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_profile_city', _selectedCity);
    await prefs.setStringList('user_profile_communities', _selectedCommunities);

    widget.onSaved();
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Text('Preferences saved! Recommendations updated.'),
            ],
          ),
          backgroundColor: AppTheme.primary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  void _toggleCommunity(String community) {
    setState(() {
      if (community == 'General') {
        _selectedCommunities = ['General'];
      } else {
        _selectedCommunities.remove('General');
        if (_selectedCommunities.contains(community)) {
          _selectedCommunities.remove(community);
          if (_selectedCommunities.isEmpty) {
            _selectedCommunities = ['General'];
          }
        } else {
          _selectedCommunities.add(community);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox(
        height: 200,
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF16191E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[700],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Icon(Icons.person_pin_rounded, color: AppTheme.primary, size: 28),
                const SizedBox(width: 8),
                Text(
                  'Personalize Experience',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Set your current city and select target communities to get personalized events recommendations for today and tomorrow.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 20),
            const Text(
              'Select City',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCity,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF16191E),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.primary),
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  items: _cities.map((String city) {
                    return DropdownMenuItem<String>(
                      value: city,
                      child: Text(city),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedCity = val;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Communities of Interest',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _communitiesList.map((community) {
                final isSelected = _selectedCommunities.contains(community);
                return ChoiceChip(
                  label: Text(community),
                  selected: isSelected,
                  onSelected: (_) => _toggleCommunity(community),
                  selectedColor: AppTheme.primary.withOpacity(0.2),
                  checkmarkColor: AppTheme.primary,
                  labelStyle: TextStyle(
                    color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 13,
                  ),
                  backgroundColor: Colors.white.withOpacity(0.04),
                  side: BorderSide(
                    color: isSelected ? AppTheme.primary : AppTheme.border,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _savePreferences,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Save Preferences',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showProfilePreferences(BuildContext context, {required VoidCallback onSaved}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => ProfilePreferencesSheet(onSaved: onSaved),
  );
}
