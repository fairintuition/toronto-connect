import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/weather_service.dart';
import 'home_screen.dart';
import 'discover_screen.dart';
import 'events_screen.dart';
import 'transit_screen.dart';
import 'essentials_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const HomeScreen(),
    const DiscoverScreen(),
    const EventsScreen(),
    const TransitScreen(),
    const EssentialsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final weatherState = Provider.of<WeatherState>(context);

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).dividerColor.withOpacity(0.05),
              width: 1,
            ),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) {
            setState(() {
              _currentIndex = index;
            });
          },
          selectedItemColor: weatherState.weatherColor,
          unselectedItemColor: Colors.grey[500],
          backgroundColor: const Color(0xFF16191E),
          elevation: 10,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_filled),
              activeIcon: Icon(Icons.home_filled, size: 26),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.explore_outlined),
              activeIcon: Icon(Icons.explore, size: 26),
              label: 'Discover',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.event_outlined),
              activeIcon: Icon(Icons.event, size: 26),
              label: 'Events',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.directions_subway_outlined),
              activeIcon: Icon(Icons.directions_subway, size: 26),
              label: 'Transit',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.business_center_outlined),
              activeIcon: Icon(Icons.business_center, size: 26),
              label: 'Essentials',
            ),
          ],
        ),
      ),
    );
  }
}
