import 'package:flutter_test/flutter_test.dart';
import 'package:toronto_connect/src/services/transit_calculator.dart';
import 'package:toronto_connect/src/services/location_service.dart';
import 'package:toronto_connect/src/services/weather_service.dart';

void main() {
  group('TransitCalculator Tests', () {
    final calculator = TransitCalculator();

    test('TTC only fare calculation', () {
      final res = calculator.calculateFare(includeTtc: true, includeGo: false, coFareEnabled: false);
      expect(res['final_total'], 3.30);
      expect(res['discount'], 0.0);
    });

    test('GO only fare calculation', () {
      final res = calculator.calculateFare(includeTtc: false, includeGo: true, coFareEnabled: false);
      expect(res['final_total'], 5.30);
      expect(res['discount'], 0.0);
    });

    test('TTC + GO transfer with Co-fare discount', () {
      final res = calculator.calculateFare(includeTtc: true, includeGo: true, coFareEnabled: true);
      // Under co-fare, local transit (TTC) is fully discounted, so total cost is just the GO fare
      expect(res['final_total'], 5.30);
      expect(res['discount'], 3.30);
    });

    test('TTC + GO transfer without Co-fare discount', () {
      final res = calculator.calculateFare(includeTtc: true, includeGo: true, coFareEnabled: false);
      expect(res['final_total'], 3.30 + 5.30);
      expect(res['discount'], 0.0);
    });
  });

  group('LocationService Tests', () {
    final locationService = LocationService();

    test('Haversine distance calculation is accurate', () {
      // Distance from Union Station to CN Tower is roughly ~0.6-0.7 km
      double dist = locationService.calculateDistance(43.6453, -79.3806, 43.6426, -79.3871);
      expect(dist, greaterThan(0.5));
      expect(dist, lessThan(0.9));
    });
  });

  group('WeatherState Tests', () {
    test('Weather condition cycling and PATH trigger flags', () {
      final weather = WeatherState();
      
      // Default: Sunny, no PATH force
      expect(weather.condition, WeatherCondition.sunny);
      expect(weather.forceIndoorPathRoute, false);

      // Cycle to Rainy -> forces PATH indoor route
      weather.cycleWeather();
      expect(weather.condition, WeatherCondition.rainy);
      expect(weather.forceIndoorPathRoute, true);

      // Cycle to Blizzard -> forces PATH indoor route
      weather.cycleWeather();
      expect(weather.condition, WeatherCondition.blizzard);
      expect(weather.forceIndoorPathRoute, true);

      // Cycle back to Sunny -> no PATH force
      weather.cycleWeather();
      expect(weather.condition, WeatherCondition.sunny);
      expect(weather.forceIndoorPathRoute, false);
    });
  });
}
