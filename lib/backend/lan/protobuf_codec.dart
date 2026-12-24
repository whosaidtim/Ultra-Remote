import 'dart:convert';
import 'dart:typed_data';

/// Minimaler Protobuf-Codec für das Android-TV-Protokoll (v2).
///
/// Bewusste Entscheidung gegen generierten Code (kein gRPC/Protoc-
/// Build-Schritt im Repo): Das Protokoll nutzt längenpräfixierte
/// Protobuf-Nachrichten über TLS – kein gRPC. Für die kleine
/// Teilmenge (Varint + length-delimited) reicht ein schlanker,
/// per Unit-Test abgesicherter Codec ohne weitere Abhängigkeit.

/// Schreibt Protobuf-Felder (Varint und length-delimited).
class PbWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);

  static Uint8List encodeVarint(int value) {
    var v = value;
    final bytes = <int>[];
    do {
      var byte = v & 0x7f;
      v >>= 7;
      if (v != 0) byte |= 0x80;
      bytes.add(byte);
    } while (v != 0);
    return Uint8List.fromList(bytes);
  }

  void _tag(int field, int wireType) {
    _out.add(encodeVarint((field << 3) | wireType));
  }

  /// Varint-Feld; der Wert 0 wird wie in Proto3 ausgelassen.
  void varintField(int field, int value) {
    if (value == 0) return;
    _tag(field, 0);
    _out.add(encodeVarint(value));
  }

  /// Varint-Feld auch für den Wert 0 (z. B. Negativ-Handshake).
  void varintFieldAlways(int field, int value) {
    _tag(field, 0);
    _out.add(encodeVarint(value));
  }

  void bytesField(int field, List<int> bytes) {
    _tag(field, 2);
    _out.add(encodeVarint(bytes.length));
    _out.add(bytes);
  }

  void stringField(int field, String value) {
    bytesField(field, utf8.encode(value));
  }

  /// Verschachtelte Nachricht als length-delimited Feld.
  void messageField(int field, List<int> messageBytes) {
    bytesField(field, messageBytes);
  }

  Uint8List toBytes() => _out.toBytes();
}

/// Ein gelesenes Protobuf-Feld (nur Wire-Typen 0 und 2 relevant).
class PbField {
  final int number;
  final int wireType;
  final int? varintValue;
  final Uint8List? bytesValue;

  const PbField.varint(this.number, this.varintValue) : wireType = 0, bytesValue = null;

  const PbField.bytes(this.number, this.bytesValue) : wireType = 2, varintValue = null;
}

(int?, int) _readVarint(List<int> data, int offset) {
  var result = 0;
  var shift = 0;
  var pos = offset;
  while (pos < data.length) {
    final byte = data[pos++];
    result |= (byte & 0x7f) << shift;
    if ((byte & 0x80) == 0) return (result, pos - offset);
    shift += 7;
    if (shift > 63) return (null, pos - offset);
  }
  return (null, 0);
}

/// Parst die Felder einer Protobuf-Nachricht bestmöglich;
/// unbekannte Drahttypen werden übersprungen/abgebrochen.
List<PbField> parsePbFields(Uint8List data) {
  final fields = <PbField>[];
  var pos = 0;
  while (pos < data.length) {
    final (tagValue, tagLength) = _readVarint(data, pos);
    if (tagValue == null || tagLength == 0) break;
    pos += tagLength;
    final number = tagValue >> 3;
    final wireType = tagValue & 0x07;
    if (wireType == 0) {
      final (value, length) = _readVarint(data, pos);
      if (value == null) break;
      pos += length;
      fields.add(PbField.varint(number, value));
    } else if (wireType == 2) {
      final (length, lengthBytes) = _readVarint(data, pos);
      if (length == null) break;
      pos += lengthBytes;
      if (pos + length > data.length) break;
      fields.add(
        PbField.bytes(number, Uint8List.fromList(data.sublist(pos, pos + length))),
      );
      pos += length;
    } else if (wireType == 1) {
      if (pos + 8 > data.length) break;
      pos += 8;
    } else if (wireType == 5) {
      if (pos + 4 > data.length) break;
      pos += 4;
    } else {
      break;
    }
  }
  return fields;
}

int? pbInt(List<PbField> fields, int number) {
  for (final field in fields) {
    if (field.number == number && field.varintValue != null) {
      return field.varintValue;
    }
  }
  return null;
}

Uint8List? pbBytes(List<PbField> fields, int number) {
  for (final field in fields) {
    if (field.number == number && field.bytesValue != null) {
      return field.bytesValue;
    }
  }
  return null;
}

String? pbString(List<PbField> fields, int number) {
  final bytes = pbBytes(fields, number);
  if (bytes == null) return null;
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

bool pbHasField(List<PbField> fields, int number) =>
    fields.any((field) => field.number == number);

/// Rahmt eine Nachricht mit Varint-Längenpräfix (wie im
/// Android-TV-Protokoll für Polo- und Remote-Nachrichten).
Uint8List framePbMessage(List<int> message) {
  return Uint8List.fromList(<int>[
    ...PbWriter.encodeVarint(message.length),
    ...message,
  ]);
}

/// Zerlegt einen Byte-Strom in vollständige Nachrichten
/// (Varint-Längenpräfix). Teilnachrichten werden gepuffert,
/// auch wenn die Grenze mitten in einer Varint liegt.
class PbFrameDecoder {
  final List<int> _buffer = <int>[];

  List<Uint8List> add(List<int> data) {
    _buffer.addAll(data);
    final messages = <Uint8List>[];
    while (_buffer.isNotEmpty) {
      final (length, headerLength) = _readVarint(_buffer, 0);
      if (length == null || headerLength == 0) break;
      if (_buffer.length < headerLength + length) break;
      messages.add(
        Uint8List.fromList(_buffer.sublist(headerLength, headerLength + length)),
      );
      _buffer.removeRange(0, headerLength + length);
    }
    return messages;
  }
}
