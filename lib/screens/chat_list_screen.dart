import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';
import '../widgets/themed_components.dart';
import 'chat_screen.dart';
import 'channels_screen.dart';
import 'groups_screen.dart';
import 'profile_manager_screen.dart';
import 'settings_screen.dart';
import 'auth_screen.dart';

class ChatListScreen extends StatefulWidget {
  final String username;
  const ChatListScreen({super.key, required this.username});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with TickerProviderStateMixin {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  
  List<Map<String, dynamic>> _users = [];
  bool _isLoading = true;
  Map<String, int> _unreadCounts = {};
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _loadUsers();
    _loadUnreadCounts();
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final token = await _storage.getToken();
    if (token == null) return;
    
    final users = await _api.getUsers(token);
    if (mounted) setState(() {
      _users = users.where((user) => user['username'] != widget.username).toList();
      _isLoading = false;
    });
  }

  Future<void> _loadUnreadCounts() async {
    final counts = await _storage.getUnreadCounts();
    if (mounted) setState(() {
      _unreadCounts = counts;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      endDrawer: _buildEndDrawer(),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: Theme.of(context).brightness == Brightness.dark
                ? ThemeService.backgroundDarkGradient
                : ThemeService.backgroundLightGradient,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              ThemedScreenHeader(
                title: 'Чаты',
                subtitle: 'Приватные сообщения',
                showBackButton: false,
                actions: [
                  ThemedIconButton(
                    icon: Icons.menu,
                    onPressed: () => Scaffold.of(context).openEndDrawer(),
                  ),
                ],
              ),
              // Quick access to Channels/Groups
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: ThemedButton(
                        text: 'Каналы',
                        icon: Icons.campaign,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ChannelsScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ThemedButton(
                        text: 'Группы',
                        icon: Icons.groups,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const GroupsScreen()),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ThemedScreenContent(
                  child: _isLoading
                      ? Center(
                          child: CircularProgressIndicator(
                            color: ThemeService.primaryColor,
                          ),
                        )
                      : FadeTransition(
                          opacity: _fadeAnimation,
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            itemCount: _users.length,
                            itemBuilder: (context, index) {
                              return _buildUserCard(_users[index], index);
                            },
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEndDrawer() {
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ListTile(
              leading: const Icon(Icons.manage_accounts),
              title: const Text('Switch Account'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ProfileManagerScreen(),
                  ),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Settings'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Logout'),
              onTap: () async {
                Navigator.pop(context);
                await _storage.clearAll();
                if (mounted) {
                  Navigator.pushReplacement(
                    context,
                    PageRouteBuilder(
                      pageBuilder: (context, animation, secondaryAnimation) => const AuthScreen(),
                      transitionsBuilder: (context, animation, secondaryAnimation, child) {
                        return FadeTransition(opacity: animation, child: child);
                      },
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user, int index) {
    // Use real online status from server
    final bool isOnline = user['online'] ?? false;
    final String? typingTo = user['typing_to'];
    final bool isTypingToMe = typingTo == widget.username;
    
    return AnimatedContainer(
      duration: Duration(milliseconds: 300 + (index * 100)),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white,
            Colors.grey[50]!,
          ],
        ),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8B5CF6).withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(20),
        leading: Hero(
          tag: 'avatar_${user['username']}',
          child: Stack(
            children: [
              Container(
                width: 55,
                height: 55,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF8B5CF6).withOpacity(0.8),
                      const Color(0xFF7C3AED).withOpacity(0.8),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: Text(
                    user['username'][0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if ((_unreadCounts[user['username']] ?? 0) > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_unreadCounts[user['username']]}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              // Online status indicator
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    color: isOnline ? Colors.greenAccent[400] : Colors.grey,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
        title: Text(
          user['username'],
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 18,
            color: Color(0xFF1F2937),
          ),
        ),
        subtitle: Text(
          isTypingToMe ? 'typing...' : (isOnline ? 'Online' : 'Offline'),
          style: TextStyle(
            color: isTypingToMe ? Colors.orange[600] : (isOnline ? Colors.green[600] : Colors.grey),
            fontWeight: FontWeight.w500,
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF8B5CF6).withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.arrow_forward_ios,
            color: Color(0xFF8B5CF6),
            size: 16,
          ),
        ),
        onTap: () async {
          await _storage.clearUnread(user['username']);
          await _loadUnreadCounts(); // Reload unread counts
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ChatScreen(
                currentUser: widget.username,
                otherUser: user['username'],
              ),
            ),
          );
        },
      ),
    );
  }
} 