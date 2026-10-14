// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'document_database.dart';

// ignore_for_file: type=lint
class $DocumentEntriesTable extends DocumentEntries
    with TableInfo<$DocumentEntriesTable, DocumentEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DocumentEntriesTable(this.attachedDatabase, [this._alias]);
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
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _locationKindMeta = const VerificationMeta(
    'locationKind',
  );
  @override
  late final GeneratedColumn<String> locationKind = GeneratedColumn<String>(
    'location_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _locationValueMeta = const VerificationMeta(
    'locationValue',
  );
  @override
  late final GeneratedColumn<String> locationValue = GeneratedColumn<String>(
    'location_value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _persistedGrantMeta = const VerificationMeta(
    'persistedGrant',
  );
  @override
  late final GeneratedColumn<String> persistedGrant = GeneratedColumn<String>(
    'persisted_grant',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modifiedAtMeta = const VerificationMeta(
    'modifiedAt',
  );
  @override
  late final GeneratedColumn<DateTime> modifiedAt = GeneratedColumn<DateTime>(
    'modified_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastOpenedAtMeta = const VerificationMeta(
    'lastOpenedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastOpenedAt = GeneratedColumn<DateTime>(
    'last_opened_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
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
  static const VerificationMeta _folderIdMeta = const VerificationMeta(
    'folderId',
  );
  @override
  late final GeneratedColumn<String> folderId = GeneratedColumn<String>(
    'folder_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    type,
    locationKind,
    locationValue,
    persistedGrant,
    sizeBytes,
    modifiedAt,
    lastOpenedAt,
    isFavorite,
    folderId,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'document_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<DocumentEntry> instance, {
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
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('location_kind')) {
      context.handle(
        _locationKindMeta,
        locationKind.isAcceptableOrUnknown(
          data['location_kind']!,
          _locationKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_locationKindMeta);
    }
    if (data.containsKey('location_value')) {
      context.handle(
        _locationValueMeta,
        locationValue.isAcceptableOrUnknown(
          data['location_value']!,
          _locationValueMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_locationValueMeta);
    }
    if (data.containsKey('persisted_grant')) {
      context.handle(
        _persistedGrantMeta,
        persistedGrant.isAcceptableOrUnknown(
          data['persisted_grant']!,
          _persistedGrantMeta,
        ),
      );
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeBytesMeta);
    }
    if (data.containsKey('modified_at')) {
      context.handle(
        _modifiedAtMeta,
        modifiedAt.isAcceptableOrUnknown(data['modified_at']!, _modifiedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_modifiedAtMeta);
    }
    if (data.containsKey('last_opened_at')) {
      context.handle(
        _lastOpenedAtMeta,
        lastOpenedAt.isAcceptableOrUnknown(
          data['last_opened_at']!,
          _lastOpenedAtMeta,
        ),
      );
    }
    if (data.containsKey('is_favorite')) {
      context.handle(
        _isFavoriteMeta,
        isFavorite.isAcceptableOrUnknown(data['is_favorite']!, _isFavoriteMeta),
      );
    }
    if (data.containsKey('folder_id')) {
      context.handle(
        _folderIdMeta,
        folderId.isAcceptableOrUnknown(data['folder_id']!, _folderIdMeta),
      );
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DocumentEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DocumentEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      locationKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location_kind'],
      )!,
      locationValue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location_value'],
      )!,
      persistedGrant: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}persisted_grant'],
      ),
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      )!,
      modifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}modified_at'],
      )!,
      lastOpenedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_opened_at'],
      ),
      isFavorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_favorite'],
      )!,
      folderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}folder_id'],
      ),
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $DocumentEntriesTable createAlias(String alias) {
    return $DocumentEntriesTable(attachedDatabase, alias);
  }
}

