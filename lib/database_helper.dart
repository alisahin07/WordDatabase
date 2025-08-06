import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('cards.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);
    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE cards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        turkish TEXT NOT NULL,
        english TEXT NOT NULL,
        box_level INTEGER NOT NULL,
        next_review INTEGER NOT NULL
      )
    ''');
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('DROP TABLE IF EXISTS cards');
      await _createDB(db, newVersion);
    }
  }

  Future<int> insertCard({
    required String turkish,
    required String english,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = {
      'turkish': turkish,
      'english': english,
      'box_level': 1,
      'next_review': now,
    };
    return await db.insert('cards', row);
  }

  Future<int> updateCard({
    required int id,
    required int newBoxLevel,
    required int newNextReview,
  }) async {
    final db = await database;
    return await db.update(
      'cards',
      {
        'box_level': newBoxLevel,
        'next_review': newNextReview,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteCard(int id) async {
    final db = await database;
    return await db.delete(
      'cards',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteAllCards() async {
    final db = await database;
    return await db.delete('cards');
  }

  /// ────────────────────────────────────────────────────────────────────────────
  /// Yeni eklenen metod: “Belirli bir kutudaki (kutu seviyesi) tüm kartları sil”
  Future<int> deleteCardsInBox(int boxLevel) async {
    final db = await database;
    return await db.delete(
      'cards',
      where: 'box_level = ?',
      whereArgs: [boxLevel],
    );
  }

  Future<List<Map<String, dynamic>>> getDueCards() async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    return await db.query(
      'cards',
      where: 'next_review <= ?',
      whereArgs: [now],
      orderBy: 'next_review ASC',
    );
  }
}
