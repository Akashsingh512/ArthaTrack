import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_haptics.dart';
import '../../controllers/analytics_controller.dart';
import '../../controllers/balance_sheet_controller.dart';
import '../../controllers/category_controller.dart';
import '../../controllers/dashboard_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transaction_controller.dart';
import '../../../../services/ingestion/sms_sync_service.dart';
import '../../widgets/sms_sync_sheet.dart';
import '../../widgets/update_dialog_sheet.dart';
import '../../widgets/permissions_prompt_sheet.dart';
import '../../../../services/updater/app_update_service.dart';
import 'widgets/backup_settings_sheet.dart';
import 'widgets/manage_categories_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  final _apiKeyController = TextEditingController();
  final _bedrockModelController = TextEditingController();
  final _bedrockRegionController = TextEditingController();
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final settings = Provider.of<SettingsController>(context, listen: false);
      settings.loadSettings().then((_) {
        _apiKeyController.text = settings.apiKey;
        _bedrockModelController.text = settings.bedrockModel;
        _bedrockRegionController.text = settings.bedrockRegion;
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!mounted) return;
      final settings = Provider.of<SettingsController>(context, listen: false);
      settings.loadSettings();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _apiKeyController.dispose();
    _bedrockModelController.dispose();
    _bedrockRegionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsController>(
      builder: (context, settings, child) {
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 64,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PRIVATE BY DESIGN',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    color: context.colors.amber,
                  ),
                ),
                const SizedBox(height: 2),
                const Text('Settings'),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => settings.loadSettings(),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Active Engine Banner
                _buildActiveEngineBanner(settings),
                const SizedBox(height: 16),

                // Appearance & Theme Section
                _buildThemeModeSection(context, settings),
                const SizedBox(height: 16),

                // Tactile Micro-Haptics Section
                _buildHapticFeedbackSection(context, settings),
                const SizedBox(height: 16),

                // BYOK AI Engine Configuration Section
                _buildByokSection(context, settings),
                const SizedBox(height: 20),

                // Bank SMS Inbox Sync Section
                _buildSmsPermissionSection(context, settings),
                const SizedBox(height: 20),

                // Background Persistence & Battery Saver Exemption Section
                _buildBatteryOptimizationSection(context, settings),
                const SizedBox(height: 20),

                // Gmail Integration Section
                _buildGmailSection(context, settings),
                const SizedBox(height: 20),

                // Encrypted Auto-Backup & Phone Migration Section
                _buildEncryptedBackupSection(context),
                const SizedBox(height: 20),

                // Data Management & Export Section
                _buildDataManagementSection(context, settings),
                const SizedBox(height: 20),

                // Custom Categories Management Section
                _buildCategoryManagementSection(context),
                const SizedBox(height: 20),

                // In-App Updates & Version Section
                _buildAppUpdateSection(context, settings),
                const SizedBox(height: 20),

                // Privacy-First Guarantee Card
                _buildPrivacyNoticeCard(),
                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActiveEngineBanner(SettingsController settings) {
    final isAi = settings.isAiActive;
    final color = isAi ? AppColors.aiEngine : AppColors.regexEngine;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withOpacity(0.22), color.withOpacity(0.06)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: color.withOpacity(0.4), width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isAi ? Icons.auto_awesome : Icons.bolt,
              color: color,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  settings.activeEngineLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isAi
                      ? 'Transactions parsed via strict JSON schema prompt with your free-tier key.'
                      : 'Offline heuristic regex active. Zero network calls; parses entirely on-device.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildByokSection(BuildContext context, SettingsController settings) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.key, color: AppColors.aiEngine, size: 20),
                SizedBox(width: 8),
                Text(
                  'Engine A: Bring Your Own Key (BYOK)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              settings.selectedProvider == AppConstants.providerBedrock
                  ? 'AWS Bedrock Converse API active with Alibaba Cloud Qwen. Paste your Bedrock API key / Bearer token below.'
                  : 'Input your free-tier Google Gemini or Groq API key. Keys are securely stored in the Android Keystore via flutter_secure_storage and never leave your device.',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),

            // Provider Dropdown
            DropdownButtonFormField<String>(
              value: settings.selectedProvider,
              decoration: const InputDecoration(labelText: 'AI Key Provider'),
              dropdownColor: Theme.of(context).cardColor,
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyLarge?.color,
                fontSize: 14,
              ),
              items: [
                DropdownMenuItem(
                  value: AppConstants.providerGemini,
                  child: Text(
                    'Google Gemini (gemini-flash-latest)',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                  ),
                ),
                DropdownMenuItem(
                  value: AppConstants.providerGroq,
                  child: Text(
                    'Groq (llama-3.3-70b-versatile)',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                  ),
                ),
                DropdownMenuItem(
                  value: AppConstants.providerBedrock,
                  child: Text(
                    'AWS Bedrock (qwen.qwen3-coder-next)',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                  ),
                ),
              ],
              onChanged: (val) {
                if (val != null) {
                  settings.setProvider(val).then((_) {
                    _apiKeyController.text = settings.apiKey;
                    _bedrockModelController.text = settings.bedrockModel;
                    _bedrockRegionController.text = settings.bedrockRegion;
                  });
                }
              },
            ),
            const SizedBox(height: 14),

            // Bedrock Model & Region configuration (visible when Bedrock is selected)
            if (settings.selectedProvider == AppConstants.providerBedrock) ...[
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _bedrockModelController,
                      decoration: const InputDecoration(
                        labelText: 'Bedrock Model ID',
                        hintText: 'qwen.qwen3-coder-next',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _bedrockRegionController,
                      decoration: const InputDecoration(
                        labelText: 'AWS Region',
                        hintText: 'us-east-1',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // Key Input
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText:
                    settings.selectedProvider == AppConstants.providerBedrock
                    ? 'Bedrock API Key / Bearer Token'
                    : '${settings.selectedProvider} API Key',
                hintText:
                    settings.selectedProvider == AppConstants.providerBedrock
                    ? 'Paste your Bedrock API key here...'
                    : 'Paste your secret API key here...',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureKey ? Icons.visibility : Icons.visibility_off,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Action Buttons Row
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      await settings.saveApiKey(_apiKeyController.text);
                      if (settings.selectedProvider ==
                          AppConstants.providerBedrock) {
                        await settings.saveBedrockConfig(
                          model: _bedrockModelController.text,
                          region: _bedrockRegionController.text,
                        );
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'API Key saved securely in Keystore!',
                            ),
                            backgroundColor: AppColors.emerald,
                          ),
                        );
                      }
                    },
                    child: const Text('Save Key'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.colors.border),
                      foregroundColor: context.colors.textPrimary,
                    ),
                    onPressed: settings.isTestingKey
                        ? null
                        : () async {
                            await settings.saveApiKey(_apiKeyController.text);
                            if (settings.selectedProvider ==
                                AppConstants.providerBedrock) {
                              await settings.saveBedrockConfig(
                                model: _bedrockModelController.text,
                                region: _bedrockRegionController.text,
                              );
                            }
                            final success = await settings.testCurrentApiKey();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    success
                                        ? 'API Key connection test passed!'
                                        : 'API Key test failed. Check key validity and internet connection.',
                                  ),
                                  backgroundColor: success
                                      ? AppColors.emerald
                                      : AppColors.ruby,
                                ),
                              );
                            }
                          },
                    child: settings.isTestingKey
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            'Test Key',
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                if (settings.hasActiveKey) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.ruby,
                    ),
                    onPressed: () async {
                      await settings.clearApiKey();
                      _apiKeyController.clear();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'API Key cleared. Reverted to Local Regex Engine.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmsPermissionSection(
    BuildContext context,
    SettingsController settings,
  ) {
    final granted = settings.isSmsPermissionGranted;
    final isSyncing = settings.isSmsSyncing;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.sms, color: AppColors.emerald, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Bank SMS Inbox Sync',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (granted ? AppColors.emerald : AppColors.saffron)
                        .withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    granted ? 'ACTIVE' : 'SETUP NEEDED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: granted ? AppColors.emerald : AppColors.saffron,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Reads incoming and past bank/UPI SMS (HDFC, SBI, ICICI, Axis, Paytm, PhonePe, GPay) directly on your device. Automatically imports transactions into SQLite while unconditionally dropping OTPs.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),
            if (!granted)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.emerald,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () async {
                    final res = await settings.requestSmsPermission();
                    if (!res && context.mounted) {
                      settings.openSmsAppSettings();
                    }
                  },
                  icon: const Icon(Icons.lock_open, size: 18),
                  label: const Text(
                    'Grant SMS Permission',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              )
            else ...[
              // Default SMS Sync Period Setting
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Default SMS Scan Period',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.colors.emerald.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            settings.smsDatePreset == 'this_month'
                                ? 'This Month'
                                : (settings.smsDatePreset == 'this_week'
                                      ? 'This Week'
                                      : (settings.smsDatePreset == 'last_month'
                                            ? 'Last Month'
                                            : (settings.smsDatePreset ==
                                                      'last_3_months'
                                                  ? 'Last 3 Months'
                                                  : (settings.smsDatePreset ==
                                                            'this_year'
                                                        ? 'This Year (2026)'
                                                        : (settings.smsDatePreset ==
                                                                  'all_time'
                                                              ? 'All Time'
                                                              : 'Custom Range'))))),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: context.colors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Choose which month or timeframe of messages to scan from your inbox.',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children:
                            [
                              {'id': 'this_month', 'label': 'This Month'},
                              {'id': 'this_week', 'label': 'This Week'},
                              {'id': 'last_month', 'label': 'Last Month'},
                              {'id': 'last_3_months', 'label': '3 Months'},
                              {'id': 'this_year', 'label': 'This Year'},
                              {'id': 'all_time', 'label': 'All Time'},
                            ].map((preset) {
                              final isSelected =
                                  settings.smsDatePreset == preset['id'];
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    preset['label']!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? (context.colors.isDark
                                                ? Colors.black
                                                : Colors.white)
                                          : context.colors.textPrimary,
                                    ),
                                  ),
                                  selected: isSelected,
                                  selectedColor: context.colors.emerald,
                                  backgroundColor: context.colors.surfaceCard,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide(
                                      color: isSelected
                                          ? context.colors.emerald
                                          : context.colors.border,
                                    ),
                                  ),
                                  onSelected: isSyncing
                                      ? null
                                      : (selected) {
                                          if (selected) {
                                            AppHaptics.selection();
                                            settings.setSmsDatePreset(
                                              preset['id']!,
                                            );
                                          }
                                        },
                                ),
                              );
                            }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Customize & Pull Sheet Button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.colors.emerald,
                    side: BorderSide(color: context.colors.emerald),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: isSyncing
                      ? null
                      : () {
                          AppHaptics.medium();
                          SmsSyncSheet.show(context);
                        },
                  icon: const Icon(Icons.date_range_rounded, size: 18),
                  label: const Text(
                    'Select Specific Months or Range (e.g. Sept - Nov)...',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Live Progressive Sync Card
              if (isSyncing) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.colors.emerald.withOpacity(0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            settings.smsSyncTotal > 0
                                ? 'Scanning: ${(settings.smsSyncProgress * 100).toInt()}%'
                                : 'Reading Inbox Messages...',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: context.colors.emerald,
                            ),
                          ),
                          if (settings.smsSyncTotal > 0)
                            Text(
                              '${settings.smsSyncProcessed} / ${settings.smsSyncTotal} msgs',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: context.colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: settings.smsSyncTotal > 0
                              ? settings.smsSyncProgress
                              : null,
                          minHeight: 6,
                          backgroundColor: context.colors.surfaceElevated,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            context.colors.emerald,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 12,
                            color: context.colors.emerald,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${settings.smsSyncImportedSoFar} transactions detected so far',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.emerald,
                        foregroundColor: context.colors.isDark
                            ? Colors.black
                            : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: isSyncing
                          ? null
                          : () {
                              final start = settings.getCalculatedStartDate(
                                settings.smsDatePreset,
                              );
                              final end = settings.getCalculatedEndDate(
                                settings.smsDatePreset,
                              );
                              _triggerSmsSync(
                                context,
                                settings,
                                limit: 50000,
                                startDate: start,
                                endDate: end,
                                label:
                                    'Scanning messages for ${_getPresetLabel(settings.smsDatePreset)}...',
                              );
                            },
                      icon: isSyncing
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.colors.isDark
                                    ? Colors.black
                                    : Colors.white,
                              ),
                            )
                          : const Icon(Icons.sync, size: 18),
                      label: Text(
                        isSyncing
                            ? 'Syncing...'
                            : 'Sync (${_getPresetLabel(settings.smsDatePreset)})',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.emerald,
                        side: BorderSide(color: context.colors.emerald),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: isSyncing
                          ? null
                          : () => _triggerSmsSync(
                              context,
                              settings,
                              limit: 50000,
                              isDeepScan: true,
                              label: 'Deep scanning entire SMS inbox history (up to 50,000 msgs)...',
                            ),
                      icon: const Icon(Icons.all_inclusive, size: 18),
                      label: const Text(
                        'Deep Scan (All)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _getPresetLabel(String preset) {
    switch (preset) {
      case 'this_month':
        return 'This Month';
      case 'this_week':
        return 'This Week';
      case 'last_month':
        return 'Last Month';
      case 'last_3_months':
        return '3 Months';
      case 'last_6_months':
        return '6 Months';
      case 'this_year':
        return 'This Year';
      case 'all_time':
        return 'All Time';
      case 'custom':
        return 'Custom';
      default:
        return 'Inbox';
    }
  }

  Future<void> _triggerSmsSync(
    BuildContext context,
    SettingsController settings, {
    int? limit,
    DateTime? startDate,
    DateTime? endDate,
    bool isDeepScan = false,
    String? label,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final dashboard = Provider.of<DashboardController>(context, listen: false);
    final txController = Provider.of<TransactionController>(
      context,
      listen: false,
    );
    final analytics = Provider.of<AnalyticsController>(context, listen: false);
    final balance = Provider.of<BalanceSheetController>(context, listen: false);

    final effectiveStart = isDeepScan
        ? null
        : (startDate ??
              settings.getCalculatedStartDate(settings.smsDatePreset));
    final effectiveEnd = isDeepScan
        ? null
        : (endDate ?? settings.getCalculatedEndDate(settings.smsDatePreset));

    messenger.showSnackBar(
      SnackBar(
        content: Text(label ?? 'Scanning bank SMS messages from inbox...'),
        duration: const Duration(seconds: 3),
      ),
    );

    final result = await settings.syncSmsInbox(
      limit: limit ?? 0,
      startDate: effectiveStart,
      endDate: effectiveEnd,
      explicitDateFilter: isDeepScan,
    );

    if (!context.mounted) return;

    if (result.status == SmsSyncStatus.permissionDenied) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('SMS permission denied. Tap to open Settings.'),
          backgroundColor: AppColors.ruby,
          action: SnackBarAction(
            label: 'Settings',
            textColor: Colors.white,
            onPressed: () => settings.openSmsAppSettings(),
          ),
        ),
      );
    } else if (result.status == SmsSyncStatus.error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('SMS sync notice: ${result.errorMessage}'),
          backgroundColor: AppColors.ruby,
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.importedCount > 0
                ? 'Imported ${result.importedCount} new bank transactions (${result.scannedCount} scanned)!'
                : 'All SMS transactions are already up to date (${result.scannedCount} scanned, 0 new).',
          ),
          backgroundColor: AppColors.emerald,
        ),
      );

      final now = DateTime.now();
      if (settings.smsDatePreset == 'last_month') {
        txController.setMonthFilter(DateTime(now.year, now.month - 1));
      } else if (settings.smsDatePreset == 'this_month') {
        txController.setMonthFilter(DateTime(now.year, now.month));
      } else if (settings.smsDatePreset == 'all_time' ||
          settings.smsDatePreset == 'last_3_months' ||
          settings.smsDatePreset == 'this_year' ||
          startDate == null) {
        txController.setMonthFilter(null);
      }

      await dashboard.loadDashboardData();
      await txController.loadTransactions();
      await analytics.loadAnalytics();
      await balance.loadBalanceSheet();
    }
  }

  Widget _buildNotificationPermissionSection(
    BuildContext context,
    SettingsController settings,
  ) {
    final granted = settings.isNotificationPermissionGranted;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.notifications_active,
                      color: AppColors.saffron,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Android Notification Interceptor',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (granted ? AppColors.emerald : AppColors.saffron)
                        .withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    granted ? 'ACTIVE' : 'SETUP NEEDED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: granted ? AppColors.emerald : AppColors.saffron,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'ArthaTrack uses Android\'s native NotificationListenerService in Kotlin to intercept banking and UPI notifications (GPay, PhonePe, Paytm, HDFC, SBI, ICICI, Axis).',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: granted
                      ? AppColors.surfaceElevated
                      : AppColors.saffron,
                  foregroundColor: granted
                      ? AppColors.textPrimary
                      : Colors.black,
                ),
                onPressed: () => settings.requestNotificationPermission(),
                icon: Icon(
                  granted ? Icons.check_circle : Icons.launch,
                  size: 18,
                ),
                label: Text(
                  granted
                      ? 'Notification Access Enabled'
                      : 'Grant Notification Access',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => PermissionsPromptSheet.checkAndShow(context, force: true),
                icon: const Icon(Icons.security, size: 16),
                label: const Text(
                  'Permissions & Battery Optimizer Setup',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatteryOptimizationSection(
    BuildContext context,
    SettingsController settings,
  ) {
    final isIgnored = settings.isBatteryOptimizationIgnored;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.battery_saver,
                      color: AppColors.royalBlue,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Background & Battery Saver',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isIgnored ? AppColors.emerald : AppColors.ruby)
                        .withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isIgnored ? 'UNRESTRICTED' : 'OPTIMIZED / RESTRICTED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isIgnored ? AppColors.emerald : AppColors.ruby,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Aggressive task-killers on Xiaomi (MIUI/HyperOS), Vivo, Oppo, Realme, and Samsung kill background listeners when the screen is locked. Setting battery usage to "Unrestricted" ensures payment alerts are never missed.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isIgnored
                      ? AppColors.surfaceElevated
                      : AppColors.royalBlue,
                  foregroundColor: isIgnored
                      ? AppColors.textPrimary
                      : Colors.white,
                ),
                onPressed: () async {
                  AppHaptics.light();
                  await settings.requestIgnoreBatteryOptimizations();
                },
                icon: Icon(
                  isIgnored ? Icons.check_circle : Icons.bolt,
                  size: 18,
                  color: isIgnored ? AppColors.emerald : Colors.white,
                ),
                label: Text(
                  isIgnored
                      ? 'Unrestricted Background Active'
                      : 'Allow Unrestricted Background',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (!isIgnored) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.saffron.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.saffron.withOpacity(0.3),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: AppColors.saffron,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'On Xiaomi / Vivo / Oppo: Also open App Info, enable "Autostart", and set Battery Saver to "No restrictions".',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.saffron,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGmailSection(BuildContext context, SettingsController settings) {
    final gmail = settings.gmailService;
    final isSignedIn = gmail.isSignedIn;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.mail_lock,
                      color: AppColors.royalBlue,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Bank Emails (Gmail)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(
                        Icons.help_outline,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Google Cloud Setup Guide',
                      onPressed: () => _showGoogleCloudSetupDialog(context),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (isSignedIn ? AppColors.emerald : AppColors.textMuted)
                            .withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isSignedIn ? 'CONNECTED' : 'DISCONNECTED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isSignedIn
                          ? AppColors.emerald
                          : AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'From 1 Jan 2027 banks may stop SMS for payments up to ₹500 and send email instead. Connect Gmail to track those too. Only emails from banks are read, and new ones are added each time you open the app.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            if (isSignedIn && gmail.currentUser != null) ...[
              const SizedBox(height: 10),
              Text(
                'Connected account: ${gmail.currentUser!.email}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.emerald,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (isSignedIn) ...[
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.royalBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: settings.isGmailSyncing
                          ? null
                          : () => _triggerGmailSync(
                              context,
                              settings,
                              maxEmails: 100,
                            ),
                      icon: settings.isGmailSyncing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.sync, size: 18),
                      label: const Text(
                        'Sync (100)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.royalBlue,
                        side: const BorderSide(color: AppColors.royalBlue),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: settings.isGmailSyncing
                          ? null
                          : () => _triggerGmailSync(
                              context,
                              settings,
                              maxEmails: 500,
                            ),
                      icon: const Icon(Icons.all_inclusive, size: 18),
                      label: const Text(
                        'Deep Scan (500)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: settings.isGmailSyncing
                      ? null
                      : () async {
                          await gmail.signOut();
                          setState(() {});
                        },
                  icon: const Icon(
                    Icons.logout,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  label: const Text(
                    'Disconnect Google Account',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.royalBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    try {
                      final account = await gmail.signIn();
                      if (account != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Connected to Google as ${account.email}',
                            ),
                            backgroundColor: AppColors.emerald,
                          ),
                        );
                      }
                      setState(() {});
                    } catch (e) {
                      if (context.mounted) {
                        _showGoogleCloudSetupDialog(context, e.toString());
                      }
                    }
                  },
                  icon: const Icon(Icons.login, size: 18),
                  label: const Text(
                    'Connect Google Account',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _triggerGmailSync(
    BuildContext context,
    SettingsController settings, {
    required int maxEmails,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final dashboard = Provider.of<DashboardController>(context, listen: false);
    final txController = Provider.of<TransactionController>(
      context,
      listen: false,
    );

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          maxEmails >= 500
              ? 'Deep scanning up to $maxEmails banking emails from Gmail...'
              : 'Scanning up to $maxEmails recent banking emails from Gmail...',
        ),
        duration: const Duration(seconds: 3),
      ),
    );

    final result = await settings.syncGmail(maxEmails: maxEmails);

    if (!context.mounted) return;

    if (result.errorMessage != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gmail scan notice: ${result.errorMessage}'),
          backgroundColor: AppColors.ruby,
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.importedCount > 0
                ? 'Imported ${result.importedCount} new transactions (${result.scannedCount} emails scanned)!'
                : 'All email transactions are already up to date (${result.scannedCount} scanned, 0 new).',
          ),
          backgroundColor: AppColors.emerald,
        ),
      );
      await dashboard.loadDashboardData();
      await txController.loadTransactions();
    }
  }

  void _showGoogleCloudSetupDialog(
    BuildContext context, [
    String? errorMessage,
  ]) {
    // Must match applicationId in android/app/build.gradle, not the Kotlin package
    const String packageName = 'com.arthatrack.beta';
    const String sha1 =
        '1D:F8:96:94:51:9C:8F:7C:78:65:8D:6E:44:A6:F3:06:05:DA:47:D2';
    const String sha256 =
        '9F:64:55:F8:E4:AE:52:96:E9:58:05:CA:A7:BF:75:C1:26:7E:52:7E:E1:51:17:30:99:35:F4:82:9C:3C:78:F9';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.royalBlue.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.cloud_sync,
                color: AppColors.royalBlue,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Google Cloud Setup Guide',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.ruby.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.ruby.withOpacity(0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.ruby,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            errorMessage.contains('ApiException: 10')
                                ? 'Google sign-in error 10: this app is not registered in Google Cloud yet. Follow the steps below.'
                                : 'Google sign-in failed: $errorMessage',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.ruby,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const Text(
                  'To connect Gmail, Google requires registering your app in Google Cloud Console:',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),

                // Package Name Copy Box
                _buildCopyBox(
                  context,
                  title: 'PACKAGE NAME',
                  value: packageName,
                ),
                const SizedBox(height: 8),

                // SHA-1 Copy Box
                _buildCopyBox(
                  context,
                  title: 'PERMANENT RELEASE SHA-1 FINGERPRINT',
                  value: sha1,
                ),
                const SizedBox(height: 8),

                // SHA-256 Copy Box
                _buildCopyBox(
                  context,
                  title: 'PERMANENT RELEASE SHA-256 FINGERPRINT',
                  value: sha256,
                ),
                const SizedBox(height: 14),

                const Text(
                  '3-Step Setup on Google Cloud:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                _buildStepItem(
                  step: '1',
                  text: 'Visit console.cloud.google.com -> Create Project (or choose existing).',
                ),
                _buildStepItem(
                  step: '2',
                  text: 'Go to APIs & Services -> Credentials -> Create Credentials -> OAuth client ID -> Android. Paste the Package Name and SHA-1 above.',
                ),
                _buildStepItem(
                  step: '3',
                  text: 'Go to Enabled APIs & services -> Enable "Gmail API". In OAuth consent screen, add your email as a Test User.',
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.emerald.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.emerald.withOpacity(0.3),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        color: AppColors.emerald,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Bank SMS sync keeps working without this. Gmail adds the small payments that no longer get an SMS.',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.emerald,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Close',
              style: TextStyle(color: AppColors.royalBlue),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCopyBox(
    BuildContext context, {
    required String title,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                  letterSpacing: 0.5,
                ),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: value));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Copied $title to clipboard!'),
                      duration: const Duration(seconds: 2),
                      backgroundColor: AppColors.emerald,
                    ),
                  );
                },
                child: const Row(
                  children: [
                    Icon(Icons.copy, size: 13, color: AppColors.royalBlue),
                    SizedBox(width: 4),
                    Text(
                      'Copy',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.royalBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            value,
            style: const TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepItem({required String step, required String text}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.royalBlue.withOpacity(0.5)),
            ),
            child: Text(
              step,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppColors.royalBlue,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEncryptedBackupSection(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      color: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.emerald.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.cloud_sync,
                    color: AppColors.emerald,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Encrypted Auto-Backup & Migration',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Google Drive, WebDAV & Offline Phone Transfer',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Zero-knowledge client-side encryption using AES-256 and PBKDF2. Automatically synchronizes your accounts, transactions, and budgets to Google Drive (private appDataFolder) or your personal WebDAV NAS.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.surfaceElevated,
                  foregroundColor: AppColors.emerald,
                  side: const BorderSide(color: AppColors.emerald, width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  AppHaptics.medium();
                  BackupSettingsSheet.show(context);
                },
                icon: const Icon(Icons.settings_suggest, size: 18),
                label: const Text(
                  'Configure Backup & Migration',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleExport(
    BuildContext context,
    SettingsController settings, {
    required bool includeRawMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          includeRawMessage
              ? 'Generating audit CSV with raw SMS text...'
              : 'Generating standard CSV export...',
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    final path = await settings.exportTransactionsCsv(
      includeRawMessage: includeRawMessage,
    );
    if (path != null && context.mounted) {
      AppHaptics.medium();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(Icons.check_circle, color: AppColors.emerald),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  includeRawMessage
                      ? 'Audit CSV Saved!'
                      : 'Standard CSV Saved!',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                includeRawMessage
                    ? 'Your full audit CSV (including raw SMS messages) is saved directly in your phone\'s public Downloads folder:'
                    : 'Your CSV transaction spreadsheet is saved directly in your phone\'s public Downloads folder:',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.folder_open,
                      color: AppColors.emerald,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        path,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                includeRawMessage
                    ? '💡 You can share this CSV file to check whether all SMS were captured and sorted properly.'
                    : '💡 Open your phone\'s Files or Downloads app to open it in Google Sheets, Excel, or share it.',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.emerald,
                    side: const BorderSide(color: AppColors.emerald),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: () async {
                    AppHaptics.light();
                    final csv = await settings.getTransactionsCsvString(
                      includeRawMessage: includeRawMessage,
                    );
                    await Clipboard.setData(ClipboardData(text: csv));
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            includeRawMessage
                                ? 'All audit CSV data (with SMS text) copied to clipboard!'
                                : 'All CSV transaction data copied to clipboard!',
                          ),
                          backgroundColor: AppColors.emerald,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_all, size: 16),
                  label: const Text(
                    'Copy All CSV to Clipboard',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                AppHaptics.light();
                Navigator.of(ctx).pop();
              },
              child: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    } else if (context.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Failed to export transactions. Please try again.'),
          backgroundColor: AppColors.ruby,
        ),
      );
    }
  }

  Widget _buildDataManagementSection(
    BuildContext context,
    SettingsController settings,
  ) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      color: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.table_chart, color: AppColors.primary, size: 20),
                SizedBox(width: 8),
                Text(
                  'Data Management & Export',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Export your transaction history to your device\'s public Downloads folder in standard CSV format or as a full audit log including the original SMS messages.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),

            // Option 1: Standard Clean CSV
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated.withOpacity(0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.receipt_long,
                        color: AppColors.primary,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Standard CSV Export',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Clean spreadsheet with Date, Type, Amount, Category, Merchant, Account, and Reference. Ideal for Excel & Google Sheets.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: settings.isExporting
                          ? null
                          : () => _handleExport(
                              context,
                              settings,
                              includeRawMessage: false,
                            ),
                      icon: settings.isExporting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            )
                          : const Icon(Icons.file_download_outlined, size: 16),
                      label: const Text(
                        'Export Standard CSV',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Option 2: Export with Raw SMS Text
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated.withOpacity(0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.royalBlue.withOpacity(0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.mark_chat_read_outlined,
                        color: AppColors.royalBlue,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Export with Raw SMS (Audit & Verification)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Includes all parsed columns PLUS original unparsed SMS text (Raw Message). Share this to verify if all SMS are sorted properly.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.royalBlue.withOpacity(0.15),
                        foregroundColor: AppColors.royalBlue,
                        side: const BorderSide(color: AppColors.royalBlue),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: settings.isExporting
                          ? null
                          : () => _handleExport(
                              context,
                              settings,
                              includeRawMessage: true,
                            ),
                      icon: settings.isExporting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.royalBlue,
                              ),
                            )
                          : const Icon(Icons.sms_outlined, size: 16),
                      label: const Text(
                        'Export with Raw SMS (Audit)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryManagementSection(BuildContext context) {
    return Consumer<CategoryController>(
      builder: (context, catController, _) {
        final totalCats = catController.categories.length;

        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF334155)),
          ),
          color: AppColors.surface,
          child: InkWell(
            onTap: () => ManageCategoriesSheet.show(context),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.category,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Manage Categories',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$totalCats Active',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Add custom categories (e.g. Fitness, Pets, Rent) for transaction tagging and budgeting.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAppUpdateSection(
    BuildContext context,
    SettingsController settings,
  ) {
    final colors = context.colors;
    final latest = settings.latestUpdateInfo;
    final hasNewVersion = latest != null && latest.hasUpdate;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.emerald.withOpacity(
                      colors.isDark ? 0.2 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.emerald.withOpacity(0.3)),
                  ),
                  child: Icon(
                    Icons.system_update_rounded,
                    color: colors.emerald,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'App Version & Updates',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Direct in-app release updates from GitHub',
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Version info badge & status
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 18,
                    color: colors.emerald,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ArthaTrack v${AppConstants.appVersion}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Installed Build: ${AppConstants.appBuildNumber}',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hasNewVersion) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.emerald.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.emerald),
                      ),
                      child: Text(
                        'Build ${latest.latestBuild} Available',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.emerald,
                        ),
                      ),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceCard,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'Up to date',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Check for updates button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: hasNewVersion
                      ? colors.emerald
                      : colors.surfaceElevated,
                  foregroundColor: hasNewVersion
                      ? (colors.isDark ? Colors.black : Colors.white)
                      : colors.textPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: hasNewVersion ? colors.emerald : colors.border,
                    ),
                  ),
                  elevation: 0,
                ),
                onPressed: settings.isCheckingUpdate
                    ? null
                    : () async {
                        AppHaptics.medium();
                        final info = await settings.checkForUpdates(
                          force: true,
                        );
                        if (!context.mounted) return;

                        if (info.hasUpdate) {
                          UpdateDialogSheet.show(context, info);
                        } else {
                          AppHaptics.light();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '✓ You are on the latest version! (Build ${AppConstants.appBuildNumber})',
                              ),
                              backgroundColor: colors.emerald,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      },
                icon: settings.isCheckingUpdate
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.textPrimary,
                        ),
                      )
                    : Icon(
                        hasNewVersion
                            ? Icons.download_rounded
                            : Icons.sync_rounded,
                        size: 18,
                      ),
                label: Text(
                  settings.isCheckingUpdate
                      ? 'Checking GitHub for releases...'
                      : (hasNewVersion
                            ? 'Download Build ${latest.latestBuild}'
                            : 'Check for Updates'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Switch: Auto-check for updates
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: settings.autoCheckUpdates,
              onChanged: (val) {
                AppHaptics.selection();
                settings.setAutoCheckUpdates(val);
              },
              title: Text(
                'Auto-check for updates on launch',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
              subtitle: Text(
                'Notifies you when a new build is published on GitHub',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
              activeColor: colors.emerald,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyNoticeCard() {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: colors.emerald, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '100% Local-First Privacy Guarantee',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Your financial transactions, balances, and assets are stored solely on this device in SQLite. No analytics, no user tracking, and no external user-data backend.',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeModeSection(
    BuildContext context,
    SettingsController settings,
  ) {
    final colors = context.colors;
    final currentMode = settings.themeMode;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.emerald.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.palette_outlined,
                    color: colors.emerald,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Appearance & Theme',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Select dark, light, or system appearance',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ThemeOptionTile(
                    title: 'Dark',
                    icon: Icons.dark_mode_outlined,
                    isSelected: currentMode == ThemeMode.dark,
                    onTap: () => settings.setThemeMode(ThemeMode.dark),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ThemeOptionTile(
                    title: 'Light',
                    icon: Icons.light_mode_outlined,
                    isSelected: currentMode == ThemeMode.light,
                    onTap: () => settings.setThemeMode(ThemeMode.light),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ThemeOptionTile(
                    title: 'System',
                    icon: Icons.brightness_auto_outlined,
                    isSelected: currentMode == ThemeMode.system,
                    onTap: () => settings.setThemeMode(ThemeMode.system),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHapticFeedbackSection(
    BuildContext context,
    SettingsController settings,
  ) {
    final colors = context.colors;
    final isHapticsOn = settings.hapticsEnabled;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.vibration_rounded,
                    color: colors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tactile Micro-Haptics',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Crisp physical click feedback on buttons, chips, and actions',
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: isHapticsOn,
                  activeColor: colors.primary,
                  onChanged: (val) => settings.setHapticsEnabled(val),
                ),
              ],
            ),
            if (isHapticsOn) ...[
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.primary,
                        side: BorderSide(
                          color: colors.primary.withOpacity(0.5),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => AppHaptics.selection(),
                      icon: const Icon(Icons.touch_app_outlined, size: 16),
                      label: const Text(
                        'Test Click',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.primary,
                        side: BorderSide(
                          color: colors.primary.withOpacity(0.5),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => AppHaptics.medium(),
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text(
                        'Test Firm',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.ruby,
                        side: BorderSide(color: colors.ruby.withOpacity(0.5)),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => AppHaptics.heavy(),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text(
                        'Test Heavy',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ThemeOptionTile({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: () {
        AppHaptics.selection();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.emerald.withOpacity(colors.isDark ? 0.2 : 0.12)
              : colors.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? colors.emerald : colors.border,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: colors.emerald.withOpacity(0.15),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? colors.emerald : colors.textSecondary,
            ),
            const SizedBox(height: 6),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? colors.emerald : colors.textSecondary,
              ),
              child: Text(title),
            ),
          ],
        ),
      ),
    );
  }
}
