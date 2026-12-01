# Kitap kaydet barkod kutusu Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline).

**Goal:** Barkod bir kez okutulur; kayıt belirgin bildirimle onaylanır.
**Architecture:** `BooksPage` içine `_scan`, `_addOne`, `_next`; `common.dart` içine `bigToast`.
**Tech Stack:** Flutter, flutter_test.
**Spec:** docs/superpowers/specs/2026-11-30-kitap-kaydet-barkod-design.md

## Global Constraints
Yeni paket yok. Git yok: commit adımı yok.

## Review Focus
- Tireli ISBN okutma: aynı kayıt bulunur.
- Rakam olmayan okutma: kırmızı bildirim, form değişmez.
- "Adedi +1" formdaki kaydedilmemiş değişikliği yazmaz.
- Emanetten açılan formda barkod kutusu yok.
- Aynı barkod iki kitapta: sayısı yazılır.

### Task 1: Barkod kutusu + bildirim
**Files:** Modify `lib/ui/common.dart`, `lib/ui/pages/books_page.dart`; Test `test/book_scan_test.dart`.
**Interfaces:** `void bigToast(BuildContext c, String title, String detail, {bool error = false})`; `Key('scan')`.
- [ ] Başarısız testi yaz, çalıştır (FAIL)
- [ ] Uygula
- [ ] `flutter test` (hepsi PASS), `dart analyze lib` (yeni bulgu yok)
