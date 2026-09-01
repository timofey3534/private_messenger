import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/theme_service.dart';
import '../services/crypto_service.dart';
import '../services/storage_service.dart';
import '../services/api_service.dart';
import 'unified_home_screen.dart';
import 'qr_scanner_screen.dart';
import 'account_management_screen.dart';
// import 'dart:convert';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _privateKeyController = TextEditingController();
  final _cryptoService = CryptoService();
  final _storageService = StorageService();
  final _apiService = ApiService();
  
  bool _isLogin = true;
  bool _isLoading = false;
  // bool _isGeneratingKeys = false;
  bool _showPrivateKeyField = false;
  bool _showPassword = false;
  late AnimationController _animationController;
  late AnimationController _buttonAnimationController;
  late AnimationController _pulseController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _slideAnimation;
  late Animation<double> _pulseAnimation;
  late Animation<Offset> _slideOffsetAnimation;
  // List<String> _savedAccounts = [];
  // String? _currentAccount;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    _buttonAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );
    
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    
    _slideAnimation = Tween<double>(begin: 100.0, end: 0.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.elasticOut),
    );
    
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    
    _slideOffsetAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.elasticOut,
    ));
    
    _animationController.forward();
    _pulseController.repeat(reverse: true);
    // Ensure login starts with no current account selected in UI context
    _clearCurrentAccountMarker();
  }

  Future<void> _clearCurrentAccountMarker() async {
    try {
      await StorageService().clearCurrentAccount();
    } catch (_) {}
  }

  // Removed auto-redirect; always start at login as requested

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: ThemeService.primaryGradient,
          ),
        ),
        child: SafeArea(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: AnimatedBuilder(
              animation: _slideAnimation,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(0, _slideAnimation.value),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildAnimatedLogo(),
                          const SizedBox(height: 48),
                          _buildAuthCard(),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedLogo() {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _pulseAnimation.value,
          child: Column(
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      ThemeService.white.withOpacity(0.4),
                      ThemeService.white.withOpacity(0.1),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: ThemeService.translucentBlack(0.3),
                      blurRadius: 25,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.security,
                  size: 50,
                  color: ThemeService.white,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Приватный мессенджер',
                style: ThemeService.headingLarge.copyWith(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: ThemeService.white,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: ThemeService.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(color: ThemeService.white.withOpacity(0.3)),
                ),
                child: Text(
                  'Сквозное шифрование RSA + AES',
                  style: const TextStyle(
                    fontSize: 16,
                    color: ThemeService.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuthCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark 
            ? ThemeService.backgroundCardDark 
            : ThemeService.backgroundCard,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: ThemeService.translucentBlack(0.2),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildToggleButtons(),
          const SizedBox(height: 32),
          _buildTextField(_usernameController, 'Имя пользователя', Icons.person_outline),
          const SizedBox(height: 20),
          _buildTextField(
            _passwordController,
            'Пароль',
            Icons.lock_outline,
            isPassword: !_showPassword,
            suffixIcon: IconButton(
              icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, color: ThemeService.primaryColor),
              onPressed: () => setState(() => _showPassword = !_showPassword),
              tooltip: 'Показать пароль',
            ),
          ),
          if (_showPrivateKeyField) ...[
            const SizedBox(height: 20),
            SlideTransition(
              position: _slideOffsetAnimation,
              child: _buildTextField(
                _privateKeyController, 
                'Приватный ключ (необязательно)', 
                Icons.vpn_key_outlined,
                maxLines: 3,
                suffixIcon: IconButton(
                  icon: Icon(Icons.qr_code_scanner, color: ThemeService.primaryColor),
                  onPressed: _scanQRCode,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final key = _privateKeyController.text.trim();
                  if (key.isEmpty) {
                    _showError('Введите приватный ключ перед сохранением');
                    return;
                  }
                  try {
                    await _storageService.storePrivateKey(key);
                    _showSuccess('Приватный ключ сохранён локально');
                  } catch (e) {
                    _showError('Не удалось сохранить приватный ключ: $e');
                  }
                },
                icon: Icon(Icons.save, color: ThemeService.primaryColor),
                label: Text(
                  'Сохранить приватный ключ',
                  style: TextStyle(color: ThemeService.primaryColor, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (_isLogin) _buildImportKeyButton(),
          const SizedBox(height: 8),
          if (_isLogin)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
            TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AccountManagementScreen(),
                  ),
                );
              },
              icon: Icon(Icons.manage_accounts, color: ThemeService.primaryColor),
              label: Text(
                    'Аккаунты',
                style: TextStyle(color: ThemeService.primaryColor, fontWeight: FontWeight.w600),
              ),
                ),
              ],
            ),
          const SizedBox(height: 32),
          _buildActionButton(),
        ],
      ),
    );
  }

  Widget _buildToggleButtons() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark 
            ? ThemeService.backgroundCardDark 
            : Colors.grey[100],
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: ThemeService.translucentBlack(0.1),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _isLogin = true;
                  _showPrivateKeyField = false;
                });
                _slideController.reverse();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeInOut,
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: BoxDecoration(
                  gradient: _isLogin ? LinearGradient(colors: ThemeService.primaryGradient) : null,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: _isLogin ? [
                    BoxShadow(
                      color: ThemeService.translucentPrimary(0.4),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    ),
                  ] : null,
                ),
                child: Text(
                  'Вход',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _isLogin 
                        ? ThemeService.white 
                        : (Theme.of(context).brightness == Brightness.dark 
                            ? ThemeService.textDarkSecondary 
                            : Colors.grey[700]),
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _isLogin = false;
                  _showPrivateKeyField = false;
                });
                _slideController.reverse();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeInOut,
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: BoxDecoration(
                  gradient: !_isLogin ? LinearGradient(colors: ThemeService.primaryGradient) : null,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: !_isLogin ? [
                    BoxShadow(
                      color: ThemeService.translucentPrimary(0.4),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    ),
                  ] : null,
                ),
                child: Text(
                  'Регистрация',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: !_isLogin 
                        ? ThemeService.white 
                        : (Theme.of(context).brightness == Brightness.dark 
                            ? ThemeService.textDarkSecondary 
                            : Colors.grey[700]),
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller, 
    String label, 
    IconData icon, {
    bool isPassword = false,
    int maxLines = 1,
    Widget? suffixIcon,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: isPassword,
        maxLines: maxLines,
        style: TextStyle(
          color: isDark 
              ? ThemeService.textDarkPrimary 
              : ThemeService.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: ThemeService.primaryColor),
          suffixIcon: suffixIcon,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: isDark 
              ? ThemeService.backgroundSecondary.withOpacity(0.3)
              : Colors.grey[50],
          labelStyle: TextStyle(
            color: isDark 
                ? ThemeService.textDarkSecondary 
                : Colors.grey[600],
          ),
          hintStyle: TextStyle(
            color: isDark 
                ? ThemeService.textDarkLight 
                : Colors.grey[500],
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        ),
      ),
    );
  }

  Widget _buildImportKeyButton() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      child: TextButton.icon(
        onPressed: () {
          setState(() {
            _showPrivateKeyField = !_showPrivateKeyField;
          });
          if (_showPrivateKeyField) {
            _slideController.forward();
          } else {
            _slideController.reverse();
          }
        },
        icon: Icon(
          _showPrivateKeyField ? Icons.keyboard_arrow_up : Icons.vpn_key,
          color: ThemeService.primaryColor,
        ),
        label: Text(
          _showPrivateKeyField ? 'Скрыть поле ключа' : 'Импорт приватного ключа',
          style: TextStyle(
            color: ThemeService.primaryColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton() {
    return Container(
      width: double.infinity,
      height: 60,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: ThemeService.primaryGradient,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: ThemeService.translucentPrimary(0.5),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleAuth,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        child: _isLoading
            ? CircularProgressIndicator(color: ThemeService.white)
            : Text(
                _isLogin ? 'Войти' : 'Зарегистрироваться',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ThemeService.white,
                ),
              ),
      ),
    );
  }

  Future<void> _handleAuth() async {
    if (_usernameController.text.trim().isEmpty || _passwordController.text.trim().isEmpty) {
      _showError('Пожалуйста, заполните все поля');
      return;
    }

    setState(() => _isLoading = true);
    
    try {
      if (_isLogin) {
        await _login();
      } else {
        await _register();
      }
    } catch (e) {
      _showError('Ошибка: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _login() async {
    print('AuthScreen: Starting login process...');
    
    // If private key is provided, import it
    if (_privateKeyController.text.trim().isNotEmpty) {
      try {
        print('AuthScreen: Importing provided private key...');
        await _storageService.storePrivateKey(_privateKeyController.text.trim());
        _showSuccess('Private key imported successfully!');
      } catch (e) {
        print('AuthScreen: Private key import failed: $e');
        _showError('Invalid private key format');
        return;
      }
    }

    // Connect to WebSocket and login
    try {
      await _apiService.websocket.connect();
      
      // Wait for connection to stabilize
      int retries = 0;
      while (!_apiService.websocket.connected && retries < 10) {
        await Future.delayed(const Duration(milliseconds: 500));
        retries++;
      }
      
      if (!_apiService.websocket.connected) {
        throw Exception('Failed to connect to server');
      }
      
      final result = await _apiService.websocket.login(
        _usernameController.text.trim(),
        _passwordController.text.trim(),
      );

    if (result['success']) {
      print('AuthScreen: Login API call successful');
      
      final username = _usernameController.text.trim();
      final password = _passwordController.text.trim();
      await _storageService.storeUsername(username);
      await _storageService.storeToken(result['token']);
      
      // Store complete account data for multi-account support
      final storedPrivateKey = await _storageService.getPrivateKey();
      if (storedPrivateKey != null) {
        await _storageService.saveAccount(
          username,
          result['token'],
          storedPrivateKey,
          password: password,
        );
        print('AuthScreen: Account data saved for multi-account support');
      }
      
      // Verify we have a private key stored
      if (storedPrivateKey == null) {
        print('AuthScreen: WARNING - No private key found after login!');
        _showError('No private key found. Please import your private key or register a new account.');
        return;
      } else {
        print('AuthScreen: Private key verified after login');
      }
      
      if (mounted) {
        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) => UnifiedHomeScreen(
              username: username,
            ),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(1.0, 0.0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              );
            },
          ),
        );
      }
    } else {
      print('AuthScreen: Login failed: ${result['message']}');
      _showError(result['message']);
    }
    } catch (e) {
      print('AuthScreen: WebSocket login error: $e');
      _showError('Login failed: Connection error. Please check your internet connection.');
    }
  }

  Future<void> _register() async {
  try {
    _showSuccess('Generating encryption keys...');
    print('AuthScreen: Starting key generation...');
    
    final keyPair = await _cryptoService.generateRSAKeyPair();
    print('AuthScreen: Key pair generated successfully');
    
    final publicKeyPem = _cryptoService.exportPublicKeyToPem(keyPair.publicKey);
    final privateKeyPem = _cryptoService.exportPrivateKeyToPem(keyPair.privateKey);
    
    print('AuthScreen: Keys exported to PEM format');
    print('AuthScreen: Public key length: ${publicKeyPem.length}');
    print('AuthScreen: Private key length: ${privateKeyPem.length}');
    
    // Store private key BEFORE making API call
    print('AuthScreen: Storing private key...');
    await _storageService.storePrivateKey(privateKeyPem);
    print('AuthScreen: Private key stored successfully');
    
    // Verify the key was stored by retrieving it
    final retrievedKey = await _storageService.getPrivateKey();
    if (retrievedKey == null) {
      throw Exception('Private key was not saved correctly');
    }
    print('AuthScreen: Private key verification successful');
    
    // Connect to WebSocket and register
    await _apiService.websocket.connect();
    
    // Wait for connection to stabilize
    int retries = 0;
    while (!_apiService.websocket.connected && retries < 10) {
      await Future.delayed(const Duration(milliseconds: 500));
      retries++;
    }
    
    if (!_apiService.websocket.connected) {
      throw Exception('Failed to connect to server');
    }
    
    final result = await _apiService.websocket.register(
      _usernameController.text.trim(),
      _passwordController.text.trim(),
      publicKeyPem,
    );

    if (result['success']) {
      if (mounted) {
        setState(() => _isLogin = true);
        _showSuccess('Registration successful! Please login.');
      }
    } else {
      _showError(result['message']);
    }
  } catch (e) {
    print('AuthScreen: Registration error: $e');
    _showError('Registration failed: ${e.toString()}');
  }
}

  Future<void> _scanQRCode() async {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QRScannerScreen(
          onScanned: (String scannedData) {
            setState(() {
              _privateKeyController.text = scannedData;
            });
          },
        ),
      ),
    );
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
          backgroundColor: ThemeService.errorColor,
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
          backgroundColor: ThemeService.successColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _animationController.dispose();
    _buttonAnimationController.dispose();
    _pulseController.dispose();
    _slideController.dispose();
    _passwordController.dispose();
    _privateKeyController.dispose();
    super.dispose();
  }

  // Load saved accounts
  /* Future<void> _loadSavedAccounts() async {
    try {
      final savedAccounts = await _storageService.getSavedAccounts();
      final currentAccount = await _storageService.getCurrentAccount();
      
      setState(() {
        _savedAccounts = savedAccounts;
        _currentAccount = currentAccount;
      });
      
      print('AuthScreen: Loaded ${savedAccounts.length} saved accounts');
      print('AuthScreen: Current account: $currentAccount');
    } catch (e) {
      print('AuthScreen: Error loading saved accounts: $e');
    }
  } */

  // Switch to a saved account
  /* Future<void> _switchToAccount(String username) async {
    try {
      print('AuthScreen: Switching to account: $username');
      
      final accountData = await _storageService.getAccountData(username);
      if (accountData != null) {
        await _storageService.setCurrentAccount(username);
        await _storageService.loadCurrentAccount();
        
        setState(() {
          _currentAccount = username;
        });
        
        // Navigate to chat list
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => ChatListScreen(username: username),
            ),
          );
        }
      } else {
        _showError('Failed to load account data for $username');
      }
    } catch (e) {
      print('AuthScreen: Error switching to account: $e');
      _showError('Failed to switch to account: $e');
    }
  } */
} 