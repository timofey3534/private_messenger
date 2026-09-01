import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';
import '../widgets/themed_components.dart';
import 'chat_screen.dart';

class ProfileScreen extends StatefulWidget {
  final String username;
  const ProfileScreen({super.key, required this.username});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with TickerProviderStateMixin {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _slideAnimation;
  
  String? _token;
  String? _currentUsername;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  bool _isFriend = false;
  bool _requestSent = false;
  bool _hasIncomingRequest = false;
  int? _incomingRequestId;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _slideAnimation = Tween<double>(begin: 50.0, end: 0.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    
    _init();
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _storage.loadCurrentAccount();
    _token = await _storage.getToken();
    _currentUsername = await _storage.getUsername();
    
    if (_token == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }

    await Future.wait([
      _loadProfile(),
      _checkFriendshipStatus(),
    ]);
  }

  Future<void> _loadProfile() async {
    try {
      // Connect to WebSocket and get profile
      await _api.websocket.connect();
      
      // Wait for connection to stabilize
      int retries = 0;
      while (!_api.websocket.connected && retries < 10) {
        await Future.delayed(const Duration(milliseconds: 500));
        retries++;
      }
      
      if (!_api.websocket.connected) {
        throw Exception('Failed to connect to server');
      }
      
      final profile = await _api.websocket.getUserProfile(widget.username);
      if (mounted) {
        setState(() {
          _profile = profile;
          _loading = false;
        });
      }
    } catch (e) {
      print('Error loading profile: $e');
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _checkFriendshipStatus() async {
    if (_token == null) return;

    try {
      // Use WebSocket data instead
      final websocketService = _api.websocket;
      final friends = websocketService.friends.value.map((f) => f['username'] as String).toList();
      final requests = websocketService.friendRequests.value;
      
      final isFriend = friends.contains(widget.username);
      final outgoing = requests.where((req) => req['from_user'] == _currentUsername && req['to_user'] == widget.username).toList();
      final incoming = requests.where((req) => req['from_user'] == widget.username && req['to_user'] == _currentUsername).toList();

      final requestSent = outgoing.isNotEmpty;
      final hasIncomingRequest = incoming.isNotEmpty;
      final incomingId = hasIncomingRequest ? (incoming.first['id'] as num?)?.toInt() : null;

      if (mounted) {
        setState(() {
          _isFriend = isFriend;
          _requestSent = requestSent;
          _hasIncomingRequest = hasIncomingRequest;
          _incomingRequestId = incomingId;
        });
      }
    } catch (e) {
      print('Error checking friendship status: $e');
    }
  }

  Future<void> _sendFriendRequest() async {
    if (_token == null) return;
    try {
      final websocketService = _api.websocket;
      if (!websocketService.connected) await websocketService.connect();
      final currentUser = _currentUsername ?? await _storage.getUsername();
      if (currentUser != null) await websocketService.authenticate(_token!, currentUser);
      websocketService.sendFriendRequest(widget.username);
      if (mounted) {
        setState(() => _requestSent = true);
        _showSnackbar('Заявка в друзья отправлена!');
      }
    } catch (e) {
      _showSnackbar('Ошибка отправки заявки', isError: true);
    }
  }

  Future<void> _acceptFriendRequest() async {
    if (_token == null) return;
    final requestId = _incomingRequestId;
    final ws = _api.websocket;
    if (requestId != null) {
      ws.respondToFriendRequest(requestId, 'accept');
    } else {
      // Fallback: send a request back (server will auto-accept mutual requests)
      ws.sendFriendRequest(widget.username);
    }
    if (mounted) {
      setState(() { _isFriend = true; _hasIncomingRequest = false; });
      _showSnackbar('Заявка принята!');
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

  String _formatDate(String? dateString) {
    if (dateString == null) return 'Неизвестно';
    try {
      final date = DateTime.parse(dateString);
      final now = DateTime.now();
      final difference = now.difference(date);
      
      if (difference.inDays > 365) {
        return '${(difference.inDays / 365).floor()} лет назад';
      } else if (difference.inDays > 30) {
        return '${(difference.inDays / 30).floor()} месяцев назад';
      } else if (difference.inDays > 0) {
        return '${difference.inDays} дней назад';
      } else if (difference.inHours > 0) {
        return '${difference.inHours} часов назад';
      } else {
        return 'Недавно';
      }
    } catch (e) {
      return 'Неизвестно';
    }
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _showSnackbar('Скопировано в буфер обмена');
  }

  @override
  Widget build(BuildContext context) {
    final isOwnProfile = _currentUsername == widget.username;
    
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
                title: widget.username,
                subtitle: isOwnProfile ? 'Ваш профиль' : 'Профиль пользователя',
                actions: [
                  if (!isOwnProfile && !_loading)
                    PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'chat' && _isFriend) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                currentUser: _currentUsername!,
                                otherUser: widget.username,
                              ),
                            ),
                          );
                        } else if (value == 'block') {
                          _showSnackbar('Функция блокировки скоро будет доступна');
                        } else if (value == 'report') {
                          _showSnackbar('Функция жалоб скоро будет доступна');
                        }
                      },
                      itemBuilder: (context) => [
                        if (_isFriend)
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
                          value: 'block',
                          child: Row(
                            children: [
                              Icon(Icons.block, size: 20, color: Colors.red),
                              SizedBox(width: 8),
                              Text('Заблокировать', style: TextStyle(color: Colors.red)),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'report',
                          child: Row(
                            children: [
                              Icon(Icons.report, size: 20, color: Colors.orange),
                              SizedBox(width: 8),
                              Text('Пожаловаться', style: TextStyle(color: Colors.orange)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              Expanded(
                child: ThemedScreenContent(
                  child: _loading
                    ? Center(child: CircularProgressIndicator(color: ThemeService.primaryColor))
                    : _profile == null
                        ? _buildErrorState()
                        : FadeTransition(
                            opacity: _fadeAnimation,
                            child: AnimatedBuilder(
                              animation: _slideAnimation,
                              builder: (context, child) {
                                return Transform.translate(
                                  offset: Offset(0, _slideAnimation.value),
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.only(bottom: 80),
                                    child: Column(
                                      children: [
                                        _buildProfileHeader(),
                                        const SizedBox(height: 24),
                                        if (!isOwnProfile) _buildActionButtons(),
                                        if (!isOwnProfile) const SizedBox(height: 24),
                                        _buildInfoSection(),
                                        const SizedBox(height: 24),
                                        _buildPublicKeySection(),
                                      ],
                                    ),
                                  ),
                                );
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

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.person_off_outlined,
            size: 64,
            color: Theme.of(context).brightness == Brightness.dark
                ? ThemeService.textDarkSecondary
                : ThemeService.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            'Профиль недоступен',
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
            'Не удалось загрузить профиль пользователя',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? ThemeService.textDarkSecondary
                  : ThemeService.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          ThemedButton(
            text: 'Попробовать снова',
            onPressed: () {
              setState(() => _loading = true);
              _init();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeader() {
    final isOnline = _profile?['is_online'] == true;
    final lastSeen = _profile?['last_seen'];
    
    return ThemedCard(
      child: Column(
        children: [
          Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: ThemeService.primaryGradient,
                      ),
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(
                          color: ThemeService.primaryColor.withOpacity(0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        widget.username.substring(0, 1).toUpperCase(),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: ThemeService.white,
                        ),
                      ),
                    ),
                  ),
                  if (!(_currentUsername == widget.username))
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: isOnline ? ThemeService.statusOnline : ThemeService.statusOffline,
                          shape: BoxShape.circle,
                          border: Border.all(color: ThemeService.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: ThemeService.translucentBlack(0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.username,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (!(_currentUsername == widget.username)) ...[
                      Row(
                        children: [
                          Icon(
                            isOnline ? Icons.circle : Icons.circle_outlined,
                            size: 12,
                            color: isOnline ? ThemeService.statusOnline : ThemeService.statusOffline,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isOnline ? 'Онлайн' : 'Был в сети ${_formatDate(lastSeen)}',
                            style: TextStyle(
                              fontSize: 14,
                              color: Theme.of(context).brightness == Brightness.dark
                                  ? ThemeService.textDarkSecondary
                                  : ThemeService.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (_isFriend)
                          ThemedStatusChip(
                            text: 'Друг',
                            color: ThemeService.chipMemberBg,
                          ),
                        if (_requestSent)
                          ThemedStatusChip(
                            text: 'Заявка отправлена',
                            color: ThemeService.chipPendingBg,
                          ),
                        if (_hasIncomingRequest)
                          ThemedStatusChip(
                            text: 'Хочет дружить',
                            color: ThemeService.badgeUnreadBg,
                          ),
                        if (_currentUsername == widget.username)
                          ThemedStatusChip(
                            text: 'Это вы',
                            color: ThemeService.chipPublicBg,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        if (_isFriend) ...[
          Expanded(
            child: ThemedButton(
              text: 'Написать',
              icon: Icons.chat,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatScreen(
                    currentUser: _currentUsername!,
                    otherUser: widget.username,
                  ),
                ),
              ),
            ),
          ),
        ] else if (_hasIncomingRequest) ...[
          Expanded(
            child: ThemedButton(
              text: 'Принять заявку',
              icon: Icons.person_add,
              backgroundColor: ThemeService.successColor,
              onPressed: _acceptFriendRequest,
            ),
          ),
        ] else if (_requestSent) ...[
          Expanded(
            child: ThemedButton(
              text: 'Заявка отправлена',
              icon: Icons.hourglass_empty,
              isSecondary: true,
              onPressed: null,
            ),
          ),
        ] else ...[
          Expanded(
            child: ThemedButton(
              text: 'Добавить в друзья',
              icon: Icons.person_add,
              onPressed: _sendFriendRequest,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildInfoSection() {
    final createdAt = _profile?['created_at'];
    final bio = _profile?['bio'] ?? '';
    
    return ThemedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Информация',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).brightness == Brightness.dark
                  ? ThemeService.textDarkPrimary
                  : ThemeService.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          
          // Bio section
          _buildInfoRow(
            icon: Icons.info_outline,
            title: 'О себе',
            value: bio.isEmpty ? 'Не указано' : bio,
            isExpandable: bio.length > 100,
          ),
          const SizedBox(height: 16),
          
          // Join date
          _buildInfoRow(
            icon: Icons.calendar_today,
            title: 'Дата регистрации',
            value: _formatDate(createdAt),
          ),
          const SizedBox(height: 16),
          
          // Security info
          _buildInfoRow(
            icon: Icons.security,
            title: 'Шифрование',
            value: 'RSA-2048 + AES-256-GCM',
            valueColor: ThemeService.successColor,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String value,
    Color? valueColor,
    bool isExpandable = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: Theme.of(context).brightness == Brightness.dark
              ? ThemeService.textDarkSecondary
              : ThemeService.textSecondary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? ThemeService.textDarkSecondary
                      : ThemeService.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  color: valueColor ?? (Theme.of(context).brightness == Brightness.dark
                      ? ThemeService.textDarkPrimary
                      : ThemeService.textPrimary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPublicKeySection() {
    final publicKey = _profile?['public_key'] ?? '';
    
    if (publicKey.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return ThemedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.key,
                color: Theme.of(context).brightness == Brightness.dark
                    ? ThemeService.textDarkSecondary
                    : ThemeService.textSecondary,
              ),
              const SizedBox(width: 12),
              Text(
                'Публичный ключ',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? ThemeService.textDarkPrimary
                      : ThemeService.textPrimary,
                ),
              ),
              const Spacer(),
              ThemedIconButton(
                icon: Icons.copy,
                onPressed: () => _copyToClipboard(publicKey),
                tooltip: 'Копировать',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? ThemeService.backgroundCardDark.withOpacity(0.5)
                  : ThemeService.grey(50),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).brightness == Brightness.dark
                    ? ThemeService.white24
                    : ThemeService.grey(200),
              ),
            ),
            child: SelectableText(
              publicKey,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Theme.of(context).brightness == Brightness.dark
                    ? ThemeService.textDarkSecondary
                    : ThemeService.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.verified_user,
                size: 16,
                color: ThemeService.successColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Этот ключ используется для шифрования сообщений',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? ThemeService.textDarkLight
                        : ThemeService.textLight,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


