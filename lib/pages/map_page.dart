// Langkah 5 — Halaman Peta
// - _getPosition() mengikuti alur izin yang disarankan geolocator:
//   cek GPS aktif, cek izin, minta izin, lalu baca lokasi.
// - RichAttributionWidget menampilkan kredit "OpenStreetMap contributors"
//   yang WAJIB dicantumkan saat memakai peta OpenStreetMap.
// - Server tile OpenStreetMap hanya untuk belajar (pemakaian ringan),
//   bukan untuk aplikasi produksi.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/location_model.dart';
import '../services/api_service.dart';

/// Pilihan cara menentukan titik rekomendasi baru.
enum _AddMode { gps, pickOnMap }

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final ApiService _apiService = ApiService();
  final MapController _mapController = MapController();

  // Titik awal peta: gedung lab di Kampus 4 Universitas Ahmad Dahlan
  // (Ringroad Selatan, Tamanan, Banguntapan, Bantul).
  static const LatLng _initialCenter = LatLng(
    -7.832790438431026,
    110.38305321985486,
  );

  List<LocationModel> _locations = [];

  // Tugas 1: mode "Pilih di Peta" dan marker sementara.
  bool _isPicking = false;
  LatLng? _pickedPoint;

  // Mencegah POST ganda saat tombol simpan ditekan berkali-kali.
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fetchLocations();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _fetchLocations() async {
    try {
      final data = await _apiService.getLocations();
      if (!mounted) return;
      setState(() => _locations = data);
    } catch (e) {
      if (!mounted) return;
      _showMessage('Error: $e');
    }
  }

  // Alur izin GPS yang disarankan geolocator
  Future<Position?> _getPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _showMessage('Aktifkan GPS terlebih dahulu.');
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      _showMessage('Izin lokasi ditolak.');
      return null;
    }
    if (permission == LocationPermission.deniedForever) {
      _showMessage('Izin lokasi diblokir. Buka pengaturan aplikasi.');
      await Geolocator.openAppSettings();
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  // Tugas 1: pengguna memilih mau memakai GPS atau mengetuk peta.
  Future<void> _addRecommendation() async {
    final choice = await showModalBottomSheet<_AddMode>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                'Tambah Rekomendasi',
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.my_location, color: Colors.orange),
              title: const Text('Gunakan GPS'),
              subtitle: const Text('Pakai lokasi perangkat saat ini'),
              onTap: () => Navigator.pop(sheetContext, _AddMode.gps),
            ),
            ListTile(
              leading: const Icon(Icons.location_pin, color: Colors.red),
              title: const Text('Pilih di Peta'),
              subtitle: const Text('Tentukan titik dengan mengetuk peta'),
              onTap: () => Navigator.pop(sheetContext, _AddMode.pickOnMap),
            ),
          ],
        ),
      ),
    );

    if (choice == null || !mounted) return;
    switch (choice) {
      case _AddMode.gps:
        await _useGps();
      case _AddMode.pickOnMap:
        _startPicking();
    }
  }

  Future<void> _useGps() async {
    final position = await _getPosition();
    if (position == null || !mounted) return;
    await _showAddForm(LatLng(position.latitude, position.longitude));
  }

  void _startPicking() {
    setState(() {
      _isPicking = true;
      _pickedPoint = null;
    });
    _showMessage(
      'Ketuk peta untuk memilih titik, lalu tekan "Simpan Titik Ini".',
    );
  }

  void _cancelPicking() {
    setState(() {
      _isPicking = false;
      _pickedPoint = null;
    });
  }

  Future<void> _confirmPicked() async {
    final point = _pickedPoint;
    if (point == null) {
      _showMessage('Ketuk peta dulu untuk memilih titik.');
      return;
    }
    await _showAddForm(point);
  }

  // Tugas 2: form nama + deskripsi di bottom sheet agar peta tetap terlihat.
  Future<void> _showAddForm(LatLng point) async {
    final result =
        await showModalBottomSheet<({String name, String description})>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (sheetContext) => _AddRecommendationSheet(point: point),
        );

    if (result == null || !mounted) return;
    await _saveRecommendation(point, result.name, result.description);
  }

  Future<void> _saveRecommendation(
    LatLng point,
    String name,
    String description,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final success = await _apiService.addLocation(
        LocationModel(
          id: '',
          name: name,
          description: description,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      );
      if (!mounted) return;

      if (success) {
        await _fetchLocations();
        if (!mounted) return;
        setState(() {
          _isPicking = false;
          _pickedPoint = null;
        });
        _mapController.move(point, 16);
        _showMessage('Rekomendasi berhasil disimpan!');
      } else {
        _showMessage('Gagal menyimpan data.');
      }
    } catch (e) {
      if (!mounted) return;
      _showMessage('Error: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Nilai tambahan: pindahkan peta ke posisi GPS pengguna.
  Future<void> _goToMyLocation() async {
    final position = await _getPosition();
    if (position == null || !mounted) return;
    _mapController.move(LatLng(position.latitude, position.longitude), 16);
    _showMessage('Peta dipindahkan ke lokasi Anda.');
  }

  // Kembalikan kamera peta ke area kampus.
  void _goToCampus() {
    if (_isPicking) _cancelPicking();
    _mapController.move(_initialCenter, 14);
    _showMessage('Peta kembali ke area kampus.');
  }

  // Tugas 3: detail tempat saat marker diketuk.
  Future<void> _showDetail(LocationModel loc) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.place, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      loc.name,
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                loc.description.trim().isEmpty
                    ? 'Belum ada deskripsi.'
                    : loc.description,
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Text(
                'Lat ${loc.latitude.toStringAsFixed(5)}, '
                'Lng ${loc.longitude.toStringAsFixed(5)}',
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Nilai tambahan: ikon dan warna marker berbeda per jenis makanan.
  ({IconData icon, Color color}) _markerStyle(LocationModel loc) {
    final text = '${loc.name} ${loc.description}'.toLowerCase();

    if (text.contains('kopi') ||
        text.contains('kafe') ||
        text.contains('cafe') ||
        text.contains('coffee')) {
      return (icon: Icons.local_cafe, color: Colors.brown);
    }
    if (text.contains('bakso') ||
        text.contains('ramen') ||
        text.contains('mie') ||
        text.contains('noodle')) {
      return (icon: Icons.ramen_dining, color: Colors.deepOrange);
    }
    if (text.contains('ayam') ||
        text.contains('sate') ||
        text.contains('bakar') ||
        text.contains('grill')) {
      return (icon: Icons.outdoor_grill, color: Colors.redAccent);
    }
    if (text.contains('dessert') ||
        text.contains('kue') ||
        text.contains('es krim') ||
        text.contains('es teh') ||
        text.contains('es jeruk')) {
      return (icon: Icons.icecream, color: Colors.pink);
    }
    return (icon: Icons.restaurant, color: Colors.orange);
  }

  Marker _buildMarker(LocationModel loc) {
    final style = _markerStyle(loc);
    return Marker(
      point: LatLng(loc.latitude, loc.longitude),
      width: 100,
      height: 80,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showDetail(loc),
        child: Column(
          children: [
            Icon(style.icon, color: style.color, size: 35),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(blurRadius: 3, color: Colors.black26),
                ],
              ),
              child: Text(
                loc.name,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Marker sementara saat mode "Pilih di Peta".
  Marker _buildPickedMarker(LatLng point) {
    return Marker(
      point: point,
      width: 48,
      height: 48,
      // Ujung pin berada tepat di titik yang dipilih.
      alignment: Alignment.topCenter,
      child: const Icon(Icons.location_pin, color: Colors.red, size: 48),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('KulinerHunt'),
        actions: [
          IconButton(
            icon: const Icon(Icons.school),
            tooltip: 'Kembali ke kampus',
            onPressed: _goToCampus,
          ),
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: 'Lokasi saya (GPS)',
            onPressed: _goToMyLocation,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang data',
            onPressed: _fetchLocations,
          ),
        ],
      ),
      body: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _initialCenter,
          initialZoom: 14,
          // Tugas 1: saat mode pilih, ketukan peta memindahkan marker sementara.
          onTap: (tapPosition, point) {
            if (!_isPicking) return;
            setState(() => _pickedPoint = point);
          },
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName:
                'com.example.kuliner_hunt', // ganti dengan ID aplikasi
          ),
          MarkerLayer(markers: _locations.map(_buildMarker).toList()),
          // Tugas 1: marker pin sementara hanya tampil saat mode pilih.
          if (_isPicking && _pickedPoint != null)
            MarkerLayer(markers: [_buildPickedMarker(_pickedPoint!)]),
          RichAttributionWidget(
            attributions: [TextSourceAttribution('OpenStreetMap contributors')],
          ),
        ],
      ),
      // Tugas 1: saat mode pilih, tampilkan tombol konfirmasi dan batal.
      floatingActionButton: _isPicking
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton(
                  heroTag: 'cancel-pick',
                  onPressed: _cancelPicking,
                  backgroundColor: Colors.grey.shade200,
                  foregroundColor: Colors.black87,
                  tooltip: 'Batal',
                  child: const Icon(Icons.close),
                ),
                const SizedBox(width: 12),
                FloatingActionButton.extended(
                  heroTag: 'confirm-pick',
                  onPressed: _confirmPicked,
                  icon: const Icon(Icons.check),
                  label: const Text('Simpan Titik Ini'),
                ),
              ],
            )
          : FloatingActionButton.extended(
              onPressed: _addRecommendation,
              icon: const Icon(Icons.add_location_alt),
              label: const Text('Rekomendasiin!'),
            ),
    );
  }
}

/// Form tambah rekomendasi (nama + deskripsi) di dalam bottom sheet.
class _AddRecommendationSheet extends StatefulWidget {
  const _AddRecommendationSheet({required this.point});

  final LatLng point;

  @override
  State<_AddRecommendationSheet> createState() =>
      _AddRecommendationSheetState();
}

class _AddRecommendationSheetState extends State<_AddRecommendationSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(context, (
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Rekomendasi Kuliner',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Lat ${widget.point.latitude.toStringAsFixed(5)}, '
                'Lng ${widget.point.longitude.toStringAsFixed(5)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nama Tempat / Menu',
                  hintText: 'Misal: Nasi Goreng Pak Kumis',
                  prefixIcon: Icon(Icons.fastfood, color: Colors.orange),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Nama tempat tidak boleh kosong.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                minLines: 2,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi (opsional)',
                  hintText: 'Misal: menu andalan, kisaran harga',
                  prefixIcon: Icon(Icons.notes, color: Colors.orange),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
