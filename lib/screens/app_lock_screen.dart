import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_lock_service.dart';
import '../services/theme_service.dart';
import '../widgets/themed_components.dart';

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> with TickerProviderStateMixin {
  final AuthLockService _authLockService = AuthLockService();
  final TextEditingController _pinController = TextEditingController();
  
  late AnimationController _animationController;
  late AnimationController _pulseController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _pulseAnimation;
  
  bool _isLoading = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    
    _animationController.forward();
    _pulseController.repeat(reverse: true);
    
    // Try biometric authentication immediately if available
    _tryBiometricAuth();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _pulseController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _tryBiometricAuth() async {
    if (_authLockService.biometricsAvailable.value) {
      final isBiometricsEnabled = await _authLockService.isBiometricsEnabled();
      if (isBiometricsEnabled) {
        await _authenticateWithBiometrics();
      }
    }
  }

  Future<void> _authenticateWithBiometrics() async {
    setState(() => _isLoading = true);
    
    try {
      final success = await _authLockService.authenticate();
      if (success && mounted) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _errorMessage = 'Биометрическая аутентификация не удалась';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Ошибка биометрии: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  Future<void> _authenticateWithPin() async {
    if (_pinController.text.isEmpty) {
      setState(() => _errorMessage = 'Введите PIN-код');
      return;
    }

    setState(() => _isLoading = true);
    
    try {
      final success = await _authLockService.authenticate(password: _pinController.text);
      if (success && mounted) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _errorMessage = 'Неверный PIN-код';
          _isLoading = false;
        });
        _pinController.clear();
        _shakeAnimation();
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Ошибка аутентификации: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  void _shakeAnimation() {
    HapticFeedback.vibrate();
    // Simple shake animation
    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: i * 100), () {
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false, // Prevent back navigation
      child: Scaffold(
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
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildLockIcon(),
                      const SizedBox(height: 48),
                      _buildTitle(),
                      const SizedBox(height: 32),
                      _buildPinInput(),
                      const SizedBox(height: 24),
                      if (_errorMessage.isNotEmpty) _buildErrorMessage(),
                      const SizedBox(height: 32),
                      _buildActionButtons(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLockIcon() {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _pulseAnimation.value,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  ThemeService.white.withOpacity(0.4),
                  ThemeService.white.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: ThemeService.translucentBlack(0.3),
                  blurRadius: 25,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Icon(
              Icons.lock,
              size: 60,
              color: ThemeService.white,
            ),
          ),
        );
      },
    );
  }

  Widget _buildTitle() {
    return Column(
      children: [
        Text(
          'Приложение заблокировано',
          style: ThemeService.headingLarge.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: ThemeService.white,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          'Введите PIN-код для разблокировки',
          style: TextStyle(
            fontSize: 16,
            color: ThemeService.white70,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildPinInput() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: ThemeService.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ThemeService.white.withOpacity(0.3)),
            ),
            child: TextField(
              controller: _pinController,
              obscureText: true,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ThemeService.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
              ),
              decoration: InputDecoration(
                hintText: '••••',
                hintStyle: TextStyle(
                  color: ThemeService.white60,
                  fontSize: 24,
                  letterSpacing: 8,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onSubmitted: (_) => _authenticateWithPin(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: ThemeService.errorColor.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemeService.errorColor.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            color: ThemeService.white,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _errorMessage,
              style: TextStyle(
                color: ThemeService.white,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        // PIN authentication button
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 20),
          child: ThemedButton(
            text: 'Разблокировать',
            isLoading: _isLoading,
            onPressed: _isLoading ? null : _authenticateWithPin,
            backgroundColor: ThemeService.white.withOpacity(0.2),
            textColor: ThemeService.white,
          ),
        ),
        
        // Biometric authentication button (if available)
        if (_authLockService.biometricsAvailable.value) ...[
          const SizedBox(height: 16),
          FutureBuilder<bool>(
            future: _authLockService.isBiometricsEnabled(),
            builder: (context, snapshot) {
              if (snapshot.data == true) {
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  child: ThemedButton(
                    text: 'Использовать биометрию',
                    icon: Icons.fingerprint,
                    isSecondary: true,
                    onPressed: _isLoading ? null : _authenticateWithBiometrics,
                    backgroundColor: ThemeService.white.withOpacity(0.1),
                    textColor: ThemeService.white,
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ],
    );
  }
} 