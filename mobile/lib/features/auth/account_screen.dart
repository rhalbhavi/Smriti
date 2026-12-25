import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/models/user_profile.dart';
import '../../core/services/account_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/profile_repository.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, this.onSignInTap, this.onNameChanged, this.startDeletion = false});
  final VoidCallback? onSignInTap;
  final ValueChanged<String>? onNameChanged;
  final bool startDeletion;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _profiles = ProfileRepository();
  final _auth = AuthService();
  final _account = AccountService();
  final _name = TextEditingController();
  final _email = TextEditingController();
  UserProfile? _profile;
  List<UserIdentity> _identities = const [];
  String? _avatarUrl;
  bool _loading = true;
  bool _busy = false;
  String? _message;
  StreamSubscription<AuthState>? _authSubscription;

  SupabaseClient? get _client => SupabaseRuntime.client;
  User? get _user => _client?.auth.currentUser;

  @override
  void initState() {
    super.initState();
    _authSubscription = _client?.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.userUpdated ||
          state.event == AuthChangeEvent.signedIn) {
        unawaited(_load());
      }
    });
    _load();
    if (widget.startDeletion) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_deleteAccount());
      });
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = _user;
    if (user != null) {
      try {
        final profile = await _profiles.loadOrCreate(user);
        final avatar = await _profiles.signedAvatarUrl(profile);
        final identities = await _client!.auth.getUserIdentities();
        if (!mounted) return;
        setState(() {
          _profile = profile;
          _name.text = profile.displayName;
          _email.text = user.email ?? '';
          _identities = identities;
          _avatarUrl = avatar;
        });
      } catch (_) {
        if (mounted) {
          setState(
            () => _message =
                'Could not load account details. Check the profile migration and connection.',
          );
        }
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveProfile() async {
    final profile = _profile;
    if (profile == null || _name.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final saved = await _profiles.updateBasics(
        current: profile,
        displayName: _name.text,
      );
      setState(() {
        _profile = saved;
        _message = 'Profile saved.';
      });
      widget.onNameChanged?.call(saved.displayName);
    } catch (_) {
      setState(
        () => _message = 'Could not save the profile. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAvatar() async {
    final profile = _profile;
    if (profile == null) return;
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 85,
    );
    if (image == null || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final extension = image.name.contains('.')
          ? image.name.split('.').last
          : 'jpg';
      final mime = switch (extension.toLowerCase()) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'heic' => 'image/heic',
        _ => 'image/jpeg',
      };
      final saved = await _profiles.uploadAvatar(
        current: profile,
        bytes: await image.readAsBytes(),
        extension: extension,
        contentType: mime,
      );
      final avatar = await _profiles.signedAvatarUrl(saved);
      if (mounted) {
        setState(() {
          _profile = saved;
          _avatarUrl = avatar;
          _message = 'Profile picture saved.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Could not upload the profile picture. Check Storage setup and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _linkProvider(OAuthProvider provider) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _auth.linkProvider(provider);
      if (mounted) {
        setState(
          () => _message =
              'Finish verification in the browser to link this sign-in method.',
        );
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Could not start account linking. Check that manual identity linking is enabled in Supabase.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink(UserIdentity identity) async {
    if (_identities.length <= 1) {
      setState(
        () => _message =
            'Keep at least one sign-in method linked to your account.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Unlink ${identity.provider}?'),
        content: const Text(
          'You will no longer be able to sign in using this method.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await _client!.auth.unlinkIdentity(identity);
      setState(() {
        _identities = _identities
            .where((item) => item.identityId != identity.identityId)
            .toList();
        _message = 'Sign-in method unlinked.';
      });
    } on AuthException catch (error) {
      setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveRecoveryEmail() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _message = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _auth.addRecoveryEmail(email);
      setState(
        () => _message =
            'Check your email and complete verification. It will appear as a linked sign-in method after Supabase confirms it.',
      );
    } on AuthException catch (error) {
      setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePhone() async {
    final phone = TextEditingController();
    final code = TextEditingController();
    final newPhone = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change phone number'),
        content: TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'New phone number in international format',
            hintText: '+919876543210',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, phone.text.trim()),
            child: const Text('Send code'),
          ),
        ],
      ),
    );
    if (newPhone == null || newPhone.isEmpty) {
      phone.dispose();
      code.dispose();
      return;
    }
    if (mounted) setState(() => _busy = true);
    try {
      final normalizedPhone = AuthService.normalizeInternationalPhone(newPhone);
      await _auth.requestPhoneChange(normalizedPhone);
      if (!mounted) return;
      final token = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Verify new phone'),
          content: TextField(
            controller: code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            decoration: const InputDecoration(labelText: '6-digit code'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, code.text),
              child: const Text('Verify'),
            ),
          ],
        ),
      );
      if (token == null) return;
      await _auth.verifyPhoneChange(normalizedPhone, token);
      setState(() => _message = 'Phone number updated.');
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _message = AuthService.friendlyError(error.message));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = 'Could not update the phone number. Please try again.',
        );
      }
    } finally {
      phone.dispose();
      code.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutOthers() async {
    final confirm = await _confirm(
      'Sign out other devices?',
      'Other Smriti sessions will need to sign in again. This device stays signed in.',
      'Sign out other devices',
    );
    if (confirm != true) return;
    try {
      await _client!.auth.signOut(scope: SignOutScope.others);
      setState(() => _message = 'Other sessions were signed out.');
    } on AuthException catch (error) {
      setState(() => _message = error.message);
    }
  }

  Future<void> _deleteAccount() async {
    List<Map<String, dynamic>> ownedCircles = const [];
    List<Map<String, dynamic>> circleMemberships = const [];
    try {
      final results = await Future.wait([
        _account.loadOwnedCircles(),
        _account.loadCircleMemberships(),
      ]);
      ownedCircles = results[0];
      circleMemberships = results[1];
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Could not check Circle ownership. Check your connection and try again before deleting your account.');
      }
      return;
    }
    if (!mounted) return;
    if (ownedCircles.isNotEmpty) {
      final transferFirst = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
          title: const Text('Your Circles'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Deleting your account also deletes each Circle you own and ends its caregiver connections. You can transfer ownership to a current member first.',
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: ownedCircles.map((circle) {
                      final circleId = circle['circle_id'] as String?;
                      final memberId = circle['member_id'] as String?;
                      final memberName = (circle['member_name'] as String?)
                              ?.trim()
                              .isNotEmpty ==
                          true
                          ? (circle['member_name'] as String).trim()
                          : 'Circle member';
                      final circleName = circle['circle_name'] as String? ?? 'Circle';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(circleName),
                        subtitle: Text(memberId == null
                            ? 'No other member can take ownership.'
                            : 'Transfer ownership to $memberName'),
                        trailing: memberId == null || circleId == null
                            ? null
                            : TextButton(
                                onPressed: () async {
                                  try {
                                    await _account.transferCircleOwnership(
                                      circleId,
                                      memberId,
                                    );
                                    setDialogState(() => ownedCircles = ownedCircles
                                        .where((item) => item['circle_id'] != circleId)
                                        .toList());
                                  } on Object {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Circle ownership could not be transferred.'),
                                        ),
                                      );
                                    }
                                  }
                                },
                                child: const Text('Transfer'),
                              ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
          ),
        ),
      );
      if (transferFirst != true) return;
      if (!mounted) return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        final input = TextEditingController();
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Delete Smriti account?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This permanently deletes the account and its cloud data.',
                  ),
                  if (ownedCircles.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Any Circle you still own will also be deleted, and its caregiver connections will end. Members keep their own Smriti accounts and private data.',
                    ),
                  ],
                  if (circleMemberships.any((circle) => circle['is_owner'] != true)) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Your other Circle memberships and caregiver connections will end. Other members keep their own accounts and private data.',
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: input,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Type DELETE to confirm',
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: input.text == 'DELETE'
                      ? () => Navigator.pop(context, true)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: const Text('Delete account'),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirm != true) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _account.deleteCurrentAccount();
      try {
        await _client!.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      if (mounted) setState(() => _message = 'Account deleted.');
    } on AccountServiceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirm(String title, String message, String action) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (user == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
        children: [
          Text('Account', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          const Card(
            child: ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Sign in required'),
              subtitle: Text('Sign in to view your account details.'),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      children: [
        Text('Account', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 42,
                  backgroundImage: _avatarUrl == null
                      ? null
                      : NetworkImage(_avatarUrl!),
                  child: _avatarUrl == null
                      ? const Icon(Icons.person_outline, size: 42)
                      : null,
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _pickAvatar,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Change profile picture'),
                ),
                TextField(
                  controller: _name,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Name I like to be called',
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: _busy ? null : _saveProfile,
                    child: const Text('Save profile'),
                  ),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.phone_outlined),
                title: Text(
                  user.phone?.isNotEmpty == true
                      ? user.phone!
                      : 'Phone number not linked',
                ),
                subtitle: Text(
                  user.phoneConfirmedAt == null
                      ? 'Phone number is not verified yet'
                      : 'Verified phone number',
                ),
                trailing: TextButton(
                  onPressed: _busy ? null : _changePhone,
                  child: const Text('Change phone number'),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(
                    labelText: 'Recovery email (optional)',
                    helperText:
                        user.emailConfirmedAt == null && user.email != null
                        ? 'Email not verified yet'
                        : 'Email must be verified by Supabase before recovery.',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    onPressed: _busy ? null : _saveRecoveryEmail,
                    child: const Text('Add or update email'),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Linked sign-in methods',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Card(
          child: Column(
            children: [
              for (final identity in _identities)
                ListTile(
                  leading: Icon(
                    identity.provider == 'apple'
                        ? Icons.apple
                        : Icons.verified_user_outlined,
                  ),
                  title: Text(
                    identity.provider[0].toUpperCase() +
                        identity.provider.substring(1),
                  ),
                  subtitle: Text(
                    identity.identityData?['email']?.toString() ??
                        identity.identityData?['phone']?.toString() ??
                        'Verified with this account',
                  ),
                  trailing: _identities.length > 1
                      ? IconButton(
                          tooltip: 'Unlink ${identity.provider}',
                          onPressed: _busy ? null : () => _unlink(identity),
                          icon: const Icon(Icons.link_off),
                        )
                      : const Icon(Icons.check_circle_outline),
                ),
              if (_identities.isEmpty)
                const ListTile(
                  title: Text('Phone OTP'),
                  subtitle: Text('Verified sign-in method'),
                ),
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                title: const Text('Link Google'),
                onTap: _busy ? null : () => _linkProvider(OAuthProvider.google),
              ),
              ListTile(
                leading: const Icon(Icons.apple),
                title: const Text('Link Apple'),
                onTap: _busy ? null : () => _linkProvider(OAuthProvider.apple),
              ),
            ],
          ),
        ),
        Card(
          child: Column(
            children: [
              const ListTile(
                leading: Icon(Icons.devices_outlined),
                title: Text('Devices and sessions'),
                subtitle: Text(
                  'This device is signed in. Supabase does not provide device names here; you can revoke other sessions.',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Sign out other devices'),
                onTap: _busy ? null : _signOutOthers,
              ),
              ListTile(
                leading: const Icon(Icons.logout_outlined),
                title: const Text('Sign out on this device'),
                subtitle: const Text('Other devices stay signed in.'),
                onTap: _busy
                    ? null
                    : () => _client!.auth.signOut(scope: SignOutScope.local),
              ),
            ],
          ),
        ),
        Card(
          child: Column(
            children: [
              const ListTile(
                leading: Icon(Icons.sync_outlined),
                title: Text('Sync status'),
                subtitle: Text(
                  'Reminders, medication schedules, and music use account-scoped cloud storage when their migrations are installed. Other sections remain device-local unless their cloud feature is connected.',
                ),
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Delete Smriti account'),
                subtitle: const Text(
                  'Permanently delete the cloud account and associated data.',
                ),
                onTap: _busy ? null : _deleteAccount,
              ),
            ],
          ),
        ),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_message!),
            ),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Phone sign-in and OAuth providers must be enabled in the connected Supabase project. Email addresses are only used after you choose to add one.',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
