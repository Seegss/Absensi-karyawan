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
        scaffoldBackgroundColor: const Color(0xFFF5F7FA),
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
          'Apakah Anda yakin ingin keluar dari akun ini? Anda perlu login kembali untuk melakukan absensi.',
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('nama_karyawan');
      await prefs.remove('id_karyawan');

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
                        ? const Icon(Icons.camera_alt,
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
              Icon(Icons.gpp_bad, color: Colors.red),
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
              Icon(Icons.location_off, color: Colors.red),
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
          ),
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _sedangMengirimData = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengirim ke server Supabase: $e'),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool dalamRadius =
        _jarakDariKantor != null && _jarakDariKantor! <= _radiusMaksimal;
    final bool adaFotoProfil =
        _fotoProfilPath != null && File(_fotoProfilPath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7FA),
        elevation: 0,
        title: const Text(
          'ABSENSI KARYAWAN',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history, color: Color(0xFF1565C0)),
            tooltip: 'Riwayat Absensi Server',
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
          ),
          IconButton(
            icon: const Icon(Icons.person_add_alt_1, color: Color(0xFF1565C0)),
            tooltip: 'Registrasi Profil & Wajah',
            onPressed: _bukaFormRegistrasiKaryawan,
          ),
          IconButton(
            icon: Icon(Icons.logout, color: Colors.red.shade700),
            tooltip: 'Keluar Akun (Logout)',
            onPressed: _konfirmasiLogout,
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _segarkanDashboard,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: _bukaFormRegistrasiKaryawan,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1565C0),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor: Colors.white,
                            backgroundImage: adaFotoProfil
                                ? FileImage(File(_fotoProfilPath!))
                                : null,
                            child: !adaFotoProfil
                                ? const Icon(
                                    Icons.person,
                                    size: 36,
                                    color: Color(0xFF1565C0),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Selamat datang,',
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 14),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _namaKaryawan,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'ID: $_idKaryawan',
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.edit, color: Colors.white70, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _sedangCekLokasi
                            ? Colors.grey.shade300
                            : (dalamRadius
                                ? Colors.green.shade300
                                : Colors.red.shade300),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _sedangCekLokasi
                              ? Icons.gps_not_fixed
                              : (_terdeteksiFakeGps
                                  ? Icons.gpp_bad
                                  : (dalamRadius
                                      ? Icons.location_on
                                      : Icons.location_off)),
                          color: _sedangCekLokasi
                              ? Colors.grey
                              : (dalamRadius ? Colors.green : Colors.red),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _pesanLokasi,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: _sedangCekLokasi
                                  ? Colors.black54
                                  : (dalamRadius
                                      ? Colors.green.shade800
                                      : Colors.red.shade800),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 20),
                          tooltip: 'Perbarui GPS',
                          onPressed: _sedangCekLokasi ? null : _cekLokasiGPS,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _tanggalSekarang,
                    style: const TextStyle(color: Colors.black54, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _waktuSekarang,
                    style: const TextStyle(
                      color: Color(0xFF1565C0),
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Status Absensi',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatusCard(
                          icon: Icons.login,
                          iconColor: Colors.green,
                          label: 'Jam Masuk',
                          waktu: _jamMasuk,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildStatusCard(
                          icon: Icons.logout,
                          iconColor: Colors.orange,
                          label: 'Jam Pulang',
                          waktu: _jamPulang,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _sedangMengirimData
                          ? null
                          : () => _prosesAbsen('Masuk'),
                      icon: const Icon(Icons.face, color: Colors.white),
                      label: const Text(
                        'ABSENSI MASUK',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1565C0),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: OutlinedButton.icon(
                      onPressed: _sedangMengirimData
                          ? null
                          : () => _prosesAbsen('Pulang'),
                      icon: const Icon(Icons.face_retouching_natural,
                          color: Color(0xFF1565C0)),
                      label: const Text(
                        'ABSENSI PULANG',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1565C0),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(
                            color: Color(0xFF1565C0), width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Riwayat Hari Ini',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _buildRiwayatTile(
                          icon: Icons.login,
                          iconBgColor: Colors.green.shade50,
                          iconColor: Colors.green,
                          title: 'Absensi Masuk',
                          status: _statusMasuk,
                          fotoPath: _fotoMasukPath,
                        ),
                        const Divider(height: 1),
                        _buildRiwayatTile(
                          icon: Icons.logout,
                          iconBgColor: Colors.orange.shade50,
                          iconColor: Colors.orange,
                          title: 'Absensi Pulang',
                          status: _statusPulang,
                          fotoPath: _fotoPulangPath,
                        ),
                      ],
                    ),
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
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String waktu,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 28),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(color: Colors.black54, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            waktu,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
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
      leading: adaFoto
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                File(fotoPath),
                width: 44,
                height: 44,
                fit: BoxFit.cover,
              ),
            )
          : Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor),
            ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      trailing: Text(
        status,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    );
  }
}