class DocumentEntry extends DataClass implements Insertable<DocumentEntry> {
  final String id;
  final String name;
  final String type;
  final String locationKind;
  final String locationValue;
  final String? persistedGrant;
  final int sizeBytes;
  final DateTime modifiedAt;
  final DateTime? lastOpenedAt;
  final bool isFavorite;
  final String? folderId;
  final DateTime? deletedAt;
  const DocumentEntry({
    required this.id,
    required this.name,
    required this.type,
    required this.locationKind,
    required this.locationValue,
    this.persistedGrant,
    required this.sizeBytes,
    required this.modifiedAt,
    this.lastOpenedAt,
    required this.isFavorite,
    this.folderId,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['type'] = Variable<String>(type);
    map['location_kind'] = Variable<String>(locationKind);
    map['location_value'] = Variable<String>(locationValue);
    if (!nullToAbsent || persistedGrant != null) {
      map['persisted_grant'] = Variable<String>(persistedGrant);
    }
    map['size_bytes'] = Variable<int>(sizeBytes);
    map['modified_at'] = Variable<DateTime>(modifiedAt);
    if (!nullToAbsent || lastOpenedAt != null) {
      map['last_opened_at'] = Variable<DateTime>(lastOpenedAt);
    }
    map['is_favorite'] = Variable<bool>(isFavorite);
    if (!nullToAbsent || folderId != null) {
      map['folder_id'] = Variable<String>(folderId);
    }
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<DateTime>(deletedAt);
    }
    return map;
  }

  DocumentEntriesCompanion toCompanion(bool nullToAbsent) {
    return DocumentEntriesCompanion(
      id: Value(id),
      name: Value(name),
      type: Value(type),
      locationKind: Value(locationKind),
      locationValue: Value(locationValue),
      persistedGrant: persistedGrant == null && nullToAbsent
          ? const Value.absent()
          : Value(persistedGrant),
      sizeBytes: Value(sizeBytes),
      modifiedAt: Value(modifiedAt),
      lastOpenedAt: lastOpenedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastOpenedAt),
      isFavorite: Value(isFavorite),
      folderId: folderId == null && nullToAbsent
          ? const Value.absent()
          : Value(folderId),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory DocumentEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DocumentEntry(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      type: serializer.fromJson<String>(json['type']),
      locationKind: serializer.fromJson<String>(json['locationKind']),
      locationValue: serializer.fromJson<String>(json['locationValue']),
      persistedGrant: serializer.fromJson<String?>(json['persistedGrant']),
      sizeBytes: serializer.fromJson<int>(json['sizeBytes']),
      modifiedAt: serializer.fromJson<DateTime>(json['modifiedAt']),
      lastOpenedAt: serializer.fromJson<DateTime?>(json['lastOpenedAt']),
      isFavorite: serializer.fromJson<bool>(json['isFavorite']),
      folderId: serializer.fromJson<String?>(json['folderId']),
      deletedAt: serializer.fromJson<DateTime?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'type': serializer.toJson<String>(type),
      'locationKind': serializer.toJson<String>(locationKind),
      'locationValue': serializer.toJson<String>(locationValue),
      'persistedGrant': serializer.toJson<String?>(persistedGrant),
      'sizeBytes': serializer.toJson<int>(sizeBytes),
      'modifiedAt': serializer.toJson<DateTime>(modifiedAt),
      'lastOpenedAt': serializer.toJson<DateTime?>(lastOpenedAt),
      'isFavorite': serializer.toJson<bool>(isFavorite),
      'folderId': serializer.toJson<String?>(folderId),
      'deletedAt': serializer.toJson<DateTime?>(deletedAt),
    };
  }

