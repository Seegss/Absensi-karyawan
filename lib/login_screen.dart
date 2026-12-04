import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _supabase = Supabase.instance.client;
  final _localAuth = LocalAuthentication();
  final _secureStorage = const FlutterSecureStorage();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _bisaSidikJari = false;

  @override
  void initState() {
    super.initState();
    _cekKetersediaanSidikJari();
  }

  Future<void> _cekKetersediaanSidikJari() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sudahPernahLogin = prefs.getBool('biometric_enabled') ?? false;
      final emailTersimpan = prefs.getString('last_login_email') ?? '';
      final passwordTersimpan = await _secureStorage.read(key: 'saved_password');

      if (emailTersimpan.isNotEmpty && _emailController.text.isEmpty) {
        _emailController.text = emailTersimpan;
      }

      final isSupported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;

      if (!mounted) return;
      setState(() {
        _bisaSidikJari = isSupported &&
            canCheck &&
            sudahPernahLogin &&
            emailTersimpan.isNotEmpty &&
            passwordTersimpan != null &&
            passwordTersimpan.isNotEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _bisaSidikJari = false;
      });
    }
  }

  Future<void> _simpanProfilDanMasuk(
    User user,
    String email,
    String password,
  ) async {
    final metadata = user.userMetadata ?? {};
    final emailPrefix = (user.email ?? email).split('@').first;
    final uidShort = user.id.length >= 5
        ? user.id.substring(0, 5).toUpperCase()
        : user.id.toUpperCase();

    final String nama =
        (metadata['nama_karyawan'] as String?)?.trim().isNotEmpty == true
            ? (metadata['nama_karyawan'] as String).trim()
            : emailPrefix;
    final String id =
        (metadata['id_karyawan'] as String?)?.trim().isNotEmpty == true
            ? (metadata['id_karyawan'] as String).trim()
            : 'EMP-$uidShort';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nama_karyawan', nama);
    await prefs.setString('id_karyawan', id);
    await prefs.setString('last_login_email', user.email ?? email);
    await prefs.setBool('biometric_enabled', true);

    await _secureStorage.write(key: 'saved_password', value: password);

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const DashboardScreen()),
    );
  }

  Future<void> _loginDenganEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Email dan Password tidak boleh kosong!'),
          backgroundColor: Colors.orange.shade700,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user = response.user;
      if (user != null) {
        await _simpanProfilDanMasuk(user, email, password);
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Login Gagal: ${e.message}'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loginDenganSidikJari() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final bool terverifikasi = await _localAuth.authenticate(
        localizedReason:
            'Pindai sidik jari Anda untuk masuk ke aplikasi absensi',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );

      if (!terverifikasi) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final emailTersimpan = _emailController.text.trim().isNotEmpty
          ? _emailController.text.trim()
          : (prefs.getString('last_login_email') ?? '');
      final passwordTersimpan = await _secureStorage.read(key: 'saved_password');

      if (emailTersimpan.isEmpty ||
          passwordTersimpan == null ||
          passwordTersimpan.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Kredensial belum tersimpan. Silakan login email & password sekali.',
            ),
            backgroundColor: Colors.orange.shade700,
          ),
        );
        return;
      }

      final response = await _supabase.auth.signInWithPassword(
        email: emailTersimpan,
        password: passwordTersimpan,
      );

      final user = response.user;
      if (user != null) {
        await _simpanProfilDanMasuk(user, emailTersimpan, passwordTersimpan);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Gagal membuat sesi akun. Silakan login manual.',
            ),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Autentikasi server gagal: ${e.message}'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Gagal memverifikasi sidik jari: ${e.message ?? e.code}'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan biometrik: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1565C0).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.fingerprint,
                  size: 72,
                  color: Color(0xFF1565C0),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'ABSENSI KARYAWAN',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1565C0),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Masuk menggunakan akun karyawan atau sidik jari',
                style: TextStyle(color: Colors.black54, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              Card(
                color: Colors.white,
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    children: [
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Karyawan',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _loginDenganEmail,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1565C0),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text(
                                  'MASUK (LOGIN)',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                      if (_bisaSidikJari) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _isLoading ? null : _loginDenganSidikJari,
                            icon: const Icon(Icons.fingerprint, size: 24),
                            label: const Text(
                              'MASUK DENGAN SIDIK JARI',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF1565C0),
                              side: const BorderSide(
                                color: Color(0xFF1565C0),
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}