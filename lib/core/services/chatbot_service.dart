import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/environment.dart';
import '../models/chat_models.dart';

class ChatbotService {
  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access_token');
  }

  Future<List<ChatConversation>> getConversations() async {
    final token = await _getToken();
    if (token == null) return [];

    try {
      final response = await http.get(
        Uri.parse('${Environment.baseUrl}/chatbot/conversations/'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => ChatConversation.fromJson(json)).toList();
      }
    } catch (e) {
      print('Error fetching conversations: $e');
    }
    return [];
  }

  Future<ChatConversation?> getConversation(int id) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final response = await http.get(
        Uri.parse('${Environment.baseUrl}/chatbot/conversations/$id/'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return ChatConversation.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      print('Error fetching conversation detail: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> sendMessage(String message, {int? conversationId}) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final Map<String, dynamic> body = {'message': message};
      if (conversationId != null) {
        body['conversation_id'] = conversationId;
      }

      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/chatbot/chat/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      print('Error sending message: $e');
    }
    return null;
  }
}
