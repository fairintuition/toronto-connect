import 'package:flutter/material.dart';

enum WeatherCondition { sunny, rainy, blizzard }

class WeatherState extends ChangeNotifier {
  WeatherCondition _condition = WeatherCondition.sunny;
  double _temperature = 22.0;

  WeatherCondition get condition => _condition;
  double get temperature => _temperature;

  String get conditionLabel {
    switch (_condition) {
      case WeatherCondition.sunny:
        return 'Clear & Sunny';
      case WeatherCondition.rainy:
        return 'Heavy Rain / Thunderstorm';
      case WeatherCondition.blizzard:
        return 'Winter Blizzard / Snowstorm';
    }
  }

  IconData get weatherIcon {
    switch (_condition) {
      case WeatherCondition.sunny:
        return Icons.wb_sunny_rounded;
      case WeatherCondition.rainy:
        return Icons.thunderstorm_rounded;
      case WeatherCondition.blizzard:
        return Icons.ac_unit_rounded;
    }
  }

  Color get weatherColor {
    switch (_condition) {
      case WeatherCondition.sunny:
        return Colors.orangeAccent;
      case WeatherCondition.rainy:
        return Colors.blueAccent;
      case WeatherCondition.blizzard:
        return Colors.lightBlueAccent;
    }
  }

  // Returns true if weather forces PATH indoor network routing
  bool get forceIndoorPathRoute {
    return _condition == WeatherCondition.rainy || _condition == WeatherCondition.blizzard;
  }

  // Recommendation warning string depending on weather
  String get weatherBannerNotice {
    switch (_condition) {
      case WeatherCondition.sunny:
        return '☀️ Beautiful weather today! Waterfront trails and outdoor patios are highly recommended.';
      case WeatherCondition.rainy:
        return '🌧️ Rain Alert! Out itinerary recommendations are optimized for the indoor PATH network.';
      case WeatherCondition.blizzard:
        return '❄️ Blizzard warning in effect! The PATH network routes are active for warm, step-by-step navigation.';
    }
  }

  // Set weather explicitly (useful for user toggling and developer testing)
  void setWeather(WeatherCondition newCondition, double temp) {
    _condition = newCondition;
    _temperature = temp;
    notifyListeners();
  }

  // Cycle to next weather for easy testing in UI
  void cycleWeather() {
    switch (_condition) {
      case WeatherCondition.sunny:
        setWeather(WeatherCondition.rainy, 14.0);
        break;
      case WeatherCondition.rainy:
        setWeather(WeatherCondition.blizzard, -8.0);
        break;
      case WeatherCondition.blizzard:
        setWeather(WeatherCondition.sunny, 22.0);
        break;
    }
  }
}
