import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../services/api_service.dart';
import '../services/theme_service.dart';
import '../widgets/themed_components.dart';
import 'unified_home_screen.dart';
import 'auth_screen.dart';

class AccountManagementScreen extends StatefulWidget {
  const AccountManagementScreen({super.key});

  @override
  State<AccountManagementScreen> createState() => _AccountManagementScreenState();
}

class _AccountManagementScreenState extends State<AccountManagementScreen> {
  final _storageService = StorageService();
  final _api = ApiService();
  List<String> _savedAccounts = [];
  String? _currentAccount;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSavedAccounts();
  }

  Future<void> _loadSavedAccounts() async {
    try {
      final savedAccounts = await _storageService.getSavedAccounts();
      final currentAccount = await _storageService.getCurrentAccount();
      
      setState(() {
        _savedAccounts = savedAccounts;
        _currentAccount = currentAccount;
        _isLoading = false;
      });
      
      print('AccountManagementScreen: Loaded ${savedAccounts.length} saved accounts');
      print('AccountManagementScreen: Current account: $currentAccount');
    } catch (e) {
      print('AccountManagementScreen: Error loading saved accounts: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  // Removed profile/friends logic from account manager

  Future<void> _switchToAccount(String username) async {
    try {
      print('AccountManagementScreen: Switching to account: $username');
      
      final accountData = await _storageService.getAccountData(username);
      if (accountData != null) {
        // If we have a saved password, perform a real login to fetch a fresh token via WebSocket
        final savedPassword = accountData['password'] as String?;
        if (savedPassword != null && savedPassword.isNotEmpty) {
          try {
            // Connect to WebSocket first
            await _api.websocket.connect();
            final loginRes = await _api.websocket.login(username, savedPassword);
            if (loginRes['success'] == true && loginRes['token'] != null) {
              final token = loginRes['token'] as String;
            // Update current session storage
            await _storageService.storeUsername(username);
            await _storageService.storeToken(token);
            final pk = accountData['private_key'] as String?;
            if (pk != null && pk.isNotEmpty) {
              await _storageService.storePrivateKey(pk);
            }
            // Update saved account with fresh token
            await _storageService.storeAccountData(username, {
              'username': username,
              'token': token,
              'private_key': pk ?? '',
              if (savedPassword.isNotEmpty) 'password': savedPassword,
              'timestamp': DateTime.now().toIso8601String(),
            });
            } else {
              _showError('Login failed for saved account $username. Please edit credentials.');
              return;
            }
          } catch (e) {
            print('WebSocket login error: $e');
            _showError('WebSocket login failed for $username. Please check connection.');
            return;
          }
        } else {
          // No saved password — restore stored token and reconnect WS
          await _storageService.setCurrentAccount(username);
          await _storageService.loadCurrentAccount();
          // Disconnect existing WS so UnifiedHomeScreen re-authenticates cleanly
          _api.websocket.disconnect();
        }
        
        setState(() {
          _currentAccount = username;
        });
        
        // Navigate to chat list
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => UnifiedHomeScreen(username: username),
            ),
          );
        }
      } else {
        _showError('Failed to load account data for $username');
      }
    } catch (e) {
      print('AccountManagementScreen: Error switching to account: $e');
      _showError('Failed to switch to account: $e');
    }
  }

  Future<void> _removeAccount(String username) async {
    try {
      print('AccountManagementScreen: Removing account: $username');
      
      await _storageService.removeAccount(username);
      await _loadSavedAccounts();
      
      _showSuccess('Account $username removed successfully');
    } catch (e) {
      print('AccountManagementScreen: Error removing account: $e');
      _showError('Failed to remove account: $e');
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: Colors.red[400],
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  void _showSuccess(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_outline, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: Colors.green[400],
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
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
                title: 'Управление аккаунтами',
                subtitle: 'Сохраненные аккаунты',
                actions: [
                  ThemedIconButton(
                    icon: Icons.add,
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(builder: (context) => const AuthScreen()),
                      );
                    },
                    tooltip: 'Добавить аккаунт',
                  ),
                ],
              ),
              Expanded(
                child: ThemedScreenContent(
                  child: _isLoading
                      ? Center(
                          child: CircularProgressIndicator(
                            color: ThemeService.primaryColor,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_savedAccounts.isEmpty)
                              Expanded(
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.account_circle_outlined,
                                        size: 64,
                                        color: Theme.of(context).brightness == Brightness.dark
                                            ? ThemeService.textDarkSecondary
                                            : ThemeService.textSecondary,
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        'Нет сохраненных аккаунтов',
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
                                        'Создайте новый аккаунт или войдите\nв существующий для сохранения',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Theme.of(context).brightness == Brightness.dark
                                              ? ThemeService.textDarkSecondary
                                              : ThemeService.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 24),
                                      ThemedButton(
                                        text: 'Добавить аккаунт',
                                        icon: Icons.add,
                                        onPressed: () {
                                          Navigator.pushReplacement(
                                            context,
                                            MaterialPageRoute(builder: (context) => const AuthScreen()),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Expanded(
                                child: ListView.builder(
                                  itemCount: _savedAccounts.length,
                                  itemBuilder: (context, index) {
                                    final username = _savedAccounts[index];
                                    final isCurrentAccount = username == _currentAccount;
                                    
                                    return ThemedCard(
                                      onTap: isCurrentAccount ? null : () => _switchToAccount(username),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 50,
                                            height: 50,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: isCurrentAccount
                                                    ? [ThemeService.primaryColor, ThemeService.primaryDarkColor]
                                                    : [ThemeService.backgroundSecondary, ThemeService.backgroundPrimary],
                                              ),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Center(
                                              child: Text(
                                                username.substring(0, 1).toUpperCase(),
                                                style: TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                  color: isCurrentAccount ? ThemeService.white : ThemeService.primaryColor,
                                                ),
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
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    color: isCurrentAccount 
                                                        ? ThemeService.primaryColor 
                                                        : (Theme.of(context).brightness == Brightness.dark
                                                            ? ThemeService.textDarkPrimary
                                                            : ThemeService.textPrimary),
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  isCurrentAccount ? 'Текущий аккаунт' : 'Сохраненный аккаунт',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: isCurrentAccount 
                                                        ? ThemeService.primaryColor 
                                                        : (Theme.of(context).brightness == Brightness.dark
                                                            ? ThemeService.textDarkSecondary
                                                            : ThemeService.textSecondary),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (isCurrentAccount)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: ThemeService.primaryColor.withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.check_circle,
                                                    size: 16,
                                                    color: ThemeService.primaryColor,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Активен',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: ThemeService.primaryColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )
                                          else
                                            ThemedButton(
                                              text: 'Войти',
                                              width: 80,
                                              onPressed: () => _switchToAccount(username),
                                            ),
                                          const SizedBox(width: 8),
                                          PopupMenuButton<String>(
                                            onSelected: (value) {
                                              if (value == 'edit') {
                                                _openEditDialog(username);
                                              } else if (value == 'delete') {
                                                _removeAccount(username);
                                              }
                                            },
                                            itemBuilder: (context) => [
                                              const PopupMenuItem(
                                                value: 'edit',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.edit, size: 20),
                                                    SizedBox(width: 8),
                                                    Text('Редактировать'),
                                                  ],
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'delete',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.delete, size: 20, color: Colors.red),
                                                    SizedBox(width: 8),
                                                    Text('Удалить', style: TextStyle(color: Colors.red)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openEditDialog(String username) async {
    final data = await _storageService.getAccountData(username) ?? {};
    final _usernameCtrl = TextEditingController(text: data['username'] ?? username);
    final _passwordCtrl = TextEditingController(text: data['password'] ?? '');
    final _privateKeyCtrl = TextEditingController(text: data['private_key'] ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Account'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _usernameCtrl, decoration: const InputDecoration(labelText: 'Username')),
              const SizedBox(height: 8),
              TextField(controller: _passwordCtrl, decoration: const InputDecoration(labelText: 'Password'), obscureText: true),
              const SizedBox(height: 8),
              TextField(controller: _privateKeyCtrl, decoration: const InputDecoration(labelText: 'Private Key'), maxLines: 3),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final newUsername = _usernameCtrl.text.trim();
              final newPassword = _passwordCtrl.text.trim();
              final newPk = _privateKeyCtrl.text.trim();
              if (newUsername.isEmpty) return;
              // Save back
              final token = (await _storageService.getAccountData(username))?['token'] ?? await _storageService.getToken() ?? '';
              await _storageService.storeAccountData(newUsername, {
                'username': newUsername,
                'token': token,
                'private_key': newPk,
                'password': newPassword,
                'timestamp': DateTime.now().toIso8601String(),
              });
              if (username != newUsername) {
                await _storageService.removeAccount(username);
              }
              await _storageService.setCurrentAccount(newUsername);
              await _storageService.loadCurrentAccount();
              if (!mounted) return;
              Navigator.pop(ctx);
              _showSuccess('Account updated');
              _loadSavedAccounts();
            },
            child: const Text('Save'),
          )
        ],
      ),
    );
  }
} 