import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/supabase_runtime.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _createAccount = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = SupabaseRuntime.client;
    return ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        children: [
          Text('Account', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          if (client == null)
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                        'Cloud account is not configured. The app remains in local session mode. Configure SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY at build time to enable sign in.')))
          else if (client.auth.currentUser != null)
            Card(
                child: ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: Text(client.auth.currentUser!.email ?? 'Signed in'),
                    subtitle: const Text('Your account is connected.'),
                    trailing: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                await client.auth.signOut();
                                if (mounted) {
                                  setState(
                                      () => _message = 'You are signed out.');
                                }
                              },
                        child: const Text('Sign out'))))
          else ...[
            TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                    labelText: 'Email', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(
                    labelText: 'Password', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            SwitchListTile(
                value: _createAccount,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _createAccount = value),
                title: Text(_createAccount
                    ? 'Create a new account'
                    : 'I already have an account')),
            const SizedBox(height: 8),
            FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy
                    ? 'Please wait…'
                    : _createAccount
                        ? 'Create account'
                        : 'Sign in')),
          ],
          if (_message != null)
            Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(_message!,
                    style: Theme.of(context).textTheme.bodyLarge)),
          const SizedBox(height: 12),
          const Text(
              'Use only your own account. Account data is protected by the database Row Level Security policies after the project migrations are applied.'),
        ]);
  }

  Future<void> _submit() async {
    final client = SupabaseRuntime.client;
    if (client == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_createAccount) {
        final result = await client.auth
            .signUp(email: _email.text.trim(), password: _password.text);
        if (result.session == null) {
          _message = 'Check your email to confirm the account, then sign in.';
        }
      } else {
        await client.auth.signInWithPassword(
            email: _email.text.trim(), password: _password.text);
        _message = 'You are signed in.';
      }
    } on AuthException catch (error) {
      _message = error.message;
    } catch (_) {
      _message = 'Could not reach the account service. Please try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
