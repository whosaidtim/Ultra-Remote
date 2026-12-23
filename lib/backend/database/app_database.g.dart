// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $RoomsTable extends Rooms with TableInfo<$RoomsTable, RoomRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoomsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 80,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('other'),
  );
  static const VerificationMeta _colorValueMeta = const VerificationMeta(
    'colorValue',
  );
  @override
  late final GeneratedColumn<int> colorValue = GeneratedColumn<int>(
    'color_value',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    iconKey,
    colorValue,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rooms';
  @override
  VerificationContext validateIntegrity(
    Insertable<RoomRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('color_value')) {
      context.handle(
        _colorValueMeta,
        colorValue.isAcceptableOrUnknown(data['color_value']!, _colorValueMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RoomRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RoomRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      colorValue: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_value'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $RoomsTable createAlias(String alias) {
    return $RoomsTable(attachedDatabase, alias);
  }
}

class RoomRow extends DataClass implements Insertable<RoomRow> {
  final String id;
  final String name;
  final String iconKey;
  final int? colorValue;
  final DateTime createdAt;
  final DateTime updatedAt;
  const RoomRow({
    required this.id,
    required this.name,
    required this.iconKey,
    this.colorValue,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['icon_key'] = Variable<String>(iconKey);
    if (!nullToAbsent || colorValue != null) {
      map['color_value'] = Variable<int>(colorValue);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  RoomsCompanion toCompanion(bool nullToAbsent) {
    return RoomsCompanion(
      id: Value(id),
      name: Value(name),
      iconKey: Value(iconKey),
      colorValue: colorValue == null && nullToAbsent
          ? const Value.absent()
          : Value(colorValue),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory RoomRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RoomRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      colorValue: serializer.fromJson<int?>(json['colorValue']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'iconKey': serializer.toJson<String>(iconKey),
      'colorValue': serializer.toJson<int?>(colorValue),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  RoomRow copyWith({
    String? id,
    String? name,
    String? iconKey,
    Value<int?> colorValue = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => RoomRow(
    id: id ?? this.id,
    name: name ?? this.name,
    iconKey: iconKey ?? this.iconKey,
    colorValue: colorValue.present ? colorValue.value : this.colorValue,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  RoomRow copyWithCompanion(RoomsCompanion data) {
    return RoomRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorValue: data.colorValue.present
          ? data.colorValue.value
          : this.colorValue,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RoomRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorValue: $colorValue, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, iconKey, colorValue, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RoomRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.iconKey == this.iconKey &&
          other.colorValue == this.colorValue &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class RoomsCompanion extends UpdateCompanion<RoomRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> iconKey;
  final Value<int?> colorValue;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const RoomsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorValue = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RoomsCompanion.insert({
    required String id,
    required String name,
    this.iconKey = const Value.absent(),
    this.colorValue = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<RoomRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? iconKey,
    Expression<int>? colorValue,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorValue != null) 'color_value': colorValue,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RoomsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? iconKey,
    Value<int?>? colorValue,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return RoomsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorValue.present) {
      map['color_value'] = Variable<int>(colorValue.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoomsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorValue: $colorValue, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RemotesTable extends Remotes with TableInfo<$RemotesTable, RemoteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RemotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roomIdMeta = const VerificationMeta('roomId');
  @override
  late final GeneratedColumn<String> roomId = GeneratedColumn<String>(
    'room_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES rooms (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('other'),
  );
  static const VerificationMeta _brandMeta = const VerificationMeta('brand');
  @override
  late final GeneratedColumn<String> brand = GeneratedColumn<String>(
    'brand',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _modelMeta = const VerificationMeta('model');
  @override
  late final GeneratedColumn<String> model = GeneratedColumn<String>(
    'model',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('remote'),
  );
  static const VerificationMeta _isFavoriteMeta = const VerificationMeta(
    'isFavorite',
  );
  @override
  late final GeneratedColumn<bool> isFavorite = GeneratedColumn<bool>(
    'is_favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _gridColumnsMeta = const VerificationMeta(
    'gridColumns',
  );
  @override
  late final GeneratedColumn<int> gridColumns = GeneratedColumn<int>(
    'grid_columns',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(4),
  );
  static const VerificationMeta _keySpacingMeta = const VerificationMeta(
    'keySpacing',
  );
  @override
  late final GeneratedColumn<double> keySpacing = GeneratedColumn<double>(
    'key_spacing',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(10.0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<DateTime> deletedAt = GeneratedColumn<DateTime>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _popupEntriesJsonMeta = const VerificationMeta(
    'popupEntriesJson',
  );
  @override
  late final GeneratedColumn<String> popupEntriesJson = GeneratedColumn<String>(
    'popup_entries_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    roomId,
    category,
    brand,
    model,
    iconKey,
    isFavorite,
    gridColumns,
    keySpacing,
    createdAt,
    updatedAt,
    deletedAt,
    popupEntriesJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'remotes';
  @override
  VerificationContext validateIntegrity(
    Insertable<RemoteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('room_id')) {
      context.handle(
        _roomIdMeta,
        roomId.isAcceptableOrUnknown(data['room_id']!, _roomIdMeta),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('brand')) {
      context.handle(
        _brandMeta,
        brand.isAcceptableOrUnknown(data['brand']!, _brandMeta),
      );
    }
    if (data.containsKey('model')) {
      context.handle(
        _modelMeta,
        model.isAcceptableOrUnknown(data['model']!, _modelMeta),
      );
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('is_favorite')) {
      context.handle(
        _isFavoriteMeta,
        isFavorite.isAcceptableOrUnknown(data['is_favorite']!, _isFavoriteMeta),
      );
    }
    if (data.containsKey('grid_columns')) {
      context.handle(
        _gridColumnsMeta,
        gridColumns.isAcceptableOrUnknown(
          data['grid_columns']!,
          _gridColumnsMeta,
        ),
      );
    }
    if (data.containsKey('key_spacing')) {
      context.handle(
        _keySpacingMeta,
        keySpacing.isAcceptableOrUnknown(data['key_spacing']!, _keySpacingMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('popup_entries_json')) {
      context.handle(
        _popupEntriesJsonMeta,
        popupEntriesJson.isAcceptableOrUnknown(
          data['popup_entries_json']!,
          _popupEntriesJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RemoteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RemoteRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      roomId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}room_id'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      brand: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}brand'],
      ),
      model: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model'],
      ),
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      isFavorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_favorite'],
      )!,
      gridColumns: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}grid_columns'],
      )!,
      keySpacing: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}key_spacing'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}deleted_at'],
      ),
      popupEntriesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}popup_entries_json'],
      ),
    );
  }

  @override
  $RemotesTable createAlias(String alias) {
    return $RemotesTable(attachedDatabase, alias);
  }
}

class RemoteRow extends DataClass implements Insertable<RemoteRow> {
  final String id;
  final String name;
  final String? roomId;
  final String category;
  final String? brand;
  final String? model;
  final String iconKey;
  final bool isFavorite;

  /// Anzahl der Spalten im Tastenraster des WYSIWYG-Editors.
  final int gridColumns;

  /// Abstand zwischen den Tasten (Kacheln) in dp (0–24, Standard 10).
  final double keySpacing;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Papierkorb-Zeitpunkt (Soft-Delete); `null` = aktiv.
  final DateTime? deletedAt;

  /// Popup-Tasten dieser Fernbedienung als JSON-Liste
  /// (`PopupEntry`-Objekte, siehe `popup_code.dart`); `null`/fehlt =
  /// kein Popup. Die Einträge erscheinen nicht im Tastenraster,
  /// sondern nur im Popup (Ziffernblock oder freie Belegung).
  final String? popupEntriesJson;
  const RemoteRow({
    required this.id,
    required this.name,
    this.roomId,
    required this.category,
    this.brand,
    this.model,
    required this.iconKey,
    required this.isFavorite,
    required this.gridColumns,
    required this.keySpacing,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.popupEntriesJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || roomId != null) {
      map['room_id'] = Variable<String>(roomId);
    }
    map['category'] = Variable<String>(category);
    if (!nullToAbsent || brand != null) {
      map['brand'] = Variable<String>(brand);
    }
    if (!nullToAbsent || model != null) {
      map['model'] = Variable<String>(model);
    }
    map['icon_key'] = Variable<String>(iconKey);
    map['is_favorite'] = Variable<bool>(isFavorite);
    map['grid_columns'] = Variable<int>(gridColumns);
    map['key_spacing'] = Variable<double>(keySpacing);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<DateTime>(deletedAt);
    }
    if (!nullToAbsent || popupEntriesJson != null) {
      map['popup_entries_json'] = Variable<String>(popupEntriesJson);
    }
    return map;
  }

  RemotesCompanion toCompanion(bool nullToAbsent) {
    return RemotesCompanion(
      id: Value(id),
      name: Value(name),
      roomId: roomId == null && nullToAbsent
          ? const Value.absent()
          : Value(roomId),
      category: Value(category),
      brand: brand == null && nullToAbsent
          ? const Value.absent()
          : Value(brand),
      model: model == null && nullToAbsent
          ? const Value.absent()
          : Value(model),
      iconKey: Value(iconKey),
      isFavorite: Value(isFavorite),
      gridColumns: Value(gridColumns),
      keySpacing: Value(keySpacing),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      popupEntriesJson: popupEntriesJson == null && nullToAbsent
          ? const Value.absent()
          : Value(popupEntriesJson),
    );
  }

  factory RemoteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RemoteRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      roomId: serializer.fromJson<String?>(json['roomId']),
      category: serializer.fromJson<String>(json['category']),
      brand: serializer.fromJson<String?>(json['brand']),
      model: serializer.fromJson<String?>(json['model']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      isFavorite: serializer.fromJson<bool>(json['isFavorite']),
      gridColumns: serializer.fromJson<int>(json['gridColumns']),
      keySpacing: serializer.fromJson<double>(json['keySpacing']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      deletedAt: serializer.fromJson<DateTime?>(json['deletedAt']),
      popupEntriesJson: serializer.fromJson<String?>(json['popupEntriesJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'roomId': serializer.toJson<String?>(roomId),
      'category': serializer.toJson<String>(category),
      'brand': serializer.toJson<String?>(brand),
      'model': serializer.toJson<String?>(model),
      'iconKey': serializer.toJson<String>(iconKey),
      'isFavorite': serializer.toJson<bool>(isFavorite),
      'gridColumns': serializer.toJson<int>(gridColumns),
      'keySpacing': serializer.toJson<double>(keySpacing),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'deletedAt': serializer.toJson<DateTime?>(deletedAt),
      'popupEntriesJson': serializer.toJson<String?>(popupEntriesJson),
    };
  }

  RemoteRow copyWith({
    String? id,
    String? name,
    Value<String?> roomId = const Value.absent(),
    String? category,
    Value<String?> brand = const Value.absent(),
    Value<String?> model = const Value.absent(),
    String? iconKey,
    bool? isFavorite,
    int? gridColumns,
    double? keySpacing,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> deletedAt = const Value.absent(),
    Value<String?> popupEntriesJson = const Value.absent(),
  }) => RemoteRow(
    id: id ?? this.id,
    name: name ?? this.name,
    roomId: roomId.present ? roomId.value : this.roomId,
    category: category ?? this.category,
    brand: brand.present ? brand.value : this.brand,
    model: model.present ? model.value : this.model,
    iconKey: iconKey ?? this.iconKey,
    isFavorite: isFavorite ?? this.isFavorite,
    gridColumns: gridColumns ?? this.gridColumns,
    keySpacing: keySpacing ?? this.keySpacing,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    popupEntriesJson: popupEntriesJson.present
        ? popupEntriesJson.value
        : this.popupEntriesJson,
  );
  RemoteRow copyWithCompanion(RemotesCompanion data) {
    return RemoteRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      roomId: data.roomId.present ? data.roomId.value : this.roomId,
      category: data.category.present ? data.category.value : this.category,
      brand: data.brand.present ? data.brand.value : this.brand,
      model: data.model.present ? data.model.value : this.model,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      isFavorite: data.isFavorite.present
          ? data.isFavorite.value
          : this.isFavorite,
      gridColumns: data.gridColumns.present
          ? data.gridColumns.value
          : this.gridColumns,
      keySpacing: data.keySpacing.present
          ? data.keySpacing.value
          : this.keySpacing,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      popupEntriesJson: data.popupEntriesJson.present
          ? data.popupEntriesJson.value
          : this.popupEntriesJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RemoteRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('roomId: $roomId, ')
          ..write('category: $category, ')
          ..write('brand: $brand, ')
          ..write('model: $model, ')
          ..write('iconKey: $iconKey, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('gridColumns: $gridColumns, ')
          ..write('keySpacing: $keySpacing, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('popupEntriesJson: $popupEntriesJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    roomId,
    category,
    brand,
    model,
    iconKey,
    isFavorite,
    gridColumns,
    keySpacing,
    createdAt,
    updatedAt,
    deletedAt,
    popupEntriesJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RemoteRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.roomId == this.roomId &&
          other.category == this.category &&
          other.brand == this.brand &&
          other.model == this.model &&
          other.iconKey == this.iconKey &&
          other.isFavorite == this.isFavorite &&
          other.gridColumns == this.gridColumns &&
          other.keySpacing == this.keySpacing &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.popupEntriesJson == this.popupEntriesJson);
}

class RemotesCompanion extends UpdateCompanion<RemoteRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> roomId;
  final Value<String> category;
  final Value<String?> brand;
  final Value<String?> model;
  final Value<String> iconKey;
  final Value<bool> isFavorite;
  final Value<int> gridColumns;
  final Value<double> keySpacing;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> deletedAt;
  final Value<String?> popupEntriesJson;
  final Value<int> rowid;
  const RemotesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.roomId = const Value.absent(),
    this.category = const Value.absent(),
    this.brand = const Value.absent(),
    this.model = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.gridColumns = const Value.absent(),
    this.keySpacing = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.popupEntriesJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RemotesCompanion.insert({
    required String id,
    required String name,
    this.roomId = const Value.absent(),
    this.category = const Value.absent(),
    this.brand = const Value.absent(),
    this.model = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.gridColumns = const Value.absent(),
    this.keySpacing = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.deletedAt = const Value.absent(),
    this.popupEntriesJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<RemoteRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? roomId,
    Expression<String>? category,
    Expression<String>? brand,
    Expression<String>? model,
    Expression<String>? iconKey,
    Expression<bool>? isFavorite,
    Expression<int>? gridColumns,
    Expression<double>? keySpacing,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? deletedAt,
    Expression<String>? popupEntriesJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (roomId != null) 'room_id': roomId,
      if (category != null) 'category': category,
      if (brand != null) 'brand': brand,
      if (model != null) 'model': model,
      if (iconKey != null) 'icon_key': iconKey,
      if (isFavorite != null) 'is_favorite': isFavorite,
      if (gridColumns != null) 'grid_columns': gridColumns,
      if (keySpacing != null) 'key_spacing': keySpacing,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (popupEntriesJson != null) 'popup_entries_json': popupEntriesJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RemotesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? roomId,
    Value<String>? category,
    Value<String?>? brand,
    Value<String?>? model,
    Value<String>? iconKey,
    Value<bool>? isFavorite,
    Value<int>? gridColumns,
    Value<double>? keySpacing,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? deletedAt,
    Value<String?>? popupEntriesJson,
    Value<int>? rowid,
  }) {
    return RemotesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      roomId: roomId ?? this.roomId,
      category: category ?? this.category,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      iconKey: iconKey ?? this.iconKey,
      isFavorite: isFavorite ?? this.isFavorite,
      gridColumns: gridColumns ?? this.gridColumns,
      keySpacing: keySpacing ?? this.keySpacing,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      popupEntriesJson: popupEntriesJson ?? this.popupEntriesJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (roomId.present) {
      map['room_id'] = Variable<String>(roomId.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (brand.present) {
      map['brand'] = Variable<String>(brand.value);
    }
    if (model.present) {
      map['model'] = Variable<String>(model.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (isFavorite.present) {
      map['is_favorite'] = Variable<bool>(isFavorite.value);
    }
    if (gridColumns.present) {
      map['grid_columns'] = Variable<int>(gridColumns.value);
    }
    if (keySpacing.present) {
      map['key_spacing'] = Variable<double>(keySpacing.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<DateTime>(deletedAt.value);
    }
    if (popupEntriesJson.present) {
      map['popup_entries_json'] = Variable<String>(popupEntriesJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RemotesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('roomId: $roomId, ')
          ..write('category: $category, ')
          ..write('brand: $brand, ')
          ..write('model: $model, ')
          ..write('iconKey: $iconKey, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('gridColumns: $gridColumns, ')
          ..write('keySpacing: $keySpacing, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('popupEntriesJson: $popupEntriesJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $IrKeysTable extends IrKeys with TableInfo<$IrKeysTable, IrKeyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $IrKeysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remoteIdMeta = const VerificationMeta(
    'remoteId',
  );
  @override
  late final GeneratedColumn<String> remoteId = GeneratedColumn<String>(
    'remote_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES remotes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 80,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _gridRowMeta = const VerificationMeta(
    'gridRow',
  );
  @override
  late final GeneratedColumn<int> gridRow = GeneratedColumn<int>(
    'grid_row',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _gridColumnMeta = const VerificationMeta(
    'gridColumn',
  );
  @override
  late final GeneratedColumn<int> gridColumn = GeneratedColumn<int>(
    'grid_column',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _colSpanMeta = const VerificationMeta(
    'colSpan',
  );
  @override
  late final GeneratedColumn<int> colSpan = GeneratedColumn<int>(
    'col_span',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _rowSpanMeta = const VerificationMeta(
    'rowSpan',
  );
  @override
  late final GeneratedColumn<int> rowSpan = GeneratedColumn<int>(
    'row_span',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _colorValueMeta = const VerificationMeta(
    'colorValue',
  );
  @override
  late final GeneratedColumn<int> colorValue = GeneratedColumn<int>(
    'color_value',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _buttonShapeMeta = const VerificationMeta(
    'buttonShape',
  );
  @override
  late final GeneratedColumn<String> buttonShape = GeneratedColumn<String>(
    'button_shape',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('rounded'),
  );
  static const VerificationMeta _freeXMeta = const VerificationMeta('freeX');
  @override
  late final GeneratedColumn<double> freeX = GeneratedColumn<double>(
    'free_x',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _freeYMeta = const VerificationMeta('freeY');
  @override
  late final GeneratedColumn<double> freeY = GeneratedColumn<double>(
    'free_y',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _freeWMeta = const VerificationMeta('freeW');
  @override
  late final GeneratedColumn<double> freeW = GeneratedColumn<double>(
    'free_w',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _freeHMeta = const VerificationMeta('freeH');
  @override
  late final GeneratedColumn<double> freeH = GeneratedColumn<double>(
    'free_h',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _showLabelMeta = const VerificationMeta(
    'showLabel',
  );
  @override
  late final GeneratedColumn<bool> showLabel = GeneratedColumn<bool>(
    'show_label',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_label" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _codeJsonMeta = const VerificationMeta(
    'codeJson',
  );
  @override
  late final GeneratedColumn<String> codeJson = GeneratedColumn<String>(
    'code_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    remoteId,
    label,
    iconKey,
    position,
    gridRow,
    gridColumn,
    colSpan,
    rowSpan,
    colorValue,
    buttonShape,
    freeX,
    freeY,
    freeW,
    freeH,
    showLabel,
    codeJson,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ir_keys';
  @override
  VerificationContext validateIntegrity(
    Insertable<IrKeyRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('remote_id')) {
      context.handle(
        _remoteIdMeta,
        remoteId.isAcceptableOrUnknown(data['remote_id']!, _remoteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_remoteIdMeta);
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('grid_row')) {
      context.handle(
        _gridRowMeta,
        gridRow.isAcceptableOrUnknown(data['grid_row']!, _gridRowMeta),
      );
    }
    if (data.containsKey('grid_column')) {
      context.handle(
        _gridColumnMeta,
        gridColumn.isAcceptableOrUnknown(data['grid_column']!, _gridColumnMeta),
      );
    }
    if (data.containsKey('col_span')) {
      context.handle(
        _colSpanMeta,
        colSpan.isAcceptableOrUnknown(data['col_span']!, _colSpanMeta),
      );
    }
    if (data.containsKey('row_span')) {
      context.handle(
        _rowSpanMeta,
        rowSpan.isAcceptableOrUnknown(data['row_span']!, _rowSpanMeta),
      );
    }
    if (data.containsKey('color_value')) {
      context.handle(
        _colorValueMeta,
        colorValue.isAcceptableOrUnknown(data['color_value']!, _colorValueMeta),
      );
    }
    if (data.containsKey('button_shape')) {
      context.handle(
        _buttonShapeMeta,
        buttonShape.isAcceptableOrUnknown(
          data['button_shape']!,
          _buttonShapeMeta,
        ),
      );
    }
    if (data.containsKey('free_x')) {
      context.handle(
        _freeXMeta,
        freeX.isAcceptableOrUnknown(data['free_x']!, _freeXMeta),
      );
    }
    if (data.containsKey('free_y')) {
      context.handle(
        _freeYMeta,
        freeY.isAcceptableOrUnknown(data['free_y']!, _freeYMeta),
      );
    }
    if (data.containsKey('free_w')) {
      context.handle(
        _freeWMeta,
        freeW.isAcceptableOrUnknown(data['free_w']!, _freeWMeta),
      );
    }
    if (data.containsKey('free_h')) {
      context.handle(
        _freeHMeta,
        freeH.isAcceptableOrUnknown(data['free_h']!, _freeHMeta),
      );
    }
    if (data.containsKey('show_label')) {
      context.handle(
        _showLabelMeta,
        showLabel.isAcceptableOrUnknown(data['show_label']!, _showLabelMeta),
      );
    }
    if (data.containsKey('code_json')) {
      context.handle(
        _codeJsonMeta,
        codeJson.isAcceptableOrUnknown(data['code_json']!, _codeJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_codeJsonMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  IrKeyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return IrKeyRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      remoteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_id'],
      )!,
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      gridRow: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}grid_row'],
      )!,
      gridColumn: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}grid_column'],
      )!,
      colSpan: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}col_span'],
      )!,
      rowSpan: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}row_span'],
      )!,
      colorValue: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_value'],
      ),
      buttonShape: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}button_shape'],
      )!,
      freeX: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}free_x'],
      ),
      freeY: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}free_y'],
      ),
      freeW: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}free_w'],
      ),
      freeH: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}free_h'],
      ),
      showLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_label'],
      )!,
      codeJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $IrKeysTable createAlias(String alias) {
    return $IrKeysTable(attachedDatabase, alias);
  }
}

class IrKeyRow extends DataClass implements Insertable<IrKeyRow> {
  final String id;
  final String remoteId;
  final String label;
  final String? iconKey;
  final int position;
  final int gridRow;
  final int gridColumn;
  final int colSpan;
  final int rowSpan;
  final int? colorValue;
  final String buttonShape;
  final double? freeX;
  final double? freeY;
  final double? freeW;
  final double? freeH;
  final bool showLabel;
  final String codeJson;
  final DateTime createdAt;
  const IrKeyRow({
    required this.id,
    required this.remoteId,
    required this.label,
    this.iconKey,
    required this.position,
    required this.gridRow,
    required this.gridColumn,
    required this.colSpan,
    required this.rowSpan,
    this.colorValue,
    required this.buttonShape,
    this.freeX,
    this.freeY,
    this.freeW,
    this.freeH,
    required this.showLabel,
    required this.codeJson,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['remote_id'] = Variable<String>(remoteId);
    map['label'] = Variable<String>(label);
    if (!nullToAbsent || iconKey != null) {
      map['icon_key'] = Variable<String>(iconKey);
    }
    map['position'] = Variable<int>(position);
    map['grid_row'] = Variable<int>(gridRow);
    map['grid_column'] = Variable<int>(gridColumn);
    map['col_span'] = Variable<int>(colSpan);
    map['row_span'] = Variable<int>(rowSpan);
    if (!nullToAbsent || colorValue != null) {
      map['color_value'] = Variable<int>(colorValue);
    }
    map['button_shape'] = Variable<String>(buttonShape);
    if (!nullToAbsent || freeX != null) {
      map['free_x'] = Variable<double>(freeX);
    }
    if (!nullToAbsent || freeY != null) {
      map['free_y'] = Variable<double>(freeY);
    }
    if (!nullToAbsent || freeW != null) {
      map['free_w'] = Variable<double>(freeW);
    }
    if (!nullToAbsent || freeH != null) {
      map['free_h'] = Variable<double>(freeH);
    }
    map['show_label'] = Variable<bool>(showLabel);
    map['code_json'] = Variable<String>(codeJson);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  IrKeysCompanion toCompanion(bool nullToAbsent) {
    return IrKeysCompanion(
      id: Value(id),
      remoteId: Value(remoteId),
      label: Value(label),
      iconKey: iconKey == null && nullToAbsent
          ? const Value.absent()
          : Value(iconKey),
      position: Value(position),
      gridRow: Value(gridRow),
      gridColumn: Value(gridColumn),
      colSpan: Value(colSpan),
      rowSpan: Value(rowSpan),
      colorValue: colorValue == null && nullToAbsent
          ? const Value.absent()
          : Value(colorValue),
      buttonShape: Value(buttonShape),
      freeX: freeX == null && nullToAbsent
          ? const Value.absent()
          : Value(freeX),
      freeY: freeY == null && nullToAbsent
          ? const Value.absent()
          : Value(freeY),
      freeW: freeW == null && nullToAbsent
          ? const Value.absent()
          : Value(freeW),
      freeH: freeH == null && nullToAbsent
          ? const Value.absent()
          : Value(freeH),
      showLabel: Value(showLabel),
      codeJson: Value(codeJson),
      createdAt: Value(createdAt),
    );
  }

  factory IrKeyRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return IrKeyRow(
      id: serializer.fromJson<String>(json['id']),
      remoteId: serializer.fromJson<String>(json['remoteId']),
      label: serializer.fromJson<String>(json['label']),
      iconKey: serializer.fromJson<String?>(json['iconKey']),
      position: serializer.fromJson<int>(json['position']),
      gridRow: serializer.fromJson<int>(json['gridRow']),
      gridColumn: serializer.fromJson<int>(json['gridColumn']),
      colSpan: serializer.fromJson<int>(json['colSpan']),
      rowSpan: serializer.fromJson<int>(json['rowSpan']),
      colorValue: serializer.fromJson<int?>(json['colorValue']),
      buttonShape: serializer.fromJson<String>(json['buttonShape']),
      freeX: serializer.fromJson<double?>(json['freeX']),
      freeY: serializer.fromJson<double?>(json['freeY']),
      freeW: serializer.fromJson<double?>(json['freeW']),
      freeH: serializer.fromJson<double?>(json['freeH']),
      showLabel: serializer.fromJson<bool>(json['showLabel']),
      codeJson: serializer.fromJson<String>(json['codeJson']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'remoteId': serializer.toJson<String>(remoteId),
      'label': serializer.toJson<String>(label),
      'iconKey': serializer.toJson<String?>(iconKey),
      'position': serializer.toJson<int>(position),
      'gridRow': serializer.toJson<int>(gridRow),
      'gridColumn': serializer.toJson<int>(gridColumn),
      'colSpan': serializer.toJson<int>(colSpan),
      'rowSpan': serializer.toJson<int>(rowSpan),
      'colorValue': serializer.toJson<int?>(colorValue),
      'buttonShape': serializer.toJson<String>(buttonShape),
      'freeX': serializer.toJson<double?>(freeX),
      'freeY': serializer.toJson<double?>(freeY),
      'freeW': serializer.toJson<double?>(freeW),
      'freeH': serializer.toJson<double?>(freeH),
      'showLabel': serializer.toJson<bool>(showLabel),
      'codeJson': serializer.toJson<String>(codeJson),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  IrKeyRow copyWith({
    String? id,
    String? remoteId,
    String? label,
    Value<String?> iconKey = const Value.absent(),
    int? position,
    int? gridRow,
    int? gridColumn,
    int? colSpan,
    int? rowSpan,
    Value<int?> colorValue = const Value.absent(),
    String? buttonShape,
    Value<double?> freeX = const Value.absent(),
    Value<double?> freeY = const Value.absent(),
    Value<double?> freeW = const Value.absent(),
    Value<double?> freeH = const Value.absent(),
    bool? showLabel,
    String? codeJson,
    DateTime? createdAt,
  }) => IrKeyRow(
    id: id ?? this.id,
    remoteId: remoteId ?? this.remoteId,
    label: label ?? this.label,
    iconKey: iconKey.present ? iconKey.value : this.iconKey,
    position: position ?? this.position,
    gridRow: gridRow ?? this.gridRow,
    gridColumn: gridColumn ?? this.gridColumn,
    colSpan: colSpan ?? this.colSpan,
    rowSpan: rowSpan ?? this.rowSpan,
    colorValue: colorValue.present ? colorValue.value : this.colorValue,
    buttonShape: buttonShape ?? this.buttonShape,
    freeX: freeX.present ? freeX.value : this.freeX,
    freeY: freeY.present ? freeY.value : this.freeY,
    freeW: freeW.present ? freeW.value : this.freeW,
    freeH: freeH.present ? freeH.value : this.freeH,
    showLabel: showLabel ?? this.showLabel,
    codeJson: codeJson ?? this.codeJson,
    createdAt: createdAt ?? this.createdAt,
  );
  IrKeyRow copyWithCompanion(IrKeysCompanion data) {
    return IrKeyRow(
      id: data.id.present ? data.id.value : this.id,
      remoteId: data.remoteId.present ? data.remoteId.value : this.remoteId,
      label: data.label.present ? data.label.value : this.label,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      position: data.position.present ? data.position.value : this.position,
      gridRow: data.gridRow.present ? data.gridRow.value : this.gridRow,
      gridColumn: data.gridColumn.present
          ? data.gridColumn.value
          : this.gridColumn,
      colSpan: data.colSpan.present ? data.colSpan.value : this.colSpan,
      rowSpan: data.rowSpan.present ? data.rowSpan.value : this.rowSpan,
      colorValue: data.colorValue.present
          ? data.colorValue.value
          : this.colorValue,
      buttonShape: data.buttonShape.present
          ? data.buttonShape.value
          : this.buttonShape,
      freeX: data.freeX.present ? data.freeX.value : this.freeX,
      freeY: data.freeY.present ? data.freeY.value : this.freeY,
      freeW: data.freeW.present ? data.freeW.value : this.freeW,
      freeH: data.freeH.present ? data.freeH.value : this.freeH,
      showLabel: data.showLabel.present ? data.showLabel.value : this.showLabel,
      codeJson: data.codeJson.present ? data.codeJson.value : this.codeJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('IrKeyRow(')
          ..write('id: $id, ')
          ..write('remoteId: $remoteId, ')
          ..write('label: $label, ')
          ..write('iconKey: $iconKey, ')
          ..write('position: $position, ')
          ..write('gridRow: $gridRow, ')
          ..write('gridColumn: $gridColumn, ')
          ..write('colSpan: $colSpan, ')
          ..write('rowSpan: $rowSpan, ')
          ..write('colorValue: $colorValue, ')
          ..write('buttonShape: $buttonShape, ')
          ..write('freeX: $freeX, ')
          ..write('freeY: $freeY, ')
          ..write('freeW: $freeW, ')
          ..write('freeH: $freeH, ')
          ..write('showLabel: $showLabel, ')
          ..write('codeJson: $codeJson, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    remoteId,
    label,
    iconKey,
    position,
    gridRow,
    gridColumn,
    colSpan,
    rowSpan,
    colorValue,
    buttonShape,
    freeX,
    freeY,
    freeW,
    freeH,
    showLabel,
    codeJson,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IrKeyRow &&
          other.id == this.id &&
          other.remoteId == this.remoteId &&
          other.label == this.label &&
          other.iconKey == this.iconKey &&
          other.position == this.position &&
          other.gridRow == this.gridRow &&
          other.gridColumn == this.gridColumn &&
          other.colSpan == this.colSpan &&
          other.rowSpan == this.rowSpan &&
          other.colorValue == this.colorValue &&
          other.buttonShape == this.buttonShape &&
          other.freeX == this.freeX &&
          other.freeY == this.freeY &&
          other.freeW == this.freeW &&
          other.freeH == this.freeH &&
          other.showLabel == this.showLabel &&
          other.codeJson == this.codeJson &&
          other.createdAt == this.createdAt);
}

class IrKeysCompanion extends UpdateCompanion<IrKeyRow> {
  final Value<String> id;
  final Value<String> remoteId;
  final Value<String> label;
  final Value<String?> iconKey;
  final Value<int> position;
  final Value<int> gridRow;
  final Value<int> gridColumn;
  final Value<int> colSpan;
  final Value<int> rowSpan;
  final Value<int?> colorValue;
  final Value<String> buttonShape;
  final Value<double?> freeX;
  final Value<double?> freeY;
  final Value<double?> freeW;
  final Value<double?> freeH;
  final Value<bool> showLabel;
  final Value<String> codeJson;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const IrKeysCompanion({
    this.id = const Value.absent(),
    this.remoteId = const Value.absent(),
    this.label = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.position = const Value.absent(),
    this.gridRow = const Value.absent(),
    this.gridColumn = const Value.absent(),
    this.colSpan = const Value.absent(),
    this.rowSpan = const Value.absent(),
    this.colorValue = const Value.absent(),
    this.buttonShape = const Value.absent(),
    this.freeX = const Value.absent(),
    this.freeY = const Value.absent(),
    this.freeW = const Value.absent(),
    this.freeH = const Value.absent(),
    this.showLabel = const Value.absent(),
    this.codeJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  IrKeysCompanion.insert({
    required String id,
    required String remoteId,
    required String label,
    this.iconKey = const Value.absent(),
    required int position,
    this.gridRow = const Value.absent(),
    this.gridColumn = const Value.absent(),
    this.colSpan = const Value.absent(),
    this.rowSpan = const Value.absent(),
    this.colorValue = const Value.absent(),
    this.buttonShape = const Value.absent(),
    this.freeX = const Value.absent(),
    this.freeY = const Value.absent(),
    this.freeW = const Value.absent(),
    this.freeH = const Value.absent(),
    this.showLabel = const Value.absent(),
    required String codeJson,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       remoteId = Value(remoteId),
       label = Value(label),
       position = Value(position),
       codeJson = Value(codeJson),
       createdAt = Value(createdAt);
  static Insertable<IrKeyRow> custom({
    Expression<String>? id,
    Expression<String>? remoteId,
    Expression<String>? label,
    Expression<String>? iconKey,
    Expression<int>? position,
    Expression<int>? gridRow,
    Expression<int>? gridColumn,
    Expression<int>? colSpan,
    Expression<int>? rowSpan,
    Expression<int>? colorValue,
    Expression<String>? buttonShape,
    Expression<double>? freeX,
    Expression<double>? freeY,
    Expression<double>? freeW,
    Expression<double>? freeH,
    Expression<bool>? showLabel,
    Expression<String>? codeJson,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (remoteId != null) 'remote_id': remoteId,
      if (label != null) 'label': label,
      if (iconKey != null) 'icon_key': iconKey,
      if (position != null) 'position': position,
      if (gridRow != null) 'grid_row': gridRow,
      if (gridColumn != null) 'grid_column': gridColumn,
      if (colSpan != null) 'col_span': colSpan,
      if (rowSpan != null) 'row_span': rowSpan,
      if (colorValue != null) 'color_value': colorValue,
      if (buttonShape != null) 'button_shape': buttonShape,
      if (freeX != null) 'free_x': freeX,
      if (freeY != null) 'free_y': freeY,
      if (freeW != null) 'free_w': freeW,
      if (freeH != null) 'free_h': freeH,
      if (showLabel != null) 'show_label': showLabel,
      if (codeJson != null) 'code_json': codeJson,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  IrKeysCompanion copyWith({
    Value<String>? id,
    Value<String>? remoteId,
    Value<String>? label,
    Value<String?>? iconKey,
    Value<int>? position,
    Value<int>? gridRow,
    Value<int>? gridColumn,
    Value<int>? colSpan,
    Value<int>? rowSpan,
    Value<int?>? colorValue,
    Value<String>? buttonShape,
    Value<double?>? freeX,
    Value<double?>? freeY,
    Value<double?>? freeW,
    Value<double?>? freeH,
    Value<bool>? showLabel,
    Value<String>? codeJson,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return IrKeysCompanion(
      id: id ?? this.id,
      remoteId: remoteId ?? this.remoteId,
      label: label ?? this.label,
      iconKey: iconKey ?? this.iconKey,
      position: position ?? this.position,
      gridRow: gridRow ?? this.gridRow,
      gridColumn: gridColumn ?? this.gridColumn,
      colSpan: colSpan ?? this.colSpan,
      rowSpan: rowSpan ?? this.rowSpan,
      colorValue: colorValue ?? this.colorValue,
      buttonShape: buttonShape ?? this.buttonShape,
      freeX: freeX ?? this.freeX,
      freeY: freeY ?? this.freeY,
      freeW: freeW ?? this.freeW,
      freeH: freeH ?? this.freeH,
      showLabel: showLabel ?? this.showLabel,
      codeJson: codeJson ?? this.codeJson,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (remoteId.present) {
      map['remote_id'] = Variable<String>(remoteId.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (gridRow.present) {
      map['grid_row'] = Variable<int>(gridRow.value);
    }
    if (gridColumn.present) {
      map['grid_column'] = Variable<int>(gridColumn.value);
    }
    if (colSpan.present) {
      map['col_span'] = Variable<int>(colSpan.value);
    }
    if (rowSpan.present) {
      map['row_span'] = Variable<int>(rowSpan.value);
    }
    if (colorValue.present) {
      map['color_value'] = Variable<int>(colorValue.value);
    }
    if (buttonShape.present) {
      map['button_shape'] = Variable<String>(buttonShape.value);
    }
    if (freeX.present) {
      map['free_x'] = Variable<double>(freeX.value);
    }
    if (freeY.present) {
      map['free_y'] = Variable<double>(freeY.value);
    }
    if (freeW.present) {
      map['free_w'] = Variable<double>(freeW.value);
    }
    if (freeH.present) {
      map['free_h'] = Variable<double>(freeH.value);
    }
    if (showLabel.present) {
      map['show_label'] = Variable<bool>(showLabel.value);
    }
    if (codeJson.present) {
      map['code_json'] = Variable<String>(codeJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('IrKeysCompanion(')
          ..write('id: $id, ')
          ..write('remoteId: $remoteId, ')
          ..write('label: $label, ')
          ..write('iconKey: $iconKey, ')
          ..write('position: $position, ')
          ..write('gridRow: $gridRow, ')
          ..write('gridColumn: $gridColumn, ')
          ..write('colSpan: $colSpan, ')
          ..write('rowSpan: $rowSpan, ')
          ..write('colorValue: $colorValue, ')
          ..write('buttonShape: $buttonShape, ')
          ..write('freeX: $freeX, ')
          ..write('freeY: $freeY, ')
          ..write('freeW: $freeW, ')
          ..write('freeH: $freeH, ')
          ..write('showLabel: $showLabel, ')
          ..write('codeJson: $codeJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MacrosTable extends Macros with TableInfo<$MacrosTable, MacroRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MacrosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('movie'),
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    iconKey,
    description,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'macros';
  @override
  VerificationContext validateIntegrity(
    Insertable<MacroRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MacroRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MacroRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $MacrosTable createAlias(String alias) {
    return $MacrosTable(attachedDatabase, alias);
  }
}

class MacroRow extends DataClass implements Insertable<MacroRow> {
  final String id;
  final String name;
  final String iconKey;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;
  const MacroRow({
    required this.id,
    required this.name,
    required this.iconKey,
    this.description,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['icon_key'] = Variable<String>(iconKey);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  MacrosCompanion toCompanion(bool nullToAbsent) {
    return MacrosCompanion(
      id: Value(id),
      name: Value(name),
      iconKey: Value(iconKey),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory MacroRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MacroRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      description: serializer.fromJson<String?>(json['description']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'iconKey': serializer.toJson<String>(iconKey),
      'description': serializer.toJson<String?>(description),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  MacroRow copyWith({
    String? id,
    String? name,
    String? iconKey,
    Value<String?> description = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => MacroRow(
    id: id ?? this.id,
    name: name ?? this.name,
    iconKey: iconKey ?? this.iconKey,
    description: description.present ? description.value : this.description,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MacroRow copyWithCompanion(MacrosCompanion data) {
    return MacroRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      description: data.description.present
          ? data.description.value
          : this.description,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MacroRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('iconKey: $iconKey, ')
          ..write('description: $description, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, iconKey, description, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MacroRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.iconKey == this.iconKey &&
          other.description == this.description &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class MacrosCompanion extends UpdateCompanion<MacroRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> iconKey;
  final Value<String?> description;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const MacrosCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.description = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MacrosCompanion.insert({
    required String id,
    required String name,
    this.iconKey = const Value.absent(),
    this.description = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MacroRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? iconKey,
    Expression<String>? description,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (iconKey != null) 'icon_key': iconKey,
      if (description != null) 'description': description,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MacrosCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? iconKey,
    Value<String?>? description,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return MacrosCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MacrosCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('iconKey: $iconKey, ')
          ..write('description: $description, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MacroStepsTable extends MacroSteps
    with TableInfo<$MacroStepsTable, MacroStepRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MacroStepsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _macroIdMeta = const VerificationMeta(
    'macroId',
  );
  @override
  late final GeneratedColumn<String> macroId = GeneratedColumn<String>(
    'macro_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES macros (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _codeJsonMeta = const VerificationMeta(
    'codeJson',
  );
  @override
  late final GeneratedColumn<String> codeJson = GeneratedColumn<String>(
    'code_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _delayMsAfterMeta = const VerificationMeta(
    'delayMsAfter',
  );
  @override
  late final GeneratedColumn<int> delayMsAfter = GeneratedColumn<int>(
    'delay_ms_after',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(500),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    macroId,
    position,
    label,
    codeJson,
    delayMsAfter,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'macro_steps';
  @override
  VerificationContext validateIntegrity(
    Insertable<MacroStepRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('macro_id')) {
      context.handle(
        _macroIdMeta,
        macroId.isAcceptableOrUnknown(data['macro_id']!, _macroIdMeta),
      );
    } else if (isInserting) {
      context.missing(_macroIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('code_json')) {
      context.handle(
        _codeJsonMeta,
        codeJson.isAcceptableOrUnknown(data['code_json']!, _codeJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_codeJsonMeta);
    }
    if (data.containsKey('delay_ms_after')) {
      context.handle(
        _delayMsAfterMeta,
        delayMsAfter.isAcceptableOrUnknown(
          data['delay_ms_after']!,
          _delayMsAfterMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MacroStepRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MacroStepRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      macroId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}macro_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      )!,
      codeJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code_json'],
      )!,
      delayMsAfter: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delay_ms_after'],
      )!,
    );
  }

  @override
  $MacroStepsTable createAlias(String alias) {
    return $MacroStepsTable(attachedDatabase, alias);
  }
}

class MacroStepRow extends DataClass implements Insertable<MacroStepRow> {
  final String id;
  final String macroId;
  final int position;
  final String label;
  final String codeJson;
  final int delayMsAfter;
  const MacroStepRow({
    required this.id,
    required this.macroId,
    required this.position,
    required this.label,
    required this.codeJson,
    required this.delayMsAfter,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['macro_id'] = Variable<String>(macroId);
    map['position'] = Variable<int>(position);
    map['label'] = Variable<String>(label);
    map['code_json'] = Variable<String>(codeJson);
    map['delay_ms_after'] = Variable<int>(delayMsAfter);
    return map;
  }

  MacroStepsCompanion toCompanion(bool nullToAbsent) {
    return MacroStepsCompanion(
      id: Value(id),
      macroId: Value(macroId),
      position: Value(position),
      label: Value(label),
      codeJson: Value(codeJson),
      delayMsAfter: Value(delayMsAfter),
    );
  }

  factory MacroStepRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MacroStepRow(
      id: serializer.fromJson<String>(json['id']),
      macroId: serializer.fromJson<String>(json['macroId']),
      position: serializer.fromJson<int>(json['position']),
      label: serializer.fromJson<String>(json['label']),
      codeJson: serializer.fromJson<String>(json['codeJson']),
      delayMsAfter: serializer.fromJson<int>(json['delayMsAfter']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'macroId': serializer.toJson<String>(macroId),
      'position': serializer.toJson<int>(position),
      'label': serializer.toJson<String>(label),
      'codeJson': serializer.toJson<String>(codeJson),
      'delayMsAfter': serializer.toJson<int>(delayMsAfter),
    };
  }

  MacroStepRow copyWith({
    String? id,
    String? macroId,
    int? position,
    String? label,
    String? codeJson,
    int? delayMsAfter,
  }) => MacroStepRow(
    id: id ?? this.id,
    macroId: macroId ?? this.macroId,
    position: position ?? this.position,
    label: label ?? this.label,
    codeJson: codeJson ?? this.codeJson,
    delayMsAfter: delayMsAfter ?? this.delayMsAfter,
  );
  MacroStepRow copyWithCompanion(MacroStepsCompanion data) {
    return MacroStepRow(
      id: data.id.present ? data.id.value : this.id,
      macroId: data.macroId.present ? data.macroId.value : this.macroId,
      position: data.position.present ? data.position.value : this.position,
      label: data.label.present ? data.label.value : this.label,
      codeJson: data.codeJson.present ? data.codeJson.value : this.codeJson,
      delayMsAfter: data.delayMsAfter.present
          ? data.delayMsAfter.value
          : this.delayMsAfter,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MacroStepRow(')
          ..write('id: $id, ')
          ..write('macroId: $macroId, ')
          ..write('position: $position, ')
          ..write('label: $label, ')
          ..write('codeJson: $codeJson, ')
          ..write('delayMsAfter: $delayMsAfter')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, macroId, position, label, codeJson, delayMsAfter);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MacroStepRow &&
          other.id == this.id &&
          other.macroId == this.macroId &&
          other.position == this.position &&
          other.label == this.label &&
          other.codeJson == this.codeJson &&
          other.delayMsAfter == this.delayMsAfter);
}

class MacroStepsCompanion extends UpdateCompanion<MacroStepRow> {
  final Value<String> id;
  final Value<String> macroId;
  final Value<int> position;
  final Value<String> label;
  final Value<String> codeJson;
  final Value<int> delayMsAfter;
  final Value<int> rowid;
  const MacroStepsCompanion({
    this.id = const Value.absent(),
    this.macroId = const Value.absent(),
    this.position = const Value.absent(),
    this.label = const Value.absent(),
    this.codeJson = const Value.absent(),
    this.delayMsAfter = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MacroStepsCompanion.insert({
    required String id,
    required String macroId,
    required int position,
    required String label,
    required String codeJson,
    this.delayMsAfter = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       macroId = Value(macroId),
       position = Value(position),
       label = Value(label),
       codeJson = Value(codeJson);
  static Insertable<MacroStepRow> custom({
    Expression<String>? id,
    Expression<String>? macroId,
    Expression<int>? position,
    Expression<String>? label,
    Expression<String>? codeJson,
    Expression<int>? delayMsAfter,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (macroId != null) 'macro_id': macroId,
      if (position != null) 'position': position,
      if (label != null) 'label': label,
      if (codeJson != null) 'code_json': codeJson,
      if (delayMsAfter != null) 'delay_ms_after': delayMsAfter,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MacroStepsCompanion copyWith({
    Value<String>? id,
    Value<String>? macroId,
    Value<int>? position,
    Value<String>? label,
    Value<String>? codeJson,
    Value<int>? delayMsAfter,
    Value<int>? rowid,
  }) {
    return MacroStepsCompanion(
      id: id ?? this.id,
      macroId: macroId ?? this.macroId,
      position: position ?? this.position,
      label: label ?? this.label,
      codeJson: codeJson ?? this.codeJson,
      delayMsAfter: delayMsAfter ?? this.delayMsAfter,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (macroId.present) {
      map['macro_id'] = Variable<String>(macroId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (codeJson.present) {
      map['code_json'] = Variable<String>(codeJson.value);
    }
    if (delayMsAfter.present) {
      map['delay_ms_after'] = Variable<int>(delayMsAfter.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MacroStepsCompanion(')
          ..write('id: $id, ')
          ..write('macroId: $macroId, ')
          ..write('position: $position, ')
          ..write('label: $label, ')
          ..write('codeJson: $codeJson, ')
          ..write('delayMsAfter: $delayMsAfter, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SortSettingsTable extends SortSettings
    with TableInfo<$SortSettingsTable, SortSettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SortSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _scopeKeyMeta = const VerificationMeta(
    'scopeKey',
  );
  @override
  late final GeneratedColumn<String> scopeKey = GeneratedColumn<String>(
    'scope_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortModeMeta = const VerificationMeta(
    'sortMode',
  );
  @override
  late final GeneratedColumn<String> sortMode = GeneratedColumn<String>(
    'sort_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('az'),
  );
  static const VerificationMeta _customOrderJsonMeta = const VerificationMeta(
    'customOrderJson',
  );
  @override
  late final GeneratedColumn<String> customOrderJson = GeneratedColumn<String>(
    'custom_order_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  @override
  List<GeneratedColumn> get $columns => [scopeKey, sortMode, customOrderJson];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sort_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SortSettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('scope_key')) {
      context.handle(
        _scopeKeyMeta,
        scopeKey.isAcceptableOrUnknown(data['scope_key']!, _scopeKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeKeyMeta);
    }
    if (data.containsKey('sort_mode')) {
      context.handle(
        _sortModeMeta,
        sortMode.isAcceptableOrUnknown(data['sort_mode']!, _sortModeMeta),
      );
    }
    if (data.containsKey('custom_order_json')) {
      context.handle(
        _customOrderJsonMeta,
        customOrderJson.isAcceptableOrUnknown(
          data['custom_order_json']!,
          _customOrderJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {scopeKey};
  @override
  SortSettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SortSettingRow(
      scopeKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope_key'],
      )!,
      sortMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sort_mode'],
      )!,
      customOrderJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}custom_order_json'],
      )!,
    );
  }

  @override
  $SortSettingsTable createAlias(String alias) {
    return $SortSettingsTable(attachedDatabase, alias);
  }
}

class SortSettingRow extends DataClass implements Insertable<SortSettingRow> {
  final String scopeKey;
  final String sortMode;
  final String customOrderJson;
  const SortSettingRow({
    required this.scopeKey,
    required this.sortMode,
    required this.customOrderJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['scope_key'] = Variable<String>(scopeKey);
    map['sort_mode'] = Variable<String>(sortMode);
    map['custom_order_json'] = Variable<String>(customOrderJson);
    return map;
  }

  SortSettingsCompanion toCompanion(bool nullToAbsent) {
    return SortSettingsCompanion(
      scopeKey: Value(scopeKey),
      sortMode: Value(sortMode),
      customOrderJson: Value(customOrderJson),
    );
  }

  factory SortSettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SortSettingRow(
      scopeKey: serializer.fromJson<String>(json['scopeKey']),
      sortMode: serializer.fromJson<String>(json['sortMode']),
      customOrderJson: serializer.fromJson<String>(json['customOrderJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'scopeKey': serializer.toJson<String>(scopeKey),
      'sortMode': serializer.toJson<String>(sortMode),
      'customOrderJson': serializer.toJson<String>(customOrderJson),
    };
  }

  SortSettingRow copyWith({
    String? scopeKey,
    String? sortMode,
    String? customOrderJson,
  }) => SortSettingRow(
    scopeKey: scopeKey ?? this.scopeKey,
    sortMode: sortMode ?? this.sortMode,
    customOrderJson: customOrderJson ?? this.customOrderJson,
  );
  SortSettingRow copyWithCompanion(SortSettingsCompanion data) {
    return SortSettingRow(
      scopeKey: data.scopeKey.present ? data.scopeKey.value : this.scopeKey,
      sortMode: data.sortMode.present ? data.sortMode.value : this.sortMode,
      customOrderJson: data.customOrderJson.present
          ? data.customOrderJson.value
          : this.customOrderJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SortSettingRow(')
          ..write('scopeKey: $scopeKey, ')
          ..write('sortMode: $sortMode, ')
          ..write('customOrderJson: $customOrderJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(scopeKey, sortMode, customOrderJson);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SortSettingRow &&
          other.scopeKey == this.scopeKey &&
          other.sortMode == this.sortMode &&
          other.customOrderJson == this.customOrderJson);
}

class SortSettingsCompanion extends UpdateCompanion<SortSettingRow> {
  final Value<String> scopeKey;
  final Value<String> sortMode;
  final Value<String> customOrderJson;
  final Value<int> rowid;
  const SortSettingsCompanion({
    this.scopeKey = const Value.absent(),
    this.sortMode = const Value.absent(),
    this.customOrderJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SortSettingsCompanion.insert({
    required String scopeKey,
    this.sortMode = const Value.absent(),
    this.customOrderJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : scopeKey = Value(scopeKey);
  static Insertable<SortSettingRow> custom({
    Expression<String>? scopeKey,
    Expression<String>? sortMode,
    Expression<String>? customOrderJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (scopeKey != null) 'scope_key': scopeKey,
      if (sortMode != null) 'sort_mode': sortMode,
      if (customOrderJson != null) 'custom_order_json': customOrderJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SortSettingsCompanion copyWith({
    Value<String>? scopeKey,
    Value<String>? sortMode,
    Value<String>? customOrderJson,
    Value<int>? rowid,
  }) {
    return SortSettingsCompanion(
      scopeKey: scopeKey ?? this.scopeKey,
      sortMode: sortMode ?? this.sortMode,
      customOrderJson: customOrderJson ?? this.customOrderJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (scopeKey.present) {
      map['scope_key'] = Variable<String>(scopeKey.value);
    }
    if (sortMode.present) {
      map['sort_mode'] = Variable<String>(sortMode.value);
    }
    if (customOrderJson.present) {
      map['custom_order_json'] = Variable<String>(customOrderJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SortSettingsCompanion(')
          ..write('scopeKey: $scopeKey, ')
          ..write('sortMode: $sortMode, ')
          ..write('customOrderJson: $customOrderJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $RoomsTable rooms = $RoomsTable(this);
  late final $RemotesTable remotes = $RemotesTable(this);
  late final $IrKeysTable irKeys = $IrKeysTable(this);
  late final $MacrosTable macros = $MacrosTable(this);
  late final $MacroStepsTable macroSteps = $MacroStepsTable(this);
  late final $SortSettingsTable sortSettings = $SortSettingsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    rooms,
    remotes,
    irKeys,
    macros,
    macroSteps,
    sortSettings,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'rooms',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('remotes', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'remotes',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('ir_keys', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'macros',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('macro_steps', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$RoomsTableCreateCompanionBuilder = RoomsCompanion Function({
  required String id,
  required String name,
  Value<String> iconKey,
  Value<int?> colorValue,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$RoomsTableUpdateCompanionBuilder = RoomsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> iconKey,
  Value<int?> colorValue,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

final class $$RoomsTableReferences
    extends BaseReferences<_$AppDatabase, $RoomsTable, RoomRow> {
  $$RoomsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$RemotesTable, List<RemoteRow>> _remotesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.remotes,
    aliasName: 'rooms__id__remotes__room_id',
  );

  $$RemotesTableProcessedTableManager get remotesRefs {
    final manager = $$RemotesTableTableManager(
      $_db,
      $_db.remotes,
    ).filter((f) => f.roomId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_remotesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$RoomsTableFilterComposer extends Composer<_$AppDatabase, $RoomsTable> {
  $$RoomsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colorValue => $composableBuilder(
    column: $table.colorValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> remotesRefs(
    Expression<bool> Function($$RemotesTableFilterComposer f) f,
  ) {
    final $$RemotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.remotes,
      getReferencedColumn: (t) => t.roomId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RemotesTableFilterComposer(
            $db: $db,
            $table: $db.remotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RoomsTableOrderingComposer
    extends Composer<_$AppDatabase, $RoomsTable> {
  $$RoomsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colorValue => $composableBuilder(
    column: $table.colorValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RoomsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RoomsTable> {
  $$RoomsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<int> get colorValue => $composableBuilder(
    column: $table.colorValue,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> remotesRefs<T extends Object>(
    Expression<T> Function($$RemotesTableAnnotationComposer a) f,
  ) {
    final $$RemotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.remotes,
      getReferencedColumn: (t) => t.roomId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RemotesTableAnnotationComposer(
            $db: $db,
            $table: $db.remotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RoomsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RoomsTable,
          RoomRow,
          $$RoomsTableFilterComposer,
          $$RoomsTableOrderingComposer,
          $$RoomsTableAnnotationComposer,
          $$RoomsTableCreateCompanionBuilder,
          $$RoomsTableUpdateCompanionBuilder,
          (RoomRow, $$RoomsTableReferences),
          RoomRow,
          PrefetchHooks Function({bool remotesRefs})
        > {
  $$RoomsTableTableManager(_$AppDatabase db, $RoomsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RoomsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RoomsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RoomsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<int?> colorValue = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RoomsCompanion(
                id: id,
                name: name,
                iconKey: iconKey,
                colorValue: colorValue,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> iconKey = const Value.absent(),
                Value<int?> colorValue = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => RoomsCompanion.insert(
                id: id,
                name: name,
                iconKey: iconKey,
                colorValue: colorValue,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RoomsTable, RoomRow>(table),
                  $$RoomsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({remotesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (remotesRefs) db.remotes],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (remotesRefs)
                    await $_getPrefetchedDataByColumns<
                      RoomRow,
                      $RoomsTable,
                      RemoteRow,
                      $RemotesTable
                    >(
                      currentTable: table,
                      referencedTable: $$RoomsTableReferences._remotesRefsTable(
                        db,
                      ),
                      managerFromTypedResult: (p0) =>
                          $$RoomsTableReferences(db, table, p0).remotesRefs,
                      currentColumn: 'id',
                      referencedColumn: 'room_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$RoomsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RoomsTable,
      RoomRow,
      $$RoomsTableFilterComposer,
      $$RoomsTableOrderingComposer,
      $$RoomsTableAnnotationComposer,
      $$RoomsTableCreateCompanionBuilder,
      $$RoomsTableUpdateCompanionBuilder,
      (RoomRow, $$RoomsTableReferences),
      RoomRow,
      PrefetchHooks Function({bool remotesRefs})
    >;
typedef $$RemotesTableCreateCompanionBuilder = RemotesCompanion Function({
  required String id,
  required String name,
  Value<String?> roomId,
  Value<String> category,
  Value<String?> brand,
  Value<String?> model,
  Value<String> iconKey,
  Value<bool> isFavorite,
  Value<int> gridColumns,
  Value<double> keySpacing,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> deletedAt,
  Value<String?> popupEntriesJson,
  Value<int> rowid,
});
typedef $$RemotesTableUpdateCompanionBuilder = RemotesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String?> roomId,
  Value<String> category,
  Value<String?> brand,
  Value<String?> model,
  Value<String> iconKey,
  Value<bool> isFavorite,
  Value<int> gridColumns,
  Value<double> keySpacing,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> deletedAt,
  Value<String?> popupEntriesJson,
  Value<int> rowid,
});

final class $$RemotesTableReferences
    extends BaseReferences<_$AppDatabase, $RemotesTable, RemoteRow> {
  $$RemotesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RoomsTable _roomIdTable(_$AppDatabase db) =>
      db.rooms.createAlias('remotes__room_id__rooms__id');

  $$RoomsTableProcessedTableManager? get roomId {
    final $_column = $_itemColumn<String>('room_id');
    if ($_column == null) return null;
    final manager = $$RoomsTableTableManager(
      $_db,
      $_db.rooms,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_roomIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$IrKeysTable, List<IrKeyRow>> _irKeysRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.irKeys,
    aliasName: 'remotes__id__ir_keys__remote_id',
  );

  $$IrKeysTableProcessedTableManager get irKeysRefs {
    final manager = $$IrKeysTableTableManager(
      $_db,
      $_db.irKeys,
    ).filter((f) => f.remoteId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_irKeysRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$RemotesTableFilterComposer
    extends Composer<_$AppDatabase, $RemotesTable> {
  $$RemotesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get brand => $composableBuilder(
    column: $table.brand,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get gridColumns => $composableBuilder(
    column: $table.gridColumns,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get keySpacing => $composableBuilder(
    column: $table.keySpacing,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get popupEntriesJson => $composableBuilder(
    column: $table.popupEntriesJson,
    builder: (column) => ColumnFilters(column),
  );

  $$RoomsTableFilterComposer get roomId {
    final $$RoomsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.roomId,
      referencedTable: $db.rooms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RoomsTableFilterComposer(
            $db: $db,
            $table: $db.rooms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> irKeysRefs(
    Expression<bool> Function($$IrKeysTableFilterComposer f) f,
  ) {
    final $$IrKeysTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.irKeys,
      getReferencedColumn: (t) => t.remoteId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$IrKeysTableFilterComposer(
            $db: $db,
            $table: $db.irKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RemotesTableOrderingComposer
    extends Composer<_$AppDatabase, $RemotesTable> {
  $$RemotesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get brand => $composableBuilder(
    column: $table.brand,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get gridColumns => $composableBuilder(
    column: $table.gridColumns,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get keySpacing => $composableBuilder(
    column: $table.keySpacing,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get popupEntriesJson => $composableBuilder(
    column: $table.popupEntriesJson,
    builder: (column) => ColumnOrderings(column),
  );

  $$RoomsTableOrderingComposer get roomId {
    final $$RoomsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.roomId,
      referencedTable: $db.rooms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RoomsTableOrderingComposer(
            $db: $db,
            $table: $db.rooms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RemotesTableAnnotationComposer
    extends Composer<_$AppDatabase, $RemotesTable> {
  $$RemotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get brand =>
      $composableBuilder(column: $table.brand, builder: (column) => column);

  GeneratedColumn<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => column,
  );

  GeneratedColumn<int> get gridColumns => $composableBuilder(
    column: $table.gridColumns,
    builder: (column) => column,
  );

  GeneratedColumn<double> get keySpacing => $composableBuilder(
    column: $table.keySpacing,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get popupEntriesJson => $composableBuilder(
    column: $table.popupEntriesJson,
    builder: (column) => column,
  );

  $$RoomsTableAnnotationComposer get roomId {
    final $$RoomsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.roomId,
      referencedTable: $db.rooms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RoomsTableAnnotationComposer(
            $db: $db,
            $table: $db.rooms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> irKeysRefs<T extends Object>(
    Expression<T> Function($$IrKeysTableAnnotationComposer a) f,
  ) {
    final $$IrKeysTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.irKeys,
      getReferencedColumn: (t) => t.remoteId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$IrKeysTableAnnotationComposer(
            $db: $db,
            $table: $db.irKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RemotesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RemotesTable,
          RemoteRow,
          $$RemotesTableFilterComposer,
          $$RemotesTableOrderingComposer,
          $$RemotesTableAnnotationComposer,
          $$RemotesTableCreateCompanionBuilder,
          $$RemotesTableUpdateCompanionBuilder,
          (RemoteRow, $$RemotesTableReferences),
          RemoteRow,
          PrefetchHooks Function({bool roomId, bool irKeysRefs})
        > {
  $$RemotesTableTableManager(_$AppDatabase db, $RemotesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RemotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RemotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RemotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> roomId = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String?> brand = const Value.absent(),
                Value<String?> model = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int> gridColumns = const Value.absent(),
                Value<double> keySpacing = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> deletedAt = const Value.absent(),
                Value<String?> popupEntriesJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RemotesCompanion(
                id: id,
                name: name,
                roomId: roomId,
                category: category,
                brand: brand,
                model: model,
                iconKey: iconKey,
                isFavorite: isFavorite,
                gridColumns: gridColumns,
                keySpacing: keySpacing,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                popupEntriesJson: popupEntriesJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> roomId = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String?> brand = const Value.absent(),
                Value<String?> model = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int> gridColumns = const Value.absent(),
                Value<double> keySpacing = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> deletedAt = const Value.absent(),
                Value<String?> popupEntriesJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RemotesCompanion.insert(
                id: id,
                name: name,
                roomId: roomId,
                category: category,
                brand: brand,
                model: model,
                iconKey: iconKey,
                isFavorite: isFavorite,
                gridColumns: gridColumns,
                keySpacing: keySpacing,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                popupEntriesJson: popupEntriesJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RemotesTable, RemoteRow>(table),
                  $$RemotesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({roomId = false, irKeysRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (irKeysRefs) db.irKeys],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (roomId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.roomId,
                        referencedTable: $$RemotesTableReferences._roomIdTable(
                          db,
                        ),
                        referencedColumn: $$RemotesTableReferences
                            ._roomIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (irKeysRefs)
                    await $_getPrefetchedDataByColumns<
                      RemoteRow,
                      $RemotesTable,
                      IrKeyRow,
                      $IrKeysTable
                    >(
                      currentTable: table,
                      referencedTable: $$RemotesTableReferences
                          ._irKeysRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$RemotesTableReferences(db, table, p0).irKeysRefs,
                      currentColumn: 'id',
                      referencedColumn: 'remote_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$RemotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RemotesTable,
      RemoteRow,
      $$RemotesTableFilterComposer,
      $$RemotesTableOrderingComposer,
      $$RemotesTableAnnotationComposer,
      $$RemotesTableCreateCompanionBuilder,
      $$RemotesTableUpdateCompanionBuilder,
      (RemoteRow, $$RemotesTableReferences),
      RemoteRow,
      PrefetchHooks Function({bool roomId, bool irKeysRefs})
    >;
typedef $$IrKeysTableCreateCompanionBuilder = IrKeysCompanion Function({
  required String id,
  required String remoteId,
  required String label,
  Value<String?> iconKey,
  required int position,
  Value<int> gridRow,
  Value<int> gridColumn,
  Value<int> colSpan,
  Value<int> rowSpan,
  Value<int?> colorValue,
  Value<String> buttonShape,
  Value<double?> freeX,
  Value<double?> freeY,
  Value<double?> freeW,
  Value<double?> freeH,
  Value<bool> showLabel,
  required String codeJson,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$IrKeysTableUpdateCompanionBuilder = IrKeysCompanion Function({
  Value<String> id,
  Value<String> remoteId,
  Value<String> label,
  Value<String?> iconKey,
  Value<int> position,
  Value<int> gridRow,
  Value<int> gridColumn,
  Value<int> colSpan,
  Value<int> rowSpan,
  Value<int?> colorValue,
  Value<String> buttonShape,
  Value<double?> freeX,
  Value<double?> freeY,
  Value<double?> freeW,
  Value<double?> freeH,
  Value<bool> showLabel,
  Value<String> codeJson,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

final class $$IrKeysTableReferences
    extends BaseReferences<_$AppDatabase, $IrKeysTable, IrKeyRow> {
  $$IrKeysTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RemotesTable _remoteIdTable(_$AppDatabase db) =>
      db.remotes.createAlias('ir_keys__remote_id__remotes__id');

  $$RemotesTableProcessedTableManager get remoteId {
    final $_column = $_itemColumn<String>('remote_id')!;

    final manager = $$RemotesTableTableManager(
      $_db,
      $_db.remotes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_remoteIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$IrKeysTableFilterComposer
    extends Composer<_$AppDatabase, $IrKeysTable> {
  $$IrKeysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get gridRow => $composableBuilder(
    column: $table.gridRow,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get gridColumn => $composableBuilder(
    column: $table.gridColumn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colSpan => $composableBuilder(
    column: $table.colSpan,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rowSpan => $composableBuilder(
    column: $table.rowSpan,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colorValue => $composableBuilder(
    column: $table.colorValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get buttonShape => $composableBuilder(
    column: $table.buttonShape,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get freeX => $composableBuilder(
    column: $table.freeX,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get freeY => $composableBuilder(
    column: $table.freeY,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get freeW => $composableBuilder(
    column: $table.freeW,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get freeH => $composableBuilder(
    column: $table.freeH,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showLabel => $composableBuilder(
    column: $table.showLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codeJson => $composableBuilder(
    column: $table.codeJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$RemotesTableFilterComposer get remoteId {
    final $$RemotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.remoteId,
      referencedTable: $db.remotes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RemotesTableFilterComposer(
            $db: $db,
            $table: $db.remotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$IrKeysTableOrderingComposer
    extends Composer<_$AppDatabase, $IrKeysTable> {
  $$IrKeysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get gridRow => $composableBuilder(
    column: $table.gridRow,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get gridColumn => $composableBuilder(
    column: $table.gridColumn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colSpan => $composableBuilder(
    column: $table.colSpan,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rowSpan => $composableBuilder(
    column: $table.rowSpan,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colorValue => $composableBuilder(
    column: $table.colorValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get buttonShape => $composableBuilder(
    column: $table.buttonShape,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get freeX => $composableBuilder(
    column: $table.freeX,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get freeY => $composableBuilder(
    column: $table.freeY,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get freeW => $composableBuilder(
    column: $table.freeW,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get freeH => $composableBuilder(
    column: $table.freeH,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showLabel => $composableBuilder(
    column: $table.showLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codeJson => $composableBuilder(
    column: $table.codeJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$RemotesTableOrderingComposer get remoteId {
    final $$RemotesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.remoteId,
      referencedTable: $db.remotes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RemotesTableOrderingComposer(
            $db: $db,
            $table: $db.remotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$IrKeysTableAnnotationComposer
    extends Composer<_$AppDatabase, $IrKeysTable> {
  $$IrKeysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<int> get gridRow =>
      $composableBuilder(column: $table.gridRow, builder: (column) => column);

  GeneratedColumn<int> get gridColumn => $composableBuilder(
    column: $table.gridColumn,
    builder: (column) => column,
  );

  GeneratedColumn<int> get colSpan =>
      $composableBuilder(column: $table.colSpan, builder: (column) => column);

  GeneratedColumn<int> get rowSpan =>
      $composableBuilder(column: $table.rowSpan, builder: (column) => column);

  GeneratedColumn<int> get colorValue => $composableBuilder(
    column: $table.colorValue,
    builder: (column) => column,
  );

  GeneratedColumn<String> get buttonShape => $composableBuilder(
    column: $table.buttonShape,
    builder: (column) => column,
  );

  GeneratedColumn<double> get freeX =>
      $composableBuilder(column: $table.freeX, builder: (column) => column);

  GeneratedColumn<double> get freeY =>
      $composableBuilder(column: $table.freeY, builder: (column) => column);

  GeneratedColumn<double> get freeW =>
      $composableBuilder(column: $table.freeW, builder: (column) => column);

  GeneratedColumn<double> get freeH =>
      $composableBuilder(column: $table.freeH, builder: (column) => column);

  GeneratedColumn<bool> get showLabel =>
      $composableBuilder(column: $table.showLabel, builder: (column) => column);

  GeneratedColumn<String> get codeJson =>
      $composableBuilder(column: $table.codeJson, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$RemotesTableAnnotationComposer get remoteId {
    final $$RemotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.remoteId,
      referencedTable: $db.remotes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RemotesTableAnnotationComposer(
            $db: $db,
            $table: $db.remotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$IrKeysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $IrKeysTable,
          IrKeyRow,
          $$IrKeysTableFilterComposer,
          $$IrKeysTableOrderingComposer,
          $$IrKeysTableAnnotationComposer,
          $$IrKeysTableCreateCompanionBuilder,
          $$IrKeysTableUpdateCompanionBuilder,
          (IrKeyRow, $$IrKeysTableReferences),
          IrKeyRow,
          PrefetchHooks Function({bool remoteId})
        > {
  $$IrKeysTableTableManager(_$AppDatabase db, $IrKeysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$IrKeysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$IrKeysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$IrKeysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> remoteId = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<String?> iconKey = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> gridRow = const Value.absent(),
                Value<int> gridColumn = const Value.absent(),
                Value<int> colSpan = const Value.absent(),
                Value<int> rowSpan = const Value.absent(),
                Value<int?> colorValue = const Value.absent(),
                Value<String> buttonShape = const Value.absent(),
                Value<double?> freeX = const Value.absent(),
                Value<double?> freeY = const Value.absent(),
                Value<double?> freeW = const Value.absent(),
                Value<double?> freeH = const Value.absent(),
                Value<bool> showLabel = const Value.absent(),
                Value<String> codeJson = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => IrKeysCompanion(
                id: id,
                remoteId: remoteId,
                label: label,
                iconKey: iconKey,
                position: position,
                gridRow: gridRow,
                gridColumn: gridColumn,
                colSpan: colSpan,
                rowSpan: rowSpan,
                colorValue: colorValue,
                buttonShape: buttonShape,
                freeX: freeX,
                freeY: freeY,
                freeW: freeW,
                freeH: freeH,
                showLabel: showLabel,
                codeJson: codeJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String remoteId,
                required String label,
                Value<String?> iconKey = const Value.absent(),
                required int position,
                Value<int> gridRow = const Value.absent(),
                Value<int> gridColumn = const Value.absent(),
                Value<int> colSpan = const Value.absent(),
                Value<int> rowSpan = const Value.absent(),
                Value<int?> colorValue = const Value.absent(),
                Value<String> buttonShape = const Value.absent(),
                Value<double?> freeX = const Value.absent(),
                Value<double?> freeY = const Value.absent(),
                Value<double?> freeW = const Value.absent(),
                Value<double?> freeH = const Value.absent(),
                Value<bool> showLabel = const Value.absent(),
                required String codeJson,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => IrKeysCompanion.insert(
                id: id,
                remoteId: remoteId,
                label: label,
                iconKey: iconKey,
                position: position,
                gridRow: gridRow,
                gridColumn: gridColumn,
                colSpan: colSpan,
                rowSpan: rowSpan,
                colorValue: colorValue,
                buttonShape: buttonShape,
                freeX: freeX,
                freeY: freeY,
                freeW: freeW,
                freeH: freeH,
                showLabel: showLabel,
                codeJson: codeJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$IrKeysTable, IrKeyRow>(table),
                  $$IrKeysTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({remoteId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (remoteId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.remoteId,
                        referencedTable: $$IrKeysTableReferences._remoteIdTable(
                          db,
                        ),
                        referencedColumn: $$IrKeysTableReferences
                            ._remoteIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$IrKeysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $IrKeysTable,
      IrKeyRow,
      $$IrKeysTableFilterComposer,
      $$IrKeysTableOrderingComposer,
      $$IrKeysTableAnnotationComposer,
      $$IrKeysTableCreateCompanionBuilder,
      $$IrKeysTableUpdateCompanionBuilder,
      (IrKeyRow, $$IrKeysTableReferences),
      IrKeyRow,
      PrefetchHooks Function({bool remoteId})
    >;
typedef $$MacrosTableCreateCompanionBuilder = MacrosCompanion Function({
  required String id,
  required String name,
  Value<String> iconKey,
  Value<String?> description,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$MacrosTableUpdateCompanionBuilder = MacrosCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> iconKey,
  Value<String?> description,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

final class $$MacrosTableReferences
    extends BaseReferences<_$AppDatabase, $MacrosTable, MacroRow> {
  $$MacrosTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$MacroStepsTable, List<MacroStepRow>>
  _macroStepsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.macroSteps,
    aliasName: 'macros__id__macro_steps__macro_id',
  );

  $$MacroStepsTableProcessedTableManager get macroStepsRefs {
    final manager = $$MacroStepsTableTableManager(
      $_db,
      $_db.macroSteps,
    ).filter((f) => f.macroId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_macroStepsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MacrosTableFilterComposer
    extends Composer<_$AppDatabase, $MacrosTable> {
  $$MacrosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> macroStepsRefs(
    Expression<bool> Function($$MacroStepsTableFilterComposer f) f,
  ) {
    final $$MacroStepsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.macroSteps,
      getReferencedColumn: (t) => t.macroId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MacroStepsTableFilterComposer(
            $db: $db,
            $table: $db.macroSteps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MacrosTableOrderingComposer
    extends Composer<_$AppDatabase, $MacrosTable> {
  $$MacrosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MacrosTableAnnotationComposer
    extends Composer<_$AppDatabase, $MacrosTable> {
  $$MacrosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> macroStepsRefs<T extends Object>(
    Expression<T> Function($$MacroStepsTableAnnotationComposer a) f,
  ) {
    final $$MacroStepsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.macroSteps,
      getReferencedColumn: (t) => t.macroId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MacroStepsTableAnnotationComposer(
            $db: $db,
            $table: $db.macroSteps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MacrosTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MacrosTable,
          MacroRow,
          $$MacrosTableFilterComposer,
          $$MacrosTableOrderingComposer,
          $$MacrosTableAnnotationComposer,
          $$MacrosTableCreateCompanionBuilder,
          $$MacrosTableUpdateCompanionBuilder,
          (MacroRow, $$MacrosTableReferences),
          MacroRow,
          PrefetchHooks Function({bool macroStepsRefs})
        > {
  $$MacrosTableTableManager(_$AppDatabase db, $MacrosTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MacrosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MacrosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MacrosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MacrosCompanion(
                id: id,
                name: name,
                iconKey: iconKey,
                description: description,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> iconKey = const Value.absent(),
                Value<String?> description = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => MacrosCompanion.insert(
                id: id,
                name: name,
                iconKey: iconKey,
                description: description,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MacrosTable, MacroRow>(table),
                  $$MacrosTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({macroStepsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (macroStepsRefs) db.macroSteps],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (macroStepsRefs)
                    await $_getPrefetchedDataByColumns<
                      MacroRow,
                      $MacrosTable,
                      MacroStepRow,
                      $MacroStepsTable
                    >(
                      currentTable: table,
                      referencedTable: $$MacrosTableReferences
                          ._macroStepsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$MacrosTableReferences(db, table, p0).macroStepsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'macro_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$MacrosTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MacrosTable,
      MacroRow,
      $$MacrosTableFilterComposer,
      $$MacrosTableOrderingComposer,
      $$MacrosTableAnnotationComposer,
      $$MacrosTableCreateCompanionBuilder,
      $$MacrosTableUpdateCompanionBuilder,
      (MacroRow, $$MacrosTableReferences),
      MacroRow,
      PrefetchHooks Function({bool macroStepsRefs})
    >;
typedef $$MacroStepsTableCreateCompanionBuilder = MacroStepsCompanion Function({
  required String id,
  required String macroId,
  required int position,
  required String label,
  required String codeJson,
  Value<int> delayMsAfter,
  Value<int> rowid,
});
typedef $$MacroStepsTableUpdateCompanionBuilder = MacroStepsCompanion Function({
  Value<String> id,
  Value<String> macroId,
  Value<int> position,
  Value<String> label,
  Value<String> codeJson,
  Value<int> delayMsAfter,
  Value<int> rowid,
});

final class $$MacroStepsTableReferences
    extends BaseReferences<_$AppDatabase, $MacroStepsTable, MacroStepRow> {
  $$MacroStepsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MacrosTable _macroIdTable(_$AppDatabase db) =>
      db.macros.createAlias('macro_steps__macro_id__macros__id');

  $$MacrosTableProcessedTableManager get macroId {
    final $_column = $_itemColumn<String>('macro_id')!;

    final manager = $$MacrosTableTableManager(
      $_db,
      $_db.macros,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_macroIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MacroStepsTableFilterComposer
    extends Composer<_$AppDatabase, $MacroStepsTable> {
  $$MacroStepsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codeJson => $composableBuilder(
    column: $table.codeJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get delayMsAfter => $composableBuilder(
    column: $table.delayMsAfter,
    builder: (column) => ColumnFilters(column),
  );

  $$MacrosTableFilterComposer get macroId {
    final $$MacrosTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.macroId,
      referencedTable: $db.macros,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MacrosTableFilterComposer(
            $db: $db,
            $table: $db.macros,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MacroStepsTableOrderingComposer
    extends Composer<_$AppDatabase, $MacroStepsTable> {
  $$MacroStepsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codeJson => $composableBuilder(
    column: $table.codeJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get delayMsAfter => $composableBuilder(
    column: $table.delayMsAfter,
    builder: (column) => ColumnOrderings(column),
  );

  $$MacrosTableOrderingComposer get macroId {
    final $$MacrosTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.macroId,
      referencedTable: $db.macros,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MacrosTableOrderingComposer(
            $db: $db,
            $table: $db.macros,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MacroStepsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MacroStepsTable> {
  $$MacroStepsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<String> get codeJson =>
      $composableBuilder(column: $table.codeJson, builder: (column) => column);

  GeneratedColumn<int> get delayMsAfter => $composableBuilder(
    column: $table.delayMsAfter,
    builder: (column) => column,
  );

  $$MacrosTableAnnotationComposer get macroId {
    final $$MacrosTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.macroId,
      referencedTable: $db.macros,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MacrosTableAnnotationComposer(
            $db: $db,
            $table: $db.macros,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MacroStepsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MacroStepsTable,
          MacroStepRow,
          $$MacroStepsTableFilterComposer,
          $$MacroStepsTableOrderingComposer,
          $$MacroStepsTableAnnotationComposer,
          $$MacroStepsTableCreateCompanionBuilder,
          $$MacroStepsTableUpdateCompanionBuilder,
          (MacroStepRow, $$MacroStepsTableReferences),
          MacroStepRow,
          PrefetchHooks Function({bool macroId})
        > {
  $$MacroStepsTableTableManager(_$AppDatabase db, $MacroStepsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MacroStepsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MacroStepsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MacroStepsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> macroId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<String> codeJson = const Value.absent(),
                Value<int> delayMsAfter = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MacroStepsCompanion(
                id: id,
                macroId: macroId,
                position: position,
                label: label,
                codeJson: codeJson,
                delayMsAfter: delayMsAfter,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String macroId,
                required int position,
                required String label,
                required String codeJson,
                Value<int> delayMsAfter = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MacroStepsCompanion.insert(
                id: id,
                macroId: macroId,
                position: position,
                label: label,
                codeJson: codeJson,
                delayMsAfter: delayMsAfter,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MacroStepsTable, MacroStepRow>(table),
                  $$MacroStepsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({macroId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (macroId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.macroId,
                        referencedTable: $$MacroStepsTableReferences
                            ._macroIdTable(db),
                        referencedColumn: $$MacroStepsTableReferences
                            ._macroIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MacroStepsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MacroStepsTable,
      MacroStepRow,
      $$MacroStepsTableFilterComposer,
      $$MacroStepsTableOrderingComposer,
      $$MacroStepsTableAnnotationComposer,
      $$MacroStepsTableCreateCompanionBuilder,
      $$MacroStepsTableUpdateCompanionBuilder,
      (MacroStepRow, $$MacroStepsTableReferences),
      MacroStepRow,
      PrefetchHooks Function({bool macroId})
    >;
typedef $$SortSettingsTableCreateCompanionBuilder =
    SortSettingsCompanion Function({
      required String scopeKey,
      Value<String> sortMode,
      Value<String> customOrderJson,
      Value<int> rowid,
    });
typedef $$SortSettingsTableUpdateCompanionBuilder =
    SortSettingsCompanion Function({
      Value<String> scopeKey,
      Value<String> sortMode,
      Value<String> customOrderJson,
      Value<int> rowid,
    });

class $$SortSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $SortSettingsTable> {
  $$SortSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get scopeKey => $composableBuilder(
    column: $table.scopeKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sortMode => $composableBuilder(
    column: $table.sortMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get customOrderJson => $composableBuilder(
    column: $table.customOrderJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SortSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SortSettingsTable> {
  $$SortSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get scopeKey => $composableBuilder(
    column: $table.scopeKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sortMode => $composableBuilder(
    column: $table.sortMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get customOrderJson => $composableBuilder(
    column: $table.customOrderJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SortSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SortSettingsTable> {
  $$SortSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get scopeKey =>
      $composableBuilder(column: $table.scopeKey, builder: (column) => column);

  GeneratedColumn<String> get sortMode =>
      $composableBuilder(column: $table.sortMode, builder: (column) => column);

  GeneratedColumn<String> get customOrderJson => $composableBuilder(
    column: $table.customOrderJson,
    builder: (column) => column,
  );
}

class $$SortSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SortSettingsTable,
          SortSettingRow,
          $$SortSettingsTableFilterComposer,
          $$SortSettingsTableOrderingComposer,
          $$SortSettingsTableAnnotationComposer,
          $$SortSettingsTableCreateCompanionBuilder,
          $$SortSettingsTableUpdateCompanionBuilder,
          (
            SortSettingRow,
            BaseReferences<_$AppDatabase, $SortSettingsTable, SortSettingRow>,
          ),
          SortSettingRow,
          PrefetchHooks Function()
        > {
  $$SortSettingsTableTableManager(_$AppDatabase db, $SortSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SortSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SortSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SortSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> scopeKey = const Value.absent(),
                Value<String> sortMode = const Value.absent(),
                Value<String> customOrderJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SortSettingsCompanion(
                scopeKey: scopeKey,
                sortMode: sortMode,
                customOrderJson: customOrderJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String scopeKey,
                Value<String> sortMode = const Value.absent(),
                Value<String> customOrderJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SortSettingsCompanion.insert(
                scopeKey: scopeKey,
                sortMode: sortMode,
                customOrderJson: customOrderJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SortSettingsTable, SortSettingRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SortSettingsTable,
                    SortSettingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SortSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SortSettingsTable,
      SortSettingRow,
      $$SortSettingsTableFilterComposer,
      $$SortSettingsTableOrderingComposer,
      $$SortSettingsTableAnnotationComposer,
      $$SortSettingsTableCreateCompanionBuilder,
      $$SortSettingsTableUpdateCompanionBuilder,
      (
        SortSettingRow,
        BaseReferences<_$AppDatabase, $SortSettingsTable, SortSettingRow>,
      ),
      SortSettingRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$RoomsTableTableManager get rooms =>
      $$RoomsTableTableManager(_db, _db.rooms);
  $$RemotesTableTableManager get remotes =>
      $$RemotesTableTableManager(_db, _db.remotes);
  $$IrKeysTableTableManager get irKeys =>
      $$IrKeysTableTableManager(_db, _db.irKeys);
  $$MacrosTableTableManager get macros =>
      $$MacrosTableTableManager(_db, _db.macros);
  $$MacroStepsTableTableManager get macroSteps =>
      $$MacroStepsTableTableManager(_db, _db.macroSteps);
  $$SortSettingsTableTableManager get sortSettings =>
      $$SortSettingsTableTableManager(_db, _db.sortSettings);
}
