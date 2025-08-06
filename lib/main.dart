import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import 'database_helper.dart';

void main() {
  runApp(MyApp());
}

/// ─────────────────────────────────────────────────────────────────────────────
/// MyApp: Uygulamanın Başlangıç Noktası (MaterialApp) ve Ana Ekranı (LeitnerScreen)
/// ─────────────────────────────────────────────────────────────────────────────
class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Leitner Kart Sistemi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: LeitnerScreen(),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// LeitnerScreen: JSON’dan Kart Yükleme, Kart Tekrarı ve Yeni Silme Özellikleri
/// ─────────────────────────────────────────────────────────────────────────────
class LeitnerScreen extends StatefulWidget {
  @override
  _LeitnerScreenState createState() => _LeitnerScreenState();
}

class _LeitnerScreenState extends State<LeitnerScreen> {
  /// 1) JSON Dosya Yükleme kısmı için
  String? _selectedFileName; // Ekranda gösterilecek dosya adı
  File? _selectedFile;       // Seçilen File nesnesi

  /// 2) Kart Tekrar kısmı için
  List<Map<String, dynamic>> _dueCards = []; // Tekrar zamanı gelmiş kartlar
  int _currentCardIndex = 0;                 // Şu an gösterilen kartın indeksi
  TextEditingController _answerController = TextEditingController();
  bool _showRightWrongButtons = false;       // Yanlışsa “Doğru Yaptım / Yanlış Yaptım” butonları gösterilsin
  String? _correctAnswer;    // ← ekledik
  @override
  void initState() {
    super.initState();
    _loadDueCards(); // Ekran açıldığında tekrar zamanı gelmiş kartları DB’den yükle
  }

  /// ─────────────────────────────────────────────────────────────────────────────
  /// 1) JSON Dosya Yükleme Adımları
  /// ─────────────────────────────────────────────────────────────────────────────

