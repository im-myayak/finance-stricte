// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'base_finance.dart';

// ignore_for_file: type=lint
class $ParametresTable extends Parametres
    with TableInfo<$ParametresTable, Parametre> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParametresTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cleMeta = const VerificationMeta('cle');
  @override
  late final GeneratedColumn<String> cle = GeneratedColumn<String>(
    'cle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valeurMeta = const VerificationMeta('valeur');
  @override
  late final GeneratedColumn<String> valeur = GeneratedColumn<String>(
    'valeur',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [cle, valeur];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'parametres';
  @override
  VerificationContext validateIntegrity(
    Insertable<Parametre> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cle')) {
      context.handle(
        _cleMeta,
        cle.isAcceptableOrUnknown(data['cle']!, _cleMeta),
      );
    } else if (isInserting) {
      context.missing(_cleMeta);
    }
    if (data.containsKey('valeur')) {
      context.handle(
        _valeurMeta,
        valeur.isAcceptableOrUnknown(data['valeur']!, _valeurMeta),
      );
    } else if (isInserting) {
      context.missing(_valeurMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cle};
  @override
  Parametre map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Parametre(
      cle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cle'],
      )!,
      valeur: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}valeur'],
      )!,
    );
  }

  @override
  $ParametresTable createAlias(String alias) {
    return $ParametresTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class Parametre extends DataClass implements Insertable<Parametre> {
  final String cle;
  final String valeur;
  const Parametre({required this.cle, required this.valeur});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cle'] = Variable<String>(cle);
    map['valeur'] = Variable<String>(valeur);
    return map;
  }

  ParametresCompanion toCompanion(bool nullToAbsent) {
    return ParametresCompanion(cle: Value(cle), valeur: Value(valeur));
  }

  factory Parametre.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Parametre(
      cle: serializer.fromJson<String>(json['cle']),
      valeur: serializer.fromJson<String>(json['valeur']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cle': serializer.toJson<String>(cle),
      'valeur': serializer.toJson<String>(valeur),
    };
  }

  Parametre copyWith({String? cle, String? valeur}) =>
      Parametre(cle: cle ?? this.cle, valeur: valeur ?? this.valeur);
  Parametre copyWithCompanion(ParametresCompanion data) {
    return Parametre(
      cle: data.cle.present ? data.cle.value : this.cle,
      valeur: data.valeur.present ? data.valeur.value : this.valeur,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Parametre(')
          ..write('cle: $cle, ')
          ..write('valeur: $valeur')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(cle, valeur);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Parametre &&
          other.cle == this.cle &&
          other.valeur == this.valeur);
}

class ParametresCompanion extends UpdateCompanion<Parametre> {
  final Value<String> cle;
  final Value<String> valeur;
  final Value<int> rowid;
  const ParametresCompanion({
    this.cle = const Value.absent(),
    this.valeur = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ParametresCompanion.insert({
    required String cle,
    required String valeur,
    this.rowid = const Value.absent(),
  }) : cle = Value(cle),
       valeur = Value(valeur);
  static Insertable<Parametre> custom({
    Expression<String>? cle,
    Expression<String>? valeur,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cle != null) 'cle': cle,
      if (valeur != null) 'valeur': valeur,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ParametresCompanion copyWith({
    Value<String>? cle,
    Value<String>? valeur,
    Value<int>? rowid,
  }) {
    return ParametresCompanion(
      cle: cle ?? this.cle,
      valeur: valeur ?? this.valeur,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cle.present) {
      map['cle'] = Variable<String>(cle.value);
    }
    if (valeur.present) {
      map['valeur'] = Variable<String>(valeur.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParametresCompanion(')
          ..write('cle: $cle, ')
          ..write('valeur: $valeur, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $JournalTable extends Journal
    with TableInfo<$JournalTable, LigneJournal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $JournalTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _sequenceMeta = const VerificationMeta(
    'sequence',
  );
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _horodatageUsMeta = const VerificationMeta(
    'horodatageUs',
  );
  @override
  late final GeneratedColumn<int> horodatageUs = GeneratedColumn<int>(
    'horodatage_us',
    aliasedName,
    false,
    type: DriftSqlType.int,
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
  static const VerificationMeta _donneesMeta = const VerificationMeta(
    'donnees',
  );
  @override
  late final GeneratedColumn<String> donnees = GeneratedColumn<String>(
    'donnees',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _macPrecedentMeta = const VerificationMeta(
    'macPrecedent',
  );
  @override
  late final GeneratedColumn<Uint8List> macPrecedent =
      GeneratedColumn<Uint8List>(
        'mac_precedent',
        aliasedName,
        false,
        type: DriftSqlType.blob,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _macMeta = const VerificationMeta('mac');
  @override
  late final GeneratedColumn<Uint8List> mac = GeneratedColumn<Uint8List>(
    'mac',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    sequence,
    horodatageUs,
    type,
    donnees,
    macPrecedent,
    mac,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'journal';
  @override
  VerificationContext validateIntegrity(
    Insertable<LigneJournal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    }
    if (data.containsKey('horodatage_us')) {
      context.handle(
        _horodatageUsMeta,
        horodatageUs.isAcceptableOrUnknown(
          data['horodatage_us']!,
          _horodatageUsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_horodatageUsMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('donnees')) {
      context.handle(
        _donneesMeta,
        donnees.isAcceptableOrUnknown(data['donnees']!, _donneesMeta),
      );
    } else if (isInserting) {
      context.missing(_donneesMeta);
    }
    if (data.containsKey('mac_precedent')) {
      context.handle(
        _macPrecedentMeta,
        macPrecedent.isAcceptableOrUnknown(
          data['mac_precedent']!,
          _macPrecedentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_macPrecedentMeta);
    }
    if (data.containsKey('mac')) {
      context.handle(
        _macMeta,
        mac.isAcceptableOrUnknown(data['mac']!, _macMeta),
      );
    } else if (isInserting) {
      context.missing(_macMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {sequence};
  @override
  LigneJournal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LigneJournal(
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
      horodatageUs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}horodatage_us'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      donnees: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}donnees'],
      )!,
      macPrecedent: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}mac_precedent'],
      )!,
      mac: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}mac'],
      )!,
    );
  }

  @override
  $JournalTable createAlias(String alias) {
    return $JournalTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class LigneJournal extends DataClass implements Insertable<LigneJournal> {
  final int sequence;

  /// Microsecondes depuis l'époque Unix, UTC.
  final int horodatageUs;
  final String type;

  /// Données en JSON canonique.
  final String donnees;
  final Uint8List macPrecedent;
  final Uint8List mac;
  const LigneJournal({
    required this.sequence,
    required this.horodatageUs,
    required this.type,
    required this.donnees,
    required this.macPrecedent,
    required this.mac,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['sequence'] = Variable<int>(sequence);
    map['horodatage_us'] = Variable<int>(horodatageUs);
    map['type'] = Variable<String>(type);
    map['donnees'] = Variable<String>(donnees);
    map['mac_precedent'] = Variable<Uint8List>(macPrecedent);
    map['mac'] = Variable<Uint8List>(mac);
    return map;
  }

  JournalCompanion toCompanion(bool nullToAbsent) {
    return JournalCompanion(
      sequence: Value(sequence),
      horodatageUs: Value(horodatageUs),
      type: Value(type),
      donnees: Value(donnees),
      macPrecedent: Value(macPrecedent),
      mac: Value(mac),
    );
  }

  factory LigneJournal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LigneJournal(
      sequence: serializer.fromJson<int>(json['sequence']),
      horodatageUs: serializer.fromJson<int>(json['horodatageUs']),
      type: serializer.fromJson<String>(json['type']),
      donnees: serializer.fromJson<String>(json['donnees']),
      macPrecedent: serializer.fromJson<Uint8List>(json['macPrecedent']),
      mac: serializer.fromJson<Uint8List>(json['mac']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'sequence': serializer.toJson<int>(sequence),
      'horodatageUs': serializer.toJson<int>(horodatageUs),
      'type': serializer.toJson<String>(type),
      'donnees': serializer.toJson<String>(donnees),
      'macPrecedent': serializer.toJson<Uint8List>(macPrecedent),
      'mac': serializer.toJson<Uint8List>(mac),
    };
  }

  LigneJournal copyWith({
    int? sequence,
    int? horodatageUs,
    String? type,
    String? donnees,
    Uint8List? macPrecedent,
    Uint8List? mac,
  }) => LigneJournal(
    sequence: sequence ?? this.sequence,
    horodatageUs: horodatageUs ?? this.horodatageUs,
    type: type ?? this.type,
    donnees: donnees ?? this.donnees,
    macPrecedent: macPrecedent ?? this.macPrecedent,
    mac: mac ?? this.mac,
  );
  LigneJournal copyWithCompanion(JournalCompanion data) {
    return LigneJournal(
      sequence: data.sequence.present ? data.sequence.value : this.sequence,
      horodatageUs: data.horodatageUs.present
          ? data.horodatageUs.value
          : this.horodatageUs,
      type: data.type.present ? data.type.value : this.type,
      donnees: data.donnees.present ? data.donnees.value : this.donnees,
      macPrecedent: data.macPrecedent.present
          ? data.macPrecedent.value
          : this.macPrecedent,
      mac: data.mac.present ? data.mac.value : this.mac,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LigneJournal(')
          ..write('sequence: $sequence, ')
          ..write('horodatageUs: $horodatageUs, ')
          ..write('type: $type, ')
          ..write('donnees: $donnees, ')
          ..write('macPrecedent: $macPrecedent, ')
          ..write('mac: $mac')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    sequence,
    horodatageUs,
    type,
    donnees,
    $driftBlobEquality.hash(macPrecedent),
    $driftBlobEquality.hash(mac),
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LigneJournal &&
          other.sequence == this.sequence &&
          other.horodatageUs == this.horodatageUs &&
          other.type == this.type &&
          other.donnees == this.donnees &&
          $driftBlobEquality.equals(other.macPrecedent, this.macPrecedent) &&
          $driftBlobEquality.equals(other.mac, this.mac));
}

class JournalCompanion extends UpdateCompanion<LigneJournal> {
  final Value<int> sequence;
  final Value<int> horodatageUs;
  final Value<String> type;
  final Value<String> donnees;
  final Value<Uint8List> macPrecedent;
  final Value<Uint8List> mac;
  const JournalCompanion({
    this.sequence = const Value.absent(),
    this.horodatageUs = const Value.absent(),
    this.type = const Value.absent(),
    this.donnees = const Value.absent(),
    this.macPrecedent = const Value.absent(),
    this.mac = const Value.absent(),
  });
  JournalCompanion.insert({
    this.sequence = const Value.absent(),
    required int horodatageUs,
    required String type,
    required String donnees,
    required Uint8List macPrecedent,
    required Uint8List mac,
  }) : horodatageUs = Value(horodatageUs),
       type = Value(type),
       donnees = Value(donnees),
       macPrecedent = Value(macPrecedent),
       mac = Value(mac);
  static Insertable<LigneJournal> custom({
    Expression<int>? sequence,
    Expression<int>? horodatageUs,
    Expression<String>? type,
    Expression<String>? donnees,
    Expression<Uint8List>? macPrecedent,
    Expression<Uint8List>? mac,
  }) {
    return RawValuesInsertable({
      if (sequence != null) 'sequence': sequence,
      if (horodatageUs != null) 'horodatage_us': horodatageUs,
      if (type != null) 'type': type,
      if (donnees != null) 'donnees': donnees,
      if (macPrecedent != null) 'mac_precedent': macPrecedent,
      if (mac != null) 'mac': mac,
    });
  }

  JournalCompanion copyWith({
    Value<int>? sequence,
    Value<int>? horodatageUs,
    Value<String>? type,
    Value<String>? donnees,
    Value<Uint8List>? macPrecedent,
    Value<Uint8List>? mac,
  }) {
    return JournalCompanion(
      sequence: sequence ?? this.sequence,
      horodatageUs: horodatageUs ?? this.horodatageUs,
      type: type ?? this.type,
      donnees: donnees ?? this.donnees,
      macPrecedent: macPrecedent ?? this.macPrecedent,
      mac: mac ?? this.mac,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (horodatageUs.present) {
      map['horodatage_us'] = Variable<int>(horodatageUs.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (donnees.present) {
      map['donnees'] = Variable<String>(donnees.value);
    }
    if (macPrecedent.present) {
      map['mac_precedent'] = Variable<Uint8List>(macPrecedent.value);
    }
    if (mac.present) {
      map['mac'] = Variable<Uint8List>(mac.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('JournalCompanion(')
          ..write('sequence: $sequence, ')
          ..write('horodatageUs: $horodatageUs, ')
          ..write('type: $type, ')
          ..write('donnees: $donnees, ')
          ..write('macPrecedent: $macPrecedent, ')
          ..write('mac: $mac')
          ..write(')'))
        .toString();
  }
}

abstract class _$BaseFinance extends GeneratedDatabase {
  _$BaseFinance(QueryExecutor e) : super(e);
  $BaseFinanceManager get managers => $BaseFinanceManager(this);
  late final $ParametresTable parametres = $ParametresTable(this);
  late final $JournalTable journal = $JournalTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [parametres, journal];
}

typedef $$ParametresTableCreateCompanionBuilder = ParametresCompanion Function({
  required String cle,
  required String valeur,
  Value<int> rowid,
});
typedef $$ParametresTableUpdateCompanionBuilder = ParametresCompanion Function({
  Value<String> cle,
  Value<String> valeur,
  Value<int> rowid,
});

class $$ParametresTableFilterComposer
    extends Composer<_$BaseFinance, $ParametresTable> {
  $$ParametresTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get cle => $composableBuilder(
    column: $table.cle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get valeur => $composableBuilder(
    column: $table.valeur,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ParametresTableOrderingComposer
    extends Composer<_$BaseFinance, $ParametresTable> {
  $$ParametresTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get cle => $composableBuilder(
    column: $table.cle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get valeur => $composableBuilder(
    column: $table.valeur,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ParametresTableAnnotationComposer
    extends Composer<_$BaseFinance, $ParametresTable> {
  $$ParametresTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get cle =>
      $composableBuilder(column: $table.cle, builder: (column) => column);

  GeneratedColumn<String> get valeur =>
      $composableBuilder(column: $table.valeur, builder: (column) => column);
}

class $$ParametresTableTableManager
    extends
        RootTableManager<
          _$BaseFinance,
          $ParametresTable,
          Parametre,
          $$ParametresTableFilterComposer,
          $$ParametresTableOrderingComposer,
          $$ParametresTableAnnotationComposer,
          $$ParametresTableCreateCompanionBuilder,
          $$ParametresTableUpdateCompanionBuilder,
          (
            Parametre,
            BaseReferences<_$BaseFinance, $ParametresTable, Parametre>,
          ),
          Parametre,
          PrefetchHooks Function()
        > {
  $$ParametresTableTableManager(_$BaseFinance db, $ParametresTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParametresTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParametresTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ParametresTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> cle = const Value.absent(),
            Value<String> valeur = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => ParametresCompanion(cle: cle, valeur: valeur, rowid: rowid),
          createCompanionCallback:
              ({
                required String cle,
                required String valeur,
                Value<int> rowid = const Value.absent(),
              }) => ParametresCompanion.insert(
                cle: cle,
                valeur: valeur,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ParametresTable, Parametre>(table),
                  BaseReferences<_$BaseFinance, $ParametresTable, Parametre>(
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

typedef $$ParametresTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseFinance,
      $ParametresTable,
      Parametre,
      $$ParametresTableFilterComposer,
      $$ParametresTableOrderingComposer,
      $$ParametresTableAnnotationComposer,
      $$ParametresTableCreateCompanionBuilder,
      $$ParametresTableUpdateCompanionBuilder,
      (Parametre, BaseReferences<_$BaseFinance, $ParametresTable, Parametre>),
      Parametre,
      PrefetchHooks Function()
    >;
typedef $$JournalTableCreateCompanionBuilder = JournalCompanion Function({
  Value<int> sequence,
  required int horodatageUs,
  required String type,
  required String donnees,
  required Uint8List macPrecedent,
  required Uint8List mac,
});
typedef $$JournalTableUpdateCompanionBuilder = JournalCompanion Function({
  Value<int> sequence,
  Value<int> horodatageUs,
  Value<String> type,
  Value<String> donnees,
  Value<Uint8List> macPrecedent,
  Value<Uint8List> mac,
});

class $$JournalTableFilterComposer
    extends Composer<_$BaseFinance, $JournalTable> {
  $$JournalTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get horodatageUs => $composableBuilder(
    column: $table.horodatageUs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get donnees => $composableBuilder(
    column: $table.donnees,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get macPrecedent => $composableBuilder(
    column: $table.macPrecedent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get mac => $composableBuilder(
    column: $table.mac,
    builder: (column) => ColumnFilters(column),
  );
}

class $$JournalTableOrderingComposer
    extends Composer<_$BaseFinance, $JournalTable> {
  $$JournalTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get horodatageUs => $composableBuilder(
    column: $table.horodatageUs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get donnees => $composableBuilder(
    column: $table.donnees,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get macPrecedent => $composableBuilder(
    column: $table.macPrecedent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get mac => $composableBuilder(
    column: $table.mac,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$JournalTableAnnotationComposer
    extends Composer<_$BaseFinance, $JournalTable> {
  $$JournalTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);

  GeneratedColumn<int> get horodatageUs => $composableBuilder(
    column: $table.horodatageUs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get donnees =>
      $composableBuilder(column: $table.donnees, builder: (column) => column);

  GeneratedColumn<Uint8List> get macPrecedent => $composableBuilder(
    column: $table.macPrecedent,
    builder: (column) => column,
  );

  GeneratedColumn<Uint8List> get mac =>
      $composableBuilder(column: $table.mac, builder: (column) => column);
}

class $$JournalTableTableManager
    extends
        RootTableManager<
          _$BaseFinance,
          $JournalTable,
          LigneJournal,
          $$JournalTableFilterComposer,
          $$JournalTableOrderingComposer,
          $$JournalTableAnnotationComposer,
          $$JournalTableCreateCompanionBuilder,
          $$JournalTableUpdateCompanionBuilder,
          (
            LigneJournal,
            BaseReferences<_$BaseFinance, $JournalTable, LigneJournal>,
          ),
          LigneJournal,
          PrefetchHooks Function()
        > {
  $$JournalTableTableManager(_$BaseFinance db, $JournalTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$JournalTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$JournalTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$JournalTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> sequence = const Value.absent(),
                Value<int> horodatageUs = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> donnees = const Value.absent(),
                Value<Uint8List> macPrecedent = const Value.absent(),
                Value<Uint8List> mac = const Value.absent(),
              }) => JournalCompanion(
                sequence: sequence,
                horodatageUs: horodatageUs,
                type: type,
                donnees: donnees,
                macPrecedent: macPrecedent,
                mac: mac,
              ),
          createCompanionCallback:
              ({
                Value<int> sequence = const Value.absent(),
                required int horodatageUs,
                required String type,
                required String donnees,
                required Uint8List macPrecedent,
                required Uint8List mac,
              }) => JournalCompanion.insert(
                sequence: sequence,
                horodatageUs: horodatageUs,
                type: type,
                donnees: donnees,
                macPrecedent: macPrecedent,
                mac: mac,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$JournalTable, LigneJournal>(table),
                  BaseReferences<_$BaseFinance, $JournalTable, LigneJournal>(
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

typedef $$JournalTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseFinance,
      $JournalTable,
      LigneJournal,
      $$JournalTableFilterComposer,
      $$JournalTableOrderingComposer,
      $$JournalTableAnnotationComposer,
      $$JournalTableCreateCompanionBuilder,
      $$JournalTableUpdateCompanionBuilder,
      (
        LigneJournal,
        BaseReferences<_$BaseFinance, $JournalTable, LigneJournal>,
      ),
      LigneJournal,
      PrefetchHooks Function()
    >;

class $BaseFinanceManager {
  final _$BaseFinance _db;
  $BaseFinanceManager(this._db);
  $$ParametresTableTableManager get parametres =>
      $$ParametresTableTableManager(_db, _db.parametres);
  $$JournalTableTableManager get journal =>
      $$JournalTableTableManager(_db, _db.journal);
}
