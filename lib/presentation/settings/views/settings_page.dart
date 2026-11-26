import 'legacy_swiftcomp_export.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/widget/unit_system_picker.dart';
import 'package:domain/auth/entities/user.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/presentation/settings/views/qa_settings_page.dart';
import 'package:swiftcomp/presentation/settings/views/admin_model_tool_page.dart';
import 'package:swiftcomp/presentation/settings/views/user_profile_page.dart';
import 'package:swiftcomp/presentation/tools/page/tool_page.dart';
import 'package:swiftcomp/util/app_interactions.dart';
import '../../chat/viewModels/chat_view_model.dart';
import '../viewModels/settings_view_model.dart';
import 'apply_expert_page.dart';
import '../../auth/login_page.dart';
import 'expert_requests_page.dart';
import 'result_precision_page.dart';
import 'settings_components.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  static const routeName = '/settings';
  static const openedCalculatorDraft = 'openedCalculatorDraft';

  @override
  _SettingsPageState createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late SettingsViewModel viewModel;
  bool _openingAppStore = false;
  bool _sharingApp = false;

  @override
  void initState() {
    super.initState();
    viewModel = Provider.of<SettingsViewModel>(context, listen: false);
    viewModel.fetchAuthSessionNew();
  }

  Future<void> _refresh() => viewModel.fetchAuthSessionNew();

  bool get _canShowSupportFeedback =>
      mounted && ModalRoute.of(context)?.isCurrent == true;

  void _showSupportFeedback(String message) {
    if (!_canShowSupportFeedback) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _rateApp() async {
    if (!mounted || _openingAppStore) return;
    setState(() => _openingAppStore = true);
    try {
      final opened = await viewModel.rateApp();
      if (!opened) {
        _showSupportFeedback('Could not open the App Store. Please try again.');
      }
    } catch (_) {
      _showSupportFeedback('Could not open the App Store. Please try again.');
    } finally {
      if (mounted) setState(() => _openingAppStore = false);
    }
  }

  Future<void> _shareApp() async {
    if (!mounted || _sharingApp) return;
    setState(() => _sharingApp = true);
    try {
      final handled = await viewModel.shareApp(context);
      if (!handled) {
        _showSupportFeedback('Could not share the app. Please try again.');
      } else if (kIsWeb) {
        _showSupportFeedback('https://compositesai.com copied to Clipboard');
      }
    } catch (_) {
      _showSupportFeedback('Could not share the app. Please try again.');
    } finally {
      if (mounted) setState(() => _sharingApp = false);
    }
  }

  Future<void> _signIn(BuildContext context) async {
    final user = await Navigator.push<User>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (user == null) return;
    viewModel.updateUser(user);
    if (!context.mounted) return;
    final chat = context.read<ChatViewModel>();
    await chat.checkAuthStatus();
    if (context.mounted && chat.isLoggedIn) await chat.fetchChats();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsViewModel>(
      builder: (context, viewModel, _) {
        final units =
            context.select<UnitSettings, Units>((settings) => settings.units);
        return Scaffold(
          appBar: AppBar(title: const Text('Account & Settings')),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (_, constraints) {
                final useColumns = constraints.maxWidth >= 840;
                final account = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildAccount(context, viewModel),
                    const SizedBox(height: 20),
                    _buildCalculatorSettings(context, units),
                    const LegacySwiftCompExport(),
                  ],
                );
                final support = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (viewModel.isAdmin) ...[
                      _buildAdmin(context, viewModel),
                      const SizedBox(height: 20),
                    ],
                    _buildSupport(viewModel),
                  ],
                );

                return ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: useColumns ? 960 : 580,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (useColumns)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: account),
                                  const SizedBox(width: 20),
                                  Expanded(child: support),
                                ],
                              )
                            else ...[
                              account,
                              const SizedBox(height: 20),
                              support,
                            ],
                            const SizedBox(height: 20),
                            _buildVersion(context, viewModel),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildAccount(BuildContext context, SettingsViewModel viewModel) {
    return SettingsGroup(
      heading: 'Account',
      children: [
        if (viewModel.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (viewModel.isLoggedIn)
          _buildProfileCard(context, viewModel)
        else
          SettingsTile(
            icon: Icons.login_rounded,
            title: 'Sign In',
            subtitle: 'Access your chats and account settings.',
            onTap: () => _signIn(context),
          ),
        if (viewModel.isLoggedIn && !viewModel.isExpert && !viewModel.isAdmin)
          SettingsTile(
            icon: Icons.workspace_premium_outlined,
            title: _expertRequestTitle(viewModel),
            subtitle: _expertRequestSubtitle(viewModel),
            trailing:
                viewModel.isLoadingExpertRequestMetadata ? _loadingIcon : null,
            onTap: _canOpenExpertRequest(viewModel)
                ? () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const ApplyExpertPage()),
                    );
                    await viewModel.refreshExpertRequestMetadata();
                  }
                : () => _showExpertRequestStatus(context, viewModel),
          ),
      ],
    );
  }

  Widget _buildCalculatorSettings(BuildContext context, Units units) {
    return SettingsGroup(
      heading: 'Calculators',
      children: [
        SettingsTile(
          icon: Icons.calculate_outlined,
          title: 'Composite Calculators',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ToolPage()),
          ),
        ),
        SettingsTile(
          icon: Icons.pin_outlined,
          title: 'Result Precision',
          subtitle: 'Set the number of decimal places.',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ResultPrecisionPage()),
          ),
        ),
        SettingsTile(
          icon: Icons.straighten_rounded,
          title: 'Calculator Units',
          subtitle: '${units.name} (${units.summary})',
          onTap: () => showUnitSystemPicker(context),
        ),
      ],
    );
  }

  Widget _buildAdmin(BuildContext context, SettingsViewModel viewModel) {
    return SettingsGroup(
      heading: 'Administration',
      children: [
        SettingsTile(
          icon: Icons.memory_rounded,
          title: 'Model Management',
          subtitle: 'Edit models and their available tools.',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminModelManagementPage()),
          ),
        ),
        SettingsTile(
          icon: Icons.build_outlined,
          title: 'Tool Management',
          subtitle: 'Edit the admin tool catalog.',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminToolManagementPage()),
          ),
        ),
        SettingsTile(
          icon: Icons.workspace_premium_outlined,
          title: 'Expert Requests',
          trailing: _buildExpertRequestBadge(viewModel),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ExpertRequestsPage()),
            );
            await viewModel.refreshExpertRequestMetadata();
          },
        ),
      ],
    );
  }

  Widget _buildSupport(SettingsViewModel viewModel) {
    return SettingsGroup(
      heading: 'Support',
      children: [
        SettingsTile(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Feedback',
          onTap: viewModel.openFeedback,
        ),
        if (!kIsWeb)
          SettingsTile(
            icon: Icons.star_outline_rounded,
            title: 'Rate this App',
            trailing: _openingAppStore ? _loadingIcon : null,
            onTap: _openingAppStore ? null : _rateApp,
          ),
        SettingsTile(
          icon: Icons.share_outlined,
          title: kIsWeb ? 'Share this Website' : 'Share this App',
          trailing: _sharingApp ? _loadingIcon : null,
          onTap: _sharingApp ? null : _shareApp,
        ),
      ],
    );
  }

  static const _loadingIcon = SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );

  Widget _buildVersion(BuildContext context, SettingsViewModel viewModel) {
    final theme = Theme.of(context);
    final label = Text(
      'Version ${viewModel.version}',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    if (!kDebugMode) return Center(child: label);
    return Center(
      child: TextButton(
        onPressed: () => viewModel.handleTap(() async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => QASettingsPage()),
          );
          viewModel.fetchAuthSessionNew();
        }),
        child: label,
      ),
    );
  }

  Widget _buildProfileCard(BuildContext context, SettingsViewModel viewModel) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = viewModel.user;
    final name = user?.name ?? '';
    final email = user?.email ?? '';
    return InkWell(
      onTap: () async {
        AppHaptics.light();
        final result = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => UserProfilePage(user: user)),
        );
        await _refresh();
        if (!context.mounted) return;
        if (result == 'refresh') Navigator.pop(context, 'refresh');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            AccountAvatar(avatarUrl: user?.avatarUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isNotEmpty ? name : email,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (name.isNotEmpty && email.isNotEmpty)
                    Text(
                      email,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (user?.isCompositeExpert == true || user?.isAdmin == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (user?.isCompositeExpert == true)
                            Tooltip(
                              message: 'Verified expert',
                              child: Icon(Icons.verified_rounded,
                                  color: scheme.primary, size: 18),
                            ),
                          if (user?.isAdmin == true) const AdminBadge(),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildExpertRequestBadge(SettingsViewModel viewModel) {
    if (viewModel.isLoadingExpertRequestMetadata) return _loadingIcon;
    final count = viewModel.pendingExpertRequestCount;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (count <= 0) {
      return Text(
        'None',
        style:
            theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: theme.textTheme.labelSmall
              ?.copyWith(color: colors.onTertiaryContainer),
        ),
      ),
    );
  }

  String _expertRequestTitle(SettingsViewModel viewModel) {
    final status = viewModel.currentExpertRequest?.status;
    switch (status) {
      case 'pending':
        return 'Expert Request Pending';
      case 'approved':
        return 'Expert Request Approved';
      case 'denied':
        return 'Request to Become an Expert';
      default:
        return 'Request to Become an Expert';
    }
  }

  String? _expertRequestSubtitle(SettingsViewModel viewModel) {
    if (viewModel.isLoadingExpertRequestMetadata) {
      return 'Checking your request status...';
    }

    final status = viewModel.currentExpertRequest?.status;
    switch (status) {
      case 'pending':
        return 'Your application is waiting for admin review.';
      case 'approved':
        return 'Your application was approved. Refresh your account if the expert badge is not visible yet.';
      case 'denied':
        return 'Your previous request was denied. You can submit a new request.';
      default:
        return 'Apply for expert access and review permissions.';
    }
  }

  bool _canOpenExpertRequest(SettingsViewModel viewModel) {
    final status = viewModel.currentExpertRequest?.status;
    return !viewModel.isLoadingExpertRequestMetadata &&
        status != 'pending' &&
        status != 'approved';
  }

  void _showExpertRequestStatus(
    BuildContext context,
    SettingsViewModel viewModel,
  ) {
    final message = _expertRequestSubtitle(viewModel) ??
        'Your expert request is already being reviewed.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
