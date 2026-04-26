import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String baseUrl = 'http://192.168.18.5:3000';

class Todo {
  final int id;
  final String title;
  final bool completed;

  Todo({required this.id, required this.title, required this.completed});

  factory Todo.fromJson(Map<String, dynamic> json) {
    return Todo(
      id: json['id'],
      title: json['title'],
      completed: json['completed'] == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'completed': completed ? 1 : 0,
      };

  Todo copyWith({int? id, String? title, bool? completed}) {
    return Todo(
      id: id ?? this.id,
      title: title ?? this.title,
      completed: completed ?? this.completed,
    );
  }
}

class TodoProvider extends ChangeNotifier {
  String? _token;
  List<Todo> _todos = [];
  bool _isLoading = false;
  String? _errorMessage;

  String? get token => _token;
  List<Todo> get todos => _todos;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isLoggedIn => _token != null;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $_token',
      };

  void _setLoading(bool val) {
    _isLoading = val;
    notifyListeners();
  }

  void _setError(String? msg) {
    _errorMessage = msg;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  // ─── AUTH ────────────────────────────────────────────────────────────────

  Future<bool> login(String email, String password) async {
    _setLoading(true);
    _setError(null);
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}), // FIX #1: email bukan username
      );
      final body = jsonDecode(res.body);
      if (res.statusCode == 200 && body['token'] != null) {
        _token = body['token'];
        notifyListeners();
        return true;
      } else {
        _setError(body['message'] ?? 'Login gagal');
        return false;
      }
    } catch (e) {
      _setError('Tidak dapat terhubung ke server');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void logout() {
    _token = null;
    _todos = [];
    _errorMessage = null;
    notifyListeners();
  }

  // ─── TODOS ───────────────────────────────────────────────────────────────

  Future<void> fetchTodos() async {
    _setLoading(true);
    _setError(null);
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/todos'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);          // FIX #2: unwrap envelope
        final List data = body['data'];
        _todos = data.map((e) => Todo.fromJson(e)).toList();
        notifyListeners();
      } else {
        _setError('Gagal memuat todos');
      }
    } catch (e) {
      _setError('Tidak dapat terhubung ke server');
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> addTodo(String title) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/todos'),
        headers: _headers,
        body: jsonEncode({'title': title, 'completed': 0}),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final body = jsonDecode(res.body);          // FIX #3: unwrap envelope
        _todos.add(Todo.fromJson(body['data']));
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> toggleTodo(Todo todo) async {
    final updated = todo.copyWith(completed: !todo.completed);
    final idx = _todos.indexWhere((t) => t.id == todo.id);
    if (idx == -1) return false;

    // Optimistic update
    _todos[idx] = updated;
    notifyListeners();

    try {
      final res = await http.patch(
        Uri.parse('$baseUrl/api/todos/${todo.id}'),
        headers: _headers,
        body: jsonEncode({'completed': updated.completed ? 1 : 0}),
      );
      if (res.statusCode != 200) {
        // Rollback
        _todos[idx] = todo;
        notifyListeners();
        return false;
      }
      return true;
    } catch (e) {
      _todos[idx] = todo;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteTodo(int id) async {
    final backup = List<Todo>.from(_todos);
    _todos.removeWhere((t) => t.id == id);
    notifyListeners();

    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/api/todos/$id'),
        headers: _headers,
      );
      if (res.statusCode != 200) {
        _todos = backup;
        notifyListeners();
        return false;
      }
      return true;
    } catch (e) {
      _todos = backup;
      notifyListeners();
      return false;
    }
  }
}