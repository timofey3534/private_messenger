import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:pointycastle/export.dart';
import 'package:crypto/crypto.dart';
import 'package:pointycastle/pointycastle.dart' as pc; // Alias for clarity

class CryptoService {
  static final CryptoService _instance = CryptoService._internal();
  factory CryptoService() => _instance;
  CryptoService._internal();

  // Generate RSA key pair for user registration
  Future<AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>> generateRSAKeyPair() async {
    final keyGen = RSAKeyGenerator();
    final secureRandom = FortunaRandom();
    
    // Seed the random number generator
    final random = math.Random.secure();
    final seeds = <int>[];
    for (int i = 0; i < 32; i++) {
      seeds.add(random.nextInt(256));
    }
    secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));

    // Initialize with 2048-bit key size
    keyGen.init(ParametersWithRandom(
      RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
      secureRandom,
    ));

    final keyPair = keyGen.generateKeyPair();
    return AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>(
      keyPair.publicKey as RSAPublicKey,
      keyPair.privateKey as RSAPrivateKey,
    );
  }

  // Export RSA public key to PEM format with simplified encoding
  String exportPublicKeyToPem(RSAPublicKey publicKey) {
    try {
      final modulus = publicKey.modulus!;
      final exponent = publicKey.exponent!;
      
      // Simple format for compatibility
      return 'RSA_PUBLIC_KEY_${modulus.toRadixString(16)}_${exponent.toRadixString(16)}';
    } catch (e) {
      throw Exception('Failed to export public key: $e');
    }
  }

  // Import RSA public key from PEM format
  RSAPublicKey? importPublicKeyFromPem(String pemKey) {
    try {
      print('CryptoService: Attempting to import public key...');
      print('CryptoService: Public key PEM length: ${pemKey.length}');
      
      if (pemKey.startsWith('RSA_PUBLIC_KEY_')) {
        final parts = pemKey.split('_');
        print('CryptoService: Split public key PEM into ${parts.length} parts');
        
        if (parts.length >= 5) {
          try {
            final modulus = BigInt.parse(parts[3], radix: 16);
            final exponent = BigInt.parse(parts[4], radix: 16);
            
            print('CryptoService: Successfully parsed public key components');
            print('CryptoService: Public key modulus bit length: ${modulus.bitLength}');
            
            final publicKey = pc.RSAPublicKey(modulus, exponent);
            print('CryptoService: Public key object created successfully');
            
            return publicKey;
          } catch (parseError) {
            print('CryptoService: Error parsing public key BigInt components: $parseError');
          }
        } else {
          print('CryptoService: Invalid public key PEM format - expected at least 5 parts, got ${parts.length}');
        }
      } else {
        print('CryptoService: Invalid public key PEM format - does not start with RSA_PUBLIC_KEY_');
      }
    } catch (e) {
      print('CryptoService: General error in importPublicKeyFromPem: $e');
    }
    
    print('CryptoService: Public key import failed');
    return null;
  }

  // Export RSA private key to PEM format
  String exportPrivateKeyToPem(RSAPrivateKey privateKey) {
    try {
      final modulus = privateKey.modulus!;
      final privateExponent = privateKey.privateExponent!;
      final p = privateKey.p!; // prime1
      final q = privateKey.q!; // prime2

      // New format: RSA_PRIVATE_KEY_modulus_privateExponent_p_q
      return 'RSA_PRIVATE_KEY_${modulus.toRadixString(16)}_${privateExponent.toRadixString(16)}_${p.toRadixString(16)}_${q.toRadixString(16)}';
    } catch (e) {
      print('CryptoService: Error exporting private key: $e');
      throw Exception('Failed to export private key: $e');
    }
  }

  // Import RSA private key from PEM format
  RSAPrivateKey? importPrivateKeyFromPem(String pemKey) {
    try {
      print('CryptoService: Attempting to import private key...');
      print('CryptoService: PEM key length: ${pemKey.length}');
      print('CryptoService: PEM key preview: ${pemKey.substring(0, math.min(100, pemKey.length))}...');
      
      if (pemKey.startsWith('RSA_PRIVATE_KEY_')) {
        final parts = pemKey.split('_');
        print('CryptoService: Split PEM into ${parts.length} parts');
        print('CryptoService: Parts: $parts');
      
        // Expecting 7 parts now: [RSA, PRIVATE, KEY, modulus, privateExponent, p, q]
        if (parts.length >= 7) {
          try {
            final modulus = BigInt.parse(parts[3], radix: 16);
            final privateExponent = BigInt.parse(parts[4], radix: 16);
            final p = BigInt.parse(parts[5], radix: 16); // New
            final q = BigInt.parse(parts[6], radix: 16); // New
          
            print('CryptoService: Successfully parsed private key components');
            print('CryptoService: Modulus bit length: ${modulus.bitLength}');
            print('CryptoService: Private exponent bit length: ${privateExponent.bitLength}');
            print('CryptoService: p bit length: ${p.bitLength}');
            print('CryptoService: q bit length: ${q.bitLength}');
          
            final privateKey = pc.RSAPrivateKey(modulus, privateExponent, p, q); // Pass p and q
            print('CryptoService: Private key object created successfully');
          
            return privateKey;
          } catch (parseError) {
            print('CryptoService: Error parsing BigInt components: $parseError');
          }
        } else {
          print('CryptoService: Invalid PEM format - expected at least 7 parts, got ${parts.length}');
        }
      } else {
        print('CryptoService: Invalid PEM format - does not start with RSA_PRIVATE_KEY_');
      }
    } catch (e) {
      print('CryptoService: General error in importPrivateKeyFromPem: $e');
    }
    
    print('CryptoService: Private key import failed');
    return null;
  }

  // Generate ephemeral AES key for message encryption
  Uint8List generateAESKey() {
    final secureRandom = FortunaRandom();
    final random = math.Random.secure();
    final seeds = <int>[];
    for (int i = 0; i < 32; i++) {
      seeds.add(random.nextInt(256));
    }
    secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));
    
    final key = Uint8List(32); // 256-bit key
    for (int i = 0; i < 32; i++) {
      key[i] = secureRandom.nextUint8();
    }
    return key;
  }

  // Generate IV for AES-GCM
  Uint8List generateIV() {
    final secureRandom = FortunaRandom();
    final random = math.Random.secure();
    final seeds = <int>[];
    for (int i = 0; i < 32; i++) {
      seeds.add(random.nextInt(256));
    }
    secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));
    
    final iv = Uint8List(12); // 12-byte IV for GCM
    for (int i = 0; i < 12; i++) {
      iv[i] = secureRandom.nextUint8();
    }
    return iv;
  }

  // Encrypt message with AES-GCM
  Map<String, String> encryptMessageWithAES(String message, Uint8List aesKey) {
    try {
      final iv = generateIV();
      final cipher = GCMBlockCipher(AESEngine());
      final params = AEADParameters(KeyParameter(aesKey), 128, iv, Uint8List(0));
      
      cipher.init(true, params);
      
      final messageBytes = utf8.encode(message);
      final encryptedBytes = cipher.process(messageBytes);
      
      return {
        'encryptedMessage': base64Encode(encryptedBytes),
        'iv': base64Encode(iv),
      };
    } catch (e) {
      throw Exception('Failed to encrypt message: $e');
    }
  }

  // Decrypt message with AES-GCM
  String decryptMessageWithAES(String encryptedMessage, String ivBase64, Uint8List aesKey) {
    try {
      final encryptedBytes = base64Decode(encryptedMessage);
      final iv = base64Decode(ivBase64);
      
      final cipher = GCMBlockCipher(AESEngine());
      final params = AEADParameters(KeyParameter(aesKey), 128, iv, Uint8List(0));
      
      cipher.init(false, params);
      
      final decryptedBytes = cipher.process(encryptedBytes);
      return utf8.decode(decryptedBytes);
    } catch (e) {
      throw Exception('Failed to decrypt message: $e');
    }
  }

  // Encrypt AES key with RSA public key using OAEP
  String encryptAESKeyWithRSA(Uint8List aesKey, RSAPublicKey publicKey) {
    try {
      final cipher = OAEPEncoding(RSAEngine());
      cipher.init(true, PublicKeyParameter<RSAPublicKey>(publicKey));
      
      final encryptedKey = cipher.process(aesKey);
      return base64Encode(encryptedKey);
    } catch (e) {
      throw Exception('Failed to encrypt AES key: $e');
    }
  }

  // Decrypt AES key with RSA private key using OAEP
  Uint8List decryptAESKeyWithRSA(String encryptedAESKey, RSAPrivateKey privateKey) {
    try {
      final encryptedBytes = base64Decode(encryptedAESKey);
      final cipher = OAEPEncoding(RSAEngine());
      cipher.init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey));
      
      return cipher.process(encryptedBytes);
    } catch (e) {
      throw Exception('Failed to decrypt AES key: $e');
    }
  }

  // Helper methods
  Uint8List _bigIntToBytes(BigInt bigInt) {
    final bytes = <int>[];
    var value = bigInt;
    while (value > BigInt.zero) {
      bytes.insert(0, (value & BigInt.from(0xff)).toInt());
      value = value >> 8;
    }
    return Uint8List.fromList(bytes);
  }

  String _formatBase64(String base64) {
    final buffer = StringBuffer();
    for (int i = 0; i < base64.length; i += 64) {
      final end = (i + 64 < base64.length) ? i + 64 : base64.length;
      buffer.writeln(base64.substring(i, end));
    }
    return buffer.toString().trim();
  }
}
