import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/auth/app_auth_provider.dart';
import '../../core/data/dtos/settings_dto.dart';
import '../../core/network/api_exception.dart';
import '../../core/providers/branch_context_service.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

const _currencies = ['INR', 'USD', 'EUR', 'GBP', 'AED', 'CAD', 'AUD', 'JPY'];
const _timezones = [
  'Asia/Kolkata',
  'UTC',
  'America/New_York',
  'America/Chicago',
  'America/Los_Angeles',
  'Europe/London',
  'Asia/Dubai',
  'Asia/Singapore',
  'Australia/Sydney',
];
const _locales = ['en-IN', 'en-US', 'en-GB', 'ar-AE'];
const _sounds = ['BEEP_01', 'CHIME_01', 'BELL_01', 'SILENT'];
const _paperWidths = ['80mm', '58mm'];

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _gstCtrl = TextEditingController();
  final _taxRateCtrl = TextEditingController(text: '5.00');
  final _serviceChargeCtrl = TextEditingController(text: '0.00');
  final _kitchenPrinterCtrl = TextEditingController();
  final _counterPrinterCtrl = TextEditingController();
  final _billingPrinterCtrl = TextEditingController();

  String? _selectedBranchId;
  bool _isSaving = false;
  int _hydrationEpoch = 0;

  bool _notifyNewOrder = true;
  bool _notifyOrderReady = true;
  bool _notifyLowStock = false;
  bool _notifyRevenue = false;
  bool _printReceipt = true;
  bool _autoAccept = false;
  bool _qrAutoAssign = true;
  String _confirmationSound = 'BEEP_01';
  String _currencyCode = 'USD';
  String _timezone = 'UTC';
  String _locale = 'en-US';
  String _printerPaperWidth = '80mm';

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(currentBranchProvider.future);
      await _loadScope(null, forceRefresh: false);
    });
  }

  @override
  void dispose() {
    _gstCtrl.dispose();
    _taxRateCtrl.dispose();
    _serviceChargeCtrl.dispose();
    _kitchenPrinterCtrl.dispose();
    _counterPrinterCtrl.dispose();
    _billingPrinterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadScope(String? branchId, {bool forceRefresh = false}) async {
    setState(() => _selectedBranchId = branchId);
    await ref
        .read(settingsProvider.notifier)
        .fetchSettings(branchId: branchId, forceRefresh: forceRefresh);
    if (!mounted) return;
    final dto = ref.read(activeSettingsProvider(branchId));
    if (dto != null) {
      _applyDto(dto);
    }
  }

  void _applyDto(TenantSettingsDto dto) {
    setState(() {
      _hydrationEpoch++;
      _notifyNewOrder = dto.notifyNewOrder;
      _notifyOrderReady = dto.notifyOrderReady;
      _notifyLowStock = dto.notifyLowStock;
      _notifyRevenue = dto.notifyRevenue;
      _printReceipt = dto.printReceipt;
      _autoAccept = dto.autoAccept;
      _qrAutoAssign = dto.qrAutoAssign;
      _confirmationSound = dto.confirmationSound;
      _currencyCode = dto.currencyCode;
      _timezone = dto.timezone;
      _locale = dto.locale;
      _printerPaperWidth = dto.printerPaperWidth;
      _gstCtrl.text = dto.gstNumber;
      _taxRateCtrl.text = (dto.defaultTaxBasisPoints / 100.0).toStringAsFixed(2);
      _serviceChargeCtrl.text =
          (dto.serviceChargeBasisPoints / 100.0).toStringAsFixed(2);
      _kitchenPrinterCtrl.text = dto.kitchenPrinterIp;
      _counterPrinterCtrl.text = dto.counterPrinterIp;
      _billingPrinterCtrl.text = dto.billingPrinterIp;
    });
  }

  String? _validatePercent(String? raw, String label) {
    final val = double.tryParse((raw ?? '').trim());
    if (val == null || val < 0 || val > 100) {
      return '$label must be between 0 and 100';
    }
    return null;
  }

  Future<void> _saveSettings() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final tenantId = ref.read(appContextProvider)?.tenant.id;
    if (tenantId == null || tenantId.isEmpty) {
      _showSnack('No active tenant found.', Colors.red);
      return;
    }

    final current = ref.read(activeSettingsProvider(_selectedBranchId));
    final taxRate = double.tryParse(_taxRateCtrl.text.trim()) ?? 5.0;
    final serviceRate = double.tryParse(_serviceChargeCtrl.text.trim()) ?? 0.0;

    final payload = TenantSettingsDto(
      tenantId: tenantId,
      branchId: _selectedBranchId,
      notifyNewOrder: _notifyNewOrder,
      notifyOrderReady: _notifyOrderReady,
      notifyLowStock: _notifyLowStock,
      notifyRevenue: _notifyRevenue,
      printReceipt: _printReceipt,
      autoAccept: _autoAccept,
      confirmationSound: _confirmationSound,
      qrAutoAssign: _qrAutoAssign,
      gstNumber: _gstCtrl.text.trim(),
      defaultTaxBasisPoints: (taxRate * 100).round(),
      serviceChargeBasisPoints: (serviceRate * 100).round(),
      currencyCode: _currencyCode,
      timezone: _timezone,
      locale: _locale,
      kitchenPrinterIp: _kitchenPrinterCtrl.text.trim(),
      counterPrinterIp: _counterPrinterCtrl.text.trim(),
      billingPrinterIp: _billingPrinterCtrl.text.trim(),
      printerPaperWidth: _printerPaperWidth,
      updatedAt: DateTime.now().toUtc(),
      versionNum: current?.versionNum ?? 1,
    );

    setState(() => _isSaving = true);
    final result = await ref
        .read(settingsProvider.notifier)
        .updateSettings(payload);
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (result is Success<TenantSettingsDto>) {
      _applyDto(result.value);
      _showSnack('System settings saved.', const Color(0xFF10B981));
    } else if (result is Failure<TenantSettingsDto>) {
      if (result.error.code == ApiErrorCode.conflict) {
        final refreshed = ref.read(activeSettingsProvider(_selectedBranchId));
        if (refreshed != null) _applyDto(refreshed);
        _showSnack(
          'Settings were updated elsewhere. Reloaded latest values.',
          AppColors.warning,
        );
      } else {
        _showSnack(result.error.message, AppTheme.error);
      }
    }
  }

  void _showSnack(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    final cachedDto = ref.watch(activeSettingsProvider(_selectedBranchId));
    ref.watch(currentBranchProvider);
    final branches = ref.read(currentBranchProvider.notifier).availableBranches;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final subtitleColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final cardColor = isDark
        ? AppColors.darkSurface
        : AppTheme.surfaceContainerLowest;
    final borderColor = isDark
        ? AppColors.darkBorder
        : AppTheme.surfaceContainerHigh;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppTheme.background,
      appBar: AppBar(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textColor),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/admin/dashboard');
            }
          },
        ),
        title: Text(
          'System Settings',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
        actions: [
          if (_isSaving)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton.icon(
              onPressed: cachedDto == null ? null : _saveSettings,
              icon: const Icon(Icons.save_rounded, size: 18),
              label: Text(
                'SAVE',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.sp,
                ),
              ),
              style: TextButton.styleFrom(foregroundColor: AppTheme.primary),
            ),
        ],
      ),
      body: settingsState.isLoading && cachedDto == null
          ? const Center(child: CircularProgressIndicator())
          : settingsState.error != null && cachedDto == null
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 48.r,
                      color: AppTheme.error,
                    ),
                    SizedBox(height: 12.h),
                    Text(
                      settingsState.error!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(color: textColor),
                    ),
                    SizedBox(height: 16.h),
                    ElevatedButton(
                      onPressed: () =>
                          _loadScope(_selectedBranchId, forceRefresh: true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 40.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  _sectionHeader('CONFIGURATION SCOPE', subtitleColor),
                  SizedBox(height: 8.h),
                  _card(
                    cardColor,
                    borderColor,
                    Padding(
                      padding: EdgeInsets.all(16.r),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String?>(
                            key: ValueKey('scope-$_selectedBranchId'),
                            initialValue: _selectedBranchId,
                            isExpanded: true,
                            decoration: _fieldDecoration(
                              'Target Scope',
                              isDark,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Tenant Defaults (All Branches)'),
                              ),
                              ...branches.map(
                                (b) => DropdownMenuItem<String?>(
                                  value: b.id,
                                  child: Text('Branch: ${b.name}'),
                                ),
                              ),
                            ],
                            onChanged: (val) =>
                                _loadScope(val, forceRefresh: true),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            _selectedBranchId == null
                                ? 'Default settings inherited by every branch unless overridden.'
                                : 'Branch overrides inherit unset options from Tenant Defaults.',
                            style: GoogleFonts.inter(
                              fontSize: 11.sp,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 20.h),

                  _sectionHeader('LOCALIZATION & CURRENCY', subtitleColor),
                  SizedBox(height: 8.h),
                  _card(
                    cardColor,
                    borderColor,
                    Padding(
                      padding: EdgeInsets.all(16.r),
                      child: Column(
                        children: [
                          _buildDropdown(
                            keyId: 'currency-$_hydrationEpoch',
                            label: 'Currency',
                            value: _currencyCode,
                            options: _currencies,
                            isDark: isDark,
                            onChanged: (v) =>
                                setState(() => _currencyCode = v),
                          ),
                          SizedBox(height: 12.h),
                          _buildDropdown(
                            keyId: 'tz-$_hydrationEpoch',
                            label: 'Timezone',
                            value: _timezone,
                            options: _timezones,
                            isDark: isDark,
                            onChanged: (v) => setState(() => _timezone = v),
                          ),
                          SizedBox(height: 12.h),
                          _buildDropdown(
                            keyId: 'locale-$_hydrationEpoch',
                            label: 'Locale',
                            value: _locale,
                            options: _locales,
                            isDark: isDark,
                            onChanged: (v) => setState(() => _locale = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 20.h),

                  _sectionHeader('TAX & COMPLIANCE PROFILES', subtitleColor),
                  SizedBox(height: 8.h),
                  _card(
                    cardColor,
                    borderColor,
                    Column(
                      children: [
                        Padding(
                          padding: EdgeInsets.all(16.r),
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _gstCtrl,
                                decoration: _fieldDecoration(
                                  'GST / Tax Registration Number',
                                  isDark,
                                ),
                                style: GoogleFonts.jetBrainsMono(
                                  color: textColor,
                                ),
                              ),
                              SizedBox(height: 12.h),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _taxRateCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      validator: (v) =>
                                          _validatePercent(v, 'Default Tax'),
                                      decoration: _fieldDecoration(
                                        'Default Tax (%)',
                                        isDark,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 12.w),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _serviceChargeCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      validator: (v) =>
                                          _validatePercent(v, 'Service Charge'),
                                      decoration: _fieldDecoration(
                                        'Service Charge (%)',
                                        isDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: borderColor),
                        ListTile(
                          leading: Icon(
                            Icons.percent_rounded,
                            color: AppTheme.primary,
                          ),
                          title: Text(
                            'Manage CGST / SGST / VAT Tax Matrix',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.sp,
                              color: textColor,
                            ),
                          ),
                          subtitle: Text(
                            'Configure itemized tax profiles & multi-rate rules',
                            style: GoogleFonts.inter(
                              fontSize: 11.sp,
                              color: subtitleColor,
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/admin/taxes'),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20.h),

                  _sectionHeader('OPERATIONAL CONFIGURATIONS', subtitleColor),
                  SizedBox(height: 8.h),
                  _card(
                    cardColor,
                    borderColor,
                    Column(
                      children: [
                        _switchTile(
                          title: 'Auto-Accept Orders',
                          subtitle:
                              'Automatically confirm incoming customer orders',
                          value: _autoAccept,
                          onChanged: (v) => setState(() => _autoAccept = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                        Divider(height: 1, color: borderColor),
                        _switchTile(
                          title: 'QR Auto-Assign',
                          subtitle: 'Map table QR tokens automatically',
                          value: _qrAutoAssign,
                          onChanged: (v) => setState(() => _qrAutoAssign = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                        Divider(height: 1, color: borderColor),
                        Padding(
                          padding: EdgeInsets.all(16.r),
                          child: _buildDropdown(
                            keyId: 'sound-$_hydrationEpoch',
                            label: 'Confirmation Sound Alarm',
                            value: _confirmationSound,
                            options: _sounds,
                            isDark: isDark,
                            onChanged: (v) =>
                                setState(() => _confirmationSound = v),
                          ),
                        ),
                        Divider(height: 1, color: borderColor),
                        _switchTile(
                          title: 'New Order Alerts',
                          subtitle: 'Notify staff when new orders arrive',
                          value: _notifyNewOrder,
                          onChanged: (v) =>
                              setState(() => _notifyNewOrder = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                        Divider(height: 1, color: borderColor),
                        _switchTile(
                          title: 'Order Ready Alerts',
                          subtitle: 'Notify waitstaff when kitchen marks ready',
                          value: _notifyOrderReady,
                          onChanged: (v) =>
                              setState(() => _notifyOrderReady = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                        Divider(height: 1, color: borderColor),
                        _switchTile(
                          title: 'Low Stock Alerts',
                          subtitle:
                              'Alert when menu ingredients fall below threshold',
                          value: _notifyLowStock,
                          onChanged: (v) =>
                              setState(() => _notifyLowStock = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                        Divider(height: 1, color: borderColor),
                        _switchTile(
                          title: 'Daily Revenue Summary',
                          subtitle: 'Send end-of-day revenue digest',
                          value: _notifyRevenue,
                          onChanged: (v) =>
                              setState(() => _notifyRevenue = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20.h),

                  _sectionHeader('RECEIPT PRINTER MANAGEMENT', subtitleColor),
                  SizedBox(height: 8.h),
                  _card(
                    cardColor,
                    borderColor,
                    Column(
                      children: [
                        _switchTile(
                          title: 'Auto-Print Receipts',
                          subtitle:
                              'Automatically dispatch thermal print jobs on order/bill',
                          value: _printReceipt,
                          onChanged: (v) => setState(() => _printReceipt = v),
                          textColor: textColor,
                          subtitleColor: subtitleColor,
                        ),
                        Divider(height: 1, color: borderColor),
                        Padding(
                          padding: EdgeInsets.all(16.r),
                          child: Column(
                            children: [
                              _buildDropdown(
                                keyId: 'paper-$_hydrationEpoch',
                                label: 'Thermal Paper Width',
                                value: _printerPaperWidth,
                                options: _paperWidths,
                                isDark: isDark,
                                onChanged: (v) =>
                                    setState(() => _printerPaperWidth = v),
                              ),
                              SizedBox(height: 12.h),
                              TextFormField(
                                controller: _kitchenPrinterCtrl,
                                decoration: _fieldDecoration(
                                  'Kitchen Printer (IP or USB Name)',
                                  isDark,
                                ),
                              ),
                              SizedBox(height: 12.h),
                              TextFormField(
                                controller: _counterPrinterCtrl,
                                decoration: _fieldDecoration(
                                  'Counter Bar Printer (IP or USB Name)',
                                  isDark,
                                ),
                              ),
                              SizedBox(height: 12.h),
                              TextFormField(
                                controller: _billingPrinterCtrl,
                                decoration: _fieldDecoration(
                                  'Billing Receipt Printer (IP or USB Name)',
                                  isDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                ),
              ),
            ),
    );
  }

  Widget _buildDropdown({
    required String keyId,
    required String label,
    required String value,
    required List<String> options,
    required bool isDark,
    required ValueChanged<String> onChanged,
  }) {
    final items = options.contains(value) ? options : [value, ...options];
    return DropdownButtonFormField<String>(
      key: ValueKey(keyId),
      initialValue: value,
      isExpanded: true,
      decoration: _fieldDecoration(label, isDark),
      items: items
          .map((item) => DropdownMenuItem(value: item, child: Text(item)))
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  InputDecoration _fieldDecoration(String label, bool isDark) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: isDark
          ? AppColors.darkSurfaceCard
          : AppTheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.r)),
      contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Text(
      title,
      style: GoogleFonts.inter(
        fontSize: 11.sp,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color: color,
      ),
    );
  }

  Widget _card(Color bg, Color border, Widget child) {
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14.r),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _switchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color textColor,
    required Color subtitleColor,
  }) {
    return SwitchListTile(
      title: Text(
        title,
        style: GoogleFonts.inter(
          fontWeight: FontWeight.w600,
          fontSize: 13.sp,
          color: textColor,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.inter(fontSize: 11.sp, color: subtitleColor),
      ),
      value: value,
      onChanged: onChanged,
      activeTrackColor: AppTheme.primaryContainer,
    );
  }
}
