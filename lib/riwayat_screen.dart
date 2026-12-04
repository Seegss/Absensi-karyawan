import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RiwayatScreen extends StatefulWidget {
  final String idKaryawan;
  final String namaKaryawan;

  const RiwayatScreen({
    super.key,
    required this.idKaryawan,
    required this.namaKaryawan,
  });

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  final _supabase = Supabase.instance.client;
  late Future<List> _futureRiwayat;

  @override
  void initState() {
    super.initState();
    _futureRiwayat = _ambilDataRiwayat();
  }

  Future<List> _ambilDataRiwayat() async {
    final response = await _supabase
        .from('absensi')
        .select()
        .eq('id_karyawan', widget.idKaryawan)
        .order('created_at', ascending: false);

    return List.from(response);
  }

  Future<void> _muatUlang() async {
    final dataBaru = _ambilDataRiwayat();
    setState(() {
      _futureRiwayat = dataBaru;
    });
    await dataBaru;
  }

  void _tampilkanDetailFoto(Map item) {
    final String? fotoUrl = item['foto_url'];
    final String jenis = item['jenis_absen'] ?? '-';
    final String tanggal = item['tanggal'] ?? '-';
    final String jam = item['jam'] ?? '-';
    final double? lat = (item['latitude'] as num?)?.toDouble();
    final double? lng = (item['longitude'] as num?)?.toDouble();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Bukti Absensi $jenis'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (fotoUrl != null && fotoUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 260,
                    height: 260,
                    child: Image.network(
                      fotoUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return const Center(child: CircularProgressIndicator());
                      },
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: Colors.grey.shade200,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.broken_image,
                                size: 40, color: Colors.red),
                            const SizedBox(height: 8),
                            Text(
                              'Gagal memuat foto.\nPastikan bucket foto-absensi Public.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                Container(
                  width: 260,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Text(
                      'Data foto tidak tersedia',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text('Tanggal: $tanggal'),
              Text('Waktu: $jam WIB'),
              if (lat != null && lng != null)
                Text(
                  'Lokasi: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riwayat Absensi Server',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.namaKaryawan} (${widget.idKaryawan})',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat Ulang',
            onPressed: _muatUlang,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _muatUlang,
        child: FutureBuilder<List>(
          future: _futureRiwayat,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24.0),
                children: [
                  const SizedBox(height: 100),
                  const Icon(Icons.cloud_off, size: 54, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(
                    'Gagal mengambil data dari server:\n${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: ElevatedButton(
                      onPressed: _muatUlang,
                      child: const Text('Coba Lagi'),
                    ),
                  ),
                ],
              );
            }

            final daftarAbsen = snapshot.data ?? [];

            if (daftarAbsen.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24.0),
                children: const [
                  SizedBox(height: 140),
                  Center(
                    child: Text(
                      'Belum ada riwayat absensi di server untuk ID ini.\nTarik layar ke bawah untuk menyegarkan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54, fontSize: 15),
                    ),
                  ),
                ],
              );
            }

            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: daftarAbsen.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final Map item = daftarAbsen[index];
                final String jenis = item['jenis_absen'] ?? '-';
                final bool isMasuk = jenis == 'Masuk';
                final String tanggal = item['tanggal'] ?? '-';
                final String jam = item['jam'] ?? '-';
                final String? fotoUrl = item['foto_url'];

                return Card(
                  color: Colors.white,
                  elevation: 0.5,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    onTap: () => _tampilkanDetailFoto(item),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: fotoUrl != null && fotoUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              fotoUrl,
                              width: 50,
                              height: 50,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  CircleAvatar(
                                backgroundColor: isMasuk
                                    ? Colors.green.shade50
                                    : Colors.orange.shade50,
                                child: Icon(
                                  isMasuk ? Icons.login : Icons.logout,
                                  color: isMasuk ? Colors.green : Colors.orange,
                                ),
                              ),
                            ),
                          )
                        : CircleAvatar(
                            backgroundColor: isMasuk
                                ? Colors.green.shade50
                                : Colors.orange.shade50,
                            child: Icon(
                              isMasuk ? Icons.login : Icons.logout,
                              color: isMasuk ? Colors.green : Colors.orange,
                            ),
                          ),
                    title: Text(
                      'Absensi $jenis',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text('Tanggal: $tanggal'),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          jam,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isMasuk
                                ? Colors.green.shade700
                                : Colors.orange.shade700,
                          ),
                        ),
                        const Text(
                          'Lihat foto',
                          style: TextStyle(fontSize: 11, color: Colors.black45),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}