import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderlli_admin/core/auth/app_auth_provider.dart';
import 'package:orderlli_admin/core/data/dtos/auth_dto.dart';
import 'package:orderlli_admin/core/data/dtos/restaurant_context_dto.dart';
import 'package:orderlli_admin/core/data/dtos/settings_dto.dart';
import 'package:orderlli_admin/core/data/repositories/settings_repository.dart';
import 'package:orderlli_admin/core/network/api_exception.dart';
import 'package:orderlli_admin/core/providers/branch_context_service.dart';
import 'package:orderlli_admin/core/providers/repository_providers.dart';
import 'package:orderlli_admin/features/settings/settings_screen.dart';

class _FakeSettingsRepository implements SettingsRepository {
  TenantSettingsDto current = TenantSettingsDto(
    tenantId: 'tenant-1',
    notifyNewOrder: true,
    notifyOrderReady: true,
    notifyLowStock: false,
    notifyRevenue: false,
    printReceipt: true,
    autoAccept: false,
    confirmationSound: 'BEEP_01',
    qrAutoAssign: true,
    gstNumber: '27AAACH0000Z1Z5',
    defaultTaxBasisPoints: 500,
    serviceChargeBasisPoints: 250,
    currencyCode: 'INR',
    timezone: 'Asia/Kolkata',
    locale: 'en-IN',
    kitchenPrinterIp: '192.168.1.185',
    counterPrinterIp: '',
    billingPrinterIp: 'USB EPSON',
    printerPaperWidth: '80mm',
    updatedAt: DateTime.utc(2026, 12, 1),
    versionNum: 1,
  );

  TenantSettingsDto? lastSaved;

  @override
  Future<Result<TenantSettingsDto>> getSettings({String? branchId}) async {
    return Success(current.copyWith(branchId: branchId));
  }

  @override
  Future<Result<TenantSettingsDto>> updateSettings(
    TenantSettingsDto settings,
  ) async {
    lastSaved = settings;
    current = settings.copyWith(versionNum: settings.versionNum + 1);
    return Success(current);
  }
}

class _FakeBranchContextService extends BranchContextService {
  @override
  FutureOr<BranchDto?> build() async {
    availableBranches = const [];
    return null;
  }
}

AppContextDto _testContext() => const AppContextDto(
      user: UserContextDto(
        id: 'user-1',
        fullName: 'Rahul',
        role: 'RESTAURANT_ADMIN',
        mustChangePassword: false,
        isFirstLogin: false,
      ),
      tenant: TenantContextDto(
        id: 'tenant-1',
        name: 'Test Cafe',
        slug: 'test-cafe',
        plan: 'pro',
        status: 'active',
        isActive: true,
        dismissedQrBanner: true,
      ),
      onboarding: OnboardingContextDto(
        isComplete: true,
        isSkipped: false,
        step: 4,
        stepsCompleted: ['restaurant_info', 'business_config', 'gst_legal'],
      ),
      flags: ContextFlagsDto(
        mustChangePassword: false,
        isFirstLogin: false,
        subscriptionExpired: false,
        accountSuspended: false,
        onboardingRequired: false,
      ),
    );

void main() {
  test('TenantSettingsDto serializes and deserializes all system settings', () {
    final dto = TenantSettingsDto.fromJson({
      'tenant_id': 't1',
      'branch_id': 'b1',
      'auto_accept': true,
      'service_charge_basis_points': 350,
      'currency_code': 'INR',
      'timezone': 'Asia/Kolkata',
      'locale': 'en-IN',
      'kitchen_printer_ip': '10.0.0.10',
      'printer_paper_width': '58mm',
      'version_num': 3,
    });

    expect(dto.autoAccept, true);
    expect(dto.serviceChargeBasisPoints, 350);
    expect(dto.currencyCode, 'INR');
    expect(dto.kitchenPrinterIp, '10.0.0.10');
    expect(dto.printerPaperWidth, '58mm');
    expect(dto.versionNum, 3);
    expect(dto.toJson()['service_charge_basis_points'], 350);
  });

  testWidgets('SettingsScreen loads real settings and persists updates on SAVE',
      (tester) async {
    final repo = _FakeSettingsRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(repo),
          currentBranchProvider.overrideWith(_FakeBranchContextService.new),
          appContextProvider.overrideWith(
            (ref) => AppContextNotifier(ref)..setContext(_testContext()),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => const MaterialApp(home: SettingsScreen()),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('System Settings'), findsOneWidget);
    expect(find.text('LOCALIZATION & CURRENCY'), findsOneWidget);
    expect(find.text('TAX & COMPLIANCE PROFILES'), findsOneWidget);
    expect(find.text('OPERATIONAL CONFIGURATIONS'), findsOneWidget);
    expect(find.text('RECEIPT PRINTER MANAGEMENT'), findsOneWidget);
    expect(find.text('27AAACH0000Z1Z5'), findsOneWidget);

    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    expect(repo.lastSaved, isNotNull);
    expect(repo.lastSaved!.currencyCode, 'INR');
    expect(repo.lastSaved!.serviceChargeBasisPoints, 250);
    expect(repo.current.versionNum, 2);
  });
}
