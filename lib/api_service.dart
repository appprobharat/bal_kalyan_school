import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_page.dart';

class ApiService {
  /// 🔥 CHANGE ONLY HERE
  static const String baseUrl = "https://balkalyan.apppro.in/api";
  static const String Url = "https://balkalyan.apppro.in";
  static const String fileBaseUrl = "https://balkalyan.apppro.in/";

  static const Duration timeout = Duration(seconds: 20);

  static final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
  static Future<Map<String, String>> multipartHeaders() async {
    final token = await _getToken();
    return {'Authorization': 'Bearer $token', 'Accept': 'application/json'};
  }
  static Future<Map<String, String>> headers() async {
    return await _headers();
  }
  // ================= TOKEN =================

  static Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();

    final secureToken = await _secureStorage.read(key: 'auth_token');
    if (secureToken != null && secureToken.isNotEmpty) {
      return secureToken;
    }

    return prefs.getString('auth_token') ?? '';
  }

  // ================= LOGOUT =================

  static Future<void> forceLogout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await _secureStorage.deleteAll();

    if (!context.mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => LoginPage()),
      (_) => false,
    );
  }

  // ================= HEADERS =================

  static Future<Map<String, String>> _headers() async {
    final token = await _getToken();
    return {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
  }

  // ================= POST WITHOUT TOKEN (LOGIN / OTP) =================
  static Future<http.Response?> postPublic(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse("$baseUrl$endpoint"),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body ?? {}),
          )
          .timeout(timeout);

      return response;
    } on TimeoutException {
      debugPrint("⏱ API TIMEOUT: $endpoint");
      return null;
    }
  }

  // ================= GET =================

  static Future<http.Response?> get(
    BuildContext context,
    String endpoint,
  ) async {
    final token = await _getToken();

    if (token.isEmpty) {
      await forceLogout(context);
      return null;
    }

    try {
      final response = await http
          .get(Uri.parse("$baseUrl$endpoint"), headers: await _headers())
          .timeout(timeout);

      if (response.statusCode == 401) {
        await forceLogout(context);
        return null;
      }

      return response;
    } on TimeoutException {
      debugPrint("⏱ API TIMEOUT: $endpoint");
      return null;
    }
  }

  static Future<String> getToken() async {
    return await _getToken();
  }

  // ================= POST =================

  static Future<http.Response?> post(
    BuildContext context,
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _getToken();

    if (token.isEmpty) {
      debugPrint("❌ Token is empty");
      await forceLogout(context);
      return null;
    }

    final url = "$baseUrl$endpoint";
    final headers = await _headers();

    try {
      // ================= REQUEST DEBUG =================
      debugPrint("════════════ API REQUEST ════════════");
      debugPrint("🌐 URL      : $url");
      debugPrint("📤 METHOD   : POST");
      debugPrint("📋 Headers  : $headers");
      debugPrint("📦 Body     : ${jsonEncode(body ?? {})}");
      debugPrint("═════════════════════════════════════");

      final response = await http
          .post(Uri.parse(url), headers: headers, body: jsonEncode(body ?? {}))
          .timeout(timeout);

      // ================= RESPONSE DEBUG =================
      debugPrint("════════════ API RESPONSE ═══════════");
      debugPrint("🌐 URL        : $url");
      debugPrint("✅ StatusCode : ${response.statusCode}");
      debugPrint("📄 Body       : ${response.body}");
      debugPrint("═════════════════════════════════════");

      if (response.statusCode == 401) {
        debugPrint("❌ Unauthorized (401). Logging out...");
        await forceLogout(context);
        return null;
      }

      return response;
    } on TimeoutException {
      debugPrint("⏱ API TIMEOUT: $url");
      return null;
    } catch (e, s) {
      debugPrint("❌ API Exception: $e");
      debugPrint("📌 StackTrace:\n$s");
      return null;
    }
  }
 static Future<http.StreamedResponse?> multipartPost(
    BuildContext context,
    String endpoint, {
    Map<String, String>? fields,
    File? file,
    String fileKey = 'Attachment',
  }) async {
    final token = await _getToken();

    if (token.isEmpty) {
      await forceLogout(context);
      return null;
    }

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse("$baseUrl$endpoint"),
      );

      request.headers.addAll(await multipartHeaders());

      // ✅ FIELDS
      if (fields != null) {
        request.fields.addAll(fields);
      }

      // ✅ FILE
      if (file != null) {
        request.files.add(
          await http.MultipartFile.fromPath(fileKey, file.path),
        );
      }

      final response = await request.send();

      if (response.statusCode == 401) {
        await forceLogout(context);
        return null;
      }

      return response;
    } on TimeoutException {
      debugPrint("⏱ API TIMEOUT: $endpoint");

      return null;
    } catch (e) {
      debugPrint("❌ MULTIPART ERROR => $e");

      return null;
    }
  }
  // ================= SAVE SESSIONS =================
  static Future<void> saveSession(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();

    // TOKEN
    await _secureStorage.write(
      key: 'auth_token',
      value: data['token']?.toString() ?? '',
    );

    await prefs.setString('auth_token', data['token']?.toString() ?? '');

    await prefs.setBool('is_logged_in', true);

    final String userType = data['user_type']?.toString() ?? '';

    final Map<String, dynamic> profile = data['profile'] is Map
        ? Map<String, dynamic>.from(data['profile'])
        : {};

    await prefs.setString('user_type', userType);

   
    // ================= ADMIN =================
    if (userType.toLowerCase() == 'admin') {
      await prefs.setString('admin_name', profile['name']?.toString() ?? '');

      await prefs.setString('admin_photo', profile['photo']?.toString() ?? '');

      await prefs.setString('school_name', profile['school']?.toString() ?? '');

    
    }
    // ================= TEACHER =================
    else if (userType.toLowerCase() == 'teacher') {
      await prefs.setString('teacher_name', profile['name']?.toString() ?? '');
      await prefs.setString(
        'teacher_class',
        profile['class']?.toString() ?? '',
      );
      await prefs.setString(
        'teacher_section',
        profile['section']?.toString() ?? '',
      );
      await prefs.setString('school_name', profile['school']?.toString() ?? '');
      await prefs.setString(
        'teacher_photo',
        profile['photo']?.toString() ?? '',
      );

      debugPrint("TEACHER LOGIN SAVED");
    }
    // ================= STUDENT =================
    else if (userType.toLowerCase() == 'student') {
      await prefs.setString(
        'student_name',
        profile['student_name']?.toString() ?? '',
      );
      await prefs.setString(
        'class_name',
        profile['class_name']?.toString() ?? '',
      );
      await prefs.setString('section', profile['section']?.toString() ?? '');
      await prefs.setString(
        'school_name',
        profile['school_name']?.toString() ?? '',
      );
      await prefs.setString(
        'student_photo',
        profile['student_photo']?.toString() ?? '',
      );
    }

    debugPrint("SAVED PREFS: ${prefs.getKeys()}");
    debugPrint("==================================");
  }
  // ================= FILE DOWNLOAD =================
  static Future<List<int>?> downloadFileBytes(
    BuildContext context,
    String fileUrl,
  ) async {
    final token = await _getToken();

    if (token.isEmpty) {
      await forceLogout(context);
      return null;
    }

    try {
      final response = await http
          .get(
            Uri.parse(fileUrl),
            headers: {'Authorization': 'Bearer $token', 'Accept': '*/*'},
          )
          .timeout(timeout);

      if (response.statusCode == 401) {
        await forceLogout(context);
        return null;
      }

      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }

      return response.bodyBytes;
    } on TimeoutException {
      debugPrint("⏱ DOWNLOAD TIMEOUT");
      return null;
    }
  }

  // ================= ATTACHMENTS =================
  static const siblingUrl = 'https://balkalyan.apppro.in/uploads/no_image.png';

  // ================= FILE / IMAGE URL =================
  static const String noticeUrl = "https://balkalyan.apppro.in/";

  static String getFullUrl(String path) {
    if (path.isEmpty) return '';

    if (path.startsWith('http')) return path;

    return "$noticeUrl$path";
  }
}

class AppColors {
  static const primary = Colors.indigo;
  static const success = Colors.green;
  static const danger = Colors.red;
  static const info = Colors.blue;
  static const designerColor = Colors.orange;
  static const LinearGradient appBarGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0xFF283593), 
    Color(0xFF3F51B5),
    Color(0xFF7986CB), 
  ],
);
}

class AppAssets {
  static const defaultAvatar = 'assets/images/default_avatar.png';
  static const logo = 'assets/images/logo.png';
  static const logo_new = 'assets/images/logo_new.png';

  static const schoolName = "Bal Kalyan Public Sr. Sec. School";
  static const schoolDescription =
      "Empowering Education,Simplifying Management.Smart Digital Solutions for Smarter Schools Smart Solutions for Smarter Schools";

  static const websiteName = "www.balkalyanpublicschool.com";
  static const companyWebsite = "https://www.balkalyanpublicschool.com/";
}