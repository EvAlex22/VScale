import '../services/health_export.dart';
import '../services/cloud_sync.dart';
import 'dart:async';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../services/i18n_service.dart';
import '../services/ble_service.dart';
import '../database/database_helper.dart';
import '../calculations/body_composition.dart';
import '../providers/providers.dart';
import '../widgets/weight_hero_card.dart';
import '../widgets/goal_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _lastMeasurement;
  Map<String, dynamic>? _prevMeasurement;
  List<Map<String, dynamic>> _allMeasurements = [];
  List<Map<String, dynamic>> _goals = [];
  double? _weekMean;
  double? _weekDelta;
  bool _saving = false;
  bool _loading = true;
  bool _hasSaved = true;
  int _loadGeneration = 0;
  bool _weighRequested = false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _exportPending();
    CloudSync.instance.dataVersion.addListener(_cloudChanged);
  }

  void _cloudChanged() { if (mounted) unawaited(_loadData()); }

  @override
  void dispose() {
    CloudSync.instance.dataVersion.removeListener(_cloudChanged);
    super.dispose();
  }

  Future<void> _exportPending() async {
    try {
      await HealthExport.sync();
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(I18nService.t('health.pending'))),
        );
      }
    }
  }

  Future<void> _loadData() async {
    final generation = ++_loadGeneration;
    final db = DatabaseHelper.instance;
    final user = await db.getActiveUser();
    if (!mounted || generation != _loadGeneration) return;
    if (user == null) {
      setState(() {
        _user = null;
        _lastMeasurement = null;
        _prevMeasurement = null;
        _allMeasurements = [];
        _goals = [];
        _weekMean = null;
        _weekDelta = null;
        _loading = false;
      });
      return;
    }

    final measurements = await db.getMeasurements(user['id'] as int, limit: 100);
    final trend = await db.weeklyTrend(user['id'] as int);
    var goals = await db.getGoals(user['id'] as int);

    // Auto-create goal with ideal weight (BMI 22) if none exists
    if (goals.isEmpty && user['height_cm'] != null) {
      final heightCm = (user['height_cm'] as num).toDouble();
      final idealWeight = (22.0 * (heightCm / 100.0) * (heightCm / 100.0));
      await db.insertGoal({
        'user_id': user['id'] as int,
        'metric': 'weight',
        'target_value': double.parse(idealWeight.toStringAsFixed(1)),
        'created_at': DateTime.now().toIso8601String(),
      });
      goals = await db.getGoals(user['id'] as int);
    }

    if (mounted && generation == _loadGeneration) {
      setState(() {
        _weekMean = trend.current;
        _weekDelta = trend.current != null && trend.previous != null ? trend.current! - trend.previous! : null;
        _user = user;
        _lastMeasurement = measurements.isNotEmpty ? measurements.first : null;
        _prevMeasurement = measurements.length > 1 ? measurements[1] : null;
        _allMeasurements = measurements;
        _goals = goals;
        _loading = false;
      });
    }
  }

  Future<void> _saveMeasurement(BleState state) async {
    if (_user == null || state.weightKg == null) return;

    final db = DatabaseHelper.instance;
    final weightKg = state.weightKg!;
    final measuredAt = DateTime.now();
    var owner = _user!;
    final recent = await db.getMeasurements(owner['id'] as int, limit: 3);
    final weights = recent.map((m) => (m['weight_kg'] as num).toDouble()).toList()..sort();
    if (weights.isNotEmpty) {
      final baseline = (weights[(weights.length - 1) ~/ 2] + weights[weights.length ~/ 2]) / 2;
      if ((weightKg - baseline).abs() >= 5) {
        final profiles = await db.getUsers();
        if (!mounted) return;
        final selected = await showDialog<Map<String, dynamic>>(context: context,
          barrierDismissible: false,
          builder: (context) => SimpleDialog(
            title: Text(I18nService.t('weigh.owner').replaceAll('{kg}', weightKg.toStringAsFixed(2))),
            children: [
              for (final profile in profiles)
                SimpleDialogOption(onPressed: () => Navigator.pop(context, profile),
                    child: Text(profile['name'] as String)),
              SimpleDialogOption(onPressed: () => Navigator.pop(context),
                  child: Text(I18nService.t('common.cancel'))),
            ],
          ));
        if (selected == null) return;
        owner = selected;
      }
    }
    final userId = owner['id'] as int;
    final heightCm = (owner['height_cm'] as num).toDouble();
    final age = (owner['age'] as num).toInt();
    final sex = owner['sex'] as String;
    final activity = owner['activity_level'] as String? ?? 'sedentary';
    final waist = (owner['waist_cm'] as num?)?.toDouble();
    final hip = (owner['hip_cm'] as num?)?.toDouble();
    final impedance = state.impedance?.toDouble();

    final metrics = impedance == null ? <String, dynamic>{'weight_kg': weightKg} : getAllMetrics(
      weightKg, heightCm, age, sex,
      impedance: impedance,
      activityLevel: activity,
      waistCm: waist,
      hipCm: hip,
    );

    final measurement = <String, dynamic>{
      'user_id': userId,
      'measured_at': measuredAt.toIso8601String(),
      'weight_kg': metrics['weight_kg'],
      'impedance': state.impedance,
      'bmi': metrics['bmi'],
      'body_fat_percent': metrics['body_fat_percent'],
      'muscle_mass_percent': metrics['muscle_mass_percent'],
      'body_water_percent': metrics['body_water_percent'],
      'bone_mass_kg': metrics['bone_mass_kg'],
      'visceral_fat': metrics['visceral_fat'],
      'bmr': metrics['bmr'],
      'tdee': metrics['tdee'],
      'metabolic_age': metrics['metabolic_age'],
      'protein_percent': metrics['protein_percent'],
      'fat_free_mass_kg': metrics['fat_free_mass_kg'],
      'smm_kg': metrics['smm_kg'],
      'lbm_kg': metrics['lbm_kg'],
      'impedance_index': metrics['impedance_index'],
      'body_score': metrics['body_score'],
      'ideal_weight_kg': metrics['ideal_weight_kg'],
      'ffmi': metrics['ffmi'],
      'smi': metrics['smi'],
      'subcutaneous_fat_kg': metrics['subcutaneous_fat_kg'],
      'whr': metrics['whr'],
      'whtr': metrics['whtr'],
      'source': impedance == null ? 'ble_weight' : 'ble',
    };

    final newId = await db.insertMeasurement(measurement);
    unawaited(CloudSync.instance.sync());
    await _exportPending();

    await _loadData();

    if (mounted && _user?['id'] == userId) {
      context.push('/composition?id=$newId');
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return I18nService.t('overview.greeting_morning');
    if (hour < 18) return I18nService.t('overview.greeting_afternoon');
    return I18nService.t('overview.greeting_evening');
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    // Listen for BLE completion to save measurement
    ref.listen<AsyncValue<BleState>>(bleStateProvider, (previous, next) {
      next.whenData((state) {
        if (state.status == BleStatus.complete && _weighRequested && !_hasSaved) {
          _weighRequested = false;
          _hasSaved = true;
          setState(() => _saving = true);
          _saveMeasurement(state).whenComplete(() {
            if (mounted) setState(() => _saving = false);
          });
        }
        if (state.status == BleStatus.error || state.status == BleStatus.idle) {
          _weighRequested = false;
        }
      });
    });

    final bleState = ref.watch(bleStateProvider);

    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.bgMain,
        body: Center(child: CircularProgressIndicator(color: AppColors.blue)),
      );
    }

    if (_user == null) {
      return _buildNoProfile(context);
    }

    return Scaffold(
      backgroundColor: AppColors.bgMain,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppColors.blue,
          child: SingleChildScrollView(
            physics: AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                _buildHeader(),
                SizedBox(height: 16),

                // Weight Hero Card
                if (_lastMeasurement != null) ...[
                  WeightHeroCard(
                    weightKg: (_lastMeasurement!['weight_kg'] as num).toDouble(),
                    deltaWeight: _prevMeasurement != null
                        ? ((_lastMeasurement!['weight_kg'] as num) -
                                (_prevMeasurement!['weight_kg'] as num))
                            .toDouble()
                        : null,
                    bmi: (_lastMeasurement!['bmi'] as num?)?.toDouble(),
                    onTap: () => context.push(
                        '/composition?id=${_lastMeasurement!['id']}'),
                  ),
                  if (_lastMeasurement!['health_saved'] == 1)
                    Icon(Icons.check, color: AppColors.green, semanticLabel: I18nService.t('health.saved')),
                  if (_weekMean != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(I18nService.t('trend.week').replaceAll('{kg}', _weekMean!.toStringAsFixed(1))),
                      subtitle: _weekDelta == null ? null : Text(I18nService.t('trend.delta').replaceAll('{kg}',
                          '${_weekDelta! > 0 ? "+" : ""}${_weekDelta!.toStringAsFixed(1)}')),
                    ),
                ] else ...[
                  _buildNoMeasurements(),
                ],
                SizedBox(height: 16),

                // Weigh Now Button
                _buildWeighButton(bleState),
                SizedBox(height: 16),

                // Goal Card (show even without measurements)
                if (_goals.isNotEmpty)
                  GoalCard(
                    goal: _goals.first,
                    currentWeight: _lastMeasurement != null
                        ? (_lastMeasurement!['weight_kg'] as num).toDouble()
                        : null,
                    idealWeight: _user?['height_cm'] != null
                        ? 22.0 * ((_user!['height_cm'] as num).toDouble() / 100.0) * ((_user!['height_cm'] as num).toDouble() / 100.0)
                        : null,
                    measurements: _allMeasurements,
                    onGoalUpdated: _loadData,
                  ),
                SizedBox(height: 16),

                // Quick Actions
                _buildQuickActions(),
                SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_greeting()}, ${_user?['name']?.toString().split(' ').first ?? ''}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(height: 2),
              Text(
                I18nService.t('overview.app_subtitle'),
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: I18nService.t('settings.title'),
          icon: Icon(Icons.settings_outlined, color: AppColors.blue, size: 27),
          onPressed: _saving ? null : () async {
            _weighRequested = false;
            await ref.read(bleServiceProvider).stopScan();
            if (!mounted) return;
            await context.push('/settings');
            if (mounted) await _loadData();
          },
        ),
      ],
    );
  }

  Widget _languagePicker() => DropdownButton<String>(
          value: I18nService.currentLanguage,
          items: [for (final entry in I18nService.languages.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value['name']!))],
          onChanged: (lang) {
            if (lang == null) return;
            I18nService.setLanguage(lang);
            _saveLang(lang);
            setState(() {});
          },
        );

  Future<void> _saveLang(String lang) async {
    if (_user != null) {
      await DatabaseHelper.instance
          .updateUser(_user!['id'] as int, {'language': lang});
    }
  }

  Widget _buildNoProfile(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgMain,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/icon/ic_launcher.png',
                    width: 120,
                    height: 120,
                  ),
                ),
                _languagePicker(),
                SizedBox(height: 24),
                Text(
                  'VScale',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  I18nService.t('overview.create_profile_cta'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                  ),
                ),
                SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      await context.push('/profile');
                      _loadData();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.blue,
                      foregroundColor: AppColors.onBlue,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      I18nService.t('overview.create_profile_btn'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoMeasurements() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.blueLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.monitor_weight_outlined,
              size: 32,
              color: AppColors.blue,
            ),
          ),
          SizedBox(height: 16),
          Text(
            I18nService.t('overview.no_measurements_title'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 8),
          Text(
            I18nService.t('overview.no_measurements_subtitle'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeighButton(AsyncValue<BleState> bleState) {
    String label = I18nService.t('overview.weigh_now_btn');
    Color bgColor = AppColors.blue;
    bool isDisabled = false;
    bool isComplete = false;
    int? rssi;
    bool searching = false;

    bleState.whenData((state) {
      rssi = state.rssi;
      switch (state.status) {
        case BleStatus.found:
        case BleStatus.scanning:
          searching = true;
          label = I18nService.t('overview.step_on_scale');
          bgColor = AppColors.purple;
          isDisabled = true;
          break;
        case BleStatus.measuring:
          label = I18nService.t('overview.measuring')
              .replaceAll('{weight}', state.weightKg?.toStringAsFixed(1) ?? '...');
          bgColor = AppColors.yellow;
          isDisabled = true;
          break;
        case BleStatus.stable:
          label = I18nService.t('weigh.wait')
              .replaceAll('{weight}', state.weightKg?.toStringAsFixed(2) ?? '');
          bgColor = AppColors.green;
          isDisabled = true;
          break;
        case BleStatus.complete:
          label = I18nService.t('overview.weigh_again');
          bgColor = AppColors.green;
          isComplete = true;
          break;
        case BleStatus.error:
          label = I18nService.t(state.errorMessage ?? 'common.error');
          bgColor = AppColors.red;
          break;
        default:
          break;
      }
    });

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: isDisabled || _saving
                ? null
                : () {
                    _hasSaved = false;
                    _weighRequested = true;
                    unawaited(ref.read(bleServiceProvider).startScan());
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: bgColor,
              foregroundColor: Colors.white,
              disabledBackgroundColor: bgColor.withValues(alpha: 0.8),
              disabledForegroundColor: Colors.white,
              padding: EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 4,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _BleSignal(rssi: rssi, searching: searching),
                const SizedBox(width: 12),
                Flexible(child: Text(label, textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800,
                    fontSize: 16, letterSpacing: 0.5))),
              ],
            ),
          ),
        ),
        if (searching && rssi == null)
          Padding(padding: const EdgeInsets.only(top: 4), child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(minHeight: 2, color: AppColors.blue,
              backgroundColor: AppColors.blueLight))),
        if (!isDisabled && !isComplete)
          Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              I18nService.t('overview.weigh_hint'),
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        _actionBtn(
          icon: Icons.history,
          label: I18nService.t('overview.quick_history'),
          onTap: () async {
            await context.push('/history');
            _loadData();
          },
        ),
        SizedBox(width: 12),
        _actionBtn(
          icon: Icons.analytics_outlined,
          label: I18nService.t('overview.quick_composition'),
          onTap: () async {
            await context.push('/composition');
            _loadData();
          },
        ),


      ],
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Icon(icon, color: AppColors.blue, size: 28),
              SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BleSignal extends StatelessWidget {
  const _BleSignal({required this.rssi, required this.searching});
  final int? rssi;
  final bool searching;
  @override
  Widget build(BuildContext context) {
    final count = BleService.signalBars(rssi);
    return Semantics(
      label: rssi == null ? 'BLE' : 'BLE $rssi dBm',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 22, child: Row(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 4; i++)
              AnimatedContainer(duration: const Duration(milliseconds: 240),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 7, height: 7.0 + i * 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: i < count ? 1 : .27),
                  borderRadius: BorderRadius.circular(2))),
          ],
        )),
        const SizedBox(height: 3),
        Text(rssi == null ? (searching ? 'BLE …' : 'BLE —') : '$rssi dBm',
          key: const ValueKey('ble-rssi'),
          style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}
