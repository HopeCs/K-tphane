class Member {
  Member({
    this.id,
    required this.firstName,
    this.lastName = '',
    this.grade = '',
    this.section = '',
    this.studentNo = '',
    this.gender = '',
    this.birthDate,
    this.phone = '',
    this.photoPath,
    this.registeredAt,
    this.graduated = false,
    this.gradeYear,
    this.kind = 'ogrenci',
  });
  int? id;
  String firstName, lastName, grade, section, studentNo, gender, phone;
  String? birthDate, photoPath, registeredAt;

  /// Mezun mu? `grade` mezuniyetteki son sınıfı (12) tutar.
  bool graduated;

  /// `grade` değerinin ait olduğu eğitim yılı (sınıf atlatma için).
  int? gradeYear;

  /// 'ogrenci' | 'ogretmen'
  String kind;
  bool get isTeacher => kind == 'ogretmen';

  String get fullName => '$firstName $lastName'.trim();
  String get classLabel => isTeacher ? 'Öğretmen' : (graduated ? 'Mezun' : (section.isEmpty ? grade : '$grade/$section'));

  factory Member.fromMap(Map<String, Object?> m) => Member(
        id: m['id'] as int?,
        firstName: (m['first_name'] ?? '') as String,
        lastName: (m['last_name'] ?? '') as String,
        grade: (m['grade'] ?? '') as String,
        section: (m['section'] ?? '') as String,
        studentNo: (m['student_no'] ?? '') as String,
        gender: (m['gender'] ?? '') as String,
        birthDate: m['birth_date'] as String?,
        phone: (m['phone'] ?? '') as String,
        photoPath: m['photo_path'] as String?,
        registeredAt: m['registered_at'] as String?,
        graduated: (m['graduated'] ?? 0) == 1,
        gradeYear: m['grade_year'] as int?,
        kind: (m['kind'] ?? 'ogrenci') as String,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'first_name': firstName,
        'last_name': lastName,
        'grade': grade,
        'section': section,
        'student_no': studentNo,
        'gender': gender,
        'birth_date': birthDate,
        'phone': phone,
        'photo_path': photoPath,
        'registered_at': registeredAt,
        'graduated': graduated ? 1 : 0,
        'grade_year': gradeYear,
        'kind': kind,
      };
}

class Book {
  Book({
    this.id,
    this.barcode = '',
    required this.title,
    this.author = '',
    this.publisher = '',
    this.year = '',
    this.pages = '',
    this.category = '',
    this.inventoryNo = '',
    this.shelfNo = '',
    this.cabinetNo = '',
    this.quantity = 1,
    this.description = '',
    this.status = '',
    this.available,
  });
  int? id;
  String barcode, title, author, publisher, year, pages, category;
  String inventoryNo, shelfNo, cabinetNo, description, status;
  int quantity;

  /// Rafta kalan adet (quantity - emanette olan). Sorgudan gelir.
  int? available;

  factory Book.fromMap(Map<String, Object?> m) => Book(
        id: m['id'] as int?,
        barcode: (m['barcode'] ?? '') as String,
        title: (m['title'] ?? '') as String,
        author: (m['author'] ?? '') as String,
        publisher: (m['publisher'] ?? '') as String,
        year: (m['year'] ?? '') as String,
        pages: (m['pages'] ?? '') as String,
        category: (m['category'] ?? '') as String,
        inventoryNo: (m['inventory_no'] ?? '') as String,
        shelfNo: (m['shelf_no'] ?? '') as String,
        cabinetNo: (m['cabinet_no'] ?? '') as String,
        quantity: (m['quantity'] ?? 1) as int,
        description: (m['description'] ?? '') as String,
        status: (m['status'] ?? '') as String,
        available: m['available'] as int?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'barcode': barcode,
        'title': title,
        'author': author,
        'publisher': publisher,
        'year': year,
        'pages': pages,
        'category': category,
        'inventory_no': inventoryNo,
        'shelf_no': shelfNo,
        'cabinet_no': cabinetNo,
        'quantity': quantity,
        'description': description,
        'status': status,
      };
}

class Loan {
  Loan(this.m);
  final Map<String, Object?> m;
  int get id => m['id'] as int;
  String get memberName => (m['member_name'] ?? '') as String;
  /// Üyenin güncel sınıfı (üyeye bağlıysa); bağlı değilse emanet anındaki sınıf.
  String get memberClass => m['cur_class'] != null ? m['cur_class'] as String : (m['member_class'] ?? '') as String;
  String get memberNo => memberClass == 'Öğretmen' ? '' : (m['member_no'] ?? '') as String;
  String get bookTitle => (m['book_title'] ?? '') as String;
  String get bookAuthor => (m['book_author'] ?? '') as String;
  String get bookBarcode => (m['book_barcode'] ?? '') as String;
  DateTime get loanedAt => DateTime.parse(m['loaned_at'] as String);
  DateTime get dueAt => DateTime.parse(m['due_at'] as String);
  DateTime? get returnedAt => m['returned_at'] == null
      ? null
      : DateTime.parse(m['returned_at'] as String);
  bool get isOpen => m['returned_at'] == null;

  /// [days] gün uzatılınca yeni teslim tarihi. Gecikmişse bugünden sayılır.
  DateTime extendedDue(int days, [DateTime? now]) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);
    final base = dueAt.isBefore(today) ? today : dueAt;
    return DateTime(base.year, base.month, base.day + days);
  }

  /// Gecikme günü: iade edilmişse iade tarihine, değilse bugüne göre.
  int delayDays([DateTime? now]) {
    final end = returnedAt ?? now ?? DateTime.now();
    final e = DateTime(end.year, end.month, end.day);
    final d = DateTime(dueAt.year, dueAt.month, dueAt.day);
    final diff = e.difference(d).inDays;
    return diff > 0 ? diff : 0;
  }
}
