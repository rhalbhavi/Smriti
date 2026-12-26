import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/seasonal_assets.dart';

class AccountChoiceScreen extends StatelessWidget {
  const AccountChoiceScreen({
    super.key,
    required this.onBack,
    required this.onSignUpRegular,
    required this.onSignUpCaregiver,
    required this.onSignIn,
    required this.onGuest,
  });

  final VoidCallback onBack;
  final VoidCallback onSignUpRegular;
  final VoidCallback onSignUpCaregiver;
  final VoidCallback onSignIn;
  final VoidCallback onGuest;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.onboardingBlue,
    body: SafeArea(
      child: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(24),
                shrinkWrap: true,
                children: [
                  Center(
                    child: Image.asset(
                      SeasonalAssets.setup,
                      width: 112,
                      height: 112,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Welcome to Simi!',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'How would you like to continue?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: onSignUpRegular,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF885EFF),
                      foregroundColor: AppTheme.ink,
                    ),
                    child: const Text('Sign Up as Regular User'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: onSignUpCaregiver,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1ED760),
                      foregroundColor: AppTheme.ink,
                    ),
                    child: const Text('Sign Up as Caregiver'),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0x338B8172),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: onSignIn,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF23A8EB),
                      foregroundColor: AppTheme.ink,
                    ),
                    child: const Text('Log in to existing account'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: onGuest,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.bottomBarGold,
                      foregroundColor: AppTheme.ink,
                    ),
                    child: const Text('Log in as Guest'),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 20,
            left: 16,
            child: FilledButton(
              onPressed: onBack,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.bottomBarGold,
                foregroundColor: AppTheme.ink,
                minimumSize: const Size(56, 56),
              ),
              child: const Icon(Icons.arrow_back, semanticLabel: 'Back'),
            ),
          ),
        ],
      ),
    ),
  );
}
