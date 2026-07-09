import 'package:flutter/material.dart';
import '../../src/theme/app_theme.dart';
import '../../src/services/transit_calculator.dart';
import '../models/models.dart';

class TransitScreen extends StatefulWidget {
  const TransitScreen({super.key});

  @override
  State<TransitScreen> createState() => _TransitScreenState();
}

class _TransitScreenState extends State<TransitScreen> {
  final TransitCalculator _transitCalculator = TransitCalculator();
  late List<SubwayExit> _subwayExits;

  // Screen sub-tab control: 0 = Subway exits, 1 = Fare calculator
  int _activeSubTab = 0;

  // Fare calculator state
  bool _includeTtc = true;
  bool _includeGo = false;
  bool _coFareEnabled = true; // Transfers within 2 hours
  Map<String, dynamic>? _fareResult;

  @override
  void initState() {
    super.initState();
    _subwayExits = _transitCalculator.getSubwayExitsIndex();
    _calculateFare();
  }

  void _calculateFare() {
    setState(() {
      _fareResult = _transitCalculator.calculateFare(
        includeTtc: _includeTtc,
        includeGo: _includeGo,
        coFareEnabled: _coFareEnabled,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transit & Fare Matrix'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sub-Tab Selector
          _buildSubTabSelector(),
          const SizedBox(height: 16),

          // Render selected view
          Expanded(
            child: _activeSubTab == 0 ? _buildSubwayExitsView() : _buildFareCalculatorView(),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        children: [
          _buildSubTabButton(0, 'Subway Exits', Icons.offline_bolt_rounded),
          const SizedBox(width: 12),
          _buildSubTabButton(1, 'Fare Calculator', Icons.calculate_rounded),
        ],
      ),
    );
  }

  Widget _buildSubTabButton(int index, String label, IconData icon) {
    final isActive = _activeSubTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _activeSubTab = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isActive ? AppTheme.primary : AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive ? Colors.transparent : AppTheme.border,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isActive ? Colors.white : AppTheme.textSecondary),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isActive ? Colors.white : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubwayExitsView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0),
          child: Text(
            'TTC Offline Exits Index',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 4),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.0),
          child: Text(
            'Find staircase-optimized subway exits. Saved offline for subterranean connection outages.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            itemCount: _subwayExits.length,
            itemBuilder: (context, index) {
              final exit = _subwayExits[index];
              return _buildSubwayExitCard(exit);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSubwayExitCard(SubwayExit exit) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12.0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                exit.stationName,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.secondary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  exit.line.split(' ').first + ' ' + exit.line.split(' ')[1],
                  style: const TextStyle(color: AppTheme.secondary, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_outline, color: AppTheme.accent, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, height: 1.4),
                    children: [
                      const TextSpan(text: 'Board: ', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accent)),
                      TextSpan(text: exit.recommendedCar),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: AppTheme.border, height: 1),
          const SizedBox(height: 8),
          Text(
            'Exit Destination: ${exit.exitName}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text(
            exit.blueprintDetails,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildFareCalculatorView() {
    if (_fareResult == null) return const SizedBox.shrink();

    final finalTotal = _fareResult!['final_total'] as double;
    final discount = _fareResult!['discount'] as double;
    final logs = _fareResult!['logs'] as List<String>;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Fare & Co-fare Calculator',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Calculates cross-boundary fares including Ontario\'s 100% transfer co-fare system.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 16),

          // Options Checkboxes
          Container(
            padding: const EdgeInsets.all(8),
            decoration: AppTheme.glassDecoration(),
            child: Column(
              children: [
                CheckboxListTile(
                  title: const Text('Local Transit (TTC Subway/Bus)', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Flat fare: \$3.30', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                  value: _includeTtc,
                  activeColor: AppTheme.primary,
                  onChanged: (val) {
                    setState(() {
                      _includeTtc = val ?? false;
                      _calculateFare();
                    });
                  },
                ),
                const Divider(color: AppTheme.border, height: 1),
                CheckboxListTile(
                  title: const Text('Regional Rail (GO Train / Transit)', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Base fare: \$5.30', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                  value: _includeGo,
                  activeColor: AppTheme.primary,
                  onChanged: (val) {
                    setState(() {
                      _includeGo = val ?? false;
                      _calculateFare();
                    });
                  },
                ),
                if (_includeTtc && _includeGo) ...[
                  const Divider(color: AppTheme.border, height: 1),
                  SwitchListTile(
                    title: const Text('Transfer within 2 hours', style: TextStyle(fontSize: 14)),
                    subtitle: const Text('Required for Ontario One Fare transfer co-fare', style: TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                    value: _coFareEnabled,
                    activeColor: AppTheme.primary,
                    onChanged: (val) {
                      setState(() {
                        _coFareEnabled = val;
                        _calculateFare();
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Results panel
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppTheme.secondaryGradient,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.secondary.withOpacity(0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Estimated Total Trip Cost',
                  style: TextStyle(color: const Color(0xBBAAAAAA), fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '\$${finalTotal.toStringAsFixed(2)}',
                  style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold),
                ),
                if (discount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'You saved \$${discount.toStringAsFixed(2)} via Co-fare Integration!',
                    style: const TextStyle(color: AppTheme.accent, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Calculation logs
          const Text(
            'Calculation Audit Log',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.glassDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: logs.map((log) => Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• ', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                    Expanded(
                      child: Text(
                        log,
                        style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary, height: 1.4),
                      ),
                    ),
                  ],
                ),
              )).toList(),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}


