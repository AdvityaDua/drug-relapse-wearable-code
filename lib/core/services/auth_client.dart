import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

final authClientProvider = Provider<AuthClient>((ref) {
  return AuthClient(ref);
});

class AuthClient extends http.BaseClient {
  final Ref _ref;
  final http.Client _inner = http.Client();

  AuthClient(this._ref);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    
    // Create a copy of the request to prevent "request already sent" errors
    http.BaseRequest newRequest = _copyRequest(request);

    if (token != null && newRequest.headers['Authorization'] == null) {
      newRequest.headers['Authorization'] = 'Bearer $token';
    }

    var response = await _inner.send(newRequest);

    if (response.statusCode == 401) {
      // Token might be expired, attempt to refresh
      final authNotifier = _ref.read(authProvider.notifier);
      final refreshed = await authNotifier.refreshToken();

      if (refreshed) {
        // Clone the original request again for retry
        final newToken = prefs.getString('access_token');
        if (newToken != null) {
          final retryRequest = _copyRequest(request);
          retryRequest.headers['Authorization'] = 'Bearer $newToken';
          response = await _inner.send(retryRequest);
        }
      } else {
        // Refresh failed, logout
        authNotifier.logout();
      }
    }

    return response;
  }

  http.BaseRequest _copyRequest(http.BaseRequest request) {
    if (request is http.Request) {
      final newReq = http.Request(request.method, request.url)
        ..encoding = request.encoding
        ..bodyBytes = request.bodyBytes;
      newReq.headers.addAll(request.headers);
      return newReq;
    } else if (request is http.MultipartRequest) {
      final newReq = http.MultipartRequest(request.method, request.url)
        ..fields.addAll(request.fields)
        ..files.addAll(request.files);
      newReq.headers.addAll(request.headers);
      return newReq;
    }
    // Fallback
    final newReq = http.Request(request.method, request.url);
    newReq.headers.addAll(request.headers);
    return newReq;
  }
}
