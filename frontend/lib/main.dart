import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'panel/ops_shell.dart';

void main() => runApp(const SignalXApp());

class SignalXApp extends StatelessWidget {
  const SignalXApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SignalX',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff5b4bff),
            brightness: Brightness.dark,
            surface: const Color(0xff111923),
          ),
          scaffoldBackgroundColor: const Color(0xff0b1118),
          useMaterial3: true,
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xff17212d),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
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

  void _signedIn(String token, Map<String, dynamic> user) {
    setState(() {
      _token = token;
      _user = user;
    });
  }

  void _signedOut() => setState(() {
        _token = null;
        _user = null;
      });

  @override
  Widget build(BuildContext context) {
    if (_token != null && _user != null) {
      return OpsShell(
        api: ApiClient(_token!),
        email: _user!['email'] as String? ?? '',
        onSignOut: _signedOut,
      );
    }
    return SignInPage(onSignedIn: _signedIn);
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({required this.onSignedIn, super.key});

  final void Function(String token, Map<String, dynamic> user) onSignedIn;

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
        );
        if (registration.statusCode != 201) {
          throw Exception(_messageFrom(registration));
        }
      }

      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: credentials,
      );
      if (response.statusCode != 200) {
        throw Exception(_messageFrom(response));
      }
      final token = jsonDecode(response.body)['accessToken'] as String;
      final profile = await http.get(
        Uri.parse('$apiBaseUrl/api/me'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (profile.statusCode != 200) throw Exception('Could not load profile.');
      if (mounted) {
        widget.onSignedIn(token, jsonDecode(profile.body) as Map<String, dynamic>);
      }
    } on Exception catch (exception) {
      if (mounted) setState(() => _error = exception.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _messageFrom(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return (body['detail'] ?? body['message'] ?? 'Request failed (${response.statusCode}).').toString();
    } on FormatException {
      return 'Request failed (${response.statusCode}).';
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
                color: const Color(0xff111923),
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.graphic_eq, color: Color(0xff18c9f4), size: 54),
                        const SizedBox(height: 8),
                        const Text('SignalX', textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
                        const Text('Intelligent Signal & Fault Detection',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white60, letterSpacing: 1.1)),
                        const SizedBox(height: 30),
                        Text(_register ? 'Create your workspace account' : 'Sign in to your workspace',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: 'Email'),
                          validator: (value) => value == null || !value.contains('@') ? 'Enter a valid email.' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          decoration: const InputDecoration(labelText: 'Password'),
                          validator: (value) => value == null || value.length < 12
                              ? 'Use at least 12 characters.'
                              : null,
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Padding(
                            padding: const EdgeInsets.all(13),
                            child: Text(_busy ? 'Please wait…' : _register ? 'Create account' : 'Sign in'),
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => setState(() {
                            _register = !_register;
                            _error = null;
                          }),
                          child: Text(_register ? 'I already have an account' : 'Create an account'),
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
