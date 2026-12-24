import 'package:flutter/foundation.dart';

import '../../../core/api/paginated.dart';
import '../../../core/utils/paged_list_mixin.dart';
import '../../auth/models/user.dart';
import '../services/staff_service.dart';

/// The staff list (search and active filter) and the create, edit and
/// status actions. Failures are thrown as `ApiException` so forms can show
/// field errors.
class StaffProvider extends ChangeNotifier with PagedListMixin<User> {
  StaffProvider(this._service);

  final StaffService _service;

  String _search = '';
  bool? _activeFilter;

  String get search => _search;

  /// `null` = all, `true` = active only, `false` = inactive only.
  bool? get activeFilter => _activeFilter;

  @override
  Future<Paginated<User>> fetchPage(int page) =>
      _service.list(page: page, search: _search, isActive: _activeFilter);

  Future<void> setSearch(String value) async {
    if (value.trim() == _search) return;
    _search = value.trim();
    await refresh();
  }

  Future<void> setActiveFilter(bool? value) async {
    if (value == _activeFilter) return;
    _activeFilter = value;
    await refresh();
  }

  Future<User> fetch(int id) => _service.get(id);

  Future<User> create({
    required String name,
    required String username,
    required String email,
    required String phone,
    required String password,
  }) async {
    final user = await _service.create(
      name: name,
      username: username,
      email: email,
      phone: phone,
      password: password,
    );
    // Reload so the new account appears in its sorted place.
    await refresh();
    return user;
  }

  Future<User> update(
    int id, {
    required String name,
    required String email,
    required String phone,
    String? password,
  }) async {
    final user = await _service.update(id, name: name, email: email, phone: phone, password: password);
    replaceWhere((item) => item.id == id, user);
    return user;
  }

  Future<User> setActive(User staff, {required bool isActive}) async {
    final user = await _service.setActive(staff.id, isActive: isActive);
    if (_activeFilter != null && _activeFilter != isActive) {
      // It no longer matches the filter.
      await refresh();
    } else {
      replaceWhere((item) => item.id == staff.id, user);
    }
    return user;
  }
}
