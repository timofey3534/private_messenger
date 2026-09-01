import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';
import '../widgets/themed_components.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';

class FriendRequestsScreen extends StatefulWidget {
  const FriendRequestsScreen({super.key});

  @override
  State<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends State<FriendRequestsScreen> with TickerProviderStateMixin {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _sendController = TextEditingController();

  late TabController _tabController;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  String? _token;
  String? _currentUsername;
  
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<String> _friends = [];
  List<Map<String, dynamic>> _users = [];
  
  bool _loading = true;
  bool _searchingUsers = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    
    _searchController.addListener(_onSearchChanged);
    _init();
    _animationController.forward();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _animationController.dispose();
    _searchController.dispose();
    _sendController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text.trim();
    });
    if (_tabController.index == 3) {
      _searchUsers();
    }
  }

  Future<void> _init() async {
    await _storage.loadCurrentAccount();
    _token = await _storage.getToken();
    _currentUsername = await _storage.getUsername();
    await _loadData();
  }

  Future<void> _loadData() async {
    if (_token == null) {
      if (mounted) {
      setState(() => _loading = false);
      }
      return;
    }

    try {
    // Use WebSocket data instead of HTTP API
    final websocketService = _api.websocket;
    final data = websocketService.friendRequests.value;
    final friends = websocketService.friends.value.map((f) => f['username'] as String).toList();
      
    final incomingRaw = data.where((req) => req['to_user'] == _currentUsername && req['status'] == 'pending').toList();
    final outgoingRaw = data.where((req) => req['from_user'] == _currentUsername && req['status'] == 'pending').toList();
      
      // Filter out already friends
    final filteredIncoming = incomingRaw.where((r) {
      final fromUser = (r['from_user'] ?? '').toString();
      return fromUser.isNotEmpty && !friends.contains(fromUser);
    }).toList();
      
    final filteredOutgoing = outgoingRaw.where((r) {
      final toUser = (r['to_user'] ?? '').toString();
      return toUser.isNotEmpty && !friends.contains(toUser);
    }).toList();

      if (mounted) {
    setState(() {
      _incoming = filteredIncoming;
      _outgoing = filteredOutgoing;
      _friends = friends;
      _loading = false;
    });
      }
    } catch (e) {
      print('Error loading friend data: $e');
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _searchUsers() async {
    if (_searchQuery.isEmpty || _token == null) {
      setState(() {
        _users = [];
        _searchingUsers = false;
      });
      return;
    }

    setState(() => _searchingUsers = true);

    try {
      // Use WebSocket data instead
      final websocketService = _api.websocket;
      final allUsers = websocketService.allUsers.value;
      final filteredUsers = allUsers.where((user) {
        final username = user['username'] as String;
        return username.toLowerCase().contains(_searchQuery.toLowerCase()) &&
               username != _currentUsername &&
               !_friends.contains(username);
      }).toList();

      if (mounted) {
        setState(() {
          _users = filteredUsers;
          _searchingUsers = false;
        });
      }
    } catch (e) {
      print('Error searching users: $e');
      if (mounted) {
        setState(() => _searchingUsers = false);
      }
    }
  }

  Future<void> _sendFriendRequest(String username) async {
    if (_token == null) return;

    // Check if already friends or request exists
    if (_friends.contains(username)) {
      _showSnackbar('Вы уже друзья', isError: false);
      return;
    }

    final alreadyOutgoing = _outgoing.any((r) => (r['to'] ?? '') == username);
    if (alreadyOutgoing) {
      _showSnackbar('Заявка уже отправлена', isError: false);
      return;
    }

    final hasIncoming = _incoming.any((r) => (r['from'] ?? '') == username);
    if (hasIncoming) {
      _showSnackbar('Этот пользователь уже отправил вам заявку', isError: false);
      return;
    }

    try {
      final websocketService = _api.websocket;
      if (!websocketService.connected) {
        await websocketService.connect();
      }
      final me = await _storage.getUsername();
      if (me != null) {
        await websocketService.authenticate(_token!, me);
      }
      websocketService.sendFriendRequest(username);
      final success = true;
      if (mounted) {
        _showSnackbar(
          success ? 'Заявка отправлена!' : 'Не удалось отправить заявку',
          isError: !success,
        );
        if (success) {
          await _loadData();
          _sendController.clear();
        }
      }
    } catch (e) {
      _showSnackbar('Ошибка отправки заявки', isError: true);
    }
  }

  Future<void> _respondToRequest(int id, String action) async {
    if (_token == null) return;

    try {
      // Use WebSocket instead of HTTP API
      final websocketService = _api.websocket;
      websocketService.respondToFriendRequest(id, action);
      final success = true;
      if (mounted) {
        _showSnackbar(
          success 
            ? (action == 'accept' ? 'Заявка принята!' : 'Заявка отклонена')
            : 'Не удалось обработать заявку',
          isError: !success,
        );
        if (success) {
          // Refresh friend requests data
          await _loadData();
          
          // If accepted, also refresh friends list in WebSocket
          if (action == 'accept') {
            final websocketService = _api.websocket;
            websocketService.getFriends();
          }
        }
      }
    } catch (e) {
      _showSnackbar('Ошибка обработки заявки', isError: true);
    }
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? ThemeService.errorColor : ThemeService.successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                title: 'Контакты',
                subtitle: 'Друзья и заявки',
                actions: [
                  ThemedIconButton(
                    icon: Icons.person_add,
                    onPressed: () => _tabController.animateTo(2),
                    tooltip: 'Добавить друга',
                  ),
                ],
              ),
              Expanded(
                child: ThemedScreenContent(
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: Column(
                children: [
                        // Search field (only for user search tab)
                        if (_tabController.index == 3)
                          ThemedTextField(
                            controller: _searchController,
                            hintText: 'Поиск пользователей...',
                            prefixIcon: Icons.search,
                            onChanged: (_) => _onSearchChanged(),
                          ),
                        if (_tabController.index == 3) const SizedBox(height: 16),
                        
                        // Tab Bar
                    Container(
                          height: 56,
                      decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(
                              Theme.of(context).brightness == Brightness.dark ? 0.25 : 1.0,
                            ),
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: TabBar(
                              controller: _tabController,
                              indicator: ShapeDecoration(
                                color: ThemeService.primaryColor,
                                shape: const StadiumBorder(),
                              ),
                              indicatorSize: TabBarIndicatorSize.tab,
                              dividerColor: ThemeService.transparent,
                              labelColor: ThemeService.white,
                              unselectedLabelColor: Theme.of(context).brightness == Brightness.dark 
                                  ? ThemeService.white60 
                                  : ThemeService.textSecondary,
                              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                              tabs: [
                                Tab(child: ThemedTab(label: 'Друзья', icon: Icons.people, badgeCount: _friends.length)),
                                Tab(child: ThemedTab(label: 'Входящие', icon: Icons.inbox, badgeCount: _incoming.length)),
                                Tab(child: ThemedTab(label: 'Исходящие', icon: Icons.outbox, badgeCount: _outgoing.length)),
                                Tab(child: ThemedTab(label: 'Поиск', icon: Icons.search, badgeCount: 0)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Content
                        Expanded(
                          child: _loading 
                            ? Center(child: CircularProgressIndicator(color: ThemeService.primaryColor))
                            : TabBarView(
                                controller: _tabController,
                                children: [
                                  _buildFriendsTab(),
                                  _buildIncomingTab(),
                                  _buildOutgoingTab(),
                                  _buildSearchTab(),
                                ],
                              ),
                        ),
                      ],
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

  Widget _buildFriendsTab() {
    if (_friends.isEmpty) {
      return _buildEmptyState(
        icon: Icons.people_outline,
        title: 'Пока нет друзей',
        subtitle: 'Добавьте друзей, чтобы начать общение',
        actionText: 'Найти друзей',
        onAction: () => _tabController.animateTo(3),
      );
    }

    return ListView.builder(
      itemCount: _friends.length,
      padding: const EdgeInsets.only(bottom: 80),
      itemBuilder: (context, index) {
        final username = _friends[index];
        return ThemedCard(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(
                currentUser: _currentUsername!,
                otherUser: username,
              ),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: ThemeService.avatarBgSoft,
                child: Text(
                  username.substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    color: ThemeService.accentViolet,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                    Text(
                      username,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Друг',
                      style: TextStyle(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? ThemeService.textDarkSecondary
                            : ThemeService.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'chat') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          currentUser: _currentUsername!,
                          otherUser: username,
                        ),
                      ),
                    );
                  } else if (value == 'profile') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(username: username),
                      ),
                    );
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'chat',
                    child: Row(
                      children: [
                        Icon(Icons.chat, size: 20),
                        SizedBox(width: 8),
                        Text('Написать'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'profile',
                    child: Row(
                      children: [
                        Icon(Icons.person, size: 20),
                        SizedBox(width: 8),
                        Text('Профиль'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildIncomingTab() {
    if (_incoming.isEmpty) {
      return _buildEmptyState(
        icon: Icons.inbox_outlined,
        title: 'Нет входящих заявок',
        subtitle: 'Заявки в друзья появятся здесь',
      );
    }

    return ListView.builder(
      itemCount: _incoming.length,
      padding: const EdgeInsets.only(bottom: 80),
      itemBuilder: (context, index) {
        final request = _incoming[index];
        final username = request['from'] ?? '';
        final id = (request['id'] as num).toInt();

        return ThemedCard(
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: ThemeService.avatarBgSoft,
                    child: Text(
                      username.isNotEmpty ? username.substring(0, 1).toUpperCase() : '?',
                      style: TextStyle(
                        color: ThemeService.accentViolet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 16,
                      height: 16,
                    decoration: BoxDecoration(
                        color: ThemeService.badgeUnreadBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: ThemeService.white, width: 2),
                      ),
                      child: Icon(
                        Icons.person_add,
                        size: 8,
                        color: ThemeService.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                      username,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Хочет добавить вас в друзья',
                      style: TextStyle(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? ThemeService.textDarkSecondary
                            : ThemeService.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                  ThemedButton(
                    text: 'Принять',
                    width: 80,
                    onPressed: () => _respondToRequest(id, 'accept'),
                    backgroundColor: ThemeService.successColor,
                  ),
                  const SizedBox(width: 8),
                  ThemedButton(
                    text: 'Отклонить',
                    width: 90,
                    isSecondary: true,
                    onPressed: () => _respondToRequest(id, 'decline'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOutgoingTab() {
    return Column(
      children: [
        // Send new request section
        ThemedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Добавить в друзья',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? ThemeService.textDarkPrimary
                      : ThemeService.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ThemedTextField(
                      controller: _sendController,
                      hintText: 'Имя пользователя',
                      prefixIcon: Icons.person_search,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ThemedButton(
                    text: 'Отправить',
                    width: 100,
                    onPressed: () {
                      final username = _sendController.text.trim();
                      if (username.isNotEmpty) {
                        _sendFriendRequest(username);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        
        // Outgoing requests list
        Expanded(
          child: _outgoing.isEmpty
            ? _buildEmptyState(
                icon: Icons.outbox_outlined,
                title: 'Нет исходящих заявок',
                subtitle: 'Отправленные заявки появятся здесь',
              )
            : ListView.builder(
                itemCount: _outgoing.length,
                padding: const EdgeInsets.only(bottom: 80),
                itemBuilder: (context, index) {
                  final request = _outgoing[index];
                  final username = request['to'] ?? '';

                  return ThemedCard(
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: ThemeService.avatarBgSoft,
                          child: Text(
                            username.isNotEmpty ? username.substring(0, 1).toUpperCase() : '?',
                            style: TextStyle(
                              color: ThemeService.accentViolet,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                username,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Заявка отправлена',
                                style: TextStyle(
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? ThemeService.textDarkSecondary
                                      : ThemeService.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ThemedStatusChip(
                          text: 'Ожидание',
                          color: ThemeService.chipPendingBg,
                        ),
                      ],
                    ),
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _buildSearchTab() {
    if (_searchQuery.isEmpty) {
      return _buildEmptyState(
        icon: Icons.search_outlined,
        title: 'Поиск пользователей',
        subtitle: 'Введите имя пользователя для поиска',
      );
    }

    if (_searchingUsers) {
      return Center(child: CircularProgressIndicator(color: ThemeService.primaryColor));
    }

    if (_users.isEmpty) {
      return _buildEmptyState(
        icon: Icons.person_search_outlined,
        title: 'Пользователи не найдены',
        subtitle: 'Попробуйте изменить поисковый запрос',
      );
    }

    return ListView.builder(
      itemCount: _users.length,
      padding: const EdgeInsets.only(bottom: 80),
      itemBuilder: (context, index) {
        final user = _users[index];
        final username = user['username'] as String;
        final isOnline = user['online'] == true;

        return ThemedCard(
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: ThemeService.avatarBgSoft,
                    child: Text(
                      username.isNotEmpty ? username.substring(0, 1).toUpperCase() : '?',
                      style: TextStyle(
                        color: ThemeService.accentViolet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                    decoration: BoxDecoration(
                        color: isOnline ? ThemeService.statusOnline : ThemeService.statusOffline,
                        shape: BoxShape.circle,
                        border: Border.all(color: ThemeService.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          isOnline ? Icons.circle : Icons.circle_outlined,
                          size: 10,
                          color: isOnline ? ThemeService.statusOnline : ThemeService.statusOffline,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isOnline ? 'Онлайн' : 'Офлайн',
                          style: TextStyle(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? ThemeService.textDarkSecondary
                                : ThemeService.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThemedButton(
                    text: 'Добавить',
                    width: 90,
                    onPressed: () => _sendFriendRequest(username),
                  ),
                  const SizedBox(width: 8),
                  ThemedIconButton(
                    icon: Icons.person,
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(username: username),
                      ),
                    ),
                    tooltip: 'Профиль',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionText,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 64,
            color: Theme.of(context).brightness == Brightness.dark
                ? ThemeService.textDarkSecondary
                : ThemeService.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).brightness == Brightness.dark
                  ? ThemeService.textDarkPrimary
                  : ThemeService.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? ThemeService.textDarkSecondary
                  : ThemeService.textSecondary,
            ),
          ),
          if (actionText != null && onAction != null) ...[
            const SizedBox(height: 24),
            ThemedButton(
              text: actionText,
              onPressed: onAction,
            ),
          ],
        ],
            ),
    );
  }
}


