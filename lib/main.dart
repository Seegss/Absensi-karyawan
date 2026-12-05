import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'camera_screen.dart';
import 'login_screen.dart';
import 'riwayat_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://znvllmtffmgrlptdqtfg.supabase.co',
    anonKey: 'sb_publishable_T3MnZkhQFEsvov3SFfNmOA_jW3e0XMZ',
  );

  runApp(const AbsensiApp());
}

class AbsensiApp extends StatelessWidget {
  const AbsensiApp({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Supabase.instance.client.auth.currentSession;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Absensi Karyawan',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7FB),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
        ),
      ),
      home: session != null ? const DashboardScreen() : const LoginScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _supabase = Supabase.instance.client;

  int _selectedIndex = 0;

  late Timer _timer;
  String _waktuSekarang = '';
  String _tanggalSekarang = '';

  // Koordinat Kantor Permanen
  static const double _kantorLat = -7.413448883632495;
  static const double _kantorLng = 109.21600168473815;
  static const double _radiusMaksimal = 100.0;

  // Data Profil Karyawan
  String _namaKaryawan = 'Nama Karyawan';
  String _idKaryawan = 'EMP001';
  String? _fotoProfilPath;

  // Data Absensi Hari Ini
  String _jamMasuk = '--:--';
  String _jamPulang = '--:--';
  String _statusMasuk = 'Belum absen';
  String _statusPulang = 'Belum absen';
  String? _fotoMasukPath;
  String? _fotoPulangPath;
  bool _sedangMengirimData = false;

  Position? _posisiSekarang;
  double? _jarakDariKantor;
  bool _sedangCekLokasi = true;
  bool _terdeteksiFakeGps = false;
  String _pesanLokasi = 'Mendeteksi lokasi GPS...';

