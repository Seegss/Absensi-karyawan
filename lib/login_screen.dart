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

  String _kunciBiometrik(String email) =>
      'biometric_enabled_${email.toLowerCase()}';
  String _kunciPassword(String email) =>
      'saved_password_${email.toLowerCase()}';

  @override
  void initState() {
    super.initState();
    _muatEmailTerakhirDanCekBiometrik();
    _emailController.addListener(_cekKetersediaanSidikJari);
  }

  Future<void> _muatEmailTerakhirDanCekBiometrik() async {
    final prefs = await SharedPreferences.getInstance();
    final emailTersimpan = prefs.getString('last_login_email') ?? '';
    if (emailTersimpan.isNotEmpty && _emailController.text.isEmpty) {
      _emailController.text = emailTersimpan;
    }
    await _cekKetersediaanSidikJari();
  }

  Future<void> _cekKetersediaanSidikJari() async {
    try {
      final emailTarget = _emailController.text.trim().isNotEmpty
          ? _emailController.text.trim()
          : ((await SharedPreferences.getInstance())
                  .getString('last_login_email') ??
              '');

      if (emailTarget.isEmpty) {
        if (mounted) setState(() => _bisaSidikJari = false);
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final aktifUntukEmail =
          prefs.getBool(_kunciBiometrik(emailTarget)) ?? false;
      final passwordTersimpan =
          await _secureStorage.read(key: _kunciPassword(emailTarget));

      final isSupported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;

      if (!mounted) return;
      setState(() {
        _bisaSidikJari = isSupported &&
            canCheck &&
            aktifUntukEmail &&
            passwordTersimpan != null &&
            passwordTersimpan.isNotEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _bisaSidikJari = false);
    }
  }

  Future<void> _simpanProfilDanMasuk(
    User user,
    String email,
    String password,
  ) async {
    final emailAkun = (user.email ?? email).trim();
    final metadata = user.userMetadata ?? {};
    final emailPrefix = emailAkun.split('@').first;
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
    final idSebelumnya = prefs.getString('id_karyawan');
    if (idSebelumnya != null && idSebelumnya != id) {
      await prefs.remove('foto_profil_path');
    }

    await prefs.setString('nama_karyawan', nama);
    await prefs.setString('id_karyawan', id);
    await prefs.setString('last_login_email', emailAkun);
    await prefs.setBool(_kunciBiometrik(emailAkun), true);

    await _secureStorage.write(
      key: _kunciPassword(emailAkun),
      value: password,
    );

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
          behavior: SnackBarBehavior.floating,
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
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan: $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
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
      final passwordTersimpan = emailTersimpan.isNotEmpty
          ? await _secureStorage.read(key: _kunciPassword(emailTersimpan))
          : null;

      if (emailTersimpan.isEmpty ||
          passwordTersimpan == null ||
          passwordTersimpan.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Kredensial akun ini belum tersimpan. Silakan login email & password sekali.',
            ),
            backgroundColor: Colors.orange.shade700,
            behavior: SnackBarBehavior.floating,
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
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Autentikasi server gagal: ${e.message}'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Gagal memverifikasi sidik jari: ${e.message ?? e.code}'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan biometrik: $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.removeListener(_cekKetersediaanSidikJari);
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 64, 24, 36),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(32),
                bottomRight: Radius.circular(32),
              ),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.verified_user_rounded,
                    size: 46,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'ABSENSI KARYAWAN',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Presensi cerdas berbasis lokasi, wajah & biometrik',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0D47A1).withValues(alpha: 0.06),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Masuk Akun',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A237E),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Gunakan email & password terdaftar atau sidik jari',
                        style: TextStyle(fontSize: 12.5, color: Colors.black54),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email Karyawan',
                          prefixIcon: const Icon(Icons.alternate_email_rounded),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_rounded),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _loginDenganEmail,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1565C0),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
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
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                        ),
                      ),
                      if (_bisaSidikJari) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed:
                                _isLoading ? null : _loginDenganSidikJari,
                            icon: const Icon(Icons.fingerprint_rounded,
                                size: 24),
                            label: const Text(
                              'MASUK DENGAN SIDIK JARI',
                              style: TextStyle(
                                fontSize: 13.5,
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
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}