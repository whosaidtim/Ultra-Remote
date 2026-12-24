import 'dart:convert';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';

import 'lan_stores.dart';

/// Erzeugt das selbstsignierte Client-Zertifikat für die
/// TLS-Kopplung (RSA 2048, SHA-256) und liest RSA-Zahlen aus
/// Zertifikaten für das Pairing-Secret.
abstract interface class LanCertificateService {
  Future<LanClientCertificate> generate(String clientName);
}

/// [LanCertificateService] auf Basis von `basic_utils`
/// (reines Dart, auf PointyCastle aufgebaut).
class BasicUtilsLanCertificateService implements LanCertificateService {
  @override
  Future<LanClientCertificate> generate(String clientName) async {
    final keyPair = CryptoUtils.generateRSAKeyPair(keySize: 2048);
    final publicKey = keyPair.publicKey as RSAPublicKey;
    final privateKey = keyPair.privateKey as RSAPrivateKey;
    final csr = X509Utils.generateRsaCsrPem(
      <String, String>{'CN': clientName},
      privateKey,
      publicKey,
    );
    final certPem = X509Utils.generateSelfSignedCertificate(
      privateKey,
      csr,
      3650,
      serialNumber: '1000',
    );
    final keyPem = CryptoUtils.encodeRSAPrivateKeyToPem(privateKey);
    return LanClientCertificate(
      certPem: certPem,
      keyPem: keyPem,
      modulus: publicKey.modulus!,
      exponent: publicKey.exponent!,
    );
  }
}

/// RSA-Zahlen (Modulus/Exponent) eines öffentlichen Schlüssels.
class RsaPublicNumbers {
  final BigInt modulus;
  final BigInt exponent;

  const RsaPublicNumbers(this.modulus, this.exponent);
}

/// Wandelt einen PEM-Text in DER-Bytes (Base64 ohne Kopfzeilen).
Uint8List pemToDer(String pem) {
  final body = pem
      .split('\n')
      .where(
        (line) =>
            line.trim().isNotEmpty && !line.trim().startsWith('-----'),
      )
      .join()
      .trim();
  return base64Decode(body);
}

class _Tlv {
  final int tag;
  final int valueOffset;
  final int length;
  final int startOffset;

  const _Tlv(this.tag, this.valueOffset, this.length, this.startOffset);

  int get totalLength => (valueOffset - startOffset) + length;
}

_Tlv _readTlv(Uint8List data, int offset) {
  if (offset >= data.length) {
    throw const FormatException('DER unerwartet zu kurz');
  }
  final tag = data[offset];
  var pos = offset + 1;
  if (pos >= data.length) {
    throw const FormatException('DER-Länge fehlt');
  }
  var length = data[pos++];
  if ((length & 0x80) != 0) {
    final count = length & 0x7f;
    if (count == 0 || count > 4 || pos + count > data.length) {
      throw const FormatException('DER-Längenfeld ungültig');
    }
    length = 0;
    for (var i = 0; i < count; i++) {
      length = (length << 8) | data[pos++];
    }
  }
  return _Tlv(tag, pos, length, offset);
}

List<_Tlv> _children(Uint8List data, _Tlv parent) {
  final children = <_Tlv>[];
  var pos = parent.valueOffset;
  final end = parent.valueOffset + parent.length;
  while (pos < end) {
    final child = _readTlv(data, pos);
    children.add(child);
    pos += child.totalLength;
  }
  return children;
}

BigInt _integerValue(Uint8List data, _Tlv tlv) {
  var value = BigInt.zero;
  for (var i = tlv.valueOffset; i < tlv.valueOffset + tlv.length; i++) {
    value = (value << 8) | BigInt.from(data[i]);
  }
  return value;
}

/// Liest Modulus und Exponent des RSA-Schlüssels aus einem
/// X.509-Zertifikat (DER) über die SubjectPublicKeyInfo.
RsaPublicNumbers parseRsaPublicNumbersFromCertificateDer(
  Uint8List der,
) {
  final certificate = _readTlv(der, 0);
  final certificateChildren = _children(der, certificate);
  if (certificateChildren.isEmpty || certificateChildren.first.tag != 0x30) {
    throw const FormatException('Zertifikat ohne TBSCertificate');
  }
  final tbsChildren = _children(der, certificateChildren.first);
  for (final child in tbsChildren) {
    if (child.tag != 0x30) continue;
    // Mögliche SubjectPublicKeyInfo: SEQUENCE { AlgorithmIdentifier,
    // BIT STRING { RSAPublicKey } }.
    List<_Tlv> spkiChildren;
    try {
      spkiChildren = _children(der, child);
    } on FormatException {
      continue;
    }
    if (spkiChildren.length != 2 || spkiChildren[1].tag != 0x03) continue;
    final bitString = spkiChildren[1];
    if (bitString.length < 2) continue;
    try {
      final keySequence = _readTlv(der, bitString.valueOffset + 1);
      final integers = _children(der, keySequence);
      if (integers.length == 2 &&
          integers[0].tag == 0x02 &&
          integers[1].tag == 0x02) {
        return RsaPublicNumbers(
          _integerValue(der, integers[0]),
          _integerValue(der, integers[1]),
        );
      }
    } on FormatException {
      continue;
    }
  }
  throw const FormatException('Kein RSA-Schlüssel im Zertifikat gefunden');
}
