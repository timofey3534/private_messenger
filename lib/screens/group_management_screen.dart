import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';

/// All available permissions with their human-readable labels (mirrors backend).
const Map<String, String> kAllPermissions = {
  'send_messages': 'Отправлять сообщения',
  'pin_messages': 'Закреплять сообщения',
  'delete_others_messages': 'Удалять чужие сообщения',
  'invite_members': 'Приглашать участников',
  'kick_members': 'Удалять участников',
  'ban_members': 'Банить участников',
  'manage_roles': 'Управлять ролями',
  'manage_group': 'Редактировать группу',
  'view_members': 'Видеть участников',
  'view_message_history': 'Видеть историю',
};

const List<Color> kRoleColors = [
  Color(0xFF8B5CF6), Color(0xFF007AFF), Color(0xFF34C759),
  Color(0xFFFF9500), Color(0xFFFF3B30), Color(0xFFFFD700),
  Color(0xFF5856D6), Color(0xFFAF52DE),
];

class GroupManagementScreen extends StatefulWidget {
  final int groupId;
  final String groupName;
  const GroupManagementScreen({super.key, required this.groupId, required this.groupName});

  @override
  State<GroupManagementScreen> createState() => _GroupManagementScreenState();
}

class _GroupManagementScreenState extends State<GroupManagementScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  final _storage = StorageService();
  late TabController _tab;

  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _bans = [];
  List<Map<String, dynamic>> _roles = [];
  String? _myUsername;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _init();
  }

  Future<void> _init() async {
    _myUsername = await _storage.getUsername();
    final ws = _api.websocket;

    ws.onGroupMembersWithRoles = (gid, members, bans) {
      if (!mounted || gid != widget.groupId) return;
      setState(() {
        _members = members;
        _bans = bans;
        _loading = false;
      });
    };
    ws.onGroupRolesData = (gid, roles) {
      if (!mounted || gid != widget.groupId) return;
      setState(() => _roles = roles);
    };
    ws.onGroupRolesChanged = (gid) {
      if (!mounted || gid != widget.groupId) return;
      _refresh();
    };

    _refresh();
  }

  void _refresh() {
    final ws = _api.websocket;
    ws.getGroupMembersWithRoles(widget.groupId);
    ws.getGroupRoles(widget.groupId);
  }

  @override
  void dispose() {
    final ws = _api.websocket;
    ws.onGroupMembersWithRoles = null;
    ws.onGroupRolesData = null;
    ws.onGroupRolesChanged = null;
    _tab.dispose();
    super.dispose();
  }

  // Find my role position to know what I can do
  int get _myPosition {
    final me = _members.firstWhere(
      (m) => m['username'] == _myUsername,
      orElse: () => {},
    );
    final role = me['role'] as Map<String, dynamic>?;
    return (role?['position'] as num?)?.toInt() ?? 0;
  }

  bool _myPerm(String perm) {
    final me = _members.firstWhere(
      (m) => m['username'] == _myUsername,
      orElse: () => {},
    );
    final role = me['role'] as Map<String, dynamic>?;
    if (role == null) return false;
    if (role['name'] == 'owner') return true;
    final perms = role['permissions'] as Map<String, dynamic>?;
    return perms?[perm] == true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.groupName),
        backgroundColor: ThemeService.primaryColor,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tab,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [Tab(text: 'Участники'), Tab(text: 'Роли')],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tab,
              children: [_buildMembersTab(), _buildRolesTab()],
            ),
    );
  }

  // ─── Members tab ────────────────────────────────────────────────────────────
  Widget _buildMembersTab() {
    return ListView(
      children: [
        ..._members.map(_buildMemberTile),
        if (_bans.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Забаненные', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
          ),
          ..._bans.map(_buildBanTile),
        ],
      ],
    );
  }

  Widget _buildMemberTile(Map<String, dynamic> m) {
    final username = m['username'] as String;
    final role = m['role'] as Map<String, dynamic>?;
    final roleName = role?['name'] as String? ?? 'member';
    final roleColor = _parseColor(role?['color'] as String?);
    final isMe = username == _myUsername;
    final rolePosition = (role?['position'] as num?)?.toInt() ?? 0;
    final canModerate = !isMe && rolePosition < _myPosition;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: roleColor.withOpacity(0.2),
        child: Text(username[0].toUpperCase(), style: TextStyle(color: roleColor, fontWeight: FontWeight.bold)),
      ),
      title: Text(username + (isMe ? ' (вы)' : '')),
      subtitle: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: roleColor.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
            child: Text(roleName, style: TextStyle(color: roleColor, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      trailing: canModerate
          ? PopupMenuButton<String>(
              onSelected: (v) => _onMemberAction(v, username),
              itemBuilder: (_) => [
                if (_myPerm('manage_roles'))
                  const PopupMenuItem(value: 'role', child: Text('Изменить роль')),
                if (_myPerm('kick_members'))
                  const PopupMenuItem(value: 'kick', child: Text('Удалить из группы')),
                if (_myPerm('ban_members'))
                  const PopupMenuItem(value: 'ban', child: Text('Забанить', style: TextStyle(color: Colors.red))),
              ],
            )
          : null,
    );
  }

  Widget _buildBanTile(Map<String, dynamic> b) {
    final username = b['username'] as String;
    return ListTile(
      leading: const CircleAvatar(backgroundColor: Color(0x22FF3B30), child: Icon(Icons.block, color: Colors.red)),
      title: Text(username),
      subtitle: Text(b['reason']?.toString().isNotEmpty == true ? b['reason'] : 'Без причины'),
      trailing: _myPerm('ban_members')
          ? TextButton(
              onPressed: () => _api.websocket.unbanGroupMember(widget.groupId, username),
              child: const Text('Разбанить'))
          : null,
    );
  }

  void _onMemberAction(String action, String username) {
    if (action == 'kick') {
      _api.websocket.kickGroupMember(widget.groupId, username);
    } else if (action == 'ban') {
      _confirmBan(username);
    } else if (action == 'role') {
      _showRolePicker(username);
    }
  }

  void _confirmBan(String username) {
    final reasonCtrl = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text('Забанить $username?'),
      content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Причина (необязательно)')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
        TextButton(
          onPressed: () {
            _api.websocket.banGroupMember(widget.groupId, username, reason: reasonCtrl.text.trim());
            Navigator.pop(ctx);
          },
          child: const Text('Забанить', style: TextStyle(color: Colors.red)),
        ),
      ],
    ));
  }

  void _showRolePicker(String username) {
    // Only roles below my position can be assigned
    final assignable = _roles.where((r) => (r['position'] as num).toInt() < _myPosition).toList();
    showModalBottomSheet(context: context, builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Выбрать роль', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          ...assignable.map((r) => ListTile(
            leading: Icon(Icons.circle, color: _parseColor(r['color'] as String?), size: 16),
            title: Text(r['name'] as String),
            onTap: () {
              _api.websocket.assignGroupRole(
                groupId: widget.groupId, targetUsername: username, roleId: (r['id'] as num).toInt());
              Navigator.pop(context);
            },
          )),
        ],
      ),
    ));
  }

  // ─── Roles tab ──────────────────────────────────────────────────────────────
  Widget _buildRolesTab() {
    final canManage = _myPerm('manage_roles');
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.only(bottom: 80),
          children: _roles.map((r) => _buildRoleTile(r, canManage)).toList(),
        ),
        if (canManage)
          Positioned(
            right: 16, bottom: 16,
            child: FloatingActionButton(
              onPressed: () => _showRoleEditor(null),
              backgroundColor: ThemeService.primaryColor,
              child: const Icon(Icons.add, color: Colors.white),
            ),
          ),
      ],
    );
  }

  Widget _buildRoleTile(Map<String, dynamic> role, bool canManage) {
    final color = _parseColor(role['color'] as String?);
    final isSystem = role['is_system'] == true;
    final perms = (role['permissions'] as Map<String, dynamic>?) ?? {};
    final enabledCount = perms.values.where((v) => v == true).length;
    final position = (role['position'] as num).toInt();
    final editable = canManage && position < _myPosition;

    return ListTile(
      leading: Icon(Icons.shield, color: color),
      title: Text(role['name'] as String, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      subtitle: Text(isSystem ? 'Системная • $enabledCount прав' : '$enabledCount прав'),
      trailing: editable
          ? PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'edit') _showRoleEditor(role);
                if (v == 'delete') _api.websocket.deleteGroupRole((role['id'] as num).toInt());
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Редактировать')),
                if (!isSystem)
                  const PopupMenuItem(value: 'delete', child: Text('Удалить', style: TextStyle(color: Colors.red))),
              ],
            )
          : null,
      onTap: editable ? () => _showRoleEditor(role) : null,
    );
  }

  void _showRoleEditor(Map<String, dynamic>? existing) {
    final isEdit = existing != null;
    final isOwner = existing?['name'] == 'owner' && existing?['is_system'] == true;
    final nameCtrl = TextEditingController(text: existing?['name'] as String? ?? '');
    Color selectedColor = _parseColor(existing?['color'] as String?);
    final perms = <String, bool>{};
    for (final key in kAllPermissions.keys) {
      final existingPerms = existing?['permissions'] as Map<String, dynamic>?;
      perms[key] = existingPerms?[key] == true;
    }
    final isSystem = existing?['is_system'] == true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: DraggableScrollableSheet(
            initialChildSize: 0.8,
            maxChildSize: 0.95,
            minChildSize: 0.5,
            expand: false,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(16),
              children: [
                Center(child: Container(width: 40, height: 4,
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 16),
                Text(isEdit ? 'Редактировать роль' : 'Новая роль',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  enabled: !isSystem, // can't rename system roles
                  decoration: const InputDecoration(labelText: 'Название роли', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                const Text('Цвет', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10, runSpacing: 10,
                  children: kRoleColors.map((c) => GestureDetector(
                    onTap: () => setSheet(() => selectedColor = c),
                    child: Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: c, shape: BoxShape.circle,
                        border: selectedColor.value == c.value
                            ? Border.all(color: Colors.black, width: 3) : null,
                      ),
                    ),
                  )).toList(),
                ),
                const SizedBox(height: 16),
                const Text('Права', style: TextStyle(fontWeight: FontWeight.bold)),
                ...kAllPermissions.entries.map((e) => SwitchListTile(
                  title: Text(e.value),
                  value: perms[e.key] ?? false,
                  onChanged: isOwner ? null : (v) => setSheet(() => perms[e.key] = v),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                )),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ThemeService.primaryColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final colorHex = '#${selectedColor.value.toRadixString(16).substring(2).toUpperCase()}';
                    if (isEdit) {
                      _api.websocket.updateGroupRole(
                        roleId: (existing['id'] as num).toInt(),
                        name: isSystem ? null : name,
                        color: colorHex,
                        permissions: isOwner ? null : perms,
                      );
                    } else {
                      _api.websocket.createGroupRole(
                        groupId: widget.groupId,
                        name: name,
                        color: colorHex,
                        permissions: perms,
                        position: 1,
                      );
                    }
                    Navigator.pop(ctx);
                  },
                  child: Text(isEdit ? 'Сохранить' : 'Создать'),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _parseColor(String? hex) {
    if (hex == null || !hex.startsWith('#')) return ThemeService.primaryColor;
    try {
      return Color(int.parse('FF${hex.substring(1)}', radix: 16));
    } catch (_) {
      return ThemeService.primaryColor;
    }
  }
}
