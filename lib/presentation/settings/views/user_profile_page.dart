import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/presentation/settings/views/update_name_page.dart';
import 'package:swiftcomp/presentation/auth/update_password.dart';
import '../../../app/injection_container.dart';
import '../../chat/viewModels/chat_view_model.dart';
import '../viewModels/settings_view_model.dart';
import '../viewModels/user_profile_view_model.dart';
import 'settings_components.dart';

class UserProfilePage extends StatelessWidget {
  final User? user;

  const UserProfilePage({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final settings = context.read<SettingsViewModel>();
        final generation = settings.sessionGeneration;
        return UserProfileViewModel(
          authUseCase: sl(),
          userUseCase: sl(),
          user: user,
          isCurrentSession: () =>
              settings.sessionGeneration == generation && settings.isLoggedIn,
        );
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: Consumer<UserProfileViewModel>(
          builder: (context, viewModel, _) {
            return Consumer<SettingsViewModel>(
              builder: (context, _, __) =>
                  _buildProfileBody(context, viewModel),
            );
          },
        ),
      ),
    );
  }

  Widget _buildProfileBody(
      BuildContext context, UserProfileViewModel viewModel) {
    if (viewModel.isSessionExpired ||
        !(viewModel.isCurrentSession?.call() ?? true)) {
      return _buildUnavailableProfile(context, viewModel, expired: true);
    }
    if (viewModel.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (viewModel.user == null) {
      return _buildUnavailableProfile(context, viewModel);
    }
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (_, constraints) {
          final inset =
              ((constraints.maxWidth - 580) / 2).clamp(16.0, double.infinity);
          return RefreshIndicator(
            onRefresh: viewModel.fetchUser,
            child: ListView(
              key: const ValueKey('profile_refresh_list'),
              padding: EdgeInsets.fromLTRB(inset, 16, inset, 24),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (viewModel.isRefreshingProfile)
                  const LinearProgressIndicator(
                    key: ValueKey('profile_refresh_progress'),
                    semanticsLabel: 'Refreshing profile',
                  ),
                _buildHeader(context, viewModel.user!),
                if (viewModel.profileRefreshError != null)
                  _buildRefreshNotice(context, viewModel),
                const SizedBox(height: 20),
                SettingsGroup(heading: 'Personal details', children: [
                  SettingsTile(
                    icon: Icons.person_outline,
                    title: 'Change Name',
                    onTap: () async {
                      final settings = context.read<SettingsViewModel>();
                      final generation = settings.sessionGeneration;
                      final currentName = viewModel.user?.name ?? '';
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => UpdateNamePage(
                            currentName: currentName,
                            expectedSessionGeneration: generation,
                          ),
                        ),
                      );
                      if (!context.mounted ||
                          result != 'refresh' ||
                          settings.sessionGeneration != generation) {
                        return;
                      }
                      final confirmedName = settings.user?.name;
                      if (confirmedName != null) {
                        viewModel.applyConfirmedName(confirmedName);
                      }
                    },
                  ),
                  SettingsTile(
                    icon: Icons.lock_outline,
                    title: 'Update Password',
                    onTap: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => UpdatePasswordPage(
                            email: viewModel.user?.email,
                          ),
                        ),
                      );
                      if (result == 'password_updated') {
                        await viewModel.fetchUser();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Password updated successfully')),
                        );
                      }
                    },
                  ),
                ]),
                const SizedBox(height: 20),
                SettingsGroup(heading: 'Account actions', children: [
                  SettingsTile(
                    icon: Icons.logout,
                    title: 'Sign Out',
                    onTap: () async {
                      if (viewModel.isLoading) return;
                      final chat = context.read<ChatViewModel>();
                      final settings = context.read<SettingsViewModel>();
                      final route = ModalRoute.of(context);
                      final ok = await viewModel.logoutUser(context);
                      if (ok) {
                        // These global models must clear even if the profile
                        // route was closed while secure storage was pending.
                        settings.clearSession();
                        unawaited(chat
                            .clearChatStateOnLogout()
                            .catchError((Object _) {}));
                        if (context.mounted && route?.isCurrent == true) {
                          Navigator.of(context).pop('refresh');
                        }
                      }
                    },
                  ),
                  SettingsTile(
                    icon: Icons.delete_outline,
                    title: 'Delete Account',
                    destructive: true,
                    onTap: () => _confirmDeleteUser(context, viewModel),
                  ),
                ]),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRefreshNotice(
      BuildContext context, UserProfileViewModel viewModel) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('profile_refresh_error'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              viewModel.profileRefreshError!,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey('profile_refresh_retry'),
              style: TextButton.styleFrom(
                  foregroundColor: scheme.onErrorContainer),
              onPressed:
                  viewModel.isRefreshingProfile ? null : viewModel.fetchUser,
              child: const Text('Retry'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableProfile(
    BuildContext context,
    UserProfileViewModel viewModel, {
    bool expired = false,
  }) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (viewModel.isRefreshingProfile)
                const LinearProgressIndicator(
                  key: ValueKey('profile_refresh_progress'),
                  semanticsLabel: 'Refreshing profile',
                ),
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  expired
                      ? 'Your session has expired. Please sign in again.'
                      : viewModel.profileRefreshError ??
                          'Profile details are unavailable.',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 16),
              if (expired)
                FilledButton(
                  key: const ValueKey('profile_session_back'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Back to settings'),
                )
              else
                FilledButton(
                  key: const ValueKey('profile_refresh_retry'),
                  onPressed: viewModel.isRefreshingProfile
                      ? null
                      : viewModel.fetchUser,
                  child: const Text('Retry'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, User user) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = user.name ?? '';
    final email = user.email;
    return SettingsGroup(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AccountAvatar(avatarUrl: user.avatarUrl, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name.isNotEmpty ? name : email,
                        style: theme.textTheme.titleLarge),
                    if (name.isNotEmpty && email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (user.isCompositeExpert == true || user.isAdmin == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (user.isCompositeExpert == true)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_rounded,
                                      size: 16, color: scheme.primary),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Verified expert',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                ],
                              ),
                            if (user.isAdmin == true) const AdminBadge(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _confirmDeleteUser(
      BuildContext context, UserProfileViewModel viewModel) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Delete Account'),
          content: const Text(
              'This will permanently delete your account and all associated data. This action cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                final settingsViewModel = context.read<SettingsViewModel>();
                final chatViewModel = context.read<ChatViewModel>();
                Navigator.of(dialogContext).pop();

                final deleted = await viewModel.deleteUser();
                if (!context.mounted) return;

                if (!deleted || viewModel.errorMessage != null) {
                  showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Error'),
                      content: Text(viewModel.errorMessage ?? 'Delete failed'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('OK'),
                        ),
                      ],
                    ),
                  );
                } else {
                  await settingsViewModel.fetchAuthSessionNew();
                  await chatViewModel.fetchAuthSessionNew();
                  await chatViewModel.clearChatStateOnLogout();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Account deleted successfully.'),
                      duration: Duration(milliseconds: 800),
                      backgroundColor: Colors.black,
                    ),
                  );
                  Navigator.of(context).pop('refresh');
                }
              },
              child: Text('Delete',
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ],
        );
      },
    );
  }
}
