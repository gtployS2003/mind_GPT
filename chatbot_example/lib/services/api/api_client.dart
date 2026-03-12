import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

class ApiClient {
  static final ApiClient I = ApiClient._();
  ApiClient._() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          debugPrint('REQ[${o.method}] ${o.uri}');
          debugPrint('HEADERS: ${o.headers}');
          debugPrint('DATA: ${o.data}');
          h.next(o);
        },
        onResponse: (r, h) {
          debugPrint('RES[${r.statusCode}] => ${r.data}');
          h.next(r);
        },
        onError: (e, h) {
          debugPrint('ERR[${e.response?.statusCode}] => ${e.response?.data}');
          h.next(e);
        },
      ),
    );
  }

  final Dio dio = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'API_BASE',
        defaultValue: 'http://10.0.2.2:4000', // Android emulator
      ),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  void setToken(String? token) {
    if (token == null || token.isEmpty) {
      dio.options.headers.remove('Authorization');
    } else {
      dio.options.headers['Authorization'] = 'Bearer $token';
    }
  }

  Future<Response> get(String path, {Map<String, dynamic>? query}) {
    return dio.get(path, queryParameters: query);
  }

  Future<Response> post(String path, {dynamic body}) {
    return dio.post(path, data: body);
  }

  Future<Response> put(String path, {dynamic body}) {
    return dio.put(path, data: body);
  }

  Future<Response> delete(String path, {dynamic body}) {
    return dio.delete(path, data: body);
  }

  Future<Response> patch(String path, {dynamic body}) =>
      dio.patch(path, data: body);
}
