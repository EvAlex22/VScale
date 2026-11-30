import 'dart:io';
import 'package:flutter/services.dart';
import '../widgets/health_export_card.dart';
import '../services/cloud_sync.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../theme/app_theme.dart';
import '../services/i18n_service.dart';
import '../database/database_helper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _message;
  bool _isSuccess = false;
  static const _google = MethodChannel('com.bioscale/google');
  Map<String, String>? _account;
  bool _googleBusy = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isIOS) _restoreGoogle();
  }

  Future<void> _restoreGoogle() async {
    try {
      final account = await _google.invokeMapMethod<String, String>('restore');
      if (mounted) setState(() => _account = account);
    } catch (_) { /* Interactive sign-in remains available. */ }
  }

  Future<void> _toggleGoogle() async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      if (_account == null) {
        final account = await _google.invokeMapMethod<String, String>('signIn');
        if (mounted) setState(() => _account = account);
      } else {
        await CloudSync.instance.disable();
        await _google.invokeMethod<void>('signOut');
        if (mounted) setState(() => _account = null);
      }
    } catch (_) {
      if (mounted) _showMessage(I18nService.t('appearance.error'), false);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.bgMain,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_ios_new, size: 20),
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/');
                      }
                    },
                    color: AppColors.textPrimary,
                  ),
                  Text(
                    I18nService.t('settings.title'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 20),

              _sectionLabel(I18nService.t('appearance.title')),
              _buildCard([
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: AppTheme.mode,
                  builder: (context, mode, _) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in [
                        (ThemeMode.system, Icons.settings_brightness, 'appearance.system'),
                        (ThemeMode.light, Icons.light_mode_outlined, 'appearance.light'),
                        (ThemeMode.dark, Icons.dark_mode_outlined, 'appearance.dark'),
                      ])
                        ChoiceChip(
                          avatar: Icon(option.$2, size: 18),
                          label: Text(I18nService.t(option.$3)),
                          selected: mode == option.$1,
                          onSelected: (_) => AppTheme.setMode(option.$1),
                        ),
                    ],
                  ),
                ),
              ]),
              SizedBox(height: 20),
              // Language
              _sectionLabel(I18nService.t('settings.language')),
              _buildCard([
                Wrap(
                  alignment: WrapAlignment.center,
                  children: I18nService.languages.entries.map((entry) {
                    final isActive = entry.key == I18nService.currentLanguage;
                    return GestureDetector(
                      onTap: () async {
                        I18nService.setLanguage(entry.key);
                        final db = DatabaseHelper.instance;
                        final user = await db.getActiveUser();
                        if (user != null) {
                          await db.updateUser(user['id'] as int, {'language': entry.key});
                        }
                        setState(() {});
                      },
                      child: Container(
                        margin: EdgeInsets.symmetric(horizontal: 6),
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isActive ? AppColors.blue : AppColors.borderLight,
                            width: 2,
                          ),
                          color: isActive ? AppColors.blueLight : Colors.transparent,
                        ),
                        child: Column(
                          children: [
                            Text(entry.value['flag']!, style: TextStyle(fontSize: 24)),
                            SizedBox(height: 4),
                            Text(
                              entry.value['name']!,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isActive ? AppColors.blue : AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ]),
              SizedBox(height: 20),

              if (Platform.isIOS) ...[
                _sectionLabel(I18nService.t('appearance.google')),
                _buildCard([
                  if (_account != null) Text(_account!['email'] ?? ''),
                  if (_googleBusy)
                    LinearProgressIndicator()
                  else
                    _actionButton(_account == null ? I18nService.t('appearance.signin') : I18nService.t('appearance.signout'), Icons.account_circle_outlined, _toggleGoogle),
                ]),
                SizedBox(height: 20),
                if (Platform.isIOS) ...[
                  _buildCard([_CloudCard()]),
                  const SizedBox(height: 20),
                ],
                _buildCard([HealthExportCard()]),
                SizedBox(height: 20),
              ],

              // Data Management
              _sectionLabel(I18nService.t('settings.manage_data')),
              _buildCard([
                _actionButton(
                  I18nService.t('settings.export_csv'),
                  Icons.description_outlined,
                  _exportCsv,
                ),
                Divider(height: 1),
                _actionButton(
                  I18nService.t('settings.clear_history'),
                  Icons.delete_sweep_outlined,
                  _clearHistory,
                  color: AppColors.yellow,
                ),
              ]),
              SizedBox(height: 20),

              // Privacy
              _sectionLabel(I18nService.t('settings.privacy')),
              _buildCard([
                Text(
                  I18nService.t('settings.privacy_text'),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _deleteAllData,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.red,
                      side: BorderSide(color: AppColors.red),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(I18nService.t('settings.delete_all_btn')),
                  ),
                ),
              ]),
              SizedBox(height: 20),

              // About
              _sectionLabel(I18nService.t('settings.about')),
              _buildCard([
                Text(
                  'VScale v1.7.0',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  I18nService.t('settings.about_desc'),
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                SizedBox(height: 4),
                Text(
                  I18nService.t('settings.about_copyright'),
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ]),

              // Message
              if (_message != null) ...[
                SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isSuccess ? AppColors.greenLight : AppColors.redLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _isSuccess ? AppColors.green : AppColors.red,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
              SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textMuted,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _actionButton(String text, IconData icon, VoidCallback onTap, {Color? color}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color ?? AppColors.blue),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color ?? AppColors.textPrimary,
                ),
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  Future<void> _exportCsv() async {
    final db = DatabaseHelper.instance;
    final user = await db.getActiveUser();
    if (user == null) {
      _showMessage(I18nService.t('settings.no_active_profile'), false);
      return;
    }
    final path = await db.exportCsv(user['id'] as int);
    await Share.shareXFiles([XFile(path)]);
    _showMessage(I18nService.t('settings.csv_exported').replaceAll('{path}', path), true);
  }

  Future<void> _clearHistory() async {
    final confirmed = await _confirmDialog(
      I18nService.t('history.delete_title'),
      I18nService.t('history.delete_confirm'),
    );
    if (confirmed != true) return;
    final db = DatabaseHelper.instance;
    final user = await db.getActiveUser();
    if (user != null) {
      await db.clearHistory(user['id'] as int);
      await CloudSync.instance.sync();
      _showMessage(I18nService.t('settings.history_cleared'), true);
    }
  }

  Future<void> _deleteAllData() async {
    final confirmed = await _confirmDialog(
      I18nService.t('settings.delete_all_title'),
      '${I18nService.t('settings.delete_all_confirm')}\n\n${I18nService.t('settings.delete_all_warning')}',
      destructive: true,
    );
    if (confirmed != true) return;
    await CloudSync.instance.disable();
    await DatabaseHelper.instance.deleteAllData();
    await CloudSync.instance.resetLocalBaseline();
    _showMessage(I18nService.t('settings.all_deleted'), true);
  }

  Future<bool?> _confirmDialog(String title, String content, {bool destructive = false}) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(I18nService.t('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: destructive ? TextButton.styleFrom(foregroundColor: AppColors.red) : null,
            child: Text(destructive
                ? I18nService.t('settings.delete_all_btn_confirm')
                : I18nService.t('common.delete')),
          ),
        ],
      ),
    );
  }

  void _showMessage(String msg, bool success) {
    setState(() {
      _message = msg;
      _isSuccess = success;
    });
    Future.delayed(Duration(seconds: 4), () {
      if (mounted) setState(() => _message = null);
    });
  }
}


class _CloudCard extends StatelessWidget {
  static final cloud = CloudSync.instance;

  Future<void> _toggle(BuildContext context) async {
    if (cloud.enabled.value) {
      await cloud.disable();
      return;
    }
    final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(I18nService.t('cloud.title')),
      content: Text(I18nService.t('cloud.consent')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false),
          child: Text(I18nService.t('common.cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, true),
          child: Text(I18nService.t('cloud.enable'))),
      ],
    ));
    if (accepted == true) await cloud.enable();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: cloud.enabled,
    builder: (context, enabled, _) => ValueListenableBuilder<String>(
      valueListenable: cloud.status,
      builder: (context, status, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(contentPadding: EdgeInsets.zero,
            secondary: Icon(Icons.cloud_outlined, color: AppColors.blue),
            title: Text(I18nService.t('cloud.title')),
            subtitle: Text(I18nService.t(status)),
            value: enabled,
            onChanged: status == 'cloud.syncing' ? null : (_) => _toggle(context)),
          if (enabled)
            TextButton.icon(onPressed: status == 'cloud.syncing' ? null : cloud.sync,
              icon: const Icon(Icons.sync), label: Text(I18nService.t('cloud.now'))),
        ],
      ),
    ),
  );
}
