import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../database/database_helper.dart';
import '../services/health_export.dart';
import '../services/i18n_service.dart';

class HealthExportCard extends StatefulWidget {
  const HealthExportCard({super.key});

  @override
  State<HealthExportCard> createState() => _HealthExportCardState();
}

class _HealthExportCardState extends State<HealthExportCard> {
  final _db = DatabaseHelper.instance;
  Map<String, dynamic>? _profile;
  int? _linkedId;
  bool _busy = true;
  String? _status;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await _db.getActiveUser();
    final linked = await _db.healthProfileId();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _linkedId = linked;
      _busy = false;
    });
  }

  Future<void> _toggle(bool enable) async {
    setState(() { _busy = true; _status = null; });
    try {
      if (enable && !await HealthExport.authorize()) {
        if (mounted) setState(() => _status = I18nService.t('health.permission'));
        return;
      }
      await _db.setHealthProfile(_profile!['id'] as int, enable);
      await _loadProfile();
    } on PlatformException catch (error) {
      if (mounted) setState(() => _status = error.message ?? I18nService.t('health.permission'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retry() async {
    setState(() { _busy = true; _status = null; });
    try {
      await HealthExport.sync();
      if (mounted) setState(() => _status = I18nService.t('health.done'));
    } on PlatformException catch (error) {
      if (mounted) setState(() => _status = error.message ?? I18nService.t('health.permission'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shortcut() async {
    if (_busy) return;
    setState(() { _busy = true; _status = null; });
    try {
      final profile = await _db.getActiveUser();
      if (profile == null || !mounted) return;
      final rows = await _db.getMeasurements(profile['id'] as int, limit: 1);
      if (!mounted) return;
      if (rows.isEmpty) {
        setState(() => _status = I18nService.t('health.shortcut_empty'));
        return;
      }
      final row = rows.first;
      if (row['health_saved'] == 1) {
        setState(() => _status = I18nService.t('health.shortcut_already'));
        return;
      }
      final date = DateTime.tryParse(row['measured_at']?.toString() ?? '');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(I18nService.t('health.shortcut')),
          content: Text(
            "${profile['name']} · ${row['weight_kg']} kg\n"
            "${date == null ? '' : MaterialLocalizations.of(ctx).formatFullDate(date.toLocal())} "
            "${date == null ? '' : MaterialLocalizations.of(ctx).formatTimeOfDay(TimeOfDay.fromDateTime(date.toLocal()))}\n\n"
            "${I18nService.t('health.shortcut_confirm')}"),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(I18nService.t('common.cancel'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(I18nService.t('health.shortcut_open'))),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await HealthExport.openShortcut(row);
      if (mounted) setState(() => _status = I18nService.t('health.shortcut_check'));
    } catch (_) {
      if (mounted) setState(() => _status = I18nService.t('health.shortcut_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final linked = profile != null && profile['id'] == _linkedId;
    final other = _linkedId != null && !linked;
    final description = other ? I18nService.t('health.other')
        : profile == null ? I18nService.t('settings.no_active_profile')
        : I18nService.t('health.profile').replaceAll('{name}', profile['name'] as String);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Apple Health'),
        subtitle: Text(description),
        value: linked,
        onChanged: _busy || other || profile == null ? null : _toggle,
      ),
      if (linked)
        TextButton(onPressed: _busy ? null : _retry, child: Text(I18nService.t('health.retry'))),
      const Divider(),
      Text(I18nService.t('health.shortcut_hint')),
      TextButton.icon(
        onPressed: _busy || other || profile == null ? null : _shortcut,
        icon: const Icon(Icons.shortcut),
        label: Text(I18nService.t('health.shortcut')),
      ),
      if (_status != null) Text(_status!),
    ]);
  }
}
