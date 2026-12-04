import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class CameraScreen extends StatefulWidget {
  final String jenisAbsen;

  const CameraScreen({super.key, required this.jenisAbsen});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  bool _isCameraReady = false;
  bool _isTakingPicture = false;

  // Variabel Deteksi Wajah ML Kit
  late final FaceDetector _faceDetector;
  Timer? _scanTimer;
  bool _isScanning = false;
  bool _wajahTerdeteksi = false;
  int _jumlahWajah = 0;

  @override
  void initState() {
    super.initState();
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        minFaceSize: 0.15,
      ),
    );
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );

      await _controller!.initialize();
      if (!mounted) return;

      setState(() {
        _isCameraReady = true;
      });

      // Jalankan pemindaian wajah berkala setiap 700ms
      _scanTimer = Timer.periodic(
        const Duration(milliseconds: 700),
        (_) => _cekWajahBerkala(),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka kamera: $e')),
      );
    }
  }

  Future<void> _cekWajahBerkala() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _isScanning ||
        _isTakingPicture ||
        _controller!.value.isTakingPicture) {
      return;
    }

    _isScanning = true;
    try {
      final XFile tempFile = await _controller!.takePicture();
      final inputImage = InputImage.fromFilePath(tempFile.path);
      final faces = await _faceDetector.processImage(inputImage);

      // Hapus file sementara agar penyimpanan HP tidak penuh
      final file = File(tempFile.path);
      if (await file.exists()) {
        await file.delete();
      }

      if (mounted) {
        setState(() {
          _jumlahWajah = faces.length;
          _wajahTerdeteksi = faces.isNotEmpty;
        });
      }
    } catch (_) {
      // Abaikan jika frame sedang sibuk
    } finally {
      _isScanning = false;
    }
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    _controller?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  Future<void> _ambilFoto() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _isTakingPicture) {
      return;
    }

    if (!_wajahTerdeteksi) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wajah belum terdeteksi! Arahkan wajah ke bingkai.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isTakingPicture = true);
    _scanTimer?.cancel();

    try {
      // Tunggu jika proses scan berkala masih berjalan
      while (_isScanning || _controller!.value.isTakingPicture) {
        await Future.delayed(const Duration(milliseconds: 50));
      }

      final XFile foto = await _controller!.takePicture();

      // Validasi akhir pada foto hasil jepretan
      final inputFoto = InputImage.fromFilePath(foto.path);
      final hasilCekFoto = await _faceDetector.processImage(inputFoto);

      if (hasilCekFoto.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isTakingPicture = false;
          _wajahTerdeteksi = false;
        });
        _scanTimer = Timer.periodic(
          const Duration(milliseconds: 700),
          (_) => _cekWajahBerkala(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Wajah tidak terlihat jelas di foto. Silakan ulangi.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      if (!mounted) return;
      Navigator.pop(context, foto.path);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isTakingPicture = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengambil foto: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color warnaBingkai =
        _wajahTerdeteksi ? Colors.greenAccent : Colors.white;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        title: Text('Verifikasi Wajah - ${widget.jenisAbsen}'),
      ),
      body: !_isCameraReady || _controller == null
          ? const Center(
              child: CircularProgressIndicator(color: Colors.white),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(_controller!),

                // Bingkai Panduan Wajah
                Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 250,
                    height: 330,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: warnaBingkai,
                        width: _wajahTerdeteksi ? 4.0 : 2.5,
                      ),
                      borderRadius: BorderRadius.circular(165),
                    ),
                  ),
                ),

                // Status Deteksi Wajah & Tombol Kamera
                Positioned(
                  bottom: 36,
                  left: 20,
                  right: 20,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _wajahTerdeteksi
                              ? Colors.green.withValues(alpha: 0.85)
                              : Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _wajahTerdeteksi
                                  ? Icons.check_circle
                                  : Icons.face_retouching_off,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _wajahTerdeteksi
                                  ? 'Wajah terdeteksi ($_jumlahWajah) - Siap foto'
                                  : 'Posisikan wajah Anda di dalam bingkai',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: 74,
                        height: 74,
                        child: FloatingActionButton(
                          onPressed: (_isTakingPicture || !_wajahTerdeteksi)
                              ? null
                              : _ambilFoto,
                          backgroundColor: _wajahTerdeteksi
                              ? const Color(0xFF1565C0)
                              : Colors.grey.shade700,
                          child: _isTakingPicture
                              ? const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                              : const Icon(
                                  Icons.camera_alt,
                                  color: Colors.white,
                                  size: 34,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}