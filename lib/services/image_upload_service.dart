
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class ImageUploadService {
  static const String _cloudName = 'vpv4uoeh';
  static const String _uploadPreset = 'roadcare_upload';

  static Future<String> uploadReportImage(XFile imageFile) async {
    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$_cloudName/image/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _uploadPreset
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          await imageFile.readAsBytes(),
          filename: imageFile.name,
        ),
      );

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    final dynamic data = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String? message;

      if (data is Map) {
        final error = data['error'];

        if (error is Map) {
          message = error['message']?.toString();
        }
      }

      throw Exception(message ?? 'Image upload failed.');
    }

    if (data is! Map) {
      throw Exception('Invalid response from Cloudinary.');
    }

    final imageUrl = data['secure_url']?.toString();

    if (imageUrl == null || imageUrl.isEmpty) {
      throw Exception('Cloudinary did not return an image URL.');
    }

    return imageUrl;
  }
}
