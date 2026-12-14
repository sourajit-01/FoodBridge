import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config.dart';
import '../../../core/widgets/ui.dart';
import '../../../shared/providers.dart';
import '../../donations/domain/donation.dart';
import '../data/firebase_account.dart';

String? authCallback() => kIsWeb ? Uri.base.origin : Config.callback;

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: PageList(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
          children: [
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: Brand(),
            ),
            const SizedBox(height: 22),
            const _EditorialPhoto(
              image: 'harvest',
              caption: 'THE HARVEST',
              aspectRatio: 1.45,
            ),
            const SizedBox(height: 24),
            Text('Rescue surplus food.', style: theme.textTheme.headlineLarge),
            const SizedBox(height: 9),
            Text(
              'Give good food a second chance. Share surplus with local organizations that can put it to use.',
              style: theme.textTheme.bodyLarge?.copyWith(
                height: 1.5,
                color: colors(context).onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => context.go('/auth'),
              child: const Text('Sign in or register'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.go('/demo'),
              icon: const Icon(Icons.explore_outlined),
              label: const Text('Explore demo'),
            ),
          ],
        ),
      ),
    );
  }
}

class DemoRolePage extends ConsumerWidget {
  const DemoRolePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => context.go('/welcome'),
      ),
      title: const Text('Explore FoodBridge'),
    ),
    body: PageList(
      children: [
        const Tag('DEMO MODE', icon: Icons.science_outlined),
        const SizedBox(height: 16),
        Text(
          'Choose your role',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'This workspace uses sample listings and keeps your changes on this device. Switch roles to try the same donation from another account.',
        ),
        const SizedBox(height: 18),
        for (final (role, icon, body) in [
          (
            Role.donor,
            Icons.restaurant_outlined,
            'Publish surplus and review requests',
          ),
          (
            Role.ngo,
            Icons.volunteer_activism_outlined,
            'Find food and confirm deliveries',
          ),
          (
            Role.volunteer,
            Icons.directions_bike_outlined,
            'Pick up and deliver food',
          ),
          (
            Role.admin,
            Icons.admin_panel_settings_outlined,
            'Review demo reports and organizations',
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Surface(
              onTap: () {
                ref.read(modeProvider.notifier).useDemo(role);
                context.go('/');
              },
              child: Row(
                children: [
                  Icon(icon, color: colors(context).primary),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          role.label,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(body),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class AuthPage extends ConsumerStatefulWidget {
  const AuthPage({super.key, this.recovery = false});
  final bool recovery;
  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

enum _AuthMode { signIn, register, forgot, reset }

class _AuthPageState extends ConsumerState<AuthPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false, hidden = true, legacy = false;
  String? notice;
  bool get firebase => firebaseAccountsAvailable && !legacy && !widget.recovery;
  late var mode = widget.recovery ? _AuthMode.reset : _AuthMode.signIn;
  SupabaseClient get client => Supabase.instance.client;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void _changeMode(_AuthMode next) {
    password.clear();
    setState(() {
      mode = next;
      hidden = true;
      notice = null;
    });
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      if (firebase) {
        final auth = fb.FirebaseAuth.instance;
        final address = email.text.trim();
        switch (mode) {
          case _AuthMode.signIn:
            final connected = await connectFirebaseAccount(
              address,
              password.text,
            );
            if (!mounted) return;
            if (connected) {
              context.go('/');
            } else {
              setState(
                () => notice = 'Verify your email using the link we sent, then sign in again.',
              );
            }
          case _AuthMode.register:
            try {
              final account = await auth.createUserWithEmailAndPassword(
                email: address,
                password: password.text,
              );
              await account.user?.sendEmailVerification();
            } finally {
              await auth.signOut();
            }
            if (mounted) {
              _changeMode(_AuthMode.signIn);
              setState(
                () => notice =
                    'Check your inbox for the verification link, then sign in.',
              );
            }
          case _AuthMode.forgot:
            try {
              await auth.sendPasswordResetEmail(email: address);
            } on fb.FirebaseAuthException catch (error) {
              if (error.code != 'user-not-found') rethrow;
            }
            if (mounted) {
              _changeMode(_AuthMode.signIn);
              setState(
                () => notice = 'If that account exists, a reset link will arrive by email.',
              );
            }
          case _AuthMode.reset:
            return;
        }
        return;
      }
      switch (mode) {
        case _AuthMode.signIn:
          await client.auth.signInWithPassword(
            email: email.text.trim(),
            password: password.text,
          );
          if (mounted) context.go('/');
        case _AuthMode.register:
          final result = await client.auth.signUp(
            email: email.text.trim(),
            password: password.text,
            emailRedirectTo: authCallback(),
          );
          if (!mounted) return;
          if (result.session != null) {
            context.go('/');
          } else {
            toast(context, 'Check your inbox for the verification link.');
            _changeMode(_AuthMode.signIn);
          }
        case _AuthMode.forgot:
          await client.auth.resetPasswordForEmail(
            email.text.trim(),
            redirectTo: authCallback(),
          );
          if (mounted) {
            toast(
              context,
              'If the account exists, a reset link will arrive by email.',
            );
            _changeMode(_AuthMode.signIn);
          }
        case _AuthMode.reset:
          await client.auth.updateUser(UserAttributes(password: password.text));
          if (mounted) {
            toast(context, 'Password updated.');
            context.go('/');
          }
      }
    } on fb.FirebaseAuthException catch (error) {
      if (mounted) {
        final message = switch (error.code) {
          'weak-password' => 'Choose a stronger password.',
          'too-many-requests' =>
            'Too many attempts. Try again in a few minutes.',
          'network-request-failed' => 'Check your connection and try again.',
          'operation-not-allowed' =>
            'Email sign-in is not enabled for this app yet.',
          'email-already-in-use' => 'Could not create an account. Try signing in or resetting your password.',
          _ => 'Could not complete sign-in. Check your email and password.',
        };
        setState(() => notice = message);
      }
    } on FunctionException {
      if (mounted) {
        setState(
          () => notice = 'FoodBridge could not open your account. Please try again shortly.',
        );
      }
    } on FirebaseSessionUnavailable {
      if (mounted) {
        setState(
          () => notice = 'FoodBridge could not open your account. Please try again shortly.',
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        toast(
          context,
          mode == _AuthMode.signIn
              ? 'Could not sign in. Check your password and verify your email.'
              : error.message,
        );
      }
    } catch (error) {
      if (mounted) toast(context, friendly(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        onPressed: () => context.go('/welcome'),
        icon: const Icon(Icons.arrow_back),
      ),
    ),
    body: PageList(
      children: [
        const Brand(),
        const SizedBox(height: 18),
        const _EditorialPhoto(
          image: 'bread',
          caption: 'GOOD FOOD, LOCAL GOOD',
          aspectRatio: 3.1,
        ),
        const SizedBox(height: 22),
        _EditorialLabel(
          firebase ? 'FOODBRIDGE ACCOUNT  /  FIREBASE' : 'FOODBRIDGE ACCOUNT',
        ),
        const SizedBox(height: 7),
        Text(switch (mode) {
          _AuthMode.signIn => 'Welcome back',
          _AuthMode.register => 'Create an account',
          _AuthMode.forgot => 'Reset your password',
          _AuthMode.reset => 'Set a new password',
        }, style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 8),
        if (Config.configured)
          Text(switch (mode) {
            _AuthMode.signIn =>
              'Pick up where you left off with your local food rescues.',
            _AuthMode.register =>
              'Join the network with your email. You’ll choose your role next.',
            _AuthMode.forgot =>
              'We’ll send a reset link to your account email.',
            _AuthMode.reset => 'Choose a new password for your account.',
          }, style: TextStyle(color: colors(context).onSurfaceVariant)),
        const SizedBox(height: 16),
        if (!Config.configured)
          Empty(
            'Connect a Supabase project',
            'Add the project URL and publishable key to use real FoodBridge accounts.',
            icon: Icons.cloud_outlined,
            action: 'Explore demo',
            onTap: () => context.go('/demo'),
          )
        else if (Config.firebaseLogin &&
            !firebaseAccountsAvailable &&
            !legacy &&
            !widget.recovery)
          Empty(
            'Firebase connection needed',
            'This build is missing the Firebase app configuration.',
            icon: Icons.cloud_off_outlined,
            action: 'Use an existing FoodBridge account',
            onTap: () => setState(() => legacy = true),
          )
        else
          Surface(
            child: AutofillGroup(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 13),
                    if (notice != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          notice!,
                          style: TextStyle(
                            color: colors(context).onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (mode != _AuthMode.reset)
                      TextFormField(
                        controller: email,
                        autofillHints: const [AutofillHints.email],
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email address',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                        validator: (v) =>
                            v == null ||
                                !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(v.trim())
                            ? 'Enter a valid email address'
                            : null,
                      ),
                    const SizedBox(height: 12),
                    if (mode != _AuthMode.forgot)
                      TextFormField(
                        controller: password,
                        obscureText: hidden,
                        autofillHints: [
                          mode == _AuthMode.signIn
                              ? AutofillHints.password
                              : AutofillHints.newPassword,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: hidden ? 'Show password' : 'Hide password',
                            onPressed: () => setState(() => hidden = !hidden),
                            icon: Icon(
                              hidden
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            v == null ||
                                v.length < (mode == _AuthMode.signIn ? 1 : 10)
                            ? mode == _AuthMode.signIn
                                  ? 'Enter your password'
                                  : 'Use at least 10 characters for a new password'
                            : null,
                      ),
                    if (mode == _AuthMode.signIn)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: busy
                              ? null
                              : () => _changeMode(_AuthMode.forgot),
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    if (firebase &&
                        mode == _AuthMode.signIn &&
                        notice?.startsWith('Verify your email') == true)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (!form.currentState!.validate()) return;
                                setState(() => busy = true);
                                final auth = fb.FirebaseAuth.instance;
                                try {
                                  final result = await auth
                                      .signInWithEmailAndPassword(
                                        email: email.text.trim(),
                                        password: password.text,
                                      );
                                  if (result.user?.emailVerified == false) {
                                    await result.user!.sendEmailVerification();
                                  }
                                  if (mounted) {
                                    setState(
                                      () => notice = 'Check your inbox for the verification link, then sign in.',
                                    );
                                  }
                                } catch (_) {
                                  if (mounted) {
                                    setState(
                                      () => notice = 'Verify your email before signing in. Please try resending later.',
                                    );
                                  }
                                } finally {
                                  await auth.signOut();
                                  if (mounted) setState(() => busy = false);
                                }
                              },
                        child: const Text('Resend verification email'),
                      ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(
                        busy
                            ? 'Please wait…'
                            : switch (mode) {
                                _AuthMode.signIn => 'Sign in',
                                _AuthMode.register => 'Register',
                                _AuthMode.forgot => 'Send reset link',
                                _AuthMode.reset => 'Update password',
                              },
                      ),
                    ),
                    if (!firebase &&
                        (mode == _AuthMode.signIn ||
                            mode == _AuthMode.register)) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                try {
                                  await client.auth.signInWithOAuth(
                                    OAuthProvider.google,
                                    redirectTo: authCallback(),
                                  );
                                } catch (e) {
                                  if (context.mounted) {
                                    toast(context, friendly(e));
                                  }
                                }
                              },
                        child: const Text('Continue with Google'),
                      ),
                    ],
                    if (Config.firebaseLogin &&
                        firebaseAccountsAvailable &&
                        !widget.recovery)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                _changeMode(_AuthMode.signIn);
                                setState(() => legacy = !legacy);
                              },
                        child: Text(
                          legacy
                              ? 'Switch to Firebase sign-in'
                              : 'Use an existing FoodBridge account',
                        ),
                      ),
                    if (mode != _AuthMode.reset)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => _changeMode(
                                mode == _AuthMode.signIn
                                    ? _AuthMode.register
                                    : _AuthMode.signIn,
                              ),
                        child: Text(
                          mode == _AuthMode.signIn
                              ? 'Create an account'
                              : 'Return to sign in',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({super.key, this.edit = false});
  final bool edit;
  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.edit ? ref.read(meProvider).value?.name : null,
  );
  late final area = TextEditingController(
    text: widget.edit ? ref.read(meProvider).value?.area : null,
  );
  Role? role;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    area.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await ref.read(gatewayProvider)!.write(
        widget.edit ? 'profile' : 'setup',
        {
          'name': name.text.trim(),
          'area': area.text.trim(),
          if (!widget.edit) 'role': role?.name,
        },
      );
      ref.invalidate(meProvider);
      if (mounted) {
        if (widget.edit) {
          context.pop();
        } else {
          context.go('/');
        }
      }
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.edit ? 'Edit profile' : 'Set up your account'),
    ),
    body: Form(
      key: form,
      child: PageList(
        children: [
          if (!widget.edit) ...[
            Text(
              'How will you help?',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 3,
              children: [
                for (final r in [Role.donor, Role.ngo, Role.volunteer])
                  ChoiceChip(
                    label: Text(r.label),
                    selected: role == r,
                    onSelected: (_) => setState(() => role = r),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: name,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Full name'),
            validator: (v) =>
                (v?.trim().length ?? 0) < 2 ? 'Enter your name' : null,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: area,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Neighborhood or city',
            ),
            validator: (v) =>
                (v?.trim().length ?? 0) < 2 ? 'Enter your area' : null,
          ),
          const SizedBox(height: 15),
          FilledButton(
            onPressed: busy || !widget.edit && role == null ? null : save,
            child: Text(busy ? 'Saving…' : 'Save profile'),
          ),
        ],
      ),
    ),
  );
}

class _EditorialLabel extends StatelessWidget {
  const _EditorialLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: colors(context).primary,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.25,
    ),
  );
}

class _EditorialPhoto extends StatelessWidget {
  const _EditorialPhoto({
    required this.image,
    required this.caption,
    required this.aspectRatio,
  });

  final String image, caption;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/$image.webp',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.center,
                colors: [Color(0x990E221A), Color(0x000E221A)],
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.bottomStart,
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Text(
                caption,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