  DocumentEntry copyWith({
    String? id,
    String? name,
    String? type,
    String? locationKind,
    String? locationValue,
    Value<String?> persistedGrant = const Value.absent(),
    int? sizeBytes,
    DateTime? modifiedAt,
    Value<DateTime?> lastOpenedAt = const Value.absent(),
    bool? isFavorite,
    Value<String?> folderId = const Value.absent(),
    Value<DateTime?> deletedAt = const Value.absent(),
  }) => DocumentEntry(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    locationKind: locationKind ?? this.locationKind,
    locationValue: locationValue ?? this.locationValue,
    persistedGrant: persistedGrant.present
        ? persistedGrant.value
        : this.persistedGrant,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    modifiedAt: modifiedAt ?? this.modifiedAt,
    lastOpenedAt: lastOpenedAt.present ? lastOpenedAt.value : this.lastOpenedAt,
    isFavorite: isFavorite ?? this.isFavorite,
    folderId: folderId.present ? folderId.value : this.folderId,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  DocumentEntry copyWithCompanion(DocumentEntriesCompanion data) {
    return DocumentEntry(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      type: data.type.present ? data.type.value : this.type,
      locationKind: data.locationKind.present
          ? data.locationKind.value
          : this.locationKind,
      locationValue: data.locationValue.present
          ? data.locationValue.value
          : this.locationValue,
      persistedGrant: data.persistedGrant.present
          ? data.persistedGrant.value
          : this.persistedGrant,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      modifiedAt: data.modifiedAt.present
          ? data.modifiedAt.value
          : this.modifiedAt,
      lastOpenedAt: data.lastOpenedAt.present
          ? data.lastOpenedAt.value
          : this.lastOpenedAt,
      isFavorite: data.isFavorite.present
          ? data.isFavorite.value
          : this.isFavorite,
      folderId: data.folderId.present ? data.folderId.value : this.folderId,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DocumentEntry(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('locationKind: $locationKind, ')
          ..write('locationValue: $locationValue, ')
          ..write('persistedGrant: $persistedGrant, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('modifiedAt: $modifiedAt, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('folderId: $folderId, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    locationKind,
    locationValue,
    persistedGrant,
    sizeBytes,
    modifiedAt,
    lastOpenedAt,
    isFavorite,
    folderId,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DocumentEntry &&
          other.id == this.id &&
          other.name == this.name &&
          other.type == this.type &&
          other.locationKind == this.locationKind &&
          other.locationValue == this.locationValue &&
          other.persistedGrant == this.persistedGrant &&
          other.sizeBytes == this.sizeBytes &&
          other.modifiedAt == this.modifiedAt &&
          other.lastOpenedAt == this.lastOpenedAt &&
          other.isFavorite == this.isFavorite &&
          other.folderId == this.folderId &&
          other.deletedAt == this.deletedAt);
}

class DocumentEntriesCompanion extends UpdateCompanion<DocumentEntry> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> type;
  final Value<String> locationKind;
  final Value<String> locationValue;
  final Value<String?> persistedGrant;
  final Value<int> sizeBytes;
  final Value<DateTime> modifiedAt;
  final Value<DateTime?> lastOpenedAt;
  final Value<bool> isFavorite;
  final Value<String?> folderId;
  final Value<DateTime?> deletedAt;
  final Value<int> rowid;
  const DocumentEntriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.type = const Value.absent(),
    this.locationKind = const Value.absent(),
    this.locationValue = const Value.absent(),
    this.persistedGrant = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.modifiedAt = const Value.absent(),
    this.lastOpenedAt = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.folderId = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DocumentEntriesCompanion.insert({
    required String id,
    required String name,
    required String type,
    required String locationKind,
    required String locationValue,
    this.persistedGrant = const Value.absent(),
    required int sizeBytes,
    required DateTime modifiedAt,
    this.lastOpenedAt = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.folderId = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       type = Value(type),
       locationKind = Value(locationKind),
       locationValue = Value(locationValue),
       sizeBytes = Value(sizeBytes),
       modifiedAt = Value(modifiedAt);
  static Insertable<DocumentEntry> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? type,
    Expression<String>? locationKind,
    Expression<String>? locationValue,
    Expression<String>? persistedGrant,
    Expression<int>? sizeBytes,
    Expression<DateTime>? modifiedAt,
    Expression<DateTime>? lastOpenedAt,
    Expression<bool>? isFavorite,
    Expression<String>? folderId,
    Expression<DateTime>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (locationKind != null) 'location_kind': locationKind,
      if (locationValue != null) 'location_value': locationValue,
      if (persistedGrant != null) 'persisted_grant': persistedGrant,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (modifiedAt != null) 'modified_at': modifiedAt,
      if (lastOpenedAt != null) 'last_opened_at': lastOpenedAt,
      if (isFavorite != null) 'is_favorite': isFavorite,
      if (folderId != null) 'folder_id': folderId,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DocumentEntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? type,
    Value<String>? locationKind,
    Value<String>? locationValue,
    Value<String?>? persistedGrant,
    Value<int>? sizeBytes,
    Value<DateTime>? modifiedAt,
    Value<DateTime?>? lastOpenedAt,
    Value<bool>? isFavorite,
    Value<String?>? folderId,
    Value<DateTime?>? deletedAt,
    Value<int>? rowid,
  }) {
    return DocumentEntriesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      locationKind: locationKind ?? this.locationKind,
      locationValue: locationValue ?? this.locationValue,
      persistedGrant: persistedGrant ?? this.persistedGrant,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      isFavorite: isFavorite ?? this.isFavorite,
      folderId: folderId ?? this.folderId,
      deletedAt: deletedAt ?? this.deletedAt,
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
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (locationKind.present) {
      map['location_kind'] = Variable<String>(locationKind.value);
    }
    if (locationValue.present) {
      map['location_value'] = Variable<String>(locationValue.value);
    }
    if (persistedGrant.present) {
      map['persisted_grant'] = Variable<String>(persistedGrant.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (modifiedAt.present) {
      map['modified_at'] = Variable<DateTime>(modifiedAt.value);
    }
    if (lastOpenedAt.present) {
      map['last_opened_at'] = Variable<DateTime>(lastOpenedAt.value);
    }
    if (isFavorite.present) {
      map['is_favorite'] = Variable<bool>(isFavorite.value);
    }
    if (folderId.present) {
      map['folder_id'] = Variable<String>(folderId.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<DateTime>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DocumentEntriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('locationKind: $locationKind, ')
          ..write('locationValue: $locationValue, ')
          ..write('persistedGrant: $persistedGrant, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('modifiedAt: $modifiedAt, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('folderId: $folderId, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$DocumentAppDatabase extends GeneratedDatabase {
  _$DocumentAppDatabase(QueryExecutor e) : super(e);
  $DocumentAppDatabaseManager get managers => $DocumentAppDatabaseManager(this);
  late final $DocumentEntriesTable documentEntries = $DocumentEntriesTable(
    this,
  );
  late final Index documentEntriesNameIdx = Index(
    'document_entries_name_idx',
    'CREATE INDEX document_entries_name_idx ON document_entries (name)',
  );
  late final Index documentEntriesTypeIdx = Index(
    'document_entries_type_idx',
    'CREATE INDEX document_entries_type_idx ON document_entries (type)',
  );
  late final Index documentEntriesFavoriteIdx = Index(
    'document_entries_favorite_idx',
    'CREATE INDEX document_entries_favorite_idx ON document_entries (is_favorite)',
  );
  late final Index documentEntriesFolderIdx = Index(
    'document_entries_folder_idx',
    'CREATE INDEX document_entries_folder_idx ON document_entries (folder_id)',
  );
  late final Index documentEntriesDeletedIdx = Index(
    'document_entries_deleted_idx',
    'CREATE INDEX document_entries_deleted_idx ON document_entries (deleted_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    documentEntries,
    documentEntriesNameIdx,
    documentEntriesTypeIdx,
    documentEntriesFavoriteIdx,
    documentEntriesFolderIdx,
    documentEntriesDeletedIdx,
  ];
}

typedef $$DocumentEntriesTableCreateCompanionBuilder =
    DocumentEntriesCompanion Function({
      required String id,
      required String name,
      required String type,
      required String locationKind,
      required String locationValue,
      Value<String?> persistedGrant,
      required int sizeBytes,
      required DateTime modifiedAt,
      Value<DateTime?> lastOpenedAt,
      Value<bool> isFavorite,
      Value<String?> folderId,
      Value<DateTime?> deletedAt,
      Value<int> rowid,
    });
typedef $$DocumentEntriesTableUpdateCompanionBuilder =
    DocumentEntriesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> type,
      Value<String> locationKind,
      Value<String> locationValue,
      Value<String?> persistedGrant,
      Value<int> sizeBytes,
      Value<DateTime> modifiedAt,
      Value<DateTime?> lastOpenedAt,
      Value<bool> isFavorite,
      Value<String?> folderId,
      Value<DateTime?> deletedAt,
      Value<int> rowid,
    });

class $$DocumentEntriesTableFilterComposer
    extends Composer<_$DocumentAppDatabase, $DocumentEntriesTable> {
  $$DocumentEntriesTableFilterComposer({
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

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locationKind => $composableBuilder(
    column: $table.locationKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locationValue => $composableBuilder(
    column: $table.locationValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get persistedGrant => $composableBuilder(
    column: $table.persistedGrant,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get folderId => $composableBuilder(
    column: $table.folderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DocumentEntriesTableOrderingComposer
    extends Composer<_$DocumentAppDatabase, $DocumentEntriesTable> {
  $$DocumentEntriesTableOrderingComposer({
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

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locationKind => $composableBuilder(
    column: $table.locationKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locationValue => $composableBuilder(
    column: $table.locationValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get persistedGrant => $composableBuilder(
    column: $table.persistedGrant,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get folderId => $composableBuilder(
    column: $table.folderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DocumentEntriesTableAnnotationComposer
    extends Composer<_$DocumentAppDatabase, $DocumentEntriesTable> {
  $$DocumentEntriesTableAnnotationComposer({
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

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get locationKind => $composableBuilder(
    column: $table.locationKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get locationValue => $composableBuilder(
    column: $table.locationValue,
    builder: (column) => column,
  );

  GeneratedColumn<String> get persistedGrant => $composableBuilder(
    column: $table.persistedGrant,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<DateTime> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => column,
  );

  GeneratedColumn<String> get folderId =>
      $composableBuilder(column: $table.folderId, builder: (column) => column);

  GeneratedColumn<DateTime> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$DocumentEntriesTableTableManager
    extends
        RootTableManager<
          _$DocumentAppDatabase,
          $DocumentEntriesTable,
          DocumentEntry,
          $$DocumentEntriesTableFilterComposer,
          $$DocumentEntriesTableOrderingComposer,
          $$DocumentEntriesTableAnnotationComposer,
          $$DocumentEntriesTableCreateCompanionBuilder,
          $$DocumentEntriesTableUpdateCompanionBuilder,
          (
            DocumentEntry,
            BaseReferences<
              _$DocumentAppDatabase,
              $DocumentEntriesTable,
              DocumentEntry
            >,
          ),
          DocumentEntry,
          PrefetchHooks Function()
        > {
  $$DocumentEntriesTableTableManager(
    _$DocumentAppDatabase db,
    $DocumentEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DocumentEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DocumentEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DocumentEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> locationKind = const Value.absent(),
                Value<String> locationValue = const Value.absent(),
                Value<String?> persistedGrant = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<DateTime> modifiedAt = const Value.absent(),
                Value<DateTime?> lastOpenedAt = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<String?> folderId = const Value.absent(),
                Value<DateTime?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DocumentEntriesCompanion(
                id: id,
                name: name,
                type: type,
                locationKind: locationKind,
                locationValue: locationValue,
                persistedGrant: persistedGrant,
                sizeBytes: sizeBytes,
                modifiedAt: modifiedAt,
                lastOpenedAt: lastOpenedAt,
                isFavorite: isFavorite,
                folderId: folderId,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String type,
                required String locationKind,
                required String locationValue,
                Value<String?> persistedGrant = const Value.absent(),
                required int sizeBytes,
                required DateTime modifiedAt,
                Value<DateTime?> lastOpenedAt = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<String?> folderId = const Value.absent(),
                Value<DateTime?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DocumentEntriesCompanion.insert(
                id: id,
                name: name,
                type: type,
                locationKind: locationKind,
                locationValue: locationValue,
                persistedGrant: persistedGrant,
                sizeBytes: sizeBytes,
                modifiedAt: modifiedAt,
                lastOpenedAt: lastOpenedAt,
                isFavorite: isFavorite,
                folderId: folderId,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DocumentEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$DocumentAppDatabase,
      $DocumentEntriesTable,
      DocumentEntry,
      $$DocumentEntriesTableFilterComposer,
      $$DocumentEntriesTableOrderingComposer,
      $$DocumentEntriesTableAnnotationComposer,
      $$DocumentEntriesTableCreateCompanionBuilder,
      $$DocumentEntriesTableUpdateCompanionBuilder,
      (
        DocumentEntry,
        BaseReferences<
          _$DocumentAppDatabase,
          $DocumentEntriesTable,
          DocumentEntry
        >,
      ),
      DocumentEntry,
      PrefetchHooks Function()
    >;

class $DocumentAppDatabaseManager {
  final _$DocumentAppDatabase _db;
  $DocumentAppDatabaseManager(this._db);
  $$DocumentEntriesTableTableManager get documentEntries =>
      $$DocumentEntriesTableTableManager(_db, _db.documentEntries);
}
