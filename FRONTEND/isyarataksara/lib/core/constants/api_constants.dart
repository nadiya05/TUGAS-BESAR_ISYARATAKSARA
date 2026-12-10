class ApiConstants {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.18.80:8000',
  );
  static const String latestModelEndpoint = '$baseUrl/api/v1/model/latest';
}
