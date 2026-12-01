# Tür / süre / adsız / hızlı kayıt Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline).

**Goal:** Spec'teki 4 madde.
**Architecture:** `Categories.normalize` tek kural; DB v5 geçişi + kayıt yolları onu kullanır. UI: lend_page, books_page.
**Tech Stack:** Flutter, sqflite_common_ffi, flutter_test.
**Spec:** docs/superpowers/specs/2026-11-30-tur-sure-adsiz-kayit-design.md

## Global Constraints
Yeni paket yok. Git deposu yok: commit adımı yok.

## Review Focus
- Emanet geçmişi olan adsız kitap silinmez (Task 1 testi).
- normalize iki kez uygulanınca değişmez (Task 1 testi).
- Gün alanı boş/0: KİTABI VER kapalı (Task 2 testi).
- Elle girilen gün sonraki öğrenciye taşınmaz (Task 2 testi).
- Kayıt ekranından kaydetmeden dönülürse emanet adım 2'de kalır (Task 3 testi).

### Task 1: Tür kuralı + v5 geçişi
Create `lib/services/categories.dart` (`static String Categories.normalize(String raw)`),
test `test/categories_test.dart`. Modify db.dart (version 5, yedek `v < 5`), repo.dart `saveBook`,
excel_service.dart, legacy_import.dart.

### Task 2: Elle gün
lend_page.dart: `Key('days')` TextField, 1..365; test `test/lend_extras_test.dart`.

### Task 3: Emanetten kitap kaydı
`BooksPage({String? newBarcode, String? newTitle, void Function(Book)? onSaved})`,
`Repo.bookById(int)`, lend_page "Kitabı kaydet" tuşu; test aynı dosyada.
