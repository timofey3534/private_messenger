import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';

class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key});

  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  bool _loading = true;
  List<Map<String, dynamic>> _channels = [];
  String? _token;
  String? _username;
  final TextEditingController _postController = TextEditingController();
  int? _selectedChannelId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _token = await _storage.getToken();
    _username = await _storage.getUsername();
    if (_token == null) {
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    }
    final channels = await _api.getChannels(_token!);
    if (!mounted) return;
    setState(() {
      _channels = channels;
      _loading = false;
    });
  }

  Future<void> _join(int channelId) async {
    if (_token == null) return;
    final ok = await _api.joinChannel(_token!, channelId);
    if (ok) await _load();
  }

  Future<void> _postPlain() async {
    if (_token == null || _selectedChannelId == null) return;
    final text = _postController.text.trim();
    if (text.isEmpty) return;
    await _api.createChannelPost(_token!, _selectedChannelId!, content: text);
    _postController.clear();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Posted')));
    }
  }

  Future<void> _createChannelDialog() async {
    final controller = TextEditingController();
    bool isPublic = true;
    bool adminsOnlyPost = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Channel'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  decoration: const InputDecoration(labelText: 'Channel name'),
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
                CheckboxListTile(
                  title: const Text('Admins only can post'),
                  value: adminsOnlyPost,
                  onChanged: (v) => setDialogState(() => adminsOnlyPost = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: () async {
                if (_token == null) return;
                final name = controller.text.trim();
                if (name.isEmpty) return;
                await _api.createChannel(_token!, name,
                  isPublic: isPublic,
                  settings: {'admins_only_post': adminsOnlyPost},
                );
                if (!mounted) return;
                Navigator.pop(ctx);
                await _load();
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
    final isAdmin = (_username == 'Admin');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Channels'),
        backgroundColor: ThemeService.primaryColor,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton(
              onPressed: _createChannelDialog,
              backgroundColor: ThemeService.primaryColor,
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    itemCount: _channels.length,
                    itemBuilder: (context, index) {
                      final ch = _channels[index];
                      final bool isMember = ch['is_member'] == true;
                      return ListTile(
                        selected: _selectedChannelId == ch['id'],
                        title: Text(ch['name'] ?? ''),
                        subtitle: Text(isMember ? 'Joined' : 'Not joined'),
                        trailing: isMember
                            ? const Icon(Icons.check, color: Colors.green)
                            : TextButton(
                                onPressed: () => _join(ch['id'] as int),
                                child: const Text('Join'),
                              ),
                        onTap: () => setState(() => _selectedChannelId = ch['id'] as int),
                      );
                    },
                  ),
                ),
                if (_selectedChannelId != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Theme.of(context).cardColor),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _postController,
                            decoration: const InputDecoration(
                              hintText: 'Write a post (plain text demo)...',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _postPlain,
                          child: const Text('Post'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}


