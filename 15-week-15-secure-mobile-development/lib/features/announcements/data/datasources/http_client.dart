import 'package:dio/dio.dart';

import '../../../../core/security/network_security.dart';

Dio buildHttpClient({String baseUrl = kAnnouncementsBaseUrl}) {
  final validatedUri = NetworkSecurityPolicy.validateHttpsUrl(baseUrl);
  return Dio(
    BaseOptions(
      baseUrl: validatedUri.toString(),
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );
}
