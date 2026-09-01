import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  bool _loading = true;
  List<Map<String, dynamic>> _groups = [];
  String? _token;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _token = await _storage.getToken();
    if (_token == null) {
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    }
    final groups = await _api.getGroups(_token!);
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _loading = false;
    });
  }

  Future<void> _createGroupDialog() async {
    final nameController = TextEditingController();
    bool isPublic = true;
    String encryptionMode = 'per_participant';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Group'),
          content: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Group name'),
              ),
              const SizedBox(height: 16),
              const Text('Access', style: TextStyle(fontWeight: FontWeight.bold)),
              RadioListTile<bool>(
                title: const Text('Public'),
                subtitle: const Text('Anyone can join'),
                value: true,
                groupValue: isPublic,
                onChanged: (v) => setDialogState(() => isPublic = v!),
                contentPadding: EdgeInsets.zero,
              ),
              RadioListTile<bool>(
                title: const Text('Private'),
                subtitle: const Text('Invite only'),
                value: false,
                groupValue: isPublic,
                onChanged: (v) => setDialogState(() => isPublic = v!),
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 8),
              const Text('Encryption', style: TextStyle(fontWeight: FontWeight.bold)),
              RadioListTile<String>(
                title: const Text('Per-participant (E2E)'),
                subtitle: const Text('Each message encrypted for every member — most secure'),
                value: 'per_participant',
                groupValue: encryptionMode,
                onChanged: (v) => setDialogState(() => encryptionMode = v!),
                contentPadding: EdgeInsets.zero,
              ),
              RadioListTile<String>(
                title: const Text('Shared key'),
                subtitle: const Text('One group key, faster — history visible to new members'),
                value: 'shared_key',
                groupValue: encryptionMode,
                onChanged: (v) => setDialogState(() => encryptionMode = v!),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: () async {
                if (_token == null) return;
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                final result = await _api.createGroup(
                  _token!, name,
                  isPublic: isPublic,
                  encryptionMode: encryptionMode,
                );
                if (!mounted) return;
                Navigator.pop(ctx);
                if (result != null) await _load();
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Groups'),
        backgroundColor: ThemeService.primaryColor,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _createGroupDialog,
        backgroundColor: ThemeService.primaryColor,
        child: const Icon(Icons.group_add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _groups.length,
              itemBuilder: (context, index) {
                final g = _groups[index];
                return ListTile(
                  title: Text(g['name'] ?? ''),
                  subtitle: Text('Owner: ${g['owner'] ?? ''}'),
                );
              },
            ),
    );
  }
}


