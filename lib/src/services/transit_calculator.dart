import '../models/models.dart';

class TransitCalculator {
  // Constant fares
  static const double ttcFare = 3.30;
  static const double goBaseFare = 5.30;

  // Calculates transit cost with Ontario One Fare integration rules
  // coFareEnabled: true if the transfer falls within the 2-hour window
  Map<String, dynamic> calculateFare({
    required bool includeTtc,
    required bool includeGo,
    required bool coFareEnabled,
  }) {
    double rawTotal = 0.0;
    double finalTotal = 0.0;
    double discount = 0.0;
    List<String> logs = [];

    if (includeTtc) {
      rawTotal += ttcFare;
      logs.add('TTC standard fare: \$${ttcFare.toStringAsFixed(2)}');
    }
    
    if (includeGo) {
      rawTotal += goBaseFare;
      logs.add('GO Train base fare: \$${goBaseFare.toStringAsFixed(2)}');
    }

    if (includeTtc && includeGo) {
      if (coFareEnabled) {
        discount = ttcFare; // 100% discount on local transit fare
        finalTotal = goBaseFare;
        logs.add('Ontario One Fare discount applied: -\$${discount.toStringAsFixed(2)} (TTC transfer fully subsidized)');
      } else {
        finalTotal = ttcFare + goBaseFare;
        logs.add('Transferred outside the 2-hour window. No discount applied.');
      }
    } else {
      finalTotal = rawTotal;
    }

    return {
      'raw_total': rawTotal,
      'discount': discount,
      'final_total': finalTotal,
      'logs': logs,
    };
  }

  // Pre-cached offline TTC exit blueprints database
  List<SubwayExit> getSubwayExitsIndex() {
    return [
      SubwayExit(
        stationName: 'Union Station',
        line: 'Line 1 Yonge-University',
        exitName: 'Front Street & Bay Street Exits',
        recommendedCar: 'Front Car (if southbound via Yonge) or Rear Car (if southbound via University)',
        blueprintDetails: 'Direct subterranean connection to the PATH network, GO Transit platforms, and UP Express lobby.',
      ),
      SubwayExit(
        stationName: 'Bloor-Yonge',
        line: 'Line 1 & Line 2 Interchange',
        exitName: 'Yonge Street & Hayden Street Exits',
        recommendedCar: 'Middle Car (Car 3 or 4) for direct escalators to Bloor Line 2 platform',
        blueprintDetails: 'One of the busiest transfer hubs. Boarding the middle cars avoids long platform congestion when transferring.',
      ),
      SubwayExit(
        stationName: 'St. George',
        line: 'Line 1 & Line 2 Interchange',
        exitName: 'St. George Street & Bloor Street Exit',
        recommendedCar: 'Front Car (Line 1 northbound) or Rear Car (Line 1 southbound)',
        blueprintDetails: 'Direct stairways at both ends of the platform lead to the Line 2 lower level. Escalator is located in the center.',
      ),
      SubwayExit(
        stationName: 'Dundas',
        line: 'Line 1 Yonge-University',
        exitName: 'Eaton Centre East & Dundas Square Exits',
        recommendedCar: 'Rear Car (Northbound) or Front Car (Southbound)',
        blueprintDetails: 'Bypasses the turnstiles for direct entrance to Eaton Centre basement levels and PATH walkpaths.',
      ),
      SubwayExit(
        stationName: 'Sheppard-Yonge',
        line: 'Line 1 & Line 4 Interchange',
        exitName: 'Sheppard Avenue & Yonge Street Exits',
        recommendedCar: 'Front Car (Line 1 Northbound) for direct escalators to Line 4 platform',
        blueprintDetails: 'Line 4 starts here. Using the front car saves 2-3 minutes of walk time when transferring.',
      ),
    ];
  }
}
