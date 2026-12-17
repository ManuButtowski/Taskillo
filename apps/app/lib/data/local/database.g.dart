// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $TaskGroupsTable extends TaskGroups
    with TableInfo<$TaskGroupsTable, LocalTaskGroup> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskGroupsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isVisibleInWidgetMeta = const VerificationMeta(
    'isVisibleInWidget',
  );
  @override
  late final GeneratedColumn<bool> isVisibleInWidget = GeneratedColumn<bool>(
    'is_visible_in_widget',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_visible_in_widget" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _isVisibleToFriendsMeta =
      const VerificationMeta('isVisibleToFriends');
  @override
  late final GeneratedColumn<bool> isVisibleToFriends = GeneratedColumn<bool>(
    'is_visible_to_friends',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_visible_to_friends" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _privateScheduleModeMeta =
      const VerificationMeta('privateScheduleMode');
  @override
  late final GeneratedColumn<String> privateScheduleMode =
      GeneratedColumn<String>(
        'private_schedule_mode',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('BUSY'),
      );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverSeqMeta = const VerificationMeta(
    'serverSeq',
  );
  @override
  late final GeneratedColumn<int> serverSeq = GeneratedColumn<int>(
    'server_seq',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    colorHex,
    icon,
    sortOrder,
    isVisibleInWidget,
    isVisibleToFriends,
    privateScheduleMode,
    version,
    serverSeq,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalTaskGroup> instance, {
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
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    } else if (isInserting) {
      context.missing(_colorHexMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('is_visible_in_widget')) {
      context.handle(
        _isVisibleInWidgetMeta,
        isVisibleInWidget.isAcceptableOrUnknown(
          data['is_visible_in_widget']!,
          _isVisibleInWidgetMeta,
        ),
      );
    }
    if (data.containsKey('is_visible_to_friends')) {
      context.handle(
        _isVisibleToFriendsMeta,
        isVisibleToFriends.isAcceptableOrUnknown(
          data['is_visible_to_friends']!,
          _isVisibleToFriendsMeta,
        ),
      );
    }
    if (data.containsKey('private_schedule_mode')) {
      context.handle(
        _privateScheduleModeMeta,
        privateScheduleMode.isAcceptableOrUnknown(
          data['private_schedule_mode']!,
          _privateScheduleModeMeta,
        ),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('server_seq')) {
      context.handle(
        _serverSeqMeta,
        serverSeq.isAcceptableOrUnknown(data['server_seq']!, _serverSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalTaskGroup map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalTaskGroup(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isVisibleInWidget: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_visible_in_widget'],
      )!,
      isVisibleToFriends: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_visible_to_friends'],
      )!,
      privateScheduleMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}private_schedule_mode'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      ),
      serverSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_seq'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $TaskGroupsTable createAlias(String alias) {
    return $TaskGroupsTable(attachedDatabase, alias);
  }
}

class LocalTaskGroup extends DataClass implements Insertable<LocalTaskGroup> {
  final String id;
  final String name;
  final String colorHex;
  final String? icon;
  final int sortOrder;

  /// Se ve en el widget y la notificación de Android (spec 006, FR-007). No
  /// cambia nada de lo que muestra la app.
  final bool isVisibleInWidget;

  /// Privacidad del grupo para los amigos (spec 008, research R5 y R15). Solo
  /// la escribe el servidor (`pull` o la respuesta de `PATCH
  /// /groups/{id}/privacy`); nunca viaja en el `push` del grupo.
  final bool isVisibleToFriends;

  /// Cómo ven los amigos las tareas del grupo si no es visible: `BUSY`
  /// (Ocupado) u `HIDDEN` (no aparecen).
  final String privateScheduleMode;

  /// Última versión conocida del servidor; null = nunca la devolvió.
  final int? version;
  final int? serverSeq;

  /// Del servidor, ms desde epoch UTC.
  final int? updatedAt;
  const LocalTaskGroup({
    required this.id,
    required this.name,
    required this.colorHex,
    this.icon,
    required this.sortOrder,
    required this.isVisibleInWidget,
    required this.isVisibleToFriends,
    required this.privateScheduleMode,
    this.version,
    this.serverSeq,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['color_hex'] = Variable<String>(colorHex);
    if (!nullToAbsent || icon != null) {
      map['icon'] = Variable<String>(icon);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_visible_in_widget'] = Variable<bool>(isVisibleInWidget);
    map['is_visible_to_friends'] = Variable<bool>(isVisibleToFriends);
    map['private_schedule_mode'] = Variable<String>(privateScheduleMode);
    if (!nullToAbsent || version != null) {
      map['version'] = Variable<int>(version);
    }
    if (!nullToAbsent || serverSeq != null) {
      map['server_seq'] = Variable<int>(serverSeq);
    }
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    return map;
  }

  TaskGroupsCompanion toCompanion(bool nullToAbsent) {
    return TaskGroupsCompanion(
      id: Value(id),
      name: Value(name),
      colorHex: Value(colorHex),
      icon: icon == null && nullToAbsent ? const Value.absent() : Value(icon),
      sortOrder: Value(sortOrder),
      isVisibleInWidget: Value(isVisibleInWidget),
      isVisibleToFriends: Value(isVisibleToFriends),
      privateScheduleMode: Value(privateScheduleMode),
      version: version == null && nullToAbsent
          ? const Value.absent()
          : Value(version),
      serverSeq: serverSeq == null && nullToAbsent
          ? const Value.absent()
          : Value(serverSeq),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory LocalTaskGroup.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalTaskGroup(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      colorHex: serializer.fromJson<String>(json['colorHex']),
      icon: serializer.fromJson<String?>(json['icon']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      isVisibleInWidget: serializer.fromJson<bool>(json['isVisibleInWidget']),
      isVisibleToFriends: serializer.fromJson<bool>(json['isVisibleToFriends']),
      privateScheduleMode: serializer.fromJson<String>(
        json['privateScheduleMode'],
      ),
      version: serializer.fromJson<int?>(json['version']),
      serverSeq: serializer.fromJson<int?>(json['serverSeq']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'colorHex': serializer.toJson<String>(colorHex),
      'icon': serializer.toJson<String?>(icon),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'isVisibleInWidget': serializer.toJson<bool>(isVisibleInWidget),
      'isVisibleToFriends': serializer.toJson<bool>(isVisibleToFriends),
      'privateScheduleMode': serializer.toJson<String>(privateScheduleMode),
      'version': serializer.toJson<int?>(version),
      'serverSeq': serializer.toJson<int?>(serverSeq),
      'updatedAt': serializer.toJson<int?>(updatedAt),
    };
  }

  LocalTaskGroup copyWith({
    String? id,
    String? name,
    String? colorHex,
    Value<String?> icon = const Value.absent(),
    int? sortOrder,
    bool? isVisibleInWidget,
    bool? isVisibleToFriends,
    String? privateScheduleMode,
    Value<int?> version = const Value.absent(),
    Value<int?> serverSeq = const Value.absent(),
    Value<int?> updatedAt = const Value.absent(),
  }) => LocalTaskGroup(
    id: id ?? this.id,
    name: name ?? this.name,
    colorHex: colorHex ?? this.colorHex,
    icon: icon.present ? icon.value : this.icon,
    sortOrder: sortOrder ?? this.sortOrder,
    isVisibleInWidget: isVisibleInWidget ?? this.isVisibleInWidget,
    isVisibleToFriends: isVisibleToFriends ?? this.isVisibleToFriends,
    privateScheduleMode: privateScheduleMode ?? this.privateScheduleMode,
    version: version.present ? version.value : this.version,
    serverSeq: serverSeq.present ? serverSeq.value : this.serverSeq,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  LocalTaskGroup copyWithCompanion(TaskGroupsCompanion data) {
    return LocalTaskGroup(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      icon: data.icon.present ? data.icon.value : this.icon,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isVisibleInWidget: data.isVisibleInWidget.present
          ? data.isVisibleInWidget.value
          : this.isVisibleInWidget,
      isVisibleToFriends: data.isVisibleToFriends.present
          ? data.isVisibleToFriends.value
          : this.isVisibleToFriends,
      privateScheduleMode: data.privateScheduleMode.present
          ? data.privateScheduleMode.value
          : this.privateScheduleMode,
      version: data.version.present ? data.version.value : this.version,
      serverSeq: data.serverSeq.present ? data.serverSeq.value : this.serverSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalTaskGroup(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('colorHex: $colorHex, ')
          ..write('icon: $icon, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isVisibleInWidget: $isVisibleInWidget, ')
          ..write('isVisibleToFriends: $isVisibleToFriends, ')
          ..write('privateScheduleMode: $privateScheduleMode, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    colorHex,
    icon,
    sortOrder,
    isVisibleInWidget,
    isVisibleToFriends,
    privateScheduleMode,
    version,
    serverSeq,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalTaskGroup &&
          other.id == this.id &&
          other.name == this.name &&
          other.colorHex == this.colorHex &&
          other.icon == this.icon &&
          other.sortOrder == this.sortOrder &&
          other.isVisibleInWidget == this.isVisibleInWidget &&
          other.isVisibleToFriends == this.isVisibleToFriends &&
          other.privateScheduleMode == this.privateScheduleMode &&
          other.version == this.version &&
          other.serverSeq == this.serverSeq &&
          other.updatedAt == this.updatedAt);
}

class TaskGroupsCompanion extends UpdateCompanion<LocalTaskGroup> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> colorHex;
  final Value<String?> icon;
  final Value<int> sortOrder;
  final Value<bool> isVisibleInWidget;
  final Value<bool> isVisibleToFriends;
  final Value<String> privateScheduleMode;
  final Value<int?> version;
  final Value<int?> serverSeq;
  final Value<int?> updatedAt;
  final Value<int> rowid;
  const TaskGroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.icon = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isVisibleInWidget = const Value.absent(),
    this.isVisibleToFriends = const Value.absent(),
    this.privateScheduleMode = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskGroupsCompanion.insert({
    required String id,
    required String name,
    required String colorHex,
    this.icon = const Value.absent(),
    required int sortOrder,
    this.isVisibleInWidget = const Value.absent(),
    this.isVisibleToFriends = const Value.absent(),
    this.privateScheduleMode = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       colorHex = Value(colorHex),
       sortOrder = Value(sortOrder);
  static Insertable<LocalTaskGroup> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? colorHex,
    Expression<String>? icon,
    Expression<int>? sortOrder,
    Expression<bool>? isVisibleInWidget,
    Expression<bool>? isVisibleToFriends,
    Expression<String>? privateScheduleMode,
    Expression<int>? version,
    Expression<int>? serverSeq,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (colorHex != null) 'color_hex': colorHex,
      if (icon != null) 'icon': icon,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isVisibleInWidget != null) 'is_visible_in_widget': isVisibleInWidget,
      if (isVisibleToFriends != null)
        'is_visible_to_friends': isVisibleToFriends,
      if (privateScheduleMode != null)
        'private_schedule_mode': privateScheduleMode,
      if (version != null) 'version': version,
      if (serverSeq != null) 'server_seq': serverSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskGroupsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? colorHex,
    Value<String?>? icon,
    Value<int>? sortOrder,
    Value<bool>? isVisibleInWidget,
    Value<bool>? isVisibleToFriends,
    Value<String>? privateScheduleMode,
    Value<int?>? version,
    Value<int?>? serverSeq,
    Value<int?>? updatedAt,
    Value<int>? rowid,
  }) {
    return TaskGroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      colorHex: colorHex ?? this.colorHex,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
      isVisibleInWidget: isVisibleInWidget ?? this.isVisibleInWidget,
      isVisibleToFriends: isVisibleToFriends ?? this.isVisibleToFriends,
      privateScheduleMode: privateScheduleMode ?? this.privateScheduleMode,
      version: version ?? this.version,
      serverSeq: serverSeq ?? this.serverSeq,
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
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isVisibleInWidget.present) {
      map['is_visible_in_widget'] = Variable<bool>(isVisibleInWidget.value);
    }
    if (isVisibleToFriends.present) {
      map['is_visible_to_friends'] = Variable<bool>(isVisibleToFriends.value);
    }
    if (privateScheduleMode.present) {
      map['private_schedule_mode'] = Variable<String>(
        privateScheduleMode.value,
      );
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (serverSeq.present) {
      map['server_seq'] = Variable<int>(serverSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskGroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('colorHex: $colorHex, ')
          ..write('icon: $icon, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isVisibleInWidget: $isVisibleInWidget, ')
          ..write('isVisibleToFriends: $isVisibleToFriends, ')
          ..write('privateScheduleMode: $privateScheduleMode, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TasksTable extends Tasks with TableInfo<$TasksTable, LocalTask> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _scheduledDateMeta = const VerificationMeta(
    'scheduledDate',
  );
  @override
  late final GeneratedColumn<String> scheduledDate = GeneratedColumn<String>(
    'scheduled_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startTimeMeta = const VerificationMeta(
    'startTime',
  );
  @override
  late final GeneratedColumn<int> startTime = GeneratedColumn<int>(
    'start_time',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMinutesMeta = const VerificationMeta(
    'durationMinutes',
  );
  @override
  late final GeneratedColumn<int> durationMinutes = GeneratedColumn<int>(
    'duration_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _alarmOffsetMinutesMeta =
      const VerificationMeta('alarmOffsetMinutes');
  @override
  late final GeneratedColumn<int> alarmOffsetMinutes = GeneratedColumn<int>(
    'alarm_offset_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _alarmTimeMeta = const VerificationMeta(
    'alarmTime',
  );
  @override
  late final GeneratedColumn<int> alarmTime = GeneratedColumn<int>(
    'alarm_time',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recurrenceTypeMeta = const VerificationMeta(
    'recurrenceType',
  );
  @override
  late final GeneratedColumn<String> recurrenceType = GeneratedColumn<String>(
    'recurrence_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recurrenceDaysMeta = const VerificationMeta(
    'recurrenceDays',
  );
  @override
  late final GeneratedColumn<String> recurrenceDays = GeneratedColumn<String>(
    'recurrence_days',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recurrenceStartDateMeta =
      const VerificationMeta('recurrenceStartDate');
  @override
  late final GeneratedColumn<String> recurrenceStartDate =
      GeneratedColumn<String>(
        'recurrence_start_date',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _recurrenceEndDateMeta = const VerificationMeta(
    'recurrenceEndDate',
  );
  @override
  late final GeneratedColumn<String> recurrenceEndDate =
      GeneratedColumn<String>(
        'recurrence_end_date',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverSeqMeta = const VerificationMeta(
    'serverSeq',
  );
  @override
  late final GeneratedColumn<int> serverSeq = GeneratedColumn<int>(
    'server_seq',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    groupId,
    title,
    notes,
    scheduledDate,
    startTime,
    durationMinutes,
    alarmOffsetMinutes,
    alarmTime,
    recurrenceType,
    recurrenceDays,
    recurrenceStartDate,
    recurrenceEndDate,
    version,
    serverSeq,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalTask> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('scheduled_date')) {
      context.handle(
        _scheduledDateMeta,
        scheduledDate.isAcceptableOrUnknown(
          data['scheduled_date']!,
          _scheduledDateMeta,
        ),
      );
    }
    if (data.containsKey('start_time')) {
      context.handle(
        _startTimeMeta,
        startTime.isAcceptableOrUnknown(data['start_time']!, _startTimeMeta),
      );
    }
    if (data.containsKey('duration_minutes')) {
      context.handle(
        _durationMinutesMeta,
        durationMinutes.isAcceptableOrUnknown(
          data['duration_minutes']!,
          _durationMinutesMeta,
        ),
      );
    }
    if (data.containsKey('alarm_offset_minutes')) {
      context.handle(
        _alarmOffsetMinutesMeta,
        alarmOffsetMinutes.isAcceptableOrUnknown(
          data['alarm_offset_minutes']!,
          _alarmOffsetMinutesMeta,
        ),
      );
    }
    if (data.containsKey('alarm_time')) {
      context.handle(
        _alarmTimeMeta,
        alarmTime.isAcceptableOrUnknown(data['alarm_time']!, _alarmTimeMeta),
      );
    }
    if (data.containsKey('recurrence_type')) {
      context.handle(
        _recurrenceTypeMeta,
        recurrenceType.isAcceptableOrUnknown(
          data['recurrence_type']!,
          _recurrenceTypeMeta,
        ),
      );
    }
    if (data.containsKey('recurrence_days')) {
      context.handle(
        _recurrenceDaysMeta,
        recurrenceDays.isAcceptableOrUnknown(
          data['recurrence_days']!,
          _recurrenceDaysMeta,
        ),
      );
    }
    if (data.containsKey('recurrence_start_date')) {
      context.handle(
        _recurrenceStartDateMeta,
        recurrenceStartDate.isAcceptableOrUnknown(
          data['recurrence_start_date']!,
          _recurrenceStartDateMeta,
        ),
      );
    }
    if (data.containsKey('recurrence_end_date')) {
      context.handle(
        _recurrenceEndDateMeta,
        recurrenceEndDate.isAcceptableOrUnknown(
          data['recurrence_end_date']!,
          _recurrenceEndDateMeta,
        ),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('server_seq')) {
      context.handle(
        _serverSeqMeta,
        serverSeq.isAcceptableOrUnknown(data['server_seq']!, _serverSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalTask map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalTask(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      scheduledDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scheduled_date'],
      ),
      startTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}start_time'],
      ),
      durationMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_minutes'],
      ),
      alarmOffsetMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}alarm_offset_minutes'],
      ),
      alarmTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}alarm_time'],
      ),
      recurrenceType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence_type'],
      ),
      recurrenceDays: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence_days'],
      ),
      recurrenceStartDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence_start_date'],
      ),
      recurrenceEndDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence_end_date'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      ),
      serverSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_seq'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $TasksTable createAlias(String alias) {
    return $TasksTable(attachedDatabase, alias);
  }
}

class LocalTask extends DataClass implements Insertable<LocalTask> {
  final String id;
  final String? groupId;
  final String title;
  final String? notes;

  /// `YYYY-MM-DD`.
  final String? scheduledDate;

  /// Minutos del día, 0-1439.
  final int? startTime;
  final int? durationMinutes;
  final int? alarmOffsetMinutes;

  /// Minutos del día, 0-1439.
  final int? alarmTime;

  /// `DAILY` | `WEEKLY` | `MONTHLY`.
  final String? recurrenceType;

  /// JSON, por ejemplo `[1,4]`.
  final String? recurrenceDays;
  final String? recurrenceStartDate;
  final String? recurrenceEndDate;

  /// Del servidor; null = nunca la devolvió.
  final int? version;
  final int? serverSeq;

  /// Del servidor, ms desde epoch UTC.
  final int? updatedAt;
  const LocalTask({
    required this.id,
    this.groupId,
    required this.title,
    this.notes,
    this.scheduledDate,
    this.startTime,
    this.durationMinutes,
    this.alarmOffsetMinutes,
    this.alarmTime,
    this.recurrenceType,
    this.recurrenceDays,
    this.recurrenceStartDate,
    this.recurrenceEndDate,
    this.version,
    this.serverSeq,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<String>(groupId);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    if (!nullToAbsent || scheduledDate != null) {
      map['scheduled_date'] = Variable<String>(scheduledDate);
    }
    if (!nullToAbsent || startTime != null) {
      map['start_time'] = Variable<int>(startTime);
    }
    if (!nullToAbsent || durationMinutes != null) {
      map['duration_minutes'] = Variable<int>(durationMinutes);
    }
    if (!nullToAbsent || alarmOffsetMinutes != null) {
      map['alarm_offset_minutes'] = Variable<int>(alarmOffsetMinutes);
    }
    if (!nullToAbsent || alarmTime != null) {
      map['alarm_time'] = Variable<int>(alarmTime);
    }
    if (!nullToAbsent || recurrenceType != null) {
      map['recurrence_type'] = Variable<String>(recurrenceType);
    }
    if (!nullToAbsent || recurrenceDays != null) {
      map['recurrence_days'] = Variable<String>(recurrenceDays);
    }
    if (!nullToAbsent || recurrenceStartDate != null) {
      map['recurrence_start_date'] = Variable<String>(recurrenceStartDate);
    }
    if (!nullToAbsent || recurrenceEndDate != null) {
      map['recurrence_end_date'] = Variable<String>(recurrenceEndDate);
    }
    if (!nullToAbsent || version != null) {
      map['version'] = Variable<int>(version);
    }
    if (!nullToAbsent || serverSeq != null) {
      map['server_seq'] = Variable<int>(serverSeq);
    }
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    return map;
  }

  TasksCompanion toCompanion(bool nullToAbsent) {
    return TasksCompanion(
      id: Value(id),
      groupId: groupId == null && nullToAbsent
          ? const Value.absent()
          : Value(groupId),
      title: Value(title),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      scheduledDate: scheduledDate == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduledDate),
      startTime: startTime == null && nullToAbsent
          ? const Value.absent()
          : Value(startTime),
      durationMinutes: durationMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMinutes),
      alarmOffsetMinutes: alarmOffsetMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(alarmOffsetMinutes),
      alarmTime: alarmTime == null && nullToAbsent
          ? const Value.absent()
          : Value(alarmTime),
      recurrenceType: recurrenceType == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceType),
      recurrenceDays: recurrenceDays == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceDays),
      recurrenceStartDate: recurrenceStartDate == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceStartDate),
      recurrenceEndDate: recurrenceEndDate == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceEndDate),
      version: version == null && nullToAbsent
          ? const Value.absent()
          : Value(version),
      serverSeq: serverSeq == null && nullToAbsent
          ? const Value.absent()
          : Value(serverSeq),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory LocalTask.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalTask(
      id: serializer.fromJson<String>(json['id']),
      groupId: serializer.fromJson<String?>(json['groupId']),
      title: serializer.fromJson<String>(json['title']),
      notes: serializer.fromJson<String?>(json['notes']),
      scheduledDate: serializer.fromJson<String?>(json['scheduledDate']),
      startTime: serializer.fromJson<int?>(json['startTime']),
      durationMinutes: serializer.fromJson<int?>(json['durationMinutes']),
      alarmOffsetMinutes: serializer.fromJson<int?>(json['alarmOffsetMinutes']),
      alarmTime: serializer.fromJson<int?>(json['alarmTime']),
      recurrenceType: serializer.fromJson<String?>(json['recurrenceType']),
      recurrenceDays: serializer.fromJson<String?>(json['recurrenceDays']),
      recurrenceStartDate: serializer.fromJson<String?>(
        json['recurrenceStartDate'],
      ),
      recurrenceEndDate: serializer.fromJson<String?>(
        json['recurrenceEndDate'],
      ),
      version: serializer.fromJson<int?>(json['version']),
      serverSeq: serializer.fromJson<int?>(json['serverSeq']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'groupId': serializer.toJson<String?>(groupId),
      'title': serializer.toJson<String>(title),
      'notes': serializer.toJson<String?>(notes),
      'scheduledDate': serializer.toJson<String?>(scheduledDate),
      'startTime': serializer.toJson<int?>(startTime),
      'durationMinutes': serializer.toJson<int?>(durationMinutes),
      'alarmOffsetMinutes': serializer.toJson<int?>(alarmOffsetMinutes),
      'alarmTime': serializer.toJson<int?>(alarmTime),
      'recurrenceType': serializer.toJson<String?>(recurrenceType),
      'recurrenceDays': serializer.toJson<String?>(recurrenceDays),
      'recurrenceStartDate': serializer.toJson<String?>(recurrenceStartDate),
      'recurrenceEndDate': serializer.toJson<String?>(recurrenceEndDate),
      'version': serializer.toJson<int?>(version),
      'serverSeq': serializer.toJson<int?>(serverSeq),
      'updatedAt': serializer.toJson<int?>(updatedAt),
    };
  }

  LocalTask copyWith({
    String? id,
    Value<String?> groupId = const Value.absent(),
    String? title,
    Value<String?> notes = const Value.absent(),
    Value<String?> scheduledDate = const Value.absent(),
    Value<int?> startTime = const Value.absent(),
    Value<int?> durationMinutes = const Value.absent(),
    Value<int?> alarmOffsetMinutes = const Value.absent(),
    Value<int?> alarmTime = const Value.absent(),
    Value<String?> recurrenceType = const Value.absent(),
    Value<String?> recurrenceDays = const Value.absent(),
    Value<String?> recurrenceStartDate = const Value.absent(),
    Value<String?> recurrenceEndDate = const Value.absent(),
    Value<int?> version = const Value.absent(),
    Value<int?> serverSeq = const Value.absent(),
    Value<int?> updatedAt = const Value.absent(),
  }) => LocalTask(
    id: id ?? this.id,
    groupId: groupId.present ? groupId.value : this.groupId,
    title: title ?? this.title,
    notes: notes.present ? notes.value : this.notes,
    scheduledDate: scheduledDate.present
        ? scheduledDate.value
        : this.scheduledDate,
    startTime: startTime.present ? startTime.value : this.startTime,
    durationMinutes: durationMinutes.present
        ? durationMinutes.value
        : this.durationMinutes,
    alarmOffsetMinutes: alarmOffsetMinutes.present
        ? alarmOffsetMinutes.value
        : this.alarmOffsetMinutes,
    alarmTime: alarmTime.present ? alarmTime.value : this.alarmTime,
    recurrenceType: recurrenceType.present
        ? recurrenceType.value
        : this.recurrenceType,
    recurrenceDays: recurrenceDays.present
        ? recurrenceDays.value
        : this.recurrenceDays,
    recurrenceStartDate: recurrenceStartDate.present
        ? recurrenceStartDate.value
        : this.recurrenceStartDate,
    recurrenceEndDate: recurrenceEndDate.present
        ? recurrenceEndDate.value
        : this.recurrenceEndDate,
    version: version.present ? version.value : this.version,
    serverSeq: serverSeq.present ? serverSeq.value : this.serverSeq,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  LocalTask copyWithCompanion(TasksCompanion data) {
    return LocalTask(
      id: data.id.present ? data.id.value : this.id,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      title: data.title.present ? data.title.value : this.title,
      notes: data.notes.present ? data.notes.value : this.notes,
      scheduledDate: data.scheduledDate.present
          ? data.scheduledDate.value
          : this.scheduledDate,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      durationMinutes: data.durationMinutes.present
          ? data.durationMinutes.value
          : this.durationMinutes,
      alarmOffsetMinutes: data.alarmOffsetMinutes.present
          ? data.alarmOffsetMinutes.value
          : this.alarmOffsetMinutes,
      alarmTime: data.alarmTime.present ? data.alarmTime.value : this.alarmTime,
      recurrenceType: data.recurrenceType.present
          ? data.recurrenceType.value
          : this.recurrenceType,
      recurrenceDays: data.recurrenceDays.present
          ? data.recurrenceDays.value
          : this.recurrenceDays,
      recurrenceStartDate: data.recurrenceStartDate.present
          ? data.recurrenceStartDate.value
          : this.recurrenceStartDate,
      recurrenceEndDate: data.recurrenceEndDate.present
          ? data.recurrenceEndDate.value
          : this.recurrenceEndDate,
      version: data.version.present ? data.version.value : this.version,
      serverSeq: data.serverSeq.present ? data.serverSeq.value : this.serverSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalTask(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('scheduledDate: $scheduledDate, ')
          ..write('startTime: $startTime, ')
          ..write('durationMinutes: $durationMinutes, ')
          ..write('alarmOffsetMinutes: $alarmOffsetMinutes, ')
          ..write('alarmTime: $alarmTime, ')
          ..write('recurrenceType: $recurrenceType, ')
          ..write('recurrenceDays: $recurrenceDays, ')
          ..write('recurrenceStartDate: $recurrenceStartDate, ')
          ..write('recurrenceEndDate: $recurrenceEndDate, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    title,
    notes,
    scheduledDate,
    startTime,
    durationMinutes,
    alarmOffsetMinutes,
    alarmTime,
    recurrenceType,
    recurrenceDays,
    recurrenceStartDate,
    recurrenceEndDate,
    version,
    serverSeq,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalTask &&
          other.id == this.id &&
          other.groupId == this.groupId &&
          other.title == this.title &&
          other.notes == this.notes &&
          other.scheduledDate == this.scheduledDate &&
          other.startTime == this.startTime &&
          other.durationMinutes == this.durationMinutes &&
          other.alarmOffsetMinutes == this.alarmOffsetMinutes &&
          other.alarmTime == this.alarmTime &&
          other.recurrenceType == this.recurrenceType &&
          other.recurrenceDays == this.recurrenceDays &&
          other.recurrenceStartDate == this.recurrenceStartDate &&
          other.recurrenceEndDate == this.recurrenceEndDate &&
          other.version == this.version &&
          other.serverSeq == this.serverSeq &&
          other.updatedAt == this.updatedAt);
}

class TasksCompanion extends UpdateCompanion<LocalTask> {
  final Value<String> id;
  final Value<String?> groupId;
  final Value<String> title;
  final Value<String?> notes;
  final Value<String?> scheduledDate;
  final Value<int?> startTime;
  final Value<int?> durationMinutes;
  final Value<int?> alarmOffsetMinutes;
  final Value<int?> alarmTime;
  final Value<String?> recurrenceType;
  final Value<String?> recurrenceDays;
  final Value<String?> recurrenceStartDate;
  final Value<String?> recurrenceEndDate;
  final Value<int?> version;
  final Value<int?> serverSeq;
  final Value<int?> updatedAt;
  final Value<int> rowid;
  const TasksCompanion({
    this.id = const Value.absent(),
    this.groupId = const Value.absent(),
    this.title = const Value.absent(),
    this.notes = const Value.absent(),
    this.scheduledDate = const Value.absent(),
    this.startTime = const Value.absent(),
    this.durationMinutes = const Value.absent(),
    this.alarmOffsetMinutes = const Value.absent(),
    this.alarmTime = const Value.absent(),
    this.recurrenceType = const Value.absent(),
    this.recurrenceDays = const Value.absent(),
    this.recurrenceStartDate = const Value.absent(),
    this.recurrenceEndDate = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TasksCompanion.insert({
    required String id,
    this.groupId = const Value.absent(),
    required String title,
    this.notes = const Value.absent(),
    this.scheduledDate = const Value.absent(),
    this.startTime = const Value.absent(),
    this.durationMinutes = const Value.absent(),
    this.alarmOffsetMinutes = const Value.absent(),
    this.alarmTime = const Value.absent(),
    this.recurrenceType = const Value.absent(),
    this.recurrenceDays = const Value.absent(),
    this.recurrenceStartDate = const Value.absent(),
    this.recurrenceEndDate = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title);
  static Insertable<LocalTask> custom({
    Expression<String>? id,
    Expression<String>? groupId,
    Expression<String>? title,
    Expression<String>? notes,
    Expression<String>? scheduledDate,
    Expression<int>? startTime,
    Expression<int>? durationMinutes,
    Expression<int>? alarmOffsetMinutes,
    Expression<int>? alarmTime,
    Expression<String>? recurrenceType,
    Expression<String>? recurrenceDays,
    Expression<String>? recurrenceStartDate,
    Expression<String>? recurrenceEndDate,
    Expression<int>? version,
    Expression<int>? serverSeq,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (groupId != null) 'group_id': groupId,
      if (title != null) 'title': title,
      if (notes != null) 'notes': notes,
      if (scheduledDate != null) 'scheduled_date': scheduledDate,
      if (startTime != null) 'start_time': startTime,
      if (durationMinutes != null) 'duration_minutes': durationMinutes,
      if (alarmOffsetMinutes != null)
        'alarm_offset_minutes': alarmOffsetMinutes,
      if (alarmTime != null) 'alarm_time': alarmTime,
      if (recurrenceType != null) 'recurrence_type': recurrenceType,
      if (recurrenceDays != null) 'recurrence_days': recurrenceDays,
      if (recurrenceStartDate != null)
        'recurrence_start_date': recurrenceStartDate,
      if (recurrenceEndDate != null) 'recurrence_end_date': recurrenceEndDate,
      if (version != null) 'version': version,
      if (serverSeq != null) 'server_seq': serverSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TasksCompanion copyWith({
    Value<String>? id,
    Value<String?>? groupId,
    Value<String>? title,
    Value<String?>? notes,
    Value<String?>? scheduledDate,
    Value<int?>? startTime,
    Value<int?>? durationMinutes,
    Value<int?>? alarmOffsetMinutes,
    Value<int?>? alarmTime,
    Value<String?>? recurrenceType,
    Value<String?>? recurrenceDays,
    Value<String?>? recurrenceStartDate,
    Value<String?>? recurrenceEndDate,
    Value<int?>? version,
    Value<int?>? serverSeq,
    Value<int?>? updatedAt,
    Value<int>? rowid,
  }) {
    return TasksCompanion(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      startTime: startTime ?? this.startTime,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      alarmOffsetMinutes: alarmOffsetMinutes ?? this.alarmOffsetMinutes,
      alarmTime: alarmTime ?? this.alarmTime,
      recurrenceType: recurrenceType ?? this.recurrenceType,
      recurrenceDays: recurrenceDays ?? this.recurrenceDays,
      recurrenceStartDate: recurrenceStartDate ?? this.recurrenceStartDate,
      recurrenceEndDate: recurrenceEndDate ?? this.recurrenceEndDate,
      version: version ?? this.version,
      serverSeq: serverSeq ?? this.serverSeq,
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
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (scheduledDate.present) {
      map['scheduled_date'] = Variable<String>(scheduledDate.value);
    }
    if (startTime.present) {
      map['start_time'] = Variable<int>(startTime.value);
    }
    if (durationMinutes.present) {
      map['duration_minutes'] = Variable<int>(durationMinutes.value);
    }
    if (alarmOffsetMinutes.present) {
      map['alarm_offset_minutes'] = Variable<int>(alarmOffsetMinutes.value);
    }
    if (alarmTime.present) {
      map['alarm_time'] = Variable<int>(alarmTime.value);
    }
    if (recurrenceType.present) {
      map['recurrence_type'] = Variable<String>(recurrenceType.value);
    }
    if (recurrenceDays.present) {
      map['recurrence_days'] = Variable<String>(recurrenceDays.value);
    }
    if (recurrenceStartDate.present) {
      map['recurrence_start_date'] = Variable<String>(
        recurrenceStartDate.value,
      );
    }
    if (recurrenceEndDate.present) {
      map['recurrence_end_date'] = Variable<String>(recurrenceEndDate.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (serverSeq.present) {
      map['server_seq'] = Variable<int>(serverSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TasksCompanion(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('title: $title, ')
          ..write('notes: $notes, ')
          ..write('scheduledDate: $scheduledDate, ')
          ..write('startTime: $startTime, ')
          ..write('durationMinutes: $durationMinutes, ')
          ..write('alarmOffsetMinutes: $alarmOffsetMinutes, ')
          ..write('alarmTime: $alarmTime, ')
          ..write('recurrenceType: $recurrenceType, ')
          ..write('recurrenceDays: $recurrenceDays, ')
          ..write('recurrenceStartDate: $recurrenceStartDate, ')
          ..write('recurrenceEndDate: $recurrenceEndDate, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TaskExceptionsTable extends TaskExceptions
    with TableInfo<$TaskExceptionsTable, LocalTaskException> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskExceptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurrenceDateMeta = const VerificationMeta(
    'occurrenceDate',
  );
  @override
  late final GeneratedColumn<String> occurrenceDate = GeneratedColumn<String>(
    'occurrence_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _newDateMeta = const VerificationMeta(
    'newDate',
  );
  @override
  late final GeneratedColumn<String> newDate = GeneratedColumn<String>(
    'new_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _newStartTimeMeta = const VerificationMeta(
    'newStartTime',
  );
  @override
  late final GeneratedColumn<int> newStartTime = GeneratedColumn<int>(
    'new_start_time',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _newDurationMinutesMeta =
      const VerificationMeta('newDurationMinutes');
  @override
  late final GeneratedColumn<int> newDurationMinutes = GeneratedColumn<int>(
    'new_duration_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverSeqMeta = const VerificationMeta(
    'serverSeq',
  );
  @override
  late final GeneratedColumn<int> serverSeq = GeneratedColumn<int>(
    'server_seq',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    taskId,
    occurrenceDate,
    kind,
    newDate,
    newStartTime,
    newDurationMinutes,
    version,
    serverSeq,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_exceptions';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalTaskException> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    } else if (isInserting) {
      context.missing(_taskIdMeta);
    }
    if (data.containsKey('occurrence_date')) {
      context.handle(
        _occurrenceDateMeta,
        occurrenceDate.isAcceptableOrUnknown(
          data['occurrence_date']!,
          _occurrenceDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_occurrenceDateMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('new_date')) {
      context.handle(
        _newDateMeta,
        newDate.isAcceptableOrUnknown(data['new_date']!, _newDateMeta),
      );
    }
    if (data.containsKey('new_start_time')) {
      context.handle(
        _newStartTimeMeta,
        newStartTime.isAcceptableOrUnknown(
          data['new_start_time']!,
          _newStartTimeMeta,
        ),
      );
    }
    if (data.containsKey('new_duration_minutes')) {
      context.handle(
        _newDurationMinutesMeta,
        newDurationMinutes.isAcceptableOrUnknown(
          data['new_duration_minutes']!,
          _newDurationMinutesMeta,
        ),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('server_seq')) {
      context.handle(
        _serverSeqMeta,
        serverSeq.isAcceptableOrUnknown(data['server_seq']!, _serverSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalTaskException map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalTaskException(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      )!,
      occurrenceDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurrence_date'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      newDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}new_date'],
      ),
      newStartTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}new_start_time'],
      ),
      newDurationMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}new_duration_minutes'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      ),
      serverSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_seq'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $TaskExceptionsTable createAlias(String alias) {
    return $TaskExceptionsTable(attachedDatabase, alias);
  }
}

class LocalTaskException extends DataClass
    implements Insertable<LocalTaskException> {
  final String id;
  final String taskId;
  final String occurrenceDate;

  /// `SKIP` | `MOVE`.
  final String kind;
  final String? newDate;
  final int? newStartTime;
  final int? newDurationMinutes;
  final int? version;
  final int? serverSeq;
  final int? updatedAt;
  const LocalTaskException({
    required this.id,
    required this.taskId,
    required this.occurrenceDate,
    required this.kind,
    this.newDate,
    this.newStartTime,
    this.newDurationMinutes,
    this.version,
    this.serverSeq,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['task_id'] = Variable<String>(taskId);
    map['occurrence_date'] = Variable<String>(occurrenceDate);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || newDate != null) {
      map['new_date'] = Variable<String>(newDate);
    }
    if (!nullToAbsent || newStartTime != null) {
      map['new_start_time'] = Variable<int>(newStartTime);
    }
    if (!nullToAbsent || newDurationMinutes != null) {
      map['new_duration_minutes'] = Variable<int>(newDurationMinutes);
    }
    if (!nullToAbsent || version != null) {
      map['version'] = Variable<int>(version);
    }
    if (!nullToAbsent || serverSeq != null) {
      map['server_seq'] = Variable<int>(serverSeq);
    }
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    return map;
  }

  TaskExceptionsCompanion toCompanion(bool nullToAbsent) {
    return TaskExceptionsCompanion(
      id: Value(id),
      taskId: Value(taskId),
      occurrenceDate: Value(occurrenceDate),
      kind: Value(kind),
      newDate: newDate == null && nullToAbsent
          ? const Value.absent()
          : Value(newDate),
      newStartTime: newStartTime == null && nullToAbsent
          ? const Value.absent()
          : Value(newStartTime),
      newDurationMinutes: newDurationMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(newDurationMinutes),
      version: version == null && nullToAbsent
          ? const Value.absent()
          : Value(version),
      serverSeq: serverSeq == null && nullToAbsent
          ? const Value.absent()
          : Value(serverSeq),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory LocalTaskException.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalTaskException(
      id: serializer.fromJson<String>(json['id']),
      taskId: serializer.fromJson<String>(json['taskId']),
      occurrenceDate: serializer.fromJson<String>(json['occurrenceDate']),
      kind: serializer.fromJson<String>(json['kind']),
      newDate: serializer.fromJson<String?>(json['newDate']),
      newStartTime: serializer.fromJson<int?>(json['newStartTime']),
      newDurationMinutes: serializer.fromJson<int?>(json['newDurationMinutes']),
      version: serializer.fromJson<int?>(json['version']),
      serverSeq: serializer.fromJson<int?>(json['serverSeq']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'taskId': serializer.toJson<String>(taskId),
      'occurrenceDate': serializer.toJson<String>(occurrenceDate),
      'kind': serializer.toJson<String>(kind),
      'newDate': serializer.toJson<String?>(newDate),
      'newStartTime': serializer.toJson<int?>(newStartTime),
      'newDurationMinutes': serializer.toJson<int?>(newDurationMinutes),
      'version': serializer.toJson<int?>(version),
      'serverSeq': serializer.toJson<int?>(serverSeq),
      'updatedAt': serializer.toJson<int?>(updatedAt),
    };
  }

  LocalTaskException copyWith({
    String? id,
    String? taskId,
    String? occurrenceDate,
    String? kind,
    Value<String?> newDate = const Value.absent(),
    Value<int?> newStartTime = const Value.absent(),
    Value<int?> newDurationMinutes = const Value.absent(),
    Value<int?> version = const Value.absent(),
    Value<int?> serverSeq = const Value.absent(),
    Value<int?> updatedAt = const Value.absent(),
  }) => LocalTaskException(
    id: id ?? this.id,
    taskId: taskId ?? this.taskId,
    occurrenceDate: occurrenceDate ?? this.occurrenceDate,
    kind: kind ?? this.kind,
    newDate: newDate.present ? newDate.value : this.newDate,
    newStartTime: newStartTime.present ? newStartTime.value : this.newStartTime,
    newDurationMinutes: newDurationMinutes.present
        ? newDurationMinutes.value
        : this.newDurationMinutes,
    version: version.present ? version.value : this.version,
    serverSeq: serverSeq.present ? serverSeq.value : this.serverSeq,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  LocalTaskException copyWithCompanion(TaskExceptionsCompanion data) {
    return LocalTaskException(
      id: data.id.present ? data.id.value : this.id,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      occurrenceDate: data.occurrenceDate.present
          ? data.occurrenceDate.value
          : this.occurrenceDate,
      kind: data.kind.present ? data.kind.value : this.kind,
      newDate: data.newDate.present ? data.newDate.value : this.newDate,
      newStartTime: data.newStartTime.present
          ? data.newStartTime.value
          : this.newStartTime,
      newDurationMinutes: data.newDurationMinutes.present
          ? data.newDurationMinutes.value
          : this.newDurationMinutes,
      version: data.version.present ? data.version.value : this.version,
      serverSeq: data.serverSeq.present ? data.serverSeq.value : this.serverSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalTaskException(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('occurrenceDate: $occurrenceDate, ')
          ..write('kind: $kind, ')
          ..write('newDate: $newDate, ')
          ..write('newStartTime: $newStartTime, ')
          ..write('newDurationMinutes: $newDurationMinutes, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    taskId,
    occurrenceDate,
    kind,
    newDate,
    newStartTime,
    newDurationMinutes,
    version,
    serverSeq,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalTaskException &&
          other.id == this.id &&
          other.taskId == this.taskId &&
          other.occurrenceDate == this.occurrenceDate &&
          other.kind == this.kind &&
          other.newDate == this.newDate &&
          other.newStartTime == this.newStartTime &&
          other.newDurationMinutes == this.newDurationMinutes &&
          other.version == this.version &&
          other.serverSeq == this.serverSeq &&
          other.updatedAt == this.updatedAt);
}

class TaskExceptionsCompanion extends UpdateCompanion<LocalTaskException> {
  final Value<String> id;
  final Value<String> taskId;
  final Value<String> occurrenceDate;
  final Value<String> kind;
  final Value<String?> newDate;
  final Value<int?> newStartTime;
  final Value<int?> newDurationMinutes;
  final Value<int?> version;
  final Value<int?> serverSeq;
  final Value<int?> updatedAt;
  final Value<int> rowid;
  const TaskExceptionsCompanion({
    this.id = const Value.absent(),
    this.taskId = const Value.absent(),
    this.occurrenceDate = const Value.absent(),
    this.kind = const Value.absent(),
    this.newDate = const Value.absent(),
    this.newStartTime = const Value.absent(),
    this.newDurationMinutes = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskExceptionsCompanion.insert({
    required String id,
    required String taskId,
    required String occurrenceDate,
    required String kind,
    this.newDate = const Value.absent(),
    this.newStartTime = const Value.absent(),
    this.newDurationMinutes = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       taskId = Value(taskId),
       occurrenceDate = Value(occurrenceDate),
       kind = Value(kind);
  static Insertable<LocalTaskException> custom({
    Expression<String>? id,
    Expression<String>? taskId,
    Expression<String>? occurrenceDate,
    Expression<String>? kind,
    Expression<String>? newDate,
    Expression<int>? newStartTime,
    Expression<int>? newDurationMinutes,
    Expression<int>? version,
    Expression<int>? serverSeq,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (taskId != null) 'task_id': taskId,
      if (occurrenceDate != null) 'occurrence_date': occurrenceDate,
      if (kind != null) 'kind': kind,
      if (newDate != null) 'new_date': newDate,
      if (newStartTime != null) 'new_start_time': newStartTime,
      if (newDurationMinutes != null)
        'new_duration_minutes': newDurationMinutes,
      if (version != null) 'version': version,
      if (serverSeq != null) 'server_seq': serverSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskExceptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? taskId,
    Value<String>? occurrenceDate,
    Value<String>? kind,
    Value<String?>? newDate,
    Value<int?>? newStartTime,
    Value<int?>? newDurationMinutes,
    Value<int?>? version,
    Value<int?>? serverSeq,
    Value<int?>? updatedAt,
    Value<int>? rowid,
  }) {
    return TaskExceptionsCompanion(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      occurrenceDate: occurrenceDate ?? this.occurrenceDate,
      kind: kind ?? this.kind,
      newDate: newDate ?? this.newDate,
      newStartTime: newStartTime ?? this.newStartTime,
      newDurationMinutes: newDurationMinutes ?? this.newDurationMinutes,
      version: version ?? this.version,
      serverSeq: serverSeq ?? this.serverSeq,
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
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (occurrenceDate.present) {
      map['occurrence_date'] = Variable<String>(occurrenceDate.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (newDate.present) {
      map['new_date'] = Variable<String>(newDate.value);
    }
    if (newStartTime.present) {
      map['new_start_time'] = Variable<int>(newStartTime.value);
    }
    if (newDurationMinutes.present) {
      map['new_duration_minutes'] = Variable<int>(newDurationMinutes.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (serverSeq.present) {
      map['server_seq'] = Variable<int>(serverSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskExceptionsCompanion(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('occurrenceDate: $occurrenceDate, ')
          ..write('kind: $kind, ')
          ..write('newDate: $newDate, ')
          ..write('newStartTime: $newStartTime, ')
          ..write('newDurationMinutes: $newDurationMinutes, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TaskCompletionsTable extends TaskCompletions
    with TableInfo<$TaskCompletionsTable, LocalTaskCompletion> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskCompletionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurrenceDateMeta = const VerificationMeta(
    'occurrenceDate',
  );
  @override
  late final GeneratedColumn<String> occurrenceDate = GeneratedColumn<String>(
    'occurrence_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<int> completedAt = GeneratedColumn<int>(
    'completed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pointsAwardedMeta = const VerificationMeta(
    'pointsAwarded',
  );
  @override
  late final GeneratedColumn<int> pointsAwarded = GeneratedColumn<int>(
    'points_awarded',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cupDateMeta = const VerificationMeta(
    'cupDate',
  );
  @override
  late final GeneratedColumn<String> cupDate = GeneratedColumn<String>(
    'cup_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _commentMeta = const VerificationMeta(
    'comment',
  );
  @override
  late final GeneratedColumn<String> comment = GeneratedColumn<String>(
    'comment',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _publishedAtMeta = const VerificationMeta(
    'publishedAt',
  );
  @override
  late final GeneratedColumn<int> publishedAt = GeneratedColumn<int>(
    'published_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _postIdMeta = const VerificationMeta('postId');
  @override
  late final GeneratedColumn<String> postId = GeneratedColumn<String>(
    'post_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hasPhotoMeta = const VerificationMeta(
    'hasPhoto',
  );
  @override
  late final GeneratedColumn<bool> hasPhoto = GeneratedColumn<bool>(
    'has_photo',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_photo" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _publishPendingMeta = const VerificationMeta(
    'publishPending',
  );
  @override
  late final GeneratedColumn<bool> publishPending = GeneratedColumn<bool>(
    'publish_pending',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("publish_pending" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverSeqMeta = const VerificationMeta(
    'serverSeq',
  );
  @override
  late final GeneratedColumn<int> serverSeq = GeneratedColumn<int>(
    'server_seq',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    taskId,
    occurrenceDate,
    completedAt,
    pointsAwarded,
    cupDate,
    comment,
    publishedAt,
    postId,
    hasPhoto,
    publishPending,
    version,
    serverSeq,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_completions';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalTaskCompletion> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    } else if (isInserting) {
      context.missing(_taskIdMeta);
    }
    if (data.containsKey('occurrence_date')) {
      context.handle(
        _occurrenceDateMeta,
        occurrenceDate.isAcceptableOrUnknown(
          data['occurrence_date']!,
          _occurrenceDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_occurrenceDateMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_completedAtMeta);
    }
    if (data.containsKey('points_awarded')) {
      context.handle(
        _pointsAwardedMeta,
        pointsAwarded.isAcceptableOrUnknown(
          data['points_awarded']!,
          _pointsAwardedMeta,
        ),
      );
    }
    if (data.containsKey('cup_date')) {
      context.handle(
        _cupDateMeta,
        cupDate.isAcceptableOrUnknown(data['cup_date']!, _cupDateMeta),
      );
    }
    if (data.containsKey('comment')) {
      context.handle(
        _commentMeta,
        comment.isAcceptableOrUnknown(data['comment']!, _commentMeta),
      );
    }
    if (data.containsKey('published_at')) {
      context.handle(
        _publishedAtMeta,
        publishedAt.isAcceptableOrUnknown(
          data['published_at']!,
          _publishedAtMeta,
        ),
      );
    }
    if (data.containsKey('post_id')) {
      context.handle(
        _postIdMeta,
        postId.isAcceptableOrUnknown(data['post_id']!, _postIdMeta),
      );
    }
    if (data.containsKey('has_photo')) {
      context.handle(
        _hasPhotoMeta,
        hasPhoto.isAcceptableOrUnknown(data['has_photo']!, _hasPhotoMeta),
      );
    }
    if (data.containsKey('publish_pending')) {
      context.handle(
        _publishPendingMeta,
        publishPending.isAcceptableOrUnknown(
          data['publish_pending']!,
          _publishPendingMeta,
        ),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('server_seq')) {
      context.handle(
        _serverSeqMeta,
        serverSeq.isAcceptableOrUnknown(data['server_seq']!, _serverSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalTaskCompletion map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalTaskCompletion(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      )!,
      occurrenceDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurrence_date'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_at'],
      )!,
      pointsAwarded: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}points_awarded'],
      ),
      cupDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cup_date'],
      ),
      comment: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comment'],
      ),
      publishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}published_at'],
      ),
      postId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}post_id'],
      ),
      hasPhoto: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_photo'],
      )!,
      publishPending: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}publish_pending'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      ),
      serverSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_seq'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $TaskCompletionsTable createAlias(String alias) {
    return $TaskCompletionsTable(attachedDatabase, alias);
  }
}

class LocalTaskCompletion extends DataClass
    implements Insertable<LocalTaskCompletion> {
  final String id;
  final String taskId;
  final String occurrenceDate;

  /// ms desde epoch UTC.
  final int completedAt;

  /// Copa que decidió el servidor (0 o 1, spec 007). Null = provisional: el
  /// servidor aún no ha visto el completado.
  final int? pointsAwarded;

  /// Día de copas `YYYY-MM-DD`: el del servidor o, en un completado local, el
  /// provisional con la zona del perfil. Null solo en filas anteriores a la
  /// versión 5 hasta que llega el `pull`.
  final String? cupDate;

  /// Parte social (spec 009, data-model.md "Base local drift v7"). Comentario
  /// del servidor o el escrito al completar.
  final String? comment;

  /// Momento de la publicación (ms UTC), del servidor; null = no publicado.
  final int? publishedAt;

  /// Id de la publicación ("Ver publicación"), del servidor.
  final String? postId;

  /// El completado tiene foto, del servidor.
  final bool hasPhoto;

  /// Solo local: intención de publicar aún sin respuesta del servidor. Se
  /// apaga al llegar la fila del servidor (`pull` o resultado del `push`).
  final bool publishPending;
  final int? version;
  final int? serverSeq;
  final int? updatedAt;
  const LocalTaskCompletion({
    required this.id,
    required this.taskId,
    required this.occurrenceDate,
    required this.completedAt,
    this.pointsAwarded,
    this.cupDate,
    this.comment,
    this.publishedAt,
    this.postId,
    required this.hasPhoto,
    required this.publishPending,
    this.version,
    this.serverSeq,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['task_id'] = Variable<String>(taskId);
    map['occurrence_date'] = Variable<String>(occurrenceDate);
    map['completed_at'] = Variable<int>(completedAt);
    if (!nullToAbsent || pointsAwarded != null) {
      map['points_awarded'] = Variable<int>(pointsAwarded);
    }
    if (!nullToAbsent || cupDate != null) {
      map['cup_date'] = Variable<String>(cupDate);
    }
    if (!nullToAbsent || comment != null) {
      map['comment'] = Variable<String>(comment);
    }
    if (!nullToAbsent || publishedAt != null) {
      map['published_at'] = Variable<int>(publishedAt);
    }
    if (!nullToAbsent || postId != null) {
      map['post_id'] = Variable<String>(postId);
    }
    map['has_photo'] = Variable<bool>(hasPhoto);
    map['publish_pending'] = Variable<bool>(publishPending);
    if (!nullToAbsent || version != null) {
      map['version'] = Variable<int>(version);
    }
    if (!nullToAbsent || serverSeq != null) {
      map['server_seq'] = Variable<int>(serverSeq);
    }
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    return map;
  }

  TaskCompletionsCompanion toCompanion(bool nullToAbsent) {
    return TaskCompletionsCompanion(
      id: Value(id),
      taskId: Value(taskId),
      occurrenceDate: Value(occurrenceDate),
      completedAt: Value(completedAt),
      pointsAwarded: pointsAwarded == null && nullToAbsent
          ? const Value.absent()
          : Value(pointsAwarded),
      cupDate: cupDate == null && nullToAbsent
          ? const Value.absent()
          : Value(cupDate),
      comment: comment == null && nullToAbsent
          ? const Value.absent()
          : Value(comment),
      publishedAt: publishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(publishedAt),
      postId: postId == null && nullToAbsent
          ? const Value.absent()
          : Value(postId),
      hasPhoto: Value(hasPhoto),
      publishPending: Value(publishPending),
      version: version == null && nullToAbsent
          ? const Value.absent()
          : Value(version),
      serverSeq: serverSeq == null && nullToAbsent
          ? const Value.absent()
          : Value(serverSeq),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory LocalTaskCompletion.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalTaskCompletion(
      id: serializer.fromJson<String>(json['id']),
      taskId: serializer.fromJson<String>(json['taskId']),
      occurrenceDate: serializer.fromJson<String>(json['occurrenceDate']),
      completedAt: serializer.fromJson<int>(json['completedAt']),
      pointsAwarded: serializer.fromJson<int?>(json['pointsAwarded']),
      cupDate: serializer.fromJson<String?>(json['cupDate']),
      comment: serializer.fromJson<String?>(json['comment']),
      publishedAt: serializer.fromJson<int?>(json['publishedAt']),
      postId: serializer.fromJson<String?>(json['postId']),
      hasPhoto: serializer.fromJson<bool>(json['hasPhoto']),
      publishPending: serializer.fromJson<bool>(json['publishPending']),
      version: serializer.fromJson<int?>(json['version']),
      serverSeq: serializer.fromJson<int?>(json['serverSeq']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'taskId': serializer.toJson<String>(taskId),
      'occurrenceDate': serializer.toJson<String>(occurrenceDate),
      'completedAt': serializer.toJson<int>(completedAt),
      'pointsAwarded': serializer.toJson<int?>(pointsAwarded),
      'cupDate': serializer.toJson<String?>(cupDate),
      'comment': serializer.toJson<String?>(comment),
      'publishedAt': serializer.toJson<int?>(publishedAt),
      'postId': serializer.toJson<String?>(postId),
      'hasPhoto': serializer.toJson<bool>(hasPhoto),
      'publishPending': serializer.toJson<bool>(publishPending),
      'version': serializer.toJson<int?>(version),
      'serverSeq': serializer.toJson<int?>(serverSeq),
      'updatedAt': serializer.toJson<int?>(updatedAt),
    };
  }

  LocalTaskCompletion copyWith({
    String? id,
    String? taskId,
    String? occurrenceDate,
    int? completedAt,
    Value<int?> pointsAwarded = const Value.absent(),
    Value<String?> cupDate = const Value.absent(),
    Value<String?> comment = const Value.absent(),
    Value<int?> publishedAt = const Value.absent(),
    Value<String?> postId = const Value.absent(),
    bool? hasPhoto,
    bool? publishPending,
    Value<int?> version = const Value.absent(),
    Value<int?> serverSeq = const Value.absent(),
    Value<int?> updatedAt = const Value.absent(),
  }) => LocalTaskCompletion(
    id: id ?? this.id,
    taskId: taskId ?? this.taskId,
    occurrenceDate: occurrenceDate ?? this.occurrenceDate,
    completedAt: completedAt ?? this.completedAt,
    pointsAwarded: pointsAwarded.present
        ? pointsAwarded.value
        : this.pointsAwarded,
    cupDate: cupDate.present ? cupDate.value : this.cupDate,
    comment: comment.present ? comment.value : this.comment,
    publishedAt: publishedAt.present ? publishedAt.value : this.publishedAt,
    postId: postId.present ? postId.value : this.postId,
    hasPhoto: hasPhoto ?? this.hasPhoto,
    publishPending: publishPending ?? this.publishPending,
    version: version.present ? version.value : this.version,
    serverSeq: serverSeq.present ? serverSeq.value : this.serverSeq,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  LocalTaskCompletion copyWithCompanion(TaskCompletionsCompanion data) {
    return LocalTaskCompletion(
      id: data.id.present ? data.id.value : this.id,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      occurrenceDate: data.occurrenceDate.present
          ? data.occurrenceDate.value
          : this.occurrenceDate,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      pointsAwarded: data.pointsAwarded.present
          ? data.pointsAwarded.value
          : this.pointsAwarded,
      cupDate: data.cupDate.present ? data.cupDate.value : this.cupDate,
      comment: data.comment.present ? data.comment.value : this.comment,
      publishedAt: data.publishedAt.present
          ? data.publishedAt.value
          : this.publishedAt,
      postId: data.postId.present ? data.postId.value : this.postId,
      hasPhoto: data.hasPhoto.present ? data.hasPhoto.value : this.hasPhoto,
      publishPending: data.publishPending.present
          ? data.publishPending.value
          : this.publishPending,
      version: data.version.present ? data.version.value : this.version,
      serverSeq: data.serverSeq.present ? data.serverSeq.value : this.serverSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalTaskCompletion(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('occurrenceDate: $occurrenceDate, ')
          ..write('completedAt: $completedAt, ')
          ..write('pointsAwarded: $pointsAwarded, ')
          ..write('cupDate: $cupDate, ')
          ..write('comment: $comment, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('postId: $postId, ')
          ..write('hasPhoto: $hasPhoto, ')
          ..write('publishPending: $publishPending, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    taskId,
    occurrenceDate,
    completedAt,
    pointsAwarded,
    cupDate,
    comment,
    publishedAt,
    postId,
    hasPhoto,
    publishPending,
    version,
    serverSeq,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalTaskCompletion &&
          other.id == this.id &&
          other.taskId == this.taskId &&
          other.occurrenceDate == this.occurrenceDate &&
          other.completedAt == this.completedAt &&
          other.pointsAwarded == this.pointsAwarded &&
          other.cupDate == this.cupDate &&
          other.comment == this.comment &&
          other.publishedAt == this.publishedAt &&
          other.postId == this.postId &&
          other.hasPhoto == this.hasPhoto &&
          other.publishPending == this.publishPending &&
          other.version == this.version &&
          other.serverSeq == this.serverSeq &&
          other.updatedAt == this.updatedAt);
}

class TaskCompletionsCompanion extends UpdateCompanion<LocalTaskCompletion> {
  final Value<String> id;
  final Value<String> taskId;
  final Value<String> occurrenceDate;
  final Value<int> completedAt;
  final Value<int?> pointsAwarded;
  final Value<String?> cupDate;
  final Value<String?> comment;
  final Value<int?> publishedAt;
  final Value<String?> postId;
  final Value<bool> hasPhoto;
  final Value<bool> publishPending;
  final Value<int?> version;
  final Value<int?> serverSeq;
  final Value<int?> updatedAt;
  final Value<int> rowid;
  const TaskCompletionsCompanion({
    this.id = const Value.absent(),
    this.taskId = const Value.absent(),
    this.occurrenceDate = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.pointsAwarded = const Value.absent(),
    this.cupDate = const Value.absent(),
    this.comment = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.postId = const Value.absent(),
    this.hasPhoto = const Value.absent(),
    this.publishPending = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskCompletionsCompanion.insert({
    required String id,
    required String taskId,
    required String occurrenceDate,
    required int completedAt,
    this.pointsAwarded = const Value.absent(),
    this.cupDate = const Value.absent(),
    this.comment = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.postId = const Value.absent(),
    this.hasPhoto = const Value.absent(),
    this.publishPending = const Value.absent(),
    this.version = const Value.absent(),
    this.serverSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       taskId = Value(taskId),
       occurrenceDate = Value(occurrenceDate),
       completedAt = Value(completedAt);
  static Insertable<LocalTaskCompletion> custom({
    Expression<String>? id,
    Expression<String>? taskId,
    Expression<String>? occurrenceDate,
    Expression<int>? completedAt,
    Expression<int>? pointsAwarded,
    Expression<String>? cupDate,
    Expression<String>? comment,
    Expression<int>? publishedAt,
    Expression<String>? postId,
    Expression<bool>? hasPhoto,
    Expression<bool>? publishPending,
    Expression<int>? version,
    Expression<int>? serverSeq,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (taskId != null) 'task_id': taskId,
      if (occurrenceDate != null) 'occurrence_date': occurrenceDate,
      if (completedAt != null) 'completed_at': completedAt,
      if (pointsAwarded != null) 'points_awarded': pointsAwarded,
      if (cupDate != null) 'cup_date': cupDate,
      if (comment != null) 'comment': comment,
      if (publishedAt != null) 'published_at': publishedAt,
      if (postId != null) 'post_id': postId,
      if (hasPhoto != null) 'has_photo': hasPhoto,
      if (publishPending != null) 'publish_pending': publishPending,
      if (version != null) 'version': version,
      if (serverSeq != null) 'server_seq': serverSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskCompletionsCompanion copyWith({
    Value<String>? id,
    Value<String>? taskId,
    Value<String>? occurrenceDate,
    Value<int>? completedAt,
    Value<int?>? pointsAwarded,
    Value<String?>? cupDate,
    Value<String?>? comment,
    Value<int?>? publishedAt,
    Value<String?>? postId,
    Value<bool>? hasPhoto,
    Value<bool>? publishPending,
    Value<int?>? version,
    Value<int?>? serverSeq,
    Value<int?>? updatedAt,
    Value<int>? rowid,
  }) {
    return TaskCompletionsCompanion(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      occurrenceDate: occurrenceDate ?? this.occurrenceDate,
      completedAt: completedAt ?? this.completedAt,
      pointsAwarded: pointsAwarded ?? this.pointsAwarded,
      cupDate: cupDate ?? this.cupDate,
      comment: comment ?? this.comment,
      publishedAt: publishedAt ?? this.publishedAt,
      postId: postId ?? this.postId,
      hasPhoto: hasPhoto ?? this.hasPhoto,
      publishPending: publishPending ?? this.publishPending,
      version: version ?? this.version,
      serverSeq: serverSeq ?? this.serverSeq,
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
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (occurrenceDate.present) {
      map['occurrence_date'] = Variable<String>(occurrenceDate.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(completedAt.value);
    }
    if (pointsAwarded.present) {
      map['points_awarded'] = Variable<int>(pointsAwarded.value);
    }
    if (cupDate.present) {
      map['cup_date'] = Variable<String>(cupDate.value);
    }
    if (comment.present) {
      map['comment'] = Variable<String>(comment.value);
    }
    if (publishedAt.present) {
      map['published_at'] = Variable<int>(publishedAt.value);
    }
    if (postId.present) {
      map['post_id'] = Variable<String>(postId.value);
    }
    if (hasPhoto.present) {
      map['has_photo'] = Variable<bool>(hasPhoto.value);
    }
    if (publishPending.present) {
      map['publish_pending'] = Variable<bool>(publishPending.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (serverSeq.present) {
      map['server_seq'] = Variable<int>(serverSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskCompletionsCompanion(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('occurrenceDate: $occurrenceDate, ')
          ..write('completedAt: $completedAt, ')
          ..write('pointsAwarded: $pointsAwarded, ')
          ..write('cupDate: $cupDate, ')
          ..write('comment: $comment, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('postId: $postId, ')
          ..write('hasPhoto: $hasPhoto, ')
          ..write('publishPending: $publishPending, ')
          ..write('version: $version, ')
          ..write('serverSeq: $serverSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ScheduledAlarmsTable extends ScheduledAlarms
    with TableInfo<$ScheduledAlarmsTable, LocalScheduledAlarm> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduledAlarmsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _notificationIdMeta = const VerificationMeta(
    'notificationId',
  );
  @override
  late final GeneratedColumn<int> notificationId = GeneratedColumn<int>(
    'notification_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurrenceDateMeta = const VerificationMeta(
    'occurrenceDate',
  );
  @override
  late final GeneratedColumn<String> occurrenceDate = GeneratedColumn<String>(
    'occurrence_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fireAtMeta = const VerificationMeta('fireAt');
  @override
  late final GeneratedColumn<int> fireAt = GeneratedColumn<int>(
    'fire_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firedAtMeta = const VerificationMeta(
    'firedAt',
  );
  @override
  late final GeneratedColumn<int> firedAt = GeneratedColumn<int>(
    'fired_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    notificationId,
    taskId,
    occurrenceDate,
    fireAt,
    title,
    body,
    firedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scheduled_alarms';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalScheduledAlarm> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('notification_id')) {
      context.handle(
        _notificationIdMeta,
        notificationId.isAcceptableOrUnknown(
          data['notification_id']!,
          _notificationIdMeta,
        ),
      );
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    } else if (isInserting) {
      context.missing(_taskIdMeta);
    }
    if (data.containsKey('occurrence_date')) {
      context.handle(
        _occurrenceDateMeta,
        occurrenceDate.isAcceptableOrUnknown(
          data['occurrence_date']!,
          _occurrenceDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_occurrenceDateMeta);
    }
    if (data.containsKey('fire_at')) {
      context.handle(
        _fireAtMeta,
        fireAt.isAcceptableOrUnknown(data['fire_at']!, _fireAtMeta),
      );
    } else if (isInserting) {
      context.missing(_fireAtMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('fired_at')) {
      context.handle(
        _firedAtMeta,
        firedAt.isAcceptableOrUnknown(data['fired_at']!, _firedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {notificationId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {taskId, occurrenceDate},
  ];
  @override
  LocalScheduledAlarm map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalScheduledAlarm(
      notificationId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}notification_id'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      )!,
      occurrenceDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurrence_date'],
      )!,
      fireAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fire_at'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      firedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fired_at'],
      ),
    );
  }

  @override
  $ScheduledAlarmsTable createAlias(String alias) {
    return $ScheduledAlarmsTable(attachedDatabase, alias);
  }
}

class LocalScheduledAlarm extends DataClass
    implements Insertable<LocalScheduledAlarm> {
  /// Id de la notificación del sistema.
  final int notificationId;
  final String taskId;
  final String occurrenceDate;

  /// ms desde epoch UTC.
  final int fireAt;
  final String title;
  final String body;

  /// Escritorio: ms UTC en que ya se mostró; null = pendiente.
  final int? firedAt;
  const LocalScheduledAlarm({
    required this.notificationId,
    required this.taskId,
    required this.occurrenceDate,
    required this.fireAt,
    required this.title,
    required this.body,
    this.firedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['notification_id'] = Variable<int>(notificationId);
    map['task_id'] = Variable<String>(taskId);
    map['occurrence_date'] = Variable<String>(occurrenceDate);
    map['fire_at'] = Variable<int>(fireAt);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    if (!nullToAbsent || firedAt != null) {
      map['fired_at'] = Variable<int>(firedAt);
    }
    return map;
  }

  ScheduledAlarmsCompanion toCompanion(bool nullToAbsent) {
    return ScheduledAlarmsCompanion(
      notificationId: Value(notificationId),
      taskId: Value(taskId),
      occurrenceDate: Value(occurrenceDate),
      fireAt: Value(fireAt),
      title: Value(title),
      body: Value(body),
      firedAt: firedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(firedAt),
    );
  }

  factory LocalScheduledAlarm.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalScheduledAlarm(
      notificationId: serializer.fromJson<int>(json['notificationId']),
      taskId: serializer.fromJson<String>(json['taskId']),
      occurrenceDate: serializer.fromJson<String>(json['occurrenceDate']),
      fireAt: serializer.fromJson<int>(json['fireAt']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      firedAt: serializer.fromJson<int?>(json['firedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'notificationId': serializer.toJson<int>(notificationId),
      'taskId': serializer.toJson<String>(taskId),
      'occurrenceDate': serializer.toJson<String>(occurrenceDate),
      'fireAt': serializer.toJson<int>(fireAt),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'firedAt': serializer.toJson<int?>(firedAt),
    };
  }

  LocalScheduledAlarm copyWith({
    int? notificationId,
    String? taskId,
    String? occurrenceDate,
    int? fireAt,
    String? title,
    String? body,
    Value<int?> firedAt = const Value.absent(),
  }) => LocalScheduledAlarm(
    notificationId: notificationId ?? this.notificationId,
    taskId: taskId ?? this.taskId,
    occurrenceDate: occurrenceDate ?? this.occurrenceDate,
    fireAt: fireAt ?? this.fireAt,
    title: title ?? this.title,
    body: body ?? this.body,
    firedAt: firedAt.present ? firedAt.value : this.firedAt,
  );
  LocalScheduledAlarm copyWithCompanion(ScheduledAlarmsCompanion data) {
    return LocalScheduledAlarm(
      notificationId: data.notificationId.present
          ? data.notificationId.value
          : this.notificationId,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      occurrenceDate: data.occurrenceDate.present
          ? data.occurrenceDate.value
          : this.occurrenceDate,
      fireAt: data.fireAt.present ? data.fireAt.value : this.fireAt,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      firedAt: data.firedAt.present ? data.firedAt.value : this.firedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalScheduledAlarm(')
          ..write('notificationId: $notificationId, ')
          ..write('taskId: $taskId, ')
          ..write('occurrenceDate: $occurrenceDate, ')
          ..write('fireAt: $fireAt, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('firedAt: $firedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    notificationId,
    taskId,
    occurrenceDate,
    fireAt,
    title,
    body,
    firedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalScheduledAlarm &&
          other.notificationId == this.notificationId &&
          other.taskId == this.taskId &&
          other.occurrenceDate == this.occurrenceDate &&
          other.fireAt == this.fireAt &&
          other.title == this.title &&
          other.body == this.body &&
          other.firedAt == this.firedAt);
}

class ScheduledAlarmsCompanion extends UpdateCompanion<LocalScheduledAlarm> {
  final Value<int> notificationId;
  final Value<String> taskId;
  final Value<String> occurrenceDate;
  final Value<int> fireAt;
  final Value<String> title;
  final Value<String> body;
  final Value<int?> firedAt;
  const ScheduledAlarmsCompanion({
    this.notificationId = const Value.absent(),
    this.taskId = const Value.absent(),
    this.occurrenceDate = const Value.absent(),
    this.fireAt = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.firedAt = const Value.absent(),
  });
  ScheduledAlarmsCompanion.insert({
    this.notificationId = const Value.absent(),
    required String taskId,
    required String occurrenceDate,
    required int fireAt,
    required String title,
    required String body,
    this.firedAt = const Value.absent(),
  }) : taskId = Value(taskId),
       occurrenceDate = Value(occurrenceDate),
       fireAt = Value(fireAt),
       title = Value(title),
       body = Value(body);
  static Insertable<LocalScheduledAlarm> custom({
    Expression<int>? notificationId,
    Expression<String>? taskId,
    Expression<String>? occurrenceDate,
    Expression<int>? fireAt,
    Expression<String>? title,
    Expression<String>? body,
    Expression<int>? firedAt,
  }) {
    return RawValuesInsertable({
      if (notificationId != null) 'notification_id': notificationId,
      if (taskId != null) 'task_id': taskId,
      if (occurrenceDate != null) 'occurrence_date': occurrenceDate,
      if (fireAt != null) 'fire_at': fireAt,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (firedAt != null) 'fired_at': firedAt,
    });
  }

  ScheduledAlarmsCompanion copyWith({
    Value<int>? notificationId,
    Value<String>? taskId,
    Value<String>? occurrenceDate,
    Value<int>? fireAt,
    Value<String>? title,
    Value<String>? body,
    Value<int?>? firedAt,
  }) {
    return ScheduledAlarmsCompanion(
      notificationId: notificationId ?? this.notificationId,
      taskId: taskId ?? this.taskId,
      occurrenceDate: occurrenceDate ?? this.occurrenceDate,
      fireAt: fireAt ?? this.fireAt,
      title: title ?? this.title,
      body: body ?? this.body,
      firedAt: firedAt ?? this.firedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (notificationId.present) {
      map['notification_id'] = Variable<int>(notificationId.value);
    }
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (occurrenceDate.present) {
      map['occurrence_date'] = Variable<String>(occurrenceDate.value);
    }
    if (fireAt.present) {
      map['fire_at'] = Variable<int>(fireAt.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (firedAt.present) {
      map['fired_at'] = Variable<int>(firedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledAlarmsCompanion(')
          ..write('notificationId: $notificationId, ')
          ..write('taskId: $taskId, ')
          ..write('occurrenceDate: $occurrenceDate, ')
          ..write('fireAt: $fireAt, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('firedAt: $firedAt')
          ..write(')'))
        .toString();
  }
}

class $SyncOutboxTable extends SyncOutbox
    with TableInfo<$SyncOutboxTable, SyncOutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _changeIdMeta = const VerificationMeta(
    'changeId',
  );
  @override
  late final GeneratedColumn<String> changeId = GeneratedColumn<String>(
    'change_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _entityMeta = const VerificationMeta('entity');
  @override
  late final GeneratedColumn<String> entity = GeneratedColumn<String>(
    'entity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rowIdMeta = const VerificationMeta('rowId');
  @override
  late final GeneratedColumn<String> rowId = GeneratedColumn<String>(
    'row_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _opMeta = const VerificationMeta('op');
  @override
  late final GeneratedColumn<String> op = GeneratedColumn<String>(
    'op',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseVersionMeta = const VerificationMeta(
    'baseVersion',
  );
  @override
  late final GeneratedColumn<int> baseVersion = GeneratedColumn<int>(
    'base_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    seq,
    changeId,
    entity,
    rowId,
    op,
    baseVersion,
    payload,
    createdAt,
    attempts,
    lastError,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncOutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('change_id')) {
      context.handle(
        _changeIdMeta,
        changeId.isAcceptableOrUnknown(data['change_id']!, _changeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_changeIdMeta);
    }
    if (data.containsKey('entity')) {
      context.handle(
        _entityMeta,
        entity.isAcceptableOrUnknown(data['entity']!, _entityMeta),
      );
    } else if (isInserting) {
      context.missing(_entityMeta);
    }
    if (data.containsKey('row_id')) {
      context.handle(
        _rowIdMeta,
        rowId.isAcceptableOrUnknown(data['row_id']!, _rowIdMeta),
      );
    } else if (isInserting) {
      context.missing(_rowIdMeta);
    }
    if (data.containsKey('op')) {
      context.handle(_opMeta, op.isAcceptableOrUnknown(data['op']!, _opMeta));
    } else if (isInserting) {
      context.missing(_opMeta);
    }
    if (data.containsKey('base_version')) {
      context.handle(
        _baseVersionMeta,
        baseVersion.isAcceptableOrUnknown(
          data['base_version']!,
          _baseVersionMeta,
        ),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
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
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {seq};
  @override
  SyncOutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncOutboxData(
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      changeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}change_id'],
      )!,
      entity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity'],
      )!,
      rowId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}row_id'],
      )!,
      op: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}op'],
      )!,
      baseVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_version'],
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
    );
  }

  @override
  $SyncOutboxTable createAlias(String alias) {
    return $SyncOutboxTable(attachedDatabase, alias);
  }
}

class SyncOutboxData extends DataClass implements Insertable<SyncOutboxData> {
  final int seq;
  final String changeId;
  final String entity;
  final String rowId;

  /// `upsert` | `delete`.
  final String op;
  final int? baseVersion;

  /// JSON del `*Input`; null en `delete`.
  final String? payload;
  final int createdAt;

  /// > 0 = ya se envió alguna vez: inmutable.
  final int attempts;
  final String? lastError;
  const SyncOutboxData({
    required this.seq,
    required this.changeId,
    required this.entity,
    required this.rowId,
    required this.op,
    this.baseVersion,
    this.payload,
    required this.createdAt,
    required this.attempts,
    this.lastError,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['seq'] = Variable<int>(seq);
    map['change_id'] = Variable<String>(changeId);
    map['entity'] = Variable<String>(entity);
    map['row_id'] = Variable<String>(rowId);
    map['op'] = Variable<String>(op);
    if (!nullToAbsent || baseVersion != null) {
      map['base_version'] = Variable<int>(baseVersion);
    }
    if (!nullToAbsent || payload != null) {
      map['payload'] = Variable<String>(payload);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['attempts'] = Variable<int>(attempts);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    return map;
  }

  SyncOutboxCompanion toCompanion(bool nullToAbsent) {
    return SyncOutboxCompanion(
      seq: Value(seq),
      changeId: Value(changeId),
      entity: Value(entity),
      rowId: Value(rowId),
      op: Value(op),
      baseVersion: baseVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(baseVersion),
      payload: payload == null && nullToAbsent
          ? const Value.absent()
          : Value(payload),
      createdAt: Value(createdAt),
      attempts: Value(attempts),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
    );
  }

  factory SyncOutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncOutboxData(
      seq: serializer.fromJson<int>(json['seq']),
      changeId: serializer.fromJson<String>(json['changeId']),
      entity: serializer.fromJson<String>(json['entity']),
      rowId: serializer.fromJson<String>(json['rowId']),
      op: serializer.fromJson<String>(json['op']),
      baseVersion: serializer.fromJson<int?>(json['baseVersion']),
      payload: serializer.fromJson<String?>(json['payload']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      attempts: serializer.fromJson<int>(json['attempts']),
      lastError: serializer.fromJson<String?>(json['lastError']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'seq': serializer.toJson<int>(seq),
      'changeId': serializer.toJson<String>(changeId),
      'entity': serializer.toJson<String>(entity),
      'rowId': serializer.toJson<String>(rowId),
      'op': serializer.toJson<String>(op),
      'baseVersion': serializer.toJson<int?>(baseVersion),
      'payload': serializer.toJson<String?>(payload),
      'createdAt': serializer.toJson<int>(createdAt),
      'attempts': serializer.toJson<int>(attempts),
      'lastError': serializer.toJson<String?>(lastError),
    };
  }

  SyncOutboxData copyWith({
    int? seq,
    String? changeId,
    String? entity,
    String? rowId,
    String? op,
    Value<int?> baseVersion = const Value.absent(),
    Value<String?> payload = const Value.absent(),
    int? createdAt,
    int? attempts,
    Value<String?> lastError = const Value.absent(),
  }) => SyncOutboxData(
    seq: seq ?? this.seq,
    changeId: changeId ?? this.changeId,
    entity: entity ?? this.entity,
    rowId: rowId ?? this.rowId,
    op: op ?? this.op,
    baseVersion: baseVersion.present ? baseVersion.value : this.baseVersion,
    payload: payload.present ? payload.value : this.payload,
    createdAt: createdAt ?? this.createdAt,
    attempts: attempts ?? this.attempts,
    lastError: lastError.present ? lastError.value : this.lastError,
  );
  SyncOutboxData copyWithCompanion(SyncOutboxCompanion data) {
    return SyncOutboxData(
      seq: data.seq.present ? data.seq.value : this.seq,
      changeId: data.changeId.present ? data.changeId.value : this.changeId,
      entity: data.entity.present ? data.entity.value : this.entity,
      rowId: data.rowId.present ? data.rowId.value : this.rowId,
      op: data.op.present ? data.op.value : this.op,
      baseVersion: data.baseVersion.present
          ? data.baseVersion.value
          : this.baseVersion,
      payload: data.payload.present ? data.payload.value : this.payload,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxData(')
          ..write('seq: $seq, ')
          ..write('changeId: $changeId, ')
          ..write('entity: $entity, ')
          ..write('rowId: $rowId, ')
          ..write('op: $op, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payload: $payload, ')
          ..write('createdAt: $createdAt, ')
          ..write('attempts: $attempts, ')
          ..write('lastError: $lastError')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    seq,
    changeId,
    entity,
    rowId,
    op,
    baseVersion,
    payload,
    createdAt,
    attempts,
    lastError,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncOutboxData &&
          other.seq == this.seq &&
          other.changeId == this.changeId &&
          other.entity == this.entity &&
          other.rowId == this.rowId &&
          other.op == this.op &&
          other.baseVersion == this.baseVersion &&
          other.payload == this.payload &&
          other.createdAt == this.createdAt &&
          other.attempts == this.attempts &&
          other.lastError == this.lastError);
}

class SyncOutboxCompanion extends UpdateCompanion<SyncOutboxData> {
  final Value<int> seq;
  final Value<String> changeId;
  final Value<String> entity;
  final Value<String> rowId;
  final Value<String> op;
  final Value<int?> baseVersion;
  final Value<String?> payload;
  final Value<int> createdAt;
  final Value<int> attempts;
  final Value<String?> lastError;
  const SyncOutboxCompanion({
    this.seq = const Value.absent(),
    this.changeId = const Value.absent(),
    this.entity = const Value.absent(),
    this.rowId = const Value.absent(),
    this.op = const Value.absent(),
    this.baseVersion = const Value.absent(),
    this.payload = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.attempts = const Value.absent(),
    this.lastError = const Value.absent(),
  });
  SyncOutboxCompanion.insert({
    this.seq = const Value.absent(),
    required String changeId,
    required String entity,
    required String rowId,
    required String op,
    this.baseVersion = const Value.absent(),
    this.payload = const Value.absent(),
    required int createdAt,
    this.attempts = const Value.absent(),
    this.lastError = const Value.absent(),
  }) : changeId = Value(changeId),
       entity = Value(entity),
       rowId = Value(rowId),
       op = Value(op),
       createdAt = Value(createdAt);
  static Insertable<SyncOutboxData> custom({
    Expression<int>? seq,
    Expression<String>? changeId,
    Expression<String>? entity,
    Expression<String>? rowId,
    Expression<String>? op,
    Expression<int>? baseVersion,
    Expression<String>? payload,
    Expression<int>? createdAt,
    Expression<int>? attempts,
    Expression<String>? lastError,
  }) {
    return RawValuesInsertable({
      if (seq != null) 'seq': seq,
      if (changeId != null) 'change_id': changeId,
      if (entity != null) 'entity': entity,
      if (rowId != null) 'row_id': rowId,
      if (op != null) 'op': op,
      if (baseVersion != null) 'base_version': baseVersion,
      if (payload != null) 'payload': payload,
      if (createdAt != null) 'created_at': createdAt,
      if (attempts != null) 'attempts': attempts,
      if (lastError != null) 'last_error': lastError,
    });
  }

  SyncOutboxCompanion copyWith({
    Value<int>? seq,
    Value<String>? changeId,
    Value<String>? entity,
    Value<String>? rowId,
    Value<String>? op,
    Value<int?>? baseVersion,
    Value<String?>? payload,
    Value<int>? createdAt,
    Value<int>? attempts,
    Value<String?>? lastError,
  }) {
    return SyncOutboxCompanion(
      seq: seq ?? this.seq,
      changeId: changeId ?? this.changeId,
      entity: entity ?? this.entity,
      rowId: rowId ?? this.rowId,
      op: op ?? this.op,
      baseVersion: baseVersion ?? this.baseVersion,
      payload: payload ?? this.payload,
      createdAt: createdAt ?? this.createdAt,
      attempts: attempts ?? this.attempts,
      lastError: lastError ?? this.lastError,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (changeId.present) {
      map['change_id'] = Variable<String>(changeId.value);
    }
    if (entity.present) {
      map['entity'] = Variable<String>(entity.value);
    }
    if (rowId.present) {
      map['row_id'] = Variable<String>(rowId.value);
    }
    if (op.present) {
      map['op'] = Variable<String>(op.value);
    }
    if (baseVersion.present) {
      map['base_version'] = Variable<int>(baseVersion.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxCompanion(')
          ..write('seq: $seq, ')
          ..write('changeId: $changeId, ')
          ..write('entity: $entity, ')
          ..write('rowId: $rowId, ')
          ..write('op: $op, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payload: $payload, ')
          ..write('createdAt: $createdAt, ')
          ..write('attempts: $attempts, ')
          ..write('lastError: $lastError')
          ..write(')'))
        .toString();
  }
}

class $SyncStateTable extends SyncState
    with TableInfo<$SyncStateTable, SyncStateData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ownerUserIdMeta = const VerificationMeta(
    'ownerUserId',
  );
  @override
  late final GeneratedColumn<String> ownerUserId = GeneratedColumn<String>(
    'owner_user_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cursorMeta = const VerificationMeta('cursor');
  @override
  late final GeneratedColumn<int> cursor = GeneratedColumn<int>(
    'cursor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _schemaVersionMeta = const VerificationMeta(
    'schemaVersion',
  );
  @override
  late final GeneratedColumn<int> schemaVersion = GeneratedColumn<int>(
    'schema_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastSyncAtMeta = const VerificationMeta(
    'lastSyncAt',
  );
  @override
  late final GeneratedColumn<int> lastSyncAt = GeneratedColumn<int>(
    'last_sync_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _generationMeta = const VerificationMeta(
    'generation',
  );
  @override
  late final GeneratedColumn<String> generation = GeneratedColumn<String>(
    'generation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    ownerUserId,
    cursor,
    schemaVersion,
    lastSyncAt,
    generation,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncStateData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('owner_user_id')) {
      context.handle(
        _ownerUserIdMeta,
        ownerUserId.isAcceptableOrUnknown(
          data['owner_user_id']!,
          _ownerUserIdMeta,
        ),
      );
    }
    if (data.containsKey('cursor')) {
      context.handle(
        _cursorMeta,
        cursor.isAcceptableOrUnknown(data['cursor']!, _cursorMeta),
      );
    }
    if (data.containsKey('schema_version')) {
      context.handle(
        _schemaVersionMeta,
        schemaVersion.isAcceptableOrUnknown(
          data['schema_version']!,
          _schemaVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_schemaVersionMeta);
    }
    if (data.containsKey('last_sync_at')) {
      context.handle(
        _lastSyncAtMeta,
        lastSyncAt.isAcceptableOrUnknown(
          data['last_sync_at']!,
          _lastSyncAtMeta,
        ),
      );
    }
    if (data.containsKey('generation')) {
      context.handle(
        _generationMeta,
        generation.isAcceptableOrUnknown(data['generation']!, _generationMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncStateData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      ownerUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_user_id'],
      ),
      cursor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cursor'],
      )!,
      schemaVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}schema_version'],
      )!,
      lastSyncAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_sync_at'],
      ),
      generation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}generation'],
      ),
    );
  }

  @override
  $SyncStateTable createAlias(String alias) {
    return $SyncStateTable(attachedDatabase, alias);
  }
}

class SyncStateData extends DataClass implements Insertable<SyncStateData> {
  final int id;
  final String? ownerUserId;
  final int cursor;
  final int schemaVersion;
  final int? lastSyncAt;

  /// Generación de la base local: valor aleatorio nuevo cada vez que se vacía
  /// (cierre de sesión, otro dueño o cambio de versión del esquema). El motor
  /// lo comprueba antes de cada escritura para descartar ciclos de una
  /// generación anterior, aunque el dueño sea el mismo. Null solo en una base
  /// migrada de la versión 1 hasta el siguiente `ensureOwner`.
  final String? generation;
  const SyncStateData({
    required this.id,
    this.ownerUserId,
    required this.cursor,
    required this.schemaVersion,
    this.lastSyncAt,
    this.generation,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || ownerUserId != null) {
      map['owner_user_id'] = Variable<String>(ownerUserId);
    }
    map['cursor'] = Variable<int>(cursor);
    map['schema_version'] = Variable<int>(schemaVersion);
    if (!nullToAbsent || lastSyncAt != null) {
      map['last_sync_at'] = Variable<int>(lastSyncAt);
    }
    if (!nullToAbsent || generation != null) {
      map['generation'] = Variable<String>(generation);
    }
    return map;
  }

  SyncStateCompanion toCompanion(bool nullToAbsent) {
    return SyncStateCompanion(
      id: Value(id),
      ownerUserId: ownerUserId == null && nullToAbsent
          ? const Value.absent()
          : Value(ownerUserId),
      cursor: Value(cursor),
      schemaVersion: Value(schemaVersion),
      lastSyncAt: lastSyncAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncAt),
      generation: generation == null && nullToAbsent
          ? const Value.absent()
          : Value(generation),
    );
  }

  factory SyncStateData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncStateData(
      id: serializer.fromJson<int>(json['id']),
      ownerUserId: serializer.fromJson<String?>(json['ownerUserId']),
      cursor: serializer.fromJson<int>(json['cursor']),
      schemaVersion: serializer.fromJson<int>(json['schemaVersion']),
      lastSyncAt: serializer.fromJson<int?>(json['lastSyncAt']),
      generation: serializer.fromJson<String?>(json['generation']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'ownerUserId': serializer.toJson<String?>(ownerUserId),
      'cursor': serializer.toJson<int>(cursor),
      'schemaVersion': serializer.toJson<int>(schemaVersion),
      'lastSyncAt': serializer.toJson<int?>(lastSyncAt),
      'generation': serializer.toJson<String?>(generation),
    };
  }

  SyncStateData copyWith({
    int? id,
    Value<String?> ownerUserId = const Value.absent(),
    int? cursor,
    int? schemaVersion,
    Value<int?> lastSyncAt = const Value.absent(),
    Value<String?> generation = const Value.absent(),
  }) => SyncStateData(
    id: id ?? this.id,
    ownerUserId: ownerUserId.present ? ownerUserId.value : this.ownerUserId,
    cursor: cursor ?? this.cursor,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    lastSyncAt: lastSyncAt.present ? lastSyncAt.value : this.lastSyncAt,
    generation: generation.present ? generation.value : this.generation,
  );
  SyncStateData copyWithCompanion(SyncStateCompanion data) {
    return SyncStateData(
      id: data.id.present ? data.id.value : this.id,
      ownerUserId: data.ownerUserId.present
          ? data.ownerUserId.value
          : this.ownerUserId,
      cursor: data.cursor.present ? data.cursor.value : this.cursor,
      schemaVersion: data.schemaVersion.present
          ? data.schemaVersion.value
          : this.schemaVersion,
      lastSyncAt: data.lastSyncAt.present
          ? data.lastSyncAt.value
          : this.lastSyncAt,
      generation: data.generation.present
          ? data.generation.value
          : this.generation,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncStateData(')
          ..write('id: $id, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('cursor: $cursor, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('lastSyncAt: $lastSyncAt, ')
          ..write('generation: $generation')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    ownerUserId,
    cursor,
    schemaVersion,
    lastSyncAt,
    generation,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncStateData &&
          other.id == this.id &&
          other.ownerUserId == this.ownerUserId &&
          other.cursor == this.cursor &&
          other.schemaVersion == this.schemaVersion &&
          other.lastSyncAt == this.lastSyncAt &&
          other.generation == this.generation);
}

class SyncStateCompanion extends UpdateCompanion<SyncStateData> {
  final Value<int> id;
  final Value<String?> ownerUserId;
  final Value<int> cursor;
  final Value<int> schemaVersion;
  final Value<int?> lastSyncAt;
  final Value<String?> generation;
  const SyncStateCompanion({
    this.id = const Value.absent(),
    this.ownerUserId = const Value.absent(),
    this.cursor = const Value.absent(),
    this.schemaVersion = const Value.absent(),
    this.lastSyncAt = const Value.absent(),
    this.generation = const Value.absent(),
  });
  SyncStateCompanion.insert({
    this.id = const Value.absent(),
    this.ownerUserId = const Value.absent(),
    this.cursor = const Value.absent(),
    required int schemaVersion,
    this.lastSyncAt = const Value.absent(),
    this.generation = const Value.absent(),
  }) : schemaVersion = Value(schemaVersion);
  static Insertable<SyncStateData> custom({
    Expression<int>? id,
    Expression<String>? ownerUserId,
    Expression<int>? cursor,
    Expression<int>? schemaVersion,
    Expression<int>? lastSyncAt,
    Expression<String>? generation,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (ownerUserId != null) 'owner_user_id': ownerUserId,
      if (cursor != null) 'cursor': cursor,
      if (schemaVersion != null) 'schema_version': schemaVersion,
      if (lastSyncAt != null) 'last_sync_at': lastSyncAt,
      if (generation != null) 'generation': generation,
    });
  }

  SyncStateCompanion copyWith({
    Value<int>? id,
    Value<String?>? ownerUserId,
    Value<int>? cursor,
    Value<int>? schemaVersion,
    Value<int?>? lastSyncAt,
    Value<String?>? generation,
  }) {
    return SyncStateCompanion(
      id: id ?? this.id,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      cursor: cursor ?? this.cursor,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      generation: generation ?? this.generation,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (ownerUserId.present) {
      map['owner_user_id'] = Variable<String>(ownerUserId.value);
    }
    if (cursor.present) {
      map['cursor'] = Variable<int>(cursor.value);
    }
    if (schemaVersion.present) {
      map['schema_version'] = Variable<int>(schemaVersion.value);
    }
    if (lastSyncAt.present) {
      map['last_sync_at'] = Variable<int>(lastSyncAt.value);
    }
    if (generation.present) {
      map['generation'] = Variable<String>(generation.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncStateCompanion(')
          ..write('id: $id, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('cursor: $cursor, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('lastSyncAt: $lastSyncAt, ')
          ..write('generation: $generation')
          ..write(')'))
        .toString();
  }
}

class $CrossIsolateLeasesTable extends CrossIsolateLeases
    with TableInfo<$CrossIsolateLeasesTable, LocalCrossIsolateLease> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CrossIsolateLeasesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _holderMeta = const VerificationMeta('holder');
  @override
  late final GeneratedColumn<String> holder = GeneratedColumn<String>(
    'holder',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<int> expiresAt = GeneratedColumn<int>(
    'expires_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [name, holder, expiresAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cross_isolate_leases';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalCrossIsolateLease> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('holder')) {
      context.handle(
        _holderMeta,
        holder.isAcceptableOrUnknown(data['holder']!, _holderMeta),
      );
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  LocalCrossIsolateLease map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalCrossIsolateLease(
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      holder: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}holder'],
      ),
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expires_at'],
      ),
    );
  }

  @override
  $CrossIsolateLeasesTable createAlias(String alias) {
    return $CrossIsolateLeasesTable(attachedDatabase, alias);
  }
}

class LocalCrossIsolateLease extends DataClass
    implements Insertable<LocalCrossIsolateLease> {
  /// `refresh`, `sync` o `today`.
  final String name;

  /// Id aleatorio de quien lo tiene; null = libre.
  final String? holder;

  /// ms desde epoch; caducado = libre.
  final int? expiresAt;
  const LocalCrossIsolateLease({
    required this.name,
    this.holder,
    this.expiresAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || holder != null) {
      map['holder'] = Variable<String>(holder);
    }
    if (!nullToAbsent || expiresAt != null) {
      map['expires_at'] = Variable<int>(expiresAt);
    }
    return map;
  }

  CrossIsolateLeasesCompanion toCompanion(bool nullToAbsent) {
    return CrossIsolateLeasesCompanion(
      name: Value(name),
      holder: holder == null && nullToAbsent
          ? const Value.absent()
          : Value(holder),
      expiresAt: expiresAt == null && nullToAbsent
          ? const Value.absent()
          : Value(expiresAt),
    );
  }

  factory LocalCrossIsolateLease.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalCrossIsolateLease(
      name: serializer.fromJson<String>(json['name']),
      holder: serializer.fromJson<String?>(json['holder']),
      expiresAt: serializer.fromJson<int?>(json['expiresAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'holder': serializer.toJson<String?>(holder),
      'expiresAt': serializer.toJson<int?>(expiresAt),
    };
  }

  LocalCrossIsolateLease copyWith({
    String? name,
    Value<String?> holder = const Value.absent(),
    Value<int?> expiresAt = const Value.absent(),
  }) => LocalCrossIsolateLease(
    name: name ?? this.name,
    holder: holder.present ? holder.value : this.holder,
    expiresAt: expiresAt.present ? expiresAt.value : this.expiresAt,
  );
  LocalCrossIsolateLease copyWithCompanion(CrossIsolateLeasesCompanion data) {
    return LocalCrossIsolateLease(
      name: data.name.present ? data.name.value : this.name,
      holder: data.holder.present ? data.holder.value : this.holder,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalCrossIsolateLease(')
          ..write('name: $name, ')
          ..write('holder: $holder, ')
          ..write('expiresAt: $expiresAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, holder, expiresAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalCrossIsolateLease &&
          other.name == this.name &&
          other.holder == this.holder &&
          other.expiresAt == this.expiresAt);
}

class CrossIsolateLeasesCompanion
    extends UpdateCompanion<LocalCrossIsolateLease> {
  final Value<String> name;
  final Value<String?> holder;
  final Value<int?> expiresAt;
  final Value<int> rowid;
  const CrossIsolateLeasesCompanion({
    this.name = const Value.absent(),
    this.holder = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CrossIsolateLeasesCompanion.insert({
    required String name,
    this.holder = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : name = Value(name);
  static Insertable<LocalCrossIsolateLease> custom({
    Expression<String>? name,
    Expression<String>? holder,
    Expression<int>? expiresAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (holder != null) 'holder': holder,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CrossIsolateLeasesCompanion copyWith({
    Value<String>? name,
    Value<String?>? holder,
    Value<int?>? expiresAt,
    Value<int>? rowid,
  }) {
    return CrossIsolateLeasesCompanion(
      name: name ?? this.name,
      holder: holder ?? this.holder,
      expiresAt: expiresAt ?? this.expiresAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (holder.present) {
      map['holder'] = Variable<String>(holder.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<int>(expiresAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CrossIsolateLeasesCompanion(')
          ..write('name: $name, ')
          ..write('holder: $holder, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PendingPhotosTable extends PendingPhotos
    with TableInfo<$PendingPhotosTable, PendingPhoto> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PendingPhotosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _completionIdMeta = const VerificationMeta(
    'completionId',
  );
  @override
  late final GeneratedColumn<String> completionId = GeneratedColumn<String>(
    'completion_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bytesMeta = const VerificationMeta('bytes');
  @override
  late final GeneratedColumn<Uint8List> bytes = GeneratedColumn<Uint8List>(
    'bytes',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _nextAttemptAtMeta = const VerificationMeta(
    'nextAttemptAt',
  );
  @override
  late final GeneratedColumn<int> nextAttemptAt = GeneratedColumn<int>(
    'next_attempt_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _failureMeta = const VerificationMeta(
    'failure',
  );
  @override
  late final GeneratedColumn<String> failure = GeneratedColumn<String>(
    'failure',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    completionId,
    bytes,
    createdAt,
    attempts,
    nextAttemptAt,
    failure,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pending_photos';
  @override
  VerificationContext validateIntegrity(
    Insertable<PendingPhoto> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('completion_id')) {
      context.handle(
        _completionIdMeta,
        completionId.isAcceptableOrUnknown(
          data['completion_id']!,
          _completionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_completionIdMeta);
    }
    if (data.containsKey('bytes')) {
      context.handle(
        _bytesMeta,
        bytes.isAcceptableOrUnknown(data['bytes']!, _bytesMeta),
      );
    } else if (isInserting) {
      context.missing(_bytesMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('next_attempt_at')) {
      context.handle(
        _nextAttemptAtMeta,
        nextAttemptAt.isAcceptableOrUnknown(
          data['next_attempt_at']!,
          _nextAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('failure')) {
      context.handle(
        _failureMeta,
        failure.isAcceptableOrUnknown(data['failure']!, _failureMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {completionId};
  @override
  PendingPhoto map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PendingPhoto(
      completionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}completion_id'],
      )!,
      bytes: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}bytes'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      nextAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}next_attempt_at'],
      ),
      failure: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure'],
      ),
    );
  }

  @override
  $PendingPhotosTable createAlias(String alias) {
    return $PendingPhotosTable(attachedDatabase, alias);
  }
}

class PendingPhoto extends DataClass implements Insertable<PendingPhoto> {
  final String completionId;

  /// WebP ya comprimido (< 280 000 bytes).
  final Uint8List bytes;

  /// ms desde epoch; a los 7 días se descarta.
  final int createdAt;
  final int attempts;

  /// ms desde epoch: espera tras `429`/`503`.
  final int? nextAttemptAt;

  /// `expired`, `invalid` o `gone`: pendiente de avisar; se borra al avisar.
  final String? failure;
  const PendingPhoto({
    required this.completionId,
    required this.bytes,
    required this.createdAt,
    required this.attempts,
    this.nextAttemptAt,
    this.failure,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['completion_id'] = Variable<String>(completionId);
    map['bytes'] = Variable<Uint8List>(bytes);
    map['created_at'] = Variable<int>(createdAt);
    map['attempts'] = Variable<int>(attempts);
    if (!nullToAbsent || nextAttemptAt != null) {
      map['next_attempt_at'] = Variable<int>(nextAttemptAt);
    }
    if (!nullToAbsent || failure != null) {
      map['failure'] = Variable<String>(failure);
    }
    return map;
  }

  PendingPhotosCompanion toCompanion(bool nullToAbsent) {
    return PendingPhotosCompanion(
      completionId: Value(completionId),
      bytes: Value(bytes),
      createdAt: Value(createdAt),
      attempts: Value(attempts),
      nextAttemptAt: nextAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(nextAttemptAt),
      failure: failure == null && nullToAbsent
          ? const Value.absent()
          : Value(failure),
    );
  }

  factory PendingPhoto.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PendingPhoto(
      completionId: serializer.fromJson<String>(json['completionId']),
      bytes: serializer.fromJson<Uint8List>(json['bytes']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      attempts: serializer.fromJson<int>(json['attempts']),
      nextAttemptAt: serializer.fromJson<int?>(json['nextAttemptAt']),
      failure: serializer.fromJson<String?>(json['failure']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'completionId': serializer.toJson<String>(completionId),
      'bytes': serializer.toJson<Uint8List>(bytes),
      'createdAt': serializer.toJson<int>(createdAt),
      'attempts': serializer.toJson<int>(attempts),
      'nextAttemptAt': serializer.toJson<int?>(nextAttemptAt),
      'failure': serializer.toJson<String?>(failure),
    };
  }

  PendingPhoto copyWith({
    String? completionId,
    Uint8List? bytes,
    int? createdAt,
    int? attempts,
    Value<int?> nextAttemptAt = const Value.absent(),
    Value<String?> failure = const Value.absent(),
  }) => PendingPhoto(
    completionId: completionId ?? this.completionId,
    bytes: bytes ?? this.bytes,
    createdAt: createdAt ?? this.createdAt,
    attempts: attempts ?? this.attempts,
    nextAttemptAt: nextAttemptAt.present
        ? nextAttemptAt.value
        : this.nextAttemptAt,
    failure: failure.present ? failure.value : this.failure,
  );
  PendingPhoto copyWithCompanion(PendingPhotosCompanion data) {
    return PendingPhoto(
      completionId: data.completionId.present
          ? data.completionId.value
          : this.completionId,
      bytes: data.bytes.present ? data.bytes.value : this.bytes,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      nextAttemptAt: data.nextAttemptAt.present
          ? data.nextAttemptAt.value
          : this.nextAttemptAt,
      failure: data.failure.present ? data.failure.value : this.failure,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PendingPhoto(')
          ..write('completionId: $completionId, ')
          ..write('bytes: $bytes, ')
          ..write('createdAt: $createdAt, ')
          ..write('attempts: $attempts, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('failure: $failure')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    completionId,
    $driftBlobEquality.hash(bytes),
    createdAt,
    attempts,
    nextAttemptAt,
    failure,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PendingPhoto &&
          other.completionId == this.completionId &&
          $driftBlobEquality.equals(other.bytes, this.bytes) &&
          other.createdAt == this.createdAt &&
          other.attempts == this.attempts &&
          other.nextAttemptAt == this.nextAttemptAt &&
          other.failure == this.failure);
}

class PendingPhotosCompanion extends UpdateCompanion<PendingPhoto> {
  final Value<String> completionId;
  final Value<Uint8List> bytes;
  final Value<int> createdAt;
  final Value<int> attempts;
  final Value<int?> nextAttemptAt;
  final Value<String?> failure;
  final Value<int> rowid;
  const PendingPhotosCompanion({
    this.completionId = const Value.absent(),
    this.bytes = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.attempts = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.failure = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PendingPhotosCompanion.insert({
    required String completionId,
    required Uint8List bytes,
    required int createdAt,
    this.attempts = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.failure = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : completionId = Value(completionId),
       bytes = Value(bytes),
       createdAt = Value(createdAt);
  static Insertable<PendingPhoto> custom({
    Expression<String>? completionId,
    Expression<Uint8List>? bytes,
    Expression<int>? createdAt,
    Expression<int>? attempts,
    Expression<int>? nextAttemptAt,
    Expression<String>? failure,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (completionId != null) 'completion_id': completionId,
      if (bytes != null) 'bytes': bytes,
      if (createdAt != null) 'created_at': createdAt,
      if (attempts != null) 'attempts': attempts,
      if (nextAttemptAt != null) 'next_attempt_at': nextAttemptAt,
      if (failure != null) 'failure': failure,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PendingPhotosCompanion copyWith({
    Value<String>? completionId,
    Value<Uint8List>? bytes,
    Value<int>? createdAt,
    Value<int>? attempts,
    Value<int?>? nextAttemptAt,
    Value<String?>? failure,
    Value<int>? rowid,
  }) {
    return PendingPhotosCompanion(
      completionId: completionId ?? this.completionId,
      bytes: bytes ?? this.bytes,
      createdAt: createdAt ?? this.createdAt,
      attempts: attempts ?? this.attempts,
      nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
      failure: failure ?? this.failure,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (completionId.present) {
      map['completion_id'] = Variable<String>(completionId.value);
    }
    if (bytes.present) {
      map['bytes'] = Variable<Uint8List>(bytes.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (nextAttemptAt.present) {
      map['next_attempt_at'] = Variable<int>(nextAttemptAt.value);
    }
    if (failure.present) {
      map['failure'] = Variable<String>(failure.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PendingPhotosCompanion(')
          ..write('completionId: $completionId, ')
          ..write('bytes: $bytes, ')
          ..write('createdAt: $createdAt, ')
          ..write('attempts: $attempts, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('failure: $failure, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $TaskGroupsTable taskGroups = $TaskGroupsTable(this);
  late final $TasksTable tasks = $TasksTable(this);
  late final $TaskExceptionsTable taskExceptions = $TaskExceptionsTable(this);
  late final $TaskCompletionsTable taskCompletions = $TaskCompletionsTable(
    this,
  );
  late final $ScheduledAlarmsTable scheduledAlarms = $ScheduledAlarmsTable(
    this,
  );
  late final $SyncOutboxTable syncOutbox = $SyncOutboxTable(this);
  late final $SyncStateTable syncState = $SyncStateTable(this);
  late final $CrossIsolateLeasesTable crossIsolateLeases =
      $CrossIsolateLeasesTable(this);
  late final $PendingPhotosTable pendingPhotos = $PendingPhotosTable(this);
  late final Index idxTaskGroupsOrder = Index(
    'idx_task_groups_order',
    'CREATE INDEX idx_task_groups_order ON task_groups (sort_order, id)',
  );
  late final Index idxTasksScheduledDate = Index(
    'idx_tasks_scheduled_date',
    'CREATE INDEX idx_tasks_scheduled_date ON tasks (scheduled_date)',
  );
  late final Index idxTasksRecurrenceType = Index(
    'idx_tasks_recurrence_type',
    'CREATE INDEX idx_tasks_recurrence_type ON tasks (recurrence_type)',
  );
  late final Index idxTasksGroupId = Index(
    'idx_tasks_group_id',
    'CREATE INDEX idx_tasks_group_id ON tasks (group_id)',
  );
  late final Index idxTaskExceptionsTask = Index(
    'idx_task_exceptions_task',
    'CREATE INDEX idx_task_exceptions_task ON task_exceptions (task_id)',
  );
  late final Index idxTaskCompletionsOccurrence = Index(
    'idx_task_completions_occurrence',
    'CREATE INDEX idx_task_completions_occurrence ON task_completions (task_id, occurrence_date)',
  );
  late final Index idxTaskCompletionsCupDate = Index(
    'idx_task_completions_cup_date',
    'CREATE INDEX idx_task_completions_cup_date ON task_completions (cup_date)',
  );
  late final Index idxSyncOutboxRow = Index(
    'idx_sync_outbox_row',
    'CREATE INDEX idx_sync_outbox_row ON sync_outbox (entity, row_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    taskGroups,
    tasks,
    taskExceptions,
    taskCompletions,
    scheduledAlarms,
    syncOutbox,
    syncState,
    crossIsolateLeases,
    pendingPhotos,
    idxTaskGroupsOrder,
    idxTasksScheduledDate,
    idxTasksRecurrenceType,
    idxTasksGroupId,
    idxTaskExceptionsTask,
    idxTaskCompletionsOccurrence,
    idxTaskCompletionsCupDate,
    idxSyncOutboxRow,
  ];
}

typedef $$TaskGroupsTableCreateCompanionBuilder = TaskGroupsCompanion Function({
  required String id,
  required String name,
  required String colorHex,
  Value<String?> icon,
  required int sortOrder,
  Value<bool> isVisibleInWidget,
  Value<bool> isVisibleToFriends,
  Value<String> privateScheduleMode,
  Value<int?> version,
  Value<int?> serverSeq,
  Value<int?> updatedAt,
  Value<int> rowid,
});
typedef $$TaskGroupsTableUpdateCompanionBuilder = TaskGroupsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> colorHex,
  Value<String?> icon,
  Value<int> sortOrder,
  Value<bool> isVisibleInWidget,
  Value<bool> isVisibleToFriends,
  Value<String> privateScheduleMode,
  Value<int?> version,
  Value<int?> serverSeq,
  Value<int?> updatedAt,
  Value<int> rowid,
});

class $$TaskGroupsTableFilterComposer
    extends Composer<_$AppDatabase, $TaskGroupsTable> {
  $$TaskGroupsTableFilterComposer({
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

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isVisibleInWidget => $composableBuilder(
    column: $table.isVisibleInWidget,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isVisibleToFriends => $composableBuilder(
    column: $table.isVisibleToFriends,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get privateScheduleMode => $composableBuilder(
    column: $table.privateScheduleMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskGroupsTableOrderingComposer
    extends Composer<_$AppDatabase, $TaskGroupsTable> {
  $$TaskGroupsTableOrderingComposer({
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

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isVisibleInWidget => $composableBuilder(
    column: $table.isVisibleInWidget,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isVisibleToFriends => $composableBuilder(
    column: $table.isVisibleToFriends,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get privateScheduleMode => $composableBuilder(
    column: $table.privateScheduleMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskGroupsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TaskGroupsTable> {
  $$TaskGroupsTableAnnotationComposer({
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

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get isVisibleInWidget => $composableBuilder(
    column: $table.isVisibleInWidget,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isVisibleToFriends => $composableBuilder(
    column: $table.isVisibleToFriends,
    builder: (column) => column,
  );

  GeneratedColumn<String> get privateScheduleMode => $composableBuilder(
    column: $table.privateScheduleMode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get serverSeq =>
      $composableBuilder(column: $table.serverSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TaskGroupsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TaskGroupsTable,
          LocalTaskGroup,
          $$TaskGroupsTableFilterComposer,
          $$TaskGroupsTableOrderingComposer,
          $$TaskGroupsTableAnnotationComposer,
          $$TaskGroupsTableCreateCompanionBuilder,
          $$TaskGroupsTableUpdateCompanionBuilder,
          (
            LocalTaskGroup,
            BaseReferences<_$AppDatabase, $TaskGroupsTable, LocalTaskGroup>,
          ),
          LocalTaskGroup,
          PrefetchHooks Function()
        > {
  $$TaskGroupsTableTableManager(_$AppDatabase db, $TaskGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> colorHex = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> isVisibleInWidget = const Value.absent(),
                Value<bool> isVisibleToFriends = const Value.absent(),
                Value<String> privateScheduleMode = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskGroupsCompanion(
                id: id,
                name: name,
                colorHex: colorHex,
                icon: icon,
                sortOrder: sortOrder,
                isVisibleInWidget: isVisibleInWidget,
                isVisibleToFriends: isVisibleToFriends,
                privateScheduleMode: privateScheduleMode,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String colorHex,
                Value<String?> icon = const Value.absent(),
                required int sortOrder,
                Value<bool> isVisibleInWidget = const Value.absent(),
                Value<bool> isVisibleToFriends = const Value.absent(),
                Value<String> privateScheduleMode = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskGroupsCompanion.insert(
                id: id,
                name: name,
                colorHex: colorHex,
                icon: icon,
                sortOrder: sortOrder,
                isVisibleInWidget: isVisibleInWidget,
                isVisibleToFriends: isVisibleToFriends,
                privateScheduleMode: privateScheduleMode,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskGroupsTable, LocalTaskGroup>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $TaskGroupsTable,
                    LocalTaskGroup
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TaskGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TaskGroupsTable,
      LocalTaskGroup,
      $$TaskGroupsTableFilterComposer,
      $$TaskGroupsTableOrderingComposer,
      $$TaskGroupsTableAnnotationComposer,
      $$TaskGroupsTableCreateCompanionBuilder,
      $$TaskGroupsTableUpdateCompanionBuilder,
      (
        LocalTaskGroup,
        BaseReferences<_$AppDatabase, $TaskGroupsTable, LocalTaskGroup>,
      ),
      LocalTaskGroup,
      PrefetchHooks Function()
    >;
typedef $$TasksTableCreateCompanionBuilder = TasksCompanion Function({
  required String id,
  Value<String?> groupId,
  required String title,
  Value<String?> notes,
  Value<String?> scheduledDate,
  Value<int?> startTime,
  Value<int?> durationMinutes,
  Value<int?> alarmOffsetMinutes,
  Value<int?> alarmTime,
  Value<String?> recurrenceType,
  Value<String?> recurrenceDays,
  Value<String?> recurrenceStartDate,
  Value<String?> recurrenceEndDate,
  Value<int?> version,
  Value<int?> serverSeq,
  Value<int?> updatedAt,
  Value<int> rowid,
});
typedef $$TasksTableUpdateCompanionBuilder = TasksCompanion Function({
  Value<String> id,
  Value<String?> groupId,
  Value<String> title,
  Value<String?> notes,
  Value<String?> scheduledDate,
  Value<int?> startTime,
  Value<int?> durationMinutes,
  Value<int?> alarmOffsetMinutes,
  Value<int?> alarmTime,
  Value<String?> recurrenceType,
  Value<String?> recurrenceDays,
  Value<String?> recurrenceStartDate,
  Value<String?> recurrenceEndDate,
  Value<int?> version,
  Value<int?> serverSeq,
  Value<int?> updatedAt,
  Value<int> rowid,
});

class $$TasksTableFilterComposer extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableFilterComposer({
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

  ColumnFilters<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduledDate => $composableBuilder(
    column: $table.scheduledDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startTime => $composableBuilder(
    column: $table.startTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMinutes => $composableBuilder(
    column: $table.durationMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get alarmOffsetMinutes => $composableBuilder(
    column: $table.alarmOffsetMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get alarmTime => $composableBuilder(
    column: $table.alarmTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrenceType => $composableBuilder(
    column: $table.recurrenceType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrenceDays => $composableBuilder(
    column: $table.recurrenceDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrenceStartDate => $composableBuilder(
    column: $table.recurrenceStartDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrenceEndDate => $composableBuilder(
    column: $table.recurrenceEndDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TasksTableOrderingComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableOrderingComposer({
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

  ColumnOrderings<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduledDate => $composableBuilder(
    column: $table.scheduledDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startTime => $composableBuilder(
    column: $table.startTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMinutes => $composableBuilder(
    column: $table.durationMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get alarmOffsetMinutes => $composableBuilder(
    column: $table.alarmOffsetMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get alarmTime => $composableBuilder(
    column: $table.alarmTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrenceType => $composableBuilder(
    column: $table.recurrenceType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrenceDays => $composableBuilder(
    column: $table.recurrenceDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrenceStartDate => $composableBuilder(
    column: $table.recurrenceStartDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrenceEndDate => $composableBuilder(
    column: $table.recurrenceEndDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TasksTableAnnotationComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get groupId =>
      $composableBuilder(column: $table.groupId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<String> get scheduledDate => $composableBuilder(
    column: $table.scheduledDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumn<int> get durationMinutes => $composableBuilder(
    column: $table.durationMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get alarmOffsetMinutes => $composableBuilder(
    column: $table.alarmOffsetMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get alarmTime =>
      $composableBuilder(column: $table.alarmTime, builder: (column) => column);

  GeneratedColumn<String> get recurrenceType => $composableBuilder(
    column: $table.recurrenceType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recurrenceDays => $composableBuilder(
    column: $table.recurrenceDays,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recurrenceStartDate => $composableBuilder(
    column: $table.recurrenceStartDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recurrenceEndDate => $composableBuilder(
    column: $table.recurrenceEndDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get serverSeq =>
      $composableBuilder(column: $table.serverSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TasksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TasksTable,
          LocalTask,
          $$TasksTableFilterComposer,
          $$TasksTableOrderingComposer,
          $$TasksTableAnnotationComposer,
          $$TasksTableCreateCompanionBuilder,
          $$TasksTableUpdateCompanionBuilder,
          (LocalTask, BaseReferences<_$AppDatabase, $TasksTable, LocalTask>),
          LocalTask,
          PrefetchHooks Function()
        > {
  $$TasksTableTableManager(_$AppDatabase db, $TasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> groupId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<String?> scheduledDate = const Value.absent(),
                Value<int?> startTime = const Value.absent(),
                Value<int?> durationMinutes = const Value.absent(),
                Value<int?> alarmOffsetMinutes = const Value.absent(),
                Value<int?> alarmTime = const Value.absent(),
                Value<String?> recurrenceType = const Value.absent(),
                Value<String?> recurrenceDays = const Value.absent(),
                Value<String?> recurrenceStartDate = const Value.absent(),
                Value<String?> recurrenceEndDate = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TasksCompanion(
                id: id,
                groupId: groupId,
                title: title,
                notes: notes,
                scheduledDate: scheduledDate,
                startTime: startTime,
                durationMinutes: durationMinutes,
                alarmOffsetMinutes: alarmOffsetMinutes,
                alarmTime: alarmTime,
                recurrenceType: recurrenceType,
                recurrenceDays: recurrenceDays,
                recurrenceStartDate: recurrenceStartDate,
                recurrenceEndDate: recurrenceEndDate,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> groupId = const Value.absent(),
                required String title,
                Value<String?> notes = const Value.absent(),
                Value<String?> scheduledDate = const Value.absent(),
                Value<int?> startTime = const Value.absent(),
                Value<int?> durationMinutes = const Value.absent(),
                Value<int?> alarmOffsetMinutes = const Value.absent(),
                Value<int?> alarmTime = const Value.absent(),
                Value<String?> recurrenceType = const Value.absent(),
                Value<String?> recurrenceDays = const Value.absent(),
                Value<String?> recurrenceStartDate = const Value.absent(),
                Value<String?> recurrenceEndDate = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TasksCompanion.insert(
                id: id,
                groupId: groupId,
                title: title,
                notes: notes,
                scheduledDate: scheduledDate,
                startTime: startTime,
                durationMinutes: durationMinutes,
                alarmOffsetMinutes: alarmOffsetMinutes,
                alarmTime: alarmTime,
                recurrenceType: recurrenceType,
                recurrenceDays: recurrenceDays,
                recurrenceStartDate: recurrenceStartDate,
                recurrenceEndDate: recurrenceEndDate,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TasksTable, LocalTask>(table),
                  BaseReferences<_$AppDatabase, $TasksTable, LocalTask>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TasksTable,
      LocalTask,
      $$TasksTableFilterComposer,
      $$TasksTableOrderingComposer,
      $$TasksTableAnnotationComposer,
      $$TasksTableCreateCompanionBuilder,
      $$TasksTableUpdateCompanionBuilder,
      (LocalTask, BaseReferences<_$AppDatabase, $TasksTable, LocalTask>),
      LocalTask,
      PrefetchHooks Function()
    >;
typedef $$TaskExceptionsTableCreateCompanionBuilder =
    TaskExceptionsCompanion Function({
      required String id,
      required String taskId,
      required String occurrenceDate,
      required String kind,
      Value<String?> newDate,
      Value<int?> newStartTime,
      Value<int?> newDurationMinutes,
      Value<int?> version,
      Value<int?> serverSeq,
      Value<int?> updatedAt,
      Value<int> rowid,
    });
typedef $$TaskExceptionsTableUpdateCompanionBuilder =
    TaskExceptionsCompanion Function({
      Value<String> id,
      Value<String> taskId,
      Value<String> occurrenceDate,
      Value<String> kind,
      Value<String?> newDate,
      Value<int?> newStartTime,
      Value<int?> newDurationMinutes,
      Value<int?> version,
      Value<int?> serverSeq,
      Value<int?> updatedAt,
      Value<int> rowid,
    });

class $$TaskExceptionsTableFilterComposer
    extends Composer<_$AppDatabase, $TaskExceptionsTable> {
  $$TaskExceptionsTableFilterComposer({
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

  ColumnFilters<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get newDate => $composableBuilder(
    column: $table.newDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get newStartTime => $composableBuilder(
    column: $table.newStartTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get newDurationMinutes => $composableBuilder(
    column: $table.newDurationMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskExceptionsTableOrderingComposer
    extends Composer<_$AppDatabase, $TaskExceptionsTable> {
  $$TaskExceptionsTableOrderingComposer({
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

  ColumnOrderings<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get newDate => $composableBuilder(
    column: $table.newDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get newStartTime => $composableBuilder(
    column: $table.newStartTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get newDurationMinutes => $composableBuilder(
    column: $table.newDurationMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskExceptionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TaskExceptionsTable> {
  $$TaskExceptionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get taskId =>
      $composableBuilder(column: $table.taskId, builder: (column) => column);

  GeneratedColumn<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get newDate =>
      $composableBuilder(column: $table.newDate, builder: (column) => column);

  GeneratedColumn<int> get newStartTime => $composableBuilder(
    column: $table.newStartTime,
    builder: (column) => column,
  );

  GeneratedColumn<int> get newDurationMinutes => $composableBuilder(
    column: $table.newDurationMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get serverSeq =>
      $composableBuilder(column: $table.serverSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TaskExceptionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TaskExceptionsTable,
          LocalTaskException,
          $$TaskExceptionsTableFilterComposer,
          $$TaskExceptionsTableOrderingComposer,
          $$TaskExceptionsTableAnnotationComposer,
          $$TaskExceptionsTableCreateCompanionBuilder,
          $$TaskExceptionsTableUpdateCompanionBuilder,
          (
            LocalTaskException,
            BaseReferences<
              _$AppDatabase,
              $TaskExceptionsTable,
              LocalTaskException
            >,
          ),
          LocalTaskException,
          PrefetchHooks Function()
        > {
  $$TaskExceptionsTableTableManager(
    _$AppDatabase db,
    $TaskExceptionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskExceptionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskExceptionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskExceptionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> taskId = const Value.absent(),
                Value<String> occurrenceDate = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String?> newDate = const Value.absent(),
                Value<int?> newStartTime = const Value.absent(),
                Value<int?> newDurationMinutes = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskExceptionsCompanion(
                id: id,
                taskId: taskId,
                occurrenceDate: occurrenceDate,
                kind: kind,
                newDate: newDate,
                newStartTime: newStartTime,
                newDurationMinutes: newDurationMinutes,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String taskId,
                required String occurrenceDate,
                required String kind,
                Value<String?> newDate = const Value.absent(),
                Value<int?> newStartTime = const Value.absent(),
                Value<int?> newDurationMinutes = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskExceptionsCompanion.insert(
                id: id,
                taskId: taskId,
                occurrenceDate: occurrenceDate,
                kind: kind,
                newDate: newDate,
                newStartTime: newStartTime,
                newDurationMinutes: newDurationMinutes,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskExceptionsTable, LocalTaskException>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $TaskExceptionsTable,
                    LocalTaskException
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TaskExceptionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TaskExceptionsTable,
      LocalTaskException,
      $$TaskExceptionsTableFilterComposer,
      $$TaskExceptionsTableOrderingComposer,
      $$TaskExceptionsTableAnnotationComposer,
      $$TaskExceptionsTableCreateCompanionBuilder,
      $$TaskExceptionsTableUpdateCompanionBuilder,
      (
        LocalTaskException,
        BaseReferences<_$AppDatabase, $TaskExceptionsTable, LocalTaskException>,
      ),
      LocalTaskException,
      PrefetchHooks Function()
    >;
typedef $$TaskCompletionsTableCreateCompanionBuilder =
    TaskCompletionsCompanion Function({
      required String id,
      required String taskId,
      required String occurrenceDate,
      required int completedAt,
      Value<int?> pointsAwarded,
      Value<String?> cupDate,
      Value<String?> comment,
      Value<int?> publishedAt,
      Value<String?> postId,
      Value<bool> hasPhoto,
      Value<bool> publishPending,
      Value<int?> version,
      Value<int?> serverSeq,
      Value<int?> updatedAt,
      Value<int> rowid,
    });
typedef $$TaskCompletionsTableUpdateCompanionBuilder =
    TaskCompletionsCompanion Function({
      Value<String> id,
      Value<String> taskId,
      Value<String> occurrenceDate,
      Value<int> completedAt,
      Value<int?> pointsAwarded,
      Value<String?> cupDate,
      Value<String?> comment,
      Value<int?> publishedAt,
      Value<String?> postId,
      Value<bool> hasPhoto,
      Value<bool> publishPending,
      Value<int?> version,
      Value<int?> serverSeq,
      Value<int?> updatedAt,
      Value<int> rowid,
    });

class $$TaskCompletionsTableFilterComposer
    extends Composer<_$AppDatabase, $TaskCompletionsTable> {
  $$TaskCompletionsTableFilterComposer({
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

  ColumnFilters<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pointsAwarded => $composableBuilder(
    column: $table.pointsAwarded,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cupDate => $composableBuilder(
    column: $table.cupDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comment => $composableBuilder(
    column: $table.comment,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get postId => $composableBuilder(
    column: $table.postId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasPhoto => $composableBuilder(
    column: $table.hasPhoto,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get publishPending => $composableBuilder(
    column: $table.publishPending,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskCompletionsTableOrderingComposer
    extends Composer<_$AppDatabase, $TaskCompletionsTable> {
  $$TaskCompletionsTableOrderingComposer({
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

  ColumnOrderings<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pointsAwarded => $composableBuilder(
    column: $table.pointsAwarded,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cupDate => $composableBuilder(
    column: $table.cupDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comment => $composableBuilder(
    column: $table.comment,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get postId => $composableBuilder(
    column: $table.postId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasPhoto => $composableBuilder(
    column: $table.hasPhoto,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get publishPending => $composableBuilder(
    column: $table.publishPending,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverSeq => $composableBuilder(
    column: $table.serverSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskCompletionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TaskCompletionsTable> {
  $$TaskCompletionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get taskId =>
      $composableBuilder(column: $table.taskId, builder: (column) => column);

  GeneratedColumn<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pointsAwarded => $composableBuilder(
    column: $table.pointsAwarded,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cupDate =>
      $composableBuilder(column: $table.cupDate, builder: (column) => column);

  GeneratedColumn<String> get comment =>
      $composableBuilder(column: $table.comment, builder: (column) => column);

  GeneratedColumn<int> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get postId =>
      $composableBuilder(column: $table.postId, builder: (column) => column);

  GeneratedColumn<bool> get hasPhoto =>
      $composableBuilder(column: $table.hasPhoto, builder: (column) => column);

  GeneratedColumn<bool> get publishPending => $composableBuilder(
    column: $table.publishPending,
    builder: (column) => column,
  );

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get serverSeq =>
      $composableBuilder(column: $table.serverSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TaskCompletionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TaskCompletionsTable,
          LocalTaskCompletion,
          $$TaskCompletionsTableFilterComposer,
          $$TaskCompletionsTableOrderingComposer,
          $$TaskCompletionsTableAnnotationComposer,
          $$TaskCompletionsTableCreateCompanionBuilder,
          $$TaskCompletionsTableUpdateCompanionBuilder,
          (
            LocalTaskCompletion,
            BaseReferences<
              _$AppDatabase,
              $TaskCompletionsTable,
              LocalTaskCompletion
            >,
          ),
          LocalTaskCompletion,
          PrefetchHooks Function()
        > {
  $$TaskCompletionsTableTableManager(
    _$AppDatabase db,
    $TaskCompletionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskCompletionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskCompletionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskCompletionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> taskId = const Value.absent(),
                Value<String> occurrenceDate = const Value.absent(),
                Value<int> completedAt = const Value.absent(),
                Value<int?> pointsAwarded = const Value.absent(),
                Value<String?> cupDate = const Value.absent(),
                Value<String?> comment = const Value.absent(),
                Value<int?> publishedAt = const Value.absent(),
                Value<String?> postId = const Value.absent(),
                Value<bool> hasPhoto = const Value.absent(),
                Value<bool> publishPending = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskCompletionsCompanion(
                id: id,
                taskId: taskId,
                occurrenceDate: occurrenceDate,
                completedAt: completedAt,
                pointsAwarded: pointsAwarded,
                cupDate: cupDate,
                comment: comment,
                publishedAt: publishedAt,
                postId: postId,
                hasPhoto: hasPhoto,
                publishPending: publishPending,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String taskId,
                required String occurrenceDate,
                required int completedAt,
                Value<int?> pointsAwarded = const Value.absent(),
                Value<String?> cupDate = const Value.absent(),
                Value<String?> comment = const Value.absent(),
                Value<int?> publishedAt = const Value.absent(),
                Value<String?> postId = const Value.absent(),
                Value<bool> hasPhoto = const Value.absent(),
                Value<bool> publishPending = const Value.absent(),
                Value<int?> version = const Value.absent(),
                Value<int?> serverSeq = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskCompletionsCompanion.insert(
                id: id,
                taskId: taskId,
                occurrenceDate: occurrenceDate,
                completedAt: completedAt,
                pointsAwarded: pointsAwarded,
                cupDate: cupDate,
                comment: comment,
                publishedAt: publishedAt,
                postId: postId,
                hasPhoto: hasPhoto,
                publishPending: publishPending,
                version: version,
                serverSeq: serverSeq,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskCompletionsTable, LocalTaskCompletion>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $TaskCompletionsTable,
                    LocalTaskCompletion
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TaskCompletionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TaskCompletionsTable,
      LocalTaskCompletion,
      $$TaskCompletionsTableFilterComposer,
      $$TaskCompletionsTableOrderingComposer,
      $$TaskCompletionsTableAnnotationComposer,
      $$TaskCompletionsTableCreateCompanionBuilder,
      $$TaskCompletionsTableUpdateCompanionBuilder,
      (
        LocalTaskCompletion,
        BaseReferences<
          _$AppDatabase,
          $TaskCompletionsTable,
          LocalTaskCompletion
        >,
      ),
      LocalTaskCompletion,
      PrefetchHooks Function()
    >;
typedef $$ScheduledAlarmsTableCreateCompanionBuilder =
    ScheduledAlarmsCompanion Function({
      Value<int> notificationId,
      required String taskId,
      required String occurrenceDate,
      required int fireAt,
      required String title,
      required String body,
      Value<int?> firedAt,
    });
typedef $$ScheduledAlarmsTableUpdateCompanionBuilder =
    ScheduledAlarmsCompanion Function({
      Value<int> notificationId,
      Value<String> taskId,
      Value<String> occurrenceDate,
      Value<int> fireAt,
      Value<String> title,
      Value<String> body,
      Value<int?> firedAt,
    });

class $$ScheduledAlarmsTableFilterComposer
    extends Composer<_$AppDatabase, $ScheduledAlarmsTable> {
  $$ScheduledAlarmsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get notificationId => $composableBuilder(
    column: $table.notificationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fireAt => $composableBuilder(
    column: $table.fireAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get firedAt => $composableBuilder(
    column: $table.firedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ScheduledAlarmsTableOrderingComposer
    extends Composer<_$AppDatabase, $ScheduledAlarmsTable> {
  $$ScheduledAlarmsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get notificationId => $composableBuilder(
    column: $table.notificationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fireAt => $composableBuilder(
    column: $table.fireAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get firedAt => $composableBuilder(
    column: $table.firedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ScheduledAlarmsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScheduledAlarmsTable> {
  $$ScheduledAlarmsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get notificationId => $composableBuilder(
    column: $table.notificationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get taskId =>
      $composableBuilder(column: $table.taskId, builder: (column) => column);

  GeneratedColumn<String> get occurrenceDate => $composableBuilder(
    column: $table.occurrenceDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get fireAt =>
      $composableBuilder(column: $table.fireAt, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<int> get firedAt =>
      $composableBuilder(column: $table.firedAt, builder: (column) => column);
}

class $$ScheduledAlarmsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScheduledAlarmsTable,
          LocalScheduledAlarm,
          $$ScheduledAlarmsTableFilterComposer,
          $$ScheduledAlarmsTableOrderingComposer,
          $$ScheduledAlarmsTableAnnotationComposer,
          $$ScheduledAlarmsTableCreateCompanionBuilder,
          $$ScheduledAlarmsTableUpdateCompanionBuilder,
          (
            LocalScheduledAlarm,
            BaseReferences<
              _$AppDatabase,
              $ScheduledAlarmsTable,
              LocalScheduledAlarm
            >,
          ),
          LocalScheduledAlarm,
          PrefetchHooks Function()
        > {
  $$ScheduledAlarmsTableTableManager(
    _$AppDatabase db,
    $ScheduledAlarmsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduledAlarmsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScheduledAlarmsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ScheduledAlarmsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> notificationId = const Value.absent(),
                Value<String> taskId = const Value.absent(),
                Value<String> occurrenceDate = const Value.absent(),
                Value<int> fireAt = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int?> firedAt = const Value.absent(),
              }) => ScheduledAlarmsCompanion(
                notificationId: notificationId,
                taskId: taskId,
                occurrenceDate: occurrenceDate,
                fireAt: fireAt,
                title: title,
                body: body,
                firedAt: firedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> notificationId = const Value.absent(),
                required String taskId,
                required String occurrenceDate,
                required int fireAt,
                required String title,
                required String body,
                Value<int?> firedAt = const Value.absent(),
              }) => ScheduledAlarmsCompanion.insert(
                notificationId: notificationId,
                taskId: taskId,
                occurrenceDate: occurrenceDate,
                fireAt: fireAt,
                title: title,
                body: body,
                firedAt: firedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScheduledAlarmsTable, LocalScheduledAlarm>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ScheduledAlarmsTable,
                    LocalScheduledAlarm
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ScheduledAlarmsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScheduledAlarmsTable,
      LocalScheduledAlarm,
      $$ScheduledAlarmsTableFilterComposer,
      $$ScheduledAlarmsTableOrderingComposer,
      $$ScheduledAlarmsTableAnnotationComposer,
      $$ScheduledAlarmsTableCreateCompanionBuilder,
      $$ScheduledAlarmsTableUpdateCompanionBuilder,
      (
        LocalScheduledAlarm,
        BaseReferences<
          _$AppDatabase,
          $ScheduledAlarmsTable,
          LocalScheduledAlarm
        >,
      ),
      LocalScheduledAlarm,
      PrefetchHooks Function()
    >;
typedef $$SyncOutboxTableCreateCompanionBuilder = SyncOutboxCompanion Function({
  Value<int> seq,
  required String changeId,
  required String entity,
  required String rowId,
  required String op,
  Value<int?> baseVersion,
  Value<String?> payload,
  required int createdAt,
  Value<int> attempts,
  Value<String?> lastError,
});
typedef $$SyncOutboxTableUpdateCompanionBuilder = SyncOutboxCompanion Function({
  Value<int> seq,
  Value<String> changeId,
  Value<String> entity,
  Value<String> rowId,
  Value<String> op,
  Value<int?> baseVersion,
  Value<String?> payload,
  Value<int> createdAt,
  Value<int> attempts,
  Value<String?> lastError,
});

class $$SyncOutboxTableFilterComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get changeId => $composableBuilder(
    column: $table.changeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entity => $composableBuilder(
    column: $table.entity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rowId => $composableBuilder(
    column: $table.rowId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get op => $composableBuilder(
    column: $table.op,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncOutboxTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get changeId => $composableBuilder(
    column: $table.changeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entity => $composableBuilder(
    column: $table.entity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rowId => $composableBuilder(
    column: $table.rowId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get op => $composableBuilder(
    column: $table.op,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncOutboxTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get changeId =>
      $composableBuilder(column: $table.changeId, builder: (column) => column);

  GeneratedColumn<String> get entity =>
      $composableBuilder(column: $table.entity, builder: (column) => column);

  GeneratedColumn<String> get rowId =>
      $composableBuilder(column: $table.rowId, builder: (column) => column);

  GeneratedColumn<String> get op =>
      $composableBuilder(column: $table.op, builder: (column) => column);

  GeneratedColumn<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);
}

class $$SyncOutboxTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncOutboxTable,
          SyncOutboxData,
          $$SyncOutboxTableFilterComposer,
          $$SyncOutboxTableOrderingComposer,
          $$SyncOutboxTableAnnotationComposer,
          $$SyncOutboxTableCreateCompanionBuilder,
          $$SyncOutboxTableUpdateCompanionBuilder,
          (
            SyncOutboxData,
            BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxData>,
          ),
          SyncOutboxData,
          PrefetchHooks Function()
        > {
  $$SyncOutboxTableTableManager(_$AppDatabase db, $SyncOutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                Value<String> changeId = const Value.absent(),
                Value<String> entity = const Value.absent(),
                Value<String> rowId = const Value.absent(),
                Value<String> op = const Value.absent(),
                Value<int?> baseVersion = const Value.absent(),
                Value<String?> payload = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
              }) => SyncOutboxCompanion(
                seq: seq,
                changeId: changeId,
                entity: entity,
                rowId: rowId,
                op: op,
                baseVersion: baseVersion,
                payload: payload,
                createdAt: createdAt,
                attempts: attempts,
                lastError: lastError,
              ),
          createCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                required String changeId,
                required String entity,
                required String rowId,
                required String op,
                Value<int?> baseVersion = const Value.absent(),
                Value<String?> payload = const Value.absent(),
                required int createdAt,
                Value<int> attempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
              }) => SyncOutboxCompanion.insert(
                seq: seq,
                changeId: changeId,
                entity: entity,
                rowId: rowId,
                op: op,
                baseVersion: baseVersion,
                payload: payload,
                createdAt: createdAt,
                attempts: attempts,
                lastError: lastError,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncOutboxTable, SyncOutboxData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SyncOutboxTable,
                    SyncOutboxData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncOutboxTable,
      SyncOutboxData,
      $$SyncOutboxTableFilterComposer,
      $$SyncOutboxTableOrderingComposer,
      $$SyncOutboxTableAnnotationComposer,
      $$SyncOutboxTableCreateCompanionBuilder,
      $$SyncOutboxTableUpdateCompanionBuilder,
      (
        SyncOutboxData,
        BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxData>,
      ),
      SyncOutboxData,
      PrefetchHooks Function()
    >;
typedef $$SyncStateTableCreateCompanionBuilder = SyncStateCompanion Function({
  Value<int> id,
  Value<String?> ownerUserId,
  Value<int> cursor,
  required int schemaVersion,
  Value<int?> lastSyncAt,
  Value<String?> generation,
});
typedef $$SyncStateTableUpdateCompanionBuilder = SyncStateCompanion Function({
  Value<int> id,
  Value<String?> ownerUserId,
  Value<int> cursor,
  Value<int> schemaVersion,
  Value<int?> lastSyncAt,
  Value<String?> generation,
});

class $$SyncStateTableFilterComposer
    extends Composer<_$AppDatabase, $SyncStateTable> {
  $$SyncStateTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncStateTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncStateTable> {
  $$SyncStateTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncStateTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncStateTable> {
  $$SyncStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cursor =>
      $composableBuilder(column: $table.cursor, builder: (column) => column);

  GeneratedColumn<int> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get generation => $composableBuilder(
    column: $table.generation,
    builder: (column) => column,
  );
}

class $$SyncStateTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncStateTable,
          SyncStateData,
          $$SyncStateTableFilterComposer,
          $$SyncStateTableOrderingComposer,
          $$SyncStateTableAnnotationComposer,
          $$SyncStateTableCreateCompanionBuilder,
          $$SyncStateTableUpdateCompanionBuilder,
          (
            SyncStateData,
            BaseReferences<_$AppDatabase, $SyncStateTable, SyncStateData>,
          ),
          SyncStateData,
          PrefetchHooks Function()
        > {
  $$SyncStateTableTableManager(_$AppDatabase db, $SyncStateTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> ownerUserId = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                Value<int> schemaVersion = const Value.absent(),
                Value<int?> lastSyncAt = const Value.absent(),
                Value<String?> generation = const Value.absent(),
              }) => SyncStateCompanion(
                id: id,
                ownerUserId: ownerUserId,
                cursor: cursor,
                schemaVersion: schemaVersion,
                lastSyncAt: lastSyncAt,
                generation: generation,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> ownerUserId = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                required int schemaVersion,
                Value<int?> lastSyncAt = const Value.absent(),
                Value<String?> generation = const Value.absent(),
              }) => SyncStateCompanion.insert(
                id: id,
                ownerUserId: ownerUserId,
                cursor: cursor,
                schemaVersion: schemaVersion,
                lastSyncAt: lastSyncAt,
                generation: generation,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncStateTable, SyncStateData>(table),
                  BaseReferences<_$AppDatabase, $SyncStateTable, SyncStateData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncStateTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncStateTable,
      SyncStateData,
      $$SyncStateTableFilterComposer,
      $$SyncStateTableOrderingComposer,
      $$SyncStateTableAnnotationComposer,
      $$SyncStateTableCreateCompanionBuilder,
      $$SyncStateTableUpdateCompanionBuilder,
      (
        SyncStateData,
        BaseReferences<_$AppDatabase, $SyncStateTable, SyncStateData>,
      ),
      SyncStateData,
      PrefetchHooks Function()
    >;
typedef $$CrossIsolateLeasesTableCreateCompanionBuilder =
    CrossIsolateLeasesCompanion Function({
      required String name,
      Value<String?> holder,
      Value<int?> expiresAt,
      Value<int> rowid,
    });
typedef $$CrossIsolateLeasesTableUpdateCompanionBuilder =
    CrossIsolateLeasesCompanion Function({
      Value<String> name,
      Value<String?> holder,
      Value<int?> expiresAt,
      Value<int> rowid,
    });

class $$CrossIsolateLeasesTableFilterComposer
    extends Composer<_$AppDatabase, $CrossIsolateLeasesTable> {
  $$CrossIsolateLeasesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get holder => $composableBuilder(
    column: $table.holder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CrossIsolateLeasesTableOrderingComposer
    extends Composer<_$AppDatabase, $CrossIsolateLeasesTable> {
  $$CrossIsolateLeasesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get holder => $composableBuilder(
    column: $table.holder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CrossIsolateLeasesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CrossIsolateLeasesTable> {
  $$CrossIsolateLeasesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get holder =>
      $composableBuilder(column: $table.holder, builder: (column) => column);

  GeneratedColumn<int> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);
}

class $$CrossIsolateLeasesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CrossIsolateLeasesTable,
          LocalCrossIsolateLease,
          $$CrossIsolateLeasesTableFilterComposer,
          $$CrossIsolateLeasesTableOrderingComposer,
          $$CrossIsolateLeasesTableAnnotationComposer,
          $$CrossIsolateLeasesTableCreateCompanionBuilder,
          $$CrossIsolateLeasesTableUpdateCompanionBuilder,
          (
            LocalCrossIsolateLease,
            BaseReferences<
              _$AppDatabase,
              $CrossIsolateLeasesTable,
              LocalCrossIsolateLease
            >,
          ),
          LocalCrossIsolateLease,
          PrefetchHooks Function()
        > {
  $$CrossIsolateLeasesTableTableManager(
    _$AppDatabase db,
    $CrossIsolateLeasesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CrossIsolateLeasesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CrossIsolateLeasesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CrossIsolateLeasesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> name = const Value.absent(),
                Value<String?> holder = const Value.absent(),
                Value<int?> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CrossIsolateLeasesCompanion(
                name: name,
                holder: holder,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String name,
                Value<String?> holder = const Value.absent(),
                Value<int?> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CrossIsolateLeasesCompanion.insert(
                name: name,
                holder: holder,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CrossIsolateLeasesTable, LocalCrossIsolateLease>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $CrossIsolateLeasesTable,
                    LocalCrossIsolateLease
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CrossIsolateLeasesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CrossIsolateLeasesTable,
      LocalCrossIsolateLease,
      $$CrossIsolateLeasesTableFilterComposer,
      $$CrossIsolateLeasesTableOrderingComposer,
      $$CrossIsolateLeasesTableAnnotationComposer,
      $$CrossIsolateLeasesTableCreateCompanionBuilder,
      $$CrossIsolateLeasesTableUpdateCompanionBuilder,
      (
        LocalCrossIsolateLease,
        BaseReferences<
          _$AppDatabase,
          $CrossIsolateLeasesTable,
          LocalCrossIsolateLease
        >,
      ),
      LocalCrossIsolateLease,
      PrefetchHooks Function()
    >;
typedef $$PendingPhotosTableCreateCompanionBuilder =
    PendingPhotosCompanion Function({
      required String completionId,
      required Uint8List bytes,
      required int createdAt,
      Value<int> attempts,
      Value<int?> nextAttemptAt,
      Value<String?> failure,
      Value<int> rowid,
    });
typedef $$PendingPhotosTableUpdateCompanionBuilder =
    PendingPhotosCompanion Function({
      Value<String> completionId,
      Value<Uint8List> bytes,
      Value<int> createdAt,
      Value<int> attempts,
      Value<int?> nextAttemptAt,
      Value<String?> failure,
      Value<int> rowid,
    });

class $$PendingPhotosTableFilterComposer
    extends Composer<_$AppDatabase, $PendingPhotosTable> {
  $$PendingPhotosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get completionId => $composableBuilder(
    column: $table.completionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failure => $composableBuilder(
    column: $table.failure,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PendingPhotosTableOrderingComposer
    extends Composer<_$AppDatabase, $PendingPhotosTable> {
  $$PendingPhotosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get completionId => $composableBuilder(
    column: $table.completionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failure => $composableBuilder(
    column: $table.failure,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PendingPhotosTableAnnotationComposer
    extends Composer<_$AppDatabase, $PendingPhotosTable> {
  $$PendingPhotosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get completionId => $composableBuilder(
    column: $table.completionId,
    builder: (column) => column,
  );

  GeneratedColumn<Uint8List> get bytes =>
      $composableBuilder(column: $table.bytes, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<int> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failure =>
      $composableBuilder(column: $table.failure, builder: (column) => column);
}

class $$PendingPhotosTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PendingPhotosTable,
          PendingPhoto,
          $$PendingPhotosTableFilterComposer,
          $$PendingPhotosTableOrderingComposer,
          $$PendingPhotosTableAnnotationComposer,
          $$PendingPhotosTableCreateCompanionBuilder,
          $$PendingPhotosTableUpdateCompanionBuilder,
          (
            PendingPhoto,
            BaseReferences<_$AppDatabase, $PendingPhotosTable, PendingPhoto>,
          ),
          PendingPhoto,
          PrefetchHooks Function()
        > {
  $$PendingPhotosTableTableManager(_$AppDatabase db, $PendingPhotosTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PendingPhotosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PendingPhotosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PendingPhotosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> completionId = const Value.absent(),
                Value<Uint8List> bytes = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int?> nextAttemptAt = const Value.absent(),
                Value<String?> failure = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PendingPhotosCompanion(
                completionId: completionId,
                bytes: bytes,
                createdAt: createdAt,
                attempts: attempts,
                nextAttemptAt: nextAttemptAt,
                failure: failure,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String completionId,
                required Uint8List bytes,
                required int createdAt,
                Value<int> attempts = const Value.absent(),
                Value<int?> nextAttemptAt = const Value.absent(),
                Value<String?> failure = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PendingPhotosCompanion.insert(
                completionId: completionId,
                bytes: bytes,
                createdAt: createdAt,
                attempts: attempts,
                nextAttemptAt: nextAttemptAt,
                failure: failure,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PendingPhotosTable, PendingPhoto>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PendingPhotosTable,
                    PendingPhoto
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PendingPhotosTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PendingPhotosTable,
      PendingPhoto,
      $$PendingPhotosTableFilterComposer,
      $$PendingPhotosTableOrderingComposer,
      $$PendingPhotosTableAnnotationComposer,
      $$PendingPhotosTableCreateCompanionBuilder,
      $$PendingPhotosTableUpdateCompanionBuilder,
      (
        PendingPhoto,
        BaseReferences<_$AppDatabase, $PendingPhotosTable, PendingPhoto>,
      ),
      PendingPhoto,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$TaskGroupsTableTableManager get taskGroups =>
      $$TaskGroupsTableTableManager(_db, _db.taskGroups);
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db, _db.tasks);
  $$TaskExceptionsTableTableManager get taskExceptions =>
      $$TaskExceptionsTableTableManager(_db, _db.taskExceptions);
  $$TaskCompletionsTableTableManager get taskCompletions =>
      $$TaskCompletionsTableTableManager(_db, _db.taskCompletions);
  $$ScheduledAlarmsTableTableManager get scheduledAlarms =>
      $$ScheduledAlarmsTableTableManager(_db, _db.scheduledAlarms);
  $$SyncOutboxTableTableManager get syncOutbox =>
      $$SyncOutboxTableTableManager(_db, _db.syncOutbox);
  $$SyncStateTableTableManager get syncState =>
      $$SyncStateTableTableManager(_db, _db.syncState);
  $$CrossIsolateLeasesTableTableManager get crossIsolateLeases =>
      $$CrossIsolateLeasesTableTableManager(_db, _db.crossIsolateLeases);
  $$PendingPhotosTableTableManager get pendingPhotos =>
      $$PendingPhotosTableTableManager(_db, _db.pendingPhotos);
}