  Future<void> _pickJsonFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result != null && result.files.single.path != null) {
      setState(() {
        _selectedFileName = path.basename(result.files.single.path!);
        _selectedFile = File(result.files.single.path!);
      });
    }
  }

  Future<void> _loadJsonToDatabase() async {
    if (_selectedFile == null) return;

    try {
      final content = await _selectedFile!.readAsString();
      final List<dynamic> jsonData = json.decode(content);

      for (var element in jsonData) {
        if (element is Map<String, dynamic> &&
            element.containsKey('turkish') &&
            element.containsKey('english')) {
          await DatabaseHelper.instance.insertCard(
            turkish: element['turkish'],
            english: element['english'],
          );
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('JSON’daki kartlar başarıyla yüklendi.')),
      );
      setState(() {
        _selectedFileName = null;
        _selectedFile = null;
      });
      _loadDueCards(); // Yüklemenin ardından tekrar zamanı gelmiş kart listesini yenile
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('JSON yüklenirken hata oluştu: $e')),
      );
    }
  }

  /// ─────────────────────────────────────────────────────────────────────────────
  /// 2) Kart Tekrarı ve Silme Metotları
  /// ─────────────────────────────────────────────────────────────────────────────

  Future<void> _loadDueCards() async {
    final cards = await DatabaseHelper.instance.getDueCards();
    setState(() {
      _dueCards = cards;
      _currentCardIndex = 0;
      _answerController.clear();
      _showRightWrongButtons = false;
    });
  }

  int _calculateNextReview(int boxLevel) {
    int days;
    switch (boxLevel) {
      case 1:
        days = 1;
        break;
      case 2:
        days = 2;
        break;
      case 3:
        days = 4;
        break;
      case 4:
        days = 8;
        break;
      case 5:
      default:
        days = 16;
        break;
    }
    final next = DateTime.now().add(Duration(days: days));
    return next.millisecondsSinceEpoch;
  }

  bool _isAnswerCorrect(String userInput, String correctAnswer) {
    String normalize(String s) {
      return s
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .trim()
          .toLowerCase();
    }

    return normalize(userInput) == normalize(correctAnswer);
  }

  Future<void> _handleCorrect(int id, int currentBoxLevel) async {
    int newLevel = currentBoxLevel < 5 ? currentBoxLevel + 1 : 5;
    int newNextReview = _calculateNextReview(newLevel);
    await DatabaseHelper.instance.updateCard(
      id: id,
      newBoxLevel: newLevel,
      newNextReview: newNextReview,
    );
  }

  Future<void> _handleWrong(int id, int currentBoxLevel) async {
    int newLevel = currentBoxLevel > 1 ? currentBoxLevel - 1 : 1;
    int newNextReview = _calculateNextReview(newLevel);
    await DatabaseHelper.instance.updateCard(
      id: id,
      newBoxLevel: newLevel,
      newNextReview: newNextReview,
    );
  }

  void _checkAnswer() async {
    if (_currentCardIndex >= _dueCards.length) return;
    final card = _dueCards[_currentCardIndex];
    final int id = card['id'] as int;
    final int boxLevel = card['box_level'] as int;
    final String correctEnglish = card['english'] as String;
    final String userAnswer = _answerController.text;

    bool isCorrect = _isAnswerCorrect(userAnswer, correctEnglish);

    if (isCorrect) {
      await _handleCorrect(id, boxLevel);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tebrikler! Doğru cevap.')),
      );
      _goToNextCard();
    } else {
      setState(() {
        _showRightWrongButtons = true;
        _correctAnswer = correctEnglish;  // ← ekledik
      });
    }
  }

  void _handleRightWrongButtons(bool userSaysCorrect) async {
    if (_currentCardIndex >= _dueCards.length) return;
    final card = _dueCards[_currentCardIndex];
    final int id = card['id'] as int;
    final int boxLevel = card['box_level'] as int;

    if (userSaysCorrect) {
      await _handleCorrect(id, boxLevel);
    } else {
      await _handleWrong(id, boxLevel);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          userSaysCorrect
              ? 'Kart bir üst kutuya taşındı.'
              : 'Kart bir alt kutuya düştü.',
        ),
      ),
    );
    _goToNextCard();
  }

  void _goToNextCard() {
    setState(() {
      _showRightWrongButtons = false;
      _answerController.clear();
      _correctAnswer = null;               // ← ekledik
      if (_currentCardIndex < _dueCards.length - 1) {
        _currentCardIndex++;
      } else {
        _loadDueCards();
      }
    });
  }

  /// ─────────────────────────────────────────────────────────────────────────────
  /// 3) Yeni Eklenen: Mevcut Kartı Silme Metodu
  Future<void> _deleteCurrentCard() async {
    if (_currentCardIndex >= _dueCards.length) return;
    final card = _dueCards[_currentCardIndex];
    final int id = card['id'] as int;
    await DatabaseHelper.instance.deleteCard(id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Kart veritabanından silindi.')),
    );
    _loadDueCards();
  }

  /// ─────────────────────────────────────────────────────────────────────────────
  /// 4) Yeni Eklenen: Bir Kutudaki Tüm Kartları Silme (Şifreli)
  void _confirmDeleteBoxDialog() {
    final TextEditingController _boxLevelController =
    TextEditingController();
    final TextEditingController _passwordController =
    TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Kutu Seviyesini ve Parolayı Girin'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Silmek istediğiniz kutu seviyesini (1-5) girin:'),
              SizedBox(height: 6),
              TextField(
                controller: _boxLevelController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Kutu Seviyesi (1-5)',
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 12),
              Text('Parola:'),
              SizedBox(height: 6),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Parola',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Dialogu kapat
              },
              child: Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final enteredBox =
                int.tryParse(_boxLevelController.text.trim());
                final enteredPass = _passwordController.text.trim();

                if (enteredBox == null ||
                    enteredBox < 1 ||
                    enteredBox > 5) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lütfen 1–5 arası bir sayı girin.')),
                  );
                  return;
                }
                if (enteredPass == 'fener') {
                  await DatabaseHelper.instance
                      .deleteCardsInBox(enteredBox);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          'Kutu $enteredBox seviyesindeki tüm kartlar silindi.'),
                    ),
                  );
                  Navigator.of(context).pop(); // Dialogu kapat
                  _loadDueCards();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Parola yanlış!')),
                  );
                }
              },
              child: Text('Sil'),
            ),
          ],
        );
      },
    );
  }

  /// ─────────────────────────────────────────────────────────────────────────────
  /// build() Metodu: Tüm UI’ı Burada Oluşturuyoruz
  /// ─────────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Leitner Kart Sistemi'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [

            // ─── 1) JSON’dan Kart Yükleme Bölümü ───
            Text(
              '1) Kartları JSON’dan Yükle',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            SizedBox(height: 8),
            ElevatedButton.icon(
              icon: Icon(Icons.folder_open),
              label: Text(_selectedFileName ?? 'Dosya Seç'),
              onPressed: _pickJsonFile,
            ),
            if (_selectedFileName != null) ...[
              SizedBox(height: 8),
              ElevatedButton(
                onPressed: _loadJsonToDatabase,
                child: Text('Yükle'),
              ),
            ],

            Divider(height: 32, thickness: 2),

            // ─── 2) Kart Tekrar Bölümü ───
            Text(
              '2) Bugün Tekrar Edilecek Kart',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            SizedBox(height: 8),

            if (_dueCards.isEmpty) ...[
              Center(
                child: Text(
                  'Bugün tekrar edilecek kart yok!',
                  style: TextStyle(fontSize: 16, color: Colors.grey[700]),
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  border: Border.all(color: Colors.blue),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Türkçe Metin ve Kartı Sil Butonu ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Türkçe:',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                _dueCards[_currentCardIndex]['turkish']
                                as String,
                                style: TextStyle(fontSize: 18),
                              ),
                            ],
                          ),
                        ),

                        // ─Sil Butonu (Mevcut Kart)──
                        IconButton(
                          icon: Icon(Icons.delete, color: Colors.red),
                          tooltip: 'Bu kartı sil',
                          onPressed: _deleteCurrentCard,
                        ),
                      ],
                    ),

                    SizedBox(height: 12),
                    Text(
                      'İngilizceyi Girin:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextField(
                      controller: _answerController,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'İngilizce yazınız...',
                      ),
                    ),
                    SizedBox(height: 12),

                    // “Kontrol Et” Butonu
                    ElevatedButton(
                      onPressed: _checkAnswer,
                      child: Text('Kontrol Et'),
                    ),

                    SizedBox(height: 12),

                    // Eğer yanlışsa “Doğru Yaptım / Yanlış Yaptım” butonları
                    if (_showRightWrongButtons) ...[
                      Text(
                        'Yanlış yaptıysanız durumu seçin:',
                        style: TextStyle(fontSize: 14),
                      ),
                      SizedBox(height: 6),
                      if (_correctAnswer != null) ...[
                        Text('Doğru cevap: $_correctAnswer', style: TextStyle(fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: Colors.blueAccent,)),
                        SizedBox(height: 8),
                      ],

                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                              ),
                              onPressed: () {
                                _handleRightWrongButtons(true);
                              },
                              child: Text('Doğru Yaptım'),
                            ),
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                              ),
                              onPressed: () {
                                _handleRightWrongButtons(false);
                              },
                              child: Text('Yanlış Yaptım'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],

            Divider(height: 32, thickness: 2),

            // ─── 3) Kutu Sil (Parola ile) Butonu ───
            Text(
              '3) Bir Kutudaki Tüm Kartları Sil',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            SizedBox(height: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
              ),
              onPressed: _confirmDeleteBoxDialog,
              child: Text('Kutu Sil (Şifreli)'),
            ),
          ],
        ),
      ),
    );
  }
}
