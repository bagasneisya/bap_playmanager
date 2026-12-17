import 'dart:io';

import 'package:image_picker/image_picker.dart';

class BuktiFotoPicker {
  static final ImagePicker _picker = ImagePicker();

  // Memilih foto dari galeri.
  static Future<File?> pilihDariGaleri() async {
    final XFile? hasil = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1920,
    );

    if (hasil == null) {
      return null;
    }

    return File(hasil.path);
  }

  // Mengambil foto menggunakan kamera.
  static Future<File?> ambilDariKamera() async {
    final XFile? hasil = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1920,
    );

    if (hasil == null) {
      return null;
    }

    return File(hasil.path);
  }
}
