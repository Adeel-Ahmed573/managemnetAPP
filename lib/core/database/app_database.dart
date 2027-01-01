import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import '../../features/settings/domain/entities/app_settings.dart';

/// Manages the single shared SQLite database with versioned migrations and
/// foreign keys strictly enabled.
class AppDatabase {
  AppDatabase._(this._db, this.dbPath);

  final Database _db;
  final String dbPath;

  Database get db => _db;

  /// Opens the default on-device application database.
  static Future<AppDatabase> openDefault({bool singleInstance = true}) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, DbTables.databaseName);
    return openAtPath(path, singleInstance: singleInstance);
  }

  /// Opens a database at an explicit [path] (used for tests and restore verification).
  static Future<AppDatabase> openAtPath(
    String path, {
    DatabaseFactory? factory,
    bool singleInstance = true,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final db = await dbFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: DbTables.databaseVersion,
        singleInstance: singleInstance,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return AppDatabase._(db, path);
  }

  /// Opens a fresh isolated in-memory database for unit/integration tests.
  static Future<AppDatabase> openInMemory({
    required DatabaseFactory factory,
  }) async {
    return openAtPath(inMemoryDatabasePath, factory: factory);
  }

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.transaction((txn) async {
      await txn.execute('''
        CREATE TABLE ${DbTables.mobiles} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          mobile_index INTEGER NOT NULL DEFAULT 1,
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.accounts} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          mobile_id INTEGER NOT NULL REFERENCES ${DbTables.mobiles}(id) ON DELETE RESTRICT,
          sort_order INTEGER NOT NULL DEFAULT 0,
          nickname TEXT NOT NULL,
          account_number TEXT,
          pubg_uid TEXT UNIQUE,
          level INTEGER,
          category TEXT NOT NULL DEFAULT '${AccountCategories.level30Plus}',
          status TEXT NOT NULL DEFAULT '${AccountStatuses.active}',
          notes TEXT,
          created_at TEXT NOT NULL
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.financialTransactions} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          account_id INTEGER REFERENCES ${DbTables.accounts}(id) ON DELETE SET NULL,
          date TEXT NOT NULL,
          direction TEXT NOT NULL CHECK(direction IN ('expense', 'income')),
          category TEXT NOT NULL,
          amount REAL NOT NULL,
          payment_method TEXT,
          ref_id INTEGER,
          note TEXT
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.ucCycles} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          account_id INTEGER NOT NULL REFERENCES ${DbTables.accounts}(id) ON DELETE CASCADE,
          purchase_date TEXT NOT NULL,
          quantity INTEGER NOT NULL DEFAULT 0,
          gift_uc INTEGER NOT NULL DEFAULT 0,
          return_uc INTEGER NOT NULL DEFAULT 0,
          cost_transaction_id INTEGER REFERENCES ${DbTables.financialTransactions}(id) ON DELETE SET NULL,
          status TEXT NOT NULL DEFAULT 'active',
          notes TEXT,
          created_at TEXT NOT NULL
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.eventDefinitions} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          type TEXT NOT NULL CHECK(type IN ('purchase_gift', 'ultimate')),
          start_date TEXT NOT NULL,
          end_date TEXT NOT NULL,
          note TEXT,
          created_at TEXT NOT NULL
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.accountEvents} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          account_id INTEGER NOT NULL REFERENCES ${DbTables.accounts}(id) ON DELETE CASCADE,
          event_definition_id INTEGER REFERENCES ${DbTables.eventDefinitions}(id) ON DELETE SET NULL,
          cycle_id INTEGER REFERENCES ${DbTables.ucCycles}(id) ON DELETE SET NULL,
          type TEXT NOT NULL,
          last_active_date TEXT,
          activation_date TEXT,
          expiry_date TEXT,
          status TEXT NOT NULL DEFAULT 'not_configured',
          received INTEGER NOT NULL DEFAULT 0,
          override_reason TEXT,
          original_calculated_date TEXT
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.spinRecords} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          cycle_id INTEGER NOT NULL REFERENCES ${DbTables.ucCycles}(id) ON DELETE CASCADE,
          round INTEGER NOT NULL,
          spin_number INTEGER NOT NULL,
          calculated_date TEXT NOT NULL,
          actual_date TEXT,
          status TEXT NOT NULL DEFAULT 'upcoming',
          override_reason TEXT,
          notes TEXT,
          UNIQUE(cycle_id, round, spin_number)
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.rewardTransactions} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          spin_id INTEGER NOT NULL REFERENCES ${DbTables.spinRecords}(id) ON DELETE CASCADE,
          kind TEXT NOT NULL CHECK(kind IN ('expected', 'actual')),
          gems INTEGER NOT NULL DEFAULT 0,
          cards INTEGER NOT NULL DEFAULT 0,
          grenades INTEGER NOT NULL DEFAULT 0,
          molotovs INTEGER NOT NULL DEFAULT 0,
          materials INTEGER NOT NULL DEFAULT 0,
          UNIQUE(spin_id, kind)
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.collectionTransactions} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          account_id INTEGER NOT NULL REFERENCES ${DbTables.accounts}(id) ON DELETE CASCADE,
          type TEXT NOT NULL,
          counter TEXT NOT NULL,
          amount INTEGER NOT NULL,
          date TEXT NOT NULL,
          ref_id INTEGER,
          note TEXT
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.sales} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          account_id INTEGER NOT NULL REFERENCES ${DbTables.accounts}(id) ON DELETE CASCADE,
          date TEXT NOT NULL,
          cards_sold INTEGER NOT NULL,
          total_price REAL NOT NULL,
          customer TEXT,
          reversed_by INTEGER REFERENCES ${DbTables.sales}(id) ON DELETE SET NULL,
          note TEXT
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.notificationSettings} (
          type TEXT PRIMARY KEY,
          enabled INTEGER NOT NULL DEFAULT 1
        )
      ''');

      await txn.execute('''
        CREATE TABLE ${DbTables.appSettings} (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');

      // Indexes specified in Section 4
      await txn.execute(
        'CREATE INDEX idx_accounts_mobile_sort ON ${DbTables.accounts}(mobile_id, sort_order)',
      );
      await txn.execute(
        'CREATE INDEX idx_uc_cycles_account_date ON ${DbTables.ucCycles}(account_id, purchase_date)',
      );
      await txn.execute(
        'CREATE INDEX idx_spin_records_cycle ON ${DbTables.spinRecords}(cycle_id)',
      );
      await txn.execute(
        'CREATE INDEX idx_collection_tx_account_counter_date ON ${DbTables.collectionTransactions}(account_id, counter, date)',
      );
      await txn.execute(
        'CREATE INDEX idx_financial_tx_account_date ON ${DbTables.financialTransactions}(account_id, date)',
      );
      await txn.execute(
        'CREATE INDEX idx_account_events_account_type ON ${DbTables.accountEvents}(account_id, type)',
      );

      // Seed default settings and notification toggles (zero fake user data).
      final defaultSettings = AppSettings.defaults().toKeyValueMap();
      for (final entry in defaultSettings.entries) {
        await txn.insert(
          DbTables.appSettings,
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final type in NotificationType.values) {
        await txn.insert(
          DbTables.notificationSettings,
          {'type': type.key, 'enabled': 1},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // Versioned migrations go here as schema evolves beyond v1.
  }

  Future<void> close() => _db.close();
}
