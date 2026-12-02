import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../services/cloud_sync.dart';
import '../services/i18n_service.dart';
import '../database/database_helper.dart';
import 'settings_screen.dart';

enum _ProfileMode { list, editForm, newForm }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _waistController = TextEditingController();
  final _hipController = TextEditingController();

  List<Map<String, dynamic>> _users = [];
  int? _selectedUserId;
  int? _activeUserId;
  bool _loadingProfiles = true;
  String _sex = 'M';
  String _activity = 'moderate';
  _ProfileMode _mode = _ProfileMode.list;
  bool _isFirstLoad = true;
  static const _google = MethodChannel('com.bioscale/google');
  bool _googleReady = false;
  bool _googleBusy = true;
  String? _email;
  String? _pendingGoogleId;

  Future<void> _restoreGoogle() async {
    if (!Platform.isIOS) return;
    try {
      final ready = await _google.invokeMethod<bool>('configured') ?? false;
      final identity = ready ? await _google.invokeMapMethod<String, String>('restore') : null;
      if (mounted) setState(() { _googleReady = ready; _email = identity?['email']; });
    } catch (_) {
      if (mounted) setState(() => _googleReady = false);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Future<void> _accountAction() async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      if (_email != null) {
        await CloudSync.instance.disable();
        await _google.invokeMethod<void>('signOut');
        if (mounted) setState(() { _email = null; _pendingGoogleId = null; });
        return;
      }
      final identity = await _google.invokeMapMethod<String, String>('signIn');
      if (!mounted || identity == null) return;
      final id = identity['id']!;
      final db = DatabaseHelper.instance;
      final users = await db.getUsers();
      if (!mounted) return;
      setState(() => _email = identity['email']);
      final linked = users.where((u) => u['google_id'] == id).firstOrNull;
      if (linked != null) {
        await db.setActiveUser(linked['id'] as int);
        await _loadUsers();
        return;
      } else {
        // On a fresh installation let the user restore the cloud dataset first.
        if (users.isEmpty) return;
        final active = await db.getActiveUser();
        if (!mounted) return;
        if (active != null && active['google_id'] == null && _mode != _ProfileMode.newForm) {
          final link = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: Text(I18nService.t('google.link').replaceAll('{name}', active['name'] as String)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(I18nService.t('profile.new_profile'))),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(I18nService.t('common.save'))),
            ],
          ));
          if (!mounted || link == null) return;
          if (link) {
            await db.updateUser(active['id'] as int, {'google_id': id});
            await _loadUsers();
            return;
          }
        }
        _openNewForm();
        setState(() {
          _pendingGoogleId = id;
          _nameController.text = identity['name'] ?? '';
        });
      }
    } on PlatformException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? I18nService.t('common.error'))));
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    CloudSync.instance.dataVersion.addListener(_cloudChanged);
    _loadUsers();
    _restoreGoogle();
  }

  void _cloudChanged() {
    if (mounted) unawaited(_loadUsers());
  }

  Future<void> _loadUsers() async {
    final db = DatabaseHelper.instance;
    final users = await db.getUsers();
    final active = await db.getActiveUser();
    if (!mounted) return;
    setState(() {
      final wasEmpty = _users.isEmpty;
      _users = users;
      _activeUserId = active?['id'] as int?;
      _loadingProfiles = false;
      if (_users.isEmpty) {
        if (_isFirstLoad || !wasEmpty) _clearForm();
        _mode = _ProfileMode.newForm;
      } else if (_isFirstLoad || wasEmpty || _mode == _ProfileMode.list) {
        _mode = _ProfileMode.list;
        _selectedUserId = _activeUserId;
      } else if (_mode == _ProfileMode.editForm &&
          !_users.any((u) => u['id'] == _selectedUserId)) {
        _mode = _ProfileMode.list;
        _selectedUserId = _activeUserId;
      }
      _isFirstLoad = false;
    });
  }

  void _loadUserData(Map<String, dynamic> user) {
    _nameController.text = user['name']?.toString() ?? '';
    _sex = user['sex']?.toString() ?? 'M';
    _ageController.text = (user['age'] ?? '').toString();
    _heightController.text = (user['height_cm'] ?? '').toString();
    _activity = user['activity_level']?.toString() ?? 'moderate';
    _waistController.text = user['waist_cm']?.toString() ?? '';
    _hipController.text = user['hip_cm']?.toString() ?? '';
  }

  void _clearForm() {
    _pendingGoogleId = null;
    _nameController.clear();
    _sex = 'M';
    _ageController.text = '30';
    _heightController.text = '170';
    _activity = 'moderate';
    _waistController.clear();
    _hipController.clear();
    _selectedUserId = null;
  }

  void _openEditForm(Map<String, dynamic> user) {
    setState(() {
      _selectedUserId = user['id'] as int;
      _loadUserData(user);
      _mode = _ProfileMode.editForm;
    });
  }

  void _openNewForm() {
    setState(() {
      _clearForm();
      _mode = _ProfileMode.newForm;
    });
  }

  Future<void> _saveProfile() async {
    final db = DatabaseHelper.instance;
    final data = {
      if (_pendingGoogleId != null) 'google_id': _pendingGoogleId,
      'name': _nameController.text.isEmpty ? I18nService.t('profile.name_placeholder') : _nameController.text,
      'sex': _sex,
      'age': int.tryParse(_ageController.text) ?? 30,
      'height_cm': double.tryParse(_heightController.text) ?? 170.0,
      'activity_level': _activity,
      'waist_cm': double.tryParse(_waistController.text),
      'hip_cm': double.tryParse(_hipController.text),
      'is_active': 1,
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (_selectedUserId != null) {
      await db.updateUser(_selectedUserId!, data);
    } else {
      data['created_at'] = DateTime.now().toIso8601String();
      data['language'] = I18nService.currentLanguage;
      final id = await db.insertUser(data);
      _selectedUserId = id;
    }

    await db.setActiveUser(_selectedUserId!);
    if (mounted) {
      setState(() => _mode = _ProfileMode.list);
      await _loadUsers();
      unawaited(CloudSync.instance.sync());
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
              _buildHeader(),
              const SizedBox(height: 12),
              if (_loadingProfiles)
                const Center(child: CircularProgressIndicator())
              else ...[
                if (_mode == _ProfileMode.list)
                  _buildProfileList()
                else if (_users.isNotEmpty)
                  _buildForm(),
                // Keep sign-in and restoration available before the first profile.
                if (_mode == _ProfileMode.list || _users.isEmpty) ...[
                  if (Platform.isIOS) ...[
                    if (_users.isNotEmpty) const SizedBox(height: 20),
                    _buildCard([
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.account_circle_outlined, color: AppColors.blue),
                        title: Text(I18nService.t('appearance.google')),
                        subtitle: Text(_email ?? I18nService.t(_googleReady ? 'google.signin' : 'google.setup')),
                        trailing: _googleBusy
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.chevron_right),
                        onTap: _googleReady && !_googleBusy ? _accountAction : null,
                      ),
                    ]),
                    const SizedBox(height: 20),
                  ],
                  if (_users.isEmpty) ...[
                    Text(I18nService.t('profile.new_profile'), style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    const SizedBox(height: 8),
                    _buildForm(),
                    const SizedBox(height: 20),
                  ],
                  SettingsPanel(activeUserId: _activeUserId, onDataChanged: _loadUsers),
                ],
              ],
              SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    String title;
    if (_users.isEmpty) {
      title = I18nService.t('combined.title');
    } else if (_mode == _ProfileMode.editForm) {
      title = I18nService.t('profile.title');
    } else if (_mode == _ProfileMode.newForm) {
      title = I18nService.t('profile.new_profile');
    } else {
      title = I18nService.t('combined.title');
    }

    return Row(
      children: [
        IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () {
            if (_mode != _ProfileMode.list && _users.isNotEmpty) {
              setState(() => _mode = _ProfileMode.list);
            } else if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
          color: AppColors.textPrimary,
        ),
        Expanded(child: Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        )),
      ],
    );
  }

  Widget _buildProfileList() {
    return Column(
      children: [
        // Manage Profiles card
        _buildCard([
          Row(
            children: [
              Icon(Icons.people_outline, size: 20, color: AppColors.blue),
              SizedBox(width: 8),
              Text(
                I18nService.t('profile.manage'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          ..._users.map((user) {
            final isActive = user['id'] == _activeUserId;
            return Container(
              margin: EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isActive ? AppColors.blueLight : AppColors.bgMain,
                borderRadius: BorderRadius.circular(12),
                border: isActive
                    ? Border.all(color: AppColors.blue.withValues(alpha: 0.3))
                    : Border.all(color: AppColors.borderLight),
              ),
              child: ListTile(
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: isActive ? AppColors.blue : AppColors.borderLight,
                  child: Text(
                    ((user['name']?.toString() ?? '').trim().isEmpty ? '?' : user['name'].toString().trim()[0]).toUpperCase(),
                    style: TextStyle(
                      color: isActive ? Colors.white : AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                title: Text(
                  user['name']?.toString() ?? '',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isActive)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.green.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          I18nService.t('profile.active_badge'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.green,
                          ),
                        ),
                      ),
                    SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _openEditForm(user),
                      child: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                onTap: () async {
                  final db = DatabaseHelper.instance;
                  await db.setActiveUser(user['id'] as int);
                  if (mounted) setState(() {
                    _activeUserId = user['id'] as int;
                    _selectedUserId = _activeUserId;
                  });
                },
              ),
            );
          }),
        ]),
        SizedBox(height: 12),

        // New Profile button
        GestureDetector(
          onTap: _openNewForm,
          child: _buildCard([
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_add_outlined, size: 22, color: AppColors.blue),
                SizedBox(width: 10),
                Text(
                  I18nService.t('profile.new_profile'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.blue,
                  ),
                ),
              ],
            ),
          ]),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return _buildCard([
      _formLabel(I18nService.t('profile.name')),
      TextField(
        controller: _nameController,
        decoration: _inputDecoration(
          hint: I18nService.t('profile.name_placeholder'),
        ),
      ),
      SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel(I18nService.t('profile.sex')),
                DropdownButtonFormField<String>(
                  key: ValueKey('sex_$_sex'),
                  initialValue: _sex,
                  items: [
                    DropdownMenuItem(value: 'M', child: Text(I18nService.t('profile.male'))),
                    DropdownMenuItem(value: 'F', child: Text(I18nService.t('profile.female'))),
                  ],
                  onChanged: (v) => setState(() => _sex = v ?? 'M'),
                  decoration: _inputDecoration(),
                ),
              ],
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel(I18nService.t('profile.age')),
                TextField(
                  controller: _ageController,
                  keyboardType: TextInputType.number,
                  decoration: _inputDecoration(),
                ),
              ],
            ),
          ),
        ],
      ),
      SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel(I18nService.t('profile.height')),
                TextField(
                  controller: _heightController,
                  keyboardType: TextInputType.number,
                  decoration: _inputDecoration(),
                ),
              ],
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _formLabel(I18nService.t('profile.activity')),
                DropdownButtonFormField<String>(
                  key: ValueKey('activity_$_activity'),
                  initialValue: _activity,
                  items: [
                    DropdownMenuItem(value: 'sedentary', child: Text(I18nService.t('profile.activity_sedentary'))),
                    DropdownMenuItem(value: 'light', child: Text(I18nService.t('profile.activity_light'))),
                    DropdownMenuItem(value: 'moderate', child: Text(I18nService.t('profile.activity_moderate'))),
                    DropdownMenuItem(value: 'intense', child: Text(I18nService.t('profile.activity_intense'))),
                    DropdownMenuItem(value: 'athlete', child: Text(I18nService.t('profile.activity_athlete'))),
                  ],
                  onChanged: (v) => setState(() => _activity = v ?? 'moderate'),
                  decoration: _inputDecoration(),
                  isExpanded: true,
                ),
              ],
            ),
          ),
        ],
      ),
      SizedBox(height: 20),
      _formLabel(I18nService.t('profile.optional_measures')),
      Text(
        I18nService.t('profile.optional_desc'),
        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
      SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _waistController,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration(hint: I18nService.t('profile.waist')),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _hipController,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration(hint: I18nService.t('profile.hip')),
            ),
          ),
        ],
      ),
      SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _saveProfile,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            foregroundColor: Colors.white,
            padding: EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            I18nService.t('profile.save_btn'),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ),
      ),
    ]);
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

  Widget _formLabel(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textLabel,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.borderLight),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.borderLight),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.blue, width: 2),
      ),
      filled: true,
      fillColor: AppColors.bgMain,
    );
  }

  @override
  void dispose() {
    CloudSync.instance.dataVersion.removeListener(_cloudChanged);
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _waistController.dispose();
    _hipController.dispose();
    super.dispose();
  }
}
