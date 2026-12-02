class ApiConstants {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.165.194:8000',
  );
  static const String latestModelEndpoint = '$baseUrl/api/v1/model/latest';
}