  final List<String> _namaBulan = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
  ];

  @override
  void initState() {
    super.initState();
    _updateWaktu();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateWaktu());
    _muatDataTersimpan();
    _cekLokasiGPS();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _getKeyTanggalHariIni() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _segarkanDashboard() async {
    await _muatDataTersimpan();
    await _cekLokasiGPS();
  }

  Future<void> _muatDataTersimpan() async {
    final prefs = await SharedPreferences.getInstance();
    final hariIni = _getKeyTanggalHariIni();
    final user = _supabase.auth.currentUser;

    String namaDefault = prefs.getString('nama_karyawan') ?? 'Nama Karyawan';
    String idDefault = prefs.getString('id_karyawan') ?? 'EMP001';

    if (user != null) {
      final metadata = user.userMetadata ?? {};
      final emailPrefix = (user.email ?? 'karyawan').split('@').first;
      final uidShort = user.id.length >= 5
          ? user.id.substring(0, 5).toUpperCase()
          : user.id.toUpperCase();

      namaDefault =
          (metadata['nama_karyawan'] as String?)?.trim().isNotEmpty == true
              ? (metadata['nama_karyawan'] as String).trim()
              : (prefs.getString('nama_karyawan') ?? emailPrefix);

      idDefault = (metadata['id_karyawan'] as String?)?.trim().isNotEmpty == true
          ? (metadata['id_karyawan'] as String).trim()
          : (prefs.getString('id_karyawan') ?? 'EMP-$uidShort');

      await prefs.setString('nama_karyawan', namaDefault);
      await prefs.setString('id_karyawan', idDefault);
    }

    if (!mounted) return;
    setState(() {
      _namaKaryawan = namaDefault;
      _idKaryawan = idDefault;
      _fotoProfilPath = prefs.getString('foto_profil_path');

      _jamMasuk = prefs.getString('jam_masuk_$hariIni') ?? '--:--';
      _jamPulang = prefs.getString('jam_pulang_$hariIni') ?? '--:--';
      _statusMasuk = prefs.getString('status_masuk_$hariIni') ?? 'Belum absen';
      _statusPulang = prefs.getString('status_pulang_$hariIni') ?? 'Belum absen';
      _fotoMasukPath = prefs.getString('foto_masuk_$hariIni');
      _fotoPulangPath = prefs.getString('foto_pulang_$hariIni');
    });
  }

  Future<void> _konfirmasiLogout() async {
    final bool? yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar Akun (Logout)'),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari sesi ini? Anda tetap dapat masuk kembali dengan sidik jari atau email & password.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (yakin != true) return;

    try {
      await _supabase.auth.signOut();

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal logout: $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _updateWaktu() {
    final now = DateTime.now();
    final jam = now.hour.toString().padLeft(2, '0');
    final menit = now.minute.toString().padLeft(2, '0');
    final tanggal = '${now.day} ${_namaBulan[now.month - 1]} ${now.year}';

    if (mounted) {
      setState(() {
        _waktuSekarang = '$jam:$menit';
        _tanggalSekarang = tanggal;
      });
    }
  }

  Future<void> _cekLokasiGPS() async {
    setState(() {
      _sedangCekLokasi = true;
      _terdeteksiFakeGps = false;
      _pesanLokasi = 'Mendeteksi lokasi GPS...';
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _sedangCekLokasi = false;
          _jarakDariKantor = null;
          _pesanLokasi = 'GPS HP mati. Silakan aktifkan GPS.';
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (!mounted) return;
          setState(() {
            _sedangCekLokasi = false;
            _jarakDariKantor = null;
            _pesanLokasi = 'Izin lokasi ditolak.';
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _sedangCekLokasi = false;
          _jarakDariKantor = null;
          _pesanLokasi = 'Izin lokasi diblokir permanen di pengaturan.';
        });
        return;
      }

      Position posisi = await Geolocator.getCurrentPosition();

      if (posisi.isMocked) {
        if (!mounted) return;
        setState(() {
          _posisiSekarang = null;
          _jarakDariKantor = null;
          _sedangCekLokasi = false;
          _terdeteksiFakeGps = true;
          _pesanLokasi = 'Fake GPS terdeteksi! Matikan lokasi palsu.';
        });
        return;
      }

      double jarak = Geolocator.distanceBetween(
        posisi.latitude,
        posisi.longitude,
        _kantorLat,
        _kantorLng,
      );

      if (!mounted) return;
      setState(() {
        _posisiSekarang = posisi;
        _jarakDariKantor = jarak;
        _sedangCekLokasi = false;
        _terdeteksiFakeGps = false;
        if (jarak <= _radiusMaksimal) {
          _pesanLokasi = 'Dalam area kantor (${jarak.toStringAsFixed(0)} m)';
        } else {
          _pesanLokasi = 'Di luar area kantor (${jarak.toStringAsFixed(0)} m)';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sedangCekLokasi = false;
        _jarakDariKantor = null;
        _pesanLokasi = 'Gagal mendeteksi lokasi GPS.';
      });
    }
  }

  Future<void> _bukaFormRegistrasiKaryawan() async {
    final namaController = TextEditingController(text: _namaKaryawan);
    final idController = TextEditingController(text: _idKaryawan);
    String? tempFotoPath = _fotoProfilPath;

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Registrasi Profil & Wajah'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final String? hasilFoto = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            const CameraScreen(jenisAbsen: 'Pendaftaran Wajah'),
                      ),
                    );
                    if (hasilFoto != null) {
                      setDialogState(() {
                        tempFotoPath = hasilFoto;
                      });
                    }
                  },
                  child: CircleAvatar(
                    radius: 42,
                    backgroundColor: const Color(0xFF1565C0).withValues(alpha: 0.1),
                    backgroundImage:
                        tempFotoPath != null && File(tempFotoPath!).existsSync()
                            ? FileImage(File(tempFotoPath!))
                            : null,
                    child: tempFotoPath == null || !File(tempFotoPath!).existsSync()
                        ? const Icon(Icons.camera_alt_rounded,
                            size: 32, color: Color(0xFF1565C0))
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ketuk lingkaran di atas untuk foto wajah',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: namaController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Lengkap Karyawan',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: idController,
                  decoration: const InputDecoration(
                    labelText: 'ID Karyawan (contoh: EMP001)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                final namaBaru = namaController.text.trim().isEmpty
                    ? 'Nama Karyawan'
                    : namaController.text.trim();
                final idBaru = idController.text.trim().isEmpty
                    ? 'EMP001'
                    : idController.text.trim();

                await prefs.setString('nama_karyawan', namaBaru);
                await prefs.setString('id_karyawan', idBaru);
                if (tempFotoPath != null) {
                  await prefs.setString('foto_profil_path', tempFotoPath!);
                }

                if (!mounted) return;
                setState(() {
                  _namaKaryawan = namaBaru;
                  _idKaryawan = idBaru;
                  _fotoProfilPath = tempFotoPath;
                });

                if (context.mounted) Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                foregroundColor: Colors.white,
              ),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _prosesAbsen(String jenisAbsen) async {
    await _cekLokasiGPS();
    if (!mounted) return;

    if (_terdeteksiFakeGps) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.gpp_bad_rounded, color: Colors.red),
              SizedBox(width: 8),
              Expanded(child: Text('Lokasi Palsu Terdeteksi')),
            ],
          ),
          content: const Text(
            'Sistem mendeteksi penggunaan Fake GPS / Mock Location pada perangkat Anda. '
            'Silakan nonaktifkan aplikasi lokasi palsu terlebih dahulu sebelum melakukan absensi.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
      return;
    }

    if (_jarakDariKantor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_pesanLokasi),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_jarakDariKantor! > _radiusMaksimal) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.location_off_rounded, color: Colors.red),
              SizedBox(width: 8),
              Expanded(child: Text('Di Luar Radius Kantor')),
            ],
          ),
          content: Text(
            'Jarak Anda saat ini ${_jarakDariKantor!.toStringAsFixed(0)} meter dari titik kantor. '
            'Absensi hanya dapat dilakukan maksimal ${_radiusMaksimal.toStringAsFixed(0)} meter dari lokasi kantor.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
      return;
    }

    final String? pathFoto = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CameraScreen(jenisAbsen: jenisAbsen),
      ),
    );

    if (pathFoto != null && mounted) {
      setState(() => _sedangMengirimData = true);

      final now = DateTime.now();
      final waktuTercatat =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final hariIni = _getKeyTanggalHariIni();

      try {
        final namaFile =
            '${_idKaryawan}_${jenisAbsen.toLowerCase()}_${now.millisecondsSinceEpoch}.jpg';
        await _supabase.storage
            .from('foto-absensi')
            .upload(namaFile, File(pathFoto));

        final String urlFoto =
            _supabase.storage.from('foto-absensi').getPublicUrl(namaFile);

        await _supabase.from('absensi').insert({
          'id_karyawan': _idKaryawan,
          'nama_karyawan': _namaKaryawan,
          'jenis_absen': jenisAbsen,
          'tanggal': hariIni,
          'jam': waktuTercatat,
          'latitude': _posisiSekarang?.latitude,
          'longitude': _posisiSekarang?.longitude,
          'foto_url': urlFoto,
        });

        final prefs = await SharedPreferences.getInstance();
        if (jenisAbsen == 'Masuk') {
          await prefs.setString('jam_masuk_$hariIni', waktuTercatat);
          await prefs.setString('status_masuk_$hariIni', 'Hadir ($waktuTercatat)');
          await prefs.setString('foto_masuk_$hariIni', pathFoto);
        } else {
          await prefs.setString('jam_pulang_$hariIni', waktuTercatat);
          await prefs.setString('status_pulang_$hariIni', 'Pulang ($waktuTercatat)');
          await prefs.setString('foto_pulang_$hariIni', pathFoto);
        }

        if (!mounted) return;
        setState(() {
          _sedangMengirimData = false;
          if (jenisAbsen == 'Masuk') {
            _jamMasuk = waktuTercatat;
            _statusMasuk = 'Hadir ($waktuTercatat)';
            _fotoMasukPath = pathFoto;
          } else {
            _jamPulang = waktuTercatat;
            _statusPulang = 'Pulang ($waktuTercatat)';
            _fotoPulangPath = pathFoto;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Berhasil terkirim ke server! Absensi $jenisAbsen tercatat pada $waktuTercatat.',
            ),
            backgroundColor: Colors.green.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _sedangMengirimData = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengirim ke server Supabase: $e'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Widget _buildTabAbsensi(bool dalamRadius) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: _sedangCekLokasi
                  ? Colors.grey.shade200
                  : (dalamRadius ? Colors.green.shade300 : Colors.red.shade300),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _sedangCekLokasi
                      ? Colors.grey.shade100
                      : (dalamRadius ? Colors.green.shade50 : Colors.red.shade50),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _sedangCekLokasi
                      ? Icons.gps_not_fixed_rounded
                      : (_terdeteksiFakeGps
                          ? Icons.gpp_bad_rounded
                          : (dalamRadius
                              ? Icons.location_on_rounded
                              : Icons.location_off_rounded)),
                  size: 20,
                  color: _sedangCekLokasi
                      ? Colors.grey
                      : (dalamRadius
                          ? Colors.green.shade700
                          : Colors.red.shade700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _pesanLokasi,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: _sedangCekLokasi
                        ? Colors.black54
                        : (dalamRadius
                            ? Colors.green.shade800
                            : Colors.red.shade800),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: 'Perbarui GPS',
                onPressed: _sedangCekLokasi ? null : _cekLokasiGPS,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tanggalSekarang,
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _waktuSekarang,
                style: const TextStyle(
                  color: Color(0xFF0D47A1),
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Status Absensi Hari Ini',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildStatusCard(
                icon: Icons.login_rounded,
                iconColor: Colors.green.shade700,
                bgColor: Colors.green.shade50,
                label: 'Jam Masuk',
                waktu: _jamMasuk,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildStatusCard(
                icon: Icons.logout_rounded,
                iconColor: Colors.orange.shade700,
                bgColor: Colors.orange.shade50,
                label: 'Jam Pulang',
                waktu: _jamPulang,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton.icon(
            onPressed:
                _sedangMengirimData ? null : () => _prosesAbsen('Masuk'),
            icon: const Icon(Icons.face_rounded, color: Colors.white),
            label: const Text(
              'ABSENSI MASUK',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                letterSpacing: 0.4,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: OutlinedButton.icon(
            onPressed:
                _sedangMengirimData ? null : () => _prosesAbsen('Pulang'),
            icon: const Icon(Icons.face_retouching_natural_rounded,
                color: Color(0xFF1565C0)),
            label: const Text(
              'ABSENSI PULANG',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1565C0),
                letterSpacing: 0.4,
              ),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF1565C0), width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Ringkasan Hari Ini',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              _buildRiwayatTile(
                icon: Icons.login_rounded,
                iconBgColor: Colors.green.shade50,
                iconColor: Colors.green.shade700,
                title: 'Absensi Masuk',
                status: _statusMasuk,
                fotoPath: _fotoMasukPath,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _buildRiwayatTile(
                icon: Icons.logout_rounded,
                iconBgColor: Colors.orange.shade50,
                iconColor: Colors.orange.shade700,
                title: 'Absensi Pulang',
                status: _statusPulang,
                fotoPath: _fotoPulangPath,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabRiwayat() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Riwayat Absensi Server',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0D47A1),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Lihat rekap kehadiran dan bukti foto yang tersimpan di Supabase.',
            style: TextStyle(fontSize: 13.5, color: Colors.black54),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => RiwayatScreen(
                      idKaryawan: _idKaryawan,
                      namaKaryawan: _namaKaryawan,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, color: Colors.white),
              label: const Text(
                'BUKA DAFTAR RIWAYAT LENGKAP',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabProfil() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pengaturan Akun & Profil',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0D47A1),
            ),
          ),
          const SizedBox(height: 14),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.badge_rounded, color: Color(0xFF1565C0)),
            title: const Text('Nama & ID Karyawan'),
            subtitle: Text('$_namaKaryawan ($_idKaryawan)'),
          ),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.face_retouching_natural, color: Color(0xFF1565C0)),
            title: const Text('Registrasi Profil & Wajah'),
            subtitle: const Text('Perbarui nama, ID, atau foto profil lokal'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _bukaFormRegistrasiKaryawan,
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _konfirmasiLogout,
              icon: Icon(Icons.logout_rounded, color: Colors.red.shade700),
              label: Text(
                'KELUAR AKUN (LOGOUT)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.red.shade700, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool dalamRadius =
        _jarakDariKantor != null && _jarakDariKantor! <= _radiusMaksimal;
    final bool adaFotoProfil =
        _fotoProfilPath != null && File(_fotoProfilPath!).existsSync();

    return Scaffold(
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _segarkanDashboard,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 48, 20, 28),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                      ),
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(28),
                        bottomRight: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'ABSENSI KARYAWAN',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                                letterSpacing: 0.6,
                              ),
                            ),
                            Row(
                              children: [
                                _buildHeaderAction(
                                  icon: Icons.history_rounded,
                                  tooltip: 'Tab Riwayat',
                                  onTap: () => setState(() => _selectedIndex = 1),
                                ),
                                const SizedBox(width: 8),
                                _buildHeaderAction(
                                  icon: Icons.person_add_alt_1_rounded,
                                  tooltip: 'Registrasi Profil & Wajah',
                                  onTap: _bukaFormRegistrasiKaryawan,
                                ),
                                const SizedBox(width: 8),
                                _buildHeaderAction(
                                  icon: Icons.logout_rounded,
                                  tooltip: 'Keluar Akun (Logout)',
                                  onTap: _konfirmasiLogout,
                                  isDanger: true,
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        InkWell(
                          onTap: _bukaFormRegistrasiKaryawan,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 28,
                                  backgroundColor: Colors.white,
                                  backgroundImage: adaFotoProfil
                                      ? FileImage(File(_fotoProfilPath!))
                                      : null,
                                  child: !adaFotoProfil
                                      ? const Icon(
                                          Icons.person_rounded,
                                          size: 32,
                                          color: Color(0xFF1565C0),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Selamat datang,',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _namaKaryawan,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.18),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          'ID: $_idKaryawan',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.edit_rounded,
                                  color: Colors.white70,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: _selectedIndex == 0
                        ? _buildTabAbsensi(dalamRadius)
                        : (_selectedIndex == 1
                            ? _buildTabRiwayat()
                            : _buildTabProfil()),
                  ),
                ],
              ),
            ),
          ),
          if (_sedangMengirimData)
            Container(
              color: Colors.black45,
              child: const Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text(
                          'Mengirim foto & data ke server...',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.fingerprint_outlined),
            selectedIcon: Icon(Icons.fingerprint_rounded),
            label: 'Absensi',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    return Material(
      color: isDanger
          ? Colors.red.shade600.withValues(alpha: 0.85)
          : Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String label,
    required String waktu,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(color: Colors.black54, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            waktu,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiwayatTile({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String status,
    String? fotoPath,
  }) {
    final bool adaFoto = fotoPath != null && File(fotoPath).existsSync();

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: adaFoto
          ? ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                File(fotoPath),
                width: 46,
                height: 46,
                fit: BoxFit.cover,
              ),
            )
          : Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor),
            ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
      trailing: Text(
        status,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 13,
          color: Colors.black87,
        ),
      ),
    );
  }
}