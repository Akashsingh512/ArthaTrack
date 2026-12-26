import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_haptics.dart';
import '../../data/models/transaction_model.dart';
import '../../services/backup/backup_service.dart';
import '../../services/ingestion/notification_listener_channel.dart';
import '../../services/ingestion/sms_sync_service.dart';
import '../controllers/analytics_controller.dart';
import '../controllers/balance_sheet_controller.dart';
import '../controllers/dashboard_controller.dart';
import '../controllers/settings_controller.dart';
import '../controllers/transaction_controller.dart';
import 'analytics/analytics_screen.dart';
import 'balance_sheet/balance_sheet_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'settings/settings_screen.dart';
import 'transactions/transactions_screen.dart';
import '../widgets/update_dialog_sheet.dart';
import '../widgets/permissions_prompt_sheet.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final _notificationChannel = NotificationListenerChannel();
  final _smsSyncService = SmsSyncService();
  final List<TransactionModel> _captured = [];
  Timer? _capturedTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Start background listening to the Android native NotificationListenerService & SmsReceiver EventChannel
    _notificationChannel.startListening(
      onTransactionParsed: _onCaptured,
    );

    // Initial load & automatic silent detection of any new SMS messages
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<DashboardController>(context, listen: false).loadDashboardData();
      Provider.of<TransactionController>(context, listen: false).loadTransactions();
      Provider.of<AnalyticsController>(context, listen: false).loadAnalytics();
      Provider.of<BalanceSheetController>(context, listen: false).loadBalanceSheet();
      Provider.of<SettingsController>(context, listen: false).loadSettings();

      // Dismiss any stale sync notifications from previous runs
      _smsSyncService.cancelSyncNotification();

      // Automatically detect and sync recent SMS without user needing to click sync
      _autoDetectAndSyncRecentSms();

      // Check periodic encrypted auto-backup in the background
      _checkAutoBackup();

      // Silently check if an app update is available on GitHub
      _checkAppUpdate();

      // Check and prompt for critical permissions (SMS, special OEM SMS settings, battery saver, notification listener)
      _checkAndPromptPermissions();
    });
  }

  /// Several payments can arrive together (e.g. on app open), so refresh the screens and
  /// show a message once for the whole group instead of once per payment.
  void _onCaptured(TransactionModel tx) {
    _captured.add(tx);
    _capturedTimer?.cancel();
    _capturedTimer = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || _captured.isEmpty) return;
      final count = _captured.length;
      final last = _captured.last;
      _captured.clear();
      _reloadAll();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 1
                ? 'Auto-captured ${last.type}: ₹${last.amount.toStringAsFixed(2)} at ${last.merchant}'
                : 'Auto-captured $count new transactions',
          ),
          backgroundColor: AppColors.emerald,
        ),
      );
    });
  }

  void _reloadAll() {
    Provider.of<DashboardController>(context, listen: false).loadDashboardData();
    Provider.of<TransactionController>(context, listen: false).loadTransactions();
    Provider.of<AnalyticsController>(context, listen: false).loadAnalytics();
    Provider.of<BalanceSheetController>(context, listen: false).loadBalanceSheet();
  }

  /// Checks if any essential tracking permissions are missing on app open and prompts the user
  Future<void> _checkAndPromptPermissions() async {
    try {
      // Delay slightly so the main dashboard renders smoothly first
      await Future.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      await PermissionsPromptSheet.checkAndShow(context);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-verify notification listener connection and drain any pending push notifications captured while in background
      _notificationChannel.ensureConnected();
      _notificationChannel.drainPendingNotifications(
        onTransactionParsed: _onCaptured,
      );

      // Clear any stale sync notification and automatically scan for new messages silently
      _smsSyncService.cancelSyncNotification();
      _autoDetectAndSyncRecentSms();
      _checkAutoBackup();
      _checkAppUpdate();
    }
  }

  /// Automatically syncs recent SMS (if permitted) and bank emails (if Gmail is connected)
  Future<void> _autoDetectAndSyncRecentSms() async {
    try {
      final settings = Provider.of<SettingsController>(context, listen: false);
      final hasPermission = await _smsSyncService.isPermissionGranted();
      var imported = 0;
      if (hasPermission) {
        final result = await _smsSyncService.syncInbox(limit: 50, isSilent: true);
        imported += result.importedCount;
      }
      // Emails go after SMS, never in parallel, so one payment reported by both is added once.
      // They cover small payments (up to ₹500) that banks no longer have to send by SMS.
      imported += await settings.autoSyncGmail();

      if (imported > 0 && mounted) {
        Provider.of<DashboardController>(context, listen: false).loadDashboardData();
        Provider.of<TransactionController>(context, listen: false).loadTransactions();
        Provider.of<AnalyticsController>(context, listen: false).loadAnalytics();
        Provider.of<BalanceSheetController>(context, listen: false).loadBalanceSheet();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Auto-detected $imported new transaction${imported > 1 ? 's' : ''}',
            ),
            backgroundColor: AppColors.surfaceElevated,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (_) {}
  }

  /// Silently verifies if periodic auto-backup to Google Drive or WebDAV is due and triggers it
  Future<void> _checkAutoBackup() async {
    try {
      await BackupService().checkAndTriggerAutoBackup();
    } catch (_) {}
  }

  /// Silently checks if a newer app release exists on GitHub
  Future<void> _checkAppUpdate() async {
    try {
      final settings = Provider.of<SettingsController>(context, listen: false);
      if (!settings.autoCheckUpdates) return;

      final updateInfo = await settings.checkForUpdates(force: false);
      if (updateInfo.hasUpdate && mounted) {
        UpdateDialogSheet.show(context, updateInfo);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _capturedTimer?.cancel();
    _notificationChannel.dispose();
    super.dispose();
  }

  void _navigateToTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DashboardScreen(
        onNavigateToTransactions: () => _navigateToTab(1),
        onNavigateToSettings: () => _navigateToTab(4),
      ),
      const TransactionsScreen(),
      const AnalyticsScreen(),
      const BalanceSheetScreen(),
      const SettingsScreen(),
    ];

    final colors = context.colors;

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: screens,
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.border.withOpacity(0.7), width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (i) {
            AppHaptics.selection();
            setState(() => _currentIndex = i);
          },
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Activity',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights_rounded),
              label: 'Insights',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: 'Wealth',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
