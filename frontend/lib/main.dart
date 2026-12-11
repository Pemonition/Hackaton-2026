import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'panel/ops_shell.dart';
import 'panel/widgets.dart';

const _authRequestTimeout = Duration(seconds: 90);

void main() => runApp(const SignalXApp());


class SignalXApp extends StatefulWidget {
  const SignalXApp({super.key});

  @override
  State<SignalXApp> createState() => _SignalXAppState();
}

class _SignalXAppState extends State<SignalXApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    themeController.addListener(_apply);
    palette = _resolve();
    unawaited(themeController.load());
  }

  @override
  void dispose() {
    themeController.removeListener(_apply);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _apply();

  /// Picks the palette and rebuilds every widget in place, so the open tab, the
  /// selected incident and the polled data survive a theme switch.
  void _apply() {
    final next = _resolve();
    if (identical(next, palette)) return;
    palette = next;
    if (!mounted) return;
    setState(() {});
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  SignalXPalette _resolve() {
    final systemDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    final dark = switch (themeController.value) {
      ThemeChoice.dark => true,
      ThemeChoice.light => false,
      ThemeChoice.system => systemDark,
    };
    return dark ? darkPalette : lightPalette;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Red Signal Alert',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: accentFill,
            brightness: palette.brightness,
            primary: accent,
            surface: panelCard,
            onSurface: ink,
          ),
          scaffoldBackgroundColor: pageBackground,
          useMaterial3: true,
          fontFamily: 'Inter',
          textTheme: TextTheme(
            headlineSmall: TextStyle(
              color: ink,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
            titleLarge: TextStyle(
              color: ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
            titleMedium: TextStyle(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            bodyLarge: TextStyle(color: ink, fontSize: 14),
            bodyMedium: TextStyle(color: ink, fontSize: 13),
            bodySmall: TextStyle(color: mutedInk, fontSize: 12),
          ),
          appBarTheme: AppBarTheme(
            backgroundColor: panelCard,
            foregroundColor: ink,
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
          ),
          cardTheme: CardThemeData(
            color: panelCard,
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: BorderSide(color: panelBorder),
            ),
          ),
          dividerTheme: DividerThemeData(
            color: panelBorder,
            thickness: 1,
            space: 1,
          ),
          navigationRailTheme: NavigationRailThemeData(
            backgroundColor: panelCard,
            selectedIconTheme: IconThemeData(color: accent),
            selectedLabelTextStyle: TextStyle(
              color: accent,
              fontWeight: FontWeight.w600,
            ),
            unselectedIconTheme: IconThemeData(color: mutedInk),
            unselectedLabelTextStyle: TextStyle(color: mutedInk),
            indicatorColor: accentSoft,
          ),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: panelCard,
            indicatorColor: accentSoft,
            labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: accentFill,
              foregroundColor: onAccentFill,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              textStyle:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              side: BorderSide(color: panelBorder),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5)),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: inputFill,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide(color: panelBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide(color: panelBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide(color: accent, width: 1.4),
            ),
            labelStyle: TextStyle(color: mutedInk, fontSize: 12),
          ),
        ),
        home: const AuthGate(),
      );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _token;
  Map<String, dynamic>? _user;
  String? _restoreError;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  /// Reuses the token saved before a reload; an expired or rejected token sends the user to sign-in.
  Future<void> _restoreSession() async {
    try {
      final token = await SessionStore.readToken();
      if (token != null) {
        final user = await fetchProfile(token).timeout(_authRequestTimeout);
        if (user != null) {
          if (mounted) {
            setState(() {
              _token = token;
              _user = user;
            });
          }
          return;
        }
        await SessionStore.clear();
      }
    } on TimeoutException {
      _restoreError =
          'A validação da sessão demorou mais de 90 segundos. Entre novamente quando a API estiver disponível.';
    } on Exception {
      _restoreError =
          'Não foi possível validar a sessão salva. Entre novamente quando a API estiver disponível.';
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _signedIn(String token, Map<String, dynamic> user) async {
    await SessionStore.saveToken(token);
    if (!mounted) return;
    setState(() {
      _token = token;
      _user = user;
    });
  }

  Future<void> _signedOut() async {
    await SessionStore.clear();
    if (!mounted || _token == null) return;
    setState(() {
      _token = null;
      _user = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(body: _RestoringSession());
    }
    if (_token != null && _user != null) {
      return OpsShell(
        api: ApiClient(_token!, onUnauthorized: _signedOut),
        email: _user!['email'] as String? ?? '',
        onSignOut: _signedOut,
      );
    }
    return SignInPage(
      onSignedIn: _signedIn,
      initialError: _restoreError,
    );
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({required this.onSignedIn, this.initialError, super.key});

  final Future<void> Function(String token, Map<String, dynamic> user)
      onSignedIn;
  final String? initialError;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final credentials = jsonEncode({
        'email': _email.text.trim(),
        'password': _password.text,
      });
      if (_register) {
        final registration = await http.post(
          Uri.parse('$apiBaseUrl/auth/register'),
          headers: {'Content-Type': 'application/json'},
          body: credentials,
        ).timeout(_authRequestTimeout);
        if (registration.statusCode == 409) {
          throw Exception(
            'Este e-mail já tem acesso. Volte para “Entrar” e faça login.',
          );
        }
        if (registration.statusCode != 201) {
          throw Exception(_messageFrom(registration));
        }
      }

      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: credentials,
      ).timeout(_authRequestTimeout);
      if (response.statusCode != 200) {
        throw Exception(_messageFrom(response));
      }
      final token = jsonDecode(response.body)['accessToken'] as String;
      final profile = await fetchProfile(token).timeout(_authRequestTimeout);
      if (profile == null) {
        throw Exception('Não foi possível carregar o perfil.');
      }
      if (mounted) {
        await widget.onSignedIn(token, profile);
      }
    } on TimeoutException {
      if (mounted) {
        setState(
          () => _error =
              'A API demorou mais de 90 segundos para responder. Tente novamente; a primeira chamada pode levar cerca de 1 minuto.',
        );
      }
    } on Exception catch (exception) {
      if (mounted) {
        setState(
          () => _error = exception.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _messageFrom(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return (body['detail'] ??
              body['message'] ??
              'Falha na requisição (${response.statusCode}).')
          .toString();
    } on FormatException {
      return 'Falha na requisição (${response.statusCode}).';
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(Icons.graphic_eq, color: accent, size: 42),
                        const SizedBox(height: 8),
                        Text(
                          'Red Signal Alert',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 27,
                            color: ink,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Operação de fibra óptica',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: mutedInk),
                        ),
                        const SizedBox(height: 30),
                        Text(
                          _register
                              ? 'Criar acesso à equipe'
                              : 'Entrar no painel',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          decoration:
                              const InputDecoration(labelText: 'E-mail'),
                          validator: (value) =>
                              value == null || !value.contains('@')
                                  ? 'Digite um e-mail válido.'
                                  : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          obscureText: true,
                          textInputAction: TextInputAction.go,
                          // Enter on the password signs in, as on any login form.
                          onFieldSubmitted: (_) => _busy ? null : _submit(),
                          autofillHints: const [AutofillHints.password],
                          decoration: const InputDecoration(labelText: 'Senha'),
                          validator: (value) =>
                              value == null || value.length < 12
                                  ? 'Use pelo menos 12 caracteres.'
                                  : null,
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            _error!,
                            style: TextStyle(color: statusCritical),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Padding(
                            padding: const EdgeInsets.all(13),
                            child: Text(
                              _busy
                                  ? 'Aguarde…'
                                  : _register
                                      ? 'Criar acesso'
                                      : 'Entrar',
                            ),
                          ),
                        ),
                        if (_busy) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.all(Radius.circular(2)),
                            child: LinearProgressIndicator(
                              minHeight: 3,
                              color: accent,
                              backgroundColor: panelBorder,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Conectando à API. Na primeira chamada, o serviço pode levar cerca de 1 minuto para iniciar.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: mutedInk, fontSize: 12),
                          ),
                        ],
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _register = !_register;
                                    _error = null;
                                  }),
                          child: Text(
                            _register ? 'Já tenho acesso' : 'Criar acesso',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}


/// Shown while a saved session is checked after a reload: the panel's mark and a thin progress bar,
/// with the cold-start explanation, instead of a lone spinner.
class _RestoringSession extends StatelessWidget {
  const _RestoringSession();

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.graphic_eq, color: accent, size: 36),
                SizedBox(height: 10),
                Text(
                  'Red Signal Alert',
                  style: TextStyle(
                    color: ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(2)),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    color: accent,
                    backgroundColor: panelBorder,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Retomando sua sessão. Na primeira chamada, o servidor pode levar cerca de 1 minuto para iniciar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedInk, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );
}
