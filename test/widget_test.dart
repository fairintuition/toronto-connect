import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:toronto_connect/main.dart';
import 'package:toronto_connect/src/services/weather_service.dart';

void main() {
  testWidgets('App smoke test and navigation verification', (WidgetTester tester) async {
    // Build our app wrapped in the weather state provider and trigger a frame.
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => WeatherState()),
        ],
        child: const TorontoConnectApp(),
      ),
    );

    // Verify that the app title is loaded or bottom navigation bar items exist
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Transit'), findsOneWidget);
  });
}
