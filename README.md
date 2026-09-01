# Private Messenger - End-to-End Encrypted Messaging App

A secure, modern messaging application built with Flutter that provides end-to-end encryption using RSA-2048 and AES-256-GCM for maximum security.

## 🚀 Features

### Security
- **RSA-2048 Key Exchange**: Secure asymmetric encryption for key distribution
- **AES-256-GCM Encryption**: Fast symmetric encryption for message content
- **End-to-End Encryption**: Only sender and recipient can read messages
- **Perfect Forward Secrecy**: Each message uses unique ephemeral keys
- **Private Key Management**: Secure storage and QR code export/import

### User Experience
- **Modern UI/UX**: Beautiful gradient designs with smooth animations
- **Real-time Messaging**: Instant message delivery with auto-refresh
- **QR Code Scanner**: Easy private key import via camera
- **Key Management**: Export keys as QR codes or copy to clipboard
- **Responsive Design**: Works seamlessly across different screen sizes

### Technical Features
- **Hybrid Encryption**: Combines RSA for key exchange and AES for message encryption
- **Secure Storage**: Private keys stored securely using SharedPreferences
- **RESTful API**: Clean backend communication with JWT authentication
- **Error Handling**: Comprehensive error management and user feedback
- **Code Organization**: Well-structured, maintainable codebase

## 🏗️ Architecture

### Frontend (Flutter)
```
lib/
├── main.dart                 # App entry point
├── screens/                  # UI screens
│   ├── splash_screen.dart    # Animated splash screen
│   ├── auth_screen.dart      # Login/registration
│   ├── chat_list_screen.dart # User list and navigation
│   ├── chat_screen.dart      # Messaging interface
│   └── qr_scanner_screen.dart # QR code scanning
├── services/                 # Business logic
│   ├── api_service.dart      # Backend communication
│   ├── crypto_service.dart   # Encryption/decryption
│   ├── storage_service.dart  # Local data persistence
│   ├── error_service.dart    # Error handling
│   └── theme_service.dart    # Design system
└── widgets/                  # Reusable components
    ├── key_management_dialog.dart
    └── encryption_info_dialog.dart
```

### Backend (Flask)
```
flask_app.py                  # Main Flask application
├── User Management           # Registration, login, JWT auth
├── Message Handling          # Encrypted message storage/retrieval
├── Key Management           # Public key storage and retrieval
└── Database Models          # SQLAlchemy ORM models
```

## 🔐 Security Implementation

### Encryption Flow
1. **Key Generation**: RSA-2048 key pair generated during registration
2. **Key Exchange**: Public keys shared via secure API
3. **Message Encryption**:
   - Generate random AES-256 key for each message
   - Encrypt message content with AES-256-GCM
   - Encrypt AES key with recipient's RSA public key
   - Send encrypted message + encrypted AES key to server
4. **Message Decryption**:
   - Decrypt AES key using recipient's RSA private key
   - Decrypt message content using AES key

### Security Features
- **Ephemeral Keys**: Each message uses a unique AES key
- **Key Destruction**: AES keys are destroyed after use
- **No Server Access**: Server cannot decrypt messages
- **Private Key Protection**: Keys stored securely on device
- **QR Code Security**: Private keys can be exported/imported securely

## 🛠️ Installation & Setup

### Prerequisites
- Flutter SDK (3.0.0 or higher)
- Dart SDK
- Python 3.8+ (for backend)
- MySQL database

### Frontend Setup
```bash
# Clone the repository
git clone <repository-url>
cd private_messenger_new

# Install dependencies
flutter pub get

# Run the app
flutter run
```

### Backend Setup
```bash
# Install Python dependencies
pip install flask flask-sqlalchemy flask-jwt-extended flask-cors bcrypt

# Configure database
# Update DATABASE_URL in flask_app.py

# Run the server
python flask_app.py
```

## 📱 Usage

### Registration
1. Open the app and tap "Register"
2. Enter username and password
3. RSA key pair is automatically generated
4. Private key is stored securely on device
5. Public key is sent to server

### Login
1. Enter username and password
2. Optionally import private key via QR code
3. App verifies private key availability
4. Navigate to chat list

### Messaging
1. Select a user from the chat list
2. Type your message
3. Message is automatically encrypted and sent
4. Recipient's app decrypts and displays the message

### Key Management
1. Tap "Manage Keys" floating action button
2. Export private key as QR code
3. Copy private key to clipboard
4. Generate new key pair (warning: loses access to old messages)

## 🔧 Recent Improvements

### Code Organization
- **Modular Architecture**: Separated screens, services, and widgets
- **Clean Code**: Improved readability and maintainability
- **Service Pattern**: Centralized business logic
- **Error Handling**: Comprehensive error management service

### Security Enhancements
- **Fixed Decryption Bug**: Corrected message decryption logic
- **IV Storage**: Added IV field to database for AES decryption
- **Key Verification**: Enhanced private key validation
- **Secure Storage**: Improved key storage security

### UI/UX Improvements
- **Theme Service**: Centralized design system
- **Consistent Styling**: Unified colors, typography, and spacing
- **Better Animations**: Smooth transitions and micro-interactions
- **Error Feedback**: Clear error messages and user guidance

### Performance Optimizations
- **Efficient State Management**: Optimized widget rebuilds
- **Memory Management**: Proper disposal of controllers and timers
- **Network Efficiency**: Reduced API calls and improved caching

## 🛡️ Security Considerations

- **Private Key Security**: Never share your private key
- **Device Security**: Keep your device secure and updated
- **Network Security**: Use secure networks when possible
- **Backup Keys**: Export and backup your private key securely
- **Regular Updates**: Keep the app updated for security patches

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests if applicable
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## ⚠️ Disclaimer

This is a demonstration project. For production use, additional security measures and thorough testing are recommended.